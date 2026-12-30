///|
/// 创作台第一版（ADR-0023）：一件聊天活的产出，存在 host。
///
/// The desk is a route inside the Workroom: a 336pt conversation on the left
/// and the Task's Markdown output on the right. The output body is a draft
/// until 存为产出 writes one immutable version through `artifact.save`; owner
/// acceptance stays the ADR-0022 `task.review` path.

///|
fn desk_conversation_width() -> Double {
  336.0
}

///|
fn desk_is_open(model : Model) -> Bool {
  model.desk.task_id != ""
}

///|
fn desk_task_of(model : Model) -> @contracts.TaskRecord? {
  task_by_id(model.task.tasks, model.desk.task_id)
}

///|
fn desk_latest_artifact(model : Model) -> @contracts.ArtifactRecord? {
  let versions = model.desk.versions
  if versions.length() == 0 {
    None
  } else {
    Some(versions[versions.length() - 1])
  }
}

///|
fn desk_title(model : Model, task : @contracts.TaskRecord) -> String {
  match desk_latest_artifact(model) {
    Some(artifact) =>
      if artifact.title == "" {
        @contracts.artifact_title_from_task(task.title)
      } else {
        artifact.title
      }
    None => @contracts.artifact_title_from_task(task.title)
  }
}

///|
/// Seed the desk from the Chat's newest Bot reply that belongs to this Task,
/// then the Task summary. A Chat can hold earlier jobs over time, so replies
/// older than the Task's creation are not this Task's output.
fn desk_draft_from_reply(
  model : Model,
  task : @contracts.TaskRecord,
) -> String {
  let mut latest : @contracts.ChatMessage? = None
  for message in model.chat_messages {
    if message.chat_id != task.chat_id ||
      message.role != @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
      continue
    }
    if task.created_at != "" &&
      (message.created_at == "" || message.created_at < task.created_at) {
      continue
    }
    let newer = match latest {
      Some(current) => message.created_at > current.created_at
      None => true
    }
    if newer {
      latest = Some(message)
    }
  }
  match latest {
    Some(message) =>
      if message.body != "" {
        message.body
      } else {
        task.result_summary
      }
    None => task.result_summary
  }
}

///|
fn desk_version_text(model : Model) -> String {
  if model.desk.loading {
    tr(model.lang, "Loading output…", "正在加载产出…")
  } else if model.desk.base_version == 0 {
    tr(model.lang, "Not saved yet", "未保存")
  } else {
    tr(model.lang, "Saved · version ", "已保存 · 第 ") +
    model.desk.base_version.to_string() +
    tr(model.lang, "", " 版")
  }
}

///|
/// One-line Bot summary for the output footer. Newlines become spaces and the
/// text is truncated to the footer width, so the acceptance controls keep
/// their height regardless of how long the Bot reply was.
fn desk_bot_summary_line(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> String {
  let preview = bot_summary_preview(task_bot_summary(task))
  if preview == "" {
    return ""
  }
  ui_truncate(
    tr(model.lang, "Bot summary · ", "Bot 自述 · ") + preview,
    width,
    11.0,
  )
}

///|
fn desk_open(
  model : Model,
  task_id : String,
) -> (Model, Array[MachineCommand]) {
  let task = match task_by_id(model.task.tasks, task_id) {
    Some(value) => value
    None => {
      return (
        {
          ..model,
          task: {
            ..model.task,
            message: tr(
              model.lang,
              "The Task is not in the loaded projection.",
              "任务不在已加载的投影中。",
            ),
          },
        },
        [],
      )
    }
  }
  if task.chat_id == "" {
    return (
      {
        ..model,
        task: {
          ..model.task,
          message: tr(
            model.lang,
            "Only chat work has an output desk.",
            "只有聊天里的活才有创作台。",
          ),
        },
      },
      [],
    )
  }
  let draft = desk_draft_from_reply(model, task)
  (
    {
      ..model,
      selected_chat: task.chat_id,
      task: { ..model.task, selected_task: task.id },
      desk: {
        task_id,
        versions: [],
        body: draft,
        base_version: 0,
        editing: false,
        loading: true,
        from_reply: draft != "",
        notice: "",
        scroll: 0.0,
        scroll_request_id: model.desk.scroll_request_id + 1,
      },
    },
    [DeskArtifactList(task_id)],
  )
}

///|
/// Open a saved output from Today's rail. The rail lives outside the Chat, so
/// the tap first routes to the Task's Chat (the same transition as any Chat
/// row, including its `chat.get` load), then opens the creation desk there.
fn open_output_update(
  model : Model,
  task_id : String,
) -> (Model, Array[MachineCommand]) {
  match task_by_id(model.task.tasks, task_id) {
    Some(task) if task.chat_id != "" => {
      let (selected, select_commands) = update_full(
        model,
        OpenChatBoundary(task.chat_id, task_session_id(model, task)),
      )
      let (opened, desk_commands) = update_full(selected, DeskOpen(task_id))
      let commands = select_commands.copy()
      for command in desk_commands {
        commands.push(command)
      }
      (opened, commands)
    }
    _ => desk_open(model, task_id)
  }
}

///|
fn desk_save(model : Model) -> (Model, Array[MachineCommand]) {
  let task_id = model.desk.task_id
  if task_id == "" {
    return (model, [])
  }
  if model.desk.body.trim() == "" {
    return (
      {
        ..model,
        desk: {
          ..model.desk,
          notice: tr(
            model.lang,
            "The output is still empty.",
            "产出还是空的。",
          ),
        },
      },
      [],
    )
  }
  (
    {
      ..model,
      desk: {
        ..model.desk,
        loading: true,
        notice: tr(model.lang, "Saving…", "正在保存…"),
      },
    },
    [
      DeskArtifactSave(
        task_id,
        model.desk.body,
        model.desk.base_version,
        @contracts.ARTIFACT_MEDIA_MARKDOWN,
      ),
    ],
  )
}

///|
fn desk_artifacts_loaded(
  model : Model,
  task_id : String,
  records : Array[@contracts.ArtifactRecord],
) -> (Model, Array[MachineCommand]) {
  if model.desk.task_id != task_id {
    return (model, [])
  }
  if records.length() == 0 {
    let draft = match desk_task_of(model) {
      Some(task) => desk_draft_from_reply(model, task)
      None => model.desk.body
    }
    return (
      {
        ..model,
        desk: {
          ..model.desk,
          versions: [],
          body: draft,
          base_version: 0,
          editing: false,
          loading: false,
          from_reply: draft != "",
          notice: tr(
            model.lang,
            "No saved output yet — review the reply, then save it.",
            "还没有保存的产出 —— 先看回复，再存为产出。",
          ),
        },
      },
      [],
    )
  }
  let latest = records[records.length() - 1]
  (
    {
      ..model,
      desk: {
        ..model.desk,
        versions: records,
        base_version: latest.version,
        loading: true,
        notice: tr(model.lang, "Opening version ", "正在打开第 ") +
        latest.version.to_string() +
        tr(model.lang, "…", " 版…"),
      },
    },
    [DeskArtifactRead(task_id, latest.id)],
  )
}

///|
fn desk_text_loaded(
  model : Model,
  task_id : String,
  artifact_id : String,
  text : String,
  truncated : Bool,
) -> (Model, Array[MachineCommand]) {
  if model.desk.task_id != task_id {
    return (model, [])
  }
  let current = match desk_latest_artifact(model) {
    Some(artifact) => artifact.id
    None => ""
  }
  // A read for an older version must not replace the newest one.
  if current != artifact_id {
    return (model, [])
  }
  let notice = desk_version_text({ ..model, desk: { ..model.desk, loading: false } })
  (
    {
      ..model,
      desk: {
        ..model.desk,
        body: text,
        loading: false,
        editing: false,
        from_reply: false,
        notice: if truncated {
          notice + tr(model.lang, " (truncated)", "（已截断）")
        } else {
          notice
        },
      },
    },
    [],
  )
}

///|
fn desk_saved(
  model : Model,
  task_id : String,
  artifact : @contracts.ArtifactRecord,
) -> (Model, Array[MachineCommand]) {
  if model.desk.task_id != task_id {
    return (model, [])
  }
  let versions : Array[@contracts.ArtifactRecord] = []
  let mut replaced = false
  for version in model.desk.versions {
    if version.id == artifact.id {
      versions.push(artifact)
      replaced = true
    } else {
      versions.push(version)
    }
  }
  if !replaced {
    versions.push(artifact)
  }
  (
    {
      ..model,
      desk: {
        ..model.desk,
        versions,
        base_version: artifact.version,
        editing: false,
        loading: true,
        from_reply: false,
        notice: tr(model.lang, "Saved · version ", "已保存 · 第 ") +
        artifact.version.to_string() +
        tr(model.lang, "", " 版"),
      },
    },
    [DeskArtifactRead(task_id, artifact.id)],
  )
}

///|
fn desk_failed(
  model : Model,
  task_id : String,
  message : String,
) -> (Model, Array[MachineCommand]) {
  if model.desk.task_id != task_id {
    return (model, [])
  }
  let conflict = message.contains("changed to version") ||
    message.contains("no output exists")
  (
    {
      ..model,
      desk: {
        ..model.desk,
        loading: false,
        notice: if conflict {
          tr(
            model.lang,
            "Another window saved a newer version. Reopen the desk to refresh.",
            "其他窗口已保存更新的版本。关闭再打开创作台以刷新。",
          )
        } else {
          message
        },
      },
    },
    [],
  )
}

// ---------------------------------------------------------------------------
// Views
// ---------------------------------------------------------------------------

///|
fn desk_header(
  model : Model,
  chat : ChatIdentity?,
  bot : BotIdentity,
) -> @moui.View[Msg] {
  let title = match chat {
    Some(record) => record.title
    None => tr(model.lang, "No Chat yet", "尚无对话")
  }
  let meta : Array[@moui.View[Msg]] = [
    @views.text(bot.name, align=@core.TextAlign::TextStart)
    .font(ui_font(12.0, 500))
    .foreground(ui_muted()),
    ui_meta("·"),
    ui_meta(workroom_updated(model, chat)),
  ]
  @views.container(
    @views.padding_edges(
      @views.column(
        [
          @views.text(
            tr(model.lang, "Work thread", "工作线程"),
            align=@core.TextAlign::TextStart,
          )
          .font(ui_font(12.0, 650))
          .foreground(ui_muted()),
          @views.row(
            [
              @views.text(
                ui_truncate(title, workroom_inner_width() - 70.0, 16.0),
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(16.0, 650))
              .foreground(ui_text_color()),
              ui_tag_toned(
                workroom_status_label(model),
                workroom_status_tone(model),
              ),
            ],
            spacing=8.0,
            align=@style.CrossAlign::Center,
          ).frame(width=workroom_inner_width()),
          @views.row(meta, spacing=6.0, align=@style.CrossAlign::Center)
          .frame(width=workroom_inner_width()),
        ],
        spacing=7.0,
        align=@style.CrossAlign::Start,
      ).frame(width=workroom_inner_width()),
      top=22.0,
      right=20.0,
      bottom=16.0,
      left=20.0,
    ),
    height=95.0,
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn desk_composer_height(model : Model) -> Double {
  let feedback = model.chat_error != "" ||
    model.chat_notice != "" ||
    selected_chat_archived(model) ||
    selected_chat_access_revoked(model) ||
    selected_chat_recipient_needs_start(model)
  137.0 + (if feedback { 16.0 } else { 0.0 })
}

///|
fn desk_composer(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let inner = workroom_inner_width()
  let switching = chat_agent_switching(model)
  let archived = selected_chat_archived(model)
  let revoked = selected_chat_access_revoked(model)
  let blocked = archived || revoked
  let tools : Array[@moui.View[Msg]] = []
  if chat_session_active(model.chat_session_state) && !switching {
    tools.push(
      @views.container(
        @views.lucide_icon("square", size=10.0, color=ui_danger()),
        width=22.0,
        height=22.0,
        background=clear_color(),
        corner_radius=3.0,
        border=Some(ui_edge(ui_border())),
        padding=0.0,
      )
      .on_tap(AgentStopSession)
      .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer)),
    )
  }
  if model.selected_chat != "" &&
    chat_session_active(model.chat_session_state) &&
    model.agent.input.trim() != "" &&
    !switching {
    tools.push(
      ui_ghost_small(tr(model.lang, "Hand off", "交活"), ComposerHandoff),
    )
  }
  tools.push(@views.spacer(weight=1.0))
  if switching {
    tools.push(
      ui_state_pill(
        tr(model.lang, "Switching Agent", "正在切换智能体"),
        ui_accent(),
      ),
    )
  } else {
    tools.push(ui_mono(tr(model.lang, "↵ send", "↵ 发送"), 8.5))
  }
  let needs_start = selected_chat_recipient_needs_start(model)
  tools.push(workroom_send_button(disabled=switching || blocked || needs_start))
  let feedback : Array[@moui.View[Msg]] = []
  if model.chat_error != "" {
    feedback.push(
      @views.text(
        ui_truncate(model.chat_error, inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  } else if switching {
    let switching_text = if model.chat_notice != "" {
      model.chat_notice
    } else {
      tr(
        model.lang,
        "Switching Agent to " + chat_switching_agent_label(model) + "...",
        "正在切换到智能体 " + chat_switching_agent_label(model) + "...",
      )
    }
    feedback.push(
      @views.text(
        ui_truncate(switching_text, inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_accent()),
    )
  } else if blocked {
    feedback.push(
      @views.text(
        ui_truncate(
          if archived {
            tr(
              model.lang,
              "This Chat is archived; replies are disabled.",
              "此对话已归档，无法继续回复。",
            )
          } else {
            tr(
              model.lang,
              "Project access was revoked; replies are disabled until the owner resolves the Decision.",
              "项目访问已撤销，在所有者处理该决策前无法继续回复。",
            )
          },
          inner,
          9.5,
        ),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_warning()),
    )
  } else if needs_start {
    feedback.push(
      @views.text(
        ui_truncate(recipient_start_session_hint(model.lang), inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_warning()),
    )
  } else if model.chat_notice != "" {
    feedback.push(ui_meta(model.chat_notice))
  }
  @views.container(
    @views.padding_edges(
      @views.column(
        [
          @views.column(
            feedback,
            spacing=3.0,
            align=@style.CrossAlign::Start,
          ),
          @views.text_area(
            model.agent.input,
            on_input=fn(value) { AgentInputDraft(value) },
            on_submit=Some(ComposerSend),
            placeholder=if archived {
              tr(
                model.lang,
                "This Chat is archived; replies are disabled.",
                "此对话已归档，无法继续回复。",
              )
            } else if revoked {
              tr(
                model.lang,
                "Project access revoked; replies are disabled.",
                "项目访问已撤销，无法继续回复。",
              )
            } else {
              tr(
                model.lang,
                "Reply to " + bot.name + "…",
                "回复 " + bot.name + "…",
              )
            },
            lines=3,
            variant=@style.TextFieldVariant::Filled,
            theme=field_theme(),
            width=inner,
            line_height=20.0,
          ),
          @views.row(tools, spacing=7.0, align=@style.CrossAlign::Center)
          .frame(width=inner),
        ],
        spacing=7.0,
        align=@style.CrossAlign::Start,
      ).frame(width=inner),
      top=10.0,
      right=20.0,
      bottom=8.0,
      left=20.0,
    ),
    height=desk_composer_height(model),
    background=ui_surface_alt(),
    border=Some(ui_border_style(ui_border_soft(), 1.0)),
    padding=0.0,
  )
}

///|
fn desk_output_header(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let inner = (width - 40.0).max(120.0)
  let actions : Array[@moui.View[Msg]] = [
    ui_ghost_small(
      if model.desk.editing {
        tr(model.lang, "Preview", "预览")
      } else {
        tr(model.lang, "Edit", "编辑")
      },
      DeskEdit(!model.desk.editing),
    ),
    ui_primary(tr(model.lang, "Save output", "存为产出"), DeskSave),
    ui_ghost_small(tr(model.lang, "Close", "关闭"), DeskClose),
  ]
  let title_width = (inner - 170.0).max(120.0)
  @views.container(
    @views.padding_edges(
      @views.column(
        [
          @views.row(
            [
              @views.text(
                ui_truncate(desk_title(model, task), title_width, 13.0),
                width=title_width,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(13.0, 650))
              .foreground(ui_text_color()),
              ui_meta(desk_version_text(model)),
              @views.spacer(weight=1.0),
            ],
            spacing=8.0,
            align=@style.CrossAlign::Center,
          ).frame(width=inner),
          @views.row(
            actions,
            spacing=6.0,
            align=@style.CrossAlign::Center,
          ).frame(width=inner),
        ],
        spacing=6.0,
        align=@style.CrossAlign::Start,
      ).frame(width=inner),
      top=12.0,
      right=20.0,
      bottom=12.0,
      left=20.0,
    ),
    height=76.0,
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn desk_output_footer_height(
  model : Model,
  task : @contracts.TaskRecord,
) -> Double {
  let base = if task_reviewable(task) { 104.0 } else { 58.0 }
  let with_summary = if task_bot_summary(task) != "" { base + 20.0 } else { base }
  // The save conflict and loading messages must stay visible next to the
  // acceptance answers, not only on a Task the owner already accepted.
  if task_reviewable(task) && model.desk.notice != "" {
    with_summary + 18.0
  } else {
    with_summary
  }
}

///|
fn desk_output_body_height(
  model : Model,
  task : @contracts.TaskRecord,
) -> Double {
  (ui_scroll_height.val -
  76.0 -
  1.0 -
  desk_output_footer_height(model, task) -
  1.0).max(120.0)
}

///|
fn desk_output_body(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let body_height = desk_output_body_height(model, task)
  let inner = (width - 40.0).max(120.0)
  if model.desk.body == "" && model.desk.loading {
    return @views.container(
      @views.text(
        tr(model.lang, "Loading the output…", "正在加载产出…"),
        width=inner,
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
      width~,
      height=body_height,
      background=clear_color(),
      padding=20.0,
    )
  }
  if model.desk.editing {
    let editor = @richtext.controlled_markdown_editor(
      value=model.desk.body,
      on_input=fn(value) { DeskDraft(value) },
      placeholder=tr(
        model.lang,
        "Write the output in Markdown. 存为产出 keeps it on the host.",
        "用 Markdown 写产出。存为产出会把它存在主机上。",
      ),
      size=@core.Size::new(width=inner, height=body_height),
      font=ui_font(12.5, 400),
      foreground=ui_text_color(),
      placeholder_color=ui_dim(),
      background=@core.Brush::solid(ui_surface_alt()),
      border=Some(ui_edge(ui_border())),
      focused_border=Some(ui_edge(ui_accent())),
      cursor_color=ui_accent(),
      corner_radius=4.0,
      key=Some("desk-output-editor:" + model.desk.task_id),
    )
    return @views.container(
      @views.padding_edges(
        editor,
        top=0.0,
        right=20.0,
        bottom=0.0,
        left=20.0,
      ),
      width~,
      height=body_height,
      background=clear_color(),
      padding=0.0,
    )
  }
  let viewer = @richtext.markdown_viewer(
    source=model.desk.body,
    size=@core.Size::new(width=inner, height=0.0),
    font=ui_font(12.5, 400),
    foreground=ui_text_color(),
    visible_scroll_y=model.desk.scroll,
    visible_viewport_height=body_height,
  )
  @views.scroll_view(
    @views.padding_edges(
      viewer,
      top=0.0,
      right=20.0,
      bottom=0.0,
      left=20.0,
    ),
    width~,
    height=body_height,
    on_scroll=Some(fn(position) { DeskScrolled(position) }),
    request=@core.ScrollRequest::new(
      id=model.desk.scroll_request_id,
      offset=@core.Point::new(x=0.0, y=model.desk.scroll),
    ),
    shows_indicator=true,
  )
}

///|
fn desk_output_footer(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let inner = (width - 40.0).max(120.0)
  let reviewable = task_reviewable(task)
  let rows : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.text(
          tr(model.lang, "Owner acceptance", "人工验收"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 650))
        .foreground(ui_text_color()),
        ui_tag_toned(
          task_review_text(model.lang, task),
          status_tone(task.status),
        ),
        @views.spacer(weight=1.0),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=inner),
  ]
  let summary_line = desk_bot_summary_line(model, task, inner)
  if summary_line != "" {
    rows.push(ui_meta(summary_line))
  }
  if reviewable {
    if model.desk.notice != "" {
      rows.push(ui_meta(ui_truncate(model.desk.notice, inner, 12.0)))
    }
    rows.push(
      @views.row(
        [
          task_review_note_field(model, task, (inner - 230.0).max(140.0)),
          @views.spacer(weight=1.0),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width=inner),
    )
    rows.push(
      @views.row(
        task_review_actions(model, task),
        spacing=6.0,
        align=@style.CrossAlign::Center,
      ).frame(width=inner),
    )
  } else {
    match task.review {
      Some(review) =>
        rows.push(
          @views.text(
            tr(model.lang, "Last review · ", "最近评审 · ") +
            review.outcome +
            (if review.note == "" { "" } else { " · " + review.note }),
            width=inner,
            align=@core.TextAlign::TextStart,
            wrap=false,
          )
          .font(ui_font(12.0, 400))
          .foreground(ui_muted()),
        )
      None => ()
    }
    if model.desk.notice != "" {
      rows.push(ui_meta(ui_truncate(model.desk.notice, inner, 12.0)))
    }
  }
  @views.container(
    @views.padding_edges(
      @views.column(rows, spacing=6.0, align=@style.CrossAlign::Start)
      .frame(width=inner),
      top=8.0,
      right=20.0,
      bottom=8.0,
      left=20.0,
    ),
    width~,
    height=desk_output_footer_height(model, task),
    background=ui_surface_alt(),
    padding=0.0,
  )
}

///|
fn desk_output_pane(
  model : Model,
  width : Double,
) -> @moui.View[Msg] {
  let task = match desk_task_of(model) {
    Some(value) => value
    None =>
      return @views.container(
        @views.text(
          tr(
            model.lang,
            "This Task is no longer in the projection.",
            "这件活已不在投影里。",
          ),
          width=(width - 40.0).max(120.0),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
        width~,
        height=ui_scroll_height.val,
        background=ui_paper(),
        padding=20.0,
      )
  }
  let children : Array[@moui.View[Msg]] = [
    desk_output_header(model, task, width),
    ui_divider_soft(),
    desk_output_body(model, task, width),
    ui_divider_soft(),
    desk_output_footer(model, task, width),
  ]
  @views.column(children, spacing=0.0, align=@style.CrossAlign::Start).frame(
    width~,
    height=ui_scroll_height.val,
  )
}

///|
fn desk_page(model : Model) -> @moui.View[Msg] {
  let chat = active_chat_identity(model)
  let bot = active_bot_identity(model)
  workroom_width_override.val = desk_conversation_width()
  let conversation = if model.composing_new_chat {
    workroom_new_chat_page(model)
  } else {
    @views.column(
      [
        desk_header(model, chat, bot),
        ui_divider_soft(),
        workroom_thread(model, chat, bot),
        desk_composer(model, bot),
      ],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ).frame(width=workroom_column_width(), height=ui_scroll_height.val)
  }
  let conversation_width = workroom_column_width()
  workroom_width_override.val = 0.0
  let output = desk_output_pane(
    model,
    (ui_main_width.val - conversation_width - 1.0).max(0.0),
  )
  let split = @views.row(
    [conversation, ui_vertical_rule(ui_scroll_height.val), output],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  ).frame(width=ui_main_width.val, height=ui_scroll_height.val)
  @views.container(
    split,
    width=ui_main_width.val,
    height=ui_scroll_height.val,
    background=ui_paper(),
    padding=0.0,
  )
}

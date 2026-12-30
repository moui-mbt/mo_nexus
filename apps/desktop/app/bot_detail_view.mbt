///|
/// Bot identity and work ledger. It is a route inside the workroom, reached
/// from a Bot row or the Bot identity in the Chat header; it never becomes a
/// primary navigation entry. Tabs are quiet underlines, and work items use the
/// same hairline/row system as the workroom instead of rounded-card grids.

///|
fn bot_body_height() -> Double {
  (ui_scroll_height.val - bot_header_height() - 32.0 - 1.0).max(0.0)
}

///|
/// Identity header: name and state, the one-line purpose, and the counts.
fn bot_header_height() -> Double {
  104.0
}

///|
fn bot_detail_width() -> Double {
  (ui_main_width.val - 430.0 - 1.0).max(0.0)
}

///|
fn bot_detail_inner_width() -> Double {
  (bot_detail_width() - 44.0).max(0.0)
}

///|
fn bot_header_width() -> Double {
  (ui_main_width.val - 44.0).max(0.0)
}

///|
fn bot_page_inner_width() -> Double {
  (ui_main_width.val - 40.0).max(0.0)
}

///|
/// Tab scrollports reach the right edge while keeping the content column at
/// `bot_page_inner_width`. The extra 16pt gutter is where the overlay
/// scrollbar lives, so moving the bar right never covers a row's actions.
fn bot_page_scroll_width() -> Double {
  (ui_main_width.val - 24.0).max(0.0)
}

///|
fn bot_page_row_width() -> Double {
  (bot_page_inner_width() - 24.0).max(0.0)
}

///|
fn bot_page_wide_row_width() -> Double {
  (bot_page_inner_width() - 32.0).max(0.0)
}

///|
fn bot_item_scroll_height() -> Double {
  (bot_body_height() - 28.0).max(0.0)
}

///|
fn bot_detail_scroll_height() -> Double {
  (bot_body_height() - 36.0).max(0.0)
}

///|
fn bot_tab_scroll_height() -> Double {
  (bot_body_height() - 32.0).max(0.0)
}

///|
fn bot_agents_scroll_height() -> Double {
  (bot_body_height() - 40.0).max(0.0)
}

///|
fn bot_open_chat_msg(model : Model, bot : BotIdentity) -> Msg? {
  match latest_chat_for_bot(model.chats, bot.id) {
    Some(chat) => Some(SelectChat(chat.id))
    None =>
      if bot.is_fallback && model.agent.session is Some(_) {
        Some(SelectPage(Workroom))
      } else {
        None
      }
  }
}

///|
/// A Bot may only claim the window's transcript/artifacts when the current
/// Agent session is linked to one of its Chat projections (or when the Bot is
/// the honest fallback identity for that session).
fn bot_uses_current_session(model : Model, bot : BotIdentity) -> Bool {
  let session_id = match model.agent.session {
    Some(record) => record.id
    None => return false
  }
  if bot.is_fallback {
    return true
  }
  for chat in model.chats {
    if chat.bot_id == bot.id && chat.agent_session_id == session_id {
      return true
    }
  }
  false
}

///|
fn bot_files_for(model : Model, bot : BotIdentity) -> Array[@moui.View[Msg]] {
  if bot_uses_current_session(model, bot) {
    workroom_files(model)
  } else {
    []
  }
}

///|
fn bot_tab(model : Model, tab : BotTab, count : String) -> @moui.View[Msg] {
  let active = model.bot_tab == tab
  let label = tab.label_in(model.lang)
  let count_width = if count == "" { 0.0 } else { 6.0 + ui_advance(count, 12.0) }
  let tab_width = ui_advance(label, 12.0) + count_width + 1.0
  let content = @views.row(
    [
      @views.text(label, align=@core.TextAlign::TextStart)
      .font(ui_font(12.0, if active { 620 } else { 400 }))
      .foreground(if active { ui_ink() } else { ui_muted() }),
      if count == "" {
        @views.empty()
      } else {
        @views.text(count, align=@core.TextAlign::TextStart)
        .font(ui_font(12.0, 400))
        .foreground(ui_muted())
      },
    ],
    spacing=6.0,
    align=@style.CrossAlign::Center,
  ).frame(width=tab_width)
  @views.column(
    [
      @views.padding_xy(content, horizontal=0.0, vertical=0.0),
      @views.container(
        @views.empty(),
        width=tab_width,
        height=2.0,
        background=if active { ui_ink() } else { clear_color() },
        padding=0.0,
      ),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  )
  .frame(width=tab_width, height=32.0)
  .on_tap(SelectBotTab(tab))
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
fn bot_chats_for(model : Model, bot : BotIdentity) -> Array[ChatIdentity] {
  let rows : Array[ChatIdentity] = []
  for record in model.chats {
    if record.bot_id == bot.id || (bot.is_fallback && record.bot_id == "") {
      rows.push(chat_identity_for(model, record))
    }
  }
  rows
}

///|
fn bot_project_filter_menu_items(
  model : Model,
  on_select : (String) -> Msg,
) -> Array[@views.MenuItem[Msg]] {
  let items : Array[@views.MenuItem[Msg]] = [
    @views.MenuItem::new(
      id="",
      label=project_filter_label(model, ""),
      message=on_select(""),
    ),
    @views.MenuItem::new(
      id=PROJECT_FILTER_NONE,
      label=project_filter_label(model, PROJECT_FILTER_NONE),
      message=on_select(PROJECT_FILTER_NONE),
    ),
  ]
  for record in model.project.projects {
    items.push(
      @views.MenuItem::new(
        id=record.id,
        label=project_name(record),
        message=on_select(record.id),
      ),
    )
  }
  items
}

///|
/// Project filter shared by the Bot directory and the selected Bot's Chat
/// list. The value stays route metadata; only names are painted.
fn bot_project_filter_row(model : Model) -> @moui.View[Msg] {
  @views.row(
    [
      ui_section(tr(model.lang, "Bots", "Bot")),
      @views.spacer(weight=1.0),
      ui_select_field(
        tr(model.lang, "Project", "项目"),
        bot_project_filter_menu_items(model, fn(value) {
          BotProjectFilter(value)
        }),
        model.bot_project_filter,
        model.bot_project_filter_open,
        fn(open) { BotProjectFilterPicker(open) },
        if model.project.projects_loaded {
          tr(model.lang, "All projects", "全部项目")
        } else {
          tr(model.lang, "Loading projects...", "正在加载项目...")
        },
        236.0,
      ),
    ],
    spacing=10.0,
    align=@style.CrossAlign::End,
  ).frame(width=bot_page_inner_width())
}

///|
fn bot_directory_row(
  model : Model,
  record : @contracts.BotRecord,
  selected : Bool,
) -> @moui.View[Msg] {
  let activity = bot_recent_activity(model, record)
  let latest = latest_chat_for_bot(model.chats, record.id)
  let name = bot_name(record)
  let recent = match latest {
    Some(chat) => {
      let suffix = if activity == "" { "" } else { " · " + activity }
      chat.title + suffix
    }
    None =>
      if activity == "" {
        tr(model.lang, "No recent Chat activity", "暂无最近对话活动")
      } else {
        activity
      }
  }
  let shown_name = ui_truncate(name, 220.0, 12.0)
  let shown_recent = ui_truncate(recent, 600.0, 12.0)
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.container(
            @views.text(bot_initial(name), align=@core.TextAlign::TextCenter)
            .font(ui_font(12.0, 620))
            .foreground(ui_on_ink()),
            width=22.0,
            height=22.0,
            background=ui_ink(),
            corner_radius=11.0,
            padding=0.0,
          ),
          @views.column(
            [
              @views.row(
                [
                  @views.text(
                    shown_name,
                    width=220.0,
                    align=@core.TextAlign::TextStart,
                    wrap=false,
                  )
                  .font(ui_font(12.0, if selected { 620 } else { 540 }))
                  .foreground(ui_text_color()),
                  ui_tag_toned(
                    agent_lifecycle_label(model, record.state),
                    status_tone(record.state),
                  ),
                ],
                spacing=7.0,
                align=@style.CrossAlign::Center,
              ).frame(width=330.0),
              @views.text(
                shown_recent,
                width=600.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=2.0,
            align=@style.CrossAlign::Start,
          ).frame(width=600.0),
          @views.spacer(weight=1.0),
          @views.text(
            if selected {
              tr(model.lang, "open", "已打开")
            } else {
              tr(model.lang, "view", "查看")
            },
            align=@core.TextAlign::TextEnd,
          )
          .font(ui_font(12.0, 500))
          .foreground(ui_muted()),
        ],
        spacing=9.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_page_row_width()),
      top=7.0,
      right=12.0,
      bottom=7.0,
      left=12.0,
    ),
    width=bot_page_inner_width(),
    background=if selected { ui_selected() } else { clear_color() },
    corner_radius=3.0,
    padding=0.0,
  )
  .on_tap(OpenBotDetail(record.id))
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
fn bot_directory_rows(
  model : Model,
  selected_bot : String,
) -> Array[@moui.View[Msg]] {
  let rows : Array[@moui.View[Msg]] = []
  let bots = bots_in_project(model, model.bot_project_filter)
  if !model.bots_loaded {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "Loading Bots from the host...",
          "正在从主机加载 Bot...",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else if bots.is_empty() {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "No Bot is an active member of this Project. Add one from the Project page or the Bot page.",
          "没有 Bot 是此项目的有效成员。请从项目页或 Bot 页添加成员。",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    for record in bots {
      rows.push(bot_directory_row(model, record, record.id == selected_bot))
      rows.push(ui_divider_soft())
    }
  }
  rows
}

///|
/// Whether a Task is this Bot's. The legacy default Agent keeps its own
/// rule; a projected Bot owns a Task the host assigned to it, or one that
/// belongs to an Agent the host listed for it. Nothing else is claimed.
fn bot_task_visible(
  model : Model,
  task : @contracts.TaskRecord,
  bot : BotIdentity,
) -> Bool {
  if bot.is_fallback {
    return task.agent_id == model.agent.agent_id || task.agent_id == bot.id
  }
  work_task_belongs_to_bot(model, task, bot.id)
}

///|
fn bot_detail_empty(model : Model) -> @moui.View[Msg] {
  @views.column(
    [
      @views.lucide_icon("list", size=20.0, color=ui_border()),
      @views.text(
        tr(model.lang, "Select a work item", "选择一个工作事项"),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(13.0, 600))
      .foreground(ui_text_color()),
      @views.text(
        tr(
          model.lang,
          "Goal, completion criteria, Chat and activity appear here. Nothing is invented while the projection is empty.",
          "目标、完成标准、聊天与活动会在这里显示。投影为空时不会编造内容。",
        ),
        width=480.0,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    ],
    spacing=8.0,
    align=@style.CrossAlign::Start,
  )
}

///|
fn bot_task_events(
  model : Model,
  task : @contracts.TaskRecord,
) -> Array[@contracts.EventEnvelope] {
  let rows : Array[@contracts.EventEnvelope] = []
  for event in model.task.events {
    if event.subject.contains(task.id) {
      rows.push(event)
    }
  }
  rows
}

///|
fn bot_task_detail(
  model : Model,
  bot : BotIdentity,
  task : @contracts.TaskRecord,
) -> @moui.View[Msg] {
  let events = bot_task_events(model, task)
  let chat_mapped = bot_uses_current_session(model, bot) &&
    model.agent.session is Some(_) &&
    (task.agent_id == model.agent.agent_id || task.agent_id == bot.id)
  let sections : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.lucide_icon("arrow-right", size=11.0, color=ui_dim()),
        @views.text(
          tr(model.lang, "Home", "主页"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
      ],
      spacing=6.0,
      align=@style.CrossAlign::Center,
    )
    .on_tap(CloseBotWorkItem)
    .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer)),
    @views.column(
      [
        @views.row(
          [
            @views.text(
              task.title,
              width=440.0,
              align=@core.TextAlign::TextStart,
              wrap=true,
            )
            .font(ui_font(17.0, 640))
            .foreground(ui_text_color()),
            ui_task_status_tag(task.status, model.lang),
            @views.spacer(weight=1.0),
          ],
          spacing=8.0,
          align=@style.CrossAlign::Start,
        ).frame(width=bot_detail_inner_width()),
        @views.row(
          [
            @views.text(
              tr(model.lang, "Item ", "事项 ") + short_metadata_id(task.id),
              align=@core.TextAlign::TextStart,
            )
            .font(mono_font(12.0, 400))
            .foreground(ui_muted()),
            @views.text("·", align=@core.TextAlign::TextStart)
            .font(ui_font(12.0, 400))
            .foreground(ui_border()),
            @views.text(
              if bot.name == "" {
                tr(model.lang, "Bot", "Bot")
              } else {
                bot.name
              },
              align=@core.TextAlign::TextStart,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted()),
            @views.text("·", align=@core.TextAlign::TextStart)
            .font(ui_font(12.0, 400))
            .foreground(ui_border()),
            @views.text(
              compact_time(task.updated_at),
              align=@core.TextAlign::TextStart,
            )
            .font(mono_font(12.0, 400))
            .foreground(ui_muted()),
            @views.spacer(weight=1.0),
          ],
          spacing=7.0,
          align=@style.CrossAlign::Center,
        ).frame(width=bot_detail_inner_width()),
      ],
      spacing=7.0,
      align=@style.CrossAlign::Start,
    ),
  ]
  sections.push(ui_divider_soft())
  sections.push(
    @views.text(
      tr(model.lang, "Goal", "目标"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 650))
    .foreground(ui_muted()),
  )
  sections.push(
    @views.text(
      if task.goal == "" {
        tr(model.lang, "Not recorded yet.", "尚未记录。")
      } else {
        task.goal
      },
      width=bot_detail_inner_width(),
      align=@core.TextAlign::TextStart,
      wrap=true,
    )
    .font(ui_font(12.0, 400))
    .foreground(ui_muted()),
  )
  sections.push(ui_divider_soft())
  sections.push(
    @views.text(
      tr(model.lang, "Completion criteria", "完成标准"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 650))
    .foreground(ui_muted()),
  )
  if task.verify.is_empty() {
    sections.push(
      @views.text(
        tr(model.lang, "No criteria recorded.", "尚无完成标准。"),
        width=bot_detail_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    for criterion in task.verify {
      sections.push(
        @views.row(
          [
            @views.container(
              @views.empty(),
              width=4.0,
              height=4.0,
              background=ui_border(),
              corner_radius=2.0,
              padding=0.0,
            ),
            @views.text(
              criterion,
              width=bot_detail_inner_width() - 17.0,
              align=@core.TextAlign::TextStart,
              wrap=true,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted()),
          ],
          spacing=8.0,
          align=@style.CrossAlign::Center,
        ).frame(width=bot_detail_inner_width()),
      )
    }
  }
  sections.push(ui_divider_soft())
  sections.push(
    @views.text(
      tr(model.lang, "Chat", "聊天"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 650))
    .foreground(ui_muted()),
  )
  if chat_mapped {
    let launch = model.agent.launch_prompt.trim().to_owned()
    if launch != "" {
      sections.push(
        @views.row(
          [
            @views.text(
              tr(model.lang, "Owner", "所有者"),
              align=@core.TextAlign::TextStart,
            )
            .font(ui_font(12.0, 600))
            .foreground(ui_text_color()),
            @views.spacer(weight=1.0),
            @views.text(
              compact_time(
                match model.agent.session {
                  Some(record) => record.started_at
                  None => ""
                },
              ),
              align=@core.TextAlign::TextEnd,
            )
            .font(mono_font(12.0, 400))
            .foreground(ui_muted()),
          ],
          spacing=6.0,
          align=@style.CrossAlign::Center,
        ).frame(width=bot_detail_inner_width()),
      )
      sections.push(
        @views.text(
          launch,
          width=bot_detail_inner_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
      )
    }
    let transcript = model.agent.transcript.trim_end().to_owned()
    if transcript != "" {
      sections.push(
        @views.row(
          [
            @views.text(bot.name, align=@core.TextAlign::TextStart)
            .font(ui_font(12.0, 600))
            .foreground(ui_text_color()),
            @views.spacer(weight=1.0),
          ],
          spacing=6.0,
          align=@style.CrossAlign::Center,
        ).frame(width=bot_detail_inner_width()),
      )
      sections.push(
        @views.text(
          transcript,
          width=bot_detail_inner_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
      )
    }
  } else {
    sections.push(
      @views.text(
        tr(
          model.lang,
          "No Chat is mapped to this item yet.",
          "尚未有聊天映射到此事项。",
        ),
        width=bot_detail_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  }
  sections.push(
    @views.row(
      [
        @views.text(
          tr(model.lang, "Open Chat", "打开对话") + " →",
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 500))
        .foreground(ui_muted()),
        @views.spacer(weight=1.0),
      ],
      spacing=6.0,
      align=@style.CrossAlign::Center,
    )
    .frame(width=bot_detail_inner_width())
    .on_tap(SelectPage(Workroom))
    .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer)),
  )
  sections.push(ui_divider_soft())
  sections.push(
    @views.text(
      tr(model.lang, "Activity", "活动"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 650))
    .foreground(ui_muted()),
  )
  if events.is_empty() {
    sections.push(
      @views.text(
        tr(model.lang, "No activity recorded.", "尚无活动记录。"),
        width=bot_detail_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    let mut shown = 0
    for event in events {
      if shown >= 8 {
        break
      }
      sections.push(
        @views.row(
          [
            @views.lucide_icon(
              if event.event_type.contains("failed") {
                "alert-triangle"
              } else {
                "check"
              },
              size=11.0,
              color=ui_dim(),
            ),
            @views.text(
              event.event_type,
              width=430.0,
              align=@core.TextAlign::TextStart,
              wrap=false,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted()),
            @views.spacer(weight=1.0),
            @views.text(
              workroom_clock(event.ts),
              align=@core.TextAlign::TextEnd,
            )
            .font(mono_font(12.0, 400))
            .foreground(ui_muted()),
          ],
          spacing=7.0,
          align=@style.CrossAlign::Center,
        ).frame(width=bot_detail_inner_width()),
      )
      shown = shown + 1
    }
  }
  sections.push(ui_divider_soft())
  sections.push(
    @views.text(
      tr(model.lang, "Comment", "评论"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 650))
    .foreground(ui_muted()),
  )
  sections.push(
    @views.text_area(
      model.bot_comment,
      on_input=fn(value) { BotCommentDraft(value) },
      placeholder=tr(model.lang, "Add a comment…", "添加评论…"),
      lines=2,
      variant=@style.TextFieldVariant::Filled,
      theme=field_theme(),
      width=bot_detail_inner_width(),
      line_height=18.0,
    ),
  )
  let count = model.bot_comment.to_array().length()
  sections.push(
    @views.row(
      [
        @views.text(count.to_string() + "/50", align=@core.TextAlign::TextStart)
        .font(mono_font(12.0, 400))
        .foreground(if count > 50 { ui_danger() } else { ui_muted() }),
        @views.text(
          tr(model.lang, "Enter to send", "Enter 发送"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
        @views.spacer(weight=1.0),
        @views.container(
          @views.lucide_icon(
            "send",
            size=11.0,
            color=ui_on_ink(),
            stroke_width=2.0,
          ),
          width=21.0,
          height=21.0,
          background=ui_ink(),
          corner_radius=3.0,
          padding=0.0,
        )
        .on_tap(BotCommentSave)
        .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer)),
      ],
      spacing=7.0,
      align=@style.CrossAlign::Center,
    ).frame(width=bot_detail_inner_width()),
  )
  if model.bot_comment_note != "" {
    sections.push(
      @views.text(
        model.bot_comment_note,
        width=bot_detail_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(
        if model.bot_comment_note.contains("not available") ||
          model.bot_comment_note.contains("尚未提供") {
          ui_warning()
        } else {
          ui_danger()
        },
      ),
    )
  }
  @views.column(sections, spacing=9.0, align=@style.CrossAlign::Start).frame(
    width=bot_detail_inner_width(),
  )
}

///|
fn bot_detail_pane(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let mut selected : @contracts.TaskRecord? = None
  for task in model.task.tasks {
    if task.id == model.bot_work_open && bot_task_visible(model, task, bot) {
      selected = Some(task)
    }
  }
  let body = match selected {
    Some(task) => bot_task_detail(model, bot, task)
    None => bot_detail_empty(model)
  }
  @views.container(
    @views.padding_edges(
      @views.scroll_view(
        body,
        width=bot_detail_inner_width(),
        height=bot_detail_scroll_height(),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 301,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=true,
      ),
      top=16.0,
      right=22.0,
      bottom=20.0,
      left=22.0,
    ),
    width=bot_detail_width(),
    height=bot_body_height(),
    background=ui_canvas(),
    padding=0.0,
  )
}

///|
fn bot_chats_tab(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let chats = bot_chats_filtered(model, bot.id, model.bot_project_filter)
  let rows : Array[@moui.View[Msg]] = [bot_project_filter_row(model)]
  for row in bot_directory_rows(model, bot.id) {
    rows.push(row)
  }
  rows.push(ui_divider_soft())
  rows.push(
    @views.row(
      [
        @views.text(
          tr(model.lang, "Chats with ", "与 ") + bot.name,
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 620))
        .foreground(ui_text_color()),
        ui_tag(project_filter_label(model, model.bot_project_filter)),
        @views.spacer(weight=1.0),
        @views.text(chats.length().to_string(), align=@core.TextAlign::TextEnd)
        .font(mono_font(12.0, 400))
        .foreground(ui_muted()),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=bot_page_inner_width()),
  )
  if model.bot_project_filter == PROJECT_FILTER_NONE {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "No-project Chats appear only here in the Bot view; they never enter a Project view.",
          "无项目对话只在此 Bot 视图出现，不会进入项目视图。",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  }
  if chats.is_empty() {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "No Chat matches this Project filter yet.",
          "此项目筛选下尚无对话。",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
    rows.push(
      @views.row(
        [
          ui_primary(tr(model.lang, "New Chat", "新对话"), NewChat),
          @views.spacer(weight=1.0),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_page_inner_width()),
    )
  } else {
    for record in chats {
      let chat = chat_identity_for(model, record)
      rows.push(
        @views.container(
          @views.padding_edges(
            @views.row(
              [
                @views.text(
                  ui_truncate(chat.title, 520.0, 12.0),
                  width=520.0,
                  align=@core.TextAlign::TextStart,
                  wrap=false,
                )
                .font(ui_font(12.0, 560))
                .foreground(ui_text_color()),
                @views.text(
                  ui_truncate(
                    chat_project_label(model, chat.project_id),
                    160.0,
                    9.5,
                  ),
                  width=160.0,
                  align=@core.TextAlign::TextStart,
                  wrap=false,
                )
                .font(ui_font(12.0, 400))
                .foreground(ui_muted()),
                if chat.agent_name == "" {
                  ui_meta("")
                } else {
                  @views.text(
                    ui_truncate(chat.agent_name, 120.0, 12.0),
                    width=120.0,
                    align=@core.TextAlign::TextStart,
                    wrap=false,
                  )
                  .font(ui_font(12.0, 400))
                  .foreground(ui_muted())
                },
                @views.spacer(weight=1.0),
                @views.text(
                  compact_time(chat.updated_at),
                  align=@core.TextAlign::TextEnd,
                )
                .font(mono_font(12.0, 400))
                .foreground(ui_muted()),
              ],
              spacing=10.0,
              align=@style.CrossAlign::Center,
            ).frame(width=bot_page_row_width()),
            top=8.0,
            right=12.0,
            bottom=8.0,
            left=12.0,
          ),
          width=bot_page_inner_width(),
          background=if chat.id == model.selected_chat {
            ui_selected()
          } else {
            clear_color()
          },
          corner_radius=3.0,
          padding=0.0,
        )
        .on_tap(SelectChat(chat.id))
        .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer)),
      )
      rows.push(ui_divider_soft())
    }
  }
  @views.container(
    @views.padding_edges(
      @views.scroll_view(
        @views.column(rows, spacing=10.0, align=@style.CrossAlign::Start).frame(
          width=bot_page_inner_width(),
        ),
        width=bot_page_scroll_width(),
        height=bot_tab_scroll_height(),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 302,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=true,
      ),
      top=16.0,
      right=4.0,
      bottom=16.0,
      left=20.0,
    ),
    width=ui_main_width.val,
    height=bot_body_height(),
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn agent_lifecycle_label(model : Model, state : String) -> String {
  match state {
    @contracts.AGENT_LIFECYCLE_ACTIVE => tr(model.lang, "active", "可用")
    @contracts.AGENT_LIFECYCLE_SUSPENDED =>
      tr(model.lang, "suspended", "已暂停")
    @contracts.AGENT_LIFECYCLE_RETIRED => tr(model.lang, "retired", "已停用")
    @contracts.AGENT_LIFECYCLE_DELETED => tr(model.lang, "deleted", "已删除")
    @contracts.AGENT_LIFECYCLE_PROVISIONING =>
      tr(model.lang, "provisioning", "创建中")
    "" => tr(model.lang, "unknown", "未知")
    _ => state
  }
}

///|
fn agent_software_menu_items(
  bot : @contracts.BotRecord,
  on_select : (String) -> Msg,
) -> Array[@views.MenuItem[Msg]] {
  let items : Array[@views.MenuItem[Msg]] = []
  for software in bot.software_allowlist {
    items.push(
      @views.MenuItem::new(
        id=software,
        label=software,
        message=on_select(software),
      ),
    )
  }
  items
}

///|
fn bot_agent_row(
  model : Model,
  agent : @contracts.AgentRecord,
) -> @moui.View[Msg] {
  let state = if agent.state == "" {
    @contracts.AGENT_LIFECYCLE_PROVISIONING
  } else {
    agent.state
  }
  let software = agent.runtime_binding.software_id
  let when = if agent.updated_at != "" {
    compact_time(agent.updated_at)
  } else {
    compact_time(agent.created_at)
  }
  let actions : Array[@moui.View[Msg]] = []
  if state == @contracts.AGENT_LIFECYCLE_ACTIVE {
    actions.push(
      ui_ghost_small(
        tr(model.lang, "Suspend", "暂停"),
        SuspendBotAgent(agent.id),
      ),
    )
  }
  if state == @contracts.AGENT_LIFECYCLE_RETIRED {
    actions.push(
      ui_ghost_small(
        tr(model.lang, "Delete", "删除"),
        DeleteBotAgent(agent.id),
      ),
    )
  }
  if state != @contracts.AGENT_LIFECYCLE_RETIRED &&
    state != @contracts.AGENT_LIFECYCLE_DELETED {
    actions.push(
      ui_ghost_small(
        tr(model.lang, "Retire", "停用"),
        RetireBotAgent(agent.id),
      ),
    )
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.column(
            [
              @views.row(
                [
                  @views.text(
                    if agent.name == "" {
                      tr(model.lang, "Unnamed Agent", "未命名 Agent")
                    } else {
                      agent.name
                    },
                    width=330.0,
                    align=@core.TextAlign::TextStart,
                    wrap=false,
                  )
                  .font(ui_font(12.0, 580))
                  .foreground(ui_text_color()),
                  ui_tag_toned(
                    agent_lifecycle_label(model, state),
                    status_tone(state),
                  ),
                  if software == "" {
                    ui_meta("")
                  } else {
                    @views.text(software, align=@core.TextAlign::TextStart)
                    .font(mono_font(12.0, 400))
                    .foreground(ui_muted())
                  },
                ],
                spacing=7.0,
                align=@style.CrossAlign::Center,
              ).frame(width=640.0),
              @views.text(
                if agent.specialty == "" {
                  tr(
                    model.lang,
                    "Execution worker · no specialty recorded",
                    "执行器 · 未记录专长",
                  )
                } else {
                  agent.specialty
                },
                width=640.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=3.0,
            align=@style.CrossAlign::Start,
          ).frame(width=640.0),
          @views.spacer(weight=1.0),
          if when == "" {
            ui_meta("")
          } else {
            ui_mono(when, 12.0)
          },
          @views.row(actions, spacing=5.0, align=@style.CrossAlign::Center),
        ],
        spacing=10.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_page_wide_row_width()),
      top=9.0,
      right=14.0,
      bottom=9.0,
      left=14.0,
    ),
    width=bot_page_inner_width(),
    background=ui_surface(),
    border=Some(ui_border_style(ui_border_soft(), 1.0)),
    corner_radius=4.0,
    padding=0.0,
  )
}

///|
fn bot_policy_panel(
  model : Model,
  bot : @contracts.BotRecord,
) -> Array[@moui.View[Msg]] {
  let draft = bot_policy_draft_for(model, bot)
  let fields : Array[@moui.View[Msg]] = [
    ui_section(tr(model.lang, "Creation policy", "创建策略")),
    @views.row(
      [
        ui_field_label(tr(model.lang, "Agent creation", "智能体创建")),
        ui_choice_segment(
          tr(model.lang, "Auto", "自动"),
          draft.create_policy == @contracts.BOT_CREATE_POLICY_AUTO,
          BotPolicyDraftPolicy(@contracts.BOT_CREATE_POLICY_AUTO),
        ),
        ui_choice_segment(
          tr(model.lang, "Ask", "询问"),
          draft.create_policy == @contracts.BOT_CREATE_POLICY_ASK,
          BotPolicyDraftPolicy(@contracts.BOT_CREATE_POLICY_ASK),
        ),
        ui_choice_segment(
          tr(model.lang, "Off", "关闭"),
          draft.create_policy == @contracts.BOT_CREATE_POLICY_OFF,
          BotPolicyDraftPolicy(@contracts.BOT_CREATE_POLICY_OFF),
        ),
        @views.spacer(weight=1.0),
        ui_primary(
          if draft.busy {
            tr(model.lang, "Saving...", "保存中...")
          } else {
            tr(model.lang, "Save policy", "保存策略")
          },
          BotPolicySave,
        ),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=bot_page_wide_row_width()),
    @views.row(
      [
        ui_field(
          tr(model.lang, "Agent count cap", "Agent 数量上限"),
          draft.agent_count_cap,
          fn(value) { BotPolicyDraftAgentCountCap(value) },
          tr(model.lang, "whole number", "整数"),
          240.0,
        ),
        ui_field(
          tr(model.lang, "Session concurrency cap", "会话并发上限"),
          draft.agent_concurrency_cap,
          fn(value) { BotPolicyDraftAgentConcurrencyCap(value) },
          tr(model.lang, "whole number", "整数"),
          240.0,
        ),
        ui_field(
          tr(model.lang, "Software allowlist", "软件允许列表"),
          draft.allowlist,
          fn(value) { BotPolicyDraftAllowlist(value) },
          tr(
            model.lang,
            "comma-separated; blank allows any",
            "逗号分隔；留空允许任意",
          ),
          460.0,
        ),
      ],
      spacing=12.0,
      align=@style.CrossAlign::End,
    ).frame(width=bot_page_wide_row_width()),
    ui_muted_wrapped(
      tr(
        model.lang,
        "Off rejects new Agents. Ask files an owner Decision in Today → Approvals before creation. Auto creates inside these caps and the allowlist; every change is audited by the host.",
        "关闭：拒绝新建 Agent。询问：创建前在「今日 → 审批」生成所有者决策。自动：在这些上限和允许列表内创建。每次变更都由主机审计。",
      ),
      bot_page_wide_row_width(),
    ),
  ]
  if draft.notice != "" {
    fields.push(ui_muted_wrapped(draft.notice, bot_page_wide_row_width()))
  }
  if draft.error != "" {
    fields.push(
      @views.text(
        draft.error,
        width=bot_page_wide_row_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  }
  fields
}

///|
fn bot_agent_create_form(
  model : Model,
  bot : @contracts.BotRecord,
) -> Array[@moui.View[Msg]] {
  let draft = model.agent_draft
  let pending_for_bot = draft.pending_decision_id != "" &&
    draft.pending_decision_bot == bot.id
  let fields : Array[@moui.View[Msg]] = [
    ui_section(tr(model.lang, "Create Agent", "创建 Agent")),
    @views.row(
      [
        ui_field(
          tr(model.lang, "Name", "名称"),
          draft.name,
          fn(value) { AgentDraftName(value) },
          tr(model.lang, "e.g. Ada · coding", "例如：Ada · coding"),
          300.0,
        ),
        if bot.software_allowlist.is_empty() {
          ui_field(
            tr(model.lang, "Software", "软件"),
            draft.software,
            fn(value) { AgentDraftSoftware(value) },
            tr(model.lang, "software name", "软件名称"),
            300.0,
          )
        } else {
          ui_select_field(
            tr(model.lang, "Software", "软件"),
            agent_software_menu_items(bot, fn(value) {
              AgentDraftSoftware(value)
            }),
            draft.software,
            draft.software_picker_open,
            fn(open) { AgentDraftSoftwarePicker(open) },
            tr(model.lang, "Select software", "选择软件"),
            300.0,
          )
        },
        ui_field(
          tr(model.lang, "Specialty", "专长"),
          draft.specialty,
          fn(value) { AgentDraftSpecialty(value) },
          tr(model.lang, "optional", "可选"),
          260.0,
        ),
      ],
      spacing=12.0,
      align=@style.CrossAlign::End,
    ).frame(width=bot_page_wide_row_width()),
    @views.row(
      [
        @views.column(
          [
            ui_field_label(tr(model.lang, "Launch", "启动方式")),
            @views.row(
              [
                ui_choice_segment(
                  "ACP",
                  draft.launch_kind == @contracts.RUNTIME_LAUNCH_ACP,
                  AgentDraftLaunch(@contracts.RUNTIME_LAUNCH_ACP),
                ),
                ui_choice_segment(
                  tr(model.lang, "Command", "命令"),
                  draft.launch_kind == @contracts.RUNTIME_LAUNCH_COMMAND,
                  AgentDraftLaunch(@contracts.RUNTIME_LAUNCH_COMMAND),
                ),
              ],
              spacing=6.0,
              align=@style.CrossAlign::Center,
            ),
          ],
          spacing=5.0,
          align=@style.CrossAlign::Start,
        ),
        @views.spacer(weight=1.0),
        ui_primary(
          if draft.busy {
            tr(model.lang, "Creating...", "正在创建...")
          } else if pending_for_bot {
            tr(model.lang, "Create with approval", "凭批准创建")
          } else {
            tr(model.lang, "Create Agent", "创建 Agent")
          },
          BotAgentCreateSubmit,
        ),
      ],
      spacing=12.0,
      align=@style.CrossAlign::End,
    ).frame(width=bot_page_wide_row_width()),
  ]
  fields.push(
    @views.row(
      [
        ui_field(
          tr(model.lang, "Command", "命令"),
          draft.command,
          fn(value) { AgentDraftCommand(value) },
          if draft.launch_kind == @contracts.RUNTIME_LAUNCH_ACP {
            tr(
              model.lang,
              "optional ACP executable; blank uses Claude ACP",
              "可选 ACP 可执行文件；留空使用 Claude ACP",
            )
          } else {
            tr(model.lang, "runtime executable", "运行时可执行文件")
          },
          380.0,
        ),
        ui_field(
          tr(model.lang, "Arguments", "参数"),
          draft.args,
          fn(value) { AgentDraftArgs(value) },
          if draft.launch_kind == @contracts.RUNTIME_LAUNCH_ACP {
            tr(model.lang, "e.g. --profile acp", "例如：--profile acp")
          } else {
            tr(model.lang, "space-separated", "以空格分隔")
          },
          560.0,
        ),
      ],
      spacing=12.0,
      align=@style.CrossAlign::End,
    ).frame(width=bot_page_wide_row_width()),
  )
  if draft.launch_kind == @contracts.RUNTIME_LAUNCH_ACP {
    fields.push(
      ui_muted_wrapped(
        tr(
          model.lang,
          "An empty command launches @agentclientprotocol/claude-agent-acp@0.113.0. For DSH, set software to dsh and leave command/args blank to default to dsh --profile acp; enter an absolute node path if the host cannot resolve dsh on PATH.",
          "命令留空时启动 @agentclientprotocol/claude-agent-acp@0.113.0。使用 DSH 时，软件填 dsh，命令和参数可留空，将自动使用 dsh --profile acp；若主机在 PATH 中找不到 dsh，请改用 node 的绝对路径。",
        ),
        bot_page_wide_row_width(),
      ),
    )
  }
  if bot.software_allowlist.is_empty() {
    fields.push(
      ui_muted_wrapped(
        tr(
          model.lang,
          "This Bot projects no software allowlist. The host accepts the software name entered above; no agent id is typed.",
          "此 Bot 未投影软件允许列表。主机会接受上方输入的软件名称；无需输入 Agent ID。",
        ),
        bot_page_wide_row_width(),
      ),
    )
  }
  match bot.create_policy {
    @contracts.BOT_CREATE_POLICY_OFF =>
      fields.push(
        @views.text(
          tr(
            model.lang,
            "This Bot's create policy is off; the host will reject new Agents.",
            "此 Bot 的创建策略为关闭；主机会拒绝新的 Agent。",
          ),
          width=bot_page_wide_row_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_warning()),
      )
    @contracts.BOT_CREATE_POLICY_ASK =>
      fields.push(
        @views.text(
          tr(
            model.lang,
            "This Bot's create policy is ask. Pressing Create Agent files a pending owner Decision; approve it in Today → Approvals, then press Create Agent again. The host re-validates caps and allowlist before creating.",
            "此 Bot 的创建策略为询问。点击创建 Agent 会生成待处理的所有者决策；请在「今日 → 审批」中批准，然后再次点击创建 Agent。主机创建前会重新校验上限与允许列表。",
          ),
          width=bot_page_wide_row_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_warning()),
      )
    _ => ()
  }
  if pending_for_bot {
    fields.push(
      ui_meta(
        tr(model.lang, "Pending approval: ", "待批准决策：") +
        draft.pending_decision_id,
      ),
    )
  }
  if draft.message != "" {
    if pending_for_bot {
      fields.push(
        @views.text(
          draft.message,
          width=bot_page_wide_row_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 500))
        .foreground(ui_warning()),
      )
    } else {
      fields.push(ui_muted_wrapped(draft.message, bot_page_wide_row_width()))
    }
  } else if model.chat_error.has_prefix("bot.agent.") {
    fields.push(
      @views.text(
        model.chat_error,
        width=bot_page_wide_row_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  }
  fields
}

///|
fn bot_agents_tab(model : Model) -> @moui.View[Msg] {
  let bot_identity = active_bot_identity(model)
  let bot_record = bot_by_id(model.bots, bot_identity.id)
  let visible_agents : Array[@contracts.AgentRecord] = []
  for agent in model.bot_agents {
    if agent.state != @contracts.AGENT_LIFECYCLE_DELETED {
      visible_agents.push(agent)
    }
  }
  let rows : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.text(
          tr(model.lang, "Agents", "Agents"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(13.0, 620))
        .foreground(ui_text_color()),
        @views.spacer(weight=1.0),
        @views.text(bot_identity.name, align=@core.TextAlign::TextEnd)
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
        ui_ghost_small(
          tr(model.lang, "Refresh", "刷新"),
          SelectBotTab(BotAgents),
        ),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=bot_page_inner_width()),
  ]
  if !bot_agents_loaded_for(model, bot_identity.id) {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "Loading Agents from the host...",
          "正在从主机加载 Agent...",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else if visible_agents.is_empty() {
    let message = tr(
      model.lang,
      "No Agents for this Bot yet. Create one by name and software below.",
      "此 Bot 尚无 Agent。请在下方按名称和软件创建。",
    )
    rows.push(
      @views.text(
        message,
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    for agent in visible_agents {
      rows.push(bot_agent_row(model, agent))
    }
  }
  rows.push(ui_divider_soft())
  match bot_record {
    Some(record) => {
      for field in bot_policy_panel(model, record) {
        rows.push(field)
      }
      rows.push(ui_divider_soft())
      for field in bot_agent_create_form(model, record) {
        rows.push(field)
      }
    }
    None =>
      rows.push(
        @views.text(
          tr(
            model.lang,
            "Open a projected Bot before creating an Agent.",
            "请先打开一个已投影的 Bot，再创建 Agent。",
          ),
          width=bot_page_inner_width(),
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_warning()),
      )
  }
  rows.push(ui_divider_soft())
  rows.push(
    ui_advanced_control(
      model.lang,
      model.bot_agent_manage,
      SetBotAgentManage(!model.bot_agent_manage),
    ),
  )
  rows.push(
    @views.text(
      tr(
        model.lang,
        "Legacy session controls stay reachable; Chat owns the visible thread.",
        "旧会话控制仍可访问；可见线程由 Chat 承载。",
      ),
      width=bot_page_inner_width(),
      align=@core.TextAlign::TextStart,
      wrap=true,
    )
    .font(ui_font(12.0, 400))
    .foreground(ui_muted()),
  )
  if model.bot_agent_manage {
    rows.push(agents_page(model))
  }
  @views.container(
    @views.padding_edges(
      @views.scroll_view(
        @views.column(rows, spacing=10.0, align=@style.CrossAlign::Start).frame(
          width=bot_page_inner_width(),
        ),
        width=bot_page_scroll_width(),
        height=bot_agents_scroll_height(),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 303,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=true,
      ),
      top=20.0,
      right=4.0,
      bottom=20.0,
      left=20.0,
    ),
    width=ui_main_width.val,
    height=bot_body_height(),
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn bot_files_tab(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let files = bot_files_for(model, bot)
  let rows : Array[@moui.View[Msg]] = [
    @views.text(
      tr(model.lang, "Files", "文件"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(13.0, 620))
    .foreground(ui_text_color()),
  ]
  if files.is_empty() {
    rows.push(
      @views.text(
        tr(
          model.lang,
          "No artifacts mapped to this Bot yet.",
          "尚无映射到此 Bot 的产物。",
        ),
        width=bot_page_inner_width(),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    for file in files {
      rows.push(file)
      rows.push(ui_divider_soft())
    }
  }
  @views.container(
    @views.padding_edges(
      @views.scroll_view(
        @views.column(rows, spacing=10.0, align=@style.CrossAlign::Start).frame(
          width=bot_page_inner_width(),
        ),
        width=bot_page_scroll_width(),
        height=bot_tab_scroll_height(),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 304,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=true,
      ),
      top=16.0,
      right=4.0,
      bottom=16.0,
      left=20.0,
    ),
    width=ui_main_width.val,
    height=bot_body_height(),
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn bot_detail_body(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  match model.bot_tab {
    BotHome => bot_home(model, bot)
    BotChats => bot_chats_tab(model, bot)
    BotMemory => bot_memory_tab(model, bot)
    BotAgents => bot_agents_tab(model)
    BotFiles => bot_files_tab(model, bot)
  }
}

///|
fn bot_detail_page(model : Model) -> @moui.View[Msg] {
  let bot = active_bot_identity(model)
  let lang = model.lang
  let chats = bot_chats_for(model, bot)
  // The header counts what the home tab lists, so the two never disagree.
  let feed = work_bot_items(model, bot)
  let running = work_items_count(feed, Running)
  let needs = work_items_count(feed, NeedsYou)
  let planned = work_items_count(feed, Planned)
  let purpose = match bot_by_id(model.bots, bot.id) {
    Some(record) => bot_purpose_for(model, record)
    None => ""
  }
  let meta = tr(lang, "Running ", "进行中 ") +
    running.to_string() +
    tr(lang, " · needs you ", " · 等你 ") +
    needs.to_string() +
    tr(lang, " · ", " · ") +
    chats.length().to_string() +
    tr(lang, " Chats", " 个对话")
  // The state tag says what the Bot is doing, not a lifecycle word.
  let (state, state_tone) = if running > 0 {
    (tr(lang, "Running", "进行中"), ui_info())
  } else if needs > 0 {
    (tr(lang, "Needs you", "等你处理"), ui_warning())
  } else {
    (tr(lang, "Idle", "空闲"), ui_muted())
  }
  let header = @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.container(
            @views.text(
              bot_initial(bot.name),
              align=@core.TextAlign::TextCenter,
            )
            .font(ui_font(15.0, 650))
            .foreground(ui_on_ink()),
            width=38.0,
            height=38.0,
            background=ui_ink(),
            corner_radius=19.0,
            padding=0.0,
          ),
          @views.column(
            [
              @views.row(
                [
                  @views.text(
                    ui_truncate(bot.name, 300.0, 21.0),
                    width=300.0,
                    align=@core.TextAlign::TextStart,
                    wrap=false,
                  )
                  .font(ui_font(21.0, 660))
                  .foreground(ui_text_color()),
                  work_tag(state, state_tone),
                ],
                spacing=10.0,
                align=@style.CrossAlign::Center,
              ).frame(width=520.0),
              @views.text(
                ui_truncate(
                  if purpose == "" {
                    tr(
                      lang,
                      "No purpose written yet. Say in one line what this Bot is for.",
                      "还没有写职责。用一句话说明这个 Bot 做什么。",
                    )
                  } else {
                    purpose
                  },
                  620.0,
                  13.0,
                ),
                width=620.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(13.0, 400))
              .foreground(if purpose == "" { ui_muted() } else { ui_text_color() }),
              @views.text(meta, align=@core.TextAlign::TextStart, wrap=false)
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Start,
          ),
          @views.spacer(weight=1.0),
          @views.row(
            {
              let actions : Array[@moui.View[Msg]] = []
              match bot_open_chat_msg(model, bot) {
                Some(msg) =>
                  actions.push(
                    ui_ghost(
                      tr(model.lang, "Open current Chat", "打开当前对话"),
                      msg,
                    ),
                  )
                None => ()
              }
              actions.push(
                ui_primary(tr(model.lang, "New Chat", "新对话"), NewChat),
              )
              actions
            },
            spacing=6.0,
            align=@style.CrossAlign::Center,
          ),
        ],
        spacing=13.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_header_width()),
      top=17.0,
      right=22.0,
      bottom=14.0,
      left=22.0,
    ),
    height=bot_header_height(),
    background=clear_color(),
    padding=0.0,
  )
  let memory = bot_memory_for(model, bot)
  let memory_count = if memory.loaded && memory.error == "" && !bot.is_fallback {
    bot_memory_entries(memory.content).length().to_string()
  } else {
    ""
  }
  let tabs = @views.container(
    @views.padding_edges(
      @views.row(
        [
          bot_tab(model, BotHome, (running + needs + planned).to_string()),
          bot_tab(model, BotChats, chats.length().to_string()),
          bot_tab(model, BotMemory, memory_count),
          bot_tab(
            model,
            BotAgents,
            if model.bot_agents_loaded && model.bot_agents_bot == bot.id {
              model.bot_agents.length().to_string()
            } else {
              ""
            },
          ),
          bot_tab(model, BotFiles, ""),
          @views.spacer(weight=1.0),
        ],
        spacing=20.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_header_width()),
      top=0.0,
      right=22.0,
      bottom=0.0,
      left=22.0,
    ),
    height=32.0,
    background=clear_color(),
    padding=0.0,
  )
  @views.container(
    @views.column(
      [header, tabs, ui_divider_soft(), bot_detail_body(model, bot)],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ).frame(width=ui_main_width.val, height=ui_scroll_height.val),
    width=ui_main_width.val,
    height=ui_scroll_height.val,
    background=ui_canvas(),
    padding=0.0,
  )
}

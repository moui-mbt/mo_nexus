///|
/// A Bot's home (`docs/wireframes/bot-home.html`, slice W2). The work column
/// lists the Bot's work, newest first in the order 需要你 → 进行中 → 已计划 →
/// 已关闭, then says where the Bot stands: Projects, Teams and automations.
/// The rail answers "what is it doing now" and keeps its purpose; the id and
/// the launch setup sit under 高级.

///|
/// Width of the work column beside the rail.
fn bot_home_column_width() -> Double {
  (ui_main_width.val - work_rail_width() - 1.0).max(0.0)
}

///|
fn bot_home(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  // A Task's detail keeps the wide pane it was written for: open one and the
  // feed narrows to make room.
  let column = if model.bot_work_open != "" { 430.0 } else {
    bot_home_column_width()
  }
  let right = if model.bot_work_open != "" {
    bot_detail_pane(model, bot)
  } else {
    bot_home_rail(model, bot)
  }
  @views.row(
    [bot_home_pane(model, bot, column), ui_vertical_rule(bot_body_height()), right],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  ).frame(width=ui_main_width.val, height=bot_body_height())
}

///|
/// The scrolling work column.
fn bot_home_pane(
  model : Model,
  bot : BotIdentity,
  width : Double,
) -> @moui.View[Msg] {
  let inner = (width - 40.0).max(0.0)
  let content : Array[@moui.View[Msg]] = []
  for view in work_feed(model, work_bot_items(model, bot), inner, false, SelectPage(Tasks)) {
    content.push(view)
  }
  content.push(ui_divider_soft())
  for view in bot_context_views(model, bot, inner) {
    content.push(view)
  }
  @views.padding_edges(
    @views.scroll_view(
      @views.column(content, spacing=0.0, align=@style.CrossAlign::Start)
      .frame(width=inner),
      // The scroll view adds a gutter for its indicator; it is counted here
      // so the column ends exactly where the rule is.
      width=inner + work_scroll_gutter(),
      height=bot_item_scroll_height(),
      request=@core.ScrollRequest::new(
        id=model.scroll_epoch + 310,
        offset=@core.Point::new(x=0.0, y=0.0),
      ),
      shows_indicator=true,
    ),
    top=16.0,
    right=4.0,
    bottom=12.0,
    left=20.0,
  )
}

///|
/// Gutter a scroll view with an indicator adds on the right of its content.
fn work_scroll_gutter() -> Double {
  16.0
}

///|
/// A section of the context list: its label, a hairline, then its lines.
fn bot_context_section(
  label : String,
  lines : Array[@moui.View[Msg]],
) -> Array[@moui.View[Msg]] {
  let out : Array[@moui.View[Msg]] = [
    @views.padding_edges(
      work_block_label(label),
      top=14.0,
      right=16.0,
      bottom=6.0,
      left=16.0,
    ),
    ui_divider_soft(),
  ]
  for line in lines {
    out.push(line)
  }
  out
}

///|
/// One line of a context list, or a row with a trailing action.
fn bot_context_line(
  parts : Array[@moui.View[Msg]],
  action : @moui.View[Msg]?,
  width : Double,
) -> @moui.View[Msg] {
  let items : Array[@moui.View[Msg]] = []
  for part in parts {
    items.push(part)
  }
  items.push(@views.spacer(weight=1.0))
  match action {
    Some(view) => items.push(view)
    None => ()
  }
  @views.padding_edges(
    @views.row(items, spacing=8.0, align=@style.CrossAlign::Center)
    .frame(width~),
    top=8.0,
    right=16.0,
    bottom=8.0,
    left=16.0,
  )
}

///|
fn bot_context_text(value : String, width : Double, strong : Bool) -> @moui.View[Msg] {
  let text_width = ((width - 150.0) / 2.0).max(80.0)
  @views.text(
    ui_truncate(value, text_width - 8.0, 12.0),
    width=text_width,
    align=@core.TextAlign::TextStart,
    wrap=false,
  )
  .font(ui_font(12.0, if strong { 500 } else { 400 }))
  .foreground(if strong { ui_text_color() } else { ui_muted() })
}

///|
fn bot_context_note(value : String, width : Double) -> @moui.View[Msg] {
  @views.padding_edges(
    work_line(value, (width - 32.0).max(80.0)),
    top=8.0,
    right=16.0,
    bottom=8.0,
    left=16.0,
  )
}

///|
/// Projects with their membership action. Membership is the host's active
/// relation; a Chat never implies it.
fn bot_project_lines(
  model : Model,
  bot : BotIdentity,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let lines : Array[@moui.View[Msg]] = []
  if bot.is_fallback || bot.id == "" {
    lines.push(
      bot_context_note(
        tr(lang, "Projects are managed per Bot. Open a Bot to manage its membership.", "项目成员关系按 Bot 管理。打开一个 Bot 后可以管理。"),
        width,
      ),
    )
  } else if !model.project.projects_loaded ||
    !model.project_memberships_loaded {
    lines.push(
      bot_context_note(
        tr(
          lang,
          "Loading Projects and membership from the host...",
          "正在从主机加载项目与成员关系...",
        ),
        width,
      ),
    )
  } else if model.project.projects.is_empty() {
    lines.push(
      bot_context_note(
        tr(
          lang,
          "No Project yet. Create one under Manage, then add this Bot to it.",
          "还没有项目。在「管理」里新建一个项目，再把这个 Bot 加进去。",
        ),
        width,
      ),
    )
  } else {
    for project in model.project.projects {
      let is_member = project_membership_active(model, project.id, bot.id)
      let mut chat_count = 0
      for chat in model.chats {
        if chat.project_id == project.id &&
          (chat.bot_id == bot.id || chat.participants.contains(bot.id)) {
          chat_count = chat_count + 1
        }
      }
      let parts : Array[@moui.View[Msg]] = [
        bot_context_text(project_name(project), width, true),
      ]
      if is_member {
        parts.push(
          bot_context_text(
            chat_count.to_string() + tr(lang, " Chats", " 个对话"),
            width,
            false,
          ),
        )
      }
      let action = if is_member {
        ui_ghost_small(
          tr(lang, "Remove", "移除"),
          RemoveProjectMembership(project.id, bot.id),
        )
      } else {
        ui_ghost_small(
          tr(lang, "Add", "添加"),
          AddProjectMembership(project.id, bot.id),
        )
      }
      lines.push(bot_context_line(parts, Some(action), width))
    }
  }
  if model.project_membership_message != "" {
    lines.push(bot_context_note(model.project_membership_message, width))
  }
  lines
}

///|
fn bot_team_lines(
  model : Model,
  bot : BotIdentity,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let lines : Array[@moui.View[Msg]] = []
  if bot.is_fallback || bot.id == "" {
    lines.push(
      bot_context_note(
        tr(
          lang,
          "Teams are managed per Bot. Open a Bot to see its Teams.",
          "团队按 Bot 管理。打开一个 Bot 后可以看到它的团队。",
        ),
        width,
      ),
    )
  } else if !model.team.teams_loaded {
    lines.push(bot_context_note(tr(lang, "Loading Teams...", "正在加载团队..."), width))
  } else {
    let teams = teams_for_bot(model.team.teams, bot.id)
    if teams.is_empty() {
      lines.push(
        bot_context_note(
          tr(lang, "This Bot is not in a Team yet.", "这个 Bot 还没有加入团队。"),
          width,
        ),
      )
    }
    for team in teams {
      let role = if team.lead_bot_id == bot.id {
        tr(lang, "Lead", "负责人")
      } else {
        tr(lang, "Worker", "执行 Bot")
      }
      lines.push(
        bot_context_line(
          [
            bot_context_text(team.name, width, true),
            bot_context_text(role, width, false),
          ],
          Some(
            ui_ghost_small(
              tr(lang, "Open", "打开"),
              TeamOpenNow(team.id, TeamWorkReview, false, ""),
            ),
          ),
          width,
        ),
      )
    }
  }
  lines
}

///|
fn bot_automation_row(
  model : Model,
  automation : BotAutomation,
  width : Double,
) -> @moui.View[Msg] {
  let inner = (width - 32.0).max(80.0)
  let title_width = (inner - 78.0).max(80.0)
  let rows : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.text(
          ui_truncate(automation.title, title_width - 8.0, 12.0),
          width=title_width,
          align=@core.TextAlign::TextStart,
          wrap=false,
        )
        .font(ui_font(12.0, 500))
        .foreground(ui_text_color()),
        @views.spacer(weight=1.0),
        ui_tag_toned(
          status_label_in(automation.state, model.lang),
          status_tone(automation.state),
        ),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    )
    .frame(width=inner),
  ]
  let cadence = automation.cadence.trim().to_owned()
  let hint = automation.hint.trim().to_owned()
  let subtitle = if cadence == "" {
    hint
  } else if hint == "" {
    cadence
  } else {
    cadence + " · " + hint
  }
  if subtitle != "" {
    rows.push(work_line(subtitle, inner))
  }
  @views.padding_edges(
    @views.column(rows, spacing=3.0, align=@style.CrossAlign::Start),
    top=7.0,
    right=16.0,
    bottom=8.0,
    left=16.0,
  )
}

///|
fn bot_automation_lines(
  model : Model,
  bot : BotIdentity,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let lines : Array[@moui.View[Msg]] = []
  if bot.is_fallback || bot.id == "" {
    if model.triggers_error != "" {
      lines.push(
        bot_context_note(
          trigger_load_error_text(lang, model.triggers_error),
          width,
        ),
      )
    } else if model.triggers_loaded {
      lines.push(
        bot_context_note(
          tr(
            lang,
            "Open a Bot to see its automations.",
            "打开一个 Bot 查看它的自动化。",
          ),
          width,
        ),
      )
    } else {
      lines.push(
        bot_context_note(
          tr(
            lang,
            "No automation yet. One appears here once the host projects it.",
            "还没有自动化。主机有了之后会显示在这里。",
          ),
          width,
        ),
      )
    }
    return lines
  }
  if !model.triggers_loaded {
    lines.push(
      bot_context_note(
        if model.triggers_error != "" {
          trigger_load_error_text(lang, model.triggers_error)
        } else {
          tr(
            lang,
            "Loading automations from the host...",
            "正在从主机加载自动化...",
          )
        },
        width,
      ),
    )
    return lines
  }
  if model.triggers_error != "" {
    lines.push(
      bot_context_note(
        trigger_load_error_text(lang, model.triggers_error),
        width,
      ),
    )
    if trigger_load_error_disabled(model.triggers_error) {
      return lines
    }
  }
  if model.triggers.is_empty() {
    lines.push(
      bot_context_note(
        tr(lang, "No automation for this Bot yet.", "这个 Bot 还没有自动化。"),
        width,
      ),
    )
    return lines
  }
  if !bot_agents_loaded_for(model, bot.id) {
    lines.push(
      bot_context_note(
        tr(
          lang,
          "Loading this Bot's Agents to match its automations...",
          "正在加载这个 Bot 的智能体以匹配自动化...",
        ),
        width,
      ),
    )
    return lines
  }
  let automations = bot_automations_for(model, bot)
  if automations.is_empty() {
    lines.push(
      bot_context_note(
        tr(lang, "No automation for this Bot yet.", "这个 Bot 还没有自动化。"),
        width,
      ),
    )
    return lines
  }
  for automation in automations {
    lines.push(bot_automation_row(model, automation, width))
  }
  lines
}

///|
/// Where the Bot stands, and the way to the Manage page.
fn bot_context_views(
  model : Model,
  bot : BotIdentity,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let out : Array[@moui.View[Msg]] = []
  let sections = [
    (tr(model.lang, "Projects", "项目"), bot_project_lines(model, bot, width)),
    (tr(model.lang, "Teams", "团队"), bot_team_lines(model, bot, width)),
    (
      tr(model.lang, "Automations", "自动化"),
      bot_automation_lines(model, bot, width),
    ),
  ]
  for section in sections {
    let (label, lines) = section
    for view in bot_context_section(label, lines) {
      out.push(view)
    }
  }
  out.push(
    @views.padding_edges(
      @views.row(
        [
          ui_ghost(
            tr(model.lang, "Open Manage", "打开管理"),
            SelectManageTab(ManageProjects),
          ),
          @views.spacer(weight=1.0),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ),
      top=8.0,
      right=16.0,
      bottom=12.0,
      left=16.0,
    ),
  )
  out
}

///|
/// The recent-output projection for the Bot this rail is showing. A fallback
/// Bot has no host projection, so it states an empty list; a Bot whose answer
/// has not arrived yet shows the loading state instead of another Bot's rows.
fn bot_outputs_for(model : Model, bot : BotIdentity) -> BotOutputsState {
  if bot.is_fallback || bot.id == "" {
    return bot_outputs_without_host(bot.id)
  }
  if model.bot_outputs.bot_id == bot.id {
    return model.bot_outputs
  }
  BotOutputsState::new()
}

///|
/// One saved output in the Bot rail: file name and save time. A click routes
/// to the Chat that produced it and opens the creation desk on it.
fn bot_output_row(
  model : Model,
  artifact : @contracts.ArtifactRecord,
  width : Double,
  bot_id : String,
) -> @moui.View[Msg] {
  let hover_key = "bot-output:" + bot_id + ":" + artifact.id
  let hovered = model.hover_row == hover_key
  let title = if artifact.title == "" {
    @contracts.artifact_title_from_task("")
  } else {
    artifact.title
  }
  let meta = compact_time(artifact.created_at)
  let text_width = (width - 24.0).max(48.0)
  let lines : Array[@moui.View[Msg]] = [
    @views.text(
      ui_truncate(title, text_width - 8.0, 12.0),
      width=text_width,
      align=@core.TextAlign::TextStart,
      wrap=false,
    )
    .font(ui_font(12.0, 500))
    .foreground(ui_text_color()),
  ]
  if meta != "" {
    lines.push(
      @views.text(
        ui_truncate(meta, text_width - 8.0, 12.0),
        width=text_width,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.lucide_icon("file-text", size=12.0, color=ui_dim()),
          @views.column(lines, spacing=2.0, align=@style.CrossAlign::Start),
          @views.spacer(weight=1.0),
        ],
        spacing=9.0,
        align=@style.CrossAlign::Center,
      ).frame(width=width),
      top=7.0,
      right=8.0,
      bottom=7.0,
      left=0.0,
    ),
    height=42.0,
    background=if hovered { ui_hover() } else { clear_color() },
    padding=0.0,
  )
  .on_tap(OpenOutput(artifact.task_id))
  .on_hover(fn(over) { HoverRow(hover_key, over) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(title)
}

///|
/// The rail: what the Bot is doing now, what it is for, its shared memory, its
/// recent saved outputs, and — under 高级 — how it is launched.
fn bot_home_rail(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let lang = model.lang
  let inner = work_rail_width() - 40.0
  let items = work_bot_items(model, bot)
  let content : Array[@moui.View[Msg]] = [
    @views.padding_edges(
      work_block_label(tr(lang, "Now", "现在")),
      top=20.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  ]
  let running = work_items_in_group(items, Running)
  if running.is_empty() {
    content.push(work_line(tr(lang, "Nothing is running.", "现在没有在跑的活。"), inner))
  } else {
    let now = running[0]
    content.push(
      @views.text(
        ui_truncate(now.title, inner - 8.0, 13.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(13.0, 600))
      .foreground(ui_text_color()),
    )
    content.push(
      work_line(
        now.tag +
          (if now.detail != "" { " · " + now.detail } else { "" }),
        inner,
      ),
    )
  }
  let gap = @views.container(
    @views.empty(),
    width=inner,
    height=20.0,
    background=clear_color(),
    padding=0.0,
  )
  content.push(gap)
  content.push(
    @views.padding_edges(
      work_block_label(tr(lang, "Purpose", "职责")),
      top=0.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  )
  let purpose = bot_purpose_for(
    model,
    match bot_by_id(model.bots, bot.id) {
      Some(record) => record
      None => @contracts.BotRecord::new(
        id=bot.id,
        org_id="",
        name=bot.name,
        created_at="",
      )
    },
  )
  content.push(
    work_line(
      if purpose == "" {
        tr(
          lang,
          "Not written yet. Give its Agent a one-line job.",
          "还没有写。给它的 Agent 写一句职责。",
        )
      } else {
        purpose
      },
      inner,
    ),
  )
  content.push(
    @views.padding_edges(
      ui_ghost_small(
        tr(lang, "View Agents", "查看智能体"),
        SelectBotTab(BotAgents),
      ),
      top=8.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
    ),
  )
  content.push(gap)
  for view in bot_memory_rail_views(model, bot, inner) {
    content.push(view)
  }
  content.push(
    @views.container(
      @views.empty(),
      width=inner,
      height=20.0,
      background=clear_color(),
      padding=0.0,
    ),
  )
  let outputs = bot_outputs_for(model, bot)
  let recent_header : Array[@moui.View[Msg]] = [
    work_block_label(tr(lang, "Recent outputs", "最近的产出")),
  ]
  if outputs.loaded && outputs.error == "" {
    recent_header.push(
      @views.text(
        outputs.outputs.length().to_string(),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_muted()),
    )
  }
  content.push(
    @views.padding_edges(
      @views.row(recent_header, spacing=8.0, align=@style.CrossAlign::Center),
      top=0.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  )
  if outputs.error != "" {
    content.push(
      @views.text(
        ui_truncate(outputs.error, inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  } else if !outputs.loaded {
    content.push(
      work_line(
        tr(lang, "Loading recent outputs...", "正在加载最近的产出..."),
        inner,
      ),
    )
  } else if outputs.outputs.is_empty() {
    content.push(
      work_line(
        tr(lang, "No saved outputs yet.", "还没有保存的产出。"),
        inner,
      ),
    )
  } else {
    for artifact in outputs.outputs {
      content.push(bot_output_row(model, artifact, inner, bot.id))
    }
  }
  content.push(gap)
  content.push(
    @views.padding_edges(
      work_block_label(tr(lang, "Advanced", "高级")),
      top=0.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  )
  let software = match model.bot_agents {
    [agent, ..] =>
      agent.runtime_binding.software_id +
      (if agent.runtime_binding.launch_kind == "" {
        ""
      } else {
        " · " + agent.runtime_binding.launch_kind
      })
    [] => ""
  }
  content.push(
    work_fact(
      tr(lang, "Runs on", "执行设置"),
      tr(lang, "This computer", "本机") +
        (if software == "" { "" } else { " · " + software }),
      inner,
    ),
  )
  content.push(work_fact("Bot ID", bot.id, inner))
  @views.padding_edges(
    @views.scroll_view(
      @views.column(content, spacing=0.0, align=@style.CrossAlign::Start)
      .frame(width=inner),
      width=inner + work_scroll_gutter(),
      height=bot_item_scroll_height(),
      request=@core.ScrollRequest::new(
        id=model.scroll_epoch + 311,
        offset=@core.Point::new(x=0.0, y=0.0),
      ),
      shows_indicator=true,
    ),
    top=16.0,
    right=4.0,
    bottom=12.0,
    left=20.0,
  )
}

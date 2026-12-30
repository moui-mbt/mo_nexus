///|
/// 今日 (`docs/wireframes/today.html`, slice W3), the startup page. One feed
/// over every Bot — 需要你 first, then 进行中, 已计划, 已关闭, newest first —
/// and a rail that tells each Bot's state. The title has no date: the window
/// has no local clock, and a frozen date would lie.

///|
fn today_header_height() -> Double {
  104.0
}

///|
fn today_body_height() -> Double {
  (ui_scroll_height.val - today_header_height() - 1.0).max(0.0)
}

///|
fn today_scroll_height() -> Double {
  (today_body_height() - 28.0).max(0.0)
}

///|
/// The Bots the page speaks for: the host's Bot list, or the one identity the
/// window can honestly name when no Bot projection has loaded yet.
fn today_bot_list(model : Model) -> Array[BotIdentity] {
  let rows : Array[BotIdentity] = []
  if !model.bots.is_empty() {
    for record in model.bots {
      rows.push(bot_identity_for(model, record))
    }
  } else {
    let active = active_bot_identity(model)
    if active.id != "" || model.agent.session is Some(_) {
      rows.push(active)
    }
  }
  rows
}

///|
fn today_bot_count(lang : Lang, count : Int) -> String {
  match lang {
    Chinese => count.to_string() + " 个 Bot"
    English => count.to_string() + (if count == 1 { " Bot" } else { " Bots" })
  }
}

///|
fn today_page(model : Model) -> @moui.View[Msg] {
  @views.container(
    @views.column(
      [today_header(model), ui_divider_soft(), today_body(model)],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ).frame(width=ui_main_width.val, height=ui_scroll_height.val),
    width=ui_main_width.val,
    height=ui_scroll_height.val,
    background=ui_canvas(),
    padding=0.0,
  )
}

///|
/// The title, a live summary (the window has no clock for a date), and the
/// one action that changes the page: create a Bot.
fn today_header(model : Model) -> @moui.View[Msg] {
  let lang = model.lang
  let bots = today_bot_list(model)
  let feed = work_today_items(model)
  let needs = work_items_count(feed, NeedsYou)
  let running = work_items_count(feed, Running)
  let summary = if bots.is_empty() {
    tr(
      lang,
      "No Bots yet. Create one to start.",
      "还没有 Bot。先建一个开始。",
    )
  } else {
    tr(lang, "Needs you ", "等你 ") +
    needs.to_string() +
    tr(lang, " · Running ", " · 进行中 ") +
    running.to_string() +
    tr(lang, " · ", " · ") +
    today_bot_count(lang, bots.length())
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.column(
            [
              @views.text(
                tr(lang, "Today", "今日"),
                align=@core.TextAlign::TextStart,
              )
              .font(ui_font(21.0, 660))
              .foreground(ui_text_color()),
              @views.text(
                ui_truncate(summary, 620.0, 13.0),
                width=620.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(13.0, 400))
              .foreground(
                if bots.is_empty() { ui_muted() } else { ui_text_color() },
              ),
              @views.text(
                tr(
                  lang,
                  "Every Bot's work, newest first.",
                  "所有 Bot 的活，最新的在上面。",
                ),
                width=620.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Start,
          ),
          @views.spacer(weight=1.0),
          ui_primary(tr(lang, "New Bot", "新建 Bot"), BotSetupOpen),
        ],
        spacing=13.0,
        align=@style.CrossAlign::Center,
      ).frame(width=bot_header_width()),
      top=17.0,
      right=22.0,
      bottom=14.0,
      left=22.0,
    ),
    height=today_header_height(),
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn today_body(model : Model) -> @moui.View[Msg] {
  @views.row(
    [
      today_work_pane(model, bot_home_column_width()),
      ui_vertical_rule(today_body_height()),
      today_rail(model),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  ).frame(width=ui_main_width.val, height=today_body_height())
}

///|
/// The scrolling work column: every Bot's work, with each row naming its Bot.
fn today_work_pane(model : Model, width : Double) -> @moui.View[Msg] {
  let inner = (width - 40.0).max(0.0)
  let content : Array[@moui.View[Msg]] = []
  for view in work_feed(
    model,
    work_today_items(model),
    inner,
    true,
    SelectPage(Tasks),
  ) {
    content.push(view)
  }
  @views.padding_edges(
    @views.scroll_view(
      @views.column(content, spacing=0.0, align=@style.CrossAlign::Start)
      .frame(width=inner),
      // The scroll view adds a gutter for its indicator; it is counted here
      // so the column ends exactly where the rule is.
      width=inner + work_scroll_gutter(),
      height=today_scroll_height(),
      request=@core.ScrollRequest::new(
        id=model.scroll_epoch + 320,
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
/// The rail: every Bot and what it is doing. A row opens that Bot's home.
fn today_rail(model : Model) -> @moui.View[Msg] {
  let lang = model.lang
  let inner = (work_rail_width() - 40.0).max(0.0)
  let bots = today_bot_list(model)
  let content : Array[@moui.View[Msg]] = [
    @views.padding_edges(
      @views.row(
        [
          work_block_label(tr(lang, "Bots", "Bot")),
          @views.text(
            bots.length().to_string(),
            align=@core.TextAlign::TextStart,
          )
          .font(ui_font(12.0, 500))
          .foreground(ui_muted()),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ),
      top=20.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  ]
  if bots.is_empty() {
    content.push(work_line(tr(lang, "No Bot yet.", "还没有 Bot。"), inner))
    content.push(
      @views.padding_edges(
        ui_primary(tr(lang, "New Bot", "新建 Bot"), BotSetupOpen),
        top=10.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
      ),
    )
  }
  for identity in bots {
    content.push(today_bot_row(model, identity, inner))
  }
  let recent_header : Array[@moui.View[Msg]] = [
    work_block_label(tr(lang, "Recent outputs", "最近的产出")),
  ]
  if model.task.recent_outputs_loaded && model.task.recent_outputs_error == "" {
    recent_header.push(
      @views.text(
        model.task.recent_outputs.length().to_string(),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_muted()),
    )
  }
  content.push(
    @views.padding_edges(
      @views.row(recent_header, spacing=8.0, align=@style.CrossAlign::Center),
      top=18.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  )
  if model.task.recent_outputs_error != "" {
    content.push(
      @views.text(
        ui_truncate(model.task.recent_outputs_error, inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  } else if !model.task.recent_outputs_loaded {
    content.push(
      work_line(
        tr(lang, "Loading recent outputs...", "正在加载最近的产出..."),
        inner,
      ),
    )
  } else if model.task.recent_outputs.is_empty() {
    content.push(
      work_line(
        tr(lang, "No saved outputs yet.", "还没有保存的产出。"),
        inner,
      ),
    )
  } else {
    for artifact in model.task.recent_outputs {
      content.push(today_output_row(model, artifact, inner))
    }
  }
  @views.padding_edges(
    @views.scroll_view(
      @views.column(content, spacing=0.0, align=@style.CrossAlign::Start)
      .frame(width=inner),
      width=inner + work_scroll_gutter(),
      height=today_scroll_height(),
      request=@core.ScrollRequest::new(
        id=model.scroll_epoch + 321,
        offset=@core.Point::new(x=0.0, y=0.0),
      ),
      shows_indicator=true,
    ),
    top=0.0,
    right=4.0,
    bottom=12.0,
    left=20.0,
  )
}

///|
/// One Bot in the rail: its name and its state, with the dot the state's tone.
fn today_bot_row(
  model : Model,
  identity : BotIdentity,
  width : Double,
) -> @moui.View[Msg] {
  let hover_key = "today:" + identity.id
  let hovered = model.hover_row == hover_key
  let (status, tone) = if identity.is_fallback {
    (tr(model.lang, "Idle", "空闲"), link_tone(model.host.link))
  } else {
    bot_activity(model, identity)
  }
  let text_width = (width - 24.0).max(48.0)
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          ui_dot(tone),
          @views.column(
            [
              @views.text(
                ui_truncate(identity.name, text_width - 8.0, 12.0),
                width=text_width,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 500))
              .foreground(ui_text_color()),
              @views.text(
                ui_truncate(status, text_width - 8.0, 12.0),
                width=text_width,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=2.0,
            align=@style.CrossAlign::Start,
          ),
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
  .on_tap(OpenBotDetail(identity.id))
  .on_hover(fn(over) { HoverRow(hover_key, over) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(identity.name)
}

///|
/// Who made one saved output and when, for its rail row. A Bot name comes
/// only from the loaded Bot list; when the Bot is not loaded the row names
/// just the time rather than guessing a name.
fn today_output_meta(model : Model, artifact : @contracts.ArtifactRecord) -> String {
  let task = task_by_id(model.task.tasks, artifact.task_id)
  let bot_id = match task {
    Some(record) =>
      match chat_by_id(model.chats, record.chat_id) {
        Some(chat) => chat.bot_id
        None => record.assignee_bot_id
      }
    None => ""
  }
  let parts : Array[String] = []
  let bot = work_bot_name(model, bot_id)
  if bot != "" {
    parts.push(bot)
  }
  let when = compact_time(artifact.created_at)
  if when != "" {
    parts.push(when)
  }
  parts.join(" · ")
}

///|
/// One saved output in the rail: its file name, its Bot and time. A click
/// routes to the Chat that produced it and opens the creation desk on it.
fn today_output_row(
  model : Model,
  artifact : @contracts.ArtifactRecord,
  width : Double,
) -> @moui.View[Msg] {
  let hover_key = "today-output:" + artifact.id
  let hovered = model.hover_row == hover_key
  let title = if artifact.title == "" {
    @contracts.artifact_title_from_task("")
  } else {
    artifact.title
  }
  let meta = today_output_meta(model, artifact)
  let text_width = (width - 24.0).max(48.0)
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.lucide_icon("file-text", size=12.0, color=ui_dim()),
          @views.column(
            [
              @views.text(
                ui_truncate(title, text_width - 8.0, 12.0),
                width=text_width,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 500))
              .foreground(ui_text_color()),
              @views.text(
                ui_truncate(meta, text_width - 8.0, 12.0),
                width=text_width,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
            ],
            spacing=2.0,
            align=@style.CrossAlign::Start,
          ),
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

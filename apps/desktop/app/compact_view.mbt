///|
/// Compact is the frozen MoChat-style work surface. Classic is the startup
/// default; Compact keeps the same Model, RPC, event log and floating
/// workspace, but paints them with MoChat density: a 76pt utility rail, a
/// 336pt conversation column and one edge-to-edge chat pane. No second state
/// store exists here; every row reads the existing host projections.

///|
let mc_rail_width : Double = 76.0

///|
let mc_list_width : Double = 336.0

///|
let mc_header_height : Double = 64.0

///|
let mc_list_header_height : Double = 64.0

///|
let mc_row_height : Double = 68.0

///|
let mc_detail_width : Double = 292.0

///|
let mc_window_width : Ref[Double] = Ref(1280.0)

///|
let mc_window_height : Ref[Double] = Ref(800.0)

///|
let mc_main_width : Ref[Double] = Ref(867.0)

///|
let mc_conversation_width : Ref[Double] = Ref(867.0)

///|
let mc_detail_visible : Ref[Bool] = Ref(false)

///|
fn mc_apply_shell(
  width : Double,
  height : Double,
  detail_open : Bool,
) -> Unit {
  let window_width = width.max(960.0)
  let window_height = height.max(640.0)
  let main_width = (window_width - mc_rail_width - mc_list_width - 1.0).max(
    420.0,
  )
  let show_detail = detail_open && window_width >= 1180.0
  let detail_extra = if show_detail { mc_detail_width + 1.0 } else { 0.0 }
  mc_window_width.val = window_width
  mc_window_height.val = window_height
  mc_main_width.val = main_width
  mc_conversation_width.val = (main_width - detail_extra).max(420.0)
  mc_detail_visible.val = show_detail
  // Floating-workspace geometry and the shared shell widgets still read the
  // classic viewport cells. Keep them in sync with the compact window.
  ui_window_width.val = window_width
  ui_window_height.val = window_height
}

///|
pub fn compact_view(
  model : Model,
  environment : @core.ViewEnvironment,
) -> @moui.View[Msg] {
  let viewport = environment.viewport_size()
  mc_apply_shell(
    viewport.width,
    viewport.height,
    model.compact_detail_open,
  )
  apply_ui_theme(model.theme_mode, Compact)
  let content = match model.page {
    Workroom => mc_workroom_region(model)
    _ => mc_full_page(model)
  }
  let columns = if model.page == Workroom {
    [
      mc_rail(model),
      mc_chat_list(model),
      mc_vline(mc_window_height.val),
      content,
    ]
  } else {
    [mc_rail(model), mc_vline(mc_window_height.val), content]
  }
  let shell = @views.row(
    columns,
    spacing=0.0,
    align=@style.CrossAlign::Start,
  )
  let framed = @views.container(
    shell,
    width=mc_window_width.val,
    height=mc_window_height.val,
    background=ui_frame(),
    padding=0.0,
  ).theme(app_theme())
  float_window_layer(model, framed)
}

///|
fn mc_vline(height : Double) -> @moui.View[Msg] {
  @views.container(
    @views.empty(),
    width=1.0,
    height~,
    background=ui_border_soft(),
    padding=0.0,
  )
}

///|
fn mc_hline(width : Double) -> @moui.View[Msg] {
  @views.container(
    @views.empty(),
    width~,
    height=1.0,
    background=ui_border_soft(),
    padding=0.0,
  )
}

///|
fn mc_rail(model : Model) -> @moui.View[Msg] {
  let needs = inbox_needs_count(model)
  let today_needs = work_items_count(work_today_items(model), NeedsYou)
  let items : Array[@moui.View[Msg]] = [
    mc_rail_profile(model),
    @views.spacer(min_length=18.0, weight=0.0),
    mc_rail_nav(
      model,
      "sun",
      tr(model.lang, "Today", "今日"),
      SelectPage(Today),
      model.page == Today,
      today_needs,
      "mc-rail-today",
    ),
    mc_rail_nav(
      model,
      "message-circle",
      tr(model.lang, "Chats", "对话"),
      SelectPage(Workroom),
      model.page == Workroom || model.page == BotDetail,
      0,
      "mc-rail-chats",
    ),
    mc_rail_nav(
      model,
      "users",
      tr(model.lang, "Teams", "协作组"),
      SelectManageTab(ManageTeams),
      model.page == Manage && model.manage_tab == ManageTeams,
      0,
      "mc-rail-teams",
    ),
    mc_rail_nav(
      model,
      "mail",
      tr(model.lang, "Inbox", "收件箱"),
      SelectPage(Inbox),
      model.page == Inbox,
      needs,
      "mc-rail-inbox",
    ),
    mc_rail_nav(
      model,
      "list",
      tr(model.lang, "Tasks", "任务"),
      SelectPage(Tasks),
      model.page == Tasks,
      0,
      "mc-rail-tasks",
    ),
    mc_rail_nav(
      model,
      "columns-3",
      tr(model.lang, "Manage", "管理"),
      SelectPage(Manage),
      model.page == Manage &&
        model.manage_tab != ManageTeams,
      0,
      "mc-rail-manage",
    ),
    mc_rail_nav(
      model,
      "search",
      tr(model.lang, "Search", "搜索"),
      SelectPage(Search),
      model.page == Search,
      0,
      "mc-rail-search",
    ),
    @views.spacer(weight=1.0),
    mc_rail_utility(
      model,
      "panel-right",
      tr(model.lang, "Workspace", "工作区"),
      ToggleFloatWorkspace,
      model.float.open,
      "mc-rail-float",
    ),
    mc_rail_utility(
      model,
      "settings",
      tr(model.lang, "Settings", "设置"),
      SelectPage(Settings),
      model.page == Settings,
      "mc-rail-settings",
    ),
  ]
  @views.container(
    @views.padding_edges(
      @views.column(
        items,
        spacing=6.0,
        align=@style.CrossAlign::Center,
      ),
      top=22.0,
      right=0.0,
      bottom=16.0,
      left=0.0,
    ),
    width=mc_rail_width,
    height=mc_window_height.val,
    background=ui_rail(),
    padding=0.0,
  )
}

///|
fn mc_rail_profile(model : Model) -> @moui.View[Msg] {
  let bot = active_bot_identity(model)
  let name = if bot.name == "" {
    "MoNexus"
  } else {
    bot.name
  }
  @views.stack([
    mc_avatar(
      if name == "MoNexus" {
        "M"
      } else {
        bot_initial(name)
      },
      bot.id,
      40.0,
    )
    .on_tap(OpenBotDetail(bot.id))
    .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
    .accessibility_label(name),
    @views.container(
      @views.empty(),
      width=9.0,
      height=9.0,
      background=if bot.status == @contracts.BOT_STATE_ACTIVE {
        ui_success()
      } else {
        ui_dim()
      },
      corner_radius=4.5,
      border=Some(ui_edge(ui_rail())),
      padding=0.0,
    ).offset(dx=15.0, dy=15.0),
  ])
}

///|
fn mc_rail_nav(
  model : Model,
  icon : String,
  label : String,
  msg : Msg,
  active : Bool,
  badge : Int32,
  key : String,
) -> @moui.View[Msg] {
  let hovered = model.hover_row == key
  let base = @views.container(
    @views.lucide_icon(
      icon,
      size=22.0,
      color=if active || hovered {
        ui_accent()
      } else {
        ui_muted()
      },
      stroke_width=2.0,
    ),
    width=44.0,
    height=44.0,
    background=if active {
      ui_accent_soft()
    } else if hovered {
      ui_hover()
    } else {
      clear_color()
    },
    corner_radius=10.0,
    padding=0.0,
  )
  .on_tap(msg)
  .on_hover(fn(value) { HoverRow(key, value) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(label)
  if badge > 0 {
    @views.stack([base, mc_badge(badge).offset(dx=14.0, dy=-13.0)])
  } else {
    base
  }
}

///|
fn mc_rail_utility(
  model : Model,
  icon : String,
  label : String,
  msg : Msg,
  active : Bool,
  key : String,
) -> @moui.View[Msg] {
  let hovered = model.hover_row == key
  @views.container(
    @views.lucide_icon(
      icon,
      size=19.0,
      color=if active { ui_accent() } else { ui_muted() },
      stroke_width=2.0,
    ),
    width=40.0,
    height=40.0,
    background=if active {
      ui_accent_soft()
    } else if hovered {
      ui_hover()
    } else {
      clear_color()
    },
    corner_radius=9.0,
    padding=0.0,
  )
  .on_tap(msg)
  .on_hover(fn(value) { HoverRow(key, value) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(label)
}

///|
fn mc_badge(count : Int32) -> @moui.View[Msg] {
  let label = if count > 99 { "99+" } else { count.to_string() }
  @views.container(
    @views.text(label, height=18.0, align=@core.TextAlign::TextCenter)
    .font(ui_font(9.5, 650))
    .foreground(@core.Color::white()),
    width=18.0,
    height=18.0,
    background=ui_danger(),
    corner_radius=9.0,
    padding=0.0,
  )
}

///|
fn mc_visible_chats(model : Model) -> Array[ChatProjection] {
  let out : Array[ChatProjection] = []
  let query = model.compact_search.trim().to_lower()
  for record in model.chats {
    let chat = chat_identity_for(model, record)
    let bot = bot_name_for_chat(model, chat)
    if query == "" ||
      record.title.to_lower().contains(query) ||
      bot.to_lower().contains(query) ||
      record.agent_name.to_lower().contains(query) {
      out.push(record)
    }
  }
  out
}

///|
fn mc_chat_list(model : Model) -> @moui.View[Msg] {
  let rows : Array[@moui.View[Msg]] = []
  let active = active_chat_identity(model)
  let active_id = match active {
    Some(chat) => chat.id
    None => ""
  }
  let chats = mc_visible_chats(model)
  if chats.is_empty() {
    match active {
      Some(chat) =>
        if model.compact_search.trim() == "" {
          rows.push(
            mc_chat_row(
              model,
              chat,
              mc_chat_preview(model, chat),
              mc_chat_time(chat.updated_at),
              0,
              true,
              SelectPage(Workroom),
            ),
          )
        }
      None =>
        rows.push(
          mc_chat_list_empty(
            if model.compact_search.trim() == "" {
              tr(model.lang, "No Chats yet", "还没有对话")
            } else {
              tr(model.lang, "No matching Chats", "没有匹配的对话")
            },
          ),
        )
    }
  } else {
    for record in chats {
      let chat = chat_identity_for(model, record)
      rows.push(
        mc_chat_row(
          model,
          chat,
          mc_chat_preview(model, chat),
          mc_chat_time(chat.updated_at),
          if record.pending_decision == "" { 0 } else { 1 },
          chat.id == active_id,
          SelectChat(chat.id),
        ),
      )
    }
  }
  @views.column(
    [
      mc_chat_list_header(model),
      mc_hline(mc_list_width),
      @views.scroll_view(
        @views.column(rows, spacing=0.0, align=@style.CrossAlign::Stretch),
        width=mc_list_width,
        height=(mc_window_height.val - mc_list_header_height - 1.0).max(240.0),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 301,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=false,
      ),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  ).frame(width=mc_list_width, height=mc_window_height.val)
  .background(ui_list_bg())
}

///|
fn mc_chat_list_header(model : Model) -> @moui.View[Msg] {
  let hovered = model.hover_row == "mc-chat-add"
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          mc_search_field(
            model.compact_search,
            tr(model.lang, "Search", "搜索"),
            fn(value) { CompactSearchChanged(value) },
            CompactSearchChanged(""),
            "mc-chat-search",
            252.0,
          ),
          @views.container(
            @views.lucide_icon(
              "plus",
              size=18.0,
              color=ui_muted(),
              stroke_width=2.0,
            ),
            width=34.0,
            height=34.0,
            background=if hovered { ui_hover() } else { clear_color() },
            corner_radius=7.0,
            padding=0.0,
          )
          .on_tap(NewChat)
          .on_hover(fn(value) { HoverRow("mc-chat-add", value) })
          .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
          .accessibility_label(tr(model.lang, "New Chat", "新对话")),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ),
      top=15.0,
      right=10.0,
      bottom=15.0,
      left=14.0,
    ),
    width=mc_list_width,
    height=mc_list_header_height,
    background=ui_header_bg(),
    padding=0.0,
  )
}

///|
fn mc_search_field(
  value : String,
  placeholder : String,
  on_input : (String) -> Msg,
  on_cancel : Msg,
  key : String,
  width : Double,
) -> @moui.View[Msg] {
  @views.padding_edges(
    @views.row(
      [
        @views.lucide_icon(
          "search",
          size=13.0,
          color=ui_dim(),
          stroke_width=2.0,
        ),
        @views.text_field(
          value,
          on_input~,
          on_cancel~,
          key~,
          placeholder~,
          variant=@style.TextFieldVariant::Plain,
          theme=app_theme(),
          style=mc_search_field_style(),
          width=width - 34.0,
          height=28.0,
        ),
      ],
      spacing=4.0,
      align=@style.CrossAlign::Center,
    ),
    top=3.0,
    right=4.0,
    bottom=3.0,
    left=10.0,
  )
  .frame(width~, height=34.0)
  .background(ui_search_bg())
  .corner_radius(6.0)
}

///|
fn mc_search_field_style() -> @views.TextFieldStyle {
  let normal = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_search_bg()),
    radius=6.0,
  )
  let focused = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_surface()),
    border=ui_edge(ui_accent()),
    radius=6.0,
  )
  @views.TextFieldStyle::new(
    normal~,
    focused~,
    disabled=normal,
    placeholder_color=ui_dim(),
    cursor_color=ui_accent(),
    font=ui_font(12.0, 400),
  )
}

///|
fn mc_chat_preview(model : Model, chat : ChatIdentity) -> String {
  if chat.id == model.chat_messages_chat && !model.chat_messages.is_empty() {
    match model.chat_messages.last() {
      Some(message) => {
        let body = message.body.replace(old="\n", new=" ")
        if body.trim() != "" {
          return body
        }
      }
      None => ()
    }
  }
  let bot = bot_name_for_chat(model, chat)
  let state = if chat.agent_name != "" {
    chat.agent_name
  } else if chat.agent_state != "" {
    chat.agent_state
  } else if chat.status != "" {
    chat.status
  } else {
    tr(model.lang, "ready", "就绪")
  }
  if bot == "" {
    state
  } else if state.has_prefix(bot) {
    state
  } else {
    bot + " · " + state
  }
}

///|
fn mc_chat_time(value : String) -> String {
  let stamp = compact_time(value)
  if stamp.length() >= 16 {
    stamp[11:16].to_owned()
  } else if stamp.length() > 8 {
    stamp[5:].to_owned()
  } else {
    stamp
  }
}

///|
fn mc_chat_row(
  model : Model,
  chat : ChatIdentity,
  preview : String,
  when : String,
  unread : Int32,
  selected : Bool,
  msg : Msg,
) -> @moui.View[Msg] {
  let key = "mc-chat:" + chat.id
  let hovered = model.hover_row == key && !selected
  let title_color = if selected {
    ui_on_full_selection()
  } else {
    ui_text_color()
  }
  let preview_color = if selected {
    ui_on_full_selection().with_alpha(0.82)
  } else {
    ui_muted()
  }
  let when_color = if selected {
    ui_on_full_selection().with_alpha(0.62)
  } else {
    ui_dim()
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          mc_avatar(
            bot_initial(chat.title),
            chat.bot_id + chat.id,
            42.0,
          ),
          @views.padding_edges(
            @views.column(
              [
                @views.text(
                  ui_truncate(chat.title, 190.0, 14.5),
                  width=190.0,
                  align=@core.TextAlign::TextStart,
                  wrap=false,
                  ellipsis=true,
                )
                .font(ui_font(14.5, 600))
                .foreground(title_color),
                @views.text(
                  ui_truncate(preview, 190.0, 12.0),
                  width=190.0,
                  align=@core.TextAlign::TextStart,
                  wrap=false,
                  ellipsis=true,
                )
                .font(ui_font(12.0, 400))
                .foreground(preview_color),
              ],
              spacing=5.0,
              align=@style.CrossAlign::Start,
            ).frame(width=190.0),
            left=11.0,
          ),
          @views.spacer(weight=1.0),
          @views.column(
            [
              @views.text(
                when,
                align=@core.TextAlign::TextEnd,
                wrap=false,
              )
              .font(ui_font(10.5, 400))
              .foreground(when_color),
              @views.spacer(weight=1.0),
              if unread > 0 {
                mc_badge(unread)
              } else {
                @views.spacer()
              },
            ],
            spacing=4.0,
            align=@style.CrossAlign::End,
          )
          .frame(width=42.0, height=42.0),
        ],
        spacing=0.0,
        align=@style.CrossAlign::Center,
      ).frame(width=mc_list_width - 30.0),
      top=11.0,
      right=14.0,
      bottom=11.0,
      left=16.0,
    ),
    width=mc_list_width,
    height=mc_row_height,
    background=if selected {
      ui_full_selection()
    } else if hovered {
      ui_hover()
    } else {
      clear_color()
    },
    padding=0.0,
  )
  .on_tap(msg)
  .on_hover(fn(value) { HoverRow(key, value) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(chat.title)
}

///|
fn mc_chat_list_empty(label : String) -> @moui.View[Msg] {
  @views.padding_edges(
    @views.column(
      [
        @views.lucide_icon(
          "message-circle",
          size=28.0,
          color=ui_dim(),
          stroke_width=1.8,
        ),
        @views.text(label, align=@core.TextAlign::TextCenter)
        .font(ui_font(11.5, 400))
        .foreground(ui_dim()),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ),
    top=64.0,
    left=16.0,
    right=16.0,
  )
}

///|
fn mc_avatar(
  initial : String,
  seed : String,
  size : Double,
) -> @moui.View[Msg] {
  @views.container(
    @views.text(
      initial,
      width=size,
      height=size,
      align=@core.TextAlign::TextCenter,
    )
    .font(ui_font((size * 0.4).max(12.0), 650))
    .foreground(@core.Color::white()),
    width=size,
    height=size,
    background=mc_avatar_tone(seed),
    corner_radius=(size * 0.16).clamp(min=4.0, max=9.0),
    padding=0.0,
  )
}

///|
fn mc_avatar_tone(seed : String) -> @core.Color {
  let tones : Array[@core.Color] = [
    @core.Color::rgba(r=0.36, g=0.61, b=0.52, a=1.0),
    @core.Color::rgba(r=0.36, g=0.51, b=0.69, a=1.0),
    @core.Color::rgba(r=0.72, g=0.49, b=0.36, a=1.0),
    @core.Color::rgba(r=0.52, g=0.46, b=0.69, a=1.0),
    @core.Color::rgba(r=0.33, g=0.60, b=0.45, a=1.0),
    @core.Color::rgba(r=0.70, g=0.42, b=0.47, a=1.0),
  ]
  let mut total = 0
  for ch in seed.to_array() {
    total = total + ch.to_int()
  }
  tones[total % tones.length()]
}

///|
fn mc_workroom_region(model : Model) -> @moui.View[Msg] {
  let detail_open = mc_detail_visible.val && !model.composing_new_chat
  let show_detail = detail_open && model.compact_detail_open
  if model.composing_new_chat {
    // The existing new-Chat form is real host work; keep it until a dedicated
    // compact form replaces it. Set the shared width seam so its 483pt fields
    // fit the compact work column.
    ui_main_width.val = mc_conversation_width.val + mc_detail_width + 1.0
    ui_scroll_height.val = mc_window_height.val
    return @views.container(
      workroom_new_chat_page(model),
      width=mc_conversation_width.val,
      height=mc_window_height.val,
      background=ui_chat_bg(),
      padding=0.0,
    )
  }
  let conversation = mc_conversation(model)
  if show_detail {
    let chat = active_chat_identity(model)
    let bot = active_bot_identity(model)
    ui_main_width.val = mc_conversation_width.val + mc_detail_width + 1.0
    ui_scroll_height.val = mc_window_height.val
    let detail = workroom_detail_rail(model, chat, bot)
    @views.container(
      @views.row(
        [conversation, mc_vline(mc_window_height.val), detail],
        spacing=0.0,
        align=@style.CrossAlign::Start,
      ),
      width=mc_main_width.val,
      height=mc_window_height.val,
      background=ui_chat_bg(),
      padding=0.0,
    )
  } else {
    conversation
  }
}

///|
fn mc_conversation(model : Model) -> @moui.View[Msg] {
  let chat = active_chat_identity(model)
  let bot = active_bot_identity(model)
  let height = mc_composer_height(model)
  let transcript_height = (mc_window_height.val -
  mc_header_height -
  1.0 -
  height).max(200.0)
  let content = @views.column(
    [
      mc_conversation_header(model, chat, bot),
      mc_transcript(model, chat, bot, transcript_height),
      mc_composer(model, bot),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  ).frame(width=mc_conversation_width.val, height=mc_window_height.val)
  @views.container(
    content,
    width=mc_conversation_width.val,
    height=mc_window_height.val,
    background=ui_chat_bg(),
    padding=0.0,
  )
}

///|
fn mc_conversation_header(
  model : Model,
  chat : ChatIdentity?,
  bot : BotIdentity,
) -> @moui.View[Msg] {
  let title = match chat {
    Some(record) =>
      if record.title.trim() == "" {
        tr(model.lang, "Untitled chat", "未命名对话")
      } else {
        record.title
      }
    None => tr(model.lang, "MoNexus", "MoNexus")
  }
  let status = match chat {
    Some(record) =>
      if record.agent_name != "" {
        record.agent_name +
        (if record.agent_state == "" {
          ""
        } else {
          " · " + record.agent_state
        })
      } else if record.status != "" {
        record.status
      } else {
        bot.name
      }
    None => bot.name
  }
  let meta = status
  let status_tone = match chat {
    Some(record) =>
      if record.agent_state == @contracts.AGENT_SESSION_STATE_ACTIVE {
        ui_success()
      } else if record.agent_state == @contracts.AGENT_SESSION_STATE_STARTING {
        ui_warning()
      } else {
        ui_dim()
      }
    None => ui_dim()
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.column(
            [
              @views.text(
                ui_truncate(title, 420.0, 16.5),
                width=420.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
                ellipsis=true,
              )
              .font(ui_font(16.5, 600))
              .foreground(ui_text_color()),
              @views.row(
                [
                  @views.container(
                    @views.empty(),
                    width=7.0,
                    height=7.0,
                    background=status_tone,
                    corner_radius=3.5,
                    padding=0.0,
                  ),
                  @views.padding_edges(
                    @views.text(
                      ui_truncate(meta, 405.0, 10.5),
                      width=405.0,
                      align=@core.TextAlign::TextStart,
                      wrap=false,
                      ellipsis=true,
                    )
                    .font(ui_font(10.5, 400))
                    .foreground(ui_muted()),
                    left=6.0,
                  ),
                ],
                spacing=0.0,
                align=@style.CrossAlign::Center,
              ),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Start,
          ).frame(width=420.0),
          @views.spacer(weight=1.0),
          @views.row(
            [
              mc_header_icon(
                model,
                "more-horizontal",
                tr(model.lang, "Open Bot", "打开 Bot"),
                OpenBotDetail(bot.id),
                false,
                "mc-header-bot",
              ),
              mc_header_icon(
                model,
                "folder",
                tr(model.lang, "Workspace", "工作区"),
                ToggleFloatWorkspace,
                model.float.open,
                "mc-header-workspace",
              ),
              mc_header_icon(
                model,
                "panel-right",
                tr(model.lang, "Details", "详情"),
                ToggleCompactDetail,
                mc_detail_visible.val,
                "mc-header-details",
              ),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Center,
          ),
        ],
        spacing=10.0,
        align=@style.CrossAlign::Center,
      ).frame(width=(mc_conversation_width.val - 40.0).max(0.0)),
      top=0.0,
      right=16.0,
      bottom=0.0,
      left=24.0,
    ),
    width=mc_conversation_width.val,
    height=mc_header_height,
    background=ui_header_bg(),
    border=Some(ui_border_style(ui_border_soft(), 1.0)),
    padding=0.0,
  )
}

///|
fn mc_header_icon(
  model : Model,
  icon : String,
  label : String,
  msg : Msg,
  active : Bool,
  key : String,
) -> @moui.View[Msg] {
  let hovered = model.hover_row == key
  @views.container(
    @views.lucide_icon(
      icon,
      size=19.0,
      color=if active { ui_accent() } else { ui_muted() },
      stroke_width=2.0,
    ),
    width=34.0,
    height=34.0,
    background=if active {
      ui_accent_soft()
    } else if hovered {
      ui_hover()
    } else {
      clear_color()
    },
    corner_radius=7.0,
    padding=0.0,
  )
  .on_tap(msg)
  .on_hover(fn(value) { HoverRow(key, value) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(label)
}

///|
fn mc_transcript(
  model : Model,
  chat : ChatIdentity?,
  bot : BotIdentity,
  viewport_height : Double,
) -> @moui.View[Msg] {
  let entries = mc_transcript_entries(model, chat, bot)
  let body = if entries.is_empty() {
    mc_empty_thread(model, chat, bot, viewport_height)
  } else {
    @views.column(
      entries,
      spacing=14.0,
      align=@style.CrossAlign::Start,
    ).frame(width=mc_conversation_width.val)
  }
  let measured_height = chat_measured_content_height(model.chat_messages_chat)
  let max_scroll = (measured_height - viewport_height).max(0.0)
  let offset = if model.chat_follow_latest {
    @core.Point::new(x=0.0, y=max_scroll)
  } else {
    @core.Point::new(x=0.0, y=model.chat_scroll_offset)
  }
  @views.scroll_view(
    @core.View::from_node(
      ChatThreadMeasure::{ chat_id: model.chat_messages_chat },
      children=_ => [
        @views.padding_edges(
          body,
          top=18.0,
          right=0.0,
          bottom=14.0,
          left=0.0,
        ),
      ],
    ),
    width=mc_conversation_width.val,
    height=viewport_height,
    on_scroll=Some(fn(position) { ChatScrolled(position) }),
    request=@core.ScrollRequest::new(
      id=model.chat_scroll_request_id,
      offset~,
    ),
    shows_indicator=false,
  )
}

///|
fn mc_empty_thread(
  model : Model,
  chat : ChatIdentity?,
  bot : BotIdentity,
  viewport_height : Double,
) -> @moui.View[Msg] {
  let has_chat = match chat {
    Some(record) => !record.is_fallback
    None => false
  }
  let title = if has_chat {
    tr(model.lang, "Start the conversation", "开始对话")
  } else {
    tr(model.lang, "Choose a Chat", "选择一个对话")
  }
  let body = if has_chat {
    tr(
      model.lang,
      "Send the first message below. MoNexus keeps this Chat, its AgentSession and its files together.",
      "在下方发送第一条消息。MoNexus 会把此对话、智能体会话和文件放在一起。",
    )
  } else {
    tr(
      model.lang,
      "Select a conversation on the left, or start a new one with the plus button.",
      "从左侧选择对话，或用加号按钮新建一个。",
    )
  }
  @views.center(
    @views.column(
      [
        mc_avatar(bot_initial(bot.name), bot.id, 54.0),
        @views.text(title, align=@core.TextAlign::TextCenter)
        .font(ui_font(14.0, 600))
        .foreground(ui_text_color()),
        @views.text(
          body,
          width=320.0,
          align=@core.TextAlign::TextCenter,
          wrap=true,
        )
        .font(ui_font(11.5, 400))
        .foreground(ui_muted()),
        if has_chat {
          @views.spacer()
        } else {
          mc_primary_button(tr(model.lang, "New Chat", "新对话"), NewChat)
        },
      ],
      spacing=10.0,
      align=@style.CrossAlign::Center,
    ),
    width=mc_conversation_width.val,
    height=viewport_height,
  )
}

///|
fn mc_transcript_entries(
  model : Model,
  chat : ChatIdentity?,
  bot : BotIdentity,
) -> Array[@moui.View[Msg]] {
  let entries : Array[@moui.View[Msg]] = []
  let has_chat = match chat {
    Some(record) => !record.is_fallback
    None => false
  }
  if has_chat {
    let mut last_clock = ""
    let latest_assistant_id = chat_latest_assistant_id(model)
    let latest_is_assistant = match model.chat_messages.last() {
      Some(message) => message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT
      None => false
    }
    for message in model.chat_messages {
      let clock = workroom_clock(message.created_at)
      if clock != "" && clock != last_clock {
        entries.push(mc_time_chip(clock))
        last_clock = clock
      }
      if message.role == @contracts.CHAT_MESSAGE_ROLE_USER {
        entries.push(
          mc_outgoing_bubble(model, message.body),
        )
      } else if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
        let thinking = if latest_is_assistant &&
          message.id == latest_assistant_id {
          mc_thinking_block(model)
        } else {
          None
        }
        entries.push(
          mc_incoming_bubble(
            model,
            bot,
            chat_visible_body(model, message.id, message.body),
            clock,
            thinking~,
          ),
        )
      } else {
        entries.push(mc_system_bubble(message.body, clock))
      }
    }
    if model.chat_loading_older && !model.chat_messages.is_empty() {
      entries.push(
        @views.text(
          tr(model.lang, "Loading more messages...", "正在加载更多消息..."),
          align=@core.TextAlign::TextCenter,
        )
        .font(ui_font(10.0, 400))
        .foreground(ui_dim()),
      )
    }
    if chat_turn_is_streaming(model) {
      let answer = chat_visible_body(
        model,
        chat_reveal_live_key(model.chat_messages_chat),
        model.chat_live_answer,
      )
      let thinking = mc_thinking_block(model)
      if answer != "" || thinking is Some(_) ||
        chat_session_active(model.chat_session_state) {
        entries.push(
          mc_incoming_bubble(
            model,
            bot,
            if answer == "" {
              tr(model.lang, "Thinking…", "思考中…")
            } else {
              answer
            },
            "",
            thinking~,
          ),
        )
      }
    }
    if !chat_session_active(model.chat_session_state) {
      let interrupted = chat_has_restart_boundary(model.chat_messages)
      entries.push(
        mc_session_notice(model, interrupted),
      )
    }
  } else {
    let launch = model.agent.launch_prompt.trim().to_owned()
    if launch != "" {
      entries.push(mc_outgoing_bubble(model, launch))
    }
    for prompt in model.agent.sent_prompts {
      entries.push(mc_outgoing_bubble(model, prompt))
    }
    let transcript = model.agent.transcript.trim_end().to_owned()
    if transcript != "" {
      entries.push(
        mc_incoming_bubble(model, bot, transcript, "", thinking=None),
      )
    }
  }
  if model.chat_pending_decision != "" {
    entries.push(mc_pending_card(model))
  }
  entries
}

///|
fn mc_time_chip(label : String) -> @moui.View[Msg] {
  @views.row(
    [@views.text(label, align=@core.TextAlign::TextCenter)
     .font(ui_font(10.5, 400))
     .foreground(ui_dim())],
    spacing=0.0,
    justify=@style.MainAlign::Center,
  ).frame(width=mc_conversation_width.val, height=24.0)
}

///|
fn mc_outgoing_bubble(
  model : Model,
  body : String,
) -> @moui.View[Msg] {
  let _ = model
  let bubble = mc_bubble(body, true)
  @views.padding_edges(
    @views.row(
      [
        @views.spacer(weight=1.0),
        @views.padding_edges(bubble, right=8.0),
        mc_avatar(
          "我",
          "owner",
          36.0,
        ),
      ],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ).frame(width=mc_conversation_width.val - 116.0),
    top=0.0,
    right=20.0,
    bottom=0.0,
    left=96.0,
  )
}

///|
fn mc_incoming_bubble(
  model : Model,
  bot : BotIdentity,
  body : String,
  when : String,
  thinking? : @moui.View[Msg]? = None,
) -> @moui.View[Msg] {
  let _ = model
  let _ = when
  let avatar = mc_avatar(bot_initial(bot.name), bot.id, 36.0)
  let bubble = mc_bubble(body, false)
  let block = @views.column(
    [
      match thinking {
        Some(view) => view
        None => @views.spacer(min_length=0.0, weight=0.0)
      },
      bubble,
    ],
    spacing=6.0,
    align=@style.CrossAlign::Start,
  )
  @views.padding_edges(
    @views.row(
      [avatar, @views.padding_edges(block, left=9.0)],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ).frame(width=mc_conversation_width.val - 116.0),
    top=0.0,
    right=84.0,
    bottom=0.0,
    left=20.0,
  )
}

///|
fn mc_bubble(body : String, outgoing : Bool) -> @moui.View[Msg] {
  let bg = if outgoing { ui_bubble_out() } else { ui_bubble_in() }
  let text_color = if outgoing {
    ui_bubble_out_text()
  } else {
    ui_text_color()
  }
  let estimated_width = (body.char_length().to_double() * 13.0 + 28.0).min(
    mc_bubble_max_width(),
  )
  let content = @views.container(
    @views.padding_edges(
      @views.text(
        body,
        width=(estimated_width - 24.0).max(36.0),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font_lh(13.5, 400, 21.0))
      .foreground(text_color),
      top=9.0,
      right=12.0,
      bottom=9.0,
      left=12.0,
    ),
    background=bg,
    corner_radius=9.0,
    padding=0.0,
  )
  if outgoing {
    @views.row(
      [content, mc_bubble_tail(bg, false)],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    )
  } else {
    @views.row(
      [mc_bubble_tail(bg, true), content],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    )
  }
}

///|
fn mc_bubble_max_width() -> Double {
  (mc_conversation_width.val - 170.0).clamp(min=220.0, max=520.0)
}

///|
fn mc_bubble_tail(
  color : @core.Color,
  pointing_left : Bool,
) -> @moui.View[Msg] {
  let verbs = if pointing_left {
    [
      @core.PathVerb::MoveTo(@core.Point::new(x=8.0, y=0.0)),
      @core.PathVerb::LineTo(@core.Point::new(x=0.0, y=8.0)),
      @core.PathVerb::LineTo(@core.Point::new(x=8.0, y=16.0)),
      @core.PathVerb::Close,
    ]
  } else {
    [
      @core.PathVerb::MoveTo(@core.Point::new(x=0.0, y=0.0)),
      @core.PathVerb::LineTo(@core.Point::new(x=8.0, y=8.0)),
      @core.PathVerb::LineTo(@core.Point::new(x=0.0, y=16.0)),
      @core.PathVerb::Close,
    ]
  }
  @views.padding_edges(
    @views.canvas(
      measure=fn(_) { @core.Size::new(width=8.0, height=16.0) },
      draw=fn(context, _rect) {
        @views.draw_path(
          context,
          @core.PathSpec::new(verbs~, fill=Some(@core.Brush::solid(color))),
        )
      },
    ),
    top=12.0,
  )
}

///|
fn mc_system_bubble(body : String, when : String) -> @moui.View[Msg] {
  let label = if when == "" { body } else { body + "  " + when }
  @views.row(
    [@views.text(
      label,
      align=@core.TextAlign::TextCenter,
      wrap=false,
    )
    .font(ui_font(10.5, 400))
    .foreground(ui_dim())],
    spacing=0.0,
    justify=@style.MainAlign::Center,
  ).frame(width=mc_conversation_width.val)
}

///|
fn mc_thinking_block(
  model : Model,
) -> @moui.View[Msg]? {
  let thinking = chat_visible_thinking(model).trim_end().to_owned()
  let pending = chat_thinking_reveal_incomplete(model)
  let active = model.chat_thinking_phase == "thinking" || pending
  if thinking == "" && !active {
    return None
  }
  let label = if active {
    tr(model.lang, "Thinking", "思考中")
  } else {
    tr(model.lang, "Thought", "思考")
  }
  let width = mc_bubble_max_width()
  let header = @views.container(
    @views.row(
      [
        @views.lucide_icon(
          if model.chat_thinking_open {
            "chevron-down"
          } else {
            "chevron-right"
          },
          size=11.0,
          color=ui_dim(),
          stroke_width=2.0,
        ),
        @views.text(label, align=@core.TextAlign::TextStart)
        .font(ui_font(10.5, 500))
        .foreground(ui_muted()),
        @views.spacer(weight=1.0),
        @views.text(
          if active {
            tr(model.lang, "streaming", "输出中")
          } else {
            tr(model.lang, "collapsed", "已收起")
          },
          align=@core.TextAlign::TextEnd,
        )
        .font(ui_font(9.5, 400))
        .foreground(ui_dim()),
      ],
      spacing=5.0,
      align=@style.CrossAlign::Center,
    ).frame(width=width),
    width~,
    background=clear_color(),
    padding=0.0,
  )
  .on_tap(ChatThinkingToggle)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  let rows : Array[@moui.View[Msg]] = [header]
  if model.chat_thinking_open {
    rows.push(
      @views.container(
        @views.padding_edges(
          @views.text(
            if thinking == "" {
              tr(
                model.lang,
                "Waiting for the first thought…",
                "等待第一条思考…",
              )
            } else {
              thinking
            },
            width=(width - 20.0).max(120.0),
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(10.5, 400))
          .foreground(ui_muted()),
          top=7.0,
          right=10.0,
          bottom=7.0,
          left=10.0,
        ),
        background=ui_surface_alt(),
        corner_radius=6.0,
        border=Some(ui_edge(ui_border_soft())),
        padding=0.0,
      ),
    )
  }
  Some(
    @views.column(
      rows,
      spacing=5.0,
      align=@style.CrossAlign::Start,
    ).frame(width~),
  )
}

///|
fn mc_session_notice(
  model : Model,
  interrupted : Bool,
) -> @moui.View[Msg] {
  @views.padding_edges(
    @views.row(
      [
        @views.text(
          if interrupted {
            tr(
              model.lang,
              "The previous runtime was interrupted; its records were kept.",
              "上一次运行时已中断，记录已保留。",
            )
          } else {
            tr(
              model.lang,
              "This Chat has no running Agent session.",
              "此对话没有运行中的智能体会话。",
            )
          },
          width=430.0,
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(10.5, 400))
        .foreground(ui_muted()),
        @views.spacer(weight=1.0),
        mc_ghost_button(
          if interrupted {
            tr(model.lang, "Continue", "继续")
          } else {
            tr(model.lang, "Start session", "启动会话")
          },
          ChatStartSession,
        ),
      ],
      spacing=12.0,
      align=@style.CrossAlign::Center,
    ),
    top=0.0,
    right=24.0,
    bottom=0.0,
    left=24.0,
  )
}

///|
fn mc_pending_card(model : Model) -> @moui.View[Msg] {
  @views.padding_edges(
    @views.container(
      @views.padding_edges(
        @views.row(
          [
            @views.container(
              @views.empty(),
              width=3.0,
              background=ui_warning(),
              padding=0.0,
            ),
            @views.padding_edges(
              @views.column(
                [
                  @views.row(
                    [
                      @views.lucide_icon(
                        "mail",
                        size=13.0,
                        color=ui_warning(),
                        stroke_width=2.0,
                      ),
                      @views.text(
                        tr(model.lang, "Needs confirmation", "待确认"),
                        align=@core.TextAlign::TextStart,
                      )
                      .font(ui_font(10.5, 600))
                      .foreground(ui_warning()),
                      @views.spacer(weight=1.0),
                    ],
                    spacing=7.0,
                    align=@style.CrossAlign::Center,
                  ),
                  @views.text(
                    chat_pending_label(model),
                    width=430.0,
                    align=@core.TextAlign::TextStart,
                    wrap=true,
                  )
                  .font(ui_font(11.0, 400))
                  .foreground(ui_muted()),
                  mc_ghost_button(
                    tr(model.lang, "Open Inbox", "打开收件箱"),
                    SelectPage(Inbox),
                  ),
                ],
                spacing=7.0,
                align=@style.CrossAlign::Start,
              ),
              top=10.0,
              right=12.0,
              bottom=10.0,
              left=12.0,
            ),
          ],
          spacing=0.0,
          align=@style.CrossAlign::Stretch,
        ),
      ),
      background=ui_surface(),
      corner_radius=8.0,
      border=Some(ui_edge(ui_warning().multiply_alpha(0.45))),
      padding=0.0,
    ),
    top=0.0,
    right=24.0,
    bottom=0.0,
    left=24.0,
  )
}

///|
fn mc_composer_height(model : Model) -> Double {
  if model.chat_error != "" || model.chat_notice != "" {
    176.0
  } else {
    158.0
  }
}

///|
fn mc_composer(
  model : Model,
  bot : BotIdentity,
) -> @moui.View[Msg] {
  let inner = (mc_conversation_width.val - 40.0).max(240.0)
  let pill_width = ((inner - 20.0) / 3.0).clamp(min=120.0, max=200.0)
  let feedback : Array[@moui.View[Msg]] = []
  if model.chat_error != "" {
    feedback.push(
      @views.text(
        ui_truncate(model.chat_error, inner, 10.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
        ellipsis=true,
      )
      .font(ui_font(10.0, 400))
      .foreground(ui_danger()),
    )
  } else if model.chat_notice != "" {
    feedback.push(
      @views.text(
        ui_truncate(model.chat_notice, inner, 10.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=false,
        ellipsis=true,
      )
      .font(ui_font(10.0, 400))
      .foreground(ui_muted()),
    )
  }
  let tools : Array[@moui.View[Msg]] = [
    mc_tool_icon("paperclip", SelectManageTab(ManageProjects)),
    mc_tool_icon("terminal", ProjectTerminalFocus),
    mc_tool_icon("list", SelectPage(Tasks)),
    @views.spacer(weight=1.0),
  ]
  if model.selected_chat != "" &&
    !chat_session_active(model.chat_session_state) {
    tools.push(
      mc_ghost_button(
        tr(model.lang, "Start", "启动"),
        ChatStartSession,
      ),
    )
  }
  if chat_session_active(model.chat_session_state) {
    tools.push(mc_tool_icon("square", AgentStopSession))
  }
  tools.push(
    @views.text(tr(model.lang, "↵ send", "↵ 发送"), align=@core.TextAlign::TextEnd)
    .font(ui_font(9.5, 400))
    .foreground(ui_dim()),
  )
  tools.push(mc_send_button(model.agent.input.trim() != ""))
  let context = @views.row(
    [
      mc_select_pill(
        tr(model.lang, "Reply", "回复"),
        workspace_menu_items(model, fn(value) { AgentWorkspaceSelect(value) }),
        model.agent.workspace_id,
        model.agent.workspace_picker_open,
        fn(open) { AgentWorkspacePicker(open) },
        tr(model.lang, "Workspace", "工作区"),
        pill_width,
      ),
      mc_select_pill(
        tr(model.lang, "Bot", "Bot"),
        workroom_bot_items(model),
        bot.id,
        model.composer_bot_picker_open,
        fn(open) { ComposerBotPicker(open) },
        tr(model.lang, "Select a Bot", "选择 Bot"),
        pill_width,
      ),
      mc_select_pill(
        tr(model.lang, "Agent", "智能体"),
        chat_agent_menu_items(model, bot.id, fn(value) { ComposerAgent(value) }),
        composer_agent_id(model),
        model.composer_agent_picker_open,
        fn(open) { ComposerAgentPicker(open) },
        if !bot_agents_loaded_for(model, bot.id) {
          tr(model.lang, "Loading…", "加载中…")
        } else if !bot_has_selectable_agents(model, bot.id) {
          tr(model.lang, "No Agent", "无 Agent")
        } else {
          tr(model.lang, "Select an Agent", "选择智能体")
        },
        pill_width,
      ),
    ],
    spacing=10.0,
    align=@style.CrossAlign::Center,
  ).frame(width=inner)
  let editor = @views.container(
    @views.padding_edges(
      @views.text_area(
        model.agent.input,
        on_input=fn(value) { AgentInputDraft(value) },
        on_submit=Some(ComposerSend),
        placeholder=tr(
          model.lang,
          "Reply in this thread, assign work, or record progress…",
          "在这个线程里回复、分配工作，或记录进展…",
        ),
        lines=3,
        variant=@style.TextFieldVariant::Plain,
        theme=compact_composer_theme(),
        width=(inner - 8.0).max(220.0),
        line_height=20.0,
      ),
      top=6.0,
      right=8.0,
      bottom=4.0,
      left=8.0,
    ),
    width=inner,
    height=74.0,
    background=ui_surface(),
    corner_radius=8.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  @views.container(
    @views.padding_edges(
      @views.column(
        [
          @views.column(
            feedback,
            spacing=3.0,
            align=@style.CrossAlign::Start,
          ),
          context,
          editor,
          @views.row(
            tools,
            spacing=10.0,
            align=@style.CrossAlign::Center,
          ).frame(width=inner),
        ],
        spacing=7.0,
        align=@style.CrossAlign::Start,
      ).frame(width=inner),
      top=8.0,
      right=20.0,
      bottom=8.0,
      left=20.0,
    ),
    width=mc_conversation_width.val,
    height=mc_composer_height(model),
    background=ui_header_bg(),
    border=Some(ui_border_style(ui_border_soft(), 1.0)),
    padding=0.0,
  )
}

///|
fn mc_tool_icon(icon : String, msg : Msg) -> @moui.View[Msg] {
  @views.container(
    @views.lucide_icon(
      icon,
      size=18.0,
      color=ui_muted(),
      stroke_width=2.0,
    ),
    width=24.0,
    height=24.0,
    background=clear_color(),
    corner_radius=4.0,
    padding=0.0,
  )
  .on_tap(msg)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(icon)
}

///|
fn mc_send_button(enabled : Bool) -> @moui.View[Msg] {
  @views.container(
    @views.text(tr(Lang::Chinese, "发送", "发送"), wrap=false)
    .font(ui_font(12.0, 550))
    .foreground(@core.Color::white()),
    width=58.0,
    height=30.0,
    background=if enabled { ui_accent() } else { ui_border() },
    corner_radius=5.0,
    padding=0.0,
  )
  .on_tap(ComposerSend)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(tr(Lang::Chinese, "Send", "发送"))
}

///|
fn mc_primary_button(label : String, msg : Msg) -> @moui.View[Msg] {
  @views.container(
    @views.padding_xy(
      @views.text(label, align=@core.TextAlign::TextCenter, wrap=false)
      .font(ui_font(12.0, 550))
      .foreground(@core.Color::white()),
      horizontal=16.0,
    ),
    height=30.0,
    background=ui_accent(),
    corner_radius=4.0,
    padding=0.0,
  )
  .on_tap(msg)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
fn mc_ghost_button(label : String, msg : Msg) -> @moui.View[Msg] {
  @views.container(
    @views.padding_xy(
      @views.text(label, align=@core.TextAlign::TextCenter, wrap=false)
      .font(ui_font(10.5, 500))
      .foreground(ui_text_color()),
      horizontal=10.0,
    ),
    height=26.0,
    background=ui_surface(),
    corner_radius=4.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .on_tap(msg)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
fn mc_select_pill(
  label : String,
  items : Array[@views.MenuItem[Msg]],
  selected : String,
  expanded : Bool,
  on_expanded_change : (Bool) -> Msg,
  placeholder : String,
  width : Double,
) -> @moui.View[Msg] {
  let mut selected_label = placeholder
  for item in items {
    if item.id == selected {
      selected_label = item.label
      break
    }
  }
  let trigger = @views.button(
    ui_truncate(selected_label, (width - 36.0).max(20.0), 11.0),
    on_click=on_expanded_change(!expanded),
    style=mc_context_trigger_style(),
    icon=Some(@style.IconName::ChevronDown),
    width~,
    height=26.0,
    label_align=@core.TextAlign::TextStart,
  )
    .semantics_expanded(expanded~)
    .accessibility_label(label + ": " + selected_label)
  let rows : Array[@moui.View[Msg]] = []
  for item in items {
    rows.push(
      @views.button(
        item.label,
        on_click=item.message,
        style=ui_select_option_style(item.id == selected),
        height=30.0,
        label_align=@core.TextAlign::TextStart,
      )
        .semantics_selected(selected=item.id == selected)
        .accessibility_label(item.label),
    )
  }
  let content_height = (rows.length().to_double() * 32.0 - 2.0)
    .clamp(min=30.0, max=196.0)
  let menu = @views.scroll_view(
    @views.column(rows, spacing=2.0),
    height=content_height,
    shows_indicator=true,
  )
  let panel = @views.container(
    menu,
    height=content_height + 8.0,
    background=ui_surface(),
    corner_radius=8.0,
    border=Some(ui_edge(ui_border())),
    padding=4.0,
  ).shadow(app_theme().shadow_scale.md)
  let popup = @presentation.PresentationSpec::new(
    id="mc-select:\{label}:\{width.to_string()}",
    kind=@presentation.PresentationKind::Popover,
    content=panel,
    anchor=@presentation.PresentationAnchor::HostBase,
    placement=Some(
      @presentation.PresentationPlacement::new(
        candidates=[
          @presentation.PresentationPlacementCandidate::BelowStart,
          @presentation.PresentationPlacementCandidate::AboveStart,
        ],
        viewport_insets=@core.Insets::all(8.0),
      ),
    ),
    modality=@presentation.PresentationModality::NonModal,
    dismiss=@presentation.PresentationDismissPolicy::new(
      outside_tap=true,
      escape=true,
      system_back=true,
      host_close=true,
      message=Some(on_expanded_change(false)),
    ),
    transition=@presentation.PresentationTransition::Fade,
    presented=expanded,
    match_anchor_width=false,
  )
  @presentation.popup_host(trigger, [popup])
}

///|
fn mc_context_trigger_style() -> @views.ButtonStyle {
  let transparent = @core.Brush::solid(
    @core.Color::rgba(r=0.0, g=0.0, b=0.0, a=0.0),
  )
  let normal = @views.new_control_state_style(
    foreground=ui_muted(),
    background=transparent,
    radius=5.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_hover()),
    radius=5.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_selected()),
    radius=5.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=5.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn mc_full_page(model : Model) -> @moui.View[Msg] {
  let width = (mc_window_width.val - mc_rail_width - 1.0).max(420.0)
  ui_window_width.val = mc_window_width.val
  ui_window_height.val = mc_window_height.val
  ui_main_width.val = width
  ui_main_height.val = mc_window_height.val
  ui_body_padding.val = 20.0
  ui_scroll_height.val = (mc_window_height.val - mc_header_height - 20.0).max(
    280.0,
  )
  let header = mc_page_header(model)
  let body = page_body(model)
  let content = if terminal_focus_active(model) {
    @views.padding_edges(
      body,
      top=16.0,
      right=20.0,
      bottom=20.0,
      left=20.0,
    )
  } else if model.page == Today || model.page == BotDetail {
    // These pages own their scrollports and span the full main width, so the
    // centring wrapper would clip their columns.
    body
  } else {
    let side = ((width - 992.0) / 2.0).max(8.0)
    @views.scroll_view(
      @views.padding_edges(
        body,
        top=20.0,
        right=side,
        bottom=24.0,
        left=side,
      ),
      width~,
      height=(mc_window_height.val - mc_header_height - 1.0).max(240.0),
      request=@core.ScrollRequest::new(
        id=model.scroll_epoch + 401,
        offset=@core.Point::new(x=0.0, y=0.0),
      ),
      shows_indicator=true,
    )
  }
  @views.container(
    @views.column(
      [header, mc_hline(width), content],
      spacing=0.0,
      align=@style.CrossAlign::Start,
    ),
    width~,
    height=mc_window_height.val,
    background=ui_canvas(),
    padding=0.0,
  )
}

///|
fn mc_page_header(model : Model) -> @moui.View[Msg] {
  let title = match model.page {
    BotDetail => active_bot_identity(model).name
    Manage => model.manage_tab.label_in(model.lang)
    _ => model.page.label_in(model.lang)
  }
  let subtitle = match model.page {
    Today => tr(model.lang, "Everything waiting or running", "所有在等你和在跑的")
    BotDetail => model.bot_tab.label_in(model.lang)
    Manage => tr(model.lang, "Manage", "管理")
    Inbox => tr(model.lang, "Decisions and approvals", "决策与审批")
    Tasks => tr(model.lang, "Task ledger", "任务记录")
    Search => tr(model.lang, "Search sessions", "搜索会话")
    Settings => tr(model.lang, "Preferences and host", "偏好与主机")
    Workroom => tr(model.lang, "Chats", "对话")
  }
  let refresh = match page_refresh_msg(model) {
    Some(msg) =>
      mc_header_icon(
        model,
        "refresh-cw",
        tr(model.lang, "Refresh", "刷新"),
        msg,
        false,
        "mc-page-refresh",
      )
    None => @views.spacer()
  }
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          @views.column(
            [
              @views.text(
                ui_truncate(title, 420.0, 16.0),
                width=420.0,
                align=@core.TextAlign::TextStart,
                wrap=false,
                ellipsis=true,
              )
              .font(ui_font(16.0, 620))
              .foreground(ui_text_color()),
              @views.text(
                subtitle,
                align=@core.TextAlign::TextStart,
                wrap=false,
              )
              .font(ui_font(10.5, 400))
              .foreground(ui_muted()),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Start,
          ),
          @views.spacer(weight=1.0),
          @views.row(
            [
              mc_header_icon(
                model,
                "search",
                tr(model.lang, "Search", "搜索"),
                SelectPage(Search),
                model.page == Search,
                "mc-page-search",
              ),
              mc_header_icon(
                model,
                "panel-right",
                tr(model.lang, "Workspace", "工作区"),
                ToggleFloatWorkspace,
                model.float.open,
                "mc-page-float",
              ),
              refresh,
            ],
            spacing=4.0,
            align=@style.CrossAlign::Center,
          ),
        ],
        spacing=12.0,
        align=@style.CrossAlign::Center,
      ).frame(
        width=(mc_window_width.val - mc_rail_width - 1.0 - 40.0).max(0.0),
      ),
      top=0.0,
      right=16.0,
      bottom=0.0,
      left=24.0,
    ),
    width=(mc_window_width.val - mc_rail_width - 1.0).max(420.0),
    height=mc_header_height,
    background=ui_header_bg(),
    padding=0.0,
  )
}


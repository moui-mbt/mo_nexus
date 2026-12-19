///|
/// Floating workspace presentation. The overlay is a sibling of the shell, not
/// a page: it never changes the route, reuses the workroom's Agent model and
/// the focused terminal's PTY view, and owns only local note presentation.
///
/// Layout: one 44pt band (drag handle, flat tabs, +, close) over a hairline,
/// then the pane. Note and terminal panes sit directly on the island surface;
/// the island itself carries the one elevation shadow of the shell.

///|
let float_band_height : Double = 44.0

///|
let float_hairline : Double = 1.0

///|
let float_terminal_status_height : Double = 32.0

///|
let float_note_padding : Double = 16.0

///|
let float_frame_radius : Double = 10.0

///|
let float_tab_gap : Double = 2.0

///|
let float_tab_width_max : Double = 176.0

///|
/// Five tabs fit the band; beyond that the first four (plus the active tab
/// when it is further right) collapse the rest into the overflow menu.
let float_tab_max_visible : Int = 5

///|
let float_band_handle_width : Double = 20.0

///|
let float_band_edge_inset : Double = 12.0

///|
let float_control : Double = 28.0

///|
let float_band_gap_before_close : Double = 8.0

///|
let float_band_gap_before_plus : Double = 2.0

///|
let float_menu_width : Double = 214.0

///|
let float_menu_height : Double = 184.0

///|
let float_tabs_menu_width : Double = 224.0

///|
let float_note_menu_width : Double = 156.0

///|
let float_terminal_menu_width : Double = 172.0

///|
let float_resize_hit : Double = 28.0

///|
let float_resize_inset : Double = 8.0

///|
fn float_compact_theme() -> @core.Theme {
  let base = app_theme()
  base
  .with_layout_scale({
    ..base.layout_scale,
    control_height: 26.0,
    control_padding_x: 8.0,
  })
  .with_typography({ ..base.typography, control: ui_font(12.0, 500), })
}

///|
fn float_tab_theme(active : Bool) -> @core.Theme {
  let base = float_compact_theme()
  base.with_typography({
    ..base.typography,
    control: ui_font(if active { 13.0 } else { 12.0 }, if active { 600 } else {
      500
    }),
  })
}

///|
fn float_tab_button_style(active : Bool) -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let normal = @views.new_control_state_style(
    foreground=if active { ui_ink() } else { ui_muted() },
    background=transparent,
    radius=3.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_hover()),
    radius=3.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_selected()),
    radius=3.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=3.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn float_close_tab_button_style() -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let normal = @views.new_control_state_style(
    foreground=ui_muted(),
    background=transparent,
    radius=3.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_danger(),
    background=@core.Brush::solid(ui_danger().multiply_alpha(0.08)),
    radius=3.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_danger(),
    background=@core.Brush::solid(ui_danger().multiply_alpha(0.14)),
    radius=3.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=3.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn float_header_button_style() -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let normal = @views.new_control_state_style(
    foreground=ui_muted(),
    background=transparent,
    radius=3.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_hover()),
    radius=3.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_selected()),
    radius=3.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=3.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn float_plus_button_style(active : Bool) -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let normal = @views.new_control_state_style(
    foreground=if active { ui_ink() } else { ui_muted() },
    background=if active {
      @core.Brush::solid(ui_selected())
    } else {
      transparent
    },
    radius=3.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_ink(),
    background=@core.Brush::solid(ui_hover()),
    radius=3.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_ink(),
    background=@core.Brush::solid(ui_selected()),
    radius=3.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=3.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn float_menu_button_style() -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let normal = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=transparent,
    radius=4.0,
  )
  let hovered = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_hover()),
    radius=4.0,
  )
  let pressed = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=@core.Brush::solid(ui_selected()),
    radius=4.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=4.0,
  )
  @views.ButtonStyle::new(normal~, hovered~, pressed~, disabled~)
}

///|
fn float_menu_disabled_style() -> @views.ButtonStyle {
  let transparent = transparent_brush()
  let disabled = @views.new_control_state_style(
    foreground=ui_dim(),
    background=transparent,
    radius=4.0,
  )
  @views.ButtonStyle::new(
    normal=disabled,
    hovered=disabled,
    pressed=disabled,
    disabled~,
  )
}

///|
fn float_key_activates(event : @core.KeyboardEvent) -> Bool {
  event.pressed &&
  (event.key == "Enter" || event.key == " " || event.key == "Spacebar")
}

///|
fn float_sidebar_item(model : Model) -> @moui.View[Msg] {
  let label = tr(model.lang, "Workspace", "浮岛工作区")
  let active = model.float.open
  let hovered = model.hover_row == "nav:float"
  let tone = if active {
    ui_ink()
  } else if hovered {
    ui_text_color()
  } else {
    ui_muted()
  }
  let background = if active {
    ui_selected()
  } else if hovered {
    ui_hover()
  } else {
    clear_color()
  }
  let children : Array[@moui.View[Msg]] = [
    container(
      @views.empty(),
      width=2.0,
      height=14.0,
      background=if active { ui_ink() } else { clear_color() },
      corner_radius=1.0,
      padding=0.0,
    ),
    lucide_icon("panel-right", size=16.0, color=tone),
    @views.text(label, align=@core.TextAlign::TextStart)
    .font(ui_font(13.0, if active { 600 } else { 400 }))
    .foreground(tone),
    @views.spacer(weight=1.0),
  ]
  if active {
    children.push(ui_dot(ui_accent()))
  }
  @views.container(
    @views.padding_xy(
      @views.row(children, spacing=10.0, align=@style.CrossAlign::Center).frame(
        width=168.0,
      ),
      horizontal=8.0,
    ),
    height=32.0,
    background~,
    corner_radius=4.0,
    padding=0.0,
  )
  .on_tap(ToggleFloatWorkspace)
  .on_hover(fn(over) { HoverRow("nav:float", over) })
  .focusable()
  .on_key(fn(event) {
    if float_key_activates(event) {
      ToggleFloatWorkspace
    } else {
      FloatNoop
    }
  })
  .semantics_role(@core.SemanticsRole::Button)
  .semantics_expanded(expanded=active)
  .accessibility_label(label)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
fn float_tab_label(
  workspace : FloatWorkspace,
  tab : FloatTab,
  lang : Lang,
) -> String {
  match tab.kind {
    FloatNote =>
      match float_note_by_id(workspace, tab.note_id) {
        Some(note) => if note.title == "" { note.file_name } else { note.title }
        None => tr(lang, "Note", "笔记")
      }
    FloatAgent => tr(lang, "Agent", "Agent")
    FloatTerminal => tr(lang, "Terminal", "终端")
  }
}

///|
/// Tabs that keep a slot in the band. Up to five fit; with more, four are
/// shown plus the active tab when it sits past the fourth slot.
fn float_visible_tabs(workspace : FloatWorkspace) -> Array[FloatTab] {
  let tabs = workspace.tabs
  let count = tabs.length()
  if count <= float_tab_max_visible {
    return tabs.copy()
  }
  let mut active_index = -1
  let mut index = 0
  for tab in tabs {
    if tab.id == workspace.active_tab {
      active_index = index
    }
    index = index + 1
  }
  let visible : Array[FloatTab] = []
  let mut cursor = 0
  while cursor < float_tab_max_visible - 1 && cursor < count {
    visible.push(tabs[cursor])
    cursor = cursor + 1
  }
  if active_index >= float_tab_max_visible - 1 && active_index < count {
    visible.push(tabs[active_index])
  }
  visible
}

///|
fn float_tab_overflow(workspace : FloatWorkspace) -> Bool {
  workspace.tabs.length() > float_tab_max_visible
}

///|
/// Width of one band tab: the band is shared between the handle, the tabs, the
/// overflow trigger, + and the close control, so tabs shrink with the island
/// instead of wrapping.
fn float_tab_metric_width(
  workspace : FloatWorkspace,
  width : Double,
) -> Double {
  let count = float_visible_tabs(workspace).length()
  if count == 0 {
    return 0.0
  }
  let overflow = if float_tab_overflow(workspace) {
    float_control + float_tab_gap
  } else {
    0.0
  }
  // Handle + tabs + overflow trigger + + + close + the fixed gaps. The tab
  // gaps are subtracted before the split so the rounded-off slack never pushes
  // + into the close control.
  let fixed = float_band_handle_width +
    float_band_edge_inset +
    float_control +
    float_band_gap_before_close +
    float_control +
    float_band_gap_before_plus +
    overflow
  let area = (width - fixed - float_tab_gap * (count - 1).to_double()).max(
    0.0,
  )
  (area / count.to_double()).clamp(min=64.0, max=float_tab_width_max)
}

///|
fn float_tabs_total_width(
  workspace : FloatWorkspace,
  width : Double,
) -> Double {
  let count = float_visible_tabs(workspace).length()
  if count == 0 {
    return 0.0
  }
  count.to_double() * float_tab_metric_width(workspace, width) +
  float_tab_gap * (count - 1).to_double()
}

///|
fn float_band_overflow_x(workspace : FloatWorkspace, width : Double) -> Double {
  float_band_handle_width + float_tabs_total_width(workspace, width) +
  float_tab_gap
}

///|
fn float_band_plus_x(workspace : FloatWorkspace, width : Double) -> Double {
  let base = float_band_handle_width + float_tabs_total_width(workspace, width)
  let overflow = if float_tab_overflow(workspace) {
    float_control + float_tab_gap
  } else {
    0.0
  }
  base + overflow + float_band_gap_before_plus
}

///|
fn float_band_close_x(width : Double) -> Double {
  width - float_band_edge_inset - float_control
}

///|
/// One flat tab: icon and label on the band, a 2pt ink underline when active,
/// and a close control that appears for the active or hovered tab only.
fn float_tab_view(
  model : Model,
  tab : FloatTab,
  tab_width : Double,
) -> @moui.View[Msg] {
  let active = model.float.active_tab == tab.id
  let hovered = model.hover_row == "float-tab:" + tab.id
  let label = float_tab_label(model.float, tab, model.lang)
  let text_width = (tab_width - 66.0).max(24.0)
  let parts : Array[@moui.View[Msg]] = [
    lucide_icon(
      float_tab_lucide(tab),
      size=14.0,
      color=if active { ui_ink() } else { ui_muted() },
    ),
    @views.text(
      label,
      width=text_width,
      align=@core.TextAlign::TextStart,
      ellipsis=true,
    )
    .font(ui_font(if active { 13.0 } else { 12.0 }, if active { 600 } else {
      500
    }))
    .foreground(if active { ui_ink() } else { ui_muted() }),
  ]
  if active || hovered {
    parts.push(
      @views.button(
        "",
        on_click=FloatCloseTab(tab.id),
        style=float_close_tab_button_style(),
        icon=Some(@style.IconName::Close),
        width=22.0,
        height=22.0,
      )
      .theme(float_compact_theme())
      .accessibility_label(tr(model.lang, "Close tab ", "关闭标签 ") + label),
    )
  }
  let row = @views.row(parts, spacing=6.0, align=@style.CrossAlign::Center)
  let placed : Array[@views.Placed[Msg]] = []
  if hovered {
    placed.push(
      @views.place(
        container(
          @views.empty(),
          width=(tab_width - 4.0).max(0.0),
          height=36.0,
          background=ui_hover(),
          corner_radius=3.0,
          padding=0.0,
        ),
        x=2.0,
        y=4.0,
        width=(tab_width - 4.0).max(0.0),
        height=36.0,
      ),
    )
  }
  placed.push(
    @views.place(
      @views.padding_xy(row, horizontal=8.0),
      x=0.0,
      y=0.0,
      width=tab_width,
      height=float_band_height,
    ),
  )
  if active {
    placed.push(
      @views.place(
        container(
          @views.empty(),
          width=(tab_width - 24.0).max(0.0),
          height=2.0,
          background=ui_ink(),
          corner_radius=1.0,
          padding=0.0,
        ),
        x=12.0,
        y=(float_band_height - 2.0).max(0.0),
        width=(tab_width - 24.0).max(0.0),
        height=2.0,
      ),
    )
  }
  @views.stage(width=tab_width, height=float_band_height, placed)
  // The tab is one click target: its right-edge close zone wins over select.
  // A plain `.on_tap` would swallow clicks aimed at the nested close control,
  // so the hit point decides which action runs.
  .on_tap_with_frame(fn(position, frame) {
    let local_x = position.x - frame.origin.x
    if (active || hovered) && local_x >= tab_width - 34.0 {
      FloatCloseTab(tab.id)
    } else {
      FloatSelectTab(tab.id)
    }
  })
  .on_hover(fn(over) { HoverRow("float-tab:" + tab.id, over) })
  .focusable()
  .on_key(fn(event) {
    if float_key_activates(event) {
      FloatSelectTab(tab.id)
    } else if event.pressed &&
      (event.key == "Backspace" || event.key == "Delete") {
      // Keyboard close: focus a tab and delete it, without a permanent ×.
      FloatCloseTab(tab.id)
    } else {
      FloatNoop
    }
  })
  .semantics_role(@core.SemanticsRole::Tab)
  .semantics_selected(selected=active)
  .accessibility_label(tr(model.lang, "Open tab ", "打开标签 ") + label)
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
}

///|
/// One Lucide mark per tab kind, drawn at the band's hairline weight.
fn float_tab_lucide(tab : FloatTab) -> String {
  match tab.kind {
    FloatNote => "file-text"
    FloatAgent => "message-circle"
    FloatTerminal => "terminal"
  }
}

///|
/// The single 44pt band. The handle and the blank stretch drag the island;
/// tabs, +, » and × never start a drag. Every control is a 28pt ghost that
/// only gains a wash on hover.
fn float_band(model : Model, width : Double) -> @moui.View[Msg] {
  let workspace = model.float
  let plus_x = float_band_plus_x(workspace, width)
  let close_x = float_band_close_x(width)
  let handle = @views.container(
    lucide_icon("more-vertical", size=14.0, color=ui_dim()),
    width=float_band_handle_width,
    height=float_band_height,
    background=clear_color(),
    padding=0.0,
  )
  .on_drag(fn(event) {
    FloatHeaderDrag(event.phase, event.translation.x, event.translation.y)
  })
  .cursor(
    @core.CursorStyle::Icon(
      if model.float.dragging {
        @core.CursorIcon::CursorGrabbing
      } else {
        @core.CursorIcon::CursorGrab
      },
    ),
  )
  .accessibility_label(
    tr(model.lang, "Drag floating workspace", "拖动浮岛工作区"),
  )
  let placed : Array[@views.Placed[Msg]] = [
    @views.place(
      handle,
      x=0.0,
      y=0.0,
      width=float_band_handle_width,
      height=float_band_height,
    ),
  ]
  let tabs = float_visible_tabs(workspace)
  let tab_width = float_tab_metric_width(workspace, width)
  let mut tab_index = 0
  for tab in tabs {
    placed.push(
      @views.place(
        float_tab_view(model, tab, tab_width),
        x=float_band_handle_width +
        tab_index.to_double() * (tab_width + float_tab_gap),
        y=0.0,
        width=tab_width,
        height=float_band_height,
      ),
    )
    tab_index = tab_index + 1
  }
  if float_tab_overflow(workspace) {
    let overflow = @views.button(
      "",
      on_click=FloatTabsMenu(!workspace.tabs_menu_open),
      style=float_plus_button_style(workspace.tabs_menu_open),
      icon=Some(@style.IconName::Ellipsis),
      width=float_control,
      height=float_control,
    )
    .theme(float_compact_theme())
    .accessibility_label(tr(model.lang, "More tabs", "更多标签"))
    placed.push(
      @views.place(
        overflow,
        x=float_band_overflow_x(workspace, width),
        y=(float_band_height - float_control) / 2.0,
        width=float_control,
        height=float_control,
      ),
    )
  }
  let plus = @views.button(
      "",
      on_click=FloatMenu(!workspace.menu_open),
      style=float_plus_button_style(workspace.menu_open),
      icon=Some(@style.IconName::Plus),
      width=float_control,
      height=float_control,
    )
    .theme(float_compact_theme())
    .accessibility_label(tr(model.lang, "New tab", "新建标签"))
  placed.push(
    @views.place(
      plus,
      x=plus_x,
      y=(float_band_height - float_control) / 2.0,
      width=float_control,
      height=float_control,
    ),
  )
  let drag_start = (plus_x + float_control + float_band_gap_before_plus).min(
    close_x - 4.0,
  )
  let drag_width = (close_x - float_band_gap_before_close - drag_start).max(0.0)
  if drag_width > 0.0 {
    placed.push(
      @views.place(
        @views.container(
          @views.empty(),
          width=drag_width,
          height=float_band_height,
          background=clear_color(),
          padding=0.0,
        )
        .on_drag(fn(event) {
          FloatHeaderDrag(event.phase, event.translation.x, event.translation.y)
        })
        .cursor(
          @core.CursorStyle::Icon(
            if model.float.dragging {
              @core.CursorIcon::CursorGrabbing
            } else {
              @core.CursorIcon::CursorGrab
            },
          ),
        ),
        x=drag_start,
        y=0.0,
        width=drag_width,
        height=float_band_height,
      ),
    )
  }
  let close = @views.button(
      "",
      on_click=CloseFloatWorkspace,
      style=float_header_button_style(),
      icon=Some(@style.IconName::Close),
      width=float_control,
      height=float_control,
    )
    .theme(float_compact_theme())
    .accessibility_label(
      tr(model.lang, "Close floating workspace", "关闭浮岛工作区"),
    )
  placed.push(
    @views.place(
      close,
      x=close_x,
      y=(float_band_height - float_control) / 2.0,
      width=float_control,
      height=float_control,
    ),
  )
  @views.stage(width~, height=float_band_height, placed)
}

///|
fn float_menu_button(
  label : String,
  icon : @style.IconName,
  msg : Msg,
) -> @moui.View[Msg] {
  @views.button(
    label,
    on_click=msg,
    style=float_menu_button_style(),
    theme=float_compact_theme(),
    icon=Some(icon),
    width=float_menu_width - 20.0,
    height=28.0,
    label_align=@core.TextAlign::TextStart,
  ).semantics_role(@core.SemanticsRole::MenuItem)
}

///|
fn float_menu(model : Model) -> @moui.View[Msg] {
  let browser = @views.button(
      tr(model.lang, "Browser · Later", "浏览器 · 即将支持"),
      style=float_menu_disabled_style(),
      theme=float_compact_theme(),
      icon=Some(@style.IconName::Eye),
      width=float_menu_width - 20.0,
      height=28.0,
      label_align=@core.TextAlign::TextStart,
    )
    .disabled(disabled=true)
    .semantics_role(@core.SemanticsRole::MenuItem)
    .semantics_description(
      tr(
        model.lang,
        "Browser is not available in this build.",
        "此版本暂不支持浏览器。",
      ),
    )
    .accessibility_label(
      tr(model.lang, "Browser, coming later", "浏览器，即将支持"),
    )
  @views.container(
    @views.padding(
      @views.column(
        [
          @views.text(
            tr(model.lang, "New", "新建"),
            align=@core.TextAlign::TextStart,
          )
          .font(ui_font(12.0, 600))
          .foreground(ui_muted()),
          float_menu_button(
            tr(model.lang, "New note", "新建笔记"),
            @style.IconName::FileNew,
            FloatNewNote,
          ),
          float_menu_button(
            tr(model.lang, "New Agent conversation", "新建 Agent 对话"),
            @style.IconName::Chat,
            FloatNewAgent,
          ),
          float_menu_button(
            tr(model.lang, "New terminal", "新建终端"),
            @style.IconName::CodeInline,
            FloatNewTerminal,
          ),
          browser,
        ],
        spacing=2.0,
        align=@style.CrossAlign::Start,
      ),
      8.0,
    ),
    width=float_menu_width,
    height=float_menu_height,
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .semantics_role(@core.SemanticsRole::Menu)
  .accessibility_label(tr(model.lang, "New tab menu", "新建标签菜单"))
}

///|
/// Overflow menu for the tab band: every open tab can be switched to or
/// closed here, so a crowded band stays one line and keyboard users can still
/// reach every tab.
fn float_tabs_menu(model : Model) -> @moui.View[Msg] {
  let rows : Array[@moui.View[Msg]] = []
  for tab in model.float.tabs {
    let active = model.float.active_tab == tab.id
    let label = float_tab_label(model.float, tab, model.lang)
    let select = @views.button(
        label,
        on_click=FloatSelectTab(tab.id),
        style=float_tab_button_style(active),
        theme=float_tab_theme(active),
        width=float_tabs_menu_width - 56.0,
        height=26.0,
        label_align=@core.TextAlign::TextStart,
        ellipsis=true,
      )
      .semantics_role(@core.SemanticsRole::MenuItem)
      .accessibility_label(tr(model.lang, "Switch to ", "切换到 ") + label)
    let close = @views.button(
        "",
        on_click=FloatCloseTab(tab.id),
        style=float_close_tab_button_style(),
        icon=Some(@style.IconName::Close),
        width=24.0,
        height=24.0,
      )
      .theme(float_compact_theme())
      .accessibility_label(tr(model.lang, "Close tab ", "关闭标签 ") + label)
    rows.push(
      @views.row(
        [select, close, @views.spacer(weight=1.0)],
        spacing=2.0,
        align=@style.CrossAlign::Center,
      ).frame(width=float_tabs_menu_width - 16.0, height=26.0),
    )
  }
  let height = 8.0 +
    20.0 +
    rows.length().to_double() * 26.0 +
    (rows.length() - 1).to_double() * 2.0 +
    8.0
  @views.container(
    @views.padding(
      @views.column(
        [
          @views.text(
            tr(model.lang, "Tabs", "标签"),
            align=@core.TextAlign::TextStart,
          )
          .font(ui_font(12.0, 600))
          .foreground(ui_muted()),
          @views.column(rows, spacing=2.0, align=@style.CrossAlign::Start),
        ],
        spacing=4.0,
        align=@style.CrossAlign::Start,
      ),
      8.0,
    ),
    width=float_tabs_menu_width,
    height=height,
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .semantics_role(@core.SemanticsRole::Menu)
  .accessibility_label(tr(model.lang, "Tabs menu", "标签菜单"))
}

///|
fn float_empty_state(
  model : Model,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  @views.column(
    [
      @views.text(
        tr(model.lang, "No open tabs", "尚无打开标签"),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(18.0, 650))
      .foreground(ui_text_color()),
      @views.text(
        tr(
          model.lang,
          "Open a local note, the current Agent conversation, or the focused terminal from the + menu.",
          "从 + 菜单打开本地笔记、当前 Agent 对话或已聚焦的终端。",
        ),
        width~,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(13.0, 400))
      .foreground(ui_muted()),
      @views.row(
        [
          ui_primary(tr(model.lang, "New note", "新建笔记"), FloatNewNote),
          ui_ghost(tr(model.lang, "Agent", "Agent"), FloatNewAgent),
          ui_ghost(tr(model.lang, "Terminal", "终端"), FloatNewTerminal),
          @views.spacer(weight=1.0),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width~),
    ],
    spacing=10.0,
    align=@style.CrossAlign::Start,
  ).frame(width~, height~)
}

///|
fn float_note_state(note : FloatNote, lang : Lang) -> (String, @core.Color) {
  match note.state {
    FloatNoteSaved => (tr(lang, "Saved", "已保存"), ui_muted())
    FloatNoteSaving => (tr(lang, "Saving…", "正在保存…"), ui_muted())
    FloatNoteFailed(_) => (tr(lang, "Save failed", "保存失败"), ui_danger())
  }
}

///|
/// Borderless title field: the note title is content, not a form input, so it
/// keeps no box, no edge and no fill.
fn float_note_title_style() -> @style.TextFieldStyle {
  let normal = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=transparent_brush(),
    radius=0.0,
  )
  let focused = @views.new_control_state_style(
    foreground=ui_text_color(),
    background=transparent_brush(),
    radius=0.0,
  )
  let disabled = @views.new_control_state_style(
    foreground=ui_muted(),
    background=transparent_brush(),
    radius=0.0,
  )
  @style.TextFieldStyle::new(
    normal~,
    focused~,
    disabled~,
    placeholder_color=ui_muted(),
    cursor_color=ui_accent(),
    font=ui_font(18.0, 650),
  )
}

///|
fn float_note_block_label(note : FloatNote) -> String {
  @richtext.markdown_editor_active_block_label(
    note.session.source(),
    note.selection,
  )
}

///|
fn float_note_inline_active(note : FloatNote, marker : String) -> Bool {
  @richtext.markdown_editor_inline_marker_pair_at_caret(
    note.session.source(),
    note.selection.caret,
    marker,
  ) is Some(_)
}

///|
fn float_note_heading_short(label : String) -> String {
  match label {
    "Heading 1" => "H1"
    "Heading 2" => "H2"
    "Heading 3" => "H3"
    _ => "H"
  }
}

///|
fn float_note_list_short(label : String) -> String {
  match label {
    "Bullet list" => "•"
    "Ordered list" => "1."
    "Task list" => "☑"
    _ => "•"
  }
}

///|
fn float_note_toolbar_control(
  label : String,
  accessibility : String,
  msg : Msg,
  width : Double,
  active : Bool,
) -> @moui.View[Msg] {
  @views.button(
    label,
    on_click=msg,
    style=float_note_toolbar_button_style(active),
    theme=float_note_toolbar_theme(),
    width~,
    height=26.0,
  ).accessibility_label(accessibility)
}

///|
fn float_note_toolbar_icon_control(
  icon : @style.IconName,
  accessibility : String,
  msg : Msg,
  width : Double,
  active : Bool,
) -> @moui.View[Msg] {
  @views.button(
    "",
    on_click=msg,
    style=float_note_toolbar_button_style(active),
    theme=float_note_toolbar_theme(),
    icon=Some(icon),
    width~,
    height=26.0,
  ).accessibility_label(accessibility)
}

///|
fn float_note_toolbar(
  model : Model,
  note : FloatNote,
  width : Double,
) -> @moui.View[Msg] {
  let lang = model.lang
  let format = command => FloatNoteCommand(note.id, command)
  let block = float_note_block_label(note)
  let heading_active = block == "Heading 1" ||
    block == "Heading 2" ||
    block == "Heading 3"
  let list_active = block == "Bullet list" ||
    block == "Ordered list" ||
    block == "Task list"
  let heading = float_note_toolbar_control(
    float_note_heading_short(block) + " ▾",
    tr(lang, "Paragraph style", "段落样式"),
    FloatNoteMenu(if model.float.note_menu == "heading" { "" } else { "heading" }),
    44.0,
    heading_active,
  )
  let list = float_note_toolbar_control(
    float_note_list_short(block) + " ▾",
    tr(lang, "List style", "列表样式"),
    FloatNoteMenu(if model.float.note_menu == "list" { "" } else { "list" }),
    40.0,
    list_active,
  )
  let bold = float_note_toolbar_control(
    "B",
    tr(lang, "Bold, Cmd or Ctrl+B", "粗体，Cmd 或 Ctrl+B"),
    format(@richtext.MarkdownEditorCommand::Bold),
    24.0,
    float_note_inline_active(note, "**"),
  )
  let italic = float_note_toolbar_control(
    "I",
    tr(lang, "Italic, Cmd or Ctrl+I", "斜体，Cmd 或 Ctrl+I"),
    format(@richtext.MarkdownEditorCommand::Italic),
    24.0,
    float_note_inline_active(note, "*"),
  )
  let quote = float_note_toolbar_icon_control(
    @style.IconName::Quote,
    tr(lang, "Quote", "引用"),
    format(@richtext.MarkdownEditorCommand::Quote),
    26.0,
    block == "Quote",
  )
  let code = float_note_toolbar_icon_control(
    @style.IconName::CodeInline,
    tr(lang, "Inline code", "行内代码"),
    format(@richtext.MarkdownEditorCommand::Code),
    26.0,
    float_note_inline_active(note, "`"),
  )
  let link = float_note_toolbar_icon_control(
    @style.IconName::Link,
    tr(lang, "Insert link", "插入链接"),
    format(@richtext.MarkdownEditorCommand::Link),
    26.0,
    @richtext.markdown_editor_link_context(
      note.session.source(),
      note.selection,
    ) is Some(_),
  )
  let source = float_note_toolbar_control(
    tr(lang, "Source", "源码"),
    if note.source_mode {
      tr(lang, "Show formatted notes", "显示排版笔记")
    } else {
      tr(lang, "Show Markdown source", "显示 Markdown 源码")
    },
    FloatNoteSourceMode(note.id, !note.source_mode),
    50.0,
    note.source_mode,
  )
  @views.row(
    [
      heading,
      list,
      bold,
      italic,
      quote,
      code,
      link,
      @views.spacer(weight=1.0),
      source,
    ],
    spacing=4.0,
    align=@style.CrossAlign::Center,
  ).frame(width~, height=28.0)
}

///|
fn float_note_menu_item(
  label : String,
  msg : Msg,
  active : Bool,
) -> @moui.View[Msg] {
  @views.button(
    label,
    on_click=msg,
    style=float_note_toolbar_button_style(active),
    theme=float_note_toolbar_theme(),
    width=float_note_menu_width - 16.0,
    height=26.0,
    label_align=@core.TextAlign::TextStart,
  ).semantics_role(@core.SemanticsRole::MenuItem)
}

///|
fn float_note_heading_menu(model : Model, note : FloatNote) -> @moui.View[Msg] {
  let lang = model.lang
  let block = float_note_block_label(note)
  let paragraph = float_note_menu_item(
    tr(lang, "Paragraph", "正文"),
    FloatNoteCommand(note.id, @richtext.MarkdownEditorCommand::Paragraph),
    block == "Paragraph",
  )
  let rows : Array[@moui.View[Msg]] = [paragraph]
  let mut level = 1
  while level <= 3 {
    rows.push(
      float_note_menu_item(
        "H" + level.to_string(),
        FloatNoteCommand(
          note.id,
          @richtext.MarkdownEditorCommand::Heading(level),
        ),
        block == "Heading " + level.to_string(),
      ),
    )
    level = level + 1
  }
  @views.container(
    @views.padding(
      @views.column(rows, spacing=2.0, align=@style.CrossAlign::Start),
      6.0,
    ),
    width=float_note_menu_width,
    height=124.0,
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .semantics_role(@core.SemanticsRole::Menu)
  .accessibility_label(tr(model.lang, "Paragraph style menu", "段落样式菜单"))
}

///|
fn float_note_list_menu(model : Model, note : FloatNote) -> @moui.View[Msg] {
  let lang = model.lang
  let block = float_note_block_label(note)
  let items = [
    (
      tr(lang, "Bullet list", "无序列表"),
      @richtext.MarkdownEditorCommand::BulletList,
      "Bullet list",
    ),
    (
      tr(lang, "Ordered list", "有序列表"),
      @richtext.MarkdownEditorCommand::OrderedList,
      "Ordered list",
    ),
    (
      tr(lang, "Task list", "任务列表"),
      @richtext.MarkdownEditorCommand::TaskList,
      "Task list",
    ),
  ]
  let rows : Array[@moui.View[Msg]] = []
  for item in items {
    let (label, command, kind) = item
    rows.push(
      float_note_menu_item(
        label,
        FloatNoteCommand(note.id, command),
        block == kind,
      ),
    )
  }
  @views.container(
    @views.padding(
      @views.column(rows, spacing=2.0, align=@style.CrossAlign::Start),
      6.0,
    ),
    width=float_note_menu_width,
    height=96.0,
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .semantics_role(@core.SemanticsRole::Menu)
  .accessibility_label(tr(model.lang, "List style menu", "列表样式菜单"))
}

///|
fn float_note_pane(
  model : Model,
  note : FloatNote,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  let lang = model.lang
  let (state_label, state_tone) = float_note_state(note, lang)
  let inner_width = (width - float_note_padding * 2.0).max(0.0)
  let title_width = (inner_width - 88.0).max(80.0)
  let title_row = @views.row(
    [
      @views.text_field(
        note.title,
        on_input=fn(value) { FloatNoteTitleDraft(value) },
        placeholder=tr(model.lang, "Untitled note", "未命名笔记"),
        style=float_note_title_style(),
        width=title_width,
        height=32.0,
      )
      .accessibility_label(
        tr(model.lang, "Note title", "笔记标题") +
        " · " +
        note.file_name,
      ),
      @views.spacer(weight=1.0),
      @views.text(
        state_label,
        width=76.0,
        align=@core.TextAlign::TextEnd,
        wrap=false,
      )
      .font(ui_font(12.0, 500))
      .foreground(state_tone),
    ],
    spacing=8.0,
    align=@style.CrossAlign::Center,
  ).frame(width=inner_width, height=32.0)
  let toolbar = float_note_toolbar(model, note, inner_width)
  let has_message = model.float.message != ""
  let message_y = 32.0 + 6.0 + 28.0 + 8.0
  let editor_y = if has_message {
    message_y + 18.0 + 8.0
  } else {
    message_y
  }
  let editor_height = (height - editor_y).max(80.0)
  let editor_font = if note.source_mode {
    mono_font_lh(12.5, 400, 20.0)
  } else {
    ui_font_lh(13.0, 400, 22.0)
  }
  let editor = @richtext.controlled_markdown_session_editor(
    session=note.session,
    selection=note.selection,
    on_transaction=fn(transaction) { FloatNoteEdit(note.id, transaction) },
    placeholder=if note.source_mode {
      tr(
        model.lang,
        "Markdown source. Autosaves locally.",
        "Markdown 源码。本地自动保存。",
      )
    } else {
      tr(
        model.lang,
        "Write in Markdown. Formatting appears as you type.",
        "用 Markdown 书写，排版即时呈现。",
      )
    },
    size=@core.Size::new(width=inner_width, height=editor_height),
    font=editor_font,
    foreground=ui_text_color(),
    placeholder_color=ui_muted(),
    background=transparent_brush(),
    border=None,
    focused_border=None,
    cursor_color=ui_accent(),
    corner_radius=0.0,
    source_mode=note.source_mode,
    on_selection_change=Some(fn(caret, selection) {
      FloatNoteSelection(note.id, caret, selection)
    }),
    visible_viewport_height=editor_height,
    key=Some("float-note-editor:" + note.id),
  ).accessibility_label(tr(model.lang, "Note content", "笔记正文"))
  // The editor is placed first so the title row and toolbar paint above it.
  // The island is not a modal and does not move focus on open.
  let placed : Array[@views.Placed[Msg]] = [
    @views.place(
      editor,
      x=float_note_padding,
      y=editor_y,
      width=inner_width,
      height=editor_height,
    ),
    @views.place(
      title_row,
      x=float_note_padding,
      y=0.0,
      width=inner_width,
      height=32.0,
    ),
    @views.place(
      toolbar,
      x=float_note_padding,
      y=32.0 + 6.0,
      width=inner_width,
      height=28.0,
    ),
  ]
  if has_message {
    placed.push(
      @views.place(
        @views.text(
          model.float.message,
          width=inner_width,
          align=@core.TextAlign::TextStart,
          wrap=false,
          ellipsis=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_danger()),
        x=float_note_padding,
        y=message_y,
        width=inner_width,
        height=18.0,
      ),
    )
  }
  @views.stage(width~, height~, placed)
}

///|
fn float_agent_chat(model : Model) -> ChatProjection? {
  if model.selected_chat == "" {
    return None
  }
  chat_by_id(model.chats, model.selected_chat)
}

///|
fn float_agent_chat_state(model : Model, chat : ChatProjection) -> String {
  if model.chat_session_state != "" {
    model.chat_session_state
  } else {
    chat.agent_state
  }
}

///|
fn float_agent_status(model : Model) -> (String, @core.Color) {
  match float_agent_chat(model) {
    Some(chat) => {
      let state = float_agent_chat_state(model, chat)
      if state != "" {
        let base = status_label_in(state, model.lang)
        let reason = session_end_reason_label_in(
          chat_session_end_reason_display(model),
          model.lang,
        )
        (
          if reason == "" { base } else { base + " · " + reason },
          status_tone(state),
        )
      } else if chat.state != "" {
        (status_label_in(chat.state, model.lang), status_tone(chat.state))
      } else {
        (tr(model.lang, "idle", "空闲"), ui_muted())
      }
    }
    None =>
      match model.agent.session {
        Some(record) =>
          if record.state == "" {
            (tr(model.lang, "session", "会话"), ui_muted())
          } else {
            (status_label_in(record.state, model.lang), ui_success())
          }
        None => (tr(model.lang, "no session", "无会话"), ui_muted())
      }
  }
}

///|
fn float_agent_session_active(model : Model) -> Bool {
  match float_agent_chat(model) {
    Some(chat) => chat_session_active(float_agent_chat_state(model, chat))
    None => model.agent.session is Some(_)
  }
}

///|
fn float_agent_session_label(model : Model) -> String {
  match float_agent_chat(model) {
    Some(chat) =>
      if chat.agent_session_id == "" {
        tr(model.lang, "(none)", "（无）")
      } else {
        terminal_session_label(chat.agent_session_id)
      }
    None =>
      match model.agent.session {
        Some(record) => terminal_session_label(record.id)
        None => tr(model.lang, "(none)", "（无）")
      }
  }
}

///|
fn float_agent_message_entry(
  model : Model,
  message : @contracts.ChatMessage,
  bot : BotIdentity,
  width : Double,
) -> @moui.View[Msg] {
  let when = workroom_clock(message.created_at)
  let handoff = chat_message_is_handoff(message)
  let (label, role, tone, body_tone) = if message.role ==
    @contracts.CHAT_MESSAGE_ROLE_USER {
    (
      tr(model.lang, "You", "你"),
      tr(model.lang, "started the work", "发起工作"),
      ui_text_color(),
      ui_text_color(),
    )
  } else if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
    (
      bot.name,
      tr(model.lang, "agent", "智能体"),
      ui_text_color(),
      ui_text_color(),
    )
  } else if handoff {
    (
      tr(model.lang, "Agent handoff", "智能体交接"),
      tr(model.lang, "session boundary", "会话边界"),
      ui_accent(),
      ui_text_color(),
    )
  } else {
    (tr(model.lang, "System", "系统"), "", ui_muted(), ui_muted())
  }
  let content_width = if handoff { (width - 24.0).max(0.0) } else { width }
  let body = if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
    chat_visible_body(model, message.id, message.body)
  } else {
    message.body
  }
  let body_complete = message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT &&
    (message.id != model.chat_reveal_key ||
      model.chat_reveal_count >= message.body.char_length())
  let body_present = if body_complete && body != "" {
    @richtext.markdown_viewer(
      source=body,
      size=@core.Size::new(width=content_width, height=0.0),
      font=ui_font(13.0, 400),
      foreground=body_tone,
      key=Some("float-chat-body:" + message.id),
    )
  } else {
    @views.text(
      body,
      width=content_width,
      align=@core.TextAlign::TextStart,
      wrap=true,
    )
    .font(ui_font(13.0, if handoff { 500 } else { 400 }))
    .foreground(body_tone)
  }
  let content = @views.column(
    [
      @views.row(
        [
          @views.text(label, align=@core.TextAlign::TextStart)
          .font(ui_font(12.0, 620))
          .foreground(tone),
          @views.text(role, align=@core.TextAlign::TextStart)
          .font(ui_font(12.0, 400))
          .foreground(ui_muted()),
          @views.spacer(weight=1.0),
          if when == "" {
            @views.empty()
          } else {
            @views.text(when, align=@core.TextAlign::TextEnd)
            .font(mono_font(12.0, 400))
            .foreground(ui_muted())
          },
        ],
        spacing=6.0,
        align=@style.CrossAlign::Center,
      ).frame(width=content_width),
      body_present,
    ],
    spacing=4.0,
    align=@style.CrossAlign::Start,
  ).frame(width=content_width)
  if handoff {
    @views.container(
      @views.padding_xy(content, horizontal=12.0, vertical=9.0),
      width~,
      background=ui_accent_soft(),
      corner_radius=6.0,
      border=Some(ui_edge(ui_accent().multiply_alpha(0.28))),
      padding=0.0,
    )
  } else {
    content
  }
}

///|
fn float_agent_pane(
  model : Model,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  let chat = float_agent_chat(model)
  let bot = active_bot_identity(model)
  let switching = chat_agent_switching(model)
  let archived = selected_chat_archived(model)
  let revoked = selected_chat_access_revoked(model)
  let restored = selected_chat_access_restored(model)
  let blocked = archived || revoked
  let (status, status_tone) = if switching {
    (tr(model.lang, "switching", "切换中"), ui_accent())
  } else {
    float_agent_status(model)
  }
  let session_label = float_agent_session_label(model)
  let title = match chat {
    Some(record) => record.title
    None => tr(model.lang, "Agent conversation", "Agent 对话")
  }
  let header = @views.row(
    [
      lucide_icon("message-circle", size=14.0, color=ui_muted()),
      @views.text(bot.name, align=@core.TextAlign::TextStart)
      .font(ui_font(12.0, 600))
      .foreground(ui_text_color()),
      @views.text(
        title,
        width=(width - 250.0).max(80.0),
        align=@core.TextAlign::TextStart,
        wrap=false,
        ellipsis=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
      @views.spacer(weight=1.0),
      ui_dot(status_tone),
      @views.text(status, align=@core.TextAlign::TextEnd)
      .font(ui_font(12.0, 500))
      .foreground(status_tone),
      @views.text(session_label, align=@core.TextAlign::TextEnd)
      .font(mono_font(12.0, 400))
      .foreground(ui_muted()),
    ],
    spacing=8.0,
    align=@style.CrossAlign::Center,
  ).frame(width~, height=28.0)
  let session_active = float_agent_session_active(model) && !switching
  let needs_session = !float_agent_session_active(model)
  let notice_height = if needs_session { 58.0 } else { 0.0 }
  let feedback_text = if model.chat_error != "" {
    model.chat_error
  } else if switching {
    if model.chat_notice != "" {
      model.chat_notice
    } else {
      tr(
        model.lang,
        "Switching Agent to " + chat_switching_agent_label(model) + "...",
        "正在切换到智能体 " + chat_switching_agent_label(model) + "...",
      )
    }
  } else {
    model.chat_notice
  }
  let feedback_tone = if model.chat_error != "" {
    ui_danger()
  } else if switching {
    ui_accent()
  } else {
    ui_muted()
  }
  let has_feedback = feedback_text != ""
  // Reserve the header, two hairlines, the composer and action row, the
  // optional empty-session notice, feedback, and every 8pt column gap.
  // Reserving only the controls themselves lets the action row spill past the
  // overlay edge.
  let fixed_height = (if needs_session { 216.0 } else { 150.0 }) +
    (if has_feedback { 24.0 } else { 0.0 })
  let transcript_height = (height - fixed_height).max(36.0)
  let transcript_children : Array[@moui.View[Msg]] = []
  match chat {
    Some(record) => {
      if model.chat_messages.is_empty() {
        transcript_children.push(
          @views.text(
            if !model.chat_messages_loaded {
              tr(
                model.lang,
                "Loading Chat messages...",
                "正在加载对话消息...",
              )
            } else {
              tr(
                model.lang,
                "No messages yet. Send the first message below.",
                "尚无消息。请在下方发送第一条消息。",
              )
            },
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(12.0, 400))
          .foreground(ui_muted())
          .key("empty-thread"),
        )
      } else {
        if model.chat_loading_older {
          transcript_children.push(
            @views.text(
              tr(
                model.lang,
                "Loading older messages...",
                "正在加载更早的消息...",
              ),
              align=@core.TextAlign::TextStart,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted())
            .key("older-marker"),
          )
        } else if model.chat_history_exhausted {
          transcript_children.push(
            @views.text(
              tr(model.lang, "Start of conversation", "对话开头"),
              align=@core.TextAlign::TextStart,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted())
            .key("start-marker"),
          )
        }
        for message in model.chat_messages {
          if message.chat_id == record.id {
            transcript_children.push(
              float_agent_message_entry(model, message, bot, width).key(
                message.id,
              ),
            )
          }
        }
      }
      if chat_turn_is_streaming(model) {
        if model.chat_live_thinking != "" {
          transcript_children.push(
            @views.column(
              [
                @views.text(
                  tr(model.lang, "Thought", "思考"),
                  align=@core.TextAlign::TextStart,
                )
                .font(ui_font(12.0, 570))
                .foreground(ui_muted()),
                @views.text(
                  ui_truncate(model.chat_live_thinking, width, 10.0),
                  width~,
                  align=@core.TextAlign::TextStart,
                  wrap=false,
                  ellipsis=true,
                )
                .font(ui_font(12.0, 400))
                .foreground(ui_muted()),
              ],
              spacing=3.0,
              align=@style.CrossAlign::Start,
            ).frame(width~).key("live-thinking"),
          )
        } else if model.chat_live_answer == "" &&
          chat_session_active(model.chat_session_state) {
          transcript_children.push(
            @views.text(
              tr(model.lang, "Thinking...", "思考中..."),
              align=@core.TextAlign::TextStart,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_muted())
            .key("live-thinking"),
          )
        }
        if model.chat_live_answer != "" {
          let visible_answer = chat_visible_body(
            model,
            chat_reveal_live_key(model.chat_messages_chat),
            model.chat_live_answer,
          )
          transcript_children.push(
            @views.column(
              [
                @views.text(
                  bot.name + tr(model.lang, " · live", " · 实时"),
                  align=@core.TextAlign::TextStart,
                )
                .font(ui_font(12.0, 620))
                .foreground(ui_text_color()),
                if visible_answer.char_length() >
                  workroom_reveal_chunk_chars * 2 {
                  workroom_revealed_text_chunks(
                    visible_answer,
                    13.0,
                    ui_text_color(),
                    width~,
                  )
                } else {
                  @views.text(
                    visible_answer,
                    width~,
                    align=@core.TextAlign::TextStart,
                    wrap=true,
                  )
                  .font(ui_font(13.0, 400))
                  .foreground(ui_text_color())
                },
              ],
              spacing=4.0,
              align=@style.CrossAlign::Start,
            ).frame(width~).key("live-answer"),
          )
        }
      }
      if model.chat_pending_decision != "" {
        transcript_children.push(
          @views.column(
            [
              @views.text(
                tr(
                  model.lang,
                  "A Decision needs the owner. Open its detail to review it.",
                  "有一项决策需要所有者处理。打开决策详情查看。",
                ),
                width~,
                align=@core.TextAlign::TextStart,
                wrap=true,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_warning()),
              @views.row(
                [
                  ui_ghost_small(
                    tr(model.lang, "Review", "去处理"),
                    InboxOpenDecision(model.chat_pending_decision),
                  ),
                  @views.spacer(weight=1.0),
                ],
                spacing=8.0,
                align=@style.CrossAlign::Center,
              ).frame(width~),
            ],
            spacing=4.0,
            align=@style.CrossAlign::Start,
          ).frame(width~)
          .key("pending-decision"),
        )
      }
    }
    None => {
      let transcript = model.agent.transcript.trim_end().to_owned()
      let launch = model.agent.launch_prompt.trim().to_owned()
      if launch != "" {
        transcript_children.push(
          @views.text(
            tr(model.lang, "You · ", "你 · ") + launch,
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(12.0, 400))
          .foreground(ui_muted()),
        )
      }
      for prompt in model.agent.sent_prompts {
        transcript_children.push(
          @views.text(
            tr(model.lang, "You · ", "你 · ") + prompt,
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(12.0, 400))
          .foreground(ui_muted()),
        )
      }
      if transcript == "" {
        transcript_children.push(
          @views.text(
            tr(
              model.lang,
              "No reply yet. Replies appear here as continuous text.",
              "尚无回复。回复会在这里以连续正文显示。",
            ),
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(12.0, 400))
          .foreground(ui_muted()),
        )
      } else {
        transcript_children.push(
          @views.text(
            transcript,
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(13.0, 400))
          .foreground(ui_text_color()),
        )
      }
    }
  }
  let transcript_body = @views.column(
    transcript_children,
    spacing=8.0,
    align=@style.CrossAlign::Start,
  ).frame(width~)
  let transcript_view = @views.scroll_view(
    transcript_body,
    width~,
    height=transcript_height,
    request=@core.ScrollRequest::new(
      id=model.scroll_epoch + 401,
      offset=@core.Point::new(x=0.0, y=0.0),
    ),
    shows_indicator=true,
  )
  let composer = @views.text_area(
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
        "Reply in this Agent conversation. Sending uses the current Bot.",
        "在此 Agent 对话中回复。发送使用当前 Bot。",
      )
    },
    lines=2,
    variant=@style.TextFieldVariant::Filled,
    theme=field_theme(),
    width~,
    line_height=18.0,
  ).accessibility_label(tr(model.lang, "Agent reply", "Agent 回复"))
  let composer_actions : Array[@moui.View[Msg]] = [
    ui_primary(
      tr(model.lang, "Send", "发送"),
      ComposerSend,
      disabled=switching || blocked,
    ),
  ]
  if session_active {
    composer_actions.push(
      ui_danger_ghost(tr(model.lang, "Stop", "停止"), AgentStopSession),
    )
  }
  if switching {
    composer_actions.push(
      ui_state_pill(
        tr(model.lang, "Switching Agent", "正在切换智能体"),
        ui_accent(),
      ),
    )
  } else {
    composer_actions.push(
      @views.text(
        tr(model.lang, "↵ send · same session", "↵ 发送 · 同一会话"),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  }
  composer_actions.push(@views.spacer(weight=1.0))
  let children : Array[@moui.View[Msg]] = [header, ui_divider_soft()]
  if needs_session {
    let notice_text = match chat {
      Some(_) =>
        if archived {
          tr(
            model.lang,
            "This Chat is archived. New turns and Runs are disabled; the transcript stays available to read.",
            "此对话已归档，新的消息和运行已禁用；记录仍可查看。",
          )
        } else if revoked {
          tr(
            model.lang,
            "Project access was revoked. The Agent session ended and new turns/Runs are denied until the owner resolves the Decision in Needs you.",
            "此对话的项目访问已被撤销。智能体会话已结束，在所有者于“需要你”中处理该决策前，新的消息和运行都会被拒绝。",
          )
        } else if restored {
          tr(
            model.lang,
            "Project access was restored. Reply or start a fresh AgentSession; the ended session stays in history.",
            "项目访问已恢复。回复或启动新的智能体会话即可继续；已结束的会话保留在记录中。",
          )
        } else {
          tr(
            model.lang,
            "This Chat has no running Agent session. Start it to continue in the same Chat.",
            "此对话没有运行中的智能体会话。启动后可在同一对话中继续。",
          )
        }
      None =>
        tr(
          model.lang,
          "No active Agent session. This tab reuses the current Bot and composer; send below to start the existing Agent path.",
          "尚无活跃 Agent 会话。此标签复用当前 Bot 与输入框；在下方发送即可启动现有 Agent 路径。",
        )
    }
    let notice_action = match chat {
      Some(_) =>
        if blocked {
          @views.empty()
        } else {
          ui_ghost_small(
            tr(model.lang, "Start session", "启动会话"),
            ChatStartSession,
          )
        }
      None =>
        ui_ghost_small(tr(model.lang, "Start Chat", "开始对话"), NewChat)
    }
    children.push(
      @views.container(
        @views.padding_xy(
          @views.row(
            [
              @views.text(
                notice_text,
                width=(width - 120.0).max(180.0),
                align=@core.TextAlign::TextStart,
                wrap=true,
              )
              .font(ui_font(12.0, 400))
              .foreground(ui_muted()),
              @views.spacer(weight=1.0),
              notice_action,
            ],
            spacing=8.0,
            align=@style.CrossAlign::Center,
          ).frame(width~),
          horizontal=10.0,
        ),
        height=notice_height,
        background=ui_surface_alt(),
        corner_radius=4.0,
        border=Some(ui_edge(ui_border_soft())),
        padding=0.0,
      ),
    )
  }
  children.push(transcript_view)
  children.push(ui_divider_soft())
  children.push(composer)
  if has_feedback {
    children.push(
      @views.text(
        ui_truncate(feedback_text, width, 12.0),
        width~,
        align=@core.TextAlign::TextStart,
        wrap=false,
        ellipsis=true,
      )
      .font(ui_font(12.0, if model.chat_error != "" { 400 } else { 500 }))
      .foreground(feedback_tone)
      .key("agent-feedback"),
    )
  }
  children.push(
    @views.row(composer_actions, spacing=8.0, align=@style.CrossAlign::Center).frame(
      width~,
    ),
  )
  @views.column(children, spacing=8.0, align=@style.CrossAlign::Start).frame(
    width~,
    height~,
  )
}

///|
fn float_terminal_tone(state : TerminalState) -> @core.Color {
  match state {
    TerminalClosed => ui_dim()
    TerminalOpening => ui_warning()
    TerminalRunning => ui_accent()
    TerminalEnded => ui_warning()
    TerminalFailed => ui_danger()
  }
}

///|
/// Terminal pane: one 32pt status row on top of a full-bleed canvas. Stop is
/// only present while the PTY runs; Clear, Close, Open and Reconnect live in
/// the ⋯ menu. The shared-PTY note and session id are gone from the chrome.
fn float_terminal_pane(
  model : Model,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  match model.project.workspace {
    None =>
      @views.column(
        [
          @views.row(
            [
              lucide_icon("terminal", size=14.0, color=ui_muted()),
              @views.text(
                tr(model.lang, "Terminal", "终端"),
                align=@core.TextAlign::TextStart,
              )
              .font(ui_font(12.0, 600))
              .foreground(ui_text_color()),
              @views.spacer(weight=1.0),
              @views.text(
                tr(model.lang, "no project", "无项目"),
                align=@core.TextAlign::TextEnd,
              )
              .font(ui_font(12.0, 500))
              .foreground(ui_muted()),
            ],
            spacing=8.0,
            align=@style.CrossAlign::Center,
          ).frame(width~, height=28.0),
          ui_divider_soft(),
          @views.text(
            tr(
              model.lang,
              "Open a project first, then open its terminal. This tab does not invent a second terminal backend.",
              "请先打开项目，然后打开其终端。此标签不会创建第二套终端后端。",
            ),
            width~,
            align=@core.TextAlign::TextStart,
            wrap=true,
          )
          .font(ui_font(13.0, 400))
          .foreground(ui_muted()),
          if model.float.message == "" {
            @views.empty()
          } else {
            @views.text(
              model.float.message,
              width~,
              align=@core.TextAlign::TextStart,
              wrap=true,
            )
            .font(ui_font(12.0, 400))
            .foreground(ui_warning())
          },
        ],
        spacing=8.0,
        align=@style.CrossAlign::Start,
      ).frame(width~, height~)
    Some(record) => {
      let running = model.project.terminal_state == TerminalRunning
      let tone = float_terminal_tone(model.project.terminal_state)
      let status = if model.project.terminal_error != "" {
        model.project.terminal_error
      } else {
        terminal_state_label(model.project.terminal_state, model.lang)
      }
      let actions : Array[@moui.View[Msg]] = []
      if running {
        actions.push(
          @views.button(
            tr(model.lang, "Stop", "停止"),
            on_click=ProjectTerminalStop,
            style=danger_button_style(),
            width=52.0,
            height=26.0,
          ).theme(float_compact_theme()),
        )
      } else if model.project.terminal_state == TerminalClosed {
        actions.push(
          @views.button(
            tr(model.lang, "Open", "打开"),
            on_click=FloatOpenTerminal,
            style=primary_button_style(ui_ink()),
            width=52.0,
            height=26.0,
          ).theme(float_compact_theme()),
        )
      }
      actions.push(
        @views.button(
          "",
          on_click=FloatTerminalMenu(!model.float.terminal_menu_open),
          style=float_plus_button_style(model.float.terminal_menu_open),
          icon=Some(@style.IconName::Ellipsis),
          width=float_control,
          height=float_control,
        )
        .theme(float_compact_theme())
        .accessibility_label(
          tr(model.lang, "Terminal actions", "终端操作"),
        ),
      )
      let status_children : Array[@moui.View[Msg]] = [
        @views.text(record.name, align=@core.TextAlign::TextStart)
        .font(ui_font(12.0, 600))
        .foreground(ui_text_color()),
        ui_dot(tone),
        @views.text(
          status,
          width=(width - 290.0).max(80.0),
          align=@core.TextAlign::TextStart,
          wrap=false,
          ellipsis=true,
        )
        .font(ui_font(12.0, 500))
        .foreground(
          if model.project.terminal_error != "" {
            ui_danger()
          } else {
            tone
          },
        ),
        @views.spacer(weight=1.0),
      ]
      for action in actions {
        status_children.push(action)
      }
      let status_row = @views.padding_xy(
        @views.row(
          status_children,
          spacing=8.0,
          align=@style.CrossAlign::Center,
        ).frame(width=(width - 24.0).max(0.0), height=float_terminal_status_height),
        horizontal=12.0,
      )
      let canvas = terminal_canvas_full_bleed(
        model,
        width~,
        height~,
        corner_radius=float_frame_radius,
        label=tr(model.lang, "Floating terminal", "浮窗终端"),
      )
      @views.stage(width~, height~, [
        @views.place(canvas, x=0.0, y=0.0, width~, height~),
        @views.place(
          status_row,
          x=0.0,
          y=0.0,
          width~,
          height=float_terminal_status_height,
        ),
      ])
    }
  }
}

///|
fn float_terminal_menu_item(label : String, msg : Msg) -> @moui.View[Msg] {
  @views.button(
    label,
    on_click=msg,
    style=float_menu_button_style(),
    theme=float_compact_theme(),
    width=float_terminal_menu_width - 16.0,
    height=28.0,
    label_align=@core.TextAlign::TextStart,
  ).semantics_role(@core.SemanticsRole::MenuItem)
}

///|
fn float_terminal_menu_items(model : Model) -> Int {
  let base = 2
  match model.project.terminal_state {
    TerminalClosed | TerminalEnded | TerminalFailed => base + 1
    _ => base
  }
}

///|
fn float_terminal_menu_height(model : Model) -> Double {
  12.0 + float_terminal_menu_items(model).to_double() * 30.0
}

///|
fn float_terminal_menu(model : Model) -> @moui.View[Msg] {
  let items : Array[@moui.View[Msg]] = []
  match model.project.terminal_state {
    TerminalClosed =>
      items.push(
        float_terminal_menu_item(
          tr(model.lang, "Open terminal", "打开终端"),
          FloatOpenTerminal,
        ),
      )
    TerminalEnded | TerminalFailed =>
      items.push(
        float_terminal_menu_item(
          tr(model.lang, "Reconnect", "重新连接"),
          FloatTerminalReconnect,
        ),
      )
    _ => ()
  }
  items.push(
    float_terminal_menu_item(
      tr(model.lang, "Clear", "清空"),
      ProjectTerminalClear,
    ),
  )
  items.push(
    float_terminal_menu_item(
      tr(model.lang, "Close", "关闭"),
      ProjectTerminalClose,
    ),
  )
  @views.container(
    @views.padding(
      @views.column(items, spacing=2.0, align=@style.CrossAlign::Start),
      6.0,
    ),
    width=float_terminal_menu_width,
    height=float_terminal_menu_height(model),
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .semantics_role(@core.SemanticsRole::Menu)
  .accessibility_label(
    tr(model.lang, "Terminal actions menu", "终端操作菜单"),
  )
}

///|
fn float_body(
  model : Model,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  let inner_width = (width - float_note_padding * 2.0).max(0.0)
  let inner_height = (height - float_note_padding * 2.0).max(0.0)
  match float_active_tab(model.float) {
    Some(tab) =>
      match tab.kind {
        FloatNote =>
          match float_note_by_id(model.float, tab.note_id) {
            Some(note) => float_note_pane(model, note, width, height)
            None =>
              @views.padding(
                float_empty_state(model, inner_width, inner_height),
                float_note_padding,
              )
          }
        FloatAgent =>
          @views.padding(
            float_agent_pane(model, inner_width, inner_height),
            float_note_padding,
          )
        FloatTerminal => float_terminal_pane(model, width, height)
      }
    None =>
      @views.padding(
        float_empty_state(model, inner_width, inner_height),
        float_note_padding,
      )
  }
}

///|
fn float_resize_corner(model : Model) -> @moui.View[Msg] {
  @views.container(
    @views.icon_svg(
      "<svg viewBox=\"0 0 24 24\"><path d=\"M19 5 L5 19 M19 11 L11 19 M19 17 L17 19\"/></svg>",
      size=14.0,
      color=ui_dim(),
    ),
    width=float_resize_hit,
    height=float_resize_hit,
    background=clear_color(),
    corner_radius=3.0,
    padding=0.0,
  )
  .on_drag(fn(event) {
    FloatResizeDrag(event.phase, event.translation.x, event.translation.y)
  })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorNwseResize))
  .accessibility_label(
    tr(model.lang, "Resize floating workspace", "调整浮岛工作区大小"),
  )
}

///|
fn float_workspace_overlay(model : Model) -> @moui.View[Msg] {
  let width = model.float.width
  let height = model.float.height
  let body_y = float_band_height + float_hairline
  let body_height = (height - body_y - float_hairline).max(0.0)
  let placed : Array[@views.Placed[Msg]] = [
    // The pane comes first in the stage so the band paints above it; the
    // overlay never traps focus, so the shell and Chat stay usable while open.
    @views.place(
      float_body(model, width - float_hairline * 2.0, body_height),
      x=float_hairline,
      y=body_y,
      width=(width - float_hairline * 2.0).max(0.0),
      height=body_height,
    ),
    @views.place(
      float_band(model, width),
      x=0.0,
      y=0.0,
      width~,
      height=float_band_height,
    ),
    @views.place(
      ui_divider_soft(),
      x=0.0,
      y=float_band_height,
      width~,
      height=float_hairline,
    ),
  ]
  if ui_is_dark() {
    // Dark surface sits only 1.09:1 from paper, so the frame gains a 1pt
    // bright top edge instead of a brighter panel.
    placed.push(
      @views.place(
        container(
          @views.empty(),
          width=(width - 20.0).max(0.0),
          height=float_hairline,
          background=@core.Color::rgba(
            r=236.0 / 255.0,
            g=231.0 / 255.0,
            b=220.0 / 255.0,
            a=0.14,
          ),
          corner_radius=0.5,
          padding=0.0,
        ),
        x=10.0,
        y=0.0,
        width=(width - 20.0).max(0.0),
        height=float_hairline,
      ),
    )
  }
  if model.float.menu_open {
    let plus_x = float_band_plus_x(model.float, width)
    placed.push(
      @views.place(
        float_menu(model),
        x=(plus_x).min(width - float_menu_width - 12.0).max(12.0),
        y=body_y,
        width=float_menu_width,
        height=float_menu_height,
      ),
    )
  }
  if model.float.tabs_menu_open {
    let overflow_x = float_band_overflow_x(model.float, width)
    placed.push(
      @views.place(
        float_tabs_menu(model),
        x=(overflow_x).min(width - float_tabs_menu_width - 12.0).max(12.0),
        y=body_y,
        width=float_tabs_menu_width,
        height=(
          12.0 +
          20.0 +
          model.float.tabs.length().to_double() * 28.0
        ),
      ),
    )
  }
  match float_active_note(model.float) {
    Some(note) =>
      match model.float.note_menu {
        "heading" =>
          placed.push(
            @views.place(
              float_note_heading_menu(model, note),
              x=float_hairline + float_note_padding,
              y=body_y + 32.0 + 6.0 + 28.0 + 4.0,
              width=float_note_menu_width,
              height=124.0,
            ),
          )
        "list" =>
          placed.push(
            @views.place(
              float_note_list_menu(model, note),
              x=float_hairline + float_note_padding + 44.0 + 4.0,
              y=body_y + 32.0 + 6.0 + 28.0 + 4.0,
              width=float_note_menu_width,
              height=96.0,
            ),
          )
        _ => ()
      }
    None => ()
  }
  if model.float.terminal_menu_open {
    placed.push(
      @views.place(
        float_terminal_menu(model),
        x=(width - float_terminal_menu_width - 12.0).max(12.0),
        y=body_y + float_terminal_status_height,
        width=float_terminal_menu_width,
        height=float_terminal_menu_height(model),
      ),
    )
  }
  placed.push(
    @views.place(
      float_resize_corner(model),
      x=(width - float_resize_inset - float_resize_hit).max(0.0),
      y=(height - float_resize_inset - float_resize_hit).max(0.0),
      width=float_resize_hit,
      height=float_resize_hit,
    ),
  )
  @views.container(
    @views.stage(width~, height~, placed),
    width~,
    height~,
    background=ui_surface(),
    corner_radius=float_frame_radius,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .shadow(app_theme().shadow_scale.lg, radius=float_frame_radius)
  .theme(app_theme())
}

///|
/// The floating workspace above the shell. `float_window_layer` in
/// `bot_setup_view.mbt` wraps this for both shells. Clicking outside the
/// island does nothing: only the band's × closes it.
fn float_window_stage(
  model : Model,
  shell : @moui.View[Msg],
) -> @moui.View[Msg] {
  if !model.float.open {
    return shell
  }
  let overlay = float_workspace_overlay(model)
  // The position is re-clamped against the live viewport at draw time: a
  // window resize produces no model message, so the island would otherwise
  // stay parked outside the new window until the next float update.
  let x = float_clamped_x(model.float.width, model.float.x)
  let y = float_clamped_y(model.float.height, model.float.y)
  @views.stage(width=ui_window_width.val, height=ui_window_height.val, [
    @views.place(
      shell,
      x=0.0,
      y=0.0,
      width=ui_window_width.val,
      height=ui_window_height.val,
    ),
    @views.place(
      overlay,
      x~,
      y~,
      width=model.float.width,
      height=model.float.height,
    ),
  ]).theme(app_theme())
}

///|
/// Create-Bot wizard view (`bot_setup.mbt`). A centred dialog over the shell;
/// it reaches the window through `float_window_layer` and is drawn from the
/// shared `ui_*` tokens so it keeps the single-skin look. New copy is set at
/// 12pt or above (`docs/design-ui.md`, 创建 Bot).

///|
let bot_setup_panel_width : Double = 560.0

///|
/// Height of the two steps the owner fills in. Each step's content is shorter
/// than this, so nothing scrolls unless Advanced is open.
let bot_setup_form_height : Double = 460.0

///|
/// Height with Advanced open, which adds the software choice and two fields.
let bot_setup_advanced_height : Double = 620.0

///|
/// Heights of the two steps that only report progress or a failure.
let bot_setup_running_height : Double = 360.0

///|
let bot_setup_failed_height : Double = 300.0

///|
let bot_setup_header_height : Double = 52.0

///|
let bot_setup_footer_height : Double = 64.0

///|
/// Width of the dialog's inner column: panel width less the 24pt gutters.
let bot_setup_inner_width : Double = 512.0

///|
fn bot_setup_text(
  value : String,
  size : Double,
  weight : Int32,
  color : @core.Color,
) -> @moui.View[Msg] {
  @views.text(value, align=@core.TextAlign::TextStart)
  .font(ui_font(size, weight))
  .foreground(color)
}

///|
fn bot_setup_wrapped(
  value : String,
  width : Double,
  color : @core.Color,
) -> @moui.View[Msg] {
  @views.text(value, width~, align=@core.TextAlign::TextStart, wrap=true)
  .font(ui_font(12.0, 400))
  .foreground(color)
}

///|
/// Labelled single-line input at the wizard's type sizes.
fn bot_setup_field(
  label : String,
  value : String,
  on_input : (String) -> Msg,
  placeholder : String,
  width : Double,
) -> @moui.View[Msg] {
  @views.column(
    [
      bot_setup_text(label, 12.0, 500, ui_muted()),
      @views.text_field(
        value,
        on_input~,
        placeholder~,
        style=ui_field_style(),
        width~,
        height=34.0,
      ),
    ],
    spacing=6.0,
    align=@style.CrossAlign::Start,
  )
}

///|
/// Labelled multi-line input at the wizard's type sizes.
fn bot_setup_area(
  label : String,
  value : String,
  on_input : (String) -> Msg,
  placeholder : String,
  width : Double,
  lines : Int32,
) -> @moui.View[Msg] {
  @views.column(
    [
      bot_setup_text(label, 12.0, 500, ui_muted()),
      @views.text_area(
        value,
        on_input~,
        placeholder~,
        lines~,
        variant=@style.TextFieldVariant::Filled,
        theme=field_theme(),
        width~,
        line_height=20.0,
      ),
    ],
    spacing=6.0,
    align=@style.CrossAlign::Start,
  )
}

///|
/// Close control. It uses the "×" glyph, as the floating workspace tabs do:
/// the icon set's `x` reads as a chevron at this size.
fn bot_setup_close_button(model : Model) -> @moui.View[Msg] {
  let hover_key = "bot-setup:close"
  let glyph = @views.text("×", align=@core.TextAlign::TextCenter)
    .font(ui_font(16.0, 400))
    .foreground(ui_text_color())
  let background = if model.hover_row == hover_key {
    ui_hover()
  } else {
    clear_color()
  }
  @views.container(
    @views.center(glyph, width=28.0, height=28.0),
    width=28.0,
    height=28.0,
    background~,
    corner_radius=4.0,
    padding=0.0,
  )
  .on_tap(BotSetupClose)
  .on_hover(fn(over) { HoverRow(hover_key, over) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(tr(model.lang, "Close", "关闭"))
}

///|
fn bot_setup_header(model : Model) -> @moui.View[Msg] {
  let setup = model.bot_setup
  let lang = model.lang
  let (step_text, step_color) = match setup.step {
    BotSetupTemplates => (tr(lang, "Step 1 of 3", "第 1 步，共 3 步"), ui_muted())
    BotSetupDetails => (tr(lang, "Step 2 of 3", "第 2 步，共 3 步"), ui_muted())
    BotSetupRunning => (tr(lang, "Step 3 of 3", "第 3 步，共 3 步"), ui_muted())
    BotSetupFailed => (tr(lang, "Not finished", "没有完成"), ui_danger())
  }
  let items : Array[@moui.View[Msg]] = [
    bot_setup_text(tr(lang, "New Bot", "新建 Bot"), 15.0, 600, ui_text_color()),
    @views.spacer(weight=1.0),
  ]
  if step_text != "" {
    items.push(bot_setup_text(step_text, 12.0, 500, step_color))
    // While the chain runs, the footer's Cancel is the single explicit exit.
    if setup.step != BotSetupRunning {
      items.push(bot_setup_close_button(model))
    }
  }
  @views.container(
    @views.padding_edges(
      @views.row(items, spacing=12.0, align=@style.CrossAlign::Center)
      .frame(width=bot_setup_inner_width),
      top=0.0,
      right=24.0,
      bottom=0.0,
      left=24.0,
    ),
    height=bot_setup_header_height,
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn bot_setup_template_card(
  model : Model,
  template : BotSetupTemplate,
  width : Double,
  height : Double,
) -> @moui.View[Msg] {
  let selected = model.bot_setup.template == template.id
  let hover_key = "bot-setup-tpl:" + template.id
  let hovered = model.hover_row == hover_key
  let name = bot_setup_template_name(template, model.lang)
  let inner = @views.column(
    [
      bot_setup_text(name, 13.0, 600, ui_text_color()),
      @views.text(
        bot_setup_template_purpose(template, model.lang),
        width=(width - 32.0).max(0.0),
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    ],
    spacing=4.0,
    align=@style.CrossAlign::Start,
  )
  @views.container(
    @views.padding_xy(inner, horizontal=16.0, vertical=12.0),
    width~,
    height~,
    // Selection is a fill plus an ink edge; no left accent bar.
    background=if selected {
      ui_selected()
    } else if hovered {
      ui_hover()
    } else {
      ui_surface()
    },
    corner_radius=6.0,
    border=Some(ui_edge(if selected { ui_ink() } else { ui_border_soft() })),
    padding=0.0,
  )
  .on_tap(BotSetupTemplate(template.id))
  .on_hover(fn(over) { HoverRow(hover_key, over) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .semantics_selected(selected~)
  .semantics_role(@core.SemanticsRole::Button)
  .accessibility_label(name)
}

///|
fn bot_setup_templates_step(model : Model) -> @moui.View[Msg] {
  let card_width = (bot_setup_inner_width - 12.0) / 2.0
  let rows : Array[@moui.View[Msg]] = [
    bot_setup_text(
      tr(
        model.lang,
        "Pick the closest template. Everything can be changed next.",
        "选一个最接近的模板，下一步都可以改。",
      ),
      12.0,
      400,
      ui_muted(),
    ),
  ]
  // Four role templates in a 2×2 grid, then the blank one across the width.
  for pair_index in 0..<2 {
    rows.push(
      @views.row(
        [
          bot_setup_template_card(
            model,
            bot_setup_templates[pair_index * 2],
            card_width,
            84.0,
          ),
          bot_setup_template_card(
            model,
            bot_setup_templates[pair_index * 2 + 1],
            card_width,
            84.0,
          ),
        ],
        spacing=12.0,
        align=@style.CrossAlign::Start,
      ),
    )
  }
  rows.push(
    bot_setup_template_card(
      model,
      bot_setup_templates[4],
      bot_setup_inner_width,
      64.0,
    ),
  )
  @views.column(rows, spacing=12.0, align=@style.CrossAlign::Start)
  .frame(width=bot_setup_inner_width)
}

///|
fn bot_setup_details_step(model : Model) -> @moui.View[Msg] {
  let setup = model.bot_setup
  let lang = model.lang
  let template_name = match bot_setup_template(setup.template) {
    Some(template) => bot_setup_template_name(template, lang)
    None => ""
  }
  let rows : Array[@moui.View[Msg]] = [
    @views.row(
      [
        bot_setup_text(tr(lang, "Template", "模板"), 12.0, 500, ui_muted()),
        bot_setup_text(template_name, 12.0, 600, ui_text_color()),
        @views.spacer(weight=1.0),
        ui_ghost_small(tr(lang, "Change", "更换"), BotSetupBack),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=bot_setup_inner_width),
    bot_setup_field(
      tr(lang, "Name", "名字"),
      setup.name,
      fn(value) { BotSetupName(value) },
      tr(lang, "e.g. Researcher", "例如：调研员"),
      bot_setup_inner_width,
    ),
    bot_setup_area(
      tr(lang, "What it does (one line)", "它做什么（一句）"),
      setup.purpose,
      fn(value) { BotSetupPurpose(value) },
      tr(
        lang,
        "This line stays with the Bot as its standing instructions.",
        "这句会一直作为它的职责。",
      ),
      bot_setup_inner_width,
      2,
    ),
    bot_setup_area(
      tr(lang, "First job (optional)", "第一件活（可选）"),
      setup.first_job,
      fn(value) { BotSetupFirstJob(value) },
      tr(
        lang,
        "Leave it empty and the Bot introduces itself, then asks what to do first.",
        "留空的话，它会先自我介绍，再问你先做什么。",
      ),
      bot_setup_inner_width,
      2,
    ),
    ui_advanced_control(
      lang,
      setup.advanced,
      BotSetupAdvanced(!setup.advanced),
    ),
  ]
  if setup.advanced {
    let segments : Array[@moui.View[Msg]] = []
    for software in bot_setup_software {
      segments.push(
        ui_choice_segment(
          software,
          setup.software == software,
          BotSetupSoftware(software),
        ),
      )
    }
    rows.push(
      @views.row(segments, spacing=4.0, align=@style.CrossAlign::Center),
    )
    rows.push(
      bot_setup_field(
        tr(lang, "Launch command", "启动命令"),
        setup.command,
        fn(value) { BotSetupCommand(value) },
        tr(
          lang,
          "Empty uses the default of the software above",
          "留空则使用上面软件的默认命令",
        ),
        bot_setup_inner_width,
      ),
    )
    rows.push(
      bot_setup_field(
        tr(lang, "Arguments", "参数"),
        setup.args,
        fn(value) { BotSetupArgs(value) },
        "",
        bot_setup_inner_width,
      ),
    )
  }
  @views.column(rows, spacing=14.0, align=@style.CrossAlign::Start)
  .frame(width=bot_setup_inner_width)
}

///|
/// One line of the chain: 0 pending, 1 in progress, 2 done.
fn bot_setup_progress_row(label : String, state : Int32) -> @moui.View[Msg] {
  let mark : @moui.View[Msg] = match state {
    2 => @views.lucide_icon("check", size=14.0, color=ui_success())
    1 => ui_dot(ui_info())
    _ => ui_dot(ui_border())
  }
  let items : Array[@moui.View[Msg]] = [
    @views.container(mark, width=16.0, height=16.0, padding=0.0),
    bot_setup_text(
      label,
      13.0,
      if state == 1 { 600 } else { 500 },
      if state == 0 { ui_muted() } else { ui_text_color() },
    ),
  ]
  if state == 1 {
    items.push(bot_setup_text("…", 13.0, 400, ui_muted()))
  }
  @views.row(items, spacing=10.0, align=@style.CrossAlign::Center)
  .frame(width=bot_setup_inner_width, height=32.0)
}

///|
fn bot_setup_running_step(model : Model) -> @moui.View[Msg] {
  let setup = model.bot_setup
  let lang = model.lang
  let stages = ["bot", "agent", "workspace", "chat"]
  let mut current = stages.length()
  for index, stage in stages {
    if stage == setup.stage {
      current = index
    }
  }
  let rows : Array[@moui.View[Msg]] = [
    @views.text(
      tr(lang, "Setting up \"", "正在创建「") +
      setup.name +
      tr(lang, "\"", "」"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(15.0, 600))
    .foreground(ui_text_color()),
  ]
  for index, stage in stages {
    let state = if index < current {
      2
    } else if index == current {
      1
    } else {
      0
    }
    rows.push(bot_setup_progress_row(bot_setup_stage_label(stage, lang), state))
  }
  rows.push(
    bot_setup_wrapped(
      tr(
        lang,
        "This usually takes a few seconds. The first Agent start can take longer.",
        "通常只要几秒钟。第一次启动 Agent 可能会久一点。",
      ),
      bot_setup_inner_width,
      ui_muted(),
    ),
  )
  @views.column(rows, spacing=8.0, align=@style.CrossAlign::Start)
  .frame(width=bot_setup_inner_width)
}

///|
fn bot_setup_failed_step(model : Model) -> @moui.View[Msg] {
  let lang = model.lang
  let hint = if bot_setup_retryable(model.bot_setup) {
    tr(lang, "You can retry this step.", "可以重试这一步。")
  } else {
    tr(
      lang,
      "Fix this Agent's launch settings, then send a message in the Chat.",
      "请修改这个 Agent 的启动设置，然后回到对话重新发送。",
    )
  }
  @views.column(
    [
      bot_setup_text(
        tr(lang, "Setup did not finish.", "创建没有完成。"),
        15.0,
        600,
        ui_danger(),
      ),
      // The host's reason is shown verbatim, without the RPC method.
      bot_setup_wrapped(
        model.bot_setup.error,
        bot_setup_inner_width,
        ui_text_color(),
      ),
      bot_setup_wrapped(hint, bot_setup_inner_width, ui_muted()),
    ],
    spacing=12.0,
    align=@style.CrossAlign::Start,
  ).frame(width=bot_setup_inner_width)
}

///|
fn bot_setup_body(model : Model, height : Double) -> @moui.View[Msg] {
  let content = match model.bot_setup.step {
    BotSetupTemplates => bot_setup_templates_step(model)
    BotSetupDetails => bot_setup_details_step(model)
    BotSetupRunning => bot_setup_running_step(model)
    BotSetupFailed => bot_setup_failed_step(model)
  }
  @views.scroll_view(
    @views.padding_xy(content, horizontal=24.0, vertical=16.0),
    width=bot_setup_panel_width,
    height~,
    request=@core.ScrollRequest::new(
      id=model.scroll_epoch + 501,
      offset=@core.Point::new(x=0.0, y=0.0),
    ),
    shows_indicator=true,
  )
}

///|
fn bot_setup_footer(model : Model) -> @moui.View[Msg] {
  let setup = model.bot_setup
  let lang = model.lang
  let mut hint = ""
  let mut hint_color = ui_muted()
  let buttons : Array[@moui.View[Msg]] = []
  match setup.step {
    BotSetupTemplates => {
      buttons.push(ui_ghost(tr(lang, "Cancel", "取消"), BotSetupClose))
      buttons.push(ui_primary(tr(lang, "Next", "下一步"), BotSetupNext))
    }
    BotSetupDetails => {
      if setup.error != "" {
        hint = setup.error
        hint_color = ui_danger()
      }
      buttons.push(ui_ghost(tr(lang, "Back", "上一步"), BotSetupBack))
      buttons.push(ui_primary(tr(lang, "Start", "开始"), BotSetupStart))
    }
    BotSetupRunning => {
      hint = tr(
        lang,
        "If you cancel now, the Bot that was already created stays.",
        "现在取消的话，已创建的 Bot 会保留。",
      )
      buttons.push(ui_ghost(tr(lang, "Cancel", "取消"), BotSetupClose))
    }
    BotSetupFailed => {
      // What to do next is said once, in the body above the host's reason.
      buttons.push(ui_ghost(tr(lang, "Close", "关闭"), BotSetupClose))
      if bot_setup_retryable(setup) {
        buttons.push(ui_primary(tr(lang, "Retry", "重试"), BotSetupRetry))
      } else {
        buttons.push(
          ui_primary(
            tr(lang, "Open Agent settings", "打开 Agent 设置"),
            BotSetupAgentsPage,
          ),
        )
      }
    }
  }
  // Reserve room for the buttons so a long hint wraps instead of pushing them
  // off the dialog.
  let hint_width = (bot_setup_inner_width - buttons.length().to_double() * 150.0)
    .max(200.0)
  let items : Array[@moui.View[Msg]] = [
    bot_setup_wrapped(hint, hint_width, hint_color),
    @views.spacer(weight=1.0),
  ]
  for button in buttons {
    items.push(button)
  }
  @views.container(
    @views.padding_edges(
      @views.row(items, spacing=8.0, align=@style.CrossAlign::Center)
      .frame(width=bot_setup_inner_width),
      top=0.0,
      right=24.0,
      bottom=0.0,
      left=24.0,
    ),
    height=bot_setup_footer_height,
    background=clear_color(),
    padding=0.0,
  )
}

///|
fn bot_setup_panel(model : Model) -> @moui.View[Msg] {
  let height = bot_setup_panel_height(model)
  let body_height = height -
    bot_setup_header_height -
    bot_setup_footer_height
  let divider_y = bot_setup_header_height
  let footer_y = height - bot_setup_footer_height
  @views.container(
    @views.stage(
      width=bot_setup_panel_width,
      height~,
      [
        @views.place(
          bot_setup_header(model),
          x=0.0,
          y=0.0,
          width=bot_setup_panel_width,
          height=bot_setup_header_height,
        ),
        @views.place(
          ui_divider(),
          x=0.0,
          y=divider_y,
          width=bot_setup_panel_width,
          height=1.0,
        ),
        @views.place(
          bot_setup_body(model, body_height - 2.0),
          x=0.0,
          y=divider_y + 1.0,
          width=bot_setup_panel_width,
          height=body_height - 2.0,
        ),
        @views.place(
          ui_divider(),
          x=0.0,
          y=footer_y - 1.0,
          width=bot_setup_panel_width,
          height=1.0,
        ),
        @views.place(
          bot_setup_footer(model),
          x=0.0,
          y=footer_y,
          width=bot_setup_panel_width,
          height=bot_setup_footer_height,
        ),
      ],
    ),
    width=bot_setup_panel_width,
    height~,
    background=ui_paper(),
    corner_radius=ui_island_radius,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  ).shadow(app_theme().shadow_scale.md)
}

///|
/// The dialog's height for the current step. It follows the content, so no
/// step shows a large empty area and Advanced does not clip its last field.
/// It never exceeds the window less the margin; the body scrolls when it would.
fn bot_setup_panel_height(model : Model) -> Double {
  let setup = model.bot_setup
  let height = match setup.step {
    BotSetupTemplates => bot_setup_form_height
    BotSetupDetails =>
      if setup.advanced {
        bot_setup_advanced_height
      } else {
        bot_setup_form_height
      }
    BotSetupRunning => bot_setup_running_height
    BotSetupFailed => bot_setup_failed_height
  }
  height.min(ui_window_height.val - ui_margin * 2.0)
}

///|
/// The wizard above the shell and the floating workspace. Nothing is layered
/// while the wizard is closed.
fn bot_setup_layer(model : Model, shell : @moui.View[Msg]) -> @moui.View[Msg] {
  if !model.bot_setup.open {
    return shell
  }
  let window_width = ui_window_width.val
  let window_height = ui_window_height.val
  // A flat scrim separates the dialog from the shell. It dismisses the
  // editable steps only: abandoning the running chain is an explicit action.
  let backdrop = @views.container(
    @views.empty(),
    width=window_width,
    height=window_height,
    background=ui_ink().multiply_alpha(0.16),
    padding=0.0,
  )
  let backdrop = if model.bot_setup.step == BotSetupRunning {
    backdrop
  } else {
    backdrop.on_tap(BotSetupClose)
  }
  @views.stage(
    width=window_width,
    height=window_height,
    [
      @views.place(
        shell,
        x=0.0,
        y=0.0,
        width=window_width,
        height=window_height,
      ),
      @views.place(
        backdrop,
        x=0.0,
        y=0.0,
        width=window_width,
        height=window_height,
      ),
      @views.place(
        bot_setup_panel(model),
        x=((window_width - bot_setup_panel_width) / 2.0).max(ui_margin),
        y=((window_height - bot_setup_panel_height(model)) / 2.0).max(ui_margin),
        width=bot_setup_panel_width,
        height=bot_setup_panel_height(model),
      ),
    ],
  ).theme(app_theme())
}

///|
/// The one full-window layer both shells end with: the floating workspace,
/// then the Create-Bot wizard, then the Decision detail sheet.
fn float_window_layer(model : Model, shell : @moui.View[Msg]) -> @moui.View[Msg] {
  inbox_decision_layer(
    model,
    bot_setup_layer(model, float_window_stage(model, shell)),
  )
}

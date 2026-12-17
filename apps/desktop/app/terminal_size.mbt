///|
/// App-owned terminal fallback geometry. The shared `moui_terminal` module
/// owns the emulator; these defaults and adapters belong to MoNexus because
/// they describe its terminal surface rather than terminal-cell semantics.
let terminal_default_cols : Int32 = 104

///|
let terminal_default_rows : Int32 = 20

///|
fn terminal_new_emulator() -> @terminal.TerminalEmulator {
  @terminal.TerminalEmulator::new(terminal_default_cols, terminal_default_rows)
}

///|
fn terminal_emulator_for_size(
  rows : Int32,
  cols : Int32,
) -> @terminal.TerminalEmulator {
  if @contracts.terminal_size_is_valid(rows, cols) {
    @terminal.TerminalEmulator::new(cols, rows)
  } else {
    terminal_new_emulator()
  }
}

///|
fn terminal_emulator_fit(
  emulator : @terminal.TerminalEmulator,
  rows : Int32,
  cols : Int32,
) -> @terminal.TerminalEmulator {
  if @contracts.terminal_size_is_valid(rows, cols) &&
    (emulator.screen().rows() != rows || emulator.screen().cols() != cols) {
    emulator.resize(cols, rows)
  }
  emulator
}

///|
/// PTY geometry follows the terminal canvas's visible text box. The canvas
/// insets its grid by half of this padding on each edge; row height is the
/// explicit 18pt cell grid.
let terminal_text_padding_x : Double = 20.0

///|
let terminal_text_padding_y : Double = 16.0

///|
/// The renderer's own text system supplies the terminal's monospace advance.
/// The core fallback estimate is narrower than real system monospace faces,
/// which made PTY columns overflow and clipped the last glyph of each run.
let terminal_cell_width_override : Ref[Double?] = Ref(None)

///|
/// Monospace faces settle near 0.6em per cell. This fallback keeps offscreen
/// scene renders and environments without a renderer text system from using
/// core's narrower 0.55em estimate; real desktop entries override it with the
/// renderer's measured advance.
let terminal_mono_nominal_advance_ratio : Double = 0.602

///|
fn terminal_cell_width_from_text_system(
  text_system : @core.TextSystem,
) -> Double {
  let measured = text_system.measure_text({
    text: "M",
    font: mono_font(12.5, 400),
    max_width: None,
    direction: @core.LeftToRight,
  })
  measured.size.width.max(1.0)
}

///|
pub fn configure_terminal_text_system(text_system : @core.TextSystem) -> Unit {
  terminal_cell_width_override.val = Some(
    terminal_cell_width_from_text_system(text_system),
  )
}

///|
fn terminal_cell_width() -> Double {
  match terminal_cell_width_override.val {
    Some(width) => width
    None => mono_font(12.5, 400).size * terminal_mono_nominal_advance_ratio
  }
}

///|
fn terminal_pty_size_insets(
  width : Double,
  height : Double,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
) -> (Int32, Int32) {
  let usable_width = (width - left - right).max(1.0)
  let usable_height = (height - top - bottom).max(1.0)
  let cols = (usable_width / terminal_cell_width())
    .to_int()
    .clamp(min=@contracts.TERMINAL_MIN_SIZE, max=@contracts.TERMINAL_MAX_SIZE)
  let rows = (usable_height / terminal_line_height)
    .to_int()
    .clamp(min=@contracts.TERMINAL_MIN_SIZE, max=@contracts.TERMINAL_MAX_SIZE)
  (rows, cols)
}

///|
fn terminal_pty_size_padded(
  width : Double,
  height : Double,
  pad_x : Double,
  pad_y : Double,
) -> (Int32, Int32) {
  terminal_pty_size_insets(width, height, pad_x, pad_y, pad_x, pad_y)
}

///|
fn terminal_pty_size_from_box(
  width : Double,
  height : Double,
) -> (Int32, Int32) {
  terminal_pty_size_padded(
    width,
    height,
    terminal_text_padding_x / 2.0,
    terminal_text_padding_y / 2.0,
  )
}

///|
fn terminal_focused_pty_size() -> (Int32, Int32) {
  terminal_pty_size_from_box(
    terminal_content_width(),
    terminal_canvas_height(false),
  )
}

///|
/// The floating terminal is full-bleed: the canvas spans the frame between its
/// two 1pt side borders, sits below the 44pt band (plus its hairline) and the
/// 32pt status row, and insets its text by 16pt on every edge. There is no
/// body padding, so the PTY box is computed from the canvas rectangle alone.
fn terminal_float_canvas_box(model : Model) -> (Double, Double) {
  let canvas_width = (model.float.width - float_hairline * 2.0).max(0.0)
  let body_height = (model.float.height - float_band_height -
    float_hairline * 2.0).max(0.0)
  (canvas_width, body_height)
}

///|
/// The status row covers the first 32pt of the full-bleed canvas, so the grid
/// starts 16pt below it; the bottom keeps a plain 16pt inset.
fn terminal_float_pty_size(model : Model) -> (Int32, Int32) {
  let (width, height) = terminal_float_canvas_box(model)
  terminal_pty_size_insets(width, height, 16.0, 48.0, 16.0, 16.0)
}

///|
fn terminal_target_size(model : Model) -> (Int32, Int32) {
  if float_terminal_visible(model) {
    terminal_float_pty_size(model)
  } else {
    terminal_focused_pty_size()
  }
}

///|
/// The only signal that advances the PTY geometry. Keeping the last requested
/// size in the model makes repeated viewport reports idempotent: a frame that
/// recomputes the same rows/cols emits no RPC, while a real change emits one.
fn terminal_resize_command(
  model : Model,
  rows : Int32,
  cols : Int32,
) -> MachineCommand? {
  if model.project.terminal_id == "" ||
    model.project.terminal_state != TerminalRunning ||
    !@contracts.terminal_size_is_valid(rows, cols) ||
    (
      rows == model.project.terminal_pty_rows &&
      cols == model.project.terminal_pty_cols
    ) {
    None
  } else {
    Some(ProjectTerminalResize(model.project.terminal_id, rows, cols))
  }
}

///|
/// Fit the shared emulator to the surface that now owns it and report the PTY
/// resize, if any. Used when floating and focused terminal surfaces hand the
/// same session back and forth.
fn terminal_fit_project(
  model : Model,
  rows : Int32,
  cols : Int32,
) -> (ProjectState, MachineCommand?) {
  let resize = terminal_resize_command(model, rows, cols)
  (
    {
      ..model.project,
      terminal_target_rows: rows,
      terminal_target_cols: cols,
      terminal_viewport_pending: false,
      terminal_pty_rows: if resize is Some(_) {
        rows
      } else {
        model.project.terminal_pty_rows
      },
      terminal_pty_cols: if resize is Some(_) {
        cols
      } else {
        model.project.terminal_pty_cols
      },
      terminal_emulator: terminal_emulator_fit(
        model.project.terminal_emulator,
        rows,
        cols,
      ),
    },
    resize,
  )
}

///|
fn terminal_focused_background_visible(model : Model) -> Bool {
  model.page == Manage &&
  model.project.terminal_focus &&
  model.project.workspace is Some(_)
}

///|
fn terminal_restore_focused_pty(
  model : Model,
) -> (ProjectState, MachineCommand?) {
  let (rows, cols) = terminal_focused_pty_size()
  terminal_fit_project(model, rows, cols)
}

///|
fn terminal_resize_commands(
  resize : MachineCommand?,
) -> Array[MachineCommand] {
  match resize {
    Some(command) => [command]
    None => []
  }
}

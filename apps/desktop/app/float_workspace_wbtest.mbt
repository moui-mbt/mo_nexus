///|
/// Walk a view tree to find any focus trap. The floating island is an overlay,
/// not a modal: an open island must leave the shell and Chat focusable.
fn float_wb_has_focus_trap(view : @moui.View[Msg]) -> Bool {
  if view.traps_focus() {
    return true
  }
  for child in view.children() {
    if float_wb_has_focus_trap(child) {
      return true
    }
  }
  false
}

///|
test "the floating overlay contains no focus trap" {
  let model = update(Model::new(), ToggleFloatWorkspace)
  let overlay = float_workspace_overlay(model)
  assert_false(float_wb_has_focus_trap(overlay))
}

///|
/// The real shell plus one keyed field outside the island, so a test can prove
/// that focus chosen outside survives an island rebuild.
fn float_wb_outside_focus_view(
  model : Model,
  environment : @core.ViewEnvironment,
) -> @moui.View[Msg] {
  @views.stage(width=1280.0, height=800.0, [
    @views.place(
      view(model, environment),
      x=0.0,
      y=0.0,
      width=1280.0,
      height=800.0,
    ),
    @views.place(
      @views.text_field(
        "outside",
        on_input=fn(_value) { FloatNoop },
        key="outside-focus",
        width=200.0,
        height=28.0,
      ),
      x=0.0,
      y=760.0,
      width=200.0,
      height=28.0,
    ),
  ])
}

///|
test "focus stays outside the open island across a rebuild" {
  let model = Model::new()
  let cell : Ref[Model] = Ref(model)
  let harness = @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (model, @moui.Effect::none()),
      update=(current, msg) => {
        let next = update(current, msg)
        cell.val = next
        (next, @moui.Effect::none())
      },
      view=(current, environment) => float_wb_outside_focus_view(
        current,
        environment,
      ),
    ),
    width=1280.0,
    height=800.0,
  )
  harness.tap_text("Workspace")
  assert_true(cell.val.float.open)
  // Focus a key outside the island; then rebuild from an island hover.
  assert_true(harness.runtime().focus_key("outside-focus"))
  assert_eq(harness.runtime().focused_text_input().text, "outside")
  let frame = match harness.text_frame("Workspace") {
    Some(frame) => frame
    None => fail("expected the Workspace row")
  }
  harness.dispatch(
    @core.Pointer(
      @core.PointerEvent::new(
        position=@core.Point::new(
          x=frame.origin.x + frame.size.width / 2.0,
          y=frame.origin.y + frame.size.height / 2.0,
        ),
        phase=@core.PointerPhase::Move,
      ),
    ),
  )
  assert_eq(cell.val.hover_row, "nav:float")
  assert_eq(harness.runtime().focused_text_input().text, "outside")
}

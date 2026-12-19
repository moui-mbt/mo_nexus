///|
/// The full Decision detail sheet (`inbox_detail_view.mbt`). Inbox is folded
/// into Today and the Bot homes' 需要你: a row shows at most two answers, while
/// the sheet carries the whole record without leaving the surface.

///|
fn inbox_detail_test_decision(
  options : Array[@contracts.DecisionOption],
) -> @contracts.DecisionRecord {
  @contracts.DecisionRecord::new(
    id="dec_test_many",
    kind=@contracts.DECISION_KIND_APPROVAL,
    title="Three ways to proceed",
    detail="Pick one path before the Bot continues.",
    session_id="",
    agent_id="",
    options~,
    created_at="2026-12-12T10:00:00Z",
  )
}

///|
fn inbox_detail_test_model(
  options : Array[@contracts.DecisionOption],
) -> Model {
  {
    ..Model::new(),
    page: Today,
    inbox: {
      ..InboxState::new(),
      decisions: [inbox_detail_test_decision(options)],
    },
  }
}

///|
test "an owner-level Decision row opens its full detail sheet over Today" {
  let model = inbox_detail_test_model(
    [
      @contracts.DecisionOption::new(option_id="a", name="A", kind=""),
      @contracts.DecisionOption::new(option_id="b", name="B", kind=""),
      @contracts.DecisionOption::new(option_id="c", name="C", kind=""),
    ],
  )
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Three ways to proceed"))
  assert_true(harness.has_text("Review"))
  harness.tap_text("Review")
  assert_true(harness.has_text("Decision details"))
  assert_true(harness.has_text("Pick one path before the Bot continues."))
  assert_true(harness.has_text("A"))
  assert_true(harness.has_text("B"))
  assert_true(harness.has_text("C"))
  assert_true(harness.has_text("Answer with text"))
  // Answering a preset option keeps the sheet open with its status message.
  harness.tap_text("A")
  assert_true(harness.has_text("answering..."))
  harness.tap_text("Close")
  assert_false(harness.has_text("Decision details"))
  assert_true(harness.has_text("Three ways to proceed"))
}

///|
test "a Decision without preset options answers with text in the sheet" {
  let base = inbox_detail_test_model([])
  let model = {
    ..base,
    inbox: { ..base.inbox, text: "ship option A only" },
  }
  let harness = work_test_harness(model)
  harness.tap_text("Three ways to proceed")
  assert_true(harness.has_text("Decision details"))
  assert_true(
    harness.has_text(
      "This Decision has no preset options; answer with text below.",
    ),
  )
  harness.tap_text("Answer with text")
  assert_true(harness.has_text("answering with text..."))
}

///|
test "leaving the surface closes the Decision sheet" {
  let base = inbox_detail_test_model([])
  let opened = update(base, InboxOpenDecision("dec_test_many"))
  assert_eq(opened.inbox.open_decision, "dec_test_many")
  let tasks = update(opened, SelectPage(Tasks))
  assert_eq(tasks.inbox.open_decision, "")
  let reopened = update(opened, InboxOpenDecision("dec_test_many"))
  let chat = update(reopened, SelectChat("cht_any"))
  assert_eq(chat.inbox.open_decision, "")
  assert_eq(update(opened, InboxCloseDecision).inbox.open_decision, "")
}

///|
test "starting a new Chat closes the Decision sheet" {
  let base = inbox_detail_test_model([])
  let opened = update(base, InboxOpenDecision("dec_test_many"))
  let next = update(opened, NewChat)
  assert_true(next.page == Workroom)
  assert_true(next.composing_new_chat)
  assert_eq(next.inbox.open_decision, "")
}

///|
test "Escape closes the Decision sheet through the runtime" {
  let base = inbox_detail_test_model([])
  assert_eq(decision_sheet_commands(base).length(), 0)
  let opened = update(base, InboxOpenDecision("dec_test_many"))
  let commands = decision_sheet_commands(opened)
  assert_eq(commands.length(), 1)
  match commands[0].command().shortcut {
    Some(shortcut) => assert_eq(shortcut.key, "Escape")
    None => fail("the Decision sheet command must advertise Escape")
  }
  match commands[0].message() {
    InboxCloseDecision => ()
    _ => fail("Escape must close the Decision sheet")
  }
  let state : Ref[Model] = Ref(opened)
  let harness = @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (state.val, @moui.Effect::none()),
      update=(current, msg) => {
        let next = update(current, msg)
        state.val = next
        (next, @moui.Effect::none())
      },
      view=(model, environment) => view(model, environment),
    ).with_commands(commands=model => decision_sheet_commands(model)),
    width=1280.0,
    height=800.0,
  )
  assert_true(harness.has_text("Decision details"))
  harness.dispatch(@core.Keyboard(@core.KeyboardEvent::new(key="Escape")))
  assert_eq(state.val.inbox.open_decision, "")
  assert_false(harness.has_text("Decision details"))
}

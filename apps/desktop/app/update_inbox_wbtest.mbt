///|
test "a free-text Decision answer needs text and clears the draft after sending" {
  let empty = update(Model::new(), InboxText("   "))
  let (blocked, no_commands) = update_full(empty, InboxSubmitText("dec_1"))
  assert_eq(no_commands.length(), 0)
  assert_true(blocked.inbox.message != "")

  let model = update(Model::new(), InboxText(" Ship it "))
  let (next, commands) = update_full(model, InboxSubmitText("dec_1"))
  assert_eq(commands.length(), 2)
  match commands[0] {
    DecisionRespond(decision_id, option_id, text, actor) => {
      assert_eq(decision_id, "dec_1")
      assert_eq(option_id, "")
      assert_eq(text, "Ship it")
      assert_eq(actor, "owner")
    }
    _ => fail("expected DecisionRespond")
  }
  match commands[1] {
    DecisionList("") => ()
    _ => fail("expected the Inbox to refresh")
  }
  assert_eq(next.inbox.text, "")
  assert_true(next.inbox.message != "")
}

///|
test "choosing an option does not leak the free-text draft into the answer" {
  let model = update(Model::new(), InboxText("typed in the Inbox"))
  let (next, commands) = update_full(model, InboxAnswer("dec_2", "allow_once"))
  assert_eq(commands.length(), 2)
  match commands[0] {
    DecisionRespond(decision_id, option_id, text, actor) => {
      assert_eq(decision_id, "dec_2")
      assert_eq(option_id, "allow_once")
      assert_eq(text, "")
      assert_eq(actor, "owner")
    }
    _ => fail("expected DecisionRespond")
  }
  assert_eq(next.inbox.text, "typed in the Inbox")
}

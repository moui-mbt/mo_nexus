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
    DecisionRespond(decision_id, option_id, text, actor, target_bot_id) => {
      assert_eq(decision_id, "dec_1")
      assert_eq(option_id, "")
      assert_eq(text, "Ship it")
      assert_eq(actor, "owner")
      assert_eq(target_bot_id, "")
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
    DecisionRespond(decision_id, option_id, text, actor, target_bot_id) => {
      assert_eq(decision_id, "dec_2")
      assert_eq(option_id, "allow_once")
      assert_eq(text, "")
      assert_eq(actor, "owner")
      assert_eq(target_bot_id, "")
    }
    _ => fail("expected DecisionRespond")
  }
  assert_eq(next.inbox.text, "typed in the Inbox")
}

///|
test "a refreshed pending list closes the Decision sheet once its record is gone" {
  let decision = @contracts.DecisionRecord::new(
    id="dec_open",
    kind=@contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED,
    title="Project access revoked",
    detail="Owner decision",
    session_id="asn_chat_a",
    agent_id="agent_1",
    options=[],
    created_at="2026-01-02T00:00:00Z",
  )
  let model = {
    ..Model::new(),
    inbox: {
      ..InboxState::new(),
      decisions: [decision],
      open_decision: "dec_open",
    },
  }
  let kept = update(model, InboxDecisions([decision]))
  assert_eq(kept.inbox.open_decision, "dec_open")
  let closed = update(kept, InboxDecisions([]))
  assert_eq(closed.inbox.open_decision, "")
}

///|
test "Inbox link and decision events load full history while other pages keep pending" {
  let snapshot : HostStatusSnapshot = {
    host_id: "host_test",
    version: "0.1.0-m1",
    ws_url: "ws://127.0.0.1:1234/ws",
    token_status: "present (host.json, never displayed)",
    state_dir: "/tmp/monexus-test",
    event_seq: 7L,
  }
  let inbox = update(Model::new(), SelectPage(Inbox))
  let (_, inbox_online) = update_full(inbox, LinkOnline(snapshot))
  assert_true(
    match inbox_online {
      [DecisionList("")] => true
      _ => false
    },
  )
  let (_, inbox_event) = update_full(
    inbox,
    EventArrived("decision.responded", 8L),
  )
  let mut inbox_full = false
  for command in inbox_event {
    match command {
      DecisionList("") => inbox_full = true
      _ => ()
    }
  }
  assert_true(inbox_full)

  let today = Model::new()
  let (_, today_online) = update_full(today, LinkOnline(snapshot))
  assert_true(
    match today_online {
      [DecisionList("pending")] => true
      _ => false
    },
  )
  let (_, today_event) = update_full(
    today,
    EventArrived("decision.responded", 8L),
  )
  let mut today_pending = false
  let mut today_full = false
  for command in today_event {
    match command {
      DecisionList("pending") => today_pending = true
      DecisionList("") => today_full = true
      _ => ()
    }
  }
  assert_true(today_pending)
  assert_false(today_full)
}

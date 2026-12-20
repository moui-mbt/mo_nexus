///|
/// Task / Run contract tests: the two state machines, slot accounting, JSON
/// round-trips and the verify[] parameter parsing. Pure — no SQLite.

///|
fn sample_task() -> TaskRecord {
  TaskRecord::new(
    id="tsk_test",
    title="ship M5",
    goal="tasks + runs",
    parent_id="",
    project_id="prj_test",
    agent_id="",
    workspace_id="wsp_test",
    verify=["moon test", "moon build"],
    created_at="2026-01-01T00:00:00Z",
    status=TASK_STATUS_READY,
  )
}

///|
fn sample_run() -> RunRecord {
  RunRecord::new(
    id="run_test",
    task_id="tsk_test",
    agent_id="",
    machine_id="",
    workspace_id="wsp_test",
    worktree_id="wt_test",
    mode=RUN_MODE_COMMAND,
    command="echo ok",
    prompt="",
    idempotency_key="task/tsk_test/0",
    created_at="2026-01-01T00:00:00Z",
  )
}

///|
test "run state machine: happy path through verifying" {
  assert_true(run_transition_allowed(RUN_STATUS_QUEUED, RUN_STATUS_RUNNING))
  assert_true(run_transition_allowed(RUN_STATUS_RUNNING, RUN_STATUS_VERIFYING))
  assert_true(run_transition_allowed(RUN_STATUS_VERIFYING, RUN_STATUS_SUCCEEDED))
  assert_true(
    run_transition_allowed(RUN_STATUS_VERIFYING, RUN_STATUS_WAITING_APPROVAL),
  )
  assert_true(
    run_transition_allowed(RUN_STATUS_WAITING_APPROVAL, RUN_STATUS_SUCCEEDED),
  )
  assert_true(
    run_transition_allowed(RUN_STATUS_WAITING_APPROVAL, RUN_STATUS_VERIFYING),
  )
  assert_true(
    run_transition_allowed(RUN_STATUS_WAITING_APPROVAL, RUN_STATUS_FAILED),
  )
  assert_true(run_transition_allowed(RUN_STATUS_RUNNING, RUN_STATUS_FAILED))
  assert_true(run_transition_allowed(RUN_STATUS_RUNNING, RUN_STATUS_CANCELLED))
  assert_true(run_transition_allowed(RUN_STATUS_QUEUED, RUN_STATUS_CANCELLED))
}

///|
test "run state machine: terminal and skipped states are rejected" {
  assert_true(!run_transition_allowed(RUN_STATUS_SUCCEEDED, RUN_STATUS_RUNNING))
  assert_true(!run_transition_allowed(RUN_STATUS_FAILED, RUN_STATUS_RUNNING))
  assert_true(!run_transition_allowed(RUN_STATUS_CANCELLED, RUN_STATUS_QUEUED))
  // Verifying is only reachable after the main step ran.
  assert_true(!run_transition_allowed(RUN_STATUS_QUEUED, RUN_STATUS_VERIFYING))
  assert_true(!run_transition_allowed(RUN_STATUS_RUNNING, RUN_STATUS_QUEUED))
  assert_true(run_status_is_terminal(RUN_STATUS_SUCCEEDED))
  // `lost` is not terminal: M6 recovery decides between retry and failure.
  assert_true(!run_status_is_terminal(RUN_STATUS_LOST))
  assert_true(!run_status_is_terminal(RUN_STATUS_WAITING_APPROVAL))
}

///|
test "only executing states occupy a machine slot" {
  assert_true(run_status_occupies_slot(RUN_STATUS_RUNNING))
  assert_true(run_status_occupies_slot(RUN_STATUS_VERIFYING))
  assert_true(run_status_occupies_slot(RUN_STATUS_WAITING_APPROVAL))
  assert_true(run_status_occupies_slot(RUN_STATUS_WAITING_INPUT))
  assert_true(!run_status_occupies_slot(RUN_STATUS_QUEUED))
  assert_true(!run_status_occupies_slot(RUN_STATUS_SUCCEEDED))
  assert_true(!run_status_occupies_slot(RUN_STATUS_CANCELLED))
}

///|
test "task state machine rolls up run statuses" {
  assert_true(task_transition_allowed(TASK_STATUS_DRAFT, TASK_STATUS_PLANNED))
  assert_true(task_transition_allowed(TASK_STATUS_PLANNED, TASK_STATUS_READY))
  assert_true(task_transition_allowed(TASK_STATUS_READY, TASK_STATUS_RUNNING))
  assert_true(task_transition_allowed(TASK_STATUS_RUNNING, TASK_STATUS_SUCCEEDED))
  assert_true(
    task_transition_allowed(TASK_STATUS_RUNNING, TASK_STATUS_WAITING_APPROVAL),
  )
  assert_true(
    task_transition_allowed(TASK_STATUS_WAITING_APPROVAL, TASK_STATUS_RUNNING),
  )
  assert_true(
    task_transition_allowed(TASK_STATUS_WAITING_OWNER, TASK_STATUS_RUNNING),
  )
  assert_true(task_transition_allowed(TASK_STATUS_RUNNING, TASK_STATUS_FAILED))
  assert_true(task_transition_allowed(TASK_STATUS_RUNNING, TASK_STATUS_CANCELLED))
  assert_true(!task_transition_allowed(TASK_STATUS_SUCCEEDED, TASK_STATUS_RUNNING))
  assert_true(!task_transition_allowed(TASK_STATUS_CANCELLED, TASK_STATUS_READY))
  assert_true(task_status_is_terminal(TASK_STATUS_SUCCEEDED))
  assert_true(task_status_is_terminal(TASK_STATUS_CANCELLED))
  assert_true(task_status_is_active(TASK_STATUS_RUNNING))
}

///|
test "task and run records round-trip through JSON" {
  let task = sample_task()
  let parsed_task = task_from_json(task.to_json())
  match parsed_task {
    Some(value) => {
      assert_eq(value.id, task.id)
      assert_eq(value.status, TASK_STATUS_READY)
      assert_eq(value.verify.length(), 2)
      assert_eq(value.verify[0], "moon test")
      assert_eq(value.parent_id, "")
    }
    None => fail("task JSON did not round-trip")
  }
  let run = sample_run()
  assert_eq(run.status, RUN_STATUS_QUEUED)
  let parsed_run = run_from_json(run.to_json())
  match parsed_run {
    Some(value) => {
      assert_eq(value.id, run.id)
      assert_eq(value.mode, RUN_MODE_COMMAND)
      assert_eq(value.command, "echo ok")
      assert_eq(value.idempotency_key, "task/tsk_test/0")
      assert_eq(value.status, RUN_STATUS_QUEUED)
    }
    None => fail("run JSON did not round-trip")
  }
}

///|
test "verify[] accepts an array or one command per line" {
  let from_array = verify_list_param(
    Map([
      (
        "verify",
        json_array([
          json_string("moon test"),
          json_string("  "),
          json_string("moon build"),
        ]),
      ),
    ]),
    "verify",
  )
  assert_eq(from_array.length(), 2)
  let from_text = verify_list_param(
    Map([("verify", json_string("moon test\n\nmoon build\n"))]),
    "verify",
  )
  assert_eq(from_text.length(), 2)
  assert_eq(from_text[1], "moon build")
  let missing = verify_list_param(Map([]), "verify")
  assert_eq(missing.length(), 0)
}

///|
test "search hits round-trip" {
  let hits : Array[SearchHit] = [
    { kind: "session", ref_id: "ses_1", title: "session", ts: "t1", snippet: "run ok" },
    { kind: "decision", ref_id: "dec_1", title: "verify", ts: "t2", snippet: "waived" },
  ]
  let parsed = parse_search_hits(search_hits_result(hits))
  match parsed {
    Ok(value) => {
      assert_eq(value.length(), 2)
      assert_eq(value[0].ref_id, "ses_1")
      assert_eq(value[1].kind, "decision")
    }
    Err(message) => fail("search hits did not round-trip: " + message)
  }
}

///|
fn json_has_key(json : @json.Json, key : String) -> Bool {
  match as_object(json) {
    Some(object) => object.get(key) is Some(_)
    None => false
  }
}

///|
test "chat Task round-trips its link, accept mode and review" {
  let review = TaskReview::new(
    outcome=TASK_REVIEW_ACCEPT,
    note="looks right",
    by="owner",
    at="2026-12-13T00:00:02Z",
    message_id="msg_2",
    message_digest="digest_2",
  )
  let record : TaskRecord = {
    ..TaskRecord::new(
      id="tsk_chat",
      title="morning brief",
      goal="summarise three pages",
      parent_id="",
      project_id="prj_chat",
      agent_id="",
      workspace_id="",
      verify=[],
      created_at="2026-12-13T00:00:00Z",
      status=TASK_STATUS_RUNNING,
      chat_id="cht_1",
      accept_mode=TASK_ACCEPT_MODE_HUMAN,
      assignee_bot_id="bot_1",
      review=Some(review),
    ),
  }
  let parsed = match task_from_json(record.to_json()) {
    Some(value) => value
    None => fail("chat Task did not round-trip")
  }
  assert_eq(parsed.chat_id, "cht_1")
  assert_eq(parsed.accept_mode, TASK_ACCEPT_MODE_HUMAN)
  assert_eq(parsed.assignee_bot_id, "bot_1")
  match parsed.review {
    Some(value) => {
      assert_eq(value.outcome, TASK_REVIEW_ACCEPT)
      assert_eq(value.message_id, "msg_2")
      assert_eq(value.message_digest, "digest_2")
    }
    None => fail("review did not round-trip")
  }
  // Ordinary Tasks keep their pre-W4 JSON: no chat keys, no review object.
  let plain = sample_task().to_json()
  assert_false(json_has_key(plain, "chat_id"))
  assert_false(json_has_key(plain, "accept_mode"))
  assert_false(json_has_key(plain, "review"))
  assert_false(json_has_key(plain, "agent_session_id"))
}

///|
test "P3 Chat Task and Run linkage round-trips without changing plain JSON" {
  let task = TaskRecord::new(
    id="tsk_chat_boundary",
    title="review pricing pages",
    goal="check the three pages",
    parent_id="",
    project_id="prj_1",
    agent_id="agent_1",
    workspace_id="ws_1",
    verify=[],
    created_at="2026-12-20T00:00:00Z",
    status=TASK_STATUS_RUNNING,
    chat_id="cht_1",
    accept_mode=TASK_ACCEPT_MODE_HUMAN,
    assignee_bot_id="bot_1",
    agent_session_id="asn_old",
  )
  let parsed_task = match task_from_json(task.to_json()) {
    Some(value) => value
    None => fail("linked chat Task did not round-trip")
  }
  assert_eq(parsed_task.chat_id, "cht_1")
  assert_eq(parsed_task.agent_session_id, "asn_old")
  assert_eq(parsed_task.assignee_bot_id, "bot_1")

  let run = RunRecord::new(
    id="run_chat_boundary",
    task_id="tsk_chat_boundary",
    agent_id="agent_1",
    machine_id="",
    workspace_id="ws_1",
    worktree_id="wt_1",
    mode=RUN_MODE_COMMAND,
    command="echo ok",
    prompt="",
    idempotency_key="chat-task/tsk_chat_boundary/0",
    created_at="2026-12-20T00:00:00Z",
    chat_id="cht_1",
    agent_session_id="asn_new",
  )
  let parsed_run = match run_from_json(run.to_json()) {
    Some(value) => value
    None => fail("linked Run did not round-trip")
  }
  assert_eq(parsed_run.chat_id, "cht_1")
  assert_eq(parsed_run.agent_session_id, "asn_new")

  let plain_task_json = sample_task().to_json()
  assert_false(json_has_key(plain_task_json, "agent_session_id"))
  let plain_run_json = sample_run().to_json()
  assert_false(json_has_key(plain_run_json, "chat_id"))
  assert_false(json_has_key(plain_run_json, "agent_session_id"))
}

///|
test "P3 Decision scope and risk serialize only when populated" {
  let plain = DecisionRecord::new(
    id="dec_plain_p3",
    kind=DECISION_KIND_APPROVAL,
    title="plain approval",
    detail="plain",
    session_id="",
    agent_id="agent_1",
    options=[],
    created_at="2026-12-20T00:00:00Z",
  )
  let plain_json = plain.to_json().stringify()
  for key in [
    "project_id", "bot_id", "chat_id", "agent_session_id", "risk",
  ] {
    assert_true(!plain_json.contains("\"" + key + "\""))
  }
  let risk_only = plain.with_project_scope(
    project_id="",
    bot_id="",
    chat_id="",
    agent_session_id="asn_1",
    risk="high",
  )
  let risk_json = risk_only.to_json().stringify()
  assert_true(risk_json.contains("\"agent_session_id\""))
  assert_true(risk_json.contains("\"risk\""))
  // A Decision without Project/Chat scope must not emit empty scope keys.
  assert_false(risk_json.contains("\"project_id\""))
  assert_false(risk_json.contains("\"bot_id\""))
  assert_false(risk_json.contains("\"chat_id\""))
  let parsed_risk = match decision_from_json(risk_only.to_json()) {
    Some(value) => value
    None => fail("risk-scoped Decision did not round-trip")
  }
  assert_eq(parsed_risk.agent_session_id, "asn_1")
  assert_eq(parsed_risk.risk, "high")

  let scoped = plain.with_project_scope(
    project_id="prj_1",
    bot_id="bot_1",
    chat_id="cht_1",
    agent_session_id="asn_1",
    risk="high",
  )
  let parsed = match decision_from_json(scoped.to_json()) {
    Some(value) => value
    None => fail("fully scoped Decision did not round-trip")
  }
  assert_eq(parsed.project_id, "prj_1")
  assert_eq(parsed.bot_id, "bot_1")
  assert_eq(parsed.chat_id, "cht_1")
  assert_eq(parsed.agent_session_id, "asn_1")
  assert_eq(parsed.risk, "high")
}

///|
test "unknown accept modes and review outcomes are rejected" {
  assert_true(task_accept_mode_is_known(""))
  assert_true(task_accept_mode_is_known(TASK_ACCEPT_MODE_HUMAN))
  assert_false(task_accept_mode_is_known("command"))
  assert_true(task_review_outcome_is_known(TASK_REVIEW_ACCEPT))
  assert_true(task_review_outcome_is_known(TASK_REVIEW_CHANGES))
  assert_true(task_review_outcome_is_known(TASK_REVIEW_REJECT))
  assert_false(task_review_outcome_is_known(""))
  assert_false(task_review_outcome_is_known("approve"))
  let bad = json_object([
    ("outcome", json_string("approve")),
    ("by", json_string("owner")),
  ])
  assert_true(task_review_from_json(bad) is None)
  match task_review_outcome_param(Map([("outcome", json_string("changes"))])) {
    Ok(value) => assert_eq(value, TASK_REVIEW_CHANGES)
    Err(message) => fail("changes outcome rejected: " + message)
  }
  match task_review_outcome_param(Map([("outcome", json_string("done"))])) {
    Ok(_) => fail("unknown outcome accepted")
    Err(_) => ()
  }
}

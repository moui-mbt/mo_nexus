///|
test "ACP prompt error fails the Run boundary" {
  let session = @contracts.AgentSessionRecord::new(
    id="ags_test",
    agent_id="agw_test",
    mode=@contracts.AGENT_MODE_ACP,
    cwd="/tmp",
    started_at="2026-12-02T00:00:00Z",
  )
  let completed : @contracts.AgentSessionRecord = {
    ..session,
    state: @contracts.AGENT_STATE_IDLE,
    stop_reason: @contracts.AGENT_STOP_END_TURN,
  }
  assert_eq(agent_turn_failure(completed), None)
  let failed : @contracts.AgentSessionRecord = {
    ..completed,
    stop_reason: @contracts.AGENT_STOP_ERROR,
    last_error: "mock exec-file failed",
  }
  match agent_turn_failure(failed) {
    Some(message) => assert_true(message.contains("agent turn failed"))
    None => fail("ACP prompt error was treated as a successful turn")
  }
}

///|
/// ADR-0022 whitebox tests: chat Tasks, the turn hook that settles them, and
/// the three owner review outcomes.

///|
fn w4_task_of(text : String) -> @contracts.TaskRecord raise {
  let result = bots_host_result(text)
  let object = match @contracts.as_object(result) {
    Some(value) => value
    None => fail("task result is not an object")
  }
  let task_json = match object.get("task") {
    Some(value) => value
    None => fail("task result has no task")
  }
  match @contracts.task_from_json(task_json) {
    Some(value) => value
    None => fail("task result is not a TaskRecord")
  }
}

///|
fn w4_review_params(
  client_request_id : String,
  task_id : String,
  outcome : String,
  note : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", @contracts.json_string(client_request_id)),
    ("task_id", @contracts.json_string(task_id)),
    ("outcome", @contracts.json_string(outcome)),
    ("note", @contracts.json_string(note)),
  ])
}

///|
async fn w4_chat_task(
  state : HostState,
  chat_id : String,
  client_request_id : String,
) -> @contracts.TaskRecord raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_TASK_CREATE,
      Map([
        ("client_request_id", @contracts.json_string(client_request_id)),
        ("title", @contracts.json_string("Morning brief")),
        ("goal", @contracts.json_string("Summarise three pricing pages")),
        ("chat_id", @contracts.json_string(chat_id)),
        (
          "accept_mode",
          @contracts.json_string(@contracts.TASK_ACCEPT_MODE_HUMAN),
        ),
        ("status", @contracts.json_string(@contracts.TASK_STATUS_RUNNING)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  w4_task_of(text)
}

///|
async fn w4_chat_fixture(
  state : HostState,
  seed : Int64,
  title : String,
) -> (@contracts.ChatRecord, String) raise {
  let bot = bots_host_bot()
  let bot_text = bots_host_create(
    state,
    "req_w4_bot_" + title,
    "cid_w4_bot_" + title,
    { ..bot, id: @contracts.new_bot_id(seed), name: "W4 " + title },
  ) catch {
    error => fail(error.to_string())
  }
  let created = match @contracts.bot_from_result(bots_host_result(bot_text)) {
    Ok(value) => value
    Err(message) => fail("bot.create: " + message)
  }
  let chat = @contracts.ChatRecord::new(
    id=@contracts.new_id("cht", seed + 1L),
    org_id=@contracts.ORG_LOCAL,
    title~,
    created_at="2026-12-13T00:00:00Z",
  )
  let chat_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_chat_" + title,
      @contracts.METHOD_CHAT_CREATE,
      @contracts.chat_create_params("cid_w4_chat_" + title, chat, created.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created_chat = match
    @contracts.chat_from_result(bots_host_result(chat_text)) {
    Ok(value) => value.chat
    Err(message) => fail("chat.create: " + message)
  }
  // The assistant message contract requires a Chat AgentSession
  // (`bots.validate_chat_message`), exactly like the production turn hook.
  let agent = bots_host_agent(created)
  let agent_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_agent_" + title,
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_w4_agent_" + title,
        created.id,
        agent,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created_agent = match
    @contracts.agent_from_result(bots_host_result(agent_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.create: " + message)
  }
  let session = @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(seed + 2L),
    chat_id=created_chat.id,
    agent_id=created_agent.id,
    permission_snapshot_hash="sha256:w4-test",
    started_at="2026-12-13T00:00:00Z",
  )
  match state.store.start_chat_agent_session(session, "owner", "2026-12-13T00:00:00Z") {
    Ok(_) => ()
    Err(message) => fail("cannot start Chat AgentSession: " + message)
  }
  (created_chat, session.id)
}

///|
async fn w4_append_reply(
  state : HostState,
  chat_id : String,
  session_id : String,
  seed : Int64,
  body : String,
) -> @contracts.ChatMessage raise {
  let timestamp = @contracts.format_rfc3339(@async.now())
  let message = @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", seed),
    chat_id~,
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    agent_session_id=session_id,
    body_ref="",
    body~,
    digest=@contracts.chat_message_digest(body, ""),
    created_at=timestamp,
  )
  match state.store.append_chat_message(message, timestamp) {
    Ok(_) => ()
    Err(error) => fail("cannot append assistant message: " + error)
  }
  state.mutex.acquire()
  settle_chat_task_on_reply_locked(state, chat_id, timestamp, reply_body=body)
  state.mutex.release()
  message
}

///|
test "a chat Task summary is the Bot reply, bounded and redacted" {
  assert_eq(
    chat_task_reply_summary("  Three pages done.  "),
    "Three pages done.",
  )
  let mut long = ""
  for _ in 0..<650 {
    long = long + "x"
  }
  let capped = chat_task_reply_summary(long)
  assert_eq(capped.to_array().length(), 601)
  assert_true(capped.contains("…"))
  let secret = "api_key=sk-1234567890abcdefghijklmnopqrstuvwxyz"
  let safe = chat_task_reply_summary(secret)
  assert_false(safe.contains("sk-1234567890"))
  assert_true(safe.contains("[redacted]"))
}

///|
async test "chat Task settles on a reply and accepts by owner review" {
  let state = host_test_state("/tmp/monexus-host-chat-task-test", false) catch {
    error => fail(error.to_string())
  }
  let (chat, chat_session) = w4_chat_fixture(state, 7_400L, "chat task") catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_w4_chat_task") catch {
    error => fail(error.to_string())
  }
  assert_eq(task.status, @contracts.TASK_STATUS_RUNNING)
  assert_eq(task.chat_id, chat.id)
  assert_eq(task.accept_mode, @contracts.TASK_ACCEPT_MODE_HUMAN)
  assert_true(task.assignee_bot_id != "")
  assert_eq(task.verify.length(), 0)
  // Nothing has been delivered yet, so accepting is refused.
  let early = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_early",
      @contracts.METHOD_TASK_REVIEW,
      w4_review_params("cid_w4_early", task.id, "accept", ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(early).message.contains("nothing has been delivered"),
  )
  let reply = w4_append_reply(state, chat.id, chat_session, 7_500L, "Three pages done.") catch {
    error => fail(error.to_string())
  }
  let settled = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_settled",
        @contracts.METHOD_TASK_GET,
        Map([
          ("client_request_id", @contracts.json_string("cid_w4_settled")),
          ("task_id", @contracts.json_string(task.id)),
        ]),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(settled.status, @contracts.TASK_STATUS_WAITING_APPROVAL)
  assert_eq(settled.result_summary, "Three pages done.")
  let accepted = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_accept",
        @contracts.METHOD_TASK_REVIEW,
        w4_review_params("cid_w4_accept", task.id, "accept", "looks right"),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(accepted.status, @contracts.TASK_STATUS_SUCCEEDED)
  assert_eq(accepted.result_summary, "Three pages done.")
  match accepted.review {
    Some(review) => {
      assert_eq(review.outcome, @contracts.TASK_REVIEW_ACCEPT)
      assert_eq(review.message_id, reply.id)
      assert_eq(review.by, "owner")
      assert_eq(review.note, "looks right")
    }
    None => fail("accept did not record a review")
  }
  let events = match state.store.load_events_since(0L, 1_000) {
    Ok(value) => value
    Err(message) => fail("cannot read events: " + message)
  }
  let mut reviewed = 0
  for event in events {
    if event.event_type == @contracts.EVENT_TASK_REVIEWED &&
      event.subject == task.id {
      reviewed = reviewed + 1
    }
  }
  assert_eq(reviewed, 1)
}

///|
async test "changes re-opens a chat Task and reject fails it" {
  let state = host_test_state("/tmp/monexus-host-chat-review-test", false) catch {
    error => fail(error.to_string())
  }
  let (chat, chat_session) = w4_chat_fixture(state, 7_600L, "changes") catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_w4_changes_create") catch {
    error => fail(error.to_string())
  }
  let _ = w4_append_reply(state, chat.id, chat_session, 7_700L, "Draft one") catch {
    error => fail(error.to_string())
  }
  // A changes review needs a note.
  let blank = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_blank",
      @contracts.METHOD_TASK_REVIEW,
      w4_review_params("cid_w4_blank", task.id, "changes", "  "),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(blank).message.contains("needs a note"))
  let reopened = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_changes",
        @contracts.METHOD_TASK_REVIEW,
        w4_review_params("cid_w4_changes_review", task.id, "changes", "add sources"),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(reopened.status, @contracts.TASK_STATUS_RUNNING)
  match reopened.review {
    Some(review) => assert_eq(review.outcome, @contracts.TASK_REVIEW_CHANGES)
    None => fail("changes did not record a review")
  }
  let _ = w4_append_reply(state, chat.id, chat_session, 7_800L, "Draft two") catch {
    error => fail(error.to_string())
  }
  let again = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_again",
        @contracts.METHOD_TASK_GET,
        Map([
          ("client_request_id", @contracts.json_string("cid_w4_again")),
          ("task_id", @contracts.json_string(task.id)),
        ]),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(again.status, @contracts.TASK_STATUS_WAITING_APPROVAL)
  assert_eq(again.result_summary, "Draft two")
  let rejected = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_reject",
        @contracts.METHOD_TASK_REVIEW,
        w4_review_params("cid_w4_reject", task.id, "reject", "wrong scope"),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(rejected.status, @contracts.TASK_STATUS_FAILED)
  // A terminal Task cannot be reviewed again.
  let late = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_late",
      @contracts.METHOD_TASK_REVIEW,
      w4_review_params("cid_w4_late", task.id, "accept", ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(late).message.contains("already failed"))
}

///|
async test "ordinary Tasks and malformed chat links are refused" {
  let state = host_test_state("/tmp/monexus-host-chat-task-guards", false) catch {
    error => fail(error.to_string())
  }
  let plain = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w4_plain",
        @contracts.METHOD_TASK_CREATE,
        Map([
          ("client_request_id", @contracts.json_string("cid_w4_plain")),
          ("title", @contracts.json_string("ordinary task")),
          ("status", @contracts.json_string(@contracts.TASK_STATUS_READY)),
        ]),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  let review = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_plain_review",
      @contracts.METHOD_TASK_REVIEW,
      w4_review_params("cid_w4_plain_review", plain.id, "accept", ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(review).message.contains("not under human acceptance"),
  )
  let (chat, _) = w4_chat_fixture(state, 7_900L, "guards") catch {
    error => fail(error.to_string())
  }
  let no_mode = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_no_mode",
      @contracts.METHOD_TASK_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_w4_no_mode")),
        ("title", @contracts.json_string("chat without acceptance")),
        ("chat_id", @contracts.json_string(chat.id)),
        ("status", @contracts.json_string(@contracts.TASK_STATUS_RUNNING)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(no_mode).message.contains("requires accept_mode human"),
  )
  let draft = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_chat_draft",
      @contracts.METHOD_TASK_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_w4_chat_draft")),
        ("title", @contracts.json_string("chat draft")),
        ("chat_id", @contracts.json_string(chat.id)),
        (
          "accept_mode",
          @contracts.json_string(@contracts.TASK_ACCEPT_MODE_HUMAN),
        ),
        ("status", @contracts.json_string(@contracts.TASK_STATUS_DRAFT)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(draft).message.contains("created running"))
  let with_verify = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w4_chat_verify",
      @contracts.METHOD_TASK_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_w4_chat_verify")),
        ("title", @contracts.json_string("chat verify")),
        ("chat_id", @contracts.json_string(chat.id)),
        (
          "accept_mode",
          @contracts.json_string(@contracts.TASK_ACCEPT_MODE_HUMAN),
        ),
        ("status", @contracts.json_string(@contracts.TASK_STATUS_RUNNING)),
        ("verify", @contracts.json_string("moon test")),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(with_verify).message.contains("cannot declare verify"),
  )
}

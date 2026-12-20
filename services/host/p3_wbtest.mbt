///|
/// ADR-0017 P3 whitebox tests: Chat Task/Run/Artifact linkage, Decision scope
/// and risk binding, fail-closed approval replay, and old-session Decision
/// expiry across session end and Project membership revocation.

///|
fn p3_run_of(text : String) -> @contracts.RunRecord raise {
  let result = bots_host_result(text)
  let object = match @contracts.as_object(result) {
    Some(value) => value
    None => fail("run result is not an object")
  }
  let run_json = match object.get("run") {
    Some(value) => value
    None => fail("run result has no run")
  }
  match @contracts.run_from_json(run_json) {
    Some(value) => value
    None => fail("run result is not a RunRecord")
  }
}

///|
fn p3_run_create_params(
  client_request_id : String,
  task_id : String,
  agent_id : String,
  command : String,
  idempotency_key : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", @contracts.json_string(client_request_id)),
    ("task_id", @contracts.json_string(task_id)),
    ("workspace_id", @contracts.json_string(HOST_TEST_RUN_WS)),
    ("mode", @contracts.json_string(@contracts.RUN_MODE_COMMAND)),
    ("command", @contracts.json_string(command)),
    ("agent_id", @contracts.json_string(agent_id)),
    ("idempotency_key", @contracts.json_string(idempotency_key)),
  ])
}

///|
fn p3_approve_audit_count(
  audits : Array[@contracts.AuditRecord],
  run_id : String,
) -> Int {
  let mut count = 0
  for record in audits {
    if record.action == "policy.approve" && record.run_id == run_id {
      count = count + 1
    }
  }
  count
}

///|
async fn p3_seed_chat_context(
  state : HostState,
  dir : String,
  project_id : String,
  seed : Int64,
  now : String,
) -> (
  @contracts.BotRecord,
  @contracts.AgentRecord,
  @contracts.ChatRecord,
  @contracts.AgentSession,
  String,
) raise {
  bots_host_seed_project(state, project_id, now) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_seed_bot(
    state,
    {
      ..bots_host_bot(),
      id: @contracts.new_bot_id(seed),
      name: "P3 Host Bot " + seed.to_string(),
      home: dir + "/p3-bot-home-" + seed.to_string(),
      created_at: now,
    },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  let agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(seed + 1L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="P3 Host Worker " + seed.to_string(),
    runtime_binding=bots_host_binding(["tests/agent/mock_acp_agent.mjs"]),
    created_at=now,
    specialty="test",
    tags=["p3"],
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let chat = @contracts.ChatRecord::new(
    id=@contracts.new_chat_id(seed + 2L),
    org_id=@contracts.ORG_LOCAL,
    title="P3 Project Chat " + seed.to_string(),
    created_at=now,
    project_id~,
  )
  let session_seed = @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(seed + 3L),
    chat_id=chat.id,
    agent_id=agent.id,
    permission_snapshot_hash="sha256:p3-" + seed.to_string(),
    started_at=now,
    project_id~,
  )
  let runtime_id = "rt_p3_" + seed.to_string()
  state.mutex.acquire()
  match
    state.store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id~,
        bot_id=bot.id,
        added_at=now,
        access=["repo:read"],
        reason="initial grant",
      ),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("cannot seed P3 membership: " + message)
    }
  }
  let created_agent = match
    state.store.create_agent(agent, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create P3 Agent: " + message)
    }
  }
  let created_chat = match
    state.store.create_chat(chat, [bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create P3 Chat: " + message)
    }
  }
  let started = match
    state.store.start_chat_agent_session(session_seed, "owner", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot start P3 AgentSession: " + message)
    }
  }
  let active = match
    state.store.update_chat_agent_session(
      started.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      runtime_id,
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot activate P3 AgentSession: " + message)
    }
  }
  state.chat_runtime_sessions.set(runtime_id, active.id)
  state.mutex.release()
  (bot, created_agent, created_chat, active, runtime_id)
}

///|
async test "P3 Chat Task/Run link to canonical AgentSession and approval Decisions bind scope and risk" {
  let dir = @fs.tmpdir(prefix="monexus-host-p3-link-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let state = host_test_state(dir + "/state", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-12-20T00:00:00Z"
  let project_id = @contracts.new_project_id(9_101L)
  let (bot, agent, chat, active, runtime_id) = p3_seed_chat_context(
    state,
    dir,
    project_id,
    9_102L,
    now,
  ) catch {
    error => fail(error.to_string())
  }
  host_test_put_run_workspace(state) catch {
    error => fail(error.to_string())
  }

  // Decision scope resolves the runtime handle to the canonical Chat session,
  // both through the live map and through the persisted runtime_session_id
  // after a restart.
  state.mutex.acquire()
  let mapped = decision_scope_locked(state, runtime_id, "", agent.id)
  state.chat_runtime_sessions.remove(runtime_id)
  let scanned = decision_scope_locked(state, runtime_id, "", agent.id)
  state.mutex.release()
  assert_eq(mapped.project_id, project_id)
  assert_eq(mapped.bot_id, bot.id)
  assert_eq(mapped.chat_id, chat.id)
  assert_eq(mapped.agent_session_id, active.id)
  assert_eq(scanned.project_id, project_id)
  assert_eq(scanned.bot_id, bot.id)
  assert_eq(scanned.chat_id, chat.id)
  assert_eq(scanned.agent_session_id, active.id)

  // A Chat Task records its Chat and canonical AgentSession boundary even
  // though the Chat remains the owner-facing link.
  let task = w4_chat_task(state, chat.id, "cid_p3_link_task") catch {
    error => fail(error.to_string())
  }
  assert_eq(task.chat_id, chat.id)
  assert_eq(task.agent_session_id, active.id)
  assert_eq(task.project_id, project_id)
  assert_eq(task.assignee_bot_id, bot.id)
  assert_eq(task.accept_mode, @contracts.TASK_ACCEPT_MODE_HUMAN)

  // A high-risk Run under the Chat Task carries the Chat and current canonical
  // AgentSession boundary, and its approval Decision binds Project/Bot/Chat/
  // AgentSession scope plus the risk label.
  let run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_run_approval",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_run_approval",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/approval-one",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let run = p3_run_of(run_text)
  assert_eq(run.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  assert_eq(run.task_id, task.id)
  assert_eq(run.chat_id, chat.id)
  assert_eq(run.agent_session_id, active.id)

  let pending_before = bots_host_decision_list(
    state,
    "cid_p3_pending_before_approve",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let run_approvals = pending_before.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL && record.run_id == run.id
  })
  assert_eq(run_approvals.length(), 1)
  let decision = run_approvals[0]
  assert_eq(decision.project_id, project_id)
  assert_eq(decision.bot_id, bot.id)
  assert_eq(decision.chat_id, chat.id)
  assert_eq(decision.agent_session_id, active.id)
  assert_eq(decision.risk, @contracts.RISK_HIGH)
  assert_eq(decision.session_id, "")
  assert_eq(decision.agent_id, agent.id)
  assert_true(decision.title.contains("Approval needed"))

  // Host-owned Run artifacts stay linked through run_id and never change the
  // Chat-scoped Decision boundary.
  let artifact_id = write_run_artifact(
    state,
    run.id,
    "run-output.log",
    "p3 output",
    "run_output",
    "text/plain",
  )
  assert_true(artifact_id.has_prefix("art_"))
  state.mutex.acquire()
  let artifacts_result = state.store.list_artifacts("")
  state.mutex.release()
  let artifacts = match artifacts_result {
    Ok(value) => value
    Err(message) => fail("list_artifacts failed: " + message)
  }
  let linked_artifacts = artifacts.filter(fn(record) {
    record.id == artifact_id
  })
  assert_eq(linked_artifacts.length(), 1)
  assert_eq(linked_artifacts[0].run_id, run.id)
  assert_true(linked_artifacts[0].uri.contains(run.id))

  // Prevent the real dispatcher from executing the approved command; the
  // approval still settles the host-owned Run transition exactly once.
  state.mutex.acquire()
  state.dispatching.val = true
  state.mutex.release()
  let approve_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_approve",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_approve",
        decision.id,
        @contracts.DECISION_OPTION_APPROVE,
        "approve the build clean",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let answered = match @contracts.decision_from_result(bots_host_result(approve_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond approve: " + message)
  }
  assert_eq(answered.status, @contracts.DECISION_STATUS_ANSWERED)
  assert_eq(answered.option_id, @contracts.DECISION_OPTION_APPROVE)
  assert_eq(answered.delivery_error, "")
  state.mutex.acquire()
  let run_after_result = state.store.get_run(run.id)
  state.mutex.release()
  match run_after_result {
    Ok(Some(value)) => assert_eq(value.status, @contracts.RUN_STATUS_QUEUED)
    Ok(None) => fail("approved Run disappeared")
    Err(message) => fail("get_run after approve failed: " + message)
  }
  let audits_after_approve = bots_host_audit_records(
    state,
    "cid_p3_audit_after_approve",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(p3_approve_audit_count(audits_after_approve, run.id), 1)

  // Replaying an already answered approval fails closed: no second transition,
  // no second audit and no re-execution.
  let replay_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_approve_replay",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_approve_replay",
        decision.id,
        @contracts.DECISION_OPTION_APPROVE,
        "approve again",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let replay_error = bots_host_error(replay_text)
  assert_eq(bots_host_error_kind(replay_error), "conflict")
  assert_true(replay_error.message.contains("already answered"))
  state.mutex.acquire()
  let run_after_replay_result = state.store.get_run(run.id)
  state.mutex.release()
  match run_after_replay_result {
    Ok(Some(value)) => assert_eq(value.status, @contracts.RUN_STATUS_QUEUED)
    Ok(None) => fail("replayed Run disappeared")
    Err(message) => fail("get_run after replay failed: " + message)
  }
  let audits_after_replay = bots_host_audit_records(
    state,
    "cid_p3_audit_after_replay",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(p3_approve_audit_count(audits_after_replay, run.id), 1)

  // A pending approval whose Run moved past waiting_approval is stale and
  // fails closed instead of authorizing or re-executing a terminal Run.
  let run_stale_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_run_stale",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_run_stale",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/approval-two",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let run_stale = p3_run_of(run_stale_text)
  assert_eq(run_stale.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  assert_eq(run_stale.chat_id, chat.id)
  assert_eq(run_stale.agent_session_id, active.id)
  let pending_stale = bots_host_decision_list(
    state,
    "cid_p3_pending_stale_run",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let stale_approvals = pending_stale.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == run_stale.id
  })
  assert_eq(stale_approvals.length(), 1)
  let stale_run_decision = stale_approvals[0]
  let moved = match
    transition_run(
      state,
      run_stale.id,
      @contracts.RUN_STATUS_FAILED,
      stop_reason=@contracts.STOP_REASON_APPROVAL_DENIED,
      summary="run moved past waiting_approval before the stale answer",
    ) {
    Ok(value) => value
    Err(message) => fail("cannot move the stale Run: " + message)
  }
  assert_eq(moved.status, @contracts.RUN_STATUS_FAILED)
  let stale_run_answer_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_approve_stale_run",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_approve_stale_run",
        stale_run_decision.id,
        @contracts.DECISION_OPTION_APPROVE,
        "approve stale run",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_run_error = bots_host_error(stale_run_answer_text)
  assert_eq(bots_host_error_kind(stale_run_error), "conflict")
  assert_true(stale_run_error.message.contains("approval decision is stale"))
  assert_true(stale_run_error.message.contains("run is already failed"))
  state.mutex.acquire()
  let stale_run_status_result = state.store.get_run(run_stale.id)
  let stale_run_decision_result = state.store.get_decision(stale_run_decision.id)
  state.mutex.release()
  match stale_run_status_result {
    Ok(Some(value)) => assert_eq(value.status, @contracts.RUN_STATUS_FAILED)
    Ok(None) => fail("stale Run disappeared")
    Err(message) => fail("get_run after stale approval failed: " + message)
  }
  match stale_run_decision_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_EXPIRED)
      assert_true(value.delivery_error.contains("approval decision is stale"))
      assert_true(value.delivery_error.contains("run is already failed"))
    }
    Ok(None) => fail("stale approval Decision disappeared")
    Err(message) => fail("get_decision after stale run answer failed: " + message)
  }
  let audits_after_stale_run = bots_host_audit_records(
    state,
    "cid_p3_audit_stale_run",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(p3_approve_audit_count(audits_after_stale_run, run_stale.id), 0)

  // A pending approval left behind by a session that ended or switched is
  // stale even while its Run still waits_approval; answering it expires the
  // Decision without queueing/dispatching the Run.
  let run_old_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_run_old_session",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_run_old_session",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/approval-three",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let run_old = p3_run_of(run_old_text)
  assert_eq(run_old.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  assert_eq(run_old.agent_session_id, active.id)
  let pending_old = bots_host_decision_list(
    state,
    "cid_p3_pending_old_session",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let old_approvals = pending_old.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL && record.run_id == run_old.id
  })
  assert_eq(old_approvals.length(), 1)
  let old_session_decision = old_approvals[0]
  assert_eq(old_session_decision.agent_session_id, active.id)
  let stale_timestamp = "2026-12-20T00:01:00Z"
  state.mutex.acquire()
  let ending_result = state.store.update_chat_agent_session(
    active.id,
    @contracts.AGENT_SESSION_STATE_ENDING,
    "",
    "",
    0,
    0,
    stale_timestamp,
  )
  state.mutex.release()
  match ending_result {
    Ok(value) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDING)
    Err(message) => fail("ending the Chat AgentSession failed: " + message)
  }
  state.mutex.acquire()
  let ended_result = state.store.end_chat_agent_session(
    active.id,
    @contracts.AGENT_SESSION_STATE_ENDED,
    @contracts.AGENT_SESSION_END_REASON_CANCELLED,
    "",
    "",
    stale_timestamp,
  )
  state.mutex.release()
  match ended_result {
    Ok(value) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDED)
    Err(message) => fail("ending the Chat AgentSession failed: " + message)
  }
  let stale_session_answer_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_approve_old_session",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_approve_old_session",
        old_session_decision.id,
        @contracts.DECISION_OPTION_APPROVE,
        "approve old session",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_session_error = bots_host_error(stale_session_answer_text)
  assert_eq(bots_host_error_kind(stale_session_error), "conflict")
  assert_true(stale_session_error.message.contains("approval decision is stale"))
  assert_true(stale_session_error.message.contains("AgentSession is already ended"))
  state.mutex.acquire()
  let old_run_status_result = state.store.get_run(run_old.id)
  let old_decision_result = state.store.get_decision(old_session_decision.id)
  state.mutex.release()
  match old_run_status_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
      assert_eq(value.agent_session_id, active.id)
      assert_eq(value.chat_id, chat.id)
    }
    Ok(None) => fail("old-session Run disappeared")
    Err(message) => fail("get_run after stale session answer failed: " + message)
  }
  match old_decision_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_EXPIRED)
      assert_true(value.delivery_error.contains("AgentSession is already ended"))
    }
    Ok(None) => fail("old-session approval Decision disappeared")
    Err(message) => {
      fail("get_decision after stale session answer failed: " + message)
    }
  }
  let audits_after_stale_session = bots_host_audit_records(
    state,
    "cid_p3_audit_stale_session",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(
    p3_approve_audit_count(audits_after_stale_session, run_old.id),
    0,
  )
}

///|
async test "P3 Project revocation expires old-session Decisions without a live runtime and keeps owner Decision actionable" {
  let dir = @fs.tmpdir(prefix="monexus-host-p3-revoke-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let state = host_test_state(dir + "/state", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-12-20T00:00:00Z"
  let project_id = @contracts.new_project_id(9_201L)
  let (bot, agent, chat, active, runtime_id) = p3_seed_chat_context(
    state,
    dir,
    project_id,
    9_202L,
    now,
  ) catch {
    error => fail(error.to_string())
  }
  host_test_put_run_workspace(state) catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_p3_revoke_task") catch {
    error => fail(error.to_string())
  }
  assert_eq(task.agent_session_id, active.id)
  let run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_revoke_run",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_revoke_run",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/revocation",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let run = p3_run_of(run_text)
  assert_eq(run.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  assert_eq(run.chat_id, chat.id)
  assert_eq(run.agent_session_id, active.id)
  let pending_before = bots_host_decision_list(
    state,
    "cid_p3_revoke_pending_before",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let approvals_before = pending_before.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL && record.run_id == run.id
  })
  assert_eq(approvals_before.length(), 1)
  let approval_decision = approvals_before[0]
  assert_eq(approval_decision.agent_session_id, active.id)
  assert_eq(approval_decision.chat_id, chat.id)

  // Seed a pending permission Decision tied to the old runtime handle. The
  // live runtime and its runtime->canonical map entry are both absent, which is
  // what the host sees after a restart before revocation converges.
  let permission_decision = @contracts.DecisionRecord::new(
    id=@contracts.new_id("dec", 9_203L),
    kind=@contracts.DECISION_KIND_PERMISSION,
    title="Permission request: shell",
    detail="old session requested shell access",
    session_id=runtime_id,
    agent_id=agent.id,
    options=[
      @contracts.DecisionOption::new(
        option_id="allow_once",
        name="Allow once",
        kind="allow_once",
      ),
    ],
    created_at=now,
  ).with_project_scope(
    project_id=project_id,
    bot_id=bot.id,
    chat_id=chat.id,
    agent_session_id=active.id,
  )
  state.mutex.acquire()
  state.chat_runtime_sessions.remove(runtime_id)
  let runtime_present = state.agent_sessions.contains(runtime_id)
  let appended = state.append_decision_event(
    @contracts.EVENT_DECISION_REQUESTED,
    permission_decision.id,
    @contracts.decision_payload(permission_decision),
    permission_decision,
  )
  state.mutex.release()
  assert_false(runtime_present)
  match appended {
    Ok(_) => ()
    Err(message) => fail("cannot seed pending permission Decision: " + message)
  }

  let remove_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_revoke",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_p3_revoke",
        project_id,
        bot.id,
        reason="owner revoked P3 access",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let removed = match
    @contracts.project_membership_from_result(bots_host_result(remove_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.remove: " + message)
  }
  assert_eq(removed.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  assert_eq(removed.reason, "owner revoked P3 access")

  state.mutex.acquire()
  let session_result = state.store.get_bot_agent_session(active.id)
  let permission_result = state.store.get_decision(permission_decision.id)
  let approval_result = state.store.get_decision(approval_decision.id)
  let run_result = state.store.get_run(run.id)
  state.mutex.release()
  match session_result {
    Ok(Some(value)) => {
      assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        value.end_reason,
        @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
      )
    }
    Ok(None) => fail("revocation lost the AgentSession")
    Err(message) => fail("get_bot_agent_session after revoke: " + message)
  }
  match permission_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_EXPIRED)
      assert_true(value.delivery_error.contains("project access revoked"))
    }
    Ok(None) => fail("revocation lost the pending permission Decision")
    Err(message) => fail("get_decision permission after revoke: " + message)
  }
  match approval_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_EXPIRED)
      assert_true(value.delivery_error.contains("project access revoked"))
    }
    Ok(None) => fail("revocation lost the pending approval Decision")
    Err(message) => fail("get_decision approval after revoke: " + message)
  }
  match run_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
      assert_eq(value.agent_session_id, active.id)
    }
    Ok(None) => fail("revocation lost the pending Run")
    Err(message) => fail("get_run after revoke: " + message)
  }

  let pending_after = bots_host_decision_list(
    state,
    "cid_p3_revoke_pending_after",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_after.length(), 1)
  let revocation_decision = pending_after[0]
  assert_eq(revocation_decision.kind, @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED)
  assert_eq(
    revocation_decision.title,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_TITLE,
  )
  assert_eq(revocation_decision.project_id, project_id)
  assert_eq(revocation_decision.bot_id, bot.id)
  assert_eq(revocation_decision.chat_id, chat.id)
  assert_eq(revocation_decision.session_id, active.id)
  assert_eq(revocation_decision.agent_id, agent.id)
  assert_eq(revocation_decision.status, @contracts.DECISION_STATUS_PENDING)
  assert_true(revocation_decision.detail.contains(active.id))
  assert_true(revocation_decision.detail.contains(project_id))

  // Old approval/permission Decisions are non-reusable and never authorize the
  // waiting Run.
  let stale_approval_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_revoke_answer_approval",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_revoke_answer_approval",
        approval_decision.id,
        @contracts.DECISION_OPTION_APPROVE,
        "approve after revocation",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_approval_error = bots_host_error(stale_approval_text)
  assert_eq(bots_host_error_kind(stale_approval_error), "conflict")
  assert_true(stale_approval_error.message.contains("already expired"))
  let stale_permission_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_revoke_answer_permission",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_revoke_answer_permission",
        permission_decision.id,
        "allow_once",
        "allow after revocation",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_permission_error = bots_host_error(stale_permission_text)
  assert_eq(bots_host_error_kind(stale_permission_error), "conflict")
  assert_true(stale_permission_error.message.contains("already expired"))
  state.mutex.acquire()
  let run_after_answers_result = state.store.get_run(run.id)
  state.mutex.release()
  match run_after_answers_result {
    Ok(Some(value)) => assert_eq(
      value.status,
      @contracts.RUN_STATUS_WAITING_APPROVAL,
    )
    Ok(None) => fail("Run disappeared after expired approval answer")
    Err(message) => fail("get_run after expired answers: " + message)
  }
  let audits_after_revoke = bots_host_audit_records(
    state,
    "cid_p3_revoke_audit_after_answers",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(p3_approve_audit_count(audits_after_revoke, run.id), 0)

  // Startup reconcile runs the all-pending expiry pass; the revocation owner
  // Decision is durable history and must survive so it stays actionable.
  match reconcile_agent_sessions(state) {
    Ok(_) => ()
    Err(message) => fail("startup reconcile failed: " + message)
  }
  let pending_after_reconcile = bots_host_decision_list(
    state,
    "cid_p3_revoke_pending_after_reconcile",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_after_reconcile.length(), 1)
  assert_eq(
    pending_after_reconcile[0].id,
    revocation_decision.id,
  )
  assert_eq(
    pending_after_reconcile[0].kind,
    @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED,
  )

  let regrant_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_revoke_regrant",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p3_revoke_regrant",
        revocation_decision.id,
        @contracts.PROJECT_ACCESS_REVOKED_DECISION_REGRANT,
        "restore access for a fresh AgentSession",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let regrant_answer = match
    @contracts.decision_from_result(bots_host_result(regrant_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond regrant: " + message)
  }
  assert_eq(regrant_answer.status, @contracts.DECISION_STATUS_ANSWERED)
  assert_eq(
    regrant_answer.option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_REGRANT,
  )
  assert_eq(regrant_answer.delivery_error, "")
  state.mutex.acquire()
  let membership_result = state.store.get_project_membership(project_id, bot.id)
  let revocation_after_result = state.store.get_decision(revocation_decision.id)
  state.mutex.release()
  match membership_result {
    Ok(Some(value)) => assert_eq(value.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
    Ok(None) => fail("regrant lost the ProjectMembership")
    Err(message) => fail("get_project_membership after regrant: " + message)
  }
  match revocation_after_result {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_ANSWERED)
      assert_eq(
        value.option_id,
        @contracts.PROJECT_ACCESS_REVOKED_DECISION_REGRANT,
      )
      assert_eq(value.delivery_error, "")
    }
    Ok(None) => fail("regrant lost the revocation Decision")
    Err(message) => fail("get_decision after regrant: " + message)
  }
  let audits_after_regrant = bots_host_audit_records(
    state,
    "cid_p3_revoke_audit_regrant",
  ) catch {
    error => fail(error.to_string())
  }
  let regrant_audit = match
    bots_host_find_audit(audits_after_regrant, "project.membership.regrant", "resolved") {
    Some(value) => value
    None => fail("project.membership.regrant audit missing")
  }
  assert_eq(regrant_audit.decision_id, revocation_decision.id)
}

///|
async test "P3 startup reconcile preserves approval risk and never recreates old-session approval" {
  let dir = @fs.tmpdir(prefix="monexus-host-p3-reconcile-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let state = host_test_state(dir + "/state", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-12-20T00:00:00Z"
  let project_id = @contracts.new_project_id(9_301L)
  let (bot, agent, chat, active, _runtime_id) = p3_seed_chat_context(
    state,
    dir,
    project_id,
    9_302L,
    now,
  ) catch {
    error => fail(error.to_string())
  }
  host_test_put_run_workspace(state) catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_p3_reconcile_task") catch {
    error => fail(error.to_string())
  }

  // An active-session approval survives a restart unchanged with its risk.
  let pending_run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_reconcile_pending_run",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_reconcile_pending_run",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/reconcile-pending",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let pending_run = p3_run_of(pending_run_text)
  assert_eq(pending_run.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  let pending_before = bots_host_decision_list(
    state,
    "cid_p3_reconcile_pending_before",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let pending_before_run = pending_before.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == pending_run.id
  })
  assert_eq(pending_before_run.length(), 1)
  let original_decision = pending_before_run[0]
  assert_eq(original_decision.risk, @contracts.RISK_HIGH)

  reconcile_runs(state) catch {
    error => fail("startup reconcile failed: " + error.to_string())
  }
  let pending_after = bots_host_decision_list(
    state,
    "cid_p3_reconcile_pending_after",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let pending_after_run = pending_after.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == pending_run.id
  })
  assert_eq(pending_after_run.length(), 1)
  assert_eq(pending_after_run[0].id, original_decision.id)
  assert_eq(pending_after_run[0].risk, @contracts.RISK_HIGH)

  // Crash window: a waiting_approval Run exists without its Decision. The
  // reconcile recreates it with the classified risk and reason, not "ask".
  let crash_run : @contracts.RunRecord = {
    ..@contracts.RunRecord::new(
      id=@contracts.new_id("run", 9_303L),
      task_id=task.id,
      agent_id=agent.id,
      machine_id="",
      workspace_id="",
      worktree_id="",
      mode=@contracts.RUN_MODE_COMMAND,
      command="rm -rf build",
      prompt="",
      idempotency_key="p3/reconcile/crash-window",
      created_at=now,
      chat_id=chat.id,
      agent_session_id=active.id,
    ),
    status: @contracts.RUN_STATUS_WAITING_APPROVAL,
    stop_reason: "policy_approval",
  }
  state.mutex.acquire()
  let seeded = state.append_run_event(
    @contracts.EVENT_RUN_WAITING_APPROVAL,
    "run/" + crash_run.id,
    crash_run.to_json(),
    crash_run,
  )
  state.mutex.release()
  match seeded {
    Ok(_) => ()
    Err(message) => fail("cannot seed crash-window Run: " + message)
  }
  reconcile_runs(state) catch {
    error => fail("startup reconcile failed: " + error.to_string())
  }
  let crash_pending = bots_host_decision_list(
    state,
    "cid_p3_reconcile_crash_pending",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let crash_approvals = crash_pending.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == crash_run.id
  })
  assert_eq(crash_approvals.length(), 1)
  let crash_decision = crash_approvals[0]
  assert_eq(crash_decision.risk, @contracts.RISK_HIGH)
  assert_eq(crash_decision.project_id, project_id)
  assert_eq(crash_decision.bot_id, bot.id)
  assert_eq(crash_decision.chat_id, chat.id)
  assert_eq(crash_decision.agent_session_id, active.id)
  assert_true(crash_decision.detail.contains("Risk: high"))
  assert_true(crash_decision.detail.contains("owner approval required"))
  reconcile_runs(state) catch {
    error => fail("second startup reconcile failed: " + error.to_string())
  }
  let crash_pending_again = bots_host_decision_list(
    state,
    "cid_p3_reconcile_crash_pending_again",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let crash_approvals_again = crash_pending_again.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == crash_run.id
  })
  assert_eq(crash_approvals_again.length(), 1)
  assert_eq(crash_approvals_again[0].id, crash_decision.id)

  // A Run bound to an ended AgentSession keeps its expired history and no
  // startup reconcile may mint a fresh pending approval for the old session.
  let old_run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p3_reconcile_old_run",
      @contracts.METHOD_RUN_CREATE,
      p3_run_create_params(
        "cid_p3_reconcile_old_run",
        task.id,
        agent.id,
        "rm -rf build",
        "p3/" + task.id + "/reconcile-old",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let old_run = p3_run_of(old_run_text)
  assert_eq(old_run.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
  let old_before = bots_host_decision_list(
    state,
    "cid_p3_reconcile_old_before",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let old_approvals = old_before.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL &&
    record.run_id == old_run.id
  })
  assert_eq(old_approvals.length(), 1)
  let old_approval = old_approvals[0]

  let stale_timestamp = "2026-12-20T00:01:00Z"
  state.mutex.acquire()
  let ending = state.store.update_chat_agent_session(
    active.id,
    @contracts.AGENT_SESSION_STATE_ENDING,
    "",
    "",
    0,
    0,
    stale_timestamp,
  )
  state.mutex.release()
  match ending {
    Ok(value) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDING)
    Err(message) => fail("cannot end the Chat AgentSession: " + message)
  }
  state.mutex.acquire()
  let ended = state.store.end_chat_agent_session(
    active.id,
    @contracts.AGENT_SESSION_STATE_ENDED,
    @contracts.AGENT_SESSION_END_REASON_CANCELLED,
    "",
    "",
    stale_timestamp,
  )
  state.mutex.release()
  match ended {
    Ok(value) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDED)
    Err(message) => fail("cannot end the Chat AgentSession: " + message)
  }

  reconcile_runs(state) catch {
    error => fail("startup reconcile failed: " + error.to_string())
  }
  let pending_before_retry = bots_host_decision_list(
    state,
    "cid_p3_reconcile_old_after",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let recreated_approvals = pending_before_retry.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL
  })
  assert_eq(recreated_approvals.length(), 0)
  state.mutex.acquire()
  let old_run_after = state.store.get_run(old_run.id)
  let old_decision_after = state.store.get_decision(old_approval.id)
  state.mutex.release()
  match old_run_after {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.RUN_STATUS_WAITING_APPROVAL)
      assert_eq(value.agent_session_id, active.id)
      assert_eq(value.chat_id, chat.id)
    }
    Ok(None) => fail("old-session Run disappeared after reconcile")
    Err(message) => fail("get_run after reconcile: " + message)
  }
  match old_decision_after {
    Ok(Some(value)) => {
      assert_eq(value.status, @contracts.DECISION_STATUS_EXPIRED)
      assert_true(
        value.delivery_error.contains("approval expired before host restart"),
      )
      assert_true(value.delivery_error.contains("AgentSession is already ended"))
      assert_eq(value.risk, @contracts.RISK_HIGH)
    }
    Ok(None) => fail("old-session approval Decision disappeared")
    Err(message) => fail("get_decision after reconcile: " + message)
  }
  reconcile_runs(state) catch {
    error => fail("second startup reconcile failed: " + error.to_string())
  }
  let pending_final = bots_host_decision_list(
    state,
    "cid_p3_reconcile_old_final",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  let final_approvals = pending_final.filter(fn(record) {
    record.kind == @contracts.DECISION_KIND_APPROVAL
  })
  assert_eq(final_approvals.length(), 0)
}

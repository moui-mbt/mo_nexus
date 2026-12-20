///|
/// ADR-0017 P0.3 whitebox tests: host-visible Bot/Chat RPC round-trips,
/// idempotency, canonical guards and the Chat execution bridge.

///|
fn bots_host_response(text : String) -> @contracts.RpcResponse raise {
  let json = @json.parse(text) catch {
    _ => fail("RPC response is not JSON: " + text)
  }
  match @contracts.parse_response(json) {
    Ok(value) => value
    Err(message) => fail("RPC response is malformed: " + message)
  }
}

///|
fn bots_host_result(text : String) -> @json.Json raise {
  let response = bots_host_response(text)
  match response.error {
    Some(error) => fail("RPC error: " + error.message)
    None => ()
  }
  match response.result {
    Some(value) => value
    None => fail("RPC response has no result")
  }
}

///|
fn bots_host_error(text : String) -> @contracts.RpcError raise {
  let response = bots_host_response(text)
  match response.error {
    Some(error) => error
    None => fail("RPC response has no error")
  }
}

///|
fn bots_host_bot() -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id=@contracts.new_bot_id(7_100L),
    org_id=@contracts.ORG_LOCAL,
    name="Host Builder",
    created_at="2026-11-27T04:00:00Z",
    persona_ref="persona/builder",
    instructions_ref="instructions/builder",
    memory_ref="bot/host/memory",
    home="/tmp/monexus-host-bot-home",
    permission_ceiling=["repo:read", "tool:shell"],
    create_policy=@contracts.BOT_CREATE_POLICY_AUTO,
    agent_count_cap=4,
    agent_concurrency_cap=2,
    software_allowlist=["mock-acp"],
  )
}

///|
fn bots_host_binding(args : Array[String]) -> @contracts.RuntimeBinding {
  @contracts.RuntimeBinding::new(
    software_id="mock-acp",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="node",
    args~,
    model_profile="test",
    hash="sha256:host-rpc-binding",
  )
}

///|
fn bots_host_agent(bot : @contracts.BotRecord) -> @contracts.AgentRecord {
  @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(7_101L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Host Worker",
    runtime_binding=bots_host_binding(["tests/agent/mock_acp_agent.mjs"]),
    created_at="2026-11-27T04:00:01Z",
    specialty="test",
    tags=["p0.3"],
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
test "chat launch defaults an existing DSH Agent to the acp profile" {
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="dsh",
    args=[],
    model_profile="",
    hash="sha256:dsh",
  )
  let agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(7_104L),
    org_id=@contracts.ORG_LOCAL,
    bot_id=@contracts.new_bot_id(7_105L),
    name="DSH Worker",
    runtime_binding=binding,
    created_at="2026-11-27T04:00:03Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (command, args) = chat_agent_launch_binding(agent)
  assert_eq(command, "dsh")
  assert_eq(args, ["--profile", "acp"])
  let explicit = {
    ..agent,
    runtime_binding: {
      ..binding,
      args: ["--profile", "dev"],
    },
  }
  let (explicit_command, explicit_args) = chat_agent_launch_binding(explicit)
  assert_eq(explicit_command, "dsh")
  assert_eq(explicit_args, ["--profile", "dev"])
}

///|
test "a command-launched ACP Agent starts Chat sessions in ACP mode" {
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_COMMAND,
    command="/opt/node/bin/node",
    args=["/opt/dsh/lib/bin.js", "--profile", "acp"],
    model_profile="",
    hash="sha256:remote-dsh",
  )
  let agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(7_106L),
    org_id=@contracts.ORG_LOCAL,
    bot_id=@contracts.new_bot_id(7_107L),
    name="Remote DSH Worker",
    runtime_binding=binding,
    created_at="2026-11-27T04:00:04Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  // The launch kind says `command` (the absolute Node path is stored so SSH
  // can find it), but the adapter is ACP: a Chat session must perform the
  // ACP handshake instead of skipping `session/new`.
  assert_true(agent_runtime_uses_acp(agent))
  let (command, args) = chat_agent_launch_binding(agent)
  assert_eq(command, "/opt/node/bin/node")
  assert_eq(args, ["/opt/dsh/lib/bin.js", "--profile", "acp"])
  let no_args = {
    ..agent,
    runtime_binding: { ..binding, command: "dsh", args: [] },
  }
  let (_, default_args) = chat_agent_launch_binding(no_args)
  assert_eq(default_args, ["--profile", "acp"])
  let stdout = {
    ..binding,
    adapter_id: "stdout",
    launch_kind: @contracts.RUNTIME_LAUNCH_COMMAND,
  }
  let stdout_agent = { ..agent, runtime_binding: stdout, }
  assert_false(agent_runtime_uses_acp(stdout_agent))
}

///|
fn bots_host_chat(title : String) -> @contracts.ChatRecord {
  @contracts.ChatRecord::new(
    id=@contracts.new_chat_id(7_102L),
    org_id=@contracts.ORG_LOCAL,
    title~,
    created_at="2026-11-27T04:00:02Z",
  )
}

///|
fn bots_host_message(
  chat : @contracts.ChatRecord,
  session_id : String,
  role : String,
  body : String,
  now : String,
) -> @contracts.ChatMessage {
  @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", 7_103L),
    chat_id=chat.id,
    role~,
    body_ref="",
    body~,
    digest=@contracts.chat_message_digest(body, ""),
    agent_session_id=session_id,
    created_at=now,
  )
}

///|
async fn bots_host_call(
  state : HostState,
  request : @contracts.RpcRequest,
) -> String raise {
  let sink = host_test_sink()
  handle_request(state, sink, request)
  sink.queue.get() catch { _ => fail("no RPC response") }
}

///|
async fn bots_host_decision_list(
  state : HostState,
  client_request_id : String,
  status : String,
) -> Array[@contracts.DecisionRecord] raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_DECISION_LIST,
      @contracts.decision_list_params(client_request_id, status, ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.decision_list_from_result(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("decision.list result: " + message)
  }
}

///|
async fn bots_host_audit_records(
  state : HostState,
  client_request_id : String,
) -> Array[@contracts.AuditRecord] raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_AUDIT_LIST,
      @contracts.audit_list_params(client_request_id, 500, ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.audit_list_from_result(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("audit.list result: " + message)
  }
}

///|
fn bots_host_find_audit(
  records : Array[@contracts.AuditRecord],
  action : String,
  outcome : String,
) -> @contracts.AuditRecord? {
  for record in records {
    if record.action == action && record.outcome == outcome {
      return Some(record)
    }
  }
  None
}

///|
async fn bots_host_create(
  state : HostState,
  request_id : String,
  client_request_id : String,
  bot : @contracts.BotRecord,
) -> String raise {
  bots_host_call(
    state,
    @contracts.RpcRequest::new(
      request_id,
      @contracts.METHOD_BOT_CREATE,
      @contracts.bot_create_params(client_request_id, bot),
    ),
  )
}

///|
async test "bot.create gives a Bot without a home a managed workspace" {
  let state = host_test_state("/tmp/monexus-host-bot-home-test", false) catch {
    error => fail(error.to_string())
  }
  let bot = {
    ..bots_host_bot(),
    id: @contracts.new_bot_id(7_200L),
    home: "",
  }
  let home = state.state_dir + "/bots/" + bot.id
  @fs.rmdir(home, recursive=true) catch { _ => () }
  let text = bots_host_create(
    state,
    "req_bot_create_home",
    "cid_bot_create_home",
    bot,
  ) catch {
    error => fail(error.to_string())
  }
  let created = match
    @contracts.bot_from_result(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  assert_eq(created.home, home)
  assert_true(@fs.exists(home + "/workspace"))
  assert_false(@fs.exists(home + "/workspace/AGENTS.md"))
  // The rest of the Create-Bot chain, through the RPCs the desktop sends: the
  // managed folder opens as the Bot's workspace, and an Agent and a Chat can
  // be attached to the Bot. The session start on such a workspace is covered
  // by the mock-ACP test above.
  let open_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_create_home_open",
      @contracts.METHOD_WORKSPACE_OPEN,
      @contracts.workspace_open_params(
        "cid_bot_create_home_open",
        "",
        created.home + "/workspace",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let workspace = match
    @contracts.workspace_result_record(bots_host_result(open_text)) {
    Ok(record) => record
    Err(message) => fail("workspace.open result: " + message)
  }
  // The host answers with the resolved path, which may differ from the state
  // directory's spelling (/tmp is a symlink to /private/tmp on macOS).
  assert_true(workspace.root.has_suffix("/bots/" + created.id + "/workspace"))
  assert_eq(workspace.state, @contracts.WORKSPACE_STATE_AVAILABLE)
  let agent_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_create_home_agent",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_bot_create_home_agent",
        created.id,
        bots_host_agent(created),
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.agent_from_result(bots_host_result(agent_text)) {
    Ok(agent) => assert_eq(agent.bot_id, created.id)
    Err(message) => fail("bot.agent.create result: " + message)
  }
  let chat = bots_host_chat("Managed home Chat")
  let chat_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_create_home_chat",
      @contracts.METHOD_CHAT_CREATE,
      @contracts.chat_create_params(
        "cid_bot_create_home_chat",
        chat,
        created.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.chat_from_result(bots_host_result(chat_text)) {
    Ok(detail) => assert_eq(detail.participants[0].bot_id, created.id)
    Err(message) => fail("chat.create result: " + message)
  }
}

///|
async test "bot.create keeps a declared home and makes no folder for a rejected Bot" {
  let state = host_test_state("/tmp/monexus-host-bot-home-test", false) catch {
    error => fail(error.to_string())
  }
  let declared = bots_host_bot()
  let text = bots_host_create(
    state,
    "req_bot_create_declared",
    "cid_bot_create_declared",
    declared,
  ) catch {
    error => fail(error.to_string())
  }
  let created = match
    @contracts.bot_from_result(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  assert_eq(created.home, declared.home)

  let rejected = {
    ..bots_host_bot(),
    id: @contracts.new_bot_id(7_201L),
    name: "",
    home: "",
  }
  let home = state.state_dir + "/bots/" + rejected.id
  @fs.rmdir(home, recursive=true) catch { _ => () }
  let error_text = bots_host_create(
    state,
    "req_bot_create_rejected",
    "cid_bot_create_rejected",
    rejected,
  ) catch {
    error => fail(error.to_string())
  }
  let error = bots_host_error(error_text)
  assert_true(error.message.contains("name is required"))
  assert_false(@fs.exists(home))
}

///|
async test "Bot and Chat RPC round-trip with idempotent create" {
  let state = host_test_state("/tmp/monexus-host-bots-rpc-test", false) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_bot()
  let create_request = @contracts.RpcRequest::new(
    "req_bot_create",
    @contracts.METHOD_BOT_CREATE,
    @contracts.bot_create_params("cid_bot_create", bot),
  )
  let first = bots_host_call(state, create_request) catch {
    error => fail(error.to_string())
  }
  let created = match
    @contracts.bot_from_result(bots_host_result(first)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  assert_eq(created.id, bot.id)
  // The existing response cache is the idempotency authority.
  let second = bots_host_call(state, create_request) catch {
    error => fail(error.to_string())
  }
  assert_eq(first, second)
  let bots = match
    state.store.list_bots() {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(bots.length(), 1)

  let get_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_get",
      @contracts.METHOD_BOT_GET,
      @contracts.bot_get_params("cid_bot_get", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let fetched = match
    @contracts.bot_from_result(bots_host_result(get_text)) {
    Ok(value) => value
    Err(message) => fail("bot.get result: " + message)
  }
  assert_eq(fetched.name, "Host Builder")

  let agent = bots_host_agent(created)
  let agent_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params("cid_agent_create", bot.id, agent),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created_agent = match
    @contracts.agent_from_result(bots_host_result(agent_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.create result: " + message)
  }
  assert_eq(created_agent.bot_id, bot.id)
  let list_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_list",
      @contracts.METHOD_BOT_AGENT_LIST,
      @contracts.bot_agent_list_params("cid_agent_list", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let agents = match
    @contracts.agents_from_result(bots_host_result(list_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.list result: " + message)
  }
  assert_eq(agents.length(), 1)
  assert_eq(agents[0].id, created_agent.id)

  let chat = bots_host_chat("Host RPC Chat")
  let chat_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_chat_create",
      @contracts.METHOD_CHAT_CREATE,
      @contracts.chat_create_params("cid_chat_create", chat, bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let detail = match
    @contracts.chat_from_result(bots_host_result(chat_text)) {
    Ok(value) => value
    Err(message) => fail("chat.create result: " + message)
  }
  assert_eq(detail.chat.id, chat.id)
  assert_eq(detail.participants.length(), 1)
  assert_eq(detail.participants[0].bot_id, bot.id)
  match detail.active_agent_session {
    Some(_) => fail("new Chat has an active AgentSession")
    None => ()
  }

  let get_chat_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_chat_get",
      @contracts.METHOD_CHAT_GET,
      @contracts.chat_get_params("cid_chat_get", chat.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let got_chat = match
    @contracts.chat_from_result(bots_host_result(get_chat_text)) {
    Ok(value) => value
    Err(message) => fail("chat.get result: " + message)
  }
  assert_eq(got_chat.chat.title, "Host RPC Chat")
  assert_eq(got_chat.participants[0].bot_id, bot.id)

  let list_chats_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_chat_list",
      @contracts.METHOD_CHAT_LIST,
      @contracts.chat_list_params("cid_chat_list", "", ""),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let chats = match
    @contracts.chats_from_result(bots_host_result(list_chats_text)) {
    Ok(value) => value
    Err(message) => fail("chat.list result: " + message)
  }
  assert_eq(chats.length(), 1)
  assert_eq(chats[0].chat.id, chat.id)

  let messages_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_chat_messages",
      @contracts.METHOD_CHAT_MESSAGES,
      @contracts.chat_messages_params("cid_chat_messages", chat.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let messages = match
    @contracts.chat_messages_from_result(bots_host_result(messages_text)) {
    Ok(value) => value
    Err(message) => fail("chat.messages result: " + message)
  }
  assert_eq(messages.length(), 0)

  let suspend_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_suspend",
      @contracts.METHOD_BOT_AGENT_SUSPEND,
      @contracts.bot_agent_suspend_params(
        "cid_agent_suspend",
        created_agent.id,
        "maintenance",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let suspended = match
    @contracts.agent_from_result(bots_host_result(suspend_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.suspend result: " + message)
  }
  assert_eq(suspended.state, @contracts.AGENT_LIFECYCLE_SUSPENDED)

  let retire_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_retire",
      @contracts.METHOD_BOT_AGENT_RETIRE,
      @contracts.bot_agent_retire_params(
        "cid_agent_retire",
        created_agent.id,
        "replaced",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let retired = match
    @contracts.agent_from_result(bots_host_result(retire_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.retire result: " + message)
  }
  assert_eq(retired.state, @contracts.AGENT_LIFECYCLE_RETIRED)

  let delete_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_delete",
      @contracts.METHOD_BOT_AGENT_DELETE,
      @contracts.bot_agent_delete_params(
        "cid_agent_delete",
        created_agent.id,
        "owner cleanup",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let deleted = match
    @contracts.agent_from_result(bots_host_result(delete_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.delete result: " + message)
  }
  assert_eq(deleted.state, @contracts.AGENT_LIFECYCLE_DELETED)
  let after_delete_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_agent_list_after_delete",
      @contracts.METHOD_BOT_AGENT_LIST,
      @contracts.bot_agent_list_params(
        "cid_agent_list_after_delete",
        bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let after_delete = match
    @contracts.agents_from_result(bots_host_result(after_delete_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.list after delete: " + message)
  }
  assert_eq(after_delete.length(), 0)

  let archive_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_archive",
      @contracts.METHOD_BOT_ARCHIVE,
      @contracts.bot_archive_params("cid_bot_archive", bot.id, "done"),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived = match
    @contracts.bot_from_result(bots_host_result(archive_text)) {
    Ok(value) => value
    Err(message) => fail("bot.archive result: " + message)
  }
  assert_eq(archived.state, @contracts.BOT_STATE_ARCHIVED)
  let all_bots_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_list",
      @contracts.METHOD_BOT_LIST,
      @contracts.bot_list_params("cid_bot_list"),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let all_bots = match
    @contracts.bots_from_result(bots_host_result(all_bots_text)) {
    Ok(value) => value
    Err(message) => fail("bot.list result: " + message)
  }
  assert_eq(all_bots.length(), 1)
  assert_eq(all_bots[0].state, @contracts.BOT_STATE_ARCHIVED)
}

///|
async fn bots_host_seed_project(
  state : HostState,
  project_id : String,
  now : String,
) -> Unit raise {
  let record = @contracts.ProjectRecord::new(
    id=project_id,
    name="Membership project",
    repo_url="",
    default_branch="main",
    verify=[],
    created_at=now,
  )
  state.mutex.acquire()
  let appended = state.append_project_event(
    @contracts.EVENT_PROJECT_CREATED,
    "project/" + project_id,
    record.to_json(),
    record,
  )
  state.mutex.release()
  match appended {
    Ok(_) => ()
    Err(message) => fail("append_project_event failed: " + message)
  }
}

///|
async fn bots_host_seed_bot(
  state : HostState,
  bot : @contracts.BotRecord,
  now : String,
) -> @contracts.BotRecord raise {
  state.mutex.acquire()
  let result = state.store.create_bot(bot, "owner", "test", now)
  state.mutex.release()
  match result {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
}

///|
async test "Project membership RPC lists active records and add is idempotent" {
  let state = host_test_state("/tmp/monexus-host-project-membership-test", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T04:30:00Z"
  let first_project = @contracts.new_project_id(7_200L)
  let second_project = @contracts.new_project_id(7_201L)
  bots_host_seed_project(state, first_project, now) catch {
    error => fail(error.to_string())
  }
  bots_host_seed_project(state, second_project, now) catch {
    error => fail(error.to_string())
  }
  let first_bot = bots_host_seed_bot(
    state,
    { ..bots_host_bot(), id: @contracts.new_bot_id(7_202L) },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  let second_bot = bots_host_seed_bot(
    state,
    {
      ..bots_host_bot(),
      id: @contracts.new_bot_id(7_203L),
      name: "Second Host Builder",
    },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  let empty_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_list_empty",
      @contracts.METHOD_PROJECT_MEMBERSHIP_LIST,
      @contracts.project_membership_list_params("cid_membership_list_empty"),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let empty = match
    @contracts.project_memberships_from_result(bots_host_result(empty_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.list: " + message)
  }
  assert_eq(empty.length(), 0)
  let add_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_first",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_first",
        first_project,
        first_bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let first = match
    @contracts.project_membership_from_result(bots_host_result(add_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.add: " + message)
  }
  assert_eq(first.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
  assert_eq(first.project_id, first_project)
  assert_eq(first.bot_id, first_bot.id)
  assert_eq(first.access.length(), 0)
  state.mutex.acquire()
  let stored_bot = state.store.get_bot(first_bot.id)
  state.mutex.release()
  match stored_bot {
    Ok(Some(value)) =>
      assert_eq(value.permission_ceiling, first_bot.permission_ceiling)
    Ok(None) => fail("membership add lost the Bot")
    Err(message) => fail("get_bot after membership add: " + message)
  }
  let add_again_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_first_again",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_first_again",
        first_project,
        first_bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let again = match
    @contracts.project_membership_from_result(
      bots_host_result(add_again_text),
    ) {
    Ok(value) => value
    Err(message) => fail("idempotent project.membership.add: " + message)
  }
  assert_eq(again.added_at, first.added_at)
  let added_events = bots_host_events_of_type(
    state,
    0L,
    @contracts.EVENT_PROJECT_MEMBER_ADDED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(added_events.length(), 1)
  let second_add_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_second",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_second",
        second_project,
        second_bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let second = match
    @contracts.project_membership_from_result(
      bots_host_result(second_add_text),
    ) {
    Ok(value) => value
    Err(message) => fail("second project.membership.add: " + message)
  }
  assert_eq(second.access.length(), 0)
  let unknown_remove_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_remove_unknown",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_remove_unknown",
        first_project,
        second_bot.id,
        reason="owner revoke",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let unknown_remove = bots_host_error(unknown_remove_text)
  assert_eq(bots_host_error_kind(unknown_remove), "not_found")
  assert_true(unknown_remove.message.contains("not found"))
  let all_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_list_all",
      @contracts.METHOD_PROJECT_MEMBERSHIP_LIST,
      @contracts.project_membership_list_params("cid_membership_list_all"),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let all = match
    @contracts.project_memberships_from_result(bots_host_result(all_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.list all: " + message)
  }
  assert_eq(all.length(), 2)
  let filtered_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_list_first",
      @contracts.METHOD_PROJECT_MEMBERSHIP_LIST,
      @contracts.project_membership_list_params(
        "cid_membership_list_first",
        project_id=first_project,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let filtered = match
    @contracts.project_memberships_from_result(
      bots_host_result(filtered_text),
    ) {
    Ok(value) => value
    Err(message) => fail("project.membership.list filter: " + message)
  }
  assert_eq(filtered.length(), 1)
  assert_eq(filtered[0].bot_id, first_bot.id)
  let missing_project_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_missing_project",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_missing_project",
        @contracts.new_project_id(7_204L),
        first_bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let missing_project = bots_host_error(missing_project_text)
  assert_eq(bots_host_error_kind(missing_project), "not_found")
  assert_true(missing_project.message.contains("Project not found"))
  let missing_bot_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_missing_bot",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_missing_bot",
        first_project,
        @contracts.new_bot_id(7_205L),
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let missing_bot = bots_host_error(missing_bot_text)
  assert_eq(bots_host_error_kind(missing_bot), "not_found")
  assert_true(missing_bot.message.contains("Bot not found"))
  let archived_bot = bots_host_seed_bot(
    state,
    {
      ..bots_host_bot(),
      id: @contracts.new_bot_id(7_206L),
      name: "Archived Host Builder",
    },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  state.mutex.acquire()
  let archive_result = state.store.archive_bot(archived_bot.id, "done", now, "owner")
  state.mutex.release()
  match archive_result {
    Ok(_) => ()
    Err(message) => fail("archive_bot failed: " + message)
  }
  let archived_add_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_add_archived_bot",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_add_archived_bot",
        first_project,
        archived_bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_add = bots_host_error(archived_add_text)
  assert_eq(bots_host_error_kind(archived_add), "conflict")
  assert_true(archived_add.message.contains("archived"))
}

///|
async test "Project membership removal converges session, denies turns/Runs, and files readable owner Decision" {
  let state = host_test_state(
    "/tmp/monexus-host-project-membership-remove-test",
    false,
  ) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T04:40:00Z"
  let project_id = @contracts.new_project_id(7_210L)
  bots_host_seed_project(state, project_id, now) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_seed_bot(
    state,
    { ..bots_host_bot(), id: @contracts.new_bot_id(7_211L) },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  state.mutex.acquire()
  let seeded_membership = state.store.add_project_membership(
    @contracts.ProjectMembership::new(
      project_id~,
      bot_id=bot.id,
      added_at=now,
      access=["repo:read"],
      reason="initial grant",
    ),
    "owner",
    now,
  )
  state.mutex.release()
  match seeded_membership {
    Ok(value) => assert_eq(value.access[0], "repo:read")
    Err(message) => fail("seed membership failed: " + message)
  }
  state.mutex.acquire()
  let agent = match
    state.store.create_agent(bots_host_agent(bot), "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("create_agent failed: " + message)
    }
  }
  let chat = match
    state.store.create_chat(
      @contracts.ChatRecord::new(
        id=@contracts.new_chat_id(7_212L),
        org_id=@contracts.ORG_LOCAL,
        title="Membership session",
        created_at=now,
        project_id~,
      ),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("create_chat failed: " + message)
    }
  }
  let session_seed = @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(7_213L),
    chat_id=chat.id,
    agent_id=agent.id,
    permission_snapshot_hash="sha256:membership-test",
    started_at=now,
    project_id~,
  )
  let started = match
    state.store.start_chat_agent_session(
      { ..session_seed, workspace_id: "" },
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("start_chat_agent_session failed: " + message)
    }
  }
  let active_session = match
    state.store.update_chat_agent_session(
      started.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_revoked_session",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("update_chat_agent_session failed: " + message)
    }
  }
  let history_message = @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", 7_214L),
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body="retained chat history",
    digest=@contracts.chat_message_digest("retained chat history", ""),
    agent_session_id=active_session.id,
    created_at=now,
  )
  match state.store.append_chat_message(history_message, now) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("append_chat_message failed: " + message)
    }
  }
  state.mutex.release()
  let task = w4_chat_task(state, chat.id, "cid_membership_chat_task") catch {
    error => fail(error.to_string())
  }
  host_test_put_run_workspace(state) catch {
    error => fail(error.to_string())
  }
  let before_revoke = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let remove_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_revoke_converge",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_revoke_converge",
        project_id,
        bot.id,
        reason="owner revoke",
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
  assert_eq(removed.reason, "owner revoke")
  assert_eq(removed.access[0], "repo:read")
  state.mutex.acquire()
  let ended_result = state.store.get_bot_agent_session(active_session.id)
  let messages_result = state.store.list_chat_messages(chat.id, "", 20)
  let late_message = bots_record_assistant_message_locked(
    state,
    "rt_revoked_session",
    "late output after revoke",
    now,
  )
  let messages_after_late = state.store.list_chat_messages(chat.id, "", 20)
  state.mutex.release()
  match ended_result {
    Ok(Some(value)) => {
      assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        value.end_reason,
        @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
      )
      assert_true(value.ended_at != "")
    }
    Ok(None) => fail("revocation lost the AgentSession")
    Err(message) => fail("get_bot_agent_session after revoke: " + message)
  }
  match messages_result {
    Ok(value) => assert_eq(value.length(), 1)
    Err(message) => fail("list_chat_messages after revoke: " + message)
  }
  match messages_after_late {
    Ok(value) => assert_eq(value.length(), 1)
    Err(message) => fail("list_chat_messages after late output: " + message)
  }
  assert_eq(late_message, None)
  let removed_events = bots_host_events_of_type(
    state,
    before_revoke,
    @contracts.EVENT_PROJECT_MEMBER_REMOVED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(removed_events.length(), 1)
  let update_events = bots_host_events_of_type(
    state,
    before_revoke,
    @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(update_events.length(), 1)
  let ended_events = bots_host_events_of_type(
    state,
    before_revoke,
    @contracts.EVENT_CHAT_AGENT_SESSION_ENDED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(ended_events.length(), 1)
  let requested_events = bots_host_events_of_type(
    state,
    before_revoke,
    @contracts.EVENT_DECISION_REQUESTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(requested_events.length(), 1)
  let pending = bots_host_decision_list(
    state,
    "cid_membership_pending_revoke",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending.length(), 1)
  let decision = pending[0]
  assert_eq(decision.kind, @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED)
  assert_eq(decision.status, @contracts.DECISION_STATUS_PENDING)
  assert_eq(decision.title, @contracts.PROJECT_ACCESS_REVOKED_DECISION_TITLE)
  assert_eq(decision.project_id, project_id)
  assert_eq(decision.bot_id, bot.id)
  assert_eq(decision.chat_id, chat.id)
  assert_eq(decision.session_id, active_session.id)
  assert_eq(decision.agent_id, agent.id)
  assert_eq(decision.options.length(), 3)
  assert_eq(
    decision.options[0].option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_REGRANT,
  )
  assert_eq(
    decision.options[1].option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ADD_PARTICIPANT,
  )
  assert_eq(
    decision.options[2].option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ARCHIVE_CHAT,
  )
  assert_true(decision.detail.contains("Project: Membership project (" + project_id + ")"))
  assert_true(decision.detail.contains("Bot: Host Builder (" + bot.id + ")"))
  assert_true(decision.detail.contains("Chat: Membership session (" + chat.id + ")"))
  assert_true(decision.detail.contains("end_reason=" + @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED))
  assert_true(decision.detail.contains("reason: owner revoke"))
  assert_true(decision.detail.contains("new turns and Runs are denied"))
  assert_true(decision.detail.contains("Chat history is preserved"))
  assert_true(decision.detail.contains("regrant restores"))
  let read_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_read_revoked",
      @contracts.METHOD_CHAT_READ,
      @contracts.chat_read_params("cid_membership_read_revoked", chat.id, 0L),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let read = match
    @contracts.chat_read_result_from_json(bots_host_result(read_text)) {
    Some(value) => value
    None => fail("chat.read after revoke did not decode")
  }
  assert_eq(read.session_id, active_session.id)
  assert_eq(read.state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    read.end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  assert_eq(read.pending_decision, "")
  let get_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_get_revoked",
      @contracts.METHOD_CHAT_GET,
      @contracts.chat_get_params("cid_membership_get_revoked", chat.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let detail = match @contracts.chat_from_result(bots_host_result(get_text)) {
    Ok(value) => value
    Err(message) => fail("chat.get after revoke: " + message)
  }
  assert_eq(detail.chat.state, @contracts.CHAT_STATE_ACTIVE)
  match detail.active_agent_session {
    Some(_) => fail("chat.get kept an active AgentSession after revocation")
    None => ()
  }
  match detail.latest_agent_session {
    Some(value) => {
      assert_eq(value.id, active_session.id)
      assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        value.end_reason,
        @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
      )
    }
    None => fail("chat.get lost the latest ended AgentSession")
  }
  match detail.agent {
    Some(value) => assert_eq(value.id, agent.id)
    None => fail("chat.get lost the bound Agent after revocation")
  }
  let messages_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_messages_revoked",
      @contracts.METHOD_CHAT_MESSAGES,
      @contracts.chat_messages_params(
        "cid_membership_messages_revoked",
        chat.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let history = match
    @contracts.chat_messages_from_result(bots_host_result(messages_text)) {
    Ok(value) => value
    Err(message) => fail("chat.messages after revoke: " + message)
  }
  assert_eq(history.length(), 1)
  assert_eq(history[0].body, "retained chat history")
  let send_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_send_denied",
      @contracts.METHOD_CHAT_SEND,
      @contracts.chat_send_params(
        "cid_membership_send_denied",
        chat.id,
        "after revoke",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let send_error = bots_host_error(send_text)
  assert_eq(bots_host_error_kind(send_error), "unauthorized")
  assert_true(send_error.message.contains("no active Project membership"))
  let denied_task_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_task_denied",
      @contracts.METHOD_TASK_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_membership_task_denied")),
        ("title", @contracts.json_string("Denied chat task")),
        ("goal", @contracts.json_string("Should not be created")),
        ("chat_id", @contracts.json_string(chat.id)),
        ("accept_mode", @contracts.json_string(@contracts.TASK_ACCEPT_MODE_HUMAN)),
        ("status", @contracts.json_string(@contracts.TASK_STATUS_RUNNING)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let denied_task_error = bots_host_error(denied_task_text)
  assert_true(denied_task_error.message.contains("Conflict"))
  assert_true(denied_task_error.message.contains("no active Project membership"))
  let denied_run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_run_denied",
      @contracts.METHOD_RUN_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_membership_run_denied")),
        ("task_id", @contracts.json_string(task.id)),
        ("mode", @contracts.json_string(@contracts.RUN_MODE_AGENT)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let denied_run_error = bots_host_error(denied_run_text)
  assert_true(denied_run_error.message.contains("Conflict"))
  assert_true(denied_run_error.message.contains("no active Project membership"))
  let denied_start_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_start_denied",
      @contracts.METHOD_CHAT_AGENT_SESSION_START,
      @contracts.chat_agent_session_start_params(
        "cid_membership_start_denied",
        chat.id,
        agent.id,
        HOST_TEST_RUN_WS,
        "",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let denied_start_error = bots_host_error(denied_start_text)
  assert_eq(bots_host_error_kind(denied_start_error), "unauthorized")
  assert_true(denied_start_error.message.contains("project membership is required"))
  let before_duplicate = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq before duplicate failed: " + message)
  }
  state.mutex.acquire()
  state.cache.clear()
  state.mutex.release()
  let duplicate_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_revoke_duplicate",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_revoke_converge",
        project_id,
        bot.id,
        reason="owner revoke",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let duplicate_error = bots_host_error(duplicate_text)
  assert_eq(bots_host_error_kind(duplicate_error), "conflict")
  assert_true(duplicate_error.message.contains("is not active"))
  let after_duplicate = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after duplicate failed: " + message)
  }
  assert_eq(after_duplicate, before_duplicate)
  let pending_after_duplicate = bots_host_decision_list(
    state,
    "cid_membership_pending_after_duplicate",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_after_duplicate.length(), 1)
  let audits = bots_host_audit_records(
    state,
    "cid_membership_audit_revoke",
  ) catch {
    error => fail(error.to_string())
  }
  let remove_audit = match
    bots_host_find_audit(audits, "project.membership.remove", "revoked") {
    Some(value) => value
    None => fail("project.membership.remove audit missing")
  }
  assert_eq(remove_audit.target, bot.id)
  assert_eq(remove_audit.decision_id, decision.id)
  assert_true(remove_audit.detail.contains("ended AgentSessions: 1"))
  assert_true(remove_audit.detail.contains("owner Decisions filed: 1"))
  let regrant_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_regrant_answer",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_membership_regrant_answer",
        decision.id,
        @contracts.PROJECT_ACCESS_REVOKED_DECISION_REGRANT,
        "restore access for a fresh session",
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
  assert_eq(regrant_answer.answered_by, "owner")
  assert_eq(regrant_answer.project_id, project_id)
  state.mutex.acquire()
  let membership_after_regrant = state.store.get_project_membership(
    project_id,
    bot.id,
  )
  state.mutex.release()
  match membership_after_regrant {
    Ok(Some(value)) => {
      assert_eq(value.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
      assert_eq(value.removed_at, "")
      assert_eq(value.access[0], "repo:read")
      assert_eq(value.reason, "regranted via Decision " + decision.id)
    }
    Ok(None) => fail("regrant did not restore ProjectMembership")
    Err(message) => fail("get_project_membership after regrant: " + message)
  }
  let pending_after_regrant = bots_host_decision_list(
    state,
    "cid_membership_pending_after_regrant",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_after_regrant.length(), 0)
  state.mutex.acquire()
  let new_session_seed = @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(7_215L),
    chat_id=chat.id,
    agent_id=agent.id,
    permission_snapshot_hash="sha256:membership-regrant",
    started_at=now,
    project_id~,
  )
  let started_again = match
    state.store.start_chat_agent_session(
      { ..new_session_seed, workspace_id: "" },
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("start after regrant failed: " + message)
    }
  }
  let active_again = match
    state.store.update_chat_agent_session(
      started_again.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_regranted_session",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("update regranted session failed: " + message)
    }
  }
  state.mutex.release()
  let audits_after_regrant = bots_host_audit_records(
    state,
    "cid_membership_audit_regrant",
  ) catch {
    error => fail(error.to_string())
  }
  let regrant_audit = match
    bots_host_find_audit(audits_after_regrant, "project.membership.regrant", "resolved") {
    Some(value) => value
    None => fail("project.membership.regrant audit missing")
  }
  assert_eq(regrant_audit.decision_id, decision.id)
  assert_eq(regrant_audit.target, chat.id)
  assert_true(regrant_audit.detail.contains("Bot: " + bot.id))
  let remove_second_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_revoke_archive",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_revoke_archive",
        project_id,
        bot.id,
        reason="owner revoke again",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let removed_second = match
    @contracts.project_membership_from_result(bots_host_result(remove_second_text)) {
    Ok(value) => value
    Err(message) => fail("second project.membership.remove: " + message)
  }
  assert_eq(removed_second.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  assert_eq(removed_second.reason, "owner revoke again")
  let pending_second = bots_host_decision_list(
    state,
    "cid_membership_pending_archive",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_second.length(), 1)
  let second_decision = pending_second[0]
  assert_true(second_decision.id != decision.id)
  assert_eq(second_decision.session_id, active_again.id)
  assert_eq(second_decision.chat_id, chat.id)
  assert_true(second_decision.detail.contains("reason: owner revoke again"))
  let archive_answer_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_archive_answer",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_membership_archive_answer",
        second_decision.id,
        @contracts.PROJECT_ACCESS_REVOKED_DECISION_ARCHIVE_CHAT,
        "archive read-only",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archive_answer = match
    @contracts.decision_from_result(bots_host_result(archive_answer_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond archive_chat: " + message)
  }
  assert_eq(archive_answer.status, @contracts.DECISION_STATUS_ANSWERED)
  assert_eq(
    archive_answer.option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ARCHIVE_CHAT,
  )
  assert_eq(archive_answer.delivery_error, "")
  state.mutex.acquire()
  let archived_chat_result = state.store.get_chat(chat.id)
  let messages_after_archive = state.store.list_chat_messages(chat.id, "", 20)
  state.mutex.release()
  match archived_chat_result {
    Ok(Some(value)) => {
      assert_eq(value.state, @contracts.CHAT_STATE_ARCHIVED)
      assert_eq(value.archived_at, archive_answer.answered_at)
    }
    Ok(None) => fail("archive_chat lost the Chat")
    Err(message) => fail("get_chat after archive: " + message)
  }
  match messages_after_archive {
    Ok(value) => assert_eq(value.length(), 1)
    Err(message) => fail("list_chat_messages after archive: " + message)
  }
  let archived_send_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_send_archived",
      @contracts.METHOD_CHAT_SEND,
      @contracts.chat_send_params(
        "cid_membership_send_archived",
        chat.id,
        "after archive",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_send_error = bots_host_error(archived_send_text)
  assert_eq(bots_host_error_kind(archived_send_error), "conflict")
  assert_true(archived_send_error.message.contains("Chat is archived"))
  let archived_run_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_run_archived",
      @contracts.METHOD_RUN_CREATE,
      Map([
        ("client_request_id", @contracts.json_string("cid_membership_run_archived")),
        ("task_id", @contracts.json_string(task.id)),
        ("mode", @contracts.json_string(@contracts.RUN_MODE_AGENT)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_run_error = bots_host_error(archived_run_text)
  assert_true(archived_run_error.message.contains("Conflict"))
  assert_true(archived_run_error.message.contains("chat is archived"))
  let archived_read_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_read_archived",
      @contracts.METHOD_CHAT_READ,
      @contracts.chat_read_params("cid_membership_read_archived", chat.id, 0L),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_read = match
    @contracts.chat_read_result_from_json(bots_host_result(archived_read_text)) {
    Some(value) => value
    None => fail("chat.read after archive did not decode")
  }
  assert_eq(archived_read.state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    archived_read.end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  assert_eq(archived_read.pending_decision, "")
  let audits_after_archive = bots_host_audit_records(
    state,
    "cid_membership_audit_archive",
  ) catch {
    error => fail(error.to_string())
  }
  let archive_audit = match
    bots_host_find_audit(audits_after_archive, "chat.archive", "resolved") {
    Some(value) => value
    None => fail("chat.archive audit missing")
  }
  assert_eq(archive_audit.decision_id, second_decision.id)
  assert_eq(archive_audit.target, chat.id)
}

///|
async test "Project access revocation Decision records add_participant intent without restoring access" {
  let state = host_test_state(
    "/tmp/monexus-host-project-membership-intent-test",
    false,
  ) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T04:45:00Z"
  let project_id = @contracts.new_project_id(7_240L)
  bots_host_seed_project(state, project_id, now) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_seed_bot(
    state,
    { ..bots_host_bot(), id: @contracts.new_bot_id(7_241L) },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  state.mutex.acquire()
  let seeded = state.store.add_project_membership(
    @contracts.ProjectMembership::new(
      project_id~,
      bot_id=bot.id,
      added_at=now,
      access=["repo:read"],
      reason="initial grant",
    ),
    "owner",
    now,
  )
  state.mutex.release()
  match seeded {
    Ok(_) => ()
    Err(message) => fail("seed membership failed: " + message)
  }
  state.mutex.acquire()
  let agent = match
    state.store.create_agent(
      { ..bots_host_agent(bot), id: @contracts.new_agent_id(7_242L) },
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("create_agent failed: " + message)
    }
  }
  let chat = match
    state.store.create_chat(
      @contracts.ChatRecord::new(
        id=@contracts.new_chat_id(7_243L),
        org_id=@contracts.ORG_LOCAL,
        title="Intent Chat",
        created_at=now,
        project_id~,
      ),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("create_chat failed: " + message)
    }
  }
  let session_seed = @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(7_244L),
    chat_id=chat.id,
    agent_id=agent.id,
    permission_snapshot_hash="sha256:membership-intent",
    started_at=now,
    project_id~,
  )
  let started = match
    state.store.start_chat_agent_session(
      { ..session_seed, workspace_id: "" },
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("start_chat_agent_session failed: " + message)
    }
  }
  match
    state.store.update_chat_agent_session(
      started.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_intent_session",
      "",
      0,
      0,
      now,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("update_chat_agent_session failed: " + message)
    }
  }
  state.mutex.release()
  let remove_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_intent_revoke",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_intent_revoke",
        project_id,
        bot.id,
        reason="owner revoke for intent",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let _ = match
    @contracts.project_membership_from_result(bots_host_result(remove_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.remove: " + message)
  }
  let pending = bots_host_decision_list(
    state,
    "cid_membership_intent_pending",
    @contracts.DECISION_STATUS_PENDING,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending.length(), 1)
  let decision = pending[0]
  let intent_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_intent_answer",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_membership_intent_answer",
        decision.id,
        @contracts.PROJECT_ACCESS_REVOKED_DECISION_ADD_PARTICIPANT,
        "route to another authorized participant",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let intent_answer = match
    @contracts.decision_from_result(bots_host_result(intent_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond add_participant: " + message)
  }
  assert_eq(intent_answer.status, @contracts.DECISION_STATUS_ANSWERED)
  assert_eq(
    intent_answer.option_id,
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ADD_PARTICIPANT,
  )
  assert_eq(intent_answer.delivery_error, "")
  state.mutex.acquire()
  let membership_result = state.store.get_project_membership(project_id, bot.id)
  let chat_result = state.store.get_chat(chat.id)
  state.mutex.release()
  match membership_result {
    Ok(Some(value)) => assert_eq(value.state, @contracts.MEMBERSHIP_STATE_REMOVED)
    Ok(None) => fail("removed membership disappeared")
    Err(message) => fail("get_project_membership after intent: " + message)
  }
  match chat_result {
    Ok(Some(value)) => assert_eq(value.state, @contracts.CHAT_STATE_ACTIVE)
    Ok(None) => fail("Chat disappeared after intent")
    Err(message) => fail("get_chat after intent: " + message)
  }
  let send_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_intent_send",
      @contracts.METHOD_CHAT_SEND,
      @contracts.chat_send_params(
        "cid_membership_intent_send",
        chat.id,
        "still denied",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let send_error = bots_host_error(send_text)
  assert_eq(bots_host_error_kind(send_error), "unauthorized")
  assert_true(send_error.message.contains("no active Project membership"))
  let audits = bots_host_audit_records(
    state,
    "cid_membership_intent_audit",
  ) catch {
    error => fail(error.to_string())
  }
  let intent_audit = match
    bots_host_find_audit(
      audits,
      "project.access.add_participant.requested",
      "resolved",
    ) {
    Some(value) => value
    None => fail("add_participant audit missing")
  }
  assert_eq(intent_audit.decision_id, decision.id)
  assert_eq(intent_audit.target, chat.id)
}

///|
async test "Project membership re-add after removal drops historical access" {
  let state = host_test_state(
    "/tmp/monexus-host-project-membership-readd-test",
    false,
  ) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T04:50:00Z"
  let project_id = @contracts.new_project_id(7_220L)
  bots_host_seed_project(state, project_id, now) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_seed_bot(
    state,
    { ..bots_host_bot(), id: @contracts.new_bot_id(7_221L) },
    now,
  ) catch {
    error => fail(error.to_string())
  }
  state.mutex.acquire()
  let seeded = state.store.add_project_membership(
    @contracts.ProjectMembership::new(
      project_id~,
      bot_id=bot.id,
      added_at=now,
      access=["repo:read"],
      reason="legacy grant",
    ),
    "owner",
    now,
  )
  state.mutex.release()
  match seeded {
    Ok(value) => assert_eq(value.access[0], "repo:read")
    Err(message) => fail("seed legacy membership failed: " + message)
  }
  let remove_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_readd_remove",
      @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE,
      @contracts.project_membership_remove_params(
        "cid_membership_readd_remove",
        project_id,
        bot.id,
        reason="owner revoke",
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
  assert_eq(removed.access[0], "repo:read")
  let readd_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_membership_readd_add",
      @contracts.METHOD_PROJECT_MEMBERSHIP_ADD,
      @contracts.project_membership_add_params(
        "cid_membership_readd_add",
        project_id,
        bot.id,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let readded = match
    @contracts.project_membership_from_result(bots_host_result(readd_text)) {
    Ok(value) => value
    Err(message) => fail("project.membership.add after remove: " + message)
  }
  assert_eq(readded.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
  assert_eq(readded.access.length(), 0)
  assert_eq(readded.reason, "")
  assert_eq(readded.removed_at, "")
  state.mutex.acquire()
  let stored = state.store.get_project_membership(project_id, bot.id)
  state.mutex.release()
  match stored {
    Ok(Some(value)) => {
      assert_eq(value.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
      assert_eq(value.access.length(), 0)
      assert_eq(value.reason, "")
    }
    Ok(None) => fail("re-added ProjectMembership disappeared")
    Err(message) => fail("get_project_membership after re-add: " + message)
  }
}

///|
async fn bots_host_repo_file(relative : String) -> String raise {
  let cwd = match @env.current_dir() {
    Some(value) => value
    None => fail("test process has no current directory")
  }
  let mut base = cwd
  for _ in 0..<10 {
    let candidate = base + "/" + relative
    let exists = @fs.exists(candidate) catch {
      _ => false
    }
    if exists {
      return candidate
    }
    base = base + "/.."
  }
  fail("cannot locate repository file: " + relative)
}

///|
fn bots_host_workspace(
  id : String,
  root : String,
  now : String,
) -> @contracts.WorkspaceRecord {
  {
    id,
    machine_id: "",
    kind: @contracts.WORKSPACE_KIND_LOCAL,
    root,
    name: "Chat E2E",
    git_root: "",
    is_git: false,
    state: @contracts.WORKSPACE_STATE_AVAILABLE,
    created_at: now,
    updated_at: now,
  }
}

///|
async fn bots_host_chat_messages(
  state : HostState,
  chat_id : String,
) -> Array[@contracts.ChatMessage] raise {
  state.mutex.acquire()
  let result = state.store.list_chat_messages(chat_id, "", 10)
  state.mutex.release()
  match result {
    Ok(value) => value
    Err(message) => fail("list_chat_messages failed: " + message)
  }
}

///|
async test "fake ACP Chat bridge start/send/read/stop" {
  let dir = @fs.tmpdir(prefix="monexus-bots-chat-e2e-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
    let workspace_root = dir + "/workspace"
    @fs.mkdir(workspace_root, permission=0o700, recursive=true, allow_exist=true) catch {
      _ => fail("cannot create the workspace directory")
    }
    let now = "2026-11-27T05:00:00Z"
    let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
      error => fail(error.to_string())
    }
    let bot = @contracts.BotRecord::new(
      id=@contracts.new_bot_id(7_200L),
      org_id=@contracts.ORG_LOCAL,
      name="Chat E2E Bot",
      created_at=now,
      memory_ref="bot/chat-e2e/memory",
      home=dir + "/bot-home",
      permission_ceiling=["repo:read"],
      create_policy=@contracts.BOT_CREATE_POLICY_AUTO,
      agent_count_cap=2,
      agent_concurrency_cap=1,
      software_allowlist=["mock-acp"],
    )
    let agent = @contracts.AgentRecord::new(
      id=@contracts.new_agent_id(7_201L),
      org_id=bot.org_id,
      bot_id=bot.id,
      name="Chat E2E Worker",
      runtime_binding=@contracts.RuntimeBinding::new(
        software_id="mock-acp",
        adapter_id="acp",
        launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
        command="node",
        args=[script],
        model_profile="test",
        hash="sha256:chat-e2e-binding",
      ),
      created_at=now,
      permission_scope=["repo:read"],
      state=@contracts.AGENT_LIFECYCLE_ACTIVE,
    )
    let chat = @contracts.ChatRecord::new(
      id=@contracts.new_chat_id(7_202L),
      org_id=@contracts.ORG_LOCAL,
      title="Chat E2E",
      created_at=now,
    )
    let second_chat = @contracts.ChatRecord::new(
      id=@contracts.new_chat_id(7_203L),
      org_id=@contracts.ORG_LOCAL,
      title="Chat E2E Second",
      created_at=now,
    )
    let workspace = bots_host_workspace("ws_chat_e2e", workspace_root, now)
    state.mutex.acquire()
    match
      state.append_workspace_event(
        @contracts.EVENT_WORKSPACE_OPENED,
        "workspace/" + workspace.id,
        @contracts.workspace_event_payload(workspace),
        Some(workspace),
        None,
      ) {
      Ok(_) => ()
      Err(message) => {
        state.mutex.release()
        fail("cannot seed the workspace: " + message)
      }
    }
    let created_bot = match state.store.create_bot(bot, "owner", "test", now) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        fail("cannot create the Bot: " + message)
      }
    }
    let created_agent = match
      state.store.create_agent(agent, "", "owner", "test", now) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        fail("cannot create the Agent: " + message)
      }
    }
    let created_chat = match
      state.store.create_chat(chat, [created_bot.id], "owner", "test", now) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        fail("cannot create the Chat: " + message)
      }
    }
    let created_second_chat = match
      state.store.create_chat(
        second_chat,
        [created_bot.id],
        "owner",
        "test",
        now,
      ) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        fail("cannot create the second Chat: " + message)
      }
    }
    state.mutex.release()

    let start_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_start",
        @contracts.METHOD_CHAT_AGENT_SESSION_START,
        @contracts.chat_agent_session_start_params(
          "cid_chat_start",
          created_chat.id,
          created_agent.id,
          workspace.id,
          workspace.root,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let session = match
      @contracts.chat_agent_session_from_result(bots_host_result(start_text)) {
      Ok(value) => value
      Err(message) => fail("chat.agent_session.start result: " + message)
    }
    assert_eq(session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
    assert_true(session.runtime_session_id != "")
    assert_true(session.permission_snapshot_hash != "")
    assert_eq(session.project_id, "")
    assert_eq(session.workspace_id, workspace.id)

    // Give the mock ACP process a moment to finish its handshake before the
    // first prompt; the polls below still have a hard deadline.
    @async.sleep(500)

    let detail_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_get_e2e",
        @contracts.METHOD_CHAT_GET,
        @contracts.chat_get_params("cid_chat_get_e2e", created_chat.id),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let detail = match
      @contracts.chat_from_result(bots_host_result(detail_text)) {
      Ok(value) => value
      Err(message) => fail("chat.get result: " + message)
    }
    match detail.active_agent_session {
      Some(active) => assert_eq(active.id, session.id)
      None => fail("chat.get lost the active AgentSession")
    }
    match detail.agent {
      Some(bound) => assert_eq(bound.id, created_agent.id)
      None => fail("chat.get lost the bound Agent")
    }

    let send_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_send",
        @contracts.METHOD_CHAT_SEND,
        @contracts.chat_send_params(
          "cid_chat_send",
          created_chat.id,
          "hello mock",
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let sent = match
      @contracts.chat_send_result_from_json(bots_host_result(send_text)) {
      Some(value) => value
      None => fail("chat.send result did not decode")
    }
    assert_eq(sent.message.role, @contracts.CHAT_MESSAGE_ROLE_USER)
    assert_eq(sent.message.body, "hello mock")
    assert_eq(sent.session.id, session.id)

    let mut cursor = 0L
    let mut transcript = ""
    let mut saw_done = false
    let read_deadline = @async.now() + 10_000L
    let mut attempt = 0
    while @async.now() < read_deadline {
      let read_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_chat_read_" + attempt.to_string(),
          @contracts.METHOD_CHAT_READ,
          @contracts.chat_read_params(
            "cid_chat_read_" + attempt.to_string(),
            created_chat.id,
            cursor,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let read = match
        @contracts.chat_read_result_from_json(bots_host_result(read_text)) {
        Some(value) => value
        None => fail("chat.read result did not decode")
      }
      assert_true(read.cursor >= cursor)
      assert_eq(read.session_id, session.id)
      transcript = transcript + read.text
      cursor = read.cursor
      if transcript.contains("done") {
        saw_done = true
        break
      }
      attempt = attempt + 1
      @async.sleep(50)
    }
    if !saw_done {
      fail("chat.read never saw done; transcript=" + transcript)
    }
    assert_true(transcript.contains("MOCK#1 start"))
    assert_true(!transcript.contains("jsonrpc"))
    // Reasoning stays on the raw transcript for chat.read, separately from the
    // assistant-visible answer that becomes the final Chat message.
    assert_true(transcript.contains("[thought] checking injected context"))

    // The cursor is the end of the runtime delta, so a follow-up poll must be
    // empty instead of replaying the already-delivered transcript.
    let tail_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_read_tail",
        @contracts.METHOD_CHAT_READ,
        @contracts.chat_read_params("cid_chat_read_tail", created_chat.id, cursor),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let tail = match
      @contracts.chat_read_result_from_json(bots_host_result(tail_text)) {
      Some(value) => value
      None => fail("chat.read tail result did not decode")
    }
    assert_eq(tail.cursor, cursor)
    assert_eq(tail.text, "")
    assert_eq(tail.thinking, "checking injected context")

    let mut messages : Array[@contracts.ChatMessage] = []
    let messages_deadline = @async.now() + 10_000L
    while @async.now() < messages_deadline {
      messages = bots_host_chat_messages(state, created_chat.id) catch {
        error => fail(error.to_string())
      }
      if messages.length() >= 2 {
        break
      }
      @async.sleep(50)
    }
    assert_eq(messages.length(), 2)
    assert_eq(messages[0].role, @contracts.CHAT_MESSAGE_ROLE_USER)
    assert_eq(messages[0].body, "hello mock")
    assert_eq(messages[1].role, @contracts.CHAT_MESSAGE_ROLE_ASSISTANT)
    assert_eq(messages[1].agent_session_id, session.id)
    assert_true(messages[1].body.contains("done"))
    // Raw ACP frames and hidden prompt text never become Chat messages.
    assert_true(!messages[1].body.contains("jsonrpc"))
    assert_true(!messages[1].body.contains("session/update"))
    assert_true(!messages[1].body.contains("checking injected context"))

    // Once the turn is projected, chat.read keeps the reasoning snapshot but
    // drops the duplicate answer snapshot.
    let after_turn_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_read_after_turn",
        @contracts.METHOD_CHAT_READ,
        @contracts.chat_read_params(
          "cid_chat_read_after_turn",
          created_chat.id,
          cursor,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let after_turn = match
      @contracts.chat_read_result_from_json(bots_host_result(after_turn_text)) {
      Some(value) => value
      None => fail("chat.read after-turn result did not decode")
    }
    assert_eq(after_turn.answer, "")
    assert_eq(after_turn.thinking, "checking injected context")

    let paged_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_messages_e2e",
        @contracts.METHOD_CHAT_MESSAGES,
        @contracts.chat_messages_params(
          "cid_chat_messages_e2e",
          created_chat.id,
          after=messages[0].id,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let paged = match
      @contracts.chat_messages_from_result(bots_host_result(paged_text)) {
      Ok(value) => value
      Err(message) => fail("chat.messages result: " + message)
    }
    assert_eq(paged.length(), 1)
    assert_eq(paged[0].id, messages[1].id)

    let stop_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_stop",
        @contracts.METHOD_CHAT_STOP,
        @contracts.chat_stop_params(
          "cid_chat_stop",
          created_chat.id,
          end_reason=@contracts.AGENT_SESSION_END_REASON_TURN_END,
          session_id=session.id,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let stopped = match
      @contracts.chat_stop_result_from_json(bots_host_result(stop_text)) {
      Some(value) => value
      None => fail("chat.stop result did not decode")
    }
    assert_true(stopped.stopped)
    assert_eq(stopped.session.state, @contracts.AGENT_SESSION_STATE_ENDED)
    assert_eq(
      stopped.session.end_reason,
      @contracts.AGENT_SESSION_END_REASON_TURN_END,
    )

    let stopped_detail_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_get_stopped",
        @contracts.METHOD_CHAT_GET,
        @contracts.chat_get_params("cid_chat_get_stopped", created_chat.id),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let stopped_detail = match
      @contracts.chat_from_result(bots_host_result(stopped_detail_text)) {
      Ok(value) => value
      Err(message) => fail("chat.get after stop: " + message)
    }
    match stopped_detail.active_agent_session {
      Some(_) => fail("ended AgentSession is still returned as active")
      None => ()
    }

    // Two starts must not share the cached agent.start response. The cache
    // keys are session-scoped, so a second Chat gets its own runtime.
    let second_start_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_start_second",
        @contracts.METHOD_CHAT_AGENT_SESSION_START,
        @contracts.chat_agent_session_start_params(
          "cid_chat_start_second",
          created_second_chat.id,
          created_agent.id,
          workspace.id,
          workspace.root,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let second_session = match
      @contracts.chat_agent_session_from_result(
        bots_host_result(second_start_text),
      ) {
      Ok(value) => value
      Err(message) => fail("second chat.agent_session.start: " + message)
    }
    assert_eq(second_session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
    assert_true(second_session.id != session.id)
    assert_true(second_session.runtime_session_id != session.runtime_session_id)
    match state.cache.get("chat-start-" + session.id) {
      Some(_) => ()
      None => fail("first chat.start did not use the per-session cache key")
    }
    match state.cache.get("chat-start-" + second_session.id) {
      Some(_) => ()
      None => fail("second chat.start did not use the per-session cache key")
    }
    let second_stop_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_stop_second",
        @contracts.METHOD_CHAT_STOP,
        @contracts.chat_stop_params(
          "cid_chat_stop_second",
          created_second_chat.id,
          end_reason=@contracts.AGENT_SESSION_END_REASON_TURN_END,
          session_id=second_session.id,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let second_stopped = match
      @contracts.chat_stop_result_from_json(bots_host_result(second_stop_text)) {
      Some(value) => value
      None => fail("second chat.stop result did not decode")
    }
    assert_true(second_stopped.stopped)
    assert_eq(second_stopped.session.state, @contracts.AGENT_SESSION_STATE_ENDED)

    // Continue the first Chat in a new AgentSession. Visible history is
    // injected once as a hidden prompt prefix; the current message, system
    // boundaries and any other non user/assistant rows stay out.
    let system_message = bots_host_message(
      created_chat,
      session.id,
      @contracts.CHAT_MESSAGE_ROLE_SYSTEM,
      "CHAT-SYSTEM-BOUNDARY must not enter continuation context",
      now,
    )
    state.mutex.acquire()
    let system_before = bots_last_seq_or_zero(state)
    match state.store.append_chat_message(system_message, now) {
      Ok(_) => state.sync_bots_events_after(system_before)
      Err(message) => {
        state.mutex.release()
        fail("cannot seed the system boundary message: " + message)
      }
    }
    state.mutex.release()
    let continuation_start_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_continue_start",
        @contracts.METHOD_CHAT_AGENT_SESSION_START,
        @contracts.chat_agent_session_start_params(
          "cid_chat_continue_start",
          created_chat.id,
          created_agent.id,
          workspace.id,
          workspace.root,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let continuation = match
      @contracts.chat_agent_session_from_result(
        bots_host_result(continuation_start_text),
      ) {
      Ok(value) => value
      Err(message) => fail("continuation chat.start: " + message)
    }
    assert_eq(
      continuation.state,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
    )
    assert_eq(continuation.handoff_from_session_id, session.id)
    @async.sleep(500)
    let first_continue_send = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_continue_send_1",
        @contracts.METHOD_CHAT_SEND,
        @contracts.chat_send_params(
          "cid_chat_continue_send_1",
          created_chat.id,
          "continue please",
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let first_continue_sent = match
      @contracts.chat_send_result_from_json(
        bots_host_result(first_continue_send),
      ) {
      Some(value) => value
      None => fail("first continuation chat.send result did not decode")
    }
    assert_eq(first_continue_sent.session.id, continuation.id)
    assert_eq(first_continue_sent.message.body, "continue please")
    let mut continue_cursor = 0L
    let mut first_continue_live = ""
    let continue_deadline = @async.now() + 10_000L
    let mut continue_attempt = 0
    while @async.now() < continue_deadline {
      let read_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_chat_continue_read_1_" + continue_attempt.to_string(),
          @contracts.METHOD_CHAT_READ,
          @contracts.chat_read_params(
            "cid_chat_continue_read_1_" + continue_attempt.to_string(),
            created_chat.id,
            continue_cursor,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let read = match
        @contracts.chat_read_result_from_json(bots_host_result(read_text)) {
        Some(value) => value
        None => fail("first continuation chat.read did not decode")
      }
      assert_eq(read.session_id, continuation.id)
      first_continue_live = first_continue_live + read.text
      continue_cursor = read.cursor
      if first_continue_live.contains("done") {
        break
      }
      continue_attempt = continue_attempt + 1
      @async.sleep(50)
    }
    assert_true(first_continue_live.contains("RECOVERY_CONTEXT_SEEN"))
    assert_false(first_continue_live.contains("SYSTEM_CONTEXT_LEAK"))
    let mut continued_messages : Array[@contracts.ChatMessage] = []
    let messages_deadline = @async.now() + 10_000L
    while @async.now() < messages_deadline {
      continued_messages = bots_host_chat_messages(state, created_chat.id) catch {
        error => fail(error.to_string())
      }
      if continued_messages.length() >= 5 &&
        continued_messages[4].body.contains("done") {
        break
      }
      @async.sleep(50)
    }
    assert_eq(continued_messages.length(), 5)
    assert_eq(continued_messages[2].id, system_message.id)
    assert_eq(
      continued_messages[2].role,
      @contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    )
    assert_eq(continued_messages[3].body, "continue please")
    assert_eq(
      continued_messages[3].role,
      @contracts.CHAT_MESSAGE_ROLE_USER,
    )
    assert_true(continued_messages[4].body.contains("RECOVERY_CONTEXT_SEEN"))
    assert_false(continued_messages[4].body.contains("SYSTEM_CONTEXT_LEAK"))
    for message in continued_messages {
      assert_false(
        message.body.contains("[MoNexus Chat continuation context]"),
      )
    }
    let persisted_transcript = match
      state.store.load_chat_transcript(continuation.id) {
      Ok(Some(value)) => value
      Ok(None) => fail("continuation transcript was not persisted")
      Err(message) => fail("load_chat_transcript failed: " + message)
    }
    assert_true(persisted_transcript.context_injected)
    assert_true(
      persisted_transcript.text.contains("RECOVERY_CONTEXT_SEEN"),
    )
    assert_false(
      persisted_transcript.text.contains(
        "[MoNexus Chat continuation context]",
      ),
    )
    let recent_events = match state.store.load_recent_events(1_000) {
      Ok(value) => value
      Err(message) => fail("load_recent_events failed: " + message)
    }
    for event in recent_events {
      assert_false(
        event.payload.stringify().contains(
          "[MoNexus Chat continuation context]",
        ),
      )
    }
    let second_continue_send = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_continue_send_2",
        @contracts.METHOD_CHAT_SEND,
        @contracts.chat_send_params(
          "cid_chat_continue_send_2",
          created_chat.id,
          "again",
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let second_continue_sent = match
      @contracts.chat_send_result_from_json(
        bots_host_result(second_continue_send),
      ) {
      Some(value) => value
      None => fail("second continuation chat.send result did not decode")
    }
    assert_eq(second_continue_sent.message.body, "again")
    let mut second_continue_live = ""
    let second_deadline = @async.now() + 10_000L
    let mut second_attempt = 0
    while @async.now() < second_deadline {
      let read_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_chat_continue_read_2_" + second_attempt.to_string(),
          @contracts.METHOD_CHAT_READ,
          @contracts.chat_read_params(
            "cid_chat_continue_read_2_" + second_attempt.to_string(),
            created_chat.id,
            continue_cursor,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let read = match
        @contracts.chat_read_result_from_json(bots_host_result(read_text)) {
        Some(value) => value
        None => fail("second continuation chat.read did not decode")
      }
      second_continue_live = second_continue_live + read.text
      continue_cursor = read.cursor
      if second_continue_live.contains("done") {
        break
      }
      second_attempt = second_attempt + 1
      @async.sleep(50)
    }
    assert_true(second_continue_live.contains("done"))
    assert_false(
      second_continue_live.contains("RECOVERY_CONTEXT_SEEN"),
    )
    let mut final_messages : Array[@contracts.ChatMessage] = []
    let final_deadline = @async.now() + 10_000L
    while @async.now() < final_deadline {
      final_messages = bots_host_chat_messages(state, created_chat.id) catch {
        error => fail(error.to_string())
      }
      if final_messages.length() >= 7 &&
        final_messages[6].body.contains("done") {
        break
      }
      @async.sleep(50)
    }
    assert_eq(final_messages.length(), 7)
    assert_eq(final_messages[5].body, "again")
    assert_true(final_messages[6].body.contains("done"))
    assert_false(final_messages[6].body.contains("RECOVERY_CONTEXT_SEEN"))
    let continuation_stop_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_continue_stop",
        @contracts.METHOD_CHAT_STOP,
        @contracts.chat_stop_params(
          "cid_chat_continue_stop",
          created_chat.id,
          end_reason=@contracts.AGENT_SESSION_END_REASON_TURN_END,
          session_id=continuation.id,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let continuation_stopped = match
      @contracts.chat_stop_result_from_json(
        bots_host_result(continuation_stop_text),
      ) {
      Some(value) => value
      None => fail("continuation chat.stop result did not decode")
    }
    assert_true(continuation_stopped.stopped)

    // A host restart drops the in-memory runtime and transcript. chat.read
    // must not reset the client cursor or invent text when both are missing.
    state.mutex.acquire()
    state.agent_transcripts.remove(session.runtime_session_id)
    state.agent_transcripts.remove(continuation.runtime_session_id)
    state.mutex.release()
    let missing_text = bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_chat_read_missing",
        @contracts.METHOD_CHAT_READ,
        @contracts.chat_read_params(
          "cid_chat_read_missing",
          created_chat.id,
          cursor,
        ),
      ),
    ) catch {
      error => fail(error.to_string())
    }
    let missing = match
      @contracts.chat_read_result_from_json(bots_host_result(missing_text)) {
      Some(value) => value
      None => fail("chat.read after missing runtime did not decode")
    }
    assert_eq(missing.cursor, cursor)
    assert_eq(missing.text, "")
    assert_eq(missing.state, @contracts.AGENT_SESSION_STATE_ENDED)
    match
      state.store.load_chat_transcript(continuation.id) {
      Ok(Some(_)) => ()
      Ok(None) => fail("persisted transcript disappeared across restart")
      Err(message) => fail("load_chat_transcript after restart: " + message)
    }

    done.put(())
  })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async test "Chat session start rejects suspended Bot and archived Chat" {
  let state = host_test_state("/tmp/monexus-host-bots-guards-test", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T05:30:00Z"
  let bot = bots_host_bot()
  let agent = bots_host_agent(bot)
  let chat = bots_host_chat("Guard Chat")
  state.mutex.acquire()
  let created_bot = match state.store.create_bot(bot, "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Bot: " + message)
    }
  }
  let created_agent = match
    state.store.create_agent(agent, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Agent: " + message)
    }
  }
  let created_chat = match
    state.store.create_chat(chat, [created_bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Chat: " + message)
    }
  }
  let suspended = {
    ..created_bot,
    state: @contracts.BOT_STATE_SUSPENDED,
    updated_at: now,
  }
  match
    state.store.append_bots_event(
      @contracts.EVENT_BOT_UPDATED,
      @contracts.bot_event_subject(created_bot.id),
      @contracts.bot_updated_payload(suspended, ["state"], 2, "owner"),
      now,
      created_bot.org_id,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("cannot persist the suspended Bot: " + message)
    }
  }
  state.mutex.release()

  let suspended_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_suspended_start",
      @contracts.METHOD_CHAT_AGENT_SESSION_START,
      @contracts.chat_agent_session_start_params(
        "cid_suspended_start",
        created_chat.id,
        created_agent.id,
        "ws_missing",
        "",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let suspended_error = bots_host_error(suspended_text)
  assert_true(suspended_error.message.contains("Conflict"))
  assert_true(suspended_error.message.contains("Bot is not active"))

  state.mutex.acquire()
  let active_bot = {
    ..bots_host_bot(),
    id: @contracts.new_bot_id(7_300L),
    name: "Host Builder Archive",
  }
  let active_agent = {
    ..bots_host_agent(active_bot),
    id: @contracts.new_agent_id(7_301L),
  }
  let archived_chat = {
    ..bots_host_chat("Archived Chat"),
    id: @contracts.new_chat_id(7_302L),
  }
  let stored_bot = match state.store.create_bot(active_bot, "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the second Bot: " + message)
    }
  }
  let stored_agent = match
    state.store.create_agent(active_agent, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the second Agent: " + message)
    }
  }
  let stored_chat = match
    state.store.create_chat(archived_chat, [stored_bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the second Chat: " + message)
    }
  }
  let archived = { ..stored_chat, state: @contracts.CHAT_STATE_ARCHIVED }
  match
    state.store.append_bots_event(
      @contracts.EVENT_CHAT_PROJECT_CHANGED,
      @contracts.chat_event_subject(stored_chat.id),
      @contracts.chat_project_changed_payload(archived, "", "owner archive", "owner"),
      now,
      stored_chat.org_id,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("cannot persist the archived Chat: " + message)
    }
  }
  state.mutex.release()

  let archived_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_archived_start",
      @contracts.METHOD_CHAT_AGENT_SESSION_START,
      @contracts.chat_agent_session_start_params(
        "cid_archived_start",
        stored_chat.id,
        stored_agent.id,
        "ws_missing",
        "",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_error = bots_host_error(archived_text)
  assert_true(archived_error.message.contains("Conflict"))
  assert_true(archived_error.message.contains("Chat is archived"))
}

///|
fn bots_host_error_kind(error : @contracts.RpcError) -> String {
  let data = match error.data {
    Some(value) => value
    None => return ""
  }
  match @contracts.as_object(data) {
    Some(object) => @contracts.string_field_or(object, "kind", "")
    None => ""
  }
}

///|
fn bots_host_events_of_type(
  state : HostState,
  after : Int64,
  event_type : String,
) -> Array[@contracts.EventEnvelope] raise {
  let events = match state.store.load_events_since(after, 500) {
    Ok(value) => value
    Err(message) => fail("load_events_since failed: " + message)
  }
  events.filter(fn(event) { event.event_type == event_type })
}

///|
fn bots_host_string_array_field(
  object : Map[String, @json.Json],
  key : String,
) -> Array[String] {
  let out : Array[String] = []
  match object.get(key) {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match item {
          @json.Json::String(value) => out.push(value)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
async fn bots_host_seed_runtime_chat(
  state : HostState,
  dir : String,
  now : String,
  seed : Int64,
  command : String,
  args : Array[String],
) -> (
  @contracts.BotRecord,
  @contracts.AgentRecord,
  @contracts.ChatRecord,
  @contracts.WorkspaceRecord,
) raise {
  let root = dir + "/workspace-" + seed.to_string()
  @fs.mkdir(root, permission=0o700, recursive=true, allow_exist=true) catch {
    _ => fail("cannot create the workspace directory")
  }
  let workspace = bots_host_workspace("ws_host_" + seed.to_string(), root, now)
  let bot = @contracts.BotRecord::new(
    id=@contracts.new_bot_id(seed),
    org_id=@contracts.ORG_LOCAL,
    name="Host Runtime Bot " + seed.to_string(),
    created_at=now,
    memory_ref="bot/host-runtime/memory",
    home=dir + "/bot-home-" + seed.to_string(),
    permission_ceiling=["repo:read"],
    create_policy=@contracts.BOT_CREATE_POLICY_AUTO,
    agent_count_cap=2,
    agent_concurrency_cap=2,
    software_allowlist=["mock-acp"],
  )
  let agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(seed + 1L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Host Runtime Worker " + seed.to_string(),
    runtime_binding=@contracts.RuntimeBinding::new(
      software_id="mock-acp",
      adapter_id="acp",
      launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
      command~,
      args~,
      model_profile="test",
      hash="sha256:host-runtime-binding-" + seed.to_string(),
    ),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let chat = @contracts.ChatRecord::new(
    id=@contracts.new_chat_id(seed + 2L),
    org_id=@contracts.ORG_LOCAL,
    title="Host Runtime Chat " + seed.to_string(),
    created_at=now,
  )
  state.mutex.acquire()
  match
    state.append_workspace_event(
      @contracts.EVENT_WORKSPACE_OPENED,
      "workspace/" + workspace.id,
      @contracts.workspace_event_payload(workspace),
      Some(workspace),
      None,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("cannot seed the workspace: " + message)
    }
  }
  let created_bot = match state.store.create_bot(bot, "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Bot: " + message)
    }
  }
  let created_agent = match
    state.store.create_agent(agent, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Agent: " + message)
    }
  }
  let created_chat = match
    state.store.create_chat(chat, [created_bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Chat: " + message)
    }
  }
  state.mutex.release()
  (created_bot, created_agent, created_chat, workspace)
}

///|
async fn bots_host_list_chat_sessions(
  state : HostState,
  chat_id : String,
) -> Array[@contracts.AgentSession] raise {
  state.mutex.acquire()
  let result = state.store.list_chat_agent_sessions(chat_id)
  state.mutex.release()
  match result {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
}

///|
async fn bots_host_runtime_count(state : HostState) -> Int {
  state.mutex.acquire()
  let count = state.agent_sessions.length()
  state.mutex.release()
  count
}

///|
async fn bots_host_has_runtime(state : HostState, runtime_id : String) -> Bool {
  state.mutex.acquire()
  let present = state.agent_sessions.contains(runtime_id)
  state.mutex.release()
  present
}

///|
async test "Bot update records the caller version and keeps the read-only guards" {
  let state = host_test_state("/tmp/monexus-host-bots-update-test", false) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_bot()
  let create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_create",
      @contracts.METHOD_BOT_CREATE,
      @contracts.bot_create_params("cid_bot_update_create", bot),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created = match
    @contracts.bot_from_result(bots_host_result(create_text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let renamed = { ..created, name: "Host Builder Renamed" }
  let rename_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_rename",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_rename",
        renamed,
        ["name"],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let rename_result = match
    @contracts.bot_from_result(bots_host_result(rename_text)) {
    Ok(value) => value
    Err(message) => fail("bot.update result: " + message)
  }
  assert_eq(rename_result.name, "Host Builder Renamed")
  assert_true(rename_result.updated_at != "")
  let stored = match state.store.get_bot(created.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("bot.update did not persist the Bot")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(stored.name, "Host Builder Renamed")
  let updated_events = bots_host_events_of_type(
    state,
    before,
    @contracts.EVENT_BOT_UPDATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(updated_events.length(), 1)
  let payload = match @contracts.as_object(updated_events[0].payload) {
    Some(value) => value
    None => fail("bot.updated payload is not an object")
  }
  assert_eq(@contracts.string_field_or(payload, "actor", ""), "owner")
  assert_eq(@contracts.int_field_or(payload, "version", -1), 2)
  let changed = bots_host_string_array_field(payload, "changed_fields")
  assert_eq(changed.length(), 1)
  assert_eq(changed[0], "name")
  match @contracts.bot_updated_record(updated_events[0].payload) {
    Some(record) => assert_eq(record.name, "Host Builder Renamed")
    None => fail("bot.updated record did not decode")
  }

  // A stale caller version is currently accepted and echoed verbatim. This
  // pins the existing behavior so a future optimistic-concurrency decision
  // has to change this test deliberately.
  let stale_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_stale",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_stale",
        { ..stored, name: "Host Builder Stale Version" },
        ["name"],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale = match
    @contracts.bot_from_result(bots_host_result(stale_text)) {
    Ok(value) => value
    Err(message) => fail("stale bot.update result: " + message)
  }
  assert_eq(stale.name, "Host Builder Stale Version")

  // Archived Bots are read-only.
  let archive_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_archive",
      @contracts.METHOD_BOT_ARCHIVE,
      @contracts.bot_archive_params(
        "cid_bot_update_archive",
        created.id,
        "done",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived = match
    @contracts.bot_from_result(bots_host_result(archive_text)) {
    Ok(value) => value
    Err(message) => fail("bot.archive result: " + message)
  }
  assert_eq(archived.state, @contracts.BOT_STATE_ARCHIVED)
  let archived_update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_archived",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_archived",
        { ..archived, name: "Should Not Apply" },
        ["name"],
        3,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let archived_error = bots_host_error(archived_update_text)
  assert_eq(bots_host_error_kind(archived_error), "conflict")
  assert_true(archived_error.message.contains("read-only"))

  // A second Bot exercises the immutable/policy/permission and empty-field
  // guards, plus the fact that only archived (not suspended) is read-only.
  let guard_bot = {
    ..bots_host_bot(),
    id: @contracts.new_bot_id(7_110L),
    name: "Host Builder Guards",
  }
  let guard_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_guard_create",
      @contracts.METHOD_BOT_CREATE,
      @contracts.bot_create_params("cid_bot_update_guard_create", guard_bot),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let guards = match
    @contracts.bot_from_result(bots_host_result(guard_text)) {
    Ok(value) => value
    Err(message) => fail("guard bot.create result: " + message)
  }
  let immutable_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_immutable",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_immutable",
        { ..guards, state: @contracts.BOT_STATE_SUSPENDED },
        ["state"],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let immutable_error = bots_host_error(immutable_text)
  assert_eq(bots_host_error_kind(immutable_error), "conflict")
  assert_true(immutable_error.message.contains("immutable"))
  let policy_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_policy",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_policy",
        { ..guards, agent_concurrency_cap: 3 },
        ["agent_concurrency_cap"],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(policy_text).message.contains("update_bot_policy"),
  )
  let permission_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_permission",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_permission",
        { ..guards, permission_ceiling: ["repo:read", "repo:write"] },
        ["permission_ceiling"],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(permission_text).message.contains("update_bot_permissions"),
  )
  let empty_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_empty",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_empty",
        guards,
        [],
        2,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let empty_error = bots_host_error(empty_text)
  assert_eq(bots_host_error_kind(empty_error), "invalid")
  assert_true(empty_error.message.contains("no changed fields"))

  // Suspended is not read-only for bot.update in the current store.
  let suspended = {
    ..guards,
    state: @contracts.BOT_STATE_SUSPENDED,
    updated_at: "2026-11-27T06:10:00Z",
  }
  state.mutex.acquire()
  match
    state.store.append_bots_event(
      @contracts.EVENT_BOT_UPDATED,
      @contracts.bot_event_subject(guards.id),
      @contracts.bot_updated_payload(suspended, ["state"], 3, "owner"),
      "2026-11-27T06:10:00Z",
      guards.org_id,
    ) {
    Ok(_) => ()
    Err(message) => {
      state.mutex.release()
      fail("cannot persist the suspended Bot: " + message)
    }
  }
  state.mutex.release()
  let suspended_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_bot_update_suspended",
      @contracts.METHOD_BOT_UPDATE,
      @contracts.bot_update_params(
        "cid_bot_update_suspended",
        { ..suspended, name: "Host Builder Suspended Renamed" },
        ["name"],
        4,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let suspended_result = match
    @contracts.bot_from_result(bots_host_result(suspended_text)) {
    Ok(value) => value
    Err(message) => fail("suspended bot.update result: " + message)
  }
  assert_eq(suspended_result.state, @contracts.BOT_STATE_SUSPENDED)
  assert_eq(suspended_result.name, "Host Builder Suspended Renamed")
}

///|
async test "Chat agent_session.end stops the runtime and repeats idempotently" {
  let dir = @fs.tmpdir(prefix="monexus-bots-session-end-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let (_, agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        "2026-11-27T06:20:00Z",
        7_400L,
        "node",
        [script],
      ) catch {
        error => fail(error.to_string())
      }
      let start_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_end_start",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_session_end_start",
            chat.id,
            agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let session = match
        @contracts.chat_agent_session_from_result(
          bots_host_result(start_text),
        ) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.start result: " + message)
      }
      assert_eq(session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_true(session.runtime_session_id != "")
      let runtime_id = session.runtime_session_id
      assert_true(bots_host_has_runtime(state, runtime_id))
      assert_eq(bots_host_runtime_count(state), 1)
      let before_end = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let end_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_end",
          @contracts.METHOD_CHAT_AGENT_SESSION_END,
          @contracts.chat_agent_session_end_params(
            "cid_session_end",
            session.id,
            @contracts.AGENT_SESSION_END_REASON_TURN_END,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let ended = match
        @contracts.chat_agent_session_from_result(bots_host_result(end_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.end result: " + message)
      }
      assert_eq(ended.id, session.id)
      assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        ended.end_reason,
        @contracts.AGENT_SESSION_END_REASON_TURN_END,
      )
      assert_true(!bots_host_has_runtime(state, runtime_id))
      assert_eq(bots_host_runtime_count(state), 0)

      // Active -> ending -> ended is the store event trail; no second active
      // record exists and the terminal event is written exactly once.
      let updated_events = bots_host_events_of_type(
        state,
        before_end,
        @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED,
      ) catch {
        error => fail(error.to_string())
      }
      assert_eq(updated_events.length(), 1)
      let ending = match
        @contracts.chat_agent_session_updated_record(
          updated_events[0].payload,
        ) {
        Some(value) => value
        None => fail("chat.agent_session.updated record did not decode")
      }
      assert_eq(ending.state, @contracts.AGENT_SESSION_STATE_ENDING)
      let ended_events = bots_host_events_of_type(
        state,
        before_end,
        @contracts.EVENT_CHAT_AGENT_SESSION_ENDED,
      ) catch {
        error => fail(error.to_string())
      }
      assert_eq(ended_events.length(), 1)
      let ended_record = match
        @contracts.chat_agent_session_ended_record(ended_events[0].payload) {
        Some(value) => value
        None => fail("chat.agent_session.ended record did not decode")
      }
      assert_eq(ended_record.id, session.id)
      assert_eq(ended_record.state, @contracts.AGENT_SESSION_STATE_ENDED)
      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].id, session.id)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
      let get_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_end_get",
          @contracts.METHOD_CHAT_GET,
          @contracts.chat_get_params("cid_session_end_get", chat.id),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let detail = match
        @contracts.chat_from_result(bots_host_result(get_text)) {
        Ok(value) => value
        Err(message) => fail("chat.get after end: " + message)
      }
      match detail.active_agent_session {
        Some(_) => fail("ended AgentSession is still returned as active")
        None => ()
      }

      // A repeated end on a terminal session returns the same terminal record
      // and appends no second terminal event.
      let before_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let repeat_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_end_repeat",
          @contracts.METHOD_CHAT_AGENT_SESSION_END,
          @contracts.chat_agent_session_end_params(
            "cid_session_end_repeat",
            session.id,
            @contracts.AGENT_SESSION_END_REASON_CANCELLED,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let repeated = match
        @contracts.chat_agent_session_from_result(
          bots_host_result(repeat_text),
        ) {
        Ok(value) => value
        Err(message) => fail("repeated chat.agent_session.end: " + message)
      }
      assert_eq(repeated.id, session.id)
      assert_eq(repeated.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        repeated.end_reason,
        @contracts.AGENT_SESSION_END_REASON_TURN_END,
      )
      let repeat_events = bots_host_events_of_type(
        state,
        before_repeat,
        @contracts.EVENT_CHAT_AGENT_SESSION_ENDED,
      ) catch {
        error => fail(error.to_string())
      }
      assert_eq(repeat_events.length(), 0)
      assert_eq(bots_host_runtime_count(state), 0)

      // chat.stop on the terminal session is also idempotent: it reports
      // stopped=false, returns the same terminal record and writes nothing.
      let before_stop_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let stop_repeat_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_stop_repeat",
          @contracts.METHOD_CHAT_STOP,
          @contracts.chat_stop_params(
            "cid_session_stop_repeat",
            chat.id,
            end_reason=@contracts.AGENT_SESSION_END_REASON_CANCELLED,
            session_id=session.id,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let stop_repeat = match
        @contracts.chat_stop_result_from_json(
          bots_host_result(stop_repeat_text),
        ) {
        Some(value) => value
        None => fail("repeated chat.stop result did not decode")
      }
      assert_true(!stop_repeat.stopped)
      assert_eq(stop_repeat.session.id, session.id)
      assert_eq(
        stop_repeat.session.state,
        @contracts.AGENT_SESSION_STATE_ENDED,
      )
      assert_eq(
        stop_repeat.session.end_reason,
        @contracts.AGENT_SESSION_END_REASON_TURN_END,
      )
      let stop_repeat_events = bots_host_events_of_type(
        state,
        before_stop_repeat,
        @contracts.EVENT_CHAT_AGENT_SESSION_ENDED,
      ) catch {
        error => fail(error.to_string())
      }
      assert_eq(stop_repeat_events.length(), 0)
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
fn bots_handoff_message(
  role : String,
  body : String,
) -> @contracts.ChatMessage {
  @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", 7_200L),
    chat_id="cht_test",
    role~,
    body_ref="",
    body~,
    digest=@contracts.chat_message_digest(body, ""),
    created_at="2026-11-27T06:00:00Z",
  )
}

///|
test "chat handoff prefix is chronological, bounded and excludes system" {
  let messages = [
    bots_handoff_message(
      @contracts.CHAT_MESSAGE_ROLE_SYSTEM,
      "CHAT-SYSTEM-BOUNDARY",
    ),
    bots_handoff_message(@contracts.CHAT_MESSAGE_ROLE_ASSISTANT, "recent"),
    bots_handoff_message(@contracts.CHAT_MESSAGE_ROLE_USER, "older"),
  ]
  let prefix = chat_handoff_prefix(messages)
  assert_true(prefix.contains("user: older"))
  assert_true(prefix.contains("assistant: recent"))
  assert_false(prefix.contains("CHAT-SYSTEM-BOUNDARY"))
  let older_at = match prefix.find("user: older") {
    Some(value) => value
    None => fail("older message missing from the prefix")
  }
  let recent_at = match prefix.find("assistant: recent") {
    Some(value) => value
    None => fail("recent message missing from the prefix")
  }
  assert_true(older_at < recent_at)
  assert_true(
    @utf8.encode(prefix).length() <= CHAT_HANDOFF_CONTEXT_CAP.to_int(),
  )
  let oversized_chunks : Array[String] = []
  for _ in 0..<4_000 {
    oversized_chunks.push("汉")
  }
  let oversized = oversized_chunks.join("")
  let trimmed = chat_handoff_prefix([
    bots_handoff_message(@contracts.CHAT_MESSAGE_ROLE_USER, oversized),
  ])
  let trimmed_bytes = @utf8.encode(trimmed)
  assert_true(trimmed_bytes.length() <= CHAT_HANDOFF_CONTEXT_CAP.to_int())
  assert_eq(
    @utf8.decode_lossy(trimmed_bytes[:], ignore_bom=false),
    trimmed,
  )
  assert_true(trimmed.contains("汉"))
  let newest = "n".repeat(5_000)
  let older = "o".repeat(5_000)
  let newest_first = chat_handoff_prefix([
    bots_handoff_message(@contracts.CHAT_MESSAGE_ROLE_ASSISTANT, newest),
    bots_handoff_message(@contracts.CHAT_MESSAGE_ROLE_USER, older),
  ])
  assert_true(newest_first.contains(newest))
  assert_false(newest_first.contains(older))
  assert_true(
    @utf8.encode(newest_first).length() <= CHAT_HANDOFF_CONTEXT_CAP.to_int(),
  )
}

///|
test "bounded transcript advances the absolute base when trimming the head" {
  let chunk = "x".repeat(131_072)
  let first = transcript_with_append({ base: 7L, text: "abc" }, chunk)
  assert_eq(first.base, 10L)
  assert_eq(first.text.length(), 131_072)
  let second = transcript_with_append(first, "yz")
  assert_eq(second.base, 12L)
  assert_eq(second.text.length(), 131_072)
  assert_true(second.text.has_suffix("yz"))
}

///|
async test "startup reconcile ends interrupted Chat sessions and writes one boundary" {
  let state = host_test_state("/tmp/monexus-host-chat-reconcile-test", false) catch {
    error => fail(error.to_string())
  }
  let now = "2026-11-27T06:10:00Z"
  let bot = { ..bots_host_bot(), agent_concurrency_cap: 4 }
  let agent = bots_host_agent(bot)
  let chats = [
    bots_host_chat("Interrupted active"),
    bots_host_chat("Interrupted waiting"),
    bots_host_chat("Interrupted starting"),
  ]
  state.mutex.acquire()
  let created_bot = match state.store.create_bot(bot, "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Bot: " + message)
    }
  }
  let created_agent = match
    state.store.create_agent(agent, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot create the Agent: " + message)
    }
  }
  let created_chats : Array[@contracts.ChatRecord] = []
  for chat in chats {
    let created = match
      state.store.create_chat(chat, [created_bot.id], "owner", "test", now) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        fail("cannot create the Chat: " + message)
      }
    }
    created_chats.push(created)
  }
  let active = match
    state.store.start_chat_agent_session(
      @contracts.AgentSession::new(
        id=@contracts.new_agent_session_id(8_100L),
        chat_id=created_chats[0].id,
        agent_id=created_agent.id,
        permission_snapshot_hash="sha256:test",
        started_at=now,
      ),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot start active session: " + message)
    }
  }
  let active = match
    state.store.update_chat_agent_session(
      active.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "ags_active_runtime",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot activate session: " + message)
    }
  }
  let waiting = match
    state.store.start_chat_agent_session(
      @contracts.AgentSession::new(
        id=@contracts.new_agent_session_id(8_101L),
        chat_id=created_chats[1].id,
        agent_id=created_agent.id,
        permission_snapshot_hash="sha256:test",
        started_at=now,
      ),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot start waiting session: " + message)
    }
  }
  let waiting = match
    state.store.update_chat_agent_session(
      waiting.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "ags_waiting_runtime",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot activate waiting session: " + message)
    }
  }
  let waiting = match
    state.store.update_chat_agent_session(
      waiting.id,
      @contracts.AGENT_SESSION_STATE_WAITING,
      "",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot move session to waiting: " + message)
    }
  }
  let starting = match
    state.store.start_chat_agent_session(
      @contracts.AgentSession::new(
        id=@contracts.new_agent_session_id(8_102L),
        chat_id=created_chats[2].id,
        agent_id=created_agent.id,
        permission_snapshot_hash="sha256:test",
        started_at=now,
      ),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      fail("cannot start starting session: " + message)
    }
  }
  let decisions = [
    @contracts.DecisionRecord::new(
      id=@contracts.new_id("dec", 8_100L),
      kind=@contracts.DECISION_KIND_PERMISSION,
      title="Active approval",
      detail="pending across restart",
      session_id=active.runtime_session_id,
      agent_id=created_agent.id,
      options=[],
      created_at=now,
    ),
    @contracts.DecisionRecord::new(
      id=@contracts.new_id("dec", 8_101L),
      kind=@contracts.DECISION_KIND_PERMISSION,
      title="Waiting approval",
      detail="pending across restart",
      session_id=waiting.runtime_session_id,
      agent_id=created_agent.id,
      options=[],
      created_at=now,
    ),
    @contracts.DecisionRecord::new(
      id=@contracts.new_id("dec", 8_102L),
      kind=@contracts.DECISION_KIND_PERMISSION,
      title="Starting approval",
      detail="pending across restart",
      session_id=starting.id,
      agent_id=created_agent.id,
      options=[],
      created_at=now,
    ),
  ]
  for decision in decisions {
    match
      state.append_decision_event(
        @contracts.EVENT_DECISION_REQUESTED,
        decision.id,
        @contracts.decision_payload(decision),
        decision,
      ) {
      Ok(_) => ()
      Err(message) => {
        state.mutex.release()
        fail("cannot append pending Decision: " + message)
      }
    }
  }
  state.mutex.release()
  match reconcile_agent_sessions(state) {
    Ok(_) => ()
    Err(message) => fail("startup reconcile failed: " + message)
  }
  let all_sessions = match state.store.list_all_bot_agent_sessions() {
    Ok(value) => value
    Err(message) => fail("list_all_bot_agent_sessions failed: " + message)
  }
  assert_eq(all_sessions.length(), 3)
  for session in all_sessions {
    assert_eq(session.state, @contracts.AGENT_SESSION_STATE_ENDED)
    assert_eq(
      session.end_reason,
      @contracts.AGENT_SESSION_END_REASON_HOST_RESTARTED,
    )
    assert_true(session.ended_at != "")
  }
  let stored_decisions = match state.store.list_decisions("", "") {
    Ok(value) => value
    Err(message) => fail("list_decisions failed: " + message)
  }
  assert_eq(stored_decisions.length(), 3)
  for decision in stored_decisions {
    assert_eq(decision.status, @contracts.DECISION_STATUS_EXPIRED)
  }
  for chat in created_chats {
    let messages = match state.store.list_chat_messages(chat.id, "", 10) {
      Ok(value) => value
      Err(message) => fail("list_chat_messages failed: " + message)
    }
    assert_eq(messages.length(), 1)
    assert_eq(messages[0].role, @contracts.CHAT_MESSAGE_ROLE_SYSTEM)
    assert_eq(messages[0].actor, "host")
    assert_eq(
      messages[0].body,
      @contracts.CHAT_HOST_RESTART_BOUNDARY_BODY,
    )
    assert_true(messages[0].agent_session_id != "")
  }
  // A repeated reconcile must repair nothing into a second boundary.
  match reconcile_agent_sessions(state) {
    Ok(_) => ()
    Err(message) => fail("second startup reconcile failed: " + message)
  }
  for chat in created_chats {
    let messages = match state.store.list_chat_messages(chat.id, "", 10) {
      Ok(value) => value
      Err(message) => fail("second list_chat_messages failed: " + message)
    }
    assert_eq(messages.length(), 1)
  }
  state.store.close()
}

///|
async test "Concurrent Chat agent_session.start yields one active session and one conflict" {
  let dir = @fs.tmpdir(prefix="monexus-bots-session-start-race-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let (_, agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        "2026-11-27T06:40:00Z",
        7_500L,
        "node",
        [script],
      ) catch {
        error => fail(error.to_string())
      }
      let start_params = fn(client_request_id : String) {
        @contracts.chat_agent_session_start_params(
          client_request_id,
          chat.id,
          agent.id,
          workspace.id,
          workspace.root,
        )
      }
      let request_one = @contracts.RpcRequest::new(
        "req_concurrent_start_one",
        @contracts.METHOD_CHAT_AGENT_SESSION_START,
        start_params("cid_concurrent_start_one"),
      )
      let request_two = @contracts.RpcRequest::new(
        "req_concurrent_start_two",
        @contracts.METHOD_CHAT_AGENT_SESSION_START,
        start_params("cid_concurrent_start_two"),
      )
      let results : @aqueue.Queue[String] = @aqueue.Queue(kind=Unbounded)
      let finished : Ref[Bool] = Ref(false)
      let max_runtimes : Ref[Int] = Ref(0)
      // Sample the live runtime map while both starts are in flight so a
      // second runtime from a leaked loser would be observed directly.
      group.spawn_bg(
        no_wait=true,
        allow_failure=true,
        async fn() {
          while true {
            let count = bots_host_runtime_count(state)
            if count > max_runtimes.val {
              max_runtimes.val = count
            }
            if finished.val {
              break
            }
            @async.sleep(1)
          }
        },
      )
      group.spawn_bg(
        no_wait=true,
        allow_failure=true,
        async fn() {
          let sink = host_test_sink()
          handle_request(state, sink, request_one)
          let text = sink.queue.get() catch { _ => "" }
          results.put(text)
        },
      )
      group.spawn_bg(
        no_wait=true,
        allow_failure=true,
        async fn() {
          let sink = host_test_sink()
          handle_request(state, sink, request_two)
          let text = sink.queue.get() catch { _ => "" }
          results.put(text)
        },
      )
      let text_one = results.get() catch { _ => fail("no response for start one") }
      let text_two = results.get() catch { _ => fail("no response for start two") }
      finished.val = true
      @async.sleep(20)
      let response_one = bots_host_response(text_one) catch {
        error => fail(error.to_string())
      }
      let response_two = bots_host_response(text_two) catch {
        error => fail(error.to_string())
      }
      let mut winner_text = ""
      let mut loser_text = ""
      match (response_one.error, response_two.error) {
        (None, Some(_)) => {
          winner_text = text_one
          loser_text = text_two
        }
        (Some(_), None) => {
          winner_text = text_two
          loser_text = text_one
        }
        _ => fail("expected exactly one successful concurrent start")
      }
      let loser_error = bots_host_error(loser_text)
      assert_eq(bots_host_error_kind(loser_error), "conflict")
      assert_true(loser_error.message.contains("at most one"))
      let winner = match
        @contracts.chat_agent_session_from_result(
          bots_host_result(winner_text),
        ) {
        Ok(value) => value
        Err(message) => fail("winning chat.agent_session.start: " + message)
      }
      assert_eq(winner.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].id, winner.id)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_true(bots_host_has_runtime(state, winner.runtime_session_id))
      assert_eq(bots_host_runtime_count(state), 1)
      assert_true(max_runtimes.val >= 1)
      assert_true(max_runtimes.val <= 1)
      // End the winner so the fixture leaves no runtime behind.
      let end_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_concurrent_start_end",
          @contracts.METHOD_CHAT_AGENT_SESSION_END,
          @contracts.chat_agent_session_end_params(
            "cid_concurrent_start_end",
            winner.id,
            @contracts.AGENT_SESSION_END_REASON_TURN_END,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let ended = match
        @contracts.chat_agent_session_from_result(bots_host_result(end_text)) {
        Ok(value) => value
        Err(message) => fail("winner chat.agent_session.end: " + message)
      }
      assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(bots_host_runtime_count(state), 0)
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async test "Chat agent_session.end during start fails the session and stops the runtime" {
  let dir = @fs.tmpdir(prefix="monexus-bots-session-start-end-race-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let now = "2026-11-27T06:55:00Z"
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      // Delay the ACP handshake so the Bot session remains `starting` while
      // the end request runs; the runtime launch itself happens outside the
      // host mutex.
      let (_, agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        now,
        7_550L,
        "sh",
        ["-c", "sleep 1; exec node " + script],
      ) catch {
        error => fail(error.to_string())
      }
      let start_queue : @aqueue.Queue[String] = @aqueue.Queue(kind=Unbounded)
      group.spawn_bg(
        no_wait=true,
        allow_failure=true,
        async fn() {
          let sink = host_test_sink()
          handle_request(
            state,
            sink,
            @contracts.RpcRequest::new(
              "req_session_start_end_race",
              @contracts.METHOD_CHAT_AGENT_SESSION_START,
              @contracts.chat_agent_session_start_params(
                "cid_session_start_end_race",
                chat.id,
                agent.id,
                workspace.id,
                workspace.root,
              ),
            ),
          )
          let text = sink.queue.get() catch { _ => "" }
          start_queue.put(text)
        },
      )
      let starting_deadline = @async.now() + 10_000L
      let mut starting : @contracts.AgentSession? = None
      while @async.now() < starting_deadline {
        let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
          error => fail(error.to_string())
        }
        if sessions.length() == 1 &&
          sessions[0].state == @contracts.AGENT_SESSION_STATE_STARTING {
          starting = Some(sessions[0])
          break
        }
        @async.sleep(5)
      }
      let target = match starting {
        Some(value) => value
        None => fail("start never exposed a starting AgentSession")
      }
      let end_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_start_end_race_end",
          @contracts.METHOD_CHAT_AGENT_SESSION_END,
          @contracts.chat_agent_session_end_params(
            "cid_session_start_end_race_end",
            target.id,
            @contracts.AGENT_SESSION_END_REASON_TURN_END,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let ended = match
        @contracts.chat_agent_session_from_result(bots_host_result(end_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.end during start: " + message)
      }
      assert_eq(ended.id, target.id)
      assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_FAILED)
      let start_response = match
        @async.with_timeout_opt(15_000, async fn() { start_queue.get() }) {
        Some(value) => value
        None => fail("start did not respond after the end won")
      }
      let start_error = bots_host_error(start_response)
      assert_true(start_error.message.contains("transition"))
      assert_eq(bots_host_runtime_count(state), 0)
      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].id, target.id)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_FAILED)
      let get_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_start_end_race_get",
          @contracts.METHOD_CHAT_GET,
          @contracts.chat_get_params("cid_session_start_end_race_get", chat.id),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let detail = match
        @contracts.chat_from_result(bots_host_result(get_text)) {
        Ok(value) => value
        Err(message) => fail("chat.get after start/end race: " + message)
      }
      match detail.active_agent_session {
        Some(_) => fail("failed AgentSession is still returned as active")
        None => ()
      }
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async test "Chat agent_session.start failure records a failed session and a terminal session can switch Agent" {
  let dir = @fs.tmpdir(prefix="monexus-bots-session-start-fail-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let now = "2026-11-27T07:00:00Z"
      let (bot, failing_agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        now,
        7_600L,
        "node",
        ["-e", "process.exit(1)"],
      ) catch {
        error => fail(error.to_string())
      }
      let start_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_start_fail",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_session_start_fail",
            chat.id,
            failing_agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let start_error = bots_host_error(start_text)
      assert_true(start_error.message.contains("runtime start failed"))
      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_FAILED)
      assert_eq(
        sessions[0].end_reason,
        @contracts.AGENT_SESSION_END_REASON_ERROR,
      )
      assert_eq(sessions[0].runtime_session_id, "")
      assert_eq(bots_host_runtime_count(state), 0)

      // The failed session is terminal, so this Chat may retry with another
      // Agent; no new Chat is required once the old session is over.
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let healthy_agent = @contracts.AgentRecord::new(
        id=@contracts.new_agent_id(7_603L),
        org_id=bot.org_id,
        bot_id=bot.id,
        name="Host Runtime Healthy Worker",
        runtime_binding=bots_host_binding([script]),
        created_at=now,
        permission_scope=["repo:read"],
        state=@contracts.AGENT_LIFECYCLE_ACTIVE,
      )
      state.mutex.acquire()
      match
        state.store.create_agent(healthy_agent, "", "owner", "test", now) {
      Ok(_) => ()
      Err(message) => {
        state.mutex.release()
        fail("cannot create the healthy Agent: " + message)
      }
      }
      state.mutex.release()
      let retry_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_start_retry",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_session_start_retry",
            chat.id,
            healthy_agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let retried = match
        @contracts.chat_agent_session_from_result(bots_host_result(retry_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.start retry: " + message)
      }
      assert_eq(retried.agent_id, healthy_agent.id)
      assert_eq(retried.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      let end_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_session_retry_end",
          @contracts.METHOD_CHAT_AGENT_SESSION_END,
          @contracts.chat_agent_session_end_params(
            "cid_session_retry_end",
            retried.id,
            @contracts.AGENT_SESSION_END_REASON_TURN_END,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let ended = match
        @contracts.chat_agent_session_from_result(bots_host_result(end_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.end retry: " + message)
      }
      assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
      let retry_sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(retry_sessions.length(), 2)
      assert_eq(retry_sessions[0].state, @contracts.AGENT_SESSION_STATE_FAILED)
      assert_eq(retry_sessions[1].agent_id, healthy_agent.id)
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async fn bots_host_memory_read(
  state : HostState,
  request_id : String,
  client_id : String,
  bot_id : String,
) -> String raise {
  bots_host_call(
    state,
    @contracts.RpcRequest::new(
      request_id,
      @contracts.METHOD_BOT_MEMORY_READ,
      @contracts.bot_memory_read_params(client_id, bot_id),
    ),
  )
}

///|
async fn bots_host_memory_write(
  state : HostState,
  request_id : String,
  client_id : String,
  bot_id : String,
  content : String,
  base_digest : String,
) -> String raise {
  bots_host_call(
    state,
    @contracts.RpcRequest::new(
      request_id,
      @contracts.METHOD_BOT_MEMORY_WRITE,
      @contracts.bot_memory_write_params(
        client_id,
        bot_id,
        content,
        base_digest~,
        actor="owner",
      ),
    ),
  )
}

///|
async test "Bot shared memory round-trips, audits, redacts and refuses stale saves" {
  let dir = "/tmp/monexus-host-bot-memory-test"
  @fs.rmdir(dir, recursive=true) catch { _ => () }
  let state = host_test_state(dir, false) catch {
    error => fail(error.to_string())
  }
  let bot_id = @contracts.new_bot_id(7_300L)
  let bot = {
    ..bots_host_bot(),
    id: bot_id,
    home: "",
    memory_ref: @bots.bot_memory_namespace(bot_id),
  }
  let created_text = bots_host_create(
    state,
    "req_mem_bot_create",
    "cid_mem_bot_create",
    bot,
  ) catch {
    error => fail(error.to_string())
  }
  let created = match @contracts.bot_from_result(bots_host_result(created_text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  assert_eq(created.memory_ref, @bots.bot_memory_namespace(bot_id))
  let memory_path = state.state_dir + "/bots/" + bot_id + "/MEMORY.md"
  let before_read = bots_host_memory_read(
    state,
    "req_mem_read_empty",
    "cid_mem_read_empty",
    bot_id,
  ) catch {
    error => fail(error.to_string())
  }
  let empty = match
    @contracts.bot_memory_read_from_result(bots_host_result(before_read)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.read result: " + message)
  }
  assert_eq(empty.content, "")
  assert_eq(empty.bytes, 0)
  assert_true(empty.digest.has_prefix("fnv-"))

  let first_body = "# Shared memory\n\n- keeps pricing decisions\n- owner prefers short briefs\n"
  let before_write = bots_last_seq_or_zero(state)
  let first_write = bots_host_memory_write(
    state,
    "req_mem_write_first",
    "cid_mem_write_first",
    bot_id,
    first_body,
    empty.digest,
  ) catch {
    error => fail(error.to_string())
  }
  let first = match
    @contracts.bot_memory_write_from_result(bots_host_result(first_write)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.write result: " + message)
  }
  assert_eq(first.bot_id, bot_id)
  assert_eq(first.bytes, first_body.length())
  assert_true(first.digest != empty.digest)
  assert_false(first.redacted)
  assert_true(first.artifact_id.has_prefix("art_"))
  let file_after_first = @fs.read_file(memory_path).text() catch {
    error => fail("cannot read Bot memory file: " + error.to_string())
  }
  assert_eq(file_after_first, first_body)
  let diff_path = state.state_dir +
    "/bots/" +
    bot_id +
    "/artifacts/" +
    first.artifact_id +
    ".diff"
  assert_true(@fs.exists(diff_path))
  let diff_text = @fs.read_file(diff_path).text() catch {
    error => fail("cannot read Bot memory diff: " + error.to_string())
  }
  assert_true(diff_text.contains("+ - keeps pricing decisions"))
  assert_true(diff_text.contains("before="))

  let requested = bots_host_events_of_type(
    state,
    before_write,
    @contracts.EVENT_BOT_MEMORY_WRITE_REQUESTED,
  ) catch {
    error => fail(error.to_string())
  }
  let committed = bots_host_events_of_type(
    state,
    before_write,
    @contracts.EVENT_BOT_MEMORY_WRITE_COMMITTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(requested.length(), 1)
  assert_eq(committed.length(), 1)
  assert_eq(requested[0].subject, "bot/" + bot_id)
  assert_eq(committed[0].subject, "bot/" + bot_id)
  let requested_payload = match @contracts.as_object(requested[0].payload) {
    Some(value) => value
    None => fail("requested event payload is not an object")
  }
  assert_eq(
    @contracts.string_field_or(requested_payload, "requested_scope", ""),
    @bots.bot_memory_namespace(bot_id),
  )
  assert_eq(@contracts.string_field_or(requested_payload, "actor", ""), "owner")
  let committed_payload = match @contracts.as_object(committed[0].payload) {
    Some(value) => value
    None => fail("committed event payload is not an object")
  }
  assert_eq(
    @contracts.string_field_or(committed_payload, "artifact_id", ""),
    first.artifact_id,
  )
  assert_eq(@contracts.string_field_or(committed_payload, "digest", ""), first.digest)
  assert_eq(@contracts.int_field_or(committed_payload, "bytes", 0), first.bytes)

  let read_first = bots_host_memory_read(
    state,
    "req_mem_read_first",
    "cid_mem_read_first",
    bot_id,
  ) catch {
    error => fail(error.to_string())
  }
  let read_after_first = match
    @contracts.bot_memory_read_from_result(bots_host_result(read_first)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.read result: " + message)
  }
  assert_eq(read_after_first.content, first_body)
  assert_eq(read_after_first.digest, first.digest)

  // Re-saving identical text is a no-op: no fake audit entry or artifact.
  let noop_text = bots_host_memory_write(
    state,
    "req_mem_write_noop",
    "cid_mem_write_noop",
    bot_id,
    first_body,
    first.digest,
  ) catch {
    error => fail(error.to_string())
  }
  let noop = match
    @contracts.bot_memory_write_from_result(bots_host_result(noop_text)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.write result: " + message)
  }
  assert_eq(noop.artifact_id, "")
  assert_eq(noop.digest, first.digest)
  let committed_after_noop = bots_host_events_of_type(
    state,
    before_write,
    @contracts.EVENT_BOT_MEMORY_WRITE_COMMITTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(committed_after_noop.length(), 1)

  // A stale base_digest is refused, audited as denied and never overwrites.
  let stale_seq = bots_last_seq_or_zero(state)
  let stale_text = bots_host_memory_write(
    state,
    "req_mem_write_stale",
    "cid_mem_write_stale",
    bot_id,
    "# overwrite me\n",
    empty.digest,
  ) catch {
    error => fail(error.to_string())
  }
  let stale_error = bots_host_error(stale_text)
  assert_true(stale_error.message.contains("Conflict"))
  assert_true(stale_error.message.contains("Bot memory changed"))
  let file_after_stale = @fs.read_file(memory_path).text() catch {
    error => fail("cannot read Bot memory file: " + error.to_string())
  }
  assert_eq(file_after_stale, first_body)
  let denied = bots_host_events_of_type(
    state,
    stale_seq,
    @contracts.EVENT_BOT_MEMORY_WRITE_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(denied.length(), 1)
  let denied_payload = match @contracts.as_object(denied[0].payload) {
    Some(value) => value
    None => fail("denied event payload is not an object")
  }
  assert_true(
    @contracts.string_field_or(denied_payload, "reason", "").contains("changed"),
  )
  assert_eq(
    @contracts.string_field_or(denied_payload, "bot_id", ""),
    bot_id,
  )

  let second_body = "# Shared memory\n\n- keeps pricing decisions\n- now prefers tables\n"
  let second_write = bots_host_memory_write(
    state,
    "req_mem_write_second",
    "cid_mem_write_second",
    bot_id,
    second_body,
    first.digest,
  ) catch {
    error => fail(error.to_string())
  }
  let second = match
    @contracts.bot_memory_write_from_result(bots_host_result(second_write)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.write result: " + message)
  }
  assert_true(second.digest != first.digest)
  assert_true(second.artifact_id != first.artifact_id)
  assert_true(@fs.exists(diff_path))
  let second_diff_path = state.state_dir +
    "/bots/" +
    bot_id +
    "/artifacts/" +
    second.artifact_id +
    ".diff"
  assert_true(@fs.exists(second_diff_path))
  let read_second = bots_host_memory_read(
    state,
    "req_mem_read_second",
    "cid_mem_read_second",
    bot_id,
  ) catch {
    error => fail(error.to_string())
  }
  let after_second = match
    @contracts.bot_memory_read_from_result(bots_host_result(read_second)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.read result: " + message)
  }
  assert_eq(after_second.content, second_body)
  assert_eq(after_second.digest, second.digest)

  // Secret-shaped text is redacted before disk, artifact, event payload and
  // the returned digest; the response tells the caller it was redacted.
  let secret_seq = bots_last_seq_or_zero(state)
  let secret_body = "password=ghost-secret\nuse sk-abcdef1234567890 now\n"
  let secret_write = bots_host_memory_write(
    state,
    "req_mem_write_secret",
    "cid_mem_write_secret",
    bot_id,
    secret_body,
    second.digest,
  ) catch {
    error => fail(error.to_string())
  }
  let secret_saved = match
    @contracts.bot_memory_write_from_result(bots_host_result(secret_write)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.write result: " + message)
  }
  assert_true(secret_saved.redacted)
  let secret_memory = @fs.read_file(memory_path).text() catch {
    error => fail("cannot read redacted Bot memory: " + error.to_string())
  }
  assert_false(secret_memory.contains("ghost-secret"))
  assert_false(secret_memory.contains("abcdef1234567890"))
  assert_true(secret_memory.contains("[redacted]"))
  let secret_diff_path = state.state_dir +
    "/bots/" +
    bot_id +
    "/artifacts/" +
    secret_saved.artifact_id +
    ".diff"
  let secret_diff = @fs.read_file(secret_diff_path).text() catch {
    error => fail("cannot read redacted diff: " + error.to_string())
  }
  assert_false(secret_diff.contains("ghost-secret"))
  assert_false(secret_diff.contains("abcdef1234567890"))
  let secret_committed = bots_host_events_of_type(
    state,
    secret_seq,
    @contracts.EVENT_BOT_MEMORY_WRITE_COMMITTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(secret_committed.length(), 1)
  assert_false(secret_committed[0].payload.stringify().contains("ghost-secret"))
  assert_false(secret_committed[0].payload.stringify().contains("abcdef1234567890"))
  let secret_requested = bots_host_events_of_type(
    state,
    secret_seq,
    @contracts.EVENT_BOT_MEMORY_WRITE_REQUESTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(secret_requested.length(), 1)
  assert_false(secret_requested[0].payload.stringify().contains("ghost-secret"))

  // The content cap is enforced before any write and leaves memory unchanged.
  let latest_read = bots_host_memory_read(
    state,
    "req_mem_read_latest",
    "cid_mem_read_latest",
    bot_id,
  ) catch {
    error => fail(error.to_string())
  }
  let latest = match
    @contracts.bot_memory_read_from_result(bots_host_result(latest_read)) {
    Ok(value) => value
    Err(message) => fail("bot.memory.read result: " + message)
  }
  let mut huge = ""
  for i = 0; i < @contracts.BOT_MEMORY_MAX_BYTES + 1; i = i + 1 {
    huge = huge + "x"
  }
  let huge_text = bots_host_memory_write(
    state,
    "req_mem_write_huge",
    "cid_mem_write_huge",
    bot_id,
    huge,
    latest.digest,
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(huge_text).message.contains("262144"))
  let file_after_huge = @fs.read_file(memory_path).text() catch {
    error => fail("cannot read Bot memory file: " + error.to_string())
  }
  assert_eq(file_after_huge, secret_memory)

  // Unknown Bots are NotFound and create no memory folder.
  let missing_id = @contracts.new_bot_id(7_399L)
  let missing_read = bots_host_memory_read(
    state,
    "req_mem_read_missing",
    "cid_mem_read_missing",
    missing_id,
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(missing_read).message.contains("NotFound"))
  let missing_write = bots_host_memory_write(
    state,
    "req_mem_write_missing",
    "cid_mem_write_missing",
    missing_id,
    "no bot",
    "",
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(missing_write).message.contains("NotFound"))
  assert_false(@fs.exists(state.state_dir + "/bots/" + missing_id + "/MEMORY.md"))
}

///|
async test "Bot-owned Agents share Bot memory while legacy Agents keep private memory" {
  let dir = "/tmp/monexus-host-bot-memory-agents-test"
  @fs.rmdir(dir, recursive=true) catch { _ => () }
  let state = host_test_state(dir, false) catch {
    error => fail(error.to_string())
  }
  let bot_id = @contracts.new_bot_id(7_310L)
  let bot = {
    ..bots_host_bot(),
    id: bot_id,
    home: "",
    memory_ref: @bots.bot_memory_namespace(bot_id),
  }
  let bot_text = bots_host_create(
    state,
    "req_mem_agent_bot",
    "cid_mem_agent_bot",
    bot,
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.bot_from_result(bots_host_result(bot_text)) {
    Ok(created) => assert_eq(created.id, bot_id)
    Err(message) => fail("bot.create result: " + message)
  }
  let agent_id = @contracts.new_agent_id(7_311L)
  let agent = { ..bots_host_agent(bot), id: agent_id, bot_id: bot_id, }
  let agent_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_agent_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_mem_agent_create",
        bot_id,
        agent,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.agent_from_result(bots_host_result(agent_text)) {
    Ok(created) => assert_eq(created.id, agent_id)
    Err(message) => fail("bot.agent.create result: " + message)
  }
  let agent_home = state.state_dir + "/agents/" + agent_id
  let agents_read = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_agent_agents",
      @contracts.METHOD_AGENT_MEMORY_READ,
      @contracts.agent_memory_read_params(
        "cid_mem_agent_agents",
        agent_id,
        "AGENTS.md",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.as_object(bots_host_result(agents_read)) {
    Some(object) =>
      assert_true(
        @contracts.string_field_or(object, "content", "").contains(
          "read-only operating contract",
        ),
      )
    None => fail("agent.memory.read result is not an object")
  }
  // A Bot-owned Agent has no private MEMORY.md; only its AGENTS.md exists.
  assert_true(@fs.exists(agent_home + "/AGENTS.md"))
  assert_false(@fs.exists(agent_home + "/MEMORY.md"))

  let shared_body = "# Bot shared memory\n\n- Agent learned: weekly pricing review\n"
  let before_agent_write = bots_last_seq_or_zero(state)
  let write_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_agent_write",
      @contracts.METHOD_AGENT_MEMORY_WRITE,
      @contracts.agent_memory_write_params(
        "cid_mem_agent_write",
        agent_id,
        "MEMORY.md",
        shared_body,
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.as_object(bots_host_result(write_text)) {
    Some(object) => {
      assert_true(@contracts.bool_field_or(object, "ok", false))
      assert_eq(@contracts.int_field_or(object, "bytes", 0), shared_body.length())
      assert_true(
        @contracts.string_field_or(object, "digest", "").has_prefix("fnv-"),
      )
    }
    None => fail("agent.memory.write result is not an object")
  }
  let bot_memory_path = state.state_dir + "/bots/" + bot_id + "/MEMORY.md"
  let shared_file = @fs.read_file(bot_memory_path).text() catch {
    error => fail("cannot read shared Bot memory: " + error.to_string())
  }
  assert_eq(shared_file, shared_body)
  assert_false(@fs.exists(agent_home + "/MEMORY.md"))
  let read_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_agent_read",
      @contracts.METHOD_AGENT_MEMORY_READ,
      @contracts.agent_memory_read_params(
        "cid_mem_agent_read",
        agent_id,
        "MEMORY.md",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.as_object(bots_host_result(read_text)) {
    Some(object) =>
      assert_eq(@contracts.string_field_or(object, "content", ""), shared_body)
    None => fail("agent.memory.read result is not an object")
  }
  let bot_read = bots_host_memory_read(
    state,
    "req_mem_agent_bot_read",
    "cid_mem_agent_bot_read",
    bot_id,
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.bot_memory_read_from_result(bots_host_result(bot_read)) {
    Ok(record) => assert_eq(record.content, shared_body)
    Err(message) => fail("bot.memory.read result: " + message)
  }
  // The Agent memory write on a Bot-owned Agent is audited on bot.memory.*
  // with the initiating Agent, not as a private agent.memory.updated write.
  let committed = bots_host_events_of_type(
    state,
    before_agent_write,
    @contracts.EVENT_BOT_MEMORY_WRITE_COMMITTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(committed.length(), 1)
  let committed_payload = match @contracts.as_object(committed[0].payload) {
    Some(value) => value
    None => fail("committed event payload is not an object")
  }
  assert_eq(
    @contracts.string_field_or(committed_payload, "agent_id", ""),
    agent_id,
  )
  let agent_updated_events = bots_host_events_of_type(
    state,
    before_agent_write,
    @contracts.EVENT_AGENT_MEMORY_UPDATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(agent_updated_events.length(), 0)

  // Legacy Agents without a stored Agent record keep their private MEMORY.md.
  let legacy_body = "# Legacy memory\n\n- mock agent keeps concise replies\n"
  let legacy_write = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_legacy_write",
      @contracts.METHOD_AGENT_MEMORY_WRITE,
      @contracts.agent_memory_write_params(
        "cid_mem_legacy_write",
        "mock",
        "MEMORY.md",
        legacy_body,
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.as_object(bots_host_result(legacy_write)) {
    Some(object) => assert_true(@contracts.bool_field_or(object, "ok", false))
    None => fail("legacy agent.memory.write result is not an object")
  }
  let legacy_path = state.state_dir + "/agents/mock/MEMORY.md"
  let legacy_file = @fs.read_file(legacy_path).text() catch {
    error => fail("cannot read legacy MEMORY.md: " + error.to_string())
  }
  assert_eq(legacy_file, legacy_body)
  let legacy_read = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_mem_legacy_read",
      @contracts.METHOD_AGENT_MEMORY_READ,
      @contracts.agent_memory_read_params(
        "cid_mem_legacy_read",
        "mock",
        "MEMORY.md",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  match @contracts.as_object(bots_host_result(legacy_read)) {
    Some(object) =>
      assert_eq(@contracts.string_field_or(object, "content", ""), legacy_body)
    None => fail("legacy agent.memory.read result is not an object")
  }
}

///|
async test "chat.agent.switch prepares a new runtime, commits a visible handoff and keeps one active session" {
  let dir = @fs.tmpdir(prefix="monexus-bots-agent-switch-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let now = "2026-11-27T07:20:00Z"
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let (bot, old_agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        now,
        7_700L,
        "node",
        [script],
      ) catch {
        error => fail(error.to_string())
      }
      let target = @contracts.AgentRecord::new(
        id=@contracts.new_agent_id(7_703L),
        org_id=bot.org_id,
        bot_id=bot.id,
        name="Host Runtime Handoff Worker",
        runtime_binding={
          ..bots_host_binding([script]),
          model_profile: "handoff",
          hash: "sha256:host-rpc-binding-switch",
        },
        created_at=now,
        permission_scope=[],
        state=@contracts.AGENT_LIFECYCLE_ACTIVE,
      )
      state.mutex.acquire()
      match state.store.create_agent(target, "", "owner", "test", now) {
        Ok(_) => ()
        Err(message) => {
          state.mutex.release()
          fail("cannot create the switch target Agent: " + message)
        }
      }
      state.mutex.release()

      let start_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_start",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_switch_start",
            chat.id,
            old_agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let old_session = match
        @contracts.chat_agent_session_from_result(bots_host_result(start_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.start result: " + message)
      }
      assert_eq(old_session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_true(old_session.runtime_session_id != "")
      let old_runtime_id = old_session.runtime_session_id
      assert_eq(bots_host_runtime_count(state), 1)

      // Seed pending old-session Decisions (permission bound to the runtime
      // handle, approval bound to the canonical session boundary) so the switch
      // commit must expire them even though neither has a live answer yet.
      let old_pending_permission = @contracts.DecisionRecord::new(
        id=@contracts.new_id("dec", 7_704L),
        kind=@contracts.DECISION_KIND_PERMISSION,
        title="Permission request: shell",
        detail="old runtime asked for shell access",
        session_id=old_runtime_id,
        agent_id=old_agent.id,
        options=[
          @contracts.DecisionOption::new(
            option_id="allow_once",
            name="Allow once",
            kind="allow_once",
          ),
        ],
        created_at=now,
      ).with_project_scope(
        project_id="",
        bot_id=bot.id,
        chat_id=chat.id,
        agent_session_id=old_session.id,
      )
      let old_pending_approval = @contracts.DecisionRecord::new(
        id=@contracts.new_id("dec", 7_705L),
        kind=@contracts.DECISION_KIND_APPROVAL,
        title="Approval needed: old session command",
        detail="old session left a pending approval",
        session_id="",
        agent_id=old_agent.id,
        options=[
          @contracts.DecisionOption::new(
            option_id=@contracts.DECISION_OPTION_APPROVE,
            name="Approve once",
            kind="allow_once",
          ),
          @contracts.DecisionOption::new(
            option_id=@contracts.DECISION_OPTION_DENY,
            name="Deny",
            kind="reject_once",
          ),
        ],
        created_at=now,
      ).with_project_scope(
        project_id="",
        bot_id=bot.id,
        chat_id=chat.id,
        agent_session_id=old_session.id,
        risk=@contracts.RISK_HIGH,
      )
      state.mutex.acquire()
      let seeded_permission_event = state.append_decision_event(
        @contracts.EVENT_DECISION_REQUESTED,
        old_pending_permission.id,
        @contracts.decision_payload(old_pending_permission),
        old_pending_permission,
      )
      let seeded_approval_event = state.append_decision_event(
        @contracts.EVENT_DECISION_REQUESTED,
        old_pending_approval.id,
        @contracts.decision_payload(old_pending_approval),
        old_pending_approval,
      )
      state.mutex.release()
      match seeded_permission_event {
        Ok(_) => ()
        Err(message) => fail("cannot seed old permission Decision: " + message)
      }
      match seeded_approval_event {
        Ok(_) => ()
        Err(message) => fail("cannot seed old approval Decision: " + message)
      }

      let before_switch = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let switch_request = @contracts.RpcRequest::new(
        "req_agent_switch",
        @contracts.METHOD_CHAT_AGENT_SWITCH,
        @contracts.chat_agent_switch_params(
          "cid_agent_switch",
          chat.id,
          target.id,
          workspace.id,
          workspace.root,
        ),
      )
      let switch_text = bots_host_call(state, switch_request) catch {
        error => fail(error.to_string())
      }
      let switched = match
        @contracts.chat_agent_switch_from_result(bots_host_result(switch_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent.switch result: " + message)
      }
      assert_true(switched.boundary_id.has_prefix("hnd_"))
      assert_eq(switched.from_session.id, old_session.id)
      assert_eq(switched.from_session.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        switched.from_session.end_reason,
        @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
      )
      assert_eq(switched.from_session.runtime_session_id, old_runtime_id)
      assert_eq(switched.agent.id, target.id)

      assert_true(switched.to_session.id != old_session.id)
      assert_eq(switched.to_session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_eq(switched.to_session.agent_id, target.id)
      assert_eq(switched.to_session.chat_id, chat.id)
      assert_eq(switched.to_session.handoff_from_session_id, old_session.id)
      assert_eq(switched.to_session.workspace_id, workspace.id)
      assert_eq(switched.to_session.workspace_root, workspace.root)
      assert_true(switched.to_session.runtime_session_id != "")
      assert_true(switched.to_session.runtime_session_id != old_runtime_id)
      // The target permission snapshot was re-evaluated and rewritten.
      assert_eq(
        switched.old_permission_snapshot_hash,
        old_session.permission_snapshot_hash,
      )
      assert_eq(
        switched.new_permission_snapshot_hash,
        switched.to_session.permission_snapshot_hash,
      )
      assert_true(
        switched.new_permission_snapshot_hash !=
        switched.old_permission_snapshot_hash,
      )

      match switched.chat.active_agent_session {
        Some(active) => assert_eq(active.id, switched.to_session.id)
        None => fail("switch result ChatDetail has no active AgentSession")
      }
      match switched.chat.agent {
        Some(agent) => assert_eq(agent.id, target.id)
        None => fail("switch result ChatDetail has no bound Agent")
      }
      assert_eq(switched.chat.chat.state, @contracts.CHAT_STATE_ACTIVE)

      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 2)
      let nonterminal = sessions.filter(fn(session) {
        session.state == @contracts.AGENT_SESSION_STATE_STARTING ||
        session.state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
        session.state == @contracts.AGENT_SESSION_STATE_WAITING ||
        session.state == @contracts.AGENT_SESSION_STATE_ENDING
      })
      assert_eq(nonterminal.length(), 1)
      assert_eq(nonterminal[0].id, switched.to_session.id)
      let mut old_is_ended = false
      for session in sessions {
        if session.id == old_session.id {
          old_is_ended =
            session.state == @contracts.AGENT_SESSION_STATE_ENDED &&
            session.end_reason == @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH
        }
      }
      assert_true(old_is_ended)

      // The previous runtime was stopped and only the prepared target runtime
      // remains registered.
      assert_true(!bots_host_has_runtime(state, old_runtime_id))
      assert_true(bots_host_has_runtime(state, switched.to_session.runtime_session_id))
      assert_eq(bots_host_runtime_count(state), 1)

      // The switch commit expired the old session's pending Decisions under the
      // same lock; neither can authorize the new AgentSession.
      let expired_after_switch = bots_host_decision_list(
        state,
        "cid_switch_expired_decisions",
        @contracts.DECISION_STATUS_EXPIRED,
      ) catch {
        error => fail(error.to_string())
      }
      let expired_old_permission = expired_after_switch.filter(fn(record) {
        record.id == old_pending_permission.id
      })
      assert_eq(expired_old_permission.length(), 1)
      assert_eq(
        expired_old_permission[0].status,
        @contracts.DECISION_STATUS_EXPIRED,
      )
      assert_true(
        expired_old_permission[0].delivery_error.contains(
          "Agent switched before the decision was answered",
        ),
      )
      assert_eq(expired_old_permission[0].agent_session_id, old_session.id)
      let expired_old_approval = expired_after_switch.filter(fn(record) {
        record.id == old_pending_approval.id
      })
      assert_eq(expired_old_approval.length(), 1)
      assert_eq(
        expired_old_approval[0].status,
        @contracts.DECISION_STATUS_EXPIRED,
      )
      assert_true(
        expired_old_approval[0].delivery_error.contains(
          "Agent switched before the decision was answered",
        ),
      )
      assert_eq(expired_old_approval[0].agent_session_id, old_session.id)
      let pending_after_switch = bots_host_decision_list(
        state,
        "cid_switch_pending_decisions",
        @contracts.DECISION_STATUS_PENDING,
      ) catch {
        error => fail(error.to_string())
      }
      assert_eq(pending_after_switch.length(), 0)
      let old_permission_answer_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_answer_old_permission",
          @contracts.METHOD_DECISION_RESPOND,
          @contracts.decision_respond_params(
            "cid_switch_answer_old_permission",
            old_pending_permission.id,
            "allow_once",
            "allow old session permission",
            "owner",
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let old_permission_answer_error = bots_host_error(
        old_permission_answer_text,
      )
      assert_eq(bots_host_error_kind(old_permission_answer_error), "conflict")
      assert_true(old_permission_answer_error.message.contains("already expired"))
      let old_approval_answer_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_answer_old_approval",
          @contracts.METHOD_DECISION_RESPOND,
          @contracts.decision_respond_params(
            "cid_switch_answer_old_approval",
            old_pending_approval.id,
            @contracts.DECISION_OPTION_APPROVE,
            "approve old session approval",
            "owner",
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let old_approval_answer_error = bots_host_error(old_approval_answer_text)
      assert_eq(bots_host_error_kind(old_approval_answer_error), "conflict")
      assert_true(old_approval_answer_error.message.contains("already expired"))

      // A visible, stable, system-role boundary message records the handoff
      // and what is/is not inherited.
      let messages = bots_host_chat_messages(state, chat.id) catch {
        error => fail(error.to_string())
      }
      let mut boundary_count = 0
      let mut boundary_ok = false
      for message in messages {
        if message.body_ref == switched.boundary_id {
          boundary_count = boundary_count + 1
          boundary_ok =
            message.chat_id == chat.id &&
            message.role == @contracts.CHAT_MESSAGE_ROLE_SYSTEM &&
            message.agent_session_id == "" &&
            message.actor == "host" &&
            message.digest != "" &&
            message.body.contains(old_agent.name) &&
            message.body.contains(old_agent.id) &&
            message.body.contains(old_session.id) &&
            message.body.contains(target.name) &&
            message.body.contains(target.id) &&
            message.body.contains(switched.to_session.id) &&
            message.body.contains("agent_switch") &&
            message.body.contains("权限已重新评估") &&
            message.body.contains(switched.old_permission_snapshot_hash) &&
            message.body.contains(switched.new_permission_snapshot_hash) &&
            message.body.contains("Bot 共享记忆") &&
            message.body.contains("不继承")
        }
      }
      assert_eq(boundary_count, 1)
      assert_true(boundary_ok)

      // The canonical event trail is one correlated transaction: old ending,
      // ended, switched, new started, boundary message, then activation.
      let raw_events = match state.store.load_events_since(before_switch, 500) {
        Ok(value) => value
        Err(message) => fail("load_events_since failed: " + message)
      }
      let canonical = raw_events.filter(fn(event) {
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_ENDED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_STARTED ||
        event.event_type == @contracts.EVENT_CHAT_MESSAGE_APPENDED
      })
      assert_true(canonical.length() >= 6)
      assert_eq(
        canonical[0].event_type,
        @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED,
      )
      assert_eq(canonical[1].event_type, @contracts.EVENT_CHAT_AGENT_SESSION_ENDED)
      assert_eq(canonical[2].event_type, @contracts.EVENT_CHAT_AGENT_SWITCHED)
      assert_eq(
        canonical[3].event_type,
        @contracts.EVENT_CHAT_AGENT_SESSION_STARTED,
      )
      assert_eq(canonical[4].event_type, @contracts.EVENT_CHAT_MESSAGE_APPENDED)
      assert_eq(
        canonical[5].event_type,
        @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED,
      )
      let base_key = @contracts.chat_agent_switch_idempotency_key(
        chat.id,
        old_session.id,
        target.id,
        "cid_agent_switch",
      )
      assert_eq(canonical[2].idempotency_key, base_key)
      for index in 0..<5 {
        let event = canonical[index]
        assert_eq(event.correlation_id, switched.boundary_id)
        assert_eq(event.subject, @contracts.chat_event_subject(chat.id))
        assert_eq(event.org_id, bot.org_id)
        assert_true(event.idempotency_key.contains(base_key))
        if index > 0 {
          assert_true(event.seq > canonical[index - 1].seq)
        }
      }
      for i in 0..<5 {
        for j in 0..<5 {
          if i != j {
            assert_true(canonical[i].idempotency_key != canonical[j].idempotency_key)
          }
        }
      }
      let ending_record = match
        @contracts.chat_agent_session_updated_record(canonical[0].payload) {
        Some(value) => value
        None => fail("ending AgentSession record did not decode")
      }
      assert_eq(ending_record.state, @contracts.AGENT_SESSION_STATE_ENDING)
      assert_eq(ending_record.runtime_session_id, old_runtime_id)
      let ended_record = match
        @contracts.chat_agent_session_ended_record(canonical[1].payload) {
        Some(value) => value
        None => fail("ended AgentSession record did not decode")
      }
      assert_eq(ended_record.id, old_session.id)
      assert_eq(ended_record.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        ended_record.end_reason,
        @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
      )
      let ended_object = match @contracts.as_object(canonical[1].payload) {
        Some(value) => value
        None => fail("ended payload is not an object")
      }
      assert_eq(
        @contracts.string_field_or(ended_object, "next_session_id", ""),
        switched.to_session.id,
      )
      let switched_object = match @contracts.as_object(canonical[2].payload) {
        Some(value) => value
        None => fail("switched payload is not an object")
      }
      assert_eq(
        @contracts.string_field_or(switched_object, "from_agent_id", ""),
        old_agent.id,
      )
      assert_eq(
        @contracts.string_field_or(switched_object, "to_agent_id", ""),
        target.id,
      )
      assert_eq(
        @contracts.string_field_or(switched_object, "from_session_id", ""),
        old_session.id,
      )
      assert_eq(
        @contracts.string_field_or(switched_object, "to_session_id", ""),
        switched.to_session.id,
      )
      assert_eq(
        @contracts.string_field_or(switched_object, "boundary_id", ""),
        switched.boundary_id,
      )
      assert_eq(
        @contracts.string_field_or(
          switched_object,
          "old_permission_snapshot_hash",
          "",
        ),
        switched.old_permission_snapshot_hash,
      )
      assert_eq(
        @contracts.string_field_or(
          switched_object,
          "new_permission_snapshot_hash",
          "",
        ),
        switched.new_permission_snapshot_hash,
      )
      let started_record = match
        @contracts.chat_agent_session_started_record(canonical[3].payload) {
        Some(value) => value
        None => fail("started AgentSession record did not decode")
      }
      assert_eq(started_record.id, switched.to_session.id)
      assert_eq(started_record.state, @contracts.AGENT_SESSION_STATE_STARTING)
      assert_eq(started_record.handoff_from_session_id, old_session.id)
      assert_eq(started_record.runtime_session_id, "")
      assert_eq(
        started_record.permission_snapshot_hash,
        switched.new_permission_snapshot_hash,
      )
      let active_record = match
        @contracts.chat_agent_session_updated_record(canonical[5].payload) {
        Some(value) => value
        None => fail("activated AgentSession record did not decode")
      }
      assert_eq(active_record.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_eq(
        active_record.runtime_session_id,
        switched.to_session.runtime_session_id,
      )

      // Once the response cache is gone, retrying the same client_request_id
      // replays the committed handoff from the store instead of switching again.
      let before_durable_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq before durable repeat failed: " + message)
      }
      state.mutex.acquire()
      state.cache.clear()
      state.mutex.release()
      let durable_repeat = bots_host_call(state, switch_request) catch {
        error => fail(error.to_string())
      }
      assert_eq(durable_repeat, switch_text)
      let after_durable_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq after durable repeat failed: " + message)
      }
      assert_eq(after_durable_repeat, before_durable_repeat)
      let sessions_after_durable = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions_after_durable.length(), 2)

      // The new runtime answers prompts through the same Chat transcript.
      let send_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_send",
          @contracts.METHOD_CHAT_SEND,
          @contracts.chat_send_params(
            "cid_switch_send",
            chat.id,
            "hello after handoff",
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let sent = match
        @contracts.chat_send_result_from_json(bots_host_result(send_text)) {
        Some(value) => value
        None => fail("chat.send after switch did not decode")
      }
      assert_eq(sent.message.body, "hello after handoff")
      assert_eq(sent.session.id, switched.to_session.id)
      assert_eq(
        sent.session.runtime_session_id,
        switched.to_session.runtime_session_id,
      )
      let mut cursor = 0L
      let mut transcript = ""
      let mut saw_done = false
      let read_deadline = @async.now() + 10_000L
      let mut attempt = 0
      while @async.now() < read_deadline {
        let read_text = bots_host_call(
          state,
          @contracts.RpcRequest::new(
            "req_switch_read_" + attempt.to_string(),
            @contracts.METHOD_CHAT_READ,
            @contracts.chat_read_params(
              "cid_switch_read_" + attempt.to_string(),
              chat.id,
              cursor,
            ),
          ),
        ) catch {
          error => fail(error.to_string())
        }
        let read = match
          @contracts.chat_read_result_from_json(bots_host_result(read_text)) {
          Some(value) => value
          None => fail("chat.read after switch did not decode")
        }
        assert_eq(read.session_id, switched.to_session.id)
        assert_true(read.cursor >= cursor)
        transcript = transcript + read.text
        cursor = read.cursor
        if transcript.contains("done") {
          saw_done = true
          break
        }
        attempt = attempt + 1
        @async.sleep(50)
      }
      assert_true(saw_done)
      assert_true(transcript.contains("MOCK#1 start"))

      // Retrying the RPC with the same client_request_id returns the cached
      // switch result and writes neither a second handoff nor a second session.
      let before_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq before repeat failed: " + message)
      }
      let repeat_text = bots_host_call(state, switch_request) catch {
        error => fail(error.to_string())
      }
      assert_eq(repeat_text, switch_text)
      let after_repeat = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq after repeat failed: " + message)
      }
      assert_eq(after_repeat, before_repeat)
      let sessions_after_repeat = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions_after_repeat.length(), 2)
      assert_eq(bots_host_runtime_count(state), 1)
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async test "chat.agent.switch runtime prep failure leaves the old session active and discards the prepared runtime" {
  let dir = @fs.tmpdir(prefix="monexus-bots-agent-switch-fail-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let now = "2026-11-27T07:25:00Z"
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let (bot, old_agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        now,
        7_710L,
        "node",
        [script],
      ) catch {
        error => fail(error.to_string())
      }
      let failing_target = @contracts.AgentRecord::new(
        id=@contracts.new_agent_id(7_713L),
        org_id=bot.org_id,
        bot_id=bot.id,
        name="Host Runtime Broken Handoff Worker",
        runtime_binding={
          ..bots_host_binding(["-e", "process.exit(1)"]),
          model_profile: "broken-handoff",
          hash: "sha256:host-rpc-binding-switch-failing",
        },
        created_at=now,
        permission_scope=[],
        state=@contracts.AGENT_LIFECYCLE_ACTIVE,
      )
      state.mutex.acquire()
      match state.store.create_agent(failing_target, "", "owner", "test", now) {
        Ok(_) => ()
        Err(message) => {
          state.mutex.release()
          fail("cannot create the failing target Agent: " + message)
        }
      }
      state.mutex.release()

      let start_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_fail_start",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_switch_fail_start",
            chat.id,
            old_agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let old_session = match
        @contracts.chat_agent_session_from_result(bots_host_result(start_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.start result: " + message)
      }
      assert_eq(old_session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_true(old_session.runtime_session_id != "")
      let old_runtime_id = old_session.runtime_session_id
      assert_eq(bots_host_runtime_count(state), 1)

      let before_switch = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let switch_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_agent_switch_fail",
          @contracts.METHOD_CHAT_AGENT_SWITCH,
          @contracts.chat_agent_switch_params(
            "cid_agent_switch_fail",
            chat.id,
            failing_target.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let switch_error = bots_host_error(switch_text)
      assert_true(switch_error.message.contains("runtime start failed"))

      // No canonical switch record was written: the old session and runtime
      // stay active, no new session or boundary message appears.
      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].id, old_session.id)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_eq(sessions[0].runtime_session_id, old_runtime_id)
      assert_true(bots_host_has_runtime(state, old_runtime_id))
      assert_eq(bots_host_runtime_count(state), 1)
      let raw_events = match state.store.load_events_since(before_switch, 500) {
        Ok(value) => value
        Err(message) => fail("load_events_since failed: " + message)
      }
      let canonical = raw_events.filter(fn(event) {
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_ENDED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_STARTED ||
        event.event_type == @contracts.EVENT_CHAT_MESSAGE_APPENDED
      })
      assert_eq(canonical.length(), 0)
      let messages = bots_host_chat_messages(state, chat.id) catch {
        error => fail(error.to_string())
      }
      for message in messages {
        assert_eq(message.body_ref, "")
      }
      let get_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_fail_get",
          @contracts.METHOD_CHAT_GET,
          @contracts.chat_get_params("cid_switch_fail_get", chat.id),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let detail = match @contracts.chat_from_result(bots_host_result(get_text)) {
        Ok(value) => value
        Err(message) => fail("chat.get after failed switch: " + message)
      }
      match detail.active_agent_session {
        Some(active) => {
          assert_eq(active.id, old_session.id)
          assert_eq(active.agent_id, old_agent.id)
        }
        None => fail("failed switch lost the old active AgentSession")
      }
      match detail.agent {
        Some(agent) => assert_eq(agent.id, old_agent.id)
        None => fail("failed switch lost the old bound Agent")
      }
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
async test "chat.agent.switch rejects a target Agent with the same runtime binding without touching the old session" {
  let dir = @fs.tmpdir(prefix="monexus-bots-agent-switch-same-") catch {
    _ => fail("cannot create a temp directory")
  }
  defer @async.protect_from_cancel(async fn() {
    @fs.rmdir(dir, recursive=true) catch { _ => () }
  })
  let done : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let inner_group : Ref[@async.TaskGroup[Unit]?] = Ref(None)
  let state_ref : Ref[HostState?] = Ref(None)
  @async.with_task_group(async fn(outer) {
    outer.spawn_bg(
      no_wait=true,
      allow_failure=true,
      async fn() {
        done.get()
        match inner_group.val {
          Some(inner) => inner.return_immediately(())
          None => ()
        }
      },
    )
    @async.with_task_group(async fn(group) {
      let state = host_test_state(dir + "/state", false) catch {
        error => fail(error.to_string())
      }
      state_ref.val = Some(state)
      state.group.val = Some(group)
      inner_group.val = Some(group)
      let now = "2026-11-27T07:30:00Z"
      let script = bots_host_repo_file("tests/agent/mock_acp_agent.mjs") catch {
        error => fail(error.to_string())
      }
      let (bot, old_agent, chat, workspace) = bots_host_seed_runtime_chat(
        state,
        dir,
        now,
        7_720L,
        "node",
        [script],
      ) catch {
        error => fail(error.to_string())
      }
      let same_binding_target = @contracts.AgentRecord::new(
        id=@contracts.new_agent_id(7_723L),
        org_id=bot.org_id,
        bot_id=bot.id,
        name="Host Runtime Same Binding Worker",
        runtime_binding=old_agent.runtime_binding,
        created_at=now,
        permission_scope=["repo:read"],
        state=@contracts.AGENT_LIFECYCLE_ACTIVE,
      )
      state.mutex.acquire()
      match
        state.store.create_agent(same_binding_target, "", "owner", "test", now) {
      Ok(_) => ()
      Err(message) => {
        state.mutex.release()
        fail("cannot create the same-binding target Agent: " + message)
      }
      }
      state.mutex.release()

      let start_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_switch_same_start",
          @contracts.METHOD_CHAT_AGENT_SESSION_START,
          @contracts.chat_agent_session_start_params(
            "cid_switch_same_start",
            chat.id,
            old_agent.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let old_session = match
        @contracts.chat_agent_session_from_result(bots_host_result(start_text)) {
        Ok(value) => value
        Err(message) => fail("chat.agent_session.start result: " + message)
      }
      assert_eq(old_session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_true(old_session.runtime_session_id != "")
      let old_runtime_id = old_session.runtime_session_id
      assert_eq(bots_host_runtime_count(state), 1)

      let before_switch = match state.store.last_seq() {
        Ok(value) => value
        Err(message) => fail("last_seq failed: " + message)
      }
      let switch_text = bots_host_call(
        state,
        @contracts.RpcRequest::new(
          "req_agent_switch_same",
          @contracts.METHOD_CHAT_AGENT_SWITCH,
          @contracts.chat_agent_switch_params(
            "cid_agent_switch_same",
            chat.id,
            same_binding_target.id,
            workspace.id,
            workspace.root,
          ),
        ),
      ) catch {
        error => fail(error.to_string())
      }
      let switch_error = bots_host_error(switch_text)
      assert_true(switch_error.message.contains("different runtime binding"))

      let sessions = bots_host_list_chat_sessions(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(sessions.length(), 1)
      assert_eq(sessions[0].id, old_session.id)
      assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_ACTIVE)
      assert_eq(sessions[0].agent_id, old_agent.id)
      assert_eq(sessions[0].runtime_session_id, old_runtime_id)
      assert_true(bots_host_has_runtime(state, old_runtime_id))
      assert_eq(bots_host_runtime_count(state), 1)
      let raw_events = match state.store.load_events_since(before_switch, 500) {
        Ok(value) => value
        Err(message) => fail("load_events_since failed: " + message)
      }
      let canonical = raw_events.filter(fn(event) {
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_ENDED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED ||
        event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_STARTED ||
        event.event_type == @contracts.EVENT_CHAT_MESSAGE_APPENDED
      })
      assert_eq(canonical.length(), 0)
      let messages = bots_host_chat_messages(state, chat.id) catch {
        error => fail(error.to_string())
      }
      assert_eq(messages.length(), 0)
      done.put(())
    })
  })
  match state_ref.val {
    Some(state) => state.store.close()
    None => ()
  }
}

///|
fn bots_host_policy_denied_reason(
  events : Array[@contracts.EventEnvelope],
) -> String raise {
  assert_eq(events.length(), 1)
  let payload = match @contracts.as_object(events[0].payload) {
    Some(value) => value
    None => fail("creation_denied payload is not an object")
  }
  @contracts.string_field_or(payload, "reason", "")
}

///|
async test "bot.policy.update RPC persists policy controls and audits changes" {
  let state = host_test_state("/tmp/monexus-host-p2-policy-update", false) catch {
    error => fail(error.to_string())
  }
  let bot = bots_host_bot()
  let create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_policy_bot_create",
      @contracts.METHOD_BOT_CREATE,
      @contracts.bot_create_params("cid_p2_policy_bot_create", bot),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created = match @contracts.bot_from_result(bots_host_result(create_text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  assert_eq(created.create_policy, @contracts.BOT_CREATE_POLICY_AUTO)

  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_policy_update",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_policy_update",
        bot.id,
        @contracts.BOT_CREATE_POLICY_ASK,
        3,
        1,
        ["mock-acp", "dsh"],
        actor="owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let updated = match @contracts.bot_from_result(bots_host_result(update_text)) {
    Ok(value) => value
    Err(message) => fail("bot.policy.update result: " + message)
  }
  assert_eq(updated.id, bot.id)
  assert_eq(updated.create_policy, @contracts.BOT_CREATE_POLICY_ASK)
  assert_eq(updated.agent_count_cap, 3)
  assert_eq(updated.agent_concurrency_cap, 1)
  assert_eq(updated.software_allowlist, ["mock-acp", "dsh"])
  assert_true(updated.updated_at != "")

  let changed = bots_host_events_of_type(
    state,
    before,
    @contracts.EVENT_BOT_POLICY_CHANGED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(changed.length(), 1)
  let changed_payload = match @contracts.as_object(changed[0].payload) {
    Some(value) => value
    None => fail("bot.policy.changed payload is not an object")
  }
  assert_eq(@contracts.string_field_or(changed_payload, "old_policy", ""), @contracts.BOT_CREATE_POLICY_AUTO)
  assert_eq(@contracts.string_field_or(changed_payload, "new_policy", ""), @contracts.BOT_CREATE_POLICY_ASK)
  assert_eq(@contracts.int_field_or(changed_payload, "agent_count_cap", -1), 3)
  assert_eq(@contracts.int_field_or(changed_payload, "agent_concurrency_cap", -1), 1)
  assert_eq(@contracts.string_field_or(changed_payload, "actor", ""), "owner")
  assert_eq(
    @contracts.string_field_or(changed_payload, "software_allowlist_hash", ""),
    @contracts.bots_permission_set_hash(["mock-acp", "dsh"]),
  )

  // bot.get sees the updated policy controls.
  let get_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_policy_get",
      @contracts.METHOD_BOT_GET,
      @contracts.bot_get_params("cid_p2_policy_get", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let fetched = match @contracts.bot_from_result(bots_host_result(get_text)) {
    Ok(value) => value
    Err(message) => fail("bot.get result: " + message)
  }
  assert_eq(fetched.create_policy, @contracts.BOT_CREATE_POLICY_ASK)
  assert_eq(fetched.agent_count_cap, 3)
  assert_eq(fetched.software_allowlist, ["mock-acp", "dsh"])

  let seq_before_bad = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let unknown_policy_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_policy_unknown",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_policy_unknown",
        bot.id,
        "sometimes",
        3,
        1,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let unknown_error = bots_host_error(unknown_policy_text)
  assert_true(unknown_error.message.contains("unknown Bot create policy"))
  assert_eq(bots_host_error_kind(unknown_error), "invalid")
  let negative_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_policy_negative",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_policy_negative",
        bot.id,
        @contracts.BOT_CREATE_POLICY_ASK,
        -1,
        1,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let negative_error = bots_host_error(negative_text)
  assert_true(negative_error.message.contains("negative"))
  assert_eq(bots_host_error_kind(negative_error), "invalid")
  let seq_after_bad = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  assert_eq(seq_after_bad, seq_before_bad)
  state.store.close()
}

///|
async test "Off/Ask/Auto creation policy over host RPC with Decision lifecycle" {
  let state = host_test_state("/tmp/monexus-host-p2-creation-policy", false) catch {
    error => fail(error.to_string())
  }
  let bot = {
    ..bots_host_bot(),
    create_policy: @contracts.BOT_CREATE_POLICY_ASK,
    agent_count_cap: 4,
    agent_concurrency_cap: 2,
    software_allowlist: ["mock-acp"],
  }
  let create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_bot_create",
      @contracts.METHOD_BOT_CREATE,
      @contracts.bot_create_params("cid_p2_ask_bot_create", bot),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created_bot = match @contracts.bot_from_result(bots_host_result(create_text)) {
    Ok(value) => value
    Err(message) => fail("bot.create result: " + message)
  }
  let agent = bots_host_agent(created_bot)

  // Ask with no Decision id files a pending owner Decision instead of creating.
  let before_pending = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let pending_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_pending",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params("cid_p2_ask_pending", bot.id, agent),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let pending_result = bots_host_result(pending_text)
  let pending_decision = match
    @contracts.agent_create_pending_from_result(pending_result) {
    Some(value) => value
    None => fail("Ask creation did not return a pending Decision")
  }
  assert_eq(pending_decision.kind, @contracts.DECISION_KIND_AGENT_CREATION)
  assert_eq(pending_decision.status, @contracts.DECISION_STATUS_PENDING)
  assert_eq(pending_decision.agent_id, agent.id)
  assert_eq(pending_decision.session_id, "")
  assert_eq(pending_decision.options.length(), 2)
  assert_eq(pending_decision.options[0].option_id, @contracts.AGENT_CREATION_DECISION_APPROVE)
  assert_eq(pending_decision.options[1].option_id, @contracts.AGENT_CREATION_DECISION_DENY)
  assert_true(pending_decision.detail.contains(bot.id))
  assert_true(pending_decision.detail.contains(agent.id))
  assert_true(pending_decision.detail.contains("mock-acp"))
  assert_true(pending_decision.detail.contains(
    @contracts.bot_agent_creation_binding_hash(created_bot, agent),
  ))
  match @contracts.agent_from_result(pending_result) {
    Ok(_) => fail("pending Decision result decoded as an Agent")
    Err(message) => assert_true(message.contains("no agent"))
  }
  let requested_events = bots_host_events_of_type(
    state,
    before_pending,
    @contracts.EVENT_DECISION_REQUESTED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(requested_events.length(), 1)
  let created_after_pending = bots_host_events_of_type(
    state,
    before_pending,
    @contracts.EVENT_BOT_AGENT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(created_after_pending.length(), 0)
  let list_pending_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_list_pending",
      @contracts.METHOD_BOT_AGENT_LIST,
      @contracts.bot_agent_list_params("cid_p2_ask_list_pending", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let agents_pending = match
    @contracts.agents_from_result(bots_host_result(list_pending_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.list result: " + message)
  }
  assert_eq(agents_pending.length(), 0)

  // A duplicate request returns the same pending Decision and files no new event.
  let before_dedup = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let dedup_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_dedup",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params("cid_p2_ask_dedup", bot.id, agent),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let dedup_decision = match
    @contracts.agent_create_pending_from_result(bots_host_result(dedup_text)) {
    Some(value) => value
    None => fail("duplicate Ask request lost its pending Decision")
  }
  assert_eq(dedup_decision.id, pending_decision.id)
  let seq_after_dedup = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  assert_eq(seq_after_dedup, before_dedup)

  // An unanswered Decision cannot create.
  let before_pending_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let pending_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_pending_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_pending_create",
        bot.id,
        agent,
        decision_id=pending_decision.id,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let pending_create_error = bots_host_error(pending_create_text)
  assert_true(pending_create_error.message.contains("still pending"))
  assert_true(pending_create_error.message.contains("Conflict"))
  assert_eq(bots_host_error_kind(pending_create_error), "conflict")
  let pending_denied = bots_host_events_of_type(
    state,
    before_pending_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let pending_reason = bots_host_policy_denied_reason(pending_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_reason, "decision_pending")

  // The owner approves through the shared decision.respond RPC.
  let approve_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_approve",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p2_ask_approve",
        pending_decision.id,
        @contracts.AGENT_CREATION_DECISION_APPROVE,
        "approved in host test",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let approved = match @contracts.decision_from_result(bots_host_result(approve_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond result: " + message)
  }
  assert_eq(approved.status, @contracts.DECISION_STATUS_ANSWERED)
  assert_eq(approved.option_id, @contracts.AGENT_CREATION_DECISION_APPROVE)
  assert_eq(approved.answered_by, "owner")

  // Retry with the approved id creates the Agent and consumes the Decision once.
  let before_approved_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let approved_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_approved_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_approved_create",
        bot.id,
        agent,
        decision_id=pending_decision.id,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let created_agent = match
    @contracts.agent_from_result(bots_host_result(approved_create_text)) {
    Ok(value) => value
    Err(message) => fail("approved bot.agent.create result: " + message)
  }
  assert_eq(created_agent.id, agent.id)
  assert_eq(created_agent.bot_id, bot.id)
  let created_events = bots_host_events_of_type(
    state,
    before_approved_create,
    @contracts.EVENT_BOT_AGENT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(created_events.length(), 1)
  let created_payload = match @contracts.as_object(created_events[0].payload) {
    Some(value) => value
    None => fail("bot.agent.created payload is not an object")
  }
  assert_eq(@contracts.string_field_or(created_payload, "create_policy", ""), @contracts.BOT_CREATE_POLICY_ASK)
  assert_eq(@contracts.string_field_or(created_payload, "decision_id", ""), pending_decision.id)
  assert_eq(@contracts.string_field_or(created_payload, "actor", ""), "owner")
  assert_eq(@contracts.string_field_or(created_payload, "source", ""), "p2-rpc-test")
  let consumed_events = bots_host_events_of_type(
    state,
    before_approved_create,
    @contracts.EVENT_DECISION_CONSUMED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(consumed_events.length(), 1)
  let consumed_record = match
    @contracts.decision_from_json(consumed_events[0].payload) {
    Some(value) => value
    None => fail("decision.consumed payload did not decode")
  }
  assert_eq(consumed_record.id, pending_decision.id)
  assert_true(consumed_record.consumed_at != "")

  // One approval cannot authorize a different Agent.
  let other_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_102L),
    name: "Other P2 Worker",
    created_at: "2026-11-27T04:00:02Z",
  }
  let before_reuse = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let reuse_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_reuse",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_reuse",
        bot.id,
        other_agent,
        decision_id=pending_decision.id,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let reuse_error = bots_host_error(reuse_text)
  assert_true(reuse_error.message.contains("does not bind"))
  assert_eq(bots_host_error_kind(reuse_error), "conflict")
  let reuse_denied = bots_host_events_of_type(
    state,
    before_reuse,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let reuse_reason = bots_host_policy_denied_reason(reuse_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(reuse_reason, "decision_stale")

  // Denying the owner Decision refuses creation and audits denial.
  let denied_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_104L),
    name: "Denied P2 Worker",
    created_at: "2026-11-27T04:00:03Z",
  }
  let deny_request_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_deny_request",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_deny_request",
        bot.id,
        denied_agent,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let deny_decision = match
    @contracts.agent_create_pending_from_result(bots_host_result(deny_request_text)) {
    Some(value) => value
    None => fail("deny test did not receive a pending Decision")
  }
  let deny_respond_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_deny_respond",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p2_ask_deny_respond",
        deny_decision.id,
        @contracts.AGENT_CREATION_DECISION_DENY,
        "denied in host test",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let denied_answer = match
    @contracts.decision_from_result(bots_host_result(deny_respond_text)) {
    Ok(value) => value
    Err(message) => fail("decision.respond deny result: " + message)
  }
  assert_eq(denied_answer.option_id, @contracts.AGENT_CREATION_DECISION_DENY)
  assert_eq(denied_answer.status, @contracts.DECISION_STATUS_ANSWERED)
  let before_denied_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let denied_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_denied_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_denied_create",
        bot.id,
        denied_agent,
        decision_id=deny_decision.id,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let denied_create_error = bots_host_error(denied_create_text)
  assert_true(denied_create_error.message.contains("denied creation"))
  assert_eq(bots_host_error_kind(denied_create_error), "conflict")
  let denied_create_events = bots_host_events_of_type(
    state,
    before_denied_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let denied_reason = bots_host_policy_denied_reason(denied_create_events) catch {
    error => fail(error.to_string())
  }
  assert_eq(denied_reason, "decision_denied")

  // Changing caps invalidates an already approved Ask Decision.
  let stale_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_103L),
    name: "Stale P2 Worker",
    created_at: "2026-11-27T04:00:04Z",
  }
  let stale_request_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_stale_request",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_stale_request",
        bot.id,
        stale_agent,
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_decision = match
    @contracts.agent_create_pending_from_result(bots_host_result(stale_request_text)) {
    Some(value) => value
    None => fail("stale test did not receive a pending Decision")
  }
  let stale_approve_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_stale_approve",
      @contracts.METHOD_DECISION_RESPOND,
      @contracts.decision_respond_params(
        "cid_p2_ask_stale_approve",
        stale_decision.id,
        @contracts.AGENT_CREATION_DECISION_APPROVE,
        "approved before policy change",
        "owner",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_answered = match
    @contracts.decision_from_result(bots_host_result(stale_approve_text)) {
    Ok(value) => value
    Err(message) => fail("stale approval respond failed: " + message)
  }
  assert_eq(stale_answered.status, @contracts.DECISION_STATUS_ANSWERED)
  let policy_change_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_stale_policy_change",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_stale_policy_change",
        bot.id,
        @contracts.BOT_CREATE_POLICY_ASK,
        3,
        1,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let policy_changed = match @contracts.bot_from_result(bots_host_result(policy_change_text)) {
    Ok(value) => value
    Err(message) => fail("policy change result: " + message)
  }
  assert_eq(policy_changed.agent_count_cap, 3)
  assert_eq(policy_changed.agent_concurrency_cap, 1)
  let before_stale_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let stale_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_stale_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_ask_stale_create",
        bot.id,
        stale_agent,
        decision_id=stale_decision.id,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let stale_error = bots_host_error(stale_create_text)
  assert_true(stale_error.message.contains("does not bind"))
  let stale_denied = bots_host_events_of_type(
    state,
    before_stale_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let stale_reason = bots_host_policy_denied_reason(stale_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(stale_reason, "decision_stale")
  let list_stale_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_ask_stale_list",
      @contracts.METHOD_BOT_AGENT_LIST,
      @contracts.bot_agent_list_params("cid_p2_ask_stale_list", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let agents_stale = match
    @contracts.agents_from_result(bots_host_result(list_stale_text)) {
    Ok(value) => value
    Err(message) => fail("bot.agent.list result: " + message)
  }
  assert_eq(agents_stale.length(), 1)
  assert_eq(agents_stale[0].id, agent.id)

  // Off rejects valid creation with agent_creation_disabled and audits it.
  let off_update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_off_update",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_off_update",
        bot.id,
        @contracts.BOT_CREATE_POLICY_OFF,
        3,
        1,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let off_bot = match @contracts.bot_from_result(bots_host_result(off_update_text)) {
    Ok(value) => value
    Err(message) => fail("Off policy update result: " + message)
  }
  let off_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_105L),
    name: "Off P2 Worker",
    created_at: "2026-11-27T04:00:05Z",
  }
  let before_off_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let off_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_off_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_off_create",
        bot.id,
        off_agent,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let off_error = bots_host_error(off_create_text)
  assert_true(off_error.message.contains("policy is off"))
  assert_true(off_error.message.contains("CreationDisabled"))
  assert_eq(bots_host_error_kind(off_error), "agent_creation_disabled")
  let off_denied = bots_host_events_of_type(
    state,
    before_off_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(off_denied.length(), 1)
  let off_payload = match @contracts.as_object(off_denied[0].payload) {
    Some(value) => value
    None => fail("Off denial payload is not an object")
  }
  assert_eq(@contracts.string_field_or(off_payload, "reason", ""), "policy_off")
  assert_eq(@contracts.string_field_or(off_payload, "bot_id", ""), bot.id)
  assert_eq(@contracts.string_field_or(off_payload, "requested_software", ""), "mock-acp")
  assert_eq(@contracts.string_field_or(off_payload, "decision_id", ""), "")
  assert_eq(@contracts.string_field_or(off_payload, "actor", ""), "owner")
  assert_eq(
    @contracts.string_field_or(off_payload, "policy_snapshot_hash", ""),
    @contracts.bots_creation_policy_snapshot_hash(off_bot),
  )

  // Auto creates inside caps/allowlist and audits create_policy auto.
  let auto_update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_auto_update",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_auto_update",
        bot.id,
        @contracts.BOT_CREATE_POLICY_AUTO,
        4,
        2,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let auto_bot = match @contracts.bot_from_result(bots_host_result(auto_update_text)) {
    Ok(value) => value
    Err(message) => fail("Auto policy update result: " + message)
  }
  assert_eq(auto_bot.create_policy, @contracts.BOT_CREATE_POLICY_AUTO)
  let auto_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_106L),
    name: "Auto P2 Worker",
    created_at: "2026-11-27T04:00:06Z",
  }
  let before_auto_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let auto_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_auto_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_auto_create",
        bot.id,
        auto_agent,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let auto_created = match
    @contracts.agent_from_result(bots_host_result(auto_create_text)) {
    Ok(value) => value
    Err(message) => fail("Auto bot.agent.create result: " + message)
  }
  assert_eq(auto_created.id, auto_agent.id)
  let auto_created_events = bots_host_events_of_type(
    state,
    before_auto_create,
    @contracts.EVENT_BOT_AGENT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(auto_created_events.length(), 1)
  let auto_payload = match @contracts.as_object(auto_created_events[0].payload) {
    Some(value) => value
    None => fail("Auto created payload is not an object")
  }
  assert_eq(@contracts.string_field_or(auto_payload, "create_policy", ""), @contracts.BOT_CREATE_POLICY_AUTO)
  assert_eq(@contracts.string_field_or(auto_payload, "decision_id", ""), "")
  assert_eq(@contracts.string_field_or(auto_payload, "source", ""), "p2-rpc-test")
  assert_eq(@contracts.string_field_or(auto_payload, "actor", ""), "owner")

  // Auto must not accept an owner Decision id.
  let auto_decision_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_107L),
    name: "Auto Decision Worker",
    created_at: "2026-11-27T04:00:07Z",
  }
  let before_auto_decision = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let auto_decision_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_auto_decision",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_auto_decision",
        bot.id,
        auto_decision_agent,
        decision_id="dec_unexpected",
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let auto_decision_error = bots_host_error(auto_decision_text)
  assert_true(auto_decision_error.message.contains("does not use"))
  assert_eq(bots_host_error_kind(auto_decision_error), "invalid")
  let auto_denied_events = bots_host_events_of_type(
    state,
    before_auto_decision,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let auto_denied_reason = bots_host_policy_denied_reason(auto_denied_events) catch {
    error => fail(error.to_string())
  }
  assert_eq(auto_denied_reason, "policy_auto_decision_unexpected")

  // Count cap rejects Auto creation before any Agent or audit success event.
  let cap_update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_cap_update",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_cap_update",
        bot.id,
        @contracts.BOT_CREATE_POLICY_AUTO,
        1,
        2,
        ["mock-acp"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let cap_bot = match @contracts.bot_from_result(bots_host_result(cap_update_text)) {
    Ok(value) => value
    Err(message) => fail("cap policy update result: " + message)
  }
  assert_eq(cap_bot.agent_count_cap, 1)
  let cap_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_109L),
    name: "Cap P2 Worker",
    created_at: "2026-11-27T04:00:08Z",
  }
  let before_cap_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let cap_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_cap_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_cap_create",
        bot.id,
        cap_agent,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let cap_error = bots_host_error(cap_create_text)
  assert_true(cap_error.message.contains("cap reached"))
  assert_eq(bots_host_error_kind(cap_error), "conflict")
  let cap_denied = bots_host_events_of_type(
    state,
    before_cap_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let cap_reason = bots_host_policy_denied_reason(cap_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(cap_reason, "agent_count_cap")

  // Software allowlist rejects unknown software under every policy.
  let allow_update_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_allow_update",
      @contracts.METHOD_BOT_POLICY_UPDATE,
      @contracts.bot_policy_update_params(
        "cid_p2_allow_update",
        bot.id,
        @contracts.BOT_CREATE_POLICY_ASK,
        4,
        2,
        ["claude-code"],
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let allow_bot = match @contracts.bot_from_result(bots_host_result(allow_update_text)) {
    Ok(value) => value
    Err(message) => fail("allowlist policy update result: " + message)
  }
  assert_eq(allow_bot.software_allowlist, ["claude-code"])
  let allow_agent = {
    ..agent,
    id: @contracts.new_agent_id(7_110L),
    name: "Allowlist P2 Worker",
    created_at: "2026-11-27T04:00:09Z",
  }
  let before_allow_create = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let allow_create_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_allow_create",
      @contracts.METHOD_BOT_AGENT_CREATE,
      @contracts.bot_agent_create_params(
        "cid_p2_allow_create",
        bot.id,
        allow_agent,
        source="p2-rpc-test",
      ),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let allow_error = bots_host_error(allow_create_text)
  assert_true(allow_error.message.contains("allowlist"))
  assert_eq(bots_host_error_kind(allow_error), "invalid")
  let allow_denied = bots_host_events_of_type(
    state,
    before_allow_create,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let allow_reason = bots_host_policy_denied_reason(allow_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(allow_reason, "software_allowlist")

  let final_list_text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_p2_final_list",
      @contracts.METHOD_BOT_AGENT_LIST,
      @contracts.bot_agent_list_params("cid_p2_final_list", bot.id),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let final_agents = match
    @contracts.agents_from_result(bots_host_result(final_list_text)) {
    Ok(value) => value
    Err(message) => fail("final bot.agent.list result: " + message)
  }
  assert_eq(final_agents.length(), 2)
  state.store.close()
}

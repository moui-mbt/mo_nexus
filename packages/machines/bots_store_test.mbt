///|
/// ADR-0017 P0.2 host persistence tests: event/projection atomicity,
/// restart replay, typed legacy aliases and domain invariant rejections.

///|
fn bots_test_binding(hash : String) -> @contracts.RuntimeBinding {
  @contracts.RuntimeBinding::new(
    software_id="claude-code",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="/usr/bin/claude",
    args=["--acp"],
    model_profile="balanced",
    hash~,
    tools=["shell"],
    skills=["review"],
  )
}

///|
fn bots_test_bot(name : String, now : String) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id=@contracts.new_bot_id(1_000L),
    org_id=@contracts.ORG_LOCAL,
    name~,
    created_at=now,
    persona_ref="persona/builder",
    instructions_ref="instructions/builder",
    memory_ref="bot/memory",
    home="/tmp/bot-home",
    permission_ceiling=["repo:read", "tool:shell"],
    create_policy=@contracts.BOT_CREATE_POLICY_AUTO,
    agent_count_cap=8,
    agent_concurrency_cap=2,
    software_allowlist=["claude-code"],
  )
}

///|
fn bots_test_agent(
  bot : @contracts.BotRecord,
  name : String,
  now : String,
) -> @contracts.AgentRecord {
  @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_001L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name~,
    runtime_binding=bots_test_binding("sha256:binding-a"),
    created_at=now,
    specialty="implementation",
    tags=["p0.2"],
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
fn bots_test_chat(
  project_id : String,
  title : String,
  now : String,
) -> @contracts.ChatRecord {
  @contracts.ChatRecord::new(
    id=@contracts.new_chat_id(1_002L),
    org_id=@contracts.ORG_LOCAL,
    title~,
    created_at=now,
    project_id~,
  )
}

///|
fn bots_test_session(
  chat : @contracts.ChatRecord,
  agent : @contracts.AgentRecord,
  now : String,
) -> @contracts.AgentSession {
  @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(1_003L),
    chat_id=chat.id,
    agent_id=agent.id,
    permission_snapshot_hash="sha256:permission",
    started_at=now,
    project_id=chat.project_id,
  )
}

///|
fn bots_test_membership(
  project_id : String,
  bot_id : String,
  now : String,
) -> @contracts.ProjectMembership {
  @contracts.ProjectMembership::new(
    project_id~,
    bot_id~,
    added_at=now,
    access=["repo:read"],
    reason="owner grant",
  )
}

///|
fn bots_test_ensure_project(
  store : MachineStore,
  project_id : String,
  now : String,
) -> Unit raise {
  match store.get_project(project_id) {
    Ok(Some(_)) => return
    Ok(None) => ()
    Err(message) => fail("get_project failed: " + message)
  }
  let seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let record = @contracts.ProjectRecord::new(
    id=project_id,
    name="Membership project",
    repo_url="",
    default_branch="main",
    verify=[],
    created_at=now,
  )
  let event = @contracts.EventEnvelope::new(
    id="evt_" + project_id,
    org_id=@contracts.ORG_LOCAL,
    event_type=@contracts.EVENT_PROJECT_CREATED,
    ts=now,
    subject="project/" + project_id,
    seq=seq + 1L,
    payload=record.to_json(),
    idempotency_key="evt/" + project_id,
  )
  match store.record_project_event(event, record) {
    Ok(_) => ()
    Err(message) => fail("record_project_event failed: " + message)
  }
}

///|
fn bots_test_sqlite_text(error : Error) -> String {
  error.to_string()
}

///|
fn bots_test_open() -> MachineStore raise {
  match MachineStore::open(":memory:") {
    Ok(value) => value
    Err(message) => fail("cannot open in-memory store: " + message)
  }
}

///|
fn bots_test_reset_file(path : String) -> Unit raise {
  let conn = @sqlite3.Connection::open(path) catch {
    error =>
      fail("cannot open test database for reset: " + bots_test_sqlite_text(error))
  }
  try {
    for table in [
      "search_fts", "search_docs", "webhook_nonces", "webhook_keys",
      "trigger_fires", "triggers", "leases", "decisions", "artifacts",
      "evidence", "runs", "tasks", "projects", "worktrees", "workspaces",
      "legacy_aliases", "project_memberships", "chat_participants", "chats",
      "chat_messages", "chat_transcripts", "agents", "bots", "agent_sessions",
      "machines", "events", "meta",
    ] {
      let stmt = conn.prepare("DROP TABLE IF EXISTS " + table)
      let _ = stmt.step()
      stmt.finalize()
    }
  } catch {
    error => {
      conn.close() catch { _ => () }
      fail("cannot reset test database: " + bots_test_sqlite_text(error))
    }
  }
  conn.close() catch { _ => () }
}

///|
fn bots_test_seed(
  store : MachineStore,
  now : String,
) -> (@contracts.BotRecord, @contracts.AgentRecord, @contracts.ChatRecord) raise {
  let bot_record = bots_test_bot("Builder", now)
  let bot = match store.create_bot(bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  let agent_record = bots_test_agent(bot, "Worker", now)
  let agent = match store.create_agent(agent_record, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_agent failed: " + message)
  }
  let chat_record = bots_test_chat("", "P0.2", now)
  let chat = match
    store.create_chat(chat_record, [bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_chat failed: " + message)
  }
  (bot, agent, chat)
}

///|
test "bot events replay every complete projection record" {
  let store = bots_test_open()
  let now = "2026-11-27T02:00:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let project_id = @contracts.new_project_id(1_010L)
  bots_test_ensure_project(store, project_id, now)
  let membership = match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("add_project_membership failed: " + message)
  }
  let renamed_bot = match
    store.update_bot(
      { ..bot, name: "Builder 2" },
      ["name"],
      2,
      now,
      "owner",
    ) {
    Ok(value) => value
    Err(message) => fail("update_bot failed: " + message)
  }
  let renamed_agent = match
    store.update_agent(
      { ..agent, name: "Worker 2" },
      ["name"],
      now,
      "owner",
    ) {
    Ok(value) => value
    Err(message) => fail("update_agent failed: " + message)
  }
  let session_record = bots_test_session(chat, renamed_agent, now)
  let session = match
    store.start_chat_agent_session(session_record, "owner", now) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let active = match
    store.update_chat_agent_session(
      session.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_1",
      "",
      1,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("update_chat_agent_session failed: " + message)
  }
  assert_eq(active.runtime_session_id, "rt_1")
  let first = match store.reconcile_bots_projection() {
    Ok(value) => value
    Err(message) => fail("reconcile_bots_projection failed: " + message)
  }
  assert_eq(first.bots, 1)
  assert_eq(first.agents, 1)
  assert_eq(first.chats, 1)
  assert_eq(first.participants, 1)
  assert_eq(first.sessions, 1)
  assert_eq(first.memberships, 1)
  let replay_bot = match store.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Bot missing after replay")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(
    replay_bot.to_json().stringify(),
    renamed_bot.to_json().stringify(),
  )
  let replay_agent = match store.get_agent(agent.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Agent missing after replay")
    Err(message) => fail("get_agent failed: " + message)
  }
  assert_eq(
    replay_agent.to_json().stringify(),
    renamed_agent.to_json().stringify(),
  )
  let replay_session = match store.get_bot_agent_session(session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("AgentSession missing after replay")
    Err(message) => fail("get_bot_agent_session failed: " + message)
  }
  assert_eq(
    replay_session.to_json().stringify(),
    active.to_json().stringify(),
  )
  let replay_membership = match
    store.get_project_membership(project_id, bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("ProjectMembership missing after replay")
    Err(message) => fail("get_project_membership failed: " + message)
  }
  assert_eq(
    replay_membership.to_json().stringify(),
    membership.to_json().stringify(),
  )
  // A second replay replaces the projection instead of duplicating rows.
  let second = match store.reconcile_bots_projection() {
    Ok(value) => value
    Err(message) => fail("second reconcile failed: " + message)
  }
  assert_eq(second.bots, 1)
  assert_eq(second.agents, 1)
  assert_eq(second.chats, 1)
  assert_eq(second.participants, 1)
  assert_eq(second.sessions, 1)
  assert_eq(second.memberships, 1)
  let bots = match store.list_bots() {
    Ok(value) => value
    Err(message) => fail("list_bots failed: " + message)
  }
  assert_eq(bots.length(), 1)
  let sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
  assert_eq(sessions.length(), 1)
  store.close()
}

///|
test "bot projection survives close and reopen" {
  let path = "/tmp/monexus-bots-store-" + @contracts.new_id("test", 0L) + ".db"
  let now = "2026-11-27T02:10:00Z"
  bots_test_reset_file(path)
  let first = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("cannot open file store: " + message)
  }
  let (bot, agent, chat) = bots_test_seed(first, now)
  let project_id = @contracts.new_project_id(1_030L)
  bots_test_ensure_project(first, project_id, now)
  let membership = match
    first.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("add_project_membership failed: " + message)
  }
  let project_chat_record = bots_test_chat(project_id, "Project chat", now)
  let project_chat = match
    first.create_chat(project_chat_record, [bot.id], "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("project create_chat failed: " + message)
  }
  let session = match
    first.start_chat_agent_session(
      bots_test_session(project_chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  first.close()
  let second = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("cannot reopen file store: " + message)
  }
  let persisted_bot = match second.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Bot missing after reopen")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(
    persisted_bot.to_json().stringify(),
    bot.to_json().stringify(),
  )
  let persisted_agent = match second.get_agent(agent.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Agent missing after reopen")
    Err(message) => fail("get_agent failed: " + message)
  }
  assert_eq(
    persisted_agent.to_json().stringify(),
    agent.to_json().stringify(),
  )
  let persisted_chat = match second.get_chat(chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Chat missing after reopen")
    Err(message) => fail("get_chat failed: " + message)
  }
  assert_eq(
    persisted_chat.to_json().stringify(),
    chat.to_json().stringify(),
  )
  let persisted_membership = match
    second.get_project_membership(project_id, bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("ProjectMembership missing after reopen")
    Err(message) => fail("get_project_membership failed: " + message)
  }
  assert_eq(
    persisted_membership.to_json().stringify(),
    membership.to_json().stringify(),
  )
  let persisted_session = match second.get_bot_agent_session(session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("AgentSession missing after reopen")
    Err(message) => fail("get_bot_agent_session failed: " + message)
  }
  assert_eq(
    persisted_session.to_json().stringify(),
    session.to_json().stringify(),
  )
  // Replay must produce the same rows from the durable log.
  match second.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile after reopen failed: " + message)
  }
  let replayed_bot = match second.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Bot missing after reopen replay")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(
    replayed_bot.to_json().stringify(),
    bot.to_json().stringify(),
  )
  let replayed_membership = match
    second.get_project_membership(project_id, bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("ProjectMembership missing after reopen replay")
    Err(message) => fail("get_project_membership failed: " + message)
  }
  assert_eq(
    replayed_membership.to_json().stringify(),
    membership.to_json().stringify(),
  )
  let replayed_session = match second.get_bot_agent_session(session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("AgentSession missing after reopen replay")
    Err(message) => fail("get_bot_agent_session failed: " + message)
  }
  assert_eq(
    replayed_session.to_json().stringify(),
    session.to_json().stringify(),
  )
  second.close()
}

///|
test "crash between event and projection is repaired by reconcile" {
  let store = bots_test_open()
  let now = "2026-11-27T02:20:00Z"
  let bot = bots_test_bot("Crash-safe", now)
  let payload = @contracts.bot_created_payload(
    bot,
    @contracts.bots_permission_set_hash(bot.permission_ceiling),
    "owner",
    "crash-test",
  )
  let event = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", 1L),
    org_id=@contracts.ORG_LOCAL,
    event_type=@contracts.EVENT_BOT_CREATED,
    ts=now,
    subject=@contracts.bot_event_subject(bot.id),
    seq=1L,
    payload~,
    idempotency_key="evt/crash-bot-1",
  )
  match store.append_event(event) {
    Ok(inserted) => assert_true(inserted)
    Err(message) => fail("append_event failed: " + message)
  }
  match store.get_bot(bot.id) {
    Ok(Some(_)) => fail("projection should not exist after crash simulation")
    Ok(None) => ()
    Err(message) => fail("get_bot failed: " + message)
  }
  let counts = match store.reconcile_bots_projection() {
    Ok(value) => value
    Err(message) => fail("reconcile failed: " + message)
  }
  assert_eq(counts.bots, 1)
  let restored = match store.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("crash event was not replayed")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(restored.to_json().stringify(), bot.to_json().stringify())
  // A later raw append must also be picked up by the next reconcile, which
  // reads the full log after taking the writer lock.
  let later_bot = bots_test_bot("Crash-safe 2", now)
  let later_payload = @contracts.bot_created_payload(
    later_bot,
    @contracts.bots_permission_set_hash(later_bot.permission_ceiling),
    "owner",
    "crash-test",
  )
  let later_event = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", 2L),
    org_id=@contracts.ORG_LOCAL,
    event_type=@contracts.EVENT_BOT_CREATED,
    ts=now,
    subject=@contracts.bot_event_subject(later_bot.id),
    seq=2L,
    payload=later_payload,
    idempotency_key="evt/crash-bot-2",
  )
  match store.append_event(later_event) {
    Ok(inserted) => assert_true(inserted)
    Err(message) => fail("second append_event failed: " + message)
  }
  let second_counts = match store.reconcile_bots_projection() {
    Ok(value) => value
    Err(message) => fail("second reconcile failed: " + message)
  }
  assert_eq(second_counts.bots, 2)
  store.close()
}

///|
test "incomplete bot event rolls back the event and projection" {
  let store = bots_test_open()
  let bot = bots_test_bot("Incomplete", "2026-11-27T02:30:00Z")
  let payload = @contracts.json_object([
    ("bot_id", @contracts.json_string(bot.id)),
  ])
  let event = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", 2L),
    org_id=@contracts.ORG_LOCAL,
    event_type=@contracts.EVENT_BOT_CREATED,
    ts="2026-11-27T02:30:00Z",
    subject=@contracts.bot_event_subject(bot.id),
    seq=1L,
    payload~,
    idempotency_key="evt/bad-bot-1",
  )
  match store.append_bot_event(event) {
    Ok(_) => fail("incomplete event was accepted")
    Err(_) => ()
  }
  let seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  assert_eq(seq, 0L)
  let recent = match store.load_recent_events(10) {
    Ok(value) => value
    Err(message) => fail("load_recent_events failed: " + message)
  }
  assert_eq(recent.length(), 0)
  store.close()
}

///|
test "legacy alias resolution is typed and never guesses" {
  let store = bots_test_open()
  let now = "2026-11-27T02:40:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let session = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let value = "agt_legacy_shared"
  match
    store.put_legacy_alias(
      "agent_identity",
      value,
      "bot",
      bot.id,
      "mig_1",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("agent_identity alias failed: " + message)
  }
  match
    store.put_legacy_alias(
      "agent_session",
      value,
      "agent_session",
      session.id,
      "mig_1",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("agent_session alias failed: " + message)
  }
  match
    store.put_legacy_alias(
      "architecture_session",
      value,
      "agent_session",
      session.id,
      "mig_1",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("architecture_session alias failed: " + message)
  }
  let as_bot = match store.resolve_legacy_alias("agent_identity", value) {
    Ok(Some(target)) => target
    Ok(None) => fail("agent_identity alias missing")
    Err(message) => fail("resolve agent_identity failed: " + message)
  }
  assert_eq(as_bot.canonical_kind, "bot")
  assert_eq(as_bot.canonical_id, bot.id)
  let as_session = match store.resolve_legacy_alias("agent_session", value) {
    Ok(Some(target)) => target
    Ok(None) => fail("agent_session alias missing")
    Err(message) => fail("resolve agent_session failed: " + message)
  }
  assert_eq(as_session.canonical_kind, "agent_session")
  assert_eq(as_session.canonical_id, session.id)
  let as_architecture = match
    store.resolve_legacy_alias("architecture_session", value) {
    Ok(Some(target)) => target
    Ok(None) => fail("architecture_session alias missing")
    Err(message) => fail("resolve architecture_session failed: " + message)
  }
  assert_eq(as_architecture.canonical_id, session.id)
  match store.resolve_legacy_alias("", value) {
    Ok(_) => fail("untyped alias lookup guessed a target")
    Err(_) => ()
  }
  match store.resolve_legacy_alias("unknown_kind", value) {
    Ok(_) => fail("unknown alias kind was accepted")
    Err(_) => ()
  }
  let other_bot = bots_test_bot("Other", now)
  match
    store.put_legacy_alias(
      "agent_identity",
      value,
      "bot",
      other_bot.id,
      "mig_2",
      now,
    ) {
    Ok(_) => fail("alias overwrite to a different target was accepted")
    Err(_) => ()
  }
  store.close()
}

///|
test "Agent cannot move to a second Bot" {
  let store = bots_test_open()
  let now = "2026-11-27T02:50:00Z"
  let (_, agent, _) = bots_test_seed(store, now)
  let second_bot_record = bots_test_bot("Second", now)
  let second_bot = match
    store.create_bot(second_bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  match
    store.update_agent(
      { ..agent, bot_id: second_bot.id },
      ["bot_id"],
      now,
      "owner",
    ) {
    Ok(_) => fail("Agent moved to a second Bot")
    Err(_) => ()
  }
  match
    store.create_agent(
      { ..agent, bot_id: second_bot.id },
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(_) => fail("a second Bot reused an existing Agent id")
    Err(_) => ()
  }
  store.close()
}

///|
test "Chat requires at least one active Bot participant and allows multiple Bots" {
  let store = bots_test_open()
  let now = "2026-11-27T03:00:00Z"
  let (bot, _, _) = bots_test_seed(store, now)
  let second_bot_record = bots_test_bot("Second", now)
  let second_bot = match
    store.create_bot(second_bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  match
    store.create_chat(bots_test_chat("", "Empty", now), [], "owner", "test", now) {
    Ok(_) => fail("Chat with zero participants was accepted")
    Err(_) => ()
  }
  let multi = match
    store.create_chat(
      bots_test_chat("", "Two", now),
      [bot.id, second_bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("Chat with two active participants was rejected: " + message)
  }
  let participants = match store.list_chat_participants(multi.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_participants failed: " + message)
  }
  assert_eq(participants.length(), 2)
  assert_eq(participants[0].state, @contracts.PARTICIPANT_STATE_ACTIVE)
  assert_eq(participants[1].state, @contracts.PARTICIPANT_STATE_ACTIVE)
  match
    store.create_chat(
      bots_test_chat("", "Duplicate", now),
      [bot.id, bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(_) => fail("Chat with a duplicate participant was accepted")
    Err(_) => ()
  }
  store.close()
}

///|
test "project Chat requires an active membership" {
  let store = bots_test_open()
  let now = "2026-11-27T03:10:00Z"
  let (bot, _, _) = bots_test_seed(store, now)
  let second_bot_record = bots_test_bot("Second", now)
  let second_bot = match
    store.create_bot(second_bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  let project_id = @contracts.new_project_id(1_020L)
  bots_test_ensure_project(store, project_id, now)
  match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("add_project_membership failed: " + message)
  }
  match
    store.create_chat(
      bots_test_chat(project_id, "No membership", now),
      [second_bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(_) => fail("project Chat without membership was accepted")
    Err(_) => ()
  }
  match
    store.create_chat(
      bots_test_chat(project_id, "With membership", now),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("authorized project Chat failed: " + message)
  }
  store.close()
}

///|
test "Chat allows only one non-terminal AgentSession" {
  let store = bots_test_open()
  let now = "2026-11-27T03:20:00Z"
  let (_, agent, chat) = bots_test_seed(store, now)
  let first = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("first session failed: " + message)
  }
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("second non-terminal AgentSession was accepted")
    Err(_) => ()
  }
  match
    store.update_chat_agent_session(
      first.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_1",
      "",
      1,
      0,
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("session activation failed: " + message)
  }
  match
    store.update_chat_agent_session(
      first.id,
      @contracts.AGENT_SESSION_STATE_ENDING,
      "",
      "chat/summary-1.md",
      2,
      1,
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("session ending failed: " + message)
  }
  let ended = match
    store.end_chat_agent_session(
      first.id,
      @contracts.AGENT_SESSION_STATE_ENDED,
      @contracts.AGENT_SESSION_END_REASON_TURN_END,
      "chat/summary-1.md",
      "",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("end session failed: " + message)
  }
  assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("session after terminal was rejected: " + message)
  }
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile sessions failed: " + message)
  }
  let sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("list sessions failed: " + message)
  }
  assert_eq(sessions.length(), 2)
  store.close()
}

///|
test "project membership removal converges active session and files owner Decision" {
  let store = bots_test_open()
  let now = "2026-11-27T03:25:00Z"
  let (bot, agent, _) = bots_test_seed(store, now)
  let project_id = @contracts.new_project_id(1_040L)
  bots_test_ensure_project(store, project_id, now)
  match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("add_project_membership failed: " + message)
  }
  let project_chat = match
    store.create_chat(
      bots_test_chat(project_id, "Project chat", now),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("project create_chat failed: " + message)
  }
  let session = match
    store.start_chat_agent_session(
      bots_test_session(project_chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  match
    store.update_chat_agent_session(
      session.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "",
      "",
      1,
      0,
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("activate session failed: " + message)
  }
  let outcome = match
    store.revoke_project_membership(
      project_id,
      bot.id,
      "owner revoke",
      "owner",
      now,
      client_request_id="cid-revoke-1",
    ) {
    Ok(value) => value
    Err(message) => fail("revoke_project_membership failed: " + message)
  }
  assert_eq(outcome.membership.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  assert_eq(outcome.membership.reason, "owner revoke")
  assert_eq(outcome.membership.removed_at, now)
  assert_eq(outcome.ended_sessions.length(), 1)
  assert_eq(outcome.ended_sessions[0].id, session.id)
  assert_eq(outcome.ended_sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    outcome.ended_sessions[0].end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  assert_eq(outcome.ended_sessions[0].ended_at, now)
  assert_eq(outcome.decisions.length(), 1)
  let decision = outcome.decisions[0]
  assert_eq(decision.kind, @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED)
  assert_eq(decision.status, @contracts.DECISION_STATUS_PENDING)
  assert_eq(decision.project_id, project_id)
  assert_eq(decision.bot_id, bot.id)
  assert_eq(decision.chat_id, project_chat.id)
  assert_eq(decision.session_id, session.id)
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
  assert_true(decision.detail.contains("Bot: " + bot.name + " (" + bot.id + ")"))
  assert_true(decision.detail.contains("Chat: Project chat (" + project_chat.id + ")"))
  assert_true(decision.detail.contains(session.id))
  assert_true(decision.detail.contains("end_reason=project_access_revoked"))
  assert_true(decision.detail.contains("new turns and Runs are denied"))
  assert_true(decision.detail.contains("Project membership removed by owner"))
  let roundtrip = match @contracts.decision_from_json(
    @json.parse(decision.to_json().stringify()),
  ) {
    Some(value) => value
    None => fail("project access Decision JSON did not round-trip")
  }
  assert_eq(roundtrip.project_id, project_id)
  assert_eq(roundtrip.bot_id, bot.id)
  assert_eq(roundtrip.chat_id, project_chat.id)
  assert_eq(roundtrip.session_id, session.id)
  assert_eq(roundtrip.agent_id, agent.id)
  let pending = match store.list_decisions(
    @contracts.DECISION_STATUS_PENDING,
    "",
  ) {
    Ok(value) => value
    Err(message) => fail("list_decisions failed: " + message)
  }
  assert_eq(pending.length(), 1)
  assert_eq(pending[0].id, decision.id)
  let sessions = match store.list_chat_agent_sessions(project_chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
  assert_eq(sessions.length(), 1)
  assert_eq(sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    sessions[0].end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  // Repeat requests with the same client_request_id are rejected before any
  // event is appended, so no duplicate Decision or session side effect exists.
  let before_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match
    store.revoke_project_membership(
      project_id,
      bot.id,
      "owner revoke",
      "owner",
      now,
      client_request_id="cid-revoke-1",
    ) {
    Ok(_) => fail("duplicate revocation request filed another Decision")
    Err(_) => ()
  }
  let after_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  assert_eq(after_seq, before_seq)
  let still_pending = match store.list_decisions(
    @contracts.DECISION_STATUS_PENDING,
    "",
  ) {
    Ok(value) => value
    Err(message) => fail("list_decisions failed: " + message)
  }
  assert_eq(still_pending.length(), 1)
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile failed: " + message)
  }
  let replayed_membership = match store.get_project_membership(project_id, bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("removed membership tombstone disappeared")
    Err(message) => fail("get_project_membership failed: " + message)
  }
  assert_eq(replayed_membership.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  let replayed_participants = match store.list_chat_participants(project_chat.id) {
    Ok(value) => value
    Err(message) => fail("projected participants failed: " + message)
  }
  assert_eq(replayed_participants.length(), 1)
  assert_eq(
    replayed_participants[0].state,
    @contracts.PARTICIPANT_STATE_REMOVED,
  )
  let replayed_sessions = match store.list_chat_agent_sessions(project_chat.id) {
    Ok(value) => value
    Err(message) => fail("projected sessions failed: " + message)
  }
  assert_eq(replayed_sessions.length(), 1)
  assert_eq(replayed_sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    replayed_sessions[0].end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  store.close()
}

///|
test "membership regrant and Chat archive converge after revocation" {
  let store = bots_test_open()
  let now = "2026-11-27T03:30:00Z"
  let (bot, agent, _) = bots_test_seed(store, now)
  let project_id = @contracts.new_project_id(1_041L)
  bots_test_ensure_project(store, project_id, now)
  match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("add_project_membership failed: " + message)
  }
  let project_chat = match
    store.create_chat(
      bots_test_chat(project_id, "Regrant chat", now),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("project create_chat failed: " + message)
  }
  match
    store.start_chat_agent_session(
      bots_test_session(project_chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let revoked = match
    store.revoke_project_membership(
      project_id,
      bot.id,
      "owner revoke",
      "owner",
      now,
      client_request_id="cid-revoke-regrant",
    ) {
    Ok(value) => value
    Err(message) => fail("revoke_project_membership failed: " + message)
  }
  assert_eq(revoked.membership.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  assert_eq(revoked.ended_sessions.length(), 1)
  assert_eq(revoked.ended_sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    revoked.ended_sessions[0].end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  // Repeat requests with the same client_request_id append no second event.
  let seq_after_revoke = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after revoke failed: " + message)
  }
  match
    store.revoke_project_membership(
      project_id,
      bot.id,
      "owner revoke",
      "owner",
      now,
      client_request_id="cid-revoke-regrant",
    ) {
    Ok(_) => fail("duplicate revoke request appended another event")
    Err(_) => ()
  }
  let seq_after_duplicate = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after duplicate revoke failed: " + message)
  }
  assert_eq(seq_after_duplicate, seq_after_revoke)
  let participants_after_revoke = match
    store.list_chat_participants(project_chat.id) {
    Ok(value) => value
    Err(message) => fail("list participants after revoke failed: " + message)
  }
  assert_eq(participants_after_revoke.length(), 1)
  assert_eq(
    participants_after_revoke[0].state,
    @contracts.PARTICIPANT_STATE_REMOVED,
  )
  match
    store.start_chat_agent_session(
      bots_test_session(project_chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("blocked Chat accepted a new session after revocation")
    Err(message) => assert_true(message.contains("not an active Chat participant"))
  }
  let restored = match
    store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id~,
        bot_id=bot.id,
        added_at=now,
        access=["repo:write"],
        reason="regranted via Decision dec_1",
      ),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("regrant add_project_membership failed: " + message)
  }
  assert_eq(restored.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
  assert_eq(restored.access[0], "repo:write")
  assert_eq(restored.removed_at, "")
  let restored_participant = match
    store.add_chat_participant(project_chat.id, bot.id, "owner", now) {
    Ok(outcome) => {
      assert_true(outcome.changed)
      outcome.participant
    }
    Err(message) => fail("regrant participant restore failed: " + message)
  }
  assert_eq(restored_participant.state, @contracts.PARTICIPANT_STATE_ACTIVE)
  match
    store.start_chat_agent_session(
      bots_test_session(project_chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_STARTING)
    Err(message) => fail("new session after regrant was rejected: " + message)
  }
  // Regrant followed by an archive requires the new non-terminal session to be
  // ended first; archive_chat then records a durable archived projection.
  match
    store.archive_chat(
      project_chat.id,
      "owner archive",
      "owner",
      now,
      client_request_id="cid-archive-1",
    ) {
    Ok(_) => fail("archive_chat accepted a non-terminal AgentSession")
    Err(message) => assert_true(message.contains("non-terminal"))
  }
  let sessions = match store.list_chat_agent_sessions(project_chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
  let mut nonterminal_id = ""
  for item in sessions {
    if @bots.agent_session_is_nonterminal(item.state) {
      nonterminal_id = item.id
    }
  }
  assert_true(nonterminal_id != "")
  match
    store.update_chat_agent_session(
      nonterminal_id,
      @contracts.AGENT_SESSION_STATE_ENDING,
      "",
      "",
      0,
      0,
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("move session to ending failed: " + message)
  }
  match
    store.end_chat_agent_session(
      nonterminal_id,
      @contracts.AGENT_SESSION_STATE_ENDED,
      @contracts.AGENT_SESSION_END_REASON_TURN_END,
      "",
      "",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("end session failed: " + message)
  }
  let archived = match
    store.archive_chat(
      project_chat.id,
      "owner archive",
      "owner",
      now,
      client_request_id="cid-archive-1",
    ) {
    Ok(value) => value
    Err(message) => fail("archive_chat failed: " + message)
  }
  assert_eq(archived.state, @contracts.CHAT_STATE_ARCHIVED)
  assert_eq(archived.archived_at, now)
  let before_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match
    store.archive_chat(
      project_chat.id,
      "owner archive",
      "owner",
      now,
      client_request_id="cid-archive-1",
    ) {
    Ok(_) => fail("duplicate archive request appended another event")
    Err(_) => ()
  }
  let after_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  assert_eq(after_seq, before_seq)
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile failed: " + message)
  }
  let replayed = match store.get_chat(project_chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("archived Chat disappeared after reconcile")
    Err(message) => fail("get_chat after reconcile failed: " + message)
  }
  assert_eq(replayed.state, @contracts.CHAT_STATE_ARCHIVED)
  assert_eq(replayed.archived_at, now)
  store.close()
}

///|
test "membership add rejects unknown Project, unknown Bot and archived Bot" {
  let store = bots_test_open()
  let now = "2026-11-27T03:27:00Z"
  let (bot, _, _) = bots_test_seed(store, now)
  let missing_project = @contracts.new_project_id(1_041L)
  match
    store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id=missing_project,
        bot_id=bot.id,
        added_at=now,
        access=[],
      ),
      "owner",
      now,
    ) {
    Ok(_) => fail("membership accepted an unknown Project")
    Err(message) => assert_true(message.contains("Project not found"))
  }
  let project_id = @contracts.new_project_id(1_042L)
  bots_test_ensure_project(store, project_id, now)
  let missing_bot = @contracts.new_bot_id(1_043L)
  match
    store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id~,
        bot_id=missing_bot,
        added_at=now,
        access=[],
      ),
      "owner",
      now,
    ) {
    Ok(_) => fail("membership accepted an unknown Bot")
    Err(message) => assert_true(message.contains("Bot not found"))
  }
  let archived = match
    store.create_bot(
      { ..bots_test_bot("Archived", now), id: @contracts.new_bot_id(1_044L) },
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("create archived Bot failed: " + message)
  }
  match store.archive_bot(archived.id, "retired", now, "owner") {
    Ok(_) => ()
    Err(message) => fail("archive_bot failed: " + message)
  }
  match
    store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id~,
        bot_id=archived.id,
        added_at=now,
        access=[],
      ),
      "owner",
      now,
    ) {
    Ok(_) => fail("membership accepted an archived Bot")
    Err(message) => assert_true(message.contains("archived"))
  }
  store.close()
}

///|
test "runtime binding is immutable" {
  let store = bots_test_open()
  let now = "2026-11-27T03:30:00Z"
  let (_, agent, _) = bots_test_seed(store, now)
  let changed_binding = bots_test_binding("sha256:binding-b")
  match
    store.update_agent(
      { ..agent, runtime_binding: changed_binding },
      ["runtime_binding"],
      now,
      "owner",
    ) {
    Ok(_) => fail("runtime binding change was accepted")
    Err(_) => ()
  }
  let current = match store.get_agent(agent.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Agent missing")
    Err(message) => fail("get_agent failed: " + message)
  }
  assert_eq(
    current.runtime_binding.hash,
    agent.runtime_binding.hash,
  )
  store.close()
}

///|
test "Bot and Agent permissions cannot widen silently" {
  let store = bots_test_open()
  let now = "2026-11-27T03:40:00Z"
  let (bot, _, _) = bots_test_seed(store, now)
  match
    store.update_bot_permissions(
      bot.id,
      ["repo:read", "tool:shell", "tool:network"],
      false,
      now,
      "owner",
    ) {
    Ok(_) => fail("Bot permission widening was accepted")
    Err(_) => ()
  }
  let original = match store.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Bot missing")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(original.permission_ceiling.length(), 2)
  let widened_agent = bots_test_agent(bot, "Overreach", now)
  match
    store.create_agent(
      { ..widened_agent, permission_scope: ["repo:read", "tool:network"] },
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(_) => fail("Agent permission scope above the Bot ceiling was accepted")
    Err(_) => ()
  }
  store.close()
}

///|
test "archived Bot is readable but immutable and unusable" {
  let store = bots_test_open()
  let now = "2026-11-27T03:50:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let archived = match store.archive_bot(bot.id, "owner archive", now, "owner") {
    Ok(value) => value
    Err(message) => fail("archive_bot failed: " + message)
  }
  assert_eq(archived.state, @contracts.BOT_STATE_ARCHIVED)
  let readable = match store.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("archived Bot was not readable")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(readable.state, @contracts.BOT_STATE_ARCHIVED)
  match
    store.update_bot(
      { ..readable, state: @contracts.BOT_STATE_ACTIVE, name: "Restored" },
      ["name", "state"],
      2,
      now,
      "owner",
    ) {
    Ok(_) => fail("archived Bot was restored")
    Err(_) => ()
  }
  match
    store.update_bot_permissions(
      bot.id,
      ["repo:read"],
      false,
      now,
      "owner",
    ) {
    Ok(_) => fail("archived Bot permissions were changed")
    Err(_) => ()
  }
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("archived Bot started an AgentSession")
    Err(_) => ()
  }
  let replacement = bots_test_agent(bot, "Replacement", now)
  match
    store.create_agent(replacement, "", "owner", "test", now) {
    Ok(_) => fail("archived Bot created an Agent")
    Err(_) => ()
  }
  store.close()
}

///|
test "Bot Agent concurrency cap is enforced when a session starts" {
  let store = bots_test_open()
  let now = "2026-11-27T04:00:00Z"
  let bot = match
    store.create_bot(
      { ..bots_test_bot("Concurrency", now), agent_concurrency_cap: 1 },
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  let first_agent = match
    store.create_agent(
      bots_test_agent(bot, "First", now),
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("first create_agent failed: " + message)
  }
  let second_agent = match
    store.create_agent(
      bots_test_agent(bot, "Second", now),
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("second create_agent failed: " + message)
  }
  let first_chat = match
    store.create_chat(
      bots_test_chat("", "First chat", now),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("first create_chat failed: " + message)
  }
  let second_chat = match
    store.create_chat(
      bots_test_chat("", "Second chat", now),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("second create_chat failed: " + message)
  }
  let first_session = match
    store.start_chat_agent_session(
      bots_test_session(first_chat, first_agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("first session failed: " + message)
  }
  let rejection = match
    store.start_chat_agent_session(
      bots_test_session(second_chat, second_agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("second Bot-wide AgentSession exceeded the concurrency cap")
    Err(message) => message
  }
  assert_true(rejection.contains("concurrency"))
  match
    store.end_chat_agent_session(
      first_session.id,
      @contracts.AGENT_SESSION_STATE_FAILED,
      @contracts.AGENT_SESSION_END_REASON_ERROR,
      "",
      "",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("end first session failed: " + message)
  }
  let second_session = match
    store.start_chat_agent_session(
      bots_test_session(second_chat, second_agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) =>
      fail("session after a terminal session was rejected: " + message)
  }
  assert_eq(second_session.agent_id, second_agent.id)
  store.close()
}

///|
test "membership removal uses the Bot org and reactivation clears access" {
  let store = bots_test_open()
  let now = "2026-11-27T04:10:00Z"
  let bot = match
    store.create_bot(
      { ..bots_test_bot("Org Bot", now), org_id: "org_alpha" },
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  let project_id = @contracts.new_project_id(1_050L)
  bots_test_ensure_project(store, project_id, now)
  let membership = match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("add_project_membership failed: " + message)
  }
  assert_eq(membership.access.length(), 1)
  let _removed = match
    store.remove_project_membership(
      project_id,
      bot.id,
      "owner revoke",
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("remove_project_membership failed: " + message)
  }
  let events = match store.load_recent_events(20) {
    Ok(value) => value
    Err(message) => fail("load_recent_events failed: " + message)
  }
  let mut removed_org = ""
  for event in events {
    if event.event_type == @contracts.EVENT_PROJECT_MEMBER_REMOVED {
      removed_org = event.org_id
    }
  }
  assert_eq(removed_org, "org_alpha")
  let restored = match
    store.add_project_membership(
      @contracts.ProjectMembership::new(
        project_id~,
        bot_id=bot.id,
        added_at=now,
        access=[],
        reason="",
      ),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("reactivating membership failed: " + message)
  }
  assert_eq(restored.state, @contracts.MEMBERSHIP_STATE_ACTIVE)
  assert_eq(restored.access.length(), 0)
  assert_eq(restored.reason, "")
  assert_eq(restored.removed_at, "")
  store.close()
}

///|
test "project change and participant removal replay generic records" {
  let store = bots_test_open()
  let now = "2026-11-27T04:20:00Z"
  let (bot, _, chat) = bots_test_seed(store, now)
  let project_id = @contracts.new_project_id(1_060L)
  bots_test_ensure_project(store, project_id, now)
  match
    store.add_project_membership(
      bots_test_membership(project_id, bot.id, now),
      "owner",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("add_project_membership failed: " + message)
  }
  let moved_chat = { ..chat, project_id, updated_at: now }
  let project_payload = @contracts.chat_project_changed_payload(
    moved_chat,
    chat.project_id,
    "active membership",
    "owner",
  )
  match
    store.append_bots_event(
      @contracts.EVENT_CHAT_PROJECT_CHANGED,
      @contracts.chat_event_subject(chat.id),
      project_payload,
      now,
      chat.org_id,
    ) {
    Ok(_) => ()
    Err(message) => fail("chat.project.changed append failed: " + message)
  }
  let active_participant = @contracts.ChatParticipant::new(
    chat_id=chat.id,
    bot_id=bot.id,
    added_at=now,
  )
  let removed_participant = {
    ..active_participant,
    state: @contracts.PARTICIPANT_STATE_REMOVED,
    removed_at: now,
  }
  let removal_payload = @contracts.chat_participant_removed_payload(
    removed_participant,
    "owner removal",
    false,
    "owner",
  )
  match
    store.append_bots_event(
      @contracts.EVENT_CHAT_PARTICIPANT_REMOVED,
      @contracts.chat_event_subject(chat.id),
      removal_payload,
      now,
      chat.org_id,
    ) {
    Ok(_) => ()
    Err(message) => fail("chat.participant.removed append failed: " + message)
  }
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile failed: " + message)
  }
  let replayed_chat = match store.get_chat(chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Chat missing after replay")
    Err(message) => fail("get_chat failed: " + message)
  }
  assert_eq(replayed_chat.project_id, project_id)
  let replayed_participant = match
    store.get_chat_participant(chat.id, bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("participant tombstone missing after replay")
    Err(message) => fail("get_chat_participant failed: " + message)
  }
  assert_eq(replayed_participant.state, @contracts.PARTICIPANT_STATE_REMOVED)
  assert_eq(replayed_participant.removed_at, now)
  store.close()
}

///|
fn bots_test_message(
  chat : @contracts.ChatRecord,
  session_id : String,
  role : String,
  body : String,
  now : String,
) -> @contracts.ChatMessage {
  let seed = if role == @contracts.CHAT_MESSAGE_ROLE_USER {
    2_001L
  } else {
    2_002L
  }
  @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", seed),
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
test "chat messages project, paginate and replay from full record snapshots" {
  let store = bots_test_open()
  let now = "2026-11-27T02:20:00Z"
  let (_bot, agent, chat) = bots_test_seed(store, now)
  let session = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let active = match
    store.update_chat_agent_session(
      session.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "rt_msg",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("update_chat_agent_session failed: " + message)
  }
  assert_eq(active.runtime_session_id, "rt_msg")
  let user = match
    store.append_chat_message(
      bots_test_message(chat, "", @contracts.CHAT_MESSAGE_ROLE_USER, "hello", now),
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("append user message failed: " + message)
  }
  let assistant = match
    store.append_chat_message(
      bots_test_message(
        chat,
        session.id,
        @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
        "hi there",
        now,
      ),
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("append assistant message failed: " + message)
  }
  assert_true(user.digest != "")
  assert_true(assistant.digest != "")
  let all = match store.list_chat_messages(chat.id, "", 10) {
    Ok(value) => value
    Err(message) => fail("list_chat_messages failed: " + message)
  }
  assert_eq(all.length(), 2)
  assert_eq(all[0].id, user.id)
  assert_eq(all[1].id, assistant.id)
  assert_eq(all[1].agent_session_id, session.id)
  let after_user = match store.list_chat_messages(chat.id, user.id, 10) {
    Ok(value) => value
    Err(message) => fail("paged list_chat_messages failed: " + message)
  }
  assert_eq(after_user.length(), 1)
  assert_eq(after_user[0].id, assistant.id)
  match store.append_chat_message(user, now) {
    Ok(_) => fail("duplicate ChatMessage was appended")
    Err(message) => assert_true(message.contains("already exists"))
  }
  // The payload carries the full record, so replay reconstructs the projection.
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile failed: " + message)
  }
  let replayed = match store.list_chat_messages(chat.id, "", 10) {
    Ok(value) => value
    Err(message) => fail("replayed list_chat_messages failed: " + message)
  }
  assert_eq(replayed.length(), 2)
  assert_eq(replayed[0].body, "hello")
  assert_eq(replayed[1].body, "hi there")
  match store.get_chat_message(assistant.id) {
    Ok(Some(value)) => assert_eq(value.agent_session_id, session.id)
    Ok(None) => fail("assistant message missing after replay")
    Err(message) => fail("get_chat_message failed: " + message)
  }
  store.close()
}

///|
test "invalid runtime binding cannot start a Chat AgentSession" {
  let store = bots_test_open()
  let now = "2026-11-27T02:30:00Z"
  let bot = match
    store.create_bot(bots_test_bot("Builder", now), "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  // A binding with a hash but no canonical launch details passes Agent
  // creation and must still be rejected when a session tries to run it.
  let invalid_binding = @contracts.RuntimeBinding::new(
    software_id="claude-code",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_COMMAND,
    command="",
    args=[],
    model_profile="balanced",
    hash="sha256:invalid-binding",
  )
  let agent = match
    store.create_agent(
      @contracts.AgentRecord::new(
        id=@contracts.new_agent_id(2_101L),
        org_id=bot.org_id,
        bot_id=bot.id,
        name="Broken worker",
        runtime_binding=invalid_binding,
        created_at=now,
        permission_scope=["repo:read"],
        state=@contracts.AGENT_LIFECYCLE_ACTIVE,
      ),
      "",
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("create_agent failed: " + message)
  }
  let chat = match
    store.create_chat(
      @contracts.ChatRecord::new(
        id=@contracts.new_chat_id(2_102L),
        org_id=bot.org_id,
        title="Broken runtime",
        created_at=now,
      ),
      [bot.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("create_chat failed: " + message)
  }
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("invalid runtime binding started an AgentSession")
    Err(message) => assert_true(message.contains("runtime binding is invalid"))
  }
  store.close()
}

///|
test "suspended Bot cannot start a Chat AgentSession" {
  let store = bots_test_open()
  let now = "2026-11-27T02:40:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let suspended = {
    ..bot,
    state: @contracts.BOT_STATE_SUSPENDED,
    updated_at: now,
  }
  let payload = @contracts.bot_updated_payload(
    suspended,
    ["state"],
    2,
    "owner",
  )
  match
    store.append_bots_event(
      @contracts.EVENT_BOT_UPDATED,
      @contracts.bot_event_subject(bot.id),
      payload,
      now,
      bot.org_id,
    ) {
    Ok(_) => ()
    Err(message) => fail("cannot persist suspended Bot: " + message)
  }
  let stored = match store.get_bot(bot.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("suspended Bot disappeared")
    Err(message) => fail("get_bot failed: " + message)
  }
  assert_eq(stored.state, @contracts.BOT_STATE_SUSPENDED)
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("suspended Bot started an AgentSession")
    Err(message) => assert_true(message.contains("Bot is not active"))
  }
  store.close()
}

///|
test "archived Chat rejects sessions and new messages" {
  let store = bots_test_open()
  let now = "2026-11-27T02:50:00Z"
  let (_bot, agent, chat) = bots_test_seed(store, now)
  let archived = { ..chat, state: @contracts.CHAT_STATE_ARCHIVED, updated_at: now }
  let payload = @contracts.chat_project_changed_payload(
    archived,
    "",
    "owner archive",
    "owner",
  )
  match
    store.append_bots_event(
      @contracts.EVENT_CHAT_PROJECT_CHANGED,
      @contracts.chat_event_subject(chat.id),
      payload,
      now,
      chat.org_id,
    ) {
    Ok(_) => ()
    Err(message) => fail("cannot persist archived Chat: " + message)
  }
  let stored = match store.get_chat(chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("archived Chat disappeared")
    Err(message) => fail("get_chat failed: " + message)
  }
  assert_eq(stored.state, @contracts.CHAT_STATE_ARCHIVED)
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("archived Chat started an AgentSession")
    Err(message) => assert_true(message.contains("archived Chat is read-only"))
  }
  match
    store.append_chat_message(
      bots_test_message(chat, "", @contracts.CHAT_MESSAGE_ROLE_USER, "hello", now),
      now,
    ) {
    Ok(_) => fail("archived Chat accepted a new message")
    Err(message) => assert_true(message.contains("archived Chat is read-only"))
  }
  store.close()
}

///|
test "chat transcript persists across reopen and degrades safely" {
  let path = "/tmp/monexus-chat-transcript-" +
    @contracts.new_id("test", 0L) +
    ".db"
  bots_test_reset_file(path)
  let now = "2026-11-27T03:00:00Z"
  let first = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("cannot open file store: " + message)
  }
  let (_bot, agent, chat) = bots_test_seed(first, now)
  let session = match
    first.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  match first.save_chat_transcript(session.id, 1_024L, "first", now) {
    Ok(_) => ()
    Err(message) => fail("save_chat_transcript failed: " + message)
  }
  let claimed = match
    first.claim_chat_context_injection(session.id, now) {
    Ok(value) => value
    Err(message) => fail("claim_chat_context_injection failed: " + message)
  }
  assert_true(claimed)
  let claimed_again = match
    first.claim_chat_context_injection(session.id, now) {
    Ok(value) => value
    Err(message) => fail("second claim failed: " + message)
  }
  assert_false(claimed_again)
  match
    first.save_chat_transcript(session.id, 2_048L, "last-汉", "2026-11-27T03:01:00Z") {
    Ok(_) => ()
    Err(message) => fail("second save_chat_transcript failed: " + message)
  }
  let missing = match first.load_chat_transcript("asn_missing") {
    Ok(value) => value
    Err(_) => fail("missing transcript must degrade to None")
  }
  match missing {
    Some(_) => fail("missing transcript returned a record")
    None => ()
  }
  first.close()
  let second = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("cannot reopen file store: " + message)
  }
  let restored = match second.load_chat_transcript(session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("chat transcript missing after reopen")
    Err(message) => fail("load_chat_transcript failed: " + message)
  }
  assert_eq(restored.base, 2_048L)
  assert_eq(restored.text, "last-汉")
  assert_true(restored.context_injected)
  let stmt = second.conn.prepare(
    "UPDATE chat_transcripts SET base=-1 WHERE session_id=?1",
  )
  stmt.bind(index=1, session.id)
  let _ = stmt.step()
  stmt.finalize()
  let corrupt = match second.load_chat_transcript(session.id) {
    Ok(value) => value
    Err(_) => fail("corrupt transcript must degrade to None")
  }
  match corrupt {
    Some(_) => fail("corrupt transcript returned a record")
    None => ()
  }
  second.close()
}

///|
test "chat handoff history is newest-first and excludes system/current" {
  let store = bots_test_open()
  let now = "2026-11-27T03:10:00Z"
  let (_bot, agent, chat) = bots_test_seed(store, now)
  let session = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let older = match
    store.append_chat_message(
      bots_test_message(chat, session.id, @contracts.CHAT_MESSAGE_ROLE_USER, "older", now),
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("append older failed: " + message)
  }
  match
    store.append_chat_message(
      bots_test_message(
        chat,
        session.id,
        @contracts.CHAT_MESSAGE_ROLE_SYSTEM,
        "boundary",
        now,
      ),
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("append system failed: " + message)
  }
  let reply = match
    store.append_chat_message(
      bots_test_message(
        chat,
        session.id,
        @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
        "reply",
        now,
      ),
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("append assistant failed: " + message)
  }
  let current = match
    store.append_chat_message(
      bots_test_message(
        chat,
        session.id,
        @contracts.CHAT_MESSAGE_ROLE_USER,
        "current",
        now,
      ),
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("append current failed: " + message)
  }
  let before_current = match
    store.list_chat_messages_before(chat.id, current.id, 10) {
    Ok(value) => value
    Err(message) => fail("list_chat_messages_before failed: " + message)
  }
  assert_eq(before_current.length(), 2)
  assert_eq(before_current[0].id, reply.id)
  assert_eq(before_current[1].id, older.id)
  let latest = match store.list_chat_messages_before(chat.id, "", 10) {
    Ok(value) => value
    Err(message) => fail("latest history read failed: " + message)
  }
  assert_eq(latest.length(), 3)
  assert_eq(latest[0].id, current.id)
  assert_eq(latest[1].id, reply.id)
  assert_eq(latest[2].id, older.id)
  store.close()
}

///|
test "chat.messages paging reads the newest page and walks older pages" {
  let store = bots_test_open()
  let now = "2026-11-27T03:20:00Z"
  let (_bot, agent, chat) = bots_test_seed(store, now)
  let session = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  let messages : Array[@contracts.ChatMessage] = []
  for index in 0..<5 {
    let message = match
      store.append_chat_message(
        bots_test_message(
          chat,
          session.id,
          if index % 2 == 0 {
            @contracts.CHAT_MESSAGE_ROLE_USER
          } else {
            @contracts.CHAT_MESSAGE_ROLE_ASSISTANT
          },
          "message " + index.to_string(),
          now,
        ),
        now,
      ) {
      Ok(value) => value
      Err(message) => fail("append failed: " + message)
    }
    messages.push(message)
  }
  // The newest page is returned oldest-first so it can be appended directly.
  let newest = match
    store.list_chat_messages_page(chat.id, "", "", true, 2) {
    Ok(value) => value
    Err(message) => fail("latest page failed: " + message)
  }
  assert_eq(newest.messages.length(), 2)
  assert_eq(newest.messages[0].id, messages[3].id)
  assert_eq(newest.messages[1].id, messages[4].id)
  assert_true(newest.has_more)
  // Older pages walk backwards from the oldest loaded message.
  let older = match
    store.list_chat_messages_page(chat.id, "", messages[3].id, false, 2) {
    Ok(value) => value
    Err(message) => fail("older page failed: " + message)
  }
  assert_eq(older.messages.length(), 2)
  assert_eq(older.messages[0].id, messages[1].id)
  assert_eq(older.messages[1].id, messages[2].id)
  assert_true(older.has_more)
  let first = match
    store.list_chat_messages_page(chat.id, "", messages[1].id, false, 2) {
    Ok(value) => value
    Err(message) => fail("first page failed: " + message)
  }
  assert_eq(first.messages.length(), 1)
  assert_eq(first.messages[0].id, messages[0].id)
  assert_false(first.has_more)
  // Forward pages start after the cursor and report whether anything is left.
  let forward = match
    store.list_chat_messages_page(chat.id, messages[2].id, "", false, 2) {
    Ok(value) => value
    Err(message) => fail("forward page failed: " + message)
  }
  assert_eq(forward.messages.length(), 2)
  assert_eq(forward.messages[0].id, messages[3].id)
  assert_eq(forward.messages[1].id, messages[4].id)
  assert_false(forward.has_more)
  let empty = match
    store.list_chat_messages_page(chat.id, messages[4].id, "", false, 2) {
    Ok(value) => value
    Err(message) => fail("empty forward page failed: " + message)
  }
  assert_true(empty.messages.is_empty())
  assert_false(empty.has_more)
  // No cursor keeps the historical oldest-page contract.
  let legacy = match
    store.list_chat_messages_page(chat.id, "", "", false, 2) {
    Ok(value) => value
    Err(message) => fail("legacy page failed: " + message)
  }
  assert_eq(legacy.messages[0].id, messages[0].id)
  assert_eq(legacy.messages[1].id, messages[1].id)
  assert_true(legacy.has_more)
  store.close()
}

///|
test "a Bot name belongs to one Bot per org" {
  let store = bots_test_open()
  let now = "2026-11-27T03:10:00Z"
  let (bot, _, _) = bots_test_seed(store, now)
  // The same name again is refused with a reason, not a database error.
  match store.create_bot(bots_test_bot(bot.name, now), "owner", "test", now) {
    Ok(_) => fail("a second Bot took an existing name")
    Err(message) => assert_eq(message, "Bot name already taken: " + bot.name)
  }
  let second = match
    store.create_bot(bots_test_bot("Second", now), "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  // Renaming onto a taken name is refused the same way.
  match
    store.update_bot({ ..second, name: bot.name }, ["name"], 2, now, "owner") {
    Ok(_) => fail("rename onto a taken name was accepted")
    Err(message) => assert_eq(message, "Bot name already taken: " + bot.name)
  }
  // Another org may use the name.
  match
    store.create_bot(
      { ..bots_test_bot(bot.name, now), org_id: "org_other" },
      "owner",
      "test",
      now,
    ) {
    Ok(_) => ()
    Err(message) => fail("another org could not use the name: " + message)
  }
  store.close()
}

///|
fn bots_test_switch_target(
  bot : @contracts.BotRecord,
  now : String,
) -> @contracts.AgentRecord {
  {
    ..bots_test_agent(bot, "Handoff Worker", now),
    id: @contracts.new_agent_id(1_004L),
    runtime_binding: {
      ..bots_test_binding("sha256:binding-b"),
      model_profile: "handoff",
    },
  }
}

///|
fn bots_test_switch_session(
  chat : @contracts.ChatRecord,
  target : @contracts.AgentRecord,
  from_session_id : String,
  now : String,
) -> @contracts.AgentSession {
  @contracts.AgentSession::new(
    id=@contracts.new_agent_session_id(1_005L),
    chat_id=chat.id,
    agent_id=target.id,
    permission_snapshot_hash="sha256:permission-b",
    started_at=now,
    workspace_id="wsp_1",
    workspace_root="/tmp/ws",
    handoff_from_session_id=from_session_id,
    project_id=chat.project_id,
  )
}

///|
fn bots_test_switch_boundary(
  chat : @contracts.ChatRecord,
  from_agent : @contracts.AgentRecord,
  from_session : @contracts.AgentSession,
  target : @contracts.AgentRecord,
  to_session : @contracts.AgentSession,
  boundary_id : String,
) -> @contracts.ChatMessage {
  let body = @contracts.chat_agent_switch_boundary_body(
    from_agent.name,
    from_agent.id,
    from_session.id,
    target.name,
    target.id,
    to_session.id,
    from_session.permission_snapshot_hash,
    to_session.permission_snapshot_hash,
  )
  @contracts.ChatMessage::new(
    id=@contracts.new_id("msg", 1_006L),
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref=boundary_id,
    body~,
    digest=@contracts.chat_message_digest(body, boundary_id),
    created_at="",
    actor="host",
  )
}

///|
fn bots_test_active_session(
  store : MachineStore,
  chat : @contracts.ChatRecord,
  agent : @contracts.AgentRecord,
  runtime_id : String,
  now : String,
) -> @contracts.AgentSession raise {
  let session = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  match
    store.update_chat_agent_session(
      session.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      runtime_id,
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("activate AgentSession failed: " + message)
  }
}

///|
test "chat.agent.switch commits ended, switched, started and boundary as one transaction" {
  let store = bots_test_open()
  let now = "2026-11-27T03:20:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let target_record = bots_test_switch_target(bot, now)
  let target = match
    store.create_agent(target_record, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create switch target failed: " + message)
  }
  let old = bots_test_active_session(store, chat, agent, "agt_old", now)
  let switch_now = "2026-11-27T03:21:00Z"
  let new_session = bots_test_switch_session(chat, target, old.id, switch_now)
  let boundary_id = @contracts.new_handoff_id(1_007L)
  let boundary = bots_test_switch_boundary(
    chat,
    agent,
    old,
    target,
    new_session,
    boundary_id,
  )
  let before = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let switched = match
    store.switch_chat_agent_session(
      old.id,
      new_session,
      boundary_id,
      boundary,
      "owner",
      "req-switch-1",
      switch_now,
    ) {
    Ok(value) => value
    Err(message) => fail("switch_chat_agent_session failed: " + message)
  }
  let (old_ended, new_started, boundary_record) = switched
  assert_eq(old_ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    old_ended.end_reason,
    @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
  )
  assert_eq(old_ended.ended_at, switch_now)
  assert_eq(new_started.state, @contracts.AGENT_SESSION_STATE_STARTING)
  assert_eq(new_started.handoff_from_session_id, old.id)
  assert_eq(new_started.runtime_session_id, "")
  assert_eq(boundary_record.actor, "host")
  assert_true(boundary_record.digest != "")
  assert_eq(boundary_record.body_ref, boundary_id)
  let stored_old = match store.get_bot_agent_session(old.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("old AgentSession missing")
    Err(message) => fail("get old AgentSession failed: " + message)
  }
  assert_eq(stored_old.state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    stored_old.end_reason,
    @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
  )
  let stored_new = match store.get_bot_agent_session(new_session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("new AgentSession missing")
    Err(message) => fail("get new AgentSession failed: " + message)
  }
  assert_eq(stored_new.state, @contracts.AGENT_SESSION_STATE_STARTING)
  assert_eq(stored_new.handoff_from_session_id, old.id)
  assert_eq(
    stored_new.permission_snapshot_hash,
    "sha256:permission-b",
  )
  let stored_boundary = match store.get_chat_message(boundary.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("boundary ChatMessage missing")
    Err(message) => fail("get boundary ChatMessage failed: " + message)
  }
  assert_eq(stored_boundary.role, @contracts.CHAT_MESSAGE_ROLE_SYSTEM)
  assert_eq(stored_boundary.agent_session_id, "")
  assert_eq(stored_boundary.body_ref, boundary_id)
  assert_eq(stored_boundary.actor, "host")
  assert_true(stored_boundary.body.contains("不继承"))
  assert_true(stored_boundary.body.contains(old.id))
  assert_true(stored_boundary.body.contains(new_session.id))
  let session_list = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("list sessions failed: " + message)
  }
  assert_eq(session_list.length(), 2)
  let mut nonterminal = 0
  for session in session_list {
    if @bots.agent_session_is_nonterminal(session.state) {
      nonterminal = nonterminal + 1
    }
  }
  assert_eq(nonterminal, 1)
  // Event trail: ending update, ended, switched, started, visible boundary.
  let events = match store.load_events_since(before, 50) {
    Ok(value) => value
    Err(message) => fail("load_events_since failed: " + message)
  }
  let relevant : Array[@contracts.EventEnvelope] = []
  for event in events {
    if event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED ||
      event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_ENDED ||
      event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED ||
      event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_STARTED ||
      event.event_type == @contracts.EVENT_CHAT_MESSAGE_APPENDED {
      relevant.push(event)
    }
  }
  assert_eq(relevant.length(), 5)
  assert_eq(
    relevant[0].event_type,
    @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED,
  )
  assert_eq(relevant[1].event_type, @contracts.EVENT_CHAT_AGENT_SESSION_ENDED)
  assert_eq(relevant[2].event_type, @contracts.EVENT_CHAT_AGENT_SWITCHED)
  assert_eq(
    relevant[3].event_type,
    @contracts.EVENT_CHAT_AGENT_SESSION_STARTED,
  )
  assert_eq(relevant[4].event_type, @contracts.EVENT_CHAT_MESSAGE_APPENDED)
  let base_key = @contracts.chat_agent_switch_idempotency_key(
    chat.id,
    old.id,
    target.id,
    "req-switch-1",
  )
  assert_eq(relevant[2].idempotency_key, base_key)
  assert_true(relevant[0].seq < relevant[1].seq)
  assert_true(relevant[1].seq < relevant[2].seq)
  assert_true(relevant[2].seq < relevant[3].seq)
  assert_true(relevant[3].seq < relevant[4].seq)
  for event in relevant {
    assert_eq(event.subject, @contracts.chat_event_subject(chat.id))
    assert_eq(event.correlation_id, boundary_id)
  }
  assert_false(relevant[0].idempotency_key == relevant[1].idempotency_key)
  assert_false(relevant[1].idempotency_key == relevant[2].idempotency_key)
  assert_false(relevant[2].idempotency_key == relevant[3].idempotency_key)
  assert_false(relevant[3].idempotency_key == relevant[4].idempotency_key)
  assert_true(
    relevant[2].payload.stringify().contains(boundary_id) &&
    relevant[2].payload.stringify().contains(new_session.id) &&
    relevant[2].payload.stringify().contains(old.id),
  )
  assert_eq(
    match @contracts.chat_agent_session_ended_record(relevant[1].payload) {
      Some(value) => value.id
      None => ""
    },
    old.id,
  )
  // Replay rebuilds the same terminal/starting pair and boundary message.
  let _ = match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile failed: " + message)
  }
  let replay_old = match store.get_bot_agent_session(old.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("old AgentSession missing after replay")
    Err(message) => fail("replay old failed: " + message)
  }
  let replay_new = match store.get_bot_agent_session(new_session.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("new AgentSession missing after replay")
    Err(message) => fail("replay new failed: " + message)
  }
  assert_eq(
    replay_old.to_json().stringify(),
    stored_old.to_json().stringify(),
  )
  assert_eq(
    replay_new.to_json().stringify(),
    stored_new.to_json().stringify(),
  )
  let replay_boundary = match store.get_chat_message(boundary.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("boundary ChatMessage missing after replay")
    Err(message) => fail("replay boundary failed: " + message)
  }
  assert_eq(replay_boundary.body, stored_boundary.body)
  store.close()
}

///|
test "chat.agent.switch requires a different runtime binding and leaves the old session active" {
  let store = bots_test_open()
  let now = "2026-11-27T03:30:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let old = bots_test_active_session(store, chat, agent, "agt_old", now)
  let same_binding_record = {
    ..bots_test_agent(bot, "Same Binding", now),
    id: @contracts.new_agent_id(1_008L),
  }
  let same_binding = match
    store.create_agent(same_binding_record, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create same binding target failed: " + message)
  }
  let switch_now = "2026-11-27T03:31:00Z"
  let new_session = bots_test_switch_session(
    chat,
    same_binding,
    old.id,
    switch_now,
  )
  let boundary_id = @contracts.new_handoff_id(1_009L)
  let boundary = bots_test_switch_boundary(
    chat,
    agent,
    old,
    same_binding,
    new_session,
    boundary_id,
  )
  let before = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match
    store.switch_chat_agent_session(
      old.id,
      new_session,
      boundary_id,
      boundary,
      "owner",
      "req-switch-same",
      switch_now,
    ) {
    Ok(_) => fail("same runtime binding switch was accepted")
    Err(message) => assert_true(message.contains("different runtime binding"))
  }
  let still_old = match store.get_bot_agent_session(old.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("old AgentSession missing")
    Err(message) => fail("get old failed: " + message)
  }
  assert_eq(still_old.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
  assert_eq(still_old.runtime_session_id, "agt_old")
  match store.get_bot_agent_session(new_session.id) {
    Ok(Some(_)) => fail("new AgentSession appeared after refusal")
    Ok(None) => assert_true(true)
    Err(message) => fail("get new failed: " + message)
  }
  match store.get_chat_message(boundary.id) {
    Ok(Some(_)) => fail("boundary ChatMessage appeared after refusal")
    Ok(None) => assert_true(true)
    Err(message) => fail("get boundary failed: " + message)
  }
  let events = match store.load_events_since(before, 200) {
    Ok(value) => value
    Err(message) => fail("load events failed: " + message)
  }
  assert_eq(events.length(), 0)
  store.close()
}

///|
test "chat.agent.switch refuses a partial transaction key before writing any state" {
  let store = bots_test_open()
  let now = "2026-11-27T03:40:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let target = match
    store.create_agent(bots_test_switch_target(bot, now), "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create target failed: " + message)
  }
  let old = bots_test_active_session(store, chat, agent, "agt_old", now)
  let switch_now = "2026-11-27T03:41:00Z"
  let new_session = bots_test_switch_session(chat, target, old.id, switch_now)
  let boundary_id = @contracts.new_handoff_id(1_010L)
  let boundary = bots_test_switch_boundary(
    chat,
    agent,
    old,
    target,
    new_session,
    boundary_id,
  )
  let base_key = @contracts.chat_agent_switch_idempotency_key(
    chat.id,
    old.id,
    target.id,
    "req-switch-partial",
  )
  let seq = match store.last_seq() {
    Ok(value) => value + 1L
    Err(message) => fail("last_seq failed: " + message)
  }
  let seeded = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", seq),
    org_id=chat.org_id,
    event_type="chat.agent.switch.seeded",
    ts=now,
    subject=@contracts.chat_event_subject(chat.id),
    seq~,
    payload=@contracts.json_object([]),
    correlation_id=boundary_id,
    idempotency_key=base_key + "/boundary",
  )
  match store.append_bot_event(seeded) {
    Ok(_) => ()
    Err(message) => fail("seed event failed: " + message)
  }
  match
    store.switch_chat_agent_session(
      old.id,
      new_session,
      boundary_id,
      boundary,
      "owner",
      "req-switch-partial",
      switch_now,
    ) {
    Ok(_) => fail("partial transaction key was ignored")
    Err(message) => assert_true(message.contains("already exists"))
  }
  let still_old = match store.get_bot_agent_session(old.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("old AgentSession missing")
    Err(message) => fail("get old failed: " + message)
  }
  assert_eq(still_old.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
  match store.get_bot_agent_session(new_session.id) {
    Ok(Some(_)) => fail("new AgentSession appeared after key conflict")
    Ok(None) => assert_true(true)
    Err(message) => fail("get new failed: " + message)
  }
  match store.get_chat_message(boundary.id) {
    Ok(Some(_)) => fail("boundary ChatMessage appeared after key conflict")
    Ok(None) => assert_true(true)
    Err(message) => fail("get boundary failed: " + message)
  }
  // Nothing else was appended except the seeded key row.
  assert_eq(
    match store.last_seq() {
      Ok(value) => value
      Err(_) => 0L
    },
    seq,
  )
  store.close()
}

///|
test "chat.agent.switch rejects a starting session and malformed boundary without partial state" {
  let store = bots_test_open()
  let now = "2026-11-27T03:50:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  let target = match
    store.create_agent(bots_test_switch_target(bot, now), "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create target failed: " + message)
  }
  let starting = match
    store.start_chat_agent_session(
      bots_test_session(chat, agent, now),
      "owner",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("start session failed: " + message)
  }
  let new_session = bots_test_switch_session(
    chat,
    target,
    starting.id,
    now,
  )
  let boundary_id = @contracts.new_handoff_id(1_011L)
  let boundary = bots_test_switch_boundary(
    chat,
    agent,
    starting,
    target,
    new_session,
    boundary_id,
  )
  match
    store.switch_chat_agent_session(
      starting.id,
      new_session,
      boundary_id,
      boundary,
      "owner",
      "req-switch-starting",
      now,
    ) {
    Ok(_) => fail("switch from a starting session was accepted")
    Err(message) => assert_true(message.contains("not active"))
  }
  match store.get_bot_agent_session(starting.id) {
    Ok(Some(value)) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_STARTING)
    Ok(None) => fail("starting AgentSession missing")
    Err(message) => fail("get starting failed: " + message)
  }
  // Activate the old session, then pass a boundary whose body_ref does not
  // match the handoff id. Validation must leave the old session active.
  let active = match
    store.update_chat_agent_session(
      starting.id,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "agt_old",
      "",
      0,
      0,
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("activate failed: " + message)
  }
  let wrong_boundary = { ..boundary, body_ref: "hnd_other" }
  match
    store.switch_chat_agent_session(
      active.id,
      new_session,
      boundary_id,
      wrong_boundary,
      "owner",
      "req-switch-bad-boundary",
      now,
    ) {
    Ok(_) => fail("malformed boundary was accepted")
    Err(message) => assert_true(message.contains("invalid boundary ChatMessage body_ref"))
  }
  match store.get_bot_agent_session(active.id) {
    Ok(Some(value)) => assert_eq(value.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
    Ok(None) => fail("active AgentSession missing")
    Err(message) => fail("get active failed: " + message)
  }
  match store.get_bot_agent_session(new_session.id) {
    Ok(Some(_)) => fail("new AgentSession appeared after malformed boundary")
    Ok(None) => assert_true(true)
    Err(message) => fail("get new failed: " + message)
  }
  match store.get_chat_message(boundary.id) {
    Ok(Some(_)) => fail("boundary ChatMessage appeared after malformed boundary")
    Ok(None) => assert_true(true)
    Err(message) => fail("get boundary failed: " + message)
  }
  store.close()
}

///|
fn bots_test_policy_events(
  store : MachineStore,
  after : Int64,
  event_type : String,
) -> Array[@contracts.EventEnvelope] raise {
  let events = match store.load_events_since(after, 500) {
    Ok(value) => value
    Err(message) => fail("load_events_since failed: " + message)
  }
  events.filter(fn(event) { event.event_type == event_type })
}

///|
fn bots_test_denied_reason(events : Array[@contracts.EventEnvelope]) -> String raise {
  assert_eq(events.length(), 1)
  let object = match @contracts.as_object(events[0].payload) {
    Some(value) => value
    None => fail("creation_denied payload is not an object")
  }
  @contracts.string_field_or(object, "reason", "")
}

///|
test "Ask policy files one bound Decision and consumes it exactly once" {
  let store = bots_test_open()
  let now = "2026-12-19T10:00:00Z"
  let bot_record = {
    ..bots_test_bot("Ask Bot", now),
    create_policy: @contracts.BOT_CREATE_POLICY_ASK,
  }
  let bot = match store.create_bot(bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  let agent = bots_test_agent(bot, "Approved Worker", now)
  let decision = match
    store.request_agent_creation_decision(bot.id, agent, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("request_agent_creation_decision failed: " + message)
  }
  assert_eq(decision.kind, @contracts.DECISION_KIND_AGENT_CREATION)
  assert_eq(decision.status, @contracts.DECISION_STATUS_PENDING)
  assert_eq(decision.agent_id, agent.id)
  assert_eq(decision.session_id, "")
  assert_eq(decision.options.length(), 2)
  assert_true(decision.detail.contains(
    @contracts.bot_agent_creation_binding_hash(bot, agent),
  ))
  assert_true(decision.detail.contains(
    @contracts.bots_creation_policy_snapshot_hash(bot),
  ))
  // Requesting the same pending approval again returns the same Decision.
  let again = match
    store.request_agent_creation_decision(bot.id, agent, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second request failed: " + message)
  }
  assert_eq(again.id, decision.id)
  let seq_after_request = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let requested_events = bots_test_policy_events(
    store,
    seq_after_request - 1L,
    @contracts.EVENT_DECISION_REQUESTED,
  ) catch {
    error => fail(error.to_string())
  }
  // The dedup path appends nothing; only the first request exists.
  assert_eq(requested_events.length(), 1)

  // A pending Decision is not an approval and cannot create the Agent.
  let before_pending = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(agent, decision.id, "owner", "test", now) {
    Ok(_) => fail("pending Decision created an Agent")
    Err(message) => assert_true(message.contains("still pending"))
  }
  let pending_denied = bots_test_policy_events(
    store,
    before_pending,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let pending_reason = bots_test_denied_reason(pending_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(pending_reason, "decision_pending")

  let approved = {
    ..decision,
    status: @contracts.DECISION_STATUS_ANSWERED,
    option_id: @contracts.AGENT_CREATION_DECISION_APPROVE,
    answered_by: "owner",
    answered_at: now,
  }
  let seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let responded_event = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", seq + 1L),
    org_id=bot.org_id,
    event_type=@contracts.EVENT_DECISION_RESPONDED,
    ts=now,
    subject=decision.id,
    seq=seq + 1L,
    payload=@contracts.decision_payload(approved),
    idempotency_key="evt/" + (seq + 1L).to_string(),
  )
  match store.record_decision_event(responded_event, approved) {
    Ok(_) => ()
    Err(message) => fail("record answered Decision failed: " + message)
  }
  let before_create = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let created = match store.create_agent(agent, decision.id, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("approved Decision did not create Agent: " + message)
  }
  assert_eq(created.id, agent.id)
  assert_eq(created.bot_id, bot.id)
  let created_events = bots_test_policy_events(
    store,
    before_create,
    @contracts.EVENT_BOT_AGENT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(created_events.length(), 1)
  let consumed_events = bots_test_policy_events(
    store,
    before_create,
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
  assert_eq(consumed_record.consumed_at, now)
  assert_eq(consumed_record.option_id, @contracts.AGENT_CREATION_DECISION_APPROVE)
  // The same approval cannot authorize a different requested Agent.
  let other = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_002L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Other Worker",
    runtime_binding=bots_test_binding("sha256:binding-a"),
    created_at=now,
    specialty="implementation",
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let before_reuse = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(other, decision.id, "owner", "test", now) {
    Ok(_) => fail("one approval authorized a different Agent")
    Err(message) => assert_true(message.contains("does not bind"))
  }
  let reuse_denied = bots_test_policy_events(
    store,
    before_reuse,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let reuse_reason = bots_test_denied_reason(reuse_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(reuse_reason, "decision_stale")

  // A Decision recorded as already consumed cannot create even its bound Agent.
  let third = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_004L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Third Worker",
    runtime_binding=bots_test_binding("sha256:binding-a"),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let consumed_approval = {
    ..@contracts.bot_agent_creation_decision(bot, third, "dec_consumed", now),
    status: @contracts.DECISION_STATUS_ANSWERED,
    option_id: @contracts.AGENT_CREATION_DECISION_APPROVE,
    answered_at: now,
    consumed_at: now,
  }
  let consumed_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let consumed_seed = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", consumed_seq + 1L),
    org_id=bot.org_id,
    event_type=@contracts.EVENT_DECISION_CONSUMED,
    ts=now,
    subject=consumed_approval.id,
    seq=consumed_seq + 1L,
    payload=@contracts.decision_payload(consumed_approval),
    idempotency_key="evt/" + (consumed_seq + 1L).to_string(),
  )
  match store.record_decision_event(consumed_seed, consumed_approval) {
    Ok(_) => ()
    Err(message) => fail("seed consumed Decision failed: " + message)
  }
  let before_consumed = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(third, consumed_approval.id, "owner", "test", now) {
    Ok(_) => fail("consumed Decision created an Agent")
    Err(message) => assert_true(message.contains("already consumed"))
  }
  let consumed_denied = bots_test_policy_events(
    store,
    before_consumed,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let consumed_reason = bots_test_denied_reason(consumed_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(consumed_reason, "decision_consumed")

  // A denied Decision never creates its bound Agent and audits the refusal.
  let denied_agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_006L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Denied Worker",
    runtime_binding=bots_test_binding("sha256:binding-a"),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let denied_decision = {
    ..@contracts.bot_agent_creation_decision(bot, denied_agent, "dec_denied", now),
    status: @contracts.DECISION_STATUS_ANSWERED,
    option_id: @contracts.AGENT_CREATION_DECISION_DENY,
    answered_at: now,
    answered_by: "owner",
  }
  let denied_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let denied_seed = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", denied_seq + 1L),
    org_id=bot.org_id,
    event_type=@contracts.EVENT_DECISION_RESPONDED,
    ts=now,
    subject=denied_decision.id,
    seq=denied_seq + 1L,
    payload=@contracts.decision_payload(denied_decision),
    idempotency_key="evt/" + (denied_seq + 1L).to_string(),
  )
  match store.record_decision_event(denied_seed, denied_decision) {
    Ok(_) => ()
    Err(message) => fail("seed denied Decision failed: " + message)
  }
  let before_denied = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(denied_agent, denied_decision.id, "owner", "test", now) {
    Ok(_) => fail("denied Decision created an Agent")
    Err(message) => assert_true(message.contains("denied creation"))
  }
  let denied_events = bots_test_policy_events(
    store,
    before_denied,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let denied_reason = bots_test_denied_reason(denied_events) catch {
    error => fail(error.to_string())
  }
  assert_eq(denied_reason, "decision_denied")

  // An expired Decision is refused and audited as expiry, never as approval.
  let expired_agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_008L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Expired Worker",
    runtime_binding=bots_test_binding("sha256:binding-a"),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let expired_decision = {
    ..@contracts.bot_agent_creation_decision(
      bot,
      expired_agent,
      "dec_expired",
      now,
    ),
    status: @contracts.DECISION_STATUS_EXPIRED,
    answered_at: now,
    answered_by: "host",
    delivery_error: "expired before the owner answered",
  }
  let expired_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let expired_seed = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", expired_seq + 1L),
    org_id=bot.org_id,
    event_type=@contracts.EVENT_DECISION_EXPIRED,
    ts=now,
    subject=expired_decision.id,
    seq=expired_seq + 1L,
    payload=@contracts.decision_payload(expired_decision),
    idempotency_key="evt/" + (expired_seq + 1L).to_string(),
  )
  match store.record_decision_event(expired_seed, expired_decision) {
    Ok(_) => ()
    Err(message) => fail("seed expired Decision failed: " + message)
  }
  let before_expired = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(expired_agent, expired_decision.id, "owner", "test", now) {
    Ok(_) => fail("expired Decision created an Agent")
    Err(message) => assert_true(message.contains("expired"))
  }
  let expired_events = bots_test_policy_events(
    store,
    before_expired,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let expired_reason = bots_test_denied_reason(expired_events) catch {
    error => fail(error.to_string())
  }
  assert_eq(expired_reason, "decision_expired")
  store.close()
}

///|
test "policy update audits changes and Off/caps/allowlist rejections" {
  let store = bots_test_open()
  let now = "2026-12-19T10:10:00Z"
  let bot_record = {
    ..bots_test_bot("Policy Bot", now),
    create_policy: @contracts.BOT_CREATE_POLICY_OFF,
  }
  let bot = match store.create_bot(bot_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("create_bot failed: " + message)
  }
  let agent = bots_test_agent(bot, "Blocked Worker", now)
  let before_off = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(agent, "", "owner", "test", now) {
    Ok(_) => fail("Off policy created an Agent")
    Err(message) => assert_true(message.contains("policy is off"))
  }
  let off_denied = bots_test_policy_events(
    store,
    before_off,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let off_reason = bots_test_denied_reason(off_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(off_reason, "policy_off")
  let off_payload = match @contracts.as_object(off_denied[0].payload) {
    Some(value) => value
    None => fail("denied payload is not an object")
  }
  assert_eq(
    @contracts.string_field_or(off_payload, "policy_snapshot_hash", ""),
    @contracts.bots_creation_policy_snapshot_hash(bot),
  )
  assert_eq(
    @contracts.string_field_or(off_payload, "requested_software", ""),
    "claude-code",
  )
  assert_eq(@contracts.string_field_or(off_payload, "actor", ""), "owner")

  let before_policy = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let updated = match
    store.update_bot_policy(
      bot.id,
      @contracts.BOT_CREATE_POLICY_AUTO,
      4,
      2,
      ["claude-code", "dsh"],
      now,
      "owner",
    ) {
    Ok(value) => value
    Err(message) => fail("update_bot_policy failed: " + message)
  }
  assert_eq(updated.create_policy, @contracts.BOT_CREATE_POLICY_AUTO)
  assert_eq(updated.software_allowlist.length(), 2)
  let policy_events = bots_test_policy_events(
    store,
    before_policy,
    @contracts.EVENT_BOT_POLICY_CHANGED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(policy_events.length(), 1)
  let policy_payload = match @contracts.as_object(policy_events[0].payload) {
    Some(value) => value
    None => fail("policy.changed payload is not an object")
  }
  assert_eq(@contracts.string_field_or(policy_payload, "old_policy", ""), "off")
  assert_eq(@contracts.string_field_or(policy_payload, "new_policy", ""), "auto")
  assert_eq(@contracts.int_field_or(policy_payload, "agent_count_cap", -1), 4)
  assert_eq(
    @contracts.string_field_or(policy_payload, "software_allowlist_hash", ""),
    @contracts.bots_permission_set_hash(["claude-code", "dsh"]),
  )
  match @contracts.bot_policy_changed_record(policy_events[0].payload) {
    Some(record) => {
      assert_eq(record.create_policy, @contracts.BOT_CREATE_POLICY_AUTO)
      assert_eq(record.agent_count_cap, 4)
    }
    None => fail("policy.changed record did not decode")
  }
  // Auto policy still enforces the allowlist and audits the rejection.
  let disallowed = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_005L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Disallowed Worker",
    runtime_binding=@contracts.RuntimeBinding::new(
      software_id="unknown-cli",
      adapter_id="acp",
      launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
      command="unknown",
      args=[],
      model_profile="",
      hash="sha256:other-binding",
    ),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let before_allowlist = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(disallowed, "", "owner", "test", now) {
    Ok(_) => fail("software outside the allowlist was accepted")
    Err(message) => assert_true(message.contains("allowlist"))
  }
  let allowlist_denied = bots_test_policy_events(
    store,
    before_allowlist,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let allowlist_reason = bots_test_denied_reason(allowlist_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(allowlist_reason, "software_allowlist")

  // Auto policy creates within the cap and records the audit trail.
  let allowed = bots_test_agent(updated, "Allowed Worker", now)
  let before_auto = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(allowed, "", "owner", "test", now) {
    Ok(value) => assert_eq(value.id, allowed.id)
    Err(message) => fail("Auto policy create failed: " + message)
  }
  let auto_created = bots_test_policy_events(
    store,
    before_auto,
    @contracts.EVENT_BOT_AGENT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(auto_created.length(), 1)
  let auto_payload = match @contracts.as_object(auto_created[0].payload) {
    Some(value) => value
    None => fail("agent.created payload is not an object")
  }
  assert_eq(@contracts.string_field_or(auto_payload, "create_policy", ""), "auto")
  assert_eq(@contracts.string_field_or(auto_payload, "decision_id", ""), "")

  // Removing the allowlist and lowering the count cap to the live count makes
  // the next Auto creation hit the cap; both validations audit.
  let capped = match
    store.update_bot_policy(
      bot.id,
      @contracts.BOT_CREATE_POLICY_AUTO,
      1,
      2,
      [],
      now,
      "owner",
    ) {
    Ok(value) => value
    Err(message) => fail("cap update failed: " + message)
  }
  assert_eq(capped.agent_count_cap, 1)
  let over_cap = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_006L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Over Cap Worker",
    runtime_binding=bots_test_binding("sha256:binding-b"),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let before_cap = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(over_cap, "", "owner", "test", now) {
    Ok(_) => fail("Agent count cap was exceeded")
    Err(message) => assert_true(message.contains("cap reached"))
  }
  let cap_denied = bots_test_policy_events(
    store,
    before_cap,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let cap_reason = bots_test_denied_reason(cap_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(cap_reason, "agent_count_cap")

  // Policy/cap changes invalidate a previously approved Ask Decision.
  let ask_update = match
    store.update_bot_policy(
      bot.id,
      @contracts.BOT_CREATE_POLICY_ASK,
      4,
      2,
      ["claude-code"],
      now,
      "owner",
    ) {
    Ok(value) => value
    Err(message) => fail("ask update failed: " + message)
  }
  assert_eq(ask_update.create_policy, @contracts.BOT_CREATE_POLICY_ASK)
  let pending_agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1_007L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Stale Approval Worker",
    runtime_binding=bots_test_binding("sha256:binding-b"),
    created_at=now,
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let pending = match
    store.request_agent_creation_decision(bot.id, pending_agent, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("request failed: " + message)
  }
  let approved_stale = {
    ..pending,
    status: @contracts.DECISION_STATUS_ANSWERED,
    option_id: @contracts.AGENT_CREATION_DECISION_APPROVE,
    answered_at: now,
  }
  let stale_seq = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let responded = @contracts.EventEnvelope::new(
    id=@contracts.new_id("evt", stale_seq + 1L),
    org_id=bot.org_id,
    event_type=@contracts.EVENT_DECISION_RESPONDED,
    ts=now,
    subject=pending.id,
    seq=stale_seq + 1L,
    payload=@contracts.decision_payload(approved_stale),
    idempotency_key="evt/" + (stale_seq + 1L).to_string(),
  )
  match store.record_decision_event(responded, approved_stale) {
    Ok(_) => ()
    Err(message) => fail("record approval failed: " + message)
  }
  match
    store.update_bot_policy(
      bot.id,
      @contracts.BOT_CREATE_POLICY_ASK,
      3,
      1,
      ["claude-code"],
      now,
      "owner",
    ) {
    Ok(_) => ()
    Err(message) => fail("policy snapshot change failed: " + message)
  }
  let before_stale = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  match store.create_agent(pending_agent, pending.id, "owner", "test", now) {
    Ok(_) => fail("stale Decision survived policy/cap changes")
    Err(message) => assert_true(message.contains("does not bind"))
  }
  let stale_denied = bots_test_policy_events(
    store,
    before_stale,
    @contracts.EVENT_BOT_AGENT_CREATION_DENIED,
  ) catch {
    error => fail(error.to_string())
  }
  let stale_reason = bots_test_denied_reason(stale_denied) catch {
    error => fail(error.to_string())
  }
  assert_eq(stale_reason, "decision_stale")
  store.close()
}

///|
test "ADR-0024 multi-Bot participant add/remove keeps per-Bot sessions and replay" {
  let store = bots_test_open()
  let now = "2026-12-20T04:00:00Z"
  let (bot_a, agent_a, chat) = bots_test_seed(store, now)
  let bot_b_record = {
    ..bots_test_bot("Second Builder", now),
    id: @contracts.new_bot_id(2_000L),
  }
  let bot_b = match store.create_bot(bot_b_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  let agent_b_record = {
    ..bots_test_agent(bot_b, "Second Worker", now),
    id: @contracts.new_agent_id(2_001L),
  }
  let agent_b = match store.create_agent(agent_b_record, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_agent failed: " + message)
  }
  let before_add = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq failed: " + message)
  }
  let added = match store.add_chat_participant(chat.id, bot_b.id, "owner", now) {
    Ok(outcome) => outcome
    Err(message) => fail("add_chat_participant failed: " + message)
  }
  assert_true(added.changed)
  assert_eq(added.participant.state, @contracts.PARTICIPANT_STATE_ACTIVE)
  let seq_after_add = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after add failed: " + message)
  }
  assert_true(seq_after_add > before_add)
  let duplicate_add = match store.add_chat_participant(chat.id, bot_b.id, "owner", now) {
    Ok(outcome) => outcome
    Err(message) => fail("duplicate add_chat_participant failed: " + message)
  }
  assert_false(duplicate_add.changed)
  let seq_after_duplicate_add = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after duplicate add failed: " + message)
  }
  assert_eq(seq_after_duplicate_add, seq_after_add)

  let session_a = bots_test_active_session(store, chat, agent_a, "rt_multi_a", now)
  let session_b = bots_test_active_session(store, chat, agent_b, "rt_multi_b", now)
  assert_true(session_a.id != session_b.id)
  match
    store.start_chat_agent_session(
      bots_test_session(chat, agent_a, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("second non-terminal session for the same Bot was accepted")
    Err(message) =>
      assert_true(
        message.contains("at most one non-terminal AgentSession per Bot"),
      )
  }
  let before_remove = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq before remove failed: " + message)
  }
  let removed = match
    store.remove_chat_participant(
      chat.id,
      bot_b.id,
      "owner removed participant",
      "owner",
      now,
      client_request_id="cid_p4_remove_b",
    ) {
    Ok(outcome) => outcome
    Err(message) => fail("remove_chat_participant failed: " + message)
  }
  assert_eq(removed.participant.state, @contracts.PARTICIPANT_STATE_REMOVED)
  assert_eq(removed.participant.removed_at, now)
  match removed.ended_session {
    Some(ended) => {
      assert_eq(ended.id, session_b.id)
      assert_eq(ended.state, @contracts.AGENT_SESSION_STATE_ENDED)
      assert_eq(
        ended.end_reason,
        @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED,
      )
      assert_eq(ended.ended_at, now)
    }
    None => fail("participant removal did not report the ended session")
  }
  let seq_after_remove = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after remove failed: " + message)
  }
  assert_true(seq_after_remove > before_remove)
  let removal_events = match store.load_events_since(before_remove, 50) {
    Ok(value) => value
    Err(message) => fail("load_events_since failed: " + message)
  }
  let mut removed_event_count = 0
  for event in removal_events {
    if event.event_type == @contracts.EVENT_CHAT_PARTICIPANT_REMOVED {
      removed_event_count = removed_event_count + 1
      let object = match @contracts.as_object(event.payload) {
        Some(value) => value
        None => fail("participant.removed payload is not an object")
      }
      assert_eq(
        @contracts.string_field_or(object, "reason", ""),
        "owner removed participant",
      )
      match object.get("active_session_ended") {
        Some(@json.Json::True) => ()
        _ => fail("participant.removed payload lost active_session_ended")
      }
    }
  }
  assert_eq(removed_event_count, 1)
  match
    store.remove_chat_participant(
      chat.id,
      bot_b.id,
      "owner removed participant",
      "owner",
      now,
      client_request_id="cid_p4_remove_b",
    ) {
    Ok(_) => fail("duplicate participant removal succeeded")
    Err(message) => assert_true(message.contains("not active"))
  }
  let seq_after_duplicate_remove = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after duplicate remove failed: " + message)
  }
  assert_eq(seq_after_duplicate_remove, seq_after_remove)

  let participants = match store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_participants failed: " + message)
  }
  assert_eq(participants.length(), 2)
  let mut bot_a_active = false
  let mut bot_b_removed = false
  for participant in participants {
    if participant.bot_id == bot_a.id {
      bot_a_active = participant.state == @contracts.PARTICIPANT_STATE_ACTIVE
    }
    if participant.bot_id == bot_b.id {
      bot_b_removed = participant.state == @contracts.PARTICIPANT_STATE_REMOVED
    }
  }
  assert_true(bot_a_active)
  assert_true(bot_b_removed)
  let sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
  assert_eq(sessions.length(), 2)
  let mut session_a_still_active = false
  let mut session_b_ended = false
  for session in sessions {
    if session.id == session_a.id {
      session_a_still_active = session.state == @contracts.AGENT_SESSION_STATE_ACTIVE
    }
    if session.id == session_b.id {
      session_b_ended = session.state == @contracts.AGENT_SESSION_STATE_ENDED &&
        session.end_reason == @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED
    }
  }
  assert_true(session_a_still_active)
  assert_true(session_b_ended)

  // The last active participant cannot be removed directly; the Chat stays
  // usable with its remaining Bot and session.
  match
    store.remove_chat_participant(
      chat.id,
      bot_a.id,
      "owner remove last",
      "owner",
      now,
      client_request_id="cid_p4_remove_last",
    ) {
    Ok(_) => fail("last active participant removal was accepted")
    Err(message) =>
      assert_true(
        message.contains("at least one active Bot participant"),
      )
  }
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile_bots_projection failed: " + message)
  }
  let replayed_chat = match store.get_chat(chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Chat disappeared after replay")
    Err(message) => fail("get_chat after replay failed: " + message)
  }
  assert_eq(replayed_chat.state, @contracts.CHAT_STATE_ACTIVE)
  let replayed_participants = match store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => fail("replayed list_chat_participants failed: " + message)
  }
  assert_eq(replayed_participants.length(), 2)
  let replayed_sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("replayed list_chat_agent_sessions failed: " + message)
  }
  assert_eq(replayed_sessions.length(), 2)
  let mut replayed_a_active = false
  let mut replayed_b_ended = false
  for session in replayed_sessions {
    if session.id == session_a.id {
      replayed_a_active = session.state == @contracts.AGENT_SESSION_STATE_ACTIVE
    }
    if session.id == session_b.id {
      replayed_b_ended = session.state == @contracts.AGENT_SESSION_STATE_ENDED &&
        session.end_reason == @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED
    }
  }
  assert_true(replayed_a_active)
  assert_true(replayed_b_ended)
  store.close()
}

///|
test "ADR-0024 membership revocation converges only the revoked Bot in a multi-Bot Chat" {
  let store = bots_test_open()
  let now = "2026-12-20T05:00:00Z"
  let (bot_a, agent_a, _) = bots_test_seed(store, now)
  let project_id = @contracts.new_project_id(3_000L)
  bots_test_ensure_project(store, project_id, now) catch {
    error => fail(error.to_string())
  }
  let bot_b_record = {
    ..bots_test_bot("Second Project Builder", now),
    id: @contracts.new_bot_id(3_001L),
  }
  let bot_b = match store.create_bot(bot_b_record, "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_bot failed: " + message)
  }
  let agent_b_record = {
    ..bots_test_agent(bot_b, "Second Project Worker", now),
    id: @contracts.new_agent_id(3_002L),
  }
  let agent_b = match store.create_agent(agent_b_record, "", "owner", "test", now) {
    Ok(value) => value
    Err(message) => fail("second create_agent failed: " + message)
  }
  match store.add_project_membership(bots_test_membership(project_id, bot_a.id, now), "owner", now) {
    Ok(_) => ()
    Err(message) => fail("add membership A failed: " + message)
  }
  match store.add_project_membership(bots_test_membership(project_id, bot_b.id, now), "owner", now) {
    Ok(_) => ()
    Err(message) => fail("add membership B failed: " + message)
  }
  let chat = match
    store.create_chat(
      bots_test_chat(project_id, "Multi-Bot project chat", now),
      [bot_a.id, bot_b.id],
      "owner",
      "test",
      now,
    ) {
    Ok(value) => value
    Err(message) => fail("multi-Bot project create_chat failed: " + message)
  }
  let session_a = bots_test_active_session(store, chat, agent_a, "rt_proj_a", now)
  let session_b = bots_test_active_session(store, chat, agent_b, "rt_proj_b", now)
  let outcome = match
    store.revoke_project_membership(
      project_id,
      bot_a.id,
      "owner revoke A",
      "owner",
      now,
      client_request_id="cid_p4_revoke_a",
    ) {
    Ok(value) => value
    Err(message) => fail("revoke membership A failed: " + message)
  }
  assert_eq(outcome.membership.state, @contracts.MEMBERSHIP_STATE_REMOVED)
  assert_eq(outcome.ended_sessions.length(), 1)
  assert_eq(outcome.ended_sessions[0].id, session_a.id)
  assert_eq(outcome.ended_sessions[0].state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    outcome.ended_sessions[0].end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  assert_eq(outcome.decisions.length(), 1)
  assert_eq(outcome.decisions[0].bot_id, bot_a.id)
  assert_eq(outcome.decisions[0].chat_id, chat.id)
  assert_eq(outcome.decisions[0].session_id, session_a.id)
  let chat_after = match store.get_chat(chat.id) {
    Ok(Some(value)) => value
    Ok(None) => fail("Chat disappeared after revocation A")
    Err(message) => fail("get_chat after revocation A failed: " + message)
  }
  assert_eq(chat_after.state, @contracts.CHAT_STATE_ACTIVE)
  let participants = match store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_participants failed: " + message)
  }
  assert_eq(participants.length(), 2)
  let mut a_removed = false
  let mut b_active = false
  for participant in participants {
    if participant.bot_id == bot_a.id {
      a_removed = participant.state == @contracts.PARTICIPANT_STATE_REMOVED
    }
    if participant.bot_id == bot_b.id {
      b_active = participant.state == @contracts.PARTICIPANT_STATE_ACTIVE
    }
  }
  assert_true(a_removed)
  assert_true(b_active)
  let sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("list_chat_agent_sessions failed: " + message)
  }
  assert_eq(sessions.length(), 2)
  let mut a_ended = false
  let mut b_active_session = false
  for session in sessions {
    if session.id == session_a.id {
      a_ended = session.state == @contracts.AGENT_SESSION_STATE_ENDED &&
        session.end_reason == @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED
    }
    if session.id == session_b.id {
      b_active_session = session.state == @contracts.AGENT_SESSION_STATE_ACTIVE
    }
  }
  assert_true(a_ended)
  assert_true(b_active_session)
  // Invariants hold while the Chat stays usable through the remaining Bot.
  let memberships = match store.list_project_memberships(project_id) {
    Ok(value) => value
    Err(message) => fail("list_project_memberships failed: " + message)
  }
  match
    @bots.validate_v1_chat(
      chat_after,
      participants,
      [agent_a, agent_b],
      sessions,
      memberships,
    ) {
    Ok(_) => ()
    Err(reason) => fail("multi-Bot Chat invariant violated after revocation A: " + reason)
  }
  let seq_after_revoke = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after revoke A failed: " + message)
  }
  match
    store.revoke_project_membership(
      project_id,
      bot_a.id,
      "owner revoke A",
      "owner",
      now,
      client_request_id="cid_p4_revoke_a",
    ) {
    Ok(_) => fail("duplicate revocation filed another Decision")
    Err(_) => ()
  }
  let seq_after_duplicate = match store.last_seq() {
    Ok(value) => value
    Err(message) => fail("last_seq after duplicate revoke failed: " + message)
  }
  assert_eq(seq_after_duplicate, seq_after_revoke)
  let pending = match store.list_decisions(@contracts.DECISION_STATUS_PENDING, "") {
    Ok(value) => value
    Err(message) => fail("list_decisions failed: " + message)
  }
  assert_eq(pending.length(), 1)

  // Revoking the remaining Bot leaves an owner-blocked Chat with all
  // participants removed and both sessions ended.
  let outcome_b = match
    store.revoke_project_membership(
      project_id,
      bot_b.id,
      "owner revoke B",
      "owner",
      now,
      client_request_id="cid_p4_revoke_b",
    ) {
    Ok(value) => value
    Err(message) => fail("revoke membership B failed: " + message)
  }
  assert_eq(outcome_b.ended_sessions.length(), 1)
  assert_eq(outcome_b.ended_sessions[0].id, session_b.id)
  assert_eq(outcome_b.decisions.length(), 1)
  assert_eq(outcome_b.decisions[0].bot_id, bot_b.id)
  let participants_after_b = match store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => fail("list participants after revocation B failed: " + message)
  }
  assert_eq(participants_after_b.length(), 2)
  let mut all_removed = true
  for participant in participants_after_b {
    if participant.state != @contracts.PARTICIPANT_STATE_REMOVED {
      all_removed = false
    }
  }
  assert_true(all_removed)
  match store.reconcile_bots_projection() {
    Ok(_) => ()
    Err(message) => fail("reconcile_bots_projection failed: " + message)
  }
  let replayed_participants = match store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => fail("replayed participants failed: " + message)
  }
  assert_eq(replayed_participants.length(), 2)
  let replayed_sessions = match store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => fail("replayed sessions failed: " + message)
  }
  assert_eq(replayed_sessions.length(), 2)
  for session in replayed_sessions {
    assert_eq(session.state, @contracts.AGENT_SESSION_STATE_ENDED)
    assert_eq(
      session.end_reason,
      @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
    )
  }
  match
    store.start_chat_agent_session(
      bots_test_session(chat_after, agent_b, now),
      "owner",
      now,
    ) {
    Ok(_) => fail("owner-blocked Chat accepted a new session")
    Err(message) => assert_true(message.contains("not an active Chat participant"))
  }
  store.close()
}

///|
test "ADR-0024 session projection backfills bot_id and uses per-Bot uniqueness index" {
  let path = "/tmp/monexus-bots-p4-migration-test.sqlite"
  bots_test_reset_file(path) catch {
    error => fail("cannot reset migration database: " + error.to_string())
  }
  let store = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("cannot open store: " + message)
  }
  let now = "2026-12-20T06:00:00Z"
  let (bot, agent, chat) = bots_test_seed(store, now)
  match store.start_chat_agent_session(bots_test_session(chat, agent, now), "owner", now) {
    Ok(_) => ()
    Err(message) => fail("start_chat_agent_session failed: " + message)
  }
  store.close()
  // Simulate a pre-P4 canonical row whose bot_id projection is empty and an
  // older database without the new per-Bot partial unique index.
  let conn = @sqlite3.Connection::open(path) catch {
    error => fail("cannot reopen raw database: " + bots_test_sqlite_text(error))
  }
  try {
    let update = conn.prepare(
      "UPDATE agent_sessions SET bot_id='' WHERE record_kind='chat_agent_session'",
    )
    let _ = update.step()
    update.finalize()
    let drop_index = conn.prepare(
      "DROP INDEX IF EXISTS agent_sessions_active_chat_bot_idx",
    )
    let _ = drop_index.step()
    drop_index.finalize()
  } catch {
    error => {
      conn.close() catch { _ => () }
      fail("migration setup failed: " + bots_test_sqlite_text(error))
    }
  }
  conn.close() catch { _ => () }
  let migrated = match MachineStore::open(path) {
    Ok(value) => value
    Err(message) => fail("pre-P4 migration failed: " + message)
  }
  match migrated.schema_version() {
    Ok(Some(value)) => assert_eq(value, @machines.SCHEMA_VERSION)
    _ => fail("migration did not stamp the current schema version")
  }
  try {
    let stmt = migrated.conn.prepare(
      "SELECT bot_id FROM agent_sessions " +
      "WHERE record_kind='chat_agent_session' LIMIT 1",
    )
    assert_true(stmt.step())
    let projected_bot_id : String = stmt.column(index=0)
    assert_eq(projected_bot_id, bot.id)
    stmt.finalize()
    let index_stmt = migrated.conn.prepare(
      "SELECT sql FROM sqlite_master WHERE type='index' " +
      "AND name='agent_sessions_active_chat_bot_idx'",
    )
    assert_true(index_stmt.step())
    let index_sql : String = index_stmt.column(index=0)
    assert_true(index_sql.contains("chat_id,bot_id"))
    assert_true(index_sql.contains("starting"))
    assert_true(index_sql.contains("active"))
    assert_true(index_sql.contains("waiting"))
    assert_true(index_sql.contains("ending"))
    index_stmt.finalize()
    let old_index = migrated.conn.prepare(
      "SELECT 1 FROM sqlite_master WHERE type='index' " +
      "AND name='agent_sessions_active_chat_idx'",
    )
    assert_false(old_index.step())
    old_index.finalize()
  } catch {
    error => {
      migrated.close()
      fail("migration assertion failed: " + bots_test_sqlite_text(error))
    }
  }
  migrated.close()
}

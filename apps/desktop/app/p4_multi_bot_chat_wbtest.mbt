///|
/// Desktop verification for ADR-0024 §6: multi-Bot Chat recipient selector,
/// participant session labels, explicit recipient send, no-session start hint,
/// transcript Bot labels and the add_participant Decision target picker.

///|
fn mb_bot(id : String, name : String) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id~,
    org_id="org_1",
    name~,
    created_at="2026-01-01T00:00:00Z",
    software_allowlist=["claude-code"],
  )
}

///|
fn mb_agent(
  id : String,
  bot_id : String,
  name : String,
) -> @contracts.AgentRecord {
  let binding = @contracts.RuntimeBinding::new(
    software_id="claude-code",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="",
    args=[],
    model_profile="",
    hash="sha256:test",
  )
  @contracts.AgentRecord::new(
    id~,
    org_id="org_1",
    bot_id~,
    name~,
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
fn mb_workspace(
  id : String,
  name : String,
) -> @contracts.WorkspaceRecord {
  {
    id,
    machine_id: "",
    kind: @contracts.WORKSPACE_KIND_LOCAL,
    root: "/tmp/" + name,
    name,
    git_root: "/tmp/" + name,
    is_git: true,
    state: @contracts.WORKSPACE_STATE_AVAILABLE,
    created_at: "2026-01-01T00:00:00Z",
    updated_at: "2026-01-01T00:00:00Z",
  }
}

///|
fn mb_project(id : String, name : String) -> @contracts.ProjectRecord {
  @contracts.ProjectRecord::new(
    id~,
    name~,
    repo_url="",
    default_branch="main",
    verify=[],
    created_at="2026-01-01T00:00:00Z",
  )
}

///|
fn mb_membership(
  project_id : String,
  bot_id : String,
  state : String,
) -> @contracts.ProjectMembership {
  @contracts.ProjectMembership::new(
    project_id~,
    bot_id~,
    added_at="2026-01-01T00:00:00Z",
    access=[],
    state~,
  )
}

///|
fn mb_session(
  id : String,
  chat_id : String,
  agent_id : String,
  workspace_id : String,
  state : String,
) -> @contracts.AgentSession {
  @contracts.AgentSession::new(
    id~,
    chat_id~,
    agent_id~,
    permission_snapshot_hash="sha256:test",
    started_at="2026-01-02T00:00:00Z",
    project_id="prj_multi",
    workspace_id~,
    state~,
    worktree_id="",
  )
}

///|
fn mb_participant(
  chat_id : String,
  bot_id : String,
  state : String,
) -> @contracts.ChatParticipant {
  @contracts.ChatParticipant::new(
    chat_id~,
    bot_id~,
    added_at="2026-01-01T00:00:00Z",
    state~,
  )
}

///|
fn mb_message(
  id : String,
  role : String,
  body : String,
  chat_id~ : String = "chat_multi",
  recipient_bot_id~ : String = "",
  agent_session_id~ : String = "",
) -> @contracts.ChatMessage {
  @contracts.ChatMessage::new(
    id~,
    chat_id~,
    role~,
    body_ref="",
    digest="",
    created_at="2026-01-02T00:00:00Z",
    body~,
    recipient_bot_id~,
    agent_session_id~,
  )
}

///|
fn mb_message_by_id(
  messages : Array[@contracts.ChatMessage],
  id : String,
) -> @contracts.ChatMessage? {
  for message in messages {
    if message.id == id {
      return Some(message)
    }
  }
  None
}

///|
/// A complete two-Bot Chat model opened on participant A (Ada). `b_state`
/// and `b_has_session` shape participant B's AgentSession; a removed B keeps
/// its ended session as readable history.
fn mb_multi_fixture(
  b_state~ : String = @contracts.AGENT_SESSION_STATE_WAITING,
  b_has_session~ : Bool = true,
  b_participant_state~ : String = @contracts.PARTICIPANT_STATE_ACTIVE,
  b_end_reason~ : String = "",
) -> Model {
  let bot_a = mb_bot("bot_a", "Ada")
  let bot_b = mb_bot("bot_b", "Bo")
  let project = mb_project("prj_multi", "Sync")
  let workspace = mb_workspace("ws_1", "demo")
  let agent_a = mb_agent("agent_a", "bot_a", "Ada · coding")
  let agent_b = mb_agent("agent_b", "bot_b", "Bo · coding")
  let participant_a = mb_participant(
    "chat_multi",
    bot_a.id,
    @contracts.PARTICIPANT_STATE_ACTIVE,
  )
  let participant_b = mb_participant(
    "chat_multi",
    bot_b.id,
    b_participant_state,
  )
  let session_a = mb_session(
    "asn_chat_multi_a",
    "chat_multi",
    agent_a.id,
    workspace.id,
    @contracts.AGENT_SESSION_STATE_ACTIVE,
  )
  let session_b : @contracts.AgentSession? = if b_has_session {
    let record = mb_session(
      "asn_chat_multi_b",
      "chat_multi",
      agent_b.id,
      workspace.id,
      b_state,
    )
    if b_end_reason != "" {
      Some({
        ..record,
        ended_at: "2026-01-02T00:10:00Z",
        end_reason: b_end_reason,
      })
    } else {
      Some(record)
    }
  } else {
    None
  }
  let b_active_session : @contracts.AgentSession? = if b_has_session &&
    b_participant_state == @contracts.PARTICIPANT_STATE_ACTIVE &&
    chat_session_active(b_state) {
    session_b
  } else {
    None
  }
  let state_a = @contracts.ChatParticipantState::new(
    participant=participant_a,
    active_agent_session=Some(session_a),
    latest_agent_session=Some(session_a),
    agent=Some(agent_a),
  )
  let state_b = @contracts.ChatParticipantState::new(
    participant=participant_b,
    active_agent_session=b_active_session,
    latest_agent_session=session_b,
    agent=Some(agent_b),
  )
  let b_nonterminal = b_has_session &&
    b_participant_state == @contracts.PARTICIPANT_STATE_ACTIVE &&
    chat_session_active(b_state)
  let legacy_active : @contracts.AgentSession? = if b_nonterminal {
    None
  } else {
    Some(session_a)
  }
  let legacy_latest : @contracts.AgentSession? = if b_nonterminal {
    session_b
  } else if b_has_session {
    session_b
  } else {
    Some(session_a)
  }
  let legacy_agent = if b_nonterminal {
    Some(agent_b)
  } else {
    Some(agent_a)
  }
  let chat = {
    ..@contracts.ChatRecord::new(
      id="chat_multi",
      org_id="org_1",
      title="Multi-Bot release sync",
      created_at="2026-01-01T00:00:00Z",
      project_id="prj_multi",
    ),
    updated_at: "2026-01-02T00:06:00Z",
  }
  let detail = @contracts.ChatDetail::new(
    chat~,
    participants=[participant_a, participant_b],
    active_agent_session=legacy_active,
    agent=legacy_agent,
    latest_agent_session=legacy_latest,
    participant_states=[state_a, state_b],
  )
  let messages : Array[@contracts.ChatMessage] = [
    mb_message(
      "msg_user_a",
      @contracts.CHAT_MESSAGE_ROLE_USER,
      "Ship it to Ada",
      recipient_bot_id=bot_a.id,
    ),
    mb_message(
      "msg_assistant_a",
      @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
      "Ada replied",
      agent_session_id=session_a.id,
    ),
    mb_message(
      "msg_user_b",
      @contracts.CHAT_MESSAGE_ROLE_USER,
      "Check packaging with Bo",
      recipient_bot_id=bot_b.id,
    ),
  ]
  if b_has_session {
    messages.push(
      mb_message(
        "msg_assistant_b",
        @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
        "Bo replied",
        agent_session_id="asn_chat_multi_b",
      ),
    )
  }
  let membership_b_state = if b_participant_state ==
    @contracts.PARTICIPANT_STATE_REMOVED &&
    b_end_reason == @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED {
    @contracts.MEMBERSHIP_STATE_REMOVED
  } else {
    @contracts.MEMBERSHIP_STATE_ACTIVE
  }
  let model = update(Model::new(), SelectPage(Workroom))
  let model = update(model, ProjectCatalogLoaded([project]))
  let model = update(model, ProjectWorkspaces([workspace]))
  let model = update(
    model,
    ProjectMembershipsLoaded([
      mb_membership("prj_multi", bot_a.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
      mb_membership("prj_multi", bot_b.id, membership_b_state),
    ]),
  )
  let model = update(model, BotsLoaded([bot_a, bot_b]))
  let model = update(model, ChatsLoaded([detail]))
  let model = update(model, ChatOpened(detail))
  let model = update(
    model,
    BotAgentsLoaded("bot_a", [
      mb_agent("agent_a", "bot_a", "Ada · coding"),
      mb_agent("agent_a_review", "bot_a", "Ada · review"),
    ]),
  )
  let model = update(model, AgentWorkspaceSelect(workspace.id))
  update(
    model,
    ChatMessagesLoaded("chat_multi", messages, false, ChatPageLatest),
  )
}

///|
fn mb_select_b(model : Model) -> Model {
  let selected = update(model, SelectChatRecipient("bot_b"))
  update(
    selected,
    BotAgentsLoaded("bot_b", [
      mb_agent("agent_b", "bot_b", "Bo · coding"),
      mb_agent("agent_b_review", "bot_b", "Bo · review"),
    ]),
  )
}

///|
/// Legacy single-participant Chat payload: no `participant_states`, only the
/// old `active_agent_session`/`agent` fields. The desktop must keep its
/// selector hidden and its default send unchanged.
fn mb_single_fixture() -> Model {
  let bot = mb_bot("bot_a", "Ada")
  let agent = mb_agent("agent_1", "bot_a", "Ada · coding")
  let workspace = mb_workspace("ws_1", "demo")
  let project = mb_project("prj_single", "Sync")
  let participant = mb_participant(
    "chat_single",
    bot.id,
    @contracts.PARTICIPANT_STATE_ACTIVE,
  )
  let session = @contracts.AgentSession::new(
    id="asn_chat_single",
    chat_id="chat_single",
    agent_id=agent.id,
    permission_snapshot_hash="sha256:test",
    started_at="2026-01-02T00:00:00Z",
    project_id="prj_single",
    workspace_id=workspace.id,
    state=@contracts.AGENT_SESSION_STATE_ACTIVE,
    worktree_id="",
  )
  let chat = {
    ..@contracts.ChatRecord::new(
      id="chat_single",
      org_id="org_1",
      title="Single-Bot release",
      created_at="2026-01-01T00:00:00Z",
      project_id="prj_single",
    ),
    updated_at: "2026-01-02T00:06:00Z",
  }
  let detail = @contracts.ChatDetail::new(
    chat~,
    participants=[participant],
    active_agent_session=Some(session),
    agent=Some(agent),
  )
  let model = update(Model::new(), SelectPage(Workroom))
  let model = update(model, ProjectCatalogLoaded([project]))
  let model = update(model, ProjectWorkspaces([workspace]))
  let model = update(
    model,
    ProjectMembershipsLoaded([
      mb_membership("prj_single", bot.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
    ]),
  )
  let model = update(model, BotsLoaded([bot]))
  let model = update(model, ChatsLoaded([detail]))
  let model = update(model, ChatOpened(detail))
  let model = update(model, BotAgentsLoaded("bot_a", [agent]))
  update(
    model,
    ChatMessagesLoaded(
      "chat_single",
      [
        mb_message(
          "msg_legacy_user",
          @contracts.CHAT_MESSAGE_ROLE_USER,
          "Legacy single-Bot prompt",
          chat_id="chat_single",
        ),
        mb_message(
          "msg_legacy_assistant",
          @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
          "Legacy reply",
          chat_id="chat_single",
        ),
      ],
      false,
      ChatPageLatest,
    ),
  )
}

///|
/// Host restart shape after Builder's membership was revoked: both sessions
/// are terminal, Builder's participant is removed, and the legacy newest
/// session/Agent fields still point at Builder while Ada remains the Chat's
/// active participant. The desktop must derive its summary from
/// `participant_states` instead of attributing Ada's Chat to Builder's Agent.
fn mb_restarted_revoked_model() -> Model {
  let removed = mb_multi_fixture(
    b_participant_state=@contracts.PARTICIPANT_STATE_REMOVED,
    b_state=@contracts.AGENT_SESSION_STATE_ENDED,
    b_end_reason=@contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  let detail = match chat_detail_by_id(removed.chat_details, "chat_multi") {
    Some(value) => value
    None => abort("restarted fixture lost its Chat detail")
  }
  let session_a = match detail.participant_states[0].latest_agent_session {
    Some(session) => session
    None => abort("restarted fixture lost participant A's session")
  }
  let ended_a = {
    ..session_a,
    state: @contracts.AGENT_SESSION_STATE_ENDED,
    end_reason: @contracts.AGENT_SESSION_END_REASON_HOST_RESTARTED,
    ended_at: "2026-01-02T00:20:00Z",
  }
  let state_a = @contracts.ChatParticipantState::new(
    participant=detail.participants[0],
    active_agent_session=None,
    latest_agent_session=Some(ended_a),
    agent=detail.participant_states[0].agent,
  )
  let state_b = detail.participant_states[1]
  let agent_b = match state_b.agent {
    Some(agent) => agent
    None => abort("restarted fixture lost participant B's Agent")
  }
  let session_b = match state_b.latest_agent_session {
    Some(session) => session
    None => abort("restarted fixture lost participant B's session")
  }
  let restarted = @contracts.ChatDetail::new(
    chat=detail.chat,
    participants=detail.participants,
    active_agent_session=None,
    agent=Some(agent_b),
    latest_agent_session=Some(session_b),
    participant_states=[state_a, state_b],
  )
  let model = update(removed, ChatsLoaded([restarted]))
  update(model, ChatOpened(restarted))
}

///|
/// Revoked Builder's pending Decision on the two-Bot Chat. The Chat's primary
/// active participant is Ada, while the Decision belongs to removed Builder.
fn mb_revoked_decision_model() -> (Model, @contracts.DecisionRecord) {
  let removed = mb_multi_fixture(
    b_participant_state=@contracts.PARTICIPANT_STATE_REMOVED,
    b_state=@contracts.AGENT_SESSION_STATE_ENDED,
    b_end_reason=@contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  let detail = match chat_detail_by_id(removed.chat_details, "chat_multi") {
    Some(value) => value
    None => abort("revoked Decision fixture lost its Chat detail")
  }
  let bot_b = match bot_by_id(removed.bots, "bot_b") {
    Some(value) => value
    None => abort("revoked Decision fixture lost Builder")
  }
  let agent_b = match detail.participant_states[1].agent {
    Some(agent) => agent
    None => abort("revoked Decision fixture lost Builder's Agent")
  }
  let session_b = match detail.participant_states[1].latest_agent_session {
    Some(session) => session
    None => abort("revoked Decision fixture lost Builder's revoked session")
  }
  let project = mb_project("prj_multi", "Sync")
  let decision = @contracts.project_access_revoked_decision(
    project,
    bot_b,
    detail.chat,
    session_b.id,
    agent_b.id,
    "owner",
    "removed from project",
    "dec_mb_revoke",
    "2026-01-03T00:00:00Z",
  )
  let model = {
    ..removed,
    page: Today,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  (model, decision)
}

///|
test "multi-Bot Chat projection follows participant states rather than legacy Agent fields" {
  let waiting = mb_multi_fixture()
  let projection = match chat_by_id(waiting.chats, "chat_multi") {
    Some(chat) => chat
    None => fail("multi-Bot fixture lost its Chat projection")
  }
  // Bo is the participant waiting for the owner, so the Chat summary names Bo
  // with Bo's session instead of mixing Ada's bot_id with legacy newest fields.
  assert_eq(projection.bot_id, "bot_b")
  assert_eq(projection.agent_name, "Bo · coding")
  assert_eq(projection.agent_session_id, "asn_chat_multi_b")
  assert_eq(projection.agent_state, @contracts.AGENT_SESSION_STATE_WAITING)
  assert_eq(projection.participants.length(), 2)
  let running = work_items_in_group(work_items_for(waiting, "", []), Running)
  assert_eq(running.length(), 1)
  assert_eq(running[0].bot_id, "bot_b")
  assert_eq(running[0].agent_session_id, "asn_chat_multi_b")
  // The waiting row keeps its owner-reply hint, but the Bot prefix now follows
  // the primary participant instead of the legacy newest Agent.
  assert_eq(
    work_row_detail(waiting, running[0], true),
    "Bo · The Bot asked something and is waiting for your reply.",
  )

  // Both participants have live sessions: the first live participant owns the
  // summary even when legacy newest fields name Bo.
  let both_active = mb_multi_fixture(
    b_state=@contracts.AGENT_SESSION_STATE_ACTIVE,
  )
  let both_projection = match chat_by_id(both_active.chats, "chat_multi") {
    Some(chat) => chat
    None => fail("two-active fixture lost its Chat projection")
  }
  assert_eq(both_projection.bot_id, "bot_a")
  assert_eq(both_projection.agent_name, "Ada · coding")
  assert_eq(both_projection.agent_session_id, "asn_chat_multi_a")
  assert_eq(both_projection.agent_state, @contracts.AGENT_SESSION_STATE_ACTIVE)

  // A recipient with no session does not steal the summary from Ada's live
  // session.
  let no_session = mb_multi_fixture(b_has_session=false)
  let no_session_projection = match chat_by_id(no_session.chats, "chat_multi") {
    Some(chat) => chat
    None => fail("no-session fixture lost its Chat projection")
  }
  assert_eq(no_session_projection.bot_id, "bot_a")
  assert_eq(no_session_projection.agent_name, "Ada · coding")
  assert_eq(no_session_projection.agent_session_id, "asn_chat_multi_a")
  assert_eq(
    no_session_projection.agent_state,
    @contracts.AGENT_SESSION_STATE_ACTIVE,
  )
}

///|
test "multi-Bot Chat projection after restart keeps active participant ownership and links" {
  let model = mb_restarted_revoked_model()
  let projection = match chat_by_id(model.chats, "chat_multi") {
    Some(chat) => chat
    None => fail("restarted fixture lost its Chat projection")
  }
  assert_eq(projection.bot_id, "bot_a")
  assert_eq(projection.agent_name, "Ada · coding")
  assert_eq(projection.agent_session_id, "asn_chat_multi_a")
  assert_eq(projection.agent_state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(projection.participants.length(), 1)
  assert_eq(projection.participants[0], "bot_a")

  let items = work_items_for(model, "", [])
  let closed = work_items_in_group(items, Closed)
  assert_eq(closed.length(), 1)
  assert_eq(closed[0].bot_id, "bot_a")
  assert_eq(closed[0].agent_session_id, "asn_chat_multi_a")
  assert_eq(work_row_detail(model, closed[0], true), "Ada · coding")
  assert_eq(work_items_in_group(items, Running).length(), 0)

  assert_eq(
    chat_session_state_for(model, "asn_chat_multi_b"),
    @contracts.AGENT_SESSION_STATE_ENDED,
  )
  assert_eq(
    chat_session_state_for(model, "asn_chat_multi_a"),
    @contracts.AGENT_SESSION_STATE_ENDED,
  )
  match chat_for_session(model, "asn_chat_multi_b") {
    Some(chat) => assert_eq(chat.id, "chat_multi")
    None => fail("Chat link lost Builder's revoked session after restart")
  }
  assert_eq(chat_link_session(model, "chat_multi", ""), "asn_chat_multi_a")
  let identity = match active_chat_identity(model) {
    Some(chat) => chat
    None => fail("restarted fixture lost its active Chat identity")
  }
  assert_eq(identity.agent_session_id, "asn_chat_multi_a")
  assert_eq(identity.agent_name, "Ada · coding")
  assert_eq(
    workroom_executor_label(model, active_chat_identity(model)),
    "Ada · coding · claude-code",
  )
}

///|
test "revoked participant Decision owns its Bot Needs-you row and agent label" {
  let (model, decision) = mb_revoked_decision_model()
  assert_eq(decision_agent_name(model, decision), Some("Bo · coding"))
  let lines = decision_scope_lines(model, decision)
  assert_eq(lines[0], "Project · Sync · Bot · Bo")
  assert_true(lines[1].contains("AgentSession · asn_chat_multi_b"))
  assert_true(lines[1].contains("Ended"))
  assert_true(lines[1].contains("Risk · "))
  let meta = decision_sheet_meta(model, decision)
  assert_true(meta.contains("agent Bo · coding"))
  assert_false(meta.contains("Ada · coding"))

  let all = work_items_for(model, "", [])
  let needs = work_items_in_group(all, NeedsYou)
  assert_eq(needs.length(), 1)
  assert_eq(needs[0].bot_id, "bot_b")
  assert_eq(needs[0].chat_id, "chat_multi")
  assert_eq(needs[0].agent_session_id, "asn_chat_multi_b")
  assert_eq(
    work_row_detail(model, needs[0], true),
    "Bo · Multi-Bot release sync",
  )
  assert_eq(work_items_in_group(all, Running).length(), 0)
  assert_eq(work_items_in_group(all, Closed).length(), 0)

  // Builder's home owns the pending Decision; Ada's home still lists her live
  // Chat session because the Decision belongs to Builder's scope.
  let for_b = work_items_for(model, "bot_b", [])
  assert_eq(work_items_in_group(for_b, NeedsYou).length(), 1)
  assert_eq(work_items_in_group(for_b, Running).length(), 0)
  let for_a = work_items_for(model, "bot_a", [])
  assert_eq(work_items_in_group(for_a, NeedsYou).length(), 0)
  let running_a = work_items_in_group(for_a, Running)
  assert_eq(running_a.length(), 1)
  assert_eq(running_a[0].bot_id, "bot_a")
}

///|
test "recipient without a session uses its sole loaded Agent to start and as executor" {
  let base = mb_select_b(mb_multi_fixture(b_has_session=false))
  let detail = match chat_detail_by_id(base.chat_details, "chat_multi") {
    Some(value) => value
    None => fail("host-shaped no-session fixture lost its Chat detail")
  }
  // Host payload for a participant that never started a session: no active or
  // latest session and no bound Agent on the participant state.
  let state_b = @contracts.ChatParticipantState::new(
    participant=detail.participant_states[1].participant,
    active_agent_session=None,
    latest_agent_session=None,
    agent=None,
  )
  let host_detail = @contracts.ChatDetail::new(
    chat=detail.chat,
    participants=detail.participants,
    active_agent_session=detail.active_agent_session,
    agent=detail.agent,
    latest_agent_session=detail.latest_agent_session,
    participant_states=[detail.participant_states[0], state_b],
  )
  let model = update(base, ChatsLoaded([host_detail]))
  let model = update(model, ChatOpened(host_detail))
  let sole = mb_agent("agent_b", "bot_b", "Bo · coding")
  let model = update(model, BotAgentsLoaded("bot_b", [sole]))
  assert_eq(selected_chat_recipient_bot(model), "bot_b")
  assert_true(selected_chat_recipient_needs_start(model))
  assert_eq(composer_agent_id(model), "agent_b")
  assert_eq(
    workroom_executor_label(model, active_chat_identity(model)),
    "Bo · coding · claude-code",
  )
  let (_, commands) = update_full(model, ChatStartSession)
  assert_eq(commands.length(), 1)
  match commands[0] {
    ChatAgentSessionStart(chat_id, agent_id, workspace_id, worktree_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(agent_id, "agent_b")
      assert_eq(workspace_id, "ws_1")
      assert_eq(worktree_id, "")
    }
    _ => fail("expected Start session to bind recipient B's sole loaded Agent")
  }

  // With more than one runnable Agent the desktop still requires an explicit
  // choice instead of guessing, and the rail does not borrow Bot A's Agent.
  let multiple = update(
    model,
    BotAgentsLoaded("bot_b", [
      sole,
      mb_agent("agent_b_review", "bot_b", "Bo · review"),
    ]),
  )
  assert_eq(composer_agent_id(multiple), "")
  assert_eq(
    workroom_executor_label(multiple, active_chat_identity(multiple)),
    "No Agent bound",
  )
}

///|
test "multi-Bot Chat shows the recipient selector and sends to the selected recipient" {
  let model = mb_multi_fixture()
  assert_true(selected_chat_multi_active(model))
  assert_eq(selected_chat_recipient_bot(model), "bot_a")
  assert_eq(selected_chat_active_participant_count(model), 2)
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Recipient"))
  assert_true(harness.has_text("Ada"))
  assert_true(wb_has_contains(harness, "Active · Session active"))
  assert_true(wb_has_contains(harness, "Active · Waiting"))
  assert_true(harness.has_text("started the work to Ada"))
  assert_true(harness.has_text("started the work to Bo"))
  assert_eq(workroom_recipient_items(model).length(), 2)

  let drafted_a = update(model, AgentInputDraft("hello Ada"))
  let (sent_a, commands_a) = update_full(drafted_a, ComposerSend)
  assert_eq(commands_a.length(), 1)
  match commands_a[0] {
    ChatSend(chat_id, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(text, "hello Ada")
      assert_eq(recipient_bot_id, "bot_a")
    }
    _ => fail("expected chat.send addressed to participant A")
  }
  assert_eq(sent_a.agent.input, "")

  let model_b = mb_select_b(model)
  assert_eq(selected_chat_recipient_bot(model_b), "bot_b")
  assert_eq(
    model_b.chat_session_state,
    @contracts.AGENT_SESSION_STATE_WAITING,
  )
  assert_eq(composer_agent_id(model_b), "agent_b")
  let harness_b = work_test_harness(model_b)
  assert_true(harness_b.has_text("Bo"))
  let drafted_b = update(model_b, AgentInputDraft("hello Bo"))
  let (_, commands_b) = update_full(drafted_b, ComposerSend)
  assert_eq(commands_b.length(), 1)
  match commands_b[0] {
    ChatSend(chat_id, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(text, "hello Bo")
      assert_eq(recipient_bot_id, "bot_b")
    }
    _ => fail("expected chat.send addressed to participant B")
  }
}

///|
test "single-Bot Chat hides the recipient selector and keeps the legacy default send" {
  let model = mb_single_fixture()
  assert_false(selected_chat_multi_active(model))
  assert_eq(selected_chat_active_participant_count(model), 1)
  assert_eq(selected_chat_recipient_bot(model), "bot_a")
  assert_eq(chat_participant_states(model.chat_details[0]).length(), 1)
  let harness = work_test_harness(model)
  assert_false(harness.has_text("Recipient"))
  assert_false(harness.has_text("接收 Bot"))
  assert_true(wb_has_contains(harness, "Active · Session active"))
  assert_true(harness.has_text("started the work"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_false(zh_harness.has_text("接收 Bot"))
  assert_true(wb_has_contains(zh_harness, "活跃 · 会话活跃"))
  assert_true(zh_harness.has_text("发起工作"))
  let drafted = update(model, AgentInputDraft("legacy prompt"))
  let (_, commands) = update_full(drafted, ComposerSend)
  assert_eq(commands.length(), 1)
  match commands[0] {
    ChatSend(chat_id, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_single")
      assert_eq(text, "legacy prompt")
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected the legacy chat.send without recipient_bot_id")
  }
}

///|
test "multi-Bot recipient without an active session hints start and never auto-sends" {
  let base = mb_multi_fixture(b_has_session=false)
  let model = mb_select_b(base)
  assert_eq(selected_chat_recipient_bot(model), "bot_b")
  assert_eq(model.chat_session_state, "")
  assert_true(selected_chat_recipient_needs_start(model))
  assert_eq(composer_agent_id(model), "agent_b")
  let harness = work_test_harness(model)
  assert_true(wb_has_contains(harness, recipient_start_session_hint(English)))
  assert_true(harness.has_text("Start session"))
  assert_true(harness.has_text("Start recipient session"))
  assert_false(harness.has_text("Start Agent session"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(wb_has_contains(zh_harness, recipient_start_session_hint(Chinese)))
  assert_true(zh_harness.has_text("启动会话"))
  assert_true(zh_harness.has_text("启动接收者会话"))

  let drafted = update(model, AgentInputDraft("reply before start"))
  let (blocked, commands) = update_full(drafted, ComposerSend)
  assert_eq(commands.length(), 0)
  assert_eq(blocked.agent.input, "reply before start")
  assert_eq(blocked.chat_notice, recipient_start_session_hint(English))
  assert_eq(blocked.chat_error, "")

  let (_, start_commands) = update_full(model, ChatStartSession)
  assert_eq(start_commands.length(), 1)
  match start_commands[0] {
    ChatAgentSessionStart(chat_id, agent_id, workspace_id, worktree_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(agent_id, "agent_b")
      assert_eq(workspace_id, "ws_1")
      assert_eq(worktree_id, "")
    }
    _ => fail("expected Start session to bind recipient B's Agent")
  }
  let chosen = update(model, ComposerAgent("agent_b_review"))
  assert_eq(chosen.chat_agent_choice, "agent_b_review")
  assert_true(chosen.chat_notice.contains("Agent chosen for the next session"))
  let (_, chosen_start) = update_full(chosen, ChatStartSession)
  assert_eq(chosen_start.length(), 1)
  match chosen_start[0] {
    ChatAgentSessionStart(chat_id, agent_id, workspace_id, _) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(agent_id, "agent_b_review")
      assert_eq(workspace_id, "ws_1")
    }
    _ => fail("expected Start session to bind the chosen recipient Agent")
  }
}

///|
test "SelectChatRecipient rejects removed participants and loads the recipient's session" {
  let base = mb_multi_fixture()
  let stale = {
    ..base,
    chat_agent_choice: "agent_a_review",
  }
  let (switched, commands) = update_full(stale, SelectChatRecipient("bot_b"))
  assert_eq(switched.selected_bot, "bot_b")
  assert_eq(switched.chat_recipient_bot, "bot_b")
  assert_eq(switched.chat_agent_choice, "")
  assert_eq(
    switched.chat_session_state,
    @contracts.AGENT_SESSION_STATE_WAITING,
  )
  assert_eq(switched.chat_workspace_id, "ws_1")
  let mut got_agent_list = false
  let mut got_read = false
  let mut got_worktrees = false
  let mut got_git = false
  for command in commands {
    match command {
      BotAgentList(bot_id) => if bot_id == "bot_b" { got_agent_list = true }
      ChatRead(chat_id, session_id, cursor, routine) => {
        assert_eq(chat_id, "chat_multi")
        assert_eq(session_id, "asn_chat_multi_b")
        assert_eq(cursor, 0L)
        assert_false(routine)
        got_read = true
      }
      ProjectListWorktrees(workspace_id) =>
        if workspace_id == "ws_1" { got_worktrees = true }
      ChatGitStatus(workspace_id, worktree_id) => {
        assert_eq(workspace_id, "ws_1")
        assert_eq(worktree_id, "")
        got_git = true
      }
      ChatGitDiff(_, _, _) => got_git = true
      _ => ()
    }
  }
  assert_true(got_agent_list)
  assert_true(got_read)
  assert_true(got_worktrees)
  assert_true(got_git)

  let removed = mb_multi_fixture(
    b_participant_state=@contracts.PARTICIPANT_STATE_REMOVED,
    b_state=@contracts.AGENT_SESSION_STATE_ENDED,
    b_end_reason=@contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  let (kept, rejected) = update_full(removed, SelectChatRecipient("bot_b"))
  assert_eq(kept.selected_bot, "bot_a")
  assert_eq(selected_chat_recipient_bot(kept), "bot_a")
  assert_eq(rejected.length(), 0)
  assert_true(kept.chat_error.contains("not an active participant"))
  // Removing B leaves A as the sole active participant: the selector hides and
  // the Chat keeps working with the legacy default send.
  assert_false(selected_chat_multi_active(kept))
  assert_false(work_test_harness(kept).has_text("Recipient"))
  assert_true(wb_has_contains(work_test_harness(kept), "Removed · Project access revoked"))
  assert_true(wb_has_contains(work_test_harness(kept), "Active · Session active"))
  let drafted = update(kept, AgentInputDraft("keep going with Ada"))
  let (_, send_commands) = update_full(drafted, ComposerSend)
  assert_eq(send_commands.length(), 1)
  match send_commands[0] {
    ChatSend(chat_id, _, recipient_bot_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected the remaining sole participant to use the default send")
  }
}

///|
test "cross-Bot Agent choices are rejected and stale choices never start in another recipient's session" {
  let no_session = mb_select_b(mb_multi_fixture(b_has_session=false))
  let stale_list = update(
    mb_multi_fixture(b_has_session=false),
    SelectChatRecipient("bot_b"),
  )
  let (rejected, commands) = update_full(stale_list, ComposerAgent("agent_a_review"))
  assert_eq(commands.length(), 0)
  assert_eq(rejected.chat_agent_choice, "")
  assert_true(rejected.chat_error.contains("belongs to another Bot"))
  assert_eq(
    composer_agent_id({
      ..no_session,
      chat_agent_choice: "agent_a_review",
    }),
    "",
  )
  let loaded_b = mb_select_b(mb_multi_fixture(b_has_session=false))
  let chosen = update(loaded_b, ComposerAgent("agent_b_review"))
  assert_eq(chosen.chat_agent_choice, "agent_b_review")
  let back = update(chosen, SelectChatRecipient("bot_a"))
  assert_eq(back.chat_recipient_bot, "bot_a")
  assert_eq(back.chat_agent_choice, "")
}

///|
test "participant state labels cover active sessions, missing sessions and removed participants" {
  assert_eq(status_label_in("removed", English), "Removed")
  assert_eq(status_label_in("removed", Chinese), "已移除")
  assert_eq(
    session_end_reason_label_in(
      @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED,
      English,
    ),
    "Participant removed",
  )
  assert_eq(
    session_end_reason_label_in(
      @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED,
      Chinese,
    ),
    "参与者已移除",
  )
  let waiting = mb_multi_fixture()
  let detail = chat_detail_by_id(waiting.chat_details, "chat_multi")
  match detail {
    Some(value) => {
      assert_eq(
        participant_state_display_label(waiting, value.participant_states[0]),
        "Active · Session active",
      )
      assert_eq(
        participant_state_display_label(waiting, value.participant_states[1]),
        "Active · Waiting",
      )
      assert_eq(
        participant_state_display_label(
          update(waiting, SetLanguage(Chinese)),
          value.participant_states[1],
        ),
        "活跃 · 等待中",
      )
    }
    None => fail("multi-Bot fixture lost its Chat detail")
  }
  let no_session = mb_multi_fixture(b_has_session=false)
  match chat_detail_by_id(no_session.chat_details, "chat_multi") {
    Some(value) =>
      assert_eq(
        participant_state_display_label(no_session, value.participant_states[1]),
        "Active · No AgentSession",
      )
    None => fail("no-session fixture lost its Chat detail")
  }
  let participant_removed = mb_multi_fixture(
    b_participant_state=@contracts.PARTICIPANT_STATE_REMOVED,
    b_state=@contracts.AGENT_SESSION_STATE_ENDED,
    b_end_reason=@contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED,
  )
  match chat_detail_by_id(participant_removed.chat_details, "chat_multi") {
    Some(value) => {
      assert_eq(
        participant_state_display_label(
          participant_removed,
          value.participant_states[1],
        ),
        "Removed · Session ended",
      )
      assert_eq(
        participant_state_display_label(
          update(participant_removed, SetLanguage(Chinese)),
          value.participant_states[1],
        ),
        "已移除 · 会话已结束",
      )
    }
    None => fail("participant-removed fixture lost its Chat detail")
  }
  let removed_no_session = mb_multi_fixture(
    b_participant_state=@contracts.PARTICIPANT_STATE_REMOVED,
    b_has_session=false,
  )
  match chat_detail_by_id(removed_no_session.chat_details, "chat_multi") {
    Some(value) =>
      assert_eq(
        participant_state_display_label(
          removed_no_session,
          value.participant_states[1],
        ),
        "Removed · No AgentSession",
      )
    None => fail("removed no-session fixture lost its Chat detail")
  }
  let switched = mb_multi_fixture(
    b_state=@contracts.AGENT_SESSION_STATE_ENDED,
    b_end_reason=@contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
  )
  match chat_detail_by_id(switched.chat_details, "chat_multi") {
    Some(value) =>
      assert_eq(
        participant_state_display_label(switched, value.participant_states[1]),
        "Active · Ended · Agent switched",
      )
    None => fail("agent-switched fixture lost its Chat detail")
  }
}

///|
test "transcript labels resolve owner recipients and assistant Bots by session" {
  let model = mb_multi_fixture()
  let harness = work_test_harness(model)
  assert_true(harness.has_text("started the work to Ada"))
  assert_true(harness.has_text("started the work to Bo"))
  match mb_message_by_id(model.chat_messages, "msg_assistant_a") {
    Some(message) =>
      assert_eq(chat_message_bot_label(model, message, "fallback"), "Ada")
    None => fail("fixture lost assistant message A")
  }
  match mb_message_by_id(model.chat_messages, "msg_assistant_b") {
    Some(message) =>
      assert_eq(chat_message_bot_label(model, message, "fallback"), "Bo")
    None => fail("fixture lost assistant message B")
  }
  let legacy = mb_message(
    "msg_legacy",
    @contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    "Legacy reply without a session id",
  )
  assert_eq(chat_message_bot_label(model, legacy, "Fallback Bot"), "Fallback Bot")
  let legacy_user = mb_message(
    "msg_legacy_user",
    @contracts.CHAT_MESSAGE_ROLE_USER,
    "Legacy prompt without recipient",
  )
  let legacy_model = update(
    model,
    ChatMessagesLoaded("chat_multi", [legacy_user], false, ChatPageLatest),
  )
  let legacy_harness = work_test_harness(legacy_model)
  assert_true(legacy_harness.has_text("started the work"))
  assert_false(legacy_harness.has_text("started the work to "))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("发起工作，发给 Bo"))
  assert_eq(selected_recipient_label(mb_select_b(model), "Ada"), "Bo")
}

///|
test "add_participant Decision offers only authorized active Project members" {
  let (bot_a, detail, decision) = wb_revoked_fixture()
  let bot_b_id = "bot_0123456789ABCDEFGHJKMNPQRS"
  let bot_c_id = "bot_0123456789ABCDEFGHJKMNPQRT"
  let bot_d_id = "bot_0123456789ABCDEFGHJKMNPQRV"
  let bot_e_id = "bot_0123456789ABCDEFGHJKMNPQRW"
  let bot_b = mb_bot(bot_b_id, "Bo")
  let bot_c = mb_bot(bot_c_id, "Cy")
  let bot_d = mb_bot(bot_d_id, "Dee")
  let bot_e = {
    ..mb_bot(bot_e_id, "Eve"),
    state: @contracts.BOT_STATE_SUSPENDED,
  }
  let base = update(Model::new(), SelectPage(Today))
  let base = update(base, ProjectCatalogLoaded([mb_project("prj_1", "Sync")]))
  let base = update(
    base,
    ProjectMembershipsLoaded([
      mb_membership("prj_1", bot_b.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
      mb_membership("prj_1", bot_c.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
      mb_membership("prj_1", bot_d.id, @contracts.MEMBERSHIP_STATE_REMOVED),
      mb_membership("prj_1", bot_e.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
    ]),
  )
  let base = update(base, BotsLoaded([bot_a, bot_b, bot_c, bot_d, bot_e]))
  let base = update(base, ChatsLoaded([detail]))
  let model = {
    ..base,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  let candidates = project_access_target_candidates(model, decision)
  assert_eq(candidates.length(), 2)
  assert_eq(candidates[0], bot_b_id)
  assert_eq(candidates[1], bot_c_id)
  assert_false(candidates.contains("bot_a"))
  assert_false(candidates.contains(bot_d_id))
  assert_false(candidates.contains(bot_e_id))
  assert_true(project_access_target_valid(model, decision, bot_b_id))
  assert_true(project_access_target_valid(model, decision, bot_c_id))
  assert_false(project_access_target_valid(model, decision, "bot_a"))
  assert_false(project_access_target_valid(model, decision, bot_d_id))
  assert_false(project_access_target_valid(model, decision, ""))
  let items = decision_sheet_target_items(model, decision)
  assert_eq(items.length(), 2)
  assert_eq(items[0].label, "Bo")
  assert_eq(items[1].label, "Cy")

  let open = update(model, InboxOpenDecision("dec_revoke"))
  let harness = work_test_harness(open)
  assert_true(harness.has_text("Target Bot"))
  assert_true(harness.has_text("Choose an authorized Bot"))
  assert_true(wb_has_contains(harness, "Choose an authorized target Bot"))
  assert_true(harness.has_text("Add authorized participant"))
  let picker_open = update(open, InboxTargetPicker(true))
  assert_true(picker_open.inbox.target_picker_open)
  let picked = update(picker_open, InboxTargetBot(bot_c_id))
  assert_eq(picked.inbox.target_bot, bot_c_id)
  assert_false(picked.inbox.target_picker_open)
  assert_eq(picked.inbox.message, "")

  let (_, commands) = update_full(picked, InboxAnswer("dec_revoke", "add_participant"))
  assert_eq(commands.length(), 2)
  match commands[0] {
    DecisionRespond(decision_id, option_id, text, actor, target_bot_id) => {
      assert_eq(decision_id, "dec_revoke")
      assert_eq(option_id, "add_participant")
      assert_eq(text, "")
      assert_eq(actor, "owner")
      assert_eq(target_bot_id, bot_c_id)
    }
    _ => fail("expected decision.respond to carry the selected target_bot_id")
  }
  match commands[1] {
    DecisionList("") => ()
    _ => fail("expected the Inbox to refresh after answering")
  }
  let (_, work_commands) = update_full(
    picked,
    WorkAnswer("dec_revoke", "add_participant"),
  )
  assert_eq(work_commands.length(), 2)
  match work_commands[0] {
    DecisionRespond(_, _, _, _, target_bot_id) =>
      assert_eq(target_bot_id, bot_c_id)
    _ => fail("expected the Bot-home answer to carry the selected target")
  }

  let bad = update(picker_open, InboxTargetBot(bot_d_id))
  assert_eq(bad.inbox.target_bot, "")
  assert_false(bad.inbox.target_picker_open)
  assert_true(bad.inbox.message.contains("not an authorized target"))
  let (needs_target, blocked) = update_full(bad, InboxAnswer("dec_revoke", "add_participant"))
  assert_eq(blocked.length(), 0)
  assert_eq(needs_target.inbox.target_bot, "")
  assert_true(needs_target.inbox.target_picker_open)
  assert_true(needs_target.inbox.message.contains("Choose an authorized target Bot"))
}

///|
test "add_participant Decision without candidates disables the option and sends no empty target" {
  let (bot_a, detail, decision) = wb_revoked_fixture(
    state=@contracts.CHAT_STATE_ARCHIVED,
    end_reason=@contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED,
  )
  let bot_b = mb_bot("bot_0123456789ABCDEFGHJKMNPQRS", "Bo")
  let base = update(Model::new(), SelectPage(Today))
  let base = update(base, ProjectCatalogLoaded([mb_project("prj_1", "Sync")]))
  let base = update(
    base,
    ProjectMembershipsLoaded([
      mb_membership("prj_1", bot_b.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
    ]),
  )
  let base = update(base, BotsLoaded([bot_a, bot_b]))
  let base = update(base, ChatsLoaded([detail]))
  let model = {
    ..base,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  assert_eq(project_access_target_candidates(model, decision).length(), 0)
  let open = update(model, InboxOpenDecision("dec_revoke"))
  let harness = work_test_harness(open)
  assert_true(harness.has_text("Target Bot"))
  assert_true(harness.has_text("Add authorized participant"))
  assert_true(wb_has_contains(harness, "No authorized target Bot is available."))
  assert_true(wb_has_contains(harness, "Add an active Project membership for another Bot,"))
  assert_true(wb_has_contains(harness, "archive the Chat, or regrant access."))
  assert_false(wb_has_contains(harness, "Choose an authorized Bot"))
  assert_false(update(open, InboxTargetPicker(true)).inbox.target_picker_open)
  let (blocked, commands) = update_full(open, InboxAnswer("dec_revoke", "add_participant"))
  assert_eq(commands.length(), 0)
  assert_eq(blocked.inbox.target_bot, "")
  assert_false(blocked.inbox.target_picker_open)
  assert_true(blocked.inbox.message.contains("No authorized target Bot is available."))
  let zh = update(open, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("目标 Bot"))
  assert_true(wb_has_contains(zh_harness, "没有可用的授权目标 Bot。"))
  assert_true(wb_has_contains(zh_harness, "请为另一个 Bot 添加有效的项目成员资格、"))
  assert_true(wb_has_contains(zh_harness, "归档对话，或恢复访问权限。"))
  let (zh_blocked, zh_commands) = update_full(zh, WorkAnswer("dec_revoke", "add_participant"))
  assert_eq(zh_commands.length(), 0)
  assert_true(zh_blocked.inbox.message.contains("没有可用的授权目标 Bot"))
}

///|
test "answered routed Decision shows the target Bot label in card and sheet" {
  let (bot_a, detail, decision) = wb_revoked_fixture()
  let bot_b_id = "bot_0123456789ABCDEFGHJKMNPQRS"
  let bot_c_id = "bot_0123456789ABCDEFGHJKMNPQRT"
  let bot_b = mb_bot(bot_b_id, "Bo")
  let bot_c = mb_bot(bot_c_id, "Cy")
  let base = update(Model::new(), SelectPage(Today))
  let base = update(base, ProjectCatalogLoaded([mb_project("prj_1", "Sync")]))
  let base = update(
    base,
    ProjectMembershipsLoaded([
      mb_membership("prj_1", bot_b.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
      mb_membership("prj_1", bot_c.id, @contracts.MEMBERSHIP_STATE_ACTIVE),
    ]),
  )
  let base = update(base, BotsLoaded([bot_a, bot_b, bot_c]))
  let base = update(base, ChatsLoaded([detail]))
  let answered = {
    ..decision.with_routed_bot(routed_bot_id=bot_c_id),
    status: @contracts.DECISION_STATUS_ANSWERED,
    option_id: "add_participant",
    answered_by: "owner",
    answer_text: "",
    answered_at: "2026-01-02T00:11:00Z",
  }
  let model = {
    ..base,
    inbox: { ..InboxState::new(), decisions: [answered] },
  }
  let inbox_model = update(model, SelectPage(Inbox))
  let card_harness = work_test_harness(inbox_model)
  assert_true(wb_has_contains(card_harness, "routed to Cy"))
  assert_true(wb_has_contains(card_harness, "Add authorized participant"))
  let open = update(model, InboxOpenDecision("dec_revoke"))
  let sheet_harness = work_test_harness(open)
  assert_true(wb_has_contains(sheet_harness, "routed to Cy"))
  assert_false(sheet_harness.has_text("Target Bot"))
  let zh = update(open, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(wb_has_contains(zh_harness, "路由至 Cy"))
  assert_true(wb_has_contains(zh_harness, "添加有权限的参与者"))
  assert_false(zh_harness.has_text("目标 Bot"))
}

///|
test "multi-Bot composer handoff carries the selected recipient Bot" {
  let model = mb_multi_fixture()
  let drafted_a = update(model, AgentInputDraft("track Ada's release notes"))
  let (_, commands_a) = update_full(drafted_a, ComposerHandoff)
  assert_eq(commands_a.length(), 1)
  match commands_a[0] {
    ChatHandoff(chat_id, title, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(text, "track Ada's release notes")
      assert_eq(recipient_bot_id, "bot_a")
      assert_true(title.length() > 0)
    }
    _ => fail("expected a multi-Bot ChatHandoff addressed to participant A")
  }
  let model_b = mb_select_b(model)
  let drafted_b = update(model_b, AgentInputDraft("track Bo's packaging checks"))
  let (_, commands_b) = update_full(drafted_b, ComposerHandoff)
  assert_eq(commands_b.length(), 1)
  match commands_b[0] {
    ChatHandoff(chat_id, title, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_multi")
      assert_eq(text, "track Bo's packaging checks")
      assert_eq(recipient_bot_id, "bot_b")
      assert_true(title.length() > 0)
    }
    _ => fail("expected a multi-Bot ChatHandoff addressed to participant B")
  }
  let single = mb_single_fixture()
  let drafted_single = update(single, AgentInputDraft("legacy tracked work"))
  let (_, commands_single) = update_full(drafted_single, ComposerHandoff)
  assert_eq(commands_single.length(), 1)
  match commands_single[0] {
    ChatHandoff(chat_id, _, text, recipient_bot_id) => {
      assert_eq(chat_id, "chat_single")
      assert_eq(text, "legacy tracked work")
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected a legacy single-Bot ChatHandoff without recipient")
  }
}

///|
test "Chat handoff task.create payload forwards recipient only for multi-Bot" {
  let multi = chat_handoff_task_params(
    chat_id="chat_multi",
    title="Track Bo",
    text="Check packaging",
    recipient_bot_id="bot_b",
  )
  assert_eq(@contracts.string_field_or(multi, "recipient_bot_id", ""), "bot_b")
  assert_eq(@contracts.string_field_or(multi, "chat_id", ""), "chat_multi")
  assert_eq(@contracts.string_field_or(multi, "status", ""), "running")
  assert_eq(@contracts.string_field_or(multi, "accept_mode", ""), "human")
  let single = chat_handoff_task_params(
    chat_id="chat_single",
    title="Track Ada",
    text="Legacy",
    recipient_bot_id="",
  )
  match single.get("recipient_bot_id") {
    Some(_) => fail("single-Bot handoff payload must omit recipient_bot_id")
    None => ()
  }
  let rpc = rpc_params("cmd_handoff_test", single)
  assert_eq(@contracts.client_request_id(rpc), Some("cmd_handoff_test"))
  match rpc.get("recipient_bot_id") {
    Some(_) => fail("rpc_params must not add recipient_bot_id")
    None => ()
  }
}

///|
/// White-box fixtures for ADR-0017 §3.6: a project-scoped Chat whose latest
/// AgentSession was ended by membership revocation or archive, plus the owner
/// Decision the host files with the revocation.
fn wb_revoked_fixture(
  state~ : String = @contracts.CHAT_STATE_ACTIVE,
  end_reason~ : String = @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
) -> (
  @contracts.BotRecord,
  @contracts.ChatDetail,
  @contracts.DecisionRecord,
) {
  let bot = @contracts.BotRecord::new(
    id="bot_a",
    org_id="org_1",
    name="Ada",
    created_at="2026-01-01T00:00:00Z",
    software_allowlist=["claude-code"],
  )
  let binding = @contracts.RuntimeBinding::new(
    software_id="claude-code",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="",
    args=[],
    model_profile="",
    hash="sha256:test",
  )
  let agent = @contracts.AgentRecord::new(
    id="agent_1",
    org_id="org_1",
    bot_id="bot_a",
    name="Ada · coding",
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let chat = @contracts.ChatRecord::new(
    id="chat_a",
    org_id="org_1",
    title="Project sync",
    created_at="2026-01-01T00:00:00Z",
    project_id="prj_1",
    state~,
  )
  let ended = {
    ..@contracts.AgentSession::new(
      id="asn_chat_a",
      chat_id="chat_a",
      agent_id="agent_1",
      permission_snapshot_hash="sha256:test",
      started_at="2026-01-01T00:00:00Z",
      workspace_id="ws_1",
      project_id="prj_1",
      state=@contracts.AGENT_SESSION_STATE_ENDED,
    ),
    ended_at: "2026-01-02T00:10:00Z",
    end_reason: end_reason,
  }
  let detail = @contracts.ChatDetail::new(
    chat~,
    participants=[
      @contracts.ChatParticipant::new(
        chat_id="chat_a",
        bot_id="bot_a",
        added_at="2026-01-01T00:00:00Z",
      ),
    ],
    active_agent_session=None,
    agent=Some(agent),
    latest_agent_session=Some(ended),
  )
  let project = @contracts.ProjectRecord::new(
    id="prj_1",
    name="Sync",
    repo_url="",
    default_branch="main",
    verify=[],
    created_at="2026-01-01T00:00:00Z",
  )
  let decision = @contracts.project_access_revoked_decision(
    project,
    bot,
    chat,
    "asn_chat_a",
    "agent_1",
    "owner",
    "removed from project",
    "dec_revoke",
    "2026-01-02T00:10:00Z",
  )
  (bot, detail, decision)
}

///|
fn wb_has_contains(
  harness : @test_support.WidgetHarness,
  text : String,
) -> Bool {
  harness.commands().any(fn(command) {
    command is @core.DrawCommand::DrawText({ text: value, .. }) &&
    value.contains(text)
  })
}

///|
test "revocation helpers resolve the terminal latest session and Decision Chat" {
  let (bot, detail, decision) = wb_revoked_fixture()
  let model = update(update(Model::new(), SelectPage(Workroom)), BotsLoaded([bot]))
  let model = update(model, ChatsLoaded([detail]))
  let (opened, _) = update_full(model, ChatOpened(detail))
  assert_true(chat_session_terminal(opened.chat_session_state))
  assert_true(selected_chat_access_revoked(opened))
  assert_false(selected_chat_archived(opened))
  assert_eq(
    detail_session_state(detail),
    @contracts.AGENT_SESSION_STATE_ENDED,
  )
  assert_eq(
    detail_session_end_reason(detail),
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  match chat_for_session(opened, "asn_chat_a") {
    Some(chat) => assert_eq(chat.id, "chat_a")
    None => fail("chat_for_session lost the terminal latest session")
  }
  match chat_for_session(opened, "asn_missing") {
    None => ()
    Some(_) => fail("chat_for_session matched an unknown session")
  }
  match chat_for_decision(opened, decision) {
    Some(chat) => assert_eq(chat.id, "chat_a")
    None => fail("revocation Decision did not resolve to its Chat")
  }
  let unbound = @contracts.DecisionRecord::new(
    id="dec_unbound",
    kind=@contracts.DECISION_KIND_APPROVAL,
    title="Unbound",
    detail="",
    session_id="",
    agent_id="",
    options=[],
    created_at="2026-01-02T00:00:00Z",
  )
  match chat_for_decision(opened, unbound) {
    None => ()
    Some(_) => fail("an unbound Decision must not resolve to a Chat")
  }
  let (_, archived_detail, _) = wb_revoked_fixture(
    state=@contracts.CHAT_STATE_ARCHIVED,
    end_reason=@contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED,
  )
  let archived_model = update(update(Model::new(), SelectPage(Workroom)), ChatsLoaded([archived_detail]))
  let archived_opened = update(archived_model, ChatOpened(archived_detail))
  assert_true(selected_chat_archived(archived_opened))
  assert_false(selected_chat_access_revoked(archived_opened))
  assert_eq(
    archived_opened.chat_session_end_reason,
    @contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED,
  )
}

///|
test "revocation Decision binds to its Chat once in the feed and keeps regrant primary" {
  let (bot, detail, decision) = wb_revoked_fixture()
  let model = {
    ..update(update(Model::new(), BotsLoaded([bot])), ChatsLoaded([detail])),
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  let items = work_items_for(model, "", [])
  assert_eq(work_items_count(items, NeedsYou), 1)
  assert_eq(work_items_count(items, Closed), 0)
  let item = work_items_in_group(items, NeedsYou)[0]
  assert_eq(item.kind, "decision")
  assert_eq(item.chat_id, "chat_a")
  assert_eq(item.bot_id, "bot_a")
  assert_eq(
    item.decision_kind,
    @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED,
  )
  match work_open_msg(item, SelectPage(Tasks)) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "chat_a")
      assert_eq(session_id, "asn_chat_a")
    }
    _ => fail("a Chat-bound revocation Decision must open its Chat boundary")
  }
  assert_true(work_option_allows("regrant"))
  assert_false(work_option_allows("add_participant"))
  assert_false(work_option_allows("archive_chat"))
  assert_eq(work_answer_views(model, decision).length(), 1)
}

///|
test "the revocation Decision sheet opens over Today with readable detail and owner choices" {
  let (bot, detail, decision) = wb_revoked_fixture()
  let base = update(update(Model::new(), BotsLoaded([bot])), ChatsLoaded([detail]))
  let model = {
    ..base,
    page: Today,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  let meta = decision_sheet_meta(model, decision)
  assert_true(meta.contains("Project sync"))
  assert_true(meta.contains("Ada · coding"))
  match decision_sheet_meta_links(model, decision, decision_sheet_width) {
    Some(_) => ()
    None => fail("revocation Decision sheet lost its Open Chat link")
  }
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Project access revoked"))
  assert_true(harness.has_text("Project sync"))
  assert_true(harness.has_text("Review"))
  harness.tap_text("Review")
  assert_true(harness.has_text("Decision details"))
  assert_true(harness.has_text("PROJECT_ACCESS_REVOKED"))
  assert_true(harness.has_text("Project sync"))
  assert_true(wb_has_contains(harness, "Ada · coding"))
  assert_true(wb_has_contains(harness, "Ended AgentSession"))
  assert_true(wb_has_contains(harness, "Owner options"))
  assert_true(harness.has_text("Open Chat"))
  assert_true(harness.has_text("Regrant access"))
  assert_true(harness.has_text("Add authorized participant"))
  assert_true(harness.has_text("Archive Chat"))
  assert_false(harness.has_text("(no Chat)"))
  // Chinese vocabulary for the kind and the three owner choices.
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  zh_harness.tap_text("去处理")
  assert_true(zh_harness.has_text("决策详情"))
  assert_true(zh_harness.has_text("项目访问撤销"))
  assert_true(zh_harness.has_text("重新授权"))
  assert_true(zh_harness.has_text("添加有权限的参与者"))
  assert_true(zh_harness.has_text("归档对话"))
  assert_true(zh_harness.has_text("打开对话"))
  assert_false(zh_harness.has_text("(no Chat)"))
}

///|
test "regranted membership unblocks replies without reviving the ended session" {
  let (bot, detail, _) = wb_revoked_fixture()
  let membership = @contracts.ProjectMembership::new(
    project_id="prj_1",
    bot_id="bot_a",
    added_at="2026-01-02T00:12:00Z",
    state=@contracts.MEMBERSHIP_STATE_ACTIVE,
    reason="regranted via Decision regrant",
  )
  let base = update(
    update(
      update(Model::new(), SelectPage(Workroom)),
      BotsLoaded([bot]),
    ),
    ProjectMembershipsLoaded([membership]),
  )
  let model = update(base, ChatsLoaded([detail]))
  let (opened, _) = update_full(model, ChatOpened(detail))
  assert_false(selected_chat_access_revoked(opened))
  assert_true(selected_chat_access_restored(opened))
  assert_eq(opened.chat_session_state, @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    opened.chat_session_end_reason,
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  let harness = work_test_harness(opened)
  assert_true(wb_has_contains(harness, "Project access was restored"))
  assert_true(harness.has_text("Start Agent session"))
  assert_false(
    wb_has_contains(harness, "Project access was revoked; replies are disabled"),
  )
  let ready = { ..opened, chat_workspace_id: "ws_1" }
  let drafted = update(ready, AgentInputDraft("continue after regrant"))
  let (next, commands) = update_full(drafted, ComposerSend)
  assert_eq(commands.length(), 1)
  match commands[0] {
    ChatAgentSessionStart(chat_id, agent_id, workspace_id, _) => {
      assert_eq(chat_id, "chat_a")
      assert_eq(agent_id, "agent_1")
      assert_eq(workspace_id, "ws_1")
      assert_eq(next.chat_session_state, "starting")
      assert_eq(next.chat_session_end_reason, "")
    }
    _ => fail("a regranted reply must start a fresh AgentSession")
  }
}

///|
test "archiving a revoked Chat labels it archived and keeps replies disabled" {
  let (bot, detail, _) = wb_revoked_fixture(
    state=@contracts.CHAT_STATE_ARCHIVED,
    end_reason=@contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED,
  )
  let model = update(
    update(Model::new(), SelectPage(Workroom)),
    BotsLoaded([bot]),
  )
  let model = update(model, ChatsLoaded([detail]))
  let (opened, _) = update_full(model, ChatOpened(detail))
  assert_true(selected_chat_archived(opened))
  assert_true(opened.chat_session_state == @contracts.AGENT_SESSION_STATE_ENDED)
  assert_eq(
    chat_session_end_reason_display(opened),
    @contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED,
  )
  let harness = work_test_harness(opened)
  assert_true(wb_has_contains(harness, "Ended · Chat archived"))
  assert_true(wb_has_contains(harness, "This Chat is archived"))
  assert_false(harness.has_text("Start Agent session"))
  let drafted = update(opened, AgentInputDraft("after archive"))
  let (denied, commands) = update_full(drafted, ComposerSend)
  assert_eq(commands.length(), 0)
  assert_true(denied.chat_error.contains("archived"))
}

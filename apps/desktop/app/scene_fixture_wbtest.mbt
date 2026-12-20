///|
/// Screenshot scene fixtures are complete models, not half-loaded windows.
/// A scene has no host to answer its pending loads, so every projection a
/// scene paints must already be loaded or honestly empty.

///|
fn scene_fixture_env_off() -> Unit {
  let names : Array[String] = [
    "MONEXUS_ROUTE",
    "MONEXUS_SCENE_PAGE",
    "MONEXUS_SCENE_HOST",
    "MONEXUS_SCENE_MACHINES",
    "MONEXUS_SCENE_FLOAT",
    "MONEXUS_SCENE_TERMINAL",
    "MONEXUS_SCENE_FILES",
    "MONEXUS_SCENE_BOTS",
    "MONEXUS_SCENE_TEAM",
    "MONEXUS_SCENE_CHAT",
    "MONEXUS_SCENE_CHAT_MULTIBOT",
    "MONEXUS_SCENE_CHAT_SWITCH",
    "MONEXUS_SCENE_CHAT_REVOCATION",
    "MONEXUS_SCENE_WORK",
    "MONEXUS_SCENE_RUN",
    "MONEXUS_SCENE_BOT_TAB",
    "MONEXUS_SCENE_DESK",
    "MONEXUS_SCENE_DESK_EDIT",
    "MONEXUS_SCENE_TRIGGERS",
    "MONEXUS_SCENE_DECISION",
  ]
  for name in names {
    @env.unset_env_var(name)
  }
}

///|
fn scene_tall_harness(model : Model, height : Double) -> @test_support.WidgetHarness {
  @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (model, @moui.Effect::none()),
      update=(current, msg) => (update(current, msg), @moui.Effect::none()),
      view=(model, environment) => view(model, environment),
    ),
    width=1280.0,
    height~,
  )
}

///|
fn scene_fixture_has_loading_placeholder(
  harness : @test_support.WidgetHarness,
) -> Bool {
  harness.has_text("Loading Teams...") ||
  harness.has_text("正在加载团队...") ||
  harness.has_text("Loading Teams from the host...") ||
  harness.has_text("正在从主机加载团队...") ||
  harness.has_text("Loading Git status...") ||
  harness.has_text("正在加载 Git 状态...") ||
  harness.has_text("Loading diff...") ||
  harness.has_text("正在加载差异...") ||
  harness.has_text("Loading output…") ||
  harness.has_text("正在加载产出…") ||
  harness.has_text("Loading projects...") ||
  harness.has_text("正在加载项目...") ||
  harness.has_text("Loading automations from the host...") ||
  harness.has_text("正在从主机加载自动化...") ||
  harness.has_text("Loading this Bot's Agents to match its automations...") ||
  harness.has_text("正在加载这个 Bot 的智能体以匹配自动化...") ||
    harness.has_text("Loading recent outputs...") ||
    harness.has_text("正在加载最近的产出...") ||
    harness.has_text("Loading shared memory...") ||
    harness.has_text("正在加载共享记忆...") ||
    harness.has_text("Loading shared memory from the host...") ||
    harness.has_text("正在从主机加载共享记忆...")
}

///|
test "the work scene is loaded and paints no loading placeholders" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_PAGE", "chat")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = scene_work_model(Model::new())
  assert_true(model.project.projects_loaded)
  assert_true(model.project.workspaces_loaded)
  assert_true(model.project_memberships_loaded)
  assert_true(model.team.teams_loaded)
  assert_true(model.task.recent_outputs_loaded)
  assert_eq(model.task.recent_outputs_error, "")
  assert_eq(model.task.recent_outputs.length(), 1)
  assert_true(model.bot_outputs.loaded)
  assert_eq(model.bot_outputs.bot_id, "bot_scene_research")
  assert_eq(model.bot_outputs.error, "")
  assert_eq(model.bot_outputs.outputs.length(), 1)
  assert_true(model.bot_memory.loaded)
  assert_eq(model.bot_memory.bot_id, "bot_scene_research")
  assert_eq(model.bot_memory.error, "")
  assert_eq(bot_memory_entries(model.bot_memory.content).length(), 3)
  assert_true(model.bot_memory.content.contains("晨报只列有变化的 5 家"))
  assert_true(model.triggers_loaded)
  assert_eq(model.triggers.length(), 0)
  assert_eq(model.chat_workspace_id, "wsp_scene")
  assert_eq(model.chat_git_review_workspace, "wsp_scene")
  assert_false(model.chat_git_status_loading)
  assert_false(model.chat_git_diff_loading)
  assert_eq(model.chat_git_status_text, scene_git_status_text())
  assert_eq(model.chat_git_diff_text, scene_git_diff_text())
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("branch main"))
  assert_eq(model.project.selected_project, "prj_scene")
  assert_eq(model.project.projects.length(), 1)
}

///|
test "the desk scene settles its empty saved output list" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_PAGE", "chat")
  @env.set_env_var("MONEXUS_SCENE_DESK", "tsk_scene_handoff")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_DESK")
  let model = scene_work_model(Model::new())
  assert_eq(model.desk.task_id, "tsk_scene_handoff")
  assert_false(model.desk.loading)
  assert_eq(model.desk.base_version, 0)
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Not saved yet") || harness.has_text("未保存"))
}

///|
test "the chat scene settles its project and Git review projections" {
  scene_fixture_env_off()
  let base = update(Model::new(), SelectPage(Workroom))
  let model = scene_chat_model(base)
  assert_true(model.project.projects_loaded)
  assert_true(model.project.workspaces_loaded)
  assert_true(model.project_memberships_loaded)
  assert_true(model.team.teams_loaded)
  assert_eq(model.chat_workspace_id, "wsp_scene_terminal")
  assert_eq(model.chat_git_review_workspace, "wsp_scene_terminal")
  assert_false(model.chat_git_status_loading)
  assert_false(model.chat_git_diff_loading)
  assert_eq(model.chat_git_status_text, scene_git_status_text())
  assert_eq(model.chat_git_diff_text, scene_git_diff_text())
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Ship the 0.1.0 desktop build"))
  assert_true(harness.has_text("branch main"))
  // The single-Bot scene keeps its legacy baseline: no recipient selector and
  // no recipient name on owner transcript entries.
  assert_false(harness.has_text("Recipient"))
  assert_false(harness.has_text("接收 Bot"))
  assert_true(harness.has_text("started the work"))
  assert_false(harness.has_text("started the work to "))
  assert_true(wb_has_contains(harness, "Active · Session active"))
}

///|
test "the multi-Bot chat scene shows participant states, recipient selector and routed labels" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_MULTIBOT", "demo")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Workroom")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_MULTIBOT")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = Model::new()
  assert_true(model.page == Workroom)
  assert_eq(model.selected_chat, "cht_scene_chat")
  assert_true(selected_chat_multi_active(model))
  assert_eq(selected_chat_recipient_bot(model), "bot_scene_builder")
  assert_eq(
    model.chat_session_state,
    @contracts.AGENT_SESSION_STATE_WAITING,
  )
  assert_eq(composer_agent_id(model), "agn_scene_builder")
  // The rail executor follows the selected recipient's participant state, not
  // the Chat summary's legacy Agent (ADR-0024 §6).
  assert_eq(
    workroom_executor_label(model, active_chat_identity(model)),
    "Builder · reviewer · claude-code",
  )
  assert_false(model.chat_git_status_loading)
  assert_false(model.chat_git_diff_loading)
  assert_eq(model.chat_git_status_text, scene_git_status_text())
  assert_eq(model.chat_git_diff_text, scene_git_diff_text())
  match chat_detail_by_id(model.chat_details, "cht_scene_chat") {
    Some(detail) => {
      assert_eq(detail.participants.length(), 2)
      assert_eq(detail.participant_states.length(), 2)
      match detail.participant_states[0].active_agent_session {
        Some(session) =>
          assert_eq(session.state, @contracts.AGENT_SESSION_STATE_ACTIVE)
        None => fail("scene participant A lost its active session")
      }
      match detail.participant_states[1].active_agent_session {
        Some(session) =>
          assert_eq(session.state, @contracts.AGENT_SESSION_STATE_WAITING)
        None => fail("scene participant B lost its waiting session")
      }
    }
    None => fail("multi-Bot scene lost its Chat detail")
  }
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Recipient"))
  assert_true(harness.has_text("Builder"))
  assert_true(wb_has_contains(harness, "Active · Session active"))
  assert_true(wb_has_contains(harness, "Active · Waiting"))
  assert_true(harness.has_text("started the work to Research"))
  assert_true(harness.has_text("started the work to Builder"))
  assert_eq(model.chat_messages.length(), 4)
  match mb_message_by_id(model.chat_messages, "msg_scene_assistant_builder") {
    Some(message) =>
      assert_eq(chat_message_bot_label(model, message, "fallback"), "Builder")
    None => fail("multi-Bot scene lost assistant message B")
  }
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("接收 Bot"))
  assert_true(zh_harness.has_text("Builder"))
  assert_true(wb_has_contains(zh_harness, "活跃 · 会话活跃"))
  assert_true(wb_has_contains(zh_harness, "活跃 · 等待中"))
  assert_true(zh_harness.has_text("发起工作，发给 Research"))
  assert_true(zh_harness.has_text("发起工作，发给 Builder"))
}

///|
test "the multi-Bot no-session scene hints start and disables sending" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_MULTIBOT", "no-session")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Workroom")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_MULTIBOT")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = Model::new()
  assert_eq(model.selected_chat, "cht_scene_chat")
  assert_true(selected_chat_multi_active(model))
  assert_eq(selected_chat_recipient_bot(model), "bot_scene_builder")
  assert_eq(model.chat_session_state, "")
  assert_true(selected_chat_recipient_needs_start(model))
  assert_eq(composer_agent_id(model), "agn_scene_builder")
  // The no-session recipient's rail executor still names Builder's Agent, not
  // the legacy primary Agent the old Chat summary pointed at.
  assert_eq(
    workroom_executor_label(model, active_chat_identity(model)),
    "Builder · reviewer · claude-code",
  )
  assert_eq(model.chat_messages.length(), 3)
  match chat_detail_by_id(model.chat_details, "cht_scene_chat") {
    Some(detail) =>
      match detail.participant_states[1].active_agent_session {
        None => assert_true(detail.participant_states[1].latest_agent_session is None)
        Some(_) => fail("no-session scene invented a participant B session")
      }
    None => fail("no-session scene lost its Chat detail")
  }
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(wb_has_contains(harness, recipient_start_session_hint(English)))
  assert_true(harness.has_text("Start session"))
  assert_true(harness.has_text("Start recipient session"))
  assert_true(harness.has_text("started the work to Builder"))
  let drafted = update(model, AgentInputDraft("blocked until start"))
  let (blocked, commands) = update_full(drafted, ComposerSend)
  assert_eq(commands.length(), 0)
  assert_true(blocked.chat_notice.contains("no active session"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(wb_has_contains(zh_harness, recipient_start_session_hint(Chinese)))
  assert_true(zh_harness.has_text("启动会话"))
  assert_true(zh_harness.has_text("启动接收者会话"))
  assert_true(zh_harness.has_text("发起工作，发给 Builder"))
}

///|
test "the chat switch scene settles the in-flight and handoff states" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_SWITCH", "handoff")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Workroom")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_SWITCH")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = Model::new()
  assert_eq(model.selected_chat, "cht_scene_chat")
  assert_eq(model.chat_agent_switching_chat, "")
  assert_true(
    model.chat_messages.any(fn(message) { chat_message_is_handoff(message) }),
  )
  match chat_detail_by_id(model.chat_details, model.selected_chat) {
    Some(detail) =>
      match detail.agent {
        Some(agent) => assert_eq(agent.id, "agn_scene_second")
        None => fail("switch scene lost the target Agent")
      }
    None => fail("switch scene lost the Chat detail")
  }
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  let base = scene_chat_model(update(Model::new(), SelectPage(Workroom)))
  let switching = scene_chat_switch_model(base, "switching")
  assert_eq(switching.chat_agent_switching_chat, "cht_scene_chat")
  assert_eq(switching.chat_agent_switching_agent, "agn_scene_second")
  assert_true(switching.chat_notice.contains("agn_scene_second") || switching.chat_notice.contains("Research · reviewer") || switching.chat_notice != "")
}

///|
test "the chat revocation scene settles revoked, archived and Decision sheet states" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_REVOCATION", "revoked")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Workroom")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_REVOCATION")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let revoked = Model::new()
  assert_eq(revoked.selected_chat, "cht_scene_chat")
  assert_true(selected_chat_access_revoked(revoked))
  assert_false(selected_chat_archived(revoked))
  let revoked_harness = work_test_harness(revoked)
  assert_false(scene_fixture_has_loading_placeholder(revoked_harness))
  assert_true(wb_has_contains(revoked_harness, "Project access revoked"))
  assert_true(wb_has_contains(revoked_harness, "Project access was revoked"))

  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_REVOCATION", "archived")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Workroom")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_REVOCATION")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let archived = Model::new()
  assert_eq(archived.selected_chat, "cht_scene_chat")
  assert_true(selected_chat_archived(archived))
  assert_false(selected_chat_access_revoked(archived))
  let archived_harness = work_test_harness(archived)
  assert_false(scene_fixture_has_loading_placeholder(archived_harness))
  assert_true(wb_has_contains(archived_harness, "Chat archived"))
  assert_true(wb_has_contains(archived_harness, "This Chat is archived"))

  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_CHAT", "demo")
  @env.set_env_var("MONEXUS_SCENE_CHAT_REVOCATION", "revoked")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "Today")
  @env.set_env_var("MONEXUS_SCENE_DECISION", "dec_scene_revoke")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT")
  defer @env.unset_env_var("MONEXUS_SCENE_CHAT_REVOCATION")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_DECISION")
  let sheet = Model::new()
  assert_true(sheet.page == Today)
  assert_eq(sheet.inbox.decisions.length(), 1)
  assert_eq(sheet.inbox.decisions[0].id, "dec_scene_revoke")
  assert_eq(sheet.inbox.open_decision, "dec_scene_revoke")
  let harness = work_test_harness(sheet)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Decision details"))
  assert_true(harness.has_text("Project access revoked"))
  assert_true(wb_has_contains(harness, "Ended AgentSession"))
  assert_true(wb_has_contains(harness, "Owner options"))
  assert_true(harness.has_text("Regrant access"))
  assert_true(harness.has_text("Add authorized participant"))
  assert_true(harness.has_text("Archive Chat"))
  assert_true(harness.has_text("Open Chat"))
  let zh = update(sheet, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("决策详情"))
  assert_true(zh_harness.has_text("项目访问撤销"))
  assert_true(zh_harness.has_text("重新授权"))
  assert_true(zh_harness.has_text("添加有权限的参与者"))
  assert_true(zh_harness.has_text("归档对话"))
  assert_true(zh_harness.has_text("打开对话"))
}

///|
test "the standalone Bot scene settles its project, membership and Teams loads" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_BOTS", "demo")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "bot")
  defer @env.unset_env_var("MONEXUS_SCENE_BOTS")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = Model::new()
  assert_true(model.bots_loaded)
  assert_true(model.project.projects_loaded)
  assert_true(model.project.workspaces_loaded)
  assert_true(model.project_memberships_loaded)
  assert_true(model.team.teams_loaded)
  assert_true(model.bot_memory.loaded)
  assert_eq(model.bot_memory.error, "")
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
}

///|
test "the Bot Memory tab scene paints the loaded editor without placeholders" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_LANG", "zh")
  @env.set_env_var("MONEXUS_SCENE_WORK", "demo")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "bot")
  @env.set_env_var("MONEXUS_SCENE_BOT_TAB", "memory")
  defer @env.unset_env_var("MONEXUS_LANG")
  defer @env.unset_env_var("MONEXUS_SCENE_WORK")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_BOT_TAB")
  let model = scene_work_model(Model::new())
  assert_true(model.page == BotDetail)
  assert_true(model.bot_tab == BotMemory)
  assert_true(model.bot_memory.loaded)
  assert_eq(model.bot_memory.error, "")
  assert_true(model.bot_memory.draft == model.bot_memory.content)
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("记忆"))
  assert_true(harness.has_text("保存记忆"))
  assert_true(harness.has_text("刷新"))
}

///|
test "the work scene paints demo automations for the selected Bot" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_TRIGGERS", "demo")
  defer @env.unset_env_var("MONEXUS_SCENE_TRIGGERS")
  let model = scene_work_model(Model::new())
  assert_true(model.triggers_loaded)
  assert_eq(model.triggers.length(), 4)
  assert_eq(model.automations.length(), 4)
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Pricing page watch"))
  assert_true(harness.has_text("Disabled"))
  assert_true(
    harness.has_text("Daily 08:00 (Asia/Shanghai) · Starts a Run"),
  )
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("已停用"))
  assert_true(zh_harness.has_text("每 30 分钟 · 创建「Price poll」"))
}

///|
test "the Automations scene paints demo triggers with controls and no placeholders" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_SCENE_TRIGGERS", "demo")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "automations")
  defer @env.unset_env_var("MONEXUS_SCENE_TRIGGERS")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  let model = scene_work_model(Model::new())
  assert_true(model.page == Automations)
  assert_true(model.triggers_loaded)
  assert_eq(model.triggers.length(), 4)
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Automations"))
  assert_true(harness.has_text("3 active · 1 disabled"))
  assert_true(harness.has_text("Competitor morning brief"))
  assert_true(harness.has_text("Project MoNexus · Workspace monexus"))
  assert_true(harness.has_text("Disable"))
  assert_true(harness.has_text("Enable"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_false(scene_fixture_has_loading_placeholder(zh_harness))
  assert_true(zh_harness.has_text("自动化"))
  assert_true(zh_harness.has_text("3 个活跃 · 1 个已停用"))
  assert_true(zh_harness.has_text("停用"))
  assert_true(zh_harness.has_text("启用"))
}

///|
test "the Teams cockpit scene is a loaded top-level page with no placeholders" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_LANG", "en")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "teams")
  @env.set_env_var("MONEXUS_SCENE_TEAM", "demo")
  defer @env.unset_env_var("MONEXUS_LANG")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_TEAM")
  let model = Model::new()
  assert_true(model.page == Teams)
  assert_true(model.team.teams_loaded)
  assert_eq(model.team.teams.length(), 1)
  assert_eq(model.team.selected, "tm_scene")
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Teams / Fix CI"))
  assert_true(harness.has_text("Plan"))
  assert_true(harness.has_text("Work & Review"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_false(scene_fixture_has_loading_placeholder(zh_harness))
  assert_true(zh_harness.has_text("团队 / Fix CI"))
  assert_true(zh_harness.has_text("团队"))
  assert_true(zh_harness.has_text("计划"))
  assert_false(zh_harness.has_text("协作组"))
}

///|
test "the Teams directory scene settles its empty state" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_LANG", "en")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "teams")
  @env.set_env_var("MONEXUS_SCENE_TEAM", "off")
  @env.set_env_var("MONEXUS_SCENE_WORK", "demo")
  defer @env.unset_env_var("MONEXUS_LANG")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_TEAM")
  defer @env.unset_env_var("MONEXUS_SCENE_WORK")
  let model = scene_work_model(Model::new())
  assert_true(model.page == Teams)
  assert_eq(model.team.selected, "")
  assert_true(model.team.teams_loaded)
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("No Teams yet"))
  assert_true(harness.has_text("Refresh"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("尚无团队"))
  assert_true(zh_harness.has_text("刷新"))
}

///|
test "the Decision detail scene opens over Today with loaded decisions" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_LANG", "en")
  @env.set_env_var("MONEXUS_SCENE_WORK", "demo")
  @env.set_env_var("MONEXUS_SCENE_PAGE", "today")
  @env.set_env_var("MONEXUS_SCENE_DECISION", "dec_scene_sites")
  defer @env.unset_env_var("MONEXUS_LANG")
  defer @env.unset_env_var("MONEXUS_SCENE_WORK")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_SCENE_DECISION")
  let model = Model::new()
  assert_true(model.page == Today)
  assert_eq(model.inbox.open_decision, "dec_scene_sites")
  assert_true(inbox_decision_by_id(model, "dec_scene_sites") is Some(_))
  let harness = work_test_harness(model)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Decision details"))
  assert_true(harness.has_text("Open three paid pricing pages"))
  assert_true(harness.has_text("Project · MoNexus · Bot · Research"))
  assert_true(
    harness.has_text(
      "AgentSession · asn_cht_scene_waiting · Waiting · Risk · Medium",
    ),
  )
  assert_true(
    harness.has_text(
      "Chat · Pricing pages behind a login · agent Research · reviewer",
    ),
  )
  assert_true(harness.has_text("Answer with text"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("决策详情"))
  assert_true(zh_harness.has_text("项目 · MoNexus · Bot · Research"))
  assert_true(
    zh_harness.has_text(
      "智能体会话 · asn_cht_scene_waiting · 等待中 · 风险 · 中",
    ),
  )
  assert_true(
    zh_harness.has_text(
      "对话 · Pricing pages behind a login · 智能体 Research · reviewer",
    ),
  )
  assert_true(zh_harness.has_text("用文本回答"))
}

///|
test "the Run scene maps the runtime handle to the canonical AgentSession and Chat" {
  scene_fixture_env_off()
  @env.set_env_var("MONEXUS_LANG", "en")
  @env.set_env_var("MONEXUS_SCENE_RUN", "demo")
  defer @env.unset_env_var("MONEXUS_LANG")
  defer @env.unset_env_var("MONEXUS_SCENE_RUN")
  let model = scene_work_model(Model::new())
  assert_true(model.page == Tasks)
  assert_eq(model.task.selected_task, "tsk_scene_handoff")
  assert_eq(model.task.selected_run, "run_scene_compare")
  let detail = match model.task.detail {
    Some(value) => value
    None => fail("Run scene lost its Run detail")
  }
  let run = detail.run
  assert_eq(run.session_id, "rt_scene_compare")
  assert_eq(run.agent_session_id, "asn_cht_scene_compare")
  assert_eq(run_chat_id(model, run), "cht_scene_compare")
  assert_eq(run_canonical_session(model, run), "asn_cht_scene_compare")
  assert_eq(detail.artifacts.length(), 1)
  let artifact = detail.artifacts[0]
  assert_eq(artifact_link_session(model, artifact), "asn_cht_scene_compare")
  assert_eq(artifact_link_chat(model, artifact), "cht_scene_compare")
  match run_chat_link_target(model, run) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(session_id, "asn_cht_scene_compare")
    }
    _ => fail("Run scene link lost its Chat boundary")
  }
  match artifact_link_msg(model, artifact) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(session_id, "asn_cht_scene_compare")
    }
    _ => fail("Run artifact link lost its Chat boundary")
  }
  let run_lines = run_chat_link_lines(model, run)
  assert_true(
    run_lines.any(fn(line) {
      line ==
      "Runtime handle rt_scene_compare → AgentSession asn_cht_scene_compare"
    }),
  )
  let artifact_lines = artifact_link_lines(model, artifact)
  assert_true(
    artifact_lines.any(fn(line) {
      line == "Run · run_scene_compare · AgentSession · asn_cht_scene_compare"
    }),
  )
  assert_true(
    artifact_lines.any(fn(line) {
      line ==
      "Runtime handle rt_scene_compare → AgentSession asn_cht_scene_compare"
    }),
  )
  assert_true(
    artifact_lines.any(fn(line) {
      line == "Chat · Competitor price comparison"
    }),
  )
  let harness = scene_tall_harness(model, 2600.0)
  assert_false(scene_fixture_has_loading_placeholder(harness))
  assert_true(harness.has_text("Chat link"))
  assert_true(harness.has_text("Chat · Competitor price comparison"))
  assert_true(
    harness.has_text(
      "Runtime handle rt_scene_compare → AgentSession asn_cht_scene_compare",
    ),
  )
  assert_true(
    harness.has_text(
      "Run · run_scene_compare · AgentSession · asn_cht_scene_compare",
    ),
  )
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = scene_tall_harness(zh, 2600.0)
  assert_true(zh_harness.has_text("对话关联"))
  assert_true(
    zh_harness.has_text(
      "运行时句柄 rt_scene_compare → 智能体会话 asn_cht_scene_compare",
    ),
  )
  assert_true(
    zh_harness.has_text(
      "运行 · run_scene_compare · 智能体会话 · asn_cht_scene_compare",
    ),
  )
}

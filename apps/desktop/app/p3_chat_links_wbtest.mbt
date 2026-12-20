///|
/// ADR-0017 P3 desktop acceptance audit: Task/Run/Artifact Chat and canonical
/// AgentSession backlinks, Decision scope/risk labels, history-only wording for
/// old-session approvals, and the Workroom focus boundary.

///|
fn p3_harness(model : Model, height : Double) -> @test_support.WidgetHarness {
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
fn p3_bot() -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id="bot_p3",
    org_id="org_1",
    name="Ada",
    created_at="2026-01-01T00:00:00Z",
    software_allowlist=["claude-code"],
  )
}

///|
fn p3_agent() -> @contracts.AgentRecord {
  let binding = @contracts.RuntimeBinding::new(
    software_id="claude-code",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="",
    args=[],
    model_profile="",
    hash="sha256:p3",
  )
  @contracts.AgentRecord::new(
    id="agn_p3",
    org_id="org_1",
    bot_id="bot_p3",
    name="Ada · coding",
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
fn p3_project() -> @contracts.ProjectRecord {
  @contracts.ProjectRecord::new(
    id="prj_p3",
    name="Sync",
    repo_url="",
    default_branch="main",
    verify=[],
    created_at="2026-01-01T00:00:00Z",
  )
}

///|
fn p3_session(
  chat_id : String,
  session_id : String,
  runtime_id : String,
  state : String,
  end_reason : String,
) -> @contracts.AgentSession {
  let base = @contracts.AgentSession::new(
    id=session_id,
    chat_id~,
    agent_id="agn_p3",
    runtime_session_id=runtime_id,
    project_id="prj_p3",
    permission_snapshot_hash="sha256:p3",
    started_at="2026-01-01T00:00:00Z",
    workspace_id="ws_p3",
    state~,
  )
  {
    ..base,
    end_reason,
    ended_at: if state == @contracts.AGENT_SESSION_STATE_ENDED {
      "2026-01-02T00:10:00Z"
    } else {
      ""
    },
  }
}

///|
fn p3_chat_detail(
  chat_id : String,
  title : String,
  session : @contracts.AgentSession,
  active : Bool,
  agent : @contracts.AgentRecord,
) -> @contracts.ChatDetail {
  let chat = @contracts.ChatRecord::new(
    id=chat_id,
    org_id="org_1",
    title~,
    created_at="2026-01-01T00:00:00Z",
    project_id="prj_p3",
  )
  @contracts.ChatDetail::new(
    chat={ ..chat, updated_at: "2026-01-02T00:10:00Z" },
    participants=[
      @contracts.ChatParticipant::new(
        chat_id~,
        bot_id="bot_p3",
        added_at="2026-01-01T00:00:00Z",
      ),
    ],
    active_agent_session=if active { Some(session) } else { None },
    agent=Some(agent),
    latest_agent_session=if active { None } else { Some(session) },
  )
}

///|
fn p3_active_detail() -> @contracts.ChatDetail {
  p3_chat_detail(
    "cht_active",
    "Build Chat",
    p3_session(
      "cht_active",
      "asn_active",
      "rt_active",
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "",
    ),
    true,
    p3_agent(),
  )
}

///|
fn p3_closed_detail() -> @contracts.ChatDetail {
  p3_chat_detail(
    "cht_closed",
    "Closed Chat",
    p3_session(
      "cht_closed",
      "asn_closed",
      "rt_closed",
      @contracts.AGENT_SESSION_STATE_ENDED,
      @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
    ),
    false,
    p3_agent(),
  )
}

///|
fn p3_switched_detail() -> @contracts.ChatDetail {
  p3_chat_detail(
    "cht_switched",
    "Switched Chat",
    p3_session(
      "cht_switched",
      "asn_new",
      "rt_new",
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      "",
    ),
    true,
    p3_agent(),
  )
}

///|
fn p3_task(
  id : String,
  title : String,
  status : String,
  chat_id : String,
  agent_session_id : String,
) -> @contracts.TaskRecord {
  {
    ..@contracts.TaskRecord::new(
      id~,
      title~,
      goal="Audit P3 Chat links.",
      parent_id="",
      project_id="prj_p3",
      agent_id="agn_p3",
      workspace_id="ws_p3",
      verify=[],
      created_at="2026-01-02T00:00:00Z",
      status~,
      chat_id~,
      agent_session_id~,
      assignee_bot_id="bot_p3",
    ),
    updated_at: "2026-01-02T00:20:00Z",
  }
}

///|
fn p3_run(
  id : String,
  task_id : String,
  chat_id : String,
  agent_session_id : String,
  runtime_id : String,
  status : String,
) -> @contracts.RunRecord {
  {
    ..@contracts.RunRecord::new(
      id~,
      task_id~,
      agent_id="agn_p3",
      machine_id="",
      workspace_id="ws_p3",
      worktree_id="",
      mode=@contracts.RUN_MODE_AGENT,
      command="",
      prompt="Audit P3 Chat links.",
      idempotency_key=id,
      created_at="2026-01-02T00:21:00Z",
      chat_id~,
      agent_session_id~,
    ),
    session_id: runtime_id,
    status: status,
    exit_code: if status == @contracts.RUN_STATUS_SUCCEEDED { 0 } else { -1 },
    output_summary: "P3 audit run.",
    started_at: "2026-01-02T00:21:05Z",
    finished_at: "2026-01-02T00:22:00Z",
    updated_at: "2026-01-02T00:22:00Z",
  }
}

///|
fn p3_artifact(
  id : String,
  run_id : String,
  task_id : String,
  session_id : String,
  kind : String,
  title : String,
) -> @contracts.ArtifactRecord {
  @contracts.ArtifactRecord::new(
    id~,
    session_id~,
    run_id~,
    task_id~,
    kind~,
    uri="/state/p3/" + id + ".txt",
    digest="sha256:p3",
    size=320,
    media_type=@contracts.ARTIFACT_MEDIA_TEXT,
    created_at="2026-01-02T00:22:10Z",
    title~,
  )
}

///|
fn p3_decision(
  id : String,
  title : String,
  status : String,
  chat_id : String,
  agent_session_id : String,
  risk : String,
) -> @contracts.DecisionRecord {
  {
    ..@contracts.DecisionRecord::new(
      id~,
      kind=@contracts.DECISION_KIND_PERMISSION,
      title~,
      detail="Allow once for this AgentSession only.",
      session_id=agent_session_id,
      agent_id="agn_p3",
      options=[
        @contracts.DecisionOption::new(
          option_id="reject",
          name="Reject",
          kind="reject",
        ),
        @contracts.DecisionOption::new(
          option_id="allow_once",
          name="Allow",
          kind="approve",
        ),
      ],
      created_at="2026-01-02T00:24:00Z",
    ),
    status,
    project_id: "prj_p3",
    bot_id: "bot_p3",
    chat_id,
    agent_session_id,
    risk,
    answered_by: if status == @contracts.DECISION_STATUS_ANSWERED {
      "owner"
    } else {
      ""
    },
    option_id: if status == @contracts.DECISION_STATUS_ANSWERED {
      "allow_once"
    } else {
      ""
    },
    answered_at: if status == @contracts.DECISION_STATUS_ANSWERED {
      "2026-01-02T00:25:00Z"
    } else {
      ""
    },
  }
}

///|
fn p3_decisions() -> Array[@contracts.DecisionRecord] {
  [
    p3_decision(
      "dec_scope",
      "Allow the scope probe",
      @contracts.DECISION_STATUS_PENDING,
      "cht_active",
      "asn_active",
      @contracts.RISK_HIGH,
    ),
    p3_decision(
      "dec_expired",
      "Expired approval from Closed Chat",
      @contracts.DECISION_STATUS_EXPIRED,
      "cht_closed",
      "asn_closed",
      @contracts.RISK_MEDIUM,
    ),
    p3_decision(
      "dec_old_expired",
      "Expired approval from an old AgentSession",
      @contracts.DECISION_STATUS_EXPIRED,
      "cht_switched",
      "asn_old",
      @contracts.RISK_CRITICAL,
    ),
    p3_decision(
      "dec_old_answered",
      "Answered approval from an old AgentSession",
      @contracts.DECISION_STATUS_ANSWERED,
      "cht_switched",
      "asn_old",
      @contracts.RISK_CRITICAL,
    ),
  ]
}

///|
fn p3_base_model() -> Model {
  let bot = p3_bot()
  let model = update(Model::new(), SelectPage(Today))
  let model = update(model, BotsLoaded([bot]))
  let model = update(model, BotAgentsLoaded(bot.id, [p3_agent()]))
  let model = update(model, ProjectCatalogLoaded([p3_project()]))
  let model = update(
    model,
    ChatsLoaded([
      p3_active_detail(),
      p3_closed_detail(),
      p3_switched_detail(),
    ]),
  )
  let model = update(
    model,
    TasksLoaded([
      p3_task(
        "tsk_active",
        "Audit active Chat",
        @contracts.TASK_STATUS_RUNNING,
        "cht_active",
        "asn_active",
      ),
      p3_task(
        "tsk_closed",
        "Audit closed Chat",
        @contracts.TASK_STATUS_SUCCEEDED,
        "cht_closed",
        "asn_closed",
      ),
      p3_task(
        "tsk_unlinked",
        "Audit unlinked Task",
        @contracts.TASK_STATUS_PLANNED,
        "",
        "",
      ),
      p3_task(
        "tsk_old",
        "Audit old AgentSession",
        @contracts.TASK_STATUS_SUCCEEDED,
        "cht_switched",
        "asn_old",
      ),
    ]),
  )
  {
    ..model,
    inbox: { ..InboxState::new(), decisions: p3_decisions() },
  }
}

///|
fn p3_tasks_selected_model(selected_task : String) -> Model {
  let model = update(p3_base_model(), SelectPage(Tasks))
  let model = update(model, TaskSelect(selected_task))
  let runs = [
    p3_run(
      "run_active",
      "tsk_active",
      "cht_active",
      "asn_active",
      "rt_active",
      @contracts.RUN_STATUS_SUCCEEDED,
    ),
    p3_run(
      "run_runtime",
      "tsk_active",
      "",
      "",
      "rt_active",
      @contracts.RUN_STATUS_SUCCEEDED,
    ),
    p3_run(
      "run_old",
      "tsk_old",
      "cht_switched",
      "asn_old",
      "rt_old",
      @contracts.RUN_STATUS_SUCCEEDED,
    ),
    p3_run(
      "run_unmapped",
      "tsk_active",
      "",
      "",
      "rt_unknown",
      @contracts.RUN_STATUS_RUNNING,
    ),
  ]
  update(model, RunsLoaded(runs))
}

///|
fn p3_run_model() -> Model {
  let model = p3_tasks_selected_model("tsk_active")
  let model = update(model, RunSelect("run_active"))
  let run = run_by_id_in_model(model, "run_active").unwrap()
  let detail : @contracts.RunDetail = {
    run,
    evidence: [],
    artifacts: [
      p3_artifact(
        "art_run_log",
        "run_active",
        "",
        "",
        "run_log",
        "Active run log",
      ),
      p3_artifact(
        "art_runtime_log",
        "",
        "",
        "rt_active",
        "runtime_log",
        "Runtime-only log",
      ),
      p3_artifact(
        "art_doc_closed",
        "",
        "tsk_closed",
        "",
        @contracts.ARTIFACT_KIND_DOCUMENT,
        "Closed Chat snapshot",
      ),
      p3_artifact(
        "art_unmapped",
        "",
        "",
        "rt_unknown",
        "runtime_log",
        "Unmapped runtime log",
      ),
    ],
    diff: "",
  }
  update(model, RunDetailLoaded(detail))
}

///|
fn p3_p3_has_prefix(
  harness : @test_support.WidgetHarness,
  prefix : String,
) -> Bool {
  harness.commands().any(fn(command) {
    command is @core.DrawCommand::DrawText({ text: value, .. }) &&
    value.has_prefix(prefix)
  })
}

///|
test "Task cards and detail link Chat and canonical AgentSession with boundary routing" {
  let model = p3_tasks_selected_model("tsk_active")
  let task_active = task_by_id(model.task.tasks, "tsk_active").unwrap()
  let task_closed = task_by_id(model.task.tasks, "tsk_closed").unwrap()
  let task_unlinked = task_by_id(model.task.tasks, "tsk_unlinked").unwrap()
  assert_eq(task_chat_id(model, task_active), "cht_active")
  assert_eq(task_session_id(model, task_active), "asn_active")
  assert_eq(task_chat_id(model, task_closed), "cht_closed")
  assert_eq(task_session_id(model, task_closed), "asn_closed")
  assert_eq(task_chat_id(model, task_unlinked), "")
  assert_eq(task_session_id(model, task_unlinked), "")
  assert_true(chat_link_lines(model, "", "").is_empty())
  match chat_boundary_msg("cht_active", "asn_active") {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("Task boundary route lost the Chat and AgentSession")
  }
  let harness = p3_harness(model, 2600.0)
  assert_true(harness.has_text("Chat · Build Chat"))
  assert_true(harness.has_text("AgentSession · asn_active · Active"))
  assert_true(harness.has_text("Chat · Closed Chat"))
  assert_true(harness.has_text("AgentSession · asn_closed · Ended"))
  assert_true(harness.has_text("Chat link"))
  assert_false(harness.has_text("AgentSession · asn_active · Ended"))
  harness.tap_text("Open Chat")
  assert_true(harness.has_text("Focused boundary"))
  assert_true(harness.has_text("AgentSession · asn_active · Active"))
  assert_true(harness.has_text("Focused on this AgentSession and its handoff boundary."))
}

///|
test "Tasks linked to an old AgentSession show history-only backlinks after a switch" {
  let model = p3_tasks_selected_model("tsk_old")
  let task_old = task_by_id(model.task.tasks, "tsk_old").unwrap()
  assert_eq(task_chat_id(model, task_old), "cht_switched")
  assert_eq(task_session_id(model, task_old), "asn_old")
  assert_true(chat_link_session_history(model, "cht_switched", "asn_old"))
  assert_false(chat_link_session_history(model, "cht_switched", "asn_new"))
  match chat_boundary_msg(task_chat_id(model, task_old), task_session_id(model, task_old)) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_switched")
      assert_eq(session_id, "asn_old")
    }
    _ => fail("old-session Task link must still point at its historical boundary")
  }
  let harness = p3_harness(model, 2600.0)
  assert_true(harness.has_text("Chat · Switched Chat"))
  assert_true(harness.has_text("AgentSession · asn_old"))
  assert_true(
    harness.has_text(
      "History link: this AgentSession already ended. Its approvals stay as history and cannot authorize a new AgentSession.",
    ),
  )
  // Chinese card wording keeps the same history-only warning.
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = p3_harness(zh, 2600.0)
  assert_true(zh_harness.has_text("历史关联：此智能体会话已结束。其审批只保留为历史，不能授权新的智能体会话。"))
}

///|
test "Decision cards and sheets show Project, Bot, AgentSession and Risk in both languages" {
  let base = p3_base_model()
  let decision = inbox_decision_by_id(base, "dec_scope").unwrap()
  assert_eq(decision_boundary_session(base, decision), "asn_active")
  let scope = decision_scope_lines(base, decision)
  assert_eq(scope[0], "Project · Sync · Bot · Ada")
  assert_eq(scope[1], "AgentSession · asn_active · Active · Risk · High")
  assert_eq(decision_history_note(base, decision), None)
  // The Inbox card renders the same scope and risk lines as the sheet.
  let inbox_model = { ..base, page: Inbox }
  let harness = p3_harness(inbox_model, 1200.0)
  assert_true(harness.has_text("Project · Sync · Bot · Ada"))
  assert_true(harness.has_text("AgentSession · asn_active · Active · Risk · High"))
  assert_true(p3_p3_has_prefix(harness, "Chat · Build Chat"))
  // Open Chat from the Today card routes to the scoped AgentSession boundary.
  match chat_boundary_msg("cht_active", decision_boundary_session(base, decision)) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("Decision Open Chat lost its AgentSession boundary")
  }
  let opened = update(base, InboxOpenDecision("dec_scope"))
  let sheet_harness = p3_harness(opened, 1200.0)
  assert_true(sheet_harness.has_text("Decision details"))
  assert_true(sheet_harness.has_text("Project · Sync · Bot · Ada"))
  assert_true(sheet_harness.has_text("AgentSession · asn_active · Active · Risk · High"))
  assert_true(sheet_harness.has_text("Open Chat"))
  let zh = update(opened, SetLanguage(Chinese))
  let zh_harness = p3_harness(zh, 1200.0)
  assert_true(zh_harness.has_text("决策详情"))
  assert_true(zh_harness.has_text("项目 · Sync · Bot · Ada"))
  assert_true(zh_harness.has_text("智能体会话 · asn_active · 活跃 · 风险 · 高"))
  assert_true(zh_harness.has_text("打开对话"))
}

///|
test "Expired and old-session Decisions stay history-only and fail closed in the UI" {
  let base = p3_base_model()
  let expired = inbox_decision_by_id(base, "dec_expired").unwrap()
  let old_expired = inbox_decision_by_id(base, "dec_old_expired").unwrap()
  let old_answered = inbox_decision_by_id(base, "dec_old_answered").unwrap()
  assert_true(inbox_bucket_of(expired) != @contracts.INBOX_NEEDS_YOU)
  assert_true(inbox_bucket_of(old_expired) != @contracts.INBOX_NEEDS_YOU)
  assert_true(inbox_bucket_of(old_answered) != @contracts.INBOX_NEEDS_YOU)
  assert_eq(
    decision_history_note(base, expired).unwrap(),
    "History only — expired for AgentSession asn_closed; it cannot authorize a new AgentSession.",
  )
  assert_eq(
    decision_history_note(base, old_expired).unwrap(),
    "History only — expired for AgentSession asn_old; it cannot authorize a new AgentSession.",
  )
  assert_eq(
    decision_history_note(base, old_answered).unwrap(),
    "History only — answered for AgentSession asn_old; its answer cannot authorize a new AgentSession.",
  )
  // Inbox page shows handled/expired cards with scope, risk and history note,
  // and renders no actionable answer controls for them.
  let inbox_model = {
    ..base,
    page: Inbox,
    inbox: {
      ..base.inbox,
      decisions: [expired],
    },
  }
  let harness = p3_harness(inbox_model, 1200.0)
  assert_true(harness.has_text("Expired"))
  assert_true(harness.has_text("Handled"))
  assert_true(harness.has_text("Project · Sync · Bot · Ada"))
  assert_true(harness.has_text("AgentSession · asn_closed · Ended · Risk · Medium"))
  assert_true(harness.has_text("History only — expired for AgentSession asn_closed; it cannot authorize a new AgentSession."))
  assert_false(harness.has_text("Allow"))
  assert_false(harness.has_text("Answer with text"))
  // Sheet for the old-session answered approval keeps its history note and no
  // answer section, so the answer cannot be replayed as new authorization.
  let old_model = update(base, InboxOpenDecision("dec_old_answered"))
  let old_harness = p3_harness(old_model, 1200.0)
  assert_true(old_harness.has_text("History only — answered for AgentSession asn_old; its answer cannot authorize a new AgentSession."))
  assert_true(old_harness.has_text("This Decision no longer waits for you; it is shown for the record."))
  assert_false(old_harness.has_text("Answer with text"))
  let zh = update(old_model, SetLanguage(Chinese))
  let zh_harness = p3_harness(zh, 1200.0)
  assert_true(zh_harness.has_text("仅作历史记录 —— 智能体会话 asn_old 已回答；其回答不能授权新的智能体会话。"))
  assert_true(zh_harness.has_text("此决策已不再等待你处理，仅作记录查看。"))
  assert_false(zh_harness.has_text("用文本回答"))
}

///|
test "Run backlinks map the runtime handle to the canonical AgentSession" {
  let model = p3_run_model()
  let run_active = run_by_id_in_model(model, "run_active").unwrap()
  let run_runtime = run_by_id_in_model(model, "run_runtime").unwrap()
  let run_unmapped = run_by_id_in_model(model, "run_unmapped").unwrap()
  let run_old = run_by_id_in_model(model, "run_old").unwrap()
  assert_eq(run_chat_id(model, run_active), "cht_active")
  assert_eq(run_canonical_session(model, run_active), "asn_active")
  assert_eq(run_chat_id(model, run_runtime), "cht_active")
  assert_eq(run_canonical_session(model, run_runtime), "asn_active")
  assert_eq(run_canonical_session(model, run_unmapped), "")
  assert_eq(run_chat_id(model, run_unmapped), "")
  assert_eq(run_canonical_session(model, run_old), "asn_old")
  let active_lines = run_chat_link_lines(model, run_active)
  assert_true(active_lines.contains("Chat · Build Chat"))
  assert_true(active_lines.contains("AgentSession · asn_active · Active"))
  assert_true(active_lines.contains("Runtime handle rt_active → AgentSession asn_active"))
  let runtime_lines = run_chat_link_lines(model, run_runtime)
  assert_true(runtime_lines.contains("Runtime handle rt_active → AgentSession asn_active"))
  let unmapped_lines = run_chat_link_lines(model, run_unmapped)
  assert_eq(unmapped_lines.length(), 1)
  assert_eq(unmapped_lines[0], "Runtime handle rt_unknown · no canonical AgentSession yet")
  let old_lines = run_chat_link_lines(model, run_old)
  assert_true(old_lines.contains("AgentSession · asn_old"))
  assert_true(chat_link_session_history(model, "cht_switched", "asn_old"))
  match run_chat_link_target(model, run_active) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("Run Open Chat must land on the canonical AgentSession")
  }
  match run_chat_link_target(model, run_runtime) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("runtime-only Run must map to the loaded Chat AgentSession")
  }
  match run_chat_link_target(model, run_unmapped) {
    InboxRefresh => ()
    _ => fail("unmapped Run must not navigate to a made-up Chat")
  }
  let harness = p3_harness(model, 3000.0)
  assert_true(harness.has_text("Run detail"))
  assert_true(harness.has_text("Chat link"))
  assert_true(harness.has_text("Runtime handle rt_active → AgentSession asn_active"))
  assert_true(harness.has_text("Runtime handle rt_unknown · no canonical AgentSession yet"))
  // Chinese run detail keeps the same mapped canonical wording.
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = p3_harness(zh, 3000.0)
  assert_true(zh_harness.has_text("运行时句柄 rt_active → 智能体会话 asn_active"))
  assert_true(zh_harness.has_text("对话关联"))
}

///|
test "Artifacts resolve Chat and AgentSession through Run, Task or runtime handle" {
  let model = p3_run_model()
  let detail = model.task.detail.unwrap()
  assert_eq(detail.artifacts.length(), 4)
  let run_artifact = detail.artifacts[0]
  let runtime_artifact = detail.artifacts[1]
  let doc_artifact = detail.artifacts[2]
  let unmapped_artifact = detail.artifacts[3]
  assert_eq(artifact_link_session(model, run_artifact), "asn_active")
  assert_eq(artifact_link_chat(model, run_artifact), "cht_active")
  assert_eq(artifact_link_session(model, runtime_artifact), "asn_active")
  assert_eq(artifact_link_chat(model, runtime_artifact), "cht_active")
  assert_eq(artifact_link_session(model, doc_artifact), "asn_closed")
  assert_eq(artifact_link_chat(model, doc_artifact), "cht_closed")
  assert_eq(artifact_link_session(model, unmapped_artifact), "")
  assert_eq(artifact_link_chat(model, unmapped_artifact), "")
  let run_lines = artifact_link_lines(model, run_artifact)
  assert_true(run_lines.contains("Run · run_active · AgentSession · asn_active"))
  assert_true(run_lines.contains("Chat · Build Chat"))
  let runtime_lines = artifact_link_lines(model, runtime_artifact)
  assert_true(runtime_lines.contains("AgentSession · asn_active · Active"))
  assert_true(runtime_lines.contains("Runtime handle rt_active → AgentSession asn_active"))
  assert_true(runtime_lines.contains("Chat · Build Chat"))
  let doc_lines = artifact_link_lines(model, doc_artifact)
  assert_true(doc_lines.contains("AgentSession · asn_closed · Ended"))
  assert_true(doc_lines.contains("Chat · Closed Chat"))
  let unmapped_lines = artifact_link_lines(model, unmapped_artifact)
  assert_eq(unmapped_lines.length(), 1)
  assert_eq(unmapped_lines[0], "Runtime session · rt_unknown · no canonical AgentSession yet")
  match artifact_link_msg(model, run_artifact) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("Run-owned artifact lost its Chat boundary link")
  }
  match artifact_link_msg(model, doc_artifact) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_closed")
      assert_eq(session_id, "asn_closed")
    }
    _ => fail("document artifact must route through its Task to the Chat boundary")
  }
  match artifact_link_msg(model, unmapped_artifact) {
    InboxRefresh => ()
    _ => fail("unmapped artifact must fail closed without a made-up Chat link")
  }
  let harness = p3_harness(model, 3000.0)
  assert_true(harness.has_text("Run · run_active · AgentSession · asn_active"))
  assert_true(harness.has_text("AgentSession · asn_closed · Ended"))
  assert_true(harness.has_text("Runtime session · rt_unknown · no canonical AgentSession yet"))
  assert_true(p3_p3_has_prefix(harness, "Chat · Closed Chat"))
}

///|
test "Workroom focus bar marks the boundary, keeps history-only wording and clears" {
  let base = p3_base_model()
  let active_detail = p3_active_detail()
  let opened = update(base, OpenChatBoundary("cht_active", "asn_active"))
  assert_true(opened.page == Workroom)
  assert_eq(opened.selected_chat, "cht_active")
  assert_eq(opened.chat_focus_session, "asn_active")
  assert_eq(workroom_focus_bar_height(opened), 48.0)
  let (loaded, _) = update_full(opened, ChatOpened(active_detail))
  assert_eq(loaded.chat_focus_session, "asn_active")
  let cleared = update(loaded, ClearChatFocus)
  assert_eq(cleared.chat_focus_session, "")
  assert_eq(workroom_focus_bar_height(cleared), 0.0)
  assert_true(
    workroom_thread_height(cleared) - workroom_thread_height(loaded) == 48.0,
  )
  let composing = { ..loaded, composing_new_chat: true }
  assert_eq(workroom_focus_bar_height(composing), 0.0)
  let elsewhere = { ..loaded, page: Today }
  assert_eq(workroom_focus_bar_height(elsewhere), 0.0)
  // Focus matching follows the handoff body and restart boundary id.
  let handoff_body = @contracts.chat_agent_switch_boundary_body(
    "Ada · coding",
    "agn_p3",
    "asn_active",
    "Ada · coding",
    "agn_p3",
    "asn_next",
    "sha256:p3",
    "sha256:next",
  )
  let handoff = @contracts.ChatMessage::new(
    id="msg_p3_handoff",
    chat_id="cht_active",
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref="hnd_p3",
    body=handoff_body,
    digest=@contracts.chat_message_digest(handoff_body, "hnd_p3"),
    agent_session_id="",
    actor="host",
    created_at="2026-01-02T00:02:00Z",
  )
  let restart = @contracts.ChatMessage::new(
    id="msg_p3_restart",
    chat_id="cht_active",
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref="rst_p3",
    body="Session restarted for asn_next.",
    digest="sha256:restart",
    agent_session_id="asn_next",
    actor="host",
    created_at="2026-01-02T00:03:00Z",
  )
  let user = @contracts.ChatMessage::new(
    id="msg_p3_user",
    chat_id="cht_active",
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body="Ship the P3 audit.",
    digest="",
    created_at="2026-01-02T00:01:00Z",
  )
  assert_true(chat_message_matches_focus(loaded, handoff))
  assert_false(chat_message_matches_focus(loaded, restart))
  assert_false(chat_message_matches_focus(loaded, user))
  let next_focus = { ..loaded, chat_focus_session: "asn_next" }
  assert_true(chat_message_matches_focus(next_focus, handoff))
  assert_true(chat_message_matches_focus(next_focus, restart))
  assert_false(chat_message_matches_focus(next_focus, user))
  let with_messages = update(
    loaded,
    ChatMessagesLoaded("cht_active", [user, handoff, restart], false, ChatPageLatest),
  )
  let harness = p3_harness(with_messages, 1000.0)
  assert_true(harness.has_text("Focused boundary"))
  assert_true(harness.has_text("AgentSession · asn_active · Active"))
  assert_true(harness.has_text("Focused on this AgentSession and its handoff boundary."))
  assert_true(harness.has_text("Focused"))
  assert_true(harness.has_text("Agent handoff"))
  assert_true(harness.has_text("Clear focus"))
  harness.tap_text("Clear focus")
  assert_false(harness.has_text("Focused boundary"))
  assert_false(harness.has_text("Focused"))
  assert_true(harness.has_text("Agent handoff"))
}

///|
test "Workroom focus on an old or ended AgentSession states history only" {
  let base = p3_base_model()
  let switched_detail = p3_switched_detail()
  let opened = update(base, OpenChatBoundary("cht_switched", "asn_old"))
  assert_true(opened.page == Workroom)
  assert_true(chat_link_session_history(base, "cht_switched", "asn_old"))
  let (loaded, _) = update_full(opened, ChatOpened(switched_detail))
  assert_eq(loaded.chat_focus_session, "asn_old")
  let harness = p3_harness(loaded, 1000.0)
  assert_true(harness.has_text("Focused boundary"))
  assert_true(harness.has_text("AgentSession · asn_old"))
  assert_true(
    harness.has_text(
      "History only — old approvals cannot authorize a new AgentSession.",
    ),
  )
  let zh = update(loaded, SetLanguage(Chinese))
  let zh_harness = p3_harness(zh, 1000.0)
  assert_true(zh_harness.has_text("已定位边界"))
  assert_true(zh_harness.has_text("仅作历史记录 —— 旧审批不能授权新的智能体会话。"))
  assert_true(zh_harness.has_text("清除定位"))
  // An ended latest session (closed Chat) also reads as history.
  let closed_detail = p3_closed_detail()
  let closed_open = update(base, OpenChatBoundary("cht_closed", "asn_closed"))
  let (closed_loaded, _) = update_full(closed_open, ChatOpened(closed_detail))
  let closed_harness = p3_harness(closed_loaded, 1000.0)
  assert_true(closed_harness.has_text("AgentSession · asn_closed · Ended"))
  assert_true(
    closed_harness.has_text(
      "History only — old approvals cannot authorize a new AgentSession.",
    ),
  )
}

///|
test "Work feed rows route Chat-bound Decisions and Tasks to the session boundary" {
  let model = p3_base_model()
  let items = work_today_items(model)
  let mut decision_found : WorkItem? = None
  let mut task_found : WorkItem? = None
  for item in items {
    match item.decision {
      Some(record) if record.id == "dec_scope" => decision_found = Some(item)
      _ => ()
    }
    if item.kind == "task" && item.task_id == "tsk_old" {
      task_found = Some(item)
    }
  }
  let decision_item = match decision_found {
    Some(item) => item
    None => fail("scoped Decision did not join the Today feed")
  }
  assert_eq(decision_item.agent_session_id, "asn_active")
  match work_open_msg(decision_item, SelectPage(Tasks)) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_active")
      assert_eq(session_id, "asn_active")
    }
    _ => fail("Today Decision row must open the AgentSession boundary")
  }
  let task_item = match task_found {
    Some(item) => item
    None => fail("old-session Task did not join the Today feed")
  }
  assert_eq(task_item.agent_session_id, "asn_old")
  match work_open_msg(task_item, TaskSelect("tsk_old")) {
    OpenChatBoundary(chat_id, session_id) => {
      assert_eq(chat_id, "cht_switched")
      assert_eq(session_id, "asn_old")
    }
    _ => fail("Task feed row must open its historical AgentSession boundary")
  }
}

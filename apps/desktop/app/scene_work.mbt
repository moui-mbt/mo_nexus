///|
/// Sample work for `MONEXUS_SCENE_WORK=demo` screenshots: two Bots, Chats in
/// every state the feed tells apart, one Decision that waits for the owner
/// and three Tasks. Deterministic, and never written to the host.

///|
/// Plain Git review text seeded into scene models so a screenshot shows the
/// loaded review surface instead of a loading spinner that can never settle.
fn scene_git_status_text() -> String {
  "branch main\nM apps/desktop/app/workroom_view.mbt\n?? apps/desktop/app/desk_view.mbt"
}

///|
fn scene_git_diff_text() -> String {
  "@@ -12,3 +12,4 @@\n-  let draft = load()\n+  let draft = saved_version()\n+  verify()\n"
}

///|
fn scene_work_agent(
  id : String,
  bot_id : String,
  name : String,
  specialty : String,
) -> @contracts.AgentRecord {
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="dsh",
    args=["--profile", "acp"],
    model_profile="",
    hash="sha256:scene",
  )
  @contracts.AgentRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    bot_id~,
    name~,
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    specialty~,
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
/// A Chat with its Agent session in `state`; no session when that is empty.
fn scene_work_chat(
  id : String,
  bot_id : String,
  title : String,
  agent : @contracts.AgentRecord,
  state : String,
  updated_at : String,
) -> @contracts.ChatDetail {
  let chat = @contracts.ChatRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    title~,
    created_at="2026-12-01T00:00:00Z",
    project_id="prj_scene",
  )
  let session = if state == "" {
    None
  } else {
    Some(
      @contracts.AgentSession::new(
        id="asn_" + id,
        chat_id=id,
        agent_id=agent.id,
        runtime_session_id="rt_" + id,
        permission_snapshot_hash="sha256:scene",
        started_at="2026-12-01T00:00:00Z",
        workspace_id="wsp_scene",
        state~,
        worktree_id="",
      ),
    )
  }
  @contracts.ChatDetail::new(
    chat={ ..chat, updated_at },
    participants=[
      @contracts.ChatParticipant::new(
        chat_id=id,
        bot_id~,
        added_at="2026-12-01T00:00:00Z",
      ),
    ],
    active_agent_session=session,
    agent=Some(agent),
  )
}

///|
fn scene_work_task(
  id : String,
  title : String,
  goal : String,
  agent : @contracts.AgentRecord,
  status : String,
  assignee : String,
  updated_at : String,
) -> @contracts.TaskRecord {
  {
    ..@contracts.TaskRecord::new(
      id~,
      title~,
      goal~,
      parent_id="",
      project_id="prj_scene",
      agent_id=agent.id,
      workspace_id="wsp_scene",
      verify=[],
      created_at="2026-12-01T00:00:00Z",
      status~,
      assignee_bot_id=assignee,
    ),
    updated_at,
  }
}

///|
/// One saved document output for Today's rail scene. The host owns the
/// projection; this fixture just gives the rail one honest saved version.
fn scene_work_output(
  id : String,
  task_id : String,
  title : String,
  created_at : String,
) -> @contracts.ArtifactRecord {
  @contracts.ArtifactRecord::new(
    id~,
    session_id="",
    kind=@contracts.ARTIFACT_KIND_DOCUMENT,
    uri="/state/tasks/" + task_id + "/outputs/" + id + ".md",
    digest="sha256:scene",
    size=420,
    media_type=@contracts.ARTIFACT_MEDIA_MARKDOWN,
    created_at~,
    task_id~,
    title~,
    version=1,
  )
}

///|
fn scene_work_trigger(
  id : String,
  name : String,
  kind : String,
  target : @contracts.TriggerTarget,
  source : @contracts.TriggerSource,
  enabled : Bool,
  resolved_tz : String,
  expires_at : String,
) -> @contracts.TriggerRecord {
  @contracts.TriggerRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    name~,
    kind~,
    target~,
    source~,
    config_hash="sha256:scene",
    created_by="owner",
    created_at="2026-12-12T00:00:00Z",
    active_from_seq=0L,
    enabled~,
    expires_at~,
    resolved_tz~,
  )
}

///|
///|
/// Deterministic Run detail for `MONEXUS_SCENE_RUN=demo` screenshots: a
/// Chat-linked Run whose runtime handle must be mapped to the canonical
/// AgentSession, plus a Run-owned artifact that carries only the runtime handle.
fn scene_run_model(model : Model) -> Model {
  let day = "2026-12-12T"
  let run = {
    ..@contracts.RunRecord::new(
      id="run_scene_compare",
      task_id="tsk_scene_handoff",
      agent_id="agn_scene_planner",
      machine_id="",
      workspace_id="wsp_scene",
      worktree_id="",
      mode=@contracts.RUN_MODE_AGENT,
      command="",
      prompt="Compare the three pricing pages and hand over a table.",
      idempotency_key="scene-compare",
      created_at=day + "10:39:00Z",
      chat_id="cht_scene_compare",
      agent_session_id="asn_cht_scene_compare",
    ),
    session_id: "rt_scene_compare",
    status: @contracts.RUN_STATUS_SUCCEEDED,
    exit_code: 0,
    output_summary: "Three pricing pages compared in one table.",
    started_at: day + "10:39:05Z",
    finished_at: day + "10:42:20Z",
    updated_at: day + "10:42:20Z",
  }
  let artifact = @contracts.ArtifactRecord::new(
    id="art_scene_run_log",
    session_id="rt_scene_compare",
    run_id=run.id,
    kind="run_log",
    uri="/state/runs/run_scene_compare/run.log",
    digest="sha256:scene",
    size=1280,
    media_type=@contracts.ARTIFACT_MEDIA_TEXT,
    created_at=day + "10:42:25Z",
    title="Pricing compare run log",
  )
  let detail : @contracts.RunDetail = {
    run,
    evidence: [],
    artifacts: [artifact],
    diff: "",
  }
  let model = update(model, SelectPage(Tasks))
  let model = update(model, TaskSelect("tsk_scene_handoff"))
  let model = update(model, RunsLoaded([run]))
  let model = update(model, RunSelect(run.id))
  update(model, RunDetailLoaded(detail))
}

///|
fn scene_work_model(model : Model) -> Model {
  let research = scene_bot(
    "bot_scene_research",
    "Research",
    @contracts.BOT_CREATE_POLICY_AUTO,
    "",
  )
  let writer = scene_bot(
    "bot_scene_writer",
    "Writer",
    @contracts.BOT_CREATE_POLICY_AUTO,
    "",
  )
  let planner = scene_work_agent(
    "agn_scene_planner",
    research.id,
    "Research · planner",
    "Collects sources, compares options and produces tables and briefings.",
  )
  let reviewer = scene_work_agent(
    "agn_scene_reviewer",
    research.id,
    "Research · reviewer",
    "Checks every claim against its source.",
  )
  let drafter = scene_work_agent(
    "agn_scene_drafter",
    writer.id,
    "Writer · drafter",
    "Drafts and revises documents until they are ready to publish.",
  )
  let day = "2026-12-12T"
  let chats = [
    scene_work_chat(
      "cht_scene_compare",
      research.id,
      "Competitor price comparison",
      planner,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      day + "10:42:00Z",
    ),
    scene_work_chat(
      "cht_scene_waiting",
      research.id,
      "Pricing pages behind a login",
      reviewer,
      @contracts.AGENT_SESSION_STATE_WAITING,
      day + "10:31:00Z",
    ),
    scene_work_chat(
      "cht_scene_brief",
      writer.id,
      "Weekly briefing draft",
      drafter,
      @contracts.AGENT_SESSION_STATE_ACTIVE,
      day + "10:18:00Z",
    ),
    scene_work_chat(
      "cht_scene_failed",
      research.id,
      "Collect this week's prices",
      planner,
      @contracts.AGENT_SESSION_STATE_FAILED,
      day + "09:55:00Z",
    ),
    scene_work_chat(
      "cht_scene_morning",
      research.id,
      "Morning brief, 12 December",
      planner,
      @contracts.AGENT_SESSION_STATE_ENDED,
      day + "08:03:00Z",
    ),
    scene_work_chat(
      "cht_scene_november",
      research.id,
      "Feature comparison, November",
      planner,
      @contracts.AGENT_SESSION_STATE_ENDED,
      "2026-12-09T15:20:00Z",
    ),
  ]
  let decision = @contracts.DecisionRecord::new(
    id="dec_scene_sites",
    kind=@contracts.DECISION_KIND_PERMISSION,
    title="Open three paid pricing pages",
    detail="competitor-a.com/pricing, competitor-b.com/pricing",
    session_id="asn_cht_scene_waiting",
    agent_id=reviewer.id,
    options=[
      @contracts.DecisionOption::new(option_id="reject", name="Reject", kind="reject"),
      @contracts.DecisionOption::new(
        option_id="allow_once",
        name="Allow",
        kind="approve",
      ),
    ],
    created_at=day + "10:31:00Z",
  ).with_project_scope(
    project_id="prj_scene",
    bot_id=research.id,
    chat_id="cht_scene_waiting",
    agent_session_id="asn_cht_scene_waiting",
    risk="medium",
  )
  // The Bot's reply this handoff is waiting on. The desk uses it as the
  // draft before any output has been saved (ADR-0023 §4), and the Task's
  // summary mirrors what host settlement records from the reply.
  let compare_reply = @contracts.ChatMessage::new(
    id="msg_scene_compare_reply",
    chat_id="cht_scene_compare",
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="# 三家定价对比\n\n| 竞品 | 入门版 | 团队版 |\n| --- | --- | --- |\n| A | $12 | $29 |\n| B | $10 | $24 |\n| C | $15 | $35 |\n\n三家都按席位计费；B 的团队版最便宜，但导出要另付费。建议先按 B 的表格做初稿，再补 A、C 的差异。",
    digest="",
    created_at=day + "10:42:20Z",
  )
  let tasks = [
    scene_work_task(
      "tsk_scene_brief",
      "Competitor morning brief",
      "Every morning at 08:00, collect the night's price changes.",
      planner,
      @contracts.TASK_STATUS_PLANNED,
      research.id,
      day + "07:00:00Z",
    ),
    scene_work_task(
      "tsk_scene_login",
      "Fix the Safari login error",
      "Reproduce, fix and verify the login report.",
      drafter,
      @contracts.TASK_STATUS_RUNNING,
      writer.id,
      day + "09:40:00Z",
    ),
    {
      ..scene_work_task(
        "tsk_scene_snapshot",
        "Pricing snapshot, 11 December",
        "Save one table of all tracked prices.",
        planner,
        @contracts.TASK_STATUS_SUCCEEDED,
        research.id,
        "2026-12-11T18:00:00Z",
      ),
      chat_id: "cht_scene_morning",
      agent_session_id: "asn_cht_scene_morning",
    },
    // ADR-0022: a chat handoff waiting for the owner. Tapping its row opens
    // the Chat, where the acceptance bar lives.
    {
      ..scene_work_task(
        "tsk_scene_handoff",
        "Compare the three pricing pages",
        "Collect current prices, compare them in one table, and hand over.",
        planner,
        @contracts.TASK_STATUS_WAITING_APPROVAL,
        research.id,
        day + "10:42:30Z",
      ),
      chat_id: "cht_scene_compare",
      agent_session_id: "asn_cht_scene_compare",
      accept_mode: @contracts.TASK_ACCEPT_MODE_HUMAN,
      result_summary: compare_reply.body,
    },
  ]
  let model = update(model, BotsLoaded([research, writer]))
  let model = update(model, BotAgentsLoaded(research.id, [planner, reviewer]))
  let model = update(model, ProjectCatalogLoaded([scene_team_project()]))
  let model = update(model, ProjectWorkspaces([scene_team_workspace()]))
  let model = update(
    model,
    ProjectMembershipsLoaded([
      @contracts.ProjectMembership::new(
        project_id="prj_scene",
        bot_id=research.id,
        added_at="2026-01-01T00:00:00Z",
      ),
      @contracts.ProjectMembership::new(
        project_id="prj_scene",
        bot_id=writer.id,
        added_at="2026-01-01T00:00:00Z",
      ),
    ]),
  )
  let model = update(model, ChatsLoaded(chats))
  let model = update(model, TasksLoaded(tasks))
  let snapshot_output = scene_work_output(
    "art_scene_snapshot_v1",
    "tsk_scene_snapshot",
    "Pricing snapshot.md",
    "2026-12-11T18:00:10Z",
  )
  let model = update(model, RecentOutputsLoaded([snapshot_output]))
  let model = update(model, OpenBotDetail(research.id))
  let model = update(
    model,
    BotRecentOutputsLoaded(research.id, [snapshot_output]),
  )
  let memory_text = "# Shared Bot memory\n\n- 对比表默认按价格从低到高排\n- 付费墙后的价格标「需登录」，不估算\n- 晨报只列有变化的 5 家\n"
  let model = update(
    model,
    BotMemoryLoaded(
      research.id,
      @contracts.BotMemoryReadResult::{
        bot_id: research.id,
        content: memory_text,
        bytes: memory_text.length(),
        digest: "fnv-scene-memory",
      },
    ),
  )
  // A Memory-tab screenshot opens the editor on the same Bot instead of the
  // Home rail; the seeded memory is already loaded, so it paints the editor
  // rather than a loading message.
  let model = match @env.get_env_var("MONEXUS_SCENE_BOT_TAB") {
    Some(value) if value.to_lower() == "memory" => update(model, SelectBotTab(BotMemory))
    _ => model
  }
  // The Bot home is the fixture's default, but a page scene such as
  // `MONEXUS_SCENE_PAGE=today` keeps the page it asked for. A Tasks scene
  // opens the chat handoff so its acceptance block is drawn.
  let model = match @env.get_env_var("MONEXUS_SCENE_PAGE") {
    Some(value) if !value.contains("/") => {
      let page = Page::from_label(value)
      let model = update(model, SelectPage(page))
      match page {
        Tasks => update(model, TaskSelect("tsk_scene_handoff"))
        _ => model
      }
    }
    _ => model
  }
  // A Workroom scene opens its selected Chat, then settles the Git review it
  // would ask the host for: a screenshot fixture has no host to answer.
  let model = if model.page == Workroom && model.selected_chat != "" {
    match chat_detail_by_id(model.chat_details, model.selected_chat) {
      Some(detail) => {
        let opened = update(model, ChatOpened(detail))
        let workspace_id = opened.chat_git_review_workspace
        let worktree_id = opened.chat_git_review_worktree
        let status_loaded = update(
          opened,
          ChatGitStatusLoaded(workspace_id, worktree_id, scene_git_status_text()),
        )
        update(
          status_loaded,
          ChatGitDiffLoaded(workspace_id, worktree_id, "", scene_git_diff_text()),
        )
      }
      None => model
    }
  } else {
    model
  }
  let model = { ..model, chat_messages: [compare_reply], chat_messages_chat: "cht_scene_compare", chat_messages_loaded: true }
  // W5 screenshot route: open the creation desk on one chat Task and settle
  // its (empty) saved output list, so the header reads "Not saved yet".
  let model = match @env.get_env_var("MONEXUS_SCENE_DESK") {
    Some(value) if value.trim() != "" => {
      let task_id = value.trim().to_owned()
      let opened = update(model, DeskOpen(task_id))
      let (loaded, _) = update_full(opened, DeskArtifactsLoaded(task_id, []))
      loaded
    }
    _ => model
  }
  let model = match @env.get_env_var("MONEXUS_SCENE_DESK_EDIT") {
    Some(value) if value != "" && value != "0" => update(model, DeskEdit(true))
    _ => model
  }
  let triggers : Array[@contracts.TriggerRecord] = match
    @env.get_env_var("MONEXUS_SCENE_TRIGGERS") {
    Some(value) if value.to_lower() == "demo" => [
      scene_work_trigger(
        "trig_scene_brief",
        "Competitor morning brief",
        @contracts.TRIGGER_TYPE_SCHEDULE,
        @contracts.TriggerTarget::new(
          title_template="Competitor morning brief",
          agent_id=planner.id,
          workspace_id="wsp_scene",
          project_id="prj_scene",
          start_run=true,
        ),
        @contracts.TriggerSource::new(
          schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_DAILY,
          at="08:00",
          timezone="Asia/Shanghai",
        ),
        true,
        "Asia/Shanghai",
        "",
      ),
      scene_work_trigger(
        "trig_scene_pricing",
        "Pricing page watch",
        @contracts.TRIGGER_TYPE_EVENT,
        @contracts.TriggerTarget::new(
          title_template="Pricing page changed",
          agent_id=reviewer.id,
          workspace_id="wsp_scene",
          project_id="prj_scene",
          start_run=false,
        ),
        @contracts.TriggerSource::new(
          event_type="workspace.changed",
          subject_prefix="pricing/",
        ),
        true,
        "",
        "",
      ),
      scene_work_trigger(
        "trig_scene_legacy_poll",
        "Legacy price poll",
        @contracts.TRIGGER_TYPE_SCHEDULE,
        @contracts.TriggerTarget::new(
          title_template="Price poll",
          agent_id=planner.id,
          workspace_id="wsp_scene",
          project_id="prj_scene",
          start_run=false,
        ),
        @contracts.TriggerSource::new(
          schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_EVERY,
          interval_minutes=30,
          timezone="UTC",
        ),
        false,
        "",
        "",
      ),
      scene_work_trigger(
        "trig_scene_weekly",
        "Weekly briefing draft",
        @contracts.TRIGGER_TYPE_SCHEDULE,
        @contracts.TriggerTarget::new(
          title_template="Weekly briefing draft",
          agent_id=drafter.id,
          workspace_id="wsp_scene",
          project_id="prj_scene",
          start_run=true,
        ),
        @contracts.TriggerSource::new(
          schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_WEEKLY,
          weekday=2,
          at="10:00",
          timezone="Asia/Shanghai",
        ),
        true,
        "Asia/Shanghai",
        "",
      ),
    ]
    _ => []
  }
  let model = update(model, TriggersLoaded(triggers, 1_797_069_600_000L))
  // A real window loads every waiting Decision through `decision.list`; the
  // scene starts from the Chat Decision and includes any Team Decision the
  // Team fixture holds, so Today and Bot homes show Team Plan approvals too.
  let inbox_decisions = model.inbox.decisions.copy()
  inbox_decisions.push(decision)
  for team_decision in model.team.decisions {
    inbox_decisions.push(team_decision)
  }
  let model = {
    ..model,
    team: { ..model.team, teams_loaded: true, teams_error: "" },
    inbox: { ..model.inbox, decisions: inbox_decisions },
  }
  // Screenshot route: a Chat-linked Run detail with a runtime-only artifact.
  let model = match @env.get_env_var("MONEXUS_SCENE_RUN") {
    Some(value) if value.to_lower() == "demo" => scene_run_model(model)
    _ => model
  }
  // Screenshot route: open the full Decision detail sheet over the page so
  // the sheet itself can be reviewed in both languages. It runs after the
  // decisions are loaded, so the sheet shows the record instead of asking for
  // a refresh.
  match @env.get_env_var("MONEXUS_SCENE_DECISION") {
    Some(value) if value.trim() != "" =>
      update(model, InboxOpenDecision(value.trim().to_owned()))
    _ => model
  }
}

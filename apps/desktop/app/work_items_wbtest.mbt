///|
/// The work feed (`work_items.mbt`) and the Bot home built on it
/// (`bot_home_view.mbt`). The sample work of `MONEXUS_SCENE_WORK=demo` is the
/// fixture, so the tests and the screenshots check the same rows.

///|
fn work_test_harness(model : Model) -> @test_support.WidgetHarness {
  @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (model, @moui.Effect::none()),
      update=(current, msg) => (update(current, msg), @moui.Effect::none()),
      view=(model, environment) => view(model, environment),
    ),
    width=1280.0,
    height=800.0,
  )
}

///|
/// The sample work, loaded the way a real window would load it.
fn work_test_scene() -> Model {
  scene_work_model(Model::new())
}

///|
/// The Needs you row an unbound Decision produces on 今日.
fn work_test_decision_item(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> WorkItem raise {
  let scoped = {
    ..model,
    inbox: { ..model.inbox, decisions: [decision] },
  }
  let found : Array[WorkItem] = []
  for item in work_items_in_group(work_today_items(scoped), NeedsYou) {
    if item.kind == "decision" {
      found.push(item)
    }
  }
  if found.is_empty() {
    fail("Decision did not join 今日 Needs you")
  }
  found[0]
}

///|
test "the feed sorts each source into the group the owner expects" {
  let model = work_test_scene()
  let items = work_bot_items(model, active_bot_identity(model))
  assert_eq(work_items_count(items, NeedsYou), 3)
  assert_eq(work_items_count(items, Running), 1)
  assert_eq(work_items_count(items, Planned), 1)
  assert_eq(work_items_count(items, Closed), 3)
  let needs = work_items_in_group(items, NeedsYou)
  // Newest first: the chat handoff waiting for review, then the Decision,
  // then the failed session.
  assert_eq(needs[0].kind, "task")
  assert_eq(needs[0].task_id, "tsk_scene_handoff")
  assert_eq(needs[0].chat_id, "cht_scene_compare")
  assert_eq(needs[0].tag, "Needs review")
  assert_eq(needs[1].kind, "decision")
  assert_eq(needs[1].decision.map(record => record.id), Some("dec_scene_sites"))
  assert_eq(needs[2].status, @contracts.AGENT_SESSION_STATE_FAILED)
  assert_eq(needs[2].chat_id, "cht_scene_failed")
  // A Chat with a pending Decision is listed once, as 需要你.
  let running = work_items_in_group(items, Running)
  assert_eq(running.length(), 1)
  assert_eq(running[0].chat_id, "cht_scene_compare")
  assert_eq(running[0].tag, "Running")
  let planned = work_items_in_group(items, Planned)
  assert_eq(planned[0].kind, "task")
  assert_eq(planned[0].task_id, "tsk_scene_brief")
  for item in work_items_in_group(items, Closed) {
    assert_true(item.chat_id != "cht_scene_waiting")
  }
}

///|
test "the feed of one Bot leaves other Bots' work out" {
  let model = work_test_scene()
  let writer = bot_by_id(model.bots, "bot_scene_writer").unwrap()
  let items = work_items_for(model, writer.id, [])
  assert_eq(work_items_count(items, Running), 1)
  assert_eq(work_items_in_group(items, Running)[0].chat_id, "cht_scene_brief")
  assert_eq(work_items_count(items, NeedsYou), 0)
  assert_eq(work_items_count(items, Closed), 0)
}

///|
test "the Today feed lists every Bot and names the Bot on each row" {
  let model = work_test_scene()
  let items = work_today_items(model)
  assert_eq(work_items_count(items, NeedsYou), 3)
  // Two live Chats and the running Task.
  assert_eq(work_items_count(items, Running), 3)
  assert_eq(work_items_count(items, Planned), 1)
  assert_eq(work_items_count(items, Closed), 3)
  let detail = work_row_detail(model, items[0], true)
  assert_true(detail.contains("Research") || detail.contains("Writer"))
  // A row of a single Bot's home does not repeat the Bot's name.
  let research = active_bot_identity(model)
  assert_eq(
    work_row_detail(model, work_items_in_group(items, Running)[0], false),
    work_items_in_group(items, Running)[0].detail,
  )
  assert_true(research.id == "bot_scene_research")
}

///|
test "a chat Task's Today row previews its Bot summary as prose" {
  let model = work_test_scene()
  let items = work_items_in_group(work_today_items(model), NeedsYou)
  let handoff = items[0]
  // The fixture reply is Markdown; the feed row carries clean prose only.
  assert_true(handoff.detail.contains("三家定价对比"))
  assert_true(handoff.detail.contains("三家都按席位计费"))
  assert_false(handoff.detail.contains("#"))
  assert_false(handoff.detail.contains("|"))
  let line = work_row_detail(model, handoff, true)
  assert_true(line.has_prefix("Research · "))
  assert_false(line.contains("|"))
  // An ordinary command Task keeps its run tally as the row detail.
  let plain = task_by_id(
    work_test_scene().task.tasks,
    "tsk_scene_snapshot",
  ).unwrap()
  assert_eq(
    work_task_item(
      model,
      { ..plain, result_summary: "1/1 runs succeeded" },
      "bot_scene_research",
    ).detail,
    "1/1 runs succeeded",
  )
}

///|
test "a Task is a Bot's only by assignment or through a listed Agent" {
  let model = work_test_scene()
  let planner = agent_record_by_id(model.bot_agents, "agn_scene_planner").unwrap()
  let assigned = scene_work_task(
    "tsk_assigned",
    "Assigned to Research",
    "",
    planner,
    @contracts.TASK_STATUS_PLANNED,
    "bot_scene_research",
    "2026-12-12T07:00:00Z",
  )
  assert_true(work_task_belongs_to_bot(model, assigned, "bot_scene_research"))
  assert_false(work_task_belongs_to_bot(model, assigned, "bot_scene_writer"))
  let by_agent = scene_work_task(
    "tsk_by_agent",
    "Through the planner",
    "",
    planner,
    @contracts.TASK_STATUS_PLANNED,
    "",
    "2026-12-12T07:00:00Z",
  )
  // Research's Agents are the loaded list.
  assert_true(work_task_belongs_to_bot(model, by_agent, "bot_scene_research"))
  assert_false(work_task_belongs_to_bot(model, by_agent, "bot_scene_writer"))
  let stranger = scene_work_task(
    "tsk_stranger",
    "Someone else's Task",
    "",
    {
      ..planner,
      id: "agn_scene_nobody",
      bot_id: "bot_scene_writer",
    },
    @contracts.TASK_STATUS_PLANNED,
    "",
    "2026-12-12T07:00:00Z",
  )
  assert_false(work_task_belongs_to_bot(model, stranger, "bot_scene_research"))
}

///|
test "a Task's status decides its group and tag" {
  let model = work_test_scene()
  let planner = agent_record_by_id(model.bot_agents, "agn_scene_planner").unwrap()
  let statuses = [
    (@contracts.TASK_STATUS_RUNNING, Running),
    (@contracts.TASK_STATUS_WAITING_APPROVAL, NeedsYou),
    (@contracts.TASK_STATUS_WAITING_OWNER, NeedsYou),
    (@contracts.TASK_STATUS_BLOCKED, NeedsYou),
    (@contracts.TASK_STATUS_DRAFT, Planned),
    (@contracts.TASK_STATUS_PLANNED, Planned),
    (@contracts.TASK_STATUS_READY, Planned),
    (@contracts.TASK_STATUS_SUCCEEDED, Closed),
    (@contracts.TASK_STATUS_FAILED, Closed),
    (@contracts.TASK_STATUS_CANCELLED, Closed),
  ]
  for pair in statuses {
    let (status, group) = pair
    let task = scene_work_task(
      "tsk_" + status,
      "Task",
      "",
      planner,
      status,
      "bot_scene_research",
      "2026-12-12T07:00:00Z",
    )
    let item = work_task_item(model, task, "bot_scene_research")
    assert_true(item.group == group)
    assert_true(item.tag != "")
  }
}

///|
test "answering from a row sends the option and no text" {
  let model = update(Model::new(), InboxText("typed in the Inbox"))
  let (next, commands) = update_full(model, WorkAnswer("dec_1", "allow_once"))
  assert_eq(commands.length(), 2)
  match commands[0] {
    DecisionRespond(decision_id, option_id, text, actor) => {
      assert_eq(decision_id, "dec_1")
      assert_eq(option_id, "allow_once")
      assert_eq(text, "")
      assert_eq(actor, "owner")
    }
    _ => fail("expected DecisionRespond")
  }
  match commands[1] {
    DecisionList("") => ()
    _ => fail("expected the Inbox to refresh")
  }
  assert_true(next.inbox.message != "")
}

///|
test "a Bot home lists its work with inline answers and opens a row's Chat" {
  let harness = work_test_harness(work_test_scene())
  // The header says what the Bot is doing and counts what the home lists.
  assert_true(harness.has_text("Running"))
  assert_true(harness.has_text("Running 1 · needs you 3 · 5 Chats"))
  assert_true(
    harness.has_text(
      "Collects sources, compares options and produces tables and briefings.",
    ),
  )
  assert_true(harness.has_text("Open three paid pricing pages"))
  assert_true(harness.has_text("Allow"))
  assert_true(harness.has_text("Reject"))
  assert_true(harness.has_text("Failed"))
  assert_true(harness.has_text("Competitor price comparison"))
  assert_true(harness.has_text("Competitor morning brief"))
  assert_true(harness.has_text("View and edit"))
  harness.tap_text("Competitor price comparison")
  assert_true(harness.has_text("Work thread"))
}

///|
test "the rail shows what runs now and keeps the id under Advanced" {
  let model = work_test_scene()
  let items = work_bot_items(model, active_bot_identity(model))
  let running = work_items_in_group(items, Running)
  assert_eq(running.length(), 1)
  assert_eq(running[0].title, "Competitor price comparison")
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Now"))
  assert_true(harness.has_text("Advanced"))
  assert_true(harness.has_text("Bot ID"))
}

///|
test "an unbound Team Decision joins Today and its lead Bot's Needs you feed" {
  let state = scene_team_state("demo")
  let decision = if state.decisions.is_empty() {
    fail("scene Team Decision missing")
  } else {
    state.decisions[0]
  }
  let model = {
    ..Model::new(),
    bots: scene_team_bots(),
    bots_loaded: true,
    team: state,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  let today = work_items_in_group(work_today_items(model), NeedsYou)
  assert_eq(today.length(), 1)
  let item = today[0]
  assert_eq(item.kind, "decision")
  assert_eq(item.id, "decision:dec_scene_plan")
  assert_eq(item.decision.map(record => record.id), Some("dec_scene_plan"))
  assert_eq(item.bot_id, "bot_scene_lead")
  assert_eq(item.chat_id, "")
  assert_eq(item.detail, "Team Fix CI")
  assert_eq(item.team_id, "tm_scene")
  assert_eq(item.plan_id, "pln_scene")
  assert_eq(item.decision_kind, @contracts.DECISION_KIND_PLAN_APPROVAL)
  assert_eq(work_row_detail(model, item, true), "Planner · Team Fix CI")
  // The lead Bot's home carries the Team Plan approval; a worker's does not.
  let lead = bot_identity_for(model, scene_team_bots()[0])
  let worker = bot_identity_for(model, scene_team_bots()[1])
  assert_eq(work_items_count(work_bot_items(model, lead), NeedsYou), 1)
  assert_eq(work_items_count(work_bot_items(model, worker), NeedsYou), 0)
  // Chinese names the Team as 团队, not raw Team.
  let zh = update(model, SetLanguage(Chinese))
  let zh_item = work_items_in_group(work_today_items(zh), NeedsYou)[0]
  assert_eq(zh_item.detail, "团队 Fix CI")
}

///|
test "unbound Decisions route to their Team cockpit or the Decision sheet" {
  let model = work_test_scene()
  let plan_decision = @contracts.DecisionRecord::new(
    id="dec_plan",
    kind=@contracts.DECISION_KIND_PLAN_APPROVAL,
    title="Approve Plan",
    detail="",
    session_id="",
    agent_id="",
    options=[],
    created_at="2026-12-12T10:00:00Z",
  ).with_team_scope(team_id="tm_scene", plan_id="pln_scene", plan_hash="sha256:x")
  let item = work_test_decision_item(model, plan_decision)
  match work_open_msg(item, SelectPage(Tasks)) {
    TeamOpenNow(team_id, tab, review, plan_id) => {
      assert_eq(team_id, "tm_scene")
      assert_true(tab == TeamPlan)
      assert_false(review)
      assert_eq(plan_id, "pln_scene")
    }
    _ => fail("expected Team Plan cockpit")
  }
  let review_item = work_test_decision_item(
    model,
    { ..plan_decision, kind: @contracts.DECISION_KIND_REVIEW },
  )
  match work_open_msg(review_item, SelectPage(Tasks)) {
    TeamOpenNow(team_id, tab, review, plan_id) => {
      assert_eq(team_id, "tm_scene")
      assert_true(tab == TeamWorkReview)
      assert_true(review)
      assert_eq(plan_id, "pln_scene")
    }
    _ => fail("expected Team Work & Review cockpit")
  }
  let owner_item = work_test_decision_item(
    model,
    { ..plan_decision, team_id: "", plan_id: "", plan_hash: "", review_hash: "" },
  )
  match work_open_msg(owner_item, SelectPage(Tasks)) {
    InboxOpenDecision(decision_id) => assert_eq(decision_id, "dec_plan")
    _ => fail("expected the Decision sheet for an unbound owner-level Decision")
  }
}

///|
test "Today shows a Team Plan Decision and routes its row and Review action" {
  let state = scene_team_state("demo")
  let decision = state.decisions[0]
  let model = {
    ..Model::new(),
    page: Today,
    bots: scene_team_bots(),
    bots_loaded: true,
    team: state,
    inbox: { ..InboxState::new(), decisions: [decision] },
  }
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Approve Plan v2: Fix CI"))
  assert_true(harness.has_text("Planner · Team Fix CI"))
  assert_true(harness.has_text("Review"))
  // The row opens the Team cockpit on the Plan tab.
  harness.tap_text("Approve Plan v2: Fix CI")
  assert_true(harness.has_text("Teams / Fix CI"))
  assert_true(harness.has_text("Plan"))
  // Review spells the whole Decision out in the detail sheet over Today;
  // it does not leave Today for a separate Inbox page.
  let review_harness = work_test_harness(model)
  review_harness.tap_text("Review")
  assert_true(review_harness.has_text("Decision details"))
  assert_true(review_harness.has_text("Approve Plan v2: Fix CI"))
  assert_true(review_harness.has_text("nodes=3 edges=2 risk=low"))
  assert_true(review_harness.has_text("Answer with text"))
  assert_false(review_harness.has_text("Approvals"))
  review_harness.tap_text("Close")
  assert_false(review_harness.has_text("Decision details"))
  assert_true(review_harness.has_text("Approve Plan v2: Fix CI"))
}

///|
test "a Decision with more than two options opens the full detail sheet" {
  let model = work_test_scene()
  let decision = @contracts.DecisionRecord::new(
    id="dec_many",
    kind=@contracts.DECISION_KIND_APPROVAL,
    title="Three ways",
    detail="",
    session_id="",
    agent_id="",
    options=[
      @contracts.DecisionOption::new(option_id="a", name="A", kind=""),
      @contracts.DecisionOption::new(option_id="b", name="B", kind=""),
      @contracts.DecisionOption::new(option_id="c", name="C", kind=""),
    ],
    created_at="2026-12-12T10:00:00Z",
  )
  let views = work_answer_views(model, decision)
  assert_eq(views.length(), 1)
  assert_eq(work_answer_views(model, { ..decision, options: [] }).length(), 1)
  // Two options: the refusal first, the one that lets work go on last.
  let two = work_answer_views(
    model,
    {
      ..decision,
      options: [
        @contracts.DecisionOption::new(option_id="approve", name="Approve", kind=""),
        @contracts.DecisionOption::new(option_id="reject", name="Reject", kind=""),
      ],
    },
  )
  assert_eq(two.length(), 2)
}

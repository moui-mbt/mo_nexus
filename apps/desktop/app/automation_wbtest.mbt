///|
/// Host trigger projection (`trigger.list`) → Bot home automations. The demo
/// work scene is the fixture for the Bot-page tests; these trigger records are
/// the one input a test has to supply because a screenshot scene seeds them
/// only under `MONEXUS_SCENE_TRIGGERS=demo`.

///|
fn automation_test_record(
  id : String,
  name : String,
  kind : String,
  target : @contracts.TriggerTarget,
  source : @contracts.TriggerSource,
  enabled : Bool,
  expires_at : String,
  resolved_tz : String,
) -> @contracts.TriggerRecord {
  @contracts.TriggerRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    name~,
    kind~,
    target~,
    source~,
    config_hash="sha256:test",
    created_by="owner",
    created_at="2026-12-12T00:00:00Z",
    active_from_seq=0L,
    enabled~,
    expires_at~,
    resolved_tz~,
  )
}

///|
fn automation_target(
  title_template : String,
  agent_id : String,
  start_run : Bool,
) -> @contracts.TriggerTarget {
  @contracts.TriggerTarget::new(
    title_template~,
    agent_id~,
    workspace_id="wsp_scene",
    project_id="prj_scene",
    start_run~,
  )
}

///|
fn automation_daily(name : String, at : String, agent_id : String) -> @contracts.TriggerRecord {
  automation_test_record(
    "trig_" + name,
    name,
    @contracts.TRIGGER_TYPE_SCHEDULE,
    automation_target(name, agent_id, true),
    @contracts.TriggerSource::new(
      schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_DAILY,
      at~,
      timezone="Asia/Shanghai",
    ),
    true,
    "",
    "Asia/Shanghai",
  )
}

///|
test "trigger copy names cadence, target and quiet hint in both languages" {
  let daily = automation_daily("Competitor morning brief", "08:00", "agent_1")
  assert_eq(trigger_title(English, daily), "Competitor morning brief")
  assert_eq(
    trigger_cadence_text(English, daily),
    "Daily 08:00 (Asia/Shanghai)",
  )
  assert_eq(
    trigger_cadence_text(Chinese, daily),
    "每天 08:00 (Asia/Shanghai)",
  )
  // The row heading already carries the name, so the hint stays quiet.
  assert_eq(trigger_target_hint(English, daily), "Starts a Run")
  assert_eq(trigger_target_hint(Chinese, daily), "自动开始运行")
  // A UTC schedule stays quiet about the zone; a weekday is ISO 1..7.
  let weekly = automation_test_record(
    "trig_weekly",
    "Monday planning",
    @contracts.TRIGGER_TYPE_SCHEDULE,
    automation_target("Monday planning", "agent_1", false),
    @contracts.TriggerSource::new(
      schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_WEEKLY,
      weekday=1,
      at="09:30",
    ),
    true,
    "",
    "",
  )
  assert_eq(trigger_cadence_text(English, weekly), "Every Monday at 09:30")
  assert_eq(trigger_cadence_text(Chinese, weekly), "每周一 09:30")
  let sunday = {
    ..weekly,
    source: { ..weekly.source, weekday: 7, at: "18:00", timezone: "Asia/Shanghai" },
    resolved_tz: "Asia/Shanghai",
  }
  assert_eq(
    trigger_cadence_text(English, sunday),
    "Every Sunday at 18:00 (Asia/Shanghai)",
  )
  assert_eq(
    trigger_cadence_text(Chinese, sunday),
    "每周日 18:00 (Asia/Shanghai)",
  )
  // Every intervals read as time units rather than raw minutes.
  let every = @contracts.TriggerSource::new(
    schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_EVERY,
  )
  let one_minute = automation_test_record(
    "trig_minute",
    "Minute pulse",
    @contracts.TRIGGER_TYPE_SCHEDULE,
    automation_target("Minute pulse", "agent_1", false),
    { ..every, interval_minutes: 1 },
    true,
    "",
    "",
  )
  assert_eq(trigger_cadence_text(English, one_minute), "Every minute")
  assert_eq(trigger_cadence_text(Chinese, one_minute), "每分钟")
  let hourly = {
    ..one_minute,
    source: { ..one_minute.source, interval_minutes: 60 },
  }
  assert_eq(trigger_cadence_text(English, hourly), "Every hour")
  assert_eq(trigger_cadence_text(Chinese, hourly), "每小时")
  let two_hours = {
    ..one_minute,
    source: { ..one_minute.source, interval_minutes: 120 },
  }
  assert_eq(trigger_cadence_text(English, two_hours), "Every 2 hours")
  assert_eq(trigger_cadence_text(Chinese, two_hours), "每 2 小时")
  let ninety_minutes = {
    ..one_minute,
    source: { ..one_minute.source, interval_minutes: 90 },
  }
  assert_eq(trigger_cadence_text(English, ninety_minutes), "Every 90 min")
  assert_eq(trigger_cadence_text(Chinese, ninety_minutes), "每 90 分钟")
  // Events carry the pattern and optional subject prefix; webhooks are named.
  let event = automation_test_record(
    "trig_event",
    "Pricing page watch",
    @contracts.TRIGGER_TYPE_EVENT,
    automation_target("Pricing page changed", "agent_1", false),
    @contracts.TriggerSource::new(
      event_type="workspace.changed",
      subject_prefix="pricing/",
    ),
    true,
    "",
    "",
  )
  assert_eq(
    trigger_cadence_text(English, event),
    "On workspace.changed · subject pricing/",
  )
  assert_eq(
    trigger_cadence_text(Chinese, event),
    "事件：workspace.changed · 主题 pricing/",
  )
  let webhook = automation_test_record(
    "trig_hook",
    "Intake hook",
    @contracts.TRIGGER_TYPE_WEBHOOK,
    automation_target("Intake task", "agent_1", true),
    @contracts.TriggerSource::new(),
    true,
    "",
    "",
  )
  assert_eq(trigger_cadence_text(English, webhook), "Incoming webhook")
  assert_eq(trigger_cadence_text(Chinese, webhook), "传入 Webhook")
  assert_eq(
    trigger_target_hint(English, webhook),
    "Creates \"Intake task\" then starts a Run",
  )
  // A nameless trigger falls back to its target template, then to a title.
  let nameless = {
    ..event,
    name: "",
    target: automation_target("Pricing page changed", "agent_1", false),
  }
  assert_eq(trigger_title(English, nameless), "Pricing page changed")
  // The fallback heading is the template itself, so the hint does not repeat it.
  assert_eq(trigger_target_hint(English, nameless), "Creates a Task")
  // Real host trigger names are slugs; the row heading humanizes them and a
  // distinct Task template is disclosed in the hint.
  let slugged = { ..event, name: "pricing-page-watch" }
  assert_eq(trigger_title(English, slugged), "Pricing page watch")
  assert_eq(
    trigger_target_hint(English, slugged),
    "Creates \"Pricing page changed\"",
  )
  assert_eq(
    trigger_target_hint(Chinese, slugged),
    "创建「Pricing page changed」",
  )
  let slugged_same = {
    ..daily,
    name: "competitor-morning-brief",
  }
  assert_eq(trigger_title(English, slugged_same), "Competitor morning brief")
  assert_eq(trigger_target_hint(English, slugged_same), "Starts a Run")
  let bare = {
    ..event,
    name: "",
    target: automation_target("", "", false),
  }
  assert_eq(trigger_title(English, bare), "Untitled automation")
  assert_eq(trigger_title(Chinese, bare), "未命名自动化")
  assert_eq(trigger_target_hint(English, bare), "Creates a Task")
  assert_eq(trigger_target_hint(Chinese, bare), "创建任务")
  let bare_start = {
    ..bare,
    target: automation_target("", "", true),
  }
  assert_eq(
    trigger_target_hint(English, bare_start),
    "Creates and starts a Task",
  )
  assert_eq(trigger_target_hint(Chinese, bare_start), "创建并启动任务")
}

///|
test "trigger rows carry the host clock's active, disabled and expired state" {
  let now = 1_797_069_600_000L
  let active = automation_daily("Morning brief", "08:00", "agent_1")
  let disabled = automation_test_record(
    "trig_disabled",
    "Legacy price poll",
    @contracts.TRIGGER_TYPE_SCHEDULE,
    automation_target("Price poll", "agent_1", false),
    @contracts.TriggerSource::new(
      schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_EVERY,
      interval_minutes=30,
    ),
    false,
    "",
    "",
  )
  let expired = {
    ..active,
    id: "trig_expired",
    name: "December launch watch",
    expires_at: "2026-12-12T09:00:00Z",
  }
  let future = {
    ..active,
    id: "trig_future",
    name: "Next week's watch",
    expires_at: "2026-12-13T00:00:00Z",
  }
  assert_eq(@contracts.trigger_state_of(active, now), "active")
  assert_eq(@contracts.trigger_state_of(disabled, now), "disabled")
  assert_eq(@contracts.trigger_state_of(expired, now), "expired")
  assert_eq(@contracts.trigger_state_of(future, now), "active")
  let rows = automations_from_triggers(
    English,
    [active, disabled, expired],
    now,
  )
  assert_eq(rows.length(), 3)
  assert_eq(rows[0].title, "Morning brief")
  assert_eq(rows[0].cadence, "Daily 08:00 (Asia/Shanghai)")
  assert_eq(rows[0].state, "active")
  assert_eq(rows[0].agent_id, "agent_1")
  assert_eq(rows[0].kind, @contracts.TRIGGER_TYPE_SCHEDULE)
  assert_eq(rows[1].state, "disabled")
  assert_eq(rows[1].cadence, "Every 30 min")
  assert_eq(rows[2].state, "expired")
  let zh_rows = automations_from_triggers(Chinese, [active, disabled], now)
  assert_eq(zh_rows[0].cadence, "每天 08:00 (Asia/Shanghai)")
  assert_eq(zh_rows[1].cadence, "每 30 分钟")
  assert_eq(status_label_in("active", English), "Active")
  assert_eq(status_label_in("disabled", English), "Disabled")
  assert_eq(status_label_in("disabled", Chinese), "已停用")
  assert_eq(status_label_in("expired", Chinese), "已过期")
}

///|
test "TriggersLoaded maps the list and SetLanguage rebuilds its copy" {
  let triggers = [
    automation_daily("Competitor morning brief", "08:00", "agent_1"),
    automation_test_record(
      "trig_disabled",
      "Legacy price poll",
      @contracts.TRIGGER_TYPE_SCHEDULE,
      automation_target("Price poll", "agent_1", false),
      @contracts.TriggerSource::new(
        schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_EVERY,
        interval_minutes=30,
      ),
      false,
      "",
      "",
    ),
  ]
  let (loaded, commands) = update_full(
    Model::new(),
    TriggersLoaded(triggers, 1_797_069_600_000L),
  )
  assert_eq(commands.length(), 0)
  assert_true(loaded.triggers_loaded)
  assert_eq(loaded.triggers_error, "")
  assert_eq(loaded.triggers.length(), 2)
  assert_eq(loaded.automations.length(), 2)
  assert_eq(loaded.automations[0].title, "Competitor morning brief")
  assert_eq(
    loaded.automations[0].cadence,
    "Daily 08:00 (Asia/Shanghai)",
  )
  assert_eq(loaded.automations[1].state, "disabled")
  let zh = update(loaded, SetLanguage(Chinese))
  assert_eq(zh.automations[0].cadence, "每天 08:00 (Asia/Shanghai)")
  assert_eq(zh.automations[1].cadence, "每 30 分钟")
  // A refresh failure keeps the last loaded projection and says so; a later
  // success clears the error.
  let (failed, _) = update_full(loaded, TriggersLoadError("boom"))
  assert_true(failed.triggers_loaded)
  assert_eq(failed.triggers_error, "boom")
  assert_eq(failed.automations.length(), 2)
  let (recovered, _) = update_full(failed, TriggersLoaded([], 0L))
  assert_eq(recovered.triggers_error, "")
  assert_true(recovered.automations.is_empty())
}

///|
test "trigger load errors say when the host has automations turned off" {
  let off = "Unsupported: triggers are disabled (trigger.enabled=false)"
  assert_true(trigger_load_error_disabled(off))
  assert_eq(
    trigger_load_error_text(English, off),
    "Automations are turned off on this host.",
  )
  assert_eq(trigger_load_error_text(Chinese, off), "主机未开启自动化。")
  let other = "Unsupported: something else"
  assert_false(trigger_load_error_disabled(other))
  assert_eq(
    trigger_load_error_text(English, other),
    "Automations could not load: " + other,
  )
  assert_eq(
    trigger_load_error_text(Chinese, other),
    "自动化加载失败：" + other,
  )
}

///|
test "a Bot owns only automations targeting its own Agents" {
  let base = work_test_scene()
  let research = active_bot_identity(base)
  assert_eq(research.id, "bot_scene_research")
  let planner_id = base.bot_agents[0].id
  let triggers = [
    automation_daily("Research morning brief", "08:00", planner_id),
    automation_daily("Writer weekly brief", "10:00", "agn_scene_drafter"),
    automation_daily("Unowned task", "11:00", "agn_other"),
  ]
  let scene = update(base, TriggersLoaded(triggers, 1_797_069_600_000L))
  assert_eq(scene.automations.length(), 3)
  let owned = bot_automations_for(scene, research)
  assert_eq(owned.length(), 1)
  assert_eq(owned[0].title, "Research morning brief")
  let writer = {
    id: "bot_scene_writer",
    name: "Writer",
    status: "",
    summary: "",
    is_fallback: false,
  }
  assert_true(bot_automations_for(scene, writer).is_empty())
  let drafter = scene_work_agent(
    "agn_scene_drafter",
    "bot_scene_writer",
    "Writer · drafter",
    "Drafts and revises documents.",
  )
  let with_writer = update(scene, BotAgentsLoaded("bot_scene_writer", [drafter]))
  let writer_owned = bot_automations_for(with_writer, writer)
  assert_eq(writer_owned.length(), 1)
  assert_eq(writer_owned[0].title, "Writer weekly brief")
  // A fallback identity has no Agent catalog and owns nothing.
  let fallback = {
    id: "default",
    name: "Bot",
    status: "Idle",
    summary: "",
    is_fallback: true,
  }
  assert_true(bot_automations_for(scene, fallback).is_empty())
}

///|
test "Bot home lists the Bot's automations with cadence, hint and state tags" {
  let base = work_test_scene()
  let planner_id = base.bot_agents[0].id
  let reviewer_id = base.bot_agents[1].id
  let triggers = [
    automation_test_record(
      "trig_daily",
      "Research morning brief",
      @contracts.TRIGGER_TYPE_SCHEDULE,
      automation_target("Research morning brief", planner_id, true),
      @contracts.TriggerSource::new(
        schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_DAILY,
        at="08:00",
        timezone="Asia/Shanghai",
      ),
      true,
      "",
      "Asia/Shanghai",
    ),
    automation_test_record(
      "trig_event",
      "Pricing page watch",
      @contracts.TRIGGER_TYPE_EVENT,
      automation_target("Pricing page changed", reviewer_id, false),
      @contracts.TriggerSource::new(
        event_type="workspace.changed",
        subject_prefix="pricing/",
      ),
      true,
      "",
      "",
    ),
    automation_test_record(
      "trig_disabled",
      "Legacy price poll",
      @contracts.TRIGGER_TYPE_SCHEDULE,
      automation_target("Price poll", planner_id, false),
      @contracts.TriggerSource::new(
        schedule_kind=@contracts.TRIGGER_SCHEDULE_KIND_EVERY,
        interval_minutes=30,
      ),
      false,
      "",
      "",
    ),
  ]
  let model = update(base, TriggersLoaded(triggers, 1_797_069_600_000L))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Research morning brief"))
  assert_true(
    harness.has_text("Daily 08:00 (Asia/Shanghai) · Starts a Run"),
  )
  assert_true(harness.has_text("Active"))
  assert_true(harness.has_text("Pricing page watch"))
  assert_true(
    harness.has_text(
      "On workspace.changed · subject pricing/ · Creates \"Pricing page changed\"",
    ),
  )
  assert_true(harness.has_text("Legacy price poll"))
  assert_true(harness.has_text("Disabled"))
  assert_true(harness.has_text("Every 30 min · Creates \"Price poll\""))
  // The language switch rebuilds the rows without leaving stale English.
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(
    zh_harness.has_text(
      "每天 08:00 (Asia/Shanghai) · 自动开始运行",
    ),
  )
  assert_true(zh_harness.has_text("已停用"))
  assert_true(
    zh_harness.has_text(
      "事件：workspace.changed · 主题 pricing/ · 创建「Pricing page changed」",
    ),
  )
  assert_true(zh_harness.has_text("每 30 分钟 · 创建「Price poll」"))
  assert_false(zh_harness.has_text("Disabled"))
}

///|
test "Bot home states why automations are missing instead of inventing rows" {
  let base = work_test_scene()
  assert_eq(base.automations.length(), 0)
  // Before the first projection arrives the page says it is loading.
  let loading = {
    ..base,
    triggers: [],
    triggers_loaded: false,
    triggers_error: "",
    automations: [],
  }
  let loading_harness = work_test_harness(loading)
  assert_true(
    loading_harness.has_text("Loading automations from the host..."),
  )
  assert_false(loading_harness.has_text("No automation for this Bot yet."))
  // A host with triggers off says exactly that, never a spinner forever.
  let off = {
    ..base,
    triggers: [],
    triggers_loaded: false,
    triggers_error: "Unsupported: triggers are disabled (trigger.enabled=false)",
    automations: [],
  }
  let off_harness = work_test_harness(off)
  assert_true(
    off_harness.has_text("Automations are turned off on this host."),
  )
  assert_false(
    off_harness.has_text("Loading automations from the host..."),
  )
  let zh_off = update(off, SetLanguage(Chinese))
  assert_true(work_test_harness(zh_off).has_text("主机未开启自动化。"))
  // Loaded and empty is an honest empty row.
  let empty_harness = work_test_harness(base)
  assert_true(empty_harness.has_text("No automation for this Bot yet."))
  assert_false(
    empty_harness.has_text("Loading automations from the host..."),
  )
  // Triggers exist but the Bot's Agent catalog has not arrived yet.
  let planner_id = base.bot_agents[0].id
  let triggers = [automation_daily("Research morning brief", "08:00", planner_id)]
  let agents_loading = {
    ..base,
    triggers,
    triggers_loaded: true,
    triggers_error: "",
    triggers_now_ms: 1_797_069_600_000L,
    automations: automations_from_triggers(
      base.lang,
      triggers,
      1_797_069_600_000L,
    ),
    bot_agents_loaded: false,
  }
  let agents_harness = work_test_harness(agents_loading)
  assert_true(
    agents_harness.has_text(
      "Loading this Bot's Agents to match its automations...",
    ),
  )
  // A loaded host projection with no trigger for this Bot is still empty.
  let other = update(
    base,
    TriggersLoaded([
      automation_daily("Unowned task", "11:00", "agn_other"),
    ], 1_797_069_600_000L),
  )
  assert_true(
    work_test_harness(other).has_text("No automation for this Bot yet."),
  )
}

///|
test "a disabled host refresh withdraws stale rows; a plain refresh failure warns" {
  let base = work_test_scene()
  let planner_id = base.bot_agents[0].id
  let loaded = update(
    base,
    TriggersLoaded([
      automation_daily("Research morning brief", "08:00", planner_id),
    ], 1_797_069_600_000L),
  )
  assert_true(
    work_test_harness(loaded).has_text("Research morning brief"),
  )
  let off = update(
    loaded,
    TriggersLoadError(
      "Unsupported: triggers are disabled (trigger.enabled=false)",
    ),
  )
  let off_harness = work_test_harness(off)
  assert_true(
    off_harness.has_text("Automations are turned off on this host."),
  )
  assert_false(off_harness.has_text("Research morning brief"))
  let warning = update(loaded, TriggersLoadError("host offline"))
  let warning_harness = work_test_harness(warning)
  assert_true(
    warning_harness.has_text("Automations could not load: host offline"),
  )
  assert_true(warning_harness.has_text("Research morning brief"))
}

///|
test "a fallback Bot home does not claim host automations" {
  let model = {
    ..Model::new(),
    page: BotDetail,
    triggers_loaded: true,
    triggers_error: "",
    automations: [],
  }
  assert_true(
    work_test_harness(model).has_text(
      "Open a Bot to see its automations.",
    ),
  )
}

///|
test "opening a Bot asks the host for its trigger projection" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let (_, commands) = update_full(scene, OpenBotDetail(research.id))
  let mut asked_triggers = false
  let mut asked_agents = false
  for command in commands {
    match command {
      TriggerList => asked_triggers = true
      BotAgentList(id) => asked_agents = id == research.id
      _ => ()
    }
  }
  assert_eq(commands.length(), 11)
  assert_true(asked_triggers)
  assert_true(asked_agents)
  let (_, routed) = update_full(scene, RouteArrived(RouteBot(research.id)))
  let mut routed_triggers = false
  for command in routed {
    match command {
      TriggerList => routed_triggers = true
      _ => ()
    }
  }
  assert_true(routed_triggers)
  // A legacy fallback Bot has no Agent catalog; it stays on the nine loads.
  let (_, fallback) = update_full(Model::new(), OpenBotDetail(""))
  assert_eq(fallback.length(), 9)
  let mut fallback_triggers = false
  for command in fallback {
    match command {
      TriggerList => fallback_triggers = true
      _ => ()
    }
  }
  assert_false(fallback_triggers)
  // SelectPage(BotDetail) always refreshes the projection; BotsLoaded pulls it
  // once a real selected Bot is known.
  let (_, page_commands) = update_full(Model::new(), SelectPage(BotDetail))
  let mut page_triggers = false
  for command in page_commands {
    match command {
      TriggerList => page_triggers = true
      _ => ()
    }
  }
  assert_true(page_triggers)
  let bot = scene.bots[0]
  let (_, bot_commands) = update_full(Model::new(), BotsLoaded([bot]))
  let mut list_triggers = false
  for command in bot_commands {
    match command {
      TriggerList => list_triggers = true
      _ => ()
    }
  }
  assert_true(list_triggers)
  assert_eq(machine_notice(TriggerList, ""), "triggers loaded")
}

///|
/// The work feed shared by 今日 and by each Bot's home
/// (`docs/product-direction.md` §5–§6, slices W2–W3).
///
/// A row is something that exists on the host today: a Chat whose Agent
/// session is live, a Decision that waits for the owner, or a Task. Nothing is
/// invented to fill a section; an empty section says so in one line.

///|
#derive(Eq)
pub(all) enum WorkGroup {
  NeedsYou
  Running
  Planned
  Closed
}

///|
pub(all) struct WorkItem {
  /// Stable row key: `decision:<id>`, `chat:<id>` or `task:<id>`.
  id : String
  /// "decision", "chat" or "task".
  kind : String
  group : WorkGroup
  title : String
  /// Agent name or the reason the owner is needed.
  detail : String
  bot_id : String
  /// The Chat a tap opens; empty for a Task that has none.
  chat_id : String
  /// Canonical Chat AgentSession the row points at (ADR-0017 P3). A Chat-bound
  /// Decision carries the session its approval is scoped to, so tapping the
  /// row lands on that handoff boundary instead of the Chat's newest session.
  agent_session_id : String
  task_id : String
  /// Short state label on the right; empty for decisions.
  tag : String
  /// Status the dot and tag are drawn from (session or task state).
  status : String
  /// Sort key; RFC 3339 sorts as text.
  updated_at : String
  /// The Decision behind a 需要你 row, for its inline answers.
  decision : @contracts.DecisionRecord?
  /// Team a Decision is scoped to; empty for a Bot/Chat decision.
  team_id : String
  /// Plan referenced by a Team Decision; empty otherwise.
  plan_id : String
  /// Decision kind, for routing a Team Decision to Plan or Review.
  decision_kind : String
}

///|
/// Whether an Agent session is doing work right now.
fn work_session_live(state : String) -> Bool {
  state == @contracts.AGENT_SESSION_STATE_STARTING ||
  state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
  state == @contracts.AGENT_SESSION_STATE_WAITING ||
  state == @contracts.AGENT_SESSION_STATE_ENDING
}

///|
/// Whether a session ended in a way only the owner can fix.
fn work_session_broken(state : String) -> Bool {
  state == @contracts.AGENT_SESSION_STATE_FAILED ||
  state == @contracts.AGENT_SESSION_STATE_LOST
}

///|
/// Keep the newest first. Feeds hold tens of rows, so a sorted insert is
/// cheaper than the bookkeeping a general sort would need here.
fn work_push_sorted(items : Array[WorkItem], item : WorkItem) -> Unit {
  let mut index = 0
  while index < items.length() && items[index].updated_at >= item.updated_at {
    index = index + 1
  }
  items.insert(index, item)
}

///|
/// Name of a loaded Bot; empty when the Bot is not loaded, so a row never
/// claims a name the host did not give it.
fn work_bot_name(model : Model, bot_id : String) -> String {
  match bot_by_id(model.bots, bot_id) {
    Some(record) => bot_name(record)
    None => ""
  }
}

///|
fn work_chat_title(model : Model, chat : ChatProjection) -> String {
  if chat.title.trim() == "" {
    tr(model.lang, "Untitled chat", "未命名对话")
  } else {
    chat.title
  }
}

///|
/// Rows of a Chat with a live Agent session, in the owner's language. The
/// state is the tag; the Agent is the second line.
fn work_session_item(
  model : Model,
  chat : ChatProjection,
  state : String,
) -> WorkItem {
  let lang = model.lang
  let (tag, detail) = if state == @contracts.AGENT_SESSION_STATE_STARTING {
    (tr(lang, "Starting", "启动中"), "")
  } else if state == @contracts.AGENT_SESSION_STATE_WAITING {
    (
      tr(lang, "Waiting for you", "等你回复"),
      tr(
        lang,
        "The Bot asked something and is waiting for your reply.",
        "它提了问题，在等你的回复。",
      ),
    )
  } else if state == @contracts.AGENT_SESSION_STATE_ENDING {
    (tr(lang, "Wrapping up", "收尾中"), "")
  } else {
    (tr(lang, "Running", "进行中"), "")
  }
  let agent = chat.agent_name.trim().to_owned()
  {
    id: "chat:" + chat.id,
    kind: "chat",
    group: Running,
    title: work_chat_title(model, chat),
    detail: if detail != "" {
      detail
    } else if agent != "" {
      agent
    } else {
      ""
    },
    bot_id: chat.bot_id,
    chat_id: chat.id,
    agent_session_id: chat_link_session(model, chat.id, ""),
    task_id: "",
    tag,
    status: state,
    updated_at: chat.updated_at,
    decision: None,
    team_id: "",
    plan_id: "",
    decision_kind: "",
  }
}

///|
/// A Chat whose Agent session failed: the owner has to fix the launch
/// settings or start it again, so it waits with the other 需要你 rows.
fn work_broken_session_item(
  model : Model,
  chat : ChatProjection,
  state : String,
) -> WorkItem {
  let lost = state == @contracts.AGENT_SESSION_STATE_LOST
  {
    ..work_session_item(model, chat, state),
    group: NeedsYou,
    tag: if lost {
      tr(model.lang, "Lost", "失联")
    } else {
      tr(model.lang, "Failed", "失败")
    },
    detail: if lost {
      tr(
        model.lang,
        "The Agent stopped answering. Open the Chat to start it again.",
        "Agent 没有响应了。打开对话可以重新启动。",
      )
    } else {
      tr(
        model.lang,
        "The Agent could not run. Open the Chat and start it again.",
        "Agent 没能运行。打开对话可以重新启动。",
      )
    },
  }
}

///|
/// Team context for a Team-scoped Decision, in the owner's language. A Team
/// that is not loaded is named honestly rather than shown as a raw id.
fn work_team_detail(model : Model, team_id : String) -> String {
  match team_by_id(model.team.teams, team_id) {
    Some(team) => tr(model.lang, "Team ", "团队 ") + team.name
    None =>
      if model.team.teams_loaded {
        tr(model.lang, "Team not loaded", "团队未加载")
      } else {
        tr(model.lang, "Team loading...", "团队加载中...")
      }
  }
}

///|
/// The Bot an unbound Decision belongs with. A Team Decision belongs to the
/// Team's lead Bot; a Decision raised by an Agent falls back to that Agent's
/// Bot. An owner-level Decision with neither has no Bot and still appears on
/// 今日.
fn work_decision_owner_bot(
  model : Model,
  record : @contracts.DecisionRecord,
) -> String {
  if record.team_id != "" {
    match team_by_id(model.team.teams, record.team_id) {
      Some(team) => return team.lead_bot_id
      None => ()
    }
  }
  if record.agent_id != "" {
    match agent_record_by_id(model.bot_agents, record.agent_id) {
      Some(agent) =>
        if agent.bot_id != "" {
          return agent.bot_id
        }
      None => ()
    }
  }
  ""
}

///|
/// The feed for one Bot, or for every Bot when `bot_id` is empty. Tasks join
/// through `task_items` so the two pages share one rule per source.
fn work_items_for(
  model : Model,
  bot_id : String,
  task_items : Array[WorkItem],
) -> Array[WorkItem] {
  let lang = model.lang
  let items : Array[WorkItem] = []
  // Every Bot when `bot_id` is empty, otherwise only that Bot.
  let in_scope = fn(id : String) { bot_id == "" || id == bot_id }
  // 1. Decisions that wait for the owner. A Chat decision belongs to the Chat
  //    whose session raised it; a Chat with one is not listed again as
  //    running. An unbound Decision (Team Plan approval, owner-level approval)
  //    has no Chat and still waits on 今日, with its Team's lead Bot when it
  //    has one.
  let blocked_chats : Array[String] = []
  for record in model.inbox.decisions {
    if inbox_bucket_of(record) != @contracts.INBOX_NEEDS_YOU {
      continue
    }
    let title = if record.title.trim() == "" {
      if record.team_id != "" {
        tr(lang, "A Team needs your decision", "团队需要你做一个决定")
      } else {
        tr(lang, "A Bot needs your decision", "需要你做一个决定")
      }
    } else {
      record.title
    }
    if record.session_id == "" && record.chat_id == "" {
      let owner_bot = work_decision_owner_bot(model, record)
      if !in_scope(owner_bot) {
        continue
      }
      let detail = if record.team_id != "" {
        work_team_detail(model, record.team_id)
      } else {
        decision_kind_label_in(record.kind, lang)
      }
      work_push_sorted(
        items,
        {
          id: "decision:" + record.id,
          kind: "decision",
          group: NeedsYou,
          title,
          detail,
          bot_id: owner_bot,
          chat_id: "",
          agent_session_id: "",
          task_id: "",
          tag: "",
          status: "waiting_approval",
          updated_at: record.created_at,
          decision: Some(record),
          team_id: record.team_id,
          plan_id: record.plan_id,
          decision_kind: record.kind,
        },
      )
      continue
    }
    let chat = match chat_for_decision(model, record) {
      Some(value) => value
      None => continue
    }
    // A Chat-scoped Decision belongs to the Bot named on the record, not the
    // Chat's primary participant. Multi-Bot Chats can hold Decisions from a
    // non-primary Bot (for example a revoked Builder); using chat.bot_id would
    // file that attention row under whichever Bot happens to lead the Chat and
    // hide it from the Bot that actually needs the owner.
    let owner_bot = if record.bot_id != "" {
      record.bot_id
    } else {
      chat.bot_id
    }
    if !in_scope(owner_bot) {
      continue
    }
    blocked_chats.push(chat.id)
    work_push_sorted(
      items,
      {
        id: "decision:" + record.id,
        kind: "decision",
        group: NeedsYou,
        title,
        detail: work_chat_title(model, chat),
        bot_id: owner_bot,
        chat_id: chat.id,
        agent_session_id: decision_boundary_session(model, record),
        task_id: "",
        tag: "",
        status: "waiting_approval",
        updated_at: if record.created_at != "" {
          record.created_at
        } else {
          chat.updated_at
        },
        decision: Some(record),
        team_id: record.team_id,
        plan_id: record.plan_id,
        decision_kind: record.kind,
      },
    )
  }
  // 2. Chats by the state of their Agent session.
  for chat in model.chats {
    if !in_scope(chat.bot_id) {
      continue
    }
    // A Chat with an open Decision already owns a Needs-you row; its live or
    // ended session must not be listed again, including the revoked terminal
    // session that produced the Decision.
    if blocked_chats.contains(chat.id) {
      continue
    }
    let state = chat.agent_state
    if work_session_live(state) {
      work_push_sorted(items, work_session_item(model, chat, state))
    } else if work_session_broken(state) {
      work_push_sorted(items, work_broken_session_item(model, chat, state))
    } else if state == @contracts.AGENT_SESSION_STATE_ENDED {
      work_push_sorted(
        items,
        {
          ..work_session_item(model, chat, state),
          group: Closed,
          tag: tr(lang, "Done", "已结束"),
          detail: chat.agent_name.trim().to_owned(),
        },
      )
    }
  }
  // 3. Tasks.
  for item in task_items {
    if in_scope(item.bot_id) {
      work_push_sorted(items, item)
    }
  }
  items
}

///|
/// The rows of one group, newest first.
fn work_items_in_group(
  items : Array[WorkItem],
  group : WorkGroup,
) -> Array[WorkItem] {
  let out : Array[WorkItem] = []
  for item in items {
    if item.group == group {
      out.push(item)
    }
  }
  out
}

///|
fn work_items_count(items : Array[WorkItem], group : WorkGroup) -> Int {
  let mut count = 0
  for item in items {
    if item.group == group {
      count = count + 1
    }
  }
  count
}

///|
/// Label of a group.
fn work_group_label(lang : Lang, group : WorkGroup) -> String {
  match group {
    NeedsYou => tr(lang, "Needs you", "需要你")
    Running => tr(lang, "Running", "进行中")
    Planned => tr(lang, "Planned", "已计划")
    Closed => tr(lang, "Closed", "已关闭")
  }
}

///|
/// One line under a group header when it has no rows.
fn work_group_empty(lang : Lang, group : WorkGroup) -> String {
  match group {
    NeedsYou => tr(lang, "Nothing is waiting for you.", "没有等你处理的事。")
    Running => tr(lang, "Nothing is running.", "现在没有在跑的活。")
    Planned => tr(lang, "Nothing is planned.", "还没有已计划的活。")
    Closed => tr(lang, "No finished work yet.", "还没有做完的活。")
  }
}

///|
/// Whether a Task is this Bot's. The host can assign a Task to a Bot
/// directly; otherwise it belongs to the Bot of one of the Agents the host
/// listed for it. Anything else is not claimed for the Bot.
fn work_task_belongs_to_bot(
  model : Model,
  task : @contracts.TaskRecord,
  bot_id : String,
) -> Bool {
  if task.assignee_bot_id != "" {
    return task.assignee_bot_id == bot_id
  }
  if model.bot_agents_bot != bot_id {
    return false
  }
  agent_record_by_id(model.bot_agents, task.agent_id) is Some(_)
}

///|
/// A Task as a row. Waiting and blocked Tasks wait for the owner, so they sit
/// with the other 需要你 rows.
fn work_task_item(
  model : Model,
  task : @contracts.TaskRecord,
  bot_id : String,
) -> WorkItem {
  let lang = model.lang
  // A chat Task's summary is the Bot's Markdown reply; a feed row is one line,
  // so show the prose preview instead of raw headings and table pipes.
  let bot_summary = bot_summary_preview(task_bot_summary(task))
  let (group, tag) = match task.status {
    @contracts.TASK_STATUS_RUNNING => (Running, tr(lang, "Running", "进行中"))
    @contracts.TASK_STATUS_WAITING_APPROVAL =>
      if task.accept_mode == @contracts.TASK_ACCEPT_MODE_HUMAN {
        (NeedsYou, tr(lang, "Needs review", "等你验收"))
      } else {
        (NeedsYou, tr(lang, "Needs approval", "等你批准"))
      }
    @contracts.TASK_STATUS_WAITING_OWNER =>
      (NeedsYou, tr(lang, "Needs you", "等你处理"))
    @contracts.TASK_STATUS_BLOCKED => (NeedsYou, tr(lang, "Blocked", "受阻"))
    @contracts.TASK_STATUS_DRAFT => (Planned, tr(lang, "Draft", "草稿"))
    @contracts.TASK_STATUS_PLANNED => (Planned, tr(lang, "Planned", "已计划"))
    @contracts.TASK_STATUS_READY => (Planned, tr(lang, "Ready", "就绪"))
    @contracts.TASK_STATUS_SUCCEEDED => (Closed, tr(lang, "Done", "已完成"))
    @contracts.TASK_STATUS_FAILED => (Closed, tr(lang, "Failed", "失败"))
    @contracts.TASK_STATUS_CANCELLED => (Closed, tr(lang, "Cancelled", "已取消"))
    _ => (Closed, "")
  }
  {
    id: "task:" + task.id,
    kind: "task",
    group,
    title: if task.title.trim() == "" {
      tr(lang, "Untitled task", "未命名任务")
    } else {
      task.title
    },
    detail: if bot_summary != "" {
      bot_summary
    } else if task.result_summary.trim() != "" {
      task.result_summary
    } else {
      task.goal
    },
    bot_id,
    // A chat Task opens the Chat it came from: work and review live there.
    chat_id: task.chat_id,
    agent_session_id: task_session_id(model, task),
    task_id: task.id,
    tag,
    status: task.status,
    updated_at: task.updated_at,
    decision: None,
    team_id: "",
    plan_id: "",
    decision_kind: "",
  }
}

///|
/// The feed of one Bot's home.
fn work_bot_items(model : Model, bot : BotIdentity) -> Array[WorkItem] {
  let tasks : Array[WorkItem] = []
  if !bot.is_fallback {
    for task in model.task.tasks {
      if work_task_belongs_to_bot(model, task, bot.id) {
        tasks.push(work_task_item(model, task, bot.id))
      }
    }
  }
  work_items_for(model, bot.id, tasks)
}

///|
/// The feed of 今日: every Bot. A Task is shown with the Bot it was assigned
/// to, or with no Bot when the host did not say.
fn work_today_items(model : Model) -> Array[WorkItem] {
  let tasks : Array[WorkItem] = []
  for task in model.task.tasks {
    let bot_id = if task.assignee_bot_id != "" {
      task.assignee_bot_id
    } else if model.bot_agents_bot != "" &&
      agent_record_by_id(model.bot_agents, task.agent_id) is Some(_) {
      model.bot_agents_bot
    } else {
      ""
    }
    tasks.push(work_task_item(model, task, bot_id))
  }
  work_items_for(model, "", tasks)
}

///|
/// Colour of a row's dot and tag: danger when something broke, otherwise by
/// what the row asks of the owner.
fn work_tone(item : WorkItem) -> @core.Color {
  let broken = item.status == @contracts.AGENT_SESSION_STATE_FAILED ||
    item.status == @contracts.AGENT_SESSION_STATE_LOST ||
    item.status == @contracts.TASK_STATUS_FAILED ||
    item.status == @contracts.TASK_STATUS_BLOCKED
  if broken {
    return ui_danger()
  }
  match item.group {
    NeedsYou => ui_warning()
    Running => ui_info()
    Planned => ui_dim()
    Closed => ui_muted()
  }
}

///|
/// Whether answering with this option lets the work go on. It is the one
/// answer drawn in ink.
fn work_option_allows(option_id : String) -> Bool {
  option_id == "approve" ||
  option_id == "allow" ||
  option_id == "allow_once" ||
  option_id == "allow_always" ||
  option_id == "retry" ||
  option_id == "accept" ||
  option_id == "yes" ||
  option_id == "regrant"
}

///|
/// What a Bot is doing now, in one phrase, for the places that have a word
/// per Bot: the sidebar row, the Bot page header and 今日's rail. It follows
/// the feed, so it never disagrees with what the home tab lists.
fn bot_activity(model : Model, bot : BotIdentity) -> (String, @core.Color) {
  let lang = model.lang
  let items = work_bot_items(model, bot)
  let needs = work_items_count(items, NeedsYou)
  let running = work_items_count(items, Running)
  if needs > 0 {
    (tr(lang, "Needs you ", "等你处理 ") + needs.to_string(), ui_warning())
  } else if running > 0 {
    (tr(lang, "Running ", "进行中 ") + running.to_string(), ui_info())
  } else {
    (tr(lang, "Idle", "空闲"), ui_muted())
  }
}

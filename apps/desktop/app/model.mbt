///|
/// Primary desktop destinations. 今日 is the opening surface; Chats holds the
/// transcripts, and the Bot page is reached from a Bot/Chat identity and is
/// deliberately not a nav item.
#derive(Eq)
pub(all) enum Page {
  /// 今日: the first screen. What waits for the owner and what is running,
  /// across every Bot.
  Today
  /// 自动化: the host's trigger projection, with enable/disable controls.
  Automations
  /// 团队: the top-level Team directory and cockpit.
  Teams
  Workroom
  BotDetail
  Inbox
  Tasks
  Manage
  Search
  Settings
}

///|
pub fn Page::label(self : Page) -> String {
  match self {
    Today => "Today"
    Automations => "Automations"
    Teams => "Teams"
    Workroom => "Workroom"
    BotDetail => "Bot"
    Inbox => "Inbox"
    Tasks => "Tasks"
    Manage => "Manage"
    Search => "Search"
    Settings => "Settings"
  }
}

///|
/// Localized navigation label. `label()` stays the stable English identifier
/// used by `MONEXUS_SCENE_PAGE` and tests; this is the one the shell paints.
pub fn Page::label_in(self : Page, lang : Lang) -> String {
  match self {
    Today => tr(lang, "Today", "今日")
    Automations => tr(lang, "Automations", "自动化")
    Teams => tr(lang, "Teams", "团队")
    Workroom => tr(lang, "Chats", "对话")
    BotDetail => tr(lang, "Bot", "Bot")
    Inbox => tr(lang, "Inbox", "收件箱")
    Tasks => tr(lang, "Tasks", "任务")
    Manage => tr(lang, "Manage", "管理")
    Search => tr(lang, "Search", "搜索")
    Settings => tr(lang, "Settings", "设置")
  }
}

///|
/// Parse both the new destinations and the pre-workroom labels. Keeping the
/// old spellings means existing scene/deep-link callers land on the closest
/// workroom destination instead of silently opening a removed page.
pub fn Page::from_label(value : String) -> Page {
  match value.to_lower() {
    "today" => Today
    "automations" | "automation" | "triggers" => Automations
    "teams" | "team" => Teams
    "home" | "chat" | "chats" | "workroom" => Workroom
    "agents" | "bot" | "botdetail" | "bot-detail" => BotDetail
    "bots" | "machines" | "projects" | "manage" => Manage
    "inbox" => Inbox
    "tasks" => Tasks
    "search" => Search
    "settings" => Settings
    _ => Workroom
  }
}

///|
/// Secondary destination inside Manage. Projects, Bots and Machines are tabs
/// of one tools page, not peer top-level destinations. Teams is a primary
/// destination and no longer lives here.
#derive(Eq)
pub(all) enum ManageTab {
  ManageProjects
  ManageBots
  ManageMachines
}

///|
pub fn ManageTab::label(self : ManageTab) -> String {
  match self {
    ManageProjects => "Projects"
    ManageBots => "Bots"
    ManageMachines => "Machines"
  }
}

///|
pub fn ManageTab::label_in(self : ManageTab, lang : Lang) -> String {
  match self {
    ManageProjects => tr(lang, "Projects", "项目")
    ManageBots => tr(lang, "Bots", "Bot")
    ManageMachines => tr(lang, "Machines", "机器")
  }
}

///|
fn manage_tab_from_label(value : String) -> ManageTab {
  match value.to_lower() {
    "machines" => ManageMachines
    "bots" | "bot" => ManageBots
    _ => ManageProjects
  }
}

///|
/// Tabs on the Bot identity/work-ledger page.
#derive(Eq)
pub(all) enum BotTab {
  BotHome
  BotChats
  BotMemory
  BotAgents
  BotFiles
}

///|
pub fn BotTab::label_in(self : BotTab, lang : Lang) -> String {
  match self {
    BotHome => tr(lang, "Home", "主页")
    BotChats => tr(lang, "Chats", "聊天")
    BotMemory => tr(lang, "Memory", "记忆")
    BotAgents => tr(lang, "Agents", "Agents")
    BotFiles => tr(lang, "Files", "文件")
  }
}

///|
/// Typed presentation projection for `bot.list`/`chat.list`. The host RPCs
/// fill the underlying records; this view keeps only what the Chat shell paints
/// and never invents a history when the host has not projected one.
pub(all) struct ChatProjection {
  id : String
  bot_id : String
  title : String
  state : String
  updated_at : String
  project_id : String
  agent_session_id : String
  agent_name : String
  agent_state : String
  software_id : String
  participants : Array[String]
  pending_decision : String
  created_at : String
}

///|
/// Presentation of one host trigger (`trigger.list`) for the Bot page. The
/// host projects real trigger records; `state` is derived from `enabled` and
/// `expires_at`, and `agent_id` lets the Bot page keep only its own triggers.
pub(all) struct BotAutomation {
  id : String
  title : String
  cadence : String
  hint : String
  state : String
  agent_id : String
  kind : String
}

///|
/// Small resolved identity used by the workroom header, sidebar and Bot page.
pub(all) struct BotIdentity {
  id : String
  name : String
  status : String
  summary : String
  is_fallback : Bool
}

///|
/// Small resolved Chat summary used by the workroom header and Chat rows.
pub(all) struct ChatIdentity {
  id : String
  bot_id : String
  title : String
  status : String
  updated_at : String
  agent_session_id : String
  is_fallback : Bool
  project_id : String
  agent_name : String
  agent_state : String
  software_id : String
}

///|
/// Form state for a real `chat.create` flow. Ids stay internal: every picker
/// shows a host projection name, never a raw bot_/cht_/asn_/ws_ value.
pub(all) struct ChatDraft {
  title : String
  bot_id : String
  project_id : String
  workspace_id : String
  worktree_id : String
  create_worktree : Bool
  agent_id : String
  bot_picker_open : Bool
  project_picker_open : Bool
  workspace_picker_open : Bool
  worktree_picker_open : Bool
  agent_picker_open : Bool
  message : String
  busy : Bool
}

///|
pub fn ChatDraft::new() -> ChatDraft {
  {
    title: "",
    bot_id: "",
    project_id: "",
    workspace_id: "",
    worktree_id: "",
    create_worktree: false,
    agent_id: "",
    bot_picker_open: false,
    project_picker_open: false,
    workspace_picker_open: false,
    worktree_picker_open: false,
    agent_picker_open: false,
    message: "",
    busy: false,
  }
}

///|
/// Form state for a real `bot.create` flow. Only the name is required; the
/// create policy defaults to `auto` so the owner can immediately add the
/// first Agent from the Bot page instead of needing an out-of-band Decision.
pub(all) struct BotDraft {
  name : String
  home : String
  create_policy : String
  message : String
  busy : Bool
}

///|
pub fn BotDraft::new() -> BotDraft {
  {
    name: "",
    home: "",
    create_policy: @contracts.BOT_CREATE_POLICY_AUTO,
    message: "",
    busy: false,
  }
}

///|
#derive(Eq)
pub(all) enum ChatPicker {
  ChatPickerBot
  ChatPickerProject
  ChatPickerWorkspace
  ChatPickerWorktree
  ChatPickerAgent
}

///|
/// Picker sentinel for the default isolated worktree. It never reaches the
/// host; `ChatCreate` resolves it to `monexus/<chat short>`.
pub const CHAT_WORKTREE_NEW : String = "__new_worktree__"

///|
/// Loaded `worktree.list` projection for one workspace. The Chat and Project
/// surfaces share this cache so a selected worktree stays pickable by branch
/// without requiring an id.
pub(all) struct WorkspaceWorktrees {
  workspace_id : String
  records : Array[@contracts.WorktreeRecord]
  loaded : Bool
}

///|
/// Form state for `bot.agent.create`. The runtime binding is described by
/// software and launch fields, not by asking the owner to paste an id.
pub(all) struct AgentDraft {
  name : String
  software : String
  launch_kind : String
  command : String
  args : String
  specialty : String
  software_picker_open : Bool
  message : String
  busy : Bool
  /// Host Decision id returned by an Ask-policy `bot.agent.create`.
  pending_decision_id : String
  /// Bot that owns `pending_decision_id`; prevents carrying an approval onto
  /// another Bot after switching.
  pending_decision_bot : String
  /// Requested Agent id and creation timestamp from the pending request. The
  /// approved Decision binds the exact Agent record, so the retry must send the
  /// same id and timestamp instead of minting a fresh record.
  pending_agent_id : String
  pending_agent_created_at : String
}

///|
pub fn AgentDraft::new() -> AgentDraft {
  {
    name: "",
    software: "",
    launch_kind: @contracts.RUNTIME_LAUNCH_ACP,
    command: "",
    args: "",
    specialty: "",
    software_picker_open: false,
    message: "",
    busy: false,
    pending_decision_id: "",
    pending_decision_bot: "",
    pending_agent_id: "",
    pending_agent_created_at: "",
  }
}

///|
/// Editable creation-policy controls projected from the selected Bot. The
/// draft is seeded from the Bot record the first time a control is touched or
/// saved, so switching Bots never carries another Bot's values over.
pub(all) struct BotPolicyDraft {
  bot_id : String
  create_policy : String
  agent_count_cap : String
  agent_concurrency_cap : String
  allowlist : String
  notice : String
  error : String
  busy : Bool
}

///|
pub fn BotPolicyDraft::new() -> BotPolicyDraft {
  {
    bot_id: "",
    create_policy: @contracts.BOT_CREATE_POLICY_AUTO,
    agent_count_cap: "4",
    agent_concurrency_cap: "2",
    allowlist: "",
    notice: "",
    error: "",
    busy: false,
  }
}

///|
pub fn BotPolicyDraft::from_bot(bot : @contracts.BotRecord) -> BotPolicyDraft {
  {
    bot_id: bot.id,
    create_policy: bot.create_policy,
    agent_count_cap: bot.agent_count_cap.to_string(),
    agent_concurrency_cap: bot.agent_concurrency_cap.to_string(),
    allowlist: bot.software_allowlist.join(", "),
    notice: "",
    error: "",
    busy: false,
  }
}

///|
/// Stable route targets used as navigation metadata. Raw ids live inside the
/// route path only; the painted UI uses names and titles.
pub(all) enum RouteTarget {
  RouteWorkroom
  RouteBot(String)
  RouteChat(String)
  RouteProjects(String)
}

///|
pub fn parse_route(value : String) -> RouteTarget {
  let path = value.trim().to_owned()
  // Segment names are case-insensitive (like the bare-name match below), but
  // the id after the first `/` keeps its case: ULIDs contain uppercase.
  let (head, rest) = match path.split_once("/") {
    Some((head, rest)) => (head.to_lower(), Some(rest.to_owned()))
    None => (path.to_lower(), None)
  }
  match (head, rest) {
    ("chat", Some(id)) if id != "" => RouteChat(id)
    ("bot", Some(id)) if id != "" => RouteBot(id)
    ("project", Some(id)) if id != "" => RouteProjects(id)
    ("project", _) | ("projects", None) => RouteProjects("")
    ("bot", _) | ("bots", None) | ("agents", None) => RouteBot("")
    _ => RouteWorkroom
  }
}

///|
pub fn route_path(target : RouteTarget) -> String {
  match target {
    RouteWorkroom => "chat"
    RouteBot(id) => if id == "" { "bot" } else { "bot/" + id }
    RouteChat(id) => "chat/" + id
    RouteProjects(id) => if id == "" { "project" } else { "project/" + id }
  }
}

///|
/// Filter sentinel for "Chats without a Project". It is UI-only navigation
/// metadata and never a host id.
pub const PROJECT_FILTER_NONE : String = "__no_project"

///|
/// Connection state shown in the header and on the Home page.
pub(all) enum LinkState {
  Connecting
  Online
  Offline
}

///|
pub fn LinkState::label(self : LinkState) -> String {
  match self {
    Connecting => "connecting"
    Online => "online"
    Offline => "offline"
  }
}

///|
pub fn LinkState::label_in(self : LinkState, lang : Lang) -> String {
  match self {
    Connecting => tr(lang, "connecting", "连接中")
    Online => tr(lang, "online", "在线")
    Offline => tr(lang, "offline", "离线")
  }
}

///|
/// Snapshot of the host returned by `host.status`, mirrored into the UI.
pub(all) struct HostProjection {
  link : LinkState
  host_id : String
  version : String
  ws_url : String
  token_status : String
  state_dir : String
  event_seq : Int64
  event_count : Int32
  last_event : String
  last_error : String
}

///|
pub fn HostProjection::new(state_dir : String) -> HostProjection {
  {
    link: Connecting,
    host_id: "",
    version: "",
    ws_url: "",
    token_status: "unknown (host not connected)",
    state_dir,
    event_seq: 0L,
    event_count: 0,
    last_event: "",
    last_error: "",
  }
}

///|
/// Editable fields of the `machine.add` form. `port` stays a string while the
/// user types; it is parsed and validated on submit.
pub(all) struct MachineDraft {
  name : String
  host : String
  port : String
  user : String
  identity : String
  known_hosts_file : String
  use_ssh_config : Bool
  host_key_policy : String
}

///|
pub fn MachineDraft::new() -> MachineDraft {
  {
    name: "",
    host: "",
    port: "22",
    user: "",
    identity: "",
    known_hosts_file: "",
    use_ssh_config: true,
    host_key_policy: @contracts.MACHINE_HOST_KEY_POLICY_ACCEPT_NEW,
  }
}

///|
pub(all) struct ProjectFileDir {
  path : String
  entries : Array[@contracts.WorkspaceEntry]
}

///|
/// M3 Projects page state. The page never knows whether the workspace is
/// local or SSH: it only holds the machine id (`""` = local) and a root.
pub(all) struct ProjectState {
  machine_id : String
  machine_picker_open : Bool
  advanced : Bool
  root : String
  workspace : @contracts.WorkspaceRecord?
  workspaces : Array[@contracts.WorkspaceRecord]
  workspaces_loaded : Bool
  projects : Array[@contracts.ProjectRecord]
  projects_loaded : Bool
  project_picker_open : Bool
  selected_project : String
  chat_bot_filter : String
  chat_bot_picker_open : Bool
  entries : Array[@contracts.WorkspaceEntry]
  /// Loaded children per directory path; the workspace root stays in
  /// `entries`. The explorer expands folders lazily through the host.
  dir_entries : Array[ProjectFileDir]
  expanded_dirs : Array[String]
  selected : String
  content : String
  dirty : Bool
  status_text : String
  diff_text : String
  terminal_id : String
  terminal_text : String
  terminal_cursor : Int64
  terminal_focus : Bool
  terminal_state : TerminalState
  terminal_eof : Bool
  terminal_error : String
  terminal_read_in_flight : Bool
  terminal_target_rows : Int32
  terminal_target_cols : Int32
  terminal_viewport_pending : Bool
  terminal_pty_rows : Int32
  terminal_pty_cols : Int32
  terminal_scroll_epoch : Int32
  terminal_emulator : @terminal.TerminalEmulator
  worktree_branch : String
  worktree_path : String
  worktree_message : String
  busy : Bool
  message : String
}

///|
pub fn ProjectState::new() -> ProjectState {
  {
    machine_id: "",
    machine_picker_open: false,
    advanced: false,
    root: "",
    workspace: None,
    workspaces: [],
    workspaces_loaded: false,
    projects: [],
    projects_loaded: false,
    project_picker_open: false,
    selected_project: "",
    chat_bot_filter: "",
    chat_bot_picker_open: false,
    entries: [],
    dir_entries: [],
    expanded_dirs: [],
    selected: "",
    content: "",
    dirty: false,
    status_text: "",
    diff_text: "",
    terminal_id: "",
    terminal_text: "",
    terminal_cursor: 0L,
    terminal_focus: false,
    terminal_state: TerminalClosed,
    terminal_eof: false,
    terminal_error: "",
    terminal_read_in_flight: false,
    terminal_target_rows: 0,
    terminal_target_cols: 0,
    terminal_viewport_pending: false,
    terminal_pty_rows: 0,
    terminal_pty_cols: 0,
    terminal_scroll_epoch: 0,
    terminal_emulator: terminal_new_emulator(),
    worktree_branch: "",
    worktree_path: "",
    worktree_message: "",
    busy: false,
    message: "",
  }
}

///|
/// M4 Agents page: one live ACP session plus the owner's controls.
pub(all) struct AgentState {
  agent_id : String
  mode : String
  workspace_id : String
  worktree_id : String
  agent_picker_open : Bool
  workspace_picker_open : Bool
  session_picker_open : Bool
  advanced : Bool
  prompt : String
  input : String
  session : @contracts.AgentSessionRecord?
  sessions : Array[@contracts.AgentSessionRecord]
  transcript : String
  cursor : Int64
  state_text : String
  stop_reason : String
  pending_decision : String
  message : String
  /// Prompt that actually started the active session in this window. It lets
  /// the workroom show one truthful user entry without parsing the raw ACP
  /// transcript into invented roles.
  launch_prompt : String
  /// Follow-ups submitted from this window. These are local UI facts, not a
  /// reconstructed transcript.
  sent_prompts : Array[String]
}

///|
pub fn AgentState::new() -> AgentState {
  {
    agent_id: "default",
    mode: @contracts.AGENT_MODE_ACP,
    workspace_id: "",
    worktree_id: "",
    agent_picker_open: false,
    workspace_picker_open: false,
    session_picker_open: false,
    advanced: false,
    prompt: "Reply with a short greeting.",
    input: "",
    session: None,
    sessions: [],
    transcript: "",
    cursor: 0L,
    state_text: "idle",
    stop_reason: "",
    pending_decision: "",
    message: "",
    launch_prompt: "",
    sent_prompts: [],
  }
}

///|
/// Inbox bucket for a Decision. The host enriches `inbox`; the fallback keeps
/// offline/test records on the same shared rule.
pub fn inbox_bucket_of(record : @contracts.DecisionRecord) -> String {
  if record.inbox != "" {
    record.inbox
  } else {
    @contracts.decision_inbox_bucket(
      record.status,
      record.kind,
      record.option_id,
      record.run_status,
    )
  }
}

///|
/// Inbox page: every Decision, grouped into Needs you / waiting / handled.
pub(all) struct InboxState {
  decisions : Array[@contracts.DecisionRecord]
  text : String
  message : String
  /// Decision id whose full detail sheet is open. Empty when closed; the
  /// sheet lives over Today, a Bot home, the Workroom or a Team cockpit so the
  /// owner never leaves the work surface to read the whole Decision.
  open_decision : String
  /// ADR-0024 §6: authorized target Bot chosen for the open
  /// `project_access_revoked` Decision's `add_participant` option. The host
  /// requires `target_bot_id` in P4; the client never sends an empty target.
  target_bot : String
  target_picker_open : Bool
}

///|
pub fn InboxState::new() -> InboxState {
  {
    decisions: [],
    text: "",
    message: "",
    open_decision: "",
    target_bot: "",
    target_picker_open: false,
  }
}

///|
/// M5 Tasks board: the ready-to-dispatch create form, the task list, the
/// selected task's runs, one open Run detail (evidence, artifacts, diff) and
/// the tail of the host event stream.
pub(all) struct TaskState {
  title : String
  goal : String
  verify_text : String
  command : String
  workspace_id : String
  machine_id : String
  workspace_picker_open : Bool
  machine_picker_open : Bool
  advanced : Bool
  tasks : Array[@contracts.TaskRecord]
  selected_task : String
  /// Tasks page filter: empty = all, `TASK_TEAM_FILTER_UNASSIGNED` = no Team,
  /// otherwise a concrete Team id.
  team_filter : String
  runs : Array[@contracts.RunRecord]
  selected_run : String
  detail : @contracts.RunDetail?
  /// Evidence ids whose command output the owner expanded in Run detail.
  /// Output is collapsed by default so a long transcript does not bury the
  /// evidence verdicts.
  expanded_evidence : Array[String]
  artifact_name : String
  artifact_text : String
  events : Array[@contracts.EventEnvelope]
  event_seq : Int64
  message : String
  /// Today's rail: the latest saved document output of each Task, newest
  /// first (`artifact.recent`). The host owns the projection; the window
  /// paints only what it returned.
  recent_outputs : Array[@contracts.ArtifactRecord]
  recent_outputs_loaded : Bool
  recent_outputs_error : String
  /// Reason typed into a human-acceptance bar (ADR-0022). `review_task`
  /// scopes it so switching tasks or Chats never reuses another bar's text.
  review_note : String
  review_task : String
}

///|
pub fn TaskState::new() -> TaskState {
  {
    title: "",
    goal: "",
    verify_text: "",
    command: "moon test --target native",
    workspace_id: "",
    machine_id: "",
    workspace_picker_open: false,
    machine_picker_open: false,
    advanced: false,
    tasks: [],
    selected_task: "",
    team_filter: "",
    runs: [],
    selected_run: "",
    detail: None,
    expanded_evidence: [],
    artifact_name: "",
    artifact_text: "",
    events: [],
    event_seq: 0L,
    message: "",
    recent_outputs: [],
    recent_outputs_loaded: false,
    recent_outputs_error: "",
    review_note: "",
    review_task: "",
  }
}

///|
/// A Bot home rail's recent saved outputs (`artifact.recent` with `bot_id`).
/// The host owns the projection; the window paints only what it returned for
/// the currently open Bot.
pub(all) struct BotOutputsState {
  bot_id : String
  outputs : Array[@contracts.ArtifactRecord]
  loaded : Bool
  error : String
}

///|
pub fn BotOutputsState::new() -> BotOutputsState {
  { bot_id: "", outputs: [], loaded: false, error: "", }
}

///|
/// Creation desk (ADR-0023): one chat Task's document output. The desk is a
/// route inside the Workroom, not a new page; `task_id == ""` is the normal
/// Chat. Saved versions live on the host; `body` is only the draft being
/// shown or edited.
pub(all) struct DeskState {
  task_id : String
  /// Output versions for this Task, oldest first (host-ordered).
  versions : Array[@contracts.ArtifactRecord]
  /// Preview/editor text. Seeded from the latest Bot reply when no output
  /// exists yet; it is only persisted by 存为产出.
  body : String
  /// Latest saved version the draft is based on; 0 means no output yet.
  base_version : Int
  editing : Bool
  loading : Bool
  /// The draft was seeded from the latest reply / Task summary.
  from_reply : Bool
  notice : String
  scroll : Double
  scroll_request_id : Int32
}

///|
pub fn DeskState::new() -> DeskState {
  {
    task_id: "",
    versions: [],
    body: "",
    base_version: 0,
    editing: false,
    loading: false,
    from_reply: false,
    notice: "",
    scroll: 0.0,
    scroll_request_id: 0,
  }
}

///|
/// M5 Search page: one query over session and decision text.
pub(all) struct SearchState {
  query : String
  hits : Array[@contracts.SearchHit]
  backend : String
  message : String
}

///|
pub fn SearchState::new() -> SearchState {
  { query: "", hits: [], backend: "", message: "", }
}

///|
pub struct Model {
  page : Page
  /// Selected Manage tab. The page stays one destination while Projects and
  /// Machines switch as internal tabs.
  manage_tab : ManageTab
  /// Bot detail is a route inside the workroom, not an eighth primary entry.
  bot_tab : BotTab
  bots : Array[@contracts.BotRecord]
  chats : Array[ChatProjection]
  /// Active ProjectMembership projection from `project.membership.list`.
  project_memberships : Array[@contracts.ProjectMembership]
  project_memberships_loaded : Bool
  project_membership_message : String
  /// Rich host details backing `chats`; participants, current Agent and
  /// AgentSession state stay available without inventing fields.
  chat_details : Array[@contracts.ChatDetail]
  bots_loaded : Bool
  bots_error : String
  chats_loaded : Bool
  /// Selected Chat transcript, strictly from `chat.messages` and `chat.read`.
  chat_messages : Array[@contracts.ChatMessage]
  chat_messages_chat : String
  chat_messages_after : String
  chat_messages_loaded : Bool
  /// True once a `chat.messages` page reported that no older messages remain.
  /// The transcript shows an explicit "start of conversation" marker instead
  /// of silently stopping pagination.
  chat_history_exhausted : Bool
  chat_read_cursor : Int64
  chat_live_text : String
  /// Current-turn reasoning snapshot from `chat.read`; kept out of the final
  /// assistant message so the live surface can collapse it after the answer.
  chat_live_thinking : String
  /// Current-turn answer snapshot. It wins over `chat.messages` until the host
  /// projects the final assistant message, which avoids a duplicate flash.
  chat_live_answer : String
  chat_thinking_open : Bool
  /// "thinking", "answering" or "done"; phase changes drive auto-collapse.
  chat_thinking_phase : String
  /// Identity of the body being progressively revealed: a live turn key or a
  /// projected assistant message id. Keeps typewriter state across the swap.
  chat_reveal_key : String
  chat_reveal_count : Int32
  /// DSH's ACP bridge only delivers reasoning after the model step commits, so
  /// reveal the received snapshot progressively instead of showing one block.
  chat_thinking_reveal_count : Int32
  /// True while the transcript keeps its viewport on the newest content. User
  /// scrolling away clears it; sending or reaching the bottom re-arms it.
  chat_follow_latest : Bool
  chat_scroll_offset : Double
  /// Monotonic `ScrollRequest` id for the transcript. It is bumped while
  /// following so each new answer chunk can request the freshly measured
  /// bottom offset.
  chat_scroll_request_id : Int32
  chat_session_state : String
  /// AgentSession id targeted by a Task/Run/Artifact or Decision backlink.
  /// Non-empty while the Workroom focuses that session's handoff boundary;
  /// a plain Chat selection clears it.
  chat_focus_session : String
  /// Terminal reason of the selected Chat's latest AgentSession, for example
  /// `project_access_revoked` or `chat_archived`. Empty while live.
  chat_session_end_reason : String
  chat_pending_decision : String
  chat_workspace_id : String
  chat_worktree_id : String
  chat_git_status_text : String
  chat_git_diff_text : String
  chat_git_status_loading : Bool
  chat_git_diff_loading : Bool
  chat_git_review_workspace : String
  chat_git_review_worktree : String
  /// True while the newest page or a forward page chain is being fetched.
  chat_messages_in_flight : Bool
  /// True only while an older page requested by scrolling near the top is in
  /// flight. Routine polls never set it, so the transcript does not flash its
  /// "loading more" label on a background poll.
  chat_loading_older : Bool
  /// Set when an older page was prepended: after the next layout publishes
  /// the new content height, the scroll offset is corrected by the exact
  /// height delta so the reader's viewport stays on the same message.
  chat_prepend_settle : Bool
  chat_prepend_base_height : Double
  chat_prepend_base_offset : Double
  /// Set when transcript content changed. The poll loop dispatches one
  /// `ChatViewSettled` after the next layout so a following viewport lands on
  /// the freshly measured bottom. Empty polls never set it.
  chat_scroll_settle : Bool
  /// Chat id currently being resolved through `chat.get`; prevents a route
  /// list refresh and a direct open from racing two detail requests.
  chat_get_chat : String
  chat_error : String
  chat_notice : String
  /// Prompt held while an inactive Chat's Agent session starts; sent once the
  /// session becomes active so Enter always produces a turn.
  chat_pending_prompt : String
  chat_draft : ChatDraft
  bot_draft : BotDraft
  worktrees : Array[WorkspaceWorktrees]
  bot_agents : Array[@contracts.AgentRecord]
  bot_agents_bot : String
  bot_agents_loaded : Bool
  agent_draft : AgentDraft
  bot_policy_draft : BotPolicyDraft
  bot_project_filter : String
  bot_project_filter_open : Bool
  /// Deep-link target held until the matching projection arrives.
  route_target : RouteTarget
  route_note : String
  /// Host trigger projection (`trigger.list`) and its Bot-page presentation.
  /// `automations` stays in sync with the active language so switching
  /// languages never leaves stale cadence copy on screen.
  triggers : Array[@contracts.TriggerRecord]
  triggers_loaded : Bool
  triggers_error : String
  /// Trigger id whose disable/enable RPC is in flight; empty when idle.
  trigger_action_id : String
  /// Diagnostic from the last disable/enable attempt; separate from load errors
  /// so a failed action never withdraws the loaded rows.
  trigger_action_error : String
  triggers_now_ms : Int64
  automations : Array[BotAutomation]
  selected_bot : String
  selected_chat : String
  /// ADR-0024 §6: active participant Bot currently addressed by the composer
  /// for the selected Chat. Single-Bot Chats keep their legacy default; a
  /// multi-Bot Chat uses this recipient for send, start and stop.
  chat_recipient_bot : String
  composer_bot_picker_open : Bool
  /// Agent chosen for this Chat's next session; "" means the bound Agent.
  chat_agent_choice : String
  composer_agent_picker_open : Bool
  /// Chat and target Agent of an in-flight `chat.agent.switch`. Non-empty
  /// while the host prepares the new runtime and commits the handoff; cleared
  /// on the result or failure so the composer unlocks only after one outcome.
  chat_agent_switching_chat : String
  chat_agent_switching_agent : String
  composing_new_chat : Bool
  bot_work_open : String
  bot_show_all : Bool
  bot_agent_manage : Bool
  bot_comment : String
  bot_comment_note : String
  host : HostProjection
  machines : Array[@contracts.MachineRecord]
  machines_loaded : Bool
  machine_busy : String
  machine_message : String
  draft : MachineDraft
  project : ProjectState
  agent : AgentState
  /// Floating workspace overlay: a parallel note/Agent/terminal surface that
  /// never replaces the current route. Geometry and tab state stay in-model
  /// when the overlay is closed.
  float : FloatWorkspace
  inbox : InboxState
  task : TaskState
  /// Bot home rail: one Bot's newest saved output per Task.
  bot_outputs : BotOutputsState
  /// Shared Bot memory rail + Memory tab (`bot.memory.read`/`write`).
  bot_memory : BotMemoryState
  /// Creation desk route (ADR-0023); empty `task_id` keeps the Chat page.
  desk : DeskState
  /// Team Lite cockpit projection. It reads only host RPC results and keeps
  /// Review as a projection sheet, never a second Team/Review store.
  team : TeamState
  search : SearchState
  /// Create-Bot wizard. It only queues existing RPC commands and watches
  /// their results; see `bot_setup.mbt`.
  bot_setup : BotSetup
  /// Appearance mode; seeded at startup from the saved choice, else
  /// MONEXUS_THEME, and flipped by the Settings page.
  theme_mode : ThemeMode
  /// Diagnostic from startup preference loading or the last save attempt;
  /// empty when nothing needs reporting.
  theme_note : String
  /// UI language; seeded at startup from the saved choice, else MONEXUS_LANG,
  /// and flipped by the Settings page.
  lang : Lang
  /// Diagnostic from startup language loading or the last save attempt; empty
  /// when nothing needs reporting.
  lang_note : String
  /// Key of the nav/row currently hovered, for hover washes on hand-painted
  /// rows (buttons carry their own hover styles).
  hover_row : String
  /// Bumped on every page switch so the body scroll view resets to the top.
  scroll_epoch : Int32
  /// Last clipboard action result, shown in the status bar. IDs are secondary
  /// metadata in this shell, so the copy affordance needs visible feedback.
  clipboard_note : String
}

///|
/// Environment-only constructor used by tests, screenshot scenes and callers
/// that do not have async file access. The desktop entry point builds the
/// model with `new_with_preferences(startup_theme(), startup_language())` so
/// saved Settings choices win over `MONEXUS_THEME`/`MONEXUS_LANG`.
pub fn Model::new() -> Model {
  Model::new_with_preferences(
    startup_theme_from_env(),
    startup_language_from_env(),
  )
}

///|
/// Appearance-only constructor for callers that read the theme preference but
/// keep the environment language.
pub fn Model::new_with_startup(startup : StartupTheme) -> Model {
  Model::new_with_preferences(startup, startup_language_from_env())
}

///|
/// Representative note used by `MONEXUS_SCENE_FLOAT=note` screenshots. It
/// exercises every supported inline and block treatment without involving the
/// local note store, so captures stay deterministic.
fn scene_float_note_content() -> String {
  "# 周会笔记\n\n浮窗里的 **排版编辑**，也保留 *源码模式* 与 ~~旧结论~~。\n行内命令 `moon test`，以及 [设计文档](https://example.com/design)。\n\n## 本周完成\n\n- 完成 **Note 编辑器**\n- 补齐 *中文 IME* 验证\n- 检查引用与代码块\n\n1. 运行测试\n2. 更新截图\n3. 等待双平台 CI\n\n> 笔记仍以 `.md` 保存，自动存盘保持不变。\n\n```moonbit\nlet note = @app.float_note_make(...)\n```\n\n---\n\n下周继续 review。"
}

///|
pub fn Model::new_with_preferences(
  startup : StartupTheme,
  language : StartupLanguage,
) -> Model {
  let state_dir = @client.default_state_dir()
  let route_value = match @env.get_env_var("MONEXUS_ROUTE") {
    Some(value) if value.trim() != "" => Some(value)
    _ =>
      match @env.get_env_var("MONEXUS_SCENE_PAGE") {
        Some(value) if value.contains("/") => Some(value)
        _ => None
      }
  }
  let route_target = match route_value {
    Some(value) => parse_route(value)
    None => RouteWorkroom
  }
  let page = match route_target {
    RouteWorkroom => Workroom
    RouteBot(_) => BotDetail
    RouteChat(_) => Workroom
    RouteProjects(_) => Manage
  }
  let page = match route_value {
    Some(_) => page
    _ =>
      match @env.get_env_var("MONEXUS_SCENE_PAGE") {
        Some(value) => Page::from_label(value)
        // With no route and no scene, the window opens on 今日.
        None => Today
      }
  }
  let manage_tab = match route_target {
    RouteProjects(_) => ManageProjects
    _ =>
      match @env.get_env_var("MONEXUS_SCENE_PAGE") {
        Some(value) =>
          if value.has_prefix("project") || value == "projects" {
            ManageProjects
          } else {
            manage_tab_from_label(value)
          }
        None => ManageProjects
      }
  }
  let mut host = HostProjection::new(state_dir)
  // Scene overrides let `moui screenshot` capture deterministic online and
  // offline states without a running host.
  match @env.get_env_var("MONEXUS_SCENE_HOST") {
    Some(value) =>
      match value.to_lower() {
        "online" =>
          host = {
            ..host,
            link: Online,
            host_id: "host_scene",
            version: @contracts.PRODUCT_VERSION,
            ws_url: "ws://127.0.0.1:0/ws",
            token_status: "present (host.json 0600, scene)",
            event_seq: 3L,
            event_count: 3,
            last_event: "host.heartbeat",
          }
        "offline" =>
          host = {
            ..host,
            link: Offline,
            last_error: "host.json not found (scene)",
          }
        _ => ()
      }
    None => ()
  }
  let mut machines : Array[@contracts.MachineRecord] = []
  match @env.get_env_var("MONEXUS_SCENE_MACHINES") {
    Some(value) =>
      if value.to_lower() == "demo" {
        machines = [
          scene_machine(
            "mch_scene_online",
            "studio",
            @contracts.MACHINE_STATUS_ONLINE,
            "",
          ),
          scene_machine(
            "mch_scene_degraded",
            "builder",
            @contracts.MACHINE_STATUS_DEGRADED,
            "",
          ),
          scene_machine(
            "mch_scene_offline",
            "old-box",
            @contracts.MACHINE_STATUS_OFFLINE,
            "Unreachable: SSH connection failed",
          ),
        ]
      }
    None => ()
  }
  let mut float = FloatWorkspace::new(language.language)
  match @env.get_env_var("MONEXUS_SCENE_FLOAT") {
    Some(value) => {
      let scene = value.to_lower()
      if scene != "" && scene != "off" && scene != "closed" {
        float = { ..float, open: true, }
        if scene.contains("agent") {
          float = float_new_kind_tab(float, FloatAgent)
        }
        if scene.contains("terminal") {
          float = float_new_kind_tab(float, FloatTerminal)
        }
        if scene.contains("menu") {
          float = { ..float, menu_open: true, }
        }
        if scene.contains("note") {
          match float_active_note(float) {
            Some(note) => {
              let seeded = float_note_replace_content(
                note,
                scene_float_note_content(),
              )
              let seeded = { ..seeded, state: FloatNoteSaved, revision: 0, }
              let seeded = float_note_set_source_mode(
                seeded,
                scene.contains("source"),
              )
              float = float_note_updated(float, note.id, fn(_current) { seeded })
            }
            None => ()
          }
        }
      }
    }
    None => ()
  }
  let mut project = ProjectState::new()
  match @env.get_env_var("MONEXUS_SCENE_TERMINAL") {
    Some(value) => {
      let scene = value.to_lower()
      if scene != "" && scene != "off" && scene != "closed" {
        let workspace = scene_terminal_workspace()
        let transcript = scene_terminal_transcript()
        let (rows, cols) = terminal_focused_pty_size()
        let emulator = terminal_emulator_for_size(rows, cols)
        emulator.feed(transcript)
        project = {
          ..project,
          root: workspace.root,
          workspace: Some(workspace),
          workspaces: [workspace],
          workspaces_loaded: true,
          projects: [],
          projects_loaded: true,
          terminal_id: "sess_scene",
          terminal_text: transcript,
          terminal_cursor: 0L,
          terminal_focus: true,
          terminal_state: TerminalRunning,
          terminal_eof: false,
          terminal_target_rows: rows,
          terminal_target_cols: cols,
          terminal_pty_rows: rows,
          terminal_pty_cols: cols,
          terminal_scroll_epoch: 1,
          terminal_emulator: emulator,
        }
      }
    }
    None => ()
  }
  match @env.get_env_var("MONEXUS_SCENE_FILES") {
    Some(value) =>
      if value.to_lower() == "explorer" {
        let workspace = match project.workspace {
          Some(record) => record
          None => scene_terminal_workspace()
        }
        project = {
          ..project,
          root: workspace.root,
          workspace: Some(workspace),
          workspaces: [workspace],
          workspaces_loaded: true,
          projects: [],
          projects_loaded: true,
          entries: [
            {
              name: "apps",
              path: "apps",
              kind: "dir",
              is_dir: true,
              size: 0L,
            },
            {
              name: "packages",
              path: "packages",
              kind: "dir",
              is_dir: true,
              size: 0L,
            },
            {
              name: "services",
              path: "services",
              kind: "dir",
              is_dir: true,
              size: 0L,
            },
            {
              name: "README.md",
              path: "README.md",
              kind: "file",
              is_dir: false,
              size: 4096L,
            },
            {
              name: "VERSION",
              path: "VERSION",
              kind: "file",
              is_dir: false,
              size: 12L,
            },
          ],
          dir_entries: [
            {
              path: "apps",
              entries: [
                {
                  name: "desktop",
                  path: "apps/desktop",
                  kind: "dir",
                  is_dir: true,
                  size: 0L,
                },
                {
                  name: "README.md",
                  path: "apps/README.md",
                  kind: "file",
                  is_dir: false,
                  size: 2048L,
                },
              ],
            },
            {
              path: "apps/desktop",
              entries: [
                {
                  name: "app",
                  path: "apps/desktop/app",
                  kind: "dir",
                  is_dir: true,
                  size: 0L,
                },
                {
                  name: "moon.mod",
                  path: "apps/desktop/moon.mod",
                  kind: "file",
                  is_dir: false,
                  size: 512L,
                },
              ],
            },
            {
              path: "apps/desktop/app",
              entries: [
                {
                  name: "model.mbt",
                  path: "apps/desktop/app/model.mbt",
                  kind: "file",
                  is_dir: false,
                  size: 98304L,
                },
                {
                  name: "view.mbt",
                  path: "apps/desktop/app/view.mbt",
                  kind: "file",
                  is_dir: false,
                  size: 65536L,
                },
                {
                  name: "workroom_view.mbt",
                  path: "apps/desktop/app/workroom_view.mbt",
                  kind: "file",
                  is_dir: false,
                  size: 57344L,
                },
                {
                  name: "bots_page.mbt",
                  path: "apps/desktop/app/bots_page.mbt",
                  kind: "file",
                  is_dir: false,
                  size: 8192L,
                },
              ],
            },
          ],
          expanded_dirs: [
            "apps",
            "apps/desktop",
            "apps/desktop/app",
          ],
          selected: "apps/desktop/app/model.mbt",
          content: "///|\npub fn update(model : Model, msg : Msg) -> Model {\n  let (next, _) = update_full(model, msg)\n  next\n}\n",
          dirty: false,
          status_text: " M apps/desktop/app/model.mbt\n",
          diff_text: "@@ -1 +1 @@\n-pub fn update(model : Model, msg : Msg) -> Model {\n+pub fn update(model : Model, msg : Msg) -> Model {\n",
        }
      }
    None => ()
  }
  let mut bots : Array[@contracts.BotRecord] = []
  let mut bots_loaded = false
  match @env.get_env_var("MONEXUS_SCENE_BOTS") {
    Some(value) =>
      if value.to_lower() == "demo" {
        bots = [
          scene_bot(
            "bot_01M8KVS2BY5WWPDSYF00000001",
            "Research",
            @contracts.BOT_CREATE_POLICY_ASK,
            "/Users/demo/.monexus/bots/research",
          ),
          scene_bot(
            "bot_01M8KVS2BY5WWPDSYF00000002",
            "Builder",
            @contracts.BOT_CREATE_POLICY_AUTO,
            "",
          ),
        ]
        bots_loaded = true
        if !project.projects_loaded {
          project = { ..project, projects: [], projects_loaded: true, }
        }
        if !project.workspaces_loaded {
          project = { ..project, workspaces: [], workspaces_loaded: true, }
        }
      }
    None => ()
  }
  match @env.get_env_var("MONEXUS_SCENE_TEAM") {
    Some(value) =>
      if value.trim() != "" && value.to_lower() != "off" {
        if bots.is_empty() {
          bots = scene_team_bots()
          bots_loaded = true
        }
        project = {
          ..project,
          projects: [scene_team_project()],
          projects_loaded: true,
          selected_project: "prj_scene",
          workspaces: [scene_team_workspace()],
          workspaces_loaded: true,
          workspace: Some(scene_team_workspace()),
          root: scene_team_workspace().root,
        }
      }
    None => ()
  }
  let model = {
    page,
    manage_tab,
    bot_tab: BotHome,
    bots,
    chats: [],
    project_memberships: [],
    project_memberships_loaded: bots_loaded ||
      project.projects_loaded ||
      project.workspaces_loaded,
    project_membership_message: "",
    chat_details: [],
    bots_loaded,
    bots_error: "",
    chats_loaded: false,
    chat_messages: [],
    chat_messages_chat: "",
    chat_messages_after: "",
    chat_messages_loaded: false,
    chat_history_exhausted: false,
    chat_read_cursor: 0L,
    chat_live_text: "",
    chat_live_thinking: "",
    chat_live_answer: "",
    chat_thinking_open: false,
    chat_thinking_phase: "done",
    chat_reveal_key: "",
    chat_reveal_count: 0,
    chat_thinking_reveal_count: 0,
    chat_follow_latest: false,
    chat_scroll_offset: 0.0,
    chat_scroll_request_id: 0,
    chat_session_state: "",
    chat_focus_session: "",
    chat_session_end_reason: "",
    chat_pending_decision: "",
    chat_workspace_id: "",
    chat_worktree_id: "",
    chat_git_status_text: "",
    chat_git_diff_text: "",
    chat_git_status_loading: false,
    chat_git_diff_loading: false,
    chat_git_review_workspace: "",
    chat_git_review_worktree: "",
    chat_messages_in_flight: false,
    chat_loading_older: false,
    chat_prepend_settle: false,
    chat_prepend_base_height: 0.0,
    chat_prepend_base_offset: 0.0,
    chat_scroll_settle: false,
    chat_get_chat: "",
    chat_error: "",
    chat_notice: "",
    chat_pending_prompt: "",
    chat_draft: ChatDraft::new(),
    bot_draft: BotDraft::new(),
    worktrees: [],
    bot_agents: [],
    bot_agents_bot: "",
    bot_agents_loaded: false,
    agent_draft: AgentDraft::new(),
    bot_policy_draft: BotPolicyDraft::new(),
    bot_project_filter: "",
    bot_project_filter_open: false,
    route_target,
    route_note: "",
    triggers: [],
    triggers_loaded: bots_loaded,
    triggers_error: "",
    trigger_action_id: "",
    trigger_action_error: "",
    triggers_now_ms: 0L,
    automations: [],
    selected_bot: "",
    selected_chat: "",
    chat_recipient_bot: "",
    composer_bot_picker_open: false,
    chat_agent_choice: "",
    composer_agent_picker_open: false,
    chat_agent_switching_chat: "",
    chat_agent_switching_agent: "",
    composing_new_chat: false,
    bot_work_open: "",
    bot_show_all: false,
    bot_agent_manage: false,
    bot_comment: "",
    bot_comment_note: "",
    host,
    machines,
    machines_loaded: machines.length() > 0,
    machine_busy: "",
    machine_message: "",
    draft: MachineDraft::new(),
    project,
    agent: AgentState::new(),
    float,
    inbox: InboxState::new(),
    task: TaskState::new(),
    bot_outputs: BotOutputsState::new(),
    bot_memory: BotMemoryState::new(),
    desk: DeskState::new(),
    team: match @env.get_env_var("MONEXUS_SCENE_TEAM") {
      Some(value) if value.trim() != "" && value.to_lower() != "off" =>
        scene_team_state(value.to_lower())
      _ =>
        if bots_loaded {
          { ..TeamState::new(), teams_loaded: true }
        } else {
          TeamState::new()
        }
    },
    search: SearchState::new(),
    bot_setup: bot_setup_initial(language.language),
    theme_mode: startup.mode,
    theme_note: startup.note,
    lang: language.language,
    lang_note: language.note,
    hover_row: "",
    scroll_epoch: 0,
    clipboard_note: "",
  }
  let model = if page == BotDetail && bots_loaded && !bots.is_empty() {
    let bot_id = bots[0].id
    {
      ..model,
      bot_outputs: bot_outputs_without_host(bot_id),
      bot_memory: bot_memory_without_host(bot_id),
    }
  } else {
    model
  }
  let model = match @env.get_env_var("MONEXUS_SCENE_CHAT") {
    Some(value) if value.to_lower() == "demo" => scene_chat_model(model)
    _ => model
  }
  let model = match @env.get_env_var("MONEXUS_SCENE_CHAT_MULTIBOT") {
    Some(value) => scene_chat_multibot_model(model, value.to_lower())
    _ => model
  }
  let model = match @env.get_env_var("MONEXUS_SCENE_CHAT_SWITCH") {
    Some(value) => scene_chat_switch_model(model, value.to_lower())
    _ => model
  }
  let model = match @env.get_env_var("MONEXUS_SCENE_CHAT_REVOCATION") {
    Some(value) => scene_chat_revocation_model(model, value.to_lower())
    _ => model
  }
  match @env.get_env_var("MONEXUS_SCENE_WORK") {
    Some(value) if value.to_lower() == "demo" => scene_work_model(model)
    _ => model
  }
}

///|
/// Deterministic Bot rows for `MONEXUS_SCENE_BOTS=demo` screenshots.
fn scene_bot(
  id : String,
  name : String,
  policy : String,
  home : String,
) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    name~,
    created_at="2026-01-01T00:00:00Z",
    home~,
    create_policy=policy,
  )
}

///|
/// Deterministic Agent rows for `MONEXUS_SCENE_CHAT=demo` screenshots.
fn scene_agent(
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
    hash="sha256:scene",
  )
  @contracts.AgentRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    bot_id~,
    name~,
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
}

///|
/// One quieter Chat row for `MONEXUS_SCENE_CHAT=demo`; it keeps the same
/// contract shape as a host projection so list density can be reviewed without
/// inventing a second UI store.
fn scene_chat_summary(
  id : String,
  title : String,
  bot_id : String,
  agent_name : String,
  updated_at : String,
) -> @contracts.ChatDetail {
  let chat = @contracts.ChatRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    title~,
    created_at="2026-01-01T00:00:00Z",
    project_id="prj_scene",
  )
  let agent = scene_agent("agn_" + id, bot_id, agent_name)
  @contracts.ChatDetail::new(
    chat={ ..chat, updated_at, },
    participants=[
      @contracts.ChatParticipant::new(
        chat_id=id,
        bot_id~,
        added_at="2026-01-01T00:00:00Z",
      ),
    ],
    agent=Some(agent),
  )
}

///|
/// A live Chat for `MONEXUS_SCENE_CHAT=demo`: an active Agent session, two
/// switchable Agents and a short transcript, so the composer's Agent control
/// and reply surface can be checked on a screenshot without a host.
fn scene_chat_model(model : Model) -> Model {
  let bot = if model.bots.is_empty() {
    scene_bot(
      "bot_scene_chat",
      "Research",
      @contracts.BOT_CREATE_POLICY_ASK,
      "",
    )
  } else {
    model.bots[0]
  }
  let first = scene_agent("agn_scene_first", bot.id, "Research · planner")
  let second = scene_agent("agn_scene_second", bot.id, "Research · reviewer")
  let builder = if model.bots.length() > 1 {
    model.bots[1]
  } else {
    bot
  }
  let workspace = scene_terminal_workspace()
  let chat = @contracts.ChatRecord::new(
    id="cht_scene_chat",
    org_id=@contracts.ORG_LOCAL,
    title="Ship the 0.1.0 desktop build",
    created_at="2026-01-01T00:00:00Z",
    project_id="prj_scene",
  )
  let session = @contracts.AgentSession::new(
    id="asn_scene_chat",
    chat_id=chat.id,
    agent_id=first.id,
    permission_snapshot_hash="sha256:scene",
    started_at="2026-01-01T00:00:00Z",
    workspace_id=workspace.id,
    state=@contracts.AGENT_SESSION_STATE_ACTIVE,
    worktree_id="",
  )
  let detail = @contracts.ChatDetail::new(
    chat={ ..chat, updated_at: "2026-01-02T00:00:00Z" },
    participants=[
      @contracts.ChatParticipant::new(
        chat_id=chat.id,
        bot_id=bot.id,
        added_at="2026-01-01T00:00:00Z",
      ),
    ],
    active_agent_session=Some(session),
    agent=Some(first),
  )
  let user = @contracts.ChatMessage::new(
    id="msg_scene_user",
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body="Ship the release notes and verify the desktop build.",
    digest="",
    created_at="2026-01-02T00:00:00Z",
  )
  let assistant = @contracts.ChatMessage::new(
    id="msg_scene_assistant",
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="Release notes are drafted and the desktop build is green. I am checking the remaining UI defects now.",
    digest="",
    created_at="2026-01-02T00:01:00Z",
  )
  let details : Array[@contracts.ChatDetail] = [
    detail,
    scene_chat_summary(
      "cht_scene_handoff",
      "Review the Agent handoff contract",
      bot.id,
      "Research · reviewer",
      "2026-01-01T23:42:00Z",
    ),
    scene_chat_summary(
      "cht_scene_debian",
      "Rotate the Debian smoke runner",
      builder.id,
      "Builder · ops",
      "2026-01-01T21:08:00Z",
    ),
    scene_chat_summary(
      "cht_scene_macos",
      "Package the macOS build",
      builder.id,
      "Builder · release",
      "2026-01-01T18:15:00Z",
    ),
    scene_chat_summary(
      "cht_scene_teamlite",
      "Team Lite review notes",
      bot.id,
      "Research · planner",
      "2025-12-31T22:10:00Z",
    ),
    scene_chat_summary(
      "cht_scene_moui",
      "MoUI screenshot skill",
      builder.id,
      "Builder · tools",
      "2025-12-30T09:24:00Z",
    ),
    scene_chat_summary(
      "cht_scene_multica",
      "Multica competitive notes",
      bot.id,
      "Research · scout",
      "2025-12-29T16:33:00Z",
    ),
  ]
  // ADR-0022: this Chat's handoff waits for the owner, so the scene shows
  // the tracked-Task bar and its three answers.
  let review_task : @contracts.TaskRecord = {
    ..@contracts.TaskRecord::new(
      id="tsk_scene_chat_review",
      title="Ship the 0.1.0 desktop build",
      goal="Ship the release notes and verify the desktop build.",
      parent_id="",
      project_id="",
      agent_id=first.id,
      workspace_id=workspace.id,
      verify=[],
      created_at="2026-01-02T00:00:00Z",
      status=@contracts.TASK_STATUS_WAITING_APPROVAL,
      chat_id=chat.id,
      accept_mode=@contracts.TASK_ACCEPT_MODE_HUMAN,
      assignee_bot_id=bot.id,
    ),
    updated_at: "2026-01-02T00:01:30Z",
  }
  let model = update(model, ProjectCatalogLoaded([scene_team_project()]))
  let model = update(model, ProjectWorkspaces([workspace]))
  let model = update(
    model,
    ProjectMembershipsLoaded([
      @contracts.ProjectMembership::new(
        project_id="prj_scene",
        bot_id=bot.id,
        added_at="2026-01-01T00:00:00Z",
      ),
    ]),
  )
  let model = update(model, BotsLoaded([bot]))
  let model = update(model, BotAgentsLoaded(bot.id, [first, second]))
  let model = update(model, ChatsLoaded(details))
  let model = update(model, ChatOpened(detail))
  let model = update(model, TasksLoaded([review_task]))
  let model = update(model, AgentWorkspaceSelect(workspace.id))
  let review_workspace = model.chat_git_review_workspace
  let review_worktree = model.chat_git_review_worktree
  let model = update(
    model,
    ChatGitStatusLoaded(review_workspace, review_worktree, scene_git_status_text()),
  )
  let model = update(
    model,
    ChatGitDiffLoaded(
      review_workspace,
      review_worktree,
      "",
      scene_git_diff_text(),
    ),
  )
  let model = update(
    model,
    ChatMessagesLoaded(chat.id, [user, assistant], false, ChatPageLatest),
  )
  {
    ..model,
    project: { ..model.project, workspace: Some(workspace), root: workspace.root },
    team: { ..model.team, teams_loaded: true, teams_error: "" },
  }
}

///|
/// Deterministic multi-Bot Chat for `MONEXUS_SCENE_CHAT_MULTIBOT=demo|no-session`
/// screenshots. It extends the `MONEXUS_SCENE_CHAT=demo` fixture with a second
/// active participant, each Bot's own `participant_states`, a recipient
/// selector, routed owner messages and session-resolved assistant labels.
/// `no-session` leaves the second Bot participant active without a session so
/// the composer paints the start-session hint, disables Send and offers Start
/// session for the recipient's Agent. It never writes to a host.
fn scene_chat_multibot_model(model : Model, kind : String) -> Model {
  if kind != "demo" && kind != "no-session" {
    return model
  }
  let base = update(scene_chat_model(model), SelectPage(Workroom))
  let detail = match chat_detail_by_id(base.chat_details, "cht_scene_chat") {
    Some(value) => value
    None => return base
  }
  if detail.participants.is_empty() || detail.agent is None {
    return base
  }
  let bot_a_id = detail.participants[0].bot_id
  let bot_a = match bot_by_id(base.bots, bot_a_id) {
    Some(value) => value
    None =>
      match base.bots {
        [value, ..] => value
        [] => scene_bot("bot_scene_chat", "Research", @contracts.BOT_CREATE_POLICY_ASK, "")
      }
  }
  let builder = if base.bots.length() > 1 && base.bots[1].id != bot_a.id {
    base.bots[1]
  } else {
    scene_team_bots()[1]
  }
  let first = match detail.agent {
    Some(value) => value
    None => scene_agent("agn_scene_first", bot_a.id, "Research · planner")
  }
  let session_a = match detail.active_agent_session {
    Some(value) => value
    None => return base
  }
  let builder_agent = scene_agent("agn_scene_builder", builder.id, "Builder · reviewer")
  let workspace_id = session_a.workspace_id
  let with_session = kind == "demo"
  let session_b = if with_session {
    Some(
      @contracts.AgentSession::new(
        id="asn_scene_chat_b",
        chat_id=detail.chat.id,
        agent_id=builder_agent.id,
        permission_snapshot_hash="sha256:scene-builder",
        started_at="2026-01-02T00:04:00Z",
        workspace_id~,
        state=@contracts.AGENT_SESSION_STATE_WAITING,
        worktree_id="",
      ),
    )
  } else {
    None
  }
  let participant_a = detail.participants[0]
  let participant_b = @contracts.ChatParticipant::new(
    chat_id=detail.chat.id,
    bot_id=builder.id,
    added_at="2026-01-02T00:04:00Z",
    state=@contracts.PARTICIPANT_STATE_ACTIVE,
  )
  let state_a = @contracts.ChatParticipantState::new(
    participant=participant_a,
    active_agent_session=Some(session_a),
    latest_agent_session=Some(session_a),
    agent=Some(first),
  )
  let state_b = @contracts.ChatParticipantState::new(
    participant=participant_b,
    active_agent_session=session_b,
    latest_agent_session=session_b,
    agent=Some(builder_agent),
  )
  let legacy_active = if session_b is Some(_) {
    None
  } else {
    Some(session_a)
  }
  let legacy_agent = if session_b is Some(_) {
    Some(builder_agent)
  } else {
    Some(first)
  }
  let legacy_latest = if session_b is Some(_) {
    session_b
  } else {
    Some(session_a)
  }
  let chat = {
    ..detail.chat,
    updated_at: if with_session { "2026-01-02T00:06:00Z" } else { "2026-01-02T00:05:00Z" },
  }
  let current = @contracts.ChatDetail::new(
    chat~,
    participants=[participant_a, participant_b],
    active_agent_session=legacy_active,
    agent=legacy_agent,
    latest_agent_session=legacy_latest,
    participant_states=[state_a, state_b],
  )
  let details = base.chat_details.map(fn(existing) {
    if existing.chat.id == "cht_scene_chat" {
      current
    } else {
      existing
    }
  })
  let user_a = @contracts.ChatMessage::new(
    id="msg_scene_user",
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body="Ship the release notes and verify the desktop build.",
    digest="",
    created_at="2026-01-02T00:00:00Z",
    recipient_bot_id=bot_a.id,
  )
  let assistant_a = @contracts.ChatMessage::new(
    id="msg_scene_assistant",
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="Release notes are drafted and the desktop build is green. I am checking the remaining UI defects now.",
    digest="",
    created_at="2026-01-02T00:01:00Z",
    agent_session_id=session_a.id,
  )
  let user_b = @contracts.ChatMessage::new(
    id="msg_scene_user_builder",
    chat_id=chat.id,
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body="Builder, review the macOS packaging diff and hand over the result.",
    digest="",
    created_at="2026-01-02T00:05:00Z",
    recipient_bot_id=builder.id,
  )
  let messages : Array[@contracts.ChatMessage] = [user_a, assistant_a, user_b]
  if with_session {
    let assistant_b = @contracts.ChatMessage::new(
      id="msg_scene_assistant_builder",
      chat_id=chat.id,
      role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
      body_ref="",
      body="Builder reviewed the macOS packaging diff and is waiting for the next check.",
      digest="",
      created_at="2026-01-02T00:06:00Z",
      agent_session_id="asn_scene_chat_b",
    )
    messages.push(assistant_b)
  }
  let memberships = [
    @contracts.ProjectMembership::new(
      project_id="prj_scene",
      bot_id=bot_a.id,
      added_at="2026-01-01T00:00:00Z",
    ),
    @contracts.ProjectMembership::new(
      project_id="prj_scene",
      bot_id=builder.id,
      added_at="2026-01-02T00:04:00Z",
    ),
  ]
  let model = update(base, BotsLoaded([bot_a, builder]))
  let model = update(model, ProjectMembershipsLoaded(memberships))
  let model = update(model, ChatsLoaded(details))
  let model = update(model, ChatOpened(current))
  let model = update(model, SelectChatRecipient(builder.id))
  let model = update(model, BotAgentsLoaded(builder.id, [builder_agent]))
  let review_workspace = model.chat_git_review_workspace
  let review_worktree = model.chat_git_review_worktree
  let model = update(
    model,
    ChatGitStatusLoaded(review_workspace, review_worktree, scene_git_status_text()),
  )
  let model = update(
    model,
    ChatGitDiffLoaded(review_workspace, review_worktree, "", scene_git_diff_text()),
  )
  // scene_chat_model already loaded its legacy single-Bot messages. The
  // metadata-refresh path in ChatOpened keeps them, so clear the transcript
  // before loading the multi-Bot records; otherwise merge_chat_messages keeps
  // the legacy copies of msg_scene_user/msg_scene_assistant without recipients.
  let cleared = {
    ..model,
    chat_messages: [],
    chat_messages_chat: chat.id,
    chat_messages_after: "",
    chat_messages_loaded: false,
    chat_history_exhausted: false,
  }
  let model = update(
    cleared,
    ChatMessagesLoaded(chat.id, messages, false, ChatPageLatest),
  )
  {
    ..model,
    project: { ..model.project, workspace: Some(scene_terminal_workspace()), root: scene_terminal_workspace().root },
    team: { ..model.team, teams_loaded: true, teams_error: "" },
  }
}

///|
/// Deterministic in-flight switch or handoff-boundary state for
/// `MONEXUS_SCENE_CHAT_SWITCH=switching|handoff` screenshots. It only applies
/// to the live `MONEXUS_SCENE_CHAT=demo` Chat and never writes to a host.
fn scene_chat_switch_model(model : Model, kind : String) -> Model {
  if model.selected_chat != "cht_scene_chat" {
    return model
  }
  match kind {
    "switching" => {
      let (switching, _) = update_full(model, ComposerAgent("agn_scene_second"))
      switching
    }
    "handoff" => scene_chat_handoff_fixture(model)
    _ => model
  }
}

///|
/// Deterministic revoked or archived project Chat state for
/// `MONEXUS_SCENE_CHAT_REVOCATION=revoked|archived` screenshots. It only
/// applies to the live `MONEXUS_SCENE_CHAT=demo` Chat and never writes to a
/// host.
fn scene_chat_revocation_model(model : Model, kind : String) -> Model {
  if kind != "revoked" && kind != "archived" {
    return model
  }
  let detail = match chat_detail_by_id(model.chat_details, "cht_scene_chat") {
    Some(value) => value
    None => return model
  }
  let session = match detail.active_agent_session {
    Some(value) => value
    None => return model
  }
  let agent = match detail.agent {
    Some(value) => value
    None => return model
  }
  if model.bots.is_empty() {
    return model
  }
  let bot = model.bots[0]
  let archived = kind == "archived"
  let ended = {
    ..session,
    state: @contracts.AGENT_SESSION_STATE_ENDED,
    end_reason: if archived {
      @contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED
    } else {
      @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED
    },
    ended_at: "2026-01-02T00:10:00Z",
    updated_at: "2026-01-02T00:10:00Z",
  }
  let chat = if archived {
    {
      ..detail.chat,
      state: @contracts.CHAT_STATE_ARCHIVED,
      archived_at: "2026-01-02T00:10:00Z",
      updated_at: "2026-01-02T00:10:00Z",
    }
  } else {
    { ..detail.chat, updated_at: "2026-01-02T00:10:00Z" }
  }
  let current = @contracts.ChatDetail::new(
    chat~,
    participants=detail.participants,
    active_agent_session=None,
    agent=Some(agent),
    latest_agent_session=Some(ended),
  )
  let details = model.chat_details.map(fn(existing) {
    if existing.chat.id == "cht_scene_chat" {
      current
    } else {
      existing
    }
  })
  let model = update(model, ChatsLoaded(details))
  let model = update(model, ChatOpened(current))
  let model = update(model, RecentOutputsLoaded([]))
  if archived {
    return model
  }
  // Host membership removal drops the active projection that let this Bot
  // reply, so the revoked scene carries the same empty active membership.
  let model = update(model, ProjectMembershipsLoaded([]))
  let decision = @contracts.project_access_revoked_decision(
    scene_team_project(),
    bot,
    detail.chat,
    ended.id,
    agent.id,
    "owner",
    "owner revoked project membership",
    "dec_scene_revoke",
    "2026-01-02T00:10:00Z",
  )
  let decisions = model.inbox.decisions.copy()
  decisions.push(decision)
  let model = {
    ..model,
    inbox: { ..model.inbox, decisions },
  }
  match @env.get_env_var("MONEXUS_SCENE_DECISION") {
    Some(value) if value.trim() == decision.id =>
      update(model, InboxOpenDecision(decision.id))
    _ => model
  }
}

///|
/// A settled `chat.agent.switch` result for the live Chat scene: the bound
/// Agent becomes Research · reviewer, a new active AgentSession replaces the
/// old one, and the host handoff boundary is appended to the visible thread.
fn scene_chat_handoff_fixture(model : Model) -> Model {
  let chat_id = model.selected_chat
  let detail = match chat_detail_by_id(model.chat_details, chat_id) {
    Some(value) => value
    None => return model
  }
  let old_session = match detail.active_agent_session {
    Some(value) => value
    None => return model
  }
  let old_agent = match detail.agent {
    Some(value) => value
    None => return model
  }
  let target = match agent_record_by_id(model.bot_agents, "agn_scene_second") {
    Some(value) => value
    None => return model
  }
  let from_session = {
    ..old_session,
    runtime_session_id: "rt_scene_first",
    state: @contracts.AGENT_SESSION_STATE_ENDED,
    ended_at: "2026-01-02T00:02:00Z",
    end_reason: @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH,
  }
  let to_session = @contracts.AgentSession::new(
    id="asn_scene_chat_next",
    chat_id~,
    agent_id=target.id,
    runtime_session_id="rt_scene_second",
    workspace_id=old_session.workspace_id,
    workspace_root=old_session.workspace_root,
    permission_snapshot_hash="sha256:review",
    state=@contracts.AGENT_SESSION_STATE_ACTIVE,
    handoff_from_session_id=old_session.id,
    started_at="2026-01-02T00:02:00Z",
  )
  let switched_detail = @contracts.ChatDetail::new(
    chat={ ..detail.chat, updated_at: "2026-01-02T00:02:00Z" },
    participants=detail.participants,
    active_agent_session=Some(to_session),
    agent=Some(target),
  )
  let boundary_id = "hnd_scene_chat"
  let result = @contracts.ChatAgentSwitchResult::new(
    chat=switched_detail,
    from_session~,
    to_session~,
    agent=target,
    boundary_id~,
    old_permission_snapshot_hash=old_session.permission_snapshot_hash,
    new_permission_snapshot_hash=to_session.permission_snapshot_hash,
  )
  let (switched, _) = update_full(model, ChatAgentSwitched(result))
  let body = @contracts.chat_agent_switch_boundary_body(
    old_agent.name,
    old_agent.id,
    old_session.id,
    target.name,
    target.id,
    to_session.id,
    old_session.permission_snapshot_hash,
    to_session.permission_snapshot_hash,
  )
  let boundary = @contracts.ChatMessage::new(
    id="msg_scene_handoff",
    chat_id~,
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref=boundary_id,
    body=body,
    digest=@contracts.chat_message_digest(body, boundary_id),
    agent_session_id="",
    actor="host",
    created_at="2026-01-02T00:02:00Z",
  )
  let messages = switched.chat_messages.copy()
  messages.push(boundary)
  {
    ..switched,
    chat_messages: messages,
    chat_messages_chat: chat_id,
    chat_messages_loaded: true,
    chat_git_status_text: scene_git_status_text(),
    chat_git_diff_text: scene_git_diff_text(),
    chat_git_status_loading: false,
    chat_git_diff_loading: false,
  }
}

///|
fn scene_machine(
  id : String,
  name : String,
  status : String,
  last_error : String,
) -> @contracts.MachineRecord {
  let profile = if status == @contracts.MACHINE_STATUS_OFFLINE {
    None
  } else {
    Some(
      @contracts.MachineProfile::new(
        arch="x86_64",
        os="Linux",
        hostname=name,
        shell="/bin/zsh",
        toolchains=Map([("git", "/usr/bin/git"), ("moon", "/usr/bin/moon")]),
        has_docker=true,
        has_gui=false,
        max_parallel=16,
        notes="scene data",
      ),
    )
  }
  {
    id,
    kind: @contracts.MACHINE_KIND_SSH,
    name,
    host: "127.0.0.1",
    port: 2222,
    user: "demo",
    identity: "~/.ssh/id_ed25519",
    use_ssh_config: true,
    host_key_policy: @contracts.MACHINE_HOST_KEY_POLICY_ACCEPT_NEW,
    known_hosts_file: "",
    status,
    profile,
    ssh_effective: Map([("hostname", "127.0.0.1"), ("port", "2222")]),
    ssh_effective_error: "",
    last_seen: "2026-01-01T00:00:00Z",
    last_error,
    created_at: "2026-01-01T00:00:00Z",
    updated_at: "2026-01-01T00:00:00Z",
  }
}

///|
/// Representative workspace used by `MONEXUS_SCENE_TERMINAL=running`
/// screenshots. It mirrors the real local-workspace projection so the focused
/// terminal owns the same header, geometry and controls as an interactive
/// session.
fn scene_terminal_workspace() -> @contracts.WorkspaceRecord {
  {
    id: "wsp_scene_terminal",
    machine_id: "",
    kind: "local",
    root: "/Users/scene/Code/MoNexus",
    name: "monexus",
    git_root: "/Users/scene/Code/MoNexus",
    is_git: true,
    state: "open",
    created_at: "2026-01-01T00:00:00Z",
    updated_at: "2026-01-01T00:00:00Z",
  }
}

///|
/// Deterministic shell transcript for terminal screenshots. It deliberately
/// covers indexed colors, CJK glyph widths and a live prompt so captures catch
/// broken ANSI parsing or cursor placement instead of only an empty surface.
fn scene_terminal_transcript() -> String {
  "\u{1b}]0;monexus — zsh\u{7}" +
  "\u{1b}[38;5;45mmonexus\u{1b}[0m " +
  "\u{1b}[38;5;114m~/Code/MoNexus\u{1b}[0m on " +
  "\u{1b}[38;5;214mmain\u{1b}[0m\r\n" +
  "$ monexus status\r\n" +
  "host      online · ws://127.0.0.1:4771/ws\r\n" +
  "workspace monexus · /Users/scene/Code/MoNexus\r\n" +
  "terminal  sess_scene · PTY attached\r\n" +
  "$ moon test --target native --no-parallelize\r\n" +
  "\u{1b}[38;5;114m158 / 158 tests passed\u{1b}[0m\r\n" +
  "$ git status --short\r\n" +
  " M apps/desktop/app/ui.mbt\r\n" +
  " M apps/desktop/app/terminal_canvas.mbt\r\n" +
  "?? apps/desktop/app/terminal_emulator.mbt\r\n" +
  "$ printf '你好，MoNexus\\n'\r\n" +
  "你好，MoNexus\r\n" +
  "$ "
}

///|
pub(all) struct HostStatusSnapshot {
  host_id : String
  version : String
  ws_url : String
  token_status : String
  state_dir : String
  event_seq : Int64
}

///|
/// Which slice of the transcript a `chat.messages` result belongs to.
/// `Latest` is the entry point (the newest page), `Older` is prepended when
/// the reader scrolls near the top, and `Forward` drains messages newer than
/// the cursor without ever walking the whole history.
#derive(Eq)
pub(all) enum ChatPageKind {
  ChatPageLatest
  ChatPageOlder
  ChatPageForward
}

///|
pub(all) enum Msg {
  SelectPage(Page)
  SelectManageTab(ManageTab)
  /// Open a Bot. A known latest Chat wins; otherwise the Bot page opens.
  SelectBot(String)
  /// Open the Bot identity/work-ledger page directly. Used by Bot rows and the
  /// Bot identity in the Chat header so the Bot page is always reachable.
  OpenBotDetail(String)
  /// Open a Bot's Agents tab directly, for empty-state "create an Agent" actions.
  OpenBotAgents(String)
  /// Select the Bot whose identity owns the next Chat from the composer.
  SelectComposerBot(String)
  /// Select the active participant Bot that receives the next turn in a
  /// multi-Bot Chat (ADR-0024 §6). Single-Bot Chats never show this selector.
  SelectChatRecipient(String)
  ComposerBotPicker(Bool)
  /// Choose an Agent. With an inactive session this selects the Agent for the
  /// next session; with a live ACTIVE or WAITING session it dispatches the
  /// atomic `chat.agent.switch` handoff instead of changing the binding.
  ComposerAgent(String)
  ComposerAgentPicker(Bool)
  /// Open a known Chat. The current Agent session remains the fallback when no
  /// Chat projection has been loaded yet.
  SelectChat(String)
  /// Open a Chat at a specific AgentSession / handoff boundary. Task, Run,
  /// Artifact and Decision backlinks use this so the Workroom focuses the
  /// linked session instead of landing on whichever session is newest.
  OpenChatBoundary(String, String)
  /// Drop the Workroom's boundary focus without leaving the Chat.
  ClearChatFocus
  /// Start a fresh Chat flow without inventing a Chat record.
  NewChat
  /// Leave the new-Chat form without creating anything.
  CancelNewChat
  SelectBotTab(BotTab)
  ToggleBotWorkItem(String)
  OpenBotWorkItem(String)
  CloseBotWorkItem
  ToggleBotShowAll
  SetBotAgentManage(Bool)
  BotCommentDraft(String)
  BotCommentSave
  BotsLoaded(Array[@contracts.BotRecord])
  BotDraftName(String)
  BotDraftHome(String)
  BotDraftPolicy(String)
  BotDraftSubmit
  BotDraftCancel
  BotCreated(@contracts.BotRecord)
  BotCreateError(String)
  BotLoadError(String)
  ChatsLoaded(Array[@contracts.ChatDetail])
  ChatOpened(@contracts.ChatDetail)
  ChatMessagesLoaded(
    String,
    Array[@contracts.ChatMessage],
    Bool,
    ChatPageKind,
  )
  ChatReadLoaded(String, @contracts.ChatReadResult)
  ChatSent(@contracts.ChatMessage, @contracts.AgentSession)
  ChatStopped(@contracts.AgentSession, Bool)
  ChatAgentSessionStarted(@contracts.AgentSession)
  ChatAgentSwitched(@contracts.ChatAgentSwitchResult)
  ChatAgentSwitchFailed(String, String)
  /// Dispatched by the transcript poll loop after a layout published the new
  /// content height. It lands a following viewport on the bottom or corrects
  /// a prepend offset exactly; it is never dispatched for an empty poll.
  ChatViewSettled
  ChatRevealTick
  ChatStartSession
  ChatThinkingToggle
  ChatScrolled(@core.Point)
  ChatError(String, String)
  ChatNotice(String)
  ChatCreateSubmit
  ChatDraftTitle(String)
  ChatDraftBot(String)
  ChatDraftProject(String)
  ChatDraftWorkspace(String)
  ChatDraftWorktree(String)
  ChatDraftAgent(String)
  ChatDraftPicker(ChatPicker)
  ChatDraftPickerExpanded(ChatPicker, Bool)
  ChatGitStatusLoaded(String, String, String)
  ChatGitDiffLoaded(String, String, String, String)
  ChatGitReviewFailed(String, String, String, String)
  ChatTerminal
  BotAgentsLoaded(String, Array[@contracts.AgentRecord])
  /// Host trigger projection (`trigger.list`) with the host clock used for the
  /// derived active/disabled/expired state.
  TriggersLoaded(Array[@contracts.TriggerRecord], Int64)
  TriggersLoadError(String)
  AutomationsRefresh
  TriggerDisableNow(String)
  TriggerEnableNow(String, Int)
  TriggerChanged(@contracts.TriggerRecord, Int64)
  TriggerActionError(String)
  AgentDraftName(String)
  AgentDraftSoftware(String)
  AgentDraftLaunch(String)
  AgentDraftCommand(String)
  AgentDraftArgs(String)
  AgentDraftSpecialty(String)
  AgentDraftSoftwarePicker(Bool)
  BotAgentCreateSubmit
  BotAgentCreationPending(String, String, String, String)
  BotAgentMutated(@contracts.AgentRecord)
  BotPolicyDraftPolicy(String)
  BotPolicyDraftAgentCountCap(String)
  BotPolicyDraftAgentConcurrencyCap(String)
  BotPolicyDraftAllowlist(String)
  BotPolicySave
  BotPolicyMutated(@contracts.BotRecord)
  BotPolicyError(String)
  SuspendBotAgent(String)
  RetireBotAgent(String)
  DeleteBotAgent(String)
  BotProjectFilter(String)
  BotProjectFilterPicker(Bool)
  SelectProject(String)
  ProjectCatalogLoaded(Array[@contracts.ProjectRecord])
  ProjectCatalogPicker(Bool)
  ProjectMembershipsLoaded(Array[@contracts.ProjectMembership])
  ProjectMembershipAdded(@contracts.ProjectMembership)
  ProjectMembershipRemoved(@contracts.ProjectMembership)
  /// Grant the selected Bot access to a Project; ids are resolved by the
  /// name-based membership controls before the RPC is queued.
  AddProjectMembership(String, String)
  /// Revoke the selected Bot's access to a Project.
  RemoveProjectMembership(String, String)
  ProjectMembershipError(String)
  ProjectChatBotFilter(String)
  ProjectChatBotPicker(Bool)
  RouteArrived(RouteTarget)
  /// Appearance flip from the Settings segmented control; repaints and asks
  /// the preference worker to persist the explicit choice.
  SetTheme(ThemeMode)
  /// Result of persisting an explicit choice, shown on the Settings page when
  /// the write failed.
  ThemeChoiceStored(ThemeSaveStatus)
  /// UI language flip from the Settings segmented control; asks the preference
  /// worker to persist the explicit choice.
  SetLanguage(Lang)
  /// Result of persisting the language choice, shown on the Settings page when
  /// the write failed.
  LanguageStored(LanguageSaveStatus)
  /// Hover bookkeeping for hand-painted nav/list rows.
  HoverRow(String, Bool)
  LinkConnecting
  LinkOnline(HostStatusSnapshot)
  LinkOffline(String)
  EventArrived(String, Int64)
  // Machine page <-> command worker.
  MachinesLoaded(Array[@contracts.MachineRecord])
  MachineUpserted(@contracts.MachineRecord)
  MachineRemoved(String)
  MachineNotice(String)
  MachineError(String)
  DraftName(String)
  DraftHost(String)
  DraftPort(String)
  DraftUser(String)
  DraftIdentity(String)
  DraftKnownHosts(String)
  DraftUseConfig(Bool)
  DraftCleared
  CycleDraftPolicy
  SubmitMachine
  ProbeMachine(String)
  RemoveMachine(String)
  /// Select a remote target and jump to the Projects open form.
  MachineUseForWorkspace(String)
  RefreshMachines
  // Projects page <-> command worker.
  ProjectOpen
  ProjectRoot(String)
  ProjectMachine(String)
  ProjectMachineSelect(String)
  ProjectMachinePicker(Bool)
  ProjectMachineToggle
  ProjectAdvanced(Bool)
  ProjectOpened(@contracts.WorkspaceRecord)
  ProjectWorkspaces(Array[@contracts.WorkspaceRecord])
  ProjectSelectWorkspace(String)
  ProjectEntries(Array[@contracts.WorkspaceEntry])
  ProjectDirEntries(String, Array[@contracts.WorkspaceEntry])
  ProjectToggleDir(String)
  ProjectExpandDir(String)
  ProjectFile(String, String)
  ProjectStatus(String)
  ProjectDiff(String)
  ProjectDraft(String)
  ProjectNotice(String)
  ProjectError(String)
  ProjectSelectFile(String)
  ProjectOpenDir(String)
  ProjectOpenFile(String)
  ProjectSaveFile
  ProjectRefresh
  ProjectRefreshDiff
  BotRefresh
  ProjectTerminalOpened(String, String, Int64, Bool)
  ProjectTerminalOutput(String, Int64, String, Bool)
  ProjectTerminalFailed(String, String)
  ProjectTerminalPoll
  ProjectTerminalViewport(Int32, Int32)
  ProjectTerminalFocus
  ProjectTerminalBack
  ProjectTerminalReconnect
  ProjectTerminalClear
  ProjectTerminalClose
  ProjectTerminalStop
  ProjectTerminalKey(String)
  ProjectTerminalScroll(Int32)
  ProjectTerminalSelectBegin(Int32, Int32)
  ProjectTerminalSelectMove(Int32, Int32)
  ProjectTerminalSelectEnd
  ProjectTerminalSelectRange(Int32, Int32, Int32, Int32)
  ProjectTerminalSelectAll
  ProjectWorktreeBranch(String)
  ProjectWorktreePath(String)
  ProjectCreateWorktree
  ProjectWorktreeCreated(@contracts.WorktreeRecord)
  ProjectWorktrees(String, Array[@contracts.WorktreeRecord])
  // Agents / Inbox.
  AgentId(String)
  AgentMode(String)
  AgentWorkspace(String)
  AgentWorktree(String)
  AgentSelect(String)
  AgentWorkspaceSelect(String)
  AgentPicker(Bool)
  AgentWorkspacePicker(Bool)
  AgentSessionPicker(Bool)
  AgentToggle
  AgentWorkspaceToggle
  AgentSessionToggle
  AgentAdvanced(Bool)
  AgentUseDefault
  AgentSelectSession(String)
  AgentPromptDraft(String)
  AgentInputDraft(String)
  AgentRefresh
  AgentProbeNow
  AgentStartSession
  AgentSendInput
  /// Composer send: starts the fallback Agent session when there is no active
  /// Chat yet, otherwise submits a follow-up to the current session.
  ComposerSend
  /// 交活 (ADR-0022): send the draft to the Bot and track it as a Task the
  /// owner will accept in this Chat. Only enabled with a live session.
  ComposerHandoff
  AgentStopSession
  AgentResumeSession
  AgentStarted(@contracts.AgentSessionRecord)
  AgentSessions(Array[@contracts.AgentSessionRecord])
  AgentStreamState(String, String, String, String)
  AgentStreamText(Int64, String)
  AgentNotice(String)
  AgentError(String)
  InboxRefresh
  /// 今日 refreshes every projection its cross-Bot feed reads.
  TodayRefresh
  InboxDecisions(Array[@contracts.DecisionRecord])
  InboxText(String)
  InboxAnswer(String, String)
  InboxTargetBot(String)
  InboxTargetPicker(Bool)
  InboxSubmitText(String)
  /// Open the full Decision detail sheet for one record, and close it.
  InboxOpenDecision(String)
  InboxCloseDecision
  /// Answer a Decision from a 需要你 row on 今日 or a Bot's home. It sends
  /// no text, so it never picks up whatever is typed in the Inbox.
  WorkAnswer(String, String)
  // M5 Tasks board / Run detail / Activity.
  TaskTitle(String)
  TaskGoal(String)
  TaskVerify(String)
  TaskCommand(String)
  TaskWorkspace(String)
  TaskMachine(String)
  TaskWorkspaceSelect(String)
  TaskMachineSelect(String)
  TaskWorkspacePicker(Bool)
  TaskMachinePicker(Bool)
  TaskWorkspaceToggle
  TaskMachineToggle
  TaskAdvanced(Bool)
  TaskCreateSubmit
  TasksRefresh
  TasksLoaded(Array[@contracts.TaskRecord])
  /// Today's rail loads the latest saved output per Task from the host.
  RecentOutputsLoaded(Array[@contracts.ArtifactRecord])
  RecentOutputsError(String)
  /// A Bot home rail loads that Bot's newest saved output per Task.
  BotRecentOutputsLoaded(String, Array[@contracts.ArtifactRecord])
  BotRecentOutputsError(String, String)
  /// Shared Bot memory (`bot.memory.read`/`write`, ADR-0017 §5.1).
  BotMemoryLoaded(String, @contracts.BotMemoryReadResult)
  BotMemoryReadError(String, String)
  BotMemoryDraft(String)
  BotMemorySave
  BotMemoryRefresh
  BotMemorySaved(String, @contracts.BotMemoryWriteResult)
  BotMemoryWriteError(String, String)
  TaskSelect(String)
  TaskTeamFilter(String)
  TaskCancelNow(String)
  /// Human-acceptance bar (ADR-0022): the reason is scoped to one Task.
  TaskReviewNote(String, String)
  TaskReviewSubmit(String, String)
  // Creation desk (ADR-0023): the Chat's Task output beside the transcript.
  DeskOpen(String)
  /// Open one saved output from Today's rail: route to its Chat and the desk.
  OpenOutput(String)
  DeskClose
  DeskEdit(Bool)
  DeskDraft(String)
  DeskSave
  DeskScrolled(@core.Point)
  DeskArtifactsLoaded(String, Array[@contracts.ArtifactRecord])
  DeskTextLoaded(String, String, String, Bool)
  DeskSaved(String, @contracts.ArtifactRecord)
  DeskFailed(String, String)
  RunsLoaded(Array[@contracts.RunRecord])
  RunDispatch
  RunSelect(String)
  RunCancelNow(String)
  RunDetailLoaded(@contracts.RunDetail)
  EvidenceToggle(String)
  ArtifactReadNow(String)
  ArtifactLoaded(String, String)
  EventsLoaded(Array[@contracts.EventEnvelope], Int64)
  TaskNotice(String)
  TaskError(String)
  // Team Lite cockpit <-> command worker. Every mutation waits for the RPC
  // result and then refreshes the projection; nothing is applied optimistically.
  TeamsLoaded(Array[@contracts.TeamRecord])
  TeamsLoadError(String)
  TeamSelect(String)
  /// Deep link into the cockpit from Tasks/Inbox/Bot/Workroom. It opens the
  /// top-level Teams page and selects the Team; an empty id lands on the
  /// directory.
  TeamOpenNow(String, TeamTab, Bool, String)
  TeamOpenTask(String, String)
  /// Open an existing single-Bot Chat or a New Chat for the assignee and
  /// prefill the composer with object context. No multi-Bot Chat is created.
  TeamAskBot(String, String)
  TeamOpened(@contracts.TeamRecord)
  TeamOpenError(String)
  TeamPlansLoaded(String, Array[@contracts.PlanRecord])
  TeamPlansError(String)
  TeamHandoffsLoaded(String, Array[@contracts.HandoffRecord])
  TeamHandoffsError(String)
  TeamRunStatusLoaded(String, TeamRunStatusView?)
  TeamRunStatusError(String)
  TeamBudgetLoaded(String, TeamBudgetView?)
  TeamBudgetError(String)
  TeamDecisionsLoaded(Array[@contracts.DecisionRecord])
  TeamTabSelect(TeamTab)
  TeamViewSelect(TeamViewMode)
  TeamPlanVersionSelect(Int)
  TeamTaskSelect(String)
  TeamReviewOpen(Bool)
  TeamReviewLoaded(TeamReviewView)
  /// Work & Review prefetches the read-only Review projection so Evidence
  /// labels are real before the Review sheet is opened. It never opens the
  /// sheet and never changes Task/Team state.
  TeamReviewPrefetched(TeamReviewView)
  TeamReviewError(String)
  TeamActionText(String)
  TeamActionBusy(String)
  TeamNotice(String)
  TeamError(String)
  TeamRefresh
  TeamPlanApprove
  TeamPlanReject
  TeamHandoffAccept(String, String)
  TeamHandoffReject(String)
  TeamReviewRequest
  TeamReviewApprove
  TeamReviewRequestChanges
  TeamReviewReject
  TeamArchiveNow
  TeamMergeRetryNow
  // Secondary ID copy affordance and its status-bar feedback.
  CopyId(String, String)
  ClipboardCopied(Bool, String)
  // M5 Search.
  SearchQuery(String)
  SearchSubmit
  SearchLoaded(Array[@contracts.SearchHit], String)
  // Create-Bot wizard.
  BotSetupOpen
  BotSetupClose
  BotSetupTemplate(String)
  BotSetupBack
  BotSetupNext
  BotSetupName(String)
  BotSetupPurpose(String)
  BotSetupFirstJob(String)
  BotSetupAdvanced(Bool)
  BotSetupSoftware(String)
  BotSetupCommand(String)
  BotSetupArgs(String)
  BotSetupStart
  BotSetupRetry
  BotSetupAgentsPage
  // Floating workspace overlay.
  ToggleFloatWorkspace
  CloseFloatWorkspace
  FloatSelectTab(String)
  FloatCloseTab(String)
  FloatNewNote
  FloatNewAgent
  FloatNewTerminal
  FloatMenu(Bool)
  FloatTabsMenu(Bool)
  FloatNoteMenu(String)
  FloatTerminalMenu(Bool)
  FloatNoteTitleDraft(String)
  FloatNoteContentDraft(String)
  FloatNoteEdit(String, @richtext.MarkdownEditTransaction)
  FloatNoteSelection(String, Int32, @core.TextRange?)
  FloatNoteCommand(String, @richtext.MarkdownEditorCommand)
  FloatNoteSourceMode(String, Bool)
  FloatNoteStored(String, Int32, Bool, String)
  FloatWorkspaceRestored(FloatWorkspaceRestore)
  FloatHeaderDrag(@core.DragGesturePhase, Double, Double)
  FloatResizeDrag(@core.DragGesturePhase, Double, Double)
  FloatOpenTerminal
  FloatTerminalReconnect
  FloatNoop
  /// Close the single window and exit through the host quit intent.
  CloseWindow
  /// Keyboard event with no app action. Used by focusable quiet controls.
  UiNoop
}

///|
/// Side-effecting commands produced by `update_full`. The TEA update stays
/// pure; `program` turns these into an Effect that enqueues them for
/// `machine_command_loop`, which owns a separate RPC connection.
pub(all) enum MachineCommand {
  AddMachine(MachineDraft)
  ProbeMachine(String)
  RemoveMachine(String)
  RefreshMachines
  // Projects: open/list/read/write/diff/terminal/worktree all go through the
  // same host RPC surface, so the worker stays local/remote agnostic.
  OpenProject(String, String)
  ProjectList
  ProjectListFiles(String, String)
  ProjectReadFile(String, String)
  ProjectWriteFile(String, String, String)
  ProjectGitStatus(String)
  ProjectGitDiff(String, String)
  ProjectOpenTerminal(String, Int32, Int32)
  ProjectTerminalWrite(String, String)
  ProjectTerminalResize(String, Int32, Int32)
  ProjectTerminalRead(String, Int64)
  ProjectCloseTerminal(String)
  ProjectListWorktrees(String)
  ProjectCreateWorktree(String, String, String)
  // Agents / Inbox.
  AgentProbe(String, String, String)
  AgentStart(String, String, String, String, String)
  AgentSend(String, String)
  AgentStop(String)
  AgentResume(String)
  AgentRead(String)
  // Bots / Chats: real P0.3 RPC projections.
  BotList
  /// Load the host trigger projection (`trigger.list`).
  TriggerList
  /// Disable a trigger (`trigger.disable`); idempotent on the host.
  TriggerDisable(String)
  /// Re-enable a disabled trigger (`trigger.update` with enabled=true and
  /// expected_version).
  TriggerEnable(String, Int)
  BotCreate(@contracts.BotRecord)
  ChatList(String, String)
  ChatGet(String)
  ChatMessages(String, String, String, Bool, Int32)
  /// Read the active/latest turn of one participant's AgentSession
  /// (`session_id`) in the Chat (ADR-0024 §3); empty keeps the legacy lookup.
  ChatRead(String, String, Int64, Bool)
  ChatCreate(
    String,
    String,
    String,
    String,
    String,
    String,
    String,
    String,
    Bool,
  )
  ChatAgentSessionStart(String, String, String, String)
  ChatAgentSwitch(String, String, String, String)
  ChatGitStatus(String, String)
  ChatGitDiff(String, String, String)
  /// Send one owner turn addressed to `recipient_bot_id` (empty for the
  /// legacy single-Bot default path).
  ChatSend(String, String, String)
  ChatStop(String, String)
  BotAgentList(String)
  BotAgentCreate(
    String,
    String,
    String,
    String,
    String,
    Array[String],
    String,
    String,
    String,
    String,
    String,
  )
  BotPolicyUpdate(String, String, Int, Int, Array[String])
  BotAgentSuspend(String, String)
  BotAgentRetire(String, String)
  BotAgentDelete(String, String)
  ProjectCatalog
  ProjectMembershipList
  ProjectMembershipAdd(String, String)
  ProjectMembershipRemove(String, String, String)
  CopyText(String, String)
  AgentList
  DecisionList(String)
  DecisionRespond(String, String, String, String, String)
  // M5 Tasks board, Run detail and Activity event cursor.
  TaskRefresh(Int64)
  /// `artifact.recent`: latest saved output per Task for Today's rail.
  RecentOutputs
  /// `artifact.recent` with `bot_id`: newest saved output per Task for one
  /// Bot home rail.
  BotRecentOutputs(String)
  /// `bot.memory.read` / `bot.memory.write`: one Bot's shared MEMORY.md.
  BotMemoryRead(String)
  BotMemoryWrite(String, String, String)
  TaskCreate(String, String, String, String)
  /// ADR-0022: create a chat Task from the composer text, then send it to the
  /// Chat's current recipient Bot.
  ChatHandoff(String, String, String, String)
  /// Owner review: task id, outcome, note, Chat id, deliver the note to the
  /// Bot when the Chat session is live, and the Chat's current recipient Bot.
  TaskReviewRpc(String, String, String, String, Bool, String)
  /// ADR-0023: load a Task's outputs, read one saved version, and append a
  /// new immutable version (task id, body, base version, media type).
  DeskArtifactList(String)
  DeskArtifactRead(String, String)
  DeskArtifactSave(String, String, Int, String)
  RunCreate(String, String, String, String)
  TaskCancel(String)
  RunList(String)
  RunGet(String)
  RunCancel(String)
  ArtifactRead(String)
  SearchSessions(String)
  // Team Lite cockpit.
  TeamList
  TeamCockpit(String)
  TeamReviewGet(String, String)
  TeamReviewPrefetch(String, String)
  TeamReviewRequestRpc(String, String)
  TeamDecision(String, String, String, String, String)
  HandoffAccept(String, String, String)
  HandoffReject(String, String, String)
  TeamArchive(String)
  TeamMergeRetry(String, String, Int, String, String)
}

///|
fn machine_before(
  left : @contracts.MachineRecord,
  right : @contracts.MachineRecord,
) -> Bool {
  if left.created_at == right.created_at {
    left.id < right.id
  } else {
    left.created_at < right.created_at
  }
}

///|
fn sort_machines(machines : Array[@contracts.MachineRecord]) -> Unit {
  let mut index = 1
  while index < machines.length() {
    let current = machines[index]
    let mut position = index
    while position > 0 && machine_before(current, machines[position - 1]) {
      machines[position] = machines[position - 1]
      position = position - 1
    }
    machines[position] = current
    index = index + 1
  }
}

///|
fn machines_with(
  machines : Array[@contracts.MachineRecord],
  record : @contracts.MachineRecord,
) -> Array[@contracts.MachineRecord] {
  let out : Array[@contracts.MachineRecord] = []
  let mut replaced = false
  for existing in machines {
    if existing.id == record.id {
      out.push(record)
      replaced = true
    } else {
      out.push(existing)
    }
  }
  if !replaced {
    out.push(record)
  }
  sort_machines(out)
  out
}

///|
fn machines_without(
  machines : Array[@contracts.MachineRecord],
  machine_id : String,
) -> Array[@contracts.MachineRecord] {
  let out : Array[@contracts.MachineRecord] = []
  for existing in machines {
    if existing.id != machine_id {
      out.push(existing)
    }
  }
  out
}

///|
fn next_host_key_policy(policy : String) -> String {
  match policy {
    @contracts.MACHINE_HOST_KEY_POLICY_ACCEPT_NEW =>
      @contracts.MACHINE_HOST_KEY_POLICY_STRICT
    @contracts.MACHINE_HOST_KEY_POLICY_STRICT =>
      @contracts.MACHINE_HOST_KEY_POLICY_INSECURE
    @contracts.MACHINE_HOST_KEY_POLICY_INSECURE =>
      @contracts.MACHINE_HOST_KEY_POLICY_CONFIG
    _ => @contracts.MACHINE_HOST_KEY_POLICY_ACCEPT_NEW
  }
}

///|
pub fn machine_status_text(status : String) -> String {
  machine_status_text_in(status, English)
}

///|
pub fn machine_status_text_in(status : String, lang : Lang) -> String {
  match status {
    @contracts.MACHINE_STATUS_ONLINE => tr(lang, "online", "在线")
    @contracts.MACHINE_STATUS_DEGRADED => tr(lang, "degraded", "降级")
    @contracts.MACHINE_STATUS_OFFLINE => tr(lang, "offline", "离线")
    _ => tr(lang, "unknown", "未知")
  }
}

///|
/// Token presence is desktop-local state (never the value itself), so its
/// labels follow the UI language instead of the host's protocol vocabulary.
pub fn token_status_text_in(status : String, lang : Lang) -> String {
  match status {
    "" | "unknown (host not connected)" =>
      tr(lang, "unknown (host not connected)", "未知（主机未连接）")
    "missing" => tr(lang, "missing", "缺失")
    "present (host.json, never displayed)" =>
      tr(
        lang, "present (host.json, never displayed)", "存在（host.json，从不显示）",
      )
    "present (host.json 0600, scene)" =>
      tr(
        lang, "present (host.json 0600, scene)", "存在（host.json 0600，场景）",
      )
    _ => status
  }
}

///|
pub fn machine_profile_summary(record : @contracts.MachineRecord) -> String {
  machine_profile_summary_in(record, English)
}

///|
pub fn machine_profile_summary_in(
  record : @contracts.MachineRecord,
  lang : Lang,
) -> String {
  match record.profile {
    Some(profile) =>
      profile.os +
      "/" +
      profile.arch +
      " · " +
      profile.max_parallel.to_string() +
      tr(lang, " cpus", " 核") +
      (if profile.has_docker { " · docker" } else { "" }) +
      (if profile.has_gui {
        tr(lang, " · gui", " · 图形界面")
      } else {
        ""
      })
    None => tr(lang, "not probed yet", "尚未探测")
  }
}

///|
fn entry_before(
  left : @contracts.WorkspaceEntry,
  right : @contracts.WorkspaceEntry,
) -> Bool {
  if left.is_dir != right.is_dir {
    left.is_dir
  } else {
    left.name < right.name
  }
}

///|
pub fn sort_entries(
  entries : Array[@contracts.WorkspaceEntry],
) -> Array[@contracts.WorkspaceEntry] {
  let out : Array[@contracts.WorkspaceEntry] = []
  for entry in entries {
    out.push(entry)
  }
  let mut index = 1
  while index < out.length() {
    let current = out[index]
    let mut position = index
    while position > 0 && entry_before(current, out[position - 1]) {
      out[position] = out[position - 1]
      position = position - 1
    }
    out[position] = current
    index = index + 1
  }
  out
}

///|
fn project_dir_loaded(model : Model, path : String) -> Bool {
  for dir in model.project.dir_entries {
    if dir.path == path {
      return true
    }
  }
  false
}

///|
fn project_dir_children(
  model : Model,
  path : String,
) -> Array[@contracts.WorkspaceEntry] {
  for dir in model.project.dir_entries {
    if dir.path == path {
      return dir.entries
    }
  }
  []
}

///|
fn project_dir_expanded(model : Model, path : String) -> Bool {
  for expanded in model.project.expanded_dirs {
    if expanded == path {
      return true
    }
  }
  false
}

///|
fn project_dirs_with(
  dirs : Array[ProjectFileDir],
  path : String,
  entries : Array[@contracts.WorkspaceEntry],
) -> Array[ProjectFileDir] {
  let out : Array[ProjectFileDir] = []
  let mut replaced = false
  for dir in dirs {
    if dir.path == path {
      out.push({ path, entries: sort_entries(entries) })
      replaced = true
    } else {
      out.push(dir)
    }
  }
  if !replaced {
    out.push({ path, entries: sort_entries(entries) })
  }
  out
}

///|
fn project_dirs_toggled(paths : Array[String], path : String) -> Array[String] {
  let out : Array[String] = []
  let mut was_open = false
  for existing in paths {
    if existing == path {
      was_open = true
    } else {
      out.push(existing)
    }
  }
  if !was_open {
    out.push(path)
  }
  out
}

///|
fn workspace_before(
  left : @contracts.WorkspaceRecord,
  right : @contracts.WorkspaceRecord,
) -> Bool {
  if left.created_at != right.created_at {
    left.created_at < right.created_at
  } else {
    left.id < right.id
  }
}

///|
fn sort_workspaces(
  records : Array[@contracts.WorkspaceRecord],
) -> Array[@contracts.WorkspaceRecord] {
  let out : Array[@contracts.WorkspaceRecord] = []
  for record in records {
    out.push(record)
  }
  let mut index = 1
  while index < out.length() {
    let current = out[index]
    let mut position = index
    while position > 0 && workspace_before(current, out[position - 1]) {
      out[position] = out[position - 1]
      position = position - 1
    }
    out[position] = current
    index = index + 1
  }
  out
}

///|
fn workspace_by_id(
  records : Array[@contracts.WorkspaceRecord],
  workspace_id : String,
) -> @contracts.WorkspaceRecord? {
  for record in records {
    if record.id == workspace_id {
      return Some(record)
    }
  }
  None
}

///|
fn root_basename(root : String) -> String {
  let parts = root.trim_end().split("/")
  let mut name = ""
  for part in parts {
    if part != "" {
      name = part.to_owned()
    }
  }
  if name == "" {
    root
  } else {
    name
  }
}

///|
pub fn workspace_display_name(record : @contracts.WorkspaceRecord) -> String {
  if record.name != "" {
    record.name
  } else {
    root_basename(record.root)
  }
}

///|
pub fn machine_display_name(
  machines : Array[@contracts.MachineRecord],
  machine_id : String,
  lang : Lang,
) -> String {
  if machine_id == "" {
    return tr(lang, "Local machine", "本地机器")
  }
  for record in machines {
    if record.id == machine_id {
      return if record.name == "" {
        tr(lang, "Unnamed machine", "未命名机器")
      } else {
        record.name
      }
    }
  }
  tr(lang, "Machine unavailable", "机器不可用")
}

///|
pub fn workspace_choice_label(
  machines : Array[@contracts.MachineRecord],
  record : @contracts.WorkspaceRecord,
  lang : Lang,
) -> String {
  workspace_display_name(record) +
  " · " +
  machine_display_name(machines, record.machine_id, lang)
}

///|
fn workspace_recency(record : @contracts.WorkspaceRecord) -> String {
  if record.updated_at != "" {
    record.updated_at
  } else {
    record.created_at
  }
}

///|
fn most_recent_workspace(
  records : Array[@contracts.WorkspaceRecord],
) -> @contracts.WorkspaceRecord? {
  let mut best : @contracts.WorkspaceRecord? = None
  for record in records {
    let replace = match best {
      None => true
      Some(current) =>
        workspace_recency(record) > workspace_recency(current) ||
        (
          workspace_recency(record) == workspace_recency(current) &&
          record.id < current.id
        )
    }
    if replace {
      best = Some(record)
    }
  }
  best
}

///|
fn default_workspace_id(
  model : Model,
  records : Array[@contracts.WorkspaceRecord],
) -> String {
  match model.project.workspace {
    Some(record) => record.id
    None =>
      match most_recent_workspace(records) {
        Some(record) => record.id
        None => ""
      }
  }
}

///|
/// Chat sessions need an open workspace before `chat.agent_session.start`.
/// Prefer the selected Project workspace, then the most recent open workspace,
/// then the Agent page selection; never manufacture an id.
fn chat_default_workspace_id(model : Model) -> String {
  let selected = default_workspace_id(model, model.project.workspaces)
  if selected != "" {
    selected
  } else {
    model.agent.workspace_id
  }
}

///|
/// When host projections arrive, fill empty selectors with the current Project
/// or the most recently used workspace. Explicit selections are preserved.
fn apply_workspace_defaults(
  model : Model,
  records : Array[@contracts.WorkspaceRecord],
) -> Model {
  let default = default_workspace_id(model, records)
  if default == "" {
    return model
  }
  let agent_workspace = if model.agent.session is None &&
    model.agent.workspace_id == "" {
    default
  } else {
    model.agent.workspace_id
  }
  let task_workspace = if model.task.workspace_id == "" {
    default
  } else {
    model.task.workspace_id
  }
  let chat_workspace = if model.composing_new_chat &&
    model.chat_draft.workspace_id == "" {
    default
  } else {
    model.chat_draft.workspace_id
  }
  {
    ..model,
    agent: { ..model.agent, workspace_id: agent_workspace, },
    task: { ..model.task, workspace_id: task_workspace, },
    chat_draft: { ..model.chat_draft, workspace_id: chat_workspace, },
  }
}

///|
fn session_recency(record : @contracts.AgentSessionRecord) -> String {
  if record.updated_at != "" {
    record.updated_at
  } else {
    record.started_at
  }
}

///|
fn most_recent_session(
  records : Array[@contracts.AgentSessionRecord],
) -> @contracts.AgentSessionRecord? {
  let mut best : @contracts.AgentSessionRecord? = None
  for record in records {
    let replace = match best {
      None => true
      Some(current) =>
        session_recency(record) > session_recency(current) ||
        (
          session_recency(record) == session_recency(current) &&
          record.id < current.id
        )
    }
    if replace {
      best = Some(record)
    }
  }
  best
}

///|
fn bot_by_id(
  records : Array[@contracts.BotRecord],
  id : String,
) -> @contracts.BotRecord? {
  for record in records {
    if record.id == id {
      return Some(record)
    }
  }
  None
}

///|
fn bots_with(
  records : Array[@contracts.BotRecord],
  record : @contracts.BotRecord,
) -> Array[@contracts.BotRecord] {
  let out : Array[@contracts.BotRecord] = []
  let mut replaced = false
  for existing in records {
    if existing.id == record.id {
      out.push(record)
      replaced = true
    } else {
      out.push(existing)
    }
  }
  if !replaced {
    out.push(record)
  }
  out
}

///|
fn bot_policy_draft_for(
  model : Model,
  bot : @contracts.BotRecord,
) -> BotPolicyDraft {
  if model.bot_policy_draft.bot_id == bot.id {
    model.bot_policy_draft
  } else {
    BotPolicyDraft::from_bot(bot)
  }
}

///|
fn bot_policy_draft_editable(model : Model) -> BotPolicyDraft {
  match bot_by_id(model.bots, model.selected_bot) {
    Some(bot) => bot_policy_draft_for(model, bot)
    None => model.bot_policy_draft
  }
}

///|
fn agent_record_by_id(
  records : Array[@contracts.AgentRecord],
  id : String,
) -> @contracts.AgentRecord? {
  for record in records {
    if record.id == id {
      return Some(record)
    }
  }
  None
}

///|
fn chat_detail_by_id(
  records : Array[@contracts.ChatDetail],
  id : String,
) -> @contracts.ChatDetail? {
  for detail in records {
    if detail.chat.id == id {
      return Some(detail)
    }
  }
  None
}

///|
fn detail_session_state(detail : @contracts.ChatDetail) -> String {
  match detail.active_agent_session {
    Some(session) => session.state
    None =>
      match detail.latest_agent_session {
        Some(session) => session.state
        None => ""
      }
  }
}

///|
/// Terminal reason of a Chat's AgentSession. A live session has none; an
/// ended latest session keeps its reason so revocation is visible in the UI.
fn detail_session_end_reason(detail : @contracts.ChatDetail) -> String {
  match detail.active_agent_session {
    Some(session) if session.end_reason != "" => session.end_reason
    _ =>
      match detail.latest_agent_session {
        Some(session) => session.end_reason
        None => ""
      }
  }
}

///|
/// Per-participant states (ADR-0024 §3). Multi-Bot host payloads carry
/// `participant_states`; legacy single-Bot payloads omit it and keep their
/// state in `active_agent_session`/`latest_agent_session`/`agent`, so synthesize
/// one participant state to keep old scenes and clients compatible.
fn chat_participant_states(
  detail : @contracts.ChatDetail,
) -> Array[@contracts.ChatParticipantState] {
  if !detail.participant_states.is_empty() {
    return detail.participant_states
  }
  if detail.participants.length() == 1 {
    return [
      @contracts.ChatParticipantState::new(
        participant=detail.participants[0],
        active_agent_session=detail.active_agent_session,
        latest_agent_session=detail.latest_agent_session,
        agent=detail.agent,
      ),
    ]
  }
  []
}

///|
fn participant_state_session_id(
  state : @contracts.ChatParticipantState,
) -> String {
  match state.active_agent_session {
    Some(session) => session.id
    None =>
      match state.latest_agent_session {
        Some(session) => session.id
        None => ""
      }
  }
}

///|
fn participant_state_state(state : @contracts.ChatParticipantState) -> String {
  match state.active_agent_session {
    Some(session) => session.state
    None =>
      match state.latest_agent_session {
        Some(session) => session.state
        None => ""
      }
  }
}

///|
fn participant_state_end_reason(
  state : @contracts.ChatParticipantState,
) -> String {
  match state.active_agent_session {
    Some(session) if session.end_reason != "" => session.end_reason
    _ =>
      match state.latest_agent_session {
        Some(session) => session.end_reason
        None => ""
      }
  }
}

///|
fn chat_active_participant_states(
  detail : @contracts.ChatDetail,
) -> Array[@contracts.ChatParticipantState] {
  let out : Array[@contracts.ChatParticipantState] = []
  for state in chat_participant_states(detail) {
    if state.participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      out.push(state)
    }
  }
  out
}

///|
fn participant_state_for_bot(
  detail : @contracts.ChatDetail,
  bot_id : String,
) -> @contracts.ChatParticipantState? {
  if bot_id == "" {
    return None
  }
  for state in chat_participant_states(detail) {
    if state.participant.bot_id == bot_id {
      return Some(state)
    }
  }
  None
}

///|
/// Pick the active recipient for a Chat detail: preserve the owner's current
/// recipient, then the Bot selector fallback, otherwise the first active
/// participant. An owner-blocked Chat with no active participant keeps a known
/// participant state so its ended session and revocation reason stay readable.
fn detail_recipient_bot(
  detail : @contracts.ChatDetail,
  preferred_recipient : String,
  fallback_bot : String,
) -> String {
  let active = chat_active_participant_states(detail)
  if preferred_recipient != "" {
    for state in active {
      if state.participant.bot_id == preferred_recipient {
        return preferred_recipient
      }
    }
  }
  if fallback_bot != "" {
    for state in active {
      if state.participant.bot_id == fallback_bot {
        return fallback_bot
      }
    }
  }
  if !active.is_empty() {
    return active[0].participant.bot_id
  }
  let states = chat_participant_states(detail)
  if preferred_recipient != "" {
    for state in states {
      if state.participant.bot_id == preferred_recipient {
        return preferred_recipient
      }
    }
  }
  if fallback_bot != "" {
    for state in states {
      if state.participant.bot_id == fallback_bot {
        return fallback_bot
      }
    }
  }
  if !states.is_empty() {
    return states[0].participant.bot_id
  }
  ""
}

///|
fn selected_chat_recipient_bot(model : Model) -> String {
  if model.selected_chat == "" {
    return ""
  }
  match chat_detail_by_id(model.chat_details, model.selected_chat) {
    Some(detail) => {
      let preferred = if model.chat_recipient_bot != "" {
        model.chat_recipient_bot
      } else {
        model.selected_bot
      }
      detail_recipient_bot(detail, preferred, model.selected_bot)
    }
    None => {
      if model.chat_recipient_bot != "" {
        model.chat_recipient_bot
      } else {
        match chat_by_id(model.chats, model.selected_chat) {
          Some(chat) => chat.bot_id
          None => model.selected_bot
        }
      }
    }
  }
}

///|
fn selected_chat_recipient_state(model : Model) -> @contracts.ChatParticipantState? {
  if model.selected_chat == "" {
    return None
  }
  let bot_id = selected_chat_recipient_bot(model)
  match chat_detail_by_id(model.chat_details, model.selected_chat) {
    Some(detail) => participant_state_for_bot(detail, bot_id)
    None => None
  }
}

///|
fn selected_chat_recipient_session_id(model : Model) -> String {
  match selected_chat_recipient_state(model) {
    Some(state) => participant_state_session_id(state)
    None =>
      match chat_detail_by_id(model.chat_details, model.selected_chat) {
        Some(detail) => detail_session_id(detail)
        None =>
          match chat_by_id(model.chats, model.selected_chat) {
            Some(chat) => chat.agent_session_id
            None => ""
          }
      }
  }
}

///|
fn selected_chat_recipient_active_session_id(model : Model) -> String {
  match selected_chat_recipient_state(model) {
    Some(state) =>
      match state.active_agent_session {
        Some(session) => session.id
        None => ""
      }
    None =>
      match chat_detail_by_id(model.chat_details, model.selected_chat) {
        Some(detail) =>
          match detail.active_agent_session {
            Some(session) => session.id
            None => ""
          }
        None =>
          match chat_by_id(model.chats, model.selected_chat) {
            Some(chat) => chat.agent_session_id
            None => ""
          }
      }
  }
}

///|
fn selected_chat_active_participant_count(model : Model) -> Int {
  if model.selected_chat == "" {
    return 0
  }
  match chat_detail_by_id(model.chat_details, model.selected_chat) {
    Some(detail) => chat_active_participant_states(detail).length()
    None =>
      match chat_by_id(model.chats, model.selected_chat) {
        Some(chat) => chat.participants.length()
        None => 0
      }
  }
}

///|
fn selected_chat_multi_active(model : Model) -> Bool {
  selected_chat_active_participant_count(model) > 1
}

///|
fn selected_chat_recipient_needs_start(model : Model) -> Bool {
  model.selected_chat != "" &&
  selected_chat_multi_active(model) &&
  !chat_session_active(model.chat_session_state)
}

///|
fn recipient_start_session_hint(lang : Lang) -> String {
  tr(
    lang,
    "This Bot has no active session in this Chat. Start its session before sending a message.",
    "此 Bot 在此对话中没有活动会话。请先启动其会话再发送消息。",
  )
}

///|
fn participant_state_workspace_id(
  model : Model,
  state : @contracts.ChatParticipantState,
) -> String {
  match state.active_agent_session {
    Some(session) if session.workspace_id != "" => session.workspace_id
    _ => chat_default_workspace_id(model)
  }
}

///|
fn participant_state_worktree_id(
  state : @contracts.ChatParticipantState,
) -> String {
  match state.active_agent_session {
    Some(session) => session.worktree_id
    None => ""
  }
}

///|
/// Primary participant state for a multi-Bot Chat summary. The Chat's legacy
/// single-session fields describe whichever AgentSession happens to be newest,
/// which can name a different Bot than the participant that owns the summary
/// (ADR-0024 §6). Pick one state and take every field from it: a Bot waiting
/// for the owner first, then an active participant whose session failed or was
/// lost, then the first active participant with a live session, then the first
/// active participant. Every chosen field agrees on Bot, Agent and session.
fn primary_chat_participant_state(
  states : Array[@contracts.ChatParticipantState],
) -> @contracts.ChatParticipantState? {
  for state in states {
    if state.participant.state == @contracts.PARTICIPANT_STATE_ACTIVE &&
      participant_state_state(state) == @contracts.AGENT_SESSION_STATE_WAITING {
      return Some(state)
    }
  }
  for state in states {
    if state.participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      let session_state = participant_state_state(state)
      if session_state == @contracts.AGENT_SESSION_STATE_FAILED ||
        session_state == @contracts.AGENT_SESSION_STATE_LOST {
        return Some(state)
      }
    }
  }
  for state in states {
    if state.participant.state == @contracts.PARTICIPANT_STATE_ACTIVE &&
      chat_session_active(participant_state_state(state)) {
      return Some(state)
    }
  }
  for state in states {
    if state.participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      return Some(state)
    }
  }
  None
}

///|
fn chat_projection_from_detail(
  detail : @contracts.ChatDetail,
) -> ChatProjection {
  let chat = detail.chat
  let participants : Array[String] = []
  for participant in detail.participants {
    if participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      participants.push(participant.bot_id)
    }
  }
  // ADR-0024 §6: multi-Bot payloads summarize from participant_states, while a
  // single-Bot Chat keeps reading the legacy active_agent_session/agent fields.
  let (bot_id, agent_name, software_id, session_id, session_state) = if
    detail.participant_states.length() > 1 {
    match primary_chat_participant_state(detail.participant_states) {
      Some(state) => (
        state.participant.bot_id,
        match state.agent {
          Some(agent) => agent.name
          None => ""
        },
        match state.agent {
          Some(agent) => agent.runtime_binding.software_id
          None => ""
        },
        participant_state_session_id(state),
        participant_state_state(state),
      )
      None => (
        "",
        match detail.agent {
          Some(agent) => agent.name
          None => ""
        },
        match detail.agent {
          Some(agent) => agent.runtime_binding.software_id
          None => ""
        },
        detail_session_id(detail),
        detail_session_state(detail),
      )
    }
  } else {
    (
      match participants {
        [bot_id, ..] => bot_id
        [] => ""
      },
      match detail.agent {
        Some(agent) => agent.name
        None => ""
      },
      match detail.agent {
        Some(agent) => agent.runtime_binding.software_id
        None => ""
      },
      detail_session_id(detail),
      detail_session_state(detail),
    )
  }
  {
    id: chat.id,
    bot_id,
    title: chat.title,
    state: chat.state,
    updated_at: chat.updated_at,
    project_id: chat.project_id,
    agent_session_id: session_id,
    agent_name,
    agent_state: session_state,
    software_id,
    participants,
    pending_decision: "",
    created_at: chat.created_at,
  }
}

///|
fn chats_with_detail(
  records : Array[ChatProjection],
  detail : @contracts.ChatDetail,
) -> Array[ChatProjection] {
  let next = chat_projection_from_detail(detail)
  let out : Array[ChatProjection] = []
  let mut replaced = false
  for record in records {
    if record.id == next.id {
      out.push({ ..next, pending_decision: record.pending_decision, })
      replaced = true
    } else {
      out.push(record)
    }
  }
  if !replaced {
    out.push(next)
  }
  out
}

///|
fn details_with(
  records : Array[@contracts.ChatDetail],
  detail : @contracts.ChatDetail,
) -> Array[@contracts.ChatDetail] {
  let out : Array[@contracts.ChatDetail] = []
  let mut replaced = false
  for record in records {
    if record.chat.id == detail.chat.id {
      out.push(detail)
      replaced = true
    } else {
      out.push(record)
    }
  }
  if !replaced {
    out.push(detail)
  }
  out
}

///|
fn detail_session_id(detail : @contracts.ChatDetail) -> String {
  match detail.active_agent_session {
    Some(session) => session.id
    None =>
      match detail.latest_agent_session {
        Some(session) => session.id
        None => ""
      }
  }
}

///|
fn chat_for_session(model : Model, session_id : String) -> ChatProjection? {
  if session_id == "" {
    return None
  }
  for chat in model.chats {
    if chat.agent_session_id == session_id {
      return Some(chat)
    }
  }
  for detail in model.chat_details {
    for state in chat_participant_states(detail) {
      let matches_active = match state.active_agent_session {
        Some(session) => session.id == session_id
        None => false
      }
      let matches_latest = match state.latest_agent_session {
        Some(session) => session.id == session_id
        None => false
      }
      if matches_active || matches_latest {
        return Some(chat_projection_from_detail(detail))
      }
    }
    let matches_active = match detail.active_agent_session {
      Some(session) => session.id == session_id
      None => false
    }
    let matches_latest = match detail.latest_agent_session {
      Some(session) => session.id == session_id
      None => false
    }
    if matches_active || matches_latest {
      return Some(chat_projection_from_detail(detail))
    }
  }
  None
}

///|
/// Chat behind a Decision. Revocation Decisions carry both `chat_id` and the
/// ended session id; resolving by `chat_id` keeps the row linked after the
/// session is terminal, with the session fallback for legacy records.
fn chat_for_decision(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> ChatProjection? {
  if decision.chat_id != "" {
    match chat_by_id(model.chats, decision.chat_id) {
      Some(chat) => return Some(chat)
      None => ()
    }
    match chat_detail_by_id(model.chat_details, decision.chat_id) {
      Some(detail) => return Some(chat_projection_from_detail(detail))
      None => ()
    }
  }
  chat_for_session(model, decision.session_id)
}

///|
fn chat_agent_id_for_bot(
  model : Model,
  chat_id : String,
  bot_id : String,
) -> String {
  match chat_detail_by_id(model.chat_details, chat_id) {
    Some(detail) => {
      if bot_id != "" {
        match participant_state_for_bot(detail, bot_id) {
          Some(state) =>
            match state.agent {
              Some(agent) => agent.id
              None => ""
            }
          None => ""
        }
      } else {
        let active = chat_active_participant_states(detail)
        if !active.is_empty() {
          match active[0].agent {
            Some(agent) => agent.id
            None => ""
          }
        } else {
          match detail.agent {
            Some(agent) => agent.id
            None => ""
          }
        }
      }
    }
    None => ""
  }
}

///|
fn chat_agent_id_for(model : Model, chat_id : String) -> String {
  if chat_id == model.selected_chat && chat_id != "" {
    chat_agent_id_for_bot(model, chat_id, selected_chat_recipient_bot(model))
  } else {
    chat_agent_id_for_bot(model, chat_id, "")
  }
}

///|
/// Agent the composer would start: an explicit choice wins over the Chat's
/// bound Agent so the owner can switch after a session has ended. A choice from
/// another recipient Bot is ignored so multi-Bot selection never cross-wires
/// an Agent into the wrong Bot's session.
fn composer_agent_id(model : Model) -> String {
  if model.chat_agent_choice != "" {
    let recipient = if model.selected_chat != "" {
      selected_chat_recipient_bot(model)
    } else {
      ""
    }
    match agent_record_by_id(model.bot_agents, model.chat_agent_choice) {
      Some(agent) =>
        if recipient != "" && agent.bot_id != "" && agent.bot_id != recipient {
          ""
        } else {
          model.chat_agent_choice
        }
      // An unknown choice on a Chat with a recipient cannot be verified against
      // that recipient's Agent catalog; ignore it instead of cross-wiring.
      None => if recipient != "" { "" } else { model.chat_agent_choice }
    }
  } else if model.selected_chat == "" {
    ""
  } else {
    let bound = chat_agent_id_for(model, model.selected_chat)
    if bound != "" {
      bound
    } else {
      // A participant joined without a session has no bound Agent yet. When
      // its loaded catalog has exactly one runnable Agent, preselect it so
      // Start session can bind it; multiple Agents still require a choice.
      let recipient = selected_chat_recipient_bot(model)
      if recipient != "" && bot_agents_loaded_for(model, recipient) {
        sole_selectable_agent_id(model.bot_agents)
      } else {
        ""
      }
    }
  }
}


///|
fn chat_project_label(model : Model, project_id : String) -> String {
  if project_id == "" {
    return tr(model.lang, "No project", "无项目")
  }
  for record in model.project.projects {
    if record.id == project_id {
      return if record.name == "" {
        tr(model.lang, "Untitled project", "未命名项目")
      } else {
        record.name
      }
    }
  }
  tr(model.lang, "Unmapped project", "未映射项目")
}

///|
fn project_name(record : @contracts.ProjectRecord) -> String {
  if record.name.trim() == "" {
    "Untitled project"
  } else {
    record.name
  }
}

///|
fn bot_recent_activity(model : Model, bot : @contracts.BotRecord) -> String {
  match latest_chat_for_bot(model.chats, bot.id) {
    Some(chat) =>
      if chat.updated_at != "" {
        compact_time(chat.updated_at)
      } else if chat.created_at != "" {
        compact_time(chat.created_at)
      } else {
        ""
      }
    None =>
      if bot.updated_at != "" {
        compact_time(bot.updated_at)
      } else {
        compact_time(bot.created_at)
      }
  }
}

///|
fn project_membership_is_active(
  membership : @contracts.ProjectMembership,
) -> Bool {
  membership.state == @contracts.MEMBERSHIP_STATE_ACTIVE
}

///|
fn active_memberships_for_project(
  model : Model,
  project_id : String,
) -> Array[@contracts.ProjectMembership] {
  let out : Array[@contracts.ProjectMembership] = []
  for membership in model.project_memberships {
    if membership.project_id == project_id &&
      project_membership_is_active(membership) {
      out.push(membership)
    }
  }
  out
}

///|
fn project_membership_active(
  model : Model,
  project_id : String,
  bot_id : String,
) -> Bool {
  for membership in model.project_memberships {
    if membership.project_id == project_id &&
      membership.bot_id == bot_id &&
      project_membership_is_active(membership) {
      return true
    }
  }
  false
}

///|
///|
fn decision_is_project_access_revoked(
  decision : @contracts.DecisionRecord,
) -> Bool {
  decision.kind == @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED
}

///|
fn decision_chat_active_participant_ids(
  model : Model,
  chat_id : String,
) -> Array[String] {
  let out : Array[String] = []
  match chat_detail_by_id(model.chat_details, chat_id) {
    Some(detail) =>
      for state in chat_active_participant_states(detail) {
        out.push(state.participant.bot_id)
      }
    None =>
      match chat_by_id(model.chats, chat_id) {
        Some(chat) => {
          for bot_id in chat.participants {
            out.push(bot_id)
          }
        }
        None => ()
      }
  }
  out
}

///|
/// ADR-0024 §6: authorized targets for `add_participant` on a
/// `project_access_revoked` Decision. Candidates are owner-visible active
/// non-revoked Bots that are active Project memberships, from either existing
/// active Chat participants or other active Project members. The revoked Bot is
/// never offered, and an archived Chat offers none.
fn project_access_target_candidates(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> Array[String] {
  let out : Array[String] = []
  if decision.project_id == "" || decision.chat_id == "" ||
    !model.project_memberships_loaded {
    return out
  }
  match chat_by_id(model.chats, decision.chat_id) {
    Some(chat) if chat.state == @contracts.CHAT_STATE_ARCHIVED => return out
    _ => ()
  }
  let sources = decision_chat_active_participant_ids(
    model,
    decision.chat_id,
  )
  for membership in model.project_memberships {
    if membership.project_id == decision.project_id &&
      project_membership_is_active(membership) {
      sources.push(membership.bot_id)
    }
  }
  let seen : Array[String] = []
  for bot_id in sources {
    if bot_id == "" || bot_id == decision.bot_id ||
      seen.contains(bot_id) ||
      @contracts.is_agent_id(bot_id) ||
      @contracts.is_legacy_agent_id(bot_id) ||
      !@contracts.is_bot_id(bot_id) {
      continue
    }
    match bot_by_id(model.bots, bot_id) {
      Some(bot) if bot.state == @contracts.BOT_STATE_ACTIVE =>
        if project_membership_active(model, decision.project_id, bot_id) {
          seen.push(bot_id)
          out.push(bot_id)
        }
      _ => ()
    }
  }
  out
}

///|
fn project_access_target_valid(
  model : Model,
  decision : @contracts.DecisionRecord,
  target_bot_id : String,
) -> Bool {
  target_bot_id != "" &&
  target_bot_id != decision.bot_id &&
  project_access_target_candidates(model, decision).contains(target_bot_id)
}

///|
fn decision_target_bot_label(
  model : Model,
  bot_id : String,
) -> String {
  match bot_by_id(model.bots, bot_id) {
    Some(bot) => bot_name(bot)
    None => membership_bot_label(model, bot_id)
  }
}

///|
fn membership_project_label(model : Model, project_id : String) -> String {
  for record in model.project.projects {
    if record.id == project_id {
      return project_name(record)
    }
  }
  tr(model.lang, "Unknown Project", "未知项目")
}

///|
fn membership_bot_label(model : Model, bot_id : String) -> String {
  for record in model.bots {
    if record.id == bot_id {
      return bot_name(record)
    }
  }
  tr(model.lang, "Unknown Bot", "未知 Bot")
}

///|
fn bots_in_project(
  model : Model,
  project_id : String,
) -> Array[@contracts.BotRecord] {
  if project_id == "" {
    return model.bots.copy()
  }
  let none_filter = project_id == PROJECT_FILTER_NONE
  let out : Array[@contracts.BotRecord] = []
  for bot in model.bots {
    let is_member = if none_filter {
      let mut in_no_project_chat = false
      for chat in model.chats {
        if chat.project_id == "" && chat.participants.contains(bot.id) {
          in_no_project_chat = true
        }
      }
      in_no_project_chat
    } else {
      project_membership_active(model, project_id, bot.id)
    }
    if is_member {
      out.push(bot)
    }
  }
  out
}

///|
fn memberships_with(
  memberships : Array[@contracts.ProjectMembership],
  record : @contracts.ProjectMembership,
) -> Array[@contracts.ProjectMembership] {
  let out : Array[@contracts.ProjectMembership] = []
  let mut replaced = false
  for existing in memberships {
    if existing.project_id == record.project_id &&
      existing.bot_id == record.bot_id {
      out.push(record)
      replaced = true
    } else {
      out.push(existing)
    }
  }
  if !replaced {
    out.push(record)
  }
  out
}

///|
fn memberships_without(
  memberships : Array[@contracts.ProjectMembership],
  project_id : String,
  bot_id : String,
) -> Array[@contracts.ProjectMembership] {
  let out : Array[@contracts.ProjectMembership] = []
  for existing in memberships {
    if existing.project_id != project_id || existing.bot_id != bot_id {
      out.push(existing)
    }
  }
  out
}

///|
/// Keep the New Chat draft inside the current active membership projection so
/// a revocation never leaves a removed Bot selected for a Project Chat.
fn reconcile_chat_draft_membership(model : Model) -> Model {
  if !model.composing_new_chat || model.chat_draft.project_id == "" {
    return model
  }
  let project_id = model.chat_draft.project_id
  let members = bots_in_project(model, project_id)
  let bot_id = match bot_by_id(members, model.chat_draft.bot_id) {
    Some(record) => record.id
    None =>
      match members {
        [record, ..] => record.id
        [] => ""
      }
  }
  let agent_id = if bot_id == model.chat_draft.bot_id {
    model.chat_draft.agent_id
  } else {
    ""
  }
  let message = if members.is_empty() {
    tr(
      model.lang,
      "This Project has no Bot members yet. Add a Bot from the Project page, then choose it here.",
      "此项目尚无 Bot 成员。请先在项目页添加 Bot，再在此选择。",
    )
  } else if bot_id == "" {
    tr(
      model.lang,
      "Choose a Bot with membership in this Project.",
      "请选择在此项目中有成员资格的 Bot。",
    )
  } else {
    ""
  }
  { ..model, chat_draft: { ..model.chat_draft, bot_id, agent_id, message, }, }
}

///|
fn chats_in_project(
  model : Model,
  project_id : String,
) -> Array[ChatProjection] {
  if project_id == "" {
    return model.chats.copy()
  }
  let out : Array[ChatProjection] = []
  for chat in model.chats {
    if chat.project_id == project_id {
      out.push(chat)
    }
  }
  out
}

///|
fn chat_matches_project_filter(
  chat : ChatProjection,
  filter_id : String,
) -> Bool {
  if filter_id == "" {
    true
  } else if filter_id == PROJECT_FILTER_NONE {
    chat.project_id == ""
  } else {
    chat.project_id == filter_id
  }
}

///|
fn project_filter_label(model : Model, filter_id : String) -> String {
  if filter_id == "" {
    tr(model.lang, "All projects", "全部项目")
  } else if filter_id == PROJECT_FILTER_NONE {
    tr(model.lang, "No project", "无项目")
  } else {
    match project_by_id(model.project.projects, filter_id) {
      Some(record) => project_name(record)
      None => tr(model.lang, "Unmapped project", "未映射项目")
    }
  }
}

///|
fn project_chats_filtered(
  model : Model,
  project_id : String,
  bot_id : String,
) -> Array[ChatProjection] {
  let out : Array[ChatProjection] = []
  for chat in chats_in_project(model, project_id) {
    if bot_id == "" ||
      chat.bot_id == bot_id ||
      chat.participants.contains(bot_id) {
      out.push(chat)
    }
  }
  out
}

///|
fn chats_for_bot(model : Model, bot_id : String) -> Array[ChatProjection] {
  let out : Array[ChatProjection] = []
  for chat in model.chats {
    if bot_id == "" ||
      chat.bot_id == bot_id ||
      chat.participants.contains(bot_id) {
      out.push(chat)
    }
  }
  out
}

///|
fn bot_chats_filtered(
  model : Model,
  bot_id : String,
  project_filter : String,
) -> Array[ChatProjection] {
  let out : Array[ChatProjection] = []
  for chat in chats_for_bot(model, bot_id) {
    if chat_matches_project_filter(chat, project_filter) {
      out.push(chat)
    }
  }
  out
}

///|
fn chat_message_precedes(
  left : @contracts.ChatMessage,
  right : @contracts.ChatMessage,
) -> Bool {
  // Chat history pages can arrive out of order (for example the first page
  // resolves after an optimistic send). Timestamp order is authoritative;
  // equal or missing timestamps keep the arrival order stable.
  if left.created_at == "" {
    false
  } else if right.created_at == "" {
    true
  } else {
    left.created_at < right.created_at
  }
}

///|
fn chat_next_scroll_request_id(model : Model) -> Int32 {
  if model.chat_follow_latest {
    model.chat_scroll_request_id + 1
  } else {
    model.chat_scroll_request_id
  }
}

///|
fn merge_chat_messages(
  existing : Array[@contracts.ChatMessage],
  incoming : Array[@contracts.ChatMessage],
) -> Array[@contracts.ChatMessage] {
  let out : Array[@contracts.ChatMessage] = existing.copy()
  for message in incoming {
    let mut present = false
    for current in out {
      if current.id == message.id {
        present = true
        break
      }
    }
    if !present {
      out.push(message)
    }
  }
  // Stable insertion sort: a late page of older messages slides in front of
  // the messages that are already on screen instead of after them.
  let sorted : Array[@contracts.ChatMessage] = []
  for message in out {
    let mut index = sorted.length()
    while index > 0 && chat_message_precedes(message, sorted[index - 1]) {
      index = index - 1
    }
    sorted.insert(index, message)
  }
  sorted
}

///|
/// Rough height of a page of messages. It only anchors the viewport for the
/// single frame between prepending an older page and the exact measured
/// height arriving; `ChatViewSettled` replaces the estimate with the real
/// delta, so a small error is corrected before the reader sees a jump.
fn chat_estimated_messages_height(
  records : Array[@contracts.ChatMessage],
) -> Double {
  let width = workroom_message_width().max(160.0)
  let mut total = 0.0
  for message in records {
    let user = message.role == @contracts.CHAT_MESSAGE_ROLE_USER
    let assistant = message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT
    let font = if user || assistant { 13.0 } else { 10.0 }
    let chrome = if user {
      60.0
    } else if assistant {
      42.0
    } else {
      38.0
    }
    // A conservative average glyph width keeps the estimate on the tall side,
    // which is the safe direction while the reader is moving towards history.
    let per_line = (width / (font * 0.52)).max(20.0)
    let lines = (message.body.char_length().to_double() / per_line).ceil()
    total = total + lines * font * 1.45 + chrome
  }
  total
}

///|
fn last_chat_message_id(records : Array[@contracts.ChatMessage]) -> String {
  if records.is_empty() {
    ""
  } else {
    records[records.length() - 1].id
  }
}

///|
fn first_chat_message_id(records : Array[@contracts.ChatMessage]) -> String {
  if records.is_empty() {
    ""
  } else {
    records[0].id
  }
}

///|
/// Distance from the top of the transcript that requests the next older page.
/// Triggering before the absolute top keeps paging feeling continuous while
/// the reader scrolls towards history.
let chat_history_trigger_offset : Double = 96.0

///|
fn chat_session_active(state : String) -> Bool {
  state == @contracts.AGENT_SESSION_STATE_STARTING ||
  state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
  state == @contracts.AGENT_SESSION_STATE_WAITING ||
  state == @contracts.AGENT_SESSION_STATE_ENDING
}

///|
fn chat_session_terminal(state : String) -> Bool {
  state == @contracts.AGENT_SESSION_STATE_ENDED ||
  state == @contracts.AGENT_SESSION_STATE_FAILED ||
  state == @contracts.AGENT_SESSION_STATE_LOST
}

///|
fn selected_chat_archived(model : Model) -> Bool {
  match chat_by_id(model.chats, model.selected_chat) {
    Some(chat) => chat.state == @contracts.CHAT_STATE_ARCHIVED
    None => false
  }
}

///|
fn selected_chat_session_revoked(model : Model) -> Bool {
  if model.selected_chat == "" {
    return false
  }
  match selected_chat_recipient_state(model) {
    Some(state) =>
      participant_state_end_reason(state) ==
      @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED
    None =>
      model.chat_session_end_reason ==
      @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED
  }
}

///|
/// True when the selected Chat's recipient Bot has active membership in the
/// loaded Project projection. A regranted membership lets the owner start a
/// fresh AgentSession without reviving the ended one.
fn chat_project_membership_active_for_bot(
  model : Model,
  chat : ChatProjection,
  bot_id : String,
) -> Bool {
  if chat.project_id == "" || !model.project_memberships_loaded {
    return false
  }
  bot_id != "" && project_membership_active(model, chat.project_id, bot_id)
}

///|
fn chat_project_membership_active(
  model : Model,
  chat : ChatProjection,
) -> Bool {
  let recipient = selected_chat_recipient_bot(model)
  if recipient != "" &&
    chat_project_membership_active_for_bot(model, chat, recipient) {
    return true
  }
  if chat.bot_id != "" &&
    chat_project_membership_active_for_bot(model, chat, chat.bot_id) {
    return true
  }
  // Legacy single-Bot payloads may only carry the bound Agent without a Chat
  // projection bot id; a multi-Bot Chat never falls back to the legacy Agent,
  // which may belong to a different Bot than the selected recipient.
  match chat_detail_by_id(model.chat_details, chat.id) {
    Some(detail) if detail.participants.length() <= 1 =>
      match detail.agent {
        Some(agent) =>
          chat_project_membership_active_for_bot(model, chat, agent.bot_id)
        None => false
      }
    _ => false
  }
}

///|
/// The selected Chat is blocked because its recipient AgentSession ended with
/// project_access_revoked and the loaded membership projection does not show
/// the Bot restored in that Project. An owner-blocked Chat with every
/// participant removed stays blocked until regrant/add_participant restores an
/// active participant.
fn selected_chat_access_revoked(model : Model) -> Bool {
  if selected_chat_archived(model) || !selected_chat_session_revoked(model) {
    return false
  }
  if selected_chat_active_participant_count(model) == 0 {
    return true
  }
  match chat_by_id(model.chats, model.selected_chat) {
    Some(chat) => !chat_project_membership_active(model, chat)
    None => true
  }
}

///|
/// The selected Chat ended with project_access_revoked, but the owner has
/// since regranted the Bot's Project membership. The old session stays ended;
/// replies start a fresh AgentSession.
fn selected_chat_access_restored(model : Model) -> Bool {
  !selected_chat_archived(model) &&
  selected_chat_session_revoked(model) &&
  !selected_chat_access_revoked(model)
}

///|
/// End-reason token shown in Chat headers. An archived Chat reads as
/// `chat_archived` even when the latest session ended because access was
/// revoked and the owner then chose archive_chat on the Decision.
fn chat_session_end_reason_display(model : Model) -> String {
  if selected_chat_archived(model) {
    @contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED
  } else {
    model.chat_session_end_reason
  }
}

///|
/// True while any `chat.agent.switch` request is in flight. The command queue
/// serializes RPCs, so only one handoff owns the composer busy state at a time.
fn chat_switch_in_flight(model : Model) -> Bool {
  model.chat_agent_switching_chat != ""
}

///|
/// True when the selected Chat is waiting for its Agent handoff to commit.
fn chat_agent_switching(model : Model) -> Bool {
  model.selected_chat != "" &&
  model.chat_agent_switching_chat == model.selected_chat
}

///|
/// Target Agent display label shown while a handoff is in flight.
fn chat_switching_agent_label(model : Model) -> String {
  match agent_record_by_id(model.bot_agents, model.chat_agent_switching_agent) {
    Some(agent) => agent.name
    None =>
      if model.chat_agent_switching_agent != "" {
        model.chat_agent_switching_agent
      } else {
        tr(model.lang, "Agent", "智能体")
      }
  }
}

///|
fn chat_turn_open(messages : Array[@contracts.ChatMessage]) -> Bool {
  if messages.is_empty() {
    false
  } else {
    messages[messages.length() - 1].role == @contracts.CHAT_MESSAGE_ROLE_USER
  }
}

///|
/// Only a live turn can think or answer. A projected assistant message closes
/// the turn even if the session record still says active for a moment.
fn next_chat_thinking_phase(
  messages : Array[@contracts.ChatMessage],
  session_state : String,
  answer : String,
) -> String {
  if !chat_turn_open(messages) || !chat_session_active(session_state) {
    "done"
  } else if answer != "" {
    "answering"
  } else {
    "thinking"
  }
}

///|
fn chat_thinking_phase_changed(
  model : Model,
  next : String,
) -> Bool {
  model.chat_thinking_phase != next
}

///|
/// Reveal key for the answer that `chat.read` is currently streaming. It stays
/// distinct from a projected message id so the reveal count can survive the
/// hand-off when the host writes the final assistant message.
fn chat_reveal_live_key(chat_id : String) -> String {
  "live:" + chat_id
}

///|
/// The identity and full text of the body that may still be revealing. Only the
/// live turn or the newest assistant message animates; older history is shown
/// at full length.
fn chat_reveal_target(model : Model) -> (String, String) {
  match model.chat_messages.last() {
    Some(message) =>
      if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
        (message.id, message.body)
      } else {
        (chat_reveal_live_key(model.chat_messages_chat), model.chat_live_answer)
      }
    None => (chat_reveal_live_key(model.chat_messages_chat), model.chat_live_answer)
  }
}

///|
fn chat_reveal_clamp(count : Int32, body : String) -> Int32 {
  let total = body.char_length()
  if count < 0 {
    0
  } else if count > total {
    total
  } else {
    count
  }
}

///|
fn chat_reveal_incomplete(model : Model) -> Bool {
  let (key, body) = chat_reveal_target(model)
  model.chat_reveal_key != "" &&
  model.chat_reveal_key == key &&
  model.chat_reveal_count < body.char_length()
}

///|
/// Advance the typewriter reveal. The step scales with the backlog so a reply
/// the host delivered in one batch still catches up quickly instead of taking
/// one character per frame.
fn advance_chat_reveal(model : Model) -> Model {
  if !chat_reveal_incomplete(model) {
    return model
  }
  let (_, body) = chat_reveal_target(model)
  let total = body.char_length()
  let remaining = total - model.chat_reveal_count
  let adaptive = remaining / 8
  let step = if adaptive < 2 {
    2
  } else if adaptive > 4096 {
    4096
  } else {
    adaptive
  }
  let next = model.chat_reveal_count + step
  { ..model, chat_reveal_count: if next > total { total } else { next } }
}

///|
pub fn chat_visible_thinking(model : Model) -> String {
  let body = model.chat_live_thinking
  let count = chat_reveal_clamp(model.chat_thinking_reveal_count, body)
  if count >= body.char_length() {
    return body
  }
  match body.offset_of_nth_char(count) {
    Some(offset) => body[:offset].to_owned()
    None => body
  }
}

///|
fn chat_thinking_reveal_incomplete(model : Model) -> Bool {
  model.chat_live_thinking != "" &&
  model.chat_thinking_reveal_count < model.chat_live_thinking.char_length()
}

///|
/// Advance the reasoning reveal. DSH commits the whole thought block at once,
/// so this uses a faster adaptive step than answer text to keep the wait short
/// while still reading as a stream instead of a single dump.
fn advance_chat_thinking_reveal(model : Model) -> Model {
  if !chat_thinking_reveal_incomplete(model) {
    return model
  }
  let total = model.chat_live_thinking.char_length()
  let remaining = total - model.chat_thinking_reveal_count
  let adaptive = remaining / 4
  let step = if adaptive < 2 {
    2
  } else if adaptive > 512 {
    512
  } else {
    adaptive
  }
  let next = model.chat_thinking_reveal_count + step
  {
    ..model,
    chat_thinking_reveal_count: if next > total { total } else { next },
  }
}

///|
/// Reveal state after a `chat.messages` projection. While the turn is open the
/// live key owns the reveal; once the final assistant message arrives the key
/// switches to that message id without restarting, so the body keeps typing
/// across the live-to-projected hand-off. History opens fully revealed.
fn chat_reveal_after_messages(
  model : Model,
  chat_id : String,
  messages : Array[@contracts.ChatMessage],
) -> (String, Int32) {
  let live_key = chat_reveal_live_key(chat_id)
  if chat_turn_open(messages) {
    if model.chat_reveal_key == live_key {
      (live_key, model.chat_reveal_count)
    } else {
      (live_key, 0)
    }
  } else {
    match messages.last() {
      Some(message) =>
        if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
          let projected_handoff = model.chat_reveal_key == live_key
          let continuing = model.chat_reveal_key == message.id
          if projected_handoff || continuing {
            (message.id, chat_reveal_clamp(model.chat_reveal_count, message.body))
          } else {
            (message.id, message.body.char_length())
          }
        } else {
          ("", 0)
        }
      None => ("", 0)
    }
  }
}

///|
/// Answer text as far as the reveal has progressed. A key that is not the
/// current reveal target is never truncated, so history stays complete.
pub fn chat_visible_body(model : Model, key : String, body : String) -> String {
  if key != model.chat_reveal_key {
    return body
  }
  let count = chat_reveal_clamp(model.chat_reveal_count, body)
  if count >= body.char_length() {
    return body
  }
  match body.offset_of_nth_char(count) {
    Some(offset) => body[:offset].to_owned()
    None => body
  }
}

///|
fn bot_agents_loaded_for(model : Model, bot_id : String) -> Bool {
  model.bot_agents_loaded && model.bot_agents_bot == bot_id
}

///|
/// Only an active Agent can own an AgentSession. Provisioning Agents have no
/// host RPC that activates them, so they must not be offered for a Chat.
fn agent_is_selectable(record : @contracts.AgentRecord) -> Bool {
  record.state == @contracts.AGENT_LIFECYCLE_ACTIVE
}

///|
fn bot_has_selectable_agents(model : Model, bot_id : String) -> Bool {
  if !bot_agents_loaded_for(model, bot_id) {
    return false
  }
  for record in model.bot_agents {
    if agent_is_selectable(record) {
      return true
    }
  }
  false
}

///|
/// Only a real Bot projection has Agents. The legacy AgentSession fallback
/// carries its `agent_id` (for example `default`) as the Bot identity id, so
/// asking the host for that id's Agents always fails with a NotFound error.
fn bot_projection_exists(model : Model, bot_id : String) -> Bool {
  bot_id != "" && bot_by_id(model.bots, bot_id) is Some(_)
}

///|
fn bot_agent_list_commands(model : Model, bot_id : String) -> Array[MachineCommand] {
  if bot_projection_exists(model, bot_id) {
    [BotAgentList(bot_id)]
  } else {
    []
  }
}

///|
/// Start or keep the Bot rail's output state for one Bot. A same-Bot refresh
/// keeps the loaded rows visible until the host answers; switching Bots drops
/// the old Bot's rows instead of painting them under a new name.
fn bot_outputs_begin(model : Model, bot_id : String) -> BotOutputsState {
  if model.bot_outputs.bot_id == bot_id &&
    model.bot_outputs.loaded &&
    model.bot_outputs.error == "" {
    model.bot_outputs
  } else {
    { bot_id, outputs: [], loaded: false, error: "", }
  }
}

///|
/// A legacy fallback Bot has no host projection, so its rail states an empty
/// output list rather than waiting forever for an answer.
fn bot_outputs_without_host(bot_id : String) -> BotOutputsState {
  { bot_id, outputs: [], loaded: true, error: "", }
}

///|
fn bot_outputs_is_current(model : Model, bot_id : String) -> Bool {
  let target = if model.bot_outputs.bot_id != "" {
    model.bot_outputs.bot_id
  } else {
    active_bot_identity(model).id
  }
  target != "" && bot_id == target
}

///|
fn open_bot_page(
  model : Model,
  bot_id : String,
  tab : BotTab,
) -> (Model, Array[MachineCommand]) {
  let target_bot = if bot_id == "" {
    active_bot_identity(model).id
  } else {
    bot_id
  }
  let commands = [
    AgentList,
    BotList,
    ChatList("", ""),
    ProjectList,
    ProjectCatalog,
    ProjectMembershipList,
    RefreshMachines,
    TaskRefresh(model.task.event_seq),
    TeamList,
  ]
  let projected = bot_projection_exists(model, target_bot)
  let memory_tab = tab == BotHome || tab == BotMemory
  if projected {
    commands.push(BotAgentList(target_bot))
    commands.push(TriggerList)
    if tab == BotHome {
      commands.push(BotRecentOutputs(target_bot))
    }
    if memory_tab {
      commands.push(BotMemoryRead(target_bot))
    }
  }
  let bot_outputs = if tab == BotHome {
    if projected {
      bot_outputs_begin(model, target_bot)
    } else {
      bot_outputs_without_host(target_bot)
    }
  } else {
    model.bot_outputs
  }
  let bot_memory = if memory_tab {
    if projected {
      bot_memory_begin(model, target_bot)
    } else {
      bot_memory_without_host(target_bot)
    }
  } else {
    model.bot_memory
  }
  (
    {
      ..model,
      page: BotDetail,
      bot_tab: tab,
      selected_bot: target_bot,
      bot_outputs,
      bot_memory,
      bot_work_open: "",
      bot_agent_manage: false,
      bot_comment_note: "",
      composing_new_chat: false,
      chat_draft: { ..model.chat_draft, agent_picker_open: false },
      composer_agent_picker_open: false,
      route_target: RouteBot(target_bot),
      hover_row: "",
      scroll_epoch: model.scroll_epoch + 1,
    },
    commands,
  )
}

///|
/// M1 preselects only when exactly one Agent is runnable. With multiple
/// Agents the owner chooses explicitly instead of the window guessing.
fn sole_selectable_agent_id(records : Array[@contracts.AgentRecord]) -> String {
  let mut selected = ""
  let mut count = 0
  for record in records {
    if agent_is_selectable(record) {
      selected = record.id
      count = count + 1
    }
  }
  if count == 1 {
    selected
  } else {
    ""
  }
}

///|
fn worktrees_for(
  model : Model,
  workspace_id : String,
) -> Array[@contracts.WorktreeRecord] {
  if workspace_id == "" {
    return []
  }
  for entry in model.worktrees {
    if entry.workspace_id == workspace_id {
      return entry.records
    }
  }
  []
}

///|
fn worktrees_loaded_for(model : Model, workspace_id : String) -> Bool {
  if workspace_id == "" {
    return false
  }
  for entry in model.worktrees {
    if entry.workspace_id == workspace_id {
      return entry.loaded
    }
  }
  false
}

///|
fn remember_worktrees(
  model : Model,
  workspace_id : String,
  records : Array[@contracts.WorktreeRecord],
) -> Array[WorkspaceWorktrees] {
  let next : Array[WorkspaceWorktrees] = []
  let mut replaced = false
  for entry in model.worktrees {
    if entry.workspace_id == workspace_id {
      next.push({ workspace_id, records, loaded: true, })
      replaced = true
    } else {
      next.push(entry)
    }
  }
  if !replaced {
    next.push({ workspace_id, records, loaded: true, })
  }
  next
}

///|
fn remember_worktree(
  model : Model,
  record : @contracts.WorktreeRecord,
) -> Array[WorkspaceWorktrees] {
  let current = worktrees_for(model, record.workspace_id)
  let records : Array[@contracts.WorktreeRecord] = []
  let mut replaced = false
  for existing in current {
    if existing.id == record.id {
      records.push(record)
      replaced = true
    } else {
      records.push(existing)
    }
  }
  if !replaced {
    records.push(record)
  }
  remember_worktrees(model, record.workspace_id, records)
}

///|
fn worktree_by_id(
  model : Model,
  worktree_id : String,
) -> @contracts.WorktreeRecord? {
  if worktree_id == "" {
    return None
  }
  for entry in model.worktrees {
    for record in entry.records {
      if record.id == worktree_id {
        return Some(record)
      }
    }
  }
  None
}

///|
fn worktree_ready_in(
  records : Array[@contracts.WorktreeRecord],
  worktree_id : String,
) -> Bool {
  for record in records {
    if record.id == worktree_id &&
      record.state == @contracts.WORKTREE_STATE_READY {
      return true
    }
  }
  false
}

///|
fn worktree_label(lang : Lang, record : @contracts.WorktreeRecord) -> String {
  if record.branch != "" {
    record.branch
  } else if record.path != "" {
    record.path
  } else {
    tr(lang, "Untitled worktree", "未命名工作树")
  }
}

///|
fn agent_for_bot(
  records : Array[@contracts.AgentRecord],
  agent_id : String,
) -> @contracts.AgentRecord? {
  for record in records {
    if record.id == agent_id && agent_is_selectable(record) {
      return Some(record)
    }
  }
  None
}

///|
fn split_command_args(value : String) -> Array[String] {
  let out : Array[String] = []
  for part in value.split(" ") {
    let trimmed = part.trim().to_owned()
    if trimmed != "" {
      out.push(trimmed)
    }
  }
  out
}

///|
/// Comma- or space-separated software ids for the Bot allowlist editor.
fn parse_software_allowlist(value : String) -> Array[String] {
  let out : Array[String] = []
  for raw in value.split(",") {
    for part in raw.split(" ") {
      let trimmed = part.trim().to_owned()
      if trimmed != "" {
        out.push(trimmed)
      }
    }
  }
  out
}

///|
fn agent_draft_edited(draft : AgentDraft, lang : Lang) -> AgentDraft {
  let had_pending = draft.pending_decision_id != ""
  {
    ..draft,
    message: if had_pending {
      tr(
        lang,
        "Request changed. Press Create Agent again to request a fresh approval.",
        "请求已修改。请再次点击创建 Agent 以请求新的批准。",
      )
    } else {
      draft.message
    },
    pending_decision_id: "",
    pending_decision_bot: "",
    pending_agent_id: "",
    pending_agent_created_at: "",
  }
}

///|
/// DSH exposes its automation surface through the `acp` profile. Agents whose
/// software is `dsh` therefore default to `dsh --profile acp` instead of the
/// Claude adapter; an explicit command or argument list still wins.
fn agent_launch_defaults(
  software : String,
  launch_kind : String,
  command : String,
  args : Array[String],
) -> (String, Array[String]) {
  if launch_kind != @contracts.RUNTIME_LAUNCH_ACP ||
    software.trim().to_lower() != "dsh" {
    return (command, args)
  }
  let resolved = if command.trim() == "" {
    "dsh"
  } else {
    command
  }
  let executable = resolved.trim().to_lower()
  if args.is_empty() && (executable == "dsh" || executable.has_suffix("/dsh")) {
    (resolved, ["--profile", "acp"])
  } else {
    (resolved, args)
  }
}

///|
fn project_by_id(
  records : Array[@contracts.ProjectRecord],
  id : String,
) -> @contracts.ProjectRecord? {
  for record in records {
    if record.id == id {
      return Some(record)
    }
  }
  None
}

///|
pub fn model_route(model : Model) -> String {
  match model.page {
    BotDetail => {
      let route_id = match model.route_target {
        RouteBot(id) => id
        _ => ""
      }
      route_path(
        RouteBot(
          if model.selected_bot != "" {
            model.selected_bot
          } else {
            route_id
          },
        ),
      )
    }
    Workroom =>
      if model.selected_chat != "" && !model.composing_new_chat {
        route_path(RouteChat(model.selected_chat))
      } else {
        match model.route_target {
          RouteChat(id) if id != "" && !model.composing_new_chat =>
            route_path(RouteChat(id))
          _ => route_path(RouteWorkroom)
        }
      }
    Manage => {
      let route_id = match model.route_target {
        RouteProjects(id) => id
        _ => ""
      }
      route_path(
        RouteProjects(
          if model.project.selected_project != "" {
            model.project.selected_project
          } else {
            route_id
          },
        ),
      )
    }
    _ => model.page.label().to_lower()
  }
}

///|
fn chat_by_id(records : Array[ChatProjection], id : String) -> ChatProjection? {
  for record in records {
    if record.id == id {
      return Some(record)
    }
  }
  None
}

///|
fn chat_record_for_projection(
  chat : ChatProjection,
  updated_at : String,
) -> @contracts.ChatRecord {
  {
    id: chat.id,
    org_id: "",
    title: chat.title,
    project_id: chat.project_id,
    summary_ref: "",
    state: chat.state,
    created_at: chat.created_at,
    updated_at,
    archived_at: "",
  }
}

///|
fn chat_detail_base(
  model : Model,
  chat_id : String,
) -> @contracts.ChatDetail? {
  match chat_detail_by_id(model.chat_details, chat_id) {
    Some(detail) => Some(detail)
    None =>
      match chat_by_id(model.chats, chat_id) {
        Some(chat) =>
          Some(
            @contracts.ChatDetail::new(
              chat=chat_record_for_projection(chat, chat.updated_at),
              participants=chat.participants.map(fn(bot_id) {
                @contracts.ChatParticipant::new(
                  chat_id=chat.id,
                  bot_id~,
                  added_at="",
                )
              }),
              active_agent_session=None,
              agent=None,
            ),
          )
        None => None
      }
  }
}

///|
fn chat_session_agent(
  model : Model,
  detail : @contracts.ChatDetail,
  session : @contracts.AgentSession,
) -> @contracts.AgentRecord? {
  match agent_record_by_id(model.bot_agents, session.agent_id) {
    Some(agent) => Some(agent)
    None => {
      match detail.agent {
        Some(agent) if agent.id == session.agent_id => return Some(agent)
        _ => ()
      }
      for state in chat_participant_states(detail) {
        match state.agent {
          Some(agent) if agent.id == session.agent_id => return Some(agent)
          _ => ()
        }
        match state.active_agent_session {
          Some(active) if active.agent_id == session.agent_id =>
            match state.agent {
              Some(agent) => return Some(agent)
              None => ()
            }
          _ => ()
        }
        match state.latest_agent_session {
          Some(latest) if latest.agent_id == session.agent_id =>
            match state.agent {
              Some(agent) => return Some(agent)
              None => ()
            }
          _ => ()
        }
      }
      None
    }
  }
}

///|
fn chat_session_bot_id(
  model : Model,
  detail : @contracts.ChatDetail,
  session : @contracts.AgentSession,
) -> String {
  match chat_session_agent(model, detail, session) {
    Some(agent) => agent.bot_id
    None => {
      let states = chat_participant_states(detail)
      for state in states {
        match state.agent {
          Some(agent) if agent.id == session.agent_id =>
            return state.participant.bot_id
          _ => ()
        }
        match state.active_agent_session {
          Some(active) if active.agent_id == session.agent_id ||
            active.id == session.id =>
            return state.participant.bot_id
          _ => ()
        }
        match state.latest_agent_session {
          Some(latest) if latest.agent_id == session.agent_id ||
            latest.id == session.id =>
            return state.participant.bot_id
          _ => ()
        }
      }
      if states.length() == 1 {
        states[0].participant.bot_id
      } else {
        ""
      }
    }
  }
}

///|
/// Optimistically fold a ChatSent / ChatStopped / ChatAgentSessionStarted
/// result into `participant_states` and recompute the legacy ChatDetail fields
/// with ADR-0024 §3 rules (legacy payloads keep `participant_states` omitted).
fn chat_detail_with_session_update(
  model : Model,
  detail : @contracts.ChatDetail,
  session : @contracts.AgentSession,
  target_bot_id : String,
  active : Bool,
  updated_at : String,
) -> @contracts.ChatDetail {
  let updated_chat = {
    ..detail.chat,
    updated_at,
  }
  let session_agent = chat_session_agent(model, detail, session)
  let states = chat_participant_states(detail)
  let updated_states : Array[@contracts.ChatParticipantState] = []
  let mut matched = false
  for state in states {
    let is_target = if target_bot_id != "" {
      state.participant.bot_id == target_bot_id
    } else {
      states.length() == 1
    }
    if !is_target {
      updated_states.push(state)
    } else {
      matched = true
      let active_session = if active && !chat_session_terminal(session.state) {
        Some(session)
      } else {
        None
      }
      let state_agent = match session_agent {
        Some(agent) => Some(agent)
        None => state.agent
      }
      updated_states.push(
        @contracts.ChatParticipantState::new(
          participant=state.participant,
          active_agent_session=active_session,
          latest_agent_session=Some(session),
          agent=state_agent,
        ),
      )
    }
  }
  if !matched {
    let active_session = if active && !chat_session_terminal(session.state) {
      Some(session)
    } else {
      None
    }
    let legacy_agent = match session_agent {
      Some(agent) => Some(agent)
      None => detail.agent
    }
    return @contracts.ChatDetail::new(
      chat=updated_chat,
      participants=detail.participants,
      active_agent_session=active_session,
      agent=legacy_agent,
      latest_agent_session=Some(session),
      participant_states=detail.participant_states,
    )
  }
  let mut active_count = 0
  let mut active_session : @contracts.AgentSession? = None
  let mut active_agent : @contracts.AgentRecord? = None
  for state in updated_states {
    match state.active_agent_session {
      Some(value) if !chat_session_terminal(value.state) => {
        active_count = active_count + 1
        active_session = Some(value)
        active_agent = state.agent
      }
      _ => ()
    }
  }
  let legacy_active = if active_count == 1 {
    active_session
  } else {
    None
  }
  let legacy_agent = if active_count == 1 {
    match active_agent {
      Some(agent) => Some(agent)
      None => session_agent
    }
  } else {
    match session_agent {
      Some(agent) => Some(agent)
      None => detail.agent
    }
  }
  @contracts.ChatDetail::new(
    chat=updated_chat,
    participants=detail.participants,
    active_agent_session=legacy_active,
    agent=legacy_agent,
    latest_agent_session=Some(session),
    participant_states=if detail.participant_states.is_empty() {
      []
    } else {
      updated_states
    },
  )
}

///|
/// Fold a live `chat.read` snapshot into the recipient's participant state so
/// the participant rail follows session state without waiting for chat.get.
fn chat_detail_with_recipient_read_state(
  detail : @contracts.ChatDetail,
  session_id : String,
  state : String,
  end_reason : String,
) -> @contracts.ChatDetail {
  if session_id == "" || state == "" {
    return detail
  }
  let updated_states : Array[@contracts.ChatParticipantState] = []
  for participant_state in chat_participant_states(detail) {
    let updated = match participant_state.active_agent_session {
      Some(active) if active.id == session_id =>
        if chat_session_terminal(state) {
          @contracts.ChatParticipantState::new(
            participant=participant_state.participant,
            active_agent_session=None,
            latest_agent_session=Some({
              ..active,
              state,
              end_reason,
            }),
            agent=participant_state.agent,
          )
        } else {
          @contracts.ChatParticipantState::new(
            participant=participant_state.participant,
            active_agent_session=Some({
              ..active,
              state,
              end_reason,
            }),
            latest_agent_session=match participant_state.latest_agent_session {
              Some(latest) if latest.id == session_id =>
                Some({
                  ..latest,
                  state,
                  end_reason,
                })
              _ => participant_state.latest_agent_session
            },
            agent=participant_state.agent,
          )
        }
      _ =>
        match participant_state.latest_agent_session {
          Some(latest) if latest.id == session_id =>
            @contracts.ChatParticipantState::new(
              participant=participant_state.participant,
              active_agent_session=participant_state.active_agent_session,
              latest_agent_session=Some({
                ..latest,
                state,
                end_reason,
              }),
              agent=participant_state.agent,
            )
          _ => participant_state
        }
    }
    updated_states.push(updated)
  }
  if detail.participant_states.is_empty() {
    return detail
  }
  let mut active_count = 0
  let mut active_session : @contracts.AgentSession? = None
  let mut active_agent : @contracts.AgentRecord? = None
  let mut latest_session : @contracts.AgentSession? = detail.latest_agent_session
  let mut latest_agent : @contracts.AgentRecord? = detail.agent
  for participant_state in updated_states {
    match participant_state.active_agent_session {
      Some(value) if !chat_session_terminal(value.state) => {
        active_count = active_count + 1
        active_session = Some(value)
        active_agent = participant_state.agent
      }
      _ => ()
    }
    match participant_state.latest_agent_session {
      Some(value) if value.id == session_id => {
        latest_session = Some(value)
        latest_agent = participant_state.agent
      }
      _ => ()
    }
  }
  @contracts.ChatDetail::new(
    chat=detail.chat,
    participants=detail.participants,
    active_agent_session=if active_count == 1 {
      active_session
    } else {
      None
    },
    agent=if active_count == 1 {
      active_agent
    } else {
      latest_agent
    },
    latest_agent_session=latest_session,
    participant_states=updated_states,
  )
}

///|
fn latest_chat_for_bot(
  records : Array[ChatProjection],
  bot_id : String,
) -> ChatProjection? {
  let mut best : ChatProjection? = None
  for record in records {
    if record.bot_id != bot_id {
      continue
    }
    let replace = match best {
      None => true
      Some(current) =>
        record.updated_at > current.updated_at ||
        (record.updated_at == current.updated_at && record.id < current.id)
    }
    if replace {
      best = Some(record)
    }
  }
  best
}

///|
fn bot_name(record : @contracts.BotRecord) -> String {
  if record.name.trim() == "" {
    "Unnamed bot"
  } else {
    record.name
  }
}

///|
/// One line on what a Bot is for: the specialty of its first active Agent,
/// which the Create-Bot wizard fills from the purpose the owner wrote. Known
/// only for the Bot whose Agent list is loaded; empty otherwise.
fn bot_purpose_for(
  model : Model,
  record : @contracts.BotRecord,
) -> String {
  if model.bot_agents_bot != record.id {
    return ""
  }
  for agent in model.bot_agents {
    let retired = agent.state != "" &&
      agent.state != @contracts.AGENT_LIFECYCLE_ACTIVE
    if !retired && agent.specialty.trim() != "" {
      return agent.specialty.trim().to_owned()
    }
  }
  ""
}

///|
fn bot_identity_for(
  model : Model,
  record : @contracts.BotRecord,
) -> BotIdentity {
  // The home folder is plumbing the owner does not need in a summary
  // (`docs/product-direction.md` §8, decision 4); the workspace of a Chat
  // still shows where its files are.
  let purpose = bot_purpose_for(model, record)
  let summary = tr(model.lang, "Bot identity", "Bot 身份") +
    (if record.state == "" { "" } else { " · " + record.state }) +
    (if purpose == "" { "" } else { " · " + purpose })
  {
    id: record.id,
    name: bot_name(record),
    status: record.state,
    summary,
    is_fallback: false,
  }
}

///|
fn session_bot_identity(
  model : Model,
  record : @contracts.AgentSessionRecord,
) -> BotIdentity {
  let name = if record.agent_name.trim() == "" {
    tr(model.lang, "Default agent", "默认智能体")
  } else {
    record.agent_name
  }
  let summary = (if record.workspace_id == "" {
      tr(model.lang, "Current agent session", "当前智能体会话")
    } else {
      workspace_context_name(model, record.workspace_id)
    }) +
    (if record.mode == "" { "" } else { " · " + record.mode })
  {
    id: record.agent_id,
    name,
    status: model.agent.state_text,
    summary,
    is_fallback: true,
  }
}

///|
fn chat_identity_for(model : Model, record : ChatProjection) -> ChatIdentity {
  {
    id: record.id,
    bot_id: record.bot_id,
    title: if record.title.trim() == "" {
      tr(model.lang, "Untitled chat", "未命名对话")
    } else {
      record.title
    },
    status: record.state,
    updated_at: record.updated_at,
    agent_session_id: record.agent_session_id,
    is_fallback: false,
    project_id: record.project_id,
    agent_name: record.agent_name,
    agent_state: record.agent_state,
    software_id: record.software_id,
  }
}

///|
/// Resolve the Chat the workroom is showing. A selected Chat projection wins;
/// with none loaded, the current Agent session is the one honest active Chat.
pub fn active_chat_identity(model : Model) -> ChatIdentity? {
  if model.composing_new_chat {
    return None
  }
  if model.selected_chat != "" {
    match chat_by_id(model.chats, model.selected_chat) {
      Some(record) => return Some(chat_identity_for(model, record))
      None => ()
    }
  }
  match model.agent.session {
    Some(record) =>
      Some({
        id: record.id,
        bot_id: if model.selected_bot == "" {
          record.agent_id
        } else {
          model.selected_bot
        },
        title: tr(model.lang, "Current session", "当前会话"),
        status: if model.agent.state_text == "" {
          record.state
        } else {
          model.agent.state_text
        },
        updated_at: session_recency(record),
        agent_session_id: record.id,
        is_fallback: true,
        project_id: "",
        agent_name: record.agent_name,
        agent_state: record.state,
        software_id: "",
      })
    None => None
  }
}

///|
/// Resolve the active Bot identity. Loaded Bot projections win; before P0.3
/// data exists, the current Agent session supplies one truthful fallback row.
pub fn active_bot_identity(model : Model) -> BotIdentity {
  if model.selected_bot != "" {
    match bot_by_id(model.bots, model.selected_bot) {
      Some(record) => return bot_identity_for(model, record)
      None => ()
    }
  }
  match active_chat_identity(model) {
    Some(chat) =>
      if chat.bot_id != "" {
        match bot_by_id(model.bots, chat.bot_id) {
          Some(record) => return bot_identity_for(model, record)
          None => ()
        }
      }
    None => ()
  }
  match model.bots {
    [record, ..] => return bot_identity_for(model, record)
    [] => ()
  }
  match model.agent.session {
    Some(record) => session_bot_identity(model, record)
    None =>
      {
        id: "",
        name: tr(model.lang, "MoNexus", "MoNexus"),
        status: tr(model.lang, "waiting", "等待中"),
        summary: tr(
          model.lang,
          "No Bot projection loaded",
          "尚未加载 Bot 投影",
        ),
        is_fallback: true,
      }
  }
}

///|
pub fn workspace_context_name(model : Model, workspace_id : String) -> String {
  if workspace_id == "" {
    return ""
  }
  match workspace_by_id(model.project.workspaces, workspace_id) {
    Some(record) => workspace_display_name(record)
    None => tr(model.lang, "Workspace not open", "工作区未打开")
  }
}

///|
pub fn chat_uses_current_session(model : Model, chat : ChatIdentity) -> Bool {
  match model.agent.session {
    Some(record) =>
      chat.is_fallback ||
      chat.agent_session_id == record.id ||
      chat.id == record.id
    None => false
  }
}

///|
fn compact_time(value : String) -> String {
  if value == "" {
    return ""
  }
  let spaced = value.replace(old="T", new=" ")
  let stamp = if spaced.has_suffix("Z") {
    spaced[:spaced.length() - 1].to_owned()
  } else {
    spaced
  }
  if stamp.length() >= 16 {
    stamp[:16].to_owned()
  } else {
    stamp
  }
}

///|
fn short_metadata_id(value : String) -> String {
  if value.length() <= 10 {
    value
  } else {
    "…" + value[value.length() - 8:].to_owned()
  }
}

///|
/// Pure update: returns the next model plus the commands the command worker
/// should run. `update` below is the model-only view used by tests.
///|
/// Submit a Review action through the existing `review` Decision. A Review is
/// a projection, so the UI never flips Task/Team state locally; it waits for
/// `decision.respond` and refreshes the cockpit.
fn team_review_decision_update(
  model : Model,
  option_id : String,
  require_text : Bool,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  let review = match model.team.review {
    Some(value) => value
    None => {
      return (
        {
          ..model,
          team: {
            ..model.team,
            action_error: tr(
              model.lang,
              "Open the Review packet first.",
              "请先打开审阅清单。",
            ),
          },
        },
        none,
      )
    }
  }
  let text = model.team.action_text.trim().to_owned()
  if review.review_decision_id == "" {
    return (
      {
        ..model,
        team: {
          ..model.team,
          action_error: tr(
            model.lang,
            "Request Review before deciding.",
            "请先发起审阅，再提交结论。",
          ),
        },
      },
      none,
    )
  }
  if require_text && text == "" {
    return (
      {
        ..model,
        team: {
          ..model.team,
          action_error: tr(
            model.lang,
            "Add a short note before submitting.",
            "提交前请填写简短说明。",
          ),
        },
      },
      none,
    )
  }
  (
    {
      ..model,
      team: {
        ..model.team,
        action_notice: tr(
          model.lang,
          "Submitting Review decision...",
          "正在提交审阅结论...",
        ),
        action_error: "",
      },
    },
    [
      TeamDecision(
        review.team_id,
        review.plan_id,
        review.review_decision_id,
        option_id,
        text,
      ),
    ],
  )
}

///|
///|
/// The surface a Decision detail sheet is drawn over. Any navigation or
/// selection that changes this key closes the sheet, so a sheet can never
/// outlive the page, Chat, Bot, Team cockpit or Task it was opened from.
fn navigation_surface_key(model : Model) -> String {
  let team_tab = match model.team.tab {
    TeamPlan => "plan"
    TeamWorkReview => "work"
  }
  let team_view = match model.team.view {
    TeamBoard => "board"
    TeamDag => "dag"
  }
  model.page.label() +
  "\n" +
  model.selected_chat +
  "\n" +
  model.selected_bot +
  "\n" +
  (if model.composing_new_chat { "new" } else { "open" }) +
  "\n" +
  model.team.selected +
  "\n" +
  team_tab +
  "\n" +
  team_view +
  "\n" +
  model.team.selected_task +
  "\n" +
  (if model.team.review_open { "review" } else { "" }) +
  "\n" +
  model.project.selected_project +
  "\n" +
  model.manage_tab.label() +
  "\n" +
  model.task.selected_task +
  "\n" +
  model.desk.task_id
}

///|
pub fn update_full(model : Model, msg : Msg) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  let surface_before = navigation_surface_key(model)
  let (next, commands) = match msg {
    // The Create-Bot wizard reduces its own messages in bot_setup.mbt; its
    // progress through host results is advanced after this match.
    BotSetupOpen |
    BotSetupClose |
    BotSetupTemplate(_) |
    BotSetupBack |
    BotSetupNext |
    BotSetupName(_) |
    BotSetupPurpose(_) |
    BotSetupFirstJob(_) |
    BotSetupAdvanced(_) |
    BotSetupSoftware(_) |
    BotSetupCommand(_) |
    BotSetupArgs(_) |
    BotSetupStart |
    BotSetupRetry |
    BotSetupAgentsPage => bot_setup_update(model, msg)
    SelectPage(page) => {
      let bot_target = if page == BotDetail && model.selected_bot == "" {
        active_bot_identity(model).id
      } else {
        model.selected_bot
      }
      let bot_projected = page == BotDetail &&
        bot_projection_exists(model, bot_target)
      let bot_outputs = if page == BotDetail {
        if bot_projected {
          bot_outputs_begin(model, bot_target)
        } else {
          bot_outputs_without_host(bot_target)
        }
      } else {
        model.bot_outputs
      }
      let bot_memory = if page == BotDetail {
        if bot_projected {
          bot_memory_begin(model, bot_target)
        } else {
          bot_memory_without_host(bot_target)
        }
      } else {
        model.bot_memory
      }
      (
        {
          ..model,
          page,
          selected_bot: bot_target,
          bot_outputs,
          bot_memory,
          desk: if page == Workroom { model.desk } else { DeskState::new() },
          route_target: match page {
            Workroom =>
              if model.selected_chat != "" && !model.composing_new_chat {
                RouteChat(model.selected_chat)
              } else {
                RouteWorkroom
              }
            BotDetail => RouteBot(bot_target)
            Manage => RouteProjects(model.project.selected_project)
            _ => RouteWorkroom
          },
          inbox: { ..model.inbox, open_decision: "" },
          hover_row: "",
          scroll_epoch: model.scroll_epoch + 1,
        },
        match page {
          Today =>
            [
              DecisionList(""),
              BotList,
              ChatList("", ""),
              TaskRefresh(model.task.event_seq),
              RecentOutputs,
            ]
          Automations => [TriggerList, ProjectCatalog, ProjectList]
          Teams => {
            let commands : Array[MachineCommand] = [
              TeamList,
              BotList,
              ProjectList,
              ProjectCatalog,
            ]
            if model.team.selected != "" {
              commands.push(TeamCockpit(model.team.selected))
            }
            commands.push(TaskRefresh(model.task.event_seq))
            commands
          }
          Workroom =>
            [
              AgentList,
              BotList,
              ChatList("", ""),
              ProjectList,
              ProjectCatalog,
              RefreshMachines,
              TaskRefresh(model.task.event_seq),
              DecisionList(""),
              TeamList,
            ]
          BotDetail => {
            let commands : Array[MachineCommand] = [
              AgentList,
              BotList,
              ChatList("", ""),
              ProjectList,
              ProjectCatalog,
              RefreshMachines,
              TaskRefresh(model.task.event_seq),
              TeamList,
              TriggerList,
            ]
            if bot_projected {
              commands.push(BotRecentOutputs(bot_target))
              commands.push(BotMemoryRead(bot_target))
            }
            commands
          }
          Inbox => [DecisionList(""), TeamList]
          Tasks =>
            [
              TaskRefresh(model.task.event_seq),
              TeamList,
              ProjectList,
              RefreshMachines,
            ]
          Manage =>
            match model.manage_tab {
              ManageProjects =>
                [
                  ProjectList,
                  ProjectCatalog,
                  BotList,
                  ChatList("", ""),
                  RefreshMachines,
                ]
              ManageBots => [BotList, ChatList("", "")]
              ManageMachines => [RefreshMachines]
            }
          _ => none
        },
      )
    }
    SelectManageTab(tab) =>
      (
        {
          ..model,
          page: Manage,
          manage_tab: tab,
          route_target: match tab {
            ManageProjects => RouteProjects(model.project.selected_project)
            ManageMachines => RouteWorkroom
            ManageBots => RouteWorkroom
          },
          hover_row: "",
          scroll_epoch: model.scroll_epoch + 1,
        },
        match tab {
          ManageProjects =>
            [
              ProjectList,
              ProjectCatalog,
              BotList,
              ChatList("", ""),
              RefreshMachines,
            ]
          ManageBots => [BotList, ChatList("", "")]
          ManageMachines => [RefreshMachines]
        },
      )
    SelectBot(bot_id) => {
      let latest = latest_chat_for_bot(model.chats, bot_id)
      match latest {
        Some(chat) =>
          update_full(
            { ..model, selected_bot: bot_id, hover_row: "", },
            SelectChat(chat.id),
          )
        None => {
          let commands = [
            AgentList,
            BotList,
            ChatList("", ""),
            ProjectList,
            ProjectCatalog,
            ProjectMembershipList,
            RefreshMachines,
            TaskRefresh(model.task.event_seq),
            TeamList,
          ]
          let projected = bot_projection_exists(model, bot_id)
          if projected {
            commands.push(BotAgentList(bot_id))
            commands.push(TriggerList)
            commands.push(BotRecentOutputs(bot_id))
            commands.push(BotMemoryRead(bot_id))
          }
          let bot_outputs = if projected {
            bot_outputs_begin(model, bot_id)
          } else {
            bot_outputs_without_host(bot_id)
          }
          let bot_memory = if projected {
            bot_memory_begin(model, bot_id)
          } else {
            bot_memory_without_host(bot_id)
          }
          (
            {
              ..model,
              page: BotDetail,
              bot_tab: BotHome,
              selected_bot: bot_id,
              bot_outputs,
              bot_memory,
              composing_new_chat: false,
              route_target: RouteBot(bot_id),
              hover_row: "",
              scroll_epoch: model.scroll_epoch + 1,
            },
            commands,
          )
        }
      }
    }
    OpenBotDetail(bot_id) => open_bot_page(model, bot_id, BotHome)
    OpenBotAgents(bot_id) => open_bot_page(model, bot_id, BotAgents)
    SelectComposerBot(bot_id) =>
      if chat_agent_switching(model) {
        (
          {
            ..model,
            composer_bot_picker_open: false,
          },
          none,
        )
      } else {
        (
          {
            ..model,
            selected_bot: bot_id,
            composer_bot_picker_open: false,
            // A new Bot owns a different Agent catalog; never start the old
            // Bot's Agent on this Chat.
            chat_agent_choice: if bot_id == model.selected_bot {
              model.chat_agent_choice
            } else {
              ""
            },
          },
          bot_agent_list_commands(model, bot_id),
        )
      }
    SelectChatRecipient(bot_id) => {
      if chat_agent_switching(model) || model.selected_chat == "" {
        (
          {
            ..model,
            composer_bot_picker_open: false,
          },
          none,
        )
      } else {
        match chat_detail_by_id(model.chat_details, model.selected_chat) {
          Some(detail) => {
            let active = chat_active_participant_states(detail)
            let mut allowed = false
            for state in active {
              if state.participant.bot_id == bot_id {
                allowed = true
              }
            }
            if !allowed {
              (
                {
                  ..model,
                  composer_bot_picker_open: false,
                  chat_error: tr(
                    model.lang,
                    "This Bot is not an active participant in the Chat.",
                    "此 Bot 不是该对话的活跃参与者。",
                  ),
                },
                none,
              )
            } else {
              let state = participant_state_for_bot(detail, bot_id)
              let host_state = match state {
                Some(value) => participant_state_state(value)
                None => ""
              }
              let host_end_reason = match state {
                Some(value) => participant_state_end_reason(value)
                None => ""
              }
              let workspace_id = match state {
                Some(value) =>
                  participant_state_workspace_id(model, value)
                None => chat_default_workspace_id(model)
              }
              let worktree_id = match state {
                Some(value) => participant_state_worktree_id(value)
                None => ""
              }
              let session_id = match state {
                Some(value) => participant_state_session_id(value)
                None => ""
              }
              let old_recipient = selected_chat_recipient_bot(model)
              let commands : Array[MachineCommand] = []
              if bot_projection_exists(model, bot_id) {
                commands.push(BotAgentList(bot_id))
              }
              if session_id != "" {
                commands.push(ChatRead(model.selected_chat, session_id, 0L, false))
              }
              if workspace_id != "" {
                commands.push(ProjectListWorktrees(workspace_id))
                commands.push(ChatGitStatus(workspace_id, worktree_id))
                commands.push(ChatGitDiff(workspace_id, "", worktree_id))
              }
              (
                {
                  ..model,
                  selected_bot: bot_id,
                  chat_recipient_bot: bot_id,
                  composer_bot_picker_open: false,
                  composer_agent_picker_open: false,
                  // The chosen Agent belongs to the previous recipient Bot;
                  // never launch it for a different participant.
                  chat_agent_choice: if bot_id == old_recipient {
                    model.chat_agent_choice
                  } else {
                    ""
                  },
                  chat_session_state: host_state,
                  chat_session_end_reason: host_end_reason,
                  chat_workspace_id: workspace_id,
                  chat_worktree_id: worktree_id,
                  chat_git_status_text: "",
                  chat_git_diff_text: "",
                  chat_git_status_loading: workspace_id != "",
                  chat_git_diff_loading: workspace_id != "",
                  chat_git_review_workspace: workspace_id,
                  chat_git_review_worktree: worktree_id,
                  chat_read_cursor: 0L,
                  chat_live_text: "",
                  chat_live_thinking: "",
                  chat_live_answer: "",
                  chat_thinking_open: false,
                  chat_thinking_phase: "done",
                  chat_reveal_key: "",
                  chat_reveal_count: 0,
                  chat_thinking_reveal_count: 0,
                  chat_pending_decision: "",
                  chat_pending_prompt: "",
                  chat_error: "",
                  chat_notice: "",
                  chat_focus_session: "",
                  agent: {
                    ..model.agent,
                    workspace_id,
                    state_text: host_state,
                    stop_reason: "",
                  },
                },
                commands,
              )
            }
          }
          None =>
            (
              {
                ..model,
                composer_bot_picker_open: false,
                chat_error: tr(
                  model.lang,
                  "Chat details are not loaded yet.",
                  "对话详情尚未加载。",
                ),
              },
              none,
            )
        }
      }
    }
    ComposerBotPicker(open) =>
      (
        {
          ..model,
          composer_bot_picker_open: if open && chat_agent_switching(model) {
            false
          } else {
            open
          },
        },
        none,
      )
    ComposerAgent(agent_id) => {
      let selected_chat = model.selected_chat
      let bound = if selected_chat == "" {
        ""
      } else {
        chat_agent_id_for(model, selected_chat)
      }
      let switching_to_other = bound != "" && bound != agent_id
      let chat_exists = selected_chat != "" &&
        chat_by_id(model.chats, selected_chat) is Some(_)
      let live_switchable = model.chat_session_state ==
        @contracts.AGENT_SESSION_STATE_ACTIVE ||
        model.chat_session_state ==
        @contracts.AGENT_SESSION_STATE_WAITING
      if chat_switch_in_flight(model) && switching_to_other && chat_exists {
        (
          {
            ..model,
            composer_agent_picker_open: false,
            chat_notice: if chat_agent_switching(model) {
              model.chat_notice
            } else {
              tr(
                model.lang,
                "Another Agent switch is already in progress.",
                "已有另一项智能体切换正在进行。",
              )
            },
          },
          none,
        )
      } else if switching_to_other && chat_exists && live_switchable {
        let recipient_bot = selected_chat_recipient_bot(model)
        match agent_record_by_id(model.bot_agents, agent_id) {
          Some(target) =>
            if recipient_bot != "" && target.bot_id != "" &&
              target.bot_id != recipient_bot {
              (
                {
                  ..model,
                  composer_agent_picker_open: false,
                  chat_error: tr(
                    model.lang,
                    "This Agent belongs to another Bot and cannot run in the selected recipient's session.",
                    "此智能体属于其他 Bot，不能在当前收件人的会话中运行。",
                  ),
                },
                none,
              )
            } else if model.chat_workspace_id == "" {
              (
                {
                  ..model,
                  composer_agent_picker_open: false,
                  chat_error: tr(
                    model.lang,
                    "Choose an open workspace before switching this Agent session.",
                    "切换此智能体会话前请选择已打开的工作区。",
                  ),
                },
                none,
              )
            } else {
              let target_name = if target.name != "" {
                target.name
              } else {
                target.id
              }
              (
                {
                  ..model,
                  chat_agent_choice: "",
                  composer_agent_picker_open: false,
                  chat_agent_switching_chat: selected_chat,
                  chat_agent_switching_agent: agent_id,
                  chat_error: "",
                  chat_notice: tr(
                    model.lang,
                    "Switching Agent to " + target_name + "...",
                    "正在切换到智能体 " + target_name + "...",
                  ),
                },
                [
                  ChatAgentSwitch(
                    selected_chat,
                    agent_id,
                    model.chat_workspace_id,
                    model.chat_worktree_id,
                  ),
                ],
              )
            }
          None => ({ ..model, composer_agent_picker_open: false, }, none)
        }
      } else if switching_to_other &&
        chat_exists &&
        chat_session_active(model.chat_session_state) {
        // STARTING or ENDING cannot be handed off mid-transition. Keep the
        // bound Agent and tell the owner to wait for the state to settle.
        (
          {
            ..model,
            composer_agent_picker_open: false,
            chat_error: "",
            chat_notice: tr(
              model.lang,
              "Wait for the current Agent session transition to finish before switching.",
              "请等待当前智能体会话的状态变化完成后再切换。",
            ),
          },
          none,
        )
      } else {
        let recipient_bot = if chat_exists {
          selected_chat_recipient_bot(model)
        } else {
          ""
        }
        let target = agent_record_by_id(model.bot_agents, agent_id)
        let wrong_bot = match target {
          Some(record) =>
            recipient_bot != "" && record.bot_id != "" &&
            record.bot_id != recipient_bot
          None => recipient_bot != "" && model.bot_agents_loaded
        }
        if wrong_bot {
          (
            {
              ..model,
              composer_agent_picker_open: false,
              chat_error: if target is Some(_) {
                tr(
                  model.lang,
                  "This Agent belongs to another Bot and cannot run in the selected recipient's session.",
                  "此智能体属于其他 Bot，不能在当前收件人的会话中运行。",
                )
              } else {
                tr(
                  model.lang,
                  "This Agent is not available for the selected recipient Bot.",
                  "所选接收 Bot 没有这个智能体。",
                )
              },
            },
            none,
          )
        } else {
          (
            {
              ..model,
              chat_agent_choice: agent_id,
              composer_agent_picker_open: false,
              chat_error: "",
              chat_notice: if switching_to_other {
                tr(
                  model.lang,
                  "Agent chosen for the next session. Start it to run this Agent.",
                  "已为下一个会话选择智能体。启动会话即可运行。",
                )
              } else {
                model.chat_notice
              },
            },
            none,
          )
        }
      }
    }
    ComposerAgentPicker(open) =>
      (
        {
          ..model,
          composer_agent_picker_open: if open && chat_agent_switching(model) {
            false
          } else {
            open
          },
        },
        none,
      )
    SelectChat(chat_id) =>
      match chat_by_id(model.chats, chat_id) {
        Some(chat) => {
          let detail = chat_detail_by_id(model.chat_details, chat.id)
          let recipient = match detail {
            Some(value) =>
              detail_recipient_bot(
                value,
                if model.selected_chat == chat.id {
                  model.chat_recipient_bot
                } else {
                  ""
                },
                if model.selected_chat == chat.id || chat.bot_id == "" {
                  model.selected_bot
                } else {
                  ""
                },
              )
            None =>
              if chat.bot_id != "" {
                chat.bot_id
              } else if model.selected_chat == chat.id {
                model.chat_recipient_bot
              } else {
                model.selected_bot
              }
          }
          let recipient_state = match detail {
            Some(value) => participant_state_for_bot(value, recipient)
            None => None
          }
          let session = match recipient_state {
            Some(value) => value.active_agent_session
            None =>
              match detail {
                Some(value) => value.active_agent_session
                None => None
              }
          }
          let session_id = match recipient_state {
            Some(value) => participant_state_session_id(value)
            None =>
              match detail {
                Some(value) =>
                  if detail_session_id(value) != "" {
                    detail_session_id(value)
                  } else {
                    chat.agent_session_id
                  }
                None => chat.agent_session_id
              }
          }
          let workspace_id = match session {
            Some(record) =>
              if record.workspace_id == "" {
                chat_default_workspace_id(model)
              } else {
                record.workspace_id
              }
            None =>
              match recipient_state {
                Some(value) =>
                  match value.latest_agent_session {
                    Some(record) =>
                      if record.workspace_id == "" {
                        chat_default_workspace_id(model)
                      } else {
                        record.workspace_id
                      }
                    None => chat_default_workspace_id(model)
                  }
                None => chat_default_workspace_id(model)
              }
          }
          let worktree_id = match session {
            Some(record) => record.worktree_id
            None => ""
          }
          let host_state = match recipient_state {
            Some(value) => participant_state_state(value)
            None =>
              match detail {
                Some(value) =>
                  if detail_session_state(value) != "" {
                    detail_session_state(value)
                  } else if session_id == "" {
                    chat.state
                  } else {
                    chat.agent_state
                  }
                None =>
                  if session_id == "" {
                    chat.state
                  } else {
                    chat.agent_state
                  }
              }
          }
          let host_end_reason = match recipient_state {
            Some(value) => participant_state_end_reason(value)
            None =>
              match detail {
                Some(value) => detail_session_end_reason(value)
                None => ""
              }
          }
          let agent = {
            ..model.agent,
            workspace_id,
            transcript: "",
            cursor: 0L,
            pending_decision: "",
            state_text: host_state,
            stop_reason: "",
          }
          (
            {
              ..model,
              page: Workroom,
              inbox: {
                ..model.inbox,
                open_decision: "",
                target_bot: "",
                target_picker_open: false,
              },
              selected_bot: if recipient != "" { recipient } else { chat.bot_id },
              chat_recipient_bot: recipient,
              selected_chat: chat.id,
              composing_new_chat: false,
              agent,
              chat_messages: [],
              chat_messages_chat: chat.id,
              chat_messages_after: "",
              chat_messages_loaded: false,
              chat_history_exhausted: false,
              chat_read_cursor: 0L,
              chat_live_text: "",
              chat_live_thinking: "",
              chat_live_answer: "",
              chat_thinking_open: false,
              chat_thinking_phase: "done",
              chat_reveal_key: "",
              chat_reveal_count: 0,
              chat_thinking_reveal_count: 0,
              chat_follow_latest: false,
              chat_scroll_offset: 0.0,
              chat_session_state: host_state,
              chat_session_end_reason: host_end_reason,
              chat_pending_decision: chat.pending_decision,
              chat_workspace_id: workspace_id,
              chat_worktree_id: worktree_id,
              chat_git_status_text: "",
              chat_git_diff_text: "",
              chat_git_status_loading: false,
              chat_git_diff_loading: false,
              chat_git_review_workspace: "",
              chat_git_review_worktree: "",
              chat_messages_in_flight: false,
              chat_loading_older: false,
              chat_prepend_settle: false,
              chat_prepend_base_height: 0.0,
              chat_prepend_base_offset: 0.0,
              chat_scroll_settle: false,
              chat_get_chat: chat.id,
              chat_error: "",
              chat_notice: "",
              chat_pending_prompt: "",
              chat_focus_session: "",
              chat_agent_choice: "",
              composer_agent_picker_open: false,
              route_target: RouteChat(chat.id),
              route_note: "",
              // The desk belongs to one Task; picking another Chat leaves it.
              desk: if desk_is_open(model) {
                match desk_task_of(model) {
                  Some(task) =>
                    if task.chat_id == chat.id {
                      model.desk
                    } else {
                      DeskState::new()
                    }
                  None => DeskState::new()
                }
              } else {
                model.desk
              },
              hover_row: "",
              scroll_epoch: model.scroll_epoch + 1,
            },
            // `ChatOpened` owns the one initial messages/read load after
            // `chat.get` returns the authoritative participants and session.
            [ChatGet(chat.id)],
          )
        }
        None =>
          (
            {
              ..model,
              inbox: { ..model.inbox, open_decision: "" },
              chat_error: tr(
                model.lang,
                "Chat is not in the loaded projection",
                "对话不在已加载的投影中",
              ),
            },
            none,
          )
      }
    OpenChatBoundary(chat_id, session_id) => {
      let (selected, commands) = update_full(model, SelectChat(chat_id))
      (
        {
          ..selected,
          chat_focus_session: if selected.selected_chat == chat_id {
            session_id
          } else {
            ""
          },
        },
        commands,
      )
    }
    ClearChatFocus =>
      (
        {
          ..model,
          chat_focus_session: "",
        },
        none,
      )
    NewChat => {
      let project_id = if model.page == Manage {
        model.project.selected_project
      } else if model.bot_project_filter == PROJECT_FILTER_NONE {
        ""
      } else {
        model.bot_project_filter
      }
      let member_bots = if project_id == "" {
        model.bots.copy()
      } else {
        bots_in_project(model, project_id)
      }
      let preferred = if model.selected_bot != "" &&
        bot_by_id(model.bots, model.selected_bot) is Some(_) {
        model.selected_bot
      } else {
        match model.bots {
          [record, ..] => record.id
          [] => ""
        }
      }
      let bot_id = if project_id == "" {
        preferred
      } else if bot_by_id(member_bots, preferred) is Some(_) {
        preferred
      } else {
        match member_bots {
          [record, ..] => record.id
          [] => ""
        }
      }
      let workspace_id = match model.project.workspace {
        Some(record) => record.id
        None =>
          match model.project.workspaces {
            [record, ..] => record.id
            [] => model.agent.workspace_id
          }
      }
      let agent_id = if bot_id != "" && bot_agents_loaded_for(model, bot_id) {
        sole_selectable_agent_id(model.bot_agents)
      } else {
        ""
      }
      let draft = {
        title: "",
        bot_id,
        project_id,
        workspace_id,
        worktree_id: "",
        create_worktree: false,
        agent_id,
        bot_picker_open: false,
        project_picker_open: false,
        workspace_picker_open: false,
        worktree_picker_open: false,
        agent_picker_open: false,
        message: if project_id != "" && member_bots.is_empty() {
          if !model.project_memberships_loaded {
            tr(
              model.lang,
              "Loading Project membership from the host...",
              "正在从主机加载项目成员...",
            )
          } else {
            tr(
              model.lang,
              "This Project has no Bot members yet. Add a Bot from the Project page, then choose it here.",
              "此项目尚无 Bot 成员。请先在项目页添加 Bot，再在此选择。",
            )
          }
        } else {
          ""
        },
        busy: false,
      }
      (
        {
          ..model,
          page: Workroom,
          selected_chat: "",
          selected_bot: bot_id,
          composer_bot_picker_open: false,
          composing_new_chat: true,
          chat_draft: draft,
          chat_messages: [],
          chat_messages_chat: "",
          chat_messages_after: "",
          chat_messages_loaded: false,
          chat_history_exhausted: false,
          chat_read_cursor: 0L,
          chat_live_text: "",
          chat_live_thinking: "",
          chat_live_answer: "",
          chat_thinking_open: false,
          chat_thinking_phase: "done",
          chat_reveal_key: "",
          chat_reveal_count: 0,
          chat_thinking_reveal_count: 0,
          chat_follow_latest: false,
          chat_scroll_offset: 0.0,
          chat_session_state: "",
          chat_pending_decision: "",
          chat_workspace_id: workspace_id,
          chat_worktree_id: "",
          chat_git_status_text: "",
          chat_git_diff_text: "",
          chat_git_status_loading: false,
          chat_git_diff_loading: false,
          chat_git_review_workspace: workspace_id,
          chat_git_review_worktree: "",
          chat_error: "",
          chat_notice: "",
          chat_messages_in_flight: false,
          chat_loading_older: false,
          chat_prepend_settle: false,
          chat_prepend_base_height: 0.0,
          chat_prepend_base_offset: 0.0,
          chat_scroll_settle: false,
          chat_get_chat: "",
          bot_comment_note: "",
          desk: DeskState::new(),
          route_target: RouteWorkroom,
          route_note: "",
          scroll_epoch: model.scroll_epoch + 1,
        },
        {
          let commands : Array[MachineCommand] = []
          if !model.bots_loaded {
            commands.push(BotList)
          }
          if !model.chats_loaded {
            commands.push(ChatList("", ""))
          }
          if !model.project.projects_loaded {
            commands.push(ProjectCatalog)
          }
          if !model.project_memberships_loaded {
            commands.push(ProjectMembershipList)
          }
          if !model.project.workspaces_loaded {
            commands.push(ProjectList)
          }
          if bot_projection_exists(model, bot_id) {
            commands.push(BotAgentList(bot_id))
          }
          if workspace_id != "" {
            commands.push(ProjectListWorktrees(workspace_id))
          }
          commands
        },
      )
    }
    CancelNewChat =>
      (
        {
          ..model,
          composing_new_chat: false,
          page: Workroom,
          chat_draft: { ..model.chat_draft, busy: false, message: "", },
          chat_get_chat: "",
          chat_messages_in_flight: false,
          chat_loading_older: false,
          chat_prepend_settle: false,
          chat_prepend_base_height: 0.0,
          chat_prepend_base_offset: 0.0,
          chat_scroll_settle: false,
          route_target: if model.selected_chat == "" {
            RouteWorkroom
          } else {
            RouteChat(model.selected_chat)
          },
          scroll_epoch: model.scroll_epoch + 1,
        },
        none,
      )
    SelectBotTab(tab) => {
      let target_bot = if model.selected_bot == "" {
        active_bot_identity(model).id
      } else {
        model.selected_bot
      }
      let projected = bot_projection_exists(model, target_bot)
      let commands : Array[MachineCommand] = match tab {
        BotAgents => bot_agent_list_commands(model, target_bot)
        BotChats => [ChatList("", "")]
        _ => none
      }
      let memory_tab = tab == BotHome || tab == BotMemory
      if tab == BotHome && projected {
        commands.push(BotRecentOutputs(target_bot))
      }
      if memory_tab && projected {
        commands.push(BotMemoryRead(target_bot))
      }
      let bot_outputs = if tab == BotHome {
        if projected {
          bot_outputs_begin(model, target_bot)
        } else {
          bot_outputs_without_host(target_bot)
        }
      } else {
        model.bot_outputs
      }
      let bot_memory = if memory_tab {
        if projected {
          bot_memory_begin(model, target_bot)
        } else {
          bot_memory_without_host(target_bot)
        }
      } else {
        model.bot_memory
      }
      (
        {
          ..model,
          page: BotDetail,
          bot_tab: tab,
          selected_bot: target_bot,
          bot_outputs,
          bot_memory,
          bot_agent_manage: false,
          route_target: RouteBot(target_bot),
          scroll_epoch: model.scroll_epoch + 1,
        },
        commands,
      )
    }
    ToggleBotWorkItem(task_id) =>
      (
        {
          ..model,
          bot_work_open: if model.bot_work_open == task_id {
            ""
          } else {
            task_id
          },
        },
        none,
      )
    OpenBotWorkItem(task_id) => ({ ..model, bot_work_open: task_id, }, none)
    CloseBotWorkItem => ({ ..model, bot_work_open: "", }, none)
    ToggleBotShowAll => ({ ..model, bot_show_all: !model.bot_show_all, }, none)
    SetBotAgentManage(open) => ({ ..model, bot_agent_manage: open, }, none)
    BotCommentDraft(value) =>
      ({ ..model, bot_comment: value, bot_comment_note: "", }, none)
    BotCommentSave =>
      if model.bot_comment.trim() == "" {
        (
          {
            ..model,
            bot_comment_note: tr(
              model.lang,
              "Write a comment first.",
              "请先输入评论。",
            ),
          },
          none,
        )
      } else if model.bot_comment.to_array().length() > 50 {
        (
          {
            ..model,
            bot_comment_note: tr(
              model.lang,
              "Comments are limited to 50 characters.",
              "评论最多 50 个字符。",
            ),
          },
          none,
        )
      } else {
        (
          {
            ..model,
            bot_comment: "",
            bot_comment_note: tr(
              model.lang,
              "Comment kept in this window only; host comment persistence is not available yet.",
              "评论仅保留在当前窗口；主机评论持久化尚未提供。",
            ),
          },
          none,
        )
      }
    BotsLoaded(records) => {
      let bots : Array[@contracts.BotRecord] = []
      for record in records {
        bots.push(record)
      }
      let route_bot = match model.route_target {
        RouteBot(id) => id
        _ => ""
      }
      let mut selected_bot = model.selected_bot
      if route_bot != "" && bot_by_id(bots, route_bot) is Some(_) {
        selected_bot = route_bot
      } else if selected_bot == "" || bot_by_id(bots, selected_bot) is None {
        selected_bot = if bots.is_empty() { "" } else { bots[0].id }
      }
      let mut page = model.page
      let mut bot_tab = model.bot_tab
      let mut route_target = model.route_target
      let mut route_note = model.route_note
      match model.route_target {
        RouteBot(id) =>
          if bot_by_id(bots, id) is Some(_) {
            page = BotDetail
            // A Bot.list refresh must not bounce the user out of the tab they
            // are reading. Only route changes reset the tab to Home.
            if !(model.page == BotDetail && model.selected_bot == id) {
              bot_tab = BotHome
            }
            route_target = RouteBot(id)
            route_note = ""
          } else if id != "" {
            route_note = tr(
              model.lang,
              "Bot route was not found in the loaded projection.",
              "已加载的投影中没有该 Bot 路由。",
            )
          }
        _ => ()
      }
      let loaded_model = {
        ..model,
        bots,
        selected_bot,
        page,
        bot_tab,
        route_target,
        route_note,
      }
      let bot_home = page == BotDetail && bot_tab == BotHome
      let bot_projected = bot_home &&
        bot_projection_exists(loaded_model, selected_bot)
      let bot_outputs = if bot_home {
        if bot_projected {
          bot_outputs_begin(loaded_model, selected_bot)
        } else {
          bot_outputs_without_host(selected_bot)
        }
      } else {
        model.bot_outputs
      }
      let bot_memory_tab = page == BotDetail &&
        (bot_tab == BotHome || bot_tab == BotMemory)
      let bot_memory = if bot_memory_tab {
        if bot_projection_exists(loaded_model, selected_bot) {
          bot_memory_begin(loaded_model, selected_bot)
        } else {
          bot_memory_without_host(selected_bot)
        }
      } else {
        model.bot_memory
      }
      (
        {
          ..loaded_model,
          bots_loaded: true,
          bots_error: "",
          chat_draft: if model.composing_new_chat &&
            model.chat_draft.bot_id == "" &&
            selected_bot != "" {
            { ..model.chat_draft, bot_id: selected_bot, }
          } else {
            model.chat_draft
          },
          bot_outputs,
          bot_memory,
        },
        {
          let commands = bot_agent_list_commands(loaded_model, selected_bot)
          if bot_projection_exists(loaded_model, selected_bot) {
            commands.push(TriggerList)
            if bot_home {
              commands.push(BotRecentOutputs(selected_bot))
            }
            if bot_memory_tab {
              commands.push(BotMemoryRead(selected_bot))
            }
          }
          commands
        },
      )
    }
    BotDraftName(value) =>
      ({ ..model, bot_draft: { ..model.bot_draft, name: value, }, }, none)
    BotDraftHome(value) =>
      ({ ..model, bot_draft: { ..model.bot_draft, home: value, }, }, none)
    BotDraftPolicy(policy) =>
      (
        { ..model, bot_draft: { ..model.bot_draft, create_policy: policy, }, },
        none,
      )
    BotDraftCancel => ({ ..model, bot_draft: BotDraft::new(), }, none)
    BotDraftSubmit => {
      let draft = model.bot_draft
      let name = draft.name.trim().to_owned()
      if name == "" {
        (
          {
            ..model,
            bot_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Give the Bot a name before creating it.",
                "创建 Bot 前请先填写名称。",
              ),
            },
          },
          none,
        )
      } else {
        let now_ms = @async.now()
        let record = @contracts.BotRecord::new(
          id=@contracts.new_bot_id(now_ms),
          org_id=@contracts.ORG_LOCAL,
          name~,
          created_at=@contracts.format_rfc3339(now_ms),
          home=draft.home.trim().to_owned(),
          create_policy=draft.create_policy,
        )
        (
          {
            ..model,
            bot_draft: {
              ..draft,
              name,
              busy: true,
              message: tr(
                model.lang,
                "Creating the Bot...",
                "正在创建 Bot...",
              ),
            },
            chat_error: "",
          },
          [BotCreate(record)],
        )
      }
    }
    BotCreated(record) => {
      let bots = bots_with(model.bots, record)
      (
        {
          ..model,
          bots,
          bots_loaded: true,
          selected_bot: record.id,
          bot_draft: BotDraft::new(),
          chat_draft: if model.composing_new_chat &&
            model.chat_draft.bot_id == "" {
            { ..model.chat_draft, bot_id: record.id, agent_id: "", }
          } else {
            model.chat_draft
          },
          chat_error: "",
          chat_notice: tr(model.lang, "Bot created: ", "已创建 Bot：") +
          record.name,
        },
        [BotAgentList(record.id)],
      )
    }
    BotCreateError(message) =>
      (
        { ..model, bot_draft: { ..model.bot_draft, busy: false, message, }, },
        none,
      )
    BotLoadError(message) => ({ ..model, bots_error: message, }, none)
    ChatsLoaded(records) => {
      let chats : Array[ChatProjection] = []
      let details : Array[@contracts.ChatDetail] = []
      for record in records {
        chats.push(chat_projection_from_detail(record))
        details.push(record)
      }
      let route_chat = match model.route_target {
        RouteChat(id) => id
        _ => ""
      }
      let mut route_target = model.route_target
      let mut route_note = model.route_note
      let mut page = model.page
      let mut chat_get_chat = model.chat_get_chat
      let mut selected_chat = ""
      if route_chat != "" && chat_by_id(chats, route_chat) is Some(_) {
        selected_chat = route_chat
      } else if model.selected_chat != "" &&
        chat_by_id(chats, model.selected_chat) is Some(_) {
        selected_chat = model.selected_chat
      }
      if selected_chat == "" &&
        page == Workroom &&
        !model.composing_new_chat &&
        !chats.is_empty() {
        let mut best = chats[0]
        for record in chats {
          if record.updated_at > best.updated_at ||
            (record.updated_at == best.updated_at && record.id < best.id) {
            best = record
          }
        }
        selected_chat = best.id
      }
      let mut open_chat = ""
      match model.route_target {
        RouteChat(id) =>
          if chat_by_id(chats, id) is Some(_) {
            page = Workroom
            route_target = RouteChat(id)
            route_note = ""
            selected_chat = id
            open_chat = id
          } else if id != "" {
            route_note = tr(
              model.lang,
              "Chat route was not found in the loaded projection.",
              "已加载的投影中没有该对话路由。",
            )
            open_chat = id
          }
        _ => ()
      }
      if open_chat == "" &&
        page == Workroom &&
        model.selected_chat == "" &&
        selected_chat != "" &&
        !model.composing_new_chat {
        open_chat = selected_chat
      }
      // A list refresh is authoritative for the selected Chat once it is
      // already open. Revocation and archive arrive as events while the Chat
      // stays on screen; reconcile the session state and terminal reason here
      // without cancelling an optimistic start, ending or Agent switch.
      let selected_record = chat_by_id(chats, selected_chat)
      let selected_detail = chat_detail_by_id(details, selected_chat)
      let previous_recipient = selected_chat_recipient_bot(model)
      let selected_recipient = match selected_detail {
        Some(detail) =>
          detail_recipient_bot(
            detail,
            if selected_chat == model.selected_chat {
              model.chat_recipient_bot
            } else {
              ""
            },
            if selected_chat == model.selected_chat ||
              model.composing_new_chat ||
              selected_chat == "" {
              model.selected_bot
            } else {
              ""
            },
          )
        None =>
          match selected_record {
            Some(record) => record.bot_id
            None => ""
          }
      }
      let recipient_state = match selected_detail {
        Some(detail) => participant_state_for_bot(detail, selected_recipient)
        None => None
      }
      let host_state = match recipient_state {
        Some(state) => participant_state_state(state)
        None =>
          match selected_detail {
            Some(detail) =>
              if detail_session_state(detail) != "" {
                detail_session_state(detail)
              } else {
                match selected_record {
                  Some(record) => record.agent_state
                  None => ""
                }
              }
            None =>
              match selected_record {
                Some(record) => record.agent_state
                None => ""
              }
          }
      }
      let host_end_reason = match recipient_state {
        Some(state) => participant_state_end_reason(state)
        None =>
          match selected_detail {
            Some(detail) => detail_session_end_reason(detail)
            None => ""
          }
      }
      let recipient_changed = selected_chat != "" &&
        selected_chat == model.selected_chat &&
        selected_recipient != previous_recipient
      let preserve_optimistic = !recipient_changed &&
        (
          model.chat_agent_switching_chat == selected_chat ||
          (
            model.chat_session_state == @contracts.AGENT_SESSION_STATE_STARTING &&
            host_state == ""
          ) ||
          (
            model.chat_session_state == @contracts.AGENT_SESSION_STATE_ENDING &&
            (
              host_state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
              host_state == @contracts.AGENT_SESSION_STATE_WAITING
            )
          )
        )
      let reconcile = selected_chat != "" &&
        selected_chat == model.selected_chat &&
        !model.composing_new_chat &&
        !preserve_optimistic
      let recipient_session_id = match recipient_state {
        Some(state) => participant_state_session_id(state)
        None =>
          match selected_detail {
            Some(detail) => detail_session_id(detail)
            None => ""
          }
      }
      let recipient_workspace_id = match recipient_state {
        Some(state) => participant_state_workspace_id(model, state)
        None => chat_default_workspace_id(model)
      }
      let recipient_worktree_id = match recipient_state {
        Some(state) => participant_state_worktree_id(state)
        None => ""
      }
      let commands : Array[MachineCommand] = []
      if open_chat != "" && chat_get_chat != open_chat {
        chat_get_chat = open_chat
        commands.push(ChatGet(open_chat))
      }
      if recipient_changed {
        if recipient_session_id != "" {
          commands.push(
            ChatRead(selected_chat, recipient_session_id, 0L, false),
          )
        }
        if bot_projection_exists(model, selected_recipient) {
          commands.push(BotAgentList(selected_recipient))
        }
        if recipient_workspace_id != "" {
          commands.push(ProjectListWorktrees(recipient_workspace_id))
          commands.push(
            ChatGitStatus(recipient_workspace_id, recipient_worktree_id),
          )
          commands.push(
            ChatGitDiff(recipient_workspace_id, "", recipient_worktree_id),
          )
        }
      }
      (
        {
          ..model,
          chats,
          chat_details: details,
          chats_loaded: true,
          selected_chat,
          selected_bot: if selected_chat != "" && selected_recipient != "" {
            selected_recipient
          } else {
            model.selected_bot
          },
          chat_recipient_bot: if selected_chat != "" && selected_recipient != "" {
            selected_recipient
          } else {
            model.chat_recipient_bot
          },
          page,
          route_target,
          route_note,
          chat_get_chat,
          chat_session_state: if reconcile {
            host_state
          } else {
            model.chat_session_state
          },
          chat_session_end_reason: if reconcile {
            host_end_reason
          } else {
            model.chat_session_end_reason
          },
          chat_workspace_id: if recipient_changed {
            recipient_workspace_id
          } else {
            model.chat_workspace_id
          },
          chat_worktree_id: if recipient_changed {
            recipient_worktree_id
          } else {
            model.chat_worktree_id
          },
          chat_git_status_text: if recipient_changed {
            ""
          } else {
            model.chat_git_status_text
          },
          chat_git_diff_text: if recipient_changed {
            ""
          } else {
            model.chat_git_diff_text
          },
          chat_git_status_loading: if recipient_changed {
            recipient_workspace_id != ""
          } else {
            model.chat_git_status_loading
          },
          chat_git_diff_loading: if recipient_changed {
            recipient_workspace_id != ""
          } else {
            model.chat_git_diff_loading
          },
          chat_git_review_workspace: if recipient_changed {
            recipient_workspace_id
          } else {
            model.chat_git_review_workspace
          },
          chat_git_review_worktree: if recipient_changed {
            recipient_worktree_id
          } else {
            model.chat_git_review_worktree
          },
          chat_read_cursor: if recipient_changed {
            0L
          } else {
            model.chat_read_cursor
          },
          chat_live_text: if recipient_changed {
            ""
          } else {
            model.chat_live_text
          },
          chat_live_thinking: if recipient_changed {
            ""
          } else {
            model.chat_live_thinking
          },
          chat_live_answer: if recipient_changed {
            ""
          } else {
            model.chat_live_answer
          },
          chat_thinking_open: if recipient_changed {
            false
          } else {
            model.chat_thinking_open
          },
          chat_thinking_phase: if recipient_changed {
            "done"
          } else {
            model.chat_thinking_phase
          },
          chat_reveal_key: if recipient_changed {
            ""
          } else {
            model.chat_reveal_key
          },
          chat_reveal_count: if recipient_changed {
            0
          } else {
            model.chat_reveal_count
          },
          chat_thinking_reveal_count: if recipient_changed {
            0
          } else {
            model.chat_thinking_reveal_count
          },
          chat_pending_prompt: if recipient_changed {
            ""
          } else {
            model.chat_pending_prompt
          },
          chat_agent_choice: if recipient_changed {
            ""
          } else {
            model.chat_agent_choice
          },
          agent: if recipient_changed {
            {
              ..model.agent,
              workspace_id: recipient_workspace_id,
              state_text: host_state,
              stop_reason: "",
            }
          } else {
            model.agent
          },
          chat_pending_decision: if reconcile &&
            (chat_session_terminal(host_state) || recipient_changed) {
            ""
          } else {
            model.chat_pending_decision
          },
        },
        commands,
      )
    }
    ChatOpened(detail) =>
      if model.page != Workroom ||
        (model.composing_new_chat && !model.chat_draft.busy) ||
        (model.chat_get_chat != "" && model.chat_get_chat != detail.chat.id) {
        // A late chat.get must not pull the owner back from another route, a
        // fresh New Chat draft, or a newer Chat selection.
        (model, none)
      } else {
        let chats = chats_with_detail(model.chats, detail)
        let details = details_with(model.chat_details, detail)
        let chat = chat_projection_from_detail(detail)
        let preferred = if model.selected_chat == chat.id {
          model.chat_recipient_bot
        } else {
          ""
        }
        let fallback = if model.selected_chat == chat.id ||
          model.composing_new_chat ||
          chat.bot_id == "" {
          model.selected_bot
        } else {
          ""
        }
        let recipient = detail_recipient_bot(detail, preferred, fallback)
        let recipient_bot = if recipient != "" {
          recipient
        } else if chat.bot_id != "" {
          chat.bot_id
        } else {
          model.selected_bot
        }
        let recipient_state = participant_state_for_bot(detail, recipient_bot)
        let recipient_session_id = match recipient_state {
          Some(state) => participant_state_session_id(state)
          None => detail_session_id(detail)
        }
        let host_state = match recipient_state {
          Some(state) => participant_state_state(state)
          None => chat.agent_state
        }
        let host_end_reason = match recipient_state {
          Some(state) => participant_state_end_reason(state)
          None => detail_session_end_reason(detail)
        }
        let workspace_id = match recipient_state {
          Some(state) => participant_state_workspace_id(model, state)
          None => chat_default_workspace_id(model)
        }
        let worktree_id = match recipient_state {
          Some(state) => participant_state_worktree_id(state)
          None =>
            match detail.active_agent_session {
              Some(session) => session.worktree_id
              None => ""
            }
        }
        // A chat.get for the Chat that is already open is a metadata refresh,
        // not a navigation. Replaying the initial load here would clear the
        // optimistic send, restart pagination from the oldest page, and bump
        // `scroll_epoch`, which snaps the transcript back to the top after
        // every `chat.message_appended` event.
        let already_open = model.selected_chat == chat.id &&
          model.chat_messages_chat == chat.id &&
          (model.chat_messages_loaded || !model.chat_messages.is_empty())
        if already_open {
          let previous_recipient = selected_chat_recipient_bot(model)
          let recipient_changed = recipient_bot != "" &&
            recipient_bot != previous_recipient
          let preserve_switch = model.chat_agent_switching_chat == chat.id
          let preserve_start = host_state == "" &&
            model.chat_session_state ==
            @contracts.AGENT_SESSION_STATE_STARTING
          let preserve_ending = model.chat_session_state ==
            @contracts.AGENT_SESSION_STATE_ENDING &&
            (
              host_state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
              host_state == @contracts.AGENT_SESSION_STATE_WAITING
            )
          let keep_optimistic = preserve_switch || preserve_start || preserve_ending
          let commands : Array[MachineCommand] = []
          if recipient_changed {
            if recipient_session_id != "" {
              commands.push(
                ChatRead(chat.id, recipient_session_id, 0L, false),
              )
            }
            if bot_projection_exists(model, recipient_bot) {
              commands.push(BotAgentList(recipient_bot))
            }
            if workspace_id != "" {
              commands.push(ProjectListWorktrees(workspace_id))
              commands.push(ChatGitStatus(workspace_id, worktree_id))
              commands.push(ChatGitDiff(workspace_id, "", worktree_id))
            }
          }
          return (
            {
              ..model,
              page: Workroom,
              chats,
              chat_details: details,
              chats_loaded: true,
              selected_chat: chat.id,
              selected_bot: if recipient_bot == "" {
                model.selected_bot
              } else {
                recipient_bot
              },
              chat_recipient_bot: if recipient_bot == "" {
                model.chat_recipient_bot
              } else {
                recipient_bot
              },
              composing_new_chat: false,
              route_target: RouteChat(chat.id),
              route_note: "",
              // A metadata refresh must not cancel an in-flight session start
              // or Agent switch just because chat.get raced ahead of it.
              chat_session_state: if keep_optimistic {
                model.chat_session_state
              } else {
                host_state
              },
              chat_session_end_reason: if keep_optimistic {
                model.chat_session_end_reason
              } else {
                host_end_reason
              },
              chat_pending_decision: if recipient_changed ||
                chat_session_terminal(host_state) {
                ""
              } else {
                model.chat_pending_decision
              },
              chat_workspace_id: workspace_id,
              chat_worktree_id: worktree_id,
              chat_git_status_text: if recipient_changed {
                ""
              } else {
                model.chat_git_status_text
              },
              chat_git_diff_text: if recipient_changed {
                ""
              } else {
                model.chat_git_diff_text
              },
              chat_git_status_loading: if recipient_changed {
                workspace_id != ""
              } else {
                model.chat_git_status_loading
              },
              chat_git_diff_loading: if recipient_changed {
                workspace_id != ""
              } else {
                model.chat_git_diff_loading
              },
              chat_git_review_workspace: workspace_id,
              chat_git_review_worktree: worktree_id,
              chat_read_cursor: if recipient_changed {
                0L
              } else {
                model.chat_read_cursor
              },
              chat_live_text: if recipient_changed {
                ""
              } else {
                model.chat_live_text
              },
              chat_live_thinking: if recipient_changed {
                ""
              } else {
                model.chat_live_thinking
              },
              chat_live_answer: if recipient_changed {
                ""
              } else {
                model.chat_live_answer
              },
              chat_thinking_open: if recipient_changed {
                false
              } else {
                model.chat_thinking_open
              },
              chat_thinking_phase: if recipient_changed {
                "done"
              } else {
                model.chat_thinking_phase
              },
              chat_reveal_key: if recipient_changed {
                ""
              } else {
                model.chat_reveal_key
              },
              chat_reveal_count: if recipient_changed {
                0
              } else {
                model.chat_reveal_count
              },
              chat_thinking_reveal_count: if recipient_changed {
                0
              } else {
                model.chat_thinking_reveal_count
              },
              chat_pending_prompt: if recipient_changed {
                ""
              } else {
                model.chat_pending_prompt
              },
              chat_agent_choice: if recipient_changed {
                ""
              } else {
                model.chat_agent_choice
              },
              agent: {
                ..model.agent,
                workspace_id,
                state_text: host_state,
                stop_reason: if recipient_changed {
                  ""
                } else {
                  model.agent.stop_reason
                },
              },
              chat_get_chat: "",
            },
            commands,
          )
        }
        // Open on the newest page instead of walking the whole history from
        // the oldest message. Older pages are fetched only when the reader
        // scrolls near the top.
        let commands : Array[MachineCommand] = [
          ChatMessages(chat.id, "", "", true, 50),
        ]
        if recipient_session_id != "" {
          commands.push(ChatRead(chat.id, recipient_session_id, 0L, false))
        }
        if workspace_id != "" {
          commands.push(ProjectListWorktrees(workspace_id))
          commands.push(ChatGitStatus(workspace_id, worktree_id))
          commands.push(ChatGitDiff(workspace_id, "", worktree_id))
        }
        if bot_projection_exists(model, recipient_bot) {
          // The composer's Agent control lists the recipient Bot's Agents;
          // load them with the Chat instead of relying on whichever Bot was
          // selected last in the sidebar.
          commands.push(BotAgentList(recipient_bot))
        }
        (
          {
            ..model,
            page: Workroom,
            chats,
            chat_details: details,
            chats_loaded: true,
            selected_chat: chat.id,
            selected_bot: if recipient_bot == "" {
              model.selected_bot
            } else {
              recipient_bot
            },
            chat_recipient_bot: recipient_bot,
            composing_new_chat: false,
            chat_messages_chat: chat.id,
            chat_messages_after: "",
            chat_messages_loaded: false,
            chat_history_exhausted: false,
            chat_read_cursor: 0L,
            chat_live_text: "",
            chat_live_thinking: "",
            chat_live_answer: "",
            chat_thinking_open: false,
            chat_thinking_phase: "done",
            chat_reveal_key: "",
            chat_reveal_count: 0,
            chat_thinking_reveal_count: 0,
            // Opening a Chat lands on its newest content. The measured
            // transcript height arrives after the next layout, so the first
            // follow request is corrected by the `ChatViewSettled` tick that
            // the poll loop dispatches once the height is published.
            chat_follow_latest: true,
            chat_scroll_offset: 0.0,
            chat_scroll_request_id: (model.chat_scroll_request_id + 1).max(
              model.scroll_epoch + 102,
            ),
            chat_session_state: host_state,
            chat_session_end_reason: host_end_reason,
            chat_pending_decision: "",
            chat_workspace_id: workspace_id,
            chat_worktree_id: worktree_id,
            chat_git_status_text: "",
            chat_git_diff_text: "",
            chat_git_status_loading: workspace_id != "",
            chat_git_diff_loading: workspace_id != "",
            chat_git_review_workspace: workspace_id,
            chat_git_review_worktree: worktree_id,
            chat_messages_in_flight: true,
            chat_loading_older: false,
            chat_prepend_settle: false,
            chat_prepend_base_height: 0.0,
            chat_prepend_base_offset: 0.0,
            chat_scroll_settle: false,
            chat_get_chat: "",
            chat_error: "",
            chat_pending_prompt: "",
            // The New Chat form already chose this Agent. Keep it when the
            // created Chat opens so the composer never falls back to the
            // placeholder before the first session start resolves. A refresh
            // of the same Chat keeps the owner's explicit choice as well.
            chat_agent_choice: if model.composing_new_chat ||
              model.selected_chat == chat.id {
              model.chat_agent_choice
            } else {
              ""
            },
            composer_agent_picker_open: false,
            route_target: RouteChat(chat.id),
            route_note: "",
            chat_draft: { ..model.chat_draft, busy: false, message: "", },
            scroll_epoch: model.scroll_epoch + 1,
            agent: {
              ..model.agent,
              workspace_id,
              state_text: host_state,
              stop_reason: "",
            },
          },
          commands,
        )
      }
    ChatMessagesLoaded(chat_id, records, has_more, kind) =>
      if chat_id != model.chat_messages_chat ||
        (
          model.page == Workroom &&
          model.selected_chat != "" &&
          chat_id != model.selected_chat
        ) {
        (model, none)
      } else {
        let merged = merge_chat_messages(model.chat_messages, records)
        let page_last = last_chat_message_id(records)
        let merged_changed = merged.length() != model.chat_messages.length()
        // Only a forward page may move the cursor forward. The newest page
        // uses the newest merged id, which also covers an optimistic send
        // that is newer than the page; an older page never rewinds it, and an
        // empty page keeps the current cursor.
        let next_after = match kind {
          ChatPageOlder => model.chat_messages_after
          _ => {
            let merged_last = last_chat_message_id(merged)
            if merged_last != "" {
              merged_last
            } else {
              model.chat_messages_after
            }
          }
        }
        // `has_more` on a forward page describes newer messages beyond the
        // limit, not older history; only the newest/older slices learn
        // whether the start of the conversation has been reached.
        let exhausted = match kind {
          ChatPageForward => model.chat_history_exhausted
          _ => !has_more
        }
        let prepending = kind == ChatPageOlder && merged_changed
        let base_height = chat_measured_content_height(chat_id)
        let estimated = if prepending {
          chat_estimated_messages_height(records)
        } else {
          0.0
        }
        let turn_open = chat_turn_open(merged)
        let phase = next_chat_thinking_phase(
          merged,
          model.chat_session_state,
          model.chat_live_answer,
        )
        let phase_changed = chat_thinking_phase_changed(model, phase)
        let (reveal_key, reveal_count) = chat_reveal_after_messages(
          model,
          chat_id,
          merged,
        )
        (
          {
            ..model,
            chat_messages: merged,
            chat_messages_chat: chat_id,
            chat_messages_after: next_after,
            chat_messages_loaded: true,
            chat_history_exhausted: exhausted,
            // The projected assistant message owns the answer now; dropping
            // the live copy in the same update is what removes the flicker.
            chat_live_answer: if !turn_open && !merged.is_empty() {
              ""
            } else {
              model.chat_live_answer
            },
            chat_reveal_key: reveal_key,
            chat_reveal_count: reveal_count,
            // An empty page changed nothing on screen; leave the request id
            // alone so an idle poll cannot schedule another thread rebuild.
            chat_scroll_request_id: if merged_changed {
              if prepending {
                model.chat_scroll_request_id + 1
              } else {
                chat_next_scroll_request_id(model)
              }
            } else {
              model.chat_scroll_request_id
            },
            // Keep the reader's viewport on the same message while the older
            // page is being laid out. The estimate is replaced by the exact
            // measured delta in `ChatViewSettled`.
            chat_scroll_offset: if prepending {
              model.chat_scroll_offset + estimated
            } else {
              model.chat_scroll_offset
            },
            // A page that changed nothing (an empty forward poll) must not
            // cancel a prepend correction that is still waiting for the next
            // layout; a page that did change content re-bases instead.
            chat_prepend_settle: prepending ||
              (!merged_changed && model.chat_prepend_settle),
            chat_prepend_base_height: if prepending {
              base_height
            } else {
              model.chat_prepend_base_height
            },
            chat_prepend_base_offset: if prepending {
              model.chat_scroll_offset
            } else {
              model.chat_prepend_base_offset
            },
            chat_scroll_settle: model.chat_scroll_settle || merged_changed,
            chat_thinking_phase: phase,
            chat_thinking_open: if phase_changed {
              if phase == "thinking" {
                true
              } else {
                chat_thinking_reveal_incomplete(model) &&
                model.chat_thinking_open
              }
            } else {
              model.chat_thinking_open
            },
            chat_messages_in_flight: if kind == ChatPageForward {
              has_more && page_last != ""
            } else {
              false
            },
            chat_loading_older: if kind == ChatPageOlder {
              false
            } else {
              model.chat_loading_older
            },
            chat_error: "",
          },
          // Forward pages chain only while newer messages keep arriving; the
          // newest and older pages never auto-walk the rest of the history.
          if kind == ChatPageForward && has_more && page_last != "" {
            [ChatMessages(chat_id, next_after, "", false, 50)]
          } else {
            none
          },
        )
      }
    ChatReadLoaded(chat_id, read) =>
      if chat_id != model.chat_messages_chat ||
        chat_id == model.chat_agent_switching_chat ||
        (
          model.page == Workroom &&
          model.selected_chat != "" &&
          chat_id != model.selected_chat
        ) ||
        (
          read.session_id != "" &&
          read.session_id != selected_chat_recipient_session_id(model)
        ) {
        // A late read from a previously selected participant or an ended
        // session must not overwrite the current recipient's live state.
        (model, none)
      } else {
        let live = if read.cursor > model.chat_read_cursor {
          model.chat_live_text + read.text
        } else {
          model.chat_live_text
        }
        let chat = chat_by_id(model.chats, chat_id)
        let session_state = if read.state == "" {
          model.chat_session_state
        } else {
          read.state
        }
        let terminal = chat_session_terminal(session_state)
        let pending = if terminal {
          ""
        } else if read.pending_decision == "" {
          match chat {
            Some(record) => record.pending_decision
            None => model.chat_pending_decision
          }
        } else {
          read.pending_decision
        }
        let pending_changed = pending != model.chat_pending_decision &&
          (pending != "" || terminal)
        let end_reason = if read.state == "" {
          model.chat_session_end_reason
        } else {
          read.end_reason
        }
        // The host resets the answer snapshot when the turn is projected. Keep
        // the last streamed answer until `chat.messages` supplies the final
        // assistant body, otherwise the reply would blank for one poll.
        let answer = if read.answer != "" {
          read.answer
        } else {
          model.chat_live_answer
        }
        // A projected assistant message is authoritative; never keep a stale
        // streamed copy around it, even if a late read still carries the text.
        let answer = if chat_turn_open(model.chat_messages) {
          answer
        } else {
          ""
        }
        let thinking = read.thinking
        // `chat.read` carries reasoning as a cumulative snapshot. Keep the
        // reveal cursor while the snapshot only grows; reset it when a new
        // turn replaces the reasoning text.
        let thinking_reveal = if thinking == "" {
          0
        } else if thinking.has_prefix(model.chat_live_thinking) {
          chat_reveal_clamp(model.chat_thinking_reveal_count, thinking)
        } else {
          0
        }
        let thinking_incomplete = thinking != "" &&
          thinking_reveal < thinking.char_length()
        let phase = next_chat_thinking_phase(
          model.chat_messages,
          session_state,
          answer,
        )
        let phase_changed = chat_thinking_phase_changed(model, phase)
        let live_key = chat_reveal_live_key(chat_id)
        let reveal_started = chat_turn_open(model.chat_messages) &&
          answer != "" &&
          model.chat_reveal_key != live_key
        // A repeated read snapshot carries nothing new. The poll loop already
        // drops it before dispatch; this is the model-layer guard that keeps
        // it from requesting another scroll/rebuild if it ever arrives.
        let content_changed = read.cursor > model.chat_read_cursor ||
          thinking != model.chat_live_thinking ||
          answer != model.chat_live_answer ||
          phase_changed ||
          session_state != model.chat_session_state ||
          end_reason != model.chat_session_end_reason ||
          pending != model.chat_pending_decision
        let updated_detail = match chat_detail_by_id(model.chat_details, chat_id) {
          Some(detail) =>
            if read.session_id != "" && read.state != "" {
              Some(
                chat_detail_with_recipient_read_state(
                  detail,
                  read.session_id,
                  session_state,
                  end_reason,
                ),
              )
            } else {
              None
            }
          None => None
        }
        let chats = match updated_detail {
          Some(detail) => chats_with_detail(model.chats, detail)
          None => model.chats
        }
        let details = match updated_detail {
          Some(detail) => details_with(model.chat_details, detail)
          None => model.chat_details
        }
        (
          {
            ..model,
            chats,
            chat_details: details,
            chat_read_cursor: if read.cursor > model.chat_read_cursor {
              read.cursor
            } else {
              model.chat_read_cursor
            },
            chat_live_text: live,
            chat_live_thinking: thinking,
            chat_live_answer: answer,
            chat_reveal_key: if reveal_started {
              live_key
            } else {
              model.chat_reveal_key
            },
            chat_reveal_count: if reveal_started {
              0
            } else {
              model.chat_reveal_count
            },
            chat_thinking_reveal_count: thinking_reveal,
            chat_scroll_request_id: if content_changed {
              chat_next_scroll_request_id(model)
            } else {
              model.chat_scroll_request_id
            },
            chat_thinking_phase: phase,
            // Reasoning stays open while its committed snapshot is still
            // revealing, then collapses once the reader has seen all of it.
            chat_thinking_open: if phase_changed {
              if phase == "thinking" {
                true
              } else {
                thinking_incomplete && model.chat_thinking_open
              }
            } else {
              model.chat_thinking_open
            },
            chat_session_state: session_state,
            chat_session_end_reason: end_reason,
            chat_pending_decision: pending,
            chat_error: "",
          },
          if pending_changed {
            [DecisionList("")]
          } else {
            none
          },
        )
      }
    ChatSent(message, session) => {
      let messages = merge_chat_messages(model.chat_messages, [message])
      let detail_base = chat_detail_base(model, message.chat_id)
      let session_bot = match detail_base {
        Some(detail) => chat_session_bot_id(model, detail, session)
        None =>
          match agent_record_by_id(model.bot_agents, session.agent_id) {
            Some(agent) => agent.bot_id
            None => message.recipient_bot_id
          }
      }
      let target_bot = if session_bot != "" {
        session_bot
      } else if message.recipient_bot_id != "" {
        message.recipient_bot_id
      } else if message.chat_id == model.selected_chat &&
        selected_chat_recipient_bot(model) != "" {
        selected_chat_recipient_bot(model)
      } else {
        ""
      }
      let updated_detail = match detail_base {
        Some(detail) =>
          Some(
            chat_detail_with_session_update(
              model,
              detail,
              session,
              target_bot,
              true,
              message.created_at,
            ),
          )
        None => None
      }
      let chats = match updated_detail {
        Some(detail) => chats_with_detail(model.chats, detail)
        None => model.chats
      }
      let details = match updated_detail {
        Some(detail) => details_with(model.chat_details, detail)
        None => model.chat_details
      }
      let recipient_matches = message.chat_id == model.selected_chat &&
        (
          target_bot == "" ||
          target_bot == selected_chat_recipient_bot(model) ||
          !selected_chat_multi_active(model)
        )
      (
        {
          ..model,
          chat_messages: messages,
          chat_messages_chat: message.chat_id,
          chat_messages_after: last_chat_message_id(messages),
          chats,
          chat_details: details,
          chat_session_state: if recipient_matches {
            session.state
          } else {
            model.chat_session_state
          },
          chat_session_end_reason: if recipient_matches {
            ""
          } else {
            model.chat_session_end_reason
          },
          chat_live_thinking: if recipient_matches {
            ""
          } else {
            model.chat_live_thinking
          },
          chat_live_answer: if recipient_matches {
            ""
          } else {
            model.chat_live_answer
          },
          chat_reveal_key: if recipient_matches {
            chat_reveal_live_key(message.chat_id)
          } else {
            model.chat_reveal_key
          },
          chat_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_reveal_count
          },
          chat_thinking_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_thinking_reveal_count
          },
          chat_follow_latest: if recipient_matches {
            true
          } else {
            model.chat_follow_latest
          },
          chat_scroll_request_id: model.chat_scroll_request_id + 1,
          chat_thinking_phase: if recipient_matches {
            "thinking"
          } else {
            model.chat_thinking_phase
          },
          chat_thinking_open: if recipient_matches {
            true
          } else {
            model.chat_thinking_open
          },
          chat_messages_in_flight: if recipient_matches {
            true
          } else {
            model.chat_messages_in_flight
          },
          chat_loading_older: if recipient_matches {
            false
          } else {
            model.chat_loading_older
          },
          chat_notice: if recipient_matches {
            tr(model.lang, "Message sent", "消息已发送")
          } else {
            model.chat_notice
          },
          chat_error: if recipient_matches { "" } else { model.chat_error },
          chat_pending_prompt: if recipient_matches {
            ""
          } else {
            model.chat_pending_prompt
          },
        },
        [
          // Drain anything newer than the sent message; the optimistic copy
          // is already in the transcript, so start after it instead of
          // fetching the page it belongs to again.
          ChatMessages(
            message.chat_id,
            last_chat_message_id(messages),
            "",
            false,
            50,
          ),
        ],
      )
    }
    ChatStopped(session, stopped) => {
      let detail_base = chat_detail_base(model, session.chat_id)
      let session_bot = match detail_base {
        Some(detail) => chat_session_bot_id(model, detail, session)
        None =>
          match agent_record_by_id(model.bot_agents, session.agent_id) {
            Some(agent) => agent.bot_id
            None => ""
          }
      }
      let target_bot = if session_bot != "" {
        session_bot
      } else if session.chat_id == model.selected_chat {
        selected_chat_recipient_bot(model)
      } else {
        ""
      }
      let updated_detail = match detail_base {
        Some(detail) =>
          Some(
            chat_detail_with_session_update(
              model,
              detail,
              session,
              target_bot,
              false,
              session.updated_at,
            ),
          )
        None => None
      }
      let chats = match updated_detail {
        Some(detail) => chats_with_detail(model.chats, detail)
        None => model.chats
      }
      let details = match updated_detail {
        Some(detail) => details_with(model.chat_details, detail)
        None => model.chat_details
      }
      let selected = session.chat_id == model.selected_chat
      let recipient_matches = selected &&
        (
          target_bot == "" ||
          target_bot == selected_chat_recipient_bot(model) ||
          !selected_chat_multi_active(model)
        )
      (
        {
          ..model,
          chats,
          chat_details: details,
          chat_session_state: if recipient_matches {
            session.state
          } else {
            model.chat_session_state
          },
          chat_session_end_reason: if recipient_matches {
            session.end_reason
          } else {
            model.chat_session_end_reason
          },
          chat_thinking_phase: if recipient_matches {
            "done"
          } else {
            model.chat_thinking_phase
          },
          chat_thinking_open: if recipient_matches {
            false
          } else {
            model.chat_thinking_open
          },
          chat_messages_in_flight: if recipient_matches {
            false
          } else {
            model.chat_messages_in_flight
          },
          chat_loading_older: if recipient_matches {
            false
          } else {
            model.chat_loading_older
          },
          chat_get_chat: session.chat_id,
          chat_notice: if recipient_matches {
            if stopped {
              tr(model.lang, "Agent session stopped", "智能体会话已停止")
            } else {
              tr(
                model.lang,
                "Agent session was already closed",
                "智能体会话此前已关闭",
              )
            }
          } else {
            model.chat_notice
          },
          chat_error: if recipient_matches { "" } else { model.chat_error },
        },
        [ChatGet(session.chat_id)],
      )
    }
    ChatAgentSessionStarted(session) => {
      // `chat.create` returns before its AgentSession exists, so the first
      // `chat.agent_session.start` result is the point where the newly created
      // Chat learns which projected Agent it is running and which Bot owns it.
      let detail_base = chat_detail_base(model, session.chat_id)
      let session_bot = match detail_base {
        Some(detail) => chat_session_bot_id(model, detail, session)
        None =>
          match agent_record_by_id(model.bot_agents, session.agent_id) {
            Some(agent) => agent.bot_id
            None => ""
          }
      }
      let selected = model.selected_chat == session.chat_id
      let target_bot = if session_bot != "" {
        session_bot
      } else if selected {
        selected_chat_recipient_bot(model)
      } else {
        ""
      }
      let updated_detail = match detail_base {
        Some(detail) =>
          Some(
            chat_detail_with_session_update(
              model,
              detail,
              session,
              target_bot,
              true,
              session.updated_at,
            ),
          )
        None => None
      }
      let chats = match updated_detail {
        Some(detail) => chats_with_detail(model.chats, detail)
        None => model.chats
      }
      let details = match updated_detail {
        Some(detail) => details_with(model.chat_details, detail)
        None => model.chat_details
      }
      let recipient_matches = selected &&
        (
          target_bot == "" ||
          target_bot == selected_chat_recipient_bot(model) ||
          !selected_chat_multi_active(model)
        )
      let workspace_id = if session.workspace_id == "" {
        model.chat_workspace_id
      } else {
        session.workspace_id
      }
      let pending = if recipient_matches {
        model.chat_pending_prompt
      } else {
        ""
      }
      let updated_multi = match chat_detail_by_id(details, session.chat_id) {
        Some(detail) => chat_active_participant_states(detail).length() > 1
        None => selected_chat_multi_active(model)
      }
      let send_recipient = if updated_multi && target_bot != "" {
        target_bot
      } else {
        ""
      }
      let commands : Array[MachineCommand] = []
      if recipient_matches {
        commands.push(ChatRead(session.chat_id, session.id, 0L, false))
      }
      if workspace_id != "" {
        commands.push(ProjectListWorktrees(workspace_id))
        if recipient_matches {
          commands.push(ChatGitStatus(workspace_id, session.worktree_id))
          commands.push(ChatGitDiff(workspace_id, "", session.worktree_id))
        }
      }
      if recipient_matches && pending != "" {
        commands.push(ChatSend(session.chat_id, pending, send_recipient))
      }
      (
        {
          ..model,
          chats,
          chat_details: details,
          selected_bot: if recipient_matches && target_bot != "" {
            target_bot
          } else {
            model.selected_bot
          },
          chat_recipient_bot: if recipient_matches && target_bot != "" {
            target_bot
          } else {
            model.chat_recipient_bot
          },
          chat_session_state: if recipient_matches {
            session.state
          } else {
            model.chat_session_state
          },
          chat_session_end_reason: if recipient_matches {
            ""
          } else {
            model.chat_session_end_reason
          },
          chat_workspace_id: if recipient_matches {
            workspace_id
          } else {
            model.chat_workspace_id
          },
          chat_worktree_id: if recipient_matches {
            session.worktree_id
          } else {
            model.chat_worktree_id
          },
          chat_git_status_text: if recipient_matches {
            ""
          } else {
            model.chat_git_status_text
          },
          chat_git_diff_text: if recipient_matches {
            ""
          } else {
            model.chat_git_diff_text
          },
          chat_git_status_loading: recipient_matches && workspace_id != "",
          chat_git_diff_loading: recipient_matches && workspace_id != "",
          chat_git_review_workspace: if recipient_matches {
            workspace_id
          } else {
            model.chat_git_review_workspace
          },
          chat_git_review_worktree: if recipient_matches {
            session.worktree_id
          } else {
            model.chat_git_review_worktree
          },
          chat_read_cursor: if recipient_matches {
            0L
          } else {
            model.chat_read_cursor
          },
          chat_live_text: if recipient_matches {
            ""
          } else {
            model.chat_live_text
          },
          chat_live_thinking: if recipient_matches {
            ""
          } else {
            model.chat_live_thinking
          },
          chat_live_answer: if recipient_matches {
            ""
          } else {
            model.chat_live_answer
          },
          chat_thinking_open: if recipient_matches {
            false
          } else {
            model.chat_thinking_open
          },
          chat_thinking_phase: if recipient_matches {
            "done"
          } else {
            model.chat_thinking_phase
          },
          chat_reveal_key: if recipient_matches {
            ""
          } else {
            model.chat_reveal_key
          },
          chat_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_reveal_count
          },
          chat_thinking_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_thinking_reveal_count
          },
          chat_pending_decision: if recipient_matches {
            ""
          } else {
            model.chat_pending_decision
          },
          chat_pending_prompt: if recipient_matches {
            ""
          } else {
            model.chat_pending_prompt
          },
          chat_agent_choice: if recipient_matches {
            ""
          } else {
            model.chat_agent_choice
          },
          composer_agent_picker_open: if recipient_matches {
            false
          } else {
            model.composer_agent_picker_open
          },
          chat_messages_in_flight: if recipient_matches {
            false
          } else {
            model.chat_messages_in_flight
          },
          chat_loading_older: if recipient_matches {
            false
          } else {
            model.chat_loading_older
          },
          chat_get_chat: if recipient_matches {
            ""
          } else {
            model.chat_get_chat
          },
          chat_error: if recipient_matches { "" } else { model.chat_error },
          chat_notice: if recipient_matches {
            if pending != "" {
              tr(model.lang, "Sending to the Chat...", "正在发送到对话...")
            } else {
              tr(
                model.lang,
                "Agent session started for this Chat",
                "此对话的智能体会话已启动",
              )
            }
          } else {
            model.chat_notice
          },
          agent: if recipient_matches {
            {
              ..model.agent,
              workspace_id,
              state_text: session.state,
              stop_reason: "",
            }
          } else {
            model.agent
          },
        },
        commands,
      )
    }
    ChatAgentSwitched(result) => {
      let chat_id = result.chat.chat.id
      let chats = chats_with_detail(model.chats, result.chat)
      let details = details_with(model.chat_details, result.chat)
      let selected = model.selected_chat == chat_id
      let owns_switch = model.chat_agent_switching_chat == chat_id
      let recipient = detail_recipient_bot(
        result.chat,
        model.chat_recipient_bot,
        model.selected_bot,
      )
      let switched_bot = if result.agent.bot_id != "" {
        result.agent.bot_id
      } else {
        let resolved = chat_session_bot_id(
          model,
          result.chat,
          result.to_session,
        )
        if resolved == "" {
          recipient
        } else {
          resolved
        }
      }
      let recipient_matches = selected &&
        (
          switched_bot == "" ||
          switched_bot == recipient ||
          switched_bot == selected_chat_recipient_bot(model)
        )
      let workspace_id = if result.to_session.workspace_id == "" {
        chat_default_workspace_id(model)
      } else {
        result.to_session.workspace_id
      }
      let agent_name = if result.agent.name != "" {
        result.agent.name
      } else if result.to_session.agent_id != "" {
        result.to_session.agent_id
      } else {
        tr(model.lang, "Agent", "智能体")
      }
      let commands : Array[MachineCommand] = []
      if recipient_matches {
        commands.push(
          ChatRead(chat_id, result.to_session.id, 0L, false),
        )
        // The handoff boundary lives in `chat.messages`; drain it forward
        // without replaying the transcript or moving the reader's viewport.
        commands.push(
          ChatMessages(
            chat_id,
            last_chat_message_id(model.chat_messages),
            "",
            false,
            50,
          ),
        )
        if workspace_id != "" {
          commands.push(ProjectListWorktrees(workspace_id))
          commands.push(
            ChatGitStatus(workspace_id, result.to_session.worktree_id),
          )
          commands.push(
            ChatGitDiff(workspace_id, "", result.to_session.worktree_id),
          )
        }
      }
      (
        {
          ..model,
          chats,
          chat_details: details,
          selected_bot: if selected && recipient != "" {
            recipient
          } else {
            model.selected_bot
          },
          chat_recipient_bot: if selected && recipient != "" {
            recipient
          } else {
            model.chat_recipient_bot
          },
          chat_agent_switching_chat: if owns_switch {
            ""
          } else {
            model.chat_agent_switching_chat
          },
          chat_agent_switching_agent: if owns_switch {
            ""
          } else {
            model.chat_agent_switching_agent
          },
          chat_session_state: if recipient_matches {
            result.to_session.state
          } else {
            model.chat_session_state
          },
          chat_session_end_reason: if recipient_matches {
            result.to_session.end_reason
          } else {
            model.chat_session_end_reason
          },
          chat_workspace_id: if recipient_matches {
            workspace_id
          } else {
            model.chat_workspace_id
          },
          chat_worktree_id: if recipient_matches {
            result.to_session.worktree_id
          } else {
            model.chat_worktree_id
          },
          chat_git_status_text: if recipient_matches {
            ""
          } else {
            model.chat_git_status_text
          },
          chat_git_diff_text: if recipient_matches {
            ""
          } else {
            model.chat_git_diff_text
          },
          chat_git_status_loading: if recipient_matches {
            workspace_id != ""
          } else {
            model.chat_git_status_loading
          },
          chat_git_diff_loading: if recipient_matches {
            workspace_id != ""
          } else {
            model.chat_git_diff_loading
          },
          chat_git_review_workspace: if recipient_matches {
            workspace_id
          } else {
            model.chat_git_review_workspace
          },
          chat_git_review_worktree: if recipient_matches {
            result.to_session.worktree_id
          } else {
            model.chat_git_review_worktree
          },
          chat_read_cursor: if recipient_matches {
            0L
          } else {
            model.chat_read_cursor
          },
          chat_live_text: if recipient_matches {
            ""
          } else {
            model.chat_live_text
          },
          chat_live_thinking: if recipient_matches {
            ""
          } else {
            model.chat_live_thinking
          },
          chat_live_answer: if recipient_matches {
            ""
          } else {
            model.chat_live_answer
          },
          chat_thinking_open: if recipient_matches {
            false
          } else {
            model.chat_thinking_open
          },
          chat_thinking_phase: if recipient_matches {
            "done"
          } else {
            model.chat_thinking_phase
          },
          chat_reveal_key: if recipient_matches {
            ""
          } else {
            model.chat_reveal_key
          },
          chat_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_reveal_count
          },
          chat_thinking_reveal_count: if recipient_matches {
            0
          } else {
            model.chat_thinking_reveal_count
          },
          chat_pending_decision: if recipient_matches {
            ""
          } else {
            model.chat_pending_decision
          },
          chat_pending_prompt: if recipient_matches {
            ""
          } else {
            model.chat_pending_prompt
          },
          chat_agent_choice: if recipient_matches {
            ""
          } else {
            model.chat_agent_choice
          },
          composer_agent_picker_open: if recipient_matches {
            false
          } else {
            model.composer_agent_picker_open
          },
          chat_loading_older: if recipient_matches {
            false
          } else {
            model.chat_loading_older
          },
          chat_follow_latest: if recipient_matches {
            true
          } else {
            model.chat_follow_latest
          },
          chat_get_chat: if recipient_matches {
            ""
          } else {
            model.chat_get_chat
          },
          chat_error: if recipient_matches { "" } else { model.chat_error },
          chat_notice: if recipient_matches {
            tr(
              model.lang,
              "Switched Agent to " + agent_name +
              "; handoff boundary recorded.",
              "已切换到智能体 " + agent_name + "，交接边界已记录。",
            )
          } else {
            model.chat_notice
          },
          agent: if recipient_matches {
            {
              ..model.agent,
              workspace_id,
              state_text: result.to_session.state,
              stop_reason: "",
            }
          } else {
            model.agent
          },
        },
        commands,
      )
    }
    ChatAgentSwitchFailed(chat_id, message) => {
      let owns_switch = model.chat_agent_switching_chat == chat_id
      let selected = chat_id == model.selected_chat || chat_id == ""
      let hint = tr(
        model.lang,
        "Agent switch failed; the previous Agent session remains active.",
        "智能体切换失败；原智能体会话仍在运行。",
      )
      let error_text = hint + " (" + message + ")"
      let commands : Array[MachineCommand] = []
      let mut chat_get_chat = model.chat_get_chat
      if selected {
        // Re-read the authoritative Chat projection so the bound Agent and
        // session state never drift from the host after a failed handoff.
        commands.push(ChatGet(chat_id))
        chat_get_chat = chat_id
      }
      (
        {
          ..model,
          chat_agent_switching_chat: if owns_switch {
            ""
          } else {
            model.chat_agent_switching_chat
          },
          chat_agent_switching_agent: if owns_switch {
            ""
          } else {
            model.chat_agent_switching_agent
          },
          chat_error: if selected { error_text } else { model.chat_error },
          // Routine `chat.read` polls clear `chat_error` on the active session;
          // keeping the notice makes the failure readable after that poll.
          chat_notice: if selected { error_text } else { model.chat_notice },
          composer_agent_picker_open: if selected {
            false
          } else {
            model.composer_agent_picker_open
          },
          chat_get_chat,
        },
        commands,
      )
    }
    ChatRevealTick => {
      let thought_revealed = advance_chat_thinking_reveal(model)
      let thought_advanced = thought_revealed.chat_thinking_reveal_count !=
        model.chat_thinking_reveal_count
      let thought_finished = chat_thinking_reveal_incomplete(model) &&
        !chat_thinking_reveal_incomplete(thought_revealed)
      let next = advance_chat_reveal(thought_revealed)
      let answer_advanced = next.chat_reveal_count !=
        thought_revealed.chat_reveal_count
      let next = if thought_finished && next.chat_thinking_phase != "thinking" {
        { ..next, chat_thinking_open: false }
      } else {
        next
      }
      (
        {
          ..next,
          // Only a tick that actually revealed characters needs a new scroll
          // request. A no-op tick must not schedule another thread rebuild.
          chat_scroll_request_id: if thought_advanced || answer_advanced {
            chat_next_scroll_request_id(next)
          } else {
            next.chat_scroll_request_id
          },
        },
        none,
      )
    }
    ChatViewSettled => {
      let measured = chat_measured_content_height(model.chat_messages_chat)
      if model.chat_prepend_settle {
        // The layout now includes the prepended page. Shift the viewport by
        // the real height delta so the message the reader was looking at
        // stays under the cursor instead of jumping to older text.
        let estimated = model.chat_scroll_offset -
          model.chat_prepend_base_offset
        let delta = if model.chat_prepend_base_height > 0.0 &&
          measured >= model.chat_prepend_base_height {
          measured - model.chat_prepend_base_height
        } else {
          estimated
        }
        (
          {
            ..model,
            chat_scroll_offset: model.chat_prepend_base_offset + delta,
            chat_prepend_settle: false,
            chat_scroll_settle: false,
            chat_scroll_request_id: model.chat_scroll_request_id + 1,
          },
          none,
        )
      } else if model.chat_scroll_settle {
        (
          {
            ..model,
            chat_scroll_settle: false,
            chat_scroll_request_id: chat_next_scroll_request_id(model),
          },
          none,
        )
      } else {
        (model, none)
      }
    }
    ChatThinkingToggle =>
      (
        {
          ..model,
          chat_thinking_open: !model.chat_thinking_open,
          chat_scroll_request_id: chat_next_scroll_request_id(model),
        },
        none,
      )
    ChatScrolled(position) => {
      let measured = chat_measured_content_height(model.chat_messages_chat)
      let viewport = workroom_thread_height(model)
      let max_scroll = (measured - viewport).max(0.0)
      // Within one row of the end still counts as following: a pixel
      // round-off must not detach the viewport while a reply streams.
      let follow = max_scroll <= 0.0 || position.y >= max_scroll - 24.0
      let oldest = first_chat_message_id(model.chat_messages)
      let can_load_older = position.y <= chat_history_trigger_offset &&
        oldest != "" &&
        model.chat_messages_loaded &&
        !model.chat_history_exhausted &&
        !model.chat_loading_older &&
        model.chat_messages_chat != "" &&
        model.chat_messages_chat == model.selected_chat
      // Wheel/drag events arrive in bursts. Coalesce the ones that neither
      // moved the viewport nor changed the follow state, and never re-request
      // an older page while one is already in flight.
      let changed = (position.y - model.chat_scroll_offset).abs() >= 0.5 ||
        follow != model.chat_follow_latest || can_load_older
      if !changed {
        (model, none)
      } else {
        (
          {
            ..model,
            chat_scroll_offset: position.y,
            chat_follow_latest: follow,
            chat_loading_older: if can_load_older {
              true
            } else {
              model.chat_loading_older
            },
          },
          if can_load_older {
            [ChatMessages(model.chat_messages_chat, "", oldest, false, 50)]
          } else {
            none
          },
        )
      }
    }
    ChatStartSession =>
      if model.selected_chat == "" {
        (
          {
            ..model,
            chat_error: tr(
              model.lang,
              "Open a Chat before starting a session.",
              "启动会话前请先打开一个对话。",
            ),
          },
          none,
        )
      } else if chat_agent_switching(model) {
        (
          {
            ..model,
            chat_notice: if model.chat_notice != "" {
              model.chat_notice
            } else {
              tr(
                model.lang,
                "Switching the Agent...",
                "正在切换智能体...",
              )
            },
          },
          none,
        )
      } else if selected_chat_archived(model) {
        (
          {
            ..model,
            chat_error: tr(
              model.lang,
              "This Chat is archived; new turns and Runs are disabled.",
              "此对话已归档，新的消息和运行已禁用。",
            ),
          },
          none,
        )
      } else if selected_chat_access_revoked(model) {
        (
          {
            ..model,
            chat_error: tr(
              model.lang,
              "Project access was revoked for this Chat. New turns and Runs are denied until the owner resolves the Decision.",
              "此对话的项目访问已被撤销。在所有者处理该决策前，新的消息和运行都会被拒绝。",
            ),
          },
          none,
        )
      } else if model.chat_workspace_id == "" {
        (
          {
            ..model,
            chat_error: tr(
              model.lang,
              "Choose an open workspace before starting this Agent session.",
              "启动此智能体会话前请选择已打开的工作区。",
            ),
          },
          none,
        )
      } else {
        let agent_id = composer_agent_id(model)
        if agent_id == "" {
          (
            {
              ..model,
              chat_error: tr(
                model.lang,
                "This Chat has no bound Agent yet. Create or select one in the Bot page.",
                "此对话尚未绑定 Agent。请在 Bot 页创建或选择。",
              ),
            },
            none,
          )
        } else {
          (
            {
              ..model,
              chat_session_state: "starting",
              chat_session_end_reason: "",
              chat_error: "",
              chat_notice: tr(
                model.lang,
                "Starting the Agent session...",
                "正在启动智能体会话...",
              ),
            },
            [
              ChatAgentSessionStart(
                model.selected_chat,
                agent_id,
                model.chat_workspace_id,
                model.chat_worktree_id,
              ),
            ],
          )
        }
      }
    ChatError(chat_id, message) => {
      let selected = chat_id == model.selected_chat || chat_id == ""
      let failed_start = selected &&
        model.chat_session_state == @contracts.AGENT_SESSION_STATE_STARTING
      let queued = model.chat_pending_prompt
      // A prompt queued for a Chat that never started must return to the
      // composer instead of disappearing with the failed start.
      let restores_prompt = selected &&
        queued != "" &&
        (failed_start ||
          message.has_prefix("chat.create") ||
          message.has_prefix("chat.worktree.create"))
      // SSH workspaces cannot host an Agent session in this build. Say so in
      // the owner's language instead of only echoing the host's internal
      // local-only error.
      let remote_workspace = message.contains("only on local work")
      let error_text = if remote_workspace {
        tr(
          model.lang,
          "This Chat is bound to a remote machine, where Agent sessions are not enabled yet. Choose a local workspace, or start the host with MONEXUS_AGENT_SSH=1.",
          "此对话绑定在远程机器上，远程智能体会话尚未启用。请改用本地工作区，或以 MONEXUS_AGENT_SSH=1 启动主机。",
        ) + " (" + message + ")"
      } else {
        message
      }
      (
        {
          ..model,
          chat_error: error_text,
          chat_live_thinking: if restores_prompt {
            ""
          } else {
            model.chat_live_thinking
          },
          chat_live_answer: if restores_prompt {
            ""
          } else {
            model.chat_live_answer
          },
          chat_reveal_key: if restores_prompt {
            ""
          } else {
            model.chat_reveal_key
          },
          chat_reveal_count: if restores_prompt {
            0
          } else {
            model.chat_reveal_count
          },
          chat_thinking_reveal_count: if restores_prompt {
            0
          } else {
            model.chat_thinking_reveal_count
          },
          chat_thinking_phase: if selected {
            "done"
          } else {
            model.chat_thinking_phase
          },
          chat_thinking_open: if selected {
            false
          } else {
            model.chat_thinking_open
          },
          chat_pending_prompt: if selected { "" } else { queued },
          agent: if restores_prompt {
            {
              ..model.agent,
              input: if model.agent.input.trim() == "" {
                queued
              } else {
                model.agent.input
              },
              state_text: if failed_start { "" } else { model.agent.state_text },
            }
          } else if failed_start {
            { ..model.agent, state_text: "" }
          } else {
            model.agent
          },
          // A failed start leaves the local state at "starting"; fall back to
          // inactive so the next send retries instead of waiting forever.
          chat_session_state: if chat_id == model.selected_chat ||
            chat_id == "" {
            if model.chat_session_state ==
              @contracts.AGENT_SESSION_STATE_STARTING {
              ""
            } else {
              model.chat_session_state
            }
          } else {
            model.chat_session_state
          },
          chat_draft: if message.has_prefix("chat.") {
            { ..model.chat_draft, busy: false, message, }
          } else {
            model.chat_draft
          },
          agent_draft: if message.has_prefix("bot.agent.") {
            {
              ..model.agent_draft,
              busy: false,
              message,
              pending_decision_id: "",
              pending_decision_bot: "",
              pending_agent_id: "",
              pending_agent_created_at: "",
            }
          } else {
            model.agent_draft
          },
          chat_messages_in_flight: if chat_id == model.selected_chat ||
            chat_id == "" {
            false
          } else {
            model.chat_messages_in_flight
          },
          // A failed older-page request must not leave the "loading more"
          // label stuck or block every later attempt to reach history.
          chat_loading_older: if chat_id == model.selected_chat ||
            chat_id == "" {
            false
          } else {
            model.chat_loading_older
          },
          chat_get_chat: if chat_id != "" &&
            (chat_id == model.selected_chat || chat_id == model.chat_get_chat) {
            ""
          } else {
            model.chat_get_chat
          },
        },
        none,
      )
    }
    ChatNotice(text) => ({ ..model, chat_notice: text, }, none)
    ChatGitStatusLoaded(workspace_id, worktree_id, text) =>
      if workspace_id != model.chat_git_review_workspace ||
        worktree_id != model.chat_git_review_worktree {
        (model, none)
      } else {
        (
          {
            ..model,
            chat_git_status_text: text,
            chat_git_status_loading: false,
          },
          none,
        )
      }
    ChatGitDiffLoaded(workspace_id, worktree_id, _path, text) =>
      if workspace_id != model.chat_git_review_workspace ||
        worktree_id != model.chat_git_review_worktree {
        (model, none)
      } else {
        (
          { ..model, chat_git_diff_text: text, chat_git_diff_loading: false, },
          none,
        )
      }
    ChatGitReviewFailed(workspace_id, worktree_id, scope, message) =>
      if workspace_id != model.chat_git_review_workspace ||
        worktree_id != model.chat_git_review_worktree {
        (model, none)
      } else if scope == "status" {
        (
          {
            ..model,
            chat_git_status_text: message,
            chat_git_status_loading: false,
          },
          none,
        )
      } else {
        (
          {
            ..model,
            chat_git_diff_text: message,
            chat_git_diff_loading: false,
          },
          none,
        )
      }
    ChatTerminal =>
      match workspace_by_id(model.project.workspaces, model.chat_workspace_id) {
        Some(record) => {
          let same_workspace = match model.project.workspace {
            Some(current) => current.id == record.id
            None => false
          }
          let base = if same_workspace {
            model
          } else {
            {
              ..model,
              project: {
                ..model.project,
                workspace: Some(record),
                machine_id: record.machine_id,
                root: record.root,
                terminal_id: "",
                terminal_text: "",
                terminal_cursor: 0L,
                terminal_focus: false,
                terminal_state: TerminalClosed,
                terminal_eof: false,
                terminal_error: "",
                terminal_read_in_flight: false,
                terminal_target_rows: 0,
                terminal_target_cols: 0,
                terminal_pty_rows: 0,
                terminal_pty_cols: 0,
                terminal_emulator: terminal_new_emulator(),
              },
            }
          }
          update_full(base, ProjectTerminalFocus)
        }
        None =>
          (
            {
              ..model,
              chat_error: tr(
                model.lang,
                "Load the Chat workspace before opening its terminal.",
                "打开终端前请先加载对话工作区。",
              ),
            },
            none,
          )
      }
    ChatDraftTitle(value) =>
      ({ ..model, chat_draft: { ..model.chat_draft, title: value, }, }, none)
    ChatDraftBot(bot_id) => {
      let project_id = model.chat_draft.project_id
      let allowed = if project_id == "" || bot_id == "" {
        true
      } else {
        bot_by_id(bots_in_project(model, project_id), bot_id) is Some(_)
      }
      if !allowed {
        (
          {
            ..model,
            chat_draft: {
              ..model.chat_draft,
              bot_id: "",
              agent_id: "",
              bot_picker_open: false,
              message: tr(
                model.lang,
                "This Bot has no active membership in the selected Project. Choose another Bot or clear the Project.",
                "此 Bot 在所选项目中没有有效成员资格。请选择其他 Bot 或清除项目。",
              ),
            },
            bot_agents: [],
            bot_agents_loaded: false,
          },
          none,
        )
      } else {
        let draft = {
          ..model.chat_draft,
          bot_id,
          bot_picker_open: false,
          agent_id: "",
          message: "",
        }
        (
          {
            ..model,
            chat_draft: draft,
            selected_bot: bot_id,
            bot_agents: [],
            bot_agents_loaded: false,
          },
          bot_agent_list_commands(model, bot_id),
        )
      }
    }
    ChatDraftProject(project_id) => {
      let members = if project_id == "" {
        model.bots.copy()
      } else {
        bots_in_project(model, project_id)
      }
      let current = bot_by_id(members, model.chat_draft.bot_id)
      let bot_id = match current {
        Some(record) => record.id
        None =>
          match members {
            [bot, ..] => bot.id
            [] => ""
          }
      }
      let draft = {
        ..model.chat_draft,
        project_id,
        project_picker_open: false,
        bot_id,
        agent_id: if bot_id == model.chat_draft.bot_id {
          model.chat_draft.agent_id
        } else {
          ""
        },
        message: if project_id != "" && members.is_empty() {
          if !model.project_memberships_loaded {
            tr(
              model.lang,
              "Loading Project membership from the host...",
              "正在从主机加载项目成员...",
            )
          } else {
            tr(
              model.lang,
              "This Project has no Bot members yet. Add a Bot from the Project page, then choose it here.",
              "此项目尚无 Bot 成员。请先在项目页添加 Bot，再在此选择。",
            )
          }
        } else if project_id != "" && bot_id == "" {
          tr(
            model.lang,
            "Choose a Bot with membership in this Project.",
            "请选择在此项目中有成员资格的 Bot。",
          )
        } else {
          ""
        },
      }
      (
        { ..model, chat_draft: draft, selected_bot: draft.bot_id, },
        bot_agent_list_commands(model, draft.bot_id),
      )
    }
    ChatDraftWorkspace(workspace_id) =>
      (
        {
          ..model,
          chat_draft: {
            ..model.chat_draft,
            workspace_id,
            worktree_id: "",
            create_worktree: false,
            workspace_picker_open: false,
            worktree_picker_open: false,
          },
          agent: { ..model.agent, workspace_id, },
        },
        if workspace_id == "" {
          none
        } else {
          [ProjectListWorktrees(workspace_id)]
        },
      )
    ChatDraftWorktree(value) =>
      (
        {
          ..model,
          chat_draft: {
            ..model.chat_draft,
            worktree_id: if value == CHAT_WORKTREE_NEW {
              ""
            } else {
              value
            },
            create_worktree: value == CHAT_WORKTREE_NEW,
            worktree_picker_open: false,
            message: if value == CHAT_WORKTREE_NEW {
              tr(
                model.lang,
                "A new isolated worktree will be created as monexus/<short> beside the workspace root.",
                "将在工作区根目录旁创建 monexus/<short> 隔离工作树。",
              )
            } else {
              ""
            },
          },
        },
        none,
      )
    ChatDraftAgent(agent_id) =>
      (
        {
          ..model,
          chat_draft: {
            ..model.chat_draft,
            agent_id,
            agent_picker_open: false,
          },
        },
        none,
      )
    ChatDraftPicker(picker) => {
      let draft = match picker {
        ChatPickerBot =>
          {
            ..model.chat_draft,
            bot_picker_open: !model.chat_draft.bot_picker_open,
          }
        ChatPickerProject =>
          {
            ..model.chat_draft,
            project_picker_open: !model.chat_draft.project_picker_open,
          }
        ChatPickerWorkspace =>
          {
            ..model.chat_draft,
            workspace_picker_open: !model.chat_draft.workspace_picker_open,
          }
        ChatPickerWorktree =>
          {
            ..model.chat_draft,
            worktree_picker_open: !model.chat_draft.worktree_picker_open,
          }
        ChatPickerAgent =>
          {
            ..model.chat_draft,
            agent_picker_open: !model.chat_draft.agent_picker_open,
          }
      }
      ({ ..model, chat_draft: draft, }, none)
    }
    ChatDraftPickerExpanded(picker, open) => {
      let draft = match picker {
        ChatPickerBot => { ..model.chat_draft, bot_picker_open: open, }
        ChatPickerProject => { ..model.chat_draft, project_picker_open: open, }
        ChatPickerWorkspace =>
          { ..model.chat_draft, workspace_picker_open: open, }
        ChatPickerWorktree =>
          { ..model.chat_draft, worktree_picker_open: open, }
        ChatPickerAgent => { ..model.chat_draft, agent_picker_open: open, }
      }
      ({ ..model, chat_draft: draft, }, none)
    }
    ChatCreateSubmit => {
      let draft = model.chat_draft
      let bot = bot_by_id(model.bots, draft.bot_id)
      let bot_name = match bot {
        Some(record) => bot_name(record)
        None => ""
      }
      if bot is None {
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Choose a Bot before creating a Chat.",
                "创建对话前请选择 Bot。",
              ),
            },
          },
          none,
        )
      } else if draft.agent_id == "" ||
        !bot_agents_loaded_for(model, draft.bot_id) ||
        agent_for_bot(model.bot_agents, draft.agent_id) is None {
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Choose an active Agent for this Bot; create one from the Bot page if none exists.",
                "请为此 Bot 选择一个可用的 Agent；若尚未创建，请先在 Bot 页面创建一个。",
              ),
            },
          },
          bot_agent_list_commands(model, draft.bot_id),
        )
      } else if draft.workspace_id == "" {
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Choose an open workspace so the Agent session can start.",
                "请选择已打开的工作区，以便启动智能体会话。",
              ),
            },
          },
          none,
        )
      } else if draft.create_worktree &&
        (match workspace_by_id(model.project.workspaces, draft.workspace_id) {
          Some(record) => record.root.trim() == ""
          None => true
        }) {
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Load the open workspace before creating an isolated worktree.",
                "创建隔离工作树前请先加载已打开的工作区。",
              ),
            },
          },
          [ProjectList],
        )
      } else if draft.worktree_id != "" &&
        (match worktree_by_id(model, draft.worktree_id) {
          Some(record) =>
            record.workspace_id != draft.workspace_id ||
            record.state != @contracts.WORKTREE_STATE_READY
          None => true
        }) {
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Choose a ready worktree from this workspace.",
                "请选择此工作区中已就绪的工作树。",
              ),
            },
          },
          [ProjectListWorktrees(draft.workspace_id)],
        )
      } else {
        let title = if draft.title.trim() == "" {
          if bot_name == "" {
            tr(model.lang, "New Chat", "新对话")
          } else {
            tr(model.lang, "Chat with ", "与 ") + bot_name
          }
        } else {
          draft.title
        }
        let org_id = match bot {
          Some(record) => record.org_id
          None => ""
        }
        let workspace_root = match
          workspace_by_id(model.project.workspaces, draft.workspace_id) {
          Some(record) => record.root
          None => ""
        }
        (
          {
            ..model,
            chat_draft: {
              ..draft,
              title,
              busy: true,
              message: tr(
                model.lang,
                "Creating the Chat and starting its Agent session...",
                "正在创建对话并启动智能体会话...",
              ),
            },
            chat_error: "",
            // Hand the form's Agent choice to the composer before the Chat
            // opens; the Chat projection itself has no Agent until a session
            // exists, so without this the selector falls back to the
            // placeholder as soon as the new Chat appears.
            chat_agent_choice: draft.agent_id,
          },
          [
            ChatCreate(
              draft.bot_id,
              title,
              draft.project_id,
              draft.agent_id,
              draft.workspace_id,
              org_id,
              workspace_root,
              draft.worktree_id,
              draft.create_worktree,
            ),
          ],
        )
      }
    }
    TriggersLoaded(records, now_ms) =>
      (
        {
          ..model,
          triggers: records,
          triggers_loaded: true,
          triggers_error: "",
          trigger_action_id: "",
          trigger_action_error: "",
          triggers_now_ms: now_ms,
          automations: automations_from_triggers(model.lang, records, now_ms),
        },
        none,
      )
    TriggersLoadError(message) =>
      ({ ..model, triggers_error: message, }, none)
    AutomationsRefresh => (
      { ..model, triggers_error: "", trigger_action_error: "", },
      [TriggerList],
    )
    TriggerDisableNow(trigger_id) =>
      match trigger_by_id(model.triggers, trigger_id) {
        Some(record) =>
          if model.trigger_action_id != trigger_id &&
            @contracts.trigger_state_of(record, model.triggers_now_ms) ==
              @contracts.TRIGGER_STATE_ACTIVE {
            (
              {
                ..model,
                trigger_action_id: trigger_id,
                trigger_action_error: "",
              },
              [TriggerDisable(trigger_id)],
            )
          } else {
            (model, none)
          }
        None => (model, none)
      }
    TriggerEnableNow(trigger_id, expected_version) =>
      match trigger_by_id(model.triggers, trigger_id) {
        Some(record) => {
          let can_enable = model.trigger_action_id != trigger_id &&
            !record.enabled &&
            !@contracts.trigger_is_expired_at(
              record.expires_at,
              model.triggers_now_ms,
            ) &&
            expected_version == record.version
          if can_enable {
            (
              {
                ..model,
                trigger_action_id: trigger_id,
                trigger_action_error: "",
              },
              [TriggerEnable(trigger_id, expected_version)],
            )
          } else {
            (model, none)
          }
        }
        None => (model, none)
      }
    TriggerChanged(record, now_ms) => {
      let records = triggers_with(model.triggers, record)
      (
        {
          ..model,
          triggers: records,
          triggers_loaded: true,
          triggers_error: "",
          triggers_now_ms: now_ms,
          automations: automations_from_triggers(model.lang, records, now_ms),
          trigger_action_id: if model.trigger_action_id == record.id {
            ""
          } else {
            model.trigger_action_id
          },
          trigger_action_error: "",
        },
        none,
      )
    }
    TriggerActionError(message) =>
      (
        {
          ..model,
          trigger_action_id: "",
          trigger_action_error: message,
        },
        none,
      )
    BotAgentsLoaded(bot_id, records) =>
      (
        {
          ..model,
          bot_agents: records,
          bot_agents_bot: bot_id,
          bot_agents_loaded: true,
          chat_draft: if bot_id == model.chat_draft.bot_id {
            let agent_id = if model.chat_draft.agent_id != "" &&
              agent_for_bot(records, model.chat_draft.agent_id) is Some(_) {
              model.chat_draft.agent_id
            } else {
              sole_selectable_agent_id(records)
            }
            { ..model.chat_draft, agent_id, }
          } else {
            model.chat_draft
          },
        },
        none,
      )
    AgentDraftName(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            name: value,
          },
        },
        none,
      )
    AgentDraftSoftware(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            software: value,
            software_picker_open: false,
          },
        },
        none,
      )
    AgentDraftLaunch(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            launch_kind: value,
          },
        },
        none,
      )
    AgentDraftCommand(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            command: value,
          },
        },
        none,
      )
    AgentDraftArgs(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            args: value,
          },
        },
        none,
      )
    AgentDraftSpecialty(value) =>
      (
        {
          ..model,
          agent_draft: {
            ..agent_draft_edited(model.agent_draft, model.lang),
            specialty: value,
          },
        },
        none,
      )
    AgentDraftSoftwarePicker(open) =>
      (
        {
          ..model,
          agent_draft: { ..model.agent_draft, software_picker_open: open, },
        },
        none,
      )
    BotAgentCreateSubmit => {
      let draft = model.agent_draft
      let bot = bot_by_id(model.bots, model.selected_bot)
      let bot_id = model.selected_bot
      if bot is None {
        (
          {
            ..model,
            agent_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Open a Bot before creating an Agent.",
                "创建 Agent 前请先打开一个 Bot。",
              ),
            },
          },
          none,
        )
      } else if draft.name.trim() == "" {
        (
          {
            ..model,
            agent_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Agent name is required.",
                "Agent 名称为必填项。",
              ),
            },
          },
          none,
        )
      } else if draft.software.trim() == "" {
        (
          {
            ..model,
            agent_draft: {
              ..draft,
              message: tr(
                model.lang,
                "Choose the Agent software.",
                "请选择 Agent 软件。",
              ),
            },
          },
          none,
        )
      } else if draft.launch_kind == @contracts.RUNTIME_LAUNCH_COMMAND &&
        draft.command.trim() == "" {
        (
          {
            ..model,
            agent_draft: {
              ..draft,
              message: tr(
                model.lang,
                "A command launch needs a runtime command.",
                "命令启动需要运行时命令。",
              ),
            },
          },
          none,
        )
      } else {
        let org_id = match bot {
          Some(record) => record.org_id
          None => ""
        }
        let has_pending = draft.pending_decision_bot == bot_id &&
          draft.pending_decision_id != ""
        let pending_decision_id = if has_pending {
          draft.pending_decision_id
        } else {
          ""
        }
        let pending_agent_id = if has_pending { draft.pending_agent_id } else { "" }
        let pending_agent_created_at = if has_pending {
          draft.pending_agent_created_at
        } else {
          ""
        }
        let (command, args) = agent_launch_defaults(
          draft.software,
          draft.launch_kind,
          draft.command,
          split_command_args(draft.args),
        )
        (
          {
            ..model,
            agent_draft: {
              ..draft,
              busy: true,
              message: tr(
                model.lang,
                "Creating the Agent...",
                "正在创建 Agent...",
              ),
            },
          },
          [
            BotAgentCreate(
              bot_id,
              org_id,
              draft.name,
              draft.software,
              draft.launch_kind,
              args,
              command,
              draft.specialty,
              pending_decision_id,
              pending_agent_id,
              pending_agent_created_at,
            ),
          ],
        )
      }
    }
    BotAgentMutated(record) => {
      let deleted = record.state == @contracts.AGENT_LIFECYCLE_DELETED
      let message_state = if record.state == "" {
        @contracts.AGENT_LIFECYCLE_ACTIVE
      } else {
        record.state
      }
      let message_suffix = if deleted {
        tr(model.lang, " · Agent deleted", " · Agent 已删除")
      } else {
        tr(model.lang, " · Agent saved", " · Agent 已保存")
      }
      let mut agents = model.bot_agents
      if record.bot_id == model.bot_agents_bot {
        let out : Array[@contracts.AgentRecord] = []
        let mut replaced = false
        for current in agents {
          if current.id == record.id {
            if !deleted {
              out.push(record)
            }
            replaced = true
          } else {
            out.push(current)
          }
        }
        if !replaced && !deleted {
          out.push(record)
        }
        agents = out
      }
      (
        {
          ..model,
          bot_agents: agents,
          agent_draft: {
            ..model.agent_draft,
            name: "",
            command: "",
            args: "",
            specialty: "",
            busy: false,
            message: message_state + message_suffix,
            pending_decision_id: "",
            pending_decision_bot: "",
            pending_agent_id: "",
            pending_agent_created_at: "",
          },
          chat_notice: if deleted {
            tr(model.lang, "Agent deleted", "Agent 已删除")
          } else {
            tr(model.lang, "Agent record updated", "Agent 记录已更新")
          },
        },
        bot_agent_list_commands(model, model.selected_bot),
      )
    }
    BotAgentCreationPending(bot_id, decision_id, requested_agent_id, requested_created_at) => {
      if model.selected_bot == bot_id && bot_by_id(model.bots, bot_id) is Some(_) {
        (
          {
            ..model,
            agent_draft: {
              ..model.agent_draft,
              busy: false,
              pending_decision_id: decision_id,
              pending_decision_bot: bot_id,
              pending_agent_id: requested_agent_id,
              pending_agent_created_at: requested_created_at,
              message: tr(
                model.lang,
                "Approval requested (" +
                decision_id +
                "). Open Today → Approvals, approve this Agent creation, then press Create Agent again.",
                "已请求批准（" +
                decision_id +
                "）。请在「今日 → 审批」中批准此 Agent 创建，然后再次点击创建 Agent。",
              ),
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    }
    BotPolicyDraftPolicy(policy) =>
      (
        {
          ..model,
          bot_policy_draft: {
            ..bot_policy_draft_editable(model),
            create_policy: policy,
            notice: "",
            error: "",
          },
        },
        none,
      )
    BotPolicyDraftAgentCountCap(value) =>
      (
        {
          ..model,
          bot_policy_draft: {
            ..bot_policy_draft_editable(model),
            agent_count_cap: value,
            notice: "",
            error: "",
          },
        },
        none,
      )
    BotPolicyDraftAgentConcurrencyCap(value) =>
      (
        {
          ..model,
          bot_policy_draft: {
            ..bot_policy_draft_editable(model),
            agent_concurrency_cap: value,
            notice: "",
            error: "",
          },
        },
        none,
      )
    BotPolicyDraftAllowlist(value) =>
      (
        {
          ..model,
          bot_policy_draft: {
            ..bot_policy_draft_editable(model),
            allowlist: value,
            notice: "",
            error: "",
          },
        },
        none,
      )
    BotPolicySave => {
      let draft = bot_policy_draft_editable(model)
      match bot_by_id(model.bots, model.selected_bot) {
        Some(bot) => {
          let policy = draft.create_policy
          let policy_known = policy == @contracts.BOT_CREATE_POLICY_AUTO ||
            policy == @contracts.BOT_CREATE_POLICY_ASK ||
            policy == @contracts.BOT_CREATE_POLICY_OFF
          if !policy_known {
            (
              {
                ..model,
                bot_policy_draft: {
                  ..draft,
                  busy: false,
                  notice: "",
                  error: tr(
                    model.lang,
                    "Choose Auto, Ask or Off before saving.",
                    "保存前请选择自动、询问或关闭。",
                  ),
                },
              },
              none,
            )
          } else {
            let count_cap = @string.parse_int(draft.agent_count_cap.trim().to_owned()) catch {
              _ => -1
            }
            let concurrency_cap = @string.parse_int(draft.agent_concurrency_cap.trim().to_owned()) catch {
              _ => -1
            }
            if count_cap < 0 || concurrency_cap < 0 {
              (
                {
                  ..model,
                  bot_policy_draft: {
                    ..draft,
                    bot_id: bot.id,
                    busy: false,
                    notice: "",
                    error: tr(
                      model.lang,
                      "Caps must be whole numbers, 0 or greater.",
                      "上限必须是大于等于 0 的整数。",
                    ),
                  },
                },
                none,
              )
            } else {
              let allowlist = parse_software_allowlist(draft.allowlist)
              (
                {
                  ..model,
                  bot_policy_draft: {
                    ..draft,
                    bot_id: bot.id,
                    busy: true,
                    notice: tr(
                      model.lang,
                      "Saving the creation policy...",
                      "正在保存创建策略...",
                    ),
                    error: "",
                  },
                },
                [
                  BotPolicyUpdate(
                    bot.id,
                    policy,
                    count_cap,
                    concurrency_cap,
                    allowlist,
                  ),
                ],
              )
            }
          }
        }
        None => (
          {
            ..model,
            bot_policy_draft: {
              ..draft,
              busy: false,
              notice: "",
              error: tr(
                model.lang,
                "Open a Bot before changing its creation policy.",
                "更改创建策略前请先打开一个 Bot。",
              ),
            },
          },
          none,
        )
      }
    }
    BotPolicyMutated(record) => {
      let bots = bots_with(model.bots, record)
      let policy_draft = if record.id == model.selected_bot ||
        model.bot_policy_draft.bot_id == record.id {
        let fresh = BotPolicyDraft::from_bot(record)
        {
          ..fresh,
          notice: tr(
            model.lang,
            "Creation policy saved.",
            "创建策略已保存。",
          ),
        }
      } else {
        model.bot_policy_draft
      }
      let had_pending = record.id == model.selected_bot &&
        model.agent_draft.pending_decision_bot == record.id &&
        model.agent_draft.pending_decision_id != ""
      let agent_draft = if had_pending {
        {
          ..model.agent_draft,
          pending_decision_id: "",
          pending_decision_bot: "",
          pending_agent_id: "",
          pending_agent_created_at: "",
          message: tr(
            model.lang,
            "Creation policy changed. Press Create Agent to request a fresh approval if needed.",
            "创建策略已变更。如需创建，请再次点击创建 Agent 以请求新的批准。",
          ),
        }
      } else {
        model.agent_draft
      }
      (
        {
          ..model,
          bots,
          bot_policy_draft: policy_draft,
          agent_draft,
          chat_notice: tr(
            model.lang,
            "Creation policy updated",
            "创建策略已更新",
          ),
        },
        none,
      )
    }
    BotPolicyError(message) => {
      let draft = bot_policy_draft_editable(model)
      (
        {
          ..model,
          bot_policy_draft: {
            ..draft,
            busy: false,
            notice: "",
            error: message,
          },
        },
        none,
      )
    }
    SuspendBotAgent(agent_id) =>
      (
        {
          ..model,
          chat_notice: tr(
            model.lang,
            "Suspending Agent...",
            "正在暂停 Agent...",
          ),
        },
        [BotAgentSuspend(agent_id, "owner request")],
      )
    RetireBotAgent(agent_id) =>
      (
        {
          ..model,
          chat_notice: tr(
            model.lang,
            "Retiring Agent...",
            "正在停用 Agent...",
          ),
        },
        [BotAgentRetire(agent_id, "owner request")],
      )
    DeleteBotAgent(agent_id) =>
      (
        {
          ..model,
          chat_notice: tr(
            model.lang,
            "Deleting Agent...",
            "正在删除 Agent...",
          ),
        },
        [BotAgentDelete(agent_id, "owner request")],
      )
    BotProjectFilter(project_id) =>
      (
        {
          ..model,
          bot_project_filter: project_id,
          bot_project_filter_open: false,
        },
        [ChatList("", "")],
      )
    BotProjectFilterPicker(open) =>
      ({ ..model, bot_project_filter_open: open, }, none)
    SelectProject(project_id) =>
      (
        {
          ..model,
          page: Manage,
          manage_tab: ManageProjects,
          project: {
            ..model.project,
            selected_project: project_id,
            project_picker_open: false,
            chat_bot_filter: "",
            chat_bot_picker_open: false,
          },
          route_target: RouteProjects(project_id),
          route_note: "",
        },
        [ProjectMembershipList, ChatList("", "")],
      )
    ProjectCatalogLoaded(records) => {
      let route_project = match model.route_target {
        RouteProjects(id) => id
        _ => ""
      }
      let mut selected = model.project.selected_project
      if route_project != "" && project_by_id(records, route_project) is Some(_) {
        selected = route_project
      } else if selected != "" && project_by_id(records, selected) is None {
        selected = ""
      }
      if selected == "" && !records.is_empty() {
        selected = records[0].id
      }
      let route_target = match model.route_target {
        RouteProjects(id) if id != "" && project_by_id(records, id) is None =>
          RouteProjects("")
        _ => model.route_target
      }
      (
        {
          ..model,
          project: {
            ..model.project,
            projects: records,
            projects_loaded: true,
            selected_project: selected,
          },
          route_target,
        },
        if selected == "" {
          none
        } else {
          [ChatList("", "")]
        },
      )
    }
    ProjectCatalogPicker(open) =>
      (
        { ..model, project: { ..model.project, project_picker_open: open, }, },
        none,
      )
    ProjectMembershipsLoaded(records) => {
      let active : Array[@contracts.ProjectMembership] = []
      for record in records {
        if project_membership_is_active(record) {
          active.push(record)
        }
      }
      let next = {
        ..model,
        project_memberships: active,
        project_memberships_loaded: true,
        project_membership_message: "",
      }
      (reconcile_chat_draft_membership(next), none)
    }
    ProjectMembershipAdded(record) => {
      let next = {
        ..model,
        project_memberships: memberships_with(model.project_memberships, record),
        project_memberships_loaded: true,
        project_membership_message: tr(
          model.lang,
          "Project membership added: " +
          membership_bot_label(model, record.bot_id) +
          " · " +
          membership_project_label(model, record.project_id),
          "已添加项目成员：" +
          membership_bot_label(model, record.bot_id) +
          " · " +
          membership_project_label(model, record.project_id),
        ),
      }
      (
        reconcile_chat_draft_membership(next),
        [ProjectMembershipList, ChatList("", "")],
      )
    }
    ProjectMembershipRemoved(record) => {
      let next = {
        ..model,
        project_memberships: memberships_without(
          model.project_memberships,
          record.project_id,
          record.bot_id,
        ),
        project_memberships_loaded: true,
        project_membership_message: tr(
          model.lang,
          "Project membership removed: " +
          membership_bot_label(model, record.bot_id) +
          " · " +
          membership_project_label(model, record.project_id),
          "已移除项目成员：" +
          membership_bot_label(model, record.bot_id) +
          " · " +
          membership_project_label(model, record.project_id),
        ),
      }
      (
        reconcile_chat_draft_membership(next),
        [ProjectMembershipList, ChatList("", "")],
      )
    }
    AddProjectMembership(project_id, bot_id) =>
      (
        { ..model, project_membership_message: "", },
        [ProjectMembershipAdd(project_id, bot_id)],
      )
    RemoveProjectMembership(project_id, bot_id) =>
      (
        { ..model, project_membership_message: "", },
        [ProjectMembershipRemove(project_id, bot_id, "owner request")],
      )
    ProjectMembershipError(message) =>
      ({ ..model, project_membership_message: message, }, none)
    ProjectChatBotFilter(bot_id) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            chat_bot_filter: bot_id,
            chat_bot_picker_open: false,
          },
        },
        [ChatList("", "")],
      )
    ProjectChatBotPicker(open) =>
      (
        { ..model, project: { ..model.project, chat_bot_picker_open: open, }, },
        none,
      )
    RouteArrived(target) => {
      let mut page = model.page
      let route_target = target
      let mut selected_chat = model.selected_chat
      let mut selected_bot = model.selected_bot
      let mut selected_project = model.project.selected_project
      match target {
        RouteWorkroom => {
          page = Workroom
          selected_chat = ""
        }
        RouteChat(id) => {
          page = Workroom
          selected_chat = id
        }
        RouteBot(id) => {
          page = BotDetail
          selected_bot = if id == "" {
            active_bot_identity(model).id
          } else {
            id
          }
        }
        RouteProjects(_) => page = Manage
      }
      match target {
        RouteProjects(id) =>
          selected_project = if id == "" { selected_project } else { id }
        _ => ()
      }
      match target {
        RouteChat(id) =>
          selected_bot = match chat_by_id(model.chats, id) {
            Some(chat) => chat.bot_id
            None => selected_bot
          }
        _ => ()
      }
      let commands : Array[MachineCommand] = match target {
        RouteChat(id) =>
          [
            BotList,
            ChatList("", ""),
            ProjectCatalog,
            ProjectMembershipList,
            ChatGet(id),
          ]
        RouteBot(_) => {
          let commands = [
            BotList,
            ChatList("", ""),
            ProjectCatalog,
            ProjectMembershipList,
          ]
          if bot_projection_exists(model, selected_bot) {
            commands.push(BotAgentList(selected_bot))
            commands.push(TriggerList)
            commands.push(BotRecentOutputs(selected_bot))
            commands.push(BotMemoryRead(selected_bot))
          }
          commands
        }
        RouteProjects(_) =>
          [ProjectCatalog, ProjectMembershipList, BotList, ChatList("", "")]
        RouteWorkroom =>
          [BotList, ChatList("", ""), ProjectCatalog, ProjectMembershipList]
      }
      let bot_outputs = match target {
        RouteBot(_) =>
          if bot_projection_exists(model, selected_bot) {
            bot_outputs_begin(model, selected_bot)
          } else {
            model.bot_outputs
          }
        _ => model.bot_outputs
      }
      let bot_memory = match target {
        RouteBot(_) =>
          if bot_projection_exists(model, selected_bot) {
            bot_memory_begin(model, selected_bot)
          } else {
            bot_memory_without_host(selected_bot)
          }
        _ => model.bot_memory
      }
      (
        {
          ..model,
          page,
          manage_tab: match target {
            RouteProjects(_) => ManageProjects
            _ => model.manage_tab
          },
          selected_chat,
          selected_bot,
          bot_outputs,
          bot_memory,
          project: { ..model.project, selected_project, },
          composing_new_chat: false,
          chat_get_chat: match target {
            RouteChat(id) => id
            _ => model.chat_get_chat
          },
          chat_error: "",
          route_target,
          route_note: "",
          scroll_epoch: model.scroll_epoch + 1,
        },
        commands,
      )
    }
    SetTheme(mode) => ({ ..model, theme_mode: mode, }, none)
    ThemeChoiceStored(status) =>
      (
        {
          ..model,
          theme_note: match status {
            ThemeSaveOk => ""
            ThemeSaveFailed(message) =>
              tr(
                model.lang,
                "Appearance not saved: ",
                "外观偏好未保存：",
              ) +
              message
          },
        },
        none,
      )
    SetLanguage(lang) =>
      (
        {
          ..model,
          lang,
          automations: automations_from_triggers(
            lang,
            model.triggers,
            model.triggers_now_ms,
          ),
        },
        none,
      )
    LanguageStored(status) =>
      (
        {
          ..model,
          lang_note: match status {
            LanguageSaveOk => ""
            LanguageSaveFailed(message) =>
              tr(model.lang, "Language not saved: ", "语言偏好未保存：") +
              message
          },
        },
        none,
      )
    HoverRow(key, hovered) =>
      (
        {
          ..model,
          hover_row: if hovered {
            key
          } else if model.hover_row == key {
            ""
          } else {
            model.hover_row
          },
        },
        none,
      )
    LinkConnecting => {
      let host = { ..model.host, link: Connecting, last_error: "", }
      ({ ..model, host, }, none)
    }
    LinkOnline(snapshot) => {
      let host = {
        ..model.host,
        link: Online,
        host_id: snapshot.host_id,
        version: snapshot.version,
        ws_url: snapshot.ws_url,
        token_status: snapshot.token_status,
        state_dir: if snapshot.state_dir == "" {
          model.host.state_dir
        } else {
          snapshot.state_dir
        },
        event_seq: snapshot.event_seq,
        last_error: "",
      }
      // A reconnect may miss Decision transitions while the desktop was away.
      // Inbox needs the full history; every other page keeps the pending queue
      // that feeds the owner-waiting rails.
      let commands = if model.page == Inbox {
        [DecisionList("")]
      } else {
        [DecisionList(@contracts.DECISION_STATUS_PENDING)]
      }
      ({ ..model, host, }, commands)
    }
    LinkOffline(reason) => {
      let host = { ..model.host, link: Offline, last_error: reason, }
      ({ ..model, host, }, none)
    }
    EventArrived(event_type, seq) => {
      let host = {
        ..model.host,
        event_seq: seq,
        event_count: model.host.event_count + 1,
        last_event: event_type,
      }
      // Task/Run/Artifact/Decision events keep the board and the Activity
      // list live; heartbeats and terminal chatter do not wake the worker.
      let relevant = event_type.has_prefix("task.") ||
        event_type.has_prefix("run.") ||
        event_type.has_prefix("artifact.") ||
        event_type.has_prefix("decision.") ||
        event_type.has_prefix("project.")
      let commands = if relevant {
        let since = if seq > 1L { seq - 1L } else { 0L }
        [TaskRefresh(since)]
      } else {
        none
      }
      // Decision transitions refresh the owner queue. The Inbox page shows
      // pending/answered/expired history; other pages only need pending rows
      // for their waiting-on-owner surfaces.
      if event_type == @contracts.EVENT_DECISION_REQUESTED ||
        event_type == @contracts.EVENT_DECISION_RESPONDED ||
        event_type == @contracts.EVENT_DECISION_EXPIRED {
        let decision_status = if model.page == Inbox {
          ""
        } else {
          @contracts.DECISION_STATUS_PENDING
        }
        commands.push(DecisionList(decision_status))
      }
      // Bot/Chat projections are filled by their own RPCs; a create or
      // lifecycle event from any window must refresh them or the sidebar keeps
      // showing the projection it read at connect time.
      if event_type.has_prefix("bot.") {
        commands.push(BotList)
        commands.push(ChatList("", ""))
      } else if event_type.has_prefix("chat.") {
        commands.push(ChatList("", ""))
      }
      // A saved output event must refresh the open Bot home rail too, not
      // only Today; the projection is scoped so another Bot's output never
      // lands in this rail.
      if event_type.has_prefix("artifact.") &&
        model.page == BotDetail &&
        model.bot_tab == BotHome {
        let selected = if model.selected_bot != "" {
          model.selected_bot
        } else {
          active_bot_identity(model).id
        }
        if bot_projection_exists(model, selected) {
          commands.push(BotRecentOutputs(selected))
        }
      }
      // A Bot memory write refreshes the open Memory tab/rail too, scoped to
      // the selected Bot so another Bot's write never lands in this editor.
      if event_type.has_prefix("bot.memory.") &&
        model.page == BotDetail &&
        (model.bot_tab == BotHome || model.bot_tab == BotMemory) {
        let selected = if model.selected_bot != "" {
          model.selected_bot
        } else {
          active_bot_identity(model).id
        }
        if bot_projection_exists(model, selected) {
          commands.push(BotMemoryRead(selected))
        }
      }
      ({ ..model, host, }, commands)
    }
    MachinesLoaded(records) => {
      let machines : Array[@contracts.MachineRecord] = []
      for record in records {
        machines.push(record)
      }
      sort_machines(machines)
      ({ ..model, machines, machines_loaded: true, }, none)
    }
    MachineUpserted(record) =>
      (
        {
          ..model,
          machines: machines_with(model.machines, record),
          machines_loaded: true,
        },
        none,
      )
    MachineRemoved(machine_id) =>
      (
        { ..model, machines: machines_without(model.machines, machine_id), },
        none,
      )
    MachineNotice(text) =>
      ({ ..model, machine_message: text, machine_busy: "", }, none)
    MachineError(text) =>
      ({ ..model, machine_message: text, machine_busy: "", }, none)
    DraftName(value) =>
      ({ ..model, draft: { ..model.draft, name: value, }, }, none)
    DraftHost(value) =>
      ({ ..model, draft: { ..model.draft, host: value, }, }, none)
    DraftPort(value) =>
      ({ ..model, draft: { ..model.draft, port: value, }, }, none)
    DraftUser(value) =>
      ({ ..model, draft: { ..model.draft, user: value, }, }, none)
    DraftIdentity(value) =>
      ({ ..model, draft: { ..model.draft, identity: value, }, }, none)
    DraftKnownHosts(value) =>
      ({ ..model, draft: { ..model.draft, known_hosts_file: value, }, }, none)
    DraftUseConfig(value) =>
      ({ ..model, draft: { ..model.draft, use_ssh_config: value, }, }, none)
    DraftCleared =>
      ({ ..model, draft: MachineDraft::new(), machine_busy: "", }, none)
    CycleDraftPolicy =>
      (
        {
          ..model,
          draft: {
            ..model.draft,
            host_key_policy: next_host_key_policy(model.draft.host_key_policy),
          },
        },
        none,
      )
    SubmitMachine => {
      let draft = model.draft
      let host = draft.host.trim().to_owned()
      let port = @string.parse_int(draft.port.trim().to_owned()) catch {
        _ => 0
      }
      if host == "" {
        (
          {
            ..model,
            machine_message: tr(
              model.lang,
              "add failed: host is required",
              "添加失败：主机为必填项",
            ),
          },
          none,
        )
      } else if port <= 0 || port > 65_535 {
        (
          {
            ..model,
            machine_message: tr(
              model.lang,
              "add failed: port must be 1-65535",
              "添加失败：端口必须在 1-65535 之间",
            ),
          },
          none,
        )
      } else {
        let name = if draft.name.trim() == "" { host } else { draft.name }
        let next_draft = { ..draft, name, host, }
        (
          {
            ..model,
            draft: next_draft,
            machine_busy: "add",
            machine_message: tr(model.lang, "adding ", "正在添加 ") +
            host +
            "...",
          },
          [AddMachine(next_draft)],
        )
      }
    }
    ProbeMachine(machine_id) =>
      (
        {
          ..model,
          machine_busy: machine_id,
          machine_message: tr(model.lang, "probing ", "正在探测 ") +
          machine_id +
          "...",
        },
        [ProbeMachine(machine_id)],
      )
    RemoveMachine(machine_id) =>
      (
        {
          ..model,
          machine_busy: machine_id,
          machine_message: tr(model.lang, "removing ", "正在移除 ") +
          machine_id +
          "...",
        },
        [RemoveMachine(machine_id)],
      )
    MachineUseForWorkspace(machine_id) => {
      let name = machine_name_for(model, machine_id)
      (
        {
          ..model,
          page: Manage,
          manage_tab: ManageProjects,
          route_target: RouteProjects(model.project.selected_project),
          hover_row: "",
          scroll_epoch: model.scroll_epoch + 1,
          project: {
            ..model.project,
            machine_id,
            machine_picker_open: false,
            message: tr(
              model.lang,
              "Remote target selected: " +
              name +
              ". Enter an absolute root and open it.",
              "已选择远程目标：" + name + "。请输入绝对根目录并打开。",
            ),
          },
        },
        [
          ProjectList,
          ProjectCatalog,
          BotList,
          ChatList("", ""),
          RefreshMachines,
        ],
      )
    }
    RefreshMachines => ({ ..model, machine_message: "", }, [RefreshMachines])
    ProjectOpen => {
      let root = model.project.root.trim().to_owned()
      if root == "" {
        (
          {
            ..model,
            project: {
              ..model.project,
              message: tr(
                model.lang,
                "root is required (absolute path)",
                "根目录为必填项（绝对路径）",
              ),
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            project: {
              ..model.project,
              root,
              busy: true,
              message: tr(model.lang, "opening ", "正在打开 ") +
              root +
              "...",
            },
          },
          [OpenProject(model.project.machine_id, root)],
        )
      }
    }
    ProjectRoot(value) =>
      ({ ..model, project: { ..model.project, root: value, }, }, none)
    ProjectMachine(value) =>
      ({ ..model, project: { ..model.project, machine_id: value, }, }, none)
    ProjectMachineSelect(value) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            machine_id: value,
            machine_picker_open: false,
          },
        },
        none,
      )
    ProjectMachinePicker(open) =>
      (
        { ..model, project: { ..model.project, machine_picker_open: open, }, },
        none,
      )
    ProjectMachineToggle =>
      (
        {
          ..model,
          project: {
            ..model.project,
            machine_picker_open: !model.project.machine_picker_open,
          },
        },
        none,
      )
    ProjectAdvanced(open) =>
      ({ ..model, project: { ..model.project, advanced: open, }, }, none)
    ProjectOpened(record) => {
      let same_workspace = match model.project.workspace {
        Some(current) => current.id == record.id
        None => false
      }
      let workspaces : Array[@contracts.WorkspaceRecord] = []
      let mut replaced = false
      for existing in model.project.workspaces {
        if existing.id == record.id {
          workspaces.push(record)
          replaced = true
        } else {
          workspaces.push(existing)
        }
      }
      if !replaced {
        workspaces.push(record)
      }
      let commands : Array[MachineCommand] = if !same_workspace &&
        model.project.terminal_id != "" {
        [ProjectCloseTerminal(model.project.terminal_id)]
      } else {
        none
      }
      let opened = {
        ..model,
        project: {
          ..model.project,
          workspace: Some(record),
          workspaces: sort_workspaces(workspaces),
          workspaces_loaded: true,
          entries: [],
          dir_entries: [],
          expanded_dirs: [],
          selected: "",
          content: "",
          dirty: false,
          status_text: "",
          diff_text: "",
          terminal_id: if same_workspace {
            model.project.terminal_id
          } else {
            ""
          },
          terminal_text: if same_workspace {
            model.project.terminal_text
          } else {
            ""
          },
          terminal_cursor: if same_workspace {
            model.project.terminal_cursor
          } else {
            0L
          },
          terminal_focus: if same_workspace {
            model.project.terminal_focus
          } else {
            false
          },
          terminal_state: if same_workspace {
            model.project.terminal_state
          } else {
            TerminalClosed
          },
          terminal_eof: if same_workspace {
            model.project.terminal_eof
          } else {
            false
          },
          terminal_error: if same_workspace {
            model.project.terminal_error
          } else {
            ""
          },
          terminal_read_in_flight: if same_workspace {
            model.project.terminal_read_in_flight
          } else {
            false
          },
          terminal_target_rows: if same_workspace {
            model.project.terminal_target_rows
          } else {
            0
          },
          terminal_target_cols: if same_workspace {
            model.project.terminal_target_cols
          } else {
            0
          },
          terminal_pty_rows: if same_workspace {
            model.project.terminal_pty_rows
          } else {
            0
          },
          terminal_pty_cols: if same_workspace {
            model.project.terminal_pty_cols
          } else {
            0
          },
          terminal_emulator: if same_workspace {
            model.project.terminal_emulator
          } else {
            terminal_new_emulator()
          },
          busy: false,
          message: tr(model.lang, "opened ", "已打开 ") + record.root,
        },
      }
      (apply_workspace_defaults(opened, opened.project.workspaces), commands)
    }
    ProjectWorkspaces(records) => {
      let sorted = sort_workspaces(records)
      let loaded = {
        ..model,
        project: {
          ..model.project,
          workspaces: sorted,
          workspaces_loaded: true,
        },
      }
      let applied = apply_workspace_defaults(loaded, sorted)
      let workspace_id = if applied.composing_new_chat {
        applied.chat_draft.workspace_id
      } else {
        ""
      }
      (
        applied,
        if workspace_id != "" && !worktrees_loaded_for(applied, workspace_id) {
          [ProjectListWorktrees(workspace_id)]
        } else {
          none
        },
      )
    }
    ProjectSelectWorkspace(workspace_id) =>
      match workspace_by_id(model.project.workspaces, workspace_id) {
        Some(record) =>
          (
            {
              ..model,
              project: {
                ..model.project,
                machine_id: record.machine_id,
                root: record.root,
                busy: true,
                message: tr(model.lang, "restoring ", "正在恢复 ") +
                record.root +
                "...",
              },
            },
            [OpenProject(record.machine_id, record.root)],
          )
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(model.lang, "workspace ", "工作区 ") +
                workspace_id +
                tr(model.lang, " is no longer open", " 已不再打开"),
              },
            },
            none,
          )
      }
    ProjectEntries(entries) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            entries: sort_entries(entries),
            busy: false,
          },
        },
        none,
      )
    ProjectDirEntries(path, entries) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            entries: if path == "" {
              sort_entries(entries)
            } else {
              model.project.entries
            },
            dir_entries: if path == "" {
              model.project.dir_entries
            } else {
              project_dirs_with(model.project.dir_entries, path, entries)
            },
            busy: false,
          },
        },
        none,
      )
    ProjectToggleDir(path) => {
      let opening = !project_dir_expanded(model, path)
      let should_load = opening && !project_dir_loaded(model, path)
      (
        {
          ..model,
          project: {
            ..model.project,
            expanded_dirs: project_dirs_toggled(
              model.project.expanded_dirs,
              path,
            ),
            busy: if should_load { true } else { model.project.busy },
            message: if should_load {
              tr(model.lang, "listing ", "正在列出 ") + path + "..."
            } else {
              model.project.message
            },
          },
        },
        if should_load {
          match model.project.workspace {
            Some(record) => [ProjectListFiles(record.id, path)]
            None => none
          }
        } else {
          none
        },
      )
    }
    ProjectExpandDir(path) =>
      if project_dir_expanded(model, path) {
        (model, none)
      } else {
        let should_load = !project_dir_loaded(model, path)
        (
          {
            ..model,
            project: {
              ..model.project,
              expanded_dirs: project_dirs_toggled(
                model.project.expanded_dirs,
                path,
              ),
              busy: if should_load { true } else { model.project.busy },
              message: if should_load {
                tr(model.lang, "listing ", "正在列出 ") + path + "..."
              } else {
                model.project.message
              },
            },
          },
          if should_load {
            match model.project.workspace {
              Some(record) => [ProjectListFiles(record.id, path)]
              None => none
            }
          } else {
            none
          },
        )
      }
    ProjectFile(path, content) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            selected: path,
            content,
            dirty: false,
            busy: false,
            message: "",
          },
        },
        none,
      )
    ProjectStatus(text) =>
      ({ ..model, project: { ..model.project, status_text: text, }, }, none)
    ProjectDiff(text) =>
      ({ ..model, project: { ..model.project, diff_text: text, }, }, none)
    ProjectDraft(content) =>
      ({ ..model, project: { ..model.project, content, dirty: true, }, }, none)
    ProjectNotice(text) =>
      (
        { ..model, project: { ..model.project, message: text, busy: false, }, },
        none,
      )
    ProjectError(text) =>
      (
        { ..model, project: { ..model.project, message: text, busy: false, }, },
        none,
      )
    ProjectSelectFile(path) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            selected: path,
            content: "",
            dirty: false,
            diff_text: "",
          },
        },
        none,
      )
    ProjectOpenDir(path) =>
      match model.project.workspace {
        Some(record) =>
          (
            {
              ..model,
              project: {
                ..model.project,
                busy: true,
                message: tr(model.lang, "listing...", "正在列出..."),
              },
            },
            [ProjectListFiles(record.id, path)],
          )
        None => (model, none)
      }
    ProjectOpenFile(path) =>
      (
        {
          ..model,
          project: {
            ..model.project,
            selected: path,
            content: "",
            dirty: false,
            diff_text: "",
            busy: true,
            message: tr(model.lang, "reading ", "正在读取 ") + path + "...",
          },
        },
        match model.project.workspace {
          Some(record) => [ProjectReadFile(record.id, path)]
          None => none
        },
      )
    ProjectSaveFile =>
      match model.project.workspace {
        Some(record) =>
          if model.project.selected == "" {
            (
              {
                ..model,
                project: {
                  ..model.project,
                  message: tr(
                    model.lang,
                    "select a file first",
                    "请先选择一个文件",
                  ),
                },
              },
              none,
            )
          } else {
            (
              {
                ..model,
                project: {
                  ..model.project,
                  busy: true,
                  message: tr(model.lang, "saving...", "正在保存..."),
                },
              },
              [
                ProjectWriteFile(
                  record.id,
                  model.project.selected,
                  model.project.content,
                ),
              ],
            )
          }
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(
                  model.lang,
                  "open a project first",
                  "请先打开一个项目",
                ),
              },
            },
            none,
          )
      }
    BotRefresh => ({ ..model, bots_error: "", }, [BotList, ChatList("", "")])
    ProjectRefresh =>
      match model.project.workspace {
        Some(record) =>
          (
            {
              ..model,
              project: {
                ..model.project,
                busy: true,
                message: tr(model.lang, "refreshing...", "正在刷新..."),
              },
            },
            [
              ProjectList,
              ProjectListFiles(record.id, ""),
              ProjectGitStatus(record.id),
              ProjectListWorktrees(record.id),
            ],
          )
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(
                  model.lang,
                  "refreshing projects...",
                  "正在刷新项目...",
                ),
              },
            },
            [ProjectList],
          )
      }
    ProjectRefreshDiff =>
      match model.project.workspace {
        Some(record) =>
          if model.project.selected == "" {
            (model, none)
          } else {
            (model, [ProjectGitDiff(record.id, model.project.selected)])
          }
        None => (model, none)
      }
    ProjectTerminalFocus =>
      match model.project.workspace {
        Some(record) => {
          let should_open = model.project.terminal_id == "" &&
            model.project.terminal_state == TerminalClosed
          let (target_rows, target_cols) = terminal_target_size(model)
          let resize = if should_open {
            None
          } else {
            terminal_resize_command(model, target_rows, target_cols)
          }
          let commands : Array[MachineCommand] = if should_open {
            [ProjectOpenTerminal(record.id, target_rows, target_cols)]
          } else {
            match resize {
              Some(command) => [command]
              None => none
            }
          }
          let emulator = if should_open {
            terminal_emulator_for_size(target_rows, target_cols)
          } else {
            terminal_emulator_fit(
              model.project.terminal_emulator,
              target_rows,
              target_cols,
            )
          }
          (
            {
              ..model,
              page: Manage,
              manage_tab: ManageProjects,
              scroll_epoch: model.scroll_epoch + 1,
              project: {
                ..model.project,
                terminal_focus: true,
                terminal_state: if should_open {
                  TerminalOpening
                } else {
                  model.project.terminal_state
                },
                terminal_target_rows: target_rows,
                terminal_target_cols: target_cols,
                terminal_viewport_pending: false,
                terminal_pty_rows: if should_open || resize is Some(_) {
                  target_rows
                } else {
                  model.project.terminal_pty_rows
                },
                terminal_pty_cols: if should_open || resize is Some(_) {
                  target_cols
                } else {
                  model.project.terminal_pty_cols
                },
                terminal_emulator: emulator,
                // Re-entering the focused view must not overlap a read that
                // was already in flight when the user left the page.
                terminal_read_in_flight: model.project.terminal_read_in_flight,
              },
            },
            commands,
          )
        }
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(
                  model.lang,
                  "open a project first",
                  "请先打开一个项目",
                ),
              },
            },
            none,
          )
      }
    ProjectTerminalBack =>
      (
        {
          ..model,
          project: { ..model.project, terminal_focus: false, },
          scroll_epoch: model.scroll_epoch + 1,
        },
        none,
      )
    ProjectTerminalReconnect => {
      let old_session = model.project.terminal_id
      let commands : Array[MachineCommand] = []
      if old_session != "" {
        commands.push(ProjectCloseTerminal(old_session))
      }
      match model.project.workspace {
        Some(record) => {
          let (target_rows, target_cols) = terminal_target_size(model)
          commands.push(
            ProjectOpenTerminal(record.id, target_rows, target_cols),
          )
          (
            {
              ..model,
              page: Manage,
              manage_tab: ManageProjects,
              project: {
                ..model.project,
                terminal_id: "",
                terminal_text: "",
                terminal_cursor: 0L,
                terminal_focus: true,
                terminal_state: TerminalOpening,
                terminal_eof: false,
                terminal_error: "",
                terminal_read_in_flight: false,
                terminal_target_rows: target_rows,
                terminal_target_cols: target_cols,
                terminal_viewport_pending: false,
                terminal_pty_rows: target_rows,
                terminal_pty_cols: target_cols,
                terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
                terminal_emulator: terminal_emulator_for_size(
                  target_rows, target_cols,
                ),
              },
            },
            commands,
          )
        }
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(
                  model.lang,
                  "open a project first",
                  "请先打开一个项目",
                ),
              },
            },
            commands,
          )
      }
    }
    ProjectTerminalClear => {
      model.project.terminal_emulator.clear()
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_text: "",
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalClose => {
      let commands : Array[MachineCommand] = if model.project.terminal_id != "" {
        [ProjectCloseTerminal(model.project.terminal_id)]
      } else {
        none
      }
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_id: "",
            terminal_text: "",
            terminal_cursor: 0L,
            terminal_eof: false,
            terminal_error: "",
            terminal_read_in_flight: false,
            terminal_state: TerminalClosed,
            terminal_target_rows: 0,
            terminal_target_cols: 0,
            terminal_pty_rows: 0,
            terminal_pty_cols: 0,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
            terminal_emulator: terminal_new_emulator(),
          },
        },
        commands,
      )
    }
    ProjectTerminalStop =>
      if model.project.terminal_id != "" &&
        model.project.terminal_state == TerminalRunning {
        (model, [ProjectTerminalWrite(model.project.terminal_id, "\u{3}")])
      } else {
        (model, none)
      }
    ProjectTerminalKey(data) =>
      if data == "" ||
        model.project.terminal_id == "" ||
        model.project.terminal_state != TerminalRunning {
        (model, none)
      } else {
        model.project.terminal_emulator.scroll_to_bottom()
        (model, [ProjectTerminalWrite(model.project.terminal_id, data)])
      }
    ProjectTerminalScroll(delta) => {
      model.project.terminal_emulator.scroll_by(delta)
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalSelectBegin(row, col) => {
      model.project.terminal_emulator.begin_selection(row, col)
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalSelectMove(row, col) => {
      model.project.terminal_emulator.move_selection(row, col)
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalSelectEnd => {
      model.project.terminal_emulator.end_selection()
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalSelectRange(anchor_row, anchor_col, active_row, active_col) => {
      model.project.terminal_emulator.select_range(
        anchor_row, anchor_col, active_row, active_col,
      )
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalSelectAll => {
      model.project.terminal_emulator.select_all()
      (
        {
          ..model,
          project: {
            ..model.project,
            terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
          },
        },
        none,
      )
    }
    ProjectTerminalPoll =>
      if terminal_should_poll(model) {
        // Window resizes are delivered to the shell before the next timer
        // tick. Fold the newly computed PTY geometry into that tick so a live
        // session follows the visible canvas without an extra subscription.
        let (target_rows, target_cols) = terminal_target_size(model)
        let (project, resize) = terminal_fit_project(
          model, target_rows, target_cols,
        )
        let commands = terminal_resize_commands(resize)
        let project = if !model.project.terminal_read_in_flight {
          commands.push(
            ProjectTerminalRead(
              project.terminal_id,
              project.terminal_cursor,
            ),
          )
          { ..project, terminal_read_in_flight: true, }
        } else {
          project
        }
        ({ ..model, project, }, commands)
      } else {
        (model, none)
      }
    ProjectTerminalViewport(rows, cols) =>
      if !@contracts.terminal_size_is_valid(rows, cols) {
        (model, none)
      } else {
        let resize = terminal_resize_command(model, rows, cols)
        let emulator = terminal_emulator_fit(
          model.project.terminal_emulator,
          rows,
          cols,
        )
        (
          {
            ..model,
            project: {
              ..model.project,
              terminal_target_rows: rows,
              terminal_target_cols: cols,
              terminal_viewport_pending: true,
              terminal_pty_rows: if resize is Some(_) {
                rows
              } else {
                model.project.terminal_pty_rows
              },
              terminal_pty_cols: if resize is Some(_) {
                cols
              } else {
                model.project.terminal_pty_cols
              },
              terminal_emulator: emulator,
            },
          },
          match resize {
            Some(command) => [command]
            None => none
          },
        )
      }
    ProjectTerminalOpened(session_id, text, cursor, eof) =>
      if session_id == "" {
        (
          {
            ..model,
            project: {
              ..model.project,
              terminal_state: TerminalFailed,
              terminal_error: "terminal.open: missing session_id",
              terminal_read_in_flight: false,
              terminal_pty_rows: 0,
              terminal_pty_cols: 0,
            },
          },
          none,
        )
      } else {
        let (surface_rows, surface_cols) = terminal_target_size(model)
        let pending_valid = model.project.terminal_viewport_pending &&
          @contracts.terminal_size_is_valid(
            model.project.terminal_target_rows,
            model.project.terminal_target_cols,
          )
        let (target_rows, target_cols) = if pending_valid {
          (
            model.project.terminal_target_rows,
            model.project.terminal_target_cols,
          )
        } else {
          (surface_rows, surface_cols)
        }
        let target_valid = @contracts.terminal_size_is_valid(
          target_rows, target_cols,
        )
        let needs_resize = !eof &&
          target_valid &&
          (
            target_rows != model.project.terminal_pty_rows ||
            target_cols != model.project.terminal_pty_cols
          )
        let emulator_rows = if target_valid {
          target_rows
        } else if @contracts.terminal_size_is_valid(
            model.project.terminal_pty_rows,
            model.project.terminal_pty_cols,
          ) {
          model.project.terminal_pty_rows
        } else {
          terminal_default_rows
        }
        let emulator_cols = if target_valid {
          target_cols
        } else if @contracts.terminal_size_is_valid(
            model.project.terminal_pty_rows,
            model.project.terminal_pty_cols,
          ) {
          model.project.terminal_pty_cols
        } else {
          terminal_default_cols
        }
        let emulator = terminal_emulator_for_size(emulator_rows, emulator_cols)
        emulator.feed(text)
        let responses = emulator.take_responses()
        let commands : Array[MachineCommand] = []
        if needs_resize {
          commands.push(
            ProjectTerminalResize(session_id, target_rows, target_cols),
          )
        }
        if responses != "" {
          commands.push(ProjectTerminalWrite(session_id, responses))
        }
        (
          {
            ..model,
            project: {
              ..model.project,
              terminal_id: session_id,
              terminal_text: text,
              terminal_cursor: cursor,
              terminal_state: if eof {
                TerminalEnded
              } else {
                TerminalRunning
              },
              terminal_eof: eof,
              terminal_error: "",
              terminal_read_in_flight: false,
              terminal_target_rows: target_rows,
              terminal_target_cols: target_cols,
              terminal_viewport_pending: false,
              terminal_pty_rows: if needs_resize {
                target_rows
              } else {
                model.project.terminal_pty_rows
              },
              terminal_pty_cols: if needs_resize {
                target_cols
              } else {
                model.project.terminal_pty_cols
              },
              terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
              terminal_emulator: emulator,
              busy: false,
            },
          },
          commands,
        )
      }
    ProjectTerminalOutput(session_id, cursor, text, eof) =>
      if session_id != model.project.terminal_id {
        (model, none)
      } else {
        let advanced = cursor > model.project.terminal_cursor
        let next_text = terminal_text_after_read(
          model.project.terminal_text,
          model.project.terminal_cursor,
          cursor,
          text,
        )
        let next_eof = eof || model.project.terminal_eof
        let mut responses = ""
        if advanced && text != "" {
          model.project.terminal_emulator.feed(text)
          responses = model.project.terminal_emulator.take_responses()
        }
        (
          {
            ..model,
            project: {
              ..model.project,
              terminal_text: next_text,
              terminal_cursor: if advanced {
                cursor
              } else {
                model.project.terminal_cursor
              },
              terminal_state: if next_eof {
                TerminalEnded
              } else {
                TerminalRunning
              },
              terminal_eof: next_eof,
              terminal_read_in_flight: false,
              terminal_scroll_epoch: if advanced && text != "" {
                model.project.terminal_scroll_epoch + 1
              } else {
                model.project.terminal_scroll_epoch
              },
            },
          },
          if responses == "" {
            none
          } else {
            [ProjectTerminalWrite(session_id, responses)]
          },
        )
      }
    ProjectTerminalFailed(session_id, error) =>
      if session_id != "" && session_id != model.project.terminal_id {
        (model, none)
      } else {
        (
          {
            ..model,
            project: {
              ..model.project,
              terminal_state: TerminalFailed,
              terminal_error: error,
              terminal_read_in_flight: false,
              terminal_pty_rows: 0,
              terminal_pty_cols: 0,
            },
          },
          none,
        )
      }
    ProjectWorktreeBranch(value) =>
      (
        { ..model, project: { ..model.project, worktree_branch: value, }, },
        none,
      )
    ProjectWorktreePath(value) =>
      ({ ..model, project: { ..model.project, worktree_path: value, }, }, none)
    ProjectCreateWorktree =>
      match model.project.workspace {
        Some(record) =>
          if model.project.worktree_branch == "" ||
            model.project.worktree_path == "" {
            (
              {
                ..model,
                project: {
                  ..model.project,
                  message: tr(
                    model.lang,
                    "branch and path are required",
                    "分支和路径均为必填项",
                  ),
                },
              },
              none,
            )
          } else {
            (
              {
                ..model,
                project: {
                  ..model.project,
                  busy: true,
                  message: tr(
                    model.lang,
                    "creating worktree...",
                    "正在创建工作树...",
                  ),
                },
              },
              [
                ProjectCreateWorktree(
                  record.id,
                  model.project.worktree_branch,
                  model.project.worktree_path,
                ),
              ],
            )
          }
        None =>
          (
            {
              ..model,
              project: {
                ..model.project,
                message: tr(
                  model.lang,
                  "open a project first",
                  "请先打开一个项目",
                ),
              },
            },
            none,
          )
      }
    ProjectWorktreeCreated(record) =>
      (
        {
          ..model,
          worktrees: remember_worktree(model, record),
          project: {
            ..model.project,
            busy: false,
            worktree_message: tr(
              model.lang,
              "worktree ready ",
              "工作树已就绪 ",
            ) +
            record.path,
            message: tr(model.lang, "worktree ", "工作树 ") +
            record.branch +
            tr(model.lang, " ready", " 已就绪"),
          },
          chat_draft: if model.composing_new_chat &&
            model.chat_draft.workspace_id == record.workspace_id {
            {
              ..model.chat_draft,
              worktree_id: record.id,
              create_worktree: false,
              worktree_picker_open: false,
              message: tr(
                model.lang,
                "Worktree ready: ",
                "工作树已就绪：",
              ) +
              worktree_label(model.lang, record),
            }
          } else {
            model.chat_draft
          },
        },
        [ProjectListWorktrees(record.workspace_id)],
      )
    ProjectWorktrees(workspace_id, records) =>
      (
        {
          ..model,
          worktrees: remember_worktrees(model, workspace_id, records),
          project: {
            ..model.project,
            worktree_message: tr(model.lang, "worktrees: ", "工作树：") +
            records.length().to_string(),
          },
          chat_draft: if model.composing_new_chat &&
            model.chat_draft.workspace_id == workspace_id &&
            model.chat_draft.worktree_id != "" &&
            !worktree_ready_in(records, model.chat_draft.worktree_id) {
            {
              ..model.chat_draft,
              worktree_id: "",
              message: tr(
                model.lang,
                "The selected worktree is no longer ready; using the workspace root.",
                "所选工作树已不再就绪；将使用工作区根目录。",
              ),
            }
          } else {
            model.chat_draft
          },
        },
        none,
      )
    AgentId(value) =>
      ({ ..model, agent: { ..model.agent, agent_id: value, }, }, none)
    AgentMode(value) =>
      ({ ..model, agent: { ..model.agent, mode: value, }, }, none)
    AgentWorkspace(value) =>
      ({ ..model, agent: { ..model.agent, workspace_id: value, }, }, none)
    AgentWorktree(value) =>
      ({ ..model, agent: { ..model.agent, worktree_id: value, }, }, none)
    AgentSelect(value) =>
      (
        {
          ..model,
          agent: { ..model.agent, agent_id: value, agent_picker_open: false, },
        },
        none,
      )
    AgentWorkspaceSelect(value) =>
      if chat_agent_switching(model) {
        (
          {
            ..model,
            agent: { ..model.agent, workspace_picker_open: false, },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            agent: {
              ..model.agent,
              workspace_id: value,
              workspace_picker_open: false,
            },
            chat_workspace_id: if model.selected_chat != "" &&
              !chat_session_active(model.chat_session_state) {
              value
            } else {
              model.chat_workspace_id
            },
          },
          none,
        )
      }
    AgentPicker(open) =>
      ({ ..model, agent: { ..model.agent, agent_picker_open: open, }, }, none)
    AgentWorkspacePicker(open) =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            workspace_picker_open: if open && chat_agent_switching(model) {
              false
            } else {
              open
            },
          },
        },
        none,
      )
    AgentSessionPicker(open) =>
      ({ ..model, agent: { ..model.agent, session_picker_open: open, }, }, none)
    AgentToggle =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            agent_picker_open: !model.agent.agent_picker_open,
          },
        },
        none,
      )
    AgentWorkspaceToggle =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            workspace_picker_open: !model.agent.workspace_picker_open,
          },
        },
        none,
      )
    AgentSessionToggle =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            session_picker_open: !model.agent.session_picker_open,
          },
        },
        none,
      )
    AgentAdvanced(open) =>
      ({ ..model, agent: { ..model.agent, advanced: open, }, }, none)
    AgentUseDefault =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            agent_id: "default",
            message: tr(
              model.lang,
              "Default agent selected. The host creates its home on first start.",
              "已选择默认智能体。主机将在首次启动时创建其主目录。",
            ),
          },
        },
        none,
      )
    AgentSelectSession(session_id) => {
      let mut selected : @contracts.AgentSessionRecord? = None
      for record in model.agent.sessions {
        if record.id == session_id {
          selected = Some(record)
        }
      }
      match selected {
        Some(record) =>
          (
            {
              ..model,
              agent: {
                ..model.agent,
                session: Some(record),
                agent_id: if record.agent_id == "" {
                  model.agent.agent_id
                } else {
                  record.agent_id
                },
                workspace_id: if record.workspace_id == "" {
                  model.agent.workspace_id
                } else {
                  record.workspace_id
                },
                worktree_id: record.worktree_id,
                transcript: "",
                cursor: 0L,
                state_text: record.state,
                stop_reason: record.stop_reason,
                pending_decision: "",
                session_picker_open: false,
                message: tr(
                  model.lang,
                  "reading transcript...",
                  "正在读取对话...",
                ),
              },
            },
            [AgentRead(record.id)],
          )
        None =>
          (
            {
              ..model,
              agent: {
                ..model.agent,
                message: tr(
                  model.lang,
                  "that session is no longer listed",
                  "该会话已不在列表中",
                ),
              },
            },
            none,
          )
      }
    }
    AgentPromptDraft(value) =>
      ({ ..model, agent: { ..model.agent, prompt: value, }, }, none)
    AgentInputDraft(value) =>
      ({ ..model, agent: { ..model.agent, input: value, }, }, none)
    AgentRefresh => (model, [AgentList])
    AgentProbeNow =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            message: tr(model.lang, "probing ", "正在探测 ") +
            model.agent.agent_id +
            "...",
          },
        },
        [AgentProbe(model.agent.agent_id, model.agent.mode, "")],
      )
    AgentStartSession =>
      if model.agent.agent_id.trim() == "" {
        (
          {
            ..model,
            agent: {
              ..model.agent,
              message: tr(
                model.lang,
                "start failed: select an agent",
                "启动失败：请选择一个智能体",
              ),
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            agent: {
              ..model.agent,
              transcript: "",
              cursor: 0L,
              pending_decision: "",
              state_text: "starting",
              stop_reason: "",
              launch_prompt: model.agent.prompt,
              sent_prompts: [],
              message: tr(model.lang, "starting ", "正在启动 ") +
              model.agent.agent_id +
              "...",
            },
          },
          [
            AgentStart(
              model.agent.agent_id,
              model.agent.mode,
              model.agent.workspace_id,
              model.agent.worktree_id,
              model.agent.prompt,
            ),
          ],
        )
      }
    AgentSendInput =>
      match model.agent.session {
        Some(record) =>
          if model.agent.input == "" {
            (model, none)
          } else {
            let sent = model.agent.sent_prompts.copy()
            sent.push(model.agent.input)
            (
              {
                ..model,
                agent: {
                  ..model.agent,
                  input: "",
                  sent_prompts: sent,
                  state_text: "running",
                  message: tr(model.lang, "prompt sent", "提示词已发送"),
                },
              },
              [AgentSend(record.id, model.agent.input)],
            )
          }
        None =>
          (
            {
              ..model,
              agent: {
                ..model.agent,
                message: tr(
                  model.lang,
                  "start a session first",
                  "请先启动一个会话",
                ),
              },
            },
            none,
          )
      }
    ComposerSend => {
      let prompt = model.agent.input.trim().to_owned()
      if model.composing_new_chat {
        let (submitting, commands) = update_full(model, ChatCreateSubmit)
        let mut starts_chat = false
        for command in commands {
          match command {
            ChatCreate(_, _, _, _, _, _, _, _, _) => starts_chat = true
            _ => ()
          }
        }
        if starts_chat && prompt != "" {
          // The typed prompt belongs to the Chat being created. Queue it so
          // the first AgentSession start sends it, instead of silently
          // dropping it with the New Chat draft.
          (
            {
              ..submitting,
              agent: { ..submitting.agent, input: "" },
              chat_pending_prompt: prompt,
              chat_notice: tr(
                model.lang,
                "Sending to the Chat...",
                "正在发送到对话...",
              ),
            },
            commands,
          )
        } else {
          (submitting, commands)
        }
      } else if model.selected_chat != "" &&
        chat_by_id(model.chats, model.selected_chat) is Some(_) {
        let archived = selected_chat_archived(model)
        if prompt == "" {
          (model, none)
        } else if archived {
          (
            {
              ..model,
              chat_error: tr(
                model.lang,
                "This Chat is archived; new turns and Runs are disabled.",
                "此对话已归档，新的消息和运行已禁用。",
              ),
            },
            none,
          )
        } else if selected_chat_access_revoked(model) {
          (
            {
              ..model,
              chat_error: tr(
                model.lang,
                "Project access was revoked for this Chat. New turns and Runs are denied until the owner resolves the Decision.",
                "此对话的项目访问已被撤销。在所有者处理该决策前，新的消息和运行都会被拒绝。",
              ),
            },
            none,
          )
        } else if chat_agent_switching(model) {
          // Keep the draft intact. Sending while a handoff is in flight would
          // target whichever runtime happens to be active at that instant.
          (
            {
              ..model,
              chat_notice: if model.chat_notice != "" {
                model.chat_notice
              } else {
                tr(
                  model.lang,
                  "Switching the Agent...",
                  "正在切换智能体...",
                )
              },
            },
            none,
          )
        } else if model.chat_session_state ==
          @contracts.AGENT_SESSION_STATE_STARTING {
          // A start is already in flight; keep the draft and the queued prompt
          // so the reply arrives once the session is up.
          (
            {
              ..model,
              chat_notice: tr(
                model.lang,
                "Starting the Agent session...",
                "正在启动智能体会话...",
              ),
            },
            none,
          )
        } else if selected_chat_recipient_needs_start(model) {
          // ADR-0024 §6: in a multi-Bot Chat a recipient without an active
          // session shows the start-session hint and never sends/auto-starts.
          (
            {
              ..model,
              chat_error: "",
              chat_notice: recipient_start_session_hint(model.lang),
            },
            none,
          )
        } else if !chat_session_active(model.chat_session_state) {
          let agent_id = composer_agent_id(model)
          if agent_id == "" {
            (
              {
                ..model,
                chat_error: tr(
                  model.lang,
                  "This Chat has no bound Agent yet. Create or select one in the Bot page.",
                  "此对话尚未绑定 Agent。请在 Bot 页创建或选择。",
                ),
              },
              none,
            )
          } else if model.chat_workspace_id == "" {
            (
              {
                ..model,
                chat_error: tr(
                  model.lang,
                  "Choose an open workspace before starting this Agent session.",
                  "启动此智能体会话前请选择已打开的工作区。",
                ),
              },
              none,
            )
          } else {
            // Sending a message is the natural way to start a Chat: queue the
            // prompt, start the session, and send it once the session is live.
            (
              {
                ..model,
                agent: { ..model.agent, input: "", state_text: "starting", },
                chat_session_state: "starting",
                chat_session_end_reason: "",
                chat_pending_prompt: prompt,
                chat_error: "",
                chat_notice: tr(
                  model.lang,
                  "Starting the Agent session, then sending your message...",
                  "正在启动智能体会话，随后发送消息...",
                ),
              },
              [
                ChatAgentSessionStart(
                  model.selected_chat,
                  agent_id,
                  model.chat_workspace_id,
                  model.chat_worktree_id,
                ),
              ],
            )
          }
        } else {
          let recipient = if selected_chat_multi_active(model) {
            selected_chat_recipient_bot(model)
          } else {
            ""
          }
          (
            {
              ..model,
              agent: { ..model.agent, input: "", state_text: "running", },
              chat_notice: tr(
                model.lang,
                "Sending to the Chat...",
                "正在发送到对话...",
              ),
              chat_error: "",
            },
            [ChatSend(model.selected_chat, prompt, recipient)],
          )
        }
      } else if prompt == "" {
        (model, none)
      } else {
        match model.agent.session {
          Some(record) =>
            if model.composing_new_chat {
              (
                {
                  ..model,
                  composing_new_chat: false,
                  selected_chat: "",
                  agent: {
                    ..model.agent,
                    input: "",
                    launch_prompt: prompt,
                    sent_prompts: [],
                    state_text: "starting",
                    stop_reason: "",
                    message: tr(
                      model.lang,
                      "starting a new Chat...",
                      "正在启动新对话...",
                    ),
                  },
                },
                [
                  AgentStart(
                    model.agent.agent_id,
                    model.agent.mode,
                    model.agent.workspace_id,
                    model.agent.worktree_id,
                    prompt,
                  ),
                ],
              )
            } else {
              let sent = model.agent.sent_prompts.copy()
              sent.push(prompt)
              (
                {
                  ..model,
                  agent: {
                    ..model.agent,
                    input: "",
                    sent_prompts: sent,
                    state_text: "running",
                    message: tr(model.lang, "prompt sent", "提示词已发送"),
                  },
                },
                [AgentSend(record.id, prompt)],
              )
            }
          None =>
            (
              {
                ..model,
                composing_new_chat: false,
                selected_chat: "",
                agent: {
                  ..model.agent,
                  input: "",
                  launch_prompt: prompt,
                  sent_prompts: [],
                  state_text: "starting",
                  stop_reason: "",
                  message: tr(
                    model.lang,
                    "starting a new Chat...",
                    "正在启动新对话...",
                  ),
                },
              },
              [
                AgentStart(
                  model.agent.agent_id,
                  model.agent.mode,
                  model.agent.workspace_id,
                  model.agent.worktree_id,
                  prompt,
                ),
              ],
            )
        }
      }
    }
    ComposerHandoff => {
      let prompt = model.agent.input.trim().to_owned()
      if model.selected_chat == "" ||
        chat_by_id(model.chats, model.selected_chat) is None ||
        prompt == "" ||
        chat_agent_switching(model) ||
        !chat_session_active(model.chat_session_state) {
        (model, none)
      } else {
        let recipient = if selected_chat_multi_active(model) {
          selected_chat_recipient_bot(model)
        } else {
          ""
        }
        (
          {
            ..model,
            agent: { ..model.agent, input: "", state_text: "running" },
            chat_notice: tr(
              model.lang,
              "Handing off as a tracked task...",
              "正在交活，并记为可验收的任务...",
            ),
            chat_error: "",
          },
          [
            ChatHandoff(
              model.selected_chat,
              handoff_task_title(model.lang, prompt),
              prompt,
              recipient,
            ),
          ],
        )
      }
    }
    AgentStopSession =>
      if model.selected_chat != "" &&
        chat_by_id(model.chats, model.selected_chat) is Some(_) &&
        chat_agent_switching(model) {
        (model, none)
      } else if model.selected_chat != "" &&
        chat_by_id(model.chats, model.selected_chat) is Some(_) {
        (
          {
            ..model,
            chat_session_state: "ending",
            chat_notice: tr(
              model.lang,
              "Stopping the Chat Agent session...",
              "正在停止对话的智能体会话...",
            ),
          },
          [
            ChatStop(
              model.selected_chat,
              selected_chat_recipient_active_session_id(model),
            ),
          ],
        )
      } else {
        match model.agent.session {
          Some(record) =>
            (
              {
                ..model,
                agent: {
                  ..model.agent,
                  message: tr(model.lang, "stopping...", "正在停止..."),
                },
              },
              [AgentStop(record.id)],
            )
          None => (model, none)
        }
      }
    AgentResumeSession =>
      match model.agent.session {
        Some(record) =>
          (
            {
              ..model,
              agent: {
                ..model.agent,
                message: tr(model.lang, "resuming ", "正在恢复 ") +
                record.id +
                "...",
              },
            },
            [AgentResume(record.id)],
          )
        None =>
          (
            {
              ..model,
              agent: {
                ..model.agent,
                message: tr(
                  model.lang,
                  "no session to resume",
                  "没有可恢复的会话",
                ),
              },
            },
            none,
          )
      }
    AgentStarted(record) =>
      (
        {
          ..model,
          composing_new_chat: false,
          agent: {
            ..model.agent,
            session: Some(record),
            agent_id: if record.agent_id == "" {
              model.agent.agent_id
            } else {
              record.agent_id
            },
            workspace_id: if record.workspace_id == "" {
              model.agent.workspace_id
            } else {
              record.workspace_id
            },
            worktree_id: record.worktree_id,
            transcript: "",
            cursor: 0L,
            state_text: record.state,
            stop_reason: record.stop_reason,
            pending_decision: "",
            launch_prompt: model.agent.launch_prompt,
            message: tr(
              model.lang,
              "session started · ",
              "会话已启动 · ",
            ) +
            record.mode +
            " · " +
            record.cwd,
          },
        },
        [AgentList],
      )
    AgentSessions(records) => {
      let mut agent : AgentState = {
        ..model.agent,
        sessions: records,
        message: tr(model.lang, "sessions: ", "会话数：") +
        records.length().to_string(),
      }
      let commands : Array[MachineCommand] = []
      if agent.session is None {
        match most_recent_session(records) {
          Some(record) => {
            agent = {
              ..agent,
              session: Some(record),
              agent_id: if record.agent_id == "" {
                agent.agent_id
              } else {
                record.agent_id
              },
              workspace_id: if record.workspace_id == "" {
                agent.workspace_id
              } else {
                record.workspace_id
              },
              worktree_id: record.worktree_id,
              transcript: "",
              cursor: 0L,
              state_text: record.state,
              stop_reason: record.stop_reason,
              pending_decision: "",
              session_picker_open: false,
              message: tr(
                model.lang,
                "loaded the most recent session",
                "已加载最近会话",
              ),
            }
            commands.push(AgentRead(record.id))
          }
          None => ()
        }
      }
      ({ ..model, agent, }, commands)
    }
    AgentStreamState(session_id, state, stop_reason, pending) => {
      let current = model.agent.session
      let same = match current {
        Some(record) => record.id == session_id
        None => false
      }
      (
        {
          ..model,
          agent: {
            ..model.agent,
            state_text: if same {
              state
            } else {
              model.agent.state_text
            },
            stop_reason: if same {
              stop_reason
            } else {
              model.agent.stop_reason
            },
            pending_decision: if same {
              pending
            } else {
              model.agent.pending_decision
            },
          },
        },
        none,
      )
    }
    AgentStreamText(cursor, text) =>
      (
        {
          ..model,
          agent: {
            ..model.agent,
            cursor,
            transcript: model.agent.transcript + text,
          },
        },
        none,
      )
    AgentNotice(text) =>
      ({ ..model, agent: { ..model.agent, message: text, }, }, none)
    AgentError(text) =>
      ({ ..model, agent: { ..model.agent, message: text, }, }, none)
    TodayRefresh => (
      model,
      [
        DecisionList(""),
        BotList,
        ChatList("", ""),
        TaskRefresh(model.task.event_seq),
        RecentOutputs,
      ],
    )
    InboxRefresh | InboxDecisions(_) | InboxText(_) | InboxAnswer(_, _) |
    InboxSubmitText(_) | InboxOpenDecision(_) | InboxCloseDecision |
    InboxTargetBot(_) | InboxTargetPicker(_) |
    WorkAnswer(_, _) => update_inbox(model, msg)
    TaskTitle(value) =>
      ({ ..model, task: { ..model.task, title: value, }, }, none)
    TaskGoal(value) =>
      ({ ..model, task: { ..model.task, goal: value, }, }, none)
    TaskVerify(value) =>
      ({ ..model, task: { ..model.task, verify_text: value, }, }, none)
    TaskCommand(value) =>
      ({ ..model, task: { ..model.task, command: value, }, }, none)
    TaskWorkspace(value) =>
      ({ ..model, task: { ..model.task, workspace_id: value, }, }, none)
    TaskMachine(value) =>
      ({ ..model, task: { ..model.task, machine_id: value, }, }, none)
    TaskWorkspaceSelect(value) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            workspace_id: value,
            workspace_picker_open: false,
          },
        },
        none,
      )
    TaskMachineSelect(value) =>
      (
        {
          ..model,
          task: { ..model.task, machine_id: value, machine_picker_open: false, },
        },
        none,
      )
    TaskWorkspacePicker(open) =>
      ({ ..model, task: { ..model.task, workspace_picker_open: open, }, }, none)
    TaskMachinePicker(open) =>
      ({ ..model, task: { ..model.task, machine_picker_open: open, }, }, none)
    TaskWorkspaceToggle =>
      (
        {
          ..model,
          task: {
            ..model.task,
            workspace_picker_open: !model.task.workspace_picker_open,
          },
        },
        none,
      )
    TaskMachineToggle =>
      (
        {
          ..model,
          task: {
            ..model.task,
            machine_picker_open: !model.task.machine_picker_open,
          },
        },
        none,
      )
    TaskAdvanced(open) =>
      ({ ..model, task: { ..model.task, advanced: open, }, }, none)
    TaskCreateSubmit => {
      let state = model.task
      let title = state.title.trim().to_owned()
      let workspace_id = if state.workspace_id.trim() == "" {
        match model.project.workspace {
          Some(record) => record.id
          None => ""
        }
      } else {
        state.workspace_id
      }
      if title == "" {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "create failed: title is required",
                "创建失败：标题为必填项",
              ),
            },
          },
          none,
        )
      } else if workspace_id.trim() == "" {
        (
          {
            ..model,
            task: {
              ..model.task,
              workspace_id,
              message: tr(
                model.lang,
                "create failed: select a workspace or open a Project",
                "创建失败：请选择工作区或打开一个项目",
              ),
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            task: {
              ..model.task,
              workspace_id,
              message: tr(model.lang, "creating ", "正在创建 ") +
              title +
              "...",
            },
          },
          [TaskCreate(title, state.goal, workspace_id, state.verify_text)],
        )
      }
    }
    TasksRefresh => (model, [TaskRefresh(model.task.event_seq), TeamList])
    TasksLoaded(records) => {
      let mut selected = ""
      for record in records {
        if record.id == model.task.selected_task {
          selected = record.id
        }
      }
      let commands = if selected == "" { none } else { [RunList(selected)] }
      (
        {
          ..model,
          task: {
            ..model.task,
            tasks: records,
            selected_task: selected,
            runs: if selected == "" {
              []
            } else {
              model.task.runs
            },
            selected_run: if selected == "" {
              ""
            } else {
              model.task.selected_run
            },
            detail: if selected == "" {
              None
            } else {
              model.task.detail
            },
          },
        },
        commands,
      )
    }
    RecentOutputsLoaded(records) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            recent_outputs: records,
            recent_outputs_loaded: true,
            recent_outputs_error: "",
          },
        },
        none,
      )
    RecentOutputsError(message) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            recent_outputs_loaded: true,
            recent_outputs_error: message,
          },
        },
        none,
      )
    BotRecentOutputsLoaded(bot_id, records) =>
      if bot_outputs_is_current(model, bot_id) {
        (
          {
            ..model,
            bot_outputs: {
              bot_id,
              outputs: records,
              loaded: true,
              error: "",
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    BotRecentOutputsError(bot_id, message) =>
      if bot_outputs_is_current(model, bot_id) {
        (
          {
            ..model,
            bot_outputs: {
              ..model.bot_outputs,
              bot_id,
              loaded: true,
              error: message,
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    BotMemoryLoaded(bot_id, result) =>
      bot_memory_loaded_update(model, bot_id, result)
    BotMemoryReadError(bot_id, message) =>
      bot_memory_read_error_update(model, bot_id, message)
    BotMemoryDraft(text) => bot_memory_draft_update(model, text)
    BotMemorySave => bot_memory_save_update(model)
    BotMemoryRefresh => bot_memory_refresh_update(model)
    BotMemorySaved(bot_id, result) =>
      bot_memory_saved_update(model, bot_id, result)
    BotMemoryWriteError(bot_id, message) =>
      bot_memory_write_error_update(model, bot_id, message)
    TaskSelect(task_id) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            selected_task: task_id,
            runs: [],
            selected_run: "",
            detail: None,
            expanded_evidence: [],
            artifact_name: "",
            artifact_text: "",
            message: tr(model.lang, "selected ", "已选择 ") + task_id,
          },
        },
        [RunList(task_id)],
      )
    TaskTeamFilter(filter) =>
      (
        { ..model, task: { ..model.task, team_filter: filter, }, },
        none,
      )
    TaskCancelNow(task_id) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            message: tr(model.lang, "cancelling ", "正在取消 ") +
            task_id +
            "...",
          },
        },
        [TaskCancel(task_id)],
      )
    TaskReviewNote(task_id, text) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            review_note: text,
            review_task: task_id,
          },
        },
        none,
      )
    TaskReviewSubmit(task_id, outcome) =>
      task_review_submit(model, task_id, outcome)
    // ADR-0023 creation desk. Every desk message is scoped to the open Task
    // so a slow response for a closed desk can never rewrite the current one.
    DeskOpen(task_id) => desk_open(model, task_id)
    OpenOutput(task_id) => open_output_update(model, task_id)
    DeskClose => ({ ..model, desk: DeskState::new() }, none)
    DeskEdit(open) =>
      if desk_is_open(model) {
        (
          {
            ..model,
            desk: {
              ..model.desk,
              editing: open,
              scroll: 0.0,
              scroll_request_id: model.desk.scroll_request_id + 1,
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    DeskDraft(text) =>
      if desk_is_open(model) {
        (
          {
            ..model,
            desk: {
              ..model.desk,
              body: text,
              notice: tr(model.lang, "Unsaved changes", "未保存的改动"),
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    DeskSave => desk_save(model)
    DeskScrolled(position) =>
      if desk_is_open(model) {
        ({ ..model, desk: { ..model.desk, scroll: position.y } }, none)
      } else {
        (model, none)
      }
    DeskArtifactsLoaded(task_id, records) =>
      desk_artifacts_loaded(model, task_id, records)
    DeskTextLoaded(task_id, artifact_id, text, truncated) =>
      desk_text_loaded(model, task_id, artifact_id, text, truncated)
    DeskSaved(task_id, artifact) => desk_saved(model, task_id, artifact)
    DeskFailed(task_id, message) => desk_failed(model, task_id, message)
    RunsLoaded(records) => {
      let mut selected_run = ""
      for record in records {
        if record.id == model.task.selected_run {
          selected_run = record.id
        }
      }
      let commands : Array[MachineCommand] = []
      if selected_run != "" {
        commands.push(RunGet(selected_run))
      }
      (
        {
          ..model,
          task: {
            ..model.task,
            runs: records,
            selected_run,
            detail: if selected_run == "" {
              None
            } else {
              model.task.detail
            },
          },
        },
        commands,
      )
    }
    RunDispatch => {
      let state = model.task
      let mut workspace_id = state.workspace_id
      let mut found = false
      for record in state.tasks {
        if record.id == state.selected_task {
          found = true
          if record.workspace_id != "" {
            workspace_id = record.workspace_id
          }
        }
      }
      if !found {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "dispatch failed: select a task",
                "派发失败：请选择一个任务",
              ),
            },
          },
          none,
        )
      } else if state.command.trim() == "" {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "dispatch failed: command is empty",
                "派发失败：命令为空",
              ),
            },
          },
          none,
        )
      } else if workspace_id.trim() == "" {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "dispatch failed: task has no workspace",
                "派发失败：任务没有工作区",
              ),
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(model.lang, "dispatching on ", "正在派发到 ") +
              (if state.machine_id == "" {
                tr(model.lang, "local", "本地")
              } else {
                state.machine_id
              }) +
              "...",
            },
          },
          [
            RunCreate(
              state.selected_task,
              state.command,
              state.machine_id,
              workspace_id,
            ),
          ],
        )
      }
    }
    RunSelect(run_id) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            selected_run: run_id,
            detail: None,
            expanded_evidence: [],
            artifact_name: "",
            artifact_text: "",
            message: tr(model.lang, "opening ", "正在打开 ") +
            run_id +
            "...",
          },
        },
        [RunGet(run_id)],
      )
    RunCancelNow(run_id) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            message: tr(model.lang, "cancelling ", "正在取消 ") +
            run_id +
            "...",
          },
        },
        [RunCancel(run_id)],
      )
    RunDetailLoaded(detail) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            detail: Some(detail),
            message: "run " +
            detail.run.id +
            " · " +
            detail.run.status +
            " · evidence " +
            detail.evidence.length().to_string() +
            " · artifacts " +
            detail.artifacts.length().to_string(),
          },
        },
        none,
      )
    EvidenceToggle(evidence_id) => {
      let next : Array[String] = []
      let mut found = false
      for id in model.task.expanded_evidence {
        if id == evidence_id {
          found = true
        } else {
          next.push(id)
        }
      }
      if !found {
        next.push(evidence_id)
      }
      (
        {
          ..model,
          task: { ..model.task, expanded_evidence: next },
        },
        none,
      )
    }
    ArtifactReadNow(artifact_id) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            message: tr(model.lang, "reading artifact ", "正在读取产物 ") +
            artifact_id +
            "...",
          },
        },
        [ArtifactRead(artifact_id)],
      )
    ArtifactLoaded(name, text) =>
      (
        {
          ..model,
          task: {
            ..model.task,
            artifact_name: name,
            artifact_text: text,
            message: tr(model.lang, "artifact loaded: ", "产物已加载：") +
            name,
          },
        },
        none,
      )
    EventsLoaded(new_events, next_seq) => {
      let merged : Array[@contracts.EventEnvelope] = []
      let mut last : Int64 = 0L
      for event in model.task.events {
        merged.push(event)
        if event.seq > last {
          last = event.seq
        }
      }
      for event in new_events {
        if event.seq > last {
          merged.push(event)
          last = event.seq
        }
      }
      let trimmed : Array[@contracts.EventEnvelope] = []
      let skip = if merged.length() > 200 { merged.length() - 200 } else { 0 }
      let mut index = 0
      for event in merged {
        if index >= skip {
          trimmed.push(event)
        }
        index = index + 1
      }
      let cursor = if next_seq > model.task.event_seq {
        next_seq
      } else {
        model.task.event_seq
      }
      (
        {
          ..model,
          task: { ..model.task, events: trimmed, event_seq: cursor, },
        },
        none,
      )
    }
    TaskNotice(text) =>
      ({ ..model, task: { ..model.task, message: text, }, }, none)
    TaskError(text) =>
      ({ ..model, task: { ..model.task, message: text, }, }, none)
    TeamsLoaded(records) => {
      let selected = if records.any(fn(record) { record.id == model.team.selected }) {
        model.team.selected
      } else {
        ""
      }
      (
        {
          ..model,
          team: {
            ..model.team,
            teams: records,
            teams_loaded: true,
            teams_error: "",
            selected,
          },
        },
        none,
      )
    }
    TeamsLoadError(text) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            teams_loaded: true,
            teams_error: text,
          },
        },
        none,
      )
    TeamSelect(team_id) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            selected: team_id,
            plans: [],
            plans_team: "",
            plans_error: "",
            plan_version: 0,
            run_status: None,
            run_status_error: "",
            budget: None,
            budget_error: "",
            handoffs: [],
            handoffs_team: "",
            decisions: [],
            review: None,
            review_loading: false,
            review_error: "",
            review_when_ready: false,
            review_plan_id: "",
            selected_task: "",
            review_open: false,
            action_text: "",
            action_error: "",
            action_notice: "",
          },
        },
        if team_id == "" {
          none
        } else {
          [TeamCockpit(team_id), TaskRefresh(model.task.event_seq)]
        },
      )
    TeamOpenNow(team_id, tab, review_when_ready, plan_id) =>
      (
        {
          ..model,
          page: Teams,
          inbox: { ..model.inbox, open_decision: "" },
          route_target: RouteWorkroom,
          hover_row: "",
          scroll_epoch: model.scroll_epoch + 1,
          team: {
            ..model.team,
            selected: team_id,
            plans: [],
            plans_team: "",
            plans_error: "",
            plan_version: 0,
            run_status: None,
            run_status_error: "",
            budget: None,
            budget_error: "",
            handoffs: [],
            handoffs_team: "",
            decisions: [],
            review: None,
            review_loading: false,
            review_error: "",
            review_when_ready: review_when_ready,
            review_plan_id: plan_id,
            selected_task: "",
            review_open: false,
            action_text: "",
            action_error: "",
            action_notice: "",
            tab,
          },
        },
        if team_id == "" {
          [TeamList]
        } else {
          [
            TeamList,
            TeamCockpit(team_id),
            TaskRefresh(model.task.event_seq),
            BotList,
            ProjectList,
            ProjectCatalog,
          ]
        },
      )
    TeamOpenTask(team_id, task_id) => {
      let (opened, commands) = update_full(
        model,
        TeamOpenNow(team_id, TeamWorkReview, false, ""),
      )
      (
        {
          ..opened,
          team: { ..opened.team, selected_task: task_id, },
        },
        commands,
      )
    }
    TeamAskBot(bot_id, prompt) => {
      if bot_id == "" {
        (
          {
            ..model,
            chat_error: tr(
              model.lang,
              "This object has no Bot to ask.",
              "此对象没有可询问的 Bot。",
            ),
          },
          none,
        )
      } else {
        match latest_chat_for_bot(model.chats, bot_id) {
          Some(chat) => {
            let seeded = {
              ..model,
              agent: { ..model.agent, input: prompt },
            }
            let (opened, commands) = update_full(seeded, SelectChat(chat.id))
            (
              {
                ..opened,
                chat_notice: tr(
                  opened.lang,
                  "Object context added to the composer. Review and send when ready.",
                  "对象上下文已填入输入框。确认后发送。",
                ),
              },
              commands,
            )
          }
          None => {
            let seeded = {
              ..model,
              selected_bot: bot_id,
              agent: { ..model.agent, input: prompt },
            }
            let (drafting, commands) = update_full(seeded, NewChat)
            (
              {
                ..drafting,
                chat_draft: { ..drafting.chat_draft, bot_id },
                chat_notice: tr(
                  drafting.lang,
                  "Create a single-Bot Chat; the object context is already in the composer.",
                  "创建单 Bot 对话；对象上下文已填入输入框。",
                ),
              },
              commands,
            )
          }
        }
      }
    }
    TeamOpened(record) => {
      let teams : Array[@contracts.TeamRecord] = []
      let mut replaced = false
      for existing in model.team.teams {
        if existing.id == record.id {
          teams.push(record)
          replaced = true
        } else {
          teams.push(existing)
        }
      }
      if !replaced {
        teams.push(record)
      }
      ({ ..model, team: { ..model.team, teams, }, }, none)
    }
    TeamOpenError(text) =>
      (
        { ..model, team: { ..model.team, teams_error: text, }, },
        none,
      )
    TeamPlansLoaded(team_id, plans) =>
      if model.team.selected == team_id {
        let current = model.team.plan_version
        let mut requested : @contracts.PlanRecord? = None
        if model.team.review_plan_id != "" {
          for plan in plans {
            if plan.id == model.team.review_plan_id {
              requested = Some(plan)
            }
          }
        }
        let latest = team_latest_plan(plans)
        let keep_current = plans.any(fn(plan) { plan.version == current })
        let version = match requested {
          Some(plan) => plan.version
          None =>
            if keep_current {
              current
            } else {
              match latest {
                Some(plan) => plan.version
                None => 0
              }
            }
        }
        let mut review_open = model.team.review_open
        let mut review_loading = model.team.review_loading
        let mut review_error = model.team.review_error
        let commands : Array[MachineCommand] = []
        if model.team.review_when_ready {
          let target = match requested {
            Some(plan) => Some(plan)
            None =>
              if model.team.review_plan_id == "" {
                latest
              } else {
                None
              }
          }
          match target {
            Some(plan) => {
              review_open = true
              review_loading = true
              review_error = ""
              commands.push(TeamReviewGet(team_id, plan.id))
            }
            None => {
              review_open = true
              review_loading = false
              review_error = tr(
                model.lang,
                "The Plan for this Review is not in the loaded projection.",
                "此审阅对应的计划不在已加载投影中。",
              )
            }
          }
        }
        if !model.team.review_when_ready &&
          model.team.tab == TeamWorkReview &&
          model.team.review is None {
          let mut target : @contracts.PlanRecord? = None
          for plan in plans {
            if plan.version == version {
              target = Some(plan)
            }
          }
          match target {
            Some(plan) => {
              review_loading = true
              review_error = ""
              commands.push(TeamReviewPrefetch(team_id, plan.id))
            }
            None => ()
          }
        }
        (
          {
            ..model,
            team: {
              ..model.team,
              plans,
              plans_team: team_id,
              plans_error: "",
              plan_version: version,
              review_when_ready: false,
              review_plan_id: "",
              review_open,
              review_loading,
              review_error,
            },
          },
          commands,
        )
      } else {
        (model, none)
      }
    TeamPlansError(text) =>
      (
        { ..model, team: { ..model.team, plans_error: text, }, },
        none,
      )
    TeamHandoffsLoaded(team_id, handoffs) =>
      if model.team.selected == team_id {
        (
          {
            ..model,
            team: {
              ..model.team,
              handoffs,
              handoffs_team: team_id,
            },
          },
          none,
        )
      } else {
        (model, none)
      }
    TeamHandoffsError(_) => (model, none)
    TeamRunStatusLoaded(team_id, status) =>
      if model.team.selected == team_id {
        (
          { ..model, team: { ..model.team, run_status: status, }, },
          none,
        )
      } else {
        (model, none)
      }
    TeamRunStatusError(text) =>
      (
        { ..model, team: { ..model.team, run_status_error: text, }, },
        none,
      )
    TeamBudgetLoaded(team_id, budget) =>
      if model.team.selected == team_id {
        (
          {
            ..model,
            team: { ..model.team, budget, budget_error: "", },
          },
          none,
        )
      } else {
        (model, none)
      }
    TeamBudgetError(text) =>
      (
        { ..model, team: { ..model.team, budget_error: text, }, },
        none,
      )
    TeamDecisionsLoaded(records) =>
      (
        {
          ..model,
          team: { ..model.team, decisions: records, },
        },
        none,
      )
    TeamTabSelect(tab) => {
      let next = {
        ..model,
        team: { ..model.team, tab, review_open: false, },
      }
      if tab == TeamWorkReview && next.team.review is None {
        match team_selected_plan(next.team) {
          Some(plan) => (
            {
              ..next,
              team: {
                ..next.team,
                review_loading: true,
                review_error: "",
              },
            },
            [TeamReviewPrefetch(next.team.selected, plan.id)],
          )
          None => (next, none)
        }
      } else {
        (next, none)
      }
    }
    TeamViewSelect(view) =>
      ({ ..model, team: { ..model.team, view, }, }, none)
    TeamPlanVersionSelect(version) =>
      (
        {
          ..model,
          team: { ..model.team, plan_version: version, review: None, },
        },
        none,
      )
    TeamTaskSelect(task_id) =>
      ({ ..model, team: { ..model.team, selected_task: task_id, }, }, none)
    TeamReviewOpen(open) => {
      if !open {
        ({ ..model, team: { ..model.team, review_open: false, }, }, none)
      } else {
        match team_selected_plan(model.team) {
          Some(plan) =>
            (
              {
                ..model,
                team: {
                  ..model.team,
                  review_open: true,
                  review_loading: true,
                  review_error: "",
                },
              },
              [TeamReviewGet(model.team.selected, plan.id)],
            )
          None =>
            (
              {
                ..model,
                team: {
                  ..model.team,
                  review_error: tr(
                    model.lang,
                    "No Plan to review yet.",
                    "尚无计划可审阅。",
                  ),
                },
              },
              none,
            )
        }
      }
    }
    TeamReviewLoaded(review) =>
      if review.team_id != model.team.selected {
        (model, none)
      } else {
        (
          {
            ..model,
            team: {
              ..model.team,
              review: Some(review),
              review_loading: false,
              review_error: "",
              review_open: true,
            },
          },
          none,
        )
      }
    TeamReviewPrefetched(review) =>
      if review.team_id != model.team.selected {
        (model, none)
      } else {
        (
          {
            ..model,
            team: {
              ..model.team,
              review: Some(review),
              review_loading: false,
              review_error: "",
            },
          },
          none,
        )
      }
    TeamReviewError(text) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            review_loading: false,
            review_error: text,
          },
        },
        none,
      )
    TeamActionText(text) =>
      ({ ..model, team: { ..model.team, action_text: text, }, }, none)
    TeamActionBusy(label) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            action_notice: label,
            action_error: "",
          },
        },
        none,
      )
    TeamNotice(text) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            action_notice: text,
            action_error: "",
          },
        },
        none,
      )
    TeamError(text) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            action_error: text,
            action_notice: "",
          },
        },
        none,
      )
    TeamRefresh =>
      (
        model,
        if model.team.selected == "" {
          [TeamList]
        } else {
          [TeamList, TeamCockpit(model.team.selected)]
        },
      )
    TeamPlanApprove => {
      let plan = team_selected_plan(model.team)
      let decision = match plan {
        Some(record) =>
          team_plan_decision(
            model.team.decisions,
            model.team.selected,
            record.id,
          )
        None => None
      }
      let confirm = model.team.action_text.trim().to_owned()
      if model.team.selected == "" || plan is None || decision is None {
        (
          {
            ..model,
            team: {
              ..model.team,
              action_error: tr(
                model.lang,
                "No pending Plan approval Decision.",
                "没有待处理的计划批准 Decision。",
              ),
            },
          },
          none,
        )
      } else if confirm == "" {
        (
          {
            ..model,
            team: {
              ..model.team,
              action_error: tr(
                model.lang,
                "Type a short confirmation before approving.",
                "批准前请填写一句确认说明。",
              ),
            },
          },
          none,
        )
      } else {
        (
          { ..model, team: { ..model.team, action_notice: tr(model.lang, "Approving Plan...", "正在批准计划..."), action_error: "", }, },
          [
            TeamDecision(
              model.team.selected,
              match plan {
                Some(record) => record.id
                None => ""
              },
              match decision {
                Some(record) => record.id
                None => ""
              },
              "approve",
              confirm,
            ),
          ],
        )
      }
    }
    TeamPlanReject => {
      let plan = team_selected_plan(model.team)
      let decision = match plan {
        Some(record) =>
          team_plan_decision(
            model.team.decisions,
            model.team.selected,
            record.id,
          )
        None => None
      }
      let reason = model.team.action_text.trim().to_owned()
      if plan is None || decision is None || reason == "" {
        (
          {
            ..model,
            team: {
              ..model.team,
              action_error: tr(
                model.lang,
                "A rejection needs a reason.",
                "拒绝计划需要填写原因。",
              ),
            },
          },
          none,
        )
      } else {
        (
          { ..model, team: { ..model.team, action_notice: tr(model.lang, "Rejecting Plan...", "正在拒绝计划..."), action_error: "", }, },
          [
            TeamDecision(
              model.team.selected,
              match plan {
                Some(record) => record.id
                None => ""
              },
              match decision {
                Some(record) => record.id
                None => ""
              },
              "reject",
              reason,
            ),
          ],
        )
      }
    }
    TeamHandoffAccept(handoff_id, expected_hash) =>
      (
        {
          ..model,
          team: {
            ..model.team,
            action_notice: tr(
              model.lang,
              "Accepting Handoff...",
              "正在接受交接...",
            ),
            action_error: "",
          },
        },
        [HandoffAccept(model.team.selected, handoff_id, expected_hash)],
      )
    TeamHandoffReject(handoff_id) => {
      let reason = model.team.action_text.trim().to_owned()
      if reason == "" {
        (
          {
            ..model,
            team: {
              ..model.team,
              action_error: tr(
                model.lang,
                "A rejection needs a reason.",
                "拒绝交接需要填写原因。",
              ),
            },
          },
          none,
        )
      } else {
        (
          { ..model, team: { ..model.team, action_notice: tr(model.lang, "Rejecting Handoff...", "正在拒绝交接..."), action_error: "", }, },
          [HandoffReject(model.team.selected, handoff_id, reason)],
        )
      }
    }
    TeamReviewRequest => {
      let plan = team_selected_plan(model.team)
      match plan {
        Some(record) =>
          (
            {
              ..model,
              team: {
                ..model.team,
                review_loading: true,
                action_notice: tr(
                  model.lang,
                  "Requesting Review...",
                  "正在发起审阅...",
                ),
                action_error: "",
              },
            },
            [TeamReviewRequestRpc(model.team.selected, record.id)],
          )
        None => (model, none)
      }
    }
    TeamReviewApprove =>
      team_review_decision_update(model, "approve", false)
    TeamReviewRequestChanges =>
      team_review_decision_update(model, "request_changes", true)
    TeamReviewReject =>
      team_review_decision_update(model, "reject", true)
    TeamArchiveNow =>
      (
        {
          ..model,
          team: {
            ..model.team,
            action_notice: tr(
              model.lang,
              "Archiving Team...",
              "正在归档团队...",
            ),
            action_error: "",
          },
        },
        [TeamArchive(model.team.selected)],
      )
    TeamMergeRetryNow => {
      let team = team_by_id(model.team.teams, model.team.selected)
      let plan = team_selected_plan(model.team)
      let decision = team_merge_decision(
        model.team.decisions,
        model.team.selected,
      )
      match (team, plan, decision) {
        (Some(record), Some(plan_record), Some(decision_record)) =>
          (
            {
              ..model,
              team: {
                ..model.team,
                action_notice: tr(
                  model.lang,
                  "Retrying merge...",
                  "正在重试合并...",
                ),
                action_error: "",
              },
            },
            [
              TeamMergeRetry(
                record.id,
                plan_record.id,
                plan_record.version,
                decision_record.plan_node_id,
                decision_record.id,
              ),
            ],
          )
        _ => (
          {
            ..model,
            team: {
              ..model.team,
              action_error: tr(
                model.lang,
                "No merge conflict Decision to retry.",
                "没有可重试的合并冲突 Decision。",
              ),
            },
          },
          none,
        )
      }
    }
    CopyId(label, id) =>
      (
        {
          ..model,
          clipboard_note: tr(model.lang, "Copying ", "正在复制 ") +
          label +
          "...",
        },
        [CopyText(label, id)],
      )
    ClipboardCopied(ok, label) =>
      (
        {
          ..model,
          clipboard_note: if ok {
            tr(model.lang, "Copied ", "已复制 ") + label
          } else {
            tr(
              model.lang,
              "Clipboard unavailable; select the text to copy manually: ",
              "剪贴板不可用；请手动选择复制：",
            ) +
            label
          },
        },
        none,
      )
    ToggleFloatWorkspace => {
      let opening = !model.float.open
      // First open without restored geometry: centre a 760x560 island in the
      // live viewport, then keep the user's geometry from then on.
      let base = if opening && !model.float.geometry_placed {
        let (x, y, width, height) = float_default_geometry()
        { ..model.float, x, y, width, height, geometry_placed: true }
      } else {
        model.float
      }
      let float = float_workspace_clamped({
        ..base,
        open: opening,
        menu_open: false,
        tabs_menu_open: false,
        note_menu: "",
        terminal_menu_open: false,
        dragging: false,
        resizing: false,
      })
      let opening_terminal = opening &&
        float_active_kind(float) is Some(FloatTerminal) &&
        model.project.workspace is Some(_)
      let (project, commands) = if opening_terminal {
        let (rows, cols) = terminal_float_pty_size({ ..model, float, })
        let (project, resize) = terminal_fit_project(model, rows, cols)
        (
          { ..project, terminal_focus: true, },
          terminal_resize_commands(resize),
        )
      } else if terminal_focused_background_visible(model) {
        let (project, resize) = terminal_restore_focused_pty(model)
        (project, terminal_resize_commands(resize))
      } else if model.page != Manage && model.project.terminal_focus {
        ({ ..model.project, terminal_focus: false, }, none)
      } else {
        (model.project, none)
      }
      ({ ..model, float, project, }, commands)
    }
    CloseFloatWorkspace => {
      let (project, commands) = if terminal_focused_background_visible(model) {
        let (project, resize) = terminal_restore_focused_pty(model)
        (project, terminal_resize_commands(resize))
      } else if model.page != Manage && model.project.terminal_focus {
        ({ ..model.project, terminal_focus: false, }, none)
      } else {
        (model.project, none)
      }
      (
        {
          ..model,
          float: {
            ..model.float,
            open: false,
            menu_open: false,
            tabs_menu_open: false,
            note_menu: "",
            terminal_menu_open: false,
            dragging: false,
            resizing: false,
          },
          project,
        },
        commands,
      )
    }
    FloatSelectTab(tab_id) =>
      match float_tab_by_id(model.float, tab_id) {
        Some(tab) => {
          let terminal_tab = tab.kind == FloatTerminal &&
            model.project.workspace is Some(_)
          let (project, commands) = if terminal_tab {
            let (rows, cols) = terminal_float_pty_size(model)
            let (project, resize) = terminal_fit_project(model, rows, cols)
            (
              { ..project, terminal_focus: true, },
              terminal_resize_commands(resize),
            )
          } else if terminal_focused_background_visible(model) {
            let (project, resize) = terminal_restore_focused_pty(model)
            (project, terminal_resize_commands(resize))
          } else if model.page != Manage && model.project.terminal_focus {
            ({ ..model.project, terminal_focus: false, }, none)
          } else {
            (model.project, none)
          }
          (
            {
              ..model,
              float: {
                ..model.float,
                active_tab: tab_id,
                menu_open: false,
                tabs_menu_open: false,
                note_menu: "",
                terminal_menu_open: false,
              },
              project,
            },
            commands,
          )
        }
        None => (model, none)
      }
    FloatCloseTab(tab_id) => {
      let float = float_close_tab(model.float, tab_id)
      let terminal_still_visible = model.float.open &&
        float_active_kind(float) is Some(FloatTerminal)
      let (project, commands) = if terminal_still_visible {
        (model.project, none)
      } else if terminal_focused_background_visible(model) {
        let (project, resize) = terminal_restore_focused_pty(model)
        (project, terminal_resize_commands(resize))
      } else if model.page != Manage && model.project.terminal_focus {
        ({ ..model.project, terminal_focus: false, }, none)
      } else {
        (model.project, none)
      }
      ({ ..model, float, project, }, commands)
    }
    FloatNewNote =>
      ({ ..model, float: float_new_note(model.float, model.lang), }, none)
    FloatNewAgent =>
      ({ ..model, float: float_new_kind_tab(model.float, FloatAgent), }, none)
    FloatNewTerminal => {
      let float = float_new_kind_tab(model.float, FloatTerminal)
      let commands : Array[MachineCommand] = []
      let project = match model.project.workspace {
        Some(record) => {
          let should_open = model.project.terminal_id == "" &&
            model.project.terminal_state == TerminalClosed
          let (target_rows, target_cols) = terminal_float_pty_size(model)
          if should_open {
            commands.push(
              ProjectOpenTerminal(record.id, target_rows, target_cols),
            )
          } else {
            match terminal_resize_command(model, target_rows, target_cols) {
              Some(command) => commands.push(command)
              None => ()
            }
          }
          let emulator = if should_open {
            terminal_emulator_for_size(target_rows, target_cols)
          } else {
            terminal_emulator_fit(
              model.project.terminal_emulator,
              target_rows,
              target_cols,
            )
          }
          {
            ..model.project,
            terminal_focus: true,
            terminal_state: if should_open {
              TerminalOpening
            } else {
              model.project.terminal_state
            },
            terminal_target_rows: target_rows,
            terminal_target_cols: target_cols,
            terminal_pty_rows: if should_open || !commands.is_empty() {
              target_rows
            } else {
              model.project.terminal_pty_rows
            },
            terminal_pty_cols: if should_open || !commands.is_empty() {
              target_cols
            } else {
              model.project.terminal_pty_cols
            },
            terminal_emulator: emulator,
          }
        }
        None => model.project
      }
      let float = if model.project.workspace is None {
        {
          ..float,
          message: tr(
            model.lang,
            "Open a project first, then open its terminal.",
            "请先打开项目，然后打开其终端。",
          ),
        }
      } else {
        float
      }
      ({ ..model, float, project, }, commands)
    }
    FloatMenu(open) =>
      (
        {
          ..model,
          float: {
            ..model.float,
            menu_open: open,
            tabs_menu_open: false,
            note_menu: "",
            terminal_menu_open: false,
          },
        },
        none,
      )
    FloatTabsMenu(open) =>
      (
        {
          ..model,
          float: {
            ..model.float,
            tabs_menu_open: open,
            menu_open: false,
            note_menu: "",
            terminal_menu_open: false,
          },
        },
        none,
      )
    FloatNoteMenu(menu) =>
      (
        {
          ..model,
          float: {
            ..model.float,
            note_menu: menu,
            menu_open: false,
            tabs_menu_open: false,
            terminal_menu_open: false,
          },
        },
        none,
      )
    FloatTerminalMenu(open) =>
      (
        {
          ..model,
          float: {
            ..model.float,
            terminal_menu_open: open,
            menu_open: false,
            tabs_menu_open: false,
            note_menu: "",
          },
        },
        none,
      )
    FloatNoteTitleDraft(value) =>
      match float_active_note(model.float) {
        Some(note) =>
          match float_note_title_problem(value) {
            Some(problem) =>
              ({ ..model, float: { ..model.float, message: problem, }, }, none)
            None => {
              let float = float_note_updated(model.float, note.id, fn(current) {
                {
                  ..current,
                  title: value,
                  state: FloatNoteSaving,
                  revision: current.revision + 1,
                }
              })
              ({ ..model, float: { ..float, message: "", }, }, none)
            }
          }
        None => (model, none)
      }
    FloatNoteContentDraft(value) =>
      match float_active_note(model.float) {
        Some(note) => {
          let next = float_note_replace_content(note, value)
          let float = float_note_updated(model.float, note.id, fn(_current) {
            next
          })
          ({ ..model, float: { ..float, message: "", }, }, none)
        }
        None => (model, none)
      }
    FloatNoteEdit(note_id, transaction) =>
      match float_note_by_id(model.float, note_id) {
        Some(note) => {
          let next = float_note_apply_edit(note, transaction)
          if next.content == note.content && next.selection == note.selection {
            (model, none)
          } else {
            let float = float_note_updated(model.float, note_id, fn(_current) {
              next
            })
            (
              {
                ..model,
                float: if next.content != note.content {
                  { ..float, message: "", }
                } else {
                  float
                },
              },
              none,
            )
          }
        }
        None => (model, none)
      }
    FloatNoteSelection(note_id, caret, selection) =>
      match float_note_by_id(model.float, note_id) {
        Some(note) => {
          let next = float_note_set_selection(note, caret, selection)
          if next.selection == note.selection {
            (model, none)
          } else {
            (
              {
                ..model,
                float: float_note_updated(model.float, note_id, fn(_current) {
                  next
                }),
              },
              none,
            )
          }
        }
        None => (model, none)
      }
    FloatNoteCommand(note_id, command) =>
      match float_note_by_id(model.float, note_id) {
        Some(note) => {
          let next = float_note_apply_command(note, command)
          // Picking a format always shuts its dropdown.
          let close_menu = { ..model.float, note_menu: "" }
          if next.content == note.content && next.selection == note.selection {
            ({ ..model, float: close_menu }, none)
          } else {
            let float = float_note_updated(model.float, note_id, fn(_current) {
              next
            })
            let with_message = if next.content != note.content {
              { ..float, message: "", }
            } else {
              float
            }
            (
              {
                ..model,
                float: { ..with_message, note_menu: "" },
              },
              none,
            )
          }
        }
        None => (model, none)
      }
    FloatNoteSourceMode(note_id, source_mode) =>
      match float_note_by_id(model.float, note_id) {
        Some(note) => {
          let next = float_note_set_source_mode(note, source_mode)
          if next.source_mode == note.source_mode {
            ({ ..model, float: { ..model.float, note_menu: "" } }, none)
          } else {
            (
              {
                ..model,
                float: {
                  ..float_note_updated(model.float, note_id, fn(_current) {
                    next
                  }),
                  note_menu: "",
                },
              },
              none,
            )
          }
        }
        None => (model, none)
      }
    FloatNoteStored(note_id, revision, ok, error) => {
      let float = float_note_updated(model.float, note_id, fn(current) {
        if current.revision == revision {
          {
            ..current,
            state: if ok {
              FloatNoteSaved
            } else {
              FloatNoteFailed(error)
            },
          }
        } else {
          current
        }
      })
      ({ ..model, float, }, none)
    }
    FloatWorkspaceRestored(restore) =>
      if model.float.loaded {
        (model, none)
      } else if restore.has_state {
        let float = {
          ..model.float,
          x: restore.x,
          y: restore.y,
          width: restore.width,
          height: restore.height,
          active_tab: restore.active_tab,
          tabs: restore.tabs,
          notes: restore.notes,
          next_id: restore.next_id,
          loaded: true,
          geometry_placed: true,
          menu_open: false,
          tabs_menu_open: false,
          note_menu: "",
          terminal_menu_open: false,
          message: restore.message,
        }
        ({ ..model, float: float_workspace_clamped(float), }, none)
      } else {
        (
          {
            ..model,
            float: { ..model.float, loaded: true, message: restore.message, },
          },
          none,
        )
      }
    FloatHeaderDrag(phase, dx, dy) =>
      match phase {
        @core.DragGesturePhase::Started => {
          // Re-clamp before recording the origin: a window resize since the
          // last message moves the island visually, and the drag must continue
          // from where it is drawn rather than jump by the stale offset.
          let current = float_workspace_clamped(model.float)
          (
            {
              ..model,
              float: {
                ..current,
                dragging: true,
                geometry_placed: true,
                drag_origin_x: current.x,
                drag_origin_y: current.y,
              },
            },
            none,
          )
        }
        @core.DragGesturePhase::Changed =>
          if model.float.dragging {
            let float = float_workspace_clamped({
              ..model.float,
              x: model.float.drag_origin_x + dx,
              y: model.float.drag_origin_y + dy,
            })
            ({ ..model, float, }, none)
          } else {
            (model, none)
          }
        @core.DragGesturePhase::Ended | @core.DragGesturePhase::Cancelled =>
          ({ ..model, float: { ..model.float, dragging: false, }, }, none)
        _ => (model, none)
      }
    FloatResizeDrag(phase, dx, dy) =>
      match phase {
        @core.DragGesturePhase::Started => {
          let current = float_workspace_clamped(model.float)
          (
            {
              ..model,
              float: {
                ..current,
                resizing: true,
                geometry_placed: true,
                resize_origin_width: current.width,
                resize_origin_height: current.height,
              },
            },
            none,
          )
        }
        @core.DragGesturePhase::Changed =>
          if model.float.resizing {
            let width = (model.float.resize_origin_width + dx).clamp(
              min=float_min_width,
              max=float_max_width,
            )
            let height = (model.float.resize_origin_height + dy).clamp(
              min=float_min_height,
              max=float_max_height,
            )
            let float = float_workspace_clamped({
              ..model.float,
              width,
              height,
            })
            let (target_rows, target_cols) = if float_terminal_visible(model) {
              terminal_float_pty_size({ ..model, float, })
            } else {
              (
                model.project.terminal_target_rows,
                model.project.terminal_target_cols,
              )
            }
            let emulator = if float_terminal_visible(model) {
              terminal_emulator_fit(
                model.project.terminal_emulator,
                target_rows,
                target_cols,
              )
            } else {
              model.project.terminal_emulator
            }
            (
              {
                ..model,
                float,
                project: {
                  ..model.project,
                  terminal_target_rows: target_rows,
                  terminal_target_cols: target_cols,
                  terminal_emulator: emulator,
                },
              },
              none,
            )
          } else {
            (model, none)
          }
        @core.DragGesturePhase::Ended | @core.DragGesturePhase::Cancelled => {
          let visible = float_terminal_visible(model)
          let (target_rows, target_cols) = if visible {
            terminal_float_pty_size(model)
          } else {
            (
              model.project.terminal_target_rows,
              model.project.terminal_target_cols,
            )
          }
          let resize = if visible {
            terminal_resize_command(model, target_rows, target_cols)
          } else {
            None
          }
          let emulator = if visible {
            terminal_emulator_fit(
              model.project.terminal_emulator,
              target_rows,
              target_cols,
            )
          } else {
            model.project.terminal_emulator
          }
          (
            {
              ..model,
              float: { ..model.float, resizing: false, },
              project: {
                ..model.project,
                terminal_target_rows: target_rows,
                terminal_target_cols: target_cols,
                terminal_pty_rows: if resize is Some(_) {
                  target_rows
                } else {
                  model.project.terminal_pty_rows
                },
                terminal_pty_cols: if resize is Some(_) {
                  target_cols
                } else {
                  model.project.terminal_pty_cols
                },
                terminal_emulator: emulator,
              },
            },
            match resize {
              Some(command) => [command]
              None => none
            },
          )
        }
        _ => (model, none)
      }
    FloatOpenTerminal => {
      let commands : Array[MachineCommand] = []
      let project = match model.project.workspace {
        Some(record) => {
          let should_open = model.project.terminal_id == "" &&
            model.project.terminal_state == TerminalClosed
          let (target_rows, target_cols) = terminal_float_pty_size(model)
          if should_open {
            commands.push(
              ProjectOpenTerminal(record.id, target_rows, target_cols),
            )
          } else {
            match terminal_resize_command(model, target_rows, target_cols) {
              Some(command) => commands.push(command)
              None => ()
            }
          }
          let emulator = if should_open {
            terminal_emulator_for_size(target_rows, target_cols)
          } else {
            terminal_emulator_fit(
              model.project.terminal_emulator,
              target_rows,
              target_cols,
            )
          }
          {
            ..model.project,
            terminal_focus: true,
            terminal_state: if should_open {
              TerminalOpening
            } else {
              model.project.terminal_state
            },
            terminal_target_rows: target_rows,
            terminal_target_cols: target_cols,
            terminal_pty_rows: if should_open || !commands.is_empty() {
              target_rows
            } else {
              model.project.terminal_pty_rows
            },
            terminal_pty_cols: if should_open || !commands.is_empty() {
              target_cols
            } else {
              model.project.terminal_pty_cols
            },
            terminal_emulator: emulator,
          }
        }
        None => model.project
      }
      let float = if model.project.workspace is None {
        {
          ..model.float,
          message: tr(
            model.lang,
            "Open a project first, then open its terminal.",
            "请先打开项目，然后打开其终端。",
          ),
        }
      } else {
        { ..model.float, message: "", }
      }
      ({ ..model, float, project, }, commands)
    }
    FloatTerminalReconnect => {
      let commands : Array[MachineCommand] = []
      if model.project.terminal_id != "" {
        commands.push(ProjectCloseTerminal(model.project.terminal_id))
      }
      match model.project.workspace {
        Some(record) => {
          let (target_rows, target_cols) = terminal_float_pty_size(model)
          commands.push(
            ProjectOpenTerminal(record.id, target_rows, target_cols),
          )
          (
            {
              ..model,
              project: {
                ..model.project,
                terminal_id: "",
                terminal_text: "",
                terminal_cursor: 0L,
                terminal_focus: true,
                terminal_state: TerminalOpening,
                terminal_eof: false,
                terminal_error: "",
                terminal_read_in_flight: false,
                terminal_target_rows: target_rows,
                terminal_target_cols: target_cols,
                terminal_pty_rows: target_rows,
                terminal_pty_cols: target_cols,
                terminal_scroll_epoch: model.project.terminal_scroll_epoch + 1,
                terminal_emulator: terminal_emulator_for_size(
                  target_rows, target_cols,
                ),
              },
            },
            commands,
          )
        }
        None => (model, commands)
      }
    }
    FloatNoop => (model, none)
    CloseWindow => (model, none)
    UiNoop => (model, none)
    SearchQuery(_) | SearchSubmit | SearchLoaded(_, _) =>
      update_search(model, msg)
  }
  let (finished, finished_commands) = bot_setup_advance(msg, next, commands)
  let closed = if surface_before != navigation_surface_key(finished) {
    { ..finished, inbox: { ..finished.inbox, open_decision: "" } }
  } else {
    finished
  }
  (closed, finished_commands)
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  let (next, _) = update_full(model, msg)
  next
}

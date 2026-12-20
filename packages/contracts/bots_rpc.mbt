///|
/// ADR-0017 P0.3 Bot / Chat RPC surface.
///
/// Method names are additive. Every request carries `client_request_id`; the
/// host's existing response cache is the idempotency authority for retries.

// ---------------------------------------------------------------------------
// Methods
// ---------------------------------------------------------------------------

///|
pub const METHOD_BOT_LIST : String = "bot.list"

///|
pub const METHOD_BOT_GET : String = "bot.get"

///|
pub const METHOD_BOT_CREATE : String = "bot.create"

///|
pub const METHOD_BOT_UPDATE : String = "bot.update"

///|
/// ADR-0017 §4.2: change one Bot's Off/Ask/Auto creation policy, Agent caps
/// and software allowlist. Policy changes always emit `bot.policy.changed`.
pub const METHOD_BOT_POLICY_UPDATE : String = "bot.policy.update"

///|
pub const METHOD_BOT_ARCHIVE : String = "bot.archive"

///|
/// Read a Bot's one shared memory file (ADR-0017 §5.1). Host-mediated.
pub const METHOD_BOT_MEMORY_READ : String = "bot.memory.read"

///|
/// Host-mediated write of a Bot's shared memory. `base_digest` is the digest
/// last read by the editor; a stale digest is refused instead of overwriting.
pub const METHOD_BOT_MEMORY_WRITE : String = "bot.memory.write"

///|
/// Shared memory content limit, matching the document output cap.
pub const BOT_MEMORY_MAX_BYTES : Int = 262_144

///|
pub const METHOD_BOT_AGENT_LIST : String = "bot.agent.list"

///|
pub const METHOD_BOT_AGENT_CREATE : String = "bot.agent.create"

///|
pub const METHOD_BOT_AGENT_SUSPEND : String = "bot.agent.suspend"

///|
pub const METHOD_BOT_AGENT_RETIRE : String = "bot.agent.retire"

///|
/// Remove a retired Agent from the workspace. Only retired Agents can be
/// deleted; the event keeps an audit tombstone for old sessions.
pub const METHOD_BOT_AGENT_DELETE : String = "bot.agent.delete"

///|
pub const METHOD_CHAT_LIST : String = "chat.list"

///|
pub const METHOD_CHAT_GET : String = "chat.get"

///|
pub const METHOD_CHAT_CREATE : String = "chat.create"

///|
/// ADR-0024 P4: add one active Bot participant to an active Chat. The Chat
/// ID and transcript stay unchanged; a project Chat requires the target Bot
/// to hold an active Project membership.
pub const METHOD_CHAT_PARTICIPANT_ADD : String = "chat.participant.add"

///|
/// ADR-0024 P4: remove one Bot participant. The Bot's non-terminal
/// AgentSession ends with `end_reason=participant_removed`; removing the last
/// active participant is refused so the owner archives the Chat instead.
pub const METHOD_CHAT_PARTICIPANT_REMOVE : String = "chat.participant.remove"

///|
pub const METHOD_CHAT_AGENT_SESSION_START : String = "chat.agent_session.start"

///|
pub const METHOD_CHAT_AGENT_SESSION_END : String = "chat.agent_session.end"

///|
/// ADR-0017 §3.5 atomic Agent handoff command. The host prepares the target
/// runtime first, then commits ended -> switched -> started in one store
/// transaction. A UI never edits AgentSession fields directly to switch.
pub const METHOD_CHAT_AGENT_SWITCH : String = "chat.agent.switch"

///|
pub const METHOD_CHAT_SEND : String = "chat.send"

///|
pub const METHOD_CHAT_READ : String = "chat.read"

///|
pub const METHOD_CHAT_STOP : String = "chat.stop"

///|
pub const METHOD_CHAT_MESSAGES : String = "chat.messages"

///|
pub const METHOD_PROJECT_MEMBERSHIP_LIST : String = "project.membership.list"

///|
pub const METHOD_PROJECT_MEMBERSHIP_ADD : String = "project.membership.add"

///|
pub const METHOD_PROJECT_MEMBERSHIP_REMOVE : String = "project.membership.remove"

// ---------------------------------------------------------------------------
// Errors
// ---------------------------------------------------------------------------

///|
pub const BOTS_ERR_INVALID : String = "invalid"

///|
pub const BOTS_ERR_NOT_FOUND : String = "not_found"

///|
pub const BOTS_ERR_CONFLICT : String = "conflict"

///|
pub const BOTS_ERR_UNAUTHORIZED : String = "unauthorized"

///|
pub const BOTS_ERR_UNSUPPORTED : String = "unsupported"

///|
/// Off-policy Agent creation rejection (ADR-0017 §4.2): the Bot keeps its
/// existing Agents, but no new Agent can be created until the owner changes
/// the policy.
pub const BOTS_ERR_AGENT_CREATION_DISABLED : String = "agent_creation_disabled"

///|
pub const BOTS_ERR_INTERNAL : String = "internal"

///|
pub fn bots_error_label(kind : String) -> String {
  match kind {
    "invalid" => "InvalidRequest"
    "not_found" => "NotFound"
    "conflict" => "Conflict"
    "unauthorized" => "Unauthorized"
    "unsupported" => "Unsupported"
    "agent_creation_disabled" => "CreationDisabled"
    _ => "Internal"
  }
}

///|
pub fn bots_error(kind : String, message : String) -> RpcError {
  RpcError::new(
    ERR_HOST,
    bots_error_label(kind) + ": " + message,
    data=json_object([
      ("kind", json_string(kind)),
      ("reason", json_string(message)),
    ]),
  )
}

///|
/// Map a domain/store rejection to the canonical Bot/Chat error kinds.
pub fn bots_error_from_message(message : String) -> RpcError {
  let lower = message.to_lower()
  if lower.contains("policy is off") {
    return bots_error(BOTS_ERR_AGENT_CREATION_DISABLED, message)
  }
  if lower.contains("not found") {
    return bots_error(BOTS_ERR_NOT_FOUND, message)
  }
  if lower.contains("already exists") ||
    lower.contains("already taken") ||
    lower.contains("read-only") ||
    lower.contains("cap reached") ||
    lower.contains("at most one") ||
    lower.contains("at least one") ||
    lower.contains("no active bot participant") ||
    lower.contains("no active agentsession") ||
    lower.contains("recipient_bot_id is required") ||
    lower.contains("concurrency") ||
    lower.contains("cannot transition") ||
    lower.contains("cannot be") ||
    lower.contains("immutable") ||
    lower.contains("different") ||
    lower.contains("does not bind") ||
    lower.contains("consumed") ||
    lower.contains("pending") ||
    lower.contains("denied") ||
    lower.contains("expired") ||
    lower.contains("is not active") {
    return bots_error(BOTS_ERR_CONFLICT, message)
  }
  if lower.contains("membership") || lower.contains("not an active") {
    return bots_error(BOTS_ERR_UNAUTHORIZED, message)
  }
  if lower.contains("required") ||
    lower.contains("not canonical") ||
    lower.contains("unknown") ||
    lower.contains("invalid") ||
    lower.contains("incomplete") ||
    lower.contains("exceeds") ||
    lower.contains("allowlist") ||
    lower.contains("negative") ||
    lower.contains("does not use") ||
    lower.contains("no changed fields") {
    return bots_error(BOTS_ERR_INVALID, message)
  }
  bots_error(BOTS_ERR_INTERNAL, message)
}

// ---------------------------------------------------------------------------
// Result records
// ---------------------------------------------------------------------------

///|
/// Per-participant Bot execution state surfaced on a Chat detail (ADR-0024
/// §3). A multi-Bot Chat can have one non-terminal AgentSession per Bot, so
/// clients read each Bot's session here instead of the legacy single-session
/// fields. `active_agent_session` / `latest_agent_session` / `agent` are
/// omitted when absent so older payloads stay byte-compatible.
pub(all) struct ChatParticipantState {
  participant : ChatParticipant
  active_agent_session : AgentSession?
  latest_agent_session : AgentSession?
  agent : AgentRecord?
}

///|
pub fn ChatParticipantState::new(
  participant~ : ChatParticipant,
  active_agent_session~ : AgentSession? = None,
  latest_agent_session~ : AgentSession? = None,
  agent~ : AgentRecord? = None,
) -> ChatParticipantState {
  {
    participant,
    active_agent_session,
    latest_agent_session,
    agent,
  }
}

///|
pub fn ChatParticipantState::to_json(
  self : ChatParticipantState,
) -> @json.Json {
  let entries : Array[(String, @json.Json)] = [
    ("participant", self.participant.to_json()),
  ]
  match self.active_agent_session {
    Some(session) => entries.push(("active_agent_session", session.to_json()))
    None => ()
  }
  match self.latest_agent_session {
    Some(session) => entries.push(("latest_agent_session", session.to_json()))
    None => ()
  }
  match self.agent {
    Some(agent) => entries.push(("agent", agent.to_json()))
    None => ()
  }
  json_object(entries)
}

///|
pub fn chat_participant_state_from_json(
  json : @json.Json,
) -> ChatParticipantState? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let participant = match object.get("participant") {
    Some(value) =>
      match chat_participant_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let active_agent_session = match object.get("active_agent_session") {
    Some(@json.Json::Null) => None
    Some(value) => chat_agent_session_from_json(value)
    None => None
  }
  let latest_agent_session = match object.get("latest_agent_session") {
    Some(@json.Json::Null) => None
    Some(value) => chat_agent_session_from_json(value)
    None => None
  }
  let agent = match object.get("agent") {
    Some(@json.Json::Null) => None
    Some(value) => agent_from_json(value)
    None => None
  }
  Some({
    participant,
    active_agent_session,
    latest_agent_session,
    agent,
  })
}

///|
/// `chat.get` / `chat.list` entry: the durable Chat, its participant
/// relations, the active AgentSession (or none) and the bound Agent summary.
pub(all) struct ChatDetail {
  chat : ChatRecord
  participants : Array[ChatParticipant]
  active_agent_session : AgentSession?
  agent : AgentRecord?
  /// Most recent AgentSession of the Chat, including a terminal one (for
  /// example after project access revocation or archive). Omitted from JSON
  /// when absent so older ChatDetail payloads stay byte-compatible.
  latest_agent_session : AgentSession?
  /// ADR-0024 §3: per-participant session state. Omitted from JSON when empty
  /// so single-Bot and pre-P4 payloads stay byte-compatible.
  participant_states : Array[ChatParticipantState]
}

///|
pub fn ChatDetail::new(
  chat~ : ChatRecord,
  participants~ : Array[ChatParticipant],
  active_agent_session~ : AgentSession? = None,
  agent~ : AgentRecord? = None,
  latest_agent_session~ : AgentSession? = None,
  participant_states~ : Array[ChatParticipantState] = [],
) -> ChatDetail {
  {
    chat,
    participants,
    active_agent_session,
    agent,
    latest_agent_session,
    participant_states,
  }
}

///|
pub fn ChatDetail::to_json(self : ChatDetail) -> @json.Json {
  let participants : Array[@json.Json] = []
  for participant in self.participants {
    participants.push(participant.to_json())
  }
  let entries : Array[(String, @json.Json)] = [
    ("chat", self.chat.to_json()),
    ("participants", json_array(participants)),
    (
      "active_agent_session",
      match self.active_agent_session {
        Some(session) => session.to_json()
        None => json_null()
      },
    ),
    (
      "agent",
      match self.agent {
        Some(agent) => agent.to_json()
        None => json_null()
      },
    ),
  ]
  match self.latest_agent_session {
    Some(session) => entries.push(("latest_agent_session", session.to_json()))
    None => ()
  }
  if self.participant_states.length() > 0 {
    entries.push(
      (
        "participant_states",
        json_array(
          self.participant_states.map(fn(state) { state.to_json() }),
        ),
      ),
    )
  }
  json_object(entries)
}

///|
pub fn chat_detail_from_json(json : @json.Json) -> ChatDetail? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let chat = match object.get("chat") {
    Some(value) =>
      match chat_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let participants : Array[ChatParticipant] = []
  match object.get("participants") {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match chat_participant_from_json(item) {
          Some(participant) => participants.push(participant)
          None => ()
        }
      }
    _ => ()
  }
  let active_agent_session = match object.get("active_agent_session") {
    Some(@json.Json::Null) => None
    Some(value) => chat_agent_session_from_json(value)
    None => None
  }
  let agent = match object.get("agent") {
    Some(@json.Json::Null) => None
    Some(value) => agent_from_json(value)
    None => None
  }
  let latest_agent_session = match object.get("latest_agent_session") {
    Some(@json.Json::Null) => None
    Some(value) => chat_agent_session_from_json(value)
    None => None
  }
  let participant_states : Array[ChatParticipantState] = []
  match object.get("participant_states") {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match chat_participant_state_from_json(item) {
          Some(state) => participant_states.push(state)
          None => ()
        }
      }
    _ => ()
  }
  Some({
    chat,
    participants,
    active_agent_session,
    agent,
    latest_agent_session,
    participant_states,
  })
}

///|
/// Result of `chat.agent.switch`: the Chat after the handoff, both sessions,
/// the target Agent, the visible boundary reference and both permission
/// snapshot hashes (ADR-0017 §3.5).
pub(all) struct ChatAgentSwitchResult {
  chat : ChatDetail
  from_session : AgentSession
  to_session : AgentSession
  agent : AgentRecord
  boundary_id : String
  old_permission_snapshot_hash : String
  new_permission_snapshot_hash : String
}

///|
pub fn ChatAgentSwitchResult::new(
  chat~ : ChatDetail,
  from_session~ : AgentSession,
  to_session~ : AgentSession,
  agent~ : AgentRecord,
  boundary_id~ : String,
  old_permission_snapshot_hash~ : String,
  new_permission_snapshot_hash~ : String,
) -> ChatAgentSwitchResult {
  {
    chat,
    from_session,
    to_session,
    agent,
    boundary_id,
    old_permission_snapshot_hash,
    new_permission_snapshot_hash,
  }
}

///|
pub fn ChatAgentSwitchResult::to_json(
  self : ChatAgentSwitchResult,
) -> @json.Json {
  json_object([
    ("chat", self.chat.to_json()),
    ("from_session", self.from_session.to_json()),
    ("to_session", self.to_session.to_json()),
    ("agent", self.agent.to_json()),
    ("boundary_id", json_string(self.boundary_id)),
    (
      "old_permission_snapshot_hash",
      json_string(self.old_permission_snapshot_hash),
    ),
    (
      "new_permission_snapshot_hash",
      json_string(self.new_permission_snapshot_hash),
    ),
  ])
}

///|
pub fn chat_agent_switch_result_from_json(
  json : @json.Json,
) -> ChatAgentSwitchResult? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let chat = match object.get("chat") {
    Some(value) =>
      match chat_detail_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let from_session = match object.get("from_session") {
    Some(value) =>
      match chat_agent_session_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let to_session = match object.get("to_session") {
    Some(value) =>
      match chat_agent_session_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let agent = match object.get("agent") {
    Some(value) =>
      match agent_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let boundary_id = match string_field(object, "boundary_id") {
    Some(value) => value
    None => return None
  }
  let old_hash = match string_field(object, "old_permission_snapshot_hash") {
    Some(value) => value
    None => return None
  }
  let new_hash = match string_field(object, "new_permission_snapshot_hash") {
    Some(value) => value
    None => return None
  }
  Some({
    chat,
    from_session,
    to_session,
    agent,
    boundary_id,
    old_permission_snapshot_hash: old_hash,
    new_permission_snapshot_hash: new_hash,
  })
}

///|
pub(all) struct ChatReadResult {
  session_id : String
  runtime_session_id : String
  cursor : Int64
  text : String
  state : String
  pending_decision : String
  /// Assistant reasoning accumulated for the current turn. It is a snapshot,
  /// not a cursor delta, so a late poll cannot duplicate or lose a thought.
  thinking : String
  /// Assistant-visible answer accumulated for the current turn. Empty after
  /// the host projects the final answer into `chat.messages`.
  answer : String
  /// Terminal reason when `state` is ended/failed/lost (for example
  /// `project_access_revoked`). Empty while the session is running.
  end_reason : String
}

///|
pub fn ChatReadResult::new(
  session_id~ : String,
  runtime_session_id~ : String,
  cursor~ : Int64,
  text~ : String,
  state~ : String,
  pending_decision~ : String = "",
  thinking~ : String = "",
  answer~ : String = "",
  end_reason~ : String = "",
) -> ChatReadResult {
  {
    session_id,
    runtime_session_id,
    cursor,
    text,
    state,
    pending_decision,
    thinking,
    answer,
    end_reason,
  }
}

///|
pub fn ChatReadResult::to_json(self : ChatReadResult) -> @json.Json {
  let entries : Array[(String, @json.Json)] = [
    ("session_id", json_string(self.session_id)),
    ("runtime_session_id", json_string(self.runtime_session_id)),
    ("cursor", json_int64(self.cursor)),
    ("text", json_string(self.text)),
    ("state", json_string(self.state)),
    ("pending_decision", json_string(self.pending_decision)),
    ("thinking", json_string(self.thinking)),
    ("answer", json_string(self.answer)),
  ]
  if self.end_reason != "" {
    entries.push(("end_reason", json_string(self.end_reason)))
  }
  json_object(entries)
}

///|
pub fn chat_read_result_from_json(json : @json.Json) -> ChatReadResult? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let session_id = match string_field(object, "session_id") {
    Some(value) => value
    None => return None
  }
  Some({
    session_id,
    runtime_session_id: string_field_or(object, "runtime_session_id", ""),
    cursor: int64_field_or(object, "cursor", 0L),
    text: string_field_or(object, "text", ""),
    state: string_field_or(object, "state", ""),
    pending_decision: string_field_or(object, "pending_decision", ""),
    thinking: string_field_or(object, "thinking", ""),
    answer: string_field_or(object, "answer", ""),
    end_reason: string_field_or(object, "end_reason", ""),
  })
}

///|
pub(all) struct ChatSendResult {
  message : ChatMessage
  session : AgentSession
  /// ADR-0024 §3: Bot participant selected for this turn. Empty on pre-P4
  /// payloads and omitted from JSON so old records stay byte-compatible.
  routed_bot_id : String
}

///|
pub fn ChatSendResult::to_json(self : ChatSendResult) -> @json.Json {
  let entries : Array[(String, @json.Json)] = [
    ("message", self.message.to_json()),
    ("session", self.session.to_json()),
  ]
  if self.routed_bot_id != "" {
    entries.push(("routed_bot_id", json_string(self.routed_bot_id)))
  }
  json_object(entries)
}

///|
pub fn chat_send_result_from_json(json : @json.Json) -> ChatSendResult? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let message = match object.get("message") {
    Some(value) =>
      match chat_message_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  let session = match object.get("session") {
    Some(value) =>
      match chat_agent_session_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  Some({
    message,
    session,
    routed_bot_id: string_field_or(object, "routed_bot_id", ""),
  })
}

///|
pub(all) struct ChatStopResult {
  session : AgentSession
  stopped : Bool
}

///|
pub fn ChatStopResult::to_json(self : ChatStopResult) -> @json.Json {
  json_object([
    ("session", self.session.to_json()),
    ("stopped", json_bool(self.stopped)),
  ])
}

///|
pub fn chat_stop_result_from_json(json : @json.Json) -> ChatStopResult? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  let session = match object.get("session") {
    Some(value) =>
      match chat_agent_session_from_json(value) {
        Some(record) => record
        None => return None
      }
    None => return None
  }
  Some({ session, stopped: bool_field_or(object, "stopped", false), })
}

// ---------------------------------------------------------------------------
// Params
// ---------------------------------------------------------------------------

///|
pub fn bot_list_params(client_request_id : String) -> Map[String, @json.Json] {
  Map([("client_request_id", json_string(client_request_id))])
}

///|
pub fn bot_get_params(
  client_request_id : String,
  bot_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
  ])
}

///|
pub fn bot_create_params(
  client_request_id : String,
  bot : BotRecord,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot", bot.to_json()),
  ])
}

///|
pub fn bot_update_params(
  client_request_id : String,
  bot : BotRecord,
  changed_fields : Array[String],
  version : Int32,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot", bot.to_json()),
    ("changed_fields", json_string_array(changed_fields)),
    ("version", json_int(version)),
  ])
}

///|
pub fn bot_policy_update_params(
  client_request_id : String,
  bot_id : String,
  create_policy : String,
  agent_count_cap : Int,
  agent_concurrency_cap : Int,
  software_allowlist : Array[String],
  actor~ : String = "owner",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
    ("create_policy", json_string(create_policy)),
    ("agent_count_cap", json_int(agent_count_cap)),
    ("agent_concurrency_cap", json_int(agent_concurrency_cap)),
    ("software_allowlist", json_string_array(software_allowlist)),
    ("actor", json_string(actor)),
  ])
}

///|
pub fn bot_archive_params(
  client_request_id : String,
  bot_id : String,
  reason : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
    ("reason", json_string(reason)),
  ])
}

///|
pub fn bot_memory_read_params(
  client_request_id : String,
  bot_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
  ])
}

///|
pub fn bot_memory_write_params(
  client_request_id : String,
  bot_id : String,
  content : String,
  base_digest~ : String = "",
  actor~ : String = "owner",
  agent_id~ : String = "",
  agent_session_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
    ("content", json_string(content)),
    ("base_digest", json_string(base_digest)),
    ("actor", json_string(actor)),
    ("agent_id", json_string(agent_id)),
    ("agent_session_id", json_string(agent_session_id)),
  ])
}

///|
pub fn bot_agent_list_params(
  client_request_id : String,
  bot_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
  ])
}

///|
pub fn bot_agent_create_params(
  client_request_id : String,
  bot_id : String,
  agent : AgentRecord,
  decision_id~ : String = "",
  source~ : String = "manual",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("bot_id", json_string(bot_id)),
    ("agent", agent.to_json()),
    ("decision_id", json_string(decision_id)),
    ("source", json_string(source)),
  ])
}

///|
pub fn bot_agent_suspend_params(
  client_request_id : String,
  agent_id : String,
  reason : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("agent_id", json_string(agent_id)),
    ("reason", json_string(reason)),
  ])
}

///|
pub fn bot_agent_retire_params(
  client_request_id : String,
  agent_id : String,
  reason : String,
) -> Map[String, @json.Json] {
  bot_agent_suspend_params(client_request_id, agent_id, reason)
}

///|
pub fn bot_agent_delete_params(
  client_request_id : String,
  agent_id : String,
  reason : String,
) -> Map[String, @json.Json] {
  bot_agent_suspend_params(client_request_id, agent_id, reason)
}

///|
pub fn chat_list_params(
  client_request_id : String,
  project_id : String,
  bot_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("project_id", json_string(project_id)),
    ("bot_id", json_string(bot_id)),
  ])
}

///|
pub fn chat_get_params(
  client_request_id : String,
  chat_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
  ])
}

///|
pub fn chat_create_params(
  client_request_id : String,
  chat : ChatRecord,
  bot_id : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat", chat.to_json()),
    ("bot_id", json_string(bot_id)),
    ("participant_bot_ids", json_string_array([bot_id])),
  ])
}

///|
pub fn chat_participant_add_params(
  client_request_id : String,
  chat_id : String,
  bot_id : String,
  actor~ : String = "owner",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("bot_id", json_string(bot_id)),
    ("actor", json_string(actor)),
  ])
}

///|
pub fn chat_participant_remove_params(
  client_request_id : String,
  chat_id : String,
  bot_id : String,
  reason~ : String = "",
  actor~ : String = "owner",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("bot_id", json_string(bot_id)),
    ("reason", json_string(reason)),
    ("actor", json_string(actor)),
  ])
}

///|
pub fn chat_agent_session_start_params(
  client_request_id : String,
  chat_id : String,
  agent_id : String,
  workspace_id : String,
  workspace_root : String,
  worktree_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("agent_id", json_string(agent_id)),
    ("workspace_id", json_string(workspace_id)),
    ("workspace_root", json_string(workspace_root)),
    ("worktree_id", json_string(worktree_id)),
  ])
}

///|
pub fn chat_agent_switch_params(
  client_request_id : String,
  chat_id : String,
  agent_id : String,
  workspace_id : String,
  workspace_root : String,
  worktree_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("agent_id", json_string(agent_id)),
    ("workspace_id", json_string(workspace_id)),
    ("workspace_root", json_string(workspace_root)),
    ("worktree_id", json_string(worktree_id)),
  ])
}

///|
pub fn chat_agent_session_end_params(
  client_request_id : String,
  session_id : String,
  end_reason : String,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("session_id", json_string(session_id)),
    ("end_reason", json_string(end_reason)),
  ])
}

///|
pub fn chat_send_params(
  client_request_id : String,
  chat_id : String,
  text : String,
  actor~ : String = "owner",
  recipient_bot_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("text", json_string(text)),
    ("actor", json_string(actor)),
    ("recipient_bot_id", json_string(recipient_bot_id)),
  ])
}

///|
/// Optional `session_id` targets one participant's AgentSession in a
/// multi-Bot Chat (ADR-0024). Empty keeps the legacy Chat-level selection.
pub fn chat_read_params(
  client_request_id : String,
  chat_id : String,
  cursor : Int64,
  session_id~ : String = "",
) -> Map[String, @json.Json] {
  let entries : Array[(String, @json.Json)] = [
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("cursor", json_int64(cursor)),
  ]
  if session_id != "" {
    entries.push(("session_id", json_string(session_id)))
  }
  Map(entries)
}

///|
pub fn chat_stop_params(
  client_request_id : String,
  chat_id : String,
  end_reason~ : String = AGENT_SESSION_END_REASON_CANCELLED,
  session_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("session_id", json_string(session_id)),
    ("end_reason", json_string(end_reason)),
  ])
}

///|
/// Params for one `chat.messages` page.
///
/// Exactly one cursor mode is used, in this order of precedence:
/// - `after` non-empty: messages strictly newer than that id, oldest first.
/// - `before` non-empty: messages strictly older than that id, returned
///   oldest-first so a client can prepend the page in place.
/// - `latest = true`: the newest page, oldest-first within the page.
/// - otherwise: the oldest page, oldest first (the long-standing default).
///
/// All three additions are optional; a request that only sends `after` and
/// `limit` keeps the original behavior.
pub fn chat_messages_params(
  client_request_id : String,
  chat_id : String,
  after~ : String = "",
  limit~ : Int32 = 50,
  before~ : String = "",
  latest~ : Bool = false,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("chat_id", json_string(chat_id)),
    ("after", json_string(after)),
    ("limit", json_int(limit)),
    ("before", json_string(before)),
    ("latest", json_bool(latest)),
  ])
}

///|
/// An empty `project_id` lists every active ProjectMembership.
pub fn project_membership_list_params(
  client_request_id : String,
  project_id~ : String = "",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("project_id", json_string(project_id)),
  ])
}

///|
pub fn project_membership_add_params(
  client_request_id : String,
  project_id : String,
  bot_id : String,
  actor~ : String = "owner",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("project_id", json_string(project_id)),
    ("bot_id", json_string(bot_id)),
    ("actor", json_string(actor)),
  ])
}

///|
pub fn project_membership_remove_params(
  client_request_id : String,
  project_id : String,
  bot_id : String,
  reason~ : String = "",
  actor~ : String = "owner",
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", json_string(client_request_id)),
    ("project_id", json_string(project_id)),
    ("bot_id", json_string(bot_id)),
    ("reason", json_string(reason)),
    ("actor", json_string(actor)),
  ])
}

// ---------------------------------------------------------------------------
// Param parsers
// ---------------------------------------------------------------------------

///|
pub fn bot_id_param(params : Map[String, @json.Json]) -> Result[String, String] {
  match string_field(params, "bot_id") {
    Some(value) if value != "" => Ok(value)
    _ => Err("missing bot_id")
  }
}

///|
/// Optional `recipient_bot_id` for `chat.send`. Empty means the caller did not
/// address a Bot explicitly; a single-Bot Chat then uses its only active Bot,
/// while a multi-Bot Chat returns a conflict (ADR-0024 §1).
pub fn chat_recipient_bot_id_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "recipient_bot_id", "")
}

///|
/// Optional `reason` for `chat.participant.remove`.
pub fn chat_participant_reason_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "reason", "")
}

///|
pub fn chat_id_param(
  params : Map[String, @json.Json],
) -> Result[String, String] {
  match string_field(params, "chat_id") {
    Some(value) if value != "" => Ok(value)
    _ => Err("missing chat_id")
  }
}

///|
pub fn bot_agent_id_param(
  params : Map[String, @json.Json],
) -> Result[String, String] {
  match string_field(params, "agent_id") {
    Some(value) if value != "" => Ok(value)
    _ => Err("missing agent_id")
  }
}

///|
pub fn chat_agent_session_id_param(
  params : Map[String, @json.Json],
) -> Result[String, String] {
  match string_field(params, "session_id") {
    Some(value) if value != "" => Ok(value)
    _ => Err("missing session_id")
  }
}

///|
pub fn bot_record_param(
  params : Map[String, @json.Json],
) -> Result[BotRecord, String] {
  match params.get("bot") {
    Some(value) =>
      match bot_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed bot record")
      }
    None => Err("missing bot")
  }
}

///|
pub fn agent_record_param(
  params : Map[String, @json.Json],
) -> Result[AgentRecord, String] {
  match params.get("agent") {
    Some(value) =>
      match agent_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed agent record")
      }
    None => Err("missing agent")
  }
}

///|
pub fn chat_record_param(
  params : Map[String, @json.Json],
) -> Result[ChatRecord, String] {
  match params.get("chat") {
    Some(value) =>
      match chat_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed chat record")
      }
    None => Err("missing chat")
  }
}

///|
pub fn bot_changed_fields_param(
  params : Map[String, @json.Json],
) -> Array[String] {
  string_array_field(params, "changed_fields")
}

///|
pub fn bot_version_param(params : Map[String, @json.Json]) -> Int32 {
  int_field_or(params, "version", 1)
}

///|
pub fn bot_create_policy_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "create_policy", "")
}

///|
pub fn bot_agent_count_cap_param(params : Map[String, @json.Json]) -> Int {
  int_field_or(params, "agent_count_cap", -1)
}

///|
pub fn bot_agent_concurrency_cap_param(
  params : Map[String, @json.Json],
) -> Int {
  int_field_or(params, "agent_concurrency_cap", -1)
}

///|
pub fn bot_software_allowlist_param(
  params : Map[String, @json.Json],
) -> Array[String] {
  string_array_field(params, "software_allowlist")
}

///|
pub fn bot_reason_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "reason", "")
}

///|
pub fn bot_source_param(params : Map[String, @json.Json]) -> String {
  let value = string_field_or(params, "source", "")
  if value == "" {
    "manual"
  } else {
    value
  }
}

///|
pub fn bot_actor_param(params : Map[String, @json.Json]) -> String {
  let value = string_field_or(params, "actor", "")
  if value == "" {
    "owner"
  } else {
    value
  }
}

///|
pub fn bot_decision_id_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "decision_id", "")
}

///|
/// Empty content is valid: clearing shared memory is an owner action.
pub fn bot_memory_content_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "content", "")
}

///|
pub fn bot_memory_base_digest_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "base_digest", "")
}

///|
pub fn bot_memory_agent_id_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "agent_id", "")
}

///|
pub fn bot_memory_agent_session_id_param(
  params : Map[String, @json.Json],
) -> String {
  string_field_or(params, "agent_session_id", "")
}

///|
pub fn chat_project_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "project_id", "")
}

///|
pub fn chat_filter_by_bot(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "bot_id", "")
}

///|
pub fn chat_filter_runtime(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "agent_id", "")
}

///|
pub fn chat_scope_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "workspace_id", "")
}

///|
pub fn chat_workspace_root_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "workspace_root", "")
}

///|
pub fn chat_worktree_id_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "worktree_id", "")
}

///|
pub fn chat_text_param(
  params : Map[String, @json.Json],
) -> Result[String, String] {
  match string_field(params, "text") {
    Some(value) if value.trim() != "" => Ok(value)
    _ => Err("missing text")
  }
}

///|
pub fn chat_cursor_param(params : Map[String, @json.Json]) -> Int64 {
  int64_field_or(params, "cursor", 0L).max(0L)
}

///|
pub fn chat_after_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "after", "")
}

///|
pub fn chat_before_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "before", "")
}

///|
pub fn chat_latest_param(params : Map[String, @json.Json]) -> Bool {
  bool_field_or(params, "latest", false)
}

///|
pub fn chat_limit_param(params : Map[String, @json.Json]) -> Int32 {
  int_field_or(params, "limit", 50).max(1).min(200)
}

///|
pub fn chat_end_reason_param(params : Map[String, @json.Json]) -> String {
  let value = string_field_or(params, "end_reason", "")
  if value == "" {
    AGENT_SESSION_END_REASON_CANCELLED
  } else {
    value
  }
}

///|
pub fn chat_session_id_param(params : Map[String, @json.Json]) -> String {
  string_field_or(params, "session_id", "")
}

///|
pub fn project_id_param(
  params : Map[String, @json.Json],
) -> Result[String, String] {
  match string_field(params, "project_id") {
    Some(value) if value != "" => Ok(value)
    _ => Err("missing project_id")
  }
}

///|
pub fn project_membership_filter_param(
  params : Map[String, @json.Json],
) -> String {
  string_field_or(params, "project_id", "")
}

// ---------------------------------------------------------------------------
// Result builders / decoders
// ---------------------------------------------------------------------------

///|
fn bots_records_result(key : String, records : Array[@json.Json]) -> @json.Json {
  json_object([(key, json_array(records))])
}

///|
pub fn bots_list_result(bots : Array[BotRecord]) -> @json.Json {
  let records : Array[@json.Json] = []
  for bot in bots {
    records.push(bot.to_json())
  }
  bots_records_result("bots", records)
}

///|
pub fn bots_from_result(json : @json.Json) -> Result[Array[BotRecord], String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let items = match object.get("bots") {
    Some(@json.Json::Array(values)) => values
    _ => return Err("result has no bots")
  }
  let out : Array[BotRecord] = []
  for item in items {
    match bot_from_json(item) {
      Some(record) => out.push(record)
      None => return Err("malformed Bot record")
    }
  }
  Ok(out)
}

///|
pub fn bot_result(bot : BotRecord) -> @json.Json {
  json_object([("bot", bot.to_json())])
}

///|
pub fn bot_from_result(json : @json.Json) -> Result[BotRecord, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  match object.get("bot") {
    Some(value) =>
      match bot_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed Bot record")
      }
    None => Err("result has no bot")
  }
}

///|
pub(all) struct BotMemoryReadResult {
  bot_id : String
  content : String
  bytes : Int
  digest : String
}

///|
pub(all) struct BotMemoryWriteResult {
  bot_id : String
  /// The redacted content the host persisted, so the editor can settle on the
  /// saved text without a second read.
  content : String
  bytes : Int
  digest : String
  artifact_id : String
  redacted : Bool
}

///|
pub fn bot_memory_read_result(
  bot_id : String,
  content : String,
  digest : String,
) -> @json.Json {
  json_object([
    ("bot_id", json_string(bot_id)),
    ("content", json_string(content)),
    ("bytes", json_int(content.length())),
    ("digest", json_string(digest)),
  ])
}

///|
pub fn bot_memory_read_from_result(
  json : @json.Json,
) -> Result[BotMemoryReadResult, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let bot_id = match string_field(object, "bot_id") {
    Some(value) if value != "" => value
    _ => return Err("result has no bot_id")
  }
  let content = match string_field(object, "content") {
    Some(value) => value
    None => return Err("result has no content")
  }
  let digest = match string_field(object, "digest") {
    Some(value) => value
    None => return Err("result has no digest")
  }
  Ok({
    bot_id,
    content,
    bytes: int_field_or(object, "bytes", content.length()),
    digest,
  })
}

///|
pub fn bot_memory_write_result(
  bot_id : String,
  content : String,
  bytes : Int,
  digest : String,
  artifact_id : String,
  redacted~ : Bool = false,
) -> @json.Json {
  json_object([
    ("ok", json_bool(true)),
    ("bot_id", json_string(bot_id)),
    ("content", json_string(content)),
    ("bytes", json_int(bytes)),
    ("digest", json_string(digest)),
    ("artifact_id", json_string(artifact_id)),
    ("redacted", json_bool(redacted)),
  ])
}

///|
pub fn bot_memory_write_from_result(
  json : @json.Json,
) -> Result[BotMemoryWriteResult, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let bot_id = match string_field(object, "bot_id") {
    Some(value) if value != "" => value
    _ => return Err("result has no bot_id")
  }
  let content = match string_field(object, "content") {
    Some(value) => value
    None => return Err("result has no content")
  }
  let digest = match string_field(object, "digest") {
    Some(value) => value
    None => return Err("result has no digest")
  }
  Ok({
    bot_id,
    content,
    bytes: int_field_or(object, "bytes", content.length()),
    digest,
    artifact_id: string_field_or(object, "artifact_id", ""),
    redacted: bool_field_or(object, "redacted", false),
  })
}

///|
pub fn agents_list_result(agents : Array[AgentRecord]) -> @json.Json {
  let records : Array[@json.Json] = []
  for agent in agents {
    records.push(agent.to_json())
  }
  bots_records_result("agents", records)
}

///|
pub fn agents_from_result(
  json : @json.Json,
) -> Result[Array[AgentRecord], String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let items = match object.get("agents") {
    Some(@json.Json::Array(values)) => values
    _ => return Err("result has no agents")
  }
  let out : Array[AgentRecord] = []
  for item in items {
    match agent_from_json(item) {
      Some(record) => out.push(record)
      None => return Err("malformed Agent record")
    }
  }
  Ok(out)
}

///|
pub fn agent_result(agent : AgentRecord) -> @json.Json {
  json_object([("agent", agent.to_json())])
}

///|
pub fn agent_from_result(json : @json.Json) -> Result[AgentRecord, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  match object.get("agent") {
    Some(value) =>
      match agent_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed Agent record")
      }
    None => Err("result has no agent")
  }
}

///|
/// `bot.agent.create` under the Ask policy returns the pending owner Decision
/// instead of inventing an Agent. The owner approves it through
/// `decision.respond`, then retries with `decision_id`.
pub fn bot_agent_create_pending_result(
  decision : DecisionRecord,
) -> @json.Json {
  json_object([
    ("status", json_string("pending_decision")),
    ("decision", decision.to_json()),
  ])
}

///|
pub fn agent_create_pending_from_result(
  json : @json.Json,
) -> DecisionRecord? {
  let object = match as_object(json) {
    Some(value) => value
    None => return None
  }
  match object.get("decision") {
    Some(value) =>
      match object.get("status") {
        Some(@json.Json::String(status)) if status == "pending_decision" =>
          decision_from_json(value)
        _ => None
      }
    None => None
  }
}

///|
pub fn chat_result(detail : ChatDetail) -> @json.Json {
  detail.to_json()
}

///|
pub fn chat_from_result(json : @json.Json) -> Result[ChatDetail, String] {
  match chat_detail_from_json(json) {
    Some(value) => Ok(value)
    None => Err("malformed Chat detail")
  }
}

///|
pub fn chats_list_result(chats : Array[ChatDetail]) -> @json.Json {
  let records : Array[@json.Json] = []
  for chat in chats {
    records.push(chat.to_json())
  }
  bots_records_result("chats", records)
}

///|
pub fn chats_from_result(
  json : @json.Json,
) -> Result[Array[ChatDetail], String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let items = match object.get("chats") {
    Some(@json.Json::Array(values)) => values
    _ => return Err("result has no chats")
  }
  let out : Array[ChatDetail] = []
  for item in items {
    match chat_detail_from_json(item) {
      Some(value) => out.push(value)
      None => return Err("malformed Chat detail")
    }
  }
  Ok(out)
}

///|
pub fn chat_agent_session_result(session : AgentSession) -> @json.Json {
  json_object([("session", session.to_json())])
}

///|
pub fn chat_agent_session_from_result(
  json : @json.Json,
) -> Result[AgentSession, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  match object.get("session") {
    Some(value) =>
      match chat_agent_session_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed AgentSession record")
      }
    None => Err("result has no session")
  }
}

///|
pub fn chat_agent_switch_result(result : ChatAgentSwitchResult) -> @json.Json {
  result.to_json()
}

///|
pub fn chat_agent_switch_from_result(
  json : @json.Json,
) -> Result[ChatAgentSwitchResult, String] {
  match chat_agent_switch_result_from_json(json) {
    Some(value) => Ok(value)
    None => Err("malformed Chat Agent switch result")
  }
}

///|
/// One page of Chat history. `has_more` reports whether at least one more row
/// exists beyond the page in the direction the request asked for (newer for
/// `after` / the default oldest page, older for `before` / `latest`). It is
/// exact: the host peeks one row past `limit` instead of guessing from the
/// page length. Older hosts omit it; `chat_messages_page_from_result` then
/// falls back to the historical page-length heuristic.
pub fn chat_messages_result(
  messages : Array[ChatMessage],
  has_more~ : Bool = false,
) -> @json.Json {
  let records : Array[@json.Json] = []
  for message in messages {
    records.push(message.to_json())
  }
  json_object([
    ("messages", json_array(records)),
    ("has_more", json_bool(has_more)),
  ])
}

///|
pub struct ChatMessagesPage {
  messages : Array[ChatMessage]
  has_more : Bool
}

///|
pub fn chat_messages_from_result(
  json : @json.Json,
) -> Result[Array[ChatMessage], String] {
  match chat_messages_page_from_result(json) {
    Ok(page) => Ok(page.messages)
    Err(message) => Err(message)
  }
}

///|
pub fn chat_messages_page_from_result(
  json : @json.Json,
) -> Result[ChatMessagesPage, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let items = match object.get("messages") {
    Some(@json.Json::Array(values)) => values
    _ => return Err("result has no messages")
  }
  let out : Array[ChatMessage] = []
  for item in items {
    match chat_message_from_json(item) {
      Some(record) => out.push(record)
      None => return Err("malformed Chat message")
    }
  }
  Ok({
    messages: out,
    has_more: bool_field_or(object, "has_more", false),
  })
}

///|
pub fn chat_send_result(
  message : ChatMessage,
  session : AgentSession,
  routed_bot_id~ : String = "",
) -> @json.Json {
  ChatSendResult::{ message, session, routed_bot_id, }.to_json()
}

///|
pub fn chat_stop_result(session : AgentSession, stopped : Bool) -> @json.Json {
  ChatStopResult::{ session, stopped, }.to_json()
}

///|
pub fn chat_read_result(
  session : AgentSession,
  cursor : Int64,
  text : String,
  pending_decision : String,
  thinking~ : String = "",
  answer~ : String = "",
) -> @json.Json {
  ChatReadResult::new(
    session_id=session.id,
    runtime_session_id=session.runtime_session_id,
    cursor~,
    text~,
    state=session.state,
    pending_decision~,
    thinking~,
    answer~,
    end_reason=session.end_reason,
  ).to_json()
}

///|
pub fn project_memberships_result(
  memberships : Array[ProjectMembership],
) -> @json.Json {
  let records : Array[@json.Json] = []
  for membership in memberships {
    records.push(membership.to_json())
  }
  bots_records_result("memberships", records)
}

///|
pub fn project_memberships_from_result(
  json : @json.Json,
) -> Result[Array[ProjectMembership], String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  let items = match object.get("memberships") {
    Some(@json.Json::Array(values)) => values
    _ => return Err("result has no memberships")
  }
  let out : Array[ProjectMembership] = []
  for item in items {
    match project_membership_from_json(item) {
      Some(record) => out.push(record)
      None => return Err("malformed ProjectMembership record")
    }
  }
  Ok(out)
}

///|
pub fn project_membership_result(
  membership : ProjectMembership,
) -> @json.Json {
  json_object([("membership", membership.to_json())])
}

///|
pub fn project_membership_from_result(
  json : @json.Json,
) -> Result[ProjectMembership, String] {
  let object = match as_object(json) {
    Some(value) => value
    None => return Err("result is not an object")
  }
  match object.get("membership") {
    Some(value) =>
      match project_membership_from_json(value) {
        Some(record) => Ok(record)
        None => Err("malformed ProjectMembership record")
      }
    None => Err("result has no membership")
  }
}

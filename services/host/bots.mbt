///|
/// ADR-0017 P0.3 Bot / Chat RPC and Chat execution bridge.
///
/// Durable mutations go through `bots_store` domain commands. The store owns
/// validation and the append-only event log; this layer publishes the newly
/// appended events to live subscribers and maps the legacy runtime handlers
/// into canonical AgentSessions.

// ---------------------------------------------------------------------------
// Event bridge
// ---------------------------------------------------------------------------

///|
/// Publish every store event appended after `after` and advance the host's
/// sequence cursor. Caller holds `state.mutex`.
fn HostState::sync_bots_events_after(
  self : HostState,
  after : Int64,
) -> Unit {
  let mut cursor = after
  for ;; {
    let events = match self.store.load_events_since(cursor, 200) {
      Ok(value) => value
      Err(message) => {
        println("monexus-host: cannot read Bot/Chat events: " + message)
        break
      }
    }
    if events.length() == 0 {
      break
    }
    for event in events {
      self.publish(event)
      cursor = event.seq
    }
    if events.length() < 200 {
      break
    }
  }
  match self.store.last_seq() {
    Ok(seq) =>
      if seq + 1L > self.next_seq {
        self.next_seq = seq + 1L
      }
    Err(message) =>
      println("monexus-host: cannot advance Bot/Chat event cursor: " + message)
  }
}

// ---------------------------------------------------------------------------
// RPC dispatch
// ---------------------------------------------------------------------------

///|
async fn handle_bots_rpc(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  match request.method_name {
    @contracts.METHOD_BOT_LIST => handle_bot_list(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_GET => handle_bot_get(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_CREATE =>
      handle_bot_create(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_UPDATE =>
      handle_bot_update(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_POLICY_UPDATE =>
      handle_bot_policy_update(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_ARCHIVE =>
      handle_bot_archive(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_MEMORY_READ =>
      handle_bot_memory_read(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_MEMORY_WRITE =>
      handle_bot_memory_write(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_AGENT_LIST =>
      handle_bot_agent_list(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_AGENT_CREATE =>
      handle_bot_agent_create(state, sink, request, client_request_id)
    @contracts.METHOD_BOT_AGENT_SUSPEND =>
      handle_bot_agent_lifecycle(
        state,
        sink,
        request,
        client_request_id,
        suspend=true,
      )
    @contracts.METHOD_BOT_AGENT_RETIRE =>
      handle_bot_agent_lifecycle(
        state,
        sink,
        request,
        client_request_id,
        suspend=false,
      )
    @contracts.METHOD_BOT_AGENT_DELETE =>
      handle_bot_agent_delete(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_LIST =>
      handle_chat_list(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_GET =>
      handle_chat_get(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_CREATE =>
      handle_chat_create(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_PARTICIPANT_ADD =>
      handle_chat_participant_add(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_PARTICIPANT_REMOVE =>
      handle_chat_participant_remove(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_AGENT_SESSION_START =>
      handle_chat_agent_session_start(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_AGENT_SESSION_END =>
      handle_chat_agent_session_end(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_AGENT_SWITCH =>
      handle_chat_agent_switch(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_SEND =>
      handle_chat_send(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_READ =>
      handle_chat_read(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_STOP =>
      handle_chat_stop(state, sink, request, client_request_id)
    @contracts.METHOD_CHAT_MESSAGES =>
      handle_chat_messages(state, sink, request, client_request_id)
    @contracts.METHOD_PROJECT_MEMBERSHIP_LIST =>
      handle_project_membership_list(state, sink, request, client_request_id)
    @contracts.METHOD_PROJECT_MEMBERSHIP_ADD =>
      handle_project_membership_add(state, sink, request, client_request_id)
    @contracts.METHOD_PROJECT_MEMBERSHIP_REMOVE =>
      handle_project_membership_remove(state, sink, request, client_request_id)
    _ =>
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.method_not_found_error(request.method_name),
      )
  }
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

///|
async fn bots_param_error(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
  message : String,
) -> Unit {
  send_machine_error(
    state,
    sink,
    request,
    client_request_id,
    @contracts.bots_error(@contracts.BOTS_ERR_INVALID, message),
  )
}

///|
async fn bots_domain_error(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
  message : String,
) -> Unit {
  send_machine_error(
    state,
    sink,
    request,
    client_request_id,
    @contracts.bots_error_from_message(message),
  )
}

///|
fn bots_last_seq_or_zero(state : HostState) -> Int64 {
  match state.store.last_seq() {
    Ok(value) => value
    Err(_) => 0L
  }
}

///|
/// Project assistant-visible turn text into the canonical Chat transcript.
/// Caller holds `state.mutex`; only ACP `agent_message_chunk` text reaches it.
/// Returns the Chat id when a reply was persisted, so the caller can settle
/// the Chat's human-acceptance Task (ADR-0022 §3).
fn bots_record_assistant_message_locked(
  state : HostState,
  runtime_session_id : String,
  text : String,
  timestamp : String,
) -> String? {
  let sessions = match state.store.list_all_bot_agent_sessions() {
    Ok(value) => value
    Err(message) => {
      println("monexus-host: cannot list Chat AgentSessions: " + message)
      return None
    }
  }
  let mut target : @contracts.AgentSession? = None
  for session in sessions {
    if session.runtime_session_id == runtime_session_id {
      target = Some(session)
    }
  }
  match target {
    Some(session) => {
      // A revoked/ended AgentSession must never project late runtime output
      // into the transcript with its old permissions (ADR-0017 §4.1).
      if !@bots.agent_session_is_nonterminal(session.state) {
        return None
      }
      let chat = match state.store.get_chat(session.chat_id) {
        Ok(Some(value)) => value
        _ => return None
      }
      if chat.state != @contracts.CHAT_STATE_ACTIVE {
        return None
      }
      let agent = match state.store.get_agent(session.agent_id) {
        Ok(Some(value)) => value
        _ => return None
      }
      let participants = match state.store.list_chat_participants(chat.id) {
        Ok(value) => value
        _ => return None
      }
      // ADR-0024 §1/§5: an owner may only project assistant output while its
      // Bot is still an active participant with active Project membership.
      if !@bots.chat_has_active_bot_participant(
        chat.id,
        agent.bot_id,
        participants,
      ) {
        return None
      }
      if chat.project_id != "" {
        let memberships = match state.store.list_project_memberships(chat.project_id) {
          Ok(value) => value
          _ => return None
        }
        if !@bots.project_membership_active(
          chat.project_id,
          agent.bot_id,
          memberships,
        ) {
          return None
        }
      }
      let message = @contracts.ChatMessage::new(
        id=bots_new_message_id(@async.now()),
        chat_id=session.chat_id,
        role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
        body_ref="",
        body=@contracts.chat_message_body_bounded(text),
        digest=@contracts.chat_message_digest(text, ""),
        agent_session_id=session.id,
        created_at=timestamp,
      )
      let before = bots_last_seq_or_zero(state)
      match state.store.append_chat_message(message, timestamp) {
        Ok(_) => {
          state.sync_bots_events_after(before)
          Some(session.chat_id)
        }
        Err(message) => {
          println(
            "monexus-host: cannot append assistant Chat message: " + message,
          )
          None
        }
      }
    }
    None => None
  }
}

///|
fn bots_new_session_id(now : Int64) -> String {
  @contracts.new_agent_session_id(now)
}

///|
fn bots_new_message_id(now : Int64) -> String {
  @contracts.new_id("msg", now)
}

///|
fn bots_active_session_of(
  sessions : Array[@contracts.AgentSession],
) -> @contracts.AgentSession? {
  let mut found : @contracts.AgentSession? = None
  for session in sessions {
    if @bots.agent_session_is_nonterminal(session.state) {
      found = Some(session)
    }
  }
  found
}

///|
/// The non-terminal AgentSession owned by one Bot in a Chat, if any. Caller
/// holds `state.mutex`. ADR-0024 §1/§2 routes and starts per `(chat, bot)` so a
/// session of another Bot never blocks or receives this Bot's turn.
fn bots_active_session_for_bot_locked(
  state : HostState,
  chat_id : String,
  bot_id : String,
) -> Result[@contracts.AgentSession?, String] {
  let sessions = match state.store.list_chat_agent_sessions(chat_id) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let mut found : @contracts.AgentSession? = None
  for session in sessions {
    if !@bots.agent_session_is_nonterminal(session.state) {
      continue
    }
    match state.store.get_agent(session.agent_id) {
      Ok(Some(agent)) =>
        if agent.bot_id == bot_id {
          found = Some(session)
        }
      Ok(None) => ()
      Err(message) => return Err(message)
    }
  }
  Ok(found)
}

///|
fn bots_latest_session_of(
  sessions : Array[@contracts.AgentSession],
) -> @contracts.AgentSession? {
  if sessions.length() == 0 {
    return None
  }
  Some(sessions[sessions.length() - 1])
}

///|
/// First-send continuation context budget (UTF-8 bytes, including wrappers).
const CHAT_HANDOFF_CONTEXT_CAP : Int32 = 8_192

///|
const CHAT_HANDOFF_CONTEXT_HEADER : String =
  "[MoNexus Chat continuation context]\n" +
  "Earlier visible Chat messages, hidden from the timeline:\n"

///|
const CHAT_HANDOFF_CONTEXT_FOOTER : String =
  "[/MoNexus Chat continuation context]\n\n"

///|
fn utf8_byte_length(text : String) -> Int32 {
  @utf8.encode(text).length()
}

///|
fn utf8_char_width(ch : Char) -> Int32 {
  let code = ch.to_int()
  if code < 0x80 {
    1
  } else if code < 0x800 {
    2
  } else if code < 0x10000 {
    3
  } else {
    4
  }
}

///|
/// Take a suffix of at most `limit` UTF-8 bytes without splitting a code point.
fn utf8_suffix(text : String, limit : Int32) -> String {
  if limit <= 0 {
    return ""
  }
  let chars : Array[Char] = []
  let mut used = 0
  for ch in text.rev_iter() {
    let width = utf8_char_width(ch)
    if used + width > limit {
      break
    }
    chars.push(ch)
    used = used + width
  }
  String::from_array(chars.rev())
}

///|
/// Build the hidden first-send prompt prefix from visible messages supplied
/// newest-first. It keeps the most recent messages, trims the newest body from
/// its tail when it alone exceeds the budget, and always returns chronological
/// text. System boundaries and non user/assistant roles are never included.
fn chat_handoff_prefix(
  messages : Array[@contracts.ChatMessage],
) -> String {
  let overhead = utf8_byte_length(CHAT_HANDOFF_CONTEXT_HEADER) +
    utf8_byte_length(CHAT_HANDOFF_CONTEXT_FOOTER)
  let mut remaining = CHAT_HANDOFF_CONTEXT_CAP - overhead
  if remaining <= 0 {
    return ""
  }
  let lines : Array[String] = []
  for message in messages {
    let role = if message.role == @contracts.CHAT_MESSAGE_ROLE_USER {
      "user"
    } else if message.role == @contracts.CHAT_MESSAGE_ROLE_ASSISTANT {
      "assistant"
    } else {
      continue
    }
    if message.body == "" {
      continue
    }
    let label = role + ": "
    let cost = utf8_byte_length(label) +
      utf8_byte_length(message.body) +
      1
    if cost <= remaining {
      lines.push(label + message.body + "\n")
      remaining = remaining - cost
    } else {
      // Only the newest message may be partial: keep its tail so the most
      // recent words survive the byte budget.
      if lines.length() == 0 {
        let body_budget = remaining - utf8_byte_length(label) - 1
        let tail = utf8_suffix(message.body, body_budget)
        if tail != "" {
          lines.push(label + tail + "\n")
        }
      }
      break
    }
  }
  if lines.length() == 0 {
    return ""
  }
  let mut out = CHAT_HANDOFF_CONTEXT_HEADER
  for line in lines.rev() {
    out = out + line
  }
  out + CHAT_HANDOFF_CONTEXT_FOOTER
}

///|
/// Fetch enough visible history to fill the prefix budget. Messages arrive
/// newest-first so the builder can stop at the cap without loading an unbounded
/// Chat.
fn load_chat_handoff_messages(
  state : HostState,
  chat_id : String,
) -> Result[Array[@contracts.ChatMessage], String] {
  let out : Array[@contracts.ChatMessage] = []
  let mut before = ""
  let mut bytes = 0
  for ;; {
    let page = match
      state.store.list_chat_messages_before(chat_id, before, 200) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
    if page.length() == 0 {
      break
    }
    for message in page {
      out.push(message)
      bytes = bytes + utf8_byte_length(message.body)
    }
    before = page[page.length() - 1].id
    if page.length() < 200 || bytes >= CHAT_HANDOFF_CONTEXT_CAP {
      break
    }
  }
  Ok(out)
}

///|
fn HostState::chat_detail_locked(
  self : HostState,
  chat : @contracts.ChatRecord,
) -> Result[@contracts.ChatDetail, String] {
  let participants = match self.store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let sessions = match self.store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  // Legacy single-session fields stay compatible for one active session; a
  // multi-Bot Chat exposes each Bot's session in participant_states and leaves
  // the legacy active field empty (ADR-0024 §3).
  let active_sessions : Array[@contracts.AgentSession] = []
  for session in sessions {
    if @bots.agent_session_is_nonterminal(session.state) {
      active_sessions.push(session)
    }
  }
  let active = if active_sessions.length() == 1 {
    Some(active_sessions[0])
  } else {
    None
  }
  let latest = bots_latest_session_of(sessions)
  // Keep the bound Agent visible after a terminal session (revocation, archive
  // or normal end) so the Chat still names its Agent in read-only and Decision
  // views instead of falling back to "agent not loaded".
  let bound = match active {
    Some(session) => Some(session)
    None =>
      match latest {
        Some(session) => Some(session)
        None => None
      }
  }
  let agent = match bound {
    Some(session) =>
      match self.store.get_agent(session.agent_id) {
        Ok(value) => value
        Err(message) => return Err(message)
      }
    None => None
  }
  let participant_states : Array[@contracts.ChatParticipantState] = []
  for participant in participants {
    let mut active_for_bot : @contracts.AgentSession? = None
    let mut latest_for_bot : @contracts.AgentSession? = None
    for session in sessions {
      let session_agent = match self.store.get_agent(session.agent_id) {
        Ok(Some(value)) => Some(value)
        Ok(None) => None
        Err(message) => return Err(message)
      }
      match session_agent {
        Some(session_agent) =>
          if session_agent.bot_id == participant.bot_id {
            latest_for_bot = Some(session)
            if @bots.agent_session_is_nonterminal(session.state) {
              active_for_bot = Some(session)
            }
          }
        None => ()
      }
    }
    let bound_for_bot = match active_for_bot {
      Some(session) => Some(session)
      None =>
        match latest_for_bot {
          Some(session) => Some(session)
          None => None
        }
    }
    let agent_for_bot = match bound_for_bot {
      Some(session) =>
        match self.store.get_agent(session.agent_id) {
          Ok(value) => value
          Err(message) => return Err(message)
        }
      None => None
    }
    participant_states.push(
      @contracts.ChatParticipantState::new(
        participant~,
        active_agent_session=active_for_bot,
        latest_agent_session=latest_for_bot,
        agent=agent_for_bot,
      ),
    )
  }
  Ok(
    @contracts.ChatDetail::new(
      chat~,
      participants~,
      active_agent_session=active,
      agent~,
      latest_agent_session=latest,
      participant_states~,
    ),
  )
}

///|
/// ADR-0017 §4.1 project access hard gate. Caller holds `state.mutex`.
/// Returns an error when a project-scoped Chat's active Bot participant no
/// longer has active Project membership.
fn bots_chat_project_access_locked(
  state : HostState,
  chat : @contracts.ChatRecord,
) -> Result[Unit, String] {
  let participants = match state.store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let active_bot_ids : Array[String] = []
  for participant in participants {
    if participant.role == @contracts.CHAT_PARTICIPANT_ROLE_BOT &&
      participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      active_bot_ids.push(participant.bot_id)
    }
  }
  if active_bot_ids.length() == 0 {
    return Err("Chat has no active Bot participant")
  }
  if chat.project_id == "" {
    return Ok(())
  }
  let memberships = match state.store.list_project_memberships(chat.project_id) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  // ADR-0024 §2: every active participant in a Project Chat must still hold
  // active Project membership. A revoked Bot is removed from participants by
  // convergence, so a remaining participant keeps the Chat usable.
  for bot_id in active_bot_ids {
    if !@bots.project_membership_active(chat.project_id, bot_id, memberships) {
      return Err(
        "Chat Bot has no active Project membership: " + bot_id,
      )
    }
  }
  Ok(())
}

// ---------------------------------------------------------------------------
// Bot RPC
// ---------------------------------------------------------------------------

///|
async fn handle_bot_list(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  state.mutex.acquire()
  let result = state.store.list_bots()
  state.mutex.release()
  match result {
    Ok(bots) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_list_result(bots),
      )
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
async fn handle_bot_get(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  state.mutex.acquire()
  let result = state.store.get_bot(bot_id)
  state.mutex.release()
  match result {
    Ok(Some(bot)) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_result(bot),
      )
    Ok(None) =>
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Bot not found: " + bot_id),
      )
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
/// A Bot created without a home gets a managed one, `<state_dir>/bots/<id>`,
/// with a `workspace` folder its Chats can run in. The folder is prepared
/// before the record is stored, so a Bot never exists without its workspace.
/// A record the store will reject anyway (non-canonical id, blank name) is
/// passed through untouched so the store's own error is reported; the two
/// guards mirror `create_bot`, which tests the name for emptiness, not
/// whitespace.
async fn prepare_bot_home(
  state : HostState,
  bot : @contracts.BotRecord,
) -> Result[@contracts.BotRecord, String] {
  if bot.home.trim() != "" {
    return Ok(bot)
  }
  if !@contracts.is_bot_id(bot.id) || bot.name == "" {
    return Ok(bot)
  }
  let home = state.state_dir + "/bots/" + bot.id
  @fs.mkdir(
    home + "/workspace",
    permission=0o700,
    recursive=true,
    allow_exist=true,
  ) catch {
    error => return Err("cannot create Bot home: " + error.to_string())
  }
  Ok({ ..bot, home })
}

///|
async fn handle_bot_create(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot = match @contracts.bot_record_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot = match prepare_bot_home(state, bot) {
    Ok(value) => value
    Err(message) => {
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let actor = @contracts.bot_actor_param(request.params)
  let source = @contracts.bot_source_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.create_bot(bot, actor, source, now)
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_update(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot = match @contracts.bot_record_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let changed = @contracts.bot_changed_fields_param(request.params)
  let version = @contracts.bot_version_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.update_bot(bot, changed, version, now, actor)
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_policy_update(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let create_policy = @contracts.bot_create_policy_param(request.params)
  let agent_count_cap = @contracts.bot_agent_count_cap_param(request.params)
  let agent_concurrency_cap = @contracts.bot_agent_concurrency_cap_param(
    request.params,
  )
  let software_allowlist = @contracts.bot_software_allowlist_param(
    request.params,
  )
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.update_bot_policy(
    bot_id,
    create_policy,
    agent_count_cap,
    agent_concurrency_cap,
    software_allowlist,
    now,
    actor,
  )
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_archive(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let reason = @contracts.bot_reason_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.archive_bot(bot_id, reason, now, actor)
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_agent_list(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  state.mutex.acquire()
  let exists = match state.store.get_bot(bot_id) {
    Ok(Some(_)) => true
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Bot not found: " + bot_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.list_agents(bot_id)
  state.mutex.release()
  if exists {
    match result {
      Ok(agents) =>
        send_machine_result(
          state,
          sink,
          request,
          client_request_id,
          @contracts.agents_list_result(agents),
        )
      Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_agent_create(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let agent = match @contracts.agent_record_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if agent.bot_id != "" && agent.bot_id != bot_id {
    bots_param_error(
      state,
      sink,
      request,
      client_request_id,
      "Agent bot_id does not match the route Bot",
    )
    return
  }
  let decision_id = @contracts.bot_decision_id_param(request.params)
  let source = @contracts.bot_source_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  let record = { ..agent, bot_id, }
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let ask_policy = match state.store.get_bot(bot_id) {
    Ok(Some(bot)) =>
      bot.create_policy == @contracts.BOT_CREATE_POLICY_ASK
    _ => false
  }
  if ask_policy && decision_id == "" {
    match
      state.store.request_agent_creation_decision(
        bot_id,
        record,
        actor,
        source,
        now,
      ) {
      Ok(decision) => {
        state.sync_bots_events_after(before)
        state.mutex.release()
        send_machine_result(
          state,
          sink,
          request,
          client_request_id,
          @contracts.bot_agent_create_pending_result(decision),
        )
      }
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
      }
    }
    return
  }
  let result = state.store.create_agent(
    record,
    decision_id,
    actor,
    source,
    now,
  )
  match result {
    Ok(created) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.agent_result(created),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_bot_agent_lifecycle(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
  suspend~ : Bool,
) -> Unit {
  let agent_id = match @contracts.bot_agent_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let reason = @contracts.bot_reason_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = if suspend {
    state.store.suspend_agent(agent_id, reason, now, actor)
  } else {
    state.store.retire_agent(agent_id, reason, now, actor)
  }
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.agent_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
/// Tombstone a retired Agent. The row is retained for session history but the
/// store excludes it from `list_agents`.
async fn handle_bot_agent_delete(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let agent_id = match @contracts.bot_agent_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let reason = @contracts.bot_reason_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.delete_agent(agent_id, reason, now, actor)
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.agent_result(record),
      )
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

// ---------------------------------------------------------------------------
// Chat RPC
// ---------------------------------------------------------------------------

///|
async fn handle_chat_list(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let project_id = @contracts.chat_project_param(request.params)
  let bot_filter = @contracts.chat_filter_by_bot(request.params)
  state.mutex.acquire()
  let chats = match state.store.list_chats(project_id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let details : Array[@contracts.ChatDetail] = []
  for chat in chats {
    let include_chat = if bot_filter == "" {
      true
    } else {
      match state.store.get_chat_participant(chat.id, bot_filter) {
        Ok(Some(participant)) =>
          participant.state == @contracts.PARTICIPANT_STATE_ACTIVE
        _ => false
      }
    }
    if include_chat {
      match state.chat_detail_locked(chat) {
        Ok(detail) => details.push(detail)
        Err(message) => {
          state.mutex.release()
          bots_domain_error(state, sink, request, client_request_id, message)
          return
        }
      }
    }
  }
  state.mutex.release()
  send_machine_result(
    state,
    sink,
    request,
    client_request_id,
    @contracts.chats_list_result(details),
  )
}

///|
async fn handle_chat_get(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let detail = state.chat_detail_locked(chat)
  state.mutex.release()
  match detail {
    Ok(value) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.chat_result(value),
      )
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
async fn handle_chat_create(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat = match @contracts.chat_record_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let actor = @contracts.bot_actor_param(request.params)
  let source = @contracts.bot_source_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.create_chat(chat, [bot_id], actor, source, now)
  match result {
    Ok(record) => {
      state.sync_bots_events_after(before)
      let detail = state.chat_detail_locked(record)
      state.mutex.release()
      match detail {
        Ok(value) =>
          send_machine_result(
            state,
            sink,
            request,
            client_request_id,
            @contracts.chat_result(value),
          )
        Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
      }
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
/// ADR-0024 §3 `chat.participant.add`. Adds one active Bot participant to an
/// active Chat without changing the Chat id/record/transcript. Adding an
/// already-active participant is an idempotent no-op with no event or audit.
async fn handle_chat_participant_add(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = bots_last_seq_or_zero(state)
  let added = state.store.add_chat_participant(chat_id, bot_id, actor, now)
  state.sync_bots_events_after(before)
  let detail : Result[@contracts.ChatDetail, String] = match added {
    Ok(_) =>
      match state.store.get_chat(chat_id) {
        Ok(Some(chat)) => state.chat_detail_locked(chat)
        Ok(None) => Err("Chat not found: " + chat_id)
        Err(message) => Err(message)
      }
    Err(message) => Err(message)
  }
  state.mutex.release()
  match added {
    Ok(outcome) =>
      match detail {
        Ok(value) => {
          if outcome.changed {
            let project_label = if value.chat.project_id == "" {
              "not_project_scoped"
            } else {
              value.chat.project_id
            }
            audit(
              state,
              "chat.participant.add",
              actor,
              "chat/" + chat_id,
              "added",
              target=bot_id,
              policy="participant",
              detail="Chat: " +
              chat_id +
              "\nBot: " +
              bot_id +
              "\nProject: " +
              project_label,
            )
          }
          send_machine_result(
            state,
            sink,
            request,
            client_request_id,
            @contracts.chat_result(value),
          )
        }
        Err(message) =>
          bots_domain_error(state, sink, request, client_request_id, message)
      }
    Err(message) =>
      bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
/// ADR-0024 §3 `chat.participant.remove`. Ends the removed Bot's non-terminal
/// AgentSession with `end_reason=participant_removed`, expires its pending
/// decisions, stops its live runtime, appends `chat.participant.removed` and
/// leaves every other Bot's participant/session untouched. Removing the last
/// active participant is refused.
async fn handle_chat_participant_remove(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let reason = @contracts.chat_participant_reason_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = bots_last_seq_or_zero(state)
  let removed = state.store.remove_chat_participant(
    chat_id,
    bot_id,
    reason,
    actor,
    now,
    client_request_id=client_request_id,
  )
  state.sync_bots_events_after(before)
  let mut runtime_id = ""
  match removed {
    Ok(outcome) =>
      match outcome.ended_session {
        Some(session) => {
          expire_agent_session_decisions_locked(
            state,
            session.runtime_session_id,
            session.id,
            session.chat_id,
            now,
            "participant removed before the decision was answered",
          )
          if session.runtime_session_id != "" &&
            state.agent_sessions.contains(session.runtime_session_id) {
            runtime_id = session.runtime_session_id
          }
        }
        None => ()
      }
    Err(_) => ()
  }
  let detail : Result[@contracts.ChatDetail, String] = match removed {
    Ok(_) =>
      match state.store.get_chat(chat_id) {
        Ok(Some(chat)) => state.chat_detail_locked(chat)
        Ok(None) => Err("Chat not found: " + chat_id)
        Err(message) => Err(message)
      }
    Err(message) => Err(message)
  }
  state.mutex.release()
  match removed {
    Ok(outcome) => {
      let mut stop_error = ""
      if runtime_id != "" {
        match bot_runtime_stop(state, runtime_id) {
          Ok(_) => ()
          Err(message) => {
            stop_error = message
            state.mutex.acquire()
            let fallback = state.agent_sessions.get(runtime_id)
            state.mutex.release()
            match fallback {
              Some(runtime) =>
                finalize_agent_session(
                  state,
                  runtime,
                  @contracts.AGENT_STOP_CANCELLED,
                  "stopped after participant removed",
                )
              None => ()
            }
          }
        }
      }
      let ended_id = match outcome.ended_session {
        Some(session) => session.id
        None => ""
      }
      let detail_lines : Array[String] = [
        "Chat: " + chat_id,
        "Bot: " + bot_id,
        "Reason: " +
        (if reason.trim() == "" {
          "participant removed"
        } else {
          reason
        }),
        "ended AgentSession: " + (if ended_id == "" { "none" } else { ended_id }),
      ]
      if stop_error != "" {
        detail_lines.push("runtime stop error: " + stop_error)
      }
      audit(
        state,
        "chat.participant.remove",
        actor,
        "chat/" + chat_id,
        if stop_error == "" {
          "removed"
        } else {
          "removed_with_runtime_stop_error"
        },
        target=bot_id,
        policy="participant",
        detail=detail_lines.join("\n"),
      )
      match detail {
        Ok(value) =>
          send_machine_result(
            state,
            sink,
            request,
            client_request_id,
            @contracts.chat_result(value),
          )
        Err(message) =>
          bots_domain_error(state, sink, request, client_request_id, message)
      }
    }
    Err(message) =>
      bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
fn bots_permission_snapshot(
  bot : @contracts.BotRecord,
  agent : @contracts.AgentRecord,
  project_id : String,
  memberships : Array[@contracts.ProjectMembership],
) -> Result[Array[String], String] {
  let mut membership_active = false
  let mut project_policy : Array[String] = []
  if project_id != "" {
    for membership in memberships {
      if membership.bot_id == bot.id &&
        membership.state == @contracts.MEMBERSHIP_STATE_ACTIVE {
        membership_active = true
        project_policy = membership.access
      }
    }
  }
  let tool_allowlist = if agent.runtime_binding.tools.length() > 0 {
    agent.runtime_binding.tools
  } else {
    agent.permission_scope
  }
  let skill_allowlist = if agent.runtime_binding.skills.length() > 0 {
    agent.runtime_binding.skills
  } else {
    agent.permission_scope
  }
  @bots.effective_permission(
    @bots.PermissionRequest::new(
      org_policy=bot.permission_ceiling,
      bot_ceiling=bot.permission_ceiling,
      project_id~,
      project_policy~,
      project_membership_active=membership_active,
      agent_scope=agent.permission_scope,
      task_scope=agent.permission_scope,
      session_scope=agent.permission_scope,
      tool_allowlist~,
      skill_allowlist~,
    ),
  )
}

///|
/// Whether the Agent's runtime binding speaks ACP. Remote Agents store an
/// absolute Node command and use the `command` launch kind, but their adapter
/// is still ACP; the Chat session mode must follow the adapter or the start
/// path skips `initialize`/`session/new` and the first prompt fails with
/// `unknown session`.
fn agent_runtime_uses_acp(agent : @contracts.AgentRecord) -> Bool {
  let binding = agent.runtime_binding
  binding.launch_kind == @contracts.RUNTIME_LAUNCH_ACP ||
  binding.adapter_id.trim().to_lower() == "acp"
}

///|
/// Existing DSH Agents may predate the form default and store no arguments.
/// Their automation surface still lives behind `dsh --profile acp`, so use
/// that profile at launch instead of failing the handshake. Explicit commands
/// and arguments remain authoritative.
fn chat_agent_launch_binding(
  agent : @contracts.AgentRecord,
) -> (String, Array[String]) {
  let binding = agent.runtime_binding
  if !agent_runtime_uses_acp(agent) ||
    binding.software_id.trim().to_lower() != "dsh" {
    return (binding.command, binding.args)
  }
  let command = if binding.command.trim() == "" {
    "dsh"
  } else {
    binding.command
  }
  let executable = command.trim().to_lower()
  if binding.args.is_empty() &&
    (executable == "dsh" || executable.has_suffix("/dsh")) {
    (command, ["--profile", "acp"])
  } else {
    (command, binding.args)
  }
}

///|
/// Resolve and verify the Workspace/Worktree range a Chat AgentSession or
/// Agent switch will launch in. Caller holds `state.mutex`.
fn chat_session_workspace_root(
  state : HostState,
  workspace_id : String,
  requested_root : String,
  worktree_id : String,
) -> Result[String, @contracts.RpcError] {
  let workspace = match state.store.get_workspace(workspace_id) {
    Ok(Some(value)) => value
    Ok(None) => return Err(
      @contracts.bots_error(
        @contracts.BOTS_ERR_NOT_FOUND,
        "Workspace not found: " + workspace_id,
      ),
    )
    Err(message) => return Err(@contracts.bots_error_from_message(message))
  }
  if workspace.state != @contracts.WORKSPACE_STATE_AVAILABLE ||
    workspace.root == "" {
    return Err(
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Workspace is not available",
      ),
    )
  }
  let mut session_root = workspace.root
  if worktree_id != "" {
    let worktree = match state.store.get_worktree(worktree_id) {
      Ok(Some(value)) => value
      Ok(None) => return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Worktree not found: " + worktree_id,
        ),
      )
      Err(message) => return Err(@contracts.bots_error_from_message(message))
    }
    if worktree.workspace_id != workspace_id {
      return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree does not belong to workspace " + workspace_id,
        ),
      )
    }
    if worktree.state != @contracts.WORKTREE_STATE_READY {
      return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree is not ready: " + worktree.state,
        ),
      )
    }
    if worktree.path == "" || !worktree.path.has_prefix("/") {
      return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_INVALID,
          "Worktree path must be absolute and non-empty",
        ),
      )
    }
    if worktree.machine_id != workspace.machine_id {
      return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree machine does not match the Workspace machine",
        ),
      )
    }
    if requested_root != "" && requested_root != worktree.path {
      return Err(
        @contracts.bots_error(
          @contracts.BOTS_ERR_INVALID,
          "workspace_root does not match the selected worktree",
        ),
      )
    }
    session_root = worktree.path
  } else if requested_root != "" && requested_root != workspace.root {
    return Err(
      @contracts.bots_error(
        @contracts.BOTS_ERR_INVALID,
        "workspace_root does not match the Workspace record",
      ),
    )
  }
  Ok(session_root)
}

///|
/// Drop a runtime prepared for a switch that did not commit (or failed to
/// activate), then send the switch error.
async fn chat_switch_abort_runtime(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
  runtime_id : String,
  error : @contracts.RpcError,
) -> Unit {
  match bot_runtime_stop(state, runtime_id) {
    Ok(_) => ()
    Err(message) =>
      println(
        "monexus-host: cannot stop abandoned Agent switch runtime: " + message,
      )
  }
  send_machine_error(state, sink, request, client_request_id, error)
}

///|
async fn handle_chat_agent_session_start(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let agent_id = match @contracts.chat_filter_runtime(request.params) {
    value if value != "" => value
    _ => {
      bots_param_error(state, sink, request, client_request_id, "missing agent_id")
      return
    }
  }
  let workspace_id = @contracts.chat_scope_param(request.params)
  if workspace_id == "" {
    bots_param_error(state, sink, request, client_request_id, "missing workspace_id")
    return
  }
  let requested_root = @contracts.chat_workspace_root_param(request.params)
  let worktree_id = @contracts.chat_worktree_id_param(request.params)
  let now_ms = @async.now()
  let now = @contracts.format_rfc3339(now_ms)
  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let agent = match state.store.get_agent(agent_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Agent not found: " + agent_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot = match state.store.get_bot(agent.bot_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Bot not found: " + agent.bot_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if bot.state != @contracts.BOT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Bot is not active: " + bot.state),
    )
    return
  }
  if chat.state != @contracts.CHAT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Chat is archived"),
    )
    return
  }
  // ADR-0024 §2/§3: only this Agent's Bot is blocked by its own non-terminal
  // session; a different Bot's active session in the same Chat is allowed.
  match bots_active_session_for_bot_locked(state, chat.id, bot.id) {
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
    Ok(Some(previous)) =>
      if previous.agent_id != agent_id {
        state.mutex.release()
        send_machine_error(
          state,
          sink,
          request,
          client_request_id,
          @contracts.bots_error(
            @contracts.BOTS_ERR_CONFLICT,
            "Stop the active AgentSession before switching Agents",
          ),
        )
        return
      }
    Ok(None) => ()
  }
  let workspace = match state.store.get_workspace(workspace_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Workspace not found: " + workspace_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if workspace.state != @contracts.WORKSPACE_STATE_AVAILABLE ||
    workspace.root == "" {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Workspace is not available"),
    )
    return
  }
  let mut session_root = workspace.root
  if worktree_id != "" {
    let worktree = match state.store.get_worktree(worktree_id) {
      Ok(Some(value)) => value
      Ok(None) => {
        state.mutex.release()
        send_machine_error(
          state,
          sink,
          request,
          client_request_id,
          @contracts.bots_error(
            @contracts.BOTS_ERR_NOT_FOUND,
            "Worktree not found: " + worktree_id,
          ),
        )
        return
      }
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
        return
      }
    }
    if worktree.workspace_id != workspace_id {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree does not belong to workspace " + workspace_id,
        ),
      )
      return
    }
    if worktree.state != @contracts.WORKTREE_STATE_READY {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree is not ready: " + worktree.state,
        ),
      )
      return
    }
    if worktree.path == "" || !worktree.path.has_prefix("/") {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_INVALID,
          "Worktree path must be absolute and non-empty",
        ),
      )
      return
    }
    if worktree.machine_id != workspace.machine_id {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Worktree machine does not match the Workspace machine",
        ),
      )
      return
    }
    if requested_root != "" && requested_root != worktree.path {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_INVALID,
          "workspace_root does not match the selected worktree",
        ),
      )
      return
    }
    session_root = worktree.path
  } else if requested_root != "" && requested_root != workspace.root {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_INVALID,
        "workspace_root does not match the Workspace record",
      ),
    )
    return
  }
  let memberships = if chat.project_id == "" {
    []
  } else {
    match state.store.list_project_memberships(chat.project_id) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
        return
      }
    }
  }
  let permissions = match
    bots_permission_snapshot(bot, agent, chat.project_id, memberships) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_UNAUTHORIZED, message),
      )
      return
    }
  }
  let permission_hash = @contracts.bots_permission_set_hash(permissions)
  let started_at = @contracts.format_rfc3339(now_ms)
  let existing_sessions = match state.store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  // Continuation metadata follows the same Bot only (ADR-0024 §1): a new
  // session of Bot B never references Bot A's session as its handoff source.
  let mut handoff_from = ""
  for candidate in existing_sessions {
    match state.store.get_agent(candidate.agent_id) {
      Ok(Some(candidate_agent)) =>
        if candidate_agent.bot_id == bot.id {
          handoff_from = candidate.id
        }
      Ok(None) => ()
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
        return
      }
    }
  }
  let session = @contracts.AgentSession::new(
    id=bots_new_session_id(now_ms),
    chat_id~,
    agent_id~,
    permission_snapshot_hash=permission_hash,
    started_at~,
    handoff_from_session_id=handoff_from,
    project_id=chat.project_id,
    workspace_id~,
    workspace_root=session_root,
    worktree_id~,
  )
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let starting = match state.store.start_chat_agent_session(session, "owner", now) {
    Ok(value) => {
      state.sync_bots_events_after(before)
      value
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  state.mutex.release()
  let mode = if agent_runtime_uses_acp(agent) {
    @contracts.AGENT_MODE_ACP
  } else {
    @contracts.AGENT_MODE_STDOUT
  }
  let (launch_command, launch_args) = chat_agent_launch_binding(agent)
  let start_params = @contracts.agent_start_params(
    "chat-start-" + starting.id,
    agent.id,
    mode,
    launch_command,
    launch_args,
    session_root,
    workspace.id,
    worktree_id,
    "",
    4_096,
    Map([]),
  )
  let runtime = match
    bot_runtime_start(
      state,
      starting.id,
      start_params,
      "chat-start-" + starting.id,
      chat_session_id=starting.id,
    ) {
    Ok(value) => value
    Err(message) => {
      let failed_at = @contracts.format_rfc3339(@async.now())
      state.mutex.acquire()
      let failed_before = bots_last_seq_or_zero(state)
      let _ = state.store.end_chat_agent_session(
        starting.id,
        @contracts.AGENT_SESSION_STATE_FAILED,
        @contracts.AGENT_SESSION_END_REASON_ERROR,
        "",
        "",
        failed_at,
      )
      state.sync_bots_events_after(failed_before)
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_INTERNAL,
          "runtime start failed: " + message,
        ),
      )
      return
    }
  }
  let updated_at = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let active_before = bots_last_seq_or_zero(state)
  let active = state.store.update_chat_agent_session(
    starting.id,
    @contracts.AGENT_SESSION_STATE_ACTIVE,
    runtime.id,
    "",
    0,
    0,
    updated_at,
  )
  state.sync_bots_events_after(active_before)
  state.mutex.release()
  match active {
    Ok(record) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.chat_agent_session_result(record),
      )
    Err(message) => {
      match bot_runtime_stop(state, runtime.id) {
        Ok(_) => ()
        Err(_) => ()
      }
      let failed_at = @contracts.format_rfc3339(@async.now())
      state.mutex.acquire()
      let failed_before = bots_last_seq_or_zero(state)
      let _ = state.store.end_chat_agent_session(
        starting.id,
        @contracts.AGENT_SESSION_STATE_FAILED,
        @contracts.AGENT_SESSION_END_REASON_ERROR,
        "",
        "",
        failed_at,
      )
      state.sync_bots_events_after(failed_before)
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
/// Durable replay for `chat.agent.switch` when the in-memory response cache
/// no longer holds `client_request_id` (eviction or a host restart). The
/// committed `chat.agent.switched` event is keyed by chat, old session, target
/// Agent and client request id; finding it returns the recorded handoff without
/// preparing a runtime or writing another boundary. Caller holds `state.mutex`.
fn chat_switch_replay_locked(
  state : HostState,
  chat : @contracts.ChatRecord,
  sessions : Array[@contracts.AgentSession],
  agent_id : String,
  client_request_id : String,
) -> Result[@contracts.ChatAgentSwitchResult?, String] {
  let target_agent = match state.store.get_agent(agent_id) {
    Ok(Some(value)) => value
    Ok(None) => return Ok(None)
    Err(message) => return Err(message)
  }
  for session in sessions {
    let base_key = @contracts.chat_agent_switch_idempotency_key(
      chat.id,
      session.id,
      target_agent.id,
      client_request_id,
    )
    let found = match state.store.get_bot_event_by_idempotency_key(base_key) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
    match found {
      Some(event) => {
        if event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED {
          let payload = match @contracts.as_object(event.payload) {
            Some(value) => value
            None => return Err("malformed chat.agent.switched payload")
          }
          let from_id = @contracts.string_field_or(
            payload,
            "from_session_id",
            "",
          )
          let to_id = @contracts.string_field_or(payload, "to_session_id", "")
          let boundary_id = @contracts.string_field_or(
            payload,
            "boundary_id",
            "",
          )
          let payload_chat = @contracts.string_field_or(payload, "chat_id", "")
          let payload_agent = @contracts.string_field_or(
            payload,
            "to_agent_id",
            "",
          )
          if payload_chat == chat.id &&
            payload_agent == target_agent.id &&
            from_id == session.id &&
            to_id != "" &&
            boundary_id != "" {
            let from_session = match
              state.store.get_bot_agent_session(from_id) {
              Ok(Some(value)) => value
              Ok(None) =>
                return Err("switch replay AgentSession not found: " + from_id)
              Err(message) => return Err(message)
            }
            let to_session = match state.store.get_bot_agent_session(to_id) {
              Ok(Some(value)) => value
              Ok(None) =>
                return Err("switch replay AgentSession not found: " + to_id)
              Err(message) => return Err(message)
            }
            let old_hash = @contracts.string_field_or(
              payload,
              "old_permission_snapshot_hash",
              "",
            )
            let new_hash = @contracts.string_field_or(
              payload,
              "new_permission_snapshot_hash",
              "",
            )
            let detail = match state.chat_detail_locked(chat) {
              Ok(value) => value
              Err(message) => return Err(message)
            }
            return Ok(
              Some(
                @contracts.ChatAgentSwitchResult::new(
                  chat=detail,
                  from_session~,
                  to_session~,
                  agent=target_agent,
                  boundary_id~,
                  old_permission_snapshot_hash=old_hash,
                  new_permission_snapshot_hash=new_hash,
                ),
              ),
            )
          }
        }
      }
      None => ()
    }
  }
  Ok(None)
}

///|
/// ADR-0017 §3.5 `chat.agent.switch`. Resolve the target Agent, validate the
/// Bot allowlist and different runtime binding, prepare the target runtime
/// before any canonical commit, then re-evaluate permissions/scope and commit
/// ended -> switched -> started in one store transaction. Runtime prep failure
/// or commit failure leaves the old AgentSession active and discards the
/// prepared runtime.
async fn handle_chat_agent_switch(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let agent_id = match @contracts.chat_filter_runtime(request.params) {
    value if value != "" => value
    _ => {
      bots_param_error(state, sink, request, client_request_id, "missing agent_id")
      return
    }
  }
  let workspace_id = @contracts.chat_scope_param(request.params)
  if workspace_id == "" {
    bots_param_error(state, sink, request, client_request_id, "missing workspace_id")
    return
  }
  let requested_root = @contracts.chat_workspace_root_param(request.params)
  let worktree_id = @contracts.chat_worktree_id_param(request.params)
  let now_ms = @async.now()
  let now = @contracts.format_rfc3339(now_ms)

  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Chat not found: " + chat_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if chat.state != @contracts.CHAT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Chat is archived"),
    )
    return
  }
  let existing_sessions = match state.store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let replayed = match
    chat_switch_replay_locked(
      state,
      chat,
      existing_sessions,
      agent_id,
      client_request_id,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  match replayed {
    Some(result) => {
      state.mutex.release()
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.chat_agent_switch_result(result),
      )
      return
    }
    None => ()
  }
  let target_agent = match state.store.get_agent(agent_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Agent not found: " + agent_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot = match state.store.get_bot(target_agent.bot_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Bot not found: " + target_agent.bot_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if bot.state != @contracts.BOT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Bot is not active: " + bot.state,
      ),
    )
    return
  }
  // ADR-0024 §3: switch only within the target Agent's Bot. Select that Bot's
  // own non-terminal session; a session of another Bot never becomes the
  // switch source and cannot be hijacked to start this Bot's Agent.
  let mut session_for_bot : @contracts.AgentSession? = None
  let mut other_bot_active = false
  for candidate in existing_sessions {
    if !@bots.agent_session_is_nonterminal(candidate.state) {
      continue
    }
    match state.store.get_agent(candidate.agent_id) {
      Ok(Some(candidate_agent)) =>
        if candidate_agent.bot_id == bot.id {
          session_for_bot = Some(candidate)
        } else {
          other_bot_active = true
        }
      Ok(None) => ()
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
        return
      }
    }
  }
  let from_session = match session_for_bot {
    Some(value) => value
    None => {
      state.mutex.release()
      let message = if other_bot_active {
        "target Agent belongs to a different Bot than the current Agent"
      } else {
        "Chat has no active AgentSession to switch"
      }
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, message),
      )
      return
    }
  }
  if from_session.state != @contracts.AGENT_SESSION_STATE_ACTIVE &&
    from_session.state != @contracts.AGENT_SESSION_STATE_WAITING {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "AgentSession is not active: " + from_session.state,
      ),
    )
    return
  }
  let from_agent = match state.store.get_agent(from_session.agent_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Agent not found: " + from_session.agent_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if from_agent.bot_id != bot.id {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent belongs to a different Bot than the current Agent",
      ),
    )
    return
  }
  if target_agent.id == from_agent.id {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent must be a different Agent from the current Agent",
      ),
    )
    return
  }
  if target_agent.state != @contracts.AGENT_LIFECYCLE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent is not active: " + target_agent.state,
      ),
    )
    return
  }
  if target_agent.runtime_binding.same_as(from_agent.runtime_binding) {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent runtime binding must differ from the current Agent; choose an Agent with a different runtime binding",
      ),
    )
    return
  }
  if bot.software_allowlist.length() > 0 &&
    !bot.software_allowlist.contains(target_agent.runtime_binding.software_id) {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_INVALID,
        "Agent software is not in the Bot allowlist: " +
        target_agent.runtime_binding.software_id,
      ),
    )
    return
  }
  let session_root = match
    chat_session_workspace_root(state, workspace_id, requested_root, worktree_id) {
    Ok(value) => value
    Err(error) => {
      state.mutex.release()
      send_machine_error(state, sink, request, client_request_id, error)
      return
    }
  }
  let participants = match state.store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if !@bots.chat_has_active_bot_participant(chat.id, bot.id, participants) {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent Bot is not an active Chat participant",
      ),
    )
    return
  }
  let memberships = if chat.project_id == "" {
    []
  } else {
    match state.store.list_project_memberships(chat.project_id) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        bots_domain_error(state, sink, request, client_request_id, message)
        return
      }
    }
  }
  let permissions = match
    bots_permission_snapshot(bot, target_agent, chat.project_id, memberships) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_UNAUTHORIZED, message),
      )
      return
    }
  }
  let permission_hash = @contracts.bots_permission_set_hash(permissions)
  let boundary_id = @contracts.new_handoff_id(now_ms)
  let pending = @contracts.AgentSession::new(
    id=bots_new_session_id(now_ms),
    chat_id=chat.id,
    agent_id=target_agent.id,
    permission_snapshot_hash=permission_hash,
    started_at=now,
    handoff_from_session_id=from_session.id,
    project_id=chat.project_id,
    workspace_id~,
    workspace_root=session_root,
    worktree_id~,
  )
  state.mutex.release()

  // Runtime preparation precedes the canonical commit. If it fails, the old
  // AgentSession stays active and no switch event or boundary is written.
  let mode = if agent_runtime_uses_acp(target_agent) {
    @contracts.AGENT_MODE_ACP
  } else {
    @contracts.AGENT_MODE_STDOUT
  }
  let (launch_command, launch_args) = chat_agent_launch_binding(target_agent)
  let runtime_request_id = "chat-switch-" + pending.id
  let start_params = @contracts.agent_start_params(
    runtime_request_id,
    target_agent.id,
    mode,
    launch_command,
    launch_args,
    session_root,
    workspace_id,
    worktree_id,
    "",
    4_096,
    Map([]),
  )
  let runtime = match
    bot_runtime_start(
      state,
      pending.id,
      start_params,
      runtime_request_id,
      chat_session_id=pending.id,
    ) {
    Ok(value) => value
    Err(message) => {
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_INTERNAL,
          "runtime start failed: " + message,
        ),
      )
      return
    }
  }

  // Revalidate under the host lock after async preparation so a concurrent
  // stop, project change or workspace move cannot commit a stale handoff.
  let commit_now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let chat_now = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "Chat disappeared during Agent switch preparation",
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  if chat_now.state != @contracts.CHAT_STATE_ACTIVE {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Chat is archived"),
    )
    return
  }
  if chat_now.project_id != pending.project_id {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Chat project scope changed during Agent switch preparation",
      ),
    )
    return
  }
  let sessions_now = match state.store.list_chat_agent_sessions(chat_now.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let mut still_active = false
  for candidate in sessions_now {
    if candidate.id == from_session.id &&
      (candidate.state == @contracts.AGENT_SESSION_STATE_ACTIVE ||
        candidate.state == @contracts.AGENT_SESSION_STATE_WAITING) {
      still_active = true
    }
  }
  if !still_active {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Chat AgentSession changed during Agent switch preparation",
      ),
    )
    return
  }
  let from_session_now = match state.store.get_bot_agent_session(from_session.id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "AgentSession changed during Agent switch preparation",
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let target_now = match state.store.get_agent(target_agent.id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Agent not found: " + target_agent.id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let from_agent_now = match state.store.get_agent(from_session_now.agent_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Agent not found: " + from_session_now.agent_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let bot_now = match state.store.get_bot(target_now.bot_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Bot not found: " + target_now.bot_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  if bot_now.state != @contracts.BOT_STATE_ACTIVE ||
    target_now.state != @contracts.AGENT_LIFECYCLE_ACTIVE ||
    from_agent_now.bot_id != bot_now.id ||
    target_now.id == from_agent_now.id ||
    target_now.runtime_binding.same_as(from_agent_now.runtime_binding) {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent no longer qualifies for Agent switch preparation",
      ),
    )
    return
  }
  if bot_now.software_allowlist.length() > 0 &&
    !bot_now.software_allowlist.contains(target_now.runtime_binding.software_id) {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_INVALID,
        "Agent software is not in the Bot allowlist: " +
        target_now.runtime_binding.software_id,
      ),
    )
    return
  }
  let session_root_now = match
    chat_session_workspace_root(state, workspace_id, requested_root, worktree_id) {
    Ok(value) => value
    Err(error) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        error,
      )
      return
    }
  }
  if session_root_now != pending.workspace_root {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Workspace scope changed during Agent switch preparation",
      ),
    )
    return
  }
  let participants_now = match state.store.list_chat_participants(chat_now.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  if !@bots.chat_has_active_bot_participant(
    chat_now.id,
    bot_now.id,
    participants_now,
  ) {
    state.mutex.release()
    chat_switch_abort_runtime(
      state,
      sink,
      request,
      client_request_id,
      runtime.id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "target Agent Bot is not an active Chat participant",
      ),
    )
    return
  }
  let memberships_now = if chat_now.project_id == "" {
    []
  } else {
    match state.store.list_project_memberships(chat_now.project_id) {
      Ok(value) => value
      Err(message) => {
        state.mutex.release()
        chat_switch_abort_runtime(
          state,
          sink,
          request,
          client_request_id,
          runtime.id,
          @contracts.bots_error_from_message(message),
        )
        return
      }
    }
  }
  let permissions_now = match
    bots_permission_snapshot(
      bot_now,
      target_now,
      chat_now.project_id,
      memberships_now,
    ) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error(@contracts.BOTS_ERR_UNAUTHORIZED, message),
      )
      return
    }
  }
  let new_hash = @contracts.bots_permission_set_hash(permissions_now)
  let old_hash = from_session_now.permission_snapshot_hash
  let pending_commit = {
    ..pending,
    project_id: chat_now.project_id,
    workspace_root: session_root_now,
    permission_snapshot_hash: new_hash,
    updated_at: commit_now,
  }
  let boundary_body = @contracts.chat_agent_switch_boundary_body(
    from_agent_now.name,
    from_agent_now.id,
    from_session_now.id,
    target_now.name,
    target_now.id,
    pending.id,
    old_hash,
    new_hash,
  )
  let boundary_message = @contracts.ChatMessage::new(
    id=bots_new_message_id(@async.now()),
    chat_id=chat_now.id,
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref=boundary_id,
    body=boundary_body,
    digest=@contracts.chat_message_digest(boundary_body, boundary_id),
    agent_session_id="",
    created_at=commit_now,
    actor="host",
  )
  let before = match state.store.last_seq() {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let committed = match state.store.switch_chat_agent_session(
    from_session_now.id,
    pending_commit,
    boundary_id,
    boundary_message,
    "owner",
    client_request_id,
    commit_now,
  ) {
    Ok(value) => {
      state.sync_bots_events_after(before)
      let (old_ended, _new_started, _boundary_record) = value
      // The old session ended in this transaction. Expire its still-pending
      // Decisions immediately, while still holding the lock, so no old
      // approval/permission can be answered onto the new AgentSession.
      expire_agent_session_decisions_locked(
        state,
        old_ended.runtime_session_id,
        old_ended.id,
        chat_now.id,
        commit_now,
        "Agent switched before the decision was answered",
      )
      state.mutex.release()
      value
    }
    Err(message) => {
      state.mutex.release()
      chat_switch_abort_runtime(
        state,
        sink,
        request,
        client_request_id,
        runtime.id,
        @contracts.bots_error_from_message(message),
      )
      return
    }
  }
  let (old_ended, new_started, _boundary_record) = committed

  // The canonical switch is committed. Stop the previous runtime, then bind
  // the prepared runtime id to the new canonical session.
  let old_runtime_id = old_ended.runtime_session_id
  if old_runtime_id != "" {
    state.mutex.acquire()
    let old_runtime_present = state.agent_sessions.contains(old_runtime_id)
    state.mutex.release()
    if old_runtime_present {
      match bot_runtime_stop(state, old_runtime_id) {
        Ok(_) => ()
        Err(message) =>
          println(
            "monexus-host: cannot stop previous Agent runtime during switch: " +
            message,
          )
      }
    }
  }
  let active_at = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let active_before = bots_last_seq_or_zero(state)
  let active_result = state.store.update_chat_agent_session(
    new_started.id,
    @contracts.AGENT_SESSION_STATE_ACTIVE,
    runtime.id,
    "",
    0,
    0,
    active_at,
  )
  state.sync_bots_events_after(active_before)
  state.mutex.release()
  match active_result {
    Ok(active_record) => {
      state.mutex.acquire()
      let detail_result = match state.store.get_chat(chat_id) {
        Ok(Some(chat_final)) => state.chat_detail_locked(chat_final)
        Ok(None) => Err("Chat not found: " + chat_id)
        Err(message) => Err(message)
      }
      state.mutex.release()
      match detail_result {
        Ok(detail) =>
          send_machine_result(
            state,
            sink,
            request,
            client_request_id,
            @contracts.chat_agent_switch_result(
              @contracts.ChatAgentSwitchResult::new(
                chat=detail,
                from_session=old_ended,
                to_session=active_record,
                agent=target_now,
                boundary_id~,
                old_permission_snapshot_hash=old_hash,
                new_permission_snapshot_hash=new_hash,
              ),
            ),
          )
        Err(message) =>
          bots_domain_error(state, sink, request, client_request_id, message)
      }
    }
    Err(message) => {
      match bot_runtime_stop(state, runtime.id) {
        Ok(_) => ()
        Err(stop_message) =>
          println(
            "monexus-host: cannot stop prepared Agent switch runtime: " +
            stop_message,
          )
      }
      let failed_at = @contracts.format_rfc3339(@async.now())
      state.mutex.acquire()
      let failed_before = bots_last_seq_or_zero(state)
      let _ = state.store.end_chat_agent_session(
        new_started.id,
        @contracts.AGENT_SESSION_STATE_FAILED,
        @contracts.AGENT_SESSION_END_REASON_ERROR,
        "",
        "",
        failed_at,
      )
      state.sync_bots_events_after(failed_before)
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

///|
async fn handle_chat_agent_session_end(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let session_id = match @contracts.chat_agent_session_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let end_reason = @contracts.chat_end_reason_param(request.params)
  match stop_chat_session(state, session_id, end_reason) {
    Ok((session, _)) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.chat_agent_session_result(session),
      )
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
async fn handle_chat_send(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let text = match @contracts.chat_text_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if text.length() > @contracts.CHAT_MESSAGE_BODY_CAP {
    bots_param_error(
      state,
      sink,
      request,
      client_request_id,
      "text exceeds the Chat message cap",
    )
    return
  }
  let actor = @contracts.bot_actor_param(request.params)
  let recipient_requested = @contracts.chat_recipient_bot_id_param(
    request.params,
  )
  let now_ms = @async.now()
  let now = @contracts.format_rfc3339(now_ms)
  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if chat.state != @contracts.CHAT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(@contracts.BOTS_ERR_CONFLICT, "Chat is archived"),
    )
    return
  }
  // Gate project membership for every active participant and reject blocked
  // Chats before routing a turn (ADR-0024 §1/§5).
  match bots_chat_project_access_locked(state, chat) {
    Err(message) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_UNAUTHORIZED, message),
      )
      return
    }
    Ok(_) => ()
  }
  let participants = match state.store.list_chat_participants(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let active_bot_ids : Array[String] = []
  for participant in participants {
    if participant.role == @contracts.CHAT_PARTICIPANT_ROLE_BOT &&
      participant.state == @contracts.PARTICIPANT_STATE_ACTIVE {
      active_bot_ids.push(participant.bot_id)
    }
  }
  if active_bot_ids.length() == 0 {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Chat has no active Bot participant",
      ),
    )
    return
  }
  // ADR-0024 §1 recipient resolution: single-Bot default keeps legacy callers
  // working; multi-Bot requires explicit recipient_bot_id; Agent ids are never
  // valid recipients and an inactive Bot is rejected without fallback.
  let recipient_bot_id = if recipient_requested != "" {
    if @contracts.is_agent_id(recipient_requested) ||
      @contracts.is_legacy_agent_id(recipient_requested) ||
      !@contracts.is_bot_id(recipient_requested) {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "recipient_bot_id is invalid: must be a canonical Bot id, not an Agent id: " +
          recipient_requested,
        ),
      )
      return
    }
    if !active_bot_ids.contains(recipient_requested) {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "recipient_bot_id is not an active Bot participant in this Chat: " +
          recipient_requested,
        ),
      )
      return
    }
    recipient_requested
  } else if active_bot_ids.length() == 1 {
    active_bot_ids[0]
  } else {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "recipient_bot_id is required for multi-Bot Chat",
      ),
    )
    return
  }
  let recipient_bot = match state.store.get_bot(recipient_bot_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Bot not found: " + recipient_bot_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if recipient_bot.state != @contracts.BOT_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "Bot is not active: " + recipient_bot.state,
      ),
    )
    return
  }
  let session_for_bot = match
    bots_active_session_for_bot_locked(state, chat.id, recipient_bot_id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let session = match session_for_bot {
    Some(value) => value
    None => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "recipient Bot has no active AgentSession; start an AgentSession for this Bot: " +
          recipient_bot_id,
        ),
      )
      return
    }
  }
  if session.state != @contracts.AGENT_SESSION_STATE_ACTIVE {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "recipient Bot AgentSession is not active: " +
        session.state +
        "; start the session again",
      ),
    )
    return
  }
  let agent = match state.store.get_agent(session.agent_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Agent not found: " + session.agent_id,
        ),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  if agent.bot_id != recipient_bot_id {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "recipient Bot AgentSession belongs to a different Bot",
      ),
    )
    return
  }
  if session.runtime_session_id == "" ||
    !state.agent_sessions.contains(session.runtime_session_id) {
    state.mutex.release()
    send_machine_error(
      state,
      sink,
      request,
      client_request_id,
      @contracts.bots_error(
        @contracts.BOTS_ERR_CONFLICT,
        "AgentSession runtime is not running; start the session again",
      ),
    )
    return
  }
  // Build the first-send continuation context before appending the current
  // message, so a history read failure leaves no partial send and cannot burn
  // the one-time injection marker. The shared Chat transcript is injected
  // only into the recipient Bot's session; other sessions/contexts stay
  // isolated (ADR-0024 §1).
  let handoff = match
    load_chat_handoff_messages(state, chat.id) {
    Ok(history) => chat_handoff_prefix(history)
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let message = @contracts.ChatMessage::new(
    id=bots_new_message_id(now_ms),
    chat_id~,
    role=@contracts.CHAT_MESSAGE_ROLE_USER,
    body_ref="",
    body=text,
    digest=@contracts.chat_message_digest(text, ""),
    actor~,
    created_at=now,
    recipient_bot_id~,
  )
  let before = bots_last_seq_or_zero(state)
  let appended = state.store.append_chat_message(message, now)
  match appended {
    Ok(record) => {
      state.sync_bots_events_after(before)
      let runtime_text = match
        state.store.claim_chat_context_injection(session.id, now) {
        Ok(claimed) =>
          if claimed {
            handoff + text
          } else {
            text
          }
        Err(message) => {
          state.mutex.release()
          bots_domain_error(state, sink, request, client_request_id, message)
          return
        }
      }
      state.mutex.release()
      match bot_runtime_send(state, session.runtime_session_id, runtime_text) {
        Ok(_) => {
          audit(
            state,
            "chat.send",
            actor,
            "chat/" + chat.id,
            "sent",
            target=recipient_bot_id,
            policy="chat",
            detail="Chat: " +
            chat.id +
            "\nrecipient Bot: " +
            recipient_bot_id +
            "\nAgentSession: " +
            session.id +
            "\nruntime Session: " +
            session.runtime_session_id,
          )
          send_machine_result(
            state,
            sink,
            request,
            client_request_id,
            @contracts.chat_send_result(
              record,
              session,
              routed_bot_id=recipient_bot_id,
            ),
          )
        }
        Err(error) =>
          send_machine_error(
            state,
            sink,
            request,
            client_request_id,
            @contracts.bots_error(@contracts.BOTS_ERR_INTERNAL, error),
          )
      }
    }
    Err(error) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, error)
    }
  }
}

async fn handle_chat_read(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let requested = @contracts.chat_cursor_param(request.params)
  let requested_session_id = @contracts.chat_session_id_param(request.params)
  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let sessions = match state.store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let session = if requested_session_id != "" {
    let mut found : @contracts.AgentSession? = None
    for candidate in sessions {
      if candidate.id == requested_session_id {
        found = Some(candidate)
      }
    }
    found
  } else {
    match bots_active_session_of(sessions) {
      Some(value) => Some(value)
      None => bots_latest_session_of(sessions)
    }
  }
  let current = match session {
    Some(value) => value
    None => {
      state.mutex.release()
      let message = if requested_session_id != "" {
        "Chat AgentSession not found: " + requested_session_id
      } else {
        "Chat has no AgentSession"
      }
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          message,
        ),
      )
      return
    }
  }
  let runtime_id = current.runtime_session_id
  let runtime_entry = if runtime_id == "" {
    None
  } else {
    state.agent_sessions.get(runtime_id)
  }
  let transcript : AgentTranscript? = match runtime_entry {
    Some(runtime) => Some(runtime.transcript.val)
    None =>
      if runtime_id == "" {
        None
      } else {
        match state.agent_transcripts.get(runtime_id) {
          Some(value) => Some(value)
          None => None
        }
      }
  }
  let thinking = match runtime_entry {
    Some(runtime) => runtime.chat_thinking.val
    None => ""
  }
  let answer = match runtime_entry {
    Some(runtime) => runtime.chat_text.val
    None => ""
  }
  let mut cursor = requested
  let mut text = ""
  match transcript {
    Some(value) => {
      let start = value.base
      let end = start + value.text.length().to_int64()
      let from = if requested < start {
        start
      } else if requested > end {
        end
      } else {
        requested
      }
      if from < end {
        let offset = (from - start).to_int()
        text = value.text[offset:].to_owned()
      }
      // Match agent.read: the returned cursor is the end of the runtime
      // transcript, so a poll loop advances even when it receives no text.
      cursor = end
    }
    None => ()
  }
  let terminal = @bots.agent_session_is_terminal(current.state)
  let pending = if runtime_id == "" || terminal {
    ""
  } else {
    match
      state.store.list_decisions(
        @contracts.DECISION_STATUS_PENDING,
        runtime_id,
      ) {
      Ok(records) => if records.length() > 0 { records[0].id } else { "" }
      Err(_) => ""
    }
  }
  let session_state = if terminal {
    current.state
  } else {
    match runtime_entry {
      Some(runtime) =>
        if runtime.pending.length() > 0 {
          @contracts.AGENT_SESSION_STATE_WAITING
        } else {
          current.state
        }
      None => current.state
    }
  }
  let projected = { ..current, state: session_state, }
  state.mutex.release()
  send_machine_result(
    state,
    sink,
    request,
    client_request_id,
    @contracts.chat_read_result(
      projected,
      cursor,
      text,
      pending,
      thinking~,
      answer~,
    ),
  )
}

///|
async fn handle_chat_stop(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let session_id = @contracts.chat_session_id_param(request.params)
  let end_reason = @contracts.chat_end_reason_param(request.params)
  state.mutex.acquire()
  let chat = match state.store.get_chat(chat_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let sessions = match state.store.list_chat_agent_sessions(chat.id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let selected = if session_id != "" {
    let mut found : @contracts.AgentSession? = None
    for candidate in sessions {
      if candidate.id == session_id {
        found = Some(candidate)
      }
    }
    found
  } else {
    let nonterminal_count = @bots.nonterminal_agent_session_count(chat.id, sessions)
    if nonterminal_count > 1 {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_CONFLICT,
          "session_id is required when the Chat has multiple active AgentSessions",
        ),
      )
      return
    }
    match bots_active_session_of(sessions) {
      Some(value) => Some(value)
      None => bots_latest_session_of(sessions)
    }
  }
  let target = match selected {
    Some(value) => value
    None => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_NOT_FOUND,
          "Chat has no AgentSession",
        ),
      )
      return
    }
  }
  state.mutex.release()
  match stop_existing_chat_session(state, target, end_reason) {
    Ok((session, stopped)) =>
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.chat_stop_result(session, stopped),
      )
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
async fn handle_chat_messages(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let chat_id = match @contracts.chat_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let after = @contracts.chat_after_param(request.params)
  let before = @contracts.chat_before_param(request.params)
  let latest = @contracts.chat_latest_param(request.params)
  let limit = @contracts.chat_limit_param(request.params)
  state.mutex.acquire()
  let exists = match state.store.get_chat(chat_id) {
    Ok(Some(_)) => true
    Ok(None) => {
      state.mutex.release()
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_NOT_FOUND, "Chat not found: " + chat_id),
      )
      return
    }
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let result = state.store.list_chat_messages_page(
    chat_id,
    after,
    before,
    latest,
    limit,
  )
  state.mutex.release()
  if exists {
    match result {
      Ok(page) =>
        send_machine_result(
          state,
          sink,
          request,
          client_request_id,
          @contracts.chat_messages_result(page.messages, has_more=page.has_more),
        )
      Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
    }
  }
}

// ---------------------------------------------------------------------------
// Legacy runtime bridge
// ---------------------------------------------------------------------------

///|
async fn bot_runtime_start(
  state : HostState,
  session_id : String,
  params : Map[String, @json.Json],
  client_request_id : String,
  chat_session_id~ : String = "",
) -> Result[@contracts.AgentSessionRecord, String] {
  let queue : @aqueue.Queue[String] = @aqueue.Queue(kind=Unbounded)
  let sink : Sink = { queue, subscribed: Ref(false), closed: Ref(false), }
  let request : @contracts.RpcRequest = {
    id: "chat-start-" + session_id,
    method_name: @contracts.METHOD_AGENT_START,
    params,
  }
  handle_agent_start(
    state,
    sink,
    request,
    client_request_id,
    chat_session_id~,
  )
  let response = @async.with_timeout_opt(
    @agent.agent_timeout_ms() + 10_000,
    async fn() { queue.get() },
  )
  let text = match response {
    Some(value) => value
    None => return Err("agent.start did not respond")
  }
  let parsed = @json.parse(text) catch {
    _ => return Err("agent.start returned malformed JSON")
  }
  let response = match @contracts.parse_response(parsed) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  match response.error {
    Some(error) => return Err(error.message)
    None => ()
  }
  let result = match response.result {
    Some(value) => value
    None => return Err("agent.start returned no result")
  }
  match @contracts.agent_session_from_result(result) {
    Ok(record) => Ok(record)
    Err(message) => Err(message)
  }
}

///|
async fn bot_runtime_send(
  state : HostState,
  runtime_session_id : String,
  text : String,
) -> Result[Unit, String] {
  let queue : @aqueue.Queue[String] = @aqueue.Queue(kind=Unbounded)
  let sink : Sink = { queue, subscribed: Ref(false), closed: Ref(false), }
  let request_id = "chat-send-" + runtime_session_id + "-" +
    @async.now().to_string()
  let params = @contracts.agent_send_params(request_id, runtime_session_id, text)
  let request : @contracts.RpcRequest = {
    id: request_id,
    method_name: @contracts.METHOD_AGENT_SEND,
    params,
  }
  handle_agent_send(state, sink, request, request_id)
  let response = @async.with_timeout_opt(10_000, async fn() { queue.get() })
  let text = match response {
    Some(value) => value
    None => return Err("agent.send did not respond")
  }
  let parsed = @json.parse(text) catch {
    _ => return Err("agent.send returned malformed JSON")
  }
  let parsed = match @contracts.parse_response(parsed) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  match parsed.error {
    Some(error) => Err(error.message)
    None => Ok(())
  }
}

///|
async fn bot_runtime_stop(
  state : HostState,
  runtime_session_id : String,
) -> Result[Unit, String] {
  let queue : @aqueue.Queue[String] = @aqueue.Queue(kind=Unbounded)
  let sink : Sink = { queue, subscribed: Ref(false), closed: Ref(false), }
  let request_id = "chat-stop-" + runtime_session_id + "-" +
    @async.now().to_string()
  let params = @contracts.agent_stop_params(request_id, runtime_session_id)
  let request : @contracts.RpcRequest = {
    id: request_id,
    method_name: @contracts.METHOD_AGENT_STOP,
    params,
  }
  handle_agent_stop(state, sink, request, request_id)
  let response = @async.with_timeout_opt(15_000, async fn() { queue.get() })
  let text = match response {
    Some(value) => value
    None => return Err("agent.stop did not respond")
  }
  let parsed = @json.parse(text) catch {
    _ => return Err("agent.stop returned malformed JSON")
  }
  let parsed = match @contracts.parse_response(parsed) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  match parsed.error {
    Some(error) => Err(error.message)
    None => Ok(())
  }
}

///|
async fn stop_existing_chat_session(
  state : HostState,
  target : @contracts.AgentSession,
  end_reason : String,
) -> Result[(@contracts.AgentSession, Bool), String] {
  if @bots.agent_session_is_terminal(target.state) {
    return Ok((target, false))
  }
  let runtime_id = target.runtime_session_id
  state.mutex.acquire()
  let runtime_present = runtime_id != "" &&
    state.agent_sessions.contains(runtime_id)
  state.mutex.release()
  let mut runtime_error = ""
  if runtime_present {
    match bot_runtime_stop(state, runtime_id) {
      Ok(_) => ()
      Err(message) => runtime_error = message
    }
  }
  let now = @contracts.format_rfc3339(@async.now())
  let final_state = if target.state == @contracts.AGENT_SESSION_STATE_STARTING ||
    runtime_error != "" {
    @contracts.AGENT_SESSION_STATE_FAILED
  } else {
    @contracts.AGENT_SESSION_STATE_ENDED
  }
  let reason = if runtime_error != "" {
    @contracts.AGENT_SESSION_END_REASON_ERROR
  } else {
    end_reason
  }
  state.mutex.acquire()
  let before = bots_last_seq_or_zero(state)
  let mut transition_error = ""
  if final_state == @contracts.AGENT_SESSION_STATE_ENDED &&
    target.state != @contracts.AGENT_SESSION_STATE_ENDING {
    match
      state.store.update_chat_agent_session(
        target.id,
        @contracts.AGENT_SESSION_STATE_ENDING,
        "",
        "",
        0,
        0,
        now,
      ) {
      Ok(_) => ()
      Err(message) => transition_error = message
    }
  }
  let ended = if transition_error != "" {
    Err(transition_error)
  } else {
    state.store.end_chat_agent_session(
      target.id,
      final_state,
      reason,
      "",
      "",
      now,
    )
  }
  state.sync_bots_events_after(before)
  state.mutex.release()
  match ended {
    Ok(record) => Ok((record, runtime_present && runtime_error == ""))
    Err(message) => Err(message)
  }
}

///|
async fn stop_chat_session(
  state : HostState,
  session_id : String,
  end_reason : String,
) -> Result[(@contracts.AgentSession, Bool), String] {
  state.mutex.acquire()
  let current = match state.store.get_bot_agent_session(session_id) {
    Ok(Some(value)) => value
    Ok(None) => {
      state.mutex.release()
      return Err("AgentSession not found: " + session_id)
    }
    Err(message) => {
      state.mutex.release()
      return Err(message)
    }
  }
  state.mutex.release()
  stop_existing_chat_session(state, current, end_reason)
}

///|
async fn handle_project_membership_list(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let project_id = @contracts.project_membership_filter_param(request.params)
  state.mutex.acquire()
  let memberships = match state.store.list_project_memberships(project_id) {
    Ok(value) => value
    Err(message) => {
      state.mutex.release()
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  state.mutex.release()
  let active : Array[@contracts.ProjectMembership] = []
  for membership in memberships {
    if membership.state == @contracts.MEMBERSHIP_STATE_ACTIVE {
      active.push(membership)
    }
  }
  send_machine_result(
    state,
    sink,
    request,
    client_request_id,
    @contracts.project_memberships_result(active),
  )
}

///|
async fn handle_project_membership_add(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let project_id = match @contracts.project_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  let membership = @contracts.ProjectMembership::new(
    project_id~,
    bot_id~,
    added_at=now,
    access=[],
    state=@contracts.MEMBERSHIP_STATE_ACTIVE,
  )
  state.mutex.acquire()
  let before = bots_last_seq_or_zero(state)
  let added = state.store.add_project_membership(membership, actor, now)
  state.sync_bots_events_after(before)
  state.mutex.release()
  match added {
    Ok(record) => {
      audit(
        state,
        "project.membership.add",
        if actor.trim() == "" {
          "owner"
        } else {
          actor
        },
        "project/" + project_id,
        "added",
        target=bot_id,
        policy="membership",
        detail="Bot: " + bot_id + "\nProject: " + project_id,
      )
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.project_membership_result(record),
      )
    }
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

///|
async fn handle_project_membership_remove(
  state : HostState,
  sink : Sink,
  request : @contracts.RpcRequest,
  client_request_id : String,
) -> Unit {
  let project_id = match @contracts.project_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let bot_id = match @contracts.bot_id_param(request.params) {
    Ok(value) => value
    Err(message) => {
      bots_param_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let reason = @contracts.bot_reason_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let now = @contracts.format_rfc3339(@async.now())
  state.mutex.acquire()
  let before = bots_last_seq_or_zero(state)
  let revoked = state.store.revoke_project_membership(
    project_id,
    bot_id,
    reason,
    actor,
    now,
    client_request_id=client_request_id,
  )
  state.sync_bots_events_after(before)
  let runtime_ids : Array[String] = []
  match revoked {
    Ok(outcome) => {
      for session in outcome.ended_sessions {
        // Expire pending permissions/approvals for every ended session, even
        // when its live runtime already disappeared. The revocation Decision
        // itself is excluded by `expire_agent_session_decisions_locked`.
        expire_agent_session_decisions_locked(
          state,
          session.runtime_session_id,
          session.id,
          session.chat_id,
          now,
          "project access revoked before the decision was answered",
        )
        let runtime_id = session.runtime_session_id
        if runtime_id != "" &&
          state.agent_sessions.contains(runtime_id) &&
          !runtime_ids.contains(runtime_id) {
          runtime_ids.push(runtime_id)
        }
      }
    }
    Err(_) => ()
  }
  state.mutex.release()
  match revoked {
    Ok(outcome) => {
      let stop_errors : Array[String] = []
      let stopped_runtimes : Array[String] = []
      for runtime_id in runtime_ids {
        match bot_runtime_stop(state, runtime_id) {
          Ok(_) => stopped_runtimes.push(runtime_id)
          Err(message) => {
            stop_errors.push(runtime_id + ": " + message)
            // Ensure an old session runtime cannot keep executing with
            // revoked permissions even if agent.stop did not respond.
            state.mutex.acquire()
            let fallback = state.agent_sessions.get(runtime_id)
            state.mutex.release()
            match fallback {
              Some(runtime) =>
                finalize_agent_session(
                  state,
                  runtime,
                  @contracts.AGENT_STOP_CANCELLED,
                  "stopped after project access revoked",
                )
              None => ()
            }
          }
        }
      }
      let actor_label = if actor.trim() == "" { "owner" } else { actor }
      let detail_lines : Array[String] = [
        "Bot: " + bot_id,
        "ended AgentSessions: " +
        outcome.ended_sessions.length().to_string(),
        "owner Decisions filed: " + outcome.decisions.length().to_string(),
      ]
      if stopped_runtimes.length() > 0 {
        detail_lines.push(
          "live runtimes stopped: " + stopped_runtimes.join(", "),
        )
      }
      if stop_errors.length() > 0 {
        detail_lines.push("runtime stop errors: " + stop_errors.join("; "))
      }
      let decision_id = if outcome.decisions.length() > 0 {
        outcome.decisions[0].id
      } else {
        ""
      }
      audit(
        state,
        "project.membership.remove",
        actor_label,
        "project/" + project_id,
        if stop_errors.length() == 0 {
          "revoked"
        } else {
          "revoked_with_runtime_stop_error"
        },
        target=bot_id,
        policy="membership",
        detail=detail_lines.join("\n"),
        decision_id~,
      )
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.project_membership_result(outcome.membership),
      )
    }
    Err(message) => bots_domain_error(state, sink, request, client_request_id, message)
  }
}

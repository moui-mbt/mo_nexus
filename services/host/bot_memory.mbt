///|
/// Bot shared memory (ADR-0017 §5.1). One memory file per Bot at
/// `<state_dir>/bots/<bot_id>/MEMORY.md`, shared by every Agent of that Bot and
/// written only through the host. Every changed write emits
/// `bot.memory.write.requested` + `bot.memory.write.committed` and records an
/// immutable snapshot-diff Artifact; secret-shaped text is redacted before it
/// reaches disk, the event payload or the returned digest.

///|
struct BotMemoryWriteOutcome {
  content : String
  bytes : Int
  digest : String
  artifact_id : String
  redacted : Bool
}

///|
struct BotMemoryWriteFailure {
  kind : String
  message : String
}

///|
fn bot_memory_file_path(state : HostState, bot_id : String) -> String {
  state.state_dir + "/bots/" + bot_id + "/MEMORY.md"
}

///|
/// Create the Bot's memory directory and an empty MEMORY.md when absent. A
/// missing Bot id is rejected before any path is built.
async fn ensure_bot_memory_file(
  state : HostState,
  bot_id : String,
) -> Result[String, String] {
  if !@contracts.is_bot_id(bot_id) {
    return Err("invalid bot_id")
  }
  let dir = state.state_dir + "/bots/" + bot_id
  @fs.mkdir(dir, permission=0o700, recursive=true, allow_exist=true) catch {
    error => return Err("cannot create Bot memory directory: " + error.to_string())
  }
  @fs.mkdir(
    dir + "/artifacts",
    permission=0o700,
    recursive=true,
    allow_exist=true,
  ) catch {
    error => return Err("cannot create Bot memory artifact directory: " + error.to_string())
  }
  let path = bot_memory_file_path(state, bot_id)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    @fs.write_file(path, "", permission=0o644) catch {
      error => return Err("cannot write Bot MEMORY.md: " + error.to_string())
    }
  }
  @fs.chmod(path, 0o644) catch { _ => () }
  Ok(path)
}

///|
/// Resolve a stored Agent's Bot id. Legacy agents (`bot_id == ""` or absent
/// from the store) keep their per-agent home.
async fn agent_owned_bot_id(
  state : HostState,
  agent_id : String,
) -> Result[String, String] {
  state.mutex.acquire()
  let found = state.store.get_agent(agent_id)
  state.mutex.release()
  match found {
    Ok(Some(agent)) => Ok(agent.bot_id)
    Ok(None) => Ok("")
    Err(message) => Err(message)
  }
}

///|
/// Memory path for an Agent session: Bot-owned Agents share
/// `<state_dir>/bots/<bot_id>/MEMORY.md`; legacy Agents keep their private
/// `<state_dir>/agents/<agent_id>/MEMORY.md`.
async fn agent_memory_path(
  state : HostState,
  agent_id : String,
  home : String,
) -> Result[String, String] {
  let bot_id = match agent_owned_bot_id(state, agent_id) {
    Ok(value) => value
    Err(message) => return Err("cannot resolve agent memory: " + message)
  }
  if bot_id != "" {
    ensure_bot_memory_file(state, bot_id)
  } else {
    Ok(home + "/" + MEMORY_FILE)
  }
}

///|
/// Commit one host-mediated write of the Bot's shared memory. Returns an
/// outcome with the digest the editor should send as its next `base_digest`.
/// A stale `base_digest` is refused (and audited as denied) instead of
/// overwriting another window's save.
async fn bot_memory_commit(
  state : HostState,
  bot_id : String,
  content : String,
  base_digest : String,
  actor : String,
  agent_id : String,
  agent_session_id : String,
) -> Result[BotMemoryWriteOutcome, BotMemoryWriteFailure] {
  if !@contracts.is_bot_id(bot_id) {
    return Err({ kind: @contracts.BOTS_ERR_INVALID, message: "invalid bot_id" })
  }
  state.mutex.acquire()
  let found = state.store.get_bot(bot_id)
  state.mutex.release()
  match found {
    Ok(Some(_)) => ()
    Ok(None) =>
      return Err({
        kind: @contracts.BOTS_ERR_NOT_FOUND,
        message: "Bot not found: " + bot_id,
      })
    Err(message) =>
      return Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: "cannot load Bot: " + message,
      })
  }
  let path = match ensure_bot_memory_file(state, bot_id) {
    Ok(value) => value
    Err(message) =>
      return Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: message,
      })
  }
  let subject = @contracts.bot_event_subject(bot_id)
  state.mutex.acquire()
  let before = @fs.read_file(path).text() catch {
    error => {
      state.mutex.release()
      return Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: "cannot read Bot memory: " + error.to_string(),
      })
    }
  }
  let before_digest = content_digest(before)
  let request_digest = content_digest(content)
  let now = @async.now()
  if base_digest != "" && base_digest != before_digest {
    let payload = @contracts.bot_memory_write_denied_payload(
      bot_id,
      "Bot memory changed since it was loaded; refresh before saving",
      agent_session_id,
      request_digest,
      "",
    )
    let _ = state.append_event(
      @contracts.EVENT_BOT_MEMORY_WRITE_DENIED,
      subject,
      payload,
    )
    state.mutex.release()
    return Err({
      kind: @contracts.BOTS_ERR_CONFLICT,
      message: "Bot memory changed since it was loaded; refresh before saving",
    })
  }
  let clean = @contracts.redact_secrets(content)
  let redacted = clean != content
  if clean.length() > @contracts.BOT_MEMORY_MAX_BYTES {
    let payload = @contracts.bot_memory_write_denied_payload(
      bot_id,
      "Bot memory exceeds the " +
      @contracts.BOT_MEMORY_MAX_BYTES.to_string() +
      " byte limit",
      agent_session_id,
      request_digest,
      "",
    )
    let _ = state.append_event(
      @contracts.EVENT_BOT_MEMORY_WRITE_DENIED,
      subject,
      payload,
    )
    state.mutex.release()
    return Err({
      kind: @contracts.BOTS_ERR_INVALID,
      message: "Bot memory exceeds the " +
        @contracts.BOT_MEMORY_MAX_BYTES.to_string() +
        " byte limit",
    })
  }
  if clean == before {
    // Re-saving identical content is a no-op, not a fake audit entry.
    state.mutex.release()
    return Ok({
      content: clean,
      bytes: clean.length(),
      digest: before_digest,
      artifact_id: "",
      redacted,
    })
  }
  let timestamp = @contracts.format_rfc3339(now)
  let entry_id = @contracts.new_id("mem", now)
  let digest = content_digest(clean)
  let diff = memory_diff(before, clean)
  let artifact_id = @contracts.new_id("art", now)
  let artifact_path = state.state_dir +
    "/bots/" +
    bot_id +
    "/artifacts/" +
    artifact_id +
    ".diff"
  // Write the snapshot diff before the live memory file so a failure cannot
  // leave a changed memory without its corresponding audit artifact.
  @fs.write_file(artifact_path, diff, permission=0o600) catch {
    error => {
      state.mutex.release()
      return Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: "cannot write Bot memory diff: " + error.to_string(),
      })
    }
  }
  @fs.write_file(path, clean, permission=0o644) catch {
    error => {
      state.mutex.release()
      return Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: "cannot write Bot MEMORY.md: " + error.to_string(),
      })
    }
  }
  let requested_payload = @contracts.bot_memory_write_requested_payload(
    bot_id,
    entry_id,
    agent_session_id,
    agent_id,
    request_digest,
    @bots.bot_memory_namespace(bot_id),
    actor,
  )
  let _ = state.append_event(
    @contracts.EVENT_BOT_MEMORY_WRITE_REQUESTED,
    subject,
    requested_payload,
  )
  let artifact = @contracts.ArtifactRecord::new(
    id=artifact_id,
    session_id=agent_session_id,
    kind=@contracts.ARTIFACT_KIND_MEMORY_DIFF,
    uri=artifact_path,
    digest=content_digest(diff),
    size=diff.length(),
    media_type="text/x-diff",
    created_at=timestamp,
  )
  let committed_payload = @contracts.bot_memory_write_committed_payload(
    bot_id,
    entry_id,
    agent_session_id,
    agent_id,
    clean.length(),
    digest,
    "",
    artifact_id,
  )
  let recorded = state.append_artifact_event(
    @contracts.EVENT_BOT_MEMORY_WRITE_COMMITTED,
    subject,
    committed_payload,
    artifact,
  )
  state.mutex.release()
  match recorded {
    Ok(_) =>
      Ok({ content: clean, bytes: clean.length(), digest, artifact_id, redacted })
    Err(message) =>
      Err({
        kind: @contracts.BOTS_ERR_INTERNAL,
        message: "cannot persist Bot memory artifact: " + message,
      })
  }
}

///|
async fn handle_bot_memory_read(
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
  let found = state.store.get_bot(bot_id)
  state.mutex.release()
  match found {
    Ok(Some(_)) => ()
    Ok(None) => {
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
      bots_domain_error(state, sink, request, client_request_id, message)
      return
    }
  }
  let path = match ensure_bot_memory_file(state, bot_id) {
    Ok(value) => value
    Err(message) => {
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(@contracts.BOTS_ERR_INTERNAL, message),
      )
      return
    }
  }
  let content = @fs.read_file(path).text() catch {
    error => {
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(
          @contracts.BOTS_ERR_INTERNAL,
          "cannot read Bot memory: " + error.to_string(),
        ),
      )
      return
    }
  }
  send_machine_result(
    state,
    sink,
    request,
    client_request_id,
    @contracts.bot_memory_read_result(bot_id, content, content_digest(content)),
  )
}

///|
async fn handle_bot_memory_write(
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
  let content = @contracts.bot_memory_content_param(request.params)
  let base_digest = @contracts.bot_memory_base_digest_param(request.params)
  let actor = @contracts.bot_actor_param(request.params)
  let agent_id = @contracts.bot_memory_agent_id_param(request.params)
  let agent_session_id = @contracts.bot_memory_agent_session_id_param(
    request.params,
  )
  match
    bot_memory_commit(
      state,
      bot_id,
      content,
      base_digest,
      actor,
      agent_id,
      agent_session_id,
    ) {
    Ok(outcome) => {
      send_machine_result(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bot_memory_write_result(
          bot_id,
          outcome.content,
          outcome.bytes,
          outcome.digest,
          outcome.artifact_id,
          redacted=outcome.redacted,
        ),
      )
    }
    Err(failure) => {
      send_machine_error(
        state,
        sink,
        request,
        client_request_id,
        @contracts.bots_error(failure.kind, failure.message),
      )
    }
  }
}

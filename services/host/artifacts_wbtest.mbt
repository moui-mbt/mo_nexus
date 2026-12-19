///|
/// ADR-0023 whitebox tests: a chat Task's Markdown output — version chain,
/// optimistic `base_version`, redaction and the 256 KiB cap.

///|
fn w5_save_params(
  client_request_id : String,
  task_id : String,
  body : String,
  base_version : Int,
) -> Map[String, @json.Json] {
  Map([
    ("client_request_id", @contracts.json_string(client_request_id)),
    ("task_id", @contracts.json_string(task_id)),
    ("body", @contracts.json_string(body)),
    ("base_version", @contracts.json_int(base_version)),
  ])
}

///|
fn w5_artifact_of(text : String) -> @contracts.ArtifactRecord raise {
  let result = bots_host_result(text)
  let object = match @contracts.as_object(result) {
    Some(value) => value
    None => fail("artifact result is not an object")
  }
  let artifact_json = match object.get("artifact") {
    Some(value) => value
    None => fail("artifact result has no artifact")
  }
  match @contracts.artifact_from_json(artifact_json) {
    Some(value) => value
    None => fail("artifact result is not an ArtifactRecord")
  }
}

///|
async fn w5_save(
  state : HostState,
  client_request_id : String,
  task_id : String,
  body : String,
  base_version : Int,
) -> String raise {
  bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_ARTIFACT_SAVE,
      w5_save_params(client_request_id, task_id, body, base_version),
    ),
  )
}

///|
async fn w5_list(
  state : HostState,
  client_request_id : String,
  task_id : String,
) -> Array[@contracts.ArtifactRecord] raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_ARTIFACT_LIST,
      Map([
        ("client_request_id", @contracts.json_string(client_request_id)),
        ("task_id", @contracts.json_string(task_id)),
      ]),
    ),
  )
  match @contracts.parse_artifact_list(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("artifact.list: " + message)
  }
}

///|
async test "artifact.save writes versions and read returns the text" {
  let state = host_test_state("/tmp/monexus-host-artifact-test", false) catch {
    error => fail(error.to_string())
  }
  let (chat, _) = w4_chat_fixture(state, 8_400L, "outputs") catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_w5_create") catch {
    error => fail(error.to_string())
  }
  let saved = w5_save(
    state,
    "cid_w5_save_v1",
    task.id,
    "# Morning brief\n\nThree pricing pages.\npassword=ghost-secret\n",
    0,
  ) catch {
    error => fail(error.to_string())
  }
  let first = w5_artifact_of(saved)
  assert_eq(first.kind, @contracts.ARTIFACT_KIND_DOCUMENT)
  assert_eq(first.task_id, task.id)
  assert_eq(first.title, "Morning brief.md")
  assert_eq(first.version, 1)
  assert_eq(first.media_type, @contracts.ARTIFACT_MEDIA_MARKDOWN)
  assert_true(first.uri.has_prefix(state.state_dir))
  assert_true(first.size > 0)
  assert_true(first.digest != "")
  let read = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w5_read",
      @contracts.METHOD_ARTIFACT_READ,
      Map([
        ("client_request_id", @contracts.json_string("cid_w5_read")),
        ("artifact_id", @contracts.json_string(first.id)),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  let read_object = match @contracts.as_object(bots_host_result(read)) {
    Some(value) => value
    None => fail("artifact.read result is not an object")
  }
  let read_text = match @contracts.string_field(read_object, "text") {
    Some(value) => value
    None => fail("artifact.read has no text")
  }
  assert_true(read_text.contains("Three pricing pages"))
  assert_false(read_text.contains("ghost-secret"))
  let second = w5_artifact_of(
    w5_save(state, "cid_w5_save_v2", task.id, "# Morning brief v2\n", 1) catch {
      error => fail(error.to_string())
    },
  )
  assert_eq(second.version, 2)
  assert_eq(second.title, "Morning brief.md")
  assert_true(second.id != first.id)
  let listed = w5_list(state, "cid_w5_list", task.id) catch {
    error => fail(error.to_string())
  }
  assert_eq(listed.length(), 2)
  assert_eq(listed[0].version, 1)
  assert_eq(listed[1].version, 2)
  let events = bots_host_events_of_type(
    state,
    0L,
    @contracts.EVENT_ARTIFACT_CREATED,
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(events.length(), 2)
  let payload = match @contracts.as_object(events[1].payload) {
    Some(value) => value
    None => fail("artifact event payload is not an object")
  }
  assert_eq(@contracts.int_field_or(payload, "version", 0), 2)
}

///|
async test "artifact.save refuses stale versions, plain Tasks and bad media" {
  let state = host_test_state("/tmp/monexus-host-artifact-guards", false) catch {
    error => fail(error.to_string())
  }
  let (chat, _) = w4_chat_fixture(state, 8_500L, "guards") catch {
    error => fail(error.to_string())
  }
  let task = w4_chat_task(state, chat.id, "cid_w5_guard_create") catch {
    error => fail(error.to_string())
  }
  let _ = w5_save(state, "cid_w5_guard_v1", task.id, "v1", 0) catch {
    error => fail(error.to_string())
  }
  let stale = w5_save(state, "cid_w5_stale", task.id, "v2", 5) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(stale).message.contains("changed to version 1"),
  )
  let no_base = w5_save(state, "cid_w5_no_base", task.id, "v2", 0) catch {
    error => fail(error.to_string())
  }
  assert_true(
    bots_host_error(no_base).message.contains("changed to version 1"),
  )
  let plain = w4_task_of(
    bots_host_call(
      state,
      @contracts.RpcRequest::new(
        "req_w5_plain",
        @contracts.METHOD_TASK_CREATE,
        Map([
          ("client_request_id", @contracts.json_string("cid_w5_plain")),
          ("title", @contracts.json_string("plain output task")),
          ("status", @contracts.json_string(@contracts.TASK_STATUS_READY)),
        ]),
      ),
    ) catch {
      error => fail(error.to_string())
    },
  )
  let no_chat = w5_save(state, "cid_w5_no_chat", plain.id, "body", 0) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(no_chat).message.contains("chat tasks"))
  let binary = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w5_binary",
      @contracts.METHOD_ARTIFACT_SAVE,
      Map([
        ("client_request_id", @contracts.json_string("cid_w5_binary")),
        ("task_id", @contracts.json_string(task.id)),
        ("body", @contracts.json_string("x")),
        ("base_version", @contracts.json_int(1)),
        ("media_type", @contracts.json_string("image/png")),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(binary).message.contains("text/markdown"))
  let mut huge = ""
  for i = 0; i < @contracts.ARTIFACT_SAVE_MAX_BYTES + 1; i = i + 1 {
    huge = huge + "x"
  }
  let too_large = w5_save(state, "cid_w5_huge", task.id, huge, 1) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(too_large).message.contains("256 KiB"))
  let missing = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_w5_missing",
      @contracts.METHOD_ARTIFACT_LIST,
      Map([
        ("client_request_id", @contracts.json_string("cid_w5_missing")),
        ("task_id", @contracts.json_string("tsk_missing")),
      ]),
    ),
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(bots_host_error(missing).message.contains("task not found"))
}

///|
async fn w5_recent(
  state : HostState,
  client_request_id : String,
) -> Array[@contracts.ArtifactRecord] raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_ARTIFACT_RECENT,
      Map([
        ("client_request_id", @contracts.json_string(client_request_id)),
      ]),
    ),
  )
  match @contracts.parse_artifact_list(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("artifact.recent: " + message)
  }
}

///|
async fn w5_recent_for_bot(
  state : HostState,
  bot_id : String,
  client_request_id : String,
) -> Array[@contracts.ArtifactRecord] raise {
  let text = bots_host_call(
    state,
    @contracts.RpcRequest::new(
      "req_" + client_request_id,
      @contracts.METHOD_ARTIFACT_RECENT,
      Map([
        ("client_request_id", @contracts.json_string(client_request_id)),
        ("bot_id", @contracts.json_string(bot_id)),
      ]),
    ),
  )
  match @contracts.parse_artifact_list(bots_host_result(text)) {
    Ok(value) => value
    Err(message) => fail("artifact.recent bot: " + message)
  }
}

///|
async test "artifact.recent returns the latest saved version per Task" {
  let state = host_test_state("/tmp/monexus-host-artifact-recent-test", false)
    catch {
    error => fail(error.to_string())
  }
  let (chat_a, _) = w4_chat_fixture(state, 8_600L, "recent-a") catch {
    error => fail(error.to_string())
  }
  let task_a = w4_chat_task(state, chat_a.id, "cid_w5_recent_a_task") catch {
    error => fail(error.to_string())
  }
  let (chat_b, _) = w4_chat_fixture(state, 8_700L, "recent-b") catch {
    error => fail(error.to_string())
  }
  let task_b = w4_chat_task(state, chat_b.id, "cid_w5_recent_b_task") catch {
    error => fail(error.to_string())
  }
  let _ = w5_save(state, "cid_w5_recent_a_v1", task_a.id, "first body", 0)
    catch {
    error => fail(error.to_string())
  }
  let _ = w5_save(state, "cid_w5_recent_a_v2", task_a.id, "second body", 1)
    catch {
    error => fail(error.to_string())
  }
  let _ = w5_save(state, "cid_w5_recent_b_v1", task_b.id, "other body", 0)
    catch {
    error => fail(error.to_string())
  }
  let recent = w5_recent(state, "cid_w5_recent") catch {
    error => fail(error.to_string())
  }
  assert_eq(recent.length(), 2)
  let seen_a : Array[@contracts.ArtifactRecord] = []
  let seen_b : Array[@contracts.ArtifactRecord] = []
  for record in recent {
    if record.task_id == task_a.id {
      seen_a.push(record)
    } else if record.task_id == task_b.id {
      seen_b.push(record)
    }
  }
  assert_eq(seen_a.length(), 1)
  assert_eq(seen_a[0].version, 2)
  assert_eq(seen_a[0].title, "Morning brief.md")
  assert_eq(seen_b.length(), 1)
  assert_eq(seen_b[0].version, 1)
  // Each Chat Task is attributed to its own Bot; the optional `bot_id` scope
  // returns only that Bot's newest saved version per Task.
  assert_true(task_a.assignee_bot_id != "")
  assert_true(task_b.assignee_bot_id != "")
  assert_true(task_a.assignee_bot_id != task_b.assignee_bot_id)
  let for_a = w5_recent_for_bot(
    state,
    task_a.assignee_bot_id,
    "cid_w5_recent_a",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(for_a.length(), 1)
  assert_eq(for_a[0].task_id, task_a.id)
  assert_eq(for_a[0].version, 2)
  assert_eq(for_a[0].title, "Morning brief.md")
  let for_b = w5_recent_for_bot(
    state,
    task_b.assignee_bot_id,
    "cid_w5_recent_b",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(for_b.length(), 1)
  assert_eq(for_b[0].task_id, task_b.id)
  assert_eq(for_b[0].version, 1)
  let unknown = w5_recent_for_bot(
    state,
    "bot_01J00000000000000000000099",
    "cid_w5_recent_none",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(unknown.length(), 0)
}

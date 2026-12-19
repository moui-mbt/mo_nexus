///|
/// ADR-0023: Task document outputs in the SQLite projection — the
/// `task_id`/`version` columns, the version-ordered listing, and legacy
/// artifacts keeping empty values.

///|
fn document_artifact(
  id : String,
  version : Int,
) -> @contracts.ArtifactRecord {
  @contracts.ArtifactRecord::new(
    id~,
    session_id="",
    kind=@contracts.ARTIFACT_KIND_DOCUMENT,
    uri="/state/tasks/tsk_1/outputs/" + id + ".md",
    digest="sha256:doc" + version.to_string(),
    size=10 + version,
    media_type=@contracts.ARTIFACT_MEDIA_MARKDOWN,
    created_at="2026-12-13T00:00:0" + version.to_string() + "Z",
    task_id="tsk_1",
    title="Pricing table.md",
    version~,
  )
}

///|
fn artifact_event(
  seq : Int64,
  record : @contracts.ArtifactRecord,
) -> @contracts.EventEnvelope {
  @contracts.EventEnvelope::new(
    id="evt-" + seq.to_string(),
    org_id=@contracts.ORG_LOCAL,
    event_type=@contracts.EVENT_ARTIFACT_CREATED,
    ts=record.created_at,
    subject="artifact/" + record.id,
    seq~,
    payload=@contracts.artifact_payload(record),
    idempotency_key="artifact/" + record.id,
  )
}

///|
test "task document outputs are listed by version" {
  let store = match MachineStore::open(":memory:") {
    Ok(value) => value
    Err(message) => fail("cannot open in-memory store: " + message)
  }
  let first = document_artifact("art_doc_1", 1)
  let second = document_artifact("art_doc_2", 2)
  match store.record_artifact_event(artifact_event(1L, first), first) {
    Ok(_) => ()
    Err(message) => fail("recording v1 failed: " + message)
  }
  match store.record_artifact_event(artifact_event(2L, second), second) {
    Ok(_) => ()
    Err(message) => fail("recording v2 failed: " + message)
  }
  let listed = match store.list_task_artifacts("tsk_1") {
    Ok(value) => value
    Err(message) => fail("list_task_artifacts failed: " + message)
  }
  assert_eq(listed.length(), 2)
  assert_eq(listed[0].id, "art_doc_1")
  assert_eq(listed[1].id, "art_doc_2")
  assert_eq(listed[1].version, 2)
  assert_eq(listed[1].title, "Pricing table.md")
  let fetched = match store.get_artifact("art_doc_2") {
    Ok(value) => value
    Err(message) => fail("get_artifact failed: " + message)
  }
  match fetched {
    Some(value) => {
      assert_eq(value.task_id, "tsk_1")
      assert_eq(value.version, 2)
    }
    None => fail("document artifact was not found")
  }
  store.close()
}

///|
test "legacy artifacts keep empty Task fields and do not show up in a Task" {
  let store = match MachineStore::open(":memory:") {
    Ok(value) => value
    Err(message) => fail("cannot open in-memory store: " + message)
  }
  let legacy = @contracts.ArtifactRecord::new(
    id="art_mem_1",
    session_id="ses_1",
    run_id="run_1",
    kind=@contracts.ARTIFACT_KIND_MEMORY_DIFF,
    uri="/state/agents/a/artifacts/x.diff",
    digest="sha256:x",
    size=3,
    media_type="text/x-diff",
    created_at="2026-12-13T00:00:00Z",
  )
  match store.record_artifact_event(artifact_event(1L, legacy), legacy) {
    Ok(_) => ()
    Err(message) => fail("recording the legacy artifact failed: " + message)
  }
  let docs = match store.list_task_artifacts("tsk_1") {
    Ok(value) => value
    Err(message) => fail("list_task_artifacts failed: " + message)
  }
  assert_eq(docs.length(), 0)
  let all = match store.list_artifacts("") {
    Ok(value) => value
    Err(message) => fail("list_artifacts failed: " + message)
  }
  assert_eq(all.length(), 1)
  assert_eq(all[0].task_id, "")
  assert_eq(all[0].version, 0)
  store.close()
}

///|
fn recent_doc_record(
  id : String,
  task_id : String,
  version : Int,
  created_at : String,
) -> @contracts.ArtifactRecord {
  @contracts.ArtifactRecord::new(
    id~,
    session_id="",
    kind=@contracts.ARTIFACT_KIND_DOCUMENT,
    uri="/state/tasks/" + task_id + "/outputs/" + id + ".md",
    digest="sha256:" + id,
    size=10,
    media_type=@contracts.ARTIFACT_MEDIA_MARKDOWN,
    created_at~,
    task_id~,
    title=task_id + ".md",
    version~,
  )
}

///|
test "recent document outputs keep the latest version per Task, newest first" {
  let store = match MachineStore::open(":memory:") {
    Ok(value) => value
    Err(message) => fail("cannot open in-memory store: " + message)
  }
  let legacy = @contracts.ArtifactRecord::new(
    id="art_mem_newest",
    session_id="ses_1",
    kind=@contracts.ARTIFACT_KIND_MEMORY_DIFF,
    uri="/state/agents/a/artifacts/x.diff",
    digest="sha256:x",
    size=3,
    media_type="text/x-diff",
    created_at="2026-12-14T00:00:00Z",
  )
  let records = [
    recent_doc_record("art_a_v1", "tsk_a", 1, "2026-12-13T00:00:01Z"),
    recent_doc_record("art_a_v2", "tsk_a", 2, "2026-12-13T00:00:02Z"),
    recent_doc_record("art_b_v1", "tsk_b", 1, "2026-12-13T00:05:00Z"),
    recent_doc_record("art_c_v1", "tsk_c", 1, "2026-12-13T00:01:00Z"),
    legacy,
  ]
  let mut seq = 1L
  for record in records {
    match store.record_artifact_event(artifact_event(seq, record), record) {
      Ok(_) => ()
      Err(message) => fail("recording artifact failed: " + message)
    }
    seq = seq + 1L
  }
  let recent = match store.list_recent_task_artifacts(6) {
    Ok(value) => value
    Err(message) => fail("list_recent_task_artifacts failed: " + message)
  }
  assert_eq(recent.length(), 3)
  // Newest Task first: b at 00:05, c at 00:01, then a's latest version at
  // 00:00:02 (a's older v1 at 00:00:01 is never returned).
  assert_eq(recent[0].id, "art_b_v1")
  assert_eq(recent[1].id, "art_c_v1")
  assert_eq(recent[2].id, "art_a_v2")
  assert_eq(recent[2].version, 2)
  let limited = match store.list_recent_task_artifacts(2) {
    Ok(value) => value
    Err(message) => fail("limited recent outputs failed: " + message)
  }
  assert_eq(limited.length(), 2)
  assert_eq(limited[0].id, "art_b_v1")
  assert_eq(limited[1].id, "art_c_v1")
  let empty = match store.list_recent_task_artifacts(0) {
    Ok(value) => value
    Err(message) => fail("zero recent outputs failed: " + message)
  }
  assert_eq(empty.length(), 0)
  store.close()
}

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

///|
/// ADR-0023: a Task's document output. Pure contract tests — the record's
/// JSON round-trip, the empty fields on older artifacts, and the title rules.

///|
fn sample_document_artifact() -> ArtifactRecord {
  ArtifactRecord::new(
    id="art_doc_1",
    session_id="",
    kind=ARTIFACT_KIND_DOCUMENT,
    uri="/state/tasks/tsk_1/outputs/art_doc_1.md",
    digest="sha256:abc",
    size=12,
    media_type=ARTIFACT_MEDIA_MARKDOWN,
    created_at="2026-12-13T00:00:00Z",
    task_id="tsk_1",
    title="Pricing table.md",
    version=2,
  )
}

///|
test "document artifact round-trips task_id, title and version" {
  let record = sample_document_artifact()
  let json = record.to_json()
  assert_true(json_has_key(json, "task_id"))
  assert_true(json_has_key(json, "title"))
  assert_true(json_has_key(json, "version"))
  let parsed = match artifact_from_json(json) {
    Some(value) => value
    None => fail("artifact_from_json rejected a document artifact")
  }
  assert_eq(parsed.task_id, "tsk_1")
  assert_eq(parsed.title, "Pricing table.md")
  assert_eq(parsed.version, 2)
  assert_eq(parsed.kind, ARTIFACT_KIND_DOCUMENT)
  match parse_artifact_list(artifacts_result([record])) {
    Ok(items) => assert_eq(items.length(), 1)
    Err(message) => fail(message)
  }
}

///|
test "older artifacts keep their JSON without Task fields" {
  let record = ArtifactRecord::new(
    id="art_mem_1",
    session_id="ses_1",
    run_id="run_1",
    kind=ARTIFACT_KIND_MEMORY_DIFF,
    uri="/state/agents/a/artifacts/x.diff",
    digest="sha256:x",
    size=3,
    media_type="text/x-diff",
    created_at="2026-12-13T00:00:00Z",
  )
  let json = record.to_json()
  assert_false(json_has_key(json, "task_id"))
  assert_false(json_has_key(json, "title"))
  assert_false(json_has_key(json, "version"))
  let parsed = match artifact_from_json(json) {
    Some(value) => value
    None => fail("artifact_from_json rejected a legacy artifact")
  }
  assert_eq(parsed.task_id, "")
  assert_eq(parsed.title, "")
  assert_eq(parsed.version, 0)
}

///|
test "artifact titles are sanitized, defaulted and capped" {
  assert_eq(artifact_title_from_task("  Pricing / table  "), "Pricing table.md")
  assert_eq(artifact_title_from_task(""), "Output.md")
  assert_eq(artifact_title_from_task("a..b\\c"), "a b c.md")
  let mut long = ""
  for i = 0; i < 400; i = i + 1 {
    long = long + "x"
  }
  let titled = artifact_title_from_task(long)
  assert_eq(titled.length(), 123)
  assert_true(titled.has_prefix("x"))
}

///|
test "artifact.save params accept Markdown and text only" {
  let markdown = Map([("media_type", json_string("text/markdown"))])
  match artifact_media_type_param(markdown) {
    Ok(value) => assert_eq(value, "text/markdown")
    Err(message) => fail(message)
  }
  let plain = Map([("media_type", json_string("text/plain"))])
  match artifact_media_type_param(plain) {
    Ok(value) => assert_eq(value, "text/plain")
    Err(message) => fail(message)
  }
  let defaulted = Map([])
  match artifact_media_type_param(defaulted) {
    Ok(value) => assert_eq(value, ARTIFACT_MEDIA_MARKDOWN)
    Err(message) => fail(message)
  }
  let binary = Map([("media_type", json_string("image/png"))])
  match artifact_media_type_param(binary) {
    Ok(_) => fail("image/png must be refused")
    Err(_) => ()
  }
  let positive = Map([("base_version", json_int(3))])
  match artifact_base_version_param(positive) {
    Ok(value) => assert_eq(value, 3)
    Err(message) => fail(message)
  }
  let bad = Map([("base_version", json_int(-1))])
  match artifact_base_version_param(bad) {
    Ok(_) => fail("a negative base_version must be refused")
    Err(_) => ()
  }
}

///|
test "artifact.recent names the projection method and its rail cap" {
  assert_eq(METHOD_ARTIFACT_RECENT, "artifact.recent")
  assert_eq(ARTIFACT_RECENT_LIMIT, 6)
}

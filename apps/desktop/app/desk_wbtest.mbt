///|
/// W5 (`docs/adr/0023-creation-desk-outputs-in-host.md`): the creation desk
/// route — opening a chat Task's output, loading versions, saving a draft,
/// and the acceptance answers moving into the output footer.

///|
fn w5_desk_model() -> Model {
  let base = update(work_test_scene(), SelectPage(Workroom))
  let reply = @contracts.ChatMessage::new(
    id="msg_w5_reply",
    chat_id="cht_scene_compare",
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="# Draft from the reply\n\nThree pages compared.",
    digest="",
    created_at="2026-12-12T10:42:20Z",
  )
  {
    ..base,
    chat_messages: [reply],
    chat_messages_chat: "cht_scene_compare",
    chat_messages_loaded: true,
  }
}

///|
fn desk_test_harness(model : Model) -> @test_support.WidgetHarness {
  @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (model, @moui.Effect::none()),
      update=(current, msg) => (update(current, msg), @moui.Effect::none()),
      view=(model, environment) => view(model, environment),
    ),
    width=1280.0,
    height=800.0,
  )
}

///|
fn w5_artifact(version : Int) -> @contracts.ArtifactRecord {
  @contracts.ArtifactRecord::new(
    id="art_w5_" + version.to_string(),
    session_id="",
    kind=@contracts.ARTIFACT_KIND_DOCUMENT,
    uri="/tmp/state/tasks/tsk_scene_handoff/outputs/art_w5_" +
    version.to_string() +
    ".md",
    digest="sha256:v" + version.to_string(),
    size=10 + version,
    media_type=@contracts.ARTIFACT_MEDIA_MARKDOWN,
    created_at="2026-12-13T00:00:0" + version.to_string() + "Z",
    task_id="tsk_scene_handoff",
    title="Compare the three pricing pages.md",
    version~,
  )
}

///|
test "the desk opens on a chat Task and seeds the draft from the reply" {
  let model = w5_desk_model()
  let (next, commands) = update_full(model, DeskOpen("tsk_scene_handoff"))
  assert_eq(next.desk.task_id, "tsk_scene_handoff")
  assert_eq(next.selected_chat, "cht_scene_compare")
  assert_true(next.desk.loading)
  assert_eq(next.desk.base_version, 0)
  assert_eq(next.desk.body, "# Draft from the reply\n\nThree pages compared.")
  assert_true(next.desk.from_reply)
  assert_eq(commands.length(), 1)
  match commands[0] {
    DeskArtifactList(task_id) => assert_eq(task_id, "tsk_scene_handoff")
    _ => fail("expected a DeskArtifactList")
  }
  // Only chat work has an output desk.
  let (plain, plain_commands) = update_full(model, DeskOpen("tsk_scene_login"))
  assert_eq(plain.desk.task_id, "")
  assert_eq(plain_commands.length(), 0)
  assert_true(plain.task.message.contains("chat"))
  let (missing, missing_commands) = update_full(model, DeskOpen("tsk_missing"))
  assert_eq(missing.desk.task_id, "")
  assert_eq(missing_commands.length(), 0)
}

///|
test "the desk draft ignores replies older than the Task" {
  let base = w5_desk_model()
  let task = task_by_id(base.task.tasks, "tsk_scene_handoff").unwrap()
  let moved = {
    ..task,
    created_at: "2026-12-12T10:30:00Z",
    result_summary: "Handoff summary from the Task",
  }
  let tasks : Array[@contracts.TaskRecord] = []
  for item in base.task.tasks {
    if item.id == "tsk_scene_handoff" {
      tasks.push(moved)
    } else {
      tasks.push(item)
    }
  }
  let stale = @contracts.ChatMessage::new(
    id="msg_stale_reply",
    chat_id="cht_scene_compare",
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="# Older answer\n\nFrom an earlier job in this Chat.",
    digest="",
    created_at="2026-12-12T10:00:00Z",
  )
  let newer = @contracts.ChatMessage::new(
    id="msg_new_reply",
    chat_id="cht_scene_compare",
    role=@contracts.CHAT_MESSAGE_ROLE_ASSISTANT,
    body_ref="",
    body="# Newer answer\n\nWritten for this Task.",
    digest="",
    created_at="2026-12-12T10:42:20Z",
  )
  let model = {
    ..base,
    task: { ..base.task, tasks },
    chat_messages: [stale],
    chat_messages_chat: "cht_scene_compare",
    chat_messages_loaded: true,
  }
  let (without_new, _) = update_full(model, DeskOpen("tsk_scene_handoff"))
  assert_eq(without_new.desk.body, "Handoff summary from the Task")
  let with_new = { ..model, chat_messages: [stale, newer] }
  let (picked, _) = update_full(with_new, DeskOpen("tsk_scene_handoff"))
  assert_eq(
    picked.desk.body,
    "# Newer answer\n\nWritten for this Task.",
  )
  assert_true(picked.desk.from_reply)
}

///|
test "the newest saved version loads, a save appends one more" {
  let model = w5_desk_model()
  let model = update(model, DeskOpen("tsk_scene_handoff"))
  let first = w5_artifact(1)
  let second = w5_artifact(2)
  let (loaded, commands) = update_full(
    model,
    DeskArtifactsLoaded("tsk_scene_handoff", [first, second]),
  )
  assert_eq(loaded.desk.base_version, 2)
  assert_eq(loaded.desk.versions.length(), 2)
  assert_eq(commands.length(), 1)
  match commands[0] {
    DeskArtifactRead(task_id, artifact_id) => {
      assert_eq(task_id, "tsk_scene_handoff")
      assert_eq(artifact_id, "art_w5_2")
    }
    _ => fail("expected a DeskArtifactRead")
  }
  let (opened, no_commands) = update_full(
    loaded,
    DeskTextLoaded("tsk_scene_handoff", "art_w5_2", "# Saved body\n", false),
  )
  assert_eq(opened.desk.body, "# Saved body\n")
  assert_false(opened.desk.loading)
  assert_true(opened.desk.notice.contains("2"))
  assert_eq(no_commands.length(), 0)
  // A read for an older version must not replace the newest body.
  let (stale, _) = update_full(
    opened,
    DeskTextLoaded("tsk_scene_handoff", "art_w5_1", "# Old body\n", false),
  )
  assert_eq(stale.desk.body, "# Saved body\n")
  // Editing sets the draft; saving carries the base version.
  let edited = update(stale, DeskEdit(true))
  assert_true(edited.desk.editing)
  let edited = update(edited, DeskDraft("# Saved body\n\nOne more line.\n"))
  let (saving, save_commands) = update_full(edited, DeskSave)
  assert_eq(save_commands.length(), 1)
  match save_commands[0] {
    DeskArtifactSave(task_id, body, base_version, media_type) => {
      assert_eq(task_id, "tsk_scene_handoff")
      assert_eq(body, "# Saved body\n\nOne more line.\n")
      assert_eq(base_version, 2)
      assert_eq(media_type, @contracts.ARTIFACT_MEDIA_MARKDOWN)
    }
    _ => fail("expected a DeskArtifactSave")
  }
  assert_true(saving.desk.loading)
  let third = w5_artifact(3)
  let (saved, read_commands) = update_full(
    saving,
    DeskSaved("tsk_scene_handoff", third),
  )
  assert_eq(saved.desk.base_version, 3)
  assert_eq(saved.desk.versions.length(), 3)
  assert_false(saved.desk.editing)
  assert_eq(read_commands.length(), 1)
  // A rejected save reports the conflict without overwriting the draft.
  let (conflict, _) = update_full(
    saved,
    DeskFailed(
      "tsk_scene_handoff",
      "artifact.save: output changed to version 3; refresh before saving",
    ),
  )
  assert_true(conflict.desk.notice.contains("Another window"))
  assert_eq(conflict.desk.body, "# Saved body\n\nOne more line.\n")
  assert_false(conflict.desk.loading)
}

///|
test "an empty draft is not saved" {
  let model = w5_desk_model()
  let model = update(model, DeskOpen("tsk_scene_handoff"))
  let model = update(model, DeskDraft("   "))
  let (same, commands) = update_full(model, DeskSave)
  assert_eq(commands.length(), 0)
  assert_true(same.desk.notice.contains("empty"))
}

///|
test "the Chat Task bar opens the desk and the desk renders its output" {
  let model = update(w5_desk_model(), DeskOpen("tsk_scene_handoff"))
  let harness = desk_test_harness(model)
  assert_true(harness.has_text("Save output"))
  assert_true(harness.has_text("Compare the three pricing pages.md"))
  assert_true(harness.has_text("Owner acceptance"))
  assert_true(harness.has_text("Edit"))
  // Closing returns to the plain Chat page.
  let closed = update(model, DeskClose)
  assert_eq(closed.desk.task_id, "")
  let closed_harness = desk_test_harness(closed)
  assert_false(closed_harness.has_text("Save output"))
}

///|
test "picking another Chat leaves the desk" {
  let model = update(w5_desk_model(), DeskOpen("tsk_scene_handoff"))
  let other = update(model, SelectChat("cht_scene_brief"))
  assert_eq(other.desk.task_id, "")
  // Re-selecting the desk's own Chat keeps it open.
  let same = update(model, SelectChat("cht_scene_compare"))
  assert_eq(same.desk.task_id, "tsk_scene_handoff")
}

///|
test "edit mode renders the Markdown source editor" {
  let model = update(w5_desk_model(), DeskOpen("tsk_scene_handoff"))
  let model = update(model, DeskEdit(true))
  let harness = desk_test_harness(model)
  assert_true(harness.has_text("Preview"))
  assert_true(harness.has_text("Save output"))
}

///|
test "the Chat's tracked Task bar carries the Output entry" {
  let harness = desk_test_harness(update(w4_chat_model(), SelectPage(Workroom)))
  assert_true(harness.has_text("Output"))
}

///|
/// The W5 fixture with a chosen chat Task summary, as host settlement would
/// have recorded it from the Bot's reply.
fn w5_summary_model(summary : String) -> Model {
  let base = w5_desk_model()
  let tasks : Array[@contracts.TaskRecord] = []
  for task in base.task.tasks {
    if task.id == "tsk_scene_handoff" {
      tasks.push({ ..task, result_summary: summary })
    } else {
      tasks.push(task)
    }
  }
  { ..base, task: { ..base.task, tasks } }
}

///|
test "the desk footer shows the Bot summary in one line" {
  let summary = "The Bot compared three pricing pages and handed over the table."
  let model = update(
    w5_summary_model(summary),
    DeskOpen("tsk_scene_handoff"),
  )
  let harness = desk_test_harness(model)
  assert_true(harness.has_text("Bot summary · " + summary))
  assert_true(harness.has_text("Owner acceptance"))
  assert_true(harness.has_text("Accept"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = desk_test_harness(zh)
  assert_true(zh_harness.has_text("Bot 自述 · " + summary))
  assert_true(zh_harness.has_text("人工验收"))
  // The summary row reserves the footer height it paints, including a notice.
  let task = task_by_id(model.task.tasks, "tsk_scene_handoff").unwrap()
  assert_eq(desk_output_footer_height(model, task), 124.0)
  let noticed = {
    ..model,
    desk: { ..model.desk, notice: "Another window saved version 3; refresh." },
  }
  assert_eq(desk_output_footer_height(noticed, task), 142.0)
}

///|
test "a long Bot summary flattens to a truncated footer line" {
  let model = w5_summary_model("Line one\nLine two\r\nLine three")
  let task = task_by_id(model.task.tasks, "tsk_scene_handoff").unwrap()
  let flat = desk_bot_summary_line(model, task, 400.0)
  assert_false(flat.contains("\n"))
  assert_false(flat.contains("\r"))
  assert_true(flat.contains("Line one Line two Line three"))
  let line = desk_bot_summary_line(model, task, 150.0)
  assert_false(line.contains("\n"))
  assert_false(line.contains("\r"))
  assert_true(line.contains("Bot summary · "))
  assert_true(line.contains("…"))
  // No summary means no extra footer row.
  let empty = w5_summary_model("")
  let empty_task = task_by_id(empty.task.tasks, "tsk_scene_handoff").unwrap()
  assert_eq(desk_bot_summary_line(empty, empty_task, 400.0), "")
}

///|
test "a Markdown Bot summary previews as clean prose in the footer" {
  let summary = "# 三家定价对比\n\n| 竞品 | 入门版 | 团队版 |\n| --- | --- | --- |\n| A | $12 | $29 |\n\n三家都按席位计费；B 的团队版最便宜。"
  let model = update(
    w5_summary_model(summary),
    DeskOpen("tsk_scene_handoff"),
  )
  let task = task_by_id(model.task.tasks, "tsk_scene_handoff").unwrap()
  let line = desk_bot_summary_line(model, task, 400.0)
  assert_eq(
    line,
    "Bot summary · 三家定价对比 三家都按席位计费；B 的团队版最便宜。",
  )
  assert_false(line.contains("|"))
  assert_false(line.contains("#"))
  // A table-only reply falls back to compact cell text.
  assert_eq(
    bot_summary_preview("| A | $12 |\n| --- | --- |\n| B | $10 |"),
    "A · $12 B · $10",
  )
  // Inline emphasis and bullets do not leak into the preview.
  assert_eq(
    bot_summary_preview("- **Draft ready**\n- `verify` passed"),
    "Draft ready verify passed",
  )
}

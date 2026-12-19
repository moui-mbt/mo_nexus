///|
/// Chat transcript Markdown rendering (`workroom_view.mbt` and the floating
/// Agent pane). Bot replies are Markdown; once committed they render as blocks,
/// not raw source, while a streaming reply stays plain text until the reveal
/// finishes.

///|
fn workroom_markdown_scene_model(
  messages : Array[@contracts.ChatMessage],
) -> Model {
  let scene = work_test_scene()
  let opened = update(scene, SelectChat("cht_scene_compare"))
  {
    ..opened,
    chat_messages: messages,
    chat_messages_chat: "cht_scene_compare",
    chat_messages_loaded: true,
  }
}

///|
test "a Bot's Chat reply renders Markdown without raw markers" {
  let scene = work_test_scene()
  let messages = scene.chat_messages.copy()
  let model = workroom_markdown_scene_model(messages)
  let harness = work_test_harness(model)
  assert_true(harness.has_text("三家定价对比"))
  assert_true(harness.has_text("竞品"))
  assert_true(harness.has_text("A"))
  assert_false(harness.has_text("# 三家定价对比"))
}

///|
test "a streaming reply stays plain text until its reveal finishes" {
  let scene = work_test_scene()
  let messages = scene.chat_messages.copy()
  let reply = messages[0]
  let model = {
    ..workroom_markdown_scene_model(messages),
    chat_reveal_key: reply.id,
    chat_reveal_count: 1,
  }
  let harness = work_test_harness(model)
  assert_true(harness.has_text("#"))
  assert_false(harness.has_text("三家定价对比"))
}

///|
test "a long finished reply renders Markdown instead of raw chunks" {
  let scene = work_test_scene()
  let messages = scene.chat_messages.copy()
  let mut body = "# 三家定价对比\n\n"
  for _ in 0..<200 {
    body = body + "席位定价说明，每家都按席位计费。\n"
  }
  let reply = { ..messages[0], body }
  assert_true(body.char_length() > workroom_reveal_chunk_chars * 2)
  let model = {
    ..workroom_markdown_scene_model([reply]),
    chat_reveal_key: reply.id,
    chat_reveal_count: body.char_length(),
  }
  let harness = work_test_harness(model)
  assert_true(harness.has_text("三家定价对比"))
  assert_false(harness.has_text("# 三家定价对比"))
}

///|
test "the floating Agent pane renders a committed reply as Markdown" {
  let scene = work_test_scene()
  let messages = scene.chat_messages.copy()
  let base = workroom_markdown_scene_model(messages)
  let model = {
    ..base,
    float: float_new_kind_tab(base.float, FloatAgent),
  }
  let open = update(model, ToggleFloatWorkspace)
  assert_true(float_agent_visible(open))
  let harness = work_test_harness(open)
  assert_true(harness.has_text("三家定价对比"))
  assert_false(harness.has_text("# 三家定价对比"))
}

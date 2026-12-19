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
fn handoff_wbtest_has_contains(
  harness : @test_support.WidgetHarness,
  text : String,
) -> Bool {
  harness.commands().any(fn(command) {
    command is @core.DrawCommand::DrawText({ text: value, .. }) &&
    value.contains(text)
  })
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

///|
test "switching the Agent locks the workroom and float composer" {
  let base = update(work_test_scene(), SelectChat("cht_scene_compare"))
  let drafted = update(base, AgentInputDraft("ship it"))
  let en_drafted = { ..drafted, lang: English }
  let base_harness = work_test_harness(en_drafted)
  assert_true(base_harness.has_text("Hand off"))
  assert_true(base_harness.has_text("↵ send"))
  let (switching, commands) = update_full(
    en_drafted,
    ComposerAgent("agn_scene_reviewer"),
  )
  assert_eq(commands.length(), 1)
  match commands[0] {
    ChatAgentSwitch(chat_id, agent_id, _, _) => {
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(agent_id, "agn_scene_reviewer")
    }
    _ => fail("expected chat.agent.switch for the scene Chat")
  }
  let harness = work_test_harness(switching)
  assert_true(harness.has_text("Switching Agent"))
  assert_true(harness.has_text("Switching Agent to Research · reviewer..."))
  assert_false(harness.has_text("Hand off"))
  assert_false(harness.has_text("↵ send"))
  assert_false(harness.has_text("Start session"))
  let zh_drafted = { ..drafted, lang: Chinese }
  let (zh, zh_commands) = update_full(
    zh_drafted,
    ComposerAgent("agn_scene_reviewer"),
  )
  assert_eq(zh_commands.length(), 1)
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("正在切换智能体"))
  assert_true(zh_harness.has_text("正在切换到智能体 Research · reviewer..."))
  assert_false(zh_harness.has_text("交活"))
  assert_false(zh_harness.has_text("↵ 发送"))
  let open_float = update(
    { ..zh, float: float_new_kind_tab(zh.float, FloatAgent) },
    ToggleFloatWorkspace,
  )
  assert_true(float_agent_visible(open_float))
  let float_harness = work_test_harness(open_float)
  assert_true(float_harness.has_text("切换中"))
  assert_true(float_harness.has_text("正在切换智能体"))
  assert_false(float_harness.has_text("停止"))
}

///|
test "the switch boundary renders as a distinct handoff card in both panes" {
  let scene = work_test_scene()
  let messages = scene.chat_messages.copy()
  let body = @contracts.chat_agent_switch_boundary_body(
    "Research · planner",
    "agn_scene_planner",
    "asn_cht_scene_compare",
    "Research · reviewer",
    "agn_scene_reviewer",
    "asn_cht_scene_compare_next",
    "sha256:scene",
    "sha256:review",
  )
  let boundary = @contracts.ChatMessage::new(
    id="msg_scene_handoff",
    chat_id="cht_scene_compare",
    role=@contracts.CHAT_MESSAGE_ROLE_SYSTEM,
    body_ref="hnd_scene_test",
    body=body,
    digest=@contracts.chat_message_digest(body, "hnd_scene_test"),
    agent_session_id="",
    actor="host",
    created_at="2026-12-12T10:45:00Z",
  )
  assert_true(chat_message_is_handoff(boundary))
  assert_false(chat_has_restart_boundary([boundary]))
  let with_boundary = messages.copy()
  with_boundary.push(boundary)
  let model = {
    ..workroom_markdown_scene_model(with_boundary),
    lang: Chinese,
  }
  let harness = work_test_harness(model)
  assert_true(harness.has_text("智能体交接"))
  assert_true(handoff_wbtest_has_contains(harness, "智能体交接边界"))
  assert_true(handoff_wbtest_has_contains(harness, "权限已重新评估"))
  assert_true(handoff_wbtest_has_contains(harness, "不继承"))
  let open_float = update(
    { ..model, float: float_new_kind_tab(model.float, FloatAgent) },
    ToggleFloatWorkspace,
  )
  assert_true(float_agent_visible(open_float))
  let float_harness = work_test_harness(open_float)
  assert_true(float_harness.has_text("智能体交接"))
  assert_true(float_harness.has_text("会话边界"))
  assert_true(handoff_wbtest_has_contains(float_harness, "权限已重新评估"))
  assert_true(handoff_wbtest_has_contains(float_harness, "不继承"))
}

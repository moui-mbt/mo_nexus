///|
test "Compact is the default shell and can switch back to Classic" {
  let model = Model::new()
  assert_true(model.ui_preset == Compact)
  let classic = update(model, SetUiPreset(Classic))
  assert_true(classic.ui_preset == Classic)
  let compact = update(classic, SetUiPreset(Compact))
  assert_true(compact.ui_preset == Compact)
  assert_true(!compact.compact_detail_open)
  let opened = update(compact, ToggleCompactDetail)
  assert_true(opened.compact_detail_open)
  let closed = update(opened, ToggleCompactDetail)
  assert_true(!closed.compact_detail_open)
}

///|
test "Compact search narrows the Chat column without changing selection" {
  let model = scene_chat_model(Model::new())
  assert_eq(model.chats.length(), 7)
  let filtered = update(model, CompactSearchChanged("multica"))
  let rows = mc_visible_chats(filtered)
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].title, "Multica competitive notes")
  assert_eq(filtered.selected_chat, model.selected_chat)
  let cleared = update(filtered, CompactSearchChanged(""))
  assert_eq(mc_visible_chats(cleared).length(), 7)
  let empty = update(model, CompactSearchChanged("no-such-chat"))
  assert_true(mc_visible_chats(empty).is_empty())
}

///|
test "Compact preview does not repeat the Bot name" {
  let model = scene_chat_model(Model::new())
  let mut preview = ""
  for record in model.chats {
    if record.id == "cht_scene_handoff" {
      preview = mc_chat_preview(model, chat_identity_for(model, record))
    }
  }
  assert_eq(preview, "Research · reviewer")
}

///|
/// Bot shared memory on the desktop side (`bot_memory_view.mbt`): the Bot home
/// 记忆 rail, the Memory tab editor, stale-response guards, dirty drafts kept
/// across background refresh, and host-mediated save notices.

///|
/// Wrapped paragraphs draw as line fragments, so a long explanatory sentence is
/// matched by one distinctive fragment instead of one exact DrawText value.
fn bot_memory_has_text_containing(
  harness : @test_support.WidgetHarness,
  fragment : String,
) -> Bool {
  harness.commands().any(command => {
    command is @core.DrawText({ text: value, .. }) && value.contains(fragment)
  })
}

///|
fn bot_memory_read_result(
  bot_id : String,
  content : String,
  digest : String,
) -> @contracts.BotMemoryReadResult {
  @contracts.BotMemoryReadResult::{
    bot_id,
    content,
    bytes: content.length(),
    digest,
  }
}

///|
fn bot_memory_write_result(
  bot_id : String,
  content : String,
  digest : String,
  artifact_id~ : String = "",
  redacted~ : Bool = false,
) -> @contracts.BotMemoryWriteResult {
  @contracts.BotMemoryWriteResult::{
    bot_id,
    content,
    bytes: content.length(),
    digest,
    artifact_id,
    redacted,
  }
}

///|
fn bot_memory_test_bot(id : String, name : String) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id~,
    org_id="org_1",
    name~,
    created_at="2026-01-01T00:00:00Z",
  )
}

///|
test "the Bot home rail paints shared memory and links into the editor" {
  let scene = work_test_scene()
  let harness = work_test_harness(scene)
  assert_true(harness.has_text("Memory"))
  assert_true(harness.has_text("3"))
  assert_true(harness.has_text("对比表默认按价格从低到高排"))
  assert_true(harness.has_text("付费墙后的价格标「需登录」，不估算"))
  assert_true(harness.has_text("晨报只列有变化的 5 家"))
  assert_true(harness.has_text("View and edit"))
  // Memory sits between Purpose and Recent outputs without replacing them.
  assert_true(harness.has_text("Recent outputs"))
  harness.tap_text("View and edit")
  assert_true(harness.has_text("Save memory"))
  assert_true(harness.has_text("Refresh"))
  assert_true(
    bot_memory_has_text_containing(
      harness,
      "Every Agent of this Bot reads this shared memory",
    ),
  )
  assert_false(harness.has_text("View and edit"))
  assert_false(harness.has_text("Recent outputs"))
  let zh = work_test_harness(update(scene, SetLanguage(Chinese)))
  assert_true(zh.has_text("记忆"))
  assert_true(zh.has_text("查看和编辑"))
  zh.tap_text("查看和编辑")
  assert_true(zh.has_text("保存记忆"))
  assert_true(zh.has_text("刷新"))
  assert_true(
    bot_memory_has_text_containing(zh, "每个 Agent 在会话开始时都会读取这份共享记忆"),
  )
}

///|
test "the Bot memory rail states loading, empty, error, legacy and overflow" {
  let bot = bot_memory_test_bot("bot_memory_loading", "Ada")
  let loading = update(
    update(Model::new(), BotsLoaded([bot])),
    OpenBotDetail("bot_memory_loading"),
  )
  let loading_harness = work_test_harness(loading)
  assert_true(loading_harness.has_text("Memory"))
  assert_true(loading_harness.has_text("Loading shared memory..."))
  assert_false(loading_harness.has_text("晨报只列有变化的 5 家"))
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let empty = update(
    scene,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, "# Shared memory\n\n", "fnv-empty"),
    ),
  )
  let empty_harness = work_test_harness(empty)
  assert_true(empty_harness.has_text("Memory"))
  assert_true(empty_harness.has_text("No shared memory yet."))
  assert_false(empty_harness.has_text("晨报只列有变化的 5 家"))
  let failed = update(
    scene,
    BotMemoryReadError(research.id, "bot.memory.read: host is offline"),
  )
  let failed_harness = work_test_harness(failed)
  assert_true(failed_harness.has_text("Memory"))
  assert_true(failed_harness.has_text("bot.memory.read: host is offline"))
  assert_false(failed_harness.has_text("晨报只列有变化的 5 家"))
  let overflow = update(
    scene,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(
        research.id,
        "# Notes\n- one\n- two\n- three\n- four\n- five\n",
        "fnv-five",
      ),
    ),
  )
  let overflow_harness = work_test_harness(overflow)
  assert_true(overflow_harness.has_text("one"))
  assert_true(overflow_harness.has_text("two"))
  assert_true(overflow_harness.has_text("three"))
  assert_true(overflow_harness.has_text("+2 more"))
  assert_false(overflow_harness.has_text("four"))
  assert_false(overflow_harness.has_text("five"))
  // A legacy fallback identity has no host projection, so it says so instead
  // of pretending the host is still loading.
  let legacy = update(work_test_scene(), SelectPage(BotDetail))
  let legacy_model = {
    ..legacy,
    bots: [],
    selected_bot: "",
    bot_memory: BotMemoryState::new(),
  }
  let legacy_harness = work_test_harness(legacy_model)
  assert_true(legacy_harness.has_text("This legacy Bot has no shared memory."))
  assert_false(legacy_harness.has_text("Loading shared memory..."))
}

///|
test "the Memory tab states loading, read failure and legacy honestly" {
  let bot = bot_memory_test_bot("bot_memory_tab_states", "Ada")
  let loading = update(
    update(update(Model::new(), BotsLoaded([bot])), OpenBotDetail(bot.id)),
    SelectBotTab(BotMemory),
  )
  let loading_harness = work_test_harness(loading)
  assert_true(loading_harness.has_text("Memory"))
  assert_true(
    loading_harness.has_text("Loading shared memory from the host..."),
  )
  assert_true(loading_harness.has_text("Save memory"))
  assert_false(loading_harness.has_text("Unsaved changes"))
  let failed = update(loading, BotMemoryReadError(bot.id, "host offline"))
  let failed_harness = work_test_harness(failed)
  assert_true(failed_harness.has_text("host offline"))
  assert_false(
    failed_harness.has_text("Loading shared memory from the host..."),
  )
  let legacy = {
    ..update(work_test_scene(), SelectPage(BotDetail)),
    bots: [],
    selected_bot: "",
    bot_memory: BotMemoryState::new(),
  }
  let legacy_harness = work_test_harness(update(legacy, SelectBotTab(BotMemory)))
  assert_true(
    legacy_harness.has_text(
      "Shared memory belongs to Bots projected by this host. This legacy identity has no memory file.",
    ),
  )
  assert_false(legacy_harness.has_text("Save memory"))
  assert_false(legacy_harness.has_text("Refresh"))
}

///|
test "opening a Bot reads its memory and stale answers never paint under another Bot" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let (_, opening) = update_full(scene, OpenBotDetail(research.id))
  let mut asked_home = false
  for command in opening {
    match command {
      BotMemoryRead(bot_id) => asked_home = bot_id == research.id
      _ => ()
    }
  }
  assert_true(asked_home)
  let writer = bot_by_id(scene.bots, "bot_scene_writer").unwrap()
  let (writer_state, writer_commands) = update_full(
    scene,
    OpenBotDetail(writer.id),
  )
  assert_eq(writer_state.selected_bot, writer.id)
  assert_eq(writer_state.bot_memory.bot_id, writer.id)
  assert_false(writer_state.bot_memory.loaded)
  assert_eq(writer_state.bot_memory.content, "")
  assert_eq(writer_state.bot_memory.draft, "")
  let mut asked_writer = false
  for command in writer_commands {
    match command {
      BotMemoryRead(bot_id) => asked_writer = bot_id == writer.id
      _ => ()
    }
  }
  assert_true(asked_writer)
  // A late answer for the Bot the owner left must not paint under the new one.
  let stale = update(
    writer_state,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, "- research fact\n", "fnv-r"),
    ),
  )
  assert_eq(stale.bot_memory.bot_id, writer.id)
  assert_false(stale.bot_memory.loaded)
  assert_eq(stale.bot_memory.content, "")
  let stale_error = update(
    writer_state,
    BotMemoryReadError(research.id, "old failure"),
  )
  assert_eq(stale_error.bot_memory.error, "")
  assert_false(stale_error.bot_memory.loaded)
  // The answer for the current Bot settles its editor.
  let settled = update(
    writer_state,
    BotMemoryLoaded(
      writer.id,
      bot_memory_read_result(writer.id, "- writer fact\n", "fnv-w"),
    ),
  )
  assert_true(settled.bot_memory.loaded)
  assert_eq(settled.bot_memory.content, "- writer fact\n")
  assert_eq(settled.bot_memory.draft, "- writer fact\n")
  assert_eq(settled.bot_memory.digest, "fnv-w")
  assert_eq(settled.bot_memory.notice, "")
  assert_eq(settled.bot_memory.error, "")
  // Saving or failing for the Bot the owner left is ignored as well.
  let dirty = update(settled, BotMemoryDraft("- writer fact\n- newer\n"))
  let stale_saved = update(
    dirty,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(research.id, "- research\n", "fnv-r2"),
    ),
  )
  assert_eq(stale_saved.bot_memory.draft, "- writer fact\n- newer\n")
  let stale_write_error = update(
    dirty,
    BotMemoryWriteError(research.id, "old write failure"),
  )
  assert_eq(stale_write_error.bot_memory.draft, "- writer fact\n- newer\n")
  assert_eq(stale_write_error.bot_memory.notice, "Unsaved changes")
}

///|
test "a clean refresh adopts host memory while a dirty draft is kept with a warning" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let baseline = scene.bot_memory
  assert_true(baseline.loaded)
  assert_eq(baseline.draft, baseline.content)
  // No unsaved edits: a background refresh loads the newer host version.
  let clean = update(
    scene,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, "# Memory v2\n- new fact\n", "fnv-v2"),
    ),
  )
  assert_eq(clean.bot_memory.content, "# Memory v2\n- new fact\n")
  assert_eq(clean.bot_memory.draft, "# Memory v2\n- new fact\n")
  assert_eq(clean.bot_memory.digest, "fnv-v2")
  assert_eq(clean.bot_memory.notice, "")
  assert_false(clean.bot_memory.notice_warning)
  // Dirty draft: the owner keeps their text, but the base stays the old host
  // version so Save refuses rather than overwriting unseen memory.
  let edited = update(scene, BotMemoryDraft(baseline.content + "- mine\n"))
  assert_eq(edited.bot_memory.draft, baseline.content + "- mine\n")
  assert_eq(edited.bot_memory.notice, "Unsaved changes")
  assert_false(edited.bot_memory.notice_warning)
  let refreshed = update(
    edited,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, "# Memory v2\n- new fact\n", "fnv-v2"),
    ),
  )
  assert_eq(refreshed.bot_memory.content, baseline.content)
  assert_eq(refreshed.bot_memory.digest, baseline.digest)
  assert_eq(refreshed.bot_memory.draft, baseline.content + "- mine\n")
  assert_true(refreshed.bot_memory.loaded)
  assert_eq(refreshed.bot_memory.error, "")
  assert_eq(
    refreshed.bot_memory.notice,
    "Memory changed on the host. Refresh to load it; your draft was kept.",
  )
  assert_true(refreshed.bot_memory.notice_warning)
  // Another edit keeps the stale warning instead of hiding it behind a dull
  // "Unsaved changes" note.
  let edited_again = update(refreshed, BotMemoryDraft(refreshed.bot_memory.draft + "- more\n"))
  assert_eq(
    edited_again.bot_memory.notice,
    "Memory changed on the host. Refresh to load it; your draft was kept.",
  )
  assert_true(edited_again.bot_memory.notice_warning)
  // Reverting the draft to the loaded base clears the dirty notice.
  let reverted = update(edited_again, BotMemoryDraft(baseline.content))
  assert_eq(reverted.bot_memory.notice, "")
  assert_false(reverted.bot_memory.notice_warning)
  // The same answer for the loaded base is not treated as a conflict.
  let same = update(
    edited,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, baseline.content, baseline.digest),
    ),
  )
  assert_eq(same.bot_memory.draft, baseline.content + "- mine\n")
  assert_eq(same.bot_memory.notice, "Unsaved changes")
  assert_false(same.bot_memory.notice_warning)
}

///|
test "explicit Refresh discards the draft and reloads from the host" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let dirty = update(scene, BotMemoryDraft("- unsaved\n"))
  let (refreshing, commands) = update_full(dirty, BotMemoryRefresh)
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotMemoryRead(bot_id) => assert_eq(bot_id, research.id)
    _ => fail("expected BotMemoryRead on Refresh")
  }
  assert_false(refreshing.bot_memory.loaded)
  assert_eq(refreshing.bot_memory.bot_id, research.id)
  assert_eq(refreshing.bot_memory.draft, "")
  assert_eq(refreshing.bot_memory.content, "")
  assert_eq(refreshing.bot_memory.digest, "")
  assert_eq(refreshing.bot_memory.notice, "")
  let reloaded = update(
    refreshing,
    BotMemoryLoaded(
      research.id,
      bot_memory_read_result(research.id, "- fresh from host\n", "fnv-fresh"),
    ),
  )
  assert_true(reloaded.bot_memory.loaded)
  assert_eq(reloaded.bot_memory.content, "- fresh from host\n")
  assert_eq(reloaded.bot_memory.draft, "- fresh from host\n")
  assert_eq(reloaded.bot_memory.digest, "fnv-fresh")
  // Refresh is ignored while a save is in flight.
  let (saving, _) = update_full(scene, BotMemorySave)
  assert_true(saving.bot_memory.saving)
  let (blocked, none) = update_full(saving, BotMemoryRefresh)
  assert_eq(none.length(), 0)
  assert_true(blocked.bot_memory.saving)
  assert_eq(blocked.bot_memory.bot_id, saving.bot_memory.bot_id)
}

///|
test "saving sends the loaded digest and settles on the host's redacted content" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let baseline = scene.bot_memory
  let draft = "- keeps pricing decisions\n- sk-1234567890\n"
  let edited = update(scene, BotMemoryDraft(draft))
  assert_eq(edited.bot_memory.digest, baseline.digest)
  let (saving, commands) = update_full(edited, BotMemorySave)
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotMemoryWrite(bot_id, content, base_digest) => {
      assert_eq(bot_id, research.id)
      assert_eq(content, draft)
      assert_eq(base_digest, baseline.digest)
    }
    _ => fail("expected BotMemoryWrite on Save")
  }
  assert_true(saving.bot_memory.saving)
  assert_eq(saving.bot_memory.saving_draft, draft)
  assert_eq(saving.bot_memory.notice, "Saving…")
  assert_false(saving.bot_memory.notice_warning)
  // Saving twice while the request is in flight is a no-op.
  let (again, none) = update_full(saving, BotMemorySave)
  assert_true(again.bot_memory.saving)
  assert_eq(none.length(), 0)
  let redacted = "- keeps pricing decisions\n- [REDACTED]\n"
  let saved = update(
    saving,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(
        research.id,
        redacted,
        "fnv-after-redact",
        artifact_id="art_mem_1",
        redacted=true,
      ),
    ),
  )
  assert_false(saved.bot_memory.saving)
  assert_eq(saved.bot_memory.saving_draft, "")
  assert_eq(saved.bot_memory.content, redacted)
  assert_eq(saved.bot_memory.draft, redacted)
  assert_eq(saved.bot_memory.digest, "fnv-after-redact")
  assert_eq(saved.bot_memory.notice, "Saved. Secret-shaped text was redacted.")
  assert_true(saved.bot_memory.notice_warning)
  // An identical save is a plain, quiet success.
  let (no_op_saving, _) = update_full(saved, BotMemorySave)
  assert_eq(no_op_saving.bot_memory.saving_draft, redacted)
  let no_op_saved = update(
    no_op_saving,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(
        research.id,
        redacted,
        "fnv-after-redact",
        artifact_id="",
      ),
    ),
  )
  assert_eq(no_op_saved.bot_memory.notice, "Saved.")
  assert_false(no_op_saved.bot_memory.notice_warning)
  assert_eq(no_op_saved.bot_memory.draft, redacted)
  // The Chinese notice keeps the same meaning.
  let zh_scene = update(scene, SetLanguage(Chinese))
  let zh_dirty = update(zh_scene, BotMemoryDraft(draft))
  let (zh_saving, _) = update_full(zh_dirty, BotMemorySave)
  let zh_saved = update(
    zh_saving,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(
        research.id,
        redacted,
        "fnv-zh",
        artifact_id="art_mem_2",
        redacted=true,
      ),
    ),
  )
  assert_eq(zh_saved.bot_memory.notice, "已保存。疑似密钥的内容已脱敏。")
}

///|
test "edits typed during a save survive the answer and keep a newer draft dirty" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let first = "- first submitted draft\n"
  let newer = "- first submitted draft\n- typed while saving\n"
  let saving = update(update(scene, BotMemoryDraft(first)), BotMemorySave)
  assert_true(saving.bot_memory.saving)
  let during = update(saving, BotMemoryDraft(newer))
  assert_true(during.bot_memory.saving)
  assert_eq(during.bot_memory.saving_draft, first)
  assert_eq(during.bot_memory.draft, newer)
  let saved = update(
    during,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(research.id, first, "fnv-first-saved"),
    ),
  )
  assert_false(saved.bot_memory.saving)
  assert_eq(saved.bot_memory.content, first)
  assert_eq(saved.bot_memory.digest, "fnv-first-saved")
  assert_eq(saved.bot_memory.draft, newer)
  assert_eq(
    saved.bot_memory.notice,
    "Saved the previous draft. Newer edits still need saving.",
  )
  assert_true(saved.bot_memory.notice_warning)
  // The next save bases on the version just saved, not the original base.
  let (second, commands) = update_full(saved, BotMemorySave)
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotMemoryWrite(bot_id, content, base_digest) => {
      assert_eq(bot_id, research.id)
      assert_eq(content, newer)
      assert_eq(base_digest, "fnv-first-saved")
    }
    _ => fail("expected BotMemoryWrite for the newer draft")
  }
  let second_saved = update(
    second,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(research.id, newer, "fnv-second-saved"),
    ),
  )
  assert_eq(second_saved.bot_memory.content, newer)
  assert_eq(second_saved.bot_memory.draft, newer)
  assert_eq(second_saved.bot_memory.digest, "fnv-second-saved")
  assert_eq(second_saved.bot_memory.notice, "Saved.")
  assert_false(second_saved.bot_memory.notice_warning)
  // Redacted plus newer edits keeps both facts in the notice.
  let saving2 = update(update(scene, BotMemoryDraft(first)), BotMemorySave)
  let during2 = update(saving2, BotMemoryDraft(newer))
  let saved2 = update(
    during2,
    BotMemorySaved(
      research.id,
      bot_memory_write_result(
        research.id,
        "- [REDACTED]\n",
        "fnv-redacted-newer",
        redacted=true,
      ),
    ),
  )
  assert_eq(
    saved2.bot_memory.notice,
    "Saved the previous draft, with secret-shaped text redacted. Newer edits still need saving.",
  )
  assert_true(saved2.bot_memory.notice_warning)
  assert_eq(saved2.bot_memory.draft, newer)
  assert_eq(saved2.bot_memory.content, "- [REDACTED]\n")
}

///|
test "a refused save reports conflict and other write errors without losing the draft" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let draft = "- locally edited fact\n"
  let saving = update(update(scene, BotMemoryDraft(draft)), BotMemorySave)
  let conflict = update(
    saving,
    BotMemoryWriteError(
      research.id,
      "bot.memory.write: bot memory changed; pass the current base_digest",
    ),
  )
  assert_false(conflict.bot_memory.saving)
  assert_eq(conflict.bot_memory.saving_draft, "")
  assert_eq(conflict.bot_memory.draft, draft)
  assert_eq(conflict.bot_memory.content, scene.bot_memory.content)
  assert_eq(conflict.bot_memory.digest, scene.bot_memory.digest)
  assert_eq(
    conflict.bot_memory.notice,
    "Another window saved newer memory. Refresh to load it before saving again.",
  )
  assert_true(conflict.bot_memory.notice_warning)
  // A conflict notice survives another edit, so Save does not offer a false
  // calm "Unsaved changes" message.
  let edited_again = update(conflict, BotMemoryDraft(draft + "- another edit\n"))
  assert_eq(
    edited_again.bot_memory.notice,
    "Another window saved newer memory. Refresh to load it before saving again.",
  )
  assert_true(edited_again.bot_memory.notice_warning)
  // Other failures stay as returned, marked as a warning, draft intact.
  let (other_saving, _) = update_full(edited_again, BotMemorySave)
  let other_failed = update(
    other_saving,
    BotMemoryWriteError(
      research.id,
      "bot.memory.write: content exceeds the 262144-byte limit",
    ),
  )
  assert_eq(
    other_failed.bot_memory.notice,
    "bot.memory.write: content exceeds the 262144-byte limit",
  )
  assert_true(other_failed.bot_memory.notice_warning)
  assert_eq(other_failed.bot_memory.draft, draft + "- another edit\n")
  assert_false(other_failed.bot_memory.saving)
}

///|
test "the Memory tab paints a read error beside an already loaded editor" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let failed = update(
    update(scene, SelectBotTab(BotMemory)),
    BotMemoryReadError(research.id, "bot.memory.read: host is offline"),
  )
  let harness = work_test_harness(failed)
  assert_true(harness.has_text("Save memory"))
  assert_true(harness.has_text("bot.memory.read: host is offline"))
  assert_true(
    bot_memory_has_text_containing(
      harness,
      "Every Agent of this Bot reads this shared memory",
    ),
  )
  assert_eq(failed.bot_memory.content, scene.bot_memory.content)
  assert_eq(failed.bot_memory.digest, scene.bot_memory.digest)
  assert_eq(failed.bot_memory.draft, scene.bot_memory.content)
}

///|
test "Bot memory write events refresh the open rail or Memory tab scoped to the Bot" {
  let scene = work_test_scene()
  let research = active_bot_identity(scene)
  let (_, home_commands) = update_full(
    scene,
    EventArrived("bot.memory.write.committed", 4L),
  )
  let mut asked_home = false
  for command in home_commands {
    match command {
      BotMemoryRead(bot_id) => asked_home = bot_id == research.id
      _ => ()
    }
  }
  assert_true(asked_home)
  let memory_tab = update(scene, SelectBotTab(BotMemory))
  let (_, tab_commands) = update_full(
    memory_tab,
    EventArrived("bot.memory.write.committed", 5L),
  )
  let mut asked_tab = false
  for command in tab_commands {
    match command {
      BotMemoryRead(bot_id) => asked_tab = bot_id == research.id
      _ => ()
    }
  }
  assert_true(asked_tab)
  // A write from another Bot refreshes the selected Bot's projection, whose
  // answer is then discarded by the current-Bot guard if it is not selected.
  let (_, writer_commands) = update_full(
    memory_tab,
    EventArrived("bot.memory.write.committed", 6L),
  )
  assert_eq(writer_commands.length(), 3)
  // Another tab does not wake the memory read.
  let agents = update(scene, SelectBotTab(BotAgents))
  let (_, agents_commands) = update_full(
    agents,
    EventArrived("bot.memory.write.committed", 7L),
  )
  let mut asked_agents = false
  for command in agents_commands {
    match command {
      BotMemoryRead(_) => asked_agents = true
      _ => ()
    }
  }
  assert_false(asked_agents)
  assert_eq(agents_commands.length(), 2)
}

///|
test "saving a legacy Bot emits no write command" {
  let legacy = {
    ..update(work_test_scene(), SelectPage(BotDetail)),
    bots: [],
    selected_bot: "",
    bot_memory: BotMemoryState::new(),
  }
  let (legacy_state, commands) = update_full(legacy, BotMemorySave)
  assert_eq(commands.length(), 0)
  assert_false(legacy_state.bot_memory.saving)
  let (legacy_refresh_state, refresh_commands) = update_full(
    legacy_state,
    BotMemoryRefresh,
  )
  assert_eq(refresh_commands.length(), 0)
  assert_false(legacy_refresh_state.bot_memory.loaded)
}

///|
test "memory notices and commands carry bilingual labels" {
  let scene = work_test_scene()
  let zh = update(scene, SetLanguage(Chinese))
  let research = active_bot_identity(zh)
  let dirty = update(zh, BotMemoryDraft("- 新改动\n"))
  assert_eq(dirty.bot_memory.notice, "未保存的改动")
  let (saving, _) = update_full(dirty, BotMemorySave)
  assert_eq(saving.bot_memory.notice, "正在保存…")
  let conflict = update(
    saving,
    BotMemoryWriteError(research.id, "bot.memory.write: memory changed"),
  )
  assert_eq(
    conflict.bot_memory.notice,
    "其他窗口已保存更新的记忆。刷新载入后再保存。",
  )
  assert_eq(
    machine_notice(BotMemoryRead(research.id), ""),
    "memory loaded: " + research.id,
  )
  assert_eq(
    machine_notice(BotMemoryWrite(research.id, "- 新改动\n", "d"), ""),
    "memory saved: " + research.id,
  )
}

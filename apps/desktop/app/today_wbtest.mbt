///|
/// 今日 (`today_view.mbt`, slice W3): the startup page, its cross-Bot feed and
/// its rail. The demo work of `MONEXUS_SCENE_WORK=demo` is the fixture, so the
/// tests and the screenshots read the same rows.

///|
test "an unconfigured window opens on 今日" {
  @env.unset_env_var("MONEXUS_ROUTE")
  @env.unset_env_var("MONEXUS_SCENE_PAGE")
  defer @env.unset_env_var("MONEXUS_ROUTE")
  defer @env.unset_env_var("MONEXUS_SCENE_PAGE")
  assert_true(Model::new().page == Today)
}

///|
test "今日 refreshes the projections its feed reads" {
  let (model, commands) = update_full(Model::new(), SelectPage(Today))
  assert_true(model.page == Today)
  assert_eq(commands.length(), 4)
  match commands[0] {
    DecisionList("") => ()
    _ => fail("expected the Decision list")
  }
  match commands[1] {
    BotList => ()
    _ => fail("expected the Bot list")
  }
  match commands[2] {
    ChatList("", "") => ()
    _ => fail("expected the Chat list")
  }
  match commands[3] {
    TaskRefresh(_) => ()
    _ => fail("expected the Task refresh")
  }
  let (_, refreshed) = update_full(model, TodayRefresh)
  assert_eq(refreshed.length(), 4)
}

///|
test "今日 lists every Bot's work and names the Bot on each row" {
  let model = update(work_test_scene(), SelectPage(Today))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Today"))
  assert_true(harness.has_text("Needs you 3 · Running 3 · 2 Bots"))
  assert_true(harness.has_text("Every Bot's work, newest first."))
  assert_true(harness.has_text("Open three paid pricing pages"))
  assert_true(harness.has_text("Allow"))
  assert_true(harness.has_text("Competitor morning brief"))
  // The rail tells each Bot's state from the same feed, Tasks included:
  // Research waits on three things, Writer has a live Chat and a running Task.
  assert_true(harness.has_text("Needs you 3"))
  assert_true(harness.has_text("Running 2"))
  // A work row opens its Chat.
  harness.tap_text("Competitor price comparison")
  assert_true(harness.has_text("Work thread"))
}

///|
test "今日 is reachable from the sidebar on any page" {
  let model = update(Model::new(), SelectPage(Settings))
  let harness = work_test_harness(model)
  harness.tap_text("Today")
  assert_true(harness.has_text("Every Bot's work, newest first."))
}

///|
test "an empty 今日 page tells the truth and offers the way in" {
  let model = update(Model::new(), SelectPage(Today))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("No Bots yet. Create one to start."))
  assert_true(harness.has_text("No Bot yet."))
  assert_true(harness.has_text("Nothing is waiting for you."))
  assert_true(harness.has_text("Nothing is running."))
  assert_false(harness.has_text("1 Bot"))
  // No date is painted: the window has no local clock.
  assert_false(harness.has_text("December"))
  harness.tap_text("New Bot")
  assert_true(harness.has_text("Step 1 of 3"))
}

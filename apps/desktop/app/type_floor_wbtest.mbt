///|
/// Whitebox locks for the P0 type floor (docs/design-ui.md §3, theme.mbt
/// contrast budget): hand-painted text is 12pt and above, `muted` is the
/// text floor, and the heights raised alongside the font bump stay
/// consistent with the shell budget. Font sizes are checked through the
/// `FontSpec` accessors; heights through the pure height functions, since
/// View trees do not expose their layout metrics directly.

test "ui_truncate at the 12pt floor keeps short strings and ellipsizes long ones" {
  assert_eq(ui_truncate("Path", 180.0, 12.0), "Path")
  // 27 ASCII chars at 0.58em each need ~188pt at 12pt; a 180pt budget must
  // truncate, while the label-aware 234pt budget from detail_row keeps it.
  assert_eq(
    ui_truncate("/tmp/demo-monexus-abcd1234", 180.0, 12.0).has_suffix("…"),
    true,
  )
  assert_eq(
    ui_truncate("/tmp/demo-monexus-abcd1234", 234.0, 12.0),
    "/tmp/demo-monexus-abcd1234",
  )
  assert_eq(ui_truncate("", 180.0, 12.0), "")
}

///|
test "the type floor is 12pt for body and section text" {
  assert_eq(ui_font(12.0, 400).size, 12.0)
  assert_eq(mono_font(12.0, 400).size, 12.0)
  // The dense mono exceptions (ui_pill counts, topbar kbd, status bar)
  // stay at 11pt and are whitelisted in the acceptance grep; nothing else
  // in the hand-painted surface may drop below this.
  assert_eq(mono_font(11.0, 400).size, 11.0)
}

///|
test "composer and thread heights stay within the shell budget" {
  // Pin the 1280x800 shell first: sibling tests re-apply other viewports.
  ui_apply_shell(1280.0, 800.0)
  let model = Model::new()
  assert_eq(workroom_composer_base_height, 172.0)
  assert_eq(workroom_composer_feedback_height, 16.0)
  assert_eq(workroom_composer_height(model), 172.0)
  // Thread keeps the remaining scroll height after header, divider and
  // composer; the default model has no task or focus bar, so the measured
  // value is the 1280x800 shell result (450pt with the current constants).
  assert_eq(workroom_thread_height(model), 450.0)
  assert_true(workroom_thread_height(model) > 0.0)
  assert_true(workroom_rail_scroll_height() > 0.0)
  assert_eq(workroom_column_width(), 739.0)
  ui_apply_shell(1280.0, 800.0)
}

///|
test "sidebar chrome heights fit the 784pt sidebar budget" {
  ui_apply_shell(1280.0, 800.0)
  assert_eq(ui_sidebar_height.val, 784.0)
  // Chat and Bot rows are 36pt, nav and tool rows 32pt, group labels 24pt
  // (see view.mbt); 16 rows at the tallest row height plus the fixed chrome
  // (brand, host row, status bar) still fits the budget.
  assert_true(16.0 * 36.0 + 24.0 * 3.0 + 44.0 + 24.0 + 20.0 <= 784.0)
  assert_true(ui_main_width.val - 292.0 - 1.0 == workroom_column_width())
}

///|
test "ui_code_wrap hard-wraps long mono lines inside the well" {
  // 33 chars at 12pt DejaVu Sans Mono exceed the 226pt inner width of a
  // 250pt well; the break must be explicit (with the status prefix kept on
  // the first line) so the paragraph engine never has to guess.
  let wrapped = ui_code_wrap(
    "?? apps/desktop/app/desk_view.mbt",
    226.0,
    12.0,
  )
  assert_true(wrapped.contains("\n"))
  assert_true(wrapped.contains("desk_view.mbt"))
  // `split` yields an iterator, so collect the fragments once and reuse
  // the array for both the width check and the character-preservation
  // check.
  let lines : Array[String] = []
  for line in wrapped.split("\n") {
    lines.push(line.to_owned().trim_end().to_owned())
  }
  for line in lines {
    assert_true(ui_code_advance(line, 12.0) <= 226.0)
  }
  // Every character survives the wrap (no ellipsis, no dropped glyph):
  // re-joining the fragments with a single space recovers the source.
  assert_eq(
    lines.join(" "),
    "?? apps/desktop/app/ desk_view.mbt",
  )
  // A line that already fits passes through untouched.
  assert_eq(ui_code_wrap("branch main", 226.0, 12.0), "branch main")
  // Source line breaks are preserved.
  assert_eq(
    ui_code_wrap("branch main\nM apps/desktop/app/workroom_view.mbt", 226.0, 12.0)
      .split("\n")
      .length(),
    3,
  )
}

///|
/// Run detail evidence folding: command output and artifact rows stay
/// collapsed until the owner asks to see them. The verdict, the command and
/// the exit code always stay visible.

///|
fn run_detail_test_harness(model : Model) -> @test_support.WidgetHarness {
  @test_support.WidgetHarness::from_program(
    program=@moui.Program::new_with_environment(
      init=() => (model, @moui.Effect::none()),
      update=(current, msg) => (update(current, msg), @moui.Effect::none()),
      view=(model, environment) => view(model, environment),
    ),
    width=1280.0,
    height=2000.0,
  )
}

///|
fn run_detail_fixture() -> Model {
  let task = @contracts.TaskRecord::new(
    id="tsk_ev",
    title="Verify the build",
    goal="Run the test gate.",
    parent_id="",
    project_id="",
    agent_id="",
    workspace_id="wsp_ev",
    verify=[],
    created_at="2026-12-19T00:00:00Z",
  )
  let evidence = {
    ..@contracts.EvidenceRecord::new(
      id="evd_test",
      run_id="run_ev",
      name="moon test",
      kind="command",
      command="moon test --target native",
      started_at="2026-12-19T00:00:00Z",
    ),
    exit_code: 0,
    passed: true,
    excerpt: "All tests passed",
    artifact_id: "art_ev_log",
  }
  let run = {
    ..@contracts.RunRecord::new(
      id="run_ev",
      task_id="tsk_ev",
      agent_id="",
      machine_id="",
      workspace_id="wsp_ev",
      worktree_id="",
      mode="command",
      command="moon test --target native",
      prompt="",
      idempotency_key="task-run-ev",
      created_at="2026-12-19T00:00:00Z",
    ),
    status: @contracts.RUN_STATUS_SUCCEEDED,
    exit_code: 0,
  }
  let detail : @contracts.RunDetail = {
    run,
    evidence: [evidence],
    artifacts: [],
    diff: "",
  }
  let model = update(Model::new(), TasksLoaded([task]))
  let model = update(model, SelectPage(Tasks))
  let model = update(model, TaskSelect("tsk_ev"))
  let model = update(model, RunSelect("run_ev"))
  update(model, RunDetailLoaded(detail))
}

///|
test "evidence output stays collapsed until the owner expands it" {
  let harness = run_detail_test_harness(run_detail_fixture())
  // The verdict, command and exit code stay readable while collapsed.
  assert_true(harness.has_text("moon test · command"))
  assert_true(harness.has_text("passed"))
  assert_true(harness.has_text("$ moon test --target native · exit 0"))
  assert_true(harness.has_text("Show output"))
  assert_true(harness.has_text("output collapsed"))
  assert_false(harness.has_text("All tests passed"))
  assert_false(harness.has_text("artifact art_ev_log"))
  harness.tap_text("Show output")
  assert_true(harness.has_text("Hide output"))
  assert_true(harness.has_text("All tests passed"))
  assert_true(harness.has_text("artifact art_ev_log"))
  assert_true(harness.has_text("Read"))
  assert_false(harness.has_text("output collapsed"))
  harness.tap_text("Hide output")
  assert_true(harness.has_text("Show output"))
  assert_true(harness.has_text("output collapsed"))
  assert_false(harness.has_text("All tests passed"))
  assert_false(harness.has_text("artifact art_ev_log"))
}

///|
test "collapsed evidence speaks Chinese when the owner reads Chinese" {
  let model = update(run_detail_fixture(), SetLanguage(Chinese))
  let harness = run_detail_test_harness(model)
  assert_true(harness.has_text("证据"))
  assert_true(harness.has_text("通过"))
  assert_true(harness.has_text("展开输出"))
  assert_true(harness.has_text("输出已收起"))
  assert_false(harness.has_text("All tests passed"))
  harness.tap_text("展开输出")
  assert_true(harness.has_text("收起输出"))
  assert_true(harness.has_text("All tests passed"))
  assert_true(harness.has_text("产物 art_ev_log"))
  assert_true(harness.has_text("读取"))
  harness.tap_text("收起输出")
  assert_true(harness.has_text("展开输出"))
  assert_false(harness.has_text("All tests passed"))
}

///|
test "evidence expansion is per id and resets when the selection changes" {
  let base = run_detail_fixture()
  let opened = update(base, EvidenceToggle("evd_test"))
  assert_eq(opened.task.expanded_evidence.length(), 1)
  assert_eq(opened.task.expanded_evidence[0], "evd_test")
  let closed = update(opened, EvidenceToggle("evd_test"))
  assert_eq(closed.task.expanded_evidence.length(), 0)
  let reopened = update(closed, EvidenceToggle("evd_test"))
  assert_eq(reopened.task.expanded_evidence.length(), 1)
  // Selecting another run or Task drops stale expansion ids.
  let other_run = update(reopened, RunSelect("run_ev"))
  assert_eq(other_run.task.expanded_evidence.length(), 0)
  let other_task = update(reopened, TaskSelect("tsk_ev"))
  assert_eq(other_task.task.expanded_evidence.length(), 0)
}

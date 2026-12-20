///|
/// W4 (`docs/adr/0022-chat-task-mapping-human-acceptance.md`): 交活 from the
/// Chat composer, the Chat's tracked-Task bar, and the owner's answers on
/// both the bar and the Tasks detail. The demo work is the fixture.

///|
fn w4_chat_model() -> Model {
  update(work_test_scene(), SelectChat("cht_scene_compare"))
}

///|
test "交活 turns the draft into a tracked task and sends it" {
  let model = w4_chat_model()
  let model = update(
    model,
    AgentInputDraft("  Compare the three pricing pages\nand hand over.  "),
  )
  let (next, commands) = update_full(model, ComposerHandoff)
  // The draft leaves the composer; one command carries the handoff.
  assert_eq(next.agent.input, "")
  assert_eq(commands.length(), 1)
  match commands[0] {
    ChatHandoff(chat_id, title, text, recipient_bot_id) => {
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(title, "Compare the three pricing pages")
      assert_eq(text, "Compare the three pricing pages\nand hand over.")
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected a ChatHandoff")
  }
  assert_true(next.chat_notice.contains("Handing off"))
}

///|
test "交活 refuses a broken session or an empty draft" {
  // A failed Chat cannot carry a handoff.
  let failed = update(work_test_scene(), SelectChat("cht_scene_failed"))
  let failed = update(failed, AgentInputDraft("book the rooms"))
  let (_, failed_commands) = update_full(failed, ComposerHandoff)
  assert_eq(failed_commands.length(), 0)
  // A blank draft has nothing to hand off.
  let (_, blank_commands) = update_full(w4_chat_model(), ComposerHandoff)
  assert_eq(blank_commands.length(), 0)
}

///|
test "a review requires a reason for changes and reject" {
  let model = w4_chat_model()
  // 通过 needs no reason and goes straight out.
  let (_, accept) = update_full(
    model,
    TaskReviewSubmit(
      "tsk_scene_handoff",
      @contracts.TASK_REVIEW_ACCEPT,
    ),
  )
  assert_eq(accept.length(), 1)
  match accept[0] {
    TaskReviewRpc(task_id, outcome, note, chat_id, deliver, recipient_bot_id) => {
      assert_eq(task_id, "tsk_scene_handoff")
      assert_eq(outcome, @contracts.TASK_REVIEW_ACCEPT)
      assert_eq(note, "")
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(deliver, false)
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected a TaskReviewRpc")
  }
  // 要改 and 驳回 wait for the owner's reason.
  let (blank, blank_commands) = update_full(
    model,
    TaskReviewSubmit(
      "tsk_scene_handoff",
      @contracts.TASK_REVIEW_CHANGES,
    ),
  )
  assert_eq(blank_commands.length(), 0)
  assert_true(blank.task.message.contains("reason"))
  let (_, reject) = update_full(
    model,
    TaskReviewSubmit(
      "tsk_scene_handoff",
      @contracts.TASK_REVIEW_REJECT,
    ),
  )
  assert_eq(reject.length(), 0)
  // A reason on the live Chat is handed back to the Bot in the same turn.
  let noted = update(
    model,
    TaskReviewNote("tsk_scene_handoff", "  Tighten the table  "),
  )
  let (next, changes) = update_full(
    noted,
    TaskReviewSubmit(
      "tsk_scene_handoff",
      @contracts.TASK_REVIEW_CHANGES,
    ),
  )
  assert_eq(next.task.review_note, "")
  match changes[0] {
    TaskReviewRpc(_, outcome, note, chat_id, deliver, recipient_bot_id) => {
      assert_eq(outcome, @contracts.TASK_REVIEW_CHANGES)
      assert_eq(note, "Tighten the table")
      assert_eq(chat_id, "cht_scene_compare")
      assert_eq(deliver, true)
      assert_eq(recipient_bot_id, "")
    }
    _ => fail("expected a TaskReviewRpc")
  }
}

///|
test "a reason for a stopped Chat waits in the composer" {
  // The reviewed Chat is open but its session ended: the reason is not
  // sent, it is put in the composer for the owner to send when ready.
  let model = { ..w4_chat_model(), chat_session_state: "" }
  let noted = update(
    model,
    TaskReviewNote("tsk_scene_handoff", "Tighten the table"),
  )
  let (next, changes) = update_full(
    noted,
    TaskReviewSubmit(
      "tsk_scene_handoff",
      @contracts.TASK_REVIEW_CHANGES,
    ),
  )
  assert_eq(next.agent.input, "Tighten the table")
  match changes[0] {
    TaskReviewRpc(_, _, _, _, deliver, _) => assert_eq(deliver, false)
    _ => fail("expected a TaskReviewRpc")
  }
}

///|
test "a Task outside the review cannot be answered" {
  // A running Team Task has no human acceptance.
  let model = w4_chat_model()
  let (next, commands) = update_full(
    model,
    TaskReviewSubmit(
      "tsk_scene_login",
      @contracts.TASK_REVIEW_ACCEPT,
    ),
  )
  assert_eq(commands.length(), 0)
  assert_true(next.task.message.contains("not waiting"))
  // A Task that is not in the projection says so.
  let (missing, _) = update_full(
    model,
    TaskReviewSubmit("tsk_missing", @contracts.TASK_REVIEW_ACCEPT),
  )
  assert_true(missing.task.message.contains("not in the loaded projection"))
}

///|
test "the Chat bar names the tracked task and offers the reviews" {
  let harness = work_test_harness(w4_chat_model())
  assert_true(harness.has_text("Tracked"))
  assert_true(harness.has_text("Compare the three pricing pages"))
  assert_true(harness.has_text("Needs review"))
  assert_true(harness.has_text("Accept"))
  assert_true(harness.has_text("Ask changes"))
  assert_true(harness.has_text("Reject"))
}

///|
test "a chat Task's lifecycle steps follow its real status" {
  let base = match task_by_id(
    work_test_scene().task.tasks,
    "tsk_scene_handoff",
  ) {
    Some(record) => record
    None => fail("the scene needs its chat Task")
  }
  let waiting = task_lifecycle_steps(base)
  assert_eq(waiting.handoff, "done")
  assert_eq(waiting.working, "done")
  assert_eq(waiting.review, "now")
  let running = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_RUNNING,
  })
  assert_eq(running.handoff, "done")
  assert_eq(running.working, "now")
  assert_eq(running.review, "pending")
  let planned = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_PLANNED,
  })
  assert_eq(planned.working, "pending")
  assert_eq(planned.review, "pending")
  let accepted = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_SUCCEEDED,
    review: Some(
      @contracts.TaskReview::new(
        outcome=@contracts.TASK_REVIEW_ACCEPT,
        note="",
        by="owner",
        at="2026-12-12T10:50:00Z",
      ),
    ),
  })
  assert_eq(accepted.working, "done")
  assert_eq(accepted.review, "done")
  // A rejected handoff finished its work but failed review; a plain failed
  // Task stopped in the working step.
  let rejected = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_FAILED,
    review: Some(
      @contracts.TaskReview::new(
        outcome=@contracts.TASK_REVIEW_REJECT,
        note="Wrong source",
        by="owner",
        at="2026-12-12T10:50:00Z",
      ),
    ),
  })
  assert_eq(rejected.working, "done")
  assert_eq(rejected.review, "failed")
  let failed = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_FAILED,
  })
  assert_eq(failed.working, "failed")
  assert_eq(failed.review, "pending")
  let cancelled = task_lifecycle_steps({
    ..base,
    status: @contracts.TASK_STATUS_CANCELLED,
  })
  assert_eq(cancelled.working, "stopped")
  assert_eq(cancelled.review, "pending")
}

///|
test "the workroom header paints the linked Task's step strip" {
  let harness = work_test_harness(w4_chat_model())
  assert_true(harness.has_text("Handed off"))
  assert_true(harness.has_text("Working"))
  assert_true(harness.has_text("Review"))
  let zh = update(w4_chat_model(), SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("已交活"))
  assert_true(zh_harness.has_text("执行"))
  assert_true(zh_harness.has_text("验收"))
  // No linked Task means no strip: the header does not invent progress.
  let base = w4_chat_model()
  let no_task = { ..base, task: { ..base.task, tasks: [] } }
  let none = work_test_harness(no_task)
  assert_false(none.has_text("Handed off"))
  assert_false(none.has_text("Working"))
  assert_false(none.has_text("Review"))
}

///|
test "an accepted Chat Task shows its outcome without asking again" {
  let base = match task_by_id(
    work_test_scene().task.tasks,
    "tsk_scene_handoff",
  ) {
    Some(record) => record
    None => fail("the scene needs its chat Task")
  }
  let task = {
    ..base,
    status: @contracts.TASK_STATUS_SUCCEEDED,
    review: Some(
      @contracts.TaskReview::new(
        outcome=@contracts.TASK_REVIEW_ACCEPT,
        note="",
        by="owner",
        at="2026-12-12T10:50:00Z",
        message_id="msg_scene_reply",
      ),
    ),
  }
  let model = update(w4_chat_model(), TasksLoaded([task]))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Accepted"))
  assert_false(harness.has_text("Accept"))
}

///|
test "a chat Task row opens its Chat and its review bar" {
  let model = update(work_test_scene(), SelectPage(Today))
  let harness = work_test_harness(model)
  harness.tap_text("Compare the three pricing pages")
  assert_true(harness.has_text("Work thread"))
  assert_true(harness.has_text("Tracked"))
}

///|
test "the Tasks detail shows owner acceptance for a chat Task" {
  let model = update(work_test_scene(), SelectPage(Tasks))
  let model = update(model, TaskSelect("tsk_scene_handoff"))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Owner acceptance"))
  assert_true(harness.has_text("Needs review"))
  assert_true(harness.has_text("Accept"))
}

///|
test "a chat Task's summary is the Bot's reply, not a run tally" {
  let handoff = task_by_id(
    work_test_scene().task.tasks,
    "tsk_scene_handoff",
  ).unwrap()
  assert_eq(task_bot_summary(handoff), handoff.result_summary)
  assert_true(handoff.result_summary.contains("三家定价对比"))
  let plain = task_by_id(
    work_test_scene().task.tasks,
    "tsk_scene_snapshot",
  ).unwrap()
  assert_eq(task_bot_summary(plain), "")
  // An ordinary command Task stores a run tally in result_summary; it is not
  // Bot prose and must never be labelled as the Bot's own summary.
  assert_eq(
    task_bot_summary({ ..plain, result_summary: "1/1 runs succeeded" }),
    "",
  )
}

///|
test "the Tasks detail shows the Bot summary above owner acceptance" {
  let base = update(work_test_scene(), SelectPage(Tasks))
  let handoff = task_by_id(
    base.task.tasks,
    "tsk_scene_handoff",
  ).unwrap()
  let short = "The Bot compared three pricing pages and handed over the table."
  let tasks : Array[@contracts.TaskRecord] = []
  for task in base.task.tasks {
    if task.id == handoff.id {
      tasks.push({ ..task, result_summary: short })
    } else {
      tasks.push(task)
    }
  }
  let model = { ..base, task: { ..base.task, tasks } }
  let model = update(model, TaskSelect("tsk_scene_handoff"))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Bot summary"))
  assert_true(harness.has_text(short))
  assert_true(harness.has_text("Owner acceptance"))
  let zh = update(model, SetLanguage(Chinese))
  let zh_harness = work_test_harness(zh)
  assert_true(zh_harness.has_text("Bot 自述"))
  assert_true(zh_harness.has_text("人工验收"))
  assert_false(zh_harness.has_text("Bot summary"))
  // An ordinary command Task has no Bot summary or owner-acceptance block.
  let plain_model = update(work_test_scene(), SelectPage(Tasks))
  let plain_model = update(plain_model, TaskSelect("tsk_scene_snapshot"))
  let plain_harness = work_test_harness(plain_model)
  assert_false(plain_harness.has_text("Bot summary"))
  assert_false(plain_harness.has_text("Owner acceptance"))
}

///|
test "the Tasks detail renders a Markdown Bot summary without raw markers" {
  let model = update(work_test_scene(), SelectPage(Tasks))
  let model = update(model, TaskSelect("tsk_scene_handoff"))
  let harness = work_test_harness(model)
  assert_true(harness.has_text("Bot summary"))
  // The fixture reply is heading + table + prose; it renders as blocks.
  assert_true(harness.has_text("三家定价对比"))
  assert_true(harness.has_text("竞品"))
  assert_true(harness.has_text("团队版"))
  assert_true(harness.has_text("A"))
  assert_false(harness.has_text("# 三家定价对比"))
}

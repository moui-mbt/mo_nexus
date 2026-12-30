///|
/// 聊天 ↔ Task 映射与人工验收（ADR-0022），共用模型与视图。
///
/// A chat Task is the one durable record of a handoff: the owner sends work
/// with 交活, the Bot replies in the Chat, the host settles the Task into
/// `waiting_approval`, and the owner answers 通过 / 要改 / 驳回 here.

///|
fn task_by_id(
  tasks : Array[@contracts.TaskRecord],
  task_id : String,
) -> @contracts.TaskRecord? {
  for task in tasks {
    if task.id == task_id {
      return Some(task)
    }
  }
  None
}

///|
/// A chat Task the owner can still judge (ADR-0022 §3).
fn task_reviewable(task : @contracts.TaskRecord) -> Bool {
  task.accept_mode == @contracts.TASK_ACCEPT_MODE_HUMAN &&
  task.chat_id != "" &&
  (task.status == @contracts.TASK_STATUS_RUNNING ||
    task.status == @contracts.TASK_STATUS_WAITING_APPROVAL ||
    task.status == @contracts.TASK_STATUS_WAITING_OWNER)
}

///|
/// The Task a Chat speaks for: the newest reviewable one, else the newest
/// Task linked to that Chat. One Chat may hold several jobs over time; the
/// bar always shows the latest.
fn chat_linked_task(
  model : Model,
  chat_id : String,
) -> @contracts.TaskRecord? {
  if chat_id == "" {
    return None
  }
  let mut newest : @contracts.TaskRecord? = None
  let mut reviewable : @contracts.TaskRecord? = None
  for task in model.task.tasks {
    if task.chat_id != chat_id {
      continue
    }
    let newer = match newest {
      Some(current) => task.updated_at > current.updated_at
      None => true
    }
    if newer {
      newest = Some(task)
    }
    if task_reviewable(task) {
      let newer_reviewable = match reviewable {
        Some(current) => task.updated_at > current.updated_at
        None => true
      }
      if newer_reviewable {
        reviewable = Some(task)
      }
    }
  }
  match reviewable {
    Some(task) => Some(task)
    None => newest
  }
}

///|
/// The three steps the workroom header paints for a Chat's linked Task:
/// handed off, working, then review. Each value is `done`, `now`, `pending`,
/// `failed` or `stopped`, and the last two keep a terminal Task honest instead
/// of pretending review is still coming.
priv struct TaskLifecycleSteps {
  handoff : String
  working : String
  review : String
}

///|
fn task_lifecycle_steps(task : @contracts.TaskRecord) -> TaskLifecycleSteps {
  let rejected = match task.review {
    Some(review) => review.outcome == @contracts.TASK_REVIEW_REJECT
    None => false
  }
  match task.status {
    @contracts.TASK_STATUS_DRAFT |
    @contracts.TASK_STATUS_PLANNED |
    @contracts.TASK_STATUS_READY =>
      { handoff: "done", working: "pending", review: "pending" }
    @contracts.TASK_STATUS_RUNNING =>
      { handoff: "done", working: "now", review: "pending" }
    @contracts.TASK_STATUS_WAITING_APPROVAL |
    @contracts.TASK_STATUS_WAITING_OWNER =>
      { handoff: "done", working: "done", review: "now" }
    @contracts.TASK_STATUS_SUCCEEDED =>
      { handoff: "done", working: "done", review: "done" }
    @contracts.TASK_STATUS_FAILED =>
      if rejected {
        { handoff: "done", working: "done", review: "failed" }
      } else {
        { handoff: "done", working: "failed", review: "pending" }
      }
    @contracts.TASK_STATUS_BLOCKED | @contracts.TASK_STATUS_CANCELLED =>
      { handoff: "done", working: "stopped", review: "pending" }
    _ => { handoff: "done", working: "pending", review: "pending" }
  }
}

///|
fn task_review_text(lang : Lang, task : @contracts.TaskRecord) -> String {
  match task.status {
    @contracts.TASK_STATUS_RUNNING => tr(lang, "Running", "进行中")
    @contracts.TASK_STATUS_WAITING_APPROVAL =>
      tr(lang, "Needs review", "等你验收")
    @contracts.TASK_STATUS_WAITING_OWNER => tr(lang, "Needs you", "等你处理")
    @contracts.TASK_STATUS_BLOCKED => tr(lang, "Blocked", "受阻")
    @contracts.TASK_STATUS_SUCCEEDED =>
      tr(lang, "Accepted", "已通过")
    @contracts.TASK_STATUS_FAILED =>
      match task.review {
        Some(review) if review.outcome == @contracts.TASK_REVIEW_REJECT =>
          tr(lang, "Rejected", "已驳回")
        None | Some(_) => tr(lang, "Failed", "失败")
      }
    @contracts.TASK_STATUS_CANCELLED => tr(lang, "Cancelled", "已取消")
    _ => tr(lang, "Task", "任务")
  }
}

///|
/// Title of a handoff Task: the first line of what the owner sent.
fn handoff_task_title(lang : Lang, text : String) -> String {
  let first = match text.find("\n") {
    Some(index) => text[0:index].to_owned()
    None => text
  }
  let value = first.trim().to_owned()
  if value == "" {
    tr(lang, "Untitled task", "未命名任务")
  } else {
    value
  }
}

///|
/// Height of the Chat's Task bar, including its top rule. Zero when the Chat
/// has no linked Task.
fn chat_task_bar_height(model : Model) -> Double {
  match chat_linked_task(model, model.selected_chat) {
    Some(task) =>
      if task_reviewable(task) {
        81.0
      } else {
        35.0
      }
    None => 0.0
  }
}

///|
/// The row of review answers. Shared by the Chat bar and the Tasks detail.
fn task_review_actions(
  model : Model,
  task : @contracts.TaskRecord,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let actions : Array[@moui.View[Msg]] = [
    ui_primary(
      tr(lang, "Accept", "通过"),
      TaskReviewSubmit(task.id, @contracts.TASK_REVIEW_ACCEPT),
    ),
    ui_ghost_small(
      tr(lang, "Ask changes", "要改"),
      TaskReviewSubmit(task.id, @contracts.TASK_REVIEW_CHANGES),
    ),
    ui_danger_ghost(
      tr(lang, "Reject", "驳回"),
      TaskReviewSubmit(task.id, @contracts.TASK_REVIEW_REJECT),
    ),
  ]
  actions
}

///|
/// The reason field under the answers. `要改` and `驳回` require one; `通过`
/// may carry a short note.
fn task_review_note_field(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let note = if model.task.review_task == task.id {
    model.task.review_note
  } else {
    ""
  }
  @views.text_field(
    note,
    on_input=fn(value) { TaskReviewNote(task.id, value) },
    placeholder=tr(
      model.lang,
      "reason — required for changes or reject",
      "理由 —— 要改或驳回时必填",
    ),
    style=ui_field_style(),
    width~,
    height=28.0,
  )
}

///|
/// The Chat's Task bar: always names the tracked Task; asks the owner only
/// while the Task is reviewable.
fn chat_task_bar(model : Model, width : Double) -> @moui.View[Msg] {
  match chat_linked_task(model, model.selected_chat) {
    None =>
      @views.column([], spacing=0.0, align=@style.CrossAlign::Start).frame(
        width~,
        height=0.0,
      )
    Some(task) => chat_task_bar_view(model, task, width)
  }
}

///|
fn chat_task_bar_view(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let reviewable = task_reviewable(task)
  let inner = (width - 32.0).max(120.0)
  // The answers need about 430pt in English (three buttons, the tag and the
  // gaps); the desk entry adds one more small button. A Task with no answers
  // only reserves room for its tag and that entry.
  let reserve = if reviewable { 500.0 } else { 210.0 }
  let title_width = (inner - reserve).max(120.0)
  let header : Array[@moui.View[Msg]] = [
    @views.text(
      tr(model.lang, "Tracked", "已记录的活"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(12.0, 500))
    .foreground(ui_muted()),
    @views.text(
      ui_truncate(task.title, title_width, 12.0),
      width=title_width,
      align=@core.TextAlign::TextStart,
      wrap=false,
    )
    .font(ui_font(12.0, 600))
    .foreground(ui_text_color()),
    ui_tag_toned(
      task_review_text(model.lang, task),
      status_tone(task.status),
    ),
    // ADR-0023: open the Task's output beside the Chat.
    ui_ghost_small(tr(model.lang, "Output", "产出"), DeskOpen(task.id)),
    @views.spacer(weight=1.0),
  ]
  if reviewable {
    for action in task_review_actions(model, task) {
      header.push(action)
    }
  }
  let rows : Array[@moui.View[Msg]] = [
    @views.row(header, spacing=8.0, align=@style.CrossAlign::Center)
    .frame(width=inner),
  ]
  if reviewable {
    rows.push(
      @views.row(
        [task_review_note_field(model, task, inner - 8.0)],
        spacing=0.0,
        align=@style.CrossAlign::Center,
      ).frame(width=inner),
    )
  }
  let content = @views.column(rows, spacing=6.0, align=@style.CrossAlign::Start)
  @views.column(
    [
      ui_divider_soft(),
      @views.container(
        @views.padding_edges(content, top=8.0, right=16.0, bottom=8.0, left=16.0),
        width~,
        height=if reviewable { 80.0 } else { 34.0 },
        background=ui_surface_alt(),
        padding=0.0,
      ),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  )
}

///|
/// The Bot's own reply recorded as a chat Task's summary. Empty for ordinary
/// command Tasks, whose `result_summary` is a run tally, not Bot prose.
fn task_bot_summary(task : @contracts.TaskRecord) -> String {
  if task.accept_mode != @contracts.TASK_ACCEPT_MODE_HUMAN || task.chat_id == "" {
    return ""
  }
  task.result_summary.trim().to_owned()
}

///|
/// True when a Markdown table delimiter row only carries pipes, dashes,
/// colons and whitespace, e.g. `| --- | :---: |`.
fn summary_table_separator(line : String) -> Bool {
  let mut has_dash = false
  for ch in line.to_array() {
    if ch == '-' {
      has_dash = true
    } else if ch != '|' && ch != ':' && ch != ' ' && ch != '\t' {
      return false
    }
  }
  has_dash
}

///|
/// `| A | $12 |` becomes `A · $12` for a one-line footer preview.
fn summary_table_row(line : String) -> String {
  let cells : Array[String] = []
  for raw in line.split("|") {
    let cell = raw.trim().to_owned()
    if cell != "" {
      cells.push(cell)
    }
  }
  cells.join(" · ")
}

///|
/// Remove Markdown block prefixes (headings, quotes, bullets) from one line.
fn summary_prose_line(line : String) -> String {
  let mut value = line.trim().to_owned()
  let mut changed = true
  while changed {
    changed = false
    let chars = value.to_array()
    if chars.length() > 0 && (chars[0] == '#' || chars[0] == '>') {
      value = String::from_array(chars[1:]).trim_start().to_owned()
      changed = true
    } else if value.has_prefix("- ") || value.has_prefix("* ") ||
      value.has_prefix("+ ") {
      value = String::from_array(chars[2:]).trim_start().to_owned()
      changed = true
    }
  }
  value
    .replace_all(old="**", new="")
    .replace_all(old="__", new="")
    .replace_all(old="`", new="")
    .trim()
    .to_owned()
}

///|
/// A compact one-line preview of a Markdown Bot summary. Prose lines win over
/// a table's raw pipes; when the reply is only a table or only code, table
/// cells or flattened source keep the summary from disappearing.
fn bot_summary_preview(text : String) -> String {
  let prose : Array[String] = []
  let table : Array[String] = []
  let mut in_fence = false
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    if line == "" {
      continue
    }
    if line.has_prefix("```") {
      in_fence = !in_fence
      continue
    }
    if in_fence {
      continue
    }
    if summary_table_separator(line) {
      continue
    }
    if line.has_prefix("|") {
      let row = summary_table_row(line)
      if row != "" {
        table.push(row)
      }
      continue
    }
    let clean = summary_prose_line(line)
    if clean != "" {
      prose.push(clean)
    }
  }
  if !prose.is_empty() {
    prose.join(" ")
  } else if !table.is_empty() {
    table.join(" ")
  } else {
    text
      .replace_all(old="\r\n", new=" ")
      .replace_all(old="\r", new=" ")
      .replace_all(old="\n", new=" ")
      .trim()
      .to_owned()
  }
}

///|
/// The same acceptance block on the Tasks page, above the Runs section.
/// Shows the Bot's own summary before the owner answers when the host has
/// recorded one.
fn task_review_detail(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  let reviewable = task_reviewable(task)
  let rows : Array[@moui.View[Msg]] = []
  let summary = task_bot_summary(task)
  if summary != "" {
    rows.push(ui_section(tr(model.lang, "Bot summary", "Bot 自述")))
    // The Bot's reply is Markdown; render it as text blocks (headings, lists,
    // tables) instead of exposing raw markers in the acceptance block.
    rows.push(
      @richtext.markdown_viewer(
        source=summary,
        size=@core.Size::new(width=width, height=0.0),
        font=ui_font(12.0, 400),
        foreground=ui_text_color(),
        key=Some("task-bot-summary:" + task.id),
      ),
    )
  }
  rows.push(
    @views.row(
      [
        @views.text(
          tr(model.lang, "Owner acceptance", "人工验收"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 600))
        .foreground(ui_text_color()),
        ui_tag_toned(
          task_review_text(model.lang, task),
          status_tone(task.status),
        ),
        @views.spacer(weight=1.0),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width~),
  )
  match task.review {
    Some(review) =>
      rows.push(
        @views.text(
          tr(model.lang, "Last review: ", "最近评审：") +
          decision_option_label_in(review.outcome, review.outcome, model.lang) +
          (if review.note == "" { "" } else { " · " + review.note }),
          width~,
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
      )
    None => ()
  }
  if reviewable {
    rows.push(task_review_note_field(model, task, (width - 8.0).max(120.0)))
    rows.push(
      @views.row(
        task_review_actions(model, task),
        spacing=6.0,
        align=@style.CrossAlign::Center,
      ).frame(width~),
    )
  }
  @views.column(
    rows,
    spacing=7.0,
    align=@style.CrossAlign::Start,
  ).frame(width~)
}

///|
/// Route one review answer. Validation happens here so every surface (Chat
/// bar and Tasks detail) shares the same rules. `要改` hands the reason back
/// to the Bot when its Chat is open and live; otherwise it waits in the
/// composer for the owner to send.
fn task_review_submit(
  model : Model,
  task_id : String,
  outcome : String,
) -> (Model, Array[MachineCommand]) {
  let note = if model.task.review_task == task_id {
    model.task.review_note.trim().to_owned()
  } else {
    ""
  }
  match task_by_id(model.task.tasks, task_id) {
    None =>
      (
        {
          ..model,
          task: {
            ..model.task,
            message: tr(
              model.lang,
              "The Task is not in the loaded projection.",
              "任务不在已加载的投影中。",
            ),
          },
        },
        [],
      )
    Some(task) =>
      if !task_reviewable(task) {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "This Task is not waiting for a review.",
                "这件活当前不需要验收。",
              ),
            },
          },
          [],
        )
      } else if (outcome == @contracts.TASK_REVIEW_CHANGES ||
        outcome == @contracts.TASK_REVIEW_REJECT) &&
        note == "" {
        (
          {
            ..model,
            task: {
              ..model.task,
              message: tr(
                model.lang,
                "A change request or rejection needs a reason.",
                "要改或驳回需要写明理由。",
              ),
            },
          },
          [],
        )
      } else {
        let deliver = outcome == @contracts.TASK_REVIEW_CHANGES &&
          task.chat_id == model.selected_chat &&
          chat_session_active(model.chat_session_state)
        let recipient = if deliver && selected_chat_multi_active(model) {
          selected_chat_recipient_bot(model)
        } else {
          ""
        }
        let input = if outcome == @contracts.TASK_REVIEW_CHANGES &&
          task.chat_id == model.selected_chat &&
          !deliver {
          note
        } else {
          model.agent.input
        }
        (
          {
            ..model,
            agent: { ..model.agent, input },
            task: {
              ..model.task,
              review_note: "",
              review_task: "",
              message: tr(model.lang, "reviewing ", "正在评审 ") + task.title,
            },
          },
          [
            TaskReviewRpc(
              task_id,
              outcome,
              note,
              task.chat_id,
              deliver,
              recipient,
            ),
          ],
        )
      }
  }
}

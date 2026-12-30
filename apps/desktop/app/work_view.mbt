///|
/// Rows and sections of the work feed (`work_items.mbt`), shared by 今日 and
/// by each Bot's home. A row is one hairline-separated pair of lines — a title
/// and one muted line under it — with the state, or the answers, on the right.
/// Type stays at 12pt or above (`docs/design-ui.md`).

///|
/// Width of the rail beside a work column.
fn work_rail_width() -> Double {
  292.0
}

///|
/// Rows of 已关闭 shown before the rest is only counted.
let work_closed_shown : Int = 6

///|
/// Room kept free on the right of a row for two answers or a tag.
let work_trailing_max : Double = 190.0

///|
/// Status tag with an explicit tone.
fn work_tag(label : String, tone : @core.Color) -> @moui.View[Msg] {
  @views.container(
    @views.padding_xy(
      @views.text(label, align=@core.TextAlign::TextStart)
      .font(ui_font(12.0, 500))
      .foreground(tone),
      horizontal=8.0,
    ),
    height=20.0,
    background=clear_color(),
    corner_radius=4.0,
    border=Some(ui_edge(tone.multiply_alpha(0.5))),
    padding=0.0,
  )
}

///|
/// Inline answers for a 需要你 row: up to two options, refusals first and the
/// one that lets the work go on in ink. With more options, or none, the
/// owner opens the full Decision detail sheet over this surface, where every
/// option and the free-text answer are spelled out.
fn work_answer_views(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> Array[@moui.View[Msg]] {
  let views : Array[@moui.View[Msg]] = []
  let options = decision.options
  if options.is_empty() || options.length() > 2 {
    views.push(
      ui_ghost_small(
        tr(model.lang, "Review", "去处理"),
        InboxOpenDecision(decision.id),
      ),
    )
    return views
  }
  let allow : Array[@moui.View[Msg]] = []
  for option in options {
    let label = decision_option_label_in(
      option.option_id,
      option.name,
      model.lang,
    )
    let answer = WorkAnswer(decision.id, option.option_id)
    if work_option_allows(option.option_id) {
      allow.push(ui_primary(label, answer))
    } else {
      views.push(ui_ghost_small(label, answer))
    }
  }
  for view in allow {
    views.push(view)
  }
  views
}

///|
/// The line under a title: the Bot when the page lists several, then what
/// the row knows about the work.
fn work_row_detail(
  model : Model,
  item : WorkItem,
  show_bot : Bool,
) -> String {
  let name = if show_bot && item.bot_id != "" {
    work_bot_name(model, item.bot_id)
  } else {
    ""
  }
  // A Chat's detail already opens with its Agent's name
  // (`Research · planner`), which names the Bot; prefixing it again would
  // read `Research · Research`.
  if name != "" && item.detail != "" && !item.detail.has_prefix(name) {
    name + " · " + item.detail
  } else if name != "" && item.detail == "" {
    name
  } else {
    item.detail
  }
}

///|
/// Where a tap on an unbound Decision goes. A Team-scoped Decision opens its
/// Team cockpit on the tab that holds it: Plan approval on Plan, a Review or
/// other Team Decision on Work & Review. A Decision with no Team has no
/// cockpit, so its full detail sheet opens over the current surface.
fn work_unbound_decision_msg(item : WorkItem) -> Msg {
  match item.decision_kind {
    @contracts.DECISION_KIND_PLAN_APPROVAL =>
      TeamOpenNow(item.team_id, TeamPlan, false, item.plan_id)
    @contracts.DECISION_KIND_REVIEW =>
      TeamOpenNow(item.team_id, TeamWorkReview, true, item.plan_id)
    _ => TeamOpenNow(item.team_id, TeamWorkReview, false, item.plan_id)
  }
}

///|
/// Where a row tap goes: the Chat it comes from, the Team cockpit for an
/// unbound Team Decision, the full Decision detail sheet for an owner-level
/// Decision, or the Task page for a Task (`task_msg`).
fn work_open_msg(item : WorkItem, task_msg : Msg) -> Msg {
  if item.chat_id != "" {
    chat_boundary_msg(item.chat_id, item.agent_session_id)
  } else if item.kind == "decision" {
    if item.team_id != "" {
      work_unbound_decision_msg(item)
    } else {
      match item.decision {
        Some(record) => InboxOpenDecision(record.id)
        None => SelectPage(Inbox)
      }
    }
  } else {
    task_msg
  }
}

///|
/// One row. A tap opens the Chat the row comes from; an unbound Decision goes
/// to its Team cockpit or the Decision sheet; a Task goes where its page sends
/// it (`task_msg`).
fn work_row(
  model : Model,
  item : WorkItem,
  width : Double,
  show_bot : Bool,
  task_msg : Msg,
) -> @moui.View[Msg] {
  let hover_key = "work:" + item.id
  let trailing : Array[@moui.View[Msg]] = []
  match item.decision {
    Some(decision) =>
      for answer in work_answer_views(model, decision) {
        trailing.push(answer)
      }
    None =>
      if item.tag != "" {
        trailing.push(work_tag(item.tag, work_tone(item)))
      } else {
        ()
      }
  }
  let text_width = (width - work_trailing_max - 44.0).max(120.0)
  let detail = work_row_detail(model, item, show_bot)
  let lines : Array[@moui.View[Msg]] = [
    @views.text(
      ui_truncate(item.title, text_width, 13.0),
      width=text_width,
      align=@core.TextAlign::TextStart,
      wrap=false,
    )
    .font(ui_font(13.0, 600))
    .foreground(ui_text_color()),
  ]
  if detail != "" {
    lines.push(
      @views.text(
        ui_truncate(detail, text_width, 12.0),
        width=text_width,
        align=@core.TextAlign::TextStart,
        wrap=false,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  }
  // The dot sits on the title line. The row centres its children, so a
  // two-line block needs the dot's box padded until its centre lands on the
  // first line instead of between the two.
  let mark = @views.padding_edges(
    ui_dot(work_tone(item)),
    bottom=if detail != "" { 19.0 } else { 0.0 },
  )
  @views.container(
    @views.padding_edges(
      @views.row(
        [
          mark,
          @views.column(lines, spacing=3.0, align=@style.CrossAlign::Start),
          @views.spacer(weight=1.0),
          @views.row(trailing, spacing=6.0, align=@style.CrossAlign::Center),
        ],
        spacing=12.0,
        align=@style.CrossAlign::Center,
      ).frame(width=(width - 28.0).max(0.0)),
      top=0.0,
      right=12.0,
      bottom=0.0,
      left=16.0,
    ),
    height=56.0,
    background=if model.hover_row == hover_key {
      ui_hover()
    } else {
      clear_color()
    },
    padding=0.0,
  )
  .on_tap(work_open_msg(item, task_msg))
  .on_hover(fn(over) { HoverRow(hover_key, over) })
  .cursor(@core.CursorStyle::Icon(@core.CursorIcon::CursorPointer))
  .accessibility_label(item.title)
}

///|
/// `需要你 2` with a hairline under it.
fn work_section_header(
  lang : Lang,
  group : WorkGroup,
  count : Int,
  width : Double,
) -> @moui.View[Msg] {
  @views.column(
    [
      @views.padding_edges(
        @views.row(
          [
            @views.text(work_group_label(lang, group), align=@core.TextAlign::TextStart)
            .font(ui_font(12.0, 600))
            .foreground(ui_text_color()),
            @views.text(count.to_string(), align=@core.TextAlign::TextStart)
            .font(ui_font(12.0, 500))
            .foreground(ui_muted()),
          ],
          spacing=8.0,
          align=@style.CrossAlign::Center,
        ),
        top=8.0,
        right=16.0,
        bottom=6.0,
        left=16.0,
      ),
      ui_divider_soft(),
    ],
    spacing=0.0,
    align=@style.CrossAlign::Start,
  )
  .frame(width~)
}

///|
/// The lines of one group: its header, its rows, and a count of the rows of
/// 已关闭 that are not listed. An empty group is one quiet line.
fn work_section(
  model : Model,
  items : Array[WorkItem],
  group : WorkGroup,
  width : Double,
  show_bot : Bool,
  task_msg : Msg,
) -> Array[@moui.View[Msg]] {
  let rows = work_items_in_group(items, group)
  let limit = if group == Closed { work_closed_shown } else { rows.length() }
  let out : Array[@moui.View[Msg]] = [
    work_section_header(model.lang, group, rows.length(), width),
  ]
  if rows.is_empty() {
    out.push(
      @views.padding_edges(
        @views.text(
          work_group_empty(model.lang, group),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
        top=10.0,
        right=16.0,
        bottom=10.0,
        left=16.0,
      ),
    )
    return out
  }
  let mut index = 0
  while index < rows.length() && index < limit {
    out.push(work_row(model, rows[index], width, show_bot, task_msg))
    index = index + 1
  }
  let hidden = rows.length() - limit
  if hidden > 0 {
    out.push(
      @views.padding_edges(
        @views.text(
          tr(model.lang, "And ", "另有 ") +
          hidden.to_string() +
          tr(model.lang, " more", " 项"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 500))
        .foreground(ui_muted()),
        top=6.0,
        right=16.0,
        bottom=8.0,
        left=16.0,
      ),
    )
  }
  out
}

///|
/// The whole feed. 需要你 and 进行中 are always there, even at zero, so the
/// first look answers "what waits for me, what is running"; the other two
/// groups appear once they have something.
fn work_feed(
  model : Model,
  items : Array[WorkItem],
  width : Double,
  show_bot : Bool,
  task_msg : Msg,
) -> Array[@moui.View[Msg]] {
  let out : Array[@moui.View[Msg]] = []
  for group in [NeedsYou, Running] {
    for view in work_section(model, items, group, width, show_bot, task_msg) {
      out.push(view)
    }
  }
  for group in [Planned, Closed] {
    if work_items_count(items, group) > 0 {
      for view in work_section(model, items, group, width, show_bot, task_msg) {
        out.push(view)
      }
    }
  }
  out
}

///|
/// Label of a rail block or a context section: small, muted, with room above.
fn work_block_label(label : String) -> @moui.View[Msg] {
  @views.text(label, align=@core.TextAlign::TextStart)
  .font(ui_font(12.0, 600))
  .foreground(ui_muted())
}

///|
/// One quiet line of body text in the rail or under a section.
fn work_line(value : String, width : Double) -> @moui.View[Msg] {
  @views.text(value, width~, align=@core.TextAlign::TextStart, wrap=true)
  .font(ui_font(12.0, 400))
  .foreground(ui_muted())
}

///|
/// `label … value` row of the rail's 高级 block.
fn work_fact(label : String, value : String, width : Double) -> @moui.View[Msg] {
  // The value gets a fixed box: an id is wider than its character count
  // suggests, and must not push the rail past its edge.
  let value_width = (width * 0.58).max(80.0)
  @views.row(
    [
      @views.text(label, align=@core.TextAlign::TextStart)
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
      @views.spacer(weight=1.0),
      @views.text(
        ui_truncate(value, value_width - 8.0, 12.0),
        width=value_width,
        align=@core.TextAlign::TextEnd,
        wrap=false,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_text_color()),
    ],
    spacing=8.0,
    align=@style.CrossAlign::Center,
  )
  .frame(width~)
}

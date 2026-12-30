///|
/// Full Decision detail as a sheet over the current work surface
/// (`docs/product-direction.md` §6: 收件箱并入「今日」和 Bot 主页的「需要你」).
///
/// The feed rows stay compact — at most two inline answers — while this sheet
/// carries the whole record: detail text, Team/Chat links, every option and the
/// free-text answer. It opens over Today, a Bot home, the Workroom or a Team
/// cockpit and closes on navigation, so the owner never loses context.

///|
fn inbox_decision_by_id(
  model : Model,
  decision_id : String,
) -> @contracts.DecisionRecord? {
  for record in model.inbox.decisions {
    if record.id == decision_id {
      return Some(record)
    }
  }
  None
}

///|
///|
/// Loaded Chat detail behind a Decision, resolved by `chat_id` or the legacy
/// session link.
fn decision_chat_detail(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> @contracts.ChatDetail? {
  let chat_id = if decision.chat_id != "" {
    decision.chat_id
  } else {
    match chat_for_decision(model, decision) {
      Some(chat) => chat.id
      None => ""
    }
  }
  if chat_id == "" {
    None
  } else {
    chat_detail_by_id(model.chat_details, chat_id)
  }
}

///|
/// Agent label for a Decision. Resolve the Decision's own `agent_id` through
/// the loaded Bot Agents, the owning Chat's participant states and the recent
/// Agent catalog before falling back to the Chat summary. In a multi-Bot Chat
/// that summary names the Chat's primary participant, which may be a different
/// Bot than the Agent that raised the Decision.
fn decision_agent_name(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String? {
  let agent_id = decision.agent_id
  if agent_id != "" {
    match agent_record_by_id(model.bot_agents, agent_id) {
      Some(agent) if agent.name.trim() != "" => return Some(agent.name)
      _ => ()
    }
    match decision_chat_detail(model, decision) {
      Some(detail) => {
        for state in chat_participant_states(detail) {
          match state.agent {
            Some(agent) if agent.id == agent_id &&
              agent.name.trim() != "" =>
              return Some(agent.name)
            _ => ()
          }
        }
        match detail.agent {
          Some(agent) if agent.id == agent_id &&
            agent.name.trim() != "" =>
            return Some(agent.name)
          _ => ()
        }
      }
      None => ()
    }
    match agent_by_id_for_label(model, agent_id) {
      Some(label) => return Some(label)
      None => ()
    }
  }
  match chat_for_decision(model, decision) {
    Some(chat) if chat.agent_name != "" &&
      (
        agent_id == "" ||
        decision.bot_id == "" ||
        chat.bot_id == decision.bot_id
      ) =>
      Some(chat.agent_name)
    _ =>
      if agent_id != "" {
        agent_by_id_for_label(model, agent_id)
      } else {
        None
      }
  }
}

///|
/// Canonical Chat AgentSession behind a Decision. New host records carry the
/// canonical id; a legacy record's runtime `session_id` is mapped through the
/// loaded Chat detail rather than presented as an AgentSession.
fn decision_boundary_session(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String {
  if decision.agent_session_id != "" {
    return decision.agent_session_id
  }
  let mapped = canonical_session_for_runtime(model, decision.session_id)
  if mapped != "" {
    return mapped
  }
  if chat_session_state_for(model, decision.session_id) != "" {
    decision.session_id
  } else {
    ""
  }
}

///|
fn decision_project_label(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String {
  if decision.project_id == "" {
    ""
  } else {
    match project_by_id(model.project.projects, decision.project_id) {
      Some(record) =>
        if record.name.trim() == "" {
          tr(model.lang, "Untitled project", "未命名项目")
        } else {
          record.name
        }
      None => tr(model.lang, "Project not loaded", "项目未加载")
    }
  }
}

///|
fn decision_bot_label(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String {
  let bot_id = if decision.bot_id != "" {
    decision.bot_id
  } else {
    match chat_for_decision(model, decision) {
      Some(chat) => chat.bot_id
      None => ""
    }
  }
  if bot_id == "" {
    ""
  } else {
    match bot_by_id(model.bots, bot_id) {
      Some(record) => bot_name(record)
      None => bot_id
    }
  }
}

///|
/// Pre-split Decision scope lines: project and Bot together, then the
/// canonical AgentSession with its state and the risk level. Lines stay short
/// so cards and the 700pt sheet never clip a trailing wrapped word.
fn decision_scope_lines(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> Array[String] {
  let lines : Array[String] = []
  let scope : Array[String] = []
  let project = decision_project_label(model, decision)
  if project != "" {
    scope.push(
      tr(model.lang, "Project · ", "项目 · ") + project,
    )
  }
  let bot = decision_bot_label(model, decision)
  if bot != "" {
    scope.push(tr(model.lang, "Bot · ", "Bot · ") + bot)
  }
  if !scope.is_empty() {
    lines.push(scope.join(" · "))
  }
  let session_parts : Array[String] = []
  let session = decision_boundary_session(model, decision)
  if session != "" {
    let state = chat_session_state_for(model, session)
    session_parts.push(
      tr(model.lang, "AgentSession · ", "智能体会话 · ") +
      session +
      (if state == "" {
        ""
      } else {
        tr(model.lang, " · ", " · ") + status_label_in(state, model.lang)
      }),
    )
  }
  session_parts.push(
    tr(model.lang, "Risk · ", "风险 · ") + risk_label_in(decision.risk, model.lang),
  )
  lines.push(session_parts.join(" · "))
  lines
}

///|
/// Explicit history-only wording for an expired Decision, or for an answered
/// Decision whose AgentSession already ended. Old approvals stay viewable but
/// are never reusable authorization for a new AgentSession.
fn decision_history_note(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String? {
  let session = decision_boundary_session(model, decision)
  if decision.status == @contracts.DECISION_STATUS_EXPIRED {
    return Some(
      if session != "" {
        tr(model.lang, "History only — expired for AgentSession ", "仅作历史记录 —— 智能体会话 ") +
        session +
        tr(
          model.lang,
          "; it cannot authorize a new AgentSession.",
          " 的审批已过期；不能授权新的智能体会话。",
        )
      } else {
        tr(
          model.lang,
          "History only — this expired approval cannot authorize a new AgentSession.",
          "仅作历史记录 —— 此过期审批不能授权新的智能体会话。",
        )
      },
    )
  }
  let decision_chat_id = if decision.chat_id != "" {
    decision.chat_id
  } else {
    match chat_for_decision(model, decision) {
      Some(chat) => chat.id
      None => ""
    }
  }
  if decision.status == @contracts.DECISION_STATUS_ANSWERED &&
    session != "" &&
    chat_link_session_history(model, decision_chat_id, session) {
    Some(
      tr(model.lang, "History only — answered for AgentSession ", "仅作历史记录 —— 智能体会话 ") +
      session +
      tr(
        model.lang,
        "; its answer cannot authorize a new AgentSession.",
        " 已回答；其回答不能授权新的智能体会话。",
      ),
    )
  } else {
    None
  }
}

///|
let decision_sheet_width : Double = 700.0

///|
let decision_sheet_height : Double = 680.0

///|
let decision_sheet_header_height : Double = 52.0

///|
fn decision_sheet_target_items(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> Array[@views.MenuItem[Msg]] {
  let items : Array[@views.MenuItem[Msg]] = []
  for bot_id in project_access_target_candidates(model, decision) {
    items.push(
      @views.MenuItem::new(
        id=bot_id,
        label=decision_target_bot_label(model, bot_id),
        message=InboxTargetBot(bot_id),
      ),
    )
  }
  items
}

///|
fn decision_sheet_meta(
  model : Model,
  decision : @contracts.DecisionRecord,
) -> String {
  let chat_title = match chat_for_decision(model, decision) {
    Some(record) => record.title
    None =>
      if decision.session_id == "" && decision.chat_id == "" {
        tr(model.lang, "(no Chat)", "（无对话）")
      } else {
        tr(model.lang, "Chat not loaded", "对话未加载")
      }
  }
  let agent_part = match decision_agent_name(model, decision) {
    Some(name) => tr(model.lang, " · agent ", " · 智能体 ") + name
    None => tr(model.lang, " · agent not loaded", " · 智能体未加载")
  }
  let team_suffix = if decision.team_id == "" {
    ""
  } else {
    let team_name = match team_by_id(model.team.teams, decision.team_id) {
      Some(team) => team.name
      None =>
        if model.team.teams_loaded {
          tr(model.lang, "not loaded", "未加载")
        } else {
          tr(model.lang, "loading", "加载中")
        }
    }
    tr(model.lang, " · Team ", " · 团队 ") + team_name
  }
  tr(model.lang, "Chat · ", "对话 · ") +
  chat_title +
  agent_part +
  (if decision.run_id == "" {
    ""
  } else {
    tr(model.lang, " · run ", " · 运行 ") + decision.run_id
  }) +
  team_suffix
}

///|
fn decision_sheet_meta_links(
  model : Model,
  decision : @contracts.DecisionRecord,
  width : Double,
) -> @moui.View[Msg]? {
  let links : Array[@moui.View[Msg]] = []
  match chat_for_decision(model, decision) {
    Some(record) =>
      links.push(
        ui_ghost_small(
          tr(model.lang, "Open Chat", "打开对话"),
          chat_boundary_msg(
            record.id,
            decision_boundary_session(model, decision),
          ),
        ),
      )
    None => ()
  }
  if decision.team_id != "" {
    links.push(
      ui_ghost_small(
        tr(model.lang, "Open Team", "打开团队"),
        match decision.kind {
          @contracts.DECISION_KIND_PLAN_APPROVAL =>
            TeamOpenNow(
              decision.team_id,
              TeamPlan,
              false,
              decision.plan_id,
            )
          @contracts.DECISION_KIND_REVIEW =>
            TeamOpenNow(
              decision.team_id,
              TeamWorkReview,
              true,
              decision.plan_id,
            )
          _ =>
            TeamOpenNow(
              decision.team_id,
              TeamWorkReview,
              false,
              decision.plan_id,
            )
        },
      ),
    )
  }
  if links.is_empty() {
    None
  } else {
    Some(
      @views.row(
        links,
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width~),
    )
  }
}

///|
fn decision_sheet_header(
  model : Model,
  decision : @contracts.DecisionRecord?,
) -> @moui.View[Msg] {
  let labels : Array[@moui.View[Msg]] = [
    @views.text(
      tr(model.lang, "Decision details", "决策详情"),
      align=@core.TextAlign::TextStart,
    )
    .font(ui_font(13.0, 620))
    .foreground(ui_text_color()),
  ]
  match decision {
    Some(record) => {
      labels.push(
        @views.text(
          decision_kind_label_in(record.kind, model.lang),
          align=@core.TextAlign::TextStart,
        )
        .font(mono_font(12.0, 400))
        .foreground(ui_muted()),
      )
      labels.push(ui_status_tag(record.status, model.lang))
      let bucket = inbox_bucket_of(record)
      labels.push(ui_status_tag(bucket, model.lang))
    }
    None => ()
  }
  labels.push(@views.spacer(weight=1.0))
  labels.push(
    ui_ghost_small(
      tr(model.lang, "Close", "关闭"),
      InboxCloseDecision,
    ),
  )
  @views.padding_edges(
    @views.row(
      labels,
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=(decision_sheet_width - 32.0).max(0.0)),
    top=12.0,
    right=16.0,
    bottom=12.0,
    left=16.0,
  )
}

///|
fn decision_sheet_option_buttons(
  model : Model,
  decision : @contracts.DecisionRecord,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let rows : Array[@moui.View[Msg]] = []
  let options = decision.options
  let mut start = 0
  while start < options.length() {
    let buttons : Array[@moui.View[Msg]] = []
    let end = if start + 2 > options.length() {
      options.length()
    } else {
      start + 2
    }
    let mut index = start
    while index < end {
      let option = options[index]
      let label = decision_option_label_in(
        option.option_id,
        option.name,
        model.lang,
      )
      let msg = InboxAnswer(decision.id, option.option_id)
      let needs_target = decision_is_project_access_revoked(decision) &&
        option.option_id == "add_participant"
      let disabled = if needs_target {
        !project_access_target_valid(model, decision, model.inbox.target_bot)
      } else {
        false
      }
      if work_option_allows(option.option_id) {
        buttons.push(ui_primary(label, msg, disabled~))
      } else {
        buttons.push(ui_ghost_small(label, msg, disabled~))
      }
      index = index + 1
    }
    rows.push(
      @views.row(
        buttons,
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width~),
    )
    start = end
  }
  rows
}

///|
fn decision_sheet_body(
  model : Model,
  decision : @contracts.DecisionRecord,
  width : Double,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let bucket = inbox_bucket_of(decision)
  let actionable = bucket == @contracts.INBOX_NEEDS_YOU
  let lines : Array[@moui.View[Msg]] = [
    @views.text(
      decision.title,
      width~,
      align=@core.TextAlign::TextStart,
      wrap=true,
    )
    .font(ui_font(16.0, 600))
    .foreground(ui_text_color()),
    @views.text(
      decision_sheet_meta(model, decision),
      width~,
      align=@core.TextAlign::TextStart,
      wrap=true,
    )
    .font(mono_font(12.0, 400))
    .foreground(ui_muted()),
  ]
  match decision_sheet_meta_links(model, decision, width) {
    Some(view) => lines.push(view)
    None => ()
  }
  for scope in decision_scope_lines(model, decision) {
    lines.push(ui_mono_wrapped(scope, 12.0, width, ui_muted()))
  }
  lines.push(ui_section(tr(lang, "Detail", "详情")))
  if decision.detail == "" {
    lines.push(ui_meta(tr(lang, "(no detail)", "（无详情）")))
  } else {
    lines.push(ui_code_block(decision.detail, width))
  }
  if decision.status == @contracts.DECISION_STATUS_ANSWERED {
    lines.push(
      ui_meta(
        tr(lang, "answered by ", "回答者：") +
        (if decision.answered_by == "" {
          tr(lang, "owner", "所有者")
        } else {
          decision.answered_by
        }) +
        (if decision.option_id == "" {
          ""
        } else {
          " · " + decision_option_label_in(decision.option_id, "", lang)
        }) +
        (if decision.routed_bot_id == "" {
          ""
        } else {
          tr(lang, " · routed to ", " · 路由至 ") +
          decision_target_bot_label(model, decision.routed_bot_id)
        }) +
        (if decision.answer_text == "" {
          ""
        } else {
          " · " + decision.answer_text
        }),
      ),
    )
  }
  if actionable {
    lines.push(ui_section(tr(lang, "Answer", "回答")))
    let mut has_add_option = false
    for option in decision.options {
      if option.option_id == "add_participant" {
        has_add_option = true
      }
    }
    if decision_is_project_access_revoked(decision) && has_add_option {
      let candidates = project_access_target_candidates(model, decision)
      if candidates.is_empty() {
        lines.push(
          ui_field_label(tr(lang, "Target Bot", "目标 Bot")),
        )
        lines.push(
          ui_meta(
            tr(
              lang,
              "No authorized target Bot is available.",
              "没有可用的授权目标 Bot。",
            ),
          ),
        )
        lines.push(
          ui_meta(
            tr(
              lang,
              "Add an active Project membership for another Bot,",
              "请为另一个 Bot 添加有效的项目成员资格、",
            ),
          ),
        )
        lines.push(
          ui_meta(
            tr(
              lang,
              "archive the Chat, or regrant access.",
              "归档对话，或恢复访问权限。",
            ),
          ),
        )
      } else {
        lines.push(
          ui_select_field(
            tr(lang, "Target Bot", "目标 Bot"),
            decision_sheet_target_items(model, decision),
            model.inbox.target_bot,
            model.inbox.target_picker_open,
            fn(open) { InboxTargetPicker(open) },
            tr(lang, "Choose an authorized Bot", "选择已授权的 Bot"),
            width,
          ),
        )
        if !project_access_target_valid(
          model,
          decision,
          model.inbox.target_bot,
        ) {
          lines.push(
            ui_meta(
              tr(
                lang,
                "Choose an authorized target Bot before pressing add_participant.",
                "点击“添加有权限的参与者”前请先选择一个已授权的目标 Bot。",
              ),
            ),
          )
        }
      }
    }
    let buttons = decision_sheet_option_buttons(model, decision, width)
    if buttons.is_empty() {
      lines.push(
        ui_meta(
          tr(
            lang,
            "This Decision has no preset options; answer with text below.",
            "此决策没有预设选项，请在下方用文本回答。",
          ),
        ),
      )
    } else {
      for button in buttons {
        lines.push(button)
      }
    }
    lines.push(
      ui_field(
        tr(lang, "Free text", "自由文本"),
        model.inbox.text,
        fn(value) { InboxText(value) },
        tr(
          lang,
          "free-text answer (questions/readiness)",
          "自由文本回答（问题/就绪度）",
        ),
        width,
      ),
    )
    lines.push(
      @views.row(
        [
          ui_ghost_small(
            tr(lang, "Answer with text", "用文本回答"),
            InboxSubmitText(decision.id),
          ),
          @views.spacer(weight=1.0),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width~),
    )
    lines.push(
      ui_muted_wrapped(
        tr(
          lang,
          "Type the answer above, then press “Answer with text” on this Decision.",
          "在上方填写回答，再点击此决策的“用文本回答”。",
        ),
        width,
      ),
    )
  } else {
    lines.push(
      ui_meta(
        tr(
          lang,
          "This Decision no longer waits for you; it is shown for the record.",
          "此决策已不再等待你处理，仅作记录查看。",
        ),
      ),
    )
    match decision_history_note(model, decision) {
      Some(note) => lines.push(ui_muted_wrapped(note, width))
      None => ()
    }
  }
  let counts_prefix = tr(lang, "needs you: ", "需要你：")
  if model.inbox.message != "" && !model.inbox.message.has_prefix(counts_prefix) {
    lines.push(ui_muted_wrapped(model.inbox.message, width))
  }
  lines
}

///|
fn decision_sheet_panel(model : Model, height : Double) -> @moui.View[Msg] {
  let inner_width = (decision_sheet_width - 32.0).max(0.0)
  let header_height = decision_sheet_header_height
  let divider_height = 1.0
  let body_height = (height - header_height - divider_height).max(0.0)
  let decision = inbox_decision_by_id(model, model.inbox.open_decision)
  let body : @moui.View[Msg] = match decision {
    Some(record) =>
      @views.scroll_view(
        @views.column(
            decision_sheet_body(model, record, inner_width),
            spacing=10.0,
            align=@style.CrossAlign::Start,
          )
          .frame(width=inner_width),
        height=body_height,
        shows_indicator=true,
      )
    None =>
      @views.scroll_view(
        @views.column(
            [
              ui_muted_wrapped(
                tr(
                  model.lang,
                  "This Decision is not loaded yet. Refresh the inbox or close this sheet.",
                  "此决策尚未加载。可刷新收件箱或关闭此详情。",
                ),
                inner_width,
              ),
              @views.row(
                [
                  ui_ghost_small(
                    tr(model.lang, "Refresh", "刷新"),
                    InboxRefresh,
                  ),
                  @views.spacer(weight=1.0),
                ],
                spacing=8.0,
                align=@style.CrossAlign::Center,
              ).frame(width=inner_width),
            ],
            spacing=10.0,
            align=@style.CrossAlign::Start,
          )
          .frame(width=inner_width),
        height=body_height,
        shows_indicator=true,
      )
  }
  let stage = @views.stage(
    width=decision_sheet_width,
    height~,
    [
      @views.place(
        decision_sheet_header(model, decision),
        x=0.0,
        y=0.0,
        width=decision_sheet_width,
        height=header_height,
      ),
      @views.place(
        ui_divider_soft(),
        x=0.0,
        y=header_height,
        width=decision_sheet_width,
        height=divider_height,
      ),
      @views.place(
        @views.padding_edges(
          body,
          top=14.0,
          right=16.0,
          bottom=16.0,
          left=16.0,
        ),
        x=0.0,
        y=header_height + divider_height,
        width=decision_sheet_width,
        height=body_height,
      ),
    ],
  )
  @views.container(
    stage,
    width=decision_sheet_width,
    height~,
    background=ui_paper(),
    corner_radius=ui_island_radius,
    border=Some(ui_edge(ui_border())),
    padding=0.0,
  )
  .shadow(app_theme().shadow_scale.md)
  .key("decision-detail")
  .accessibility_label(
    tr(model.lang, "Decision details", "决策详情"),
  )
}

///|
fn inbox_decision_layer(
  model : Model,
  base : @moui.View[Msg],
) -> @moui.View[Msg] {
  if model.inbox.open_decision == "" {
    return base
  }
  let window_width = ui_window_width.val
  let window_height = ui_window_height.val
  let height = decision_sheet_height.min(
    (window_height - ui_margin * 2.0).max(240.0),
  )
  let backdrop = @views.container(
    @views.empty(),
    width=window_width,
    height=window_height,
    background=ui_ink().multiply_alpha(0.16),
    padding=0.0,
  ).on_tap(InboxCloseDecision)
  @views.stage(
    width=window_width,
    height=window_height,
    [
      @views.place(
        base,
        x=0.0,
        y=0.0,
        width=window_width,
        height=window_height,
      ),
      @views.place(
        backdrop,
        x=0.0,
        y=0.0,
        width=window_width,
        height=window_height,
      ),
      @views.place(
        decision_sheet_panel(model, height),
        x=((window_width - decision_sheet_width) / 2.0).max(ui_margin),
        y=((window_height - height) / 2.0).max(ui_margin),
        width=decision_sheet_width,
        height~,
      ),
    ],
  ).theme(app_theme())
}

///|
/// Keyboard path for the Decision detail sheet: Escape closes it and returns
/// to the surface underneath. Scoped to an open sheet so it never shadows the
/// shell or the Team cockpit.
pub fn decision_sheet_commands(
  model : Model,
) -> Array[@core.ProgramCommand[Msg]] {
  let commands : Array[@core.ProgramCommand[Msg]] = []
  if model.inbox.open_decision == "" {
    return commands
  }
  commands.push(
    @core.ProgramCommand::new(
      command=@core.ActionCommand::new(
        intent=@core.Activate,
        label=tr(model.lang, "Close Decision", "关闭决策详情"),
        shortcut=Some(@core.KeyboardShortcut::new(key="Escape")),
        description=tr(
          model.lang,
          "Close the Decision detail sheet and return to the page behind it.",
          "关闭决策详情并回到原页面。",
        ),
      ),
      message=InboxCloseDecision,
    ),
  )
  commands
}

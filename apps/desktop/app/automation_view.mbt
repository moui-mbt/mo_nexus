///|
/// Top-level 自动化 page. It reads the host trigger projection and lets the
/// owner disable an active trigger or re-enable a disabled one without leaving
/// the shell. The host owns the lifecycle; nothing here mutates a record
/// optimistically — a successful RPC replaces the row, and a failure keeps the
/// loaded rows next to a diagnostic.

///|
fn automation_error_line(message : String, muted : Bool) -> @moui.View[Msg] {
  @views.text(
    message,
    width=960.0,
    align=@core.TextAlign::TextStart,
    wrap=true,
  )
  .font(ui_font(11.0, 400))
  .foreground(if muted { ui_muted() } else { ui_danger() })
}

///|
fn automation_project_name(model : Model, project_id : String) -> String {
  match project_by_id(model.project.projects, project_id) {
    Some(project) => project.name
    None =>
      if project_id == "" {
        tr(model.lang, "unknown project", "未知项目")
      } else {
        project_id
      }
  }
}

///|
fn automation_workspace_name(model : Model, workspace_id : String) -> String {
  match workspace_by_id(model.project.workspaces, workspace_id) {
    Some(workspace) => workspace_display_name(workspace)
    None =>
      if workspace_id == "" {
        tr(model.lang, "unknown workspace", "未知工作区")
      } else {
        workspace_id
      }
  }
}

///|
/// "Project MoNexus · Workspace monexus" for targets that bind a Project or
/// Workspace. An unbound host-level target stays quiet instead of inventing
/// context.
fn automation_context_text(
  model : Model,
  record : @contracts.TriggerRecord,
) -> String {
  let parts : Array[String] = []
  let project_id = record.target.project_id.trim().to_owned()
  if project_id != "" {
    parts.push(
      tr(model.lang, "Project ", "项目 ") +
      automation_project_name(model, project_id),
    )
  }
  let workspace_id = record.target.workspace_id.trim().to_owned()
  if workspace_id != "" {
    parts.push(
      tr(model.lang, "Workspace ", "工作区 ") +
      automation_workspace_name(model, workspace_id),
    )
  }
  parts.join(" · ")
}

///|
fn automation_state_note(
  lang : Lang,
  record : @contracts.TriggerRecord,
  state : String,
  now_ms : Int64,
) -> String {
  if state == @contracts.TRIGGER_STATE_EXPIRED {
    tr(
      lang,
      "Expired automations no longer fire. Create a new one to resume this work.",
      "已过期的自动化不再触发。如需继续，请新建自动化。",
    )
  } else if state == @contracts.TRIGGER_STATE_DISABLED &&
    trigger_disabled_expired(record, now_ms) {
    tr(
      lang,
      "Its expiry time has already passed, so it cannot be re-enabled. Create a new automation instead.",
      "有效期已过，无法重新启用。请新建自动化。",
    )
  } else {
    ""
  }
}

///|
fn automation_row_action(
  model : Model,
  record : @contracts.TriggerRecord,
  state : String,
) -> @moui.View[Msg]? {
  let lang = model.lang
  let busy = model.trigger_action_id == record.id
  match state {
    @contracts.TRIGGER_STATE_ACTIVE =>
      if busy {
        Some(ui_meta(tr(lang, "Disabling...", "正在停用...")))
      } else {
        Some(
          ui_ghost_small(
            tr(lang, "Disable", "停用"),
            TriggerDisableNow(record.id),
          ),
        )
      }
    @contracts.TRIGGER_STATE_DISABLED =>
      if busy {
        Some(ui_meta(tr(lang, "Enabling...", "正在启用...")))
      } else if trigger_disabled_expired(record, model.triggers_now_ms) {
        None
      } else {
        Some(
          ui_ghost_small(
            tr(lang, "Enable", "启用"),
            TriggerEnableNow(record.id, record.version),
          ),
        )
      }
    _ => None
  }
}

///|
fn automation_row(
  model : Model,
  record : @contracts.TriggerRecord,
) -> @moui.View[Msg] {
  let automation = automation_of(model.lang, record, model.triggers_now_ms)
  let head : Array[@moui.View[Msg]] = [
    @views.text(
      ui_truncate(automation.title, 552.0, 14.0),
      width=560.0,
      align=@core.TextAlign::TextStart,
      wrap=false,
    )
    .font(ui_font(14.0, 600))
    .foreground(ui_text_color()),
    ui_state_pill(
      status_label_in(automation.state, model.lang),
      status_tone(automation.state),
    ),
    @views.spacer(weight=1.0),
  ]
  match automation_row_action(model, record, automation.state) {
    Some(view) => head.push(view)
    None => ()
  }
  let lines : Array[@moui.View[Msg]] = [
    @views.row(head, spacing=8.0, align=@style.CrossAlign::Center).frame(
      width=920.0,
    ),
  ]
  let cadence = automation.cadence.trim().to_owned()
  let hint = automation.hint.trim().to_owned()
  let subtitle = if cadence != "" && hint != "" {
    cadence + " · " + hint
  } else if cadence != "" {
    cadence
  } else {
    hint
  }
  if subtitle != "" {
    lines.push(ui_muted_wrapped(subtitle, 920.0))
  }
  let context = automation_context_text(model, record)
  if context != "" {
    lines.push(ui_mono(ui_truncate(context, 900.0, 10.0), 10.0))
  }
  let note = automation_state_note(
    model.lang,
    record,
    automation.state,
    model.triggers_now_ms,
  )
  if note != "" {
    lines.push(ui_muted_wrapped(note, 920.0))
  }
  let body = @views.column(lines, spacing=5.0)
  @views.container(
    @views.padding(body, 14.0),
    width=960.0,
    background=ui_surface(),
    corner_radius=5.0,
    border=Some(ui_edge(ui_border_soft())),
    padding=0.0,
  )
}

///|
fn automations_page(model : Model) -> @moui.View[Msg] {
  let lang = model.lang
  let header : Array[@moui.View[Msg]] = [
    ui_page_title(tr(lang, "Automations", "自动化")),
    ui_muted_wrapped(
      tr(
        lang,
        "The host fires these triggers into Tasks and, when configured, starts Runs. Disabling one stops future fires without cancelling existing Tasks or Runs.",
        "主机把这些触发器转为任务，并按配置启动运行。停用只停止后续触发，不会取消已有的任务或运行。",
      ),
      960.0,
    ),
  ]
  if model.triggers_loaded && model.triggers_error == "" &&
    !model.triggers.is_empty() {
    header.push(
      ui_meta(
        trigger_summary_text(lang, model.triggers, model.triggers_now_ms),
      ),
    )
  }
  let body : Array[@moui.View[Msg]] = []
  if model.trigger_action_error != "" {
    body.push(
      automation_error_line(
        tr(lang, "Could not update automation: ", "自动化操作失败：") +
        model.trigger_action_error,
        false,
      ),
    )
  }
  if !model.triggers_loaded {
    if model.triggers_error != "" {
      body.push(
        automation_error_line(
          trigger_load_error_text(lang, model.triggers_error),
          trigger_load_error_disabled(model.triggers_error),
        ),
      )
    } else {
      body.push(
        ui_muted_wrapped(
          tr(
            lang,
            "Loading automations from the host...",
            "正在从主机加载自动化...",
          ),
          960.0,
        ),
      )
    }
  } else if model.triggers_error != "" {
    // Triggers turned off on this host withdraw stale rows; any other load
    // failure keeps the rows the shell last saw and reports the failure above.
    let disabled = trigger_load_error_disabled(model.triggers_error)
    body.push(
      automation_error_line(
        trigger_load_error_text(lang, model.triggers_error),
        disabled,
      ),
    )
    if !disabled {
      for record in model.triggers {
        body.push(automation_row(model, record))
      }
    }
  } else if model.triggers.is_empty() {
    body.push(
      ui_card(
        [
          ui_section(tr(lang, "No automations yet", "尚无自动化")),
          ui_muted_wrapped(
            tr(
              lang,
              "Create one on the host with trigger.create. It will appear here with its cadence and Task target.",
              "可在主机通过 trigger.create 创建。创建后会显示在这里，并列出节奏与任务目标。",
            ),
            920.0,
          ),
        ],
        width=960.0,
      ),
    )
  } else {
    for record in model.triggers {
      body.push(automation_row(model, record))
    }
  }
  @views.column(
    [
      @views.column(header, spacing=6.0),
      ui_divider_soft(),
      @views.column(body, spacing=10.0),
    ],
    spacing=14.0,
  )
}

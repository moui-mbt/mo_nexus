///|
/// ADR-0017 P3 Chat/AgentSession backlinks shared by Task, Run and Artifact
/// surfaces. A Run's `session_id` is the legacy runtime handle while its
/// `agent_session_id` is the canonical Chat AgentSession id; projections that
/// only carry a runtime handle (run artifacts, older records) are mapped
/// through the loaded Chat detail before the owner is sent anywhere.

///|
/// Resolve a runtime session handle to the canonical AgentSession id through
/// the loaded Chat detail. Empty when no Chat exposes that handle.
fn canonical_session_for_runtime(model : Model, runtime_id : String) -> String {
  if runtime_id == "" {
    return ""
  }
  for detail in model.chat_details {
    for state in chat_participant_states(detail) {
      match state.active_agent_session {
        Some(session) if session.runtime_session_id == runtime_id =>
          return session.id
        _ => ()
      }
      match state.latest_agent_session {
        Some(session) if session.runtime_session_id == runtime_id =>
          return session.id
        _ => ()
      }
    }
    match detail.active_agent_session {
      Some(session) if session.runtime_session_id == runtime_id =>
        return session.id
      _ => ()
    }
    match detail.latest_agent_session {
      Some(session) if session.runtime_session_id == runtime_id =>
        return session.id
      _ => ()
    }
  }
  ""
}

///|
/// Chat projection behind a runtime session handle, used when an artifact
/// only knows the runtime id but the Chat detail is loaded.
fn chat_for_runtime_session(model : Model, runtime_id : String) -> ChatProjection? {
  if runtime_id == "" {
    return None
  }
  for detail in model.chat_details {
    let mut matched = false
    for state in chat_participant_states(detail) {
      match state.active_agent_session {
        Some(session) if session.runtime_session_id == runtime_id =>
          matched = true
        _ => ()
      }
      match state.latest_agent_session {
        Some(session) if session.runtime_session_id == runtime_id =>
          matched = true
        _ => ()
      }
    }
    match detail.active_agent_session {
      Some(session) if session.runtime_session_id == runtime_id =>
        matched = true
      _ => ()
    }
    match detail.latest_agent_session {
      Some(session) if session.runtime_session_id == runtime_id =>
        matched = true
      _ => ()
    }
    if matched {
      return Some(chat_projection_from_detail(detail))
    }
  }
  None
}

///|
fn chat_title_for_id(model : Model, chat_id : String) -> String {
  if chat_id == "" {
    return tr(model.lang, "(no Chat)", "（无对话）")
  }
  match chat_by_id(model.chats, chat_id) {
    Some(chat) => chat.title
    None =>
      match chat_detail_by_id(model.chat_details, chat_id) {
        Some(detail) => detail.chat.title
        None => tr(model.lang, "Chat not loaded", "对话未加载")
      }
  }
}

///|
/// Canonical AgentSession for a Chat link. A loaded Chat detail's primary
/// session (participant-derived for multi-Bot Chats, ADR-0024 §6) wins over the
/// projection's copy; a supplied session id is never rewritten.
fn chat_link_session(
  model : Model,
  chat_id : String,
  session_id : String,
) -> String {
  if session_id != "" {
    return session_id
  }
  if chat_id != "" {
    match chat_detail_by_id(model.chat_details, chat_id) {
      Some(detail) => {
        let id = chat_projection_from_detail(detail).agent_session_id
        if id != "" {
          return id
        }
      }
      None => ()
    }
    match chat_by_id(model.chats, chat_id) {
      Some(chat) => chat.agent_session_id
      None => ""
    }
  } else {
    ""
  }
}

///|
fn chat_session_state_for(model : Model, session_id : String) -> String {
  if session_id == "" {
    return ""
  }
  for detail in model.chat_details {
    for state in chat_participant_states(detail) {
      match state.active_agent_session {
        Some(session) if session.id == session_id => return session.state
        _ => ()
      }
      match state.latest_agent_session {
        Some(session) if session.id == session_id => return session.state
        _ => ()
      }
    }
    match detail.active_agent_session {
      Some(session) if session.id == session_id => return session.state
      _ => ()
    }
    match detail.latest_agent_session {
      Some(session) if session.id == session_id => return session.state
      _ => ()
    }
  }
  ""
}

///|
/// Whether a Chat backlink points at an AgentSession that is no longer the
/// Chat's current session. A known terminal state is history; when the Chat
/// has already switched to a newer session the old session's state may no
/// longer be carried in the Chat detail, so identity against the current
/// session decides instead of pretending the old link is live.
fn chat_link_session_history(
  model : Model,
  chat_id : String,
  session_id : String,
) -> Bool {
  if session_id == "" {
    return false
  }
  let state = chat_session_state_for(model, session_id)
  if state != "" {
    return !chat_session_active(state)
  }
  let current = chat_link_session(model, chat_id, "")
  current != "" && current != session_id
}

///|
fn chat_link_session_line(
  model : Model,
  session_id : String,
) -> String {
  let state = chat_session_state_for(model, session_id)
  tr(model.lang, "AgentSession · ", "智能体会话 · ") +
  session_id +
  (if state == "" {
    ""
  } else {
    tr(model.lang, " · ", " · ") + status_label_in(state, model.lang)
  })
}

///|
/// Pre-split Chat/AgentSession lines for a card or detail block. Each line is
/// short enough to wrap cleanly in the desktop widths instead of producing one
/// long mono string whose trailing word can clip at a wrap boundary.
fn chat_link_lines(
  model : Model,
  chat_id : String,
  session_id : String,
) -> Array[String] {
  let lines : Array[String] = []
  let canonical = chat_link_session(model, chat_id, session_id)
  let resolved_chat = if chat_id != "" {
    chat_id
  } else {
    match chat_for_session(model, canonical) {
      Some(chat) => chat.id
      None => ""
    }
  }
  if resolved_chat != "" {
    lines.push(
      tr(model.lang, "Chat · ", "对话 · ") +
      chat_title_for_id(model, resolved_chat),
    )
  }
  if canonical != "" {
    lines.push(chat_link_session_line(model, canonical))
  }
  lines
}

///|
/// Route to the Chat and focus its matching AgentSession/ handoff boundary.
fn chat_boundary_msg(
  chat_id : String,
  session_id : String,
) -> Msg {
  if chat_id != "" && session_id != "" {
    OpenChatBoundary(chat_id, session_id)
  } else if chat_id != "" {
    SelectChat(chat_id)
  } else {
    InboxRefresh
  }
}

///|
fn chat_link_view(
  model : Model,
  chat_id : String,
  session_id : String,
  width : Double,
) -> @moui.View[Msg] {
  let canonical = chat_link_session(model, chat_id, session_id)
  let resolved_chat = if chat_id != "" {
    chat_id
  } else {
    match chat_for_session(model, canonical) {
      Some(chat) => chat.id
      None => ""
    }
  }
  if resolved_chat == "" && canonical == "" {
    return @views.column([], spacing=0.0).frame(width~)
  }
  let inner = (width - 24.0).max(120.0)
  let lines = chat_link_lines(model, resolved_chat, canonical)
  let children : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.text(
          tr(model.lang, "Chat link", "对话关联"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 600))
        .foreground(ui_text_color()),
        if canonical != "" &&
          chat_session_state_for(model, canonical) != "" {
          ui_status_tag(
            chat_session_state_for(model, canonical),
            model.lang,
          )
        } else {
          ui_meta("")
        },
        @views.spacer(weight=1.0),
        if resolved_chat != "" {
          ui_ghost_small(
            tr(model.lang, "Open Chat", "打开对话"),
            chat_boundary_msg(resolved_chat, canonical),
          )
        } else {
          ui_meta("")
        },
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=inner),
  ]
  for line in lines {
    children.push(ui_mono_wrapped(line, 12.0, inner, ui_muted()))
  }
  if chat_link_session_history(model, resolved_chat, canonical) {
    children.push(
      ui_muted_wrapped(
        tr(
          model.lang,
          "History link: this AgentSession already ended. Its approvals stay as history and cannot authorize a new AgentSession.",
          "历史关联：此智能体会话已结束。其审批只保留为历史，不能授权新的智能体会话。",
        ),
        inner,
      ),
    )
  }
  ui_card(children, padding=12.0, width=width)
}

///|
fn task_chat_id(model : Model, task : @contracts.TaskRecord) -> String {
  if task.chat_id != "" {
    return task.chat_id
  }
  if task.agent_session_id != "" {
    match chat_for_session(model, task.agent_session_id) {
      Some(chat) => return chat.id
      None => ()
    }
  }
  ""
}

///|
fn task_session_id(model : Model, task : @contracts.TaskRecord) -> String {
  chat_link_session(model, task.chat_id, task.agent_session_id)
}

///|
fn task_chat_link_view(
  model : Model,
  task : @contracts.TaskRecord,
  width : Double,
) -> @moui.View[Msg] {
  chat_link_view(
    model,
    task_chat_id(model, task),
    task_session_id(model, task),
    width,
  )
}

///|
fn run_by_id_in_model(
  model : Model,
  run_id : String,
) -> @contracts.RunRecord? {
  if run_id == "" {
    return None
  }
  for record in model.task.runs {
    if record.id == run_id {
      return Some(record)
    }
  }
  match model.task.detail {
    Some(detail) if detail.run.id == run_id => Some(detail.run)
    _ => None
  }
}

///|
fn run_chat_id(model : Model, run : @contracts.RunRecord) -> String {
  if run.chat_id != "" {
    return run.chat_id
  }
  let canonical = run_canonical_session(model, run)
  if canonical != "" {
    match chat_for_session(model, canonical) {
      Some(chat) => return chat.id
      None => ()
    }
  }
  match chat_for_runtime_session(model, run.session_id) {
    Some(chat) => chat.id
    None => ""
  }
}

///|
/// Canonical AgentSession behind a Run. `run.agent_session_id` is authoritative;
/// when only the legacy runtime `session_id` handle exists, map it through the
/// loaded Chat detail. An unmapped runtime handle is never presented as a
/// canonical AgentSession.
fn run_canonical_session(model : Model, run : @contracts.RunRecord) -> String {
  if run.agent_session_id != "" {
    return run.agent_session_id
  }
  let mapped = canonical_session_for_runtime(model, run.session_id)
  if mapped != "" {
    return mapped
  }
  if run.session_id != "" {
    match chat_for_runtime_session(model, run.session_id) {
      Some(chat) => chat.agent_session_id
      None => ""
    }
  } else {
    ""
  }
}

///|
fn run_chat_link_lines(
  model : Model,
  run : @contracts.RunRecord,
) -> Array[String] {
  let chat_id = run_chat_id(model, run)
  let canonical = run_canonical_session(model, run)
  let lines = chat_link_lines(model, chat_id, canonical)
  if run.session_id != "" {
    if canonical != "" && run.session_id != canonical {
      lines.push(
        tr(model.lang, "Runtime handle ", "运行时句柄 ") +
        run.session_id +
        tr(model.lang, " → AgentSession ", " → 智能体会话 ") +
        canonical,
      )
    } else if canonical == "" {
      lines.push(
        tr(model.lang, "Runtime handle ", "运行时句柄 ") +
        run.session_id +
        tr(
          model.lang,
          " · no canonical AgentSession yet",
          " · 尚未映射智能体会话",
        ),
      )
    }
  }
  lines
}

///|
fn run_chat_link_target(model : Model, run : @contracts.RunRecord) -> Msg {
  let chat_id = run_chat_id(model, run)
  let canonical = run_canonical_session(model, run)
  chat_boundary_msg(chat_id, canonical)
}

///|
fn run_chat_link_view(
  model : Model,
  run : @contracts.RunRecord,
  width : Double,
) -> @moui.View[Msg] {
  let chat_id = run_chat_id(model, run)
  let canonical = run_canonical_session(model, run)
  let lines = run_chat_link_lines(model, run)
  if chat_id == "" && canonical == "" && lines.is_empty() {
    return @views.column([], spacing=0.0).frame(width~)
  }
  let inner = (width - 24.0).max(120.0)
  let children : Array[@moui.View[Msg]] = [
    @views.row(
      [
        @views.text(
          tr(model.lang, "Chat link", "对话关联"),
          align=@core.TextAlign::TextStart,
        )
        .font(ui_font(12.0, 600))
        .foreground(ui_text_color()),
        if canonical != "" &&
          chat_session_state_for(model, canonical) != "" {
          ui_status_tag(
            chat_session_state_for(model, canonical),
            model.lang,
          )
        } else {
          ui_meta("")
        },
        @views.spacer(weight=1.0),
        if chat_id != "" {
          ui_ghost_small(
            tr(model.lang, "Open Chat", "打开对话"),
            run_chat_link_target(model, run),
          )
        } else {
          ui_meta("")
        },
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=inner),
  ]
  for line in lines {
    children.push(ui_mono_wrapped(line, 12.0, inner, ui_muted()))
  }
  if chat_link_session_history(model, chat_id, canonical) {
    children.push(
      ui_muted_wrapped(
        tr(
          model.lang,
          "History link: this AgentSession already ended. Its approvals stay as history and cannot authorize a new AgentSession.",
          "历史关联：此智能体会话已结束。其审批只保留为历史，不能授权新的智能体会话。",
        ),
        inner,
      ),
    )
  }
  ui_card(children, padding=12.0, width=width)
}

///|
fn artifact_link_session(
  model : Model,
  artifact : @contracts.ArtifactRecord,
) -> String {
  if artifact.run_id != "" {
    match run_by_id_in_model(model, artifact.run_id) {
      Some(run) => {
        let session = run_canonical_session(model, run)
        if session != "" {
          return session
        }
      }
      None => ()
    }
  }
  if artifact.task_id != "" {
    match task_by_id(model.task.tasks, artifact.task_id) {
      Some(task) => {
        let session = chat_link_session(
          model,
          task.chat_id,
          task.agent_session_id,
        )
        if session != "" {
          return session
        }
      }
      None => ()
    }
  }
  canonical_session_for_runtime(model, artifact.session_id)
}

///|
fn artifact_link_chat(
  model : Model,
  artifact : @contracts.ArtifactRecord,
) -> String {
  if artifact.run_id != "" {
    match run_by_id_in_model(model, artifact.run_id) {
      Some(run) => {
        let chat_id = run_chat_id(model, run)
        if chat_id != "" {
          return chat_id
        }
      }
      None => ()
    }
  }
  if artifact.task_id != "" {
    match task_by_id(model.task.tasks, artifact.task_id) {
      Some(task) => {
        let chat_id = task_chat_id(model, task)
        if chat_id != "" {
          return chat_id
        }
      }
      None => ()
    }
  }
  let runtime_chat = match chat_for_runtime_session(model, artifact.session_id) {
    Some(chat) => chat.id
    None => ""
  }
  if runtime_chat != "" {
    return runtime_chat
  }
  let canonical = artifact_link_session(model, artifact)
  if canonical != "" {
    match chat_for_session(model, canonical) {
      Some(chat) => return chat.id
      None => ()
    }
  }
  ""
}

///|
fn artifact_link_lines(
  model : Model,
  artifact : @contracts.ArtifactRecord,
) -> Array[String] {
  let lines : Array[String] = []
  let chat_id = artifact_link_chat(model, artifact)
  let canonical = artifact_link_session(model, artifact)
  let runtime = artifact.session_id
  if artifact.run_id != "" {
    lines.push(
      tr(model.lang, "Run · ", "运行 · ") +
      artifact.run_id +
      (if canonical == "" {
        ""
      } else {
        tr(model.lang, " · AgentSession · ", " · 智能体会话 · ") + canonical
      }),
    )
  } else if canonical != "" {
    lines.push(chat_link_session_line(model, canonical))
  } else if runtime != "" {
    lines.push(
      tr(model.lang, "Runtime session · ", "运行时会话 · ") +
      runtime +
      tr(
        model.lang,
        " · no canonical AgentSession yet",
        " · 尚未映射智能体会话",
      ),
    )
  }
  if runtime != "" && canonical != "" && runtime != canonical {
    lines.push(
      tr(model.lang, "Runtime handle ", "运行时句柄 ") +
      runtime +
      tr(model.lang, " → AgentSession ", " → 智能体会话 ") +
      canonical,
    )
  }
  if chat_id != "" {
    lines.push(
      tr(model.lang, "Chat · ", "对话 · ") + chat_title_for_id(model, chat_id),
    )
  }
  lines
}

///|
fn artifact_link_msg(model : Model, artifact : @contracts.ArtifactRecord) -> Msg {
  let chat_id = artifact_link_chat(model, artifact)
  let canonical = artifact_link_session(model, artifact)
  chat_boundary_msg(chat_id, canonical)
}

///|
/// Bot shared memory (`bot.memory.read` / `bot.memory.write`, ADR-0017 §5.1).
/// The host owns the Bot's one MEMORY.md, its digest, redaction and audit diff;
/// the window holds the loaded content plus the draft being edited. A draft
/// different from `content` is unsaved, and `digest` stays the base the draft
/// was loaded from so a stale save is refused instead of overwriting another
/// window's write.

///|
pub(all) struct BotMemoryState {
  bot_id : String
  content : String
  digest : String
  draft : String
  loaded : Bool
  error : String
  saving : Bool
  /// Draft submitted by the in-flight save, so its answer never overwrites
  /// edits typed while the request was running.
  saving_draft : String
  notice : String
  notice_warning : Bool
}

///|
pub fn BotMemoryState::new() -> BotMemoryState {
  {
    bot_id: "",
    content: "",
    digest: "",
    draft: "",
    loaded: false,
    error: "",
    saving: false,
    saving_draft: "",
    notice: "",
    notice_warning: false,
  }
}

///|
/// Lines a reader can recognize as remembered facts: Markdown headings and
/// blank lines are skipped, list markers are stripped, and the result keeps the
/// host's order. The rail and the tab count read the same entries.
fn bot_memory_entry(line : String) -> String {
  let trimmed = line.trim().to_owned()
  if trimmed == "" || trimmed.has_prefix("#") || trimmed == "---" ||
    trimmed == "***" {
    return ""
  }
  let mut entry = trimmed
  let markers : Array[String] = ["- ", "* ", "+ ", "• "]
  for marker in markers {
    if entry.has_prefix(marker) {
      entry = entry[marker.length():].trim().to_owned()
    }
  }
  entry
}

///|
fn bot_memory_entries(content : String) -> Array[String] {
  let entries : Array[String] = []
  for raw in content.split("\n") {
    let entry = bot_memory_entry(raw.trim().to_owned())
    if entry != "" {
      entries.push(entry)
    }
  }
  entries
}

///|
/// Start or keep one Bot's memory state. A same-Bot refresh keeps the loaded
/// editor content visible until the host answers; switching Bots drops the old
/// Bot's draft instead of painting it under a new name.
fn bot_memory_begin(model : Model, bot_id : String) -> BotMemoryState {
  if model.bot_memory.bot_id == bot_id &&
    model.bot_memory.loaded &&
    model.bot_memory.error == "" {
    model.bot_memory
  } else {
    { ..BotMemoryState::new(), bot_id }
  }
}

///|
/// A legacy fallback Bot has no host projection, so its rail states an empty
/// memory rather than waiting forever for an answer.
fn bot_memory_without_host(bot_id : String) -> BotMemoryState {
  { ..BotMemoryState::new(), bot_id, loaded: true, error: "" }
}

///|
fn bot_memory_is_current(model : Model, bot_id : String) -> Bool {
  let target = if model.bot_memory.bot_id != "" {
    model.bot_memory.bot_id
  } else {
    active_bot_identity(model).id
  }
  target != "" && bot_id == target
}

///|
/// The memory state the open Bot can paint. A fallback Bot states an empty
/// memory; a Bot whose answer has not arrived yet shows loading instead of
/// another Bot's content.
fn bot_memory_for(model : Model, bot : BotIdentity) -> BotMemoryState {
  if bot.is_fallback || bot.id == "" {
    return bot_memory_without_host(bot.id)
  }
  if model.bot_memory.bot_id == bot.id {
    return model.bot_memory
  }
  BotMemoryState::new()
}

///|
fn bot_memory_loaded_update(
  model : Model,
  bot_id : String,
  result : @contracts.BotMemoryReadResult,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  if !bot_memory_is_current(model, bot_id) || result.bot_id != bot_id {
    return (model, none)
  }
  let state = model.bot_memory
  let next = if !state.loaded {
    {
      ..state,
      bot_id,
      content: result.content,
      digest: result.digest,
      draft: result.content,
      loaded: true,
      error: "",
      notice: "",
      notice_warning: false,
    }
  } else if state.draft == state.content {
    {
      ..state,
      bot_id,
      content: result.content,
      digest: result.digest,
      draft: result.content,
      loaded: true,
      error: "",
    }
  } else if result.content == state.content && result.digest == state.digest {
    { ..state, loaded: true, error: "" }
  } else {
    // A refresh found newer host memory while a draft is dirty. Keep the old
    // base and the draft visible; Save will refuse as stale instead of
    // silently overwriting the version the owner has not seen yet.
    {
      ..state,
      loaded: true,
      error: "",
      notice: tr(
        model.lang,
        "Memory changed on the host. Refresh to load it; your draft was kept.",
        "主机上的记忆已更新。刷新可载入最新内容；当前草稿已保留。",
      ),
      notice_warning: true,
    }
  }
  ({ ..model, bot_memory: next }, none)
}

///|
fn bot_memory_read_error_update(
  model : Model,
  bot_id : String,
  message : String,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  if !bot_memory_is_current(model, bot_id) {
    return (model, none)
  }
  let state = model.bot_memory
  let has_loaded = state.loaded && state.digest != ""
  let next = if has_loaded {
    { ..state, error: message }
  } else {
    {
      ..state,
      bot_id,
      loaded: true,
      error: message,
      saving: false,
      saving_draft: "",
      notice: "",
      notice_warning: false,
    }
  }
  ({ ..model, bot_memory: next }, none)
}

///|
fn bot_memory_draft_update(
  model : Model,
  text : String,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  let state = model.bot_memory
  if state.bot_id == "" || !state.loaded ||
    (state.error != "" && state.digest == "") {
    return (model, none)
  }
  let dirty = text != state.content
  let keep_warning = state.notice_warning &&
    state.error == "" &&
    state.notice != ""
  let notice = if dirty {
    if keep_warning {
      state.notice
    } else {
      tr(model.lang, "Unsaved changes", "未保存的改动")
    }
  } else {
    ""
  }
  (
    {
      ..model,
      bot_memory: {
        ..state,
        draft: text,
        notice,
        notice_warning: if dirty { keep_warning } else { false },
      },
    },
    none,
  )
}

///|
fn bot_memory_save_update(model : Model) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  let state = model.bot_memory
  if state.bot_id == "" || !state.loaded || state.saving ||
    !bot_projection_exists(model, state.bot_id) ||
    (state.error != "" && state.digest == "") {
    return (model, none)
  }
  let draft = state.draft
  (
    {
      ..model,
      bot_memory: {
        ..state,
        saving: true,
        saving_draft: draft,
        notice: tr(model.lang, "Saving…", "正在保存…"),
        notice_warning: false,
      },
    },
    [BotMemoryWrite(state.bot_id, draft, state.digest)],
  )
}

///|
fn bot_memory_refresh_update(
  model : Model,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  let state = model.bot_memory
  if state.saving {
    return (model, none)
  }
  let bot_id = if state.bot_id != "" {
    state.bot_id
  } else if model.selected_bot != "" {
    model.selected_bot
  } else {
    active_bot_identity(model).id
  }
  if bot_id == "" || !bot_projection_exists(model, bot_id) {
    return (model, none)
  }
  (
    {
      ..model,
      bot_memory: {
        ..BotMemoryState::new(),
        bot_id,
      },
    },
    [BotMemoryRead(bot_id)],
  )
}

///|
fn bot_memory_saved_update(
  model : Model,
  bot_id : String,
  result : @contracts.BotMemoryWriteResult,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  if !bot_memory_is_current(model, bot_id) || result.bot_id != bot_id {
    return (model, none)
  }
  let state = model.bot_memory
  let still_submitted = state.draft == state.saving_draft
  let notice = if still_submitted {
    if result.redacted {
      tr(
        model.lang,
        "Saved. Secret-shaped text was redacted.",
        "已保存。疑似密钥的内容已脱敏。",
      )
    } else {
      tr(model.lang, "Saved.", "已保存。")
    }
  } else if result.redacted {
    tr(
      model.lang,
      "Saved the previous draft, with secret-shaped text redacted. Newer edits still need saving.",
      "已保存上一版草稿，并脱敏了疑似密钥。更新的改动仍需保存。",
    )
  } else {
    tr(
      model.lang,
      "Saved the previous draft. Newer edits still need saving.",
      "已保存上一版草稿。更新的改动仍需保存。",
    )
  }
  let next = BotMemoryState::{
    bot_id,
    content: result.content,
    digest: result.digest,
    draft: if still_submitted { result.content } else { state.draft },
    loaded: true,
    error: "",
    saving: false,
    saving_draft: "",
    notice,
    notice_warning: result.redacted || !still_submitted,
  }
  ({ ..model, bot_memory: next }, none)
}

///|
fn bot_memory_write_error_update(
  model : Model,
  bot_id : String,
  message : String,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  if !bot_memory_is_current(model, bot_id) {
    return (model, none)
  }
  let state = model.bot_memory
  let lower = message.to_lower()
  let conflict = lower.contains("bot memory changed") ||
    lower.contains("memory changed")
  let notice = if conflict {
    tr(
      model.lang,
      "Another window saved newer memory. Refresh to load it before saving again.",
      "其他窗口已保存更新的记忆。刷新载入后再保存。",
    )
  } else {
    message
  }
  (
    {
      ..model,
      bot_memory: {
        ..state,
        saving: false,
        saving_draft: "",
        notice,
        notice_warning: true,
      },
    },
    none,
  )
}

///|
/// One remembered fact in the Bot home rail: an ink dot with a quiet text line,
/// mirroring the wireframe's `.mem` list.
fn bot_memory_preview_row(entry : String, width : Double) -> @moui.View[Msg] {
  let text_width = (width - 12.0).max(48.0)
  @views.padding_edges(
    @views.row(
      [
        @views.container(
          @views.empty(),
          width=4.0,
          height=4.0,
          background=ui_ink(),
          corner_radius=2.0,
          padding=0.0,
        ),
        @views.text(
          ui_truncate(entry, text_width - 8.0, 12.0),
          width=text_width,
          align=@core.TextAlign::TextStart,
          wrap=false,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_muted()),
      ],
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=width),
    top=4.0,
    right=0.0,
    bottom=4.0,
    left=0.0,
  )
}

///|
/// The Bot home rail's 记忆 block: count, up to three remembered lines, honest
/// loading/empty/error states, and the link into the Memory tab.
fn bot_memory_rail_views(
  model : Model,
  bot : BotIdentity,
  inner : Double,
) -> Array[@moui.View[Msg]] {
  let lang = model.lang
  let memory = bot_memory_for(model, bot)
  let entries = bot_memory_entries(memory.content)
  let views : Array[@moui.View[Msg]] = []
  let header : Array[@moui.View[Msg]] = [
    work_block_label(tr(lang, "Memory", "记忆")),
  ]
  if memory.loaded && memory.error == "" && !bot.is_fallback {
    header.push(
      @views.text(
        entries.length().to_string(),
        align=@core.TextAlign::TextStart,
      )
      .font(ui_font(12.0, 500))
      .foreground(ui_muted()),
    )
  }
  views.push(
    @views.padding_edges(
      @views.row(header, spacing=8.0, align=@style.CrossAlign::Center),
      top=0.0,
      right=0.0,
      bottom=8.0,
      left=0.0,
    ),
  )
  if memory.error != "" {
    views.push(
      @views.text(
        ui_truncate(memory.error, inner, 12.0),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  } else if !memory.loaded {
    views.push(
      work_line(
        tr(lang, "Loading shared memory...", "正在加载共享记忆..."),
        inner,
      ),
    )
  } else if bot.is_fallback {
    views.push(
      work_line(
        tr(
          lang,
          "This legacy Bot has no shared memory.",
          "旧式 Bot 没有共享记忆。",
        ),
        inner,
      ),
    )
  } else if entries.is_empty() {
    views.push(work_line(tr(lang, "No shared memory yet.", "还没有共享记忆。"), inner))
  } else {
    let shown = if entries.length() > 3 { 3 } else { entries.length() }
    for index in 0..<shown {
      views.push(bot_memory_preview_row(entries[index], inner))
    }
    if entries.length() > shown {
      let extra = entries.length() - shown
      views.push(
        work_line(
          "+" +
          extra.to_string() +
          tr(lang, " more", " 条未显示"),
          inner,
        ),
      )
    }
  }
  views.push(
    @views.padding_edges(
      ui_ghost_small(
        tr(lang, "View and edit", "查看和编辑"),
        SelectBotTab(BotMemory),
      ),
      top=8.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
    ),
  )
  views
}

///|
fn bot_memory_editor_height() -> Double {
  (bot_tab_scroll_height() - 120.0).max(220.0)
}

///|
/// The Memory tab: the owner-facing editor for the Bot's shared MEMORY.md.
/// Saving goes through `bot.memory.write` with the loaded digest as base; the
/// host redacts secret-shaped text and refuses stale saves.
fn bot_memory_tab(model : Model, bot : BotIdentity) -> @moui.View[Msg] {
  let lang = model.lang
  let memory = bot_memory_for(model, bot)
  let inner = bot_page_inner_width()
  let projected = bot_projection_exists(model, bot.id) && !bot.is_fallback
  let actions : Array[@moui.View[Msg]] = [
    @views.text(
      tr(lang, "Memory", "记忆"),
      align=@core.TextAlign::TextStart,
    ).font(ui_font(13.0, 620)).foreground(ui_text_color()),
    @views.spacer(weight=1.0),
    @views.text(bot.name, align=@core.TextAlign::TextEnd)
    .font(ui_font(12.0, 400))
    .foreground(ui_muted()),
  ]
  if projected {
    actions.push(ui_ghost_small(tr(lang, "Refresh", "刷新"), BotMemoryRefresh))
    actions.push(
      ui_primary(
        if memory.saving {
          tr(lang, "Saving…", "正在保存…")
        } else {
          tr(lang, "Save memory", "保存记忆")
        },
        BotMemorySave,
      ),
    )
  }
  let rows : Array[@moui.View[Msg]] = [
    @views.row(
      actions,
      spacing=8.0,
      align=@style.CrossAlign::Center,
    ).frame(width=inner),
  ]
  if !projected {
    rows.push(
      @views.text(
        tr(
          lang,
          "Shared memory belongs to Bots projected by this host. This legacy identity has no memory file.",
          "共享记忆属于此主机投影的 Bot。这个旧式身份没有记忆文件。",
        ),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else if memory.error != "" && memory.digest == "" {
    rows.push(
      @views.text(
        memory.error,
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_danger()),
    )
  } else if !memory.loaded {
    rows.push(
      @views.text(
        tr(
          lang,
          "Loading shared memory from the host...",
          "正在从主机加载共享记忆...",
        ),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
  } else {
    rows.push(
      @views.text(
        tr(
          lang,
          "Every Agent of this Bot reads this shared memory when its session starts. Saving writes the host's Bot MEMORY.md as an audited diff.",
          "此 Bot 的每个 Agent 在会话开始时都会读取这份共享记忆。保存会把内容作为可审计的差异写入主机的 Bot MEMORY.md。",
        ),
        width=inner,
        align=@core.TextAlign::TextStart,
        wrap=true,
      )
      .font(ui_font(12.0, 400))
      .foreground(ui_muted()),
    )
    if memory.error != "" {
      rows.push(
        @views.text(
          memory.error,
          width=inner,
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(ui_danger()),
      )
    }
    let editor_height = bot_memory_editor_height()
    let editor = @richtext.controlled_markdown_editor(
      value=memory.draft,
      on_input=fn(value) { BotMemoryDraft(value) },
      placeholder=tr(
        lang,
        "Write what this Bot's Agents should remember across sessions, in Markdown.",
        "用 Markdown 写下这个 Bot 的 Agent 跨会话要记住的内容。",
      ),
      size=@core.Size::new(width=inner, height=editor_height),
      font=ui_font(12.5, 400),
      foreground=ui_text_color(),
      placeholder_color=ui_dim(),
      background=@core.Brush::solid(ui_surface_alt()),
      border=Some(ui_edge(ui_border())),
      focused_border=Some(ui_edge(ui_accent())),
      cursor_color=ui_accent(),
      corner_radius=4.0,
      key=Some("bot-memory-editor:" + bot.id),
    )
    rows.push(
      @views.container(
        editor,
        width=inner,
        height=editor_height,
        background=clear_color(),
        padding=0.0,
      ),
    )
    if memory.notice != "" {
      rows.push(
        @views.text(
          memory.notice,
          width=inner,
          align=@core.TextAlign::TextStart,
          wrap=true,
        )
        .font(ui_font(12.0, 400))
        .foreground(if memory.notice_warning { ui_warning() } else { ui_muted() }),
      )
    }
  }
  @views.container(
    @views.padding_edges(
      @views.scroll_view(
        @views.column(rows, spacing=10.0, align=@style.CrossAlign::Start).frame(
          width=inner,
        ),
        width=bot_page_scroll_width(),
        height=bot_tab_scroll_height(),
        request=@core.ScrollRequest::new(
          id=model.scroll_epoch + 305,
          offset=@core.Point::new(x=0.0, y=0.0),
        ),
        shows_indicator=true,
      ),
      top=16.0,
      right=4.0,
      bottom=16.0,
      left=20.0,
    ),
    width=ui_main_width.val,
    height=bot_body_height(),
    background=clear_color(),
    padding=0.0,
  )
}

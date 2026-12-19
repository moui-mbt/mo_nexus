///|
/// Host triggers → the automation rows a Bot home reads. The host owns the
/// records and their lifecycle; this file only turns a TriggerRecord into
/// localized copy and narrows the list to the Agents a Bot owns.

///|
/// The host's trigger `name` is a lowercase config slug (`pricing-page-watch`),
/// while scene fixtures may carry a display name already. Slugs are humanized
/// for the row heading so a real host projection reads like the wireframe, not
/// like an identifier.
fn trigger_name_is_slug(name : String) -> Bool {
  for ch in name {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
fn trigger_humanize_slug(name : String) -> String {
  let out = StringBuilder()
  for ch in name {
    if ch == '-' || ch == '_' {
      out.write_char(' ')
    } else {
      out.write_char(ch)
    }
  }
  let joined = out.to_string().trim().to_owned()
  let chars = joined.to_array()
  if chars.is_empty() {
    return ""
  }
  let first = String::from_array(chars[0:1]).to_upper()
  if chars.length() == 1 {
    return first
  }
  first + String::from_array(chars[1:chars.length()])
}

///|
fn trigger_title(lang : Lang, record : @contracts.TriggerRecord) -> String {
  let name = record.name.trim().to_owned()
  if name != "" {
    if trigger_name_is_slug(name) {
      let humanized = trigger_humanize_slug(name)
      if humanized != "" {
        return humanized
      }
    }
    return name
  }
  let template = record.target.title_template.trim().to_owned()
  if template != "" {
    return template
  }
  tr(lang, "Untitled automation", "未命名自动化")
}

///|
fn trigger_zone(record : @contracts.TriggerRecord) -> String {
  let resolved = record.resolved_tz.trim().to_owned()
  if resolved != "" {
    return resolved
  }
  record.source.timezone.trim().to_owned()
}

///|
fn trigger_zone_suffix(zone : String) -> String {
  if zone == "" || zone == "UTC" {
    ""
  } else {
    " (" + zone + ")"
  }
}

///|
fn weekday_name(lang : Lang, weekday : Int) -> String? {
  let english = match weekday {
    1 => Some("Monday")
    2 => Some("Tuesday")
    3 => Some("Wednesday")
    4 => Some("Thursday")
    5 => Some("Friday")
    6 => Some("Saturday")
    7 => Some("Sunday")
    _ => None
  }
  let chinese = match weekday {
    1 => Some("一")
    2 => Some("二")
    3 => Some("三")
    4 => Some("四")
    5 => Some("五")
    6 => Some("六")
    7 => Some("日")
    _ => None
  }
  if lang == Chinese {
    chinese
  } else {
    english
  }
}

///|
fn trigger_cadence_text(
  lang : Lang,
  record : @contracts.TriggerRecord,
) -> String {
  let source = record.source
  match record.kind {
    @contracts.TRIGGER_TYPE_SCHEDULE => {
      let kind = source.schedule_kind.trim().to_owned()
      match kind {
        @contracts.TRIGGER_SCHEDULE_KIND_EVERY => {
          let minutes = source.interval_minutes
          if minutes <= 0 {
            tr(lang, "Every interval", "按间隔")
          } else if minutes == 1 {
            tr(lang, "Every minute", "每分钟")
          } else if minutes == 60 {
            tr(lang, "Every hour", "每小时")
          } else if minutes % 60 == 0 {
            let hours = minutes / 60
            if lang == Chinese {
              "每 " + hours.to_string() + " 小时"
            } else {
              "Every " + hours.to_string() + " hours"
            }
          } else if lang == Chinese {
            "每 " + minutes.to_string() + " 分钟"
          } else {
            "Every " + minutes.to_string() + " min"
          }
        }
        @contracts.TRIGGER_SCHEDULE_KIND_DAILY => {
          let at = source.at.trim().to_owned()
          let base = if at == "" {
            tr(lang, "Daily", "每天")
          } else if lang == Chinese {
            "每天 " + at
          } else {
            "Daily " + at
          }
          base + trigger_zone_suffix(trigger_zone(record))
        }
        @contracts.TRIGGER_SCHEDULE_KIND_WEEKLY => {
          let at = source.at.trim().to_owned()
          let base = match weekday_name(lang, source.weekday) {
            Some(day) =>
              if lang == Chinese {
                "每周" + day + (if at == "" { "" } else { " " + at })
              } else {
                "Every " +
                day +
                (if at == "" { "" } else { " at " + at })
              }
            None => tr(lang, "Weekly", "每周")
          }
          base + trigger_zone_suffix(trigger_zone(record))
        }
        _ => tr(lang, "Schedule", "定时")
      }
    }
    @contracts.TRIGGER_TYPE_EVENT => {
      let event_type = source.event_type.trim().to_owned()
      let base = if event_type == "" {
        tr(lang, "On an event", "事件触发")
      } else if lang == Chinese {
        "事件：" + event_type
      } else {
        "On " + event_type
      }
      let prefix = source.subject_prefix.trim().to_owned()
      if prefix == "" {
        base
      } else if lang == Chinese {
        base + " · 主题 " + prefix
      } else {
        base + " · subject " + prefix
      }
    }
    @contracts.TRIGGER_TYPE_WEBHOOK =>
      tr(lang, "Incoming webhook", "传入 Webhook")
    _ => {
      let kind = record.kind.trim().to_owned()
      if kind == "" {
        tr(lang, "Trigger", "触发器")
      } else {
        kind
      }
    }
  }
}

///|
fn trigger_target_hint(
  lang : Lang,
  record : @contracts.TriggerRecord,
) -> String {
  let target = record.target
  let template = target.title_template.trim().to_owned()
  let title = trigger_title(lang, record)
  if template == "" {
    if target.start_run {
      tr(lang, "Creates and starts a Task", "创建并启动任务")
    } else {
      tr(lang, "Creates a Task", "创建任务")
    }
  } else if template == title {
    // The row heading already names the Task; repeating it adds noise.
    if target.start_run {
      tr(lang, "Starts a Run", "自动开始运行")
    } else {
      tr(lang, "Creates a Task", "创建任务")
    }
  } else {
    let base = if lang == Chinese {
      "创建「" + template + "」"
    } else {
      "Creates \"" + template + "\""
    }
    if target.start_run {
      base + tr(lang, " then starts a Run", "，然后启动运行")
    } else {
      base
    }
  }
}

///|
fn trigger_load_error_disabled(message : String) -> Bool {
  message.contains("triggers are disabled")
}

///|
fn trigger_load_error_text(lang : Lang, message : String) -> String {
  if trigger_load_error_disabled(message) {
    tr(lang, "Automations are turned off on this host.", "主机未开启自动化。")
  } else {
    tr(lang, "Automations could not load: ", "自动化加载失败：") + message
  }
}

///|
/// One trigger's presentation, shared by the Bot home automations and the
/// top-level Automations page so both surfaces agree on title, cadence, hint
/// and derived state.
fn automation_of(
  lang : Lang,
  record : @contracts.TriggerRecord,
  now_ms : Int64,
) -> BotAutomation {
  {
    id: record.id,
    title: trigger_title(lang, record),
    cadence: trigger_cadence_text(lang, record),
    hint: trigger_target_hint(lang, record),
    state: @contracts.trigger_state_of(record, now_ms),
    agent_id: record.target.agent_id.trim().to_owned(),
    kind: record.kind,
  }
}

///|
fn automations_from_triggers(
  lang : Lang,
  records : Array[@contracts.TriggerRecord],
  now_ms : Int64,
) -> Array[BotAutomation] {
  let out : Array[BotAutomation] = []
  for record in records {
    out.push(automation_of(lang, record, now_ms))
  }
  out
}

///|
fn trigger_by_id(
  records : Array[@contracts.TriggerRecord],
  id : String,
) -> @contracts.TriggerRecord? {
  for record in records {
    if record.id == id {
      return Some(record)
    }
  }
  None
}

///|
/// Replace the matching trigger row with the host's updated record, or append
/// it when the projection has not seen it yet.
fn triggers_with(
  records : Array[@contracts.TriggerRecord],
  record : @contracts.TriggerRecord,
) -> Array[@contracts.TriggerRecord] {
  let out : Array[@contracts.TriggerRecord] = []
  let mut replaced = false
  for existing in records {
    if existing.id == record.id {
      out.push(record)
      replaced = true
    } else {
      out.push(existing)
    }
  }
  if !replaced {
    out.push(record)
  }
  out
}

///|
/// A disabled trigger whose expiry already passed cannot be re-enabled: the
/// host rejects an enabled trigger with a past expires_at.
fn trigger_disabled_expired(
  record : @contracts.TriggerRecord,
  now_ms : Int64,
) -> Bool {
  !record.enabled && @contracts.trigger_is_expired_at(record.expires_at, now_ms)
}

///|
fn trigger_state_counts(
  records : Array[@contracts.TriggerRecord],
  now_ms : Int64,
) -> (Int, Int, Int) {
  let mut active = 0
  let mut disabled = 0
  let mut expired = 0
  for record in records {
    match @contracts.trigger_state_of(record, now_ms) {
      @contracts.TRIGGER_STATE_ACTIVE => active = active + 1
      @contracts.TRIGGER_STATE_DISABLED => disabled = disabled + 1
      @contracts.TRIGGER_STATE_EXPIRED => expired = expired + 1
      _ => ()
    }
  }
  (active, disabled, expired)
}

///|
fn trigger_summary_text(
  lang : Lang,
  records : Array[@contracts.TriggerRecord],
  now_ms : Int64,
) -> String {
  let (active, disabled, expired) = trigger_state_counts(records, now_ms)
  let parts : Array[String] = []
  parts.push(active.to_string() + tr(lang, " active", " 个活跃"))
  if disabled > 0 {
    parts.push(disabled.to_string() + tr(lang, " disabled", " 个已停用"))
  }
  if expired > 0 {
    parts.push(expired.to_string() + tr(lang, " expired", " 个已过期"))
  }
  parts.join(" · ")
}

///|
/// The automations a real Bot owns: a trigger belongs to a Bot when its target
/// Agent is one of the Agents the host projects for that Bot. A legacy
/// fallback identity has no Agent catalog, so it owns nothing here.
fn bot_automations_for(model : Model, bot : BotIdentity) -> Array[BotAutomation] {
  let out : Array[BotAutomation] = []
  if bot.is_fallback || bot.id == "" || !bot_agents_loaded_for(model, bot.id) {
    return out
  }
  for automation in model.automations {
    if automation.agent_id == "" {
      continue
    }
    let mut owned = false
    for agent in model.bot_agents {
      if agent.id == automation.agent_id && agent.bot_id == bot.id {
        owned = true
      }
    }
    if owned {
      out.push(automation)
    }
  }
  out
}

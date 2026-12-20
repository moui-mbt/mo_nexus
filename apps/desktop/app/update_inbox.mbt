///|
/// Inbox reducers, extracted from `update_full` (stage 1 of
/// `docs/refactor-desktop-reducer.md`). Same signature as `update_search` so the
/// router only dispatches, and `_ => (model, none)` covers messages it does not
/// own.
fn update_inbox(
  model : Model,
  msg : Msg,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  match msg {
    InboxRefresh => (model, [DecisionList(""), TeamList])
    InboxDecisions(records) => {
      let mut needs = 0
      let mut waiting = 0
      let mut handled = 0
      for record in records {
        let bucket = inbox_bucket_of(record)
        if bucket == @contracts.INBOX_NEEDS_YOU {
          needs = needs + 1
        } else if bucket == @contracts.INBOX_WAITING {
          waiting = waiting + 1
        } else {
          handled = handled + 1
        }
      }
      // A refreshed pending list that no longer carries the open Decision
      // means it was answered or handled; close the sheet instead of leaving
      // it pointing at a record the inbox no longer has.
      let open_decision = if model.inbox.open_decision == "" {
        ""
      } else {
        let mut still_listed = false
        for record in records {
          if record.id == model.inbox.open_decision {
            still_listed = true
          }
        }
        if still_listed {
          model.inbox.open_decision
        } else {
          ""
        }
      }
      let updated_decisions = records
      let mut target_bot = model.inbox.target_bot
      let mut target_picker_open = model.inbox.target_picker_open
      if open_decision == "" || open_decision != model.inbox.open_decision {
        target_bot = ""
        target_picker_open = false
      } else if target_bot != "" {
        let mut open_record : @contracts.DecisionRecord? = None
        for record in updated_decisions {
          if record.id == open_decision {
            open_record = Some(record)
          }
        }
        match open_record {
          Some(record) =>
            if !project_access_target_valid(model, record, target_bot) {
              target_bot = ""
              target_picker_open = false
            }
          None => {
            target_bot = ""
            target_picker_open = false
          }
        }
      }
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            decisions: records,
            open_decision,
            target_bot,
            target_picker_open,
            message: tr(model.lang, "needs you: ", "需要你：") +
            needs.to_string() +
            tr(model.lang, " · waiting: ", " · 等待中：") +
            waiting.to_string() +
            tr(model.lang, " · handled: ", " · 已处理：") +
            handled.to_string(),
          },
        },
        none,
      )
    }
    InboxText(value) =>
      ({ ..model, inbox: { ..model.inbox, text: value, }, }, none)
    InboxOpenDecision(decision_id) => {
      let exists = inbox_decision_by_id(model, decision_id) is Some(_)
      if exists {
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              open_decision: decision_id,
              target_bot: "",
              target_picker_open: false,
              message: "",
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              open_decision: decision_id,
              target_bot: "",
              target_picker_open: false,
              message: tr(
                model.lang,
                "Decision not loaded yet.",
                "决策尚未加载。",
              ),
            },
          },
          [DecisionList("")],
        )
      }
    }
    InboxCloseDecision =>
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            open_decision: "",
            target_bot: "",
            target_picker_open: false,
          },
        },
        none,
      )
    InboxTargetBot(bot_id) => {
      let decision = inbox_decision_by_id(model, model.inbox.open_decision)
      let allowed = match decision {
        Some(record) =>
          bot_id != "" &&
          decision_is_project_access_revoked(record) &&
          project_access_target_valid(model, record, bot_id)
        None => false
      }
      if allowed {
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              target_bot: bot_id,
              target_picker_open: false,
              message: "",
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              target_bot: if bot_id == "" {
                ""
              } else {
                model.inbox.target_bot
              },
              target_picker_open: false,
              message: if bot_id == "" {
                ""
              } else {
                tr(
                  model.lang,
                  "This Bot is not an authorized target for add_participant.",
                  "此 Bot 不是添加参与者的授权目标。",
                )
              },
            },
          },
          none,
        )
      }
    }
    InboxTargetPicker(open) => {
      let decision = inbox_decision_by_id(model, model.inbox.open_decision)
      let candidate_exists = match decision {
        Some(record) =>
          decision_is_project_access_revoked(record) &&
          !project_access_target_candidates(model, record).is_empty()
        None => false
      }
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            target_picker_open: open && candidate_exists,
          },
        },
        none,
      )
    }
    InboxAnswer(decision_id, option_id) =>
      inbox_answer_decision(model, decision_id, option_id, "")
    InboxSubmitText(decision_id) => {
      let text = model.inbox.text.trim().to_owned()
      if text == "" {
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              message: tr(
                model.lang,
                "Type an answer in Answer text first.",
                "请先在回答文本中填写回答。",
              ),
            },
          },
          none,
        )
      } else {
        let (answered, commands) = inbox_answer_decision(
          { ..model, inbox: { ..model.inbox, text: "" } },
          decision_id,
          "",
          text,
        )
        (
          {
            ..answered,
            inbox: {
              ..answered.inbox,
              message: tr(
                model.lang,
                "answering with text...",
                "正在用文本回答...",
              ),
            },
          },
          commands,
        )
      }
    }
    WorkAnswer(decision_id, option_id) =>
      inbox_answer_decision(model, decision_id, option_id, "")
    _ => (model, none)
  }
}

///|
/// One Decision answer path shared by Inbox sheet cards and Bot-home rows.
/// `add_participant` on a `project_access_revoked` Decision never sends an
/// empty `target_bot_id` (ADR-0024 §6): it requires an authorized target chosen
/// from owner-visible active Project members or existing active participants.
fn inbox_answer_decision(
  model : Model,
  decision_id : String,
  option_id : String,
  text : String,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  if option_id == "add_participant" {
    match inbox_decision_by_id(model, decision_id) {
      None => {
        let hint = tr(
          model.lang,
          "Decision is not loaded yet; refresh the Inbox before adding a participant.",
          "决策尚未加载；添加参与者前请先刷新收件箱。",
        )
        return (
          {
            ..model,
            inbox: {
              ..model.inbox,
              open_decision: decision_id,
              target_bot: "",
              target_picker_open: false,
              message: hint,
            },
          },
          [DecisionList("")],
        )
      }
      Some(record) =>
        if decision_is_project_access_revoked(record) {
          let candidates = project_access_target_candidates(model, record)
          if candidates.is_empty() {
            let hint = tr(
              model.lang,
              "No authorized target Bot is available. Add an active Project membership for another Bot, archive the Chat, or regrant access.",
              "没有可用的授权目标 Bot。请为另一个 Bot 添加有效的项目成员资格、归档对话，或恢复访问权限。",
            )
            return (
              {
                ..model,
                inbox: {
                  ..model.inbox,
                  open_decision: decision_id,
                  target_bot: "",
                  target_picker_open: false,
                  message: hint,
                },
              },
              none,
            )
          }
          if !project_access_target_valid(
            model,
            record,
            model.inbox.target_bot,
          ) {
            let hint = tr(
              model.lang,
              "Choose an authorized target Bot before adding a participant.",
              "添加参与者前请选择一个已授权的目标 Bot。",
            )
            let kept_target = if project_access_target_valid(
              model,
              record,
              model.inbox.target_bot,
            ) {
              model.inbox.target_bot
            } else {
              ""
            }
            return (
              {
                ..model,
                inbox: {
                  ..model.inbox,
                  open_decision: decision_id,
                  target_bot: kept_target,
                  target_picker_open: true,
                  message: hint,
                },
              },
              none,
            )
          }
          return (
            {
              ..model,
              inbox: {
                ..model.inbox,
                open_decision: decision_id,
                target_picker_open: false,
                message: tr(model.lang, "answering...", "正在回答..."),
              },
            },
            [
              DecisionRespond(
                decision_id,
                option_id,
                text,
                "owner",
                model.inbox.target_bot,
              ),
              DecisionList(""),
            ],
          )
        }
    }
  }
  (
    {
      ..model,
      inbox: {
        ..model.inbox,
        message: tr(model.lang, "answering...", "正在回答..."),
      },
    },
    [
      DecisionRespond(decision_id, option_id, text, "owner", ""),
      DecisionList(""),
    ],
  )
}

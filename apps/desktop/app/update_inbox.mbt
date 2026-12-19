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
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            decisions: records,
            open_decision,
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
      ({ ..model, inbox: { ..model.inbox, open_decision: "" }, }, none)
    InboxAnswer(decision_id, option_id) =>
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            message: tr(model.lang, "answering...", "正在回答..."),
          },
        },
        [DecisionRespond(decision_id, option_id, "", "owner"), DecisionList("")],
      )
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
        (
          {
            ..model,
            inbox: {
              ..model.inbox,
              text: "",
              message: tr(
                model.lang,
                "answering with text...",
                "正在用文本回答...",
              ),
            },
          },
          [
            DecisionRespond(decision_id, "", text, "owner"),
            DecisionList(""),
          ],
        )
      }
    }
    WorkAnswer(decision_id, option_id) =>
      (
        {
          ..model,
          inbox: {
            ..model.inbox,
            message: tr(model.lang, "answering...", "正在回答..."),
          },
        },
        [DecisionRespond(decision_id, option_id, "", "owner"), DecisionList("")],
      )
    _ => (model, none)
  }
}

///|
/// Human-readable status, kind and option labels shared by every desktop
/// surface. The host keeps machine tokens on the wire; the presentation layer
/// translates them into one consistent vocabulary for the active language.
pub fn status_label_in(status : String, lang : Lang) -> String {
  match status {
    "draft" => tr(lang, "Draft", "草稿")
    "planned" => tr(lang, "Planned", "已计划")
    "ready" => tr(lang, "Ready", "就绪")
    "running" => tr(lang, "Running", "进行中")
    "waiting_approval" => tr(lang, "Needs approval", "等你批准")
    "waiting_owner" => tr(lang, "Needs you", "等你处理")
    "waiting_input" => tr(lang, "Waiting for input", "等待输入")
    "waiting_decision" => tr(lang, "Waiting for decision", "等待决策")
    "blocked" => tr(lang, "Blocked", "受阻")
    "failed" => tr(lang, "Failed", "失败")
    "succeeded" => tr(lang, "Done", "已完成")
    "cancelled" => tr(lang, "Cancelled", "已取消")
    "queued" => tr(lang, "Queued", "排队中")
    "verifying" => tr(lang, "Verifying", "验证中")
    "pending" => tr(lang, "Pending", "待处理")
    "answered" => tr(lang, "Answered", "已回答")
    "expired" => tr(lang, "Expired", "已过期")
    "disabled" => tr(lang, "Disabled", "已停用")
    "active" => tr(lang, "Active", "活跃")
    "removed" => tr(lang, "Removed", "已移除")
    "starting" => tr(lang, "Starting", "启动中")
    "idle" => tr(lang, "Idle", "空闲")
    "stopped" => tr(lang, "Stopped", "已停止")
    "exited" => tr(lang, "Exited", "已退出")
    "interrupted" => tr(lang, "Interrupted", "已中断")
    "ending" => tr(lang, "Ending", "正在结束")
    "ended" => tr(lang, "Ended", "已结束")
    "waiting" => tr(lang, "Waiting", "等待中")
    "lost" => tr(lang, "Lost", "失联")
    "degraded" => tr(lang, "Degraded", "降级")
    "online" => tr(lang, "Online", "在线")
    "offline" => tr(lang, "Offline", "离线")
    "connecting" => tr(lang, "Connecting", "连接中")
    "needs_you" => tr(lang, "Needs you", "需要你")
    "handled" => tr(lang, "Handled", "已处理")
    "suspended" => tr(lang, "Suspended", "已暂停")
    "retired" => tr(lang, "Retired", "已停用")
    "archived" => tr(lang, "Archived", "已归档")
    "available" => tr(lang, "Available", "可用")
    "closed" => tr(lang, "Closed", "已关闭")
    "verified" => tr(lang, "Verified", "已验证")
    "waived" => tr(lang, "Waived", "已豁免")
    "unverified" => tr(lang, "Unverified", "未验证")
    "unknown" => tr(lang, "Unknown", "未知")
    "stale" => tr(lang, "Stale", "已过期")
    "proposed" => tr(lang, "Proposed", "待批准")
    "approved" => tr(lang, "Approved", "已批准")
    "rejected" => tr(lang, "Rejected", "已拒绝")
    "superseded" => tr(lang, "Superseded", "已被取代")
    "withdrawn" => tr(lang, "Withdrawn", "已撤回")
    "submitted" => tr(lang, "Submitted", "已提交")
    "accepted" => tr(lang, "Accepted", "已接受")
    "not_ready" => tr(lang, "Not ready", "未就绪")
    "changes_requested" => tr(lang, "Changes requested", "待修改")
    "" => ""
    _ => status
  }
}

///|
/// Human-readable terminal reason of a Chat AgentSession. The UI keeps the
/// bare state label and appends this reason so normal end, Agent switch,
/// permission revocation and failure stay distinguishable (ADR-0017 §3.4).
pub fn session_end_reason_label_in(reason : String, lang : Lang) -> String {
  match reason {
    @contracts.AGENT_SESSION_END_REASON_PROJECT_ACCESS_REVOKED =>
      tr(lang, "Project access revoked", "项目访问已撤销")
    @contracts.AGENT_SESSION_END_REASON_CHAT_ARCHIVED =>
      tr(lang, "Chat archived", "对话已归档")
    @contracts.AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED =>
      tr(lang, "Participant removed", "参与者已移除")
    @contracts.AGENT_SESSION_END_REASON_AGENT_SWITCH =>
      tr(lang, "Agent switched", "已切换智能体")
    @contracts.AGENT_SESSION_END_REASON_HOST_RESTART =>
      tr(lang, "Host restarted", "宿主已重启")
    @contracts.AGENT_SESSION_END_REASON_HOST_RESTARTED =>
      tr(lang, "Host restarted", "宿主已重启")
    @contracts.AGENT_SESSION_END_REASON_LOST =>
      tr(lang, "Runtime lost", "运行时失联")
    @contracts.AGENT_SESSION_END_REASON_INTERRUPTED =>
      tr(lang, "Runtime interrupted", "运行时已中断")
    @contracts.AGENT_SESSION_END_REASON_CANCELLED =>
      tr(lang, "Stopped by owner", "已被所有者停止")
    @contracts.AGENT_SESSION_END_REASON_ERROR =>
      tr(lang, "Runtime error", "运行时错误")
    @contracts.AGENT_SESSION_END_REASON_EXITED =>
      tr(lang, "Runtime exited", "运行时已退出")
    @contracts.AGENT_SESSION_END_REASON_TURN_END =>
      tr(lang, "Turn finished", "本轮结束")
    "" => ""
    _ => reason
  }
}

///|
/// Task status label. Human-acceptance Tasks say "Needs review" the same way
/// the Chat acceptance bar does.
pub fn task_status_label_in(status : String, lang : Lang) -> String {
  match status {
    "draft" => tr(lang, "Draft", "草稿")
    "planned" => tr(lang, "Planned", "已计划")
    "ready" => tr(lang, "Ready", "就绪")
    "running" => tr(lang, "Running", "进行中")
    "waiting_approval" => tr(lang, "Needs review", "等你验收")
    "waiting_owner" => tr(lang, "Needs you", "等你处理")
    "blocked" => tr(lang, "Blocked", "受阻")
    "failed" => tr(lang, "Failed", "失败")
    "succeeded" => tr(lang, "Done", "已完成")
    "cancelled" => tr(lang, "Cancelled", "已取消")
    _ => status_label_in(status, lang)
  }
}

///|
/// Run status label.
pub fn run_status_label_in(status : String, lang : Lang) -> String {
  match status {
    "queued" => tr(lang, "Queued", "排队中")
    "running" => tr(lang, "Running", "进行中")
    "waiting_approval" => tr(lang, "Waiting for approval", "等待批准")
    "waiting_input" => tr(lang, "Waiting for input", "等待输入")
    "verifying" => tr(lang, "Verifying", "验证中")
    "succeeded" => tr(lang, "Done", "已完成")
    "failed" => tr(lang, "Failed", "失败")
    "cancelled" => tr(lang, "Cancelled", "已取消")
    "lost" => tr(lang, "Lost", "失联")
    _ => status_label_in(status, lang)
  }
}

///|
/// Decision kind label. English keeps the short uppercase token; Chinese spells
/// the kind out.
pub fn decision_kind_label_in(kind : String, lang : Lang) -> String {
  match kind {
    @contracts.DECISION_KIND_PERMISSION =>
      tr(lang, kind.to_upper(), "权限")
    @contracts.DECISION_KIND_READINESS =>
      tr(lang, kind.to_upper(), "就绪度")
    @contracts.DECISION_KIND_QUESTION =>
      tr(lang, kind.to_upper(), "问题")
    @contracts.DECISION_KIND_PLAN_APPROVAL =>
      tr(lang, kind.to_upper(), "计划审批")
    @contracts.DECISION_KIND_AGENT_CREATION =>
      tr(lang, kind.to_upper(), "Agent 创建")
    @contracts.DECISION_KIND_REVIEW => tr(lang, kind.to_upper(), "审阅")
    @contracts.DECISION_KIND_BUDGET => tr(lang, kind.to_upper(), "预算")
    @contracts.DECISION_KIND_MERGE_CONFLICT =>
      tr(lang, kind.to_upper(), "合并冲突")
    @contracts.DECISION_KIND_SKILL => tr(lang, kind.to_upper(), "技能")
    @contracts.DECISION_KIND_VERIFY => tr(lang, kind.to_upper(), "验证")
    @contracts.DECISION_KIND_APPROVAL => tr(lang, kind.to_upper(), "审批")
    @contracts.DECISION_KIND_RECOVERY => tr(lang, kind.to_upper(), "恢复")
    @contracts.DECISION_KIND_ENVIRONMENT_APPROVAL =>
      tr(lang, kind.to_upper(), "环境审批")
    @contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED =>
      tr(lang, kind.to_upper(), "项目访问撤销")
    _ => tr(lang, kind.to_upper(), kind)
  }
}

///|
/// Label of a Decision answer button. Option ids are stable across the host
/// and the seeded scenes; unknown ids fall back to the option name.
pub fn decision_option_label_in(
  option_id : String,
  name : String,
  lang : Lang,
) -> String {
  if lang == English {
    if name.trim() != "" {
      return name
    }
    // Answered Decision records carry option_id without the option's display
    // name. Keep the card meta readable in English instead of printing the
    // raw wire token.
    return match option_id {
      "allow" | "allow_once" | "allow_always" => "Allow"
      "reject" | "reject_once" | "reject_always" => "Reject"
      "approve" => "Approve"
      "request_changes" => "Request changes"
      "retry" => "Retry"
      "cancel" => "Cancel"
      "acknowledge" => "Acknowledge"
      "accept" => "Accept"
      "deny" => "Deny"
      "waive" => "Waive"
      "fail" => "Fail"
      "yes" => "Yes"
      "no" => "No"
      "regrant" => "Regrant access"
      "add_participant" => "Add authorized participant"
      "archive_chat" => "Archive Chat"
      _ => option_id
    }
  }
  match option_id {
    "allow" | "allow_once" | "allow_always" => "允许"
    "reject" | "reject_once" | "reject_always" => "拒绝"
    "approve" => "批准"
    "request_changes" => "要求修改"
    "retry" => "重试"
    "cancel" => "取消"
    "acknowledge" => "确认"
    "accept" => "接受"
    "deny" => "拒绝"
    "waive" => "豁免"
    "fail" => "判失败"
    "yes" => "是"
    "no" => "否"
    "regrant" => "重新授权"
    "add_participant" => "添加有权限的参与者"
    "archive_chat" => "归档对话"
    _ => if name.trim() == "" { option_id } else { name }
  }
}

///|
/// Risk level label.
pub fn risk_label_in(risk : String, lang : Lang) -> String {
  match risk {
    @contracts.RISK_LOW => tr(lang, "Low", "低")
    @contracts.RISK_MEDIUM => tr(lang, "Medium", "中")
    @contracts.RISK_HIGH => tr(lang, "High", "高")
    @contracts.RISK_CRITICAL => tr(lang, "Critical", "严重")
    "" => tr(lang, "Unknown", "未知")
    _ => risk
  }
}

///|
/// Failure kind label for Task rows.
pub fn failure_kind_label_in(kind : String, lang : Lang) -> String {
  match kind {
    "transient_exit" => tr(lang, "Transient exit", "瞬时退出")
    "timeout" => tr(lang, "Timeout", "超时")
    "lost" => tr(lang, "Lost", "失联")
    "unverifiable" => tr(lang, "Unverifiable", "无法验证")
    "policy_denied" => tr(lang, "Policy denied", "策略拒绝")
    "approval_denied" => tr(lang, "Approval denied", "审批拒绝")
    "budget_exceeded" => tr(lang, "Budget exceeded", "预算超限")
    "dependency_failed" => tr(lang, "Dependency failed", "依赖失败")
    "handoff_rejected" => tr(lang, "Handoff rejected", "交接被拒")
    "merge_conflict" => tr(lang, "Merge conflict", "合并冲突")
    "readiness_failed" => tr(lang, "Readiness failed", "就绪检查失败")
    "" => ""
    _ => blocker_label_in(kind, lang)
  }
}

///|
/// Team scheduler blocker label.
pub fn blocker_label_in(kind : String, lang : Lang) -> String {
  match kind {
    "dependency_not_ready" => tr(lang, "Dependency not ready", "依赖未就绪")
    "evidence_missing" => tr(lang, "Evidence missing", "缺少证据")
    "handoff_missing" => tr(lang, "Handoff missing", "缺少交接")
    "handoff_open_question" =>
      tr(lang, "Handoff open question", "交接有未答问题")
    "budget_unavailable" => tr(lang, "Budget unavailable", "预算不可用")
    "budget_exhausted" => tr(lang, "Budget exhausted", "预算耗尽")
    "capacity_unavailable" => tr(lang, "Capacity unavailable", "容量不可用")
    "decision_blocking" => tr(lang, "Decision blocking", "决策待处理")
    "" => ""
    _ => kind
  }
}

///|
/// Search result kind label.
pub fn entity_kind_label_in(kind : String, lang : Lang) -> String {
  match kind {
    "task" => tr(lang, "Task", "任务")
    "chat" => tr(lang, "Chat", "对话")
    "bot" => tr(lang, "Bot", "Bot")
    "decision" => tr(lang, "Decision", "决策")
    "team" => tr(lang, "Team", "团队")
    "run" => tr(lang, "Run", "运行")
    "message" => tr(lang, "Message", "消息")
    "artifact" => tr(lang, "Artifact", "产出")
    "" => ""
    _ => kind
  }
}

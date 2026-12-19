///|
test "status labels translate for Chinese and keep English wording" {
  assert_eq(status_label_in("needs_you", Chinese), "需要你")
  assert_eq(status_label_in("needs_you", English), "Needs you")
  assert_eq(status_label_in("handled", Chinese), "已处理")
  assert_eq(status_label_in("pending", Chinese), "待处理")
  assert_eq(status_label_in("answered", Chinese), "已回答")
  assert_eq(status_label_in("handoff_missing", Chinese), "handoff_missing")
  assert_eq(blocker_label_in("handoff_missing", Chinese), "缺少交接")
  assert_eq(blocker_label_in("budget_exhausted", Chinese), "预算耗尽")
  assert_eq(task_status_label_in("waiting_approval", Chinese), "等你验收")
  assert_eq(task_status_label_in("waiting_approval", English), "Needs review")
  assert_eq(task_status_label_in("running", Chinese), "进行中")
  assert_eq(run_status_label_in("queued", Chinese), "排队中")
  assert_eq(run_status_label_in("verifying", Chinese), "验证中")
}

///|
test "decision kinds, options, risks and failure kinds translate" {
  assert_eq(decision_kind_label_in("permission", Chinese), "权限")
  assert_eq(decision_kind_label_in("permission", English), "PERMISSION")
  assert_eq(decision_kind_label_in("plan_approval", Chinese), "计划审批")
  assert_eq(decision_kind_label_in("agent_creation", Chinese), "Agent 创建")
  assert_eq(decision_kind_label_in("agent_creation", English), "AGENT_CREATION")
  assert_eq(decision_kind_label_in("budget", Chinese), "预算")
  assert_eq(decision_kind_label_in("recovery", Chinese), "恢复")
  assert_eq(decision_option_label_in("allow_once", "Allow", Chinese), "允许")
  assert_eq(decision_option_label_in("allow_once", "Allow", English), "Allow")
  assert_eq(decision_option_label_in("reject", "Reject", Chinese), "拒绝")
  assert_eq(decision_option_label_in("approve", "Approve", Chinese), "批准")
  assert_eq(
    decision_option_label_in("request_changes", "Request changes", Chinese),
    "要求修改",
  )
  assert_eq(decision_option_label_in("custom", "Keep me", Chinese), "Keep me")
  assert_eq(risk_label_in("low", Chinese), "低")
  assert_eq(risk_label_in("critical", Chinese), "严重")
  assert_eq(failure_kind_label_in("policy_denied", Chinese), "策略拒绝")
  assert_eq(failure_kind_label_in("handoff_missing", Chinese), "缺少交接")
  assert_eq(failure_kind_label_in("handoff_missing", English), "Handoff missing")
  assert_eq(entity_kind_label_in("task", Chinese), "任务")
  assert_eq(entity_kind_label_in("task", English), "Task")
}

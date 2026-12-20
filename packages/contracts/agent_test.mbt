///|
/// ADR-0011 terminal mapping: `lost` and `interrupted` must stay distinct from
/// the clean `exited` state, and neither is active.
test "agent terminal state keeps lost and interrupted distinct" {
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_LOST),
    @contracts.AGENT_STATE_LOST,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_INTERRUPTED),
    @contracts.AGENT_STATE_INTERRUPTED,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_EXITED),
    @contracts.AGENT_STATE_EXITED,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_CANCELLED),
    @contracts.AGENT_STATE_STOPPED,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_ERROR),
    @contracts.AGENT_STATE_FAILED,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_END_TURN),
    @contracts.AGENT_STATE_EXITED,
  )
  assert_eq(
    @contracts.agent_terminal_state(@contracts.AGENT_STOP_HOST_RESTART),
    @contracts.AGENT_STATE_EXITED,
  )
  assert_false(@contracts.agent_state_is_active(@contracts.AGENT_STATE_LOST))
  assert_false(
    @contracts.agent_state_is_active(@contracts.AGENT_STATE_INTERRUPTED),
  )
}

///|
test "agent session end event keeps lost and interrupted distinct" {
  assert_eq(
    @contracts.agent_session_end_event(@contracts.AGENT_STOP_LOST),
    @contracts.EVENT_AGENT_SESSION_LOST,
  )
  assert_eq(
    @contracts.agent_session_end_event(@contracts.AGENT_STOP_INTERRUPTED),
    @contracts.EVENT_AGENT_SESSION_INTERRUPTED,
  )
  assert_eq(
    @contracts.agent_session_end_event(@contracts.AGENT_STOP_CANCELLED),
    @contracts.EVENT_AGENT_SESSION_STOPPED,
  )
  assert_eq(
    @contracts.agent_session_end_event(@contracts.AGENT_STOP_EXITED),
    @contracts.EVENT_AGENT_SESSION_EXITED,
  )
  assert_eq(
    @contracts.agent_session_end_event(@contracts.AGENT_STOP_ERROR),
    @contracts.EVENT_AGENT_SESSION_EXITED,
  )
}

///|
test "ADR-0024 Decision target_bot_id and routed_bot_id round-trip" {
  let target_bot_id = @contracts.new_bot_id(9_501L)
  let decision = @contracts.DecisionRecord::new(
    id="dec_p4_routing",
    kind=@contracts.DECISION_KIND_PROJECT_ACCESS_REVOKED,
    title="Project access revoked",
    detail="owner Decision detail",
    session_id="sess_p4_routing",
    agent_id="agent_p4_routing",
    options=[],
    created_at="2026-12-20T00:00:00Z",
  )
  let legacy_json = @json.parse(decision.to_json().stringify())
  let legacy_object = match @contracts.as_object(legacy_json) {
    Some(value) => value
    None => fail("DecisionRecord JSON is not an object")
  }
  match legacy_object.get("routed_bot_id") {
    Some(_) => fail("legacy DecisionRecord emitted routed_bot_id")
    None => ()
  }
  match @contracts.decision_from_json(legacy_json) {
    Some(parsed) => assert_eq(parsed.routed_bot_id, "")
    None => fail("legacy DecisionRecord did not decode")
  }
  let routed = decision.with_routed_bot(routed_bot_id=target_bot_id)
  let routed_json = @json.parse(routed.to_json().stringify())
  let routed_object = match @contracts.as_object(routed_json) {
    Some(value) => value
    None => fail("routed DecisionRecord JSON is not an object")
  }
  assert_eq(@contracts.string_field_or(routed_object, "routed_bot_id", ""), target_bot_id)
  match @contracts.decision_from_json(routed_json) {
    Some(parsed) => assert_eq(parsed.routed_bot_id, target_bot_id)
    None => fail("routed DecisionRecord did not decode")
  }
  let without_target = @contracts.decision_respond_params(
    "cid_decision_no_target",
    "dec_p4_routing",
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ADD_PARTICIPANT,
    "route",
    "owner",
  )
  assert_eq(@contracts.string_field_or(without_target, "target_bot_id", "missing"), "missing")
  assert_eq(@contracts.decision_target_bot_id_param(without_target), "")
  let with_target = @contracts.decision_respond_params(
    "cid_decision_target",
    "dec_p4_routing",
    @contracts.PROJECT_ACCESS_REVOKED_DECISION_ADD_PARTICIPANT,
    "route",
    "owner",
    target_bot_id=target_bot_id,
  )
  assert_eq(@contracts.string_field_or(with_target, "target_bot_id", ""), target_bot_id)
  assert_eq(@contracts.decision_target_bot_id_param(with_target), target_bot_id)
}

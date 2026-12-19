///|
test "desktop Agent creation starts active" {
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="dsh",
    args=["--profile", "acp"],
    model_profile="",
    hash="sha256:dsh",
  )
  let agent = bot_agent_record_for_create(
    1_000L,
    "",
    "",
    "org_1",
    "bot_a",
    "DSH",
    "keeps an eye on the build",
    binding,
  )
  assert_eq(agent.state, @contracts.AGENT_LIFECYCLE_ACTIVE)
  assert_eq(agent.specialty, "keeps an eye on the build")

  // An Ask-policy retry reuses the exact requested Agent identity and timestamp
  // bound into the approved Decision; a fresh record would fail validation.
  let retried = bot_agent_record_for_create(
    2_000L,
    "agw_approved",
    "2026-12-19T10:00:00Z",
    "org_1",
    "bot_a",
    "DSH",
    "keeps an eye on the build",
    binding,
  )
  assert_eq(retried.id, "agw_approved")
  assert_eq(retried.created_at, "2026-12-19T10:00:00Z")
  assert_eq(retried.updated_at, "2026-12-19T10:00:00Z")
}

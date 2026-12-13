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
    "org_1",
    "bot_a",
    "DSH",
    "keeps an eye on the build",
    binding,
  )
  assert_eq(agent.state, @contracts.AGENT_LIFECYCLE_ACTIVE)
  assert_eq(agent.specialty, "keeps an eye on the build")
}

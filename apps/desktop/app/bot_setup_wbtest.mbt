///|
/// White-box checks for the Create-Bot wizard that need the Model's private
/// projections.

///|
test "the Bot summary says what the Bot is for, not where its folder is" {
  let model = update(update(Model::new(), BotSetupOpen), BotSetupNext)
  let (running, commands) = update_full(
    update(model, BotSetupName("Scout")),
    BotSetupStart,
  )
  let bot = match commands[0] {
    BotCreate(record) => record
    _ => fail("expected bot.create")
  }
  let home = "/state/bots/" + bot.id
  let (with_bot, _) = update_full(running, BotCreated({ ..bot, home }))
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, []))
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="dsh",
    args=["--profile", "acp"],
    model_profile="",
    hash="sha256:test",
  )
  // The wizard's Agent carries the purpose the owner wrote.
  let agent = @contracts.AgentRecord::new(
    id="agw_scout",
    org_id="org_1",
    bot_id=bot.id,
    name="Scout",
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    specialty=running.bot_setup.purpose,
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (with_agent, _) = update_full(listed, BotAgentMutated(agent))
  let identity = active_bot_identity(with_agent)
  assert_eq(identity.id, bot.id)
  assert_true(identity.summary.contains(running.bot_setup.purpose))
  assert_false(identity.summary.contains(home))
}

///|
test "a retired Agent's specialty does not speak for the Bot" {
  let model = update(update(Model::new(), BotSetupOpen), BotSetupNext)
  let (running, commands) = update_full(model, BotSetupStart)
  let bot = match commands[0] {
    BotCreate(record) => record
    _ => fail("expected bot.create")
  }
  let (with_bot, _) = update_full(running, BotCreated(bot))
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, []))
  let binding = @contracts.RuntimeBinding::new(
    software_id="dsh",
    adapter_id="acp",
    launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
    command="dsh",
    args=["--profile", "acp"],
    model_profile="",
    hash="sha256:test",
  )
  let retired = @contracts.AgentRecord::new(
    id="agw_old",
    org_id="org_1",
    bot_id=bot.id,
    name="Old Scout",
    runtime_binding=binding,
    created_at="2026-01-01T00:00:00Z",
    specialty="Out of date",
    state=@contracts.AGENT_LIFECYCLE_RETIRED,
  )
  let (with_agent, _) = update_full(listed, BotAgentMutated(retired))
  assert_eq(bot_purpose_for(with_agent, bot), "")
}

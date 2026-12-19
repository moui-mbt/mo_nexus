///|
fn policy_wbtest_bot(
  id : String,
  name : String,
  policy : String,
) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id~,
    org_id=@contracts.ORG_LOCAL,
    name~,
    created_at="2026-12-19T10:00:00Z",
    permission_ceiling=["repo:read", "tool:shell"],
    create_policy=policy,
    agent_count_cap=4,
    agent_concurrency_cap=2,
    software_allowlist=["claude-code"],
  )
}

///|
fn policy_wbtest_model(bot : @contracts.BotRecord) -> Model {
  let base = { ..Model::new(), lang: English }
  let model = update(base, BotsLoaded([bot]))
  update(model, OpenBotAgents(bot.id))
}

///|
test "desktop policy controls seed from the Bot and emit bot.policy.update" {
  let bot = policy_wbtest_bot("bot_policy", "Policy Bot", @contracts.BOT_CREATE_POLICY_AUTO)
  let model = policy_wbtest_model(bot)
  assert_eq(model.selected_bot, bot.id)
  // The first edit seeds editable controls from the projected Bot record.
  let (edited_policy, _) = update_full(model, BotPolicyDraftPolicy(@contracts.BOT_CREATE_POLICY_ASK))
  assert_eq(edited_policy.bot_policy_draft.bot_id, bot.id)
  assert_eq(edited_policy.bot_policy_draft.agent_count_cap, "4")
  assert_eq(edited_policy.bot_policy_draft.agent_concurrency_cap, "2")
  assert_eq(edited_policy.bot_policy_draft.allowlist, "claude-code")
  assert_eq(edited_policy.bot_policy_draft.create_policy, @contracts.BOT_CREATE_POLICY_ASK)
  let (filled, _) = update_full(edited_policy, BotPolicyDraftAgentCountCap("6"))
  let (filled, _) = update_full(filled, BotPolicyDraftAgentConcurrencyCap("3"))
  let (filled, _) = update_full(filled, BotPolicyDraftAllowlist("claude-code, dsh"))
  let (saving, commands) = update_full(filled, BotPolicySave)
  assert_true(saving.bot_policy_draft.busy)
  assert_true(saving.bot_policy_draft.notice != "")
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotPolicyUpdate(bot_id, policy, count_cap, concurrency_cap, allowlist) => {
      assert_eq(bot_id, bot.id)
      assert_eq(policy, @contracts.BOT_CREATE_POLICY_ASK)
      assert_eq(count_cap, 6)
      assert_eq(concurrency_cap, 3)
      assert_eq(allowlist, ["claude-code", "dsh"])
    }
    _ => fail("expected bot.policy.update")
  }
  let updated = {
    ..bot,
    create_policy: @contracts.BOT_CREATE_POLICY_ASK,
    agent_count_cap: 6,
    agent_concurrency_cap: 3,
    software_allowlist: ["claude-code", "dsh"],
  }
  let (mutated, next) = update_full(saving, BotPolicyMutated(updated))
  assert_eq(next.length(), 0)
  assert_false(mutated.bot_policy_draft.busy)
  assert_eq(mutated.bot_policy_draft.error, "")
  assert_eq(mutated.bot_policy_draft.create_policy, @contracts.BOT_CREATE_POLICY_ASK)
  assert_eq(mutated.bot_policy_draft.agent_count_cap, "6")
  assert_eq(mutated.bot_policy_draft.agent_concurrency_cap, "3")
  assert_eq(mutated.bot_policy_draft.allowlist, "claude-code, dsh")
  assert_true(mutated.bot_policy_draft.notice.contains("saved"))
  match bot_by_id(mutated.bots, bot.id) {
    Some(record) => {
      assert_eq(record.agent_count_cap, 6)
      assert_eq(record.software_allowlist, ["claude-code", "dsh"])
    }
    None => fail("policy update did not replace the Bot projection")
  }

  // Invalid numeric caps stay local; no RPC leaves the desktop.
  let (bad_number, _) = update_full(mutated, BotPolicyDraftAgentCountCap("many"))
  let (rejected_number, number_commands) = update_full(bad_number, BotPolicySave)
  assert_eq(number_commands.length(), 0)
  assert_false(rejected_number.bot_policy_draft.busy)
  assert_true(rejected_number.bot_policy_draft.error.contains("whole numbers"))
  let (negative, _) = update_full(mutated, BotPolicyDraftAgentConcurrencyCap("-1"))
  let (rejected_negative, negative_commands) = update_full(negative, BotPolicySave)
  assert_eq(negative_commands.length(), 0)
  assert_true(rejected_negative.bot_policy_draft.error.contains("0 or greater"))

  // Host rejection lands on the policy panel rather than replacing the draft.
  let (failed, _) = update_full(saving, BotPolicyError("bot.policy.update: host error 409: conflict"))
  assert_false(failed.bot_policy_draft.busy)
  assert_eq(failed.bot_policy_draft.notice, "")
  assert_true(failed.bot_policy_draft.error.contains("host error"))
}

///|
test "Ask policy creation stores the pending Decision and clears it on edits or errors" {
  let bot = policy_wbtest_bot("bot_ask", "Ask Bot", @contracts.BOT_CREATE_POLICY_ASK)
  let model = policy_wbtest_model(bot)
  let (named, _) = update_full(model, AgentDraftName("Worker"))
  let (drafted, _) = update_full(named, AgentDraftSoftware("claude-code"))
  let (creating, commands) = update_full(drafted, BotAgentCreateSubmit)
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotAgentCreate(
      _,
      _,
      _,
      _,
      _,
      _,
      _,
      _,
      decision_id,
      pending_agent_id,
      pending_agent_created_at,
    ) => {
      assert_eq(decision_id, "")
      assert_eq(pending_agent_id, "")
      assert_eq(pending_agent_created_at, "")
    }
    _ => fail("expected bot.agent.create")
  }
  assert_true(creating.agent_draft.busy)
  let pending_agent_id = "agw_pending_01"
  let pending_created_at = "2026-12-19T10:00:00Z"
  let (pending, _) = update_full(
    creating,
    BotAgentCreationPending(
      bot.id,
      "dec_ask_01",
      pending_agent_id,
      pending_created_at,
    ),
  )
  assert_false(pending.agent_draft.busy)
  assert_eq(pending.agent_draft.pending_decision_id, "dec_ask_01")
  assert_eq(pending.agent_draft.pending_decision_bot, bot.id)
  assert_eq(pending.agent_draft.pending_agent_id, pending_agent_id)
  assert_eq(pending.agent_draft.pending_agent_created_at, pending_created_at)
  assert_true(pending.agent_draft.message.contains("Approval requested"))
  assert_true(pending.agent_draft.message.contains("dec_ask_01"))
  // Retrying sends the host Decision id and the exact requested Agent identity
  // so the bound Decision can revalidate and consume it.
  let (retrying, retry_commands) = update_full(pending, BotAgentCreateSubmit)
  assert_true(retrying.agent_draft.busy)
  match retry_commands[0] {
    BotAgentCreate(
      bot_id,
      _,
      _,
      _,
      _,
      _,
      _,
      _,
      decision_id,
      requested_agent_id,
      requested_created_at,
    ) => {
      assert_eq(bot_id, bot.id)
      assert_eq(decision_id, "dec_ask_01")
      assert_eq(requested_agent_id, pending_agent_id)
      assert_eq(requested_created_at, pending_created_at)
    }
    _ => fail("expected bot.agent.create with Decision")
  }

  // Editing the requested Agent invalidates the pending approval locally.
  let (renamed, _) = update_full(pending, AgentDraftName("Renamed Worker"))
  assert_eq(renamed.agent_draft.pending_decision_id, "")
  assert_eq(renamed.agent_draft.pending_decision_bot, "")
  assert_eq(renamed.agent_draft.pending_agent_id, "")
  assert_eq(renamed.agent_draft.pending_agent_created_at, "")
  assert_true(renamed.agent_draft.message.contains("Request changed"))

  // A host refusal clears the stale pending id so the next press re-requests.
  let (failed, _) = update_full(
    pending,
    ChatError("", "bot.agent.create: host error 409: owner Decision does not bind this Agent creation request"),
  )
  assert_eq(failed.agent_draft.pending_decision_id, "")
  assert_eq(failed.agent_draft.pending_decision_bot, "")
  assert_eq(failed.agent_draft.pending_agent_id, "")
  assert_eq(failed.agent_draft.pending_agent_created_at, "")
  assert_false(failed.agent_draft.busy)
  assert_true(failed.agent_draft.message.contains("does not bind"))

  // Success clears the draft approval state.
  let agent = @contracts.AgentRecord::new(
    id=@contracts.new_agent_id(1L),
    org_id=bot.org_id,
    bot_id=bot.id,
    name="Worker",
    runtime_binding=@contracts.RuntimeBinding::new(
      software_id="claude-code",
      adapter_id="acp",
      launch_kind=@contracts.RUNTIME_LAUNCH_ACP,
      command="/usr/bin/claude",
      args=["--acp"],
      model_profile="",
      hash="sha256:worker",
    ),
    created_at="2026-12-19T10:01:00Z",
    permission_scope=["repo:read"],
    state=@contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (created, _) = update_full(pending, BotAgentMutated(agent))
  assert_eq(created.agent_draft.pending_decision_id, "")
  assert_eq(created.agent_draft.pending_decision_bot, "")
  assert_eq(created.agent_draft.pending_agent_id, "")
  assert_eq(created.agent_draft.pending_agent_created_at, "")
  assert_false(created.agent_draft.busy)
  assert_true(created.agent_draft.message.contains("Agent saved"))

  // Changing the policy invalidates any pending approval bound to the old snapshot.
  let ask_still = { ..bot, agent_count_cap: 3 }
  let (policy_changed, _) = update_full(pending, BotPolicyMutated(ask_still))
  assert_eq(policy_changed.agent_draft.pending_decision_id, "")
  assert_eq(policy_changed.agent_draft.pending_decision_bot, "")
  assert_eq(policy_changed.agent_draft.pending_agent_id, "")
  assert_eq(policy_changed.agent_draft.pending_agent_created_at, "")
  assert_true(policy_changed.agent_draft.message.contains("Creation policy changed"))
}

///|
test "pending approval never carries across Bot selection" {
  let first = policy_wbtest_bot("bot_first", "First", @contracts.BOT_CREATE_POLICY_ASK)
  let second = policy_wbtest_bot("bot_second", "Second", @contracts.BOT_CREATE_POLICY_ASK)
  let base = { ..Model::new(), lang: English }
  let model = update(base, BotsLoaded([first, second]))
  let model = update(model, OpenBotAgents(first.id))
  let model = update(model, AgentDraftName("Worker"))
  let model = update(model, AgentDraftSoftware("claude-code"))
  let (pending, _) = update_full(
    model,
    BotAgentCreationPending(
      first.id,
      "dec_first",
      "agw_first",
      "2026-12-19T10:00:00Z",
    ),
  )
  assert_eq(pending.agent_draft.pending_decision_id, "dec_first")
  let (switched, _) = update_full(pending, SelectBot(second.id))
  assert_eq(switched.selected_bot, second.id)
  // The draft belongs to the second Bot, so an approval from the first Bot
  // is not attached to its creation request.
  let (_, commands) = update_full(switched, BotAgentCreateSubmit)
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotAgentCreate(
      bot_id,
      _,
      _,
      _,
      _,
      _,
      _,
      _,
      decision_id,
      pending_agent_id,
      pending_agent_created_at,
    ) => {
      assert_eq(bot_id, second.id)
      assert_eq(decision_id, "")
      assert_eq(pending_agent_id, "")
      assert_eq(pending_agent_created_at, "")
    }
    _ => fail("expected bot.agent.create for the selected Bot")
  }
}

///|
test "pending approval for a non-selected Bot does not overwrite the draft" {
  let first = policy_wbtest_bot("bot_first", "First", @contracts.BOT_CREATE_POLICY_ASK)
  let second = policy_wbtest_bot("bot_second", "Second", @contracts.BOT_CREATE_POLICY_ASK)
  let base = { ..Model::new(), lang: English }
  let model = update(base, BotsLoaded([first, second]))
  let model = update(model, OpenBotAgents(first.id))
  let model = update(model, AgentDraftName("First Worker"))
  let (pending, _) = update_full(
    model,
    BotAgentCreationPending(
      first.id,
      "dec_first",
      "agw_first",
      "2026-12-19T10:00:00Z",
    ),
  )
  let (switched, _) = update_full(pending, SelectBot(second.id))
  let (late, _) = update_full(
    switched,
    BotAgentCreationPending(
      first.id,
      "dec_late",
      "agw_late",
      "2026-12-19T10:05:00Z",
    ),
  )
  assert_eq(late.agent_draft.pending_decision_id, "dec_first")
  assert_eq(late.agent_draft.pending_decision_bot, first.id)
  assert_eq(late.agent_draft.pending_agent_id, "agw_first")
  assert_eq(late.agent_draft.pending_agent_created_at, "2026-12-19T10:00:00Z")
  assert_eq(late.agent_draft.message, pending.agent_draft.message)
}

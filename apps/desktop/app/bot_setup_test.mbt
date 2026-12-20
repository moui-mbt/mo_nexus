///|
/// Create-Bot wizard (`bot_setup.mbt`, slice W2 of `docs/product-direction.md`):
/// the two steps the owner fills in, the chain the wizard queues behind them,
/// and where that chain stops when the host refuses.

///|
fn setup_test_workspace(
  id : String,
  root : String,
) -> @contracts.WorkspaceRecord {
  {
    id,
    machine_id: "",
    kind: @contracts.WORKSPACE_KIND_LOCAL,
    root,
    name: "workspace",
    git_root: "",
    is_git: false,
    state: @contracts.WORKSPACE_STATE_AVAILABLE,
    created_at: "2026-01-01T00:00:00Z",
    updated_at: "2026-01-01T00:00:00Z",
  }
}

///|
/// Drive the wizard to the moment it has just queued `bot.create`, and return
/// the record it sent.
fn setup_test_started(
  name : String,
) -> (Model, @contracts.BotRecord) raise {
  let model = update(update(Model::new(), BotSetupOpen), BotSetupNext)
  let (running, commands) = update_full(
    update(model, BotSetupName(name)),
    BotSetupStart,
  )
  assert_eq(commands.length(), 1)
  match commands[0] {
    BotCreate(record) => (running, record)
    _ => fail("expected bot.create")
  }
}

///|
/// Run the chain with a cooperating host up to "Starting the conversation":
/// the Chat create command has been answered, its session has not started.
fn setup_test_waiting_for_session()
-> (Model, @contracts.BotRecord, @contracts.AgentRecord) raise {
  let (running, bot) = setup_test_started("Scout")
  let home = "/tmp/monexus-setup/bots/" + bot.id
  let (with_bot, _) = update_full(running, BotCreated({ ..bot, home }))
  // The worker answers the Bot's agent list before the create result.
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, []))
  let agent = p1_agent(
    "agt_scout",
    bot.id,
    "Scout",
    "dsh",
    @contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (with_agent, _) = update_full(listed, BotAgentMutated(agent))
  let workspace = setup_test_workspace("wsp_scout", home + "/workspace")
  let (chatting, _) = update_full(with_agent, ProjectOpened(workspace))
  let (opened, _) = update_full(
    chatting,
    ChatOpened(p1_chat_before_agent_session("cht_scout", bot.id, "First job")),
  )
  (opened, bot, agent)
}

///|
test "the wizard opens on the templates step with the first template filled in" {
  let model = update(Model::new(), BotSetupOpen)
  assert_true(model.bot_setup.open)
  assert_true(model.bot_setup.step == BotSetupTemplates)
  assert_eq(model.bot_setup.template, "research")
  assert_eq(model.bot_setup.name, "Researcher")
  assert_true(model.bot_setup.purpose != "")
  assert_true(model.bot_setup.first_job != "")
  assert_eq(model.bot_setup.software, "dsh")
}

///|
test "another template replaces the defaults; the same one keeps the edits" {
  let model = update(Model::new(), BotSetupOpen)
  let writer = update(model, BotSetupTemplate("writer"))
  assert_eq(writer.bot_setup.template, "writer")
  assert_eq(writer.bot_setup.name, "Writer")
  let edited = update(update(writer, BotSetupNext), BotSetupName("My writer"))
  let kept = update(edited, BotSetupTemplate("writer"))
  assert_eq(kept.bot_setup.name, "My writer")
  let switched = update(kept, BotSetupTemplate("ops"))
  assert_eq(switched.bot_setup.template, "ops")
  assert_eq(switched.bot_setup.name, "Operations")
  let blank = update(switched, BotSetupTemplate("blank"))
  assert_eq(blank.bot_setup.name, "Blank")
  assert_eq(blank.bot_setup.first_job, "")
}

///|
fn setup_test_bot(name : String) -> @contracts.BotRecord {
  @contracts.BotRecord::new(
    id="bot_7" + name.length().to_string() + name,
    org_id=@contracts.ORG_LOCAL,
    name~,
    created_at="2026-01-01T00:00:00Z",
  )
}

///|
test "a name another Bot already has is refused on the details step" {
  let model = update(Model::new(), BotsLoaded([setup_test_bot("Researcher")]))
  // The template's name is taken, so the wizard offers the next free one.
  let opened = update(model, BotSetupOpen)
  assert_eq(opened.bot_setup.name, "Researcher 2")
  let (refused, commands) = update_full(
    update(update(opened, BotSetupNext), BotSetupName(" Researcher ")),
    BotSetupStart,
  )
  assert_eq(commands.length(), 0)
  assert_true(refused.bot_setup.step == BotSetupDetails)
  assert_true(refused.bot_setup.error.contains("already exists"))
  let (started, start_commands) = update_full(
    update(refused, BotSetupName("Scout")),
    BotSetupStart,
  )
  assert_eq(start_commands.length(), 1)
  assert_true(started.bot_setup.step == BotSetupRunning)
  assert_eq(started.bot_setup.error, "")
}

///|
test "a third Bot from the same template gets the third name" {
  let bots = [
    setup_test_bot("Researcher"),
    setup_test_bot("Researcher 2"),
    setup_test_bot("Writer"),
  ]
  let model = update(Model::new(), BotsLoaded(bots))
  let opened = update(model, BotSetupOpen)
  assert_eq(opened.bot_setup.name, "Researcher 3")
  let writer = update(opened, BotSetupTemplate("writer"))
  assert_eq(writer.bot_setup.name, "Writer 2")
}

///|
test "closing the wizard forgets the draft" {
  let model = update(Model::new(), BotSetupOpen)
  let edited = update(update(model, BotSetupNext), BotSetupName("Scout"))
  let closed = update(edited, BotSetupClose)
  assert_false(closed.bot_setup.open)
  assert_eq(closed.bot_setup.name, "")
  let reopened = update(closed, BotSetupOpen)
  assert_eq(reopened.bot_setup.name, "Researcher")
}

///|
test "a Bot without a name is not started" {
  let model = update(update(Model::new(), BotSetupOpen), BotSetupNext)
  let (rejected, commands) = update_full(
    update(model, BotSetupName("   ")),
    BotSetupStart,
  )
  assert_eq(commands.length(), 0)
  assert_true(rejected.bot_setup.step == BotSetupDetails)
  assert_true(rejected.bot_setup.error != "")
}

///|
test "start creates the Bot without a declared home and with automatic policy" {
  let (running, bot) = setup_test_started("Scout")
  assert_eq(bot.name, "Scout")
  assert_eq(bot.org_id, @contracts.ORG_LOCAL)
  // The host derives the folder; the client never picks one.
  assert_eq(bot.home, "")
  assert_eq(bot.create_policy, @contracts.BOT_CREATE_POLICY_AUTO)
  assert_true(running.bot_setup.step == BotSetupRunning)
  assert_eq(running.bot_setup.stage, "bot")
  assert_eq(running.bot_setup.bot_id, bot.id)
  assert_true(running.page == Workroom)
}

///|
test "the chain creates the Agent, opens the Bot workspace, then the Chat" {
  let (running, bot) = setup_test_started("Scout")
  let home = "/tmp/monexus-setup/bots/" + bot.id
  let (with_bot, agent_commands) = update_full(
    running,
    BotCreated({ ..bot, home }),
  )
  assert_eq(with_bot.bot_setup.stage, "agent")
  let mut created_agent = false
  for command in agent_commands {
    match command {
      BotAgentCreate(
        bot_id,
        org_id,
        name,
        software,
        launch,
        args,
        exe,
        specialty,
        _,
        _,
        _,
      ) => {
        created_agent = true
        assert_eq(bot_id, bot.id)
        assert_eq(org_id, @contracts.ORG_LOCAL)
        assert_eq(name, "Scout")
        assert_eq(software, "dsh")
        assert_eq(launch, @contracts.RUNTIME_LAUNCH_ACP)
        assert_eq(exe, "dsh")
        assert_eq(args, ["--profile", "acp"])
        // The one-line purpose is what the Agent is told it is for.
        assert_eq(specialty, running.bot_setup.purpose)
      }
      _ => ()
    }
  }
  assert_true(created_agent)
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, []))
  let agent = p1_agent(
    "agt_scout",
    bot.id,
    "Scout",
    "dsh",
    @contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (with_agent, workspace_commands) = update_full(
    listed,
    BotAgentMutated(agent),
  )
  assert_eq(with_agent.bot_setup.stage, "workspace")
  assert_eq(with_agent.bot_setup.agent_id, agent.id)
  assert_eq(with_agent.bot_setup.bot_home, home)
  let mut opened_root = ""
  for command in workspace_commands {
    match command {
      OpenProject(_, root) => opened_root = root
      _ => ()
    }
  }
  assert_eq(opened_root, home + "/workspace")
  let workspace = setup_test_workspace("wsp_scout", home + "/workspace")
  let (chatting, chat_commands) = update_full(
    with_agent,
    ProjectOpened(workspace),
  )
  assert_eq(chatting.bot_setup.stage, "chat")
  let mut chat_command = false
  for command in chat_commands {
    match command {
      ChatCreate(
        bot_id,
        _,
        project_id,
        agent_id,
        workspace_id,
        _,
        root,
        worktree_id,
        new_worktree,
      ) => {
        chat_command = true
        assert_eq(bot_id, bot.id)
        assert_eq(project_id, "")
        assert_eq(agent_id, agent.id)
        assert_eq(workspace_id, workspace.id)
        assert_eq(root, workspace.root)
        assert_eq(worktree_id, "")
        assert_false(new_worktree)
      }
      _ => ()
    }
  }
  assert_true(chat_command)
  // The first prompt names the Bot, states its purpose and carries the job.
  let prompt = chatting.chat_pending_prompt
  assert_true(prompt.contains("Scout"))
  assert_true(prompt.contains(running.bot_setup.purpose))
  assert_true(prompt.contains(running.bot_setup.first_job))
}

///|
test "the wizard closes once the first conversation has started" {
  let (opened, bot, agent) = setup_test_waiting_for_session()
  assert_eq(opened.bot_setup.chat_id, "cht_scout")
  assert_true(opened.bot_setup.open)
  assert_eq(opened.selected_chat, "cht_scout")
  let (done, commands) = update_full(
    opened,
    ChatAgentSessionStarted(
      p1_session(
        "cht_scout",
        agent.id,
        "wsp_scout",
        @contracts.AGENT_SESSION_STATE_STARTING,
      ),
    ),
  )
  assert_false(done.bot_setup.open)
  assert_eq(done.bot_setup.stage, "")
  // The job the owner typed is the first message of the new Chat.
  let mut sent = ""
  for command in commands {
    match command {
      ChatSend(chat_id, prompt, recipient_bot_id) => {
        assert_eq(chat_id, "cht_scout")
        assert_eq(recipient_bot_id, "")
        sent = prompt
      }
      _ => ()
    }
  }
  assert_true(sent.contains(bot.name))
}

///|
test "a refused step stops the chain, shows the host's reason and can be retried" {
  let (running, bot) = setup_test_started("Scout")
  let (failed, commands) = update_full(
    running,
    BotCreateError("bot.create: name is taken"),
  )
  assert_eq(commands.length(), 0)
  assert_true(failed.bot_setup.step == BotSetupFailed)
  // The RPC method is plumbing; the owner sees the reason only.
  assert_eq(failed.bot_setup.error, "name is taken")
  let (retried, retry_commands) = update_full(failed, BotSetupRetry)
  assert_true(retried.bot_setup.step == BotSetupRunning)
  assert_eq(retried.bot_setup.error, "")
  assert_eq(retry_commands.length(), 1)
  match retry_commands[0] {
    BotCreate(record) => assert_true(record.id != bot.id)
    _ => fail("expected bot.create on retry")
  }
}

///|
test "a message with a colon that is not a method prefix is shown as it is" {
  let (running, _) = setup_test_started("Scout")
  let (failed, _) = update_full(
    running,
    BotCreateError("bot.create: cannot create Bot home: permission denied"),
  )
  assert_eq(
    failed.bot_setup.error,
    "cannot create Bot home: permission denied",
  )
}

///|
test "the host's error kind is not shown either" {
  let (running, _) = setup_test_started("Scout")
  let (failed, _) = update_full(
    running,
    BotCreateError("bot.create: Conflict: Bot name already taken: Scout"),
  )
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_eq(failed.bot_setup.error, "Bot name already taken: Scout")
}

///|
test "a Bot whose Agent was refused retries the Agent, not a new Bot" {
  let (running, bot) = setup_test_started("Scout")
  let (with_bot, _) = update_full(
    running,
    BotCreated({ ..bot, home: "/tmp/monexus-setup/bots/" + bot.id }),
  )
  let (failed, commands) = update_full(
    with_bot,
    ChatError("", "bot.agent.create: executable not found: dsh"),
  )
  assert_eq(commands.length(), 0)
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_eq(failed.bot_setup.error, "executable not found: dsh")
  let (retried, retry_commands) = update_full(failed, BotSetupRetry)
  assert_true(retried.bot_setup.step == BotSetupRunning)
  let mut count = 0
  for command in retry_commands {
    match command {
      BotAgentCreate(bot_id, _, _, _, _, _, _, _, _, _, _) => {
        count = count + 1
        assert_eq(bot_id, bot.id)
      }
      BotCreate(_) => fail("retry must not create a second Bot")
      _ => ()
    }
  }
  assert_eq(count, 1)
}

///|
test "a Bot without a managed folder stops before a workspace is guessed" {
  let (running, bot) = setup_test_started("Scout")
  let (with_bot, _) = update_full(running, BotCreated(bot))
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, []))
  let (failed, commands) = update_full(
    listed,
    BotAgentMutated(
      p1_agent(
        "agt_scout",
        bot.id,
        "Scout",
        "dsh",
        @contracts.AGENT_LIFECYCLE_ACTIVE,
      ),
    ),
  )
  // No folder was guessed: the only command is the regular handler's
  // refresh of the Agent list.
  for command in commands {
    match command {
      BotAgentList(bot_id) => assert_eq(bot_id, bot.id)
      _ => fail("the wizard must not open a workspace it was not given")
    }
  }
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_true(failed.bot_setup.error.contains("Restart the host"))
  assert_eq(failed.bot_setup.stage, "workspace")
}

///|
test "a refused Chat retries the Chat and keeps the same Bot and Agent" {
  let (running, bot) = setup_test_started("Scout")
  let home = "/tmp/monexus-setup/bots/" + bot.id
  let (with_bot, _) = update_full(running, BotCreated({ ..bot, home }))
  let agent = p1_agent(
    "agt_scout",
    bot.id,
    "Scout",
    "dsh",
    @contracts.AGENT_LIFECYCLE_ACTIVE,
  )
  let (listed, _) = update_full(with_bot, BotAgentsLoaded(bot.id, [agent]))
  let (with_agent, _) = update_full(listed, BotAgentMutated(agent))
  let (chatting, _) = update_full(
    with_agent,
    ProjectOpened(setup_test_workspace("wsp_scout", home + "/workspace")),
  )
  let (failed, commands) = update_full(
    chatting,
    ChatError("", "chat.create: database is locked"),
  )
  assert_eq(commands.length(), 0)
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_eq(failed.bot_setup.error, "database is locked")
  // The regular handler handed the unsent prompt back to the composer.
  assert_true(failed.agent.input != "")
  let (retried, retry_commands) = update_full(failed, BotSetupRetry)
  assert_true(retried.bot_setup.step == BotSetupRunning)
  // It is queued again, so the composer must not keep a second copy.
  assert_eq(retried.agent.input, "")
  assert_true(retried.chat_pending_prompt != "")
  let mut chats = 0
  for command in retry_commands {
    match command {
      ChatCreate(bot_id, _, _, agent_id, workspace_id, _, _, _, _) => {
        chats = chats + 1
        assert_eq(bot_id, bot.id)
        assert_eq(agent_id, agent.id)
        assert_eq(workspace_id, "wsp_scout")
      }
      BotCreate(_) | BotAgentCreate(_, _, _, _, _, _, _, _, _, _, _) =>
        fail("retry must not create a second Bot or Agent")
      _ => ()
    }
  }
  assert_eq(chats, 1)
}

///|
test "a failed session start is not run again by the wizard" {
  let (opened, bot, _) = setup_test_waiting_for_session()
  let (failed, _) = update_full(
    opened,
    ChatError(
      "cht_scout",
      "chat.agent_session.start: executable not found: dsh",
    ),
  )
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_eq(failed.bot_setup.error, "executable not found: dsh")
  // The Chat exists; the prompt is back in the composer for the next send,
  // and is no longer queued behind a session that is not running.
  assert_eq(failed.selected_chat, "cht_scout")
  assert_eq(failed.chat_pending_prompt, "")
  assert_true(failed.agent.input.contains("Researcher") ||
    failed.agent.input.contains("Scout"))
  let (unchanged, commands) = update_full(failed, BotSetupRetry)
  assert_eq(commands.length(), 0)
  assert_true(unchanged.bot_setup.step == BotSetupFailed)
  // The way out is the Bot's Agent settings, where the launch command lives.
  let (settings, page_commands) = update_full(failed, BotSetupAgentsPage)
  assert_false(settings.bot_setup.open)
  assert_true(settings.page == BotDetail)
  assert_eq(settings.selected_bot, bot.id)
  let mut listed = false
  for command in page_commands {
    match command {
      BotAgentList(bot_id) => listed = bot_id == bot.id
      _ => ()
    }
  }
  assert_true(listed)
}

///|
test "the host going away stops the chain and says so" {
  let (running, _) = setup_test_started("Scout")
  let (failed, _) = update_full(running, MachineError("connection closed"))
  assert_true(failed.bot_setup.step == BotSetupFailed)
  assert_true(failed.bot_setup.error.contains("Host is not connected"))
  assert_true(failed.bot_setup.error.contains("connection closed"))
}

///|
test "the wizard shows its steps in English and in Chinese" {
  let harness = test_harness_for_model(update(Model::new(), BotSetupOpen))
  assert_true(harness.has_text("New Bot"))
  assert_true(harness.has_text("Step 1 of 3"))
  assert_true(harness.has_text("Researcher"))
  assert_true(harness.has_text("Operations"))
  harness.tap_text("Next")
  assert_true(harness.has_text("Step 2 of 3"))
  assert_true(harness.has_text("Name"))
  assert_true(harness.has_text("What it does (one line)"))
  harness.tap_text("Start")
  assert_true(harness.has_text("Step 3 of 3"))
  assert_true(harness.has_text("Setting up \"Researcher\""))
  assert_true(harness.has_text("Creating the Bot"))
  assert_true(harness.has_text("Preparing its Agent"))
  let zh = test_harness_for_model(
    update(update(Model::new(), SetLanguage(Chinese)), BotSetupOpen),
  )
  assert_true(zh.has_text("新建 Bot"))
  assert_true(zh.has_text("第 1 步，共 3 步"))
  assert_true(zh.has_text("调研员"))
  zh.tap_text("下一步")
  assert_true(zh.has_text("名字"))
  assert_true(zh.has_text("它做什么（一句）"))
  zh.tap_text("开始")
  assert_true(zh.has_text("第 3 步，共 3 步"))
  assert_true(zh.has_text("正在创建「调研员」"))
  assert_true(zh.has_text("创建 Bot"))
  assert_true(zh.has_text("准备 Agent"))
}

///|
test "the sidebar's New Bot button opens the wizard" {
  let harness = test_harness_for_model(Model::new())
  harness.tap_text("New Bot")
  assert_true(harness.has_text("Step 1 of 3"))
  harness.tap_text("Cancel")
  assert_false(harness.has_text("Step 1 of 3"))
}

///|
test "a failed wizard shows the host's reason and Retry starts the step again" {
  let (running, _) = setup_test_started("Scout")
  let (failed, _) = update_full(
    running,
    BotCreateError("bot.create: disk full"),
  )
  let harness = test_harness_for_model(failed)
  assert_true(harness.has_text("Setup did not finish."))
  assert_true(harness.has_text("disk full"))
  assert_false(harness.has_text("bot.create"))
  harness.tap_text("Retry")
  assert_true(harness.has_text("Creating the Bot"))
}

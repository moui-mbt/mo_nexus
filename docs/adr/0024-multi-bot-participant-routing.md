# ADR-0024：P4 多 Bot 参与者与显式寻址路由

- 状态：Accepted（2026-12-20）
- 日期：2026-12-20
- 依据：ADR-0017 §1.2、§2.3、§3.1、§3.4、§3.5、§3.6、§4.1、§6、§9 P4、§10.3；`packages/contracts/bots.mbt`、`bots_rpc.mbt`、`bot_events.mbt`、`agent.mbt`；`packages/bots/invariants.mbt`；`packages/machines/bots_store.mbt`；`services/host/bots.mbt`、`services/host/agents.mbt`；`apps/desktop/app/model.mbt`、`inbox_detail_view.mbt`
- 关系：本 ADR 落实 ADR-0017 §9 P4 的第一切片。它放松 V1「每个 Chat 恰好一个 active Bot participant」的限制，并定义明确的发言协议、上下文边界和 `add_participant` Owner Decision 的自动路由语义；不实现自主群聊、广播或 Bot 对 Bot 协商。单 Bot Chat 的数据、深链与默认发送路径保持兼容。

## 背景

- ADR-0017 已预留 `ChatParticipant`、`chat.participant.added/removed` 事件和每 Bot 独立 AgentSession 的扩展点，但 V1 强制单 participant，`project_access_revoked` Decision 的 `add_participant` 目前只记录 owner 意图与审计，不路由 Chat（`services/host/agents.mbt` 的 resolved 分支为空操作）。
- P4 的验收要求：单 Bot Chat 增加第二参与者后仍可读、Chat ID/深链不变；每个 Bot 的 active AgentSession 唯一性、项目访问和权限交集仍成立；没有协议和审计前不能开放多 Bot。
- 如果直接允许多个 Bot 回复同一轮消息，会出现未定义的谁回复、回复顺序、上下文隔离和冲突消解。第一切片采用 **owner 显式寻址、每轮恰好一个 recipient Bot**，不自动广播。

## 决策

### 1. 协议：显式寻址、单 recipient、顺序轮次

- 一个 Chat 可有多个 active Bot participant；Chat transcript 是所有 participant 共享的可见历史。每一轮 owner 消息恰好路由给一个 Bot：
  - `chat.send` 新增可选参数 `recipient_bot_id`。
  - Chat 只有一个 active participant 且未传 `recipient_bot_id` 时，沿用 V1 默认：路由给该 Bot，保持单 Bot 客户端和旧调用兼容。
  - Chat 有多个 active participants 且未传 `recipient_bot_id` 时返回 conflict（`recipient_bot_id is required for multi-Bot Chat`），不猜测、不广播、不默认第一个。
  - 显式 `recipient_bot_id` 必须是该 Chat 的 active Bot participant；否则 conflict/unauthorized；Agent id 不能作为 recipient。
  - host 在该 recipient Bot 的 active AgentSession 中执行本轮；找不到 active session 或状态不是 active 时返回 conflict（提示为该 Bot 启动 AgentSession），绝不回退到其他 Bot 的 session。
- 发言顺序与幂等：
  - host 在 `state.mutex` 内串行完成 owner 消息 append、recipient 解析、session 绑定和注入标记 claim；同一 `client_request_id` 重试返回既有结果，不重复发送或 append。
  - 一个 owner 消息只送进一个 Bot session；assistant 消息仍是带 `agent_session_id` 的单条 ChatMessage，Bot 由 session 的 Agent/Bot 唯一确定。不存在一轮内多个 Bot 并发回复或 Bot 自己触发另一个 Bot。
  - 权限/审批仍绑定 recipient Bot 的 AgentSession；其他 participant 的 session 和审批不被本轮继承。
- 上下文：
  - Chat transcript 共享：owner 消息与所有 participant 的 assistant 消息都按 append-only 可见历史保留；新 participant 或新 session 的首次发送只注入共享 transcript 和既有 boundary 文本。
  - Bot 共享记忆（ADR-0017 §5.1）仍按 Bot 隔离，不复制给其他 participant；AgentSession 的运行时上下文、工具中间态和隐藏 prompt 隔离，绝不注入到另一个 Bot 的 session。不同 Bot 的权限上限取各自 Bot 与 Project membership 的交集，不做跨 Bot 权限共享。
- 冲突消解：第一切片没有 Bot 对 Bot 协商、投票或自动仲裁。冲突由 owner 显式选 recipient、移除 participant 或归档 Chat 解决；host 只做确定性拒绝和审计。

### 2. 领域不变量与存储

- `ChatRecord` 与 Chat ID 不变；participant 是独立关系表，增加 participant 不重写 Chat 对象、不迁移旧 Chat ID/deep-link。
- 新不变量：
  - 每个 Chat 至少有 1 个 active Bot participant（owner 的 Project 访问撤销尚未解决、全部 participant 都被移除的 blocked 状态除外，见 §5）。
  - participant 必须 `role=bot`、指向 active Bot id；Agent id 仍不能直接成为 participant。
  - Project Chat 的每个 active participant 必须持有该项目 active Project membership。
  - 每个 `(chat_id, bot_id)` 最多 1 个非终态 AgentSession；不同 Bot 在同一 Chat 可各有 1 个非终态 session。Bot 级并发上限仍统计该 Bot 跨所有 Chat 的非终态 session，不因多 participant 放宽。
  - archived Chat 不能有非终态 session、不能新增 participant；Chat 的 project scope 不能在有非终态 session 时改变。
- 存储迁移：
  - `chat_participants` 的 `PRIMARY KEY(chat_id,bot_id)` 已支持多行；`chat.participant.added/removed` 事件继续用现有 payload builder，投影 replay 直接更新 participant 关系。
  - `agent_sessions` 增加内部投影列 `bot_id`（从 session 的 Agent 派生，旧 canonical 行迁移时回填）；把原 `agent_sessions_active_chat_idx` 替换为 partial unique index `agent_sessions_active_chat_bot_idx`，键为 `(chat_id,bot_id)`，仅约束 `record_kind='chat_agent_session'` 且非终态行。legacy runtime 行不受影响。
  - 事件仍全量可重建 `chat_participants`、`agent_sessions`；不存在只写投影不写事件的路径。

### 3. 契约扩展

- 新 RPC：
  - `chat.participant.add`：参数 `chat_id`、`bot_id`、可选 `actor`、`client_request_id`；校验 Chat active、Bot active（非 archived）、bot_id canonical、Project Chat 中 target Bot 有 active membership；写 `chat.participant.added`（含 `project_access_check` 和 actor），audit `chat.participant.add`；返回更新后的 `ChatDetail`。重复添加同一 active participant 为幂等无审计 no-op；同一 `client_request_id` 返回既有结果。
  - `chat.participant.remove`：参数 `chat_id`、`bot_id`、`reason`、可选 `actor`/`client_request_id`；结束该 Bot 在该 Chat 的 active/nonterminal AgentSession（先 `ending`，再 `ended`，`end_reason=participant_removed`），再写 `chat.participant.removed`（`active_session_ended`）和 audit；返回更新后的 `ChatDetail`。移除不存在的 active participant 为幂等或 conflict（按现有重复移除 `is not active` 口径）；移除最后一个 active participant 返回 conflict（`Chat must keep at least one active Bot participant`），owner 应改为归档 Chat。
- `ChatMessage` 新增可选字段 `recipient_bot_id`：仅 owner 消息路由时写入，assistant/system/旧消息为空且序列化省略；用于 transcript 可读性、重启 replay 和审计核对。`ChatSendResult` 增加可选 `routed_bot_id`（省略为空）。旧 JSON round-trip 逐字节兼容。
- `ChatDetail` 增加可选 `participant_states : Array[ChatParticipantState]`（省略为空列表以兼容旧 payload）：每项包含 `participant`、该 participant 的 active/latest AgentSession 和对应 Agent 摘要。旧的 `active_agent_session`/`agent`/`latest_agent_session` 继续保留：单 active session 时等于该 session；多 active session 时 legacy `active_agent_session` 为 None，客户端必须从 `participant_states` 读取各 Bot 状态。单 Bot Chat 的旧字段完全不变。
- `chat.send` 参数 helper 增加 `recipient_bot_id`（空串表示未指定）；`decision.respond` 增加可选 `target_bot_id`；`DecisionRecord` 增加可选 `routed_bot_id`（仅 `project_access_revoked` 的 `add_participant` 回答写非空值，旧记录省略）。
- 新常量 `AGENT_SESSION_END_REASON_PARTICIPANT_REMOVED = "participant_removed"`。
- `chat.agent_session.start` 仍按 Agent 启动，但校验 Agent 所属 Bot 是 active Chat participant、该 Bot 在该 Chat 没有非终态 session；允许不同 Bot 在同一 Chat 各自启动。`chat.agent_session.switch` 只在同一 Bot participant 的 Agent 之间切换，跨 Bot 的 Agent 拒绝，必须使用新 participant/session 路径。

### 4. `add_participant` 自动路由

`project_access_revoked` Decision 的 `add_participant` 不再是 audit-only：

- `decision.respond` 的 `target_bot_id` 指定替代 participant；host 在锁内校验 target Bot active、canonical、非被撤销 Bot、Project Chat 中有 active membership，且不是 Chat 已有的 active participant 时可新增 participant（写 `chat.participant.added` + audit）。
- host 将被撤销 Bot 的 participant 关系置为 `removed`（若尚未在撤销收敛中移除），结束其旧 session（已由撤销收敛完成），并记录 target Bot 为该 Decision 的 `routed_bot_id`；audit 写 `project.access.add_participant`（resolved，detail 含 Project/Bot/Chat/target Bot）。
- 自动路由：`add_participant` 回答成功后，该 Chat 的默认 recipient 解析到 target/剩余的授权 participant——若 target 是唯一 active participant，之后未带 `recipient_bot_id` 的 `chat.send` 自动路由到 target；若 Chat 还有其他 active participant，则仍按 §1 要求显式 `recipient_bot_id`。host 不自动创建 target 的 Agent/AgentSession，owner 仍需为该 Bot 启动 session；没有 active session 时发送返回 conflict。
- 已有其他 authorized participant 的多 Bot Chat：若 owner 回答 `add_participant` 且省略 `target_bot_id`，host 仅在 Chat 已有恰好 1 个其他 active authorized participant 时把该 participant 作为自动路由目标（写 `routed_bot_id`，不新增 participant）；有多个候选或没有候选时返回 conflict（`target_bot_id required`），Decision 保持 pending。单 Bot revoked Chat 没有其他 participant，因此必须给 `target_bot_id`。
- `regrant`：恢复 membership 并恢复被撤销 Bot 的 participant active 关系（写 `chat.participant.added` 与 `project.membership.regrant` audit）；旧 ended session 不复用，owner 可为它启动新 session。`archive_chat` 仍归档 Chat 只读。重复/陈旧回答仍按 Decision 规则 conflict，不重复新增 participant/session/audit。

### 5. Project membership 撤销与多 participant 收敛

- `project.membership.remove` 对每个 Project active Chat：结束**被撤销 Bot** 的 active/nonterminal session（`end_reason=project_access_revoked`），仅将被撤销 Bot 的 participant 标记 `removed`（`chat.participant.removed`，reason 记录 membership revoke），并写一条 owner Decision scoped 到 Project/Bot/Chat/ended session。其他 Bot 的 participant 与 session 不受影响，Chat 继续可用。
- 若 Chat 仍有其他 active authorized participant，Chat 保持 `active` 且普通路由/显式寻址照常；若被撤销 Bot 是该 Chat 唯一 active participant，Chat 进入 owner-blocked 状态（无 active participant、无 active session、pending Decision），`chat.send`、`chat.agent_session.start`、`task.create`、`run.create` 返回 conflict/unauthorized，直到 `regrant`、`add_participant`（带 target）或 `archive_chat` 解决。
- 撤销/移除 participant 仍过期旧 session 的审批/permission/recovery Decision；旧 session 历史保留但旧权限不复用。`chat.participant.remove` 与 membership 撤销共用结束 session 的投影/审计规则；同一 `client_request_id` 重试幂等，重复移除不新增事件或 Decision。

### 6. 桌面第一切片

- Workroom Chat detail 显示 participant 列表与每个 participant 的 AgentSession 状态，Chat ID/deep-link 不变；`participant_states` 多 Bot 时以各 Bot 为准，单 Bot 仍读旧 `active_agent_session` 字段保持兼容。
- composer 的 recipient 选择：只有一个 active participant 时不显示选择器、沿用默认发送；多个 active participant 时显示 recipient 选择器，发送带 `recipient_bot_id`，无 active session 的 recipient 显示需要启动 session 的提示而不发送。`Start session` 绑定当前 recipient 的 Agent/Bot。
- Chat transcript 的 owner 消息在已知 recipient 时显示目标 Bot 名（旧消息无字段不显示）；assistant 消息继续按 session 解析 Bot 名。
- Project access revocation Decision sheet 的 `add_participant` 选项在 P4 下要求选择 authorized target Bot（从 owner 可见的 active Project members/已有 participant 中选）；提交 `decision.respond` 带 `target_bot_id`。单 Bot Chat 无候选时选项显示需要先添加 Project membership 或改用 archive，不发送空 target。
- 现有 `MONEXUS_SCENE_CHAT` 场景保留；新增多 Bot 场景 fixture 展示两个 participant 的 session 状态与 recipient 选择器；单 Bot 场景不显示选择器、不改变截图基线。

### 7. 不做与回滚

- 不做自主多 Bot 同轮回复、广播 fan-out、Bot 对 Bot 协商/投票、自动启动 target AgentSession、跨 Bot Agent switch、多 Agent 同轮参与、Chat ID 迁移、第三个 Chats 目的地。
- 不改变 Bot 创建策略、权限 ceiling、Project membership 语义和单 Bot 默认发送路径。
- 回滚：ChatRecord/Chat ID 无变更，participant 关系与 `participant_states` 可忽略后旧单 Bot 路径仍可读；但已经存在多 Bot 多 active session 的 Chat 需先归档/结束额外 session 才能回到单 session 约束。回滚不删除历史事件和 Chat transcript。

## 验证

- contracts：`ChatParticipantState`/`ChatDetail.participant_states`/`ChatMessage.recipient_bot_id`/`ChatSendResult.routed_bot_id`/`DecisionRecord.routed_bot_id` 的 JSON 往返与旧 payload 省略兼容；`recipient_bot_id`、`target_bot_id` 参数 helper；participant event builder 不丢字段。
- invariants：多 participant Chat 合法；同一 `(chat,bot)` 第二个非终态 session 被拒；不同 Bot 各一非终态 session 合法；每个 active participant 缺 Project membership 被拒；Agent-as-participant 仍被拒；archived Chat 无 session/无新 participant；cross-Bot switch 拒绝。
- machines：迁移回填 `agent_sessions.bot_id` 与新 partial unique index；多 participant create/add/remove replay；membership removal 仅结束被撤销 Bot session、移除其 participant、保留其他 participant/session；单 Bot revoked Chat 的 blocked 状态由 `regrant` 恢复 participant active。
- host：`chat.participant.add` 校验/幂等/audit/project access；`chat.participant.remove` 结束 session（`participant_removed`）/拒绝最后 participant；`chat.send` 单 Bot 默认、multi-Bot 无 recipient conflict、显式 recipient 路由目标 session、错误 Bot/无 session/无 membership 拒绝、audit 带 recipient Bot 与 session；`chat.agent_session.start` 允许不同 Bot 各自 session、拒绝同 Bot 第二个；`add_participant` 带 `target_bot_id` 新增 participant、记录 `routed_bot_id`、自动路由后续无 recipient 发送；无其他 participant 且无 target conflict 且 Decision 仍 pending；已有唯一 authorized participant 时省略 target 自动路由；`regrant` 恢复 participant active；重启 replay 仍一致。
- desktop：participant 列表/recipient 选择器在单 Bot 隐藏、多 Bot 显示；发送带 recipient；no-session 提示；Decision sheet target 选择/无候选禁用；多 Bot 场景 fixture；旧单 Bot 场景截图不回归。
- 真实 host（临时 state/HOME，mock ACP）：新增多 Bot smoke 覆盖两个 Bot 各自 session、显式 recipient 发送与错误 recipient；`add_participant` Decision 自动路由；重启后 Chat ID、participant、session 与历史仍可读。
- 全量：`moon check` 无生产/测试警告；全量测试与相关 smoke 全绿；真实桌面 + 隔离临时 host 走查加第二 Bot → 显式寻址发送 → 撤销被撤销 Bot 的 membership → Decision 选 target 自动路由 → 重启，双语场景截图无截断。

### 验收证据（2026-12-21）

- 真实 host smoke：在全新 release host 与隔离临时 state/HOME 上运行 `scripts/multi_bot_smoke.sh`，59/59 通过：新增 Bot B 后 Chat ID 不变、两个 Bot 各自持有 AgentSession、单 Bot/多 Bot 发送规则、显式 recipient 路由与错误 recipient（Agent id、outsider、无 session）拒绝、`task.create` recipient 归属、`run.create` 继承 Task session 边界、participant remove 与 membership 撤销收敛、`add_participant` 显式 target 与唯一剩余 participant 自动路由、blocked Chat 拒绝、重启后 Chat ID/participant/session/transcript/routed Bot 仍可读。`scripts/chat_task_smoke.sh` 208/208 通过，确认单 Bot 回归未破坏 W4/W5 闭环。
- 测试与静态检查：`moon test --target native` 全量 1136 passed / 0 failed（环境受限的 bwrap、Docker、credential、pty E2E skip 符合预期）；`apps/desktop/app` 430 passed / 0 failed；`moon check --target native -d` 对产品与测试源码无警告，`scripts/check_production_warnings.py` 报告 `production warnings: none`。
- 真实桌面 + 隔离临时 host 走查：全新 release host 与桌面窗口（不触碰 owner `~/.monexus`）覆盖加第二 Bot → 显式 recipient 发送 → 撤销被撤销 Bot 的 membership → Decision 选 target 自动路由 → host 重启。Today 的 `project_access_revoked` Decision 行归属其 owner Bot 而非 Chat 主 participant；Decision sheet 显示自身 agent/scope（Bot + 被撤销 AgentSession）；target 选择器只列出 authorized active Bot 并排除被撤销 Bot，无候选时禁用 Add authorized participant；回答后 Decision 关闭并刷新 Today/Bot 徽标。Workroom 仅在多个 active participant 时显示 Recipient 选择器；选中 Builder 后 Agent/Executor 与发送路由都跟随 Builder 的 participant state（`recipient_bot_id=Builder`，assistant 绑定 Builder session）；重启后两个 participant session 均以 `host_restarted` 结束，Today Closed 行归属主 active participant，Workroom 显示 restart boundary 与 recipient start hint，Start session 启动所选 recipient 的新 Builder session。No-session recipient 的 rail executor 不再回退 legacy Chat Agent。
- 桌面投影修正：`chat_projection_from_detail` 优先从 `participant_states` 选择主 participant（等待 owner → 失败/失联 → live session → 首个 active participant），不再读 legacy 最新 Agent；Chat-scoped Decision 归属与作用域绑定 Decision 自己的 Bot/Agent；Workroom executor、`composer_agent_id` 与 session/Chat 链接均按 participant state 解析。桌面 `p4_multi_bot_chat_wbtest.mbt` 与 scene fixture 测试覆盖上述行为、host 形态的 no-session state、Decision 单选/禁用与重启模型。
- 场景截图：`MONEXUS_SCENE_CHAT=demo` + `MONEXUS_SCENE_PAGE=Workroom` 搭配 `MONEXUS_SCENE_CHAT_MULTIBOT=demo` / `no-session` 的英中 1280×800 截图全部走查，无 loading 占位与折行截断；单 Bot `MONEXUS_SCENE_CHAT=demo` 英文基线截图无 Recipient 选择器且保持原样。

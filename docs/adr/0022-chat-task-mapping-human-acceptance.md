# ADR-0022：聊天与 Task 的映射，以及人工验收

- 状态：Accepted（2026-12-13）
- 日期：2026-12-13
- 依据：`docs/product-direction.md` §5、§8 决策 3、§12；ADR-0017 §1.3（Task 可关联 Chat）；ADR-0020 §4（Evidence 门与 Review 投影）、§6.3（T7）；ADR-0021 §4（失败分类）；`packages/contracts/task.mbt`、`packages/contracts/bots.mbt`、`services/host/agents.mbt`、`services/host/bots.mbt`、`services/host/tasks.mbt`、`packages/machines/task_store.mbt`
- 关系：本 ADR 增加「人工验收」这第二种完成方式，因此修改 ADR-0020 对 Evidence 的定义。它只适用于**显式声明人工验收、且绑定 Chat** 的 Task；Team Task、带 `verify[]` 的 Task 和既有 Evidence 门完全不变。它也把 ADR-0017 §1.3 里预留的 `Task.chat_id` 正式落地。

## 背景

- 非代码活的交活入口是聊天：owner 在 Chat 里说清楚要什么，Bot 在同一个 Chat 里回复。现在这类活不进 Task/Run，于是没有状态、没有审计、没有「做完」的判据（`docs/product-direction.md` §5）。
- 命令验收只覆盖代码活。Team Lite 的 Review 是 Team+Plan 的只读投影，不能结算一件普通 Task。
- Agent 运行时只在 ACP prompt 响应到达时有一次可靠的「这一轮说完了」信号（`services/host/agents.mbt` 的 `handle_agent_response`），并把它落成一条 assistant `ChatMessage`。会话结束不是轮次信号。

## 决策

### 1. 映射：一个 Task 最多属于一个 Chat

`TaskRecord` 增加 `chat_id`（可空）。非空表示这件活来自聊天：

- host 在 `task.create` 收到 `chat_id` 时校验 Chat 存在；`project_id` 为空时取 Chat 的 `project_id`；`assignee_bot_id` 为空时取 Chat 的 active Bot 参与者，使这件活出现在该 Bot 的主页和「今日」的汇总里。
- 这种 Task 创建即 `running`，不产生 Run：执行就是 Chat 里的 AgentSession。普通 Task 的创建状态仍只有 `draft`/`planned`/`ready`。
- `chat_id` 为空时 JSON 不写该字段，旧 Task 的序列化保持逐字节不变。
- 一个 Chat 可以先后有多件聊天 Task。轮次结算只认该 Chat 中**最新的、仍在 `running` 的**人工验收 Task（按 `updated_at`）。

### 2. 人工验收的声明

`TaskRecord` 增加 `accept_mode`：`""`（默认，走既有 Evidence 门）或 `"human"`。约束：

1. `"human"` 必须与**非空 `chat_id`** 一起出现；二者缺一即拒绝创建。
2. 人工验收 Task 不得带 `verify[]`，也不得属于 Team（`team_id == ""`）。
3. 人工验收 Task 没有 Run，因此**永不自动成功**；成功只来自 owner 的 `accept`。

这保持了 ADR-0020 T7 的原意：没有可核验的 Evidence，Task 不得 done。人工验收只是把「owner 点头」升级为一种显式、可审计的完成依据，而不是给全体 Task 开一条静默放行的路。

### 3. 三个结果与状态迁移

新 RPC `task.review`，参数 `task_id`、`outcome`、`note`、`by`，结果为更新后的 Task。

| outcome | 语义 | 状态迁移 | note |
|---|---|---|---|
| `accept` | 通过 | `running`/`waiting_approval`/`waiting_owner` → `succeeded` | 可选 |
| `changes` | 要改 | `waiting_approval`/`waiting_owner` → `running`；已在 `running` 则只记录评审 | 必填，作为给 Bot 的修改要求 |
| `reject` | 驳回 | 任意非终态 → `failed` | 必填，作为驳回理由 |

- `accept` 要求关联 Chat 里至少有一条 assistant 消息，且其 `created_at` 不早于这件 Task 的创建时间（或最近一次 `changes` 的时间）。没有产出时不能通过。
- 终态 Task、非人工验收 Task、未知 outcome、`changes`/`reject` 缺 note，全部拒绝。
- 轮次结算：`handle_agent_response` 记录一条 assistant 消息后，若该 Chat 有最新的 `running` 人工验收 Task，它进入 `waiting_approval`（普通 `task.status.changed` 事件）。于是它出现在「需要你」；owner 通过/要改/驳回后，下一次 Bot 回复会再次把它送回 `waiting_approval`。

### 4. 记录

`TaskRecord.review` 是最近一次评审的 `TaskReview`，包含 `outcome`、`note`、`by`、`at`、`message_id`、`message_digest`：`message_id` 指向被通过/被评的那条 assistant `ChatMessage`，形成「owner 点过哪一版」的证据指针。`accept` 的 `by`/`at` 就是验收人/时间，不另设 `accepted_by`/`accepted_at`。

- 每次评审写一条 `task.reviewed` 事件，payload 为更新后的 TaskRecord；`task.` 前缀的既有投影重建逻辑已经覆盖它，不需要新表。
- 不创建 Decision：人工验收是 owner 的直接动作，不是待办审批，不进收件箱。聊天 Task 不走 Verify/Recovery Decision。
- V1 没有账户体系，`by` 默认 `owner`，与 Decision 的 `answered_by` 一致。

### 5. 桌面语义

- Chat 输入区的「交活」= 把输入框里的这段话发给 Bot，并创建一件绑定该 Chat 的人工验收 Task。Task 标题取首行（截断），`goal` 取全文；不另开表单。
- Bot 回复后 Task 进入 `waiting_approval`。Chat 里出现验收条：`通过` / `要改` / `驳回`，附理由输入。`要改` 记录评审后，若 AgentSession 仍在运行，就把理由作为下一条消息发给 Bot；否则放进输入框，由 owner 自己发送。
- Task 详情页对人工验收 Task 显示同一条验收动作与最近一次评审；聊天 Task 在「今日」和 Bot 主页的行点开进 Chat，因为工作与验收都在那里。
- `task.get`/`task.list` 原样带出 `chat_id`、`accept_mode`、`review`，不需要新投影。

### 6. 不做与回滚

- 不做自动通过、不做 Bot 自评自批、不做逐条消息审批、不复用 Team Review。
- 外部取活渠道（IM、邮件）仍在 W6 之后。
- 回滚：三个新字段都可空且不写空值，旧投影可读；删除字段后旧 Task 仍按既有 Evidence 门工作。

## 验证

- contracts：`TaskReview` 与带 `chat_id`/`accept_mode` 的 TaskRecord JSON 往返；非法 outcome、`human` 缺 `chat_id` 被拒。
- host：聊天 Task 创建时派生 project/assignee、状态为 `running`；Bot 回复后进入 `waiting_approval`；`accept` → `succeeded` 且 `review.message_id` 指向那条回复；`changes` → `running`，再次回复又回 `waiting_approval`；`reject` → `failed`；命令验收 Task、终态 Task、缺 note 的要改/驳回被拒；Chat 不存在被拒。
- desktop：交活创建并发送；验收条中英文文案与三个动作；`要改` 在活动会话下把理由发给 Bot。
- 真实 host（临时 state/HOME，mock ACP 测试替身）：`scripts/chat_task_smoke.sh` 18 项全绿——交活 → ACP 回合落 assistant 消息 → 自动 `waiting_approval` → 通过（`review.message_id` 指向该回复）→ 重启后 `task.get` 仍读得到；要改 → `running` → 下一轮回复 → 再次待验收 → 通过。

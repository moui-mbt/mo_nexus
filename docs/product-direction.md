# MoNexus 产品方向：以 Bot 为中心的 AI 团队工作台

- 状态：Owner 已确认（2026-12-12）。§8 的六个方向决策按分析推荐全部采纳。
- 日期：2026-12-12
- 依据：[`v0.3-team-lite-plan.md`](v0.3-team-lite-plan.md)（Team Lite 路线图继续有效）、ADR-0020、ADR-0021、[`design-ui.md`](design-ui.md)
- 取代：[`design-team-ui.md`](design-team-ui.md) 中以 Classic 几何和「Chat 是主表面」为前提的约束；README 首段的 V0.1 定位句。

## 1. 定义

MoNexus 是以 Bot 为中心的个人 AI 团队工作台：任何人都能在几分钟内创建 Bot、把活交给它；Bot 拿出可验证的产出，人只在需要时介入。对外面向 OPC（一人公司）/ 智能组织，也称工作台 / 创作台。

判断界面只有一个标准：新用户能否在几分钟内建好第一个 Bot 并交出第一件活；之后能否随时知道什么在跑、什么等他、东西在哪。

## 2. 相对 Orca 的定位

| | Orca | MoNexus |
|---|---|---|
| 中心 | 代码仓库与 worktree，Bot 加在 agent IDE 之上 | Bot 与活；代码工作区只是 Bot 的一种执行环境 |
| 用户 | 开发者 | 各种用户；机器、路径、命令默认隐藏 |
| 信任 | 先汇报后动手、审批模式 | 证据、预算硬停、结构化 Handoff、版本化 Plan、审计事件日志 |
| 不追 | — | 分栏工作区、内置浏览器、模拟器、插件市场 |

对标资料：[orca.dev/bots](https://orca.dev/bots)、[Orca Bots Quickstart](https://orca.dev/docs/bots)（2026-12-12 阅读）。

## 3. 用户与第一件活

以下是待校准的假设，不是调研结论；需要用真实的用户替换。

| 用户 | 第一个 Bot | 第一件活 |
|---|---|---|
| 个人创业者 | 调研员 | 整理 10 个竞品的对比，每天早上更新 |
| 内容创作者 | 写手 | 把本周素材变成 3 个选题和初稿，发布前给 owner 审 |
| 小团队负责人 | 运营 | 每周一汇总渠道数据出周报草稿，标出异常 |

共性：产出是文档、表格、报告；活来自聊天、日程、消息；验收是「owner 看过并点头」。

## 4. 工作台与创作台

同一份数据的两个视角，不是两个模式。

- **工作台**回答「谁在干什么、什么等我、花了多少」：以 Bot 和活为中心的总览。
- **创作台**回答「这个东西做到哪了、好不好、我要不要改」：一件活打开后的主区域，一边是 Bot，一边是产出。
- 聊天不是首屏，是创作台里 Bot 的那一侧。

## 5. 核心闭环

| 环节 | 目标承载 | 2026-12-12 的现状 | 切片 |
|---|---|---|---|
| 建 Bot | 「+ → 选模板 → 起名写职责 → 开聊」 | 五步工程操作：Bot、Agent、项目、聊天各自手填 | W2 |
| 交活 | 聊天、日程、@、外部渠道 | 聊天；触发器只创建 Task；无 @、无连接器 | W4、W6 以后 |
| 执行 | 所有活都进 Task / Run，有预算和证据 | 聊天里交的活不进 Task / Run | W4 |
| 介入 | 「需要你」在首页和 Bot 主页顶部，带建议回复 | 入口在收件箱 | W3、W7（已并入「今日」和 Bot 主页「需要你」，完整详情为决策 sheet） |
| 验收 | 命令验收或人工验收，由活声明 | 只有命令退出码 | W4 |
| 沉淀 | Bot 的记忆可读可改；聊天、Task、决策可互查 | 记忆已投影：host 每个 Bot 一份 `MEMORY.md`，`bot.memory.read/write` 可读可改，桌面 Bot 主页右栏与记忆 tab 已落地（2026-12-19）；聊天与 Task 的映射见 W4/W5 | W4、W5（记忆已于 2026-12-19 落地） |

## 6. 信息架构

一级导航按对象分：**今日、Bots、自动化、团队**；设置在底部。

- 「今日」是首屏，分三段：需要你、进行中、最近的产出。没有图表。
- 收件箱并入「今日」和 Bot 主页的「需要你」。
- 项目、机器、终端、worktree、command/args、id 收进设置的「高级」，本地默认全自动。
- 外部取活渠道（IM、邮件）在 W6 以后，先复用 webhook 触发器。

五个关键屏的规格见 [`design-ui.md`](design-ui.md)，设计稿见 [`wireframes/`](wireframes/)。

## 7. 视觉

一套皮肤：纸墨石的语义 token（见 `apps/desktop/app/theme.mbt`）加「列表 + 详情」两栏骨架。不用气泡，不用微信绿。W6 已落地：只有一套 `Palette` 和一条 `shell_view`，模型、设置与环境里都没有 preset 开关，`MONEXUS_UI` 不再被读取。

## 8. 已确认的决策（2026-12-12）

| # | 决策 | 结论 | 不这样做的后果 |
|---|---|---|---|
| 1 | 以 Bot 为中心还是以聊天为中心 | 以 Bot 为中心 | 工作台和团队能力没有入口 |
| 2 | 皮肤收敛以谁为底 | 纸墨石为底 | 要补一套完整的 token 和组件规范 |
| 3 | 聊天与 Task 的映射，并加入人工验收 | 一起做（W4，ADR-0022） | 非代码活留在可信闭环之外 |
| 4 | 默认隐藏机器、路径、命令 | 隐藏；以本机已登录的 agent 为前提 | 非技术用户在第一步就卡住 |
| 5 | 创作台第一版支持的产出 | 仅 Markdown 与文本 | 至少多两周，且依赖未核实的 MoUI 能力 |
| 6 | 外部取活渠道 | W6 以后 | 没有活的对象和人工验收，进来的活无法验收 |

## 9. 不做

分栏工作区、内置浏览器、模拟器、插件市场、自主多 Bot 群聊（ADR-0024 第一切片只开放显式 recipient 寻址与多 Bot 参与者）、移动端、第三套皮肤、组织架构与 HR。Team Lite 的其余非目标见 `v0.3-team-lite-plan.md` §2.3。

## 10. 方向对错的信号

1. 清空状态后，从打开到第一句 Bot 回复要多久。
2. 非代码活上，每件活的人工介入次数。
3. 「上周为什么让它这么做」能否在一分钟内找回。
4. 每周经 owner 点头验收完成的非代码活有几件。
5. 越权和误批准是否为 0。

Bot 数、消息数、Token 数不作为方向信号。

## 11. 推进切片

| 周 | 切片 | 怎么算过 | 状态 |
|---|---|---|---|
| W1 | 方向文档、UI 文档合并、三张设计稿 | 设计稿评审通过 | 已完成，待 owner 评审设计稿 |
| W2 | 三步建 Bot，Bot 主页升一等入口 | 没用过的人 5 分钟内建好 Bot 并收到第一句回复 | 向导已实现。2026-12-12 在真实 host 上按向导的顺序走完 RPC，6–10 秒收到第一句回复；桌面窗口里的真人走查未做。Bot 主页已按设计稿改版：身份头 + 工作列（需要你 → 进行中 → 已计划 → 已关闭；聊天与 Task 走同一套投影）+ 右栏（现在 / 职责 / 记忆 / 最近的产出 / 高级），示例场景截图已走查；共享记忆 rail 与记忆 tab 编辑器（2026-12-19）也已落地；Agent 创建策略（ADR-0017 §4.2，2026-12-20）也已落地：Bot Agents tab 的 Off/Ask/Auto、Agent 数量/并发 cap 与软件 allowlist 经 `bot.policy.update` 保存并审计，Ask 创建返回一次性 owner Decision、批准后用同一请求身份重试并原子消费，Off 拒绝并审计 `bot.agent.creation_denied` `policy_off`，Auto 在 cap/allowlist/权限上限内创建并审计；真实桌面与隔离临时 host 走查 Ask/Off 闭环通过；项目成员撤销收敛（ADR-0017 §3.6，2026-12-20）也已落地：移除 active membership 会结束该 Project 下受影响 Chat 的 active AgentSession（`end_reason=project_access_revoked`）、停止 live runtime、拒绝后续 turn/Run/启动并生成可读 owner Decision（`regrant` / `add_participant` / `archive_chat`），缓存内同请求重试返回既有结果而重复移除不新增事件或 Decision；桌面 Workroom 与浮动 Agent 面板禁用撤销 Chat 的输入并显示 Decision，`regrant` 后解锁并启动新 AgentSession（旧历史保留），`archive_chat` 后显示 `Ended · Chat archived` 只读；backend 345、desktop 412、全量 1107 测试与 chat_task 208 / task 84 / recovery 76 / agent 80（1 skip）smoke 全绿，真实桌面+隔离临时 host 走查与双语 1280×800 截图通过；2026-12-20 owner 验收与性能走查通过（见 ADR-0017 P3 验收增补） |
| W3 | 「今日」首页 | 打开 10 秒内说得出什么在跑、什么等我 | 已实现（`apps/desktop/app/today_view.mbt`）：默认首屏；侧栏「今日」入口带等你数；工作列汇总所有 Bot 的活（行上标 Bot 名，决策可就地批准）；右栏列出每个 Bot 的状态（点开即 Bot 主页）与最近的产出（host `artifact.recent` 投影：每个 Task 最新保存的文档版本，最新在前，最多 6 条；点一行切到该 Task 的 Chat 并打开创作台）。没有日期（窗口没有本地时钟），本周数字等 host 投影后再上 |
| W4 | 聊天与 Task 的映射，人工验收 | 一件非代码活走完交活、执行、点头、done 并留下记录 | 已实现（ADR-0022）：Chat 输入区的「交活」把这段话发给 Bot，并建一件绑定该 Chat、`accept_mode=human` 的 Task（标题取首行、`goal` 取全文）；Bot 每轮回复由 host 记为 assistant 消息后，把最新的 running 聊天 Task 送进 `waiting_approval`；Chat 验收条与 Task 详情都能「通过 / 要改 / 驳回」，要改带理由且在活动会话下直接发回 Bot，否则留在输入框；`task.review` 落 `review` 记录（含回复 `message_id`）并追加 `task.reviewed` 事件。命令验收与 Team Review 未动。桌面 389 个、全量 1075 个测试全绿；`scripts/chat_task_smoke.sh` 在真实 host 上 105 项全绿（含重启后记录仍可读）。2026-12-20 增补 ADR-0017 P3 集成：Task/Run/Artifact 关联 Chat 与 canonical AgentSession（Run 的 runtime `session_id` 映射到 canonical 边界），run-owned Artifact 保留 `run_id`；Approval/permission/recovery/verify Decision 绑定 Project/Bot/Chat/AgentSession 作用域，approval 另带 risk；审批消费在 host 锁内原子复核，陈旧审批 fail-closed，重放不重复执行/Run 结算；旧 session 审批保留为 History-only 且不能授权新 session；桌面 Task/Run/Artifact/Decision 卡片与 Workroom focus bar 可回到对应边界，legacy Inbox 展示 scope/risk；backend 343、desktop 411、全量 1104 测试、chat_task 208 / task 84 / recovery 76 / agent 80（1 skip）smoke 全绿，真实桌面+隔离临时 host 走查与双语 1280×2600 Run 场景截图通过 |
| W5 | 创作台第一版 | 产出存在 host，不在桌面本地 | 已实现（ADR-0023）：聊天 Task 的「已记录的活」条新增「产出」，同页切成 336pt 对话 + 产出；产出是 Markdown，按不可变版本存 host（`artifact.save/list/read`，`base_version` 冲突拒绝、脱敏、256 KiB 上限），重启后仍可读；无产出时草稿取最新 Bot 回复，验收仍在产出页脚走 `task.review`。桌面 389 个、contracts 121 / machines 82 / host 133 / desktop 389 共 725 个相关包测试与全量 1075 个测试全绿；`scripts/chat_task_smoke.sh` 在真实 host 上 105 项全绿（含 Bot 回复写入 Task 摘要、重启后仍可读、两版产出与重启后读取、`artifact.recent` 只回最新版、`bot_id` 过滤只回该 Bot 且重启后仍在）。2026-12-19 增补 Bot 自述与证据折叠：聊天 Task 结算时 host 把脱敏、限长（600 字）的 Bot 回复写入 `result_summary`；Task 详情以 Markdown 块渲染 Bot 自述，创作台页脚显示一行纯文本预览；Run 详情证据卡片默认收起命令输出与产物行，逐项 Show/Hide output 展开，切换 Run/Task 重置。2026-12-19 修复：Chat 提交后的 Bot 回复与浮动 Agent 面板以 Markdown 块渲染，流式阶段与长回复揭示未完成时保持纯文本，完成后不再停留源码分块；详情栏「最近一次执行」用纯文本摘要；今日/首页摘要行同步用纯文本预览；侧栏与状态栏主机连接态一致。2026-12-19 收件箱并入：侧栏与顶栏不再有 Inbox 入口，owner 级决策与超过两个选项（或无预设选项）的决策在「今日」和 Bot 主页「需要你」打开覆盖当前页面的 700pt 决策详情 sheet（完整 detail、全部选项、自由文本回答、Open Chat/Open Team 链接），导航变化、Close 或 Escape 即收起（新对话等离开当前表面的动作也会关闭）；旧 Inbox 路由仅保留给遗留深链与场景。双语 1280×800 场景截图通过。2026-12-19 增补「今日」最近产出 rail：host 新增 `artifact.recent`，返回每个 Task 最新保存的文档版本（新到旧，最多 6 条），桌面在连接、刷新今日和 `artifact.created` 事件后加载，点产出行切到对应 Chat 并打开创作台；同日 Bot 主页右栏也读同一个投影的 `bot_id` 过滤版（host 按 Task 的 `assignee_bot_id` 只回该 Bot 的 Task），打开 Bot、切回主页、切 Bot 与 `artifact.created` 事件时加载，切走 Bot 的迟到回答不落到新 Bot，点行同样切 Chat 开创作台。2026-12-19 Bot 共享记忆（ADR-0017 §5.1）：host 每个 Bot 一份 `state_dir/bots/<bot_id>/MEMORY.md`（目录 0700、文件 0644），`bot.memory.read` 返回内容与确定性 digest，`bot.memory.write` 以 `base_digest` 拒绝陈旧保存、脱敏疑似密钥、限 262144 字节、同名内容为无审计 no-op，变更写入发出 `bot.memory.write.requested` / `.committed` 并落不可变 diff Artifact；Bot 的所有 Agent 启动时注入共享记忆（Chat 会话把记忆上下文推迟到首条消息发送时注入），legacy Agent 仍保留私有 `MEMORY.md`；桌面 Bot 主页右栏读记忆（计数、最多三行、`+N`、查看和编辑），记忆 tab 用受控 Markdown 编辑器保存与刷新，后台刷新在脏草稿时保留草稿并警告、保存时继续输入不被覆盖、迟到回答按 Bot 丢弃、冲突与脱敏提示双语；work 场景 fixture 播三条记忆，`MONEXUS_SCENE_BOT_TAB=memory` 可截记忆 tab 编辑器，双语 1280×800 截图通过。2026-12-19 同 Chat 切换智能体（ADR-0017 §3.5）：host `chat.agent.switch` 先准备目标 runtime 并在单一事务中结束旧会话、写入 `chat.agent.switched` 与 system 交接边界（权限旧/新快照与继承说明）、开始新会话，五条事件共享 `correlation_id` 与基础幂等键；准备/提交失败丢弃目标 runtime 并保留旧会话；同 `client_request_id` 重试在响应缓存丢失或 host 重启后由已提交事件重放，不重复切换；桌面 Chat 输入区提供智能体选择、切换中锁定输入与发送、失败保留旧会话并提示、迟到回答按 Chat 丢弃，交接后在对话中显示边界卡片；双语 1280×800 switching/handoff 场景截图通过 |
| W6 | 收敛皮肤，文档对齐 | 只剩一套 token 和一套 preset 代码 | 已实现（W6）：`theme.mbt` 只保留纸墨石 `Palette(mode)`，删除 Compact token、`UiPreset`、`MONEXUS_UI` 与 `compact_view.mbt`；`view` 固定走 `shell_view`，设置页只剩浅色/深色与语言；文档移除双 preset 规格与微信皮肤。桌面 389 个、全量 1075 个测试全绿 |
| W7 | 自动化顶层页与 Teams 顶层入口 | 一级导航「今日 · 自动化 · 团队（+ Bots 列表）」可用，Manage 只留 Projects/Bots/Machines | 自动化已实现（`d4826f7`）：顶层列表、host `trigger.list` 投影与 RPC 驱动的停用/启用；Teams 已升为顶层页与侧栏一级入口（2026-12-19）：带已加载计数、目录/驾驶舱、刷新与深链闭环，中文统一为「团队」。无 Chat 的 Team/owner 决策现已并入「今日」与 Team lead Bot 首页的「需要你」：Team 决策行打开对应驾驶舱（Plan 审批进 Plan，Review 进 Work & Review）；owner 级决策与超过两个选项或无预设选项的决策打开覆盖当前页面的 700pt 决策详情 sheet（完整 detail、所有选项、自由文本回答与 Chat/Team 深链），导航变化、Close 或 Escape 即收起。侧栏与顶栏不再有 Inbox 入口，旧 Inbox 路由仅留作遗留深链。应用 389 个测试全绿，双语 1280×800 场景截图与临时 host E2E（目录/驾驶舱/刷新/Manage 无 Teams tab）通过；Inbox 入口与完整详情并入已完成 |
| P4 | 多 Bot Chat 参与者与显式寻址（第一切片，ADR-0024） | 单 Bot Chat 增加第二参与者后 Chat ID/深链不变；owner 显式 recipient 路由到该 Bot 自己的 AgentSession；`add_participant` 自动路由与撤销/重启后仍可读 | 已实现（ADR-0024 第一切片，2026-12-21）：同一 Chat 支持多个 active Bot participant，各自独立 AgentSession 与 Project membership；`chat.send`/`task.create` 在多 participant Chat 要求显式 `recipient_bot_id`，单 participant 省略时沿用默认路径，错误 recipient/无 session 拒绝且不借用其他 Bot session；`ChatDetail.participant_states` 返回各 participant session/Agent 状态，旧字段单 Bot 兼容；`project_access_revoked` Decision 的 `add_participant` 支持 `target_bot_id` 校验与唯一其他 participant 自动路由，记录 `routed_bot_id` 并审计，`run.create` 继承 Task 的 assignee/session 边界；桌面 Workroom 多 Bot recipient 选择器、无 session 启动提示、participant 投影、Decision target 选择器与重启后续走查通过。全量 1136、desktop 430 测试与 `multi_bot_smoke.sh` 59 / `chat_task_smoke.sh` 208 全绿；真实桌面 + 隔离临时 host 走查（加第二 Bot → 显式寻址 → 撤销 membership → Decision 选 target 自动路由 → 重启）与双语 1280×800 `demo`/`no-session` 截图及单 Bot 基线截图通过 |

应该停：重新引入第二套 token 或 preset；给单皮肤加微信式气泡细节；在单皮肤几何里继续往「管理」加 tab；再做工程向页面。

## 12. 与现有路线图的关系

Team Lite 路线图和 ADR-0020 / ADR-0021 的不变量继续有效。决策 3 需要新增「人工验收」这一种验收方式，会修改 ADR-0020 对 Evidence 的定义，必须先写 ADR-0022 并合并；在那之前，任何实现不得绕过「没有 verified 或 owner waived 的 Evidence，Task 不能 done」。

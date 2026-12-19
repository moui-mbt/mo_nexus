# ADR-0023：创作台第一版——一件活的产出存在 host

- 状态：Accepted（2026-12-13）
- 日期：2026-12-13
- 依据：`docs/product-direction.md` §4、§8 决策 5、§11 W5；`docs/design-ui.md`「一件活的进行视图」「审阅与验收」；`docs/wireframes/work-view.html`；ADR-0017 §1.1（Artifact 是一等对象，`art_` 前缀）、§1.3（Task 与 Artifact 的关系）；ADR-0022（聊天 Task 与人工验收）；`packages/contracts/agent.mbt`、`packages/contracts/task.mbt`、`packages/machines/agent_store.mbt`、`services/host/tasks.mbt`、`apps/desktop/app/workroom_view.mbt`
- 关系：本 ADR 把 W4 的聊天 Task 接上「产出」这一侧：Task 可以有 Markdown/文本产出，产出存在 host，桌面只是视图。它不改变 ADR-0022 的验收语义；人工验收仍只看「owner 看过并点头」，产出不是新的完成判据。

## 背景

- W4 之后，一件非代码活能在 Chat 里交活、执行、验收，但「产出」仍只存在于聊天记录里。设计稿的创作台要求一件活打开后左边是 Bot、右边是产出（`docs/wireframes/work-view.html`）。
- 桌面现有的 Markdown 笔记编辑器把笔记写成桌面本地文件（`apps/desktop/app/float_workspace.mbt` 的 `notes/`）。这违反 W5 的通过条件「产出存在 host，不在桌面本地」，也无法让别的窗口、别的机器或重启后的 host 看到同一份产出。
- host 已经有 `ArtifactRecord`（`art_`）和 `artifact.read`，但 Artifact 只由 Run 的输出和 Agent 记忆快照写入，没有 Task 归属、没有版本、没有写入 RPC。
- 已确认的边界（`product-direction.md` §8 决策 5）：第一版只支持 Markdown 与文本。

## 决策

### 1. 产出 = 挂在 Task 上的 Markdown 文档

`ArtifactRecord` 增加三个可空字段：

| 字段 | 含义 |
|---|---|
| `task_id` | 非空表示这是某件活的产出 |
| `title` | 展示名，默认取 Task 标题并加 `.md`；只用于显示 |
| `version` | 从 1 开始的版本号；同一 Task 的产出是一条递增的版本链 |

新增常量 `ARTIFACT_KIND_DOCUMENT = "document"`，允许的媒体类型只有 `text/markdown` 与 `text/plain`。旧 Artifact（Run 输出、记忆快照）三个字段为空/0，读写不变。

V1 每件 Task 最多一条产出链；`artifact.save` 总是沿用链上最新的 `title`，不接受改名。多个产出、附件、二进制与富媒体不在 V1。

### 2. 存储：不可变版本，文件在 state dir

每次保存写一个新文件：

```
<state_dir>/tasks/<task_id>/outputs/<artifact_id>.md
```

- 内容先经过 `redact_secrets`，再落盘并计算 digest；单次正文上限 256 KiB。
- 旧版本文件保留；`version` 递增，最新版本按 `version` 最大者取。没有原地覆盖，事件日志与文件内容始终一致。
- `artifact.read` 已拒绝读 state dir 之外的文件，继续复用；读取上限沿用现有 cap。
- 写入与 `artifact.created` 事件在同一个 host 事务里完成；重启后从 SQLite 投影读回。

### 3. RPC

| 方法 | 参数 | 结果 |
|---|---|---|
| `artifact.list` | `task_id` | `{artifacts: [...]}`，该 Task 的产出，按 `version` 升序 |
| `artifact.recent` | `bot_id?`（可选；缺省或空串为全局） | `{artifacts: [...]}`，每个 Task 最新保存的文档版本，按时间新到旧，最多 6 条；旧 Run/记忆 Artifact 永不出现；带 `bot_id` 时只回 `task.assignee_bot_id` 匹配该 Bot 的 Task |
| `artifact.save` | `task_id`、`body`、`base_version`、`media_type?` | `{artifact: {...}}` |
| `artifact.read` | `artifact_id` | 现有 `{artifact, text, truncated}` |

`artifact.save` 的规则：

- Task 必须存在且带 `chat_id`（有对话的活）；否则 InvalidRequest/NotFound。
- `base_version = 0` 表示「还没有产出」，仅当链为空时接受；链已存在时传 0 会被 Conflict 拒绝。
- 链已存在时 `base_version` 必须等于最新版本，否则 Conflict（避免两个窗口互相覆盖）。
- `title` 由 host 从 Task 标题派生：截到 120 字符、去掉路径分隔符与 `..`，后缀 `.md`；首次保存时写入。
- 事件仍是 `artifact.created`，payload 带 `task_id`/`title`/`version`。

### 4. 桌面：创作台

- 入口：Chat 的「已记录的活」条新增「产出」。点击后同一页切成创作台：左 336pt 对话、右产出，详情栏隐藏（与设计稿的 336pt conversation + 右产出一致）。
- 右侧：
  - 头部：文件名、`已保存 · 第 N 版` / `未保存` / `正在加载产出…`、`编辑` 或 `预览`、`存为产出`、`关闭`。
  - 正文：预览用 `markdown_viewer`；编辑用 `controlled_markdown_editor`（Markdown 排版即时呈现，V1 不做源码模式与富文本/表格编辑）。
  - 底部：人工验收条（ADR-0022 的三个动作与理由），仅当 Task 可验收时出现；未验收时显示状态与最近评审。保存冲突与加载信息也在这条里，验收前后都可见。
- 首次打开没有产出时，预览内容取该 Chat 最新的 assistant 回复；没有回复时取 Task 的 `result_summary`。owner 点「存为产出」才创建 v1，不自动保存。
- 保存成功后刷新版本号与预览；`base_version` 冲突时显示「其他窗口已保存，先刷新」，不覆盖。
- 聊天侧仍可交活、回复；交活与验收的语义完全复用 ADR-0022。产出不是验收的替代品。
- 「今日」右栏「最近的产出」读 `artifact.recent`：文件图标、文件名，第二行 Bot 名与保存时间；连接、刷新今日和 `artifact.created` 后重读，rail 不另存本地副本。点一行先切到该 Task 的 Chat 再打开创作台。
- Bot 主页右栏「最近的产出」读带 `bot_id` 的 `artifact.recent`：只列分配（`assignee_bot_id`）给该 Bot 的 Task 的最新保存版本，文件名与保存时间；打开 Bot、切回主页、切换 Bot 和 `artifact.created` 事件后重读，切走 Bot 的迟到回答不落到新 Bot；加载、空、失败三态如实显示，点一行同样先切到该 Task 的 Chat 再打开创作台。

### 5. 不做与回滚

- 不做二进制/图片/表格产出、多个产出、重命名、删除、发布、协作编辑、自动保存。
- 不改动 Run 的 Artifact（stdout/diff）路径，也不复用它们作为创作台产出。
- 回滚：三个新字段可空且不写空值，旧 Artifact 可读；删除 `artifact.save/list` 后旧产出文件仍在 state dir，Task 与 Chat 不受影响。

## 验证

- contracts：带 `task_id`/`title`/`version` 的 Artifact JSON 往返；空字段不写出；非法媒体类型被拒。
- machines：artifacts 表迁移后按 `task_id` 列出产出；旧记录读回为空字段。
- host：`artifact.save` 创建 v1、递增版本、拒绝过期 `base_version`、拒绝无 Chat 的 Task、拒绝路径样式标题、脱敏、256 KiB 上限；重启后 `artifact.list/read` 仍可读；`artifact.created` 事件带版本。
- desktop：创作台在聊天 Task 上打开/关闭；无产出时用最新回复做草稿；保存后显示「第 N 版」；`要改` 与 `通过` 仍走 ADR-0022；336pt 对话与产出并排渲染。
- 真实 host（临时 state/HOME，mock ACP）：`scripts/chat_task_smoke.sh` 25 项全绿——交活与验收之后，`artifact.save` 写 v1、`artifact.list/read` 读回、第二版递增、陈旧 `base_version` 被拒，重启后产出链与正文仍可读。
- 全量：桌面 273 个、全量 934 个测试全绿；`moon check` 与 production warnings 均为零。
- 增补（2026-12-19）`artifact.recent`：contracts 命名与 6 条上限；machines 同一 Task 只回最新版本、跨 Task 新到旧、旧 Artifact 排除；host `artifact.recent` 返回每 Task 最新保存版本；desktop 今日 rail 的加载、空、失败三态与点行切 Chat 并开创作台均有测试，场景 fixture 无加载占位。
- 增补（2026-12-19）Bot 主页 recent outputs rail：`artifact.recent` 可选 `bot_id` 过滤，machines 按 `tasks.assignee_bot_id` 只回该 Bot 的 Task 且仍每 Task 取最新版本，host 空串走全局投影；desktop Bot 主页 rail 的加载、空、失败、点行切 Chat 开创作台、切 Bot 丢旧行与迟到回答忽略均有测试；work 场景 fixture 为 `bot_scene_research` 播 `Pricing snapshot.md`，独立 Bot 场景收空列表且无加载占位；桌面 363 个、全量 1033 个测试全绿，`moon check` 无警告；`scripts/chat_task_smoke.sh` 在真实 host 上 32 项全绿（含 `bot_id` 过滤与重启后 scoped 投影仍在）。

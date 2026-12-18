# MoNexus 桌面端 Reducer 拆分方案

- 状态：提案（Proposed），第一阶段已起步（`update_search.mbt`、`update_inbox.mbt` 已拆出并接线，其余 9 组未实施）
- 日期：2026-12-16（2026-12-18 复核：指标按当前 `main` 重测，结论与阶段划分不变；同日拆出两组 reducer，见 §1.1）
- 范围：`apps/desktop/app` 的 TEA 状态与 reducer
- 非目标：不改视觉、不改 RPC 契约、不改页面路由；MoUI 已升级到 0.11.2（见 ADR-0007 修订）
- 依据：[`model.mbt`](../apps/desktop/app/model.mbt)、[`view.mbt`](../apps/desktop/app/view.mbt)、[`program.mbt`](../apps/desktop/app/program.mbt)、[`design-ui.md`](design-ui.md)

## 0. 结论

`apps/desktop/app/model.mbt` 有 **11,078 行**，其中 `update_full` 单函数 **6,865 行**（4208–11072），包含 **304 个顶层 match 分支**；`Msg` 有 **325 个变体**，`Model` 有 **94 个字段**。`view.mbt` 另有 4,593 行。

这不是"代码风格"问题，而是三个具体成本：

1. **review 不可能**：任何 UI 改动都落在一个 6,865 行的 diff 上下文里，reviewer 无法判断影响面。
2. **合并冲突**：两个并行 slice 几乎必然在同一函数里冲突。
3. **测试定位慢**：281 个 desktop 测试里，失败信息只能指向 `update_full`，无法指向具体 feature。

方案：**按 feature 提取 reducer，保持 `Msg`/`Model` 不变；再分阶段拆 `Model`、`Msg`、`view`；最后可选接入 MoUI 0.11 的 `Feature` 组合。** 第一阶段是纯机械移动，281 个测试不需要改一行。

## 1. 现状测量

| 指标 | 数值 |
|---|---:|
| `model.mbt` 行数 | 11,078 |
| `update_full` 行数 | 6,865 |
| `update_full` 顶层分支 | 304 |
| `Msg` 变体 | 325 |
| `Model` 字段 | 94 |
| `view.mbt` 行数 | 4,593 |
| desktop 测试 | 281 |

### 1.1 已经拆出的 reducer

仓库里已有四个成功先例，说明拆分可行（本轮又按同一形态新增两个，见本节表格之后）：

| 文件 | 行数 | 形态 |
|---|---:|---|
| [`bot_setup.mbt`](../apps/desktop/app/bot_setup.mbt) | 831 | `fn bot_setup_update(model, msg) -> (Model, Array[MachineCommand])` |
| [`team_model.mbt`](../apps/desktop/app/team_model.mbt) | 1,519 | 状态 + 纯函数 |
| [`float_workspace.mbt`](../apps/desktop/app/float_workspace.mbt) | 1,127 | 状态 + 纯函数 |
| [`terminal*.mbt`](../apps/desktop/app/terminal.mbt) | ~1,820（不含测试） | 终端状态机独立 |

`update_full` 里已经有一行 `BotSetupOpen | ... => bot_setup_update(model, msg)`，这就是目标形态的样板。

2026-12-18 复核时按这个样板拆出了两组（`Search` 3 个分支、`Inbox` 6 个分支），`update_full` 里各留一行转发：

| 文件 | 行数 | 形态 |
|---|---:|---|
| [`update_search.mbt`](../apps/desktop/app/update_search.mbt) | 63 | `SearchQuery`/`SearchSubmit`/`SearchLoaded` + `_ => (model, none)` |
| [`update_inbox.mbt`](../apps/desktop/app/update_inbox.mbt) | 91 | `Inbox*`/`WorkAnswer` + `_ => (model, none)` |

之所以只挑这两组：它们是唯一在 `update_full` 里**连续且自足**的分支段，剪切—粘贴后逻辑逐字不变，`moon check` 足够证明 `Msg` 的模式匹配仍然穷尽。剩下 9 组与 shell/task 状态交错，需要 `moon test` 作回归门；在无法运行测试的环境里拆它们只有编译保证、没有行为保证，因此留到测试可执行时再做。

### 1.2 分支分组

按消息前缀把 304 个分支归到 11 个 feature（下表各组分支数是 2026-12-16 分组时的快照，合计 308；2026-12-18 拆出 Search、Inbox 两组后实测 304，随功能增长持续漂移）：

| Feature | 分支数 | 代表消息 | 目标文件 |
|---|---:|---|---|
| Shell | 15 | `SelectPage`、`RouteArrived`、`SetTheme`、`LinkOnline`、`CopyId` | `update_shell.mbt` |
| Bots | 38 | `SelectBot`、`BotsLoaded`、`BotDraftSubmit`、`ProjectMembership*` | `update_bots.mbt` |
| Chat | 32 | `SelectChat`、`ChatMessagesLoaded`、`ComposerSend`、`ChatPoll` | `update_chat.mbt` |
| Agent | 42 | `AgentStartSession`、`AgentStreamText`、`BotAgentCreateSubmit` | `update_agent.mbt` |
| Project | 49 | `ProjectOpen`、`ProjectFile`、`ProjectTerminal*`、`ProjectWorktree*` | `update_project.mbt` |
| Machines | 19 | `MachinesLoaded`、`SubmitMachine`、`ProbeMachine` | `update_machines.mbt` |
| Tasks | 42 | `TaskCreateSubmit`、`RunsLoaded`、`DeskSave`、`ArtifactLoaded` | `update_tasks.mbt` |
| Inbox | 6 | `InboxDecisions`、`InboxAnswer`、`WorkAnswer` | `update_inbox.mbt`（已拆出） |
| Team | 40 | `TeamOpenNow`、`TeamPlanApprove`、`TeamReviewApprove` | `update_team.mbt` |
| Float | 21 | `ToggleFloatWorkspace`、`FloatNote*`、`FloatResizeDrag` | `update_float.mbt` |
| Search | 3 | `SearchQuery`、`SearchSubmit`、`SearchLoaded` | `update_search.mbt`（已拆出） |
| BotSetup | 1 | `BotSetupAgentsPage` | 已在 `bot_setup.mbt` |

## 2. 目标结构

### 2.1 第一阶段：`update_full` 变成路由器

```moonbit
pub fn update_full(model : Model, msg : Msg) -> (Model, Array[MachineCommand]) {
  match msg {
    // Shell
    SelectPage(_) | SelectManageTab(_) | RouteArrived(_) | SetTheme(_)
    | ThemeChoiceStored(_) | SetLanguage(_) | LanguageStored(_) | HoverRow(_, _)
    | LinkConnecting | LinkOnline(_) | LinkOffline(_) | EventArrived(_, _)
    | CopyId(_, _) | ClipboardCopied(_) | UiNoop => update_shell(model, msg)
    // Bots
    SelectBot(_) | OpenBotDetail(_) | ... => update_bots(model, msg)
    // ...
    _ => (model, [])
  }
}
```

每个 `update_<feature>` 保持现有签名：

```moonbit
fn update_chat(model : Model, msg : Msg) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  match msg {
    SelectChat(chat_id) => ...
    ChatMessagesLoaded(chat_id, records, after, has_more) => ...
    _ => (model, none)
  }
}
```

**关键约束**：第一阶段不改 `Msg`、不改 `Model`、不改任何分支逻辑；只做"剪切—粘贴—加 fallback"。281 个测试必须原样通过。

### 2.2 第二阶段：`Model` 拆成 feature state

`Model` 从 94 个字段收敛为 1 个 shell 状态 + 11 个 feature 状态：

```moonbit
pub struct Model {
  shell : ShellState      // page, route, link, theme, lang, hover, clipboard
  today : TodayState
  chat : ChatState
  bots : BotsState
  agent : AgentState
  project : ProjectState
  machines : MachinesState
  tasks : TaskState
  inbox : InboxState
  team : TeamState
  float : FloatWorkspace
  search : SearchState
  bot_setup : BotSetupState
}
```

字段迁移是机械的：`model.chat_draft` → `model.chat.draft`。编译器会指出所有访问点。`Model::new_with_preferences` 负责组合各 feature 的初始状态。

### 2.3 第三阶段：`Msg` 分层（可选）

如果第一阶段的路由器仍有 300+ 行模式，把 `Msg` 拆成：

```moonbit
pub enum Msg {
  Shell(ShellMsg)
  Chat(ChatMsg)
  Bots(BotsMsg)
  Agent(AgentMsg)
  Project(ProjectMsg)
  Machines(MachinesMsg)
  Tasks(TasksMsg)
  Inbox(InboxMsg)
  Team(TeamMsg)
  Float(FloatMsg)
  Search(SearchMsg)
  BotSetup(BotSetupMsg)
}
```

路由器变成 12 行：

```moonbit
match msg {
  Shell(m) => update_shell(model, m)
  Chat(m) => update_chat(model, m)
  // ...
}
```

代价：所有构造 `Msg` 的地方（view、测试、`program.mbt`）都要改。建议放在第二阶段之后、单独一个 PR，避免和状态拆分混在一起。

### 2.4 第四阶段：`view.mbt` 拆分

`view.mbt` 4,593 行按页面拆：

| 目标文件 | 内容 |
|---|---|
| `shell_view.mbt` | 窗口框架、侧边栏、顶栏、状态栏、页面路由 |
| `manage_view.mbt` | Manage 的 Projects/Bots/Teams/Machines 四个 tab |
| `settings_view.mbt` | 主题、语言、host 状态 |
| `search_view.mbt` | 搜索页 |
| `inbox_view.mbt` | 收件箱与 Decision |
| `tasks_view.mbt` | 任务列表与 Run |

已有独立文件：`workroom_view.mbt`、`bot_detail_view.mbt`、`team_view.mbt`、`float_workspace_view.mbt`、`desk_view.mbt`、`today_view.mbt`、`bot_home_view.mbt`、`bot_setup_view.mbt`。

### 2.5 第五阶段：接入 MoUI 0.11 `Feature`（可选）

MoUI 0.11 的 facade 明确提供 "Feature-based TEA composition"：

```moonbit
@core.Feature::new(
  init=...,
  update=...,
  view=...,
)
```

`Feature::scope` 可以把子 feature 挂到父 model 上。但 MoNexus 当前用 `(Model, Array[MachineCommand])` 而不是 `Effect[Msg]`，接入需要把 `MachineCommand` 转成 `Effect`。建议**只在第四阶段完成后评估**，不作为本次重构的前置。

## 3. 迁移阶段与验收

| 阶段 | 改动 | 验收 | 回滚 |
|---|---|---|---|
| 1 | 提取 11 个 `update_<feature>`，`update_full` 变路由器 | 281 个 desktop 测试原样通过；`moon build` 通过 | 单 commit revert |
| 2 | `Model` 拆成 feature state | 281 个测试通过；`Model` 字段 ≤ 20 | 单 commit revert |
| 3 | `Msg` 分层 | 281 个测试通过；路由器 ≤ 20 行 | 单独 PR revert |
| 4 | `view.mbt` 拆分 | 281 个测试通过；最大 view 文件 ≤ 1,500 行 | 单独 PR revert |
| 5 | MoUI `Feature` 组合（可选） | 同上 + 性能对比 | 不合并 |

### 3.1 新增门禁

`scripts/check_desktop_size.sh`：

- 任何 `apps/desktop/app/*.mbt` 文件 > 1,500 行 → fail；
- 任何 `update_*` 函数 > 800 行 → fail；
- `update_full` > 400 行 → fail。

先在 CI 里以 warning 形式运行，第二阶段结束后转为 fail。

### 3.2 新增测试

- `update_chat_wbtest.mbt`：聊天发送、轮询、逐字揭示、错误路径；
- `update_tasks_wbtest.mbt`：任务创建、Run 派发、Desk 保存；
- `update_team_wbtest.mbt`：计划审批、Handoff、Review；
- `update_shell_wbtest.mbt`：路由、主题、语言、断线重连。

现有 `app_test.mbt` 保留为端到端 UI 测试，不重复 reducer 细节。

## 4. 风险与缓解

| 风险 | 缓解 |
|---|---|
| 机械移动改变行为 | 第一阶段禁止改逻辑；281 个测试作为回归门 |
| `Model` 拆分产生大 diff | 编译器驱动，按 feature 逐个 PR |
| `Msg` 分层破坏测试 | 放在独立 PR；先加 `Msg` 构造 helper 降低改动量 |
| 拆分后跨 feature 逻辑无处安放 | 保留 `update_shell` 作为协调层；跨 feature 通过 `MachineCommand` 或后续消息 |
| 与并行 slice 冲突 | 第一阶段尽快合并；后续阶段按 feature 串行 |

## 5. 工作量估算

| 阶段 | 估算 |
|---|---|
| 1（reducer 提取） | 1–2 天 |
| 2（Model 拆分） | 2–3 天 |
| 3（Msg 分层） | 1–2 天 |
| 4（view 拆分） | 1–2 天 |
| 5（MoUI Feature，可选） | 3–5 天 |

前四阶段约 **5–9 人天**，可分 4 个 PR 合并；第五阶段单独评估。

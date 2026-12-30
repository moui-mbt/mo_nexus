# Desktop design system

The MoNexus desktop has one model and one RPC/event projection. Since
2026-12-12 it also has one design direction: a single paper/ink/stone skin and
a Bot-first information architecture, both decided in
[`product-direction.md`](product-direction.md). This file is the visual and
shell spec that implements it.

## Direction and status

| Topic | Target | On 2026-12-19 |
| --- | --- | --- |
| Skin | One: paper/ink/stone tokens, two islands, a list plus a detail pane | Shipped (W6): one `Palette`, one shell and one skin. The Classic/Compact preset split is gone |
| Primary navigation | 今日 · Bots · 自动化 · 团队, with Settings at the bottom | 今日, 自动化 and 团队 are sidebar rows above Chats; the Bot list follows Chats; Tasks, Manage, Search and the floating workspace stay under 工具. 团队 opens the top-level Team directory and cockpit; Manage holds Projects, Bots and Machines. Inbox has no sidebar or top-bar entry: Decisions live in 需要你 and open the full Decision detail sheet |
| First screen | 今日: needs you, in progress, recent outputs | Shipped on `wzzc-dev/bot-first-workbench` (W3): 需要你 → 进行中 → 已计划 → 已关闭 across every Bot; the rail lists each Bot's state and each Task's latest saved output (`artifact.recent`); tapping an output routes to its Chat and opens the creation desk. No date (no local clock), and this week's numbers wait until the host projects them |
| Chat | The Bot's side of a job's progress view | The full transcript and composer, now reached from a 今日 row or the sidebar; W4 (ADR-0022) adds 交活 in the composer and a tracked-Task bar with 通过 / 要改 / 驳回; W5 adds 产出 on that bar, which opens the creation desk (336pt conversation + host-backed Markdown output); committed Bot replies render as Markdown blocks in the transcript and floating Agent pane, while streaming replies stay plain until the reveal finishes; the composer's Agent selector hands off a live Chat to another Agent of the Bot through `chat.agent.switch` with an in-flight switching state, a visible handoff boundary card, and failure keeping the old session (2026-12-19); project membership removal ends the Chat's active AgentSession (`end_reason=project_access_revoked`), disables replies and shows the readable owner Decision, whose `regrant` unlocks a fresh AgentSession with history kept while `archive_chat` labels the Chat `Ended · Chat archived` read-only (2026-12-20); Task, Run and Run-owned Artifact cards link their Chat and canonical AgentSession boundary, and Decision cards show Project, Bot, AgentSession and Risk with explicit History-only wording for expired or old-session approvals (ADR-0017 P3, 2026-12-20) |
| Bot home | What this Bot is doing, what it is for, and its work ledger | Shipped (W2, reworked): identity header, tabs 主页 / 聊天 / 记忆 / Agents / 文件, work column and a 现在 / 职责 / 记忆 / 最近的产出 / 高级 rail. 记忆 reads the Bot's host-backed shared MEMORY.md (`bot.memory.read`), and the Memory tab edits it through `bot.memory.write` (2026-12-19) |
| Create a Bot | Three steps: template → name and a one-line purpose → running; the first Chat opens with the first job sent | Shipped on `wzzc-dev/bot-first-workbench` (W2): the sidebar's `New Bot` button opens the wizard (see Creating a Bot) |
| Engineering detail | Behind Advanced | The wizard folds the launch command under Advanced and shows a host's reason without the RPC method; Bot rows and the Bot summary no longer show the home folder. Machines, ids and workspace paths still sit in primary surfaces elsewhere |

The single shell landed in W6: `view` always builds the paper/ink/stone
workbench, `theme.mbt` resolves one `Palette` per appearance, and there is no
preset switch left in the model, the Settings page or the environment. Slice
status is in `product-direction.md` §11; the navigation target below lands as
each slice completes.

The shell uses 1280×800 as its reference window. Two quiet islands sit on a
visible frame: a 224pt sidebar island and a main island capped at 1032pt.
Inside the main island a 292pt details rail can attach to the right edge by a
hairline, leaving a 739pt work column at the reference window.

Light is the product default. Dark mode remains a complete palette and the
Settings page can flip it at runtime. Theme and language choices persist
outside the workspace and outside the host event log.

All values live in `apps/desktop/app/theme.mbt` (colour and type),
`apps/desktop/app/ui.mbt` (metrics and shared widgets), and the view files
(`view.mbt`, `workroom_view.mbt`, `bot_detail_view.mbt`).
Views compose from these helpers and never name a hex value.

## References

The shell borrows structure, not code, from three sibling MoonBit apps:

| Reference | What was borrowed |
| --- | --- |
| `~/Code/orca-moui/app/theme.mbt` | Restrained status palette, hairline borders, Inter typography stack, mono ids and endpoints. |
| `~/Code/MoSpace/app/theme.mbt` | `palette_for(mode)` resolution, seeding MoUI's `ColorPalette`, quiet ghost controls, brand mark, section labels. |
| `~/Code/MoMark/app/ui_tokens.mbt` | Island metrics and the 8pt spacing rhythm (outer margin, island gap, bar heights). |

MoUI itself (`.mooncakes/wzzc-dev/moui`) is used as shipped: TEA `Program`,
`views` containers/rows/columns, `theme`, buttons, fields and the vendored
Lucide subset. No MoUI source is modified.

The interaction reference is the owner's workroom island mockup. Presentation
annotations from that file (audit lists, palette captions) are not part of the
app. The Bot page follows the owner's Bot ledger reference (screen 01); the
floating workspace (screen 02) is implemented here as a lightweight overlay,
not as a new route or information architecture.

## Palette

One `Palette` is resolved per mode; every `ui_*` accessor reads it. Tokens are
semantic: views choose `surface`, `paper`, `rail`, `line`, `ink`, `muted`, not
an arbitrary shade.

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `frame` | `#0B0B09` | `#E7E2D7` | Window background behind and between islands |
| `paper` | `#181713` | `#FBFAF6` | Main island work surface |
| `rail` | `#1D1B16` | `#F1EEE6` | Sidebar island and details rail |
| `canvas` | `#181713` | `#FBFAF6` | Page canvas inside the main island |
| `surface` | `#211F1A` | `#FFFEFB` | Inputs, cards, quiet raised controls |
| `surface_alt` | `#24221C` | `#F7F4EE` | Field fills, transcript/user wash |
| `hover` | `#27251F` | `#F3F0E8` | Row hover wash |
| `selected` | `#2D2A23` | `#EAE5DB` | Active row / selected work item |
| `text` / `ink` | `#ECE7DC` | `#1D1F1B` | Titles, primary copy, ink buttons |
| `on_ink` | `#171610` | `#FFFEFB` | Text/glyph on an ink fill |
| `muted` | `#A39D91` | `#686D64` | Labels, supporting copy |
| `dim` | `#747066` | `#979B91` | Footnotes, secondary metadata |
| `line` (border) | `#37342C` | `#DDD8CD` | Island/control hairline |
| `line-soft` | `#2A2822` | `#E9E5DC` | In-card dividers |
| `moss` (success) | `#7FA184` | `#4B7356` | Online/succeeded/verified only |
| `amber` (warning) | `#C39A5B` | `#986B24` | Waiting, needs-you |
| `oxide` (danger) | `#C1786B` | `#9A473C` | Failed/denied/offline/destructive |
| `blue` (info/accent) | `#8099AA` | `#5A7183` | Running/queued/links |
| `code_bg` | `#14130F` | `#F7F4EE` | Transcript, command and answer wells |

Primary buttons use `ink`, never moss. Moss is reserved for status/success.
Danger actions use oxide. Secondary actions are transparent with a hairline
only when needed.

Startup appearance precedence, highest first:

1. the explicit choice saved from Settings;
2. a legal `MONEXUS_THEME=light|dark`;
3. light, the product default.

The saved choice lives in one small JSON file under the user's config
directory:

- `$MONEXUS_CONFIG_DIR/theme.json` when set;
- else `$XDG_CONFIG_HOME/monexus/theme.json`;
- else `$HOME/.config/monexus/theme.json`;
- else `.config/monexus/theme.json`.

The file is `{"schema_version":1,"theme":"light"|"dark"}`, written atomically
(temporary file plus rename) with mode 0600. A missing file is silent. An
unreadable, corrupt or unknown-valued file is ignored, falls through to the
next precedence rule and is reported on Settings; reading never rewrites it.

Language follows the same directory and rules: saved `language.json`
(`{"schema_version":1,"language":"en"|"zh"}`, 0600) wins, then `MONEXUS_LANG`,
then English. Every visible shell string is selected at paint time through
`tr(lang, en, zh)`. Ids, commands and host/agent diagnostics are not
translated. `Page::label()` stays the stable English route identifier;
`Page::label_in(lang)` paints the localized label.

## Visual rules

Single skin:

- Flat surfaces, 1px hairlines, hierarchy through type weight, alignment and
  whitespace. No gradients, glow, glass, neon, floating dots or oversized
  shadows.
- No chat bubbles. A user entry is a paper wash with a 2px ink left rule;
  assistant replies are continuous transcript text. Work items and activity
  are inline rows.
- Bot icons are not repeated everywhere. One identity chip in the Chat header,
  one Bot row in the sidebar, and the Bot avatar on the Bot page are enough.
- No `Auto` badges, emoji decoration, uniform rounded-card grids, or raw ids
  as primary labels. Ids are copyable metadata in the details rail.
- Controls and list cards use 3–6px radii; islands use 10px. Spacing follows
  the 8pt rhythm. Type scale: 18/13/11/9 (the 21pt Bot name is the single
  identity exception).
- Icons are the existing vendored Lucide subset only, 14–16px and
  consistently toned.

## Typography

| Role | Face | Size / weight |
| --- | --- | --- |
| Workroom title | Inter | 18 / 650 |
| Bot identity name | Inter | 21 / 660 |
| Body / transcript | Inter | 13 / 400 |
| Row title | Inter | 12 / 500–620 |
| Control | Inter | 12 / 500 |
| Caption / meta | Inter | 12 / 400 muted |
| Section label | Inter | 12 / 600 muted |
| Mono id / metadata | DejaVu Sans Mono → Monospace | 12 |
| Brand “M” | Serif | 15 / 600 |

The 12pt floor is enforced for hand-painted text: body and row title 13,
secondary copy 12, labels 12 with `0.04em` tracking (Latin caps keep
`0.08em`), and nothing below 12. The only sub-12 exceptions are dense mono
chrome — `ui_pill` counts, the topbar kbd, the float-trigger shortcut and
the status bar — held at 11pt. `muted` is the text floor (≥4.5:1 on paper
and rail in both skins, measured in `theme.mbt`); `dim` is reserved for
icons, separators and dots only, never text (2.7:1 on paper in light).

The family stacks add PingFang SC, Hiragino Sans GB and Noto Sans CJK SC after
Inter (and after DejaVu Sans Mono) so Chinese text has a native fallback on
macOS and Linux. Host-returned diagnostics are shown verbatim.

## Shell metrics

The shell tracks the runtime viewport. The sidebar is always 224pt; the main
island is `min(1032, window_width − 240)`, where 240 is the sidebar plus the 8pt
left margin and 8pt island gap. The 1280×800 reference therefore keeps the
1032pt main island, while the owner's 1248×823 window gives it 1008pt and no
control or rail is clipped. Heights derive from the viewport after the same 8pt
outer margin. Nothing horizontally scrolls.

The table below is the 1280×800 reference geometry.

| Metric | Value |
| --- | --- |
| Outer margin | 8 |
| Island gap | 8 |
| Sidebar island | 224×784 |
| Main island | 1032×784 |
| Island radius / border | 10 / 1px hairline |
| Top bar | 1032×44 |
| Main body | 1032×712 |
| Status bar | 1032×26 |
| Workroom split (1280) | 739 work column + 1px rule + 292 details rail |
| Workroom split (1248) | 715 work column + 1px rule + 292 details rail |
| Details rail inner | 258 scroller, 17pt padding |
| Work header | 739×96 |
| Thread viewport | 739×444 |
| Composer | 739×172, 683 input width, 3 lines, 20 line-height |

The floating workspace overlays the shell and retains the same
note/Agent/terminal behavior.

## Navigation (target)

Primary navigation is by object, not by function: **今日 · Bots · 自动化 · 团队**.
Search and the "新建 Bot" action sit at the top of the sidebar, Settings at the
bottom.

- 今日 is the first screen: 需要你 (with inline actions), 进行中 and 已计划 in
  the work column; the rail lists each Bot's current activity, 最近的产出 and
  this week's numbers. No charts. W3 ships the feed and the Bot rail; 最近的
  产出 landed with host `artifact.recent` (the newest saved document version
  of each Task, newest first, capped at 6, and a row opens that Task's Chat
  plus creation desk); 本周 waits until the host projects it.
- Bots are listed in the sidebar; selecting one opens its Bot home.
- Pending Decisions merge into 需要你 on 今日 and on each Bot home. Unbound
  Decisions with no Chat — Team Plan approvals and owner-level approvals — join
  the feed too: a Team row opens its cockpit (Plan for plan approvals, Work &
  Review for Review decisions). Owner-level Decisions, and the Review action for
  Decisions with more than two options or no preset options, open a 700pt
  Decision detail sheet over the current surface with the full detail, every
  option and the free-text answer. Close or Escape closes the sheet, and any
  navigation that changes the surface underneath closes it too. The legacy Inbox
  route remains only for old deep links and scene fixtures.
- Projects, machines, terminals, worktrees, command/args and ids move to
  Settings → Advanced. Local execution is automatic by default.
- External intake channels (IM, email) remain future work after W6 and will
  reuse the webhook trigger.

The current routes are Today, Automations, Teams, Workroom, Bot, Tasks,
Manage, Search and Settings; the legacy Inbox route remains reachable for old
deep links but has no sidebar or top-bar entry. 今日 landed in W3 as the startup
route; 自动化 landed as a top-level destination with the host `trigger.list`
projection and per-trigger disable/enable actions; 团队 landed as a top-level
destination for the Team directory and cockpit, with deep links from Tasks, Bot
and Workroom opening it. Manage holds Projects, Bots and Machines. Pending
Decisions (including unbound Team Plan approvals) join 需要你 on 今日 and on the
Team lead Bot's home: Team rows deep-link to the cockpit; owner-level Decisions
and Review actions for more than two or no options open the Decision detail
sheet over Today, a Bot home, the Workroom or a Team cockpit.

## Key screens

| Screen | Spec | Draft |
| --- | --- | --- |
| 今日 | Three sections in the 739pt work column (需要你, 进行中, 已计划; 已关闭 appears once it has rows); 292pt rail with each Bot's state and the latest saved output per Task | Built (W3) from [`wireframes/today.html`](wireframes/today.html); the header shows a live summary because there is no local clock for a date. The rail's 最近的产出 reads host `artifact.recent` (newest saved document version per Task, newest first, capped at 6; file name, Bot and time; tap routes to the Chat and opens the creation desk) with honest loading, empty and failure states. Unbound Decisions, including Team Plan approvals, join 需要你 (2026-12-19): Team rows open their cockpit; owner-level Decisions and Review actions open the 700pt Decision detail sheet |
| 自动化 | Top-level host trigger list: title, honest host summary, rows with title, state pill, Disable on active or Enable on disabled, cadence · hint, project/workspace context, and notes for expired or un-reenableable triggers | Built: reads host `trigger.list`; Disable and Enable are RPC-backed and never optimistic. Loading, host-off, failure, empty and per-row busy/action-failure states are stated honestly |
| 团队 | Top-level Team directory (state pill, goal, project, Workers, Lead, Open) and cockpit (Plan / Work & Review, Budget header, Handoff block, Review sheet) | Built: reads host `team.list`, `team.get` and the Plan/Handoff/Review/budget projections; Refresh reloads the directory and selected cockpit. Deep links from Tasks, Bot and Workroom open this page instead of Manage |
| Bot home | Identity header (38px ink avatar, 21pt name, one-line purpose); tabs 主页 / 聊天 / 记忆 / Agents / 文件; work column 需要你 → 进行中 → 已计划 → 已关闭; rail 现在, 职责, 记忆, 最近的产出, 高级 (runs-on and Bot id) | Built (W2) from [`wireframes/bot-home.html`](wireframes/bot-home.html); 记忆 reads host `bot.memory.read` (the Bot's one shared MEMORY.md: entry count, up to three remembered lines, `+N more`, and a View and edit link into the Memory tab; loading, empty, failure and legacy-fallback states are honest), and the Memory tab edits that same file in a controlled Markdown editor with Refresh and Save memory through `bot.memory.write` using the loaded digest as `base_digest`: stale saves are refused, secret-shaped text is redacted, edits typed during a save survive the answer, and a background refresh keeps a dirty draft with a warning instead of overwriting it (2026-12-19). 产出 reads host `artifact.recent` scoped with `bot_id` (the newest saved document version per Task assigned to the Bot, newest first, capped at 6; file name and save time; tap routes to the Chat and opens the creation desk) with honest loading, empty and failure states, and 主页 automations read host `trigger.list` through the Bot's own Agents. Lifecycle actions live on the top-level 自动化 page; a Team-scoped Decision without a Chat appears in the lead Bot's 需要你. The Agents tab carries Off/Ask/Auto creation policy, Agent count/concurrency caps and software allowlist controls through `bot.policy.update`, warns when Off, shows an Ask creation's pending approval and retries it with the exact requested Agent identity; the host audits every policy change and creation denial (2026-12-20) |
| 一件活的进行视图 | 336pt conversation on the left; the output on the right with a header (file, saved, version, 源码 / 编辑) and an acceptance bar (人工验收: 驳回 / 要改 / 通过); the job's steps in the top bar | Built (W5, ADR-0023) from [`wireframes/work-view.html`](wireframes/work-view.html): the tracked-Task bar's 产出 opens 336pt conversation + Markdown output; header shows the file, saved/version, 编辑/预览, 存为产出 and 关闭; the acceptance bar sits in the output footer. The top-bar lifecycle step strip (Handoff / Working / Review) is shipped; Run detail evidence cards keep command output and artifact rows collapsed behind Show/Hide output (2026-12-19) |
| 创建 Bot | + → template → name and a one-line purpose → 开始; model, agent and machine folded under Advanced | Built (W2) rather than drawn: see Creating a Bot |
| 审阅与验收 | Output preview at 60%; acceptance points, the Bot's own summary and evidence (command results collapsed); 通过 / 要改 / 驳回, the last two need a reason | 聊天验收条与 Task 详情（W4，ADR-0022），以及创作台产出预览 + 页脚验收条（W5，ADR-0023）已实现；通过 / 要改 / 驳回，后两者要求理由。Bot 自述（2026-12-19）：聊天 Task 结算时 host 把脱敏、限长的 Bot 回复写入 `result_summary`，Task 详情以 Markdown 渲染，创作台页脚给一行纯文本预览。证据折叠（2026-12-19）：Run 详情每张证据卡片默认收起命令输出与产物行，逐项 Show/Hide output 展开 |

The three drafts are static 1280×800 pages in the light palette, linked to each
other and marked `WIREFRAME · SAMPLE DATA`. They use only the tokens in the
Palette tables, an 8pt spacing scale (2, 4, 6, 8, 12, 16, 24, 32) and the raised
type sizes. A draft counts as checked only after its render has been viewed.

### Left island order

Sidebar hierarchy is uniform: Chat and Bot rows are 36pt tall (12pt title
over 12pt muted meta), nav and tool rows are 32pt, group labels are 12/600
muted in a 24pt band, and the brand subtitle and host row are 12pt. The
order below is the sidebar as implemented. It is replaced by
Navigation (target) as the slices land.

1. Brand row (`MoNexus`, active Bot context).
2. `New Bot` (ink primary button, opens the Create-Bot wizard), then `New Chat`
   (⌘N). Creating a Bot is rare and starting a Chat is frequent, so the
   shortcut stays on New Chat.
3. `今日`, `自动化` and `团队` rows above the Chat list. 今日 carries the
   needs-you count across every Bot and is the startup route; 自动化 opens the
   host trigger list with its state summary and disable/enable controls; 团队
   carries the loaded Team count and opens the Team directory/cockpit.
4. Chat list: up to two recent rows, plus All chats, with the active Chat kept
   visible; active row shows Chat title plus Bot name and recent activity; no
   raw ids. The current Agent session is the honest fallback Chat.
5. Bots: identity/status rows, up to four. The active Bot row opens its Bot
   page; selecting another Bot opens that Bot's latest known Chat, falling
   back to its Bot page when no Chat projection exists. The active Bot takes
   the place of the fourth row when it is older than the cut. Two Chats, four
   Bots and the three primary nav rows fit above Tools at 800pt.
6. Secondary `工具` group: Tasks, Manage, Search, and the quiet
   `Workspace / 浮岛工作区` toggle for the floating workspace. Inbox is folded
   into 今日 and Bot home 需要你.
7. Host status and Settings at the bottom.

Today, Automations, Teams, Chat, Bot, Tasks, Manage, Search and Settings are
the routes; the legacy Inbox route survives only for old deep links. There is
no top-level Agents page. `New Bot` is an action, not a
route: it opens the wizard over whatever page is showing. `Manage` is one
destination with Projects, Bots and Machines tabs; Teams is a primary navigation
row. Legacy labels map for deep links and scene selection: Home/Chat/Chats →
Workroom, Agents/Bot/Bots → Bot page, Projects/Machines → Manage, Teams/Team →
Teams, Automation/Automations/Triggers → Automations; `today` opens Today.

### Main island

- Top bar: breadcrumb (`今日`, `自动化`, `团队` (returns to the Team directory),
  `对话 / <Bot> / <Chat>`, or `工具 / <page>`), compact search field, refresh
  where relevant, and secondary overflow actions (Tasks, Manage, Settings).
  Breadcrumbs are clickable and preserve back behaviour.
- 今日 header: title, a live summary (等你 N · 进行中 N · N 个 Bot) and the
  `新建 Bot` action. The work column and the Bot rail scroll apart, each with
  its own scrollport; no date is shown because the window has no local clock.
- 自动化 header: title, an active/disabled/expired summary from the loaded
  host triggers, and Refresh. Each row shows title, state pill, Disable or
  Enable, cadence and hint, project/workspace context when the target binds
  one, and an expiry note where relevant. Expired rows and disabled rows whose
  expiry has passed offer no Enable. A busy row replaces its own button with
  progress copy; an action failure keeps the loaded rows next to its diagnostic.
- 团队 header: directory title, Refresh, loaded Team count, and Team rows with
  state pill, goal, project, Workers, Lead and Open. A selected Team cockpit
  shows the `团队 / <Team>` title, Team header with Budget, Plan / Work & Review
  tabs and the Review sheet; Refresh reloads the list and selected cockpit.
  Loading, off-host, failure and empty states are stated honestly.
- Workroom header: Chat title, status tag, Bot identity chip (opens Bot page),
  and project/workspace/updated as secondary meta.
- Thread: date divider, user entries, continuous assistant text, inline
  activity, and pending Decision rows opening the full Decision detail sheet.
  A `chat.agent.switch` system boundary renders as a distinct 智能体交接 card in
  the thread and the floating Agent pane: old/new Agent and session, permission
  re-evaluation and the inherit / not-inherit lines. With no Chat or session, an
  honest empty state; no invented history.
- Composer: full-height 3-line text caret, Bot-name selector, Agent selector,
  project/workspace name selector, attach/tools, stop when a session exists, and
  an ink send button. The visible selector values are names, never ids. Choosing
  another Agent of the Bot for an active/waiting session starts `chat.agent.switch`;
  while the host prepares the runtime the composer and floating pane show a
  bilingual Switching Agent state and lock sending, and a failure reports the
  reason while the old Agent session remains active.
- Status bar: host status at the left; event sequence or `MoNexus · workroom`
  at the right.

### Details rail

The rail is inside the main island and separated by a 1px vertical rule:

- status (current state, updated time);
- participants (Bot + Owner, Bot identity clickable);
- context (Project, Workspace, Machine, Executor/Agent, AgentSession);
- pending decisions (`待你处理`), limited to the current needs-you items;
- files/artifacts from the session, with an honest empty state;
- copyable ids as secondary metadata, with a footer note that they are not
  navigation.

Project and Machine context rows keep their existing actions reachable.

## Creating a Bot

The Create-Bot wizard (`apps/desktop/app/bot_setup.mbt`, view in
`bot_setup_view.mbt`) is a centred dialog over the shell, 560 wide. It reaches
the window through the one full-window layer. Its height follows the step — 460
for the two form steps, 620 with Advanced open, 360 while running, 300 when it
failed — so no step shows a large empty area and nothing is clipped; the body
scrolls when the window is shorter.

1. **Template.** Researcher, Writer, Engineer, Operations in a 2×2 grid and
   Blank across the width. The first template is preselected and its name,
   purpose and first job are already filled in, so the second step is editable
   rather than empty. Choosing another template replaces those three; choosing
   the same one again keeps what the owner edited. Bot names are unique on the
   host, so a name that is already taken is never the suggestion: the second
   Researcher is offered "Researcher 2", the third "Researcher 3".
2. **Name and purpose.** Name (required), one line on what it does, and the
   optional first job. Advanced folds in the Agent software (`dsh`, `claude`)
   and the launch command and arguments.
3. **Running.** Four lines — Creating the Bot, Preparing its Agent, Opening its
   workspace, Starting the conversation — with the current one marked. Cancel
   keeps whatever was already created and says so.

Start queues the existing RPC commands in order and waits for each result:
`bot.create` → `bot.agent.create` → `workspace.open` → `chat.create` with its
session. The host gives a Bot without a declared folder a managed one; the
client never picks a directory. The one-line purpose becomes the Agent's
specialty, and the first prompt names the Bot, states the purpose and carries
the first job. The wizard closes when the first session has started.

Start is refused on the details step, with the reason under the form, while the
name is empty or another Bot already has it. A refused step after that shows
the host's reason without the RPC method or error kind and offers Retry, which
runs only that step again. Once the Chat exists a failed session start is
not retried here: the prompt returns to the composer and the dialog offers the
Bot's Agent settings, where the launch command lives.

Copy is 12pt or above, in English and Chinese. Close uses the `×` glyph, as the
floating workspace tabs do. Scenes for `moui screenshot`:
`MONEXUS_SCENE_SETUP=templates|details|advanced|running|failed`.

## Bot page

The Bot page is opened from a Bot row or the Bot identity chip. It is a Bot
identity/work ledger, not a new nav system and not a dashboard of rounded
cards.

This section records the page as implemented. In the target it becomes the Bot
home (see Key screens): 需要你 comes first, the tabs become
主页 / 聊天 / 记忆 / 自动化 / 产出, and the page is opened from the sidebar Bot list.

- Identity header: 38px ink avatar, 21pt name, status tag, short context and
  Chat count. Actions: new Chat, plus `打开当前 Chat` only when a Chat is
  actually projected for this Bot.
- Quiet tabs under the header: `主页 / 聊天 / 记忆 / Agents / 文件` with counts
  where data exists (记忆 shows the shared-memory entry count). No invented
  connector tab.
- 记忆 rail and tab: the rail paints the Bot's shared MEMORY.md entry count,
  up to three remembered lines and `+N` overflow, linking to the Memory tab.
  The tab is a controlled Markdown editor for that one file, with Refresh and
  Save memory; saving writes through host `bot.memory.write` with the loaded
  digest, settles on the redacted persisted content, reports stale conflicts
  and keeps newer edits typed during the save. A background refresh with a
  dirty draft keeps the draft and warns that host memory changed; an explicit
  Refresh reloads and discards the draft. Legacy fallback identities state
  that they have no shared memory file instead of pretending to load one.
- 主页: work items grouped by `进行中 / Waiting / 已计划 / 已关闭` with counts;
  rows show `#ID` (mono, secondary), title, elapsed/updated time, and
  expand/collapse. `再显示 N 项` expands the list. Automations follow with
  cadence, a quiet hint and a derived active/disabled/expired tag. They come
  from host `trigger.list`; a trigger appears only when its target Agent
  belongs to this Bot, and a host with triggers off says so instead of
  inventing rows; loading and plain refresh failures are also stated honestly.
- Selecting an item opens a right-side detail pane with a `主页` back link,
  title/status/item/chat/time metadata, 目标, 完成标准, 聊天 preview, activity
  timeline, and a comment composer with a character count. The composer is
  capped at 50 characters; until host comment persistence exists, saving is
  local to the window and says so.
- 聊天: Chat rows and an honest empty state. Agents: session start/manage
  actions live here. 文件: session artifacts only when the current Agent
  session belongs to this Bot; otherwise an honest empty state.
- Projects: Chat records carry a project id, not a workspace id, so the page
  does not join those id spaces. It shows an honest "no project projection"
  row with a Manage link until a typed Bot-to-project projection exists.

The same paper/ink/stone tokens and hairline/row system are used throughout.
The left work-item pane is 430pt and the right detail pane takes the rest of the
main island (601pt at the 1280 reference, 577pt at 1248); both scroll
independently.

## Floating workspace

The floating workspace is implemented as described below. Its Markdown note
editor was the starting point of the creation desk's output pane (W5,
ADR-0023); the desk's output now lives on the host as a Task's versioned
document. Floating notes themselves are still desktop-local files.

The floating workspace is a parallel small workspace opened from the sidebar
Tools row. Closing it does not navigate away from Chat or any other current
route; the overlay state stays in the model, so active tab, notes, open tabs,
size and position are retained. There is one overlay instance and no
top-level navigation entry.

- Geometry: the island opens at 760×560 centred in the live viewport
  (260×120 at the 1280×800 reference; 120×70 at 1000×700), so Chat or the
  surrounding workroom stays visible and New Bot is never covered. Dragging
  moves it in window coordinates over the sidebar and top bar; it stays fully
  inside when it fits, and keeps one edge on a window edge when the window is
  smaller than the island. Resizing is clamped to 560–1024 wide and 360–736
  high, and geometry persisted by older saves is clamped to the same range on
  restore. The only resize affordance is a 28×28 hit area inset 8pt from the
  bottom-right corner, drawn as three diagonal grip lines with an NWSE cursor;
  there is no maximize control. Clicking outside the island no longer closes
  it — only the band's `×` does.
- One 44pt band, aligned with the shell topbar, replaces the old 42pt header
  card plus 32pt tab strip. Left to right: a 20×44 grip that drags, flat tabs,
  `+` immediately after the last tab, a flexible blank, and `×` at the far
  right. The product name, "beside Chat" subtitle and header-right active-tab
  label are gone; the active tab is named once, on the tab. Inactive tabs are
  12/500 `muted`; the active tab is 13/600 `ink` with a 2pt ink bottom underline
  and a 16px Lucide kind icon. Tabs have no per-tab container, border or fill.
  The `+`, `⋯` and `×` controls are 28×28 ghosts that gain a wash only on
  hover; the blank band and the grip are the only drag handles, and tabs and
  controls never start a window drag.
- Tabs stay on one line. Up to five keep a slot; past five, four are shown plus
  the active tab and a `⋯` trigger opens a Tabs menu where every tab can be
  switched to or closed. A tab's `×` appears only for the active or hovered
  tab. The same tab can be closed without a mouse by focusing it and pressing
  Backspace/Delete, or from the Tabs menu.
- Tabs are typed kinds: Note, Agent, Terminal. Note tabs can be multiple and
  created from the `+` menu; Agent and Terminal each reuse a single existing
  tab when opened again. Closing the last tab leaves an honest empty state
  with note, Agent and terminal actions, rather than inventing a page or tab.
- The Agent tab paints the selected P1 Chat's `chat.messages`, live
  `chat.read` tail and the current Bot identity through the existing
  composer. It sends with `chat.send` via `ComposerSend`, starts with
  `ChatStartSession` and stops with `AgentStopSession`; Chat polling runs only
  while the tab is visible. With no selected Chat it falls back to the
  existing Agent session path and offers Start Chat. It does not create a
  second chat protocol, Bot identity or group-chat surface.
- The Terminal tab paints the selected project's existing focused PTY
  transcript and controls. It opens or reconnects through the existing
  terminal commands and shows the existing no-project/closed states; no new
  terminal backend is introduced. For a live PTY the pane has no header and
  no footer: one 32pt status row sits above the canvas with the shell name at
  12/600, a run dot and a 12pt status word using the theme accent/info colors
  (not moss).
  `Stop` appears only while the session is running and inline `Open` only
  while it is closed; `Clear`, `Close`, `Open` and `Reconnect` are also
  reachable from a `⋯` overflow menu. There is no persistent `shared PTY`,
  session id or other protocol chrome. The canvas is full-bleed
  (no inner border or radius) on `code_bg`, with 12.5–13pt monospace text
  inset 16pt; the PTY box is computed from that canvas so the grid follows it.
- The `+` menu offers new note, new Agent conversation, new terminal, and a
  disabled `浏览器 · 即将支持 / Later` Browser row. The Browser row has no
  message, cannot open or create a tab, and is explicitly marked later-only
  for this slice.
- Notes are de-chromed: a borderless editable title at 18/650 with the
  transient `Saving… / Saved / Save failed` state at 12pt `muted` on its
  right, no file-name meta row and no absolute path at the bottom. The file
  identity is the tab name. Below the title, a 28pt borderless icon row holds
  heading and list dropdowns, `B`, `I`, quote, code and link controls as
  26×26 targets, plus a right-aligned `源码 / Source` toggle with a pressed
  state. The former `Q`, backtick and `{}` main-row buttons are gone; quote,
  inline code, code block and the other commands remain available through
  the compact controls, shortcuts and Markdown block prefixes. Tooltips and
  `Cmd/Ctrl` shortcuts are kept. Headings, emphasis, strikethrough, inline
  code, links, lists, quotes, fenced code and horizontal rules render in
  place while remaining directly editable. Both views edit one canonical
  Markdown document, so toggling never drops content or unsupported syntax.
  Typing Markdown block prefixes (`# `, `## `, `- `, `1. `, `> `) converts the
  current block, and the editor suspends rendering updates while an IME
  composition is in progress so Chinese composition does not lose text. The
  editor itself has no border or radius and sits directly on the island
  surface at 13/400 with 1.7 line height and 16pt padding; the note body
  starts about 130pt from the top of the island.
- Note edits autosave through a 300ms debounce and show
  `Saving… / Saved / Save failed`. One file per note lives at
  `<config>/floating/notes/note-<safe-id>.md`; the small tab/geometry index is
  `<config>/floating/workspace.json`. The config root follows the existing
  preference convention: `$MONEXUS_CONFIG_DIR`, else
  `$XDG_CONFIG_HOME/monexus`, else `$HOME/.config/monexus`. Writes are atomic
  temporary-file-plus-rename with mode 0600; the notes directory is created
  0700. File names are stable, restricted to safe characters, and titles/paths
  are validated so a note cannot escape the notes directory. Notes contain
  only user-entered local text; the app never copies credentials, tokens, ids
  or diagnostics into note files.
- The formatted editor keeps a long-lived `MarkdownDocumentSession` per note,
  while a small pure helper layer owns source replacement, command application,
  selection clamping and source-mode state. The view only forwards input,
  selection and rendering; Markdown ↔ rich-model conversion, toolbar behavior,
  source synchronization and autosave intent stay unit-testable without
  mounting the UI. The `.md` file remains canonical, so restoring an older
  note and switching views do not rewrite unsupported HTML, footnote or table
  syntax.
- The overlay uses the same paper/ink/stone tokens, 1px hairlines, 8pt
  spacing, 3–6px control radii (10px for the overlay shell), and exactly one
  restrained elevation layer, `shadow_scale.lg`. Dark mode adds a 1px top
  bright edge (warm off-white at low alpha) instead of brightening the panel,
  so the frame separates from the dark shell without a gray slab. No text is
  smaller than 12pt; 13pt is the body size; `dim` is reserved for icons and
  dividers, while status, path and hint text use `muted`. It does not use
  glass, glow, gradients, oversized cards, chat bubbles or emoji decoration.
  There is no dimming backdrop and no outside-click dismissal: only the band
  `×` closes the island, so a click on the workspace behind leaves it open.
  The island is an overlay, not a modal: it contains no focus trap and does
  not move focus on open, so Chat, the shell and a focused terminal stay
  usable beside it. (The app layer has no non-modal focus request; MoUI's
  view-level focus control is only the modal trap, so autofocus is
  deliberately skipped rather than trapping the keyboard.)
  The bottom-right 28×28 grip with three
  diagonal lines and an NWSE cursor resizes it. Focus, labels,
  selected-tab semantics and keyboard activation are kept on tabs, close
  controls, menu rows and the note editor.

## Secondary tools

| Destination | Content and preserved actions |
| --- | --- |
| Tasks | Create task, Board, task select/cancel, runs, evidence, artifacts, diff and activity. |
| Manage → Projects | Open project, workspace list, Files/Editor/Git/Terminal/Worktree actions, project detail with back. |
| Manage → Bots | Bot directory: create Bot, creation policy, existing Bot rows. |
| Manage → Machines | Add/probe/remove machine, saved-machine cards, connection details. |
| Search | Session/transcript search and hit cards. |
| Settings | Connection, Appearance (Light/Dark), Language (English/中文), local-host note. |

`Manage` is one secondary route with a quiet segmented control for Projects,
Bots and Machines. They are not peer top-level pages; Teams is now a primary
page and no longer has a tab in Manage. The legacy `Inbox` page still renders
Needs you / Waiting / Handled counts and decision cards with the existing
answer, approve, retry, fail, waive and free-text actions, but no current
navigation entry leads to it; Decisions are answered from 需要你 inline or from
the Decision detail sheet.

## Components

| Component | Spec |
| --- | --- |
| Primary action | Ink fill, `on_ink` label, 30 tall, radius 4, 11–13/500; hover lightens 8%, press darkens 8%. Never moss. |
| Destructive action | Oxide ghost: transparent, oxide label, 45%-alpha oxide edge, 30 tall. |
| Ghost action | Transparent, `line` edge, `muted` label, hover `hover` fill + `text`; 30 tall (28 in dense bars). |
| Input | 12pt muted label above a 32-tall field, 5 gap; `surface_alt` fill, 1px hairline, radius 4, 13pt text, blue edge on focus. Multi-line area keeps 3 lines and 20 line-height. |
| Card | `surface`, `line-soft` edge, radius 6, padding 16. No shadow. |
| Section label | 12/600 muted; list headers pair it with a right-aligned count. |
| Status tag | Content-width outlined capsule, 22 tall, radius 11, 12/500; tone used on text and a 50%-alpha edge, not a filled badge. |
| Host/status dot | 6px dot, radius 3; moss online, amber connecting, oxide offline. |
| Divider | 1px `line`; in-card separators use `line-soft`. |
| Icon | Vendored Lucide 14–16px, tone from its row/tag. |

MoUI centres intrinsically sized children inside a `container`, and text
defaults to centred alignment. Every text helper passes `TextStart`; rows that
use `spacer(weight=1)` are pinned to explicit widths (992 bars, 960/683/557
content widths). Scroll views are isolated so the workroom thread, details
rail, Bot item pane and Bot detail pane do not nest vertical scrollers.

### Status tone mapping

Status is text plus a hairline in its tone, never a filled badge.

| Statuses | Tone |
| --- | --- |
| `running`, `verifying`, `queued`, `starting` | blue/info |
| `waiting_approval`, `waiting_owner`, `waiting_input`, `waiting_decision`, `needs_you`, `degraded` | amber/warning |
| `succeeded`, `verified`, `answered`, `online`, `ready`, `active` | moss/success |
| `failed`, `policy_denied`, `denied`, `offline`, `lost`, `expired` | oxide/danger |
| `draft`, `pending`, `idle`, anything unknown | muted/dim |

## Data and architecture boundary

- This is a presentation-layer change. Host RPC, contracts, domain model,
  event log and persistence are unchanged.
- Existing Agent session, project, machine, workspace, Task and Decision data
  powers the workroom. The current Agent session is the single active Chat
  when no Chat projection is loaded.
- `bot.list` and `chat.list` projections are typed seams (`BotsLoaded`,
  `ChatsLoaded`, `BotIdentity`, `ChatProjection`) but are not wired to a
  production adapter yet. Until P0.3/P1 data exists the UI shows an honest
  empty state and does not hardcode fake Chats, Bots, work items or activity.
- Task work items on the Bot page only appear when the existing Task record's
  agent binding matches the Bot/Agent identity; otherwise they stay out of
  that Bot's ledger.
- Every existing action remains reachable: session start/send/stop/resume,
  project open/files/editor/git/terminal/worktree, machine add/probe/remove,
  Task create/select/cancel/run, Decision answers (inline in 需要你 or in the
  Decision detail sheet), Search and Settings.
- Deep links/back behaviour stays stable through `Page::from_label` and the
  existing route labels. No new ADR is introduced for this redesign.

## Appearance switching

`view` always builds `shell_view`, which calls `apply_theme_mode(mode)` before
building the tree, so the palette and shell repaint together on the same frame.
Settings dispatches `SetTheme(mode)`, a pure update. Theme is queued to the
preference worker, which atomically rewrites `theme.json` (0600) and reports a
failed write back to Settings. A fresh launch seeds the model from the saved
theme before the first frame. There is no skin/preset preference: the shell
has one design, and only light/dark is selectable.

MoUI's theme is rebuilt from the active palette and seeded with
`ColorPalette::from_seed` (ink primary, `frame` background, `surface`,
`surface_alt`, `line` outline, semantic status colours and the accent) with a
radius scale of 3/4/10/pill and control height 30.

## MoUI notes

- The vendored Lucide subset has no `monitor`, `bot`, `inbox`, `list-checks` or
  `folder-git-2`; routes map to the closest shipped glyph: Today `sun`,
  Automations `calendar`, Teams `users`, Chat `message-circle`, Bot `users`,
  Tasks `list`, Manage `columns-3`, Search `search`, Settings `settings`; the
  legacy Inbox page uses `mail`.
- MoUI ships `segmented_control`, but the shell keeps its hand-painted
  `ui_choice_segment` pairs so tabs and filters match the surrounding rows
  instead of importing another control style.
- No MoUI package changes were made for this redesign.

## Verification

The affected native build and test commands are:

```sh
bash -lc 'packages="$(bash scripts/native_packages.sh)"; moon build --target native $packages'
bash -lc 'packages="$(bash scripts/native_packages.sh)"; moon test --target native $packages'
bash scripts/acceptance.sh
git diff --check
```

Design drafts must keep text at 12px or above at 4.5:1 contrast and use only the
tokens in this file. The app's own screens render offscreen, without a window or
a running host, through `moui screenshot --app app` from `apps/desktop` with the
`MONEXUS_SCENE_*` switches read in `apps/desktop/app/model.mbt`. The W5 desk
scene uses `MONEXUS_SCENE_WORK=demo`, `MONEXUS_SCENE_PAGE=chat` and
`MONEXUS_SCENE_DESK=tsk_scene_handoff`, plus `MONEXUS_SCENE_DESK_EDIT=1` for
the editor. The 自动化 scene uses `MONEXUS_SCENE_WORK=demo`,
`MONEXUS_SCENE_TRIGGERS=demo` and `MONEXUS_SCENE_PAGE=automations`. The 团队
scene uses `MONEXUS_SCENE_PAGE=teams` with `MONEXUS_SCENE_TEAM=demo` for the
cockpit, or `MONEXUS_SCENE_TEAM=off` with `MONEXUS_SCENE_WORK=demo` for the
empty directory. The Decision detail sheet scene uses
`MONEXUS_SCENE_WORK=demo`, `MONEXUS_SCENE_PAGE=today` and
`MONEXUS_SCENE_DECISION=dec_scene_sites`. The Run linkage scene combines
`MONEXUS_SCENE_WORK=demo` with `MONEXUS_SCENE_RUN=demo`: it opens Tasks at task
`tsk_scene_handoff`, selects Run `run_scene_compare`, and shows a succeeded
Chat-linked Run with canonical AgentSession links plus a runtime-handle-only
Run artifact. The work scene seeds one saved output
(`Pricing snapshot.md`, Task `tsk_scene_snapshot`) and the `bot_scene_research`
shared memory with the wireframe's three facts, so the Today rail finds its
recent output, the Bot home rail paints Memory 3, and adding
`MONEXUS_SCENE_PAGE=bot` with `MONEXUS_SCENE_BOT_TAB=memory` opens the loaded
Memory tab editor instead of the Home rail; the standalone Bot scene settles
its rail as honest empty outputs and empty shared memory. The live Chat switch
scene uses `MONEXUS_SCENE_CHAT=demo`, `MONEXUS_SCENE_PAGE=Workroom` and
`MONEXUS_SCENE_CHAT_SWITCH=switching` for the in-flight busy composer, or
`MONEXUS_SCENE_CHAT_SWITCH=handoff` for the switched binding with the visible
智能体交接 / Agent handoff boundary card in the thread.

The multi-Bot P4 scene uses `MONEXUS_SCENE_CHAT=demo`,
`MONEXUS_SCENE_PAGE=Workroom` and `MONEXUS_SCENE_CHAT_MULTIBOT=demo` for two
participants with per-Bot AgentSession states, the Recipient selector and routed
transcript labels, or `MONEXUS_SCENE_CHAT_MULTIBOT=no-session` for the selected
recipient's start hint with sending disabled. `MONEXUS_SCENE_CHAT=demo` alone
remains the unchanged single-Bot baseline with no recipient selector. 2026-12-21
review also covered bilingual 1280×800 captures of both P4 scenes plus an
English single-Bot baseline capture.

Scene review renders the real desktop scenes at 1280×800 in both modes for the
workroom, legacy Inbox, Manage (Projects/Bots/Machines), Teams, Tasks and
Settings, plus the Bot page (with its seeded 记忆 rail and the Memory tab), the
Decision detail sheet over Today, the Run linkage scene (Tasks at
1280×2600 so the Run and Artifact rows are visible), and the multi-Bot P4
scenes (`demo` / `no-session`). Live review also covers the owner's 1248×823 window in
Chinese with the same seeded state, for the workroom and Bot page in both
modes. The screenshots
are review artifacts, not committed assets; the exact paths from the run are
recorded in the PR evidence.

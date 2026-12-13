# Desktop design system

The MoNexus desktop has one model and one RPC/event projection. Since
2026-12-12 it also has one design direction: a single paper/ink/stone skin and
a Bot-first information architecture, both decided in
[`product-direction.md`](product-direction.md). This file is the visual and
shell spec that implements it.

## Direction and status

| Topic | Target | On 2026-12-13 |
| --- | --- | --- |
| Skin | One: paper/ink/stone tokens, two islands, a list plus a detail pane | Two presets still ship. Classic is the startup default (since W2); Compact is frozen and starts only with `MONEXUS_UI=compact` |
| Primary navigation | 今日 · Bots · 自动化 · 团队, with Settings at the bottom | 今日 is a sidebar row above Chats; the Bot list follows Chats; Inbox, Tasks, Manage and Search stay under 工具. 自动化 and 团队 are their Manage tabs for now |
| First screen | 今日: needs you, in progress, recent outputs | Shipped on `wzzc-dev/bot-first-workbench` (W3): 需要你 → 进行中 → 已计划 → 已关闭 across every Bot; the rail lists each Bot's state. No date (no local clock), and no output/week data until the host projects it |
| Chat | The Bot's side of a job's progress view | The full transcript and composer, now reached from a 今日 row or the sidebar; W4 (ADR-0022) adds 交活 in the composer and a tracked-Task bar with 通过 / 要改 / 驳回; W5 adds 产出 on that bar, which opens the creation desk (336pt conversation + host-backed Markdown output) |
| Bot home | What this Bot is doing, what it is for, and its work ledger | Shipped (W2, reworked): identity header, tabs 主页 / 聊天 / Agents / 文件, work column and a 现在 / 职责 / 高级 rail |
| Create a Bot | Three steps: template → name and a one-line purpose → running; the first Chat opens with the first job sent | Shipped on `wzzc-dev/bot-first-workbench` (W2): the sidebar's `New Bot` button opens the wizard (see Creating a Bot) |
| Engineering detail | Behind Advanced | The wizard folds the launch command under Advanced and shows a host's reason without the RPC method; Bot rows and the Bot summary no longer show the home folder. Machines, ids and workspace paths still sit in primary surfaces elsewhere |

Compact is frozen: no new WeChat-style detail is added, and the preset is
removed when the single shell lands (slice W6). New screens are drawn on the
Classic token path so that they survive the merge. Slice status is in
`product-direction.md` §11; the current routes stay in place until each slice
lands.

Classic uses 1280×800 as its reference window. Two quiet islands sit on a
visible frame: a 224pt sidebar island and a main island capped at 1032pt.
Inside the main island a 292pt details rail can attach to the right edge by a
hairline, leaving a 739pt work column at the reference window.

Light is the product default. Dark mode remains a complete palette and the
Settings page can flip it at runtime. Theme and language choices persist
outside the workspace and outside the host event log.

All values live in `apps/desktop/app/theme.mbt` (colour and type),
`apps/desktop/app/ui.mbt` (metrics and shared widgets), and the view files
(`view.mbt`, `compact_view.mbt`, `workroom_view.mbt`, `bot_detail_view.mbt`).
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

Legacy Compact (frozen) resolves the same semantic roles to a WeChat-like
palette:

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `rail` | `#1B1B1D` | `#EBECEE` | 76pt utility rail |
| `list_bg` | `#242426` | `#F2F2F2` | Conversation column |
| `header_bg` | `#1D1D1F` | `#F7F7F7` | List/chat headers and composer |
| `chat_bg` | `#19191B` | `#F5F5F5` | Transcript surface |
| `search_bg` | `#313133` | `#E9E9EB` | Inset search field |
| `bubble_in` | `#313133` | `#FFFFFF` | Incoming message |
| `bubble_out` | `#3EB575` | `#95EC69` | Outgoing message |
| `bubble_out_text` | `#081A10` | `#12180E` | Text on outgoing green |
| `full_selection` | `#19C777` | `#07C160` | Selected conversation row |
| `on_full_selection` | `#FFFFFF` | `#FFFFFF` | Text/icons on selected row |

In Classic, primary buttons use `ink`, never moss. Moss is reserved for
status/success. Danger actions use oxide. In the frozen Compact preset,
primary/send actions use the resolved green accent, matching the selected-row
language, and secondary actions are transparent with a hairline only when
needed.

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

Single skin (drawn by Classic today):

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

Legacy Compact (frozen, removed in W6):

- Flat, edge-to-edge grey surfaces with 1px separators. No wallpaper,
  gradients, glow, glass or decorative shadow.
- A selected conversation is one full green row; the avatar keeps its original
  tone, title/preview/time switch to white opacity steps, and the row remains
  square-edged.
- Messages use 36pt rounded-square avatars, left/right bubbles with a small
  tail, grouped timestamps and a restrained reasoning disclosure. Incoming
  bubbles are white on the light transcript surface; outgoing bubbles use
  WeChat green.
- Search is an inset filled field, not an outlined enterprise input. The new
  Chat action is a plain plus icon with a hover wash.
- The composer keeps real Workspace/Bot/Agent controls, a plain three-line
  editor, tool icons and a 58×30 send action; the surrounding chrome stays
  quiet enough not to compete with the thread.
- The right details rail is collapsed by default and opens from the Chat
  header; non-Chat routes reuse the same rail shell and page bodies.

## Typography

| Role | Face | Size / weight |
| --- | --- | --- |
| Workroom title | Inter | 18 / 650 |
| Bot identity name | Inter | 21 / 660 |
| Body / transcript | Inter | 13 / 400 |
| Row title | Inter | 11 / 500–620 |
| Control | Inter | 11–12 / 500 |
| Caption / meta | Inter | 9–10 / 400 |
| Section label | Inter | 8.5–9 / 600–650 muted |
| Mono id / metadata | DejaVu Sans Mono → Monospace | 8–10.5 |
| Brand “M” | Serif | 15 / 600 |

The table records what Classic draws today. For the single skin the minimum
sizes go up, because the product addresses general users rather than only
developers: body and row title 13, secondary copy 12, labels 12 with `0.04em`
tracking (Latin caps keep `0.08em`), and nothing below 12. Classic's 8.5–10pt
captions are legacy and are raised as each screen is redone; `--dim` is not
used for text (2.7:1 on paper).

The family stacks add PingFang SC, Hiragino Sans GB and Noto Sans CJK SC after
Inter (and after DejaVu Sans Mono) so Chinese text has a native fallback on
macOS and Linux. Host-returned diagnostics are shown verbatim.

## Shell metrics

Classic tracks the runtime viewport. The sidebar is always 224pt; the main
island is `min(1032, window_width − 240)`, where 240 is the sidebar plus the 8pt
left margin and 8pt island gap. The 1280×800 reference therefore keeps the
1032pt main island, while the owner's 1248×823 window gives it 1008pt and no
control or rail is clipped. Heights derive from the viewport after the same 8pt
outer margin. Nothing horizontally scrolls.

The table below is the Classic 1280×800 reference geometry.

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

Compact is edge-to-edge and uses the whole viewport:

| Metric | Value |
| --- | --- |
| Utility rail | 76 |
| Conversation column | 336 |
| List header / row | 64 / 68 |
| Chat header | 64 |
| Composer | 158 (176 with feedback) |
| Details rail | 292, collapsed by default |
| 1280 reference | 76 rail + 336 list + 1 rule + 867 chat |
| Chat max bubble | `clamp(conversation − 170, 220, 520)` |

At widths below 1180 the Compact details rail stays unavailable and the Chat
pane keeps the full remaining width. The floating workspace overlays either
preset and retains the same note/Agent/terminal behavior.

## Navigation (target)

Primary navigation is by object, not by function: **今日 · Bots · 自动化 · 团队**.
Search and the "新建 Bot" action sit at the top of the sidebar, Settings at the
bottom.

- 今日 is the first screen: 需要你 (with inline actions), 进行中 and 已计划 in
  the work column; the rail lists each Bot's current activity, 最近的产出 and
  this week's numbers. No charts. W3 ships the feed and the Bot rail; 最近的
  产出 and 本周 wait until the host projects them.
- Bots are listed in the sidebar; selecting one opens its Bot home.
- The Inbox merges into 需要你 on 今日 and on each Bot home.
- Projects, machines, terminals, worktrees, command/args and ids move to
  Settings → Advanced. Local execution is automatic by default.
- External intake channels (IM, email) come after W6 and reuse the webhook
  trigger.

The current routes are Today, Workroom, Bot, Inbox, Tasks, Manage, Search and
Settings. 今日 landed in W3 as the startup route; Inbox stays a page until
需要你 absorbs it in W4. 自动化 and 团队 live as Manage tabs until their
screens land.

## Key screens

| Screen | Spec | Draft |
| --- | --- | --- |
| 今日 | Three sections in the 739pt work column (需要你, 进行中, 已计划; 已关闭 appears once it has rows); 292pt rail with each Bot's state | Built (W3) from [`wireframes/today.html`](wireframes/today.html); the header shows a live summary because there is no local clock for a date |
| Bot home | Identity header (38px ink avatar, 21pt name, one-line purpose); tabs 主页 / 聊天 / Agents / 文件; work column 需要你 → 进行中 → 已计划 → 已关闭; rail 现在, 职责, 高级 (runs-on and Bot id) | Built (W2) from [`wireframes/bot-home.html`](wireframes/bot-home.html); the draft's 记忆 / 自动化 / 产出 sections wait for their projections |
| 一件活的进行视图 | 336pt conversation on the left; the output on the right with a header (file, saved, version, 源码 / 编辑) and an acceptance bar (人工验收: 驳回 / 要改 / 通过); the job's steps in the top bar | Built (W5, ADR-0023) from [`wireframes/work-view.html`](wireframes/work-view.html): the tracked-Task bar's 产出 opens 336pt conversation + Markdown output; header shows the file, saved/version, 编辑/预览, 存为产出 and 关闭; the acceptance bar sits in the output footer. The top-bar step strip and evidence folding are still open |
| 创建 Bot | + → template → name and a one-line purpose → 开始; model, agent and machine folded under Advanced | Built (W2) rather than drawn: see Creating a Bot |
| 审阅与验收 | Output preview at 60%; acceptance points, the Bot's own summary and evidence (command results collapsed); 通过 / 要改 / 驳回, the last two need a reason | 聊天验收条与 Task 详情（W4，ADR-0022），以及创作台产出预览 + 页脚验收条（W5，ADR-0023）已实现；通过 / 要改 / 驳回，后两者要求理由。Bot 自述总结与证据折叠仍待做 |

The three drafts are static 1280×800 pages in the light palette, linked to each
other and marked `WIREFRAME · SAMPLE DATA`. They use only the tokens in the
Palette tables, an 8pt spacing scale (2, 4, 6, 8, 12, 16, 24, 32) and the raised
type sizes. A draft counts as checked only after its render has been viewed.

### Left island order

The order below is the Classic sidebar as implemented. It is replaced by
Navigation (target) as the slices land.

1. Brand row (`MoNexus`, active Bot context).
2. `New Bot` (ink primary button, opens the Create-Bot wizard), then `New Chat`
   (⌘N). Creating a Bot is rare and starting a Chat is frequent, so the
   shortcut stays on New Chat.
3. `今日` row above the Chat list, carrying the needs-you count across every
   Bot. It is the startup route.
4. Chat list: active row with Chat title plus Bot name and recent activity;
   no raw ids. The current Agent session is the honest fallback Chat.
5. Bots: identity/status rows, up to five. The active Bot row opens its Bot
   page; selecting another Bot opens that Bot's latest known Chat, falling
   back to its Bot page when no Chat projection exists. The active Bot takes
   the place of the fifth row when it is older than the cut.
6. Secondary `工具` group: Inbox, Tasks, Manage, Search, and the quiet
   `Workspace / 浮岛工作区` toggle for the floating workspace.
7. Host status and Settings at the bottom.

Today, Chat, Bot, Inbox, Tasks, Manage, Search and Settings are the routes.
There is no top-level Agents page. `New Bot` is an action, not a route: it
opens the wizard over whatever page is showing. `Manage` is one
destination with Projects and Machines tabs. Legacy labels map for deep links
and scene selection: Home/Chat/Chats → Workroom, Agents/Bot/Bots → Bot page,
Projects/Machines → Manage; `today` opens Today.

### Main island

- Top bar: breadcrumb (`今日`, or `对话 / <Bot> / <Chat>`, or `工具 / <page>`),
  compact search field, refresh where relevant, and secondary overflow actions
  (Inbox, Tasks, Manage, Settings). Breadcrumbs are clickable and preserve back
  behaviour.
- 今日 header: title, a live summary (等你 N · 进行中 N · N 个 Bot) and the
  `新建 Bot` action. The work column and the Bot rail scroll apart, each with
  its own scrollport; no date is shown because the window has no local clock.
- Workroom header: Chat title, status tag, Bot identity chip (opens Bot page),
  and project/workspace/updated as secondary meta.
- Thread: date divider, user entries, continuous assistant text, inline
  activity, and pending Decision rows with a link to Inbox. With no Chat or
  session, an honest empty state; no invented history.
- Composer: full-height 3-line text caret, Bot-name selector, project/workspace
  name selector, attach/tools, stop when a session exists, and an ink send
  button. The visible selector values are names, never ids.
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
`bot_setup_view.mbt`) is a centred dialog over the shell, 560 wide. Both
presets reach it through the one full-window layer. Its height follows the
step — 460 for the two form steps, 620 with Advanced open, 360 while running,
300 when it failed — so no step shows a large empty area and nothing is clipped;
the body scrolls when the window is shorter.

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
- Quiet tabs under the header: `主页 / 聊天 / Agents / 文件` with counts where
  data exists; a shared-memory summary note is metadata only. No invented
  connector tab.
- 主页: work items grouped by `进行中 / Waiting / 已计划 / 已关闭` with counts;
  rows show `#ID` (mono, secondary), title, elapsed/updated time, and
  expand/collapse. `再显示 N 项` expands the list. Automations follow with
  cadence and a quiet hint, or one honest empty row.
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

- Default geometry is 904×620 at `(248, 64)` in the 1280×800 reference window.
  Dragging is clamped to `x ≥ 240`, `y ≥ 56`; resizing is clamped to 480–1024
  wide and 340–736 high, with the bottom-right edge kept inside the window.
  The closed overlay never covers the sidebar's Chat rows.
- Tabs are typed kinds: Note, Agent, Terminal. Note tabs can be multiple and
  created from the `+` menu; Agent and Terminal each reuse a single existing
  tab when opened again. Every tab has an explicit close control. Closing the
  last tab leaves an honest empty state with note, Agent and terminal actions,
  rather than inventing a page or tab.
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
  terminal backend is introduced.
- The `+` menu offers new note, new Agent conversation, new terminal, and a
  disabled `浏览器 · 即将支持 / Later` Browser row. The Browser row has no
  message, cannot open or create a tab, and is explicitly marked later-only
  for this slice.
- Notes open in a formatted Markdown editor with a visible title and local
  path. Headings, emphasis, strikethrough, inline code, links, lists, quotes,
  fenced code and horizontal rules render in place while remaining directly
  editable. A compact formatting strip provides H1/H2/H3, bold, italic,
  unordered and ordered lists, quote, inline code, code block and link
  actions. `Cmd/Ctrl+B` and `Cmd/Ctrl+I` format the current selection without
  taking focus away from the note. The `Markdown` control switches the same
  note between the formatted and source views; both views edit one canonical
  Markdown document, so switching never drops content or unsupported syntax.
  Typing Markdown block prefixes (`# `, `## `, `- `, `1. `, `> `) converts the
  current block, and the editor suspends rendering updates while an IME
  composition is in progress so Chinese composition does not lose text.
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
  spacing, 3–6px control radii (10px for the overlay shell), and one
  restrained elevation shadow. It does not use glass, glow, gradients,
  oversized cards, chat bubbles or emoji decoration. Focus, labels,
  selected-tab semantics and keyboard activation are kept on tabs, close
  controls, menu rows and the note editor.

## Secondary tools

| Destination | Content and preserved actions |
| --- | --- |
| Inbox | Needs you / Waiting / Handled counts and decision cards; answer, approve, retry, fail, waive and free-text actions remain. |
| Tasks | Create task, Board, task select/cancel, runs, evidence, artifacts, diff and activity. |
| Manage → Projects | Open project, workspace list, Files/Editor/Git/Terminal/Worktree actions, project detail with back. |
| Manage → Machines | Add/probe/remove machine, saved-machine cards, connection details. |
| Search | Session/transcript search and hit cards. |
| Settings | Connection, Appearance (Light/Dark), Interface (Classic/Compact; Classic is the default), Language (English/中文), local-host note. |

`Manage` is one secondary route with a quiet segmented control. Projects and
Machines are not peer top-level pages.

## Components

| Component | Spec |
| --- | --- |
| Primary action | Ink fill, `on_ink` label, 30 tall, radius 4, 11–13/500; hover lightens 8%, press darkens 8%. Never moss. |
| Destructive action | Oxide ghost: transparent, oxide label, 45%-alpha oxide edge, 30 tall. |
| Ghost action | Transparent, `line` edge, `muted` label, hover `hover` fill + `text`; 30 tall (28 compact). |
| Input | 11pt muted label above a 32-tall field, 5 gap; `surface_alt` fill, 1px hairline, radius 4, 13pt text, blue edge on focus. Multi-line area keeps 3 lines and 20 line-height. |
| Card | `surface`, `line-soft` edge, radius 6, padding 16. No shadow. |
| Section label | 8.5–11/600 muted; list headers pair it with a right-aligned count. |
| Status tag | Content-width outlined capsule, 22 tall, radius 11, 10–11/500; tone used on text and a 50%-alpha edge, not a filled badge. |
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
- Existing Agent session, project, machine, workspace, Task and Inbox data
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
  Task create/select/cancel/run, Inbox decisions, Search and Settings.
- Deep links/back behaviour stays stable through `Page::from_label` and the
  existing route labels. No new ADR is introduced for this redesign.

## Appearance switching

`view` first resolves `model.ui_preset`. `compact_view` and `classic_view` both
call `apply_ui_theme(model.theme_mode, preset)` before building the tree, so the
palette and shell repaint together on the same frame. Settings dispatches
`SetTheme(mode)` and `SetUiPreset(preset)`; both updates are pure. Theme is
queued to the preference worker, which atomically rewrites `theme.json` (0600)
and reports a failed write back to Settings. A fresh launch seeds the model from
the saved theme before the first frame.

Shell preset startup precedence is `MONEXUS_UI=classic|compact|mochat`, then
Classic. Compact is frozen (see Direction and status). The preset choice is not
written to disk; the Settings copy says so and gives `MONEXUS_UI=compact` as
the supported way to start in the frozen Compact. The legacy
`apply_theme_mode(mode)` helper pins the Classic palette for older tests and
callers that do not have a preset yet.

MoUI's theme is rebuilt from the active palette and seeded with
`ColorPalette::from_seed` (ink primary, `frame` background, `surface`,
`surface_alt`, `line` outline, semantic status colours and the preset's focus
accent) with a radius scale of 3/4/10/pill and control height 30.

## MoUI notes

- The vendored Lucide subset has no `monitor`, `bot`, `inbox`, `list-checks` or
  `folder-git-2`; routes map to the closest shipped glyph: Chat
  `message-circle`, Bot `users`, Inbox `mail`, Tasks `list`, Manage
  `columns-3`, Search `search`, Settings `settings`.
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
the editor.

Acceptance renders the real desktop scenes at 1280×800 in both modes for the
workroom, Inbox, Manage (Projects/Machines), Tasks and Settings, plus the Bot
page. Live review also covers the owner's 1248×823 window in Chinese with the
same seeded state, for the workroom and Bot page in both modes. The screenshots
are review artifacts, not committed assets; the exact paths from the run are
recorded in the PR evidence.

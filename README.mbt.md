# MoNexus

[English](#english) · [简体中文](#简体中文)

[![CI](https://github.com/wzzc-dev/MoNexus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/wzzc-dev/MoNexus/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

## English

MoNexus is a local-first, Bot-centric workbench: create a Bot, hand it a job, and step in only when it needs you. One `monexus` command starts or reuses the single-instance `monexus-host` and opens the MoUI desktop window on Linux or macOS. The host owns authoritative state in SQLite under `~/.monexus` and serves it over authenticated loopback WebSocket JSON-RPC.

### Why and core model

- **Bots own long-lived Agents.** A Bot is the durable identity and authority; its Agents carry runtime bindings, sessions and memory.
- **A Chat keeps one Bot, one Agent and one open workspace by default; multi-Bot participants are explicit.** The P4 first slice (ADR-0024) lets a Chat add authorized Bot participants and route each owner turn explicitly to one recipient Bot, each with its own AgentSession; single-Bot Chats keep the legacy default send path and fields.
- **Machines, workspaces and agent runtimes are separate.** A workspace belongs to a machine; an Agent runtime can run on the host, a paired runtime node or a remote machine.
- **Three execution paths.** Local work is the default; a paired runtime node is selected with `machine_id`; SSH-backed Agents are a gated PoC behind `MONEXUS_AGENT_SSH=1`.
- **Local-first.** The host, event log and projections live on your machine; remote execution is explicit, not a hidden cloud dependency.

### Status

V0.1 is the M1–M7 vertical slice plus the P0 Bot/Chat slice (ADR-0017). Its recovery rule is **silence is not exit**: a Run settles only from an observed exit code or a verified result. Anything the host cannot observe becomes `unverifiable` and asks the owner through the Inbox — it is never silently retried or marked successful.

That rule is small enough to check directly:

```mbt check
fn settles_as_success(exit_code : Int?, observed : Bool) -> Bool {
  if !observed {
    false
  } else {
    match exit_code {
      Some(0) => true
      _ => false
    }
  }
}

test "silence does not settle as success" {
  assert_true(settles_as_success(Some(0), true))
  assert_false(settles_as_success(Some(3), true))
  assert_false(settles_as_success(None, false))
}
```

Verification and the architecture §14 mapping are in [`docs/m7.md`](docs/m7.md); product direction and roadmap slices are in [`docs/product-direction.md`](docs/product-direction.md).

### Install

The repository currently has no GitHub releases or tags, so build and install the tarball from source.

Prerequisites for a source build:

- MoonBit with the native target on `PATH`, plus Node.js for the MoUI skia prebuild step.
- Linux: a Vulkan runtime (`libvulkan.so.1`) and Wayland or X11 for the window.
- macOS: Xcode command-line tools and a logged-in GUI session for the window.

```bash
export PATH="$HOME/.moon/bin:$HOME/.nvm/versions/node/v26.13.0/bin:$PATH"
moon build --target native --release $(bash scripts/native_packages.sh)
moon test  --target native $(bash scripts/native_packages.sh)
scripts/package.sh
```

`scripts/package.sh` checks `VERSION` against `packages/contracts/version.mbt`, builds the native release, stages `bin/` and `share/monexus/`, and writes `dist/monexus-<version>-<os>-<arch>.tar.gz` plus a `.sha256` file. Use `--skip-build` to reuse binaries or `--out DIR` to change the output root. Packaged binaries do not need Node at runtime.

```bash
cd dist
sha256sum -c monexus-0.1.0-linux-x86_64.tar.gz.sha256   # shasum -a 256 on macOS
mkdir -p "$HOME/opt"
tar -xzf monexus-0.1.0-linux-x86_64.tar.gz -C "$HOME/opt"
export PATH="$HOME/opt/monexus-0.1.0-linux-x86_64/bin:$PATH"
monexus version
```

Keep `bin/` and `share/` together; the launcher resolves resources relative to its own path. The tarball name follows the host platform, for example `monexus-0.1.0-macos-aarch64.tar.gz` on Apple Silicon.

#### macOS `.app` (stage 1, Apple Silicon)

The macOS CI job (`build-test-macos`) also uploads the stage-1 Apple Silicon
`.app` artifact named `monexus-macos-app`; download
`monexus-<version>-macos-arm64.app.zip` from the workflow run, unzip it, and
drag `MoNexus.app` into `/Applications` (or run it from `dist/app`). The bundle
is **ad-hoc signed, not Developer ID signed and not notarized**. On first
launch Gatekeeper blocks it: right-click (Control-click) `MoNexus.app` and
choose **Open**, then confirm **Open**; on macOS 15+ use System Settings →
Privacy & Security → **Open Anyway**.

GitHub Releases for `v*` tags attach two arm64 DMGs, one per MoUI renderer:
`MoNexus-<version>-macos-arm64-skia.dmg` (Skia, the mainline default) and
`MoNexus-<version>-macos-arm64-sun.dmg` (Sun: Metal on macOS, CPU raster
fallback). Both are ad-hoc signed only, so the same Gatekeeper flow applies.
To build a DMG locally on an Apple Silicon Mac:
`bash scripts/package_macos_app.sh --renderer skia` (or `--renderer sun`).
The `release-macos` workflow builds both on every pull request and tag push;
only a `v*` tag (or a manual dispatch with `publish=true`) creates or
updates the Release.

`MoNexus.app/Contents/MacOS/` contains both `macos_skia` and
`monexus-host`. A Finder double-click reuses an online host or starts the
bundled host detached (the pid goes to `<state>/host.pid`, so `monexus stop`
still works), then opens the window. State remains `$MONEXUS_STATE_DIR` or
`~/.monexus`; the host survives the window. Finder does not read shell
profiles, so the child gets `/opt/homebrew/bin` and `/usr/local/bin` added to
`PATH`; tmux/Node still have to be installed, and a host installed only
outside the bundle may need `MONEXUS_HOST_BIN`. Set
`MONEXUS_HOST_BOOTSTRAP=0` to opt out when another launcher manages the host.
This stage is arm64-only, has no app icon and no universal/Intel build.

### Quick start

```bash
monexus start       # start/reuse the host and open the window
monexus status      # host online/offline, endpoint, token presence
monexus stop        # stop a host started by this launcher
```

Use `monexus start --headless` on a machine without a display. On macOS the
packaged `MoNexus.app` can also be double-clicked from Finder: it starts or
reuses the host by itself, with no launcher on `PATH`. For machine, workspace
and Bot/Chat setup, follow the complete desktop and CLI flow in
[`docs/usage.md`](docs/usage.md).

### Remote Agent

An SSH workspace can host an Agent only after the remote account has Node, DSH or the Claude ACP adapter, a working model route, and an Agent bound to absolute command/args. The host must be started with `MONEXUS_AGENT_SSH=1`; this path remains a gated PoC. See [`docs/remote-agent.md`](docs/remote-agent.md) for the automated setup script, manual verification steps and pinned versions.

### Docs

- Usage and workflows: [`docs/usage.md`](docs/usage.md)
- Failures: [`docs/troubleshooting.md`](docs/troubleshooting.md)
- Architecture: [`docs/architecture.md`](docs/architecture.md)
- Decisions: [`docs/adr/`](docs/adr/)
- Product direction and slices: [`docs/product-direction.md`](docs/product-direction.md)
- Desktop visual system: [`docs/design-ui.md`](docs/design-ui.md)
- M7 verification: [`docs/m7.md`](docs/m7.md)
- Full V0.1 limitations: [`docs/limitations.md`](docs/limitations.md)
- Remote Agent setup: [`docs/remote-agent.md`](docs/remote-agent.md)

### Repository layout

| Path | Contents |
| --- | --- |
| `moon.work` | Workspace manifest |
| `packages/*` | Contracts, machines, Bots and provider abstractions |
| `services/*` | Host, policy, runtime and smoke harnesses |
| `apps/desktop` | MoUI model/update/view plus Linux and macOS native entries |
| `scripts/` | Launcher, packaging, smoke tests and acceptance |
| `docs/` | Usage, architecture, ADRs, milestones and design notes |
| `tests/` | Mock ACP and stdout test doubles under `tests/agent/` |

### Protocol

- WebSocket JSON-RPC 2.0 on a random loopback port, authenticated with the
  bearer token in `~/.monexus/host.json` (mode 0600); a missing or wrong token
  is rejected during upgrade.
- SQLite WAL holds the append-only event log and projections. Startup replays
  projections and reconciles interrupted AgentSessions and active Runs.
- Every mutating request carries a non-empty `client_request_id`; retries with
  the same key reuse the cached response. Notifications carry full projections;
  older history is available through `events.list --since`.

Protocol details: [`docs/architecture.md`](docs/architecture.md) and [`docs/runtime-protocol.md`](docs/runtime-protocol.md).

### Known limitations

- Packaging is verified on Linux x86_64 and macOS aarch64; there is no Windows
  build or auto-update. The stage-1 macOS `.app` is arm64-only, ad-hoc signed,
  has no icon, and is **not** Developer ID signed or notarized.
- Real remote-machine verification covers Debian 13 x86_64, not the full
  Ubuntu matrix. SSH Agent sessions are gated and have no host-driven install,
  reconnect or transcript resume.
- Durable command Runs need `tmux`; real ACP sessions need Node, a first-run
  adapter download and a logged-in account. Runtime transcripts are not
  replayed after a host restart.
- The Linux window needs Wayland/X11; the macOS window needs a GUI session.
  Use `--headless` when no display is available. A Finder launch has no shell
  profile, so tools outside the bundled host (tmux, Node, ACP adapters) must be
  installed separately and may need `MONEXUS_HOST_BIN`.
- The idempotency cache is in memory, one request is in flight per connection,
  and `events.subscribe --since` only replays the 256-event memory ring.
- File listing is one directory level, diffs stop at 128 KiB, machine probing
  is manual, and there is no web/wasm desktop target.

The complete list is in [`docs/limitations.md`](docs/limitations.md).

### Licenses

MoNexus code is Apache-2.0. MoUI dependencies under `wzzc-dev/moui*` are
Apache-2.0 Mooncakes dependencies fetched at build time; they are **not**
vendored. SQLite is used through `moonbit-community/sqlite3` (bundling SQLite
3.49.1, public domain) and is likewise fetched, not vendored.

## 简体中文

MoNexus（墨枢）是本地优先、以 Bot 为中心的 AI 团队工作台：创建 Bot、把活交给
它，只在它需要你时介入。一条 `monexus` 命令会启动或复用单实例的
`monexus-host`，并在 Linux 或 macOS 上打开 MoUI 桌面窗口。host 把权威状态保存在
`~/.monexus` 下的 SQLite 中，通过带认证的本机回环 WebSocket JSON-RPC 提供服务。

### 为什么这样设计

- **Bot 拥有长期存活的 Agent。** Bot 是持久身份与权限边界；Agent 承载运行时
  绑定、会话和记忆。
- **一个 Chat 默认绑定一个 Bot、一个 Agent 和一个已打开的 workspace；多 Bot 参与者需要显式寻址。**
  P4 第一切片（ADR-0024）允许 Chat 加入已授权的 Bot 参与者，每条 owner 消息显式路由给一个
  recipient Bot，各自拥有独立 AgentSession；单 Bot Chat 仍走旧的默认发送路径与字段。
- **机器、workspace 和 Agent 运行时彼此分离。** workspace 属于某台机器；
  Agent 运行时可以在本机、配对的 runtime 节点或远端机器上。
- **三种执行路径。** 默认在本机执行；用 `machine_id` 选择配对的 runtime
  节点；SSH Agent 仍是 `MONEXUS_AGENT_SSH=1` 后面的受控 PoC。
- **本地优先。** host、事件日志和投影都在你的机器上；远程执行必须显式启用，
  不依赖隐藏的云服务。

### 状态

V0.1 是 M1–M7 纵向切片，加上 P0 的 Bot/Chat 切片（ADR-0017）。核心恢复规则是
**「沉默不等于退出」**：一个 Run 只能依据观察到的退出码或已验证的结果结算。
host 无法观察到的状态一律标为 `unverifiable`，通过 Inbox 交给 owner 决定；
它不会被静默重试，也不会被当作成功。

验证记录与 `docs/architecture.md` §14 的逐项映射见
[`docs/m7.md`](docs/m7.md)。产品方向与路线图切片见
[`docs/product-direction.md`](docs/product-direction.md)。

### 安装

仓库目前没有 GitHub release 资产，也没有 tag，因此不提供可直接下载的发新版。
请从源码构建并安装 tarball。

源码构建前置条件：

- `PATH` 中有带 native target 的 MoonBit，以及供 MoUI skia 预构建使用的 Node.js。
- Linux：Vulkan 运行时（`libvulkan.so.1`），以及用于窗口的 Wayland 或 X11。
- macOS：Xcode 命令行工具，以及已登录的 GUI 会话。

```bash
export PATH="$HOME/.moon/bin:$HOME/.nvm/versions/node/v26.13.0/bin:$PATH"
moon build --target native --release $(bash scripts/native_packages.sh)
moon test  --target native $(bash scripts/native_packages.sh)
scripts/package.sh
```

`scripts/package.sh` 会核对 `VERSION` 与 `packages/contracts/version.mbt`，
构建 native release，布置 `bin/` 与 `share/monexus/`，并生成
`dist/monexus-<version>-<os>-<arch>.tar.gz` 和对应的 `.sha256`。可以用
`--skip-build` 复用已有产物，或用 `--out DIR` 改输出目录。打包后的二进制运行时
不需要 Node。

```bash
cd dist
sha256sum -c monexus-0.1.0-linux-x86_64.tar.gz.sha256   # macOS 用 shasum -a 256
mkdir -p "$HOME/opt"
tar -xzf monexus-0.1.0-linux-x86_64.tar.gz -C "$HOME/opt"
export PATH="$HOME/opt/monexus-0.1.0-linux-x86_64/bin:$PATH"
monexus version
```

`bin/` 与 `share/` 必须放在一起，launcher 会按自身路径查找资源。tarball 名称随
宿主平台变化，例如 Apple Silicon 上是
`monexus-0.1.0-macos-aarch64.tar.gz`。

#### macOS `.app`（阶段 1，Apple Silicon）

macOS CI 任务（`build-test-macos`）还会上传阶段 1 的 `.app` 产物，名称为
`monexus-macos-app`。从该次 workflow 下载
`monexus-<version>-macos-arm64.app.zip`，解压后把 `MoNexus.app` 拖到
`/Applications`（或直接从 `dist/app` 运行）。该 bundle 只做 **ad-hoc 签名**，
**不是 Developer ID 签名，也没有公证（notarization）**。首次启动会被
Gatekeeper 拦截：右键（Control-点击）`MoNexus.app` → **打开**，再确认
**打开**；macOS 15+ 可在“系统设置 → 隐私与安全性 → 仍要打开”。

`MoNexus.app/Contents/MacOS/` 同时包含 `macos_skia` 和 `monexus-host`。
Finder 双击时若已有在线 host 就复用，否则分离启动 bundle 内的 host（pid 写入
`<state>/host.pid`，因此 `monexus stop` 仍然有效），随后打开窗口。状态目录
仍是 `$MONEXUS_STATE_DIR` 或 `~/.monexus`；host 不随窗口退出。Finder 不读取
shell profile，子进程会补上 `/opt/homebrew/bin` 与 `/usr/local/bin`；tmux、
Node 等仍需另行安装，只有 tarball 安装的 host 可能需要设置
`MONEXUS_HOST_BIN`。若 host 由其他 launcher 管理，可设
`MONEXUS_HOST_BOOTSTRAP=0` 跳过自动启动。本阶段仅 arm64，无 app 图标，
不产出 Intel/universal 构建。

`v*` tag 的 GitHub Release 会附带两个 arm64 DMG（每种 MoUI 渲染器一个）：
`MoNexus-<version>-macos-arm64-skia.dmg`（Skia，mainline 默认）与
`MoNexus-<version>-macos-arm64-sun.dmg`（Sun：macOS 上 Metal，CPU 光栅回退）。
两者都只做 ad-hoc 签名，Gatekeeper 流程同上。在 Apple Silicon Mac 上本地
构建：`bash scripts/package_macos_app.sh --renderer skia`（或
`--renderer sun`）。`release-macos` workflow 在每个 PR 与 tag push 上都
构建两者；只有 `v*` tag（或手动 dispatch 且 `publish=true`）会创建或更新
Release。

### 快速开始

```bash
monexus start       # 启动/复用 host，并打开窗口
monexus status      # host 在线状态、endpoint、token 是否存在
monexus stop        # 停止由本次 launcher 启动的 host
```

没有显示器时用 `monexus start --headless`。在 macOS 上也可以直接从 Finder
双击打包好的 `MoNexus.app`：它不依赖 `PATH` 中的 launcher，会自行启动或复用
host。机器、workspace、Bot/Chat 的配置流程见
[`docs/usage.md`](docs/usage.md)，桌面与 CLI 的完整步骤都在那里。

### 远程 Agent

只有远端账户具备 Node、DSH 或 Claude ACP adapter、可用的模型路由，并且 Agent
绑定到绝对 command/args 后，SSH workspace 才能承载 Agent。host 还必须以
`MONEXUS_AGENT_SSH=1` 启动；这条路径仍是受控 PoC。自动安装脚本、人工验证步骤和
固定版本见 [`docs/remote-agent.md`](docs/remote-agent.md)。

### 文档

- 使用流程：[`docs/usage.md`](docs/usage.md)
- 故障排查：[`docs/troubleshooting.md`](docs/troubleshooting.md)
- 架构：[`docs/architecture.md`](docs/architecture.md)
- 决策记录：[`docs/adr/`](docs/adr/)
- 产品方向与切片：[`docs/product-direction.md`](docs/product-direction.md)
- 桌面视觉系统：[`docs/design-ui.md`](docs/design-ui.md)
- M7 验证：[`docs/m7.md`](docs/m7.md)
- 完整 V0.1 限制：[`docs/limitations.md`](docs/limitations.md)
- 远程 Agent 配置：[`docs/remote-agent.md`](docs/remote-agent.md)

### 仓库结构

| 路径 | 内容 |
| --- | --- |
| `moon.work` | workspace 清单 |
| `packages/*` | contracts、machines、Bots 与 provider 抽象 |
| `services/*` | host、策略、runtime 与 smoke harness |
| `apps/desktop` | MoUI model/update/view，以及 Linux 和 macOS native 入口 |
| `scripts/` | launcher、打包、冒烟测试与验收 |
| `docs/` | 使用、架构、ADR、里程碑与设计说明 |
| `tests/` | `tests/agent/` 下的 mock ACP 与 stdout 测试替身 |

### 协议

- 本机回环随机端口上的 WebSocket JSON-RPC 2.0，使用
  `~/.monexus/host.json`（mode 0600）中的 bearer token 认证；升级时缺失或错误
  的 token 会被拒绝。
- SQLite WAL 保存 append-only 事件日志与投影。启动时重放投影，并对中断的
  AgentSession 和活动 Run 做 reconcile。
- 每个变更请求都带非空的 `client_request_id`；同一个 key 的重试复用缓存响应。
  notification 携带完整投影；更早的历史通过 `events.list --since` 读取。

协议细节见 [`docs/architecture.md`](docs/architecture.md) 与
[`docs/runtime-protocol.md`](docs/runtime-protocol.md)。

### 已知限制

- 打包只在 Linux x86_64 和 macOS aarch64 上验证过；没有 Windows 构建或自动
  更新。阶段 1 的 macOS `.app` 仅 arm64，只做 ad-hoc 签名，没有图标，
  **不是** Developer ID 签名，也没有公证。
- 真实远程机器验证覆盖 Debian 13 x86_64，不是完整的 Ubuntu 矩阵。SSH Agent
  会话受开关控制，没有 host 驱动的安装、重连或 transcript 恢复。
- 持久化 command Run 需要 `tmux`；真实 ACP 会话需要 Node、首次下载 adapter
  以及已登录账户。host 重启后不会重放 runtime transcript。
- Linux 窗口需要 Wayland/X11，macOS 窗口需要 GUI 会话；无显示器时用
  `--headless`。Finder 启动没有 shell profile，bundle 之外的 tmux、Node、
  ACP adapter 仍需单独安装，并可能需要 `MONEXUS_HOST_BIN`。
- 幂等缓存只在内存中，每个连接同时只有一个请求在途，
  `events.subscribe --since` 只能从 256 条内存事件环回放。
- 文件列表只列一层目录，diff 上限 128 KiB；机器探测是手动的，且尚无
  web/wasm 桌面目标。

完整列表见 [`docs/limitations.md`](docs/limitations.md)。

### 许可证

MoNexus 代码采用 Apache-2.0。`wzzc-dev/moui*` 下的 MoUI 依赖是构建时从
Mooncakes 拉取的 Apache-2.0 依赖，**没有**随仓库 vendored。SQLite 通过
`moonbit-community/sqlite3` 使用（内置 SQLite 3.49.1，public domain），同样是
构建时拉取，并未 vendored。

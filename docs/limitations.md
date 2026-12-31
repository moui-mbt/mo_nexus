# Known limitations (V0.1)

- Packaging is verified for Linux x86_64 and macOS aarch64. The launcher is a
  POSIX shell script; there is no Windows build, installer or auto-update.
  There is no Developer ID signing or notarization; the stage-1 macOS `.app`
  and the `v*`-tag DMGs are arm64-only, ad-hoc signed, and have no icon. The
  Sun-renderer DMG builds in CI, but CI has no GUI session; its real-GPU
  rendering was verified on a physical Retina Mac on 2026-12-31 with the Metal
  text-transform fix (`moui_sun` PR #147), carried by a temporary local vendor
  override until upstream release. macOS x86_64 is buildable by the same
  scripts but was not separately exercised.
- Remote machine verification covers a real **Debian 13 x86_64** machine
  (machine add/probe online, remote workspace read/write/git/terminal,
  parallel local + remote Runs `2/2` with evidence verified). Ubuntu 24.04
  x86_64 was used for the remote DSH/Claude ACP install and `initialize` /
  `session/new` handshake (2026-11-30), but not the full M7 matrix — Debian is
  not Ubuntu, and RISC-V is out of V0.1 scope.
- The Linux window needs Wayland/X11; headless Linux machines use `--headless`,
  tests, or `xvfb-run` (there is no built-in virtual display). The macOS
  window needs a logged-in GUI session; use `--headless` over SSH.
- Building from source needs MoonBit + Node; the packaged binaries do not
  need Node at runtime.
- A real ACP session needs Node on the target, a first-run npx download of
  `@agentclientprotocol/claude-agent-acp@0.113.0` and a logged-in account. The
  adapter was verified locally on 2026-11-30 (readiness plus one turn,
  `stop_reason=end_turn`). Agent runtime transcripts are not replayed after a
  host restart; the visible Chat timeline, session records, decisions and
  artifacts are durable.
- SSH-backed agent sessions remain a gated PoC (`MONEXUS_AGENT_SSH=1`,
  [ADR-0011](adr/0011-agent-over-ssh.md)). The remote account needs Node,
  DSH or the Claude ACP adapter, a working model route, and an Agent bound to
  absolute command/args because `ssh -T` uses a reduced PATH. There is no
  host-driven install, reconnect or transcript resume; the operator-run
  `scripts/remote_agent_setup.sh` sets up the runtime explicitly. Losing the
  transport settles `lost`/`interrupted`, never a silent success. See
  [remote-agent.md](remote-agent.md).
- Durable command Runs need `tmux` on the target. Without it the host uses a
  synchronous fallback and such a Run is `unverifiable` after a host restart.
- Probing is manual (**Manage → Machines** or CLI); there is no background
  probe loop. Heartbeats are host events, not per-machine liveness checks.
- File listing is one directory level; reads are whole-file and diffs stop at
  128 KiB. No recursive walk or file watcher.
- The response idempotency cache is in memory; a retry with the same
  `client_request_id` after a host restart may execute again. The desktop uses
  fresh ids per command.
- One request in flight per connection; the desktop uses a separate command
  connection for machine RPCs.
- `HostStatus.pid` / `HostInfo.pid` are `0` because the pinned MoonBit runtime
  exposes no portable `getpid`.
- On SIGINT/SIGTERM a stale `host.json` is tolerated and overwritten on the
  next start; the OS releases the flock.
- Verify commands run serially per Run; a waiver applies to every failed
  evidence row of that Run. Search may report the `like` backend instead of
  FTS5 depending on the bundled SQLite.
- `events.subscribe --since` replays only from the 256-event in-memory ring
  (seeded from SQLite at startup); use `events.list --since` for older
  history.
- OpenSSH resolves `~` in `ssh -G` using the passwd home, not `$HOME`; pass
  explicit identity/known-hosts paths when state must be isolated.
- Owner-declared command text is stored verbatim (it is the program and the
  retry source), so credentials must come from the machine account. Agent env
  names that look secret are redacted.
- A recovered Run without a persisted `worktree_id` verifies in the workspace
  root; a worktree created but not attached before a crash is an accepted
  edge case.
- tmux session names use the last 12 characters of the Run id; two live hosts
  sharing one tmux server can collide.
- No web/wasm desktop target yet.

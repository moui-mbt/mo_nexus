///|
/// Stage-1 macOS .app bootstrap: let the desktop window bring up its own host
/// when it is launched from Finder, without a shell or the `monexus` launcher.
///
/// The window process only orchestrates. The decisions that are easy to get
/// wrong — which `monexus-host` binary to use, whether an existing host should
/// be reused, and what environment a Finder-launched child inherits — live in
/// pure helpers so they can be tested without spawning a host.
///
/// Lifetime: the host is started with `@process.spawn_orphan` and its pid is
/// recorded in `<state>/host.pid`, matching `scripts/monexus.sh`. Closing the
/// window does not stop it; the next launch probes `host.status` and reuses it.
/// `monexus stop` can still stop it because the pid file uses the same layout.

///|
/// Files the bootstrap touches inside one state directory.
priv struct HostBootstrapPaths {
  state_dir : String
  host_json : String
  host_lock : String
  log_dir : String
  host_log : String
  pid_file : String
}

///|
/// How long an existing host may take to answer `host.status` before the
/// window treats it as offline.
const HOST_PROBE_TIMEOUT_MS : Int = 2_000

///|
/// How long to wait for a host to publish `host.json` and answer
/// `host.status` after a spawn (or while another process holds `host.lock`).
/// The window opens even when this expires; it simply stays offline until the
/// host-link worker reconnects.
const HOST_START_TIMEOUT_MS : Int = 12_000

///|
/// Poll interval while waiting for `host.json` + `host.status`.
const HOST_POLL_INTERVAL_MS : Int = 100

///|
/// Per-attempt probe budget inside the wait loop. A host that is mid-start
/// answers (or rejects) quickly; a wedged socket must not eat the whole
/// timeout at once.
const HOST_POLL_PROBE_TIMEOUT_MS : Int = 800

///|
fn bootstrap_join(path : String, name : String) -> String {
  if path.has_suffix("/") {
    path + name
  } else {
    path + "/" + name
  }
}

///|
/// Parent directory of an absolute path, or `None` for a bare file name.
fn bootstrap_parent_dir(path : String) -> String? {
  match path.rev_find("/") {
    Some(index) if index > 0 => Some(path[:index].to_owned())
    Some(_) => Some("/")
    None => None
  }
}

///|
fn bootstrap_base_name(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path[index + 1:].to_owned()
    None => path
  }
}

///|
fn host_bootstrap_paths(state_dir : String) -> HostBootstrapPaths {
  {
    state_dir,
    host_json: @contracts.host_info_path(state_dir),
    host_lock: @contracts.host_lock_path(state_dir),
    log_dir: bootstrap_join(state_dir, "logs"),
    host_log: bootstrap_join(state_dir, "logs/host.log"),
    pid_file: bootstrap_join(state_dir, "host.pid"),
  }
}

///|
/// Resolve argv[0] against the current directory. Finder passes an absolute
/// path in practice; a relative path must not be interpreted against an
/// arbitrary working directory.
fn host_absolute_exe_path(exe_arg0 : String, cwd : String) -> String {
  if exe_arg0.has_prefix("/") || exe_arg0 == "" {
    exe_arg0
  } else if cwd == "" {
    exe_arg0
  } else {
    bootstrap_join(cwd, exe_arg0)
  }
}

///|
/// The bundled host next to the running executable, when that executable is
/// inside `<Name>.app/Contents/MacOS/`. A repository build lives in
/// `_build/.../<entrypoint>/<name>.exe`, so it deliberately gets no bundle
/// candidate: guessing a sibling `monexus-host` there would pick up nothing.
fn host_bundle_host_bin(exe_path : String) -> String? {
  let macos_dir = match bootstrap_parent_dir(exe_path) {
    Some(value) => value
    None => return None
  }
  if bootstrap_base_name(macos_dir) != "MacOS" {
    return None
  }
  let contents_dir = match bootstrap_parent_dir(macos_dir) {
    Some(value) => value
    None => return None
  }
  if bootstrap_base_name(contents_dir) != "Contents" {
    return None
  }
  let bundle_dir = match bootstrap_parent_dir(contents_dir) {
    Some(value) => value
    None => return None
  }
  if !bootstrap_base_name(bundle_dir).has_suffix(".app") {
    return None
  }
  Some(bootstrap_join(macos_dir, "monexus-host"))
}

///|
/// `monexus-host` candidates in priority order:
/// 1. `MONEXUS_HOST_BIN` (development and test override);
/// 2. the sibling of a `.app/Contents/MacOS/<exe>` entry;
/// 3. every `PATH` entry.
///
/// Empty `PATH` entries are skipped on purpose: they mean "current directory",
/// and a Finder launch must not depend on cwd.
fn host_bin_candidates(
  env_override : String?,
  exe_arg0 : String,
  path_env : String,
  cwd : String,
) -> Array[String] {
  let candidates : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let add = (value : String) => {
    if value != "" && !seen.contains(value) {
      seen.set(value, true)
      candidates.push(value)
    }
  }
  match env_override {
    Some(value) => {
      let trimmed = value.trim()
      if !trimmed.is_empty() {
        add(trimmed.to_owned())
      }
    }
    None => ()
  }
  match host_bundle_host_bin(host_absolute_exe_path(exe_arg0, cwd)) {
    Some(value) => add(value)
    None => ()
  }
  for entry in path_env.split(":") {
    if !entry.is_empty() {
      add(bootstrap_join(entry.to_owned(), "monexus-host"))
    }
  }
  candidates
}

///|
/// What the bootstrap should do after probing for an existing host.
priv enum HostBootstrapPlan {
  ReuseHost
  StartHost
  WaitForRunningHost
  NoHostBinary
}

///|
/// Reuse wins over everything: an online host is authoritative even when the
/// packaged binary cannot be found (the window can still connect to it).
/// A held `host.lock` means another process owns the state directory. Do not
/// spawn a second host; wait for that one to publish `host.json` / answer
/// `host.status`, and time out into the offline UI if it never does.
fn host_bootstrap_plan(
  probe_online : Bool,
  host_bin : String?,
  lock_held : Bool,
) -> HostBootstrapPlan {
  if probe_online {
    return ReuseHost
  }
  if host_bin is None {
    return NoHostBinary
  }
  if lock_held {
    return WaitForRunningHost
  }
  StartHost
}

///|
/// Extra environment for a child started from Finder. Finder does not read
/// shell profiles, so `/opt/homebrew/bin` (Apple Silicon Homebrew),
/// `/usr/local/bin` (Intel Homebrew and manual installs) and the POSIX
/// defaults are appended when the inherited `PATH` lacks them. `SHELL` is
/// filled in because tmux/agent tooling reads it, and `MONEXUS_STATE_DIR` is
/// exported so child tooling resolves the same state directory as the host.
fn host_child_env(
  path_env : String?,
  shell_env : String?,
  state_dir : String,
) -> Map[String, String] {
  let dirs : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let inherited = match path_env {
    Some(value) => value
    None => ""
  }
  for entry in inherited.split(":") {
    let dir = entry.trim_end(chars="/").to_owned()
    if !entry.is_empty() && !dir.is_empty() && !seen.contains(dir) {
      seen.set(dir, true)
      dirs.push(dir)
    }
  }
  for fallback in [
    "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin",
    "/sbin",
  ] {
    if !seen.contains(fallback) {
      seen.set(fallback, true)
      dirs.push(fallback)
    }
  }
  let shell = match shell_env {
    Some(value) if !value.trim().is_empty() => value
    _ => "/bin/zsh"
  }
  let env : Map[String, String] = Map([])
  env.set("PATH", dirs.join(":"))
  env.set("SHELL", shell)
  env.set("MONEXUS_STATE_DIR", state_dir)
  env
}

///|
/// Poll `probe` until it succeeds or the timeout expires. `probe` is injected
/// so tests can cover reuse and timeout without a real host.
async fn poll_until_host_online(
  probe : async () -> Bool,
  timeout_ms : Int,
  interval_ms : Int,
) -> Bool {
  let deadline = @async.now() + timeout_ms.to_int64()
  for ;; {
    if probe() {
      return true
    }
    if @async.now() >= deadline {
      return false
    }
    @async.sleep(interval_ms)
  }
}

///|
/// One `host.json` + `host.status` round trip bounded by `timeout_ms`.
async fn probe_host_online(
  state_dir : String,
  timeout_ms : Int,
) -> Bool {
  let result = @async.with_timeout_opt(timeout_ms, async fn() -> Bool {
    let info = match @client.read_host_info(state_dir) {
      Ok(value) => value
      Err(_) => return false
    }
    let client = match @client.connect(info) {
      Ok(value) => value
      Err(_) => return false
    }
    defer client.close()
    match client.call_host_status("req_host_bootstrap_probe") {
      Ok(_) => true
      Err(_) => false
    }
  })
  match result {
    Some(true) => true
    _ => false
  }
}

///|
/// Whether another live process holds the host lock. Taking the flock means
/// nobody holds it, so the lock is stale and a fresh host may start. The
/// probe never leaves the lock held: it unlocks and closes before returning.
async fn host_lock_held(lock_path : String) -> Bool {
  let exists = @fs.exists(lock_path) catch { _ => false }
  if !exists {
    return false
  }
  let file = @fs.open(
    lock_path,
    mode=@fs.Mode::ReadWrite,
    create_mode=@fs.CreateMode::OpenExisting,
    permission=0o600,
  ) catch {
    _ => return false
  }
  defer file.close()
  let locked = file.try_lock(@fs.Lock::Exclusive) catch { _ => return false }
  if locked {
    file.unlock()
    false
  } else {
    true
  }
}

///|
async fn host_bin_is_executable(path : String) -> Bool {
  let kind = @fs.kind(path) catch { _ => return false }
  if !(kind is @fs.FileKind::Regular) {
    return false
  }
  @fs.can_execute(path) catch { _ => false }
}

///|
async fn first_executable_host_bin(candidates : Array[String]) -> String? {
  for candidate in candidates {
    if host_bin_is_executable(candidate) {
      return Some(candidate)
    }
  }
  None
}

///|
fn trace_bootstrap(line : String) -> Unit {
  match @env.get_env_var("MONEXUS_BOOTSTRAP_TRACE") {
    Some(value) if value != "" && value != "0" => println("host bootstrap: " + line)
    _ => ()
  }
}

///|
/// Outcome reported back to the entry point. The window never fails to open
/// because of this: every failure is an offline reason, and the host-link
/// worker keeps retrying in the background.
pub enum HostBootstrapOutcome {
  Reused
  Started(Int)
  WaitTimedOut(String)
  Unavailable(String)
  StartFailed(String)
  Skipped
}

///|
pub fn HostBootstrapOutcome::message(self : HostBootstrapOutcome) -> String {
  match self {
    Reused => "existing host is online; reusing it"
    Started(pid) => "started monexus-host (pid \{pid.to_string()})"
    WaitTimedOut(message) => message
    Unavailable(message) => message
    StartFailed(message) => message
    Skipped => "host bootstrap disabled by MONEXUS_HOST_BOOTSTRAP"
  }
}

///|
/// Start a detached host when none is online. The host binary is resolved
/// from `MONEXUS_HOST_BIN`, the enclosing `.app` bundle, then `PATH`. Logs go
/// to `<state>/logs/host.log` exactly like the launcher's `nohup` redirect.
async fn spawn_detached_host(
  host_bin : String,
  paths : HostBootstrapPaths,
) -> Result[Int, String] {
  @fs.mkdir(paths.log_dir, permission=0o700, recursive=true, allow_exist=true) catch {
    error =>
      return Err(
        "cannot create " + paths.log_dir + ": " + error.to_string(),
      )
  }
  let log = @process.redirect_to_file(
    paths.host_log,
    append=true,
    create_mode=@fs.CreateMode::OpenOrCreate,
    permission=0o600,
  ) catch {
    error => return Err("cannot open " + paths.host_log + ": " + error.to_string())
  }
  let env = host_child_env(
    @env.get_env_var("PATH"),
    @env.get_env_var("SHELL"),
    paths.state_dir,
  )
  let pid = @process.spawn_orphan(
    host_bin,
    ["serve", "--state-dir", paths.state_dir],
    extra_env=env,
    stdout=log,
    stderr=log,
  ) catch {
    error =>
      return Err("cannot start " + host_bin + ": " + error.to_string())
  }
  // Same discovery file the launcher writes, so `monexus stop` works for a
  // host that the window started. Best effort: the host is already serving.
  @fs.write_file(paths.pid_file, pid.to_string() + "\n", permission=0o600) catch {
    _ => ()
  }
  Ok(pid)
}

///|
/// Make sure a host is reachable for the state directory. Returns quickly
/// when a host is already online; otherwise spawns one detached and waits up
/// to `HOST_START_TIMEOUT_MS` for `host.json` + `host.status`. The caller
/// opens the window regardless of the outcome.
pub async fn bootstrap_host(
  state_dir : String,
  exe_arg0 : String,
) -> HostBootstrapOutcome {
  match @env.get_env_var("MONEXUS_HOST_BOOTSTRAP") {
    Some(value) if value == "0" || value == "off" || value == "false" => {
      trace_bootstrap("disabled by MONEXUS_HOST_BOOTSTRAP")
      return Skipped
    }
    _ => ()
  }
  let paths = host_bootstrap_paths(state_dir)
  let host_json_exists = @fs.exists(paths.host_json) catch { _ => false }
  let offline_reason = if host_json_exists {
    "host.json is stale or the host is not answering"
  } else {
    "host.json not found"
  }
  if probe_host_online(paths.state_dir, HOST_PROBE_TIMEOUT_MS) {
    trace_bootstrap("reusing the online host (" + paths.host_json + ")")
    return Reused
  }
  trace_bootstrap(offline_reason + "; resolving monexus-host")
  let cwd = match @env.current_dir() {
    Some(value) => value
    None => ""
  }
  let path_env = match @env.get_env_var("PATH") {
    Some(value) => value
    None => ""
  }
  let candidates = host_bin_candidates(
    @env.get_env_var("MONEXUS_HOST_BIN"),
    exe_arg0,
    path_env,
    cwd,
  )
  let host_bin = first_executable_host_bin(candidates)
  let lock_held = host_lock_held(paths.host_lock)
  let plan = host_bootstrap_plan(
    false,
    host_bin,
    lock_held,
  )
  match plan {
    ReuseHost =>
      // Unreachable after the probe above, but keeps the decision explicit.
      Reused
    NoHostBinary => no_host_binary_outcome(candidates)
    WaitForRunningHost => {
      trace_bootstrap(
        "host.lock is held by another process; waiting for host.status",
      )
      if poll_until_host_online(
        async fn() -> Bool {
          probe_host_online(paths.state_dir, HOST_POLL_PROBE_TIMEOUT_MS)
        },
        HOST_START_TIMEOUT_MS,
        HOST_POLL_INTERVAL_MS,
      ) {
        trace_bootstrap("the host holding host.lock became online")
        Reused
      } else {
        let message = [
          "monexus-desktop: host.lock is held but host.status did not answer within",
          "  " + HOST_START_TIMEOUT_MS.to_string() + " ms; continuing offline.",
          "  Stop the stale host (`monexus stop`) and relaunch, or remove",
          "  " + paths.host_lock + " if no monexus-host process is running.",
        ].join("\n")
        eprintln(message)
        WaitTimedOut(message)
      }
    }
    StartHost =>
      match host_bin {
        Some(host_bin) => {
          trace_bootstrap("starting " + host_bin + " serve")
          match spawn_detached_host(host_bin, paths) {
            Ok(pid) => {
              if poll_until_host_online(
                async fn() -> Bool {
                  probe_host_online(paths.state_dir, HOST_POLL_PROBE_TIMEOUT_MS)
                },
                HOST_START_TIMEOUT_MS,
                HOST_POLL_INTERVAL_MS,
              ) {
                trace_bootstrap(
                  "host is online (pid " + pid.to_string() + ", log " +
                  paths.host_log + ")",
                )
                Started(pid)
              } else {
                let message = [
                  "monexus-desktop: monexus-host did not answer within",
                  "  " + HOST_START_TIMEOUT_MS.to_string() +
                  " ms; the window is offline.",
                  "  Check " + paths.host_log + " and the state directory " +
                  paths.state_dir + ".",
                ].join("\n")
                eprintln(message)
                WaitTimedOut(message)
              }
            }
            Err(message) => {
              eprintln("monexus-desktop: " + message)
              StartFailed(message)
            }
          }
        }
        // The plan only selects StartHost when a binary was found.
        None => no_host_binary_outcome(candidates)
      }
  }
}

///|
/// Offline reason when no usable `monexus-host` exists. Every candidate is
/// listed so a Finder-launched app can be diagnosed from Console output.
fn no_host_binary_outcome(candidates : Array[String]) -> HostBootstrapOutcome {
  let message = [
    "monexus-desktop: cannot find monexus-host; the window is offline.",
    "  Tried MONEXUS_HOST_BIN, <bundle>/Contents/MacOS/monexus-host, and PATH.",
    "  Candidate paths:",
    "    " + candidates.join("\n    "),
    "  Finder launches do not read shell profiles, so Homebrew/nvm paths may be",
    "  missing. Start a host with `monexus start --headless` or set",
    "  MONEXUS_HOST_BIN to a monexus-host binary.",
  ].join("\n")
  eprintln(message)
  Unavailable(message)
}

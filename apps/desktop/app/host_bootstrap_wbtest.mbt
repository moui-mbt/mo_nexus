///|
/// White-box tests for the macOS .app host bootstrap. These never spawn a
/// host: path resolution, the start/reuse decision, the child environment and
/// the bounded wait loop are all exercised through pure or injected helpers.

///|
test "the bundled host sits next to a .app entry point" {
  assert_eq(
    host_bundle_host_bin("/Applications/MoNexus.app/Contents/MacOS/macos_skia"),
    Some("/Applications/MoNexus.app/Contents/MacOS/monexus-host"),
  )
  // A repository build is not inside Contents/MacOS and gets no guess.
  assert_eq(
    host_bundle_host_bin(
      "/repo/_build/native/release/build/monexus/desktop/macos_skia/macos_skia.exe",
    ),
    None,
  )
  // Contents/MacOS alone is not enough; the enclosing directory must be .app.
  assert_eq(host_bundle_host_bin("/tmp/Contents/MacOS/macos_skia"), None)
  assert_eq(host_bundle_host_bin("macos_skia"), None)
}

///|
test "host candidates follow MONEXUS_HOST_BIN, bundle, then PATH" {
  let candidates = host_bin_candidates(
    Some("/dev/bin/monexus-host"),
    "/Applications/MoNexus.app/Contents/MacOS/macos_skia",
    "/usr/bin:/opt/homebrew/bin:",
    "/",
  )
  assert_eq(
    candidates,
    [
      "/dev/bin/monexus-host",
      "/Applications/MoNexus.app/Contents/MacOS/monexus-host",
      "/usr/bin/monexus-host",
      "/opt/homebrew/bin/monexus-host",
    ],
  )
}

///|
test "an empty override is ignored and PATH entries are deduplicated" {
  let candidates = host_bin_candidates(
    Some("  "),
    "/opt/build/macos_skia/macos_skia.exe",
    "/usr/bin:/usr/bin:/bin",
    "/",
  )
  assert_eq(
    candidates,
    ["/usr/bin/monexus-host", "/bin/monexus-host"],
  )
}

///|
test "a relative argv[0] is resolved against the current directory" {
  let candidates = host_bin_candidates(
    None,
    "MoNexus.app/Contents/MacOS/macos_skia",
    "",
    "/Users/me",
  )
  assert_eq(
    candidates,
    ["/Users/me/MoNexus.app/Contents/MacOS/monexus-host"],
  )
}

///|
async test "the first executable candidate is picked" {
  let found = first_executable_host_bin([
    "/definitely-missing/monexus-host",
    "/bin/sh",
    "/usr/bin/env",
  ])
  assert_eq(found, Some("/bin/sh"))
  assert_eq(first_executable_host_bin(["/definitely-missing/monexus-host"]), None)
}

///|
test "an online host is reused even when no binary is found" {
  assert_true(host_bootstrap_plan(true, None, true) is ReuseHost)
  assert_true(host_bootstrap_plan(true, Some("/bin/monexus-host"), false) is ReuseHost)
}

///|
test "a free lock with a binary starts a host" {
  assert_true(
    host_bootstrap_plan(false, Some("/bin/monexus-host"), false) is StartHost,
  )
}

///|
test "a held lock without an online host waits instead of starting a second host" {
  assert_true(
    host_bootstrap_plan(false, Some("/bin/monexus-host"), true)
      is WaitForRunningHost,
  )
}

///|
test "no binary and no online host is reported as unavailable" {
  assert_true(host_bootstrap_plan(false, None, false) is NoHostBinary)
}

///|
test "a Finder child environment gains Homebrew and POSIX PATH defaults" {
  let env = host_child_env(
    Some("/usr/bin:/opt/homebrew/bin"),
    None,
    "/tmp/monexus-state",
  )
  // Existing entries keep their order and are not repeated.
  assert_eq(
    env.get("PATH"),
    Some("/usr/bin:/opt/homebrew/bin:/usr/local/bin:/bin:/usr/sbin:/sbin"),
  )
  // Finder does not set SHELL; tmux and agent tooling still need one.
  assert_eq(env.get("SHELL"), Some("/bin/zsh"))
  assert_eq(env.get("MONEXUS_STATE_DIR"), Some("/tmp/monexus-state"))
}

///|
test "an explicit SHELL is kept and an empty PATH still gets defaults" {
  let env = host_child_env(Some(""), Some("/bin/bash"), "/tmp/state")
  assert_eq(env.get("SHELL"), Some("/bin/bash"))
  assert_eq(
    env.get("PATH"),
    Some("/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"),
  )
}

///|
test "state-directory paths match the launcher layout" {
  let paths = host_bootstrap_paths("/tmp/monexus-state")
  assert_eq(paths.host_json, "/tmp/monexus-state/host.json")
  assert_eq(paths.host_lock, "/tmp/monexus-state/host.lock")
  assert_eq(paths.host_log, "/tmp/monexus-state/logs/host.log")
  assert_eq(paths.pid_file, "/tmp/monexus-state/host.pid")
}

///|
async test "the wait loop reuses a host as soon as it answers" {
  let attempts = Ref(0)
  let online = poll_until_host_online(
    fn() -> Bool {
      attempts.val = attempts.val + 1
      attempts.val >= 3
    },
    2_000,
    1,
  )
  assert_true(online)
  assert_eq(attempts.val, 3)
}

///|
async test "the wait loop gives up without spawning anything" {
  let attempts = Ref(0)
  let online = poll_until_host_online(
    fn() -> Bool {
      attempts.val = attempts.val + 1
      false
    },
    25,
    5,
  )
  assert_false(online)
  assert_true(attempts.val > 0)
}

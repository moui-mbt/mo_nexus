///|
fn desktop_usage() -> String {
  [
    "usage: monexus-desktop [--version] [--help]",
    "",
    "Opens the MoNexus window and connects to the host described by",
    "$MONEXUS_STATE_DIR/host.json (default $HOME/.monexus). Start or reuse a",
    "host first:",
    "  monexus start            # launcher: host + desktop",
    "  monexus start --headless # no display: host only",
    "",
    "The macOS entry uses AppKit through the MoUI macOS backend; a GUI login",
    "session is required for the window (SSH-only sessions should use",
    "`monexus start --headless`).",
  ].join("\n")
}

///|
/// macOS native entry. The host-link workers run beside the MoUI window task;
/// the task group cancels them when the window closes.
async fn main {
  let args = @env.args()
  let command = if args.length() > 1 { args[1] } else { "" }
  match command {
    "--version" | "version" | "-V" => {
      println(@contracts.product_version_line("monexus-desktop"))
      return
    }
    "--help" | "-h" | "help" => {
      println(desktop_usage())
      return
    }
    _ => ()
  }
  // AppKit's loop becomes the async runtime's external loop, so the window
  // and the host-link workers share one wait: input, timers, display ticks
  // and host I/O all wake it, and no source waits for a polling quantum.
  // Must run before the first await.
  let _ = @platform_host.entry().install_external_event_loop()
  // Finder double-click has no launcher and no shell profile. Resolve the
  // state directory once, bring up the host bundled in Contents/MacOS when no
  // host is online, and keep the outcome quiet: any failure leaves the window
  // usable in its existing offline state while the host-link worker retries.
  // MONEXUS_HOST_BOOTSTRAP=0 opts out (for a host started elsewhere).
  let state_dir = @client.default_state_dir()
  let exe_arg0 = if args.length() > 0 { args[0] } else { "" }
  let _ = @app.bootstrap_host(state_dir, exe_arg0)
  // Resolve the startup appearance before building the model: a saved
  // Settings choice wins over MONEXUS_THEME, which in turn beats the dark
  // default. A missing/corrupt file is reported on the Settings page, never a
  // startup failure.
  let startup_theme = @app.startup_theme()
  let startup_language = @app.startup_language()
  // Terminal cell geometry must match the renderer's real monospace advance.
  // Configure it before building the model so the first PTY resize and paint
  // agree instead of inheriting core's narrower fallback metrics.
  @app.configure_terminal_text_system(@render_skia.skia_text_system())
  // Match the Linux entry's 1280x800 viewport so both desktop builds share the
  // same layout and screenshot baselines. The hosted quit source is shared by
  // the app (Window > Close Window, Cmd+W) and the macOS host's lifecycle exit.
  let quit_intent = @services.QuitIntentSource::new()
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program_with_preferences(
      startup_theme,
      startup_language,
      quit_intent=Some(quit_intent),
    ),
    width=1280.0,
    height=800.0,
  )
  // Install the Window menu after AppKit finishes launching; menu key
  // equivalents and runtime shortcuts reach the same Program command.
  let platform_entry = @platform_host.entry(
    options=@platform_host.MacosHostAppOptions::new(
      quit_intent=Some(quit_intent),
      on_ready=Some(
        @platform_host.application_menu_on_ready(
          @app.application_menus(),
          runtime,
        ),
      ),
    ),
  )
  let window_task : async () -> Unit = async fn() {
    @apphost.run_app("MoNexus", runtime)
    .render_all(
      @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::MacOS),
    )
    .backend(platform_entry)
    // Unused on macOS once the external event loop is installed (top of
    // main): the runtime drives AppKit directly and an idle window sleeps
    // inside it. The interval only paces the cooperative-pump fallback.
    .run_async_pump(frame_interval_ms=32)
  }
  let worker_task : async () -> Unit = async fn() {
    @app.host_link_loop(state_dir)
  }
  let machine_task : async () -> Unit = async fn() {
    @app.machine_command_loop(state_dir)
  }
  let stream_task : async () -> Unit = async fn() {
    @app.agent_stream_loop(state_dir)
  }
  let theme_task : async () -> Unit = async fn() {
    @app.theme_choice_loop()
  }
  let language_task : async () -> Unit = async fn() {
    @app.language_choice_loop()
  }
  let terminal_poll_task : async () -> Unit = async fn() {
    @app.terminal_poll_loop()
  }
  let chat_poll_task : async () -> Unit = async fn() {
    @app.chat_poll_loop()
  }
  let chat_reveal_task : async () -> Unit = async fn() {
    @app.chat_reveal_loop()
  }
  let float_notes_task : async () -> Unit = async fn() {
    @app.float_notes_loop(@app.float_config_dir())
  }
  @async.with_task_group(async fn(group) {
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      worker_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      machine_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      stream_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      theme_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      language_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      terminal_poll_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      chat_poll_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      chat_reveal_task,
    )
    group.spawn_bg(
      no_wait=true,
      allow_failure=true,
      float_notes_task,
    )
    window_task()
  })
}

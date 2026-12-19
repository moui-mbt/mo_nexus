///|
extern "c" fn host_process_pid_raw() -> Int32 = "monexus_host_process_pid"

///|
/// The running host process's OS pid. `host.status` and `host.json` report it
/// so they agree with the pid the desktop launcher writes to host.pid.
fn host_process_pid() -> Int {
  host_process_pid_raw().to_int()
}

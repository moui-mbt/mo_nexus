///|
const RECONNECT_DELAY_MS : Int = 1_500

///|
fn request_id(prefix : String) -> String {
  @contracts.new_id(prefix, @async.now())
}

///|
fn trace_link(line : String) -> Unit {
  match @env.get_env_var("MONEXUS_LINK_TRACE") {
    Some(value) if value != "" && value != "0" => println(line)
    _ => ()
  }
}

///|
fn dispatch(msg : Msg) -> Unit {
  match dispatch_cell.val {
    Some(dispatch) => dispatch(msg)
    None => ()
  }
}

///|
/// Background worker: read host.json, connect, publish host.status, subscribe
/// to events and reconnect with a fixed backoff whenever the host goes away.
/// It runs as a sibling task of the MoUI window and is cancelled on exit.
pub async fn host_link_loop(state_dir : String) -> Unit {
  for ;; {
    dispatch(LinkConnecting)
    trace_link("link connecting")
    let info = match @client.read_host_info(state_dir) {
      Ok(value) => value
      Err(message) => {
        dispatch(LinkOffline("host.json: " + message))
        trace_link("link offline host.json: " + message)
        @async.sleep(RECONNECT_DELAY_MS)
        continue
      }
    }
    let client = match @client.connect(info) {
      Ok(value) => value
      Err(message) => {
        dispatch(LinkOffline(message))
        trace_link("link offline " + message)
        @async.sleep(RECONNECT_DELAY_MS)
        continue
      }
    }
    let status = match client.call_host_status(request_id("req")) {
      Ok(value) => value
      Err(message) => {
        dispatch(LinkOffline(message))
        trace_link("link offline " + message)
        client.close()
        @async.sleep(RECONNECT_DELAY_MS)
        continue
      }
    }
    match client.subscribe(request_id("req"), None) {
      Ok(_) => ()
      Err(message) => {
        dispatch(LinkOffline(message))
        trace_link("link offline " + message)
        client.close()
        @async.sleep(RECONNECT_DELAY_MS)
        continue
      }
    }
    dispatch(
      LinkOnline({
        host_id: status.host_id,
        version: status.version,
        ws_url: info.ws_url,
        token_status: if info.token == "" {
          "missing"
        } else {
          "present (host.json, never displayed)"
        },
        state_dir: status.state_dir,
        event_seq: status.event_seq,
      }),
    )
    trace_link("link online " + info.ws_url)
    // Reconnect implies the projection may have changed while the desktop was
    // away (or the host restarted); pull the machine list once.
    enqueue_machine_command(RefreshMachines)
    enqueue_machine_command(AgentList)
    enqueue_machine_command(DecisionList(@contracts.DECISION_STATUS_PENDING))
    // The Workroom and Bot rails read Team membership from the Team Lite
    // projection. Load it on bootstrap so a fresh link does not sit on
    // "Loading Teams..." until the user navigates somewhere that reloads it.
    enqueue_machine_command(TeamList)
    // The Projects page lists every open workspace, not just the one this
    // window last selected; load it on every (re)connect.
    enqueue_machine_command(ProjectList)
    // The Chat-first shell reads its identities and threads from the P0.3
    // projections, so a reconnect refreshes both lists and the Project names
    // the filters use.
    enqueue_machine_command(BotList)
    enqueue_machine_command(ChatList("", ""))
    enqueue_machine_command(ProjectCatalog)
    enqueue_machine_command(ProjectMembershipList)
    // Tasks board and Activity replay after a reconnect; EventsLoaded dedupes
    // on seq so a stale cursor is safe. Today's rail reads the newest output
    // per Task once per connect and again after each saved version event.
    enqueue_machine_command(TaskRefresh(0L))
    enqueue_machine_command(RecentOutputs)
    enqueue_machine_command(TriggerList)
    let mut connected = true
    while connected {
      match client.wait_event() {
        Ok(event) => {
          dispatch(EventArrived(event.event_type, event.seq))
          if event.event_type == @contracts.EVENT_DECISION_REQUESTED ||
            event.event_type == @contracts.EVENT_DECISION_RESPONDED ||
            event.event_type == @contracts.EVENT_DECISION_EXPIRED {
            enqueue_machine_command(
              DecisionList(@contracts.DECISION_STATUS_PENDING),
            )
          }
          // ADR-0017 §3.6/§4.1 revocation and archive converge the Chat
          // projection, its terminal AgentSession and Project membership. A
          // Decision answer can regrant access or archive the Chat, so pull
          // both projections on answer and on membership changes instead of
          // waiting for the next navigation.
          let decision_changed = event.event_type ==
            @contracts.EVENT_DECISION_REQUESTED ||
            event.event_type == @contracts.EVENT_DECISION_RESPONDED
          let membership_changed = event.event_type ==
            @contracts.EVENT_PROJECT_MEMBER_ADDED ||
            event.event_type == @contracts.EVENT_PROJECT_MEMBER_REMOVED
          let chat_changed = event.event_type ==
            @contracts.EVENT_CHAT_ARCHIVED ||
            event.event_type == @contracts.EVENT_CHAT_CREATED ||
            event.event_type == @contracts.EVENT_CHAT_PARTICIPANT_ADDED ||
            event.event_type == @contracts.EVENT_CHAT_PARTICIPANT_REMOVED ||
            event.event_type == @contracts.EVENT_CHAT_PROJECT_CHANGED ||
            event.event_type == @contracts.EVENT_CHAT_AGENT_SELECTED ||
            event.event_type == @contracts.EVENT_CHAT_AGENT_SWITCHED ||
            event.event_type ==
              @contracts.EVENT_CHAT_AGENT_SESSION_STARTED ||
            event.event_type ==
              @contracts.EVENT_CHAT_AGENT_SESSION_UPDATED ||
            event.event_type == @contracts.EVENT_CHAT_AGENT_SESSION_ENDED
          if decision_changed || membership_changed || chat_changed {
            enqueue_machine_command(ChatList("", ""))
          }
          if decision_changed || membership_changed {
            enqueue_machine_command(ProjectMembershipList)
          }
          if event.event_type == @contracts.EVENT_TRIGGER_CREATED ||
            event.event_type == @contracts.EVENT_TRIGGER_UPDATED ||
            event.event_type == @contracts.EVENT_TRIGGER_DISABLED ||
            event.event_type == @contracts.EVENT_TRIGGER_EXPIRED ||
            event.event_type == @contracts.EVENT_TRIGGER_FIRED ||
            event.event_type == @contracts.EVENT_TRIGGER_REJECTED {
            enqueue_machine_command(TriggerList)
          }
          if event.event_type == @contracts.EVENT_ARTIFACT_CREATED {
            enqueue_machine_command(RecentOutputs)
          }
          match @contracts.machine_event_removed_id(event) {
            Some(machine_id) => dispatch(MachineRemoved(machine_id))
            None =>
              match @contracts.machine_event_record(event) {
                Some(record) => dispatch(MachineUpserted(record))
                None => ()
              }
          }
        }
        Err(message) => {
          dispatch(LinkOffline(message))
          trace_link("link offline " + message)
          connected = false
        }
      }
    }
    client.close()
    @async.sleep(RECONNECT_DELAY_MS)
  }
}

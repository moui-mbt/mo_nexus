///|
/// The Chat transcript polls `chat.messages` and `chat.read` at 100ms so ACP
/// token chunks paint as a stream. The timer issues commands directly on the
/// machine command queue instead of dispatching a `Msg` per tick, and a
/// result only dispatches when it carries new data. An idle Chat therefore
/// performs zero rebuilds instead of rebuilding the whole thread on every
/// empty poll.
let chat_poll_interval_ms : Int32 = 100

///|
let chat_poll_dispatch : Ref[((Msg) -> Unit)?] = Ref(None)

///|
let chat_poll_generation : Ref[Int32] = Ref(0)

///|
/// Wake signal for the poll loop. A mounted subscription puts one wake so an
/// idle window does not wake the main run loop at the poll interval; while a
/// subscription is mounted the loop uses the interval as a bounded wait instead.
let chat_poll_wake : @aqueue.Queue[Unit] = @aqueue.Queue(kind=DiscardOldest(1))

///|
/// Immutable snapshot of the model state the poll loop needs. It is replaced
/// wholesale after every update so the loop never observes a half-updated
/// snapshot.
priv struct ChatPollState {
  active : Bool
  chat_id : String
  cursor : String
  read_cursor : Int64
  read_session_id : String
  session_active : Bool
  settle : Bool
  request_in_flight : Bool
}

///|
let chat_poll_state : Ref[ChatPollState] = Ref({
  active: false,
  chat_id: "",
  cursor: "",
  read_cursor: 0L,
  read_session_id: "",
  session_active: false,
  settle: false,
  request_in_flight: false,
})

///|
/// Snapshot of the last `chat.read` already reflected in the model. The
/// host returns the whole current-turn snapshot, so a repeated poll with the
/// same cursor, reasoning and answer carries nothing new and must not
/// dispatch a no-op rebuild.
priv struct ChatReadSeen {
  chat_id : String
  session_id : String
  cursor : Int64
  thinking : String
  answer : String
  state : String
  end_reason : String
  pending : String
}

///|
let chat_read_seen : Ref[ChatReadSeen] = Ref({
  chat_id: "",
  session_id: "",
  cursor: 0L,
  thinking: "",
  answer: "",
  state: "",
  end_reason: "",
  pending: "",
})

///|
pub fn chat_should_poll(model : Model) -> Bool {
  (model.page == Workroom || float_agent_visible(model)) &&
  !model.composing_new_chat &&
  model.selected_chat != "" &&
  model.chat_messages_chat == model.selected_chat &&
  model.chat_get_chat == "" &&
  model.chat_messages_loaded
}

///|
fn chat_poll_settle_pending(model : Model) -> Bool {
  model.chat_scroll_settle || model.chat_prepend_settle
}

///|
/// Mirror the chat fields the poll loop uses. Called after every update, on
/// the UI thread, so the next timer tick sees the state the view was built
/// from.
pub fn chat_poll_sync(model : Model) -> Unit {
  let previous = chat_poll_state.val
  let chat_id = model.chat_messages_chat
  let session_active = chat_session_active(model.chat_session_state)
  let read_session_id = if session_active {
    selected_chat_recipient_session_id(model)
  } else {
    ""
  }
  if previous.chat_id != chat_id ||
    previous.read_session_id != read_session_id ||
    (previous.chat_id == chat_id && chat_id != "" &&
    previous.session_active != session_active) {
    chat_read_seen.val = {
      chat_id,
      session_id: read_session_id,
      cursor: 0L,
      thinking: "",
      answer: "",
      state: "",
      end_reason: "",
      pending: "",
    }
  }
  chat_poll_state.val = {
    active: chat_should_poll(model),
    chat_id,
    cursor: model.chat_messages_after,
    read_cursor: model.chat_read_cursor,
    read_session_id,
    session_active,
    settle: chat_poll_settle_pending(model),
    request_in_flight: if previous.chat_id == chat_id {
      previous.request_in_flight
    } else {
      false
    },
  }
}

///|
/// Snapshot of the out-of-band poll loop state: active, chat id, forward
/// cursor and read cursor. Exposed for the view and test harnesses that need
/// to confirm which Chat the loop is following.
pub fn chat_poll_snapshot() -> (Bool, String, String, Int64) {
  let state = chat_poll_state.val
  (state.active, state.chat_id, state.cursor, state.read_cursor)
}

///|
/// Clear the in-flight latch once a forward page (or its error) came back.
/// Older and newest pages do not own the latch, so they leave it alone.
pub fn chat_poll_request_done(chat_id : String) -> Unit {
  let state = chat_poll_state.val
  if state.chat_id == chat_id && state.request_in_flight {
    chat_poll_state.val = { ..state, request_in_flight: false }
  }
}

///|
/// True when a routine `chat.read` repeats the snapshot the model already
/// has. `text` is a cursor delta, so an empty delta plus identical cumulative
/// fields means the turn did not move.
pub fn chat_poll_read_unchanged(
  chat_id : String,
  read : @contracts.ChatReadResult,
) -> Bool {
  let seen = chat_read_seen.val
  seen.chat_id == chat_id &&
  seen.session_id == read.session_id &&
  seen.cursor == read.cursor &&
  read.text == "" &&
  seen.thinking == read.thinking &&
  seen.answer == read.answer &&
  seen.state == read.state &&
  seen.end_reason == read.end_reason &&
  seen.pending == read.pending_decision
}

///|
pub fn chat_poll_note_read(
  chat_id : String,
  read : @contracts.ChatReadResult,
) -> Unit {
  chat_read_seen.val = {
    chat_id,
    session_id: read.session_id,
    cursor: read.cursor,
    thinking: read.thinking,
    answer: read.answer,
    state: read.state,
    end_reason: read.end_reason,
    pending: read.pending_decision,
  }
}

///|
pub async fn chat_poll_loop() -> Unit {
  for ;; {
    match chat_poll_dispatch.val {
      None => chat_poll_wake.get()
      Some(_) => {
        ignore(
          @async.with_timeout_opt(
            chat_poll_interval_ms,
            async fn() { chat_poll_wake.get() },
          ),
        )
        match chat_poll_dispatch.val {
          None => continue
          Some(dispatch) => {
            let state = chat_poll_state.val
            if !state.active && !state.settle {
              continue
            }
            if state.settle {
              dispatch(ChatViewSettled)
            }
            // Re-read after the settle dispatch: its update may have cancelled
            // the request or changed the cursor.
            let current = chat_poll_state.val
            if current.active && !current.request_in_flight &&
              current.chat_id != "" {
              chat_poll_state.val = { ..current, request_in_flight: true }
              enqueue_machine_command(
                ChatMessages(current.chat_id, current.cursor, "", false, 50),
              )
              if current.session_active {
                enqueue_machine_command(
                  ChatRead(
                    current.chat_id,
                    current.read_session_id,
                    current.read_cursor,
                    true,
                  ),
                )
              }
            }
          }
        }
      }
    }
  }
}

///|
/// The typewriter reveal repaints at 50ms while the newest answer or its
/// reasoning still has characters left to show. This keeps a host that batches
/// its output visually streaming, and it stops once both are fully on screen.
let chat_reveal_interval_ms : Int32 = 50

///|
let chat_reveal_dispatch : Ref[((Msg) -> Unit)?] = Ref(None)

///|
let chat_reveal_generation : Ref[Int32] = Ref(0)

///|
/// Wake signal for the reveal loop; mounted subscriptions signal start and
/// cleanup so an idle window keeps the loop blocked instead of ticking.
let chat_reveal_wake : @aqueue.Queue[Unit] = @aqueue.Queue(
  kind=DiscardOldest(1),
)

///|
pub fn chat_should_reveal(model : Model) -> Bool {
  (model.page == Workroom || float_agent_visible(model)) &&
  !model.composing_new_chat &&
  // A prepend is being anchored to the measured content height; let reveal
  // resume once the viewport has been corrected so its growth cannot skew
  // the correction.
  !model.chat_prepend_settle &&
  (chat_reveal_incomplete(model) || chat_thinking_reveal_incomplete(model))
}

///|
pub async fn chat_reveal_loop() -> Unit {
  for ;; {
    match chat_reveal_dispatch.val {
      None => chat_reveal_wake.get()
      Some(_) => {
        ignore(
          @async.with_timeout_opt(
            chat_reveal_interval_ms,
            async fn() { chat_reveal_wake.get() },
          ),
        )
        match chat_reveal_dispatch.val {
          Some(dispatch) => dispatch(ChatRevealTick)
          None => ()
        }
      }
    }
  }
}

///|
fn chat_poll_subscription(model : Model) -> @moui.Subscription[Msg] {
  if !chat_should_poll(model) && !chat_poll_settle_pending(model) {
    return @moui.Subscription::none()
  }
  @moui.Subscription::timer(
    key="chat-cursor-poll",
    label="Poll selected Chat transcript",
    start=dispatch => {
      let generation = chat_poll_generation.val + 1
      chat_poll_generation.val = generation
      chat_poll_dispatch.val = Some(dispatch)
      ignore(chat_poll_wake.try_put(()) catch { _ => false })
      Some(fn() {
        // A stale unmount must not clear the dispatch owned by the next Chat.
        if chat_poll_generation.val == generation {
          chat_poll_dispatch.val = None
          ignore(chat_poll_wake.try_put(()) catch { _ => false })
        }
      })
    },
  )
}

///|
fn chat_reveal_subscription(model : Model) -> @moui.Subscription[Msg] {
  if !chat_should_reveal(model) {
    return @moui.Subscription::none()
  }
  @moui.Subscription::timer(
    key="chat-reveal",
    label="Reveal the streaming Chat answer",
    start=dispatch => {
      let generation = chat_reveal_generation.val + 1
      chat_reveal_generation.val = generation
      chat_reveal_dispatch.val = Some(dispatch)
      ignore(chat_reveal_wake.try_put(()) catch { _ => false })
      Some(fn() {
        // A stale unmount must not clear the dispatch owned by the next Chat.
        if chat_reveal_generation.val == generation {
          chat_reveal_dispatch.val = None
          ignore(chat_reveal_wake.try_put(()) catch { _ => false })
        }
      })
    },
  )
}

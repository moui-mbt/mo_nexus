///|
/// Length-prefixed JSON-RPC frames over a pinned TLS stream.
///
/// A1 deviation from ADR-0012's WSS wording: `moonbitlang/async@0.22.7` has
/// no TLS-capable HTTP server, so the WebSocket server cannot be used behind
/// TLS. The transport runs the existing `@contracts` JSON-RPC envelope over
/// the raw TLS stream with a 4-byte big-endian length prefix:
///
/// ```text
/// 4 bytes big-endian N (1..65536), then N bytes of UTF-8 JSON
/// ```
///
/// Every helper takes `@tls.Tls`; there is no plaintext variant and no
/// fallback path. Exceeding the bound, an empty frame, invalid JSON or a
/// non-object top level is a protocol failure and the caller closes the
/// connection.

///|
pub suberror FrameError {
  FrameTooLarge(Int)
  FrameEmpty
  FrameNotObject
  FrameMalformed(String)
}

///|
fn u32_be_to_int(header : Bytes) -> Int {
  header[0].to_int() * 16_777_216 +
  header[1].to_int() * 65_536 +
  header[2].to_int() * 256 +
  header[3].to_int()
}

///|
fn int_to_u32_be(value : Int) -> Bytes {
  Bytes::makei(4, index => ((value >> ((3 - index) * 8)) & 0xff).to_byte())
}

///|
pub async fn write_frame(tls : @tls.Tls, value : @json.Json) -> Unit raise {
  let body = @utf8.encode(value.stringify())
  let size = body.length()
  if size == 0 {
    raise FrameEmpty
  }
  if size > MAX_FRAME_BYTES {
    raise FrameTooLarge(size)
  }
  tls.write(int_to_u32_be(size).exact_view())
  tls.write(body.exact_view())
}

///|
pub async fn read_frame(tls : @tls.Tls) -> @json.Json raise {
  let header = tls.read_exactly(MAX_FRAME_HEADER_BYTES)
  let size = u32_be_to_int(header)
  if size == 0 {
    raise FrameEmpty
  }
  if size > MAX_FRAME_BYTES {
    raise FrameTooLarge(size)
  }
  let body = tls.read_exactly(size)
  let text = @utf8.decode(body.exact_view()) catch {
    _ => raise FrameMalformed("frame is not valid UTF-8")
  }
  let value = @json.parse(
    text,
    reject_duplicate_keys=true,
  ) catch {
    _ => raise FrameMalformed("frame is not valid JSON")
  }
  match value {
    @json.Json::Object(_) => value
    _ => raise FrameNotObject
  }
}

///|
/// Encode one frame to bytes without writing it. Bounded by the same 64 KiB
/// cap; used by tests and by callers that need the exact wire bytes.
#warnings("-result_error_return")
pub fn encode_frame(value : @json.Json) -> Result[Bytes, FrameError] {
  match value {
    @json.Json::Object(_) => ()
    _ => return Err(FrameNotObject)
  }
  let body = @utf8.encode(value.stringify())
  if body.length() == 0 {
    return Err(FrameEmpty)
  }
  if body.length() > MAX_FRAME_BYTES {
    return Err(FrameTooLarge(body.length()))
  }
  let size = body.length()
  let out = Bytes::makei(MAX_FRAME_HEADER_BYTES + size, index => {
    if index < MAX_FRAME_HEADER_BYTES {
      ((size >> ((3 - index) * 8)) & 0xff).to_byte()
    } else {
      body[index - MAX_FRAME_HEADER_BYTES]
    }
  })
  Ok(out)
}

///|
/// One in-flight frame read, delivered by a dedicated reader task. `Frame` is
/// a complete frame; `Failed` is a terminal read error (EOF, malformed frame,
/// closed stream). A reader that has stopped is never restarted: the loop
/// that owns the `FrameReader` ends the session and reconnects.
pub(all) enum FrameRead {
  Frame(@json.Json)
  Failed(String)
}

///|
/// A dedicated TLS frame reader that keeps `stream.read()` parked in exactly
/// one task and never cancels it.
///
/// Both connection loops (primary `handle_connection`, node `NodeSession::serve`)
/// used to wrap `stream.read()` in `with_timeout_opt` for their poll bound.
/// Cancelling `read_frame` mid-frame abandons the local `read_exactly`
/// progress while the TLS transport keeps the bytes it already decrypted in
/// its internal buffer: the next read then resumes inside the partial frame
/// and parses a corrupt stream, so the loop sees a protocol error and tears
/// the connection down. The node reconnects, the primary replaces the old
/// channel, and any primary→node request in flight on the old channel fails
/// with `ChannelClosed`.
///
/// Instead, one reader task owns the stream for reading and pushes whole
/// frames (or one terminal failure) into a bounded queue. The loop polls the
/// queue with `try_get` (`FrameReader::next`), so neither the TLS object nor
/// a parked queue reader is ever cancelled. Writes stay with the loop's own
/// writer, so a frame is never read and written from the same task.
///|
/// Terminal error raised on a `FrameReader` queue that has been stopped, so a
/// parked `put` wakes instead of hanging on a dead reader.
pub suberror FrameReadStopped {
  FrameReadStopped
}

pub struct FrameReader {
  queue : @aqueue.Queue[FrameRead]
  stop : Ref[Bool]
  stream : TlsStream
  task : @async.Task[Unit]
}

const FRAME_QUEUE_DEPTH : Int32 = 4

///|
/// Start the reader task in `group`. The task parks on `stream.read()` until
/// it delivers a frame, fails, or the loop calls `stop()`; it never returns
/// while the stream is still open. `group` must outlive the loop (the reader
/// is spawned with the default `no_wait=false`, so the group waits for it),
/// and `stop()` must be called before the stream is closed from the loop's
/// task, so the reader is never left parked on a freed TLS object.
pub fn[X] FrameReader::start(
  group : @async.TaskGroup[X],
  stream : TlsStream,
) -> FrameReader {
  let queue = @aqueue.Queue(kind=@aqueue.Blocking(FRAME_QUEUE_DEPTH))
  let stop = Ref(false)
  let task = group.spawn(async fn() {
    while !stop.val {
      let frame = stream.read() catch {
        error => {
          queue.put(FrameRead::Failed(safe_error(error))) catch {
            _ => ()
          }
          break
        }
      }
      // A full queue is fine: the reader parks here and the loop drains. A
      // stopped loop closes the queue, which fails the put.
      queue.put(FrameRead::Frame(frame)) catch {
        _ => break
      }
    }
  }, allow_failure=true)
  { queue, stop, stream, task }
}

///|
/// Take the next frame within `timeout_ms`, or `None` when the bound elapses
/// with no frame. A stopped reader yields `None` rather than raising, so a
/// loop that is exiting can poll it safely.
///
/// Polls with `try_get` and a short sleep instead of `with_timeout_opt(
/// queue.get())`. Cancelling a parked `queue.get()` races `try_put`'s
/// point-to-point delivery: `try_put` pops the reader, assigns `reader.value`
/// and wakes it, but if the `get` has already returned `Cancelled` from
/// `suspend_check_cancel`, it removes the reader and raises cancellation
/// without ever observing the assigned value — the frame is delivered to
/// nobody and lost. A `try_get` poll never parks a reader, so a queued frame
/// is always taken on the next poll and never dropped. The sleep keeps the
/// poll from spinning; the reader task stays free to read the next frame.
pub async fn FrameReader::next(
  self : FrameReader,
  timeout_ms : Int64,
) -> FrameRead? {
  let deadline = @async.now() + timeout_ms
  while true {
    if self.stop.val {
      return None
    }
    let value = self.queue.try_get() catch {
      FrameReadStopped => None
      error => raise error
    }
    match value {
      Some(frame) => return Some(frame)
      None => ()
    }
    if @async.now() >= deadline {
      return None
    }
    @async.sleep(2)
  } nobreak {
    None
  }
}

///|
/// End the reader. Cancel the task first: `IoHandle::close` only detaches the
/// fd from the event loop and does not wake a coroutine parked in `wait_read`,
/// so closing the stream alone leaves the reader suspended forever and the
/// enclosing task group never joins. `Task::cancel` wakes that suspension
/// through `suspend_check_cancel`, which raises cancellation in the read and
/// lets the task exit. Closing the queue then wakes a parked `put`/`get`, and
/// closing the stream releases the fd. Idempotent.
pub fn FrameReader::stop(self : FrameReader) -> Unit {
  if self.stop.val {
    return
  }
  self.stop.val = true
  self.task.cancel()
  self.queue.close(error=FrameReadStopped)
  self.stream.close()
}

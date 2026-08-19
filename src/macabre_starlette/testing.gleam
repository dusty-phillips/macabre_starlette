//// Development helpers for exercising a Starlette app in a test suite.
////
//// Real servers are hosted with `macabre_starlette.run`; this module drives an
//// app through Starlette's TestClient so tests can make requests and check
//// responses without opening a port. Requires the `httpx` Python package.

import gleam/dynamic.{type Dynamic}
import gleam/option.{type Option}
import macabre_asyncio/promise.{type Promise}
import macabre_starlette/starlette.{type App}

/// Send a request to the app and return `#(status, body, headers)`. Pass
/// `None` as the body to send a body-less request, or `Some(string)` to send a
/// request with that body. Redirects are followed automatically by default.
///
pub fn simulate(
  app: App,
  method: String,
  path: String,
  body: Option(String),
) -> #(Int, String, List(#(String, String))) {
  simulate_with_options(app, method, path, body, [], True)
}

/// Like `simulate`, but with control over the request `headers` sent and
/// whether redirects are followed.
///
@external(python, "macabre_starlette.starlette_bindings", "simulate")
pub fn simulate_with_options(
  app: App,
  method: String,
  path: String,
  body: Option(String),
  headers: List(#(String, String)),
  follow_redirects: Bool,
) -> #(Int, String, List(#(String, String)))

/// A pull function for `starlette.streaming_response` that yields the given
/// chunks in order, then finishes. For exercising streaming responses in a
/// test suite.
///
@external(python, "macabre_starlette.starlette_bindings", "stream_chunks")
pub fn stream_chunks(
  chunks: List(BitArray),
) -> fn() -> Promise(Option(BitArray))

/// Write `contents` to the file at `path`. For setting up file fixtures used
/// with `starlette.file_response`.
///
@external(python, "macabre_starlette.starlette_bindings", "write_file")
pub fn write_file(path: String, contents: String) -> Nil

/// The number of times the shared background-task hook has run since the last
/// `reset_background_runs`. For asserting that a background task ran.
///
@external(python, "macabre_starlette.starlette_bindings", "background_runs")
pub fn background_runs() -> Int

/// Reset the shared background-task counter.
///
@external(python, "macabre_starlette.starlette_bindings", "reset_background_runs")
pub fn reset_background_runs() -> Nil

/// Record that a background task ran. Hand this function to
/// `starlette.response_with_background` to observe task execution.
///
@external(python, "macabre_starlette.starlette_bindings", "run_background")
pub fn run_background() -> Nil

pub opaque type WsSession

/// Open a WebSocket connection to the app at `path` and run `script` against
/// it. The connection is closed when the script returns.
///
@external(python, "macabre_starlette.starlette_bindings", "simulate_websocket")
pub fn simulate_websocket(app: App, path: String, script: fn(WsSession) -> Nil) -> Nil

/// Send a text message over the test WebSocket session.
///
@external(python, "macabre_starlette.starlette_bindings", "ws_session_send_text")
pub fn ws_session_send_text(session: WsSession, text: String) -> Nil

/// Receive the next text message from the test WebSocket session, blocking
/// until one arrives.
///
@external(python, "macabre_starlette.starlette_bindings", "ws_session_receive_text")
pub fn ws_session_receive_text(session: WsSession) -> String

/// Receive the next message as JSON, blocking until one arrives.
///
@external(python, "macabre_starlette.starlette_bindings", "ws_session_receive_json")
pub fn ws_session_receive_json(session: WsSession) -> Dynamic

/// Receive the next text message, or `"closed:<code>"` if the server closes
/// the connection first. For asserting close-code propagation.
///
@external(
  python,
  "macabre_starlette.starlette_bindings",
  "ws_session_receive_text_or_code",
)
pub fn ws_session_receive_text_or_code(session: WsSession) -> String

/// Close the test WebSocket session.
///
@external(python, "macabre_starlette.starlette_bindings", "ws_session_close")
pub fn ws_session_close(session: WsSession) -> Nil
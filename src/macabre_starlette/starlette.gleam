//// Structured bindings to the Starlette Python web framework.
////
//// Starlette apps are built from routes that map a path and HTTP methods to a
//// handler. A handler receives a `Request` and returns a `Response`, wrapped in
//// a promise so that compiled Gleam code (which has no `async`/`await`) runs
//// inside Starlette's async event loop unchanged.
////
//// `app` functions are the imperative (and inherently Python) side of the
//// framework; everything else is pure. Reading a request body is asynchronous,
//// so the body accessors return promises. Responses are built with the
//// `response_*` functions.
////
//// A real server is started with `run` (which needs `uvicorn` installed). The
//// `macabre_starlette/testing` module provides `simulate`, a TestClient-based
//// helper for exercising an app in a test suite.

import gleam/dynamic.{type Dynamic}
import gleam/option.{type Option}
import macabre_asyncio/promise.{type Promise}

pub opaque type App

pub opaque type Request

pub opaque type Response

pub opaque type WebSocket

pub type Handler =
  fn(Request) -> Promise(Response)

/// A handler for a WebSocket route: a conversation driven by the
/// `websocket_*` functions.
///
pub type WebSocketHandler =
  fn(WebSocket) -> Promise(Nil)

/// A middleware is a function that wraps a handler. It may inspect the
/// request, short-circuit by returning its own response without calling the
/// inner handler, or post-process the response the inner handler returns.
///
pub type Middleware =
  fn(Handler) -> Handler

/// Lift a synchronous handler into the async handler shape.
/// A panic or raise inside the handler becomes a 500 response.
///
pub fn handler(f: fn(Request) -> Response) -> Handler {
  fn(request) { promise.resolve(f(request)) }
}

/// Create an empty app.
///
@external(python, "macabre_starlette.starlette_bindings", "new")
pub fn new() -> App

/// Wrap the app in a middleware. Middleware runs before the app's routes for
/// every HTTP request. Middleware added last is outermost (runs first).
/// Adding middleware affects routes added before and after it.
///
@external(python, "macabre_starlette.starlette_bindings", "add_middleware")
pub fn add_middleware(app: App, middleware: Middleware) -> App

/// Add a route to the app. `methods` is the list of uppercase HTTP methods the
/// route accepts (e.g. `["GET"]` or `["GET", "POST"]`). The route handler
/// receives the request and returns a response wrapped in a promise.
/// Returns the app, so routes can be chained.
///
@external(python, "macabre_starlette.starlette_bindings", "add_route")
pub fn add_route(
  app: App,
  path: String,
  methods: List(String),
  block: Handler,
) -> App

/// Register a handler for an HTTP status code. Handlers are invoked when
/// Starlette raises an `HTTPException` with that status code, which happens
/// for 404 when no route matches and 405 when a route rejects the request's
/// method. The handler receives the request and the exception value.
///
@external(python, "macabre_starlette.starlette_bindings", "add_exception_handler")
pub fn add_exception_handler(
  app: App,
  status_code: Int,
  handler: fn(Request, Dynamic) -> Promise(Response),
) -> App

/// Add a WebSocket route to the app. The handler is invoked when the client
/// connects; it typically calls `websocket_accept` first, then exchanges
/// messages with `websocket_receive` and `websocket_send_*`, and finishes
/// with `websocket_close` or when the connection drops.
///
@external(python, "macabre_starlette.starlette_bindings", "add_websocket_route")
pub fn add_websocket_route(app: App, path: String, block: WebSocketHandler) -> App

/// Serve the files in `directory` under the URL path `path`.
///
@external(python, "macabre_starlette.starlette_bindings", "add_static_files")
pub fn add_static_files(app: App, path: String, directory: String) -> App

/// Run the app with uvicorn on `127.0.0.1:port`. Blocks until the server stops.
/// Requires the `uvicorn` Python package to be installed.
///
@external(python, "macabre_starlette.starlette_bindings", "run")
pub fn run(app: App, port: Int) -> Nil

/// The HTTP method of the request.
///
@external(python, "macabre_starlette.starlette_bindings", "request_method")
pub fn request_method(request: Request) -> String

/// Set the HTTP method of the request. Used by `method_override` and
/// `handle_head` middleware to mutate the method in-place (Starlette stores
/// it in `scope["method"]`).
///
@external(python, "macabre_starlette.starlette_bindings", "request_set_method")
pub fn request_set_method(request: Request, method: String) -> Request

/// The URL path of the request.
///
@external(python, "macabre_starlette.starlette_bindings", "request_path")
pub fn request_path(request: Request) -> String

/// The query parameters of the request, in request order.
///
@external(python, "macabre_starlette.starlette_bindings", "request_query_params")
pub fn request_query_params(request: Request) -> List(#(String, String))

/// The headers of the request, in request order.
///
@external(python, "macabre_starlette.starlette_bindings", "request_headers")
pub fn request_headers(request: Request) -> List(#(String, String))

/// The parameters captured from the route path, e.g. for the route
/// `"/users/{user_id}"` a request to `/users/42` yields `[#("user_id", "42")]`.
///
@external(python, "macabre_starlette.starlette_bindings", "request_path_params")
pub fn request_path_params(request: Request) -> List(#(String, String))

/// The connection the request was made from, as `#(host, port)`.
///
@external(python, "macabre_starlette.starlette_bindings", "request_client")
pub fn request_client(request: Request) -> Option(#(String, Int))

/// The full URL of the request, including scheme and host.
///
@external(python, "macabre_starlette.starlette_bindings", "request_url")
pub fn request_url(request: Request) -> String

/// The cookies sent with the request.
///
@external(python, "macabre_starlette.starlette_bindings", "request_cookies")
pub fn request_cookies(request: Request) -> List(#(String, String))

/// Values stored in the request's state object by middleware or earlier
/// handlers. Values are arbitrary Python objects carried as `Dynamic`.
///
@external(python, "macabre_starlette.starlette_bindings", "request_state")
pub fn request_state(request: Request) -> List(#(String, Dynamic))

/// The body of the request parsed as `application/x-www-form-urlencoded` or
/// `multipart/form-data`. The promise resolves to an object mapping field
/// names to their first value. File uploads are not included.
///
@external(python, "macabre_starlette.starlette_bindings", "request_form")
pub fn request_form(request: Request) -> Promise(Dynamic)

/// The raw body of the request, read asynchronously.
///
@external(python, "macabre_starlette.starlette_bindings", "request_body_bytes")
pub fn request_body_bytes(request: Request) -> Promise(BitArray)

/// The body of the request read as UTF-8 text.
///
@external(python, "macabre_starlette.starlette_bindings", "request_body_text")
pub fn request_body_text(request: Request) -> Promise(String)

/// The body of the request parsed as JSON. A body that is not valid JSON
/// rejects the promise.
///
@external(python, "macabre_starlette.starlette_bindings", "request_body_json")
pub fn request_body_json(request: Request) -> Promise(Dynamic)

/// A plain text response.
///
@external(python, "macabre_starlette.starlette_bindings", "response_text")
pub fn response_text(body: String, status: Int) -> Response

/// An HTML response.
///
@external(python, "macabre_starlette.starlette_bindings", "response_html")
pub fn response_html(body: String, status: Int) -> Response

/// A JSON response. The value can be built with the `gleam/dynamic` constructors
/// such as `dynamic.int`, `dynamic.list`, and `dynamic.properties`.
///
@external(python, "macabre_starlette.starlette_bindings", "response_json")
pub fn response_json(value: Dynamic, status: Int) -> Response

/// A redirect response. Status should be 301, 302, 303, 307 or 308.
///
@external(python, "macabre_starlette.starlette_bindings", "response_redirect")
pub fn response_redirect(location: String, status: Int) -> Response

/// Return the response with the given headers set. Headers already present on
/// the response with the same name are replaced.
///
@external(python, "macabre_starlette.starlette_bindings", "response_with_headers")
pub fn response_with_headers(
  response: Response,
  headers: List(#(String, String)),
) -> Response

/// Return the response with cookies set on it.
///
@external(python, "macabre_starlette.starlette_bindings", "response_with_cookies")
pub fn response_with_cookies(
  response: Response,
  cookies: List(#(String, String)),
) -> Response

/// A streaming response whose content is produced by repeatedly calling
/// `pull`. Each call returns a promise resolving to the next chunk, or `None`
/// when the stream is finished.
///
@external(python, "macabre_starlette.starlette_bindings", "streaming_response")
pub fn streaming_response(
  pull: fn() -> Promise(Option(BitArray)),
  status: Int,
) -> Response

/// A response that serves the contents of the file at `path`. The media type
/// is guessed from the file extension.
///
@external(python, "macabre_starlette.starlette_bindings", "file_response")
pub fn file_response(path: String, status: Int) -> Response

/// Return the response with a task scheduled to run after the response has
/// been sent.
///
@external(python, "macabre_starlette.starlette_bindings", "response_with_background")
pub fn response_with_background(response: Response, task: fn() -> Nil) -> Response

/// Accept the WebSocket connection, completing the client's handshake.
///
@external(python, "macabre_starlette.starlette_bindings", "websocket_accept")
pub fn websocket_accept(websocket: WebSocket) -> Promise(Nil)

/// Wait for the next message from the client. Resolves to `#(tag, value)`
/// where `tag` is `"text"`, `"bytes"`, or `"closed"`. For `"text"` and
/// `"bytes"` the value is the payload; for `"closed"` it is the close code.
///
@external(python, "macabre_starlette.starlette_bindings", "websocket_receive")
pub fn websocket_receive(websocket: WebSocket) -> Promise(#(String, Dynamic))

/// Send a text message to the client.
///
@external(python, "macabre_starlette.starlette_bindings", "websocket_send_text")
pub fn websocket_send_text(websocket: WebSocket, text: String) -> Promise(Nil)

/// Send a JSON message to the client. The value can be built with the
/// `gleam/dynamic` constructors such as `dynamic.int`, `dynamic.list`, and
/// `dynamic.properties`.
///
@external(python, "macabre_starlette.starlette_bindings", "websocket_send_json")
pub fn websocket_send_json(websocket: WebSocket, value: Dynamic) -> Promise(Nil)

/// Close the connection with a WebSocket close code.
///
@external(python, "macabre_starlette.starlette_bindings", "websocket_close")
pub fn websocket_close(websocket: WebSocket, code: Int) -> Promise(Nil)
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
import macabre_asyncio/promise.{type Promise}

pub opaque type App

pub opaque type Request

pub opaque type Response

pub type Handler =
  fn(Request) -> Promise(Response)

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
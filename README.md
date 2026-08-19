# macabre_starlette

Structured bindings to the [Starlette](https://www.starlette.io) Python web
framework, for Gleam code compiled to Python with
[macabre](https://github.com/dusty-phillips/macabre).

Starlette apps are built from routes that map a path and HTTP methods to a
handler. Handlers receive a `Request` and return a `Response` wrapped in a
[`macabre_asyncio`](https://github.com/dusty-phillips/macabre_asyncio) promise,
so compiled Gleam code (which has no `async`/`await`) runs unchanged inside
Starlette's async event loop: the binding layer awaits the promise.

## Usage

Add it as a dependency:

```toml
[dependencies]
macabre_starlette = { git = "git@github.com:dusty-phillips/macabre_starlette.git", ref = "main" }
```

```gleam
import gleam/dynamic
import macabre_starlette/starlette

pub fn main() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("Hello, world!", 200)
    }))
    |> starlette.add_route("/user/{name}", ["GET"], starlette.handler(fn(request) {
      let params = starlette.request_path_params(request)
      let assert Ok(name) = list.find(params, fn(pair) { pair.0 == "name" })
      starlette.response_json(dynamic.string(name.1), 200)
    }))
  starlette.run(app, 8000)
}
```

Handlers that read the request body are themselves async, and compose with the
promise combinators:

```gleam
use text <- promise.await(starlette.request_body_text(request))
promise.resolve(starlette.response_text("you said: " <> text, 200))
```

The host needs `starlette` installed (and `uvicorn` for `run`). Real servers
start with `run`; for tests, `macabre_starlette/testing`'s `simulate` drives an
app through Starlette's TestClient (needs `httpx`). Reading request forms needs
the `python-multipart` package installed.

## API

- `new`, `add_route`, `add_static_files`, `run` — app construction and hosting
- `add_middleware` — wrap the app in a Wisp-style middleware (`Middleware = fn(Handler) -> Handler`); middleware added last runs first
- `add_exception_handler` — custom responses for HTTP status codes (404, 405,
  ...)
- `handler` — lift a synchronous handler into the async handler shape
- `request_method`, `request_path`, `request_url`, `request_client`,
  `request_query_params`, `request_headers`, `request_path_params`,
  `request_cookies`, `request_state` — request metadata
- `request_body_bytes`, `request_body_text`, `request_body_json`,
  `request_form` — read the body/form asynchronously, as `Promise`
- `response_text`, `response_html`, `response_json`, `response_redirect`,
  `response_with_headers`, `response_with_cookies` — build responses
- `streaming_response` — stream content with a pull function
  (`fn() -> Promise(Option(BitArray))`), `file_response` — serve a file,
  `response_with_background` — run a task after the response is sent
- `add_websocket_route` — WebSocket routes with `websocket_accept`,
  `websocket_receive` (`#(tag, value)` for `"text"`/`"bytes"`/`"closed"`),
  `websocket_send_text`, `websocket_send_json`, `websocket_close`
- `macabre_starlette/testing`'s `simulate` — TestClient-based test helper,
  plus `simulate_with_options` for sending request headers and controlling
  redirect-following, and `simulate_websocket` for WebSocket routes

## Error model

A handler that raises or panics (or returns a promise that rejects) becomes a
500 response. Route methods are enforced by Starlette (a `["GET"]` route
rejects other methods with 405). JSON decoding failures reject the body
promise. Registering a handler with `add_exception_handler` replaces the
response used for a status code, e.g. a JSON 404.

Middleware is a pure Gleam function of type `Middleware = fn(Handler) -> Handler`
that wraps a handler. It can inspect the request (via the `request_*`
accessors), short-circuit by returning its own response without calling the
inner handler, or post-process the inner response. Middleware added last is
outermost (runs first), matching Starlette's ordering.

## Testing

The bindings cannot be type-checked by the stock `gleam` compiler (it does not
recognise the `python` external target). Run the test suite with macabre using
a Python environment that has `starlette` and `httpx` installed:

```sh
../macabre/macabre . test
```

or just syntax-check the Python FFI:

```sh
./test.sh
```

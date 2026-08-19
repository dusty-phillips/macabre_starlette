//// Development helpers for exercising a Starlette app in a test suite.
////
//// Real servers are hosted with `macabre_starlette.run`; this module drives an
//// app through Starlette's TestClient so tests can make requests and check
//// responses without opening a port. Requires the `httpx` Python package.

import gleam/option.{type Option}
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
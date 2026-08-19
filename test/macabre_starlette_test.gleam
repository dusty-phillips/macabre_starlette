import gleam/dict
import gleam/dynamic
import gleam/dynamic/decode
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleeunit
import macabre_asyncio/promise
import macabre_starlette/starlette
import macabre_starlette/testing

pub fn main() {
  gleeunit.main()
}

pub fn hello_world_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("Hello, world!", 200)
    }))
  let assert #(200, "Hello, world!", _) =
    testing.simulate(app, "GET", "/", None)
}

pub fn status_code_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/gone", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("gone", 404)
    }))
  let assert #(404, "gone", _) =
    testing.simulate(app, "GET", "/gone", None)
}

pub fn method_and_path_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/info", ["GET"], starlette.handler(fn(request) {
      let method = starlette.request_method(request)
      let path = starlette.request_path(request)
      starlette.response_text(method <> " " <> path, 200)
    }))
  let assert #(200, "GET /info", _) =
    testing.simulate(app, "GET", "/info", None)
}

pub fn query_params_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/search", ["GET"], starlette.handler(fn(request) {
      let query = starlette.request_query_params(request)
      let text =
        query
        |> list.map(fn(pair) { pair.0 <> "=" <> pair.1 })
        |> string.join(",")
      starlette.response_text(text, 200)
    }))
  let assert #(200, "q=gleam,lang=en", _) =
    testing.simulate(app, "GET", "/search?q=gleam&lang=en", None)
}

pub fn path_params_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/users/{user_id}", ["GET"], starlette.handler(fn(
      request,
    ) {
      let params = starlette.request_path_params(request)
      let assert Ok(user_id) = list.find(params, fn(pair) { pair.0 == "user_id" })
      starlette.response_text(user_id.1, 200)
    }))
  let assert #(200, "42", _) = testing.simulate(app, "GET", "/users/42", None)
}

pub fn method_not_allowed_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("ok", 200)
    }))
  let assert #(405, _, _) = testing.simulate(app, "POST", "/", None)
}

pub fn json_response_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_json(
        dynamic.properties([
          #(dynamic.string("name"), dynamic.string("dusty")),
          #(dynamic.string("age"), dynamic.int(42)),
        ]),
        200,
      )
    }))
  let assert #(200, body, _) = testing.simulate(app, "GET", "/", None)
  let assert True = string.contains(body, "dusty")
  let assert True = string.contains(body, "42")
}

pub fn html_response_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_html("<h1>hi</h1>", 200)
    }))
  let assert #(200, "<h1>hi</h1>", _) =
    testing.simulate(app, "GET", "/", None)
}

pub fn redirect_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/old", ["GET"], starlette.handler(fn(_) {
      starlette.response_redirect("/new", 302)
    }))
    |> starlette.add_route("/new", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("landed", 200)
    }))
  let assert #(200, "landed", _) = testing.simulate(app, "GET", "/old", None)
}

pub fn body_text_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/echo", ["POST"], fn(request) {
      starlette.request_body_text(request)
      |> promise.map(fn(text) { starlette.response_text(text, 200) })
    })
  let assert #(200, "hello", _) =
    testing.simulate(app, "POST", "/echo", Some("hello"))
}

pub fn body_json_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/num", ["POST"], fn(request) {
      starlette.request_body_json(request)
      |> promise.map(fn(value) {
        case decode.run(value, decode.int) {
          Ok(n) -> starlette.response_text(int.to_string(n), 200)
          Error(_) -> starlette.response_text("nope", 400)
        }
      })
    })
  let assert #(200, "5", _) = testing.simulate(app, "POST", "/num", Some("5"))
}

pub fn chained_handler_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/chain", ["POST"], fn(request) {
      use text <- promise.await(starlette.request_body_text(request))
      promise.resolve(starlette.response_text("got " <> text, 200))
    })
  let assert #(200, "got hi", _) =
    testing.simulate(app, "POST", "/chain", Some("hi"))
}

fn boom(_: starlette.Request) -> starlette.Response {
  panic
}

pub fn panic_becomes_500_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/boom", ["GET"], starlette.handler(boom))
  let assert #(500, "Internal Server Error", _) =
    testing.simulate(app, "GET", "/boom", None)
}

pub fn request_url_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/where", ["GET"], starlette.handler(fn(request) {
      starlette.response_text(starlette.request_url(request), 200)
    }))
  let assert #(200, "http://testserver/where", _) =
    testing.simulate(app, "GET", "/where", None)
}

pub fn request_client_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/client", ["GET"], starlette.handler(fn(request) {
      case starlette.request_client(request) {
        Some(#(host, port)) ->
          starlette.response_text(host <> ":" <> int.to_string(port), 200)
        None -> starlette.response_text("no client", 200)
      }
    }))
  let assert #(200, "testclient:50000", _) =
    testing.simulate(app, "GET", "/client", None)
}

pub fn request_state_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/state", ["GET"], starlette.handler(fn(request) {
      let size = list.length(starlette.request_state(request))
      starlette.response_text(int.to_string(size), 200)
    }))
  let assert #(200, "0", _) = testing.simulate(app, "GET", "/state", None)
}

pub fn request_cookies_test() {
  let check =
    starlette.handler(fn(request) {
      case
        list.find(starlette.request_cookies(request), fn(pair) { pair.0 == "theme" })
      {
        Ok(#(_, value)) -> starlette.response_text(value, 200)
        Error(_) -> starlette.response_text("no cookie", 200)
      }
    })
  let app = starlette.new() |> starlette.add_route("/c", ["GET"], check)
  let assert #(200, "dark", _) =
    testing.simulate_with_options(
      app,
      "GET",
      "/c",
      None,
      [#("cookie", "session=abc123; theme=dark")],
      True,
    )
}

pub fn request_headers_test() {
  let check =
    starlette.handler(fn(request) {
      let lines =
        starlette.request_headers(request)
        |> list.map(fn(pair) { pair.0 <> "=" <> pair.1 })
        |> string.join(",")
      starlette.response_text(lines, 200)
    })
  let app = starlette.new() |> starlette.add_route("/h", ["GET"], check)
  let assert #(200, body, _) =
    testing.simulate_with_options(
      app,
      "GET",
      "/h",
      None,
      [#("x-probe", "routed")],
      True,
    )
  let assert True = string.contains(body, "x-probe=routed")
}

pub fn request_form_test() {
  let check =
    fn(request) {
      use form <- promise.await(starlette.request_form(request))
      let text =
        case decode.run(form, decode.dict(decode.string, decode.string)) {
          Ok(fields) ->
            case dict.get(fields, "a") {
              Ok(value) -> value
              Error(_) -> "missing"
            }
          _ -> "decode-failed"
        }
      promise.resolve(starlette.response_text(text, 200))
    }
  let app = starlette.new() |> starlette.add_route("/form", ["POST"], check)
  let assert #(200, "1", _) =
    testing.simulate_with_options(
      app,
      "POST",
      "/form",
      Some("a=1&b=2"),
      [#("content-type", "application/x-www-form-urlencoded")],
      True,
    )
}

pub fn response_with_headers_test() {
  let check =
    fn(_: starlette.Request) {
      starlette.response_text("ok", 200)
      |> starlette.response_with_headers([#("x-powered-by", "gleam")])
    }
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(check))
  let assert #(200, _, headers) = testing.simulate(app, "GET", "/", None)
  let assert Ok(#("x-powered-by", "gleam")) =
    list.find(headers, fn(pair) { pair.0 == "x-powered-by" })
}

pub fn response_with_cookies_test() {
  let check =
    fn(_: starlette.Request) {
      starlette.response_text("ok", 200)
      |> starlette.response_with_cookies([#("flavor", "choco")])
    }
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(check))
  let assert #(200, _, headers) = testing.simulate(app, "GET", "/", None)
  let assert Ok(#("set-cookie", cookie)) =
    list.find(headers, fn(pair) { pair.0 == "set-cookie" })
  let assert True = string.starts_with(cookie, "flavor=choco")
}

pub fn exception_handler_404_test() {
  let app =
    starlette.new()
    |> starlette.add_exception_handler(404, fn(_, _) {
      promise.resolve(
        starlette.response_json(
          dynamic.properties([#(dynamic.string("detail"), dynamic.string("nope"))]),
          404,
        ),
      )
    })
    |> starlette.add_route("/ok", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("fine", 200)
    }))
  let assert #(404, body, _) = testing.simulate(app, "GET", "/missing", None)
  let assert True = string.contains(body, "nope")
}

pub fn disable_follow_redirects_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/old", ["GET"], starlette.handler(fn(_) {
      starlette.response_redirect("/new", 302)
    }))
    |> starlette.add_route("/new", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("landed", 200)
    }))
  let assert #(302, _, _) =
    testing.simulate_with_options(app, "GET", "/old", None, [], False)
  let assert #(200, "landed", _) =
    testing.simulate_with_options(app, "GET", "/old", None, [], True)
}

fn add_header_middleware(name: String, value: String) -> starlette.Middleware {
  fn(next) {
    fn(request) {
      next(request)
      |> promise.map(fn(response) {
        starlette.response_with_headers(response, [#(name, value)])
      })
    }
  }
}

fn admin_only(next: starlette.Handler) -> starlette.Handler {
  fn(request) {
    case
      list.find(starlette.request_headers(request), fn(pair) {
        pair.0 == "authorization"
      })
    {
      Ok(#(_, "Bearer secret")) -> next(request)
      _ -> promise.resolve(starlette.response_text("Forbidden", 403))
    }
  }
}

fn path_logging_middleware(next: starlette.Handler) -> starlette.Handler {
  fn(request) {
    promise.map(next(request), fn(response) {
      starlette.response_with_headers(
        response,
        [#("x-request-path", starlette.request_path(request))],
      )
    })
  }
}

pub fn middleware_adds_header_test() {
  let app =
    starlette.new()
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("ok", 200)
    }))
    |> starlette.add_middleware(add_header_middleware("x-powered-by", "gleam"))
  let assert #(200, _, headers) = testing.simulate(app, "GET", "/", None)
  let assert Ok(#("x-powered-by", "gleam")) =
    list.find(headers, fn(pair) { pair.0 == "x-powered-by" })
}

pub fn middleware_short_circuit_test() {
  let app =
    starlette.new()
    |> starlette.add_middleware(admin_only)
    |> starlette.add_route("/admin", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("admin", 200)
    }))
  let assert #(403, "Forbidden", _) =
    testing.simulate(app, "GET", "/admin", None)
  let assert #(200, "admin", _) =
    testing.simulate_with_options(
      app,
      "GET",
      "/admin",
      None,
      [#("authorization", "Bearer secret")],
      True,
    )
}

pub fn middleware_ordering_test() {
  let short_circuit =
    fn(_next: starlette.Handler) -> starlette.Handler {
      fn(_request) {
        promise.resolve(starlette.response_text("short", 200))
      }
    }
  let add_header =
    fn(next: starlette.Handler) -> starlette.Handler {
      fn(request) {
        next(request)
        |> promise.map(fn(response) {
          starlette.response_with_headers(response, [#("x-via", "outermost")])
        })
      }
    }
  let app =
    starlette.new()
    |> starlette.add_middleware(short_circuit)
    |> starlette.add_middleware(add_header)
    |> starlette.add_route("/", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("route", 200)
    }))
  // Middleware added last is outermost. The header middleware runs first and
  // calls next, which hits the short-circuit middleware: the route never runs,
  // and the short-circuit response gets the header from the outer middleware.
  let assert #(200, "short", headers) = testing.simulate(app, "GET", "/", None)
  let assert Ok(#("x-via", "outermost")) =
    list.find(headers, fn(pair) { pair.0 == "x-via" })
}

pub fn middleware_logging_test() {
  let app =
    starlette.new()
    |> starlette.add_middleware(path_logging_middleware)
    |> starlette.add_route("/log", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("ok", 200)
    }))
  let assert #(200, _, headers) = testing.simulate(app, "GET", "/log", None)
  let assert Ok(#("x-request-path", "/log")) =
    list.find(headers, fn(pair) { pair.0 == "x-request-path" })
}

pub fn streaming_response_test() {
  let pull = testing.stream_chunks([<<"Hello, ">>, <<"world!">>])
  let app =
    starlette.new()
    |> starlette.add_route("/stream", ["GET"], starlette.handler(fn(_) {
      starlette.streaming_response(pull, 200)
    }))
  let assert #(200, "Hello, world!", _) =
    testing.simulate(app, "GET", "/stream", None)
}

pub fn file_response_test() {
  testing.write_file("/tmp/macabre_starlette_test.txt", "file contents")
  let app =
    starlette.new()
    |> starlette.add_route("/file", ["GET"], starlette.handler(fn(_) {
      starlette.file_response("/tmp/macabre_starlette_test.txt", 200)
    }))
  let assert #(200, "file contents", headers) =
    testing.simulate(app, "GET", "/file", None)
  let assert Ok(#("content-type", content_type)) =
    list.find(headers, fn(pair) { pair.0 == "content-type" })
  let assert True = string.starts_with(content_type, "text/plain")
}

pub fn background_task_test() {
  testing.reset_background_runs()
  let task = fn() { testing.run_background() }
  let app =
    starlette.new()
    |> starlette.add_route("/bg", ["GET"], starlette.handler(fn(_) {
      starlette.response_text("ok", 200)
      |> starlette.response_with_background(task)
    }))
  let assert #(200, "ok", _) = testing.simulate(app, "GET", "/bg", None)
  let assert 1 = testing.background_runs()
}

fn echo_loop(websocket: starlette.WebSocket) -> promise.Promise(Nil) {
  use message <- promise.await(starlette.websocket_receive(websocket))
  case message {
    #("text", raw) ->
      case decode.run(raw, decode.string) {
        Ok("bye") -> {
          use _ <- promise.await(starlette.websocket_send_text(websocket, "bye"))
          use _ <- promise.await(starlette.websocket_close(websocket, 1000))
          promise.resolve(Nil)
        }
        Ok(text) -> {
          use _ <- promise.await(starlette.websocket_send_text(websocket, text))
          echo_loop(websocket)
        }
        Error(_) -> {
          use _ <- promise.await(starlette.websocket_close(websocket, 1003))
          promise.resolve(Nil)
        }
      }
    #("bytes", _) -> {
      use _ <- promise.await(starlette.websocket_close(websocket, 1000))
      promise.resolve(Nil)
    }
    #("closed", _) -> promise.resolve(Nil)
    _ -> promise.resolve(Nil)
  }
}

fn echo_app() -> starlette.App {
  starlette.new()
  |> starlette.add_websocket_route("/ws", fn(websocket) {
    use _ <- promise.await(starlette.websocket_accept(websocket))
    echo_loop(websocket)
  })
}

pub fn websocket_echo_test() {
  testing.simulate_websocket(echo_app(), "/ws", fn(session) {
    testing.ws_session_send_text(session, "hello")
    let assert "hello" = testing.ws_session_receive_text(session)
    testing.ws_session_send_text(session, "again")
    let assert "again" = testing.ws_session_receive_text(session)
    testing.ws_session_close(session)
  })
}

pub fn websocket_json_test() {
  let app =
    starlette.new()
    |> starlette.add_websocket_route("/ws", fn(websocket) {
      use _ <- promise.await(starlette.websocket_accept(websocket))
      use raw <- promise.await(starlette.websocket_receive(websocket))
      case raw {
        #("text", value) ->
          case decode.run(value, decode.string) {
            Ok(text) ->
              starlette.websocket_send_json(websocket, dynamic.string(text))
            Error(_) -> starlette.websocket_close(websocket, 1003)
          }
        _ -> starlette.websocket_close(websocket, 1000)
      }
    })
  testing.simulate_websocket(app, "/ws", fn(session) {
    testing.ws_session_send_text(session, "hi")
    let json = testing.ws_session_receive_json(session)
    let assert Ok("hi") = decode.run(json, decode.string)
    Nil
  })
}

pub fn websocket_close_code_test() {
  testing.simulate_websocket(echo_app(), "/ws", fn(session) {
    testing.ws_session_send_text(session, "bye")
    let assert "bye" = testing.ws_session_receive_text(session)
    let assert "closed:1000" = testing.ws_session_receive_text_or_code(session)
    Nil
  })
}
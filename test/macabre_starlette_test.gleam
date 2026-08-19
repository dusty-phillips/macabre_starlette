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
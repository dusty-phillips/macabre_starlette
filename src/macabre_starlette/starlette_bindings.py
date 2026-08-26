import asyncio
import inspect
import json

import starlette.applications
import starlette.responses
import starlette.routing

from gleam_builtins import GleamList, to_gleam_list
from macabre_asyncio import promise_bindings

# A Gleam `macabre_starlette` `App` is a `starlette.applications.Starlette`
# instance, a `Request` is a `starlette.requests.Request`, and a `Response` is a
# `starlette.responses.Response` (or subclass). Gleam handlers are plain Python
# functions returning a promise; the endpoint wrapper awaits them inside
# Starlette's async loop. Watching the promise machinery: the loop these
# futures run on is owned by Starlette (or the TestClient portal), and
# `promise_bindings._loop` prefers the currently running loop, so awaiting works
# no matter which loop serves the app.


def _to_py_list(items):
    result = []
    head = items
    while isinstance(head, GleamList):
        result.append(head.value)
        head = head.tail
    return result


def _to_plain(value):
    # Turn a Gleam `dynamic` value back into JSON-encodable plain data. The
    # Python repr of dynamic lists is `GleamList` and of dynamic maps it is a
    # plain `dict`; everything else is already a JSON primitive.
    if isinstance(value, GleamList):
        return [_to_plain(item) for item in _to_py_list(value)]
    if isinstance(value, dict):
        return {str(key): _to_plain(item) for key, item in value.items()}
    return value


def new():
    return starlette.applications.Starlette()


def add_route(app, path, methods, block):
    async def endpoint(request):
        try:
            result = block(request)
            if inspect.isawaitable(result):
                result = await result
            if not isinstance(result, starlette.responses.Response):
                raise TypeError(f"handler returned {type(result).__name__}")
            return result
        except BaseException:
            return starlette.responses.PlainTextResponse(
                status_code=500,
                content="Internal Server Error",
            )

    app.routes.append(
        starlette.routing.Route(path, endpoint, methods=_to_py_list(methods))
    )
    return app


def add_exception_handler(app, status_code, handler):
    async def handle(request, exc):
        return await promise_bindings._to_promise(handler(request, exc))

    app.add_exception_handler(status_code, handle)
    return app


def add_middleware(app, middleware):
    from starlette.middleware.base import BaseHTTPMiddleware

    # `BaseHTTPMiddleware.dispatch` gives us a `call_next` continuation, which
    # is exactly the `Handler` a Gleam middleware wraps. `call_next` is applied
    # per-request, so the middleware's wrapped handler also gets the request.
    class M(BaseHTTPMiddleware):
        async def __call__(self, scope, receive, send):
            if scope["type"] != "http":
                await self.app(scope, receive, send)
                return
            await super().__call__(scope, receive, send)

        async def dispatch(self, request, call_next):
            next_handler = lambda req: promise_bindings._to_promise(call_next(req))
            wrapped = middleware(next_handler)
            return await promise_bindings._to_promise(wrapped(request))

    app.add_middleware(M)
    return app


def add_static_files(app, path, directory):
    from starlette.staticfiles import StaticFiles

    app.mount(path, StaticFiles(directory=directory))
    return app


def run(app, port):
    import uvicorn

    uvicorn.run(app, host="127.0.0.1", port=port, log_level="info")


def request_method(request):
    return request.method


def request_set_method(request, method):
    request.scope["method"] = method
    return request


def request_path(request):
    return request.url.path


def request_query_params(request):
    return to_gleam_list(request.query_params.multi_items())


def request_headers(request):
    return to_gleam_list(request.headers.items())


def request_path_params(request):
    return to_gleam_list(request.path_params.items())


def request_client(request):
    client = request.client
    from gleam.option import Some, None_

    if client is None:
        return None_()
    return Some((client.host, client.port))


def request_url(request):
    return str(request.url)


def request_cookies(request):
    return to_gleam_list(list(request.cookies.items()))


def request_state(request):
    return to_gleam_list(list(request.state._state.items()))


def request_form(request):
    return _async_call(
        request,
        lambda req: req.form(),
        lambda data: _form_fields(data),
    )


def _form_fields(data):
    fields = {}
    for name, value in data.multi_items():
        if name not in fields and isinstance(value, str):
            fields[name] = value
    return fields


def _async_call(request, operation, to_gleam):
    loop = promise_bindings._loop()
    out = loop.create_future()

    async def run():
        try:
            promise_bindings._settle_value(out, to_gleam(await operation(request)))
        except BaseException as exc:
            promise_bindings._settle_error(out, exc)

    loop.create_task(run())
    return out


def add_websocket_route(app, path, handler):
    async def endpoint(websocket):
        try:
            await promise_bindings._to_promise(handler(websocket))
        except BaseException:
            pass

    app.routes.append(starlette.routing.WebSocketRoute(path, endpoint))
    return app


async def _receive_message(websocket):
    from starlette.websockets import WebSocketDisconnect

    try:
        message = await websocket.receive()
    except WebSocketDisconnect as exc:
        return ("closed", exc.code)
    if message.get("type") != "websocket.receive":
        return ("closed", message.get("code", 1006))
    if "text" in message:
        return ("text", message["text"])
    return ("bytes", bytes(message["bytes"]))


def websocket_accept(websocket):
    return _async_call(websocket, lambda ws: ws.accept(), lambda _: None)


def websocket_receive(websocket):
    return _async_call(websocket, _receive_message, lambda message: message)


def websocket_send_text(websocket, text):
    return _async_call(websocket, lambda ws: ws.send_text(text), lambda _: None)


def websocket_send_json(websocket, value):
    return _async_call(
        websocket, lambda ws: ws.send_json(_to_plain(value)), lambda _: None
    )


def websocket_close(websocket, code):
    return _async_call(websocket, lambda ws: ws.close(code=int(code)), lambda _: None)


def _read(request, convert):
    loop = promise_bindings._loop()
    out = loop.create_future()

    async def read():
        try:
            value = convert(await request.body())
        except BaseException as exc:
            promise_bindings._settle_error(out, exc)
        else:
            promise_bindings._settle_value(out, value)

    loop.create_task(read())
    return out


def request_body_bytes(request):
    return _read(request, lambda data: bytes(data))


def request_body_text(request):
    return _read(request, lambda data: data.decode("utf-8"))


def request_body_json(request):
    return _read(request, lambda data: _to_plain(json.loads(data)))


def response_text(body, status):
    return starlette.responses.PlainTextResponse(body, status_code=status)


def response_html(body, status):
    return starlette.responses.HTMLResponse(body, status_code=status)


def response_json(value, status):
    value = _to_plain(value)
    if value is None:
        return starlette.responses.Response(
            content="null", status_code=status, media_type="application/json"
        )
    return starlette.responses.JSONResponse(value, status_code=status)


def response_redirect(location, status):
    return starlette.responses.RedirectResponse(location, status_code=status)


def response_with_headers(response, headers):
    for key, value in _to_py_list(headers):
        response.headers[str(key)] = str(value)
    return response


def response_with_cookies(response, cookies):
    for key, value in _to_py_list(cookies):
        response.set_cookie(key=str(key), value=str(value))
    return response


def streaming_response(pull, status):
    async def content():
        while True:
            option = await promise_bindings._to_promise(pull())
            from gleam.option import Some

            if not isinstance(option, Some):
                break
            yield bytes(option._0)

    return starlette.responses.StreamingResponse(content(), status_code=status)


def file_response(path, status):
    from starlette.responses import FileResponse

    return FileResponse(path, status_code=status)


def response_with_background(response, task):
    from starlette.background import BackgroundTask

    response.background = BackgroundTask(task)
    return response


def stream_chunks(chunks):
    items = _to_py_list(chunks)
    index = [0]

    def pull():
        if index[0] < len(items):
            from gleam.option import Some

            chunk = items[index[0]]
            index[0] += 1
            return promise_bindings.resolve(Some(chunk))
        return promise_bindings.resolve(None)

    return pull


def write_file(path, contents):
    import pathlib

    pathlib.Path(path).write_text(contents, encoding="utf-8")
    return None


_BACKGROUND_RUNS = [0]


def reset_background_runs():
    _BACKGROUND_RUNS[0] = 0
    return None


def background_runs():
    return _BACKGROUND_RUNS[0]


def run_background():
    _BACKGROUND_RUNS[0] += 1
    return None


def simulate_websocket(app, path, script):
    from starlette.testclient import TestClient

    with TestClient(app) as client:
        with client.websocket_connect(path) as websocket:
            script(websocket)
    return None


def ws_session_send_text(session, text):
    session.send_text(text)
    return None


def ws_session_receive_text(session):
    return session.receive_text()


def ws_session_receive_json(session):
    return _to_plain(session.receive_json())


def ws_session_receive_text_or_code(session):
    from starlette.websockets import WebSocketDisconnect

    try:
        return session.receive_text()
    except WebSocketDisconnect as exc:
        return f"closed:{exc.code}"


def ws_session_close(session):
    session.close()
    return None


def simulate(app, method, path, body, headers, follow_redirects):
    from starlette.testclient import TestClient
    from gleam.option import Some

    kwargs = {}
    if isinstance(body, Some):
        kwargs["content"] = body._0
    if headers:
        kwargs["headers"] = _to_py_list(headers)
    with TestClient(app) as client:
        response = client.request(method, path, follow_redirects=follow_redirects, **kwargs)
    return (response.status_code, response.text, to_gleam_list(response.headers.multi_items()))
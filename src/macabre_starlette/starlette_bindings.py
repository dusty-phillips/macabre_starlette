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


def add_static_files(app, path, directory):
    from starlette.staticfiles import StaticFiles

    app.mount(path, StaticFiles(directory=directory))
    return app


def run(app, port):
    import uvicorn

    uvicorn.run(app, host="127.0.0.1", port=port, log_level="info")


def request_method(request):
    return request.method


def request_path(request):
    return request.url.path


def request_query_params(request):
    return to_gleam_list(request.query_params.multi_items())


def request_headers(request):
    return to_gleam_list(request.headers.multi_items())


def request_path_params(request):
    return to_gleam_list(request.path_params.items())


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


def simulate(app, method, path, body):
    from starlette.testclient import TestClient

    kwargs = {}
    if body is not None:
        kwargs["content"] = body._0
    with TestClient(app) as client:
        response = client.request(method, path, **kwargs)
    return (response.status_code, response.text, to_gleam_list(response.headers.multi_items()))
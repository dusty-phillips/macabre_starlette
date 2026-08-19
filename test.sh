#!/bin/sh
# macabre targets Python, so these bindings cannot be type-checked or tested by
# the stock `gleam` compiler (it does not recognise the python external target).
# Tests exercise Starlette end-to-end through its TestClient and run under a
# macabre test harness. Here we at least syntax-check the Python FFI:
set -e
python3 -m py_compile src/macabre_starlette/starlette_bindings.py
echo "ok: starlette_bindings.py compiles"
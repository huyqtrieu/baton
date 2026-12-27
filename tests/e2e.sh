#!/bin/sh
# End-to-end tests with fake claude and security. Uses a temporary HOME.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1
${BLOOD:-blood} build -o bin/baton || exit 1
exec python3 -I "$ROOT/tests/e2e.py" "$ROOT" "$@"

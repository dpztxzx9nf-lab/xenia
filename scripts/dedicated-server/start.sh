#!/bin/sh
# Start the headless world server with the local env file when present.
set -eu
ROOT="${XENIA_SRC:-/opt/xenia/src}"
GODOT="${XENIA_GODOT:-/opt/xenia/godot}"
if [ -f /etc/xenia/xenia-world.env ]; then
	set -a
	. /etc/xenia/xenia-world.env
	set +a
fi
exec "${GODOT}" --headless --path "${ROOT}/godot" -- --dedicated

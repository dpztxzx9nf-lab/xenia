#!/bin/sh
# Update the dedicated world server from the checked-out repository and restart it.
set -eu
ROOT="${XENIA_SRC:-/opt/xenia/src}"
cd "${ROOT}"
git pull --ff-only
if command -v systemctl >/dev/null 2>&1; then
	systemctl restart xenia-world.service
fi

#!/bin/bash
# Used by the "Deploy dedicated server" workflow: runs update.sh on the server over SSH.
set -euo pipefail
COMMIT="${1:?give the full commit}"
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "Not a full commit." >&2; exit 1; }
if [ -z "${XENIA_SERVER_SSH_KEY:-}" ] || [ -z "${XENIA_SERVER_HOST:-}" ] || [ -z "${XENIA_SERVER_KNOWN_HOSTS:-}" ]; then
	echo "::notice::Server deploy secrets are not all set; the live server was not updated."
	exit 0
fi
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$(mktemp -d)"
trap 'rm -rf "${DIR:?}"' EXIT
printf '%s\n' "$XENIA_SERVER_SSH_KEY" > "$DIR/key"
chmod 600 "$DIR/key"
printf '%s\n' "$XENIA_SERVER_KNOWN_HOSTS" > "$DIR/known_hosts"

on_server() {
	ssh -i "$DIR/key" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=20 \
		-o ServerAliveInterval=30 -o ServerAliveCountMax=10 \
		-o UserKnownHostsFile="$DIR/known_hosts" -o StrictHostKeyChecking=yes \
		"root@$XENIA_SERVER_HOST" "$1"
}

# update.sh runs from a copy outside the game folder, because switching moves that folder.
on_server 'umask 077; cat > /root/xenia-update.sh.new && mv /root/xenia-update.sh.new /root/xenia-update.sh' < "$HERE/update.sh"
on_server "bash /root/xenia-update.sh prepare $COMMIT" < /dev/null
on_server "bash /root/xenia-update.sh switch $COMMIT" < /dev/null

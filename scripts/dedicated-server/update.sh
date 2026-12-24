#!/bin/bash
# Update the Xenia world server with a short restart and a way back.
#   sudo bash update.sh status            what is running now (changes nothing)
#   sudo bash update.sh prepare <commit>  download, import and test-start beside the live server
#   sudo bash update.sh switch <commit>   restart on the prepared version; goes back by itself if it does not start
#   sudo bash update.sh rollback          restart on the version that ran before
# Settings and certificates in /etc/xenia are never touched.
set -euo pipefail
BASE="${XENIA_BASE:-/opt/xenia}"
REPO="${XENIA_REPO:-https://github.com/dpztxzx9nf-lab/xenia.git}"
GODOT="${XENIA_GODOT:-$BASE/godot}"
UNIT=xenia-world.service
LIVE="$BASE/src"
REL="$BASE/releases"
PREV="$REL/previous"
TEST_PORT=17777

die() { echo "STOPPED: $*" >&2; exit 1; }
as_xenia() { runuser -u xenia -- env HOME="$BASE" "$@"; }
version() { as_xenia git -C "$1" log -1 --format='%h %s' 2>/dev/null || echo "unknown (not a git copy)"; }
[ "$(id -u)" = 0 ] || die "run this with sudo"
[ -x "$GODOT" ] || die "Godot was not found at $GODOT"
exec 9>/run/lock/xenia-world-update.lock
flock -n 9 || die "another update is already running"

# Good means: it says it is listening and no script failed. A broken copy keeps running, so "active" is not enough.
good_log() { grep -q "listening on UDP" "$1" && ! grep -qE "SCRIPT ERROR|Parse Error|Compile Error" "$1"; }

start_and_check() {
	local since log i
	since="$(date +%s)"
	log="$(mktemp)"
	systemctl start "$UNIT" || { rm -f "$log"; return 1; }
	for i in $(seq 1 30); do
		sleep 1
		journalctl -u "$UNIT" --since "@$since" --no-pager -o cat > "$log" 2>/dev/null || true
		grep -qE "listening on UDP|SCRIPT ERROR|Parse Error|Compile Error" "$log" && break
	done
	sleep 3
	journalctl -u "$UNIT" --since "@$since" --no-pager -o cat > "$log" 2>/dev/null || true
	if good_log "$log" && systemctl is-active --quiet "$UNIT"; then
		grep "listening on UDP" "$log" | tail -1
		rm -f "$log"
		return 0
	fi
	# Deploy logs are public, so leave out player names.
	grep -v "Player joined" "$log" | tail -20 >&2 || true
	rm -f "$log"
	return 1
}

# Every prepared version takes about 500 MB. Keep the live one and the one before it.
remove_old_versions() {
	local dir live prev
	live="$(readlink -f "$LIVE")"
	prev="$(readlink -f "$PREV")"
	for dir in "$REL"/*/; do
		dir="${dir%/}"
		[[ "$(basename "$dir")" =~ ^[0-9a-f]{40}$ ]] || continue
		[ "$dir" != "$live" ] && [ "$dir" != "$prev" ] || continue
		rm -rf "${dir:?}" "${dir:?}.ready"
	done
}

# Ask the running server for its in-game countdown. It removes the file when players have been warned.
# A version that does not know the countdown never does, or stops; either way, do not wait forever.
warn_players() {
	local file="$LIVE/godot/restart-warning" i
	systemctl is-active --quiet "$UNIT" || return 0
	as_xenia touch "$file" || return 0
	for i in $(seq 1 15); do
		[ -e "$file" ] || return 0
		sleep 1
	done
	rm -f "$file"
}

point_live_at() { ln -sfn "$1" "$LIVE.new" && mv -T "$LIVE.new" "$LIVE"; }

commit_dir() {
	[[ "${1:-}" =~ ^[0-9a-f]{40}$ ]] || die "give the full 40-character commit"
	echo "$REL/$1"
}

case "${1:-}" in
status)
	echo "Running version: $(version "$LIVE")"
	echo "Service: $(systemctl is-active "$UNIT" || true)"
	if [ -e "$PREV" ]; then echo "Can go back to: $(version "$PREV")"; else echo "No earlier version kept by this script yet"; fi
	free -m | sed -n '1,2p'
	df -h "$BASE" | tail -1
	journalctl -u "$UNIT" -n 15 --no-pager -o short-iso || true
	;;
prepare)
	DIR="$(commit_dir "${2:-}")"
	[ ! -e "$DIR" ] || [ ! -e "$DIR.ready" ] || { echo "Already prepared."; exit 0; }
	[ "$(df -Pm "$BASE" | awk 'NR==2{print $4}')" -ge 2000 ] || die "less than 2 GB of free disk space"
	# The import needs about 1 GB. Running out could stop the live server.
	[ "$(awk '/^(MemAvailable|SwapFree):/{n+=$2} END{print int(n/1024)}' /proc/meminfo)" -ge 1500 ] || die "less than 1.5 GB of free memory and swap"
	install -d -o xenia -g xenia "$REL"
	rm -rf "$DIR"
	as_xenia git clone -q --no-checkout "$REPO" "$DIR"
	as_xenia git -C "$DIR" -c advice.detachedHead=false checkout -q "$2"
	echo "Importing (the live server keeps running)..."
	LOG="$(mktemp)"
	as_xenia nice -n 19 timeout 3600 "$GODOT" --headless --path "$DIR/godot" --import > "$LOG" 2>&1 || { tail -20 "$LOG"; die "the import failed"; }
	echo "Test start on local port $TEST_PORT..."
	TMPD="$(as_xenia mktemp -d)"
	as_xenia env -u XENIA_PLAY_PORT XDG_DATA_HOME="$TMPD" nice -n 19 timeout 30 "$GODOT" --headless --path "$DIR/godot" -- --dedicated --insecure --auth=local --bind=127.0.0.1 --port="$TEST_PORT" > "$LOG" 2>&1 || true
	rm -rf "$TMPD"
	good_log "$LOG" || { tail -20 "$LOG"; die "the new version did not start cleanly; the live server was not changed"; }
	rm -f "$LOG"
	touch "$DIR.ready"
	echo "Ready: $(version "$DIR")"
	;;
switch)
	DIR="$(commit_dir "${2:-}")"
	[ -e "$DIR.ready" ] || die "run prepare first"
	[ -e "$LIVE" ] || die "$LIVE does not exist"
	if [ "$(readlink -f "$LIVE")" = "$DIR" ]; then
		echo "Already live: $(version "$LIVE")"
		exit 0
	fi
	warn_players
	systemctl stop "$UNIT"
	if [ -L "$LIVE" ]; then
		OLD="$(readlink -f "$LIVE")"
	else
		OLD="$REL/original-$(date +%Y%m%d-%H%M%S)"
		mv "$LIVE" "$OLD"
	fi
	point_live_at "$DIR"
	if start_and_check; then
		ln -sfn "$OLD" "$PREV"
		remove_old_versions
		echo "Live: $(version "$LIVE")"
	else
		echo "The new version did not start; going back." >&2
		systemctl stop "$UNIT" || true
		point_live_at "$OLD"
		start_and_check || die "the earlier version did not start cleanly either; look at: journalctl -u $UNIT"
		die "back on the earlier version: $(version "$LIVE")"
	fi
	;;
rollback)
	[ -L "$PREV" ] && [ -L "$LIVE" ] || die "there is no earlier version to go back to"
	OLD="$(readlink -f "$PREV")"
	NOW="$(readlink -f "$LIVE")"
	[ "$OLD" != "$NOW" ] || die "the earlier version is already live"
	warn_players
	systemctl stop "$UNIT"
	point_live_at "$OLD"
	ln -sfn "$NOW" "$PREV"
	start_and_check || die "it did not start cleanly; look at: journalctl -u $UNIT"
	echo "Live: $(version "$LIVE")"
	;;
*)
	sed -n '2,7p' "$0"
	exit 1
	;;
esac

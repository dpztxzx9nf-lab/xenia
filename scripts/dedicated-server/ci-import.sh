#!/bin/bash
# Used by the "Deploy dedicated server" workflow: imports the checked-out game and packs what Godot made.
#   GODOT=<Godot 4.8> ci-import.sh <imported.tar.gz>
set -euo pipefail
OUT="${1:?give the output file}"
GODOT="${GODOT:?set GODOT to the Godot 4.8 program}"
cd "$(dirname "$0")/../.."
HOME_DIR="$(mktemp -d)"
trap 'rm -rf "${HOME_DIR:?}"' EXIT
LOG="$HOME_DIR/import.log"
HOME="$HOME_DIR" XDG_DATA_HOME="$HOME_DIR/data" XDG_CONFIG_HOME="$HOME_DIR/config" XDG_CACHE_HOME="$HOME_DIR/cache" \
	timeout 1500 "$GODOT" --headless --path godot --import > "$LOG" 2>&1 || { tail -20 "$LOG"; echo "The import failed." >&2; exit 1; }
[ -s godot/.godot/global_script_class_cache.cfg ] || { echo "The import made no script list." >&2; exit 1; }
# Godot also rewrites or adds a few small files beside the originals.
{ printf '%s\0' godot/.godot; git ls-files -z --modified --others --exclude-standard -- godot; } |
	tar --null --exclude=godot/.godot/editor -czf "$OUT" -T -
echo "Imported files: $(du -h "$OUT" | cut -f1)"

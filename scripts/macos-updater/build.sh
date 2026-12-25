#!/usr/bin/env bash
set -euo pipefail
source_dir="$(cd "$(dirname "$0")" && pwd)"
out="${1:?usage: build.sh <output-directory> [--run-tests]}"
run_tests="${2:-}"
mkdir -p "$out"
if [[ "$run_tests" == "--run-tests" ]]; then
  (cd "$source_dir" && go test ./...)
fi
amd64="$out/Xenia-darwin-amd64"
arm64="$out/Xenia-darwin-arm64"
universal="$out/Xenia"
(
  cd "$source_dir"
  CGO_ENABLED=0 GOOS=darwin GOARCH=amd64 go build -trimpath -ldflags='-s -w' -o "$amd64" .
  CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 go build -trimpath -ldflags='-s -w' -o "$arm64" .
)
python3 "$source_dir/lipo.py" "$amd64" "$arm64" "$universal"
chmod +x "$universal"
python3 "$source_dir/icns.py" "$source_dir/../windows-updater/Xenia.ico" "$out/Xenia.icns"
# Native Linux binary is useful for local packaging tests; the published app uses the universal Mach-O.
CGO_ENABLED=0 go build -C "$source_dir" -trimpath -o "$out/XeniaLauncher-linux" .

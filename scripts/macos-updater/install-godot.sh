#!/usr/bin/env bash
# Install Godot 4.8 and its export templates on a GitHub macOS runner (Apple Silicon), and export GODOT for later steps.
set -euo pipefail
version="${GODOT_VERSION:?}"
base="https://github.com/godotengine/godot/releases/download/$version"
cache="$HOME/.cache/xenia-godot/macos"
templates="$HOME/Library/Application Support/Godot/export_templates/${version/-/.}"
work="$(mktemp -d)"
mkdir -p "$cache"
for name in "Godot_v${version}_macos.arm64.zip" "Godot_v${version}_export_templates.tpz"; do
  if [ ! -s "$cache/$name" ]; then
    curl -fsSL --retry 3 -o "$cache/$name.partial" "$base/$name"
    unzip -tq "$cache/$name.partial"
    mv "$cache/$name.partial" "$cache/$name"
  fi
  unzip -q "$cache/$name" -d "$work"
done
mkdir -p "$(dirname "$templates")"
mv "$work/templates" "$templates"
godot="$work/Godot.app/Contents/MacOS/Godot"
"$godot" --version
echo "GODOT=$godot" >> "${GITHUB_ENV:?}"

#!/usr/bin/env bash
# Install Godot 4.8 and its export templates on a GitHub Linux runner, and export GODOT for later steps.
set -euo pipefail
version="${GODOT_VERSION:?}"
base="https://github.com/godotengine/godot/releases/download/$version"
cache="$HOME/.cache/xenia-godot/macos-export"
templates="$HOME/.local/share/godot/export_templates/${version/-/.}"
work="$(mktemp -d)"
mkdir -p "$cache"
for name in "Godot_v${version}_linux.x86_64.zip" "Godot_v${version}_export_templates.tpz"; do
  if [ ! -s "$cache/$name" ]; then
    curl -fsSL --retry 3 -o "$cache/$name.partial" "$base/$name"
    unzip -tq "$cache/$name.partial"
    mv "$cache/$name.partial" "$cache/$name"
  fi
  unzip -q "$cache/$name" -d "$work"
done
mkdir -p "$(dirname "$templates")"
mv "$work/templates" "$templates"
godot="$work/Godot_v${version}_linux.x86_64"
chmod +x "$godot"
"$godot" --version
echo "GODOT=$godot" >> "${GITHUB_ENV:?}"

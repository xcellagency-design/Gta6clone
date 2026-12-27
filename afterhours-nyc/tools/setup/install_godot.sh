#!/usr/bin/env bash
# Downloads the pinned official Godot editor (and optionally export templates)
# and verifies them against the published SHA-512 sums. Linux x86_64.
#   tools/setup/install_godot.sh [--templates]
set -euo pipefail
VERSION="4.8-stable"
BASE="https://github.com/godotengine/godot-builds/releases/download/${VERSION}"
CACHE="${GODOT_CACHE:-$HOME/.cache/afterhours-godot}"
EDITOR_ZIP="Godot_v${VERSION}_linux.x86_64.zip"
TPZ="Godot_v${VERSION}_export_templates.tpz"
mkdir -p "$CACHE"; cd "$CACHE"

fetch() {
  curl -fsSL --retry 4 -o SHA512-SUMS.txt "$BASE/SHA512-SUMS.txt"
  if ! grep -E "  $1\$" SHA512-SUMS.txt | sha512sum -c --status 2>/dev/null; then
    echo "downloading $1"; curl -fsSL --retry 4 -C - -o "$1" "$BASE/$1"
    grep -E "  $1\$" SHA512-SUMS.txt | sha512sum -c -
  fi
}

fetch "$EDITOR_ZIP"
unzip -qo "$EDITOR_ZIP"
ln -sf "Godot_v${VERSION}_linux.x86_64" godot
if [[ "${1:-}" == "--templates" ]]; then
  fetch "$TPZ"
  DEST="$HOME/.local/share/godot/export_templates/${VERSION/-/.}"
  mkdir -p "$DEST"
  unzip -qoj "$TPZ" 'templates/linux_*x86_64' 'templates/windows_*x86_64*' 'templates/version.txt' -d "$DEST"
fi
echo "godot: $CACHE/godot"; "$CACHE/godot" --headless --version

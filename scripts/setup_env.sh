#!/usr/bin/env bash
# Richtet einen frischen Ubuntu-Container für KAHLSCHLAG ein (Godot 4.7.2, Templates, Xvfb, Mesa, gdtoolkit).
# Idempotent. Nutzung: sudo scripts/setup_env.sh  [--no-templates]
set -euo pipefail
VER="4.7.2"
BASE="https://github.com/godotengine/godot/releases/download/${VER}-stable"
TPL_DIR="${HOME}/.local/share/godot/export_templates/${VER}.stable"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if ! command -v godot >/dev/null || [[ "$(godot --version)" != ${VER}.stable* ]]; then
  curl -fsSL -o "$TMP/godot.zip" "$BASE/Godot_v${VER}-stable_linux.x86_64.zip"
  unzip -oq "$TMP/godot.zip" -d "$TMP"
  install -m755 "$TMP/Godot_v${VER}-stable_linux.x86_64" /usr/local/bin/godot
fi

if [[ "${1:-}" != "--no-templates" && ! -f "$TPL_DIR/windows_release_x86_64.exe" ]]; then
  curl -fsSL -o "$TMP/tpl.tpz" "$BASE/Godot_v${VER}-stable_export_templates.tpz"
  mkdir -p "$TPL_DIR"
  unzip -oq "$TMP/tpl.tpz" -d "$TMP/tpl"
  cp -r "$TMP/tpl/templates/." "$TPL_DIR/"
fi

if ! command -v xvfb-run >/dev/null || [[ ! -e /usr/lib/x86_64-linux-gnu/dri ]]; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq xvfb xauth libgl1-mesa-dri libglx-mesa0 libegl1
fi

command -v gdlint >/dev/null || pip install -q "gdtoolkit==4.*"
# Diagramme für docs/BALANCING.md (scripts/plot_balance.py, nicht Teil von verify.sh)
python3 -c "import matplotlib" 2>/dev/null || pip install -q matplotlib
godot --version

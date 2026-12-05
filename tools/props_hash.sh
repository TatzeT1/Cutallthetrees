#!/usr/bin/env bash
# Startet tools/props_hash.gd N-mal in getrennten Godot-Prozessen und zeigt die Ausgaben (R4-01).
# Alle Zeilen müssen gleich sein. Aufruf: tools/props_hash.sh [N]
GODOT="${GODOT:-$LOCALAPPDATA/Programs/Godot/Godot_v4.7.2-stable_win64_console.exe}"
N="${1:-4}"
for _ in $(seq "$N"); do
  "$GODOT" --headless --audio-driver Dummy -s res://tools/props_hash.gd 2>&1 | grep '^PROPS'
done

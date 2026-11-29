#!/usr/bin/env bash
# KAHLSCHLAG – UI-Screenshot-Suite (Plan 4.2 Schritt 7, M2 Schritt 6).
# Wird von scripts/verify.sh in Schritt 7 per `source` eingebunden (nutzt GODOT, SHOT_DIR,
# LOG_DIR, run_step und record von dort). Jeder Zustand wird in DE/EN bei 1280x720 und
# 1920x1080 aufgenommen: build/screenshots/<name>_<sprache>_<breite>x<hoehe>.png
#
# Einzeln aufrufbar: bash tools/screenshot_suite.sh   (setzt dann eigene Standardwerte)
# Die Ego-Sicht Stufe 1 (neues Spiel) nimmt verify.sh bereits als main_* auf.

if [[ -z "${SHOT_DIR:-}" ]]; then
  # Eigenständiger Aufruf: minimale Umgebung wie in verify.sh.
  set -uo pipefail
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  cd "$ROOT"
  GODOT="${GODOT:-godot}"
  STEP_TIMEOUT="${STEP_TIMEOUT:-900}"
  SHOT_DIR="build/screenshots"
  LOG_DIR="build/logs"
  mkdir -p "$SHOT_DIR" "$LOG_DIR"
  run_step() { # name logfile -- command...
    local name="$1" log="$2"; shift 3
    timeout --kill-after=10 "$STEP_TIMEOUT" "$@" >"$log" 2>&1
    local code=$?
    if [[ $code -ne 0 ]] || grep -qE 'SCRIPT ERROR|^ERROR:' "$log"; then
      echo "[FAIL] $name (exit $code)"; grep -E 'SCRIPT ERROR|^ERROR:' "$log" | head -20; return 1
    fi
    echo "[OK]   $name"
  }
fi

# Name | Argumente für tools/screenshot.gd
SUITE_STATES=(
  "ego_stufe2|--felled=6000"
  "ego_checkpoint_p3|--checkpoint=p3 --shop=closed"
  "shop_offen|--bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=producers"
  "shop_optimierungen|--bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=upgrades"
  "entweder_oder|--bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=choices"
  "umweltpruefer|--event=inspector --bought=p1:3"
  "widerstand|--event=court_stop --bought=p1:25,p2:12,p3:5 --capital=2000"
  "offline_dialog|--offline=9000 --bought=p1:25,p2:12,p3:5"
  "debug_menu|--debug-menu --bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=closed"
)

# M3 Schritt 5 (Teil D): alle neun Aufstiegsstufen bei 0/50/100 % sichtbar gefälltem Anteil
# (--stage=<s>:<prozent>, 0 = Stufenstart, 100 = knapp vor der nächsten Stufe), nur DE
# 1280x720, damit verify.sh im Zeitbudget bleibt:
#   build/screenshots/stufe<s>_<standort>_<000|050|100>_de_1280x720.png
SUITE_SERIES_NAMES=(zu_fuss kabine hubsteiger hubschrauber kleinflugzeug frachtflugzeug ballon kapsel station)
SUITE_SERIES_PCTS=(0 50 100)

# Weitere Ego-Zustände: Aufstiegsfahrt (Hinweistext) in DE und EN; M3 Teil C: Fall-Animation
# mit fliehendem Tier, Werkzeug-Schwung und Motorsäge.
# Name | gefällte Bäume | Sprachen | weitere Argumente
SUITE_STAGES=(
  "aufstieg_fahrt|5e4|de,en|--ascent=0.5"
  "faellen_fall_tier|500|de|--fall=0.75"
  "werkzeug_stahlaxt_schwung|500|de|--tool=2 --swing=0.1"
  "werkzeug_motorsaege|500|de|--tool=3"
)

export LIBGL_ALWAYS_SOFTWARE=1
for i in "${!SUITE_SERIES_NAMES[@]}"; do
  stage=$((i + 1))
  for pct in "${SUITE_SERIES_PCTS[@]}"; do
    name=$(printf 'stufe%d_%s_%03d' "$stage" "${SUITE_SERIES_NAMES[$i]}" "$pct")
    run_step "7 Screenshots: $name" "$LOG_DIR/7_shots_$name.log" -- \
      xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --rendering-driver opengl3 --audio-driver Dummy \
      res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR/$name" \
      --sizes=1280x720 --locales=de --stage="$stage:$pct" --shop=closed
    grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_$name.log" | sed 's/^/    /'
  done
done

for entry in "${SUITE_STAGES[@]}"; do
  IFS='|' read -r name felled locales extra_arg <<<"$entry"
  # shellcheck disable=SC2206
  extra=(--felled="$felled" --shop=closed $extra_arg)
  run_step "7 Screenshots: $name" "$LOG_DIR/7_shots_$name.log" -- \
    xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --rendering-driver opengl3 --audio-driver Dummy \
    res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR/$name" \
    --sizes=1280x720 --locales="$locales" "${extra[@]}"
  grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_$name.log" | sed 's/^/    /'
done

for entry in "${SUITE_STATES[@]}"; do
  name="${entry%%|*}"
  # shellcheck disable=SC2206
  extra=(${entry#*|})
  run_step "7 Screenshots: $name" "$LOG_DIR/7_shots_$name.log" -- \
    xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --rendering-driver opengl3 --audio-driver Dummy \
    res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR/$name" \
    --sizes=1280x720,1920x1080 --locales=de,en "${extra[@]}"
  grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_$name.log" | sed 's/^/    /'
done

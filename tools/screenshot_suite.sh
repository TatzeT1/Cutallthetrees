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
  "shop_spaet|--bought=p1:100,p2:90,p3:80,p4:75,p5:65,p6:55,p7:40,p8:26,p9:12,p10:1 --capital=4e14 --tool=3 --refinement=8 --upgrades-below=2e13 --shop=upgrades"
  "entweder_oder|--bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=choices"
  "umweltpruefer|--event=inspector --bought=p1:3"
  "widerstand|--event=court_stop --bought=p1:25,p2:12,p3:5 --capital=2000"
  "offline_dialog|--offline=9000 --bought=p1:25,p2:12,p3:5"
  "erfolg_toast|--toast=saarland --ticker=LM_SAARLAND_TICKER,TICKER_SPECIES_100 --bought=p1:80,p2:60,p3:40,p4:25,p5:12,p6:3 --felled=1.9e8 --capital=2e9 --refinement=4 --shop=closed"
  "quartalsbericht|--report=6 --bought=p1:70,p2:50,p3:30,p4:15,p5:2 --felled=2.2e7 --capital=8e7 --refinement=3 --shop=closed"
  "debug_menu|--debug-menu --bought=p1:25,p2:12,p3:5,p4:1 --capital=150000 --shop=closed"
  "widerstand_recherche|--event=press_research --ticker=TICKER_RES_PRESS_START --bought=p1:60,p2:40,p3:20,p4:5 --felled=9e5 --capital=5000 --refinement=2 --shop=closed"
  "widerstand_klimagipfel|--event=climate_summit --ticker=TICKER_RES_SUMMIT_START --bought=p1:100,p2:90,p3:80,p4:70,p5:60,p6:50,p7:35,p8:12 --felled=1.5e9 --capital=4e11 --refinement=7 --upgrades-below=2e12 --shop=closed"
  "ticker_spaet|--bought=p1:100,p2:90,p3:80,p4:75,p5:65,p6:55,p7:40,p8:22,p9:6 --felled=9e9 --capital=6e13 --refinement=8 --upgrades-below=1e13 --shop=closed"
  "nanobot_finale|--checkpoint=p10 --finale-heat=0.86 --ticker=TICKER_FINALE_START --shop=closed"
  "notabschaltung|--checkpoint=p10 --finale-shutdown=18 --ticker=TICKER_FINALE_SHUTDOWN --shop=closed"
  "erfolg_kaskade_finale|--checkpoint=p10 --felled=2.4e11 --finale-heat=0.6 --toast=uk,germany,france,texas,india --ticker=LM_INDIA_TICKER --shop=closed"
  "endsequenz|--checkpoint=p10 --finish --end=silence"
  "endstatistik|--checkpoint=p10 --finish --end=report"
)

# M3 Schritt 5 (Teil D): alle neun Aufstiegsstufen bei 0/50/100 % sichtbar gefälltem Anteil
# (--stage=<s>:<prozent>, 0 = Stufenstart, 100 = knapp vor der nächsten Stufe), nur DE
# 1280x720, damit verify.sh im Zeitbudget bleibt:
#   build/screenshots/stufe<s>_<standort>_<000|050|100>_de_1280x720.png
SUITE_SERIES_NAMES=(zu_fuss kabine hubsteiger hubschrauber kleinflugzeug frachtflugzeug ballon kapsel station)
SUITE_SERIES_PCTS=(0 50 100)
# M5 Teil B: typischer Produzentenbestand je Stufe (etwa eine neue Produzentenstufe je
# Aufstiegsstufe), damit die Maschinen-Statisten im Diorama zu sehen sind.
SUITE_SERIES_BOUGHT=(
  "p1:3"
  "p1:20,p2:6"
  "p1:40,p2:20,p3:6"
  "p1:60,p2:30,p3:15,p4:6"
  "p1:80,p2:50,p3:25,p4:12,p5:6"
  "p1:100,p2:70,p3:40,p4:25,p5:12,p6:6"
  "p1:100,p2:80,p3:60,p4:40,p5:25,p6:12,p7:8"
  "p1:100,p2:90,p3:70,p4:55,p5:40,p6:25,p7:20,p8:6"
  "p1:100,p2:90,p3:80,p4:70,p5:55,p6:40,p7:30,p8:15,p9:4"
)

# Weitere Ego-Zustände: Aufstiegsfahrt (Hinweistext) in DE und EN; M3 Teil C: Fall-Animation
# mit fliehendem Tier, Werkzeug-Schwung und Motorsäge; M5 Teil B: Fällkopf der Kabine im Schnitt.
# Name | gefällte Bäume | Sprachen | weitere Argumente
SUITE_STAGES=(
  "aufstieg_fahrt|5e4|de,en|--ascent=0.5"
  "faellen_fall_tier|500|de|--fall=0.75"
  "werkzeug_stahlaxt_schwung|500|de|--tool=2 --swing=0.1"
  "werkzeug_motorsaege|500|de|--tool=3"
  "kabine_faellkopf_schnitt|6000|de|--swing=0.3 --bought=p1:20,p2:6"
)

# M5: Farbpaletten-Atlas (headless, kein Rendering nötig).
run_step "7 Screenshots: palette_atlas" "$LOG_DIR/7_shots_palette_atlas.log" -- \
  "$GODOT" --headless --audio-driver Dummy -s res://tools/palette_atlas.gd -- --out="$SHOT_DIR/palette_atlas.png"
grep -E '^PALETTE' "$LOG_DIR/7_shots_palette_atlas.log" | sed 's/^/    /'

export LIBGL_ALWAYS_SOFTWARE=1
for i in "${!SUITE_SERIES_NAMES[@]}"; do
  stage=$((i + 1))
  for pct in "${SUITE_SERIES_PCTS[@]}"; do
    name=$(printf 'stufe%d_%s_%03d' "$stage" "${SUITE_SERIES_NAMES[$i]}" "$pct")
    run_step "7 Screenshots: $name" "$LOG_DIR/7_shots_$name.log" -- \
      xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --rendering-driver opengl3 --audio-driver Dummy \
      res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR/$name" \
      --sizes=1280x720 --locales=de --stage="$stage:$pct" --shop=closed --bought="${SUITE_SERIES_BOUGHT[$i]}"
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

#!/usr/bin/env bash
# KAHLSCHLAG – ein Befehl, ein Ergebnis (Plan 4.2).
# Nutzung: scripts/verify.sh [--no-screenshots]
# Umgebung: GODOT (Default: godot)
#   VERIFY_FULL=1  voller Lauf: alle Zustände DE 1280x720, dazu die textlastigen UI-Zustände
#                  (SHOT_EXTRA in tools/screenshot_suite.sh) zusätzlich DE 1920x1080 und
#                  EN 1280x720 (M5.5-Fix-Runde, Zeitbudget ~25 min), Rendering-Spike.
#                  Pflicht vor jedem Commit/PR und in der CI.
#   ohne VERIFY_FULL (Schnellmodus, Standard für Zwischenprüfungen): Screenshots nur DE 1280x720,
#                  Rendering-Spike übersprungen. Alle Tests, Simulator, Smoke-Test, Benchmark laufen gleich.
#   SHOTS="frei_*,gelaende_*"  nur Screenshot-Zustände, deren Name auf eines der Muster passt.
#   BENCH_ALL=1    Ego-Benchmark (headless) mit allen Szenarien statt der Auswahl BENCH_ONLY
#                  (Zeitbudget ~25 min, M5.5-Fix-Runde; Messwerte entstehen ohnehin unter Xvfb).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
GODOT="${GODOT:-godot}"
STEP_TIMEOUT="${STEP_TIMEOUT:-900}"
VERIFY_FULL="${VERIFY_FULL:-0}"
SHOTS="${SHOTS:-}"
if [[ "$VERIFY_FULL" == "1" ]]; then SHOT_SIZES="1280x720,1920x1080"; SHOT_LOCALES="de,en"; else SHOT_SIZES="1280x720"; SHOT_LOCALES="de"; fi
# shot_wanted <name>: passt der Name auf SHOTS (leer = alle)?
shot_wanted() {
  [[ -z "$SHOTS" ]] && return 0
  local pat; IFS=',' read -ra _pats <<<"$SHOTS"
  for pat in "${_pats[@]}"; do [[ "$1" == $pat ]] && return 0; done
  return 1
}
LOG_DIR="build/logs"
SHOT_DIR="build/screenshots"
SPIKE="spikes/rendering"
SPIKE_OUT="$ROOT/build/spike"
ALLOWLIST="scripts/log_allowlist.txt"
NO_SHOTS=0
[[ "${1:-}" == "--no-screenshots" ]] && NO_SHOTS=1

mkdir -p "$LOG_DIR" "$SHOT_DIR"
touch build/.gdignore
FAILED=()
STEP_RESULTS=()

c_red=$'\e[31m'; c_grn=$'\e[32m'; c_ylw=$'\e[33m'; c_off=$'\e[0m'
[[ -t 1 ]] || { c_red=""; c_grn=""; c_ylw=""; c_off=""; }

record() { # name status
  STEP_RESULTS+=("$2  $1")
  [[ "$2" == FAIL ]] && FAILED+=("$1")
  case "$2" in
    OK) echo "${c_grn}[OK]${c_off}   $1" ;;
    FAIL) echo "${c_red}[FAIL]${c_off} $1" ;;
    *) echo "${c_ylw}[$2]${c_off} $1" ;;
  esac
}

# Fehlerzeilen im Log suchen; erlaubte Muster (eine Regex pro Zeile) ignorieren.
log_errors() { # logfile
  local pat='SCRIPT ERROR|^ERROR:|USER ERROR|Parse Error|PARSE_CHECK: konnte|PARSE_CHECK: Skript|SPIKE_TEST FEHLER|SPIKE_PICK: FEHLER|SMOKE FEHLER|CHECKPOINT FEHLER|^WARNING: .*res://(src|scenes|tools|test)/|^WARNING: .*res://[A-Za-z0-9_]+\.(gd|tscn)'
  if [[ -s "$ALLOWLIST" ]]; then
    grep -E "$pat" "$1" | grep -vEf <(grep -vE '^\s*(#|$)' "$ALLOWLIST") || true
  else
    grep -E "$pat" "$1" || true
  fi
}

run_step() { # name logfile -- command...
  local name="$1" log="$2"; shift 3
  timeout --kill-after=10 "$STEP_TIMEOUT" "$@" >"$log" 2>&1
  local code=$?
  [[ $code -eq 124 ]] && echo "TIMEOUT nach ${STEP_TIMEOUT}s" >>"$log"
  local errs; errs="$(log_errors "$log")"
  if [[ $code -ne 0 || -n "$errs" ]]; then
    record "$name (exit $code)" FAIL
    [[ -n "$errs" ]] && echo "$errs" | head -40 | sed 's/^/    /'
    [[ -z "$errs" ]] && tail -20 "$log" | sed 's/^/    /'
    return 1
  fi
  record "$name" OK
}

echo "== KAHLSCHLAG verify ($("$GODOT" --version 2>/dev/null)) =="

# 1. Import
run_step "1 Import" "$LOG_DIR/1_import.log" -- "$GODOT" --headless --audio-driver Dummy --import

# 2. Parse-Prüfung (Warnungen sind per project.godot als Fehler eingestuft)
run_step "2 Parse-Prüfung" "$LOG_DIR/2_parse.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/parse_check.gd

# 3. Linter / Formatter
if command -v gdlint >/dev/null && command -v gdformat >/dev/null; then
  mapfile -t GD_FILES < <(find src tools test spikes -name '*.gd' 2>/dev/null | sort)
  if [[ ${#GD_FILES[@]} -gt 0 ]]; then
    if gdlint "${GD_FILES[@]}" >"$LOG_DIR/3_lint.log" 2>&1 && gdformat --check "${GD_FILES[@]}" >>"$LOG_DIR/3_lint.log" 2>&1; then
      record "3 gdlint/gdformat" OK
    else
      record "3 gdlint/gdformat" FAIL; grep -vE '^Success|files? would be left unchanged' "$LOG_DIR/3_lint.log" | head -30 | sed 's/^/    /'
    fi
  else
    record "3 gdlint/gdformat (keine Dateien)" SKIP
  fi
else
  record "3 gdlint/gdformat (gdtoolkit fehlt: pip install 'gdtoolkit==4.*')" FAIL
fi

# 4. GUT-Tests
run_step "4 GUT-Tests" "$LOG_DIR/4_gut.log" -- "$GODOT" --headless --audio-driver Dummy -s res://addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
grep -E '^(Tests|Passing|Failing|Pending|Asserts)' "$LOG_DIR/4_gut.log" | sed 's/^/    /'

# 5. Balancing-Simulator (ab M1)
if [[ -f tools/balance_sim.gd ]]; then
  run_step "5 Balancing-Simulator" "$LOG_DIR/5_sim.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/balance_sim.gd
  grep -E '^SIM' "$LOG_DIR/5_sim.log" | sed 's/^/    /'
else
  record "5 Balancing-Simulator (ab M1)" SKIP
fi

# 6. Smoke-Test (ab M2)
if [[ -f tools/smoke_test.tscn ]]; then
  run_step "6 Smoke-Test" "$LOG_DIR/6_smoke.log" -- "$GODOT" --headless --audio-driver Dummy res://tools/smoke_test.tscn
  grep -E '^SMOKE' "$LOG_DIR/6_smoke.log" | sed "s|$ROOT/||; s/^/    /"
else
  record "6 Smoke-Test (ab M2)" SKIP
fi

# 6b. Ego-Benchmark (M2): kompletter Ablauf headless (Dummy-Renderer, fps bedeutungslos),
#     prüft nur, dass alle Szenarien laufen und die CSV vollständig ist.
BENCH_OUT="$ROOT/build/bench"
rm -rf "$BENCH_OUT"
# Je Fortbewegungsart und Lage ein Szenario (alle 35: BENCH_ALL=1).
BENCH_ONLY="${BENCH_ONLY:-foot_start,foot_felling,stream_2km,fly_1500m,fly_400km,lake_shore,drive_road,heli_low,front_crews_p10,foot_start_low,dozer_front,orbit}"
BENCH_ARGS=(--benchmark --bench-seconds=0.2 --quit-when-done --bench-out="$BENCH_OUT")
[[ "${BENCH_ALL:-0}" == "1" ]] || BENCH_ARGS+=(--bench-only="$BENCH_ONLY")
if run_step "6b Ego-Benchmark (headless, Ablauf)" "$LOG_DIR/6b_bench.log" -- \
  "$GODOT" --headless --audio-driver Dummy res://scenes/main.tscn -- "${BENCH_ARGS[@]}"; then
  BENCH_N=$(sed -n 's/^BENCH_SCENARIOS: \([0-9]\+\).*/\1/p' "$LOG_DIR/6b_bench.log" | tail -1)
  BENCH_ROWS=$(grep -c . "$BENCH_OUT/benchmark_latest.csv" 2>/dev/null) || BENCH_ROWS=0
  if [[ -z "$BENCH_N" || "$BENCH_ROWS" -ne $((BENCH_N + 1)) ]]; then
    record "6b Ego-Benchmark: CSV unvollständig (${BENCH_ROWS} Zeilen, erwartet $((${BENCH_N:-0} + 1)))" FAIL
  fi
fi
grep -E '^BENCH(:|_FILE)' "$LOG_DIR/6b_bench.log" | sed "s|$ROOT/||; s/^/    /"

# 7. Screenshots (Xvfb + opengl3 + Mesa llvmpipe)
if [[ $NO_SHOTS -eq 1 ]]; then
  record "7 Screenshots (--no-screenshots)" SKIP
elif ! command -v xvfb-run >/dev/null; then
  record "7 Screenshots (xvfb-run fehlt)" FAIL
else
  [[ -z "$SHOTS" ]] && rm -f "$SHOT_DIR"/*.png
  # Startbild (neues Spiel) nur DE 1280x720; das HUD in allen Größen/Sprachen zeigt hud_zu_fuss.
  SHOT_ARGS=(--scene=res://scenes/main.tscn --out="$SHOT_DIR/main" --sizes=1280x720 --locales=de)
  export LIBGL_ALWAYS_SOFTWARE=1
  run_step "7 Screenshots" "$LOG_DIR/7_shots.log" -- \
    xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --rendering-driver opengl3 --audio-driver Dummy res://tools/screenshot.tscn -- "${SHOT_ARGS[@]}"
  grep -E '^SCREENSHOT' "$LOG_DIR/7_shots.log" | sed 's/^/    /'
  if [[ -f tools/screenshot_suite.sh ]]; then
    # shellcheck disable=SC1091
    source tools/screenshot_suite.sh
  fi
fi

# 8. Rendering-Spike (M0.5, eigenes Godot-Projekt unter spikes/rendering, Wegwerf-Code)
if [[ "$VERIFY_FULL" != "1" ]]; then
  record "8 Rendering-Spike (Schnellmodus; VERIFY_FULL=1 für den vollen Lauf)" SKIP
elif [[ -f "$SPIKE/project.godot" ]]; then
  rm -rf "$SPIKE_OUT"; mkdir -p "$SPIKE_OUT"
  run_step "8a Spike: Import" "$LOG_DIR/8a_spike_import.log" -- "$GODOT" --headless --path "$SPIKE" --audio-driver Dummy --import
  run_step "8b Spike: Parse + Selbsttest" "$LOG_DIR/8b_spike_test.log" -- "$GODOT" --headless --path "$SPIKE" --audio-driver Dummy -s res://self_test.gd
  grep -E '^SPIKE_TEST' "$LOG_DIR/8b_spike_test.log" | sed 's/^/    /'
  # Kurzer headless Lauf: Aufbau + kompletter Benchmark-Durchlauf (Dummy-Renderer, fps bedeutungslos).
  if run_step "8c Spike: Headless-Benchmark" "$LOG_DIR/8c_spike_headless.log" -- \
    "$GODOT" --headless --path "$SPIKE" --audio-driver Dummy -- --benchmark --bench-seconds=0.2 --quit-when-done --out="$SPIKE_OUT/headless"; then
    # Erwartete Zeilenzahl = Kopf + vom Spike gemeldete Szenario-Anzahl (nicht hart codiert).
    BENCH_CSV="$SPIKE_OUT/headless/benchmark_latest.csv"
    BENCH_N=$(sed -n 's/^SPIKE_BENCH_SCENARIOS: \([0-9]\+\).*/\1/p' "$LOG_DIR/8c_spike_headless.log" | tail -1)
    BENCH_ROWS=$(grep -c . "$BENCH_CSV" 2>/dev/null) || BENCH_ROWS=0
    if grep -q '^SPIKE_BENCH: abgebrochen' "$LOG_DIR/8c_spike_headless.log"; then
      record "8c Spike: Benchmark abgebrochen" FAIL
    elif [[ -z "$BENCH_N" || ! -s "$BENCH_CSV" || "$BENCH_ROWS" -ne $((BENCH_N + 1)) ]]; then
      record "8c Spike: Benchmark-CSV fehlt/unvollständig (${BENCH_ROWS} Zeilen, erwartet $((${BENCH_N:-0} + 1)))" FAIL
    fi
  fi
  grep -E '^SPIKE(:|_BENCH_FILE)' "$LOG_DIR/8c_spike_headless.log" | sed 's/^/    /'
  rm -f "$SHOT_DIR"/spike_*.png
  if [[ $NO_SHOTS -eq 1 ]]; then
    record "8d Spike: Screenshots (--no-screenshots)" SKIP
  elif ! command -v xvfb-run >/dev/null; then
    record "8d Spike: Screenshots (xvfb-run fehlt)" FAIL
  else
    export LIBGL_ALWAYS_SOFTWARE=1
    run_step "8d Spike: Screenshots + Picking" "$LOG_DIR/8d_spike_shots.log" -- \
      xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path "$SPIKE" --rendering-driver opengl3 --audio-driver Dummy -- \
      --shots="$ROOT/$SHOT_DIR/spike_" --bench-seconds=0.3 --out="$SPIKE_OUT/xvfb"
    grep -E '^(SCREENSHOT|SPIKE_PICK)' "$LOG_DIR/8d_spike_shots.log" | sed "s|$ROOT/||; s/^/    /"
  fi
else
  record "8 Rendering-Spike (spikes/rendering fehlt)" SKIP
fi

echo
echo "== Zusammenfassung =="
printf '  %s\n' "${STEP_RESULTS[@]}"
if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "${c_red}VERIFY FEHLGESCHLAGEN: ${FAILED[*]}${c_off}"
  exit 1
fi
echo "${c_grn}VERIFY GRÜN${c_off}"

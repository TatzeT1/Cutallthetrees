#!/usr/bin/env bash
# Cut All the Trees (früher KAHLSCHLAG) – ein Befehl, ein Ergebnis (Plan 4.2).
# Nutzung: scripts/verify.sh [--no-screenshots]
# Umgebung: GODOT (Default: godot)
#   ohne VERIFY_FULL (Standardlauf, Zeitbudget <= 5 min, Pflicht vor jedem Commit/PR; User-Wunsch
#                  2026-11-30): Import, Parse, Lint, dann parallel GUT (in GUT_SHARDS Teilen),
#                  Balancing-Simulator und Smoke-Test, jeder Prozess mit eigenem user://
#                  (XDG_DATA_HOME). Ego-Benchmark und Rendering-Spike entfallen, Screenshots
#                  nur mit SHOTS (dann nur DE 1280x720).
#   VERIFY_FULL=1  voller Lauf (~25 min, CI und auf Anfrage, z. B. wenn der User ein Problem
#                  meldet): alles nacheinander, alle Screenshot-Zustände DE 1280x720, dazu die
#                  textlastigen UI-Zustände zusätzlich DE 1920x1080 und EN 1280x720, Benchmark, Spike.
#   VERIFY_PART=all|tests|bench|spike|shots  teilt den Lauf in Teile, jeder soll sicher < 12 min bleiben
#                  (Regel: kein Befehl > 15 min). Schritte 1-3 (Import, Parse, Lint) laufen in jedem Teil.
#                  import = nur Schritte 1-3 (kalter Erstimport in frischem Worktree dauert ~6 min);
#                  gut = GUT in GUT_SHARDS Teilen parallel (4); sim = Simulator, Smoke-Tests, Export-Ton parallel (5, 6, 6a, 6c, 6d);
#                  sim = Simulator (ein Prozess, alle Verhältnis-Checks), Smoke-Tests, Export-Ton parallel (Standardlauf/CI);
#                  sim_1 = Simulator Gruppe a (normal, nur Charakter, nur Automatik); sim_2 = Gruppe c (normal als Bezug, normal_ohne_gym,
#                  normal_ohne_boosts); sim_3 = Gruppe b (aktiv, idle, ungeschickt, werkmuffel mit Seed-Streuung);
#                  sim_4 = Smoke-Tests (6, 6a, 6d) und Export-Ton (6c). sim brauchte zuletzt 890 s (Limit 900), daher die Teile.
#                  tests = gut + sim zusammen (Standardlauf-Form; auf einem ausgelasteten PC > 12 min);
#                  bench = Ego-Benchmark (6b, BENCH_ALL=1 für alle Szenarien); spike = Rendering-Spike (8);
#                  shots = Screenshots (7, mit SHOT_SHARD). all = bisheriges Verhalten (voller Lauf nacheinander).
#                  scripts/verify_full_parts.sh ruft alle Teile nacheinander mit timeout 900 auf.
#   SHOT_SHARD=i/n  nur der i-te von n Teilen der Screenshot-Zustände (Zuordnung stabil per Hash des Namens).
#   SHOTS="frei_*,gelaende_*"  nur Screenshot-Zustände, deren Name auf eines der Muster passt.
#   BENCH_ALL=1    Ego-Benchmark (headless) mit allen Szenarien statt der Auswahl BENCH_ONLY
#                  (Zeitbudget ~25 min, M5.5-Fix-Runde; Messwerte entstehen ohnehin unter Xvfb).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# Windows (Git Bash, lokaler PC des Users, ab 2026-12-01): kein Xvfb, Screenshots laufen in einem
# echten Fenster auf der GPU; user:// liegt unter %APPDATA% statt XDG_DATA_HOME.
IS_WINDOWS=0
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) IS_WINDOWS=1 ;; esac
if [[ -z "${GODOT:-}" && $IS_WINDOWS -eq 1 ]] && ! command -v godot >/dev/null; then
  for _g in "${LOCALAPPDATA:-}/Programs/Godot/Godot_v4.7.2-stable_win64_console.exe" "$ROOT/.godot_bin/Godot_v4.7.2-stable_win64_console.exe"; do
    [[ -f "$_g" ]] && { GODOT="$_g"; break; }
  done
fi
GODOT="${GODOT:-godot}"
if [[ $IS_WINDOWS -eq 1 ]]; then DISPLAY_RUN=(); else DISPLAY_RUN=(xvfb-run -a -s "-screen 0 1920x1080x24"); fi
have_display() { [[ $IS_WINDOWS -eq 1 ]] || command -v xvfb-run >/dev/null; }
STEP_TIMEOUT="${STEP_TIMEOUT:-900}"
VERIFY_FULL="${VERIFY_FULL:-0}"
VERIFY_PART="${VERIFY_PART:-all}"
SHOT_SHARD="${SHOT_SHARD:-}"
case "$VERIFY_PART" in all|import|tests|gut|sim|sim_1|sim_2|sim_3|sim_4|bench|spike|shots) ;; *) echo "VERIFY_PART unbekannt: $VERIFY_PART (all|import|tests|gut|sim|sim_1|sim_2|sim_3|sim_4|bench|spike|shots)" >&2; exit 2 ;; esac
SHOTS="${SHOTS:-}"
# Standardlauf: nur DE 1280x720; SHOT_SIZES/SHOT_LOCALES lassen sich setzen (z. B. für EN-Texte:
# SHOT_LOCALES=de,en SHOT_SIZES=1280x720,1920x1080 SHOTS="hud_zu_fuss,…" scripts/verify.sh).
if [[ "$VERIFY_FULL" == "1" ]]; then SHOT_SIZES="1280x720,1920x1080"; SHOT_LOCALES="de,en"; else SHOT_SIZES="${SHOT_SIZES:-1280x720}"; SHOT_LOCALES="${SHOT_LOCALES:-de}"; fi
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
  local pat='SCRIPT ERROR|^ERROR:|USER ERROR|Parse Error|PARSE_CHECK: konnte|PARSE_CHECK: Skript|SPIKE_TEST FEHLER|SPIKE_PICK: FEHLER|SMOKE FEHLER|CHECKPOINT FEHLER|EXPORT_AUDIO FEHLER|^WARNING: .*res://(src|scenes|tools|test)/|^WARNING: .*res://[A-Za-z0-9_]+\.(gd|tscn)'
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

echo "== Cut All the Trees verify ($("$GODOT" --version 2>/dev/null)) =="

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

# 3b. Code-Karte aktuell? (docs/CODEMAP.md; ohne Python nur Warnung)
PY=""
for cand in python3 python; do
  command -v "$cand" >/dev/null && "$cand" -c "import sys" >/dev/null 2>&1 && { PY="$cand"; break; }
done
if [[ -z "$PY" ]]; then
  record "3b Code-Karte (Python fehlt: Warnung, kein Fehler)" WARN
elif "$PY" tools/codemap.py --check >"$LOG_DIR/3b_codemap.log" 2>&1; then
  record "3b Code-Karte aktuell" OK
else
  record "3b Code-Karte veraltet: tools/codemap.py ausführen" FAIL; head -5 "$LOG_DIR/3b_codemap.log" | sed 's/^/    /'
fi

# 4.–6. Standardlauf: GUT in Teilen, Simulator und Smoke-Test parallel.
GUT_SHARDS="${GUT_SHARDS:-3}"
[[ "$VERIFY_PART" == "gut" ]] && GUT_SHARDS="${GUT_SHARDS_GUT:-5}"
# Schwere Testdateien (Sekunden, Stand 2026-11-30) für die Verteilung; alle anderen zählen 1.
declare -A GUT_WEIGHT=([test_game_world.gd]=95 [test_checkpoints.gd]=32 [test_fleet_world.gd]=26
  [test_crews_world.gd]=26 [test_finale_ui.gd]=25 [test_satire_ui.gd]=25 [test_playthrough.gd]=19
  [test_skill_tree.gd]=12 [test_main_menu.gd]=8)
# run_bg <name> <logfile> -- command...: startet einen Schritt im Hintergrund mit eigenem user://.
BG_NAMES=(); BG_LOGS=(); BG_PIDS=()
run_bg() {
  local name="$1" log="$2"; shift 3
  local xdg="$ROOT/build/tmp/xdg_${#BG_PIDS[@]}"
  rm -rf "$xdg"; mkdir -p "$xdg"
  ( export XDG_DATA_HOME="$xdg"; [[ $IS_WINDOWS -eq 1 ]] && export APPDATA="$(cygpath -w "$xdg")"; timeout --kill-after=10 "$STEP_TIMEOUT" "$@" >"$log" 2>&1
    code=$?; [[ $code -eq 124 ]] && echo "TIMEOUT nach ${STEP_TIMEOUT}s" >>"$log"; exit $code ) &
  BG_NAMES+=("$name"); BG_LOGS+=("$log"); BG_PIDS+=($!)
}
# finish_bg: wartet auf alle Hintergrund-Schritte und wertet sie wie run_step aus.
finish_bg() {
  local k code errs
  for k in "${!BG_PIDS[@]}"; do
    wait "${BG_PIDS[$k]}"; code=$?
    errs="$(log_errors "${BG_LOGS[$k]}")"
    if [[ $code -ne 0 || -n "$errs" ]]; then
      record "${BG_NAMES[$k]} (exit $code)" FAIL
      [[ -n "$errs" ]] && echo "$errs" | head -40 | sed 's/^/    /'
      [[ -z "$errs" ]] && tail -20 "${BG_LOGS[$k]}" | sed 's/^/    /'
    else
      record "${BG_NAMES[$k]}" OK
    fi
  done
}
bench_step() {
  # 6b. Ego-Benchmark (M2): kompletter Ablauf headless (Dummy-Renderer, fps bedeutungslos),
  #     prüft nur, dass alle Szenarien laufen und die CSV vollständig ist.
  BENCH_OUT="$ROOT/build/bench"
  rm -rf "$BENCH_OUT"
  # Je Fortbewegungsart und Lage ein Szenario, dazu das Werk (alle: BENCH_ALL=1).
  BENCH_ONLY="${BENCH_ONLY:-foot_start,foot_felling,stream_2km,fly_1500m,fly_400km,lake_shore,drive_road,heli_low,front_crews_p10,foot_start_low,dozer_front,orbit,factory_walk,factory_max,foot_night,walk_rain,foot_storm,factory_night}"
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
  grep -E '^BENCH(:|_FILE|_FACTORY)' "$LOG_DIR/6b_bench.log" | sed "s|$ROOT/||; s/^/    /"
}
# 6c. Export-Ton (Playtest-Runde 2, Paket A): Linux-Paket als ZIP exportieren und prüfen, dass
#     alle Dateien des Motortons darin liegen (User 2026-11-30: „beim Fahren höre ich nichts“).
# Eindeutiger Name je Lauf (PID), damit parallele Läufe/Worktrees sich nicht überschreiben.
EXPORT_CHECK="$ROOT/build/tmp/export_check_$$.zip"
EXPORT_AUDIO_CMD=(bash -c "rm -f '$EXPORT_CHECK' && mkdir -p '$ROOT/build/tmp' && '$GODOT' --headless --audio-driver Dummy --export-pack Linux '$EXPORT_CHECK' && '$GODOT' --headless --audio-driver Dummy -s res://tools/check_export_audio.gd -- '$EXPORT_CHECK'; code=\$?; rm -f '$EXPORT_CHECK'; exit \$code")
if [[ "$VERIFY_PART" == "shots" || "$VERIFY_PART" == "bench" || "$VERIFY_PART" == "spike" || "$VERIFY_PART" == "import" ]]; then
  record "4-6 Tests (VERIFY_PART=$VERIFY_PART: im Teil tests)" SKIP
elif [[ "$VERIFY_FULL" == "1" && "$VERIFY_PART" == "all" ]]; then
# 4. GUT-Tests
run_step "4 GUT-Tests" "$LOG_DIR/4_gut.log" -- "$GODOT" --headless --audio-driver Dummy -s res://addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
grep -E '^(Tests|Passing|Failing|Pending|Asserts)' "$LOG_DIR/4_gut.log" | sed 's/^/    /'

# 5. Balancing-Simulator (ab M1)
if [[ -f tools/balance_sim.gd ]]; then
  run_step "5 Balancing-Simulator" "$LOG_DIR/5_sim.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/balance_sim.gd
  grep -E '^SIM' "$LOG_DIR/5_sim.log" 2>/dev/null | sed 's/^/    /'
else
  record "5 Balancing-Simulator (ab M1)" SKIP
fi

# 6. Smoke-Test (ab M2)
if [[ -f tools/smoke_test.tscn ]]; then
  run_step "6 Smoke-Test" "$LOG_DIR/6_smoke.log" -- "$GODOT" --headless --audio-driver Dummy res://tools/smoke_test.tscn
  grep -E '^SMOKE' "$LOG_DIR/6_smoke.log" 2>/dev/null | sed "s|$ROOT/||; s/^/    /"
else
  record "6 Smoke-Test (ab M2)" SKIP
fi

# 6a. Smoke-Test der Fabrik F3 (M5.9 Paket D): Annahme, Säge, Lager, Heizwerk, Verkauf, Lkw.
if [[ -f tools/smoke_factory.gd ]]; then
  run_step "6a Smoke Fabrik F3" "$LOG_DIR/6a_smoke_factory.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/smoke_factory.gd
  grep -E '^SMOKE FABRIK' "$LOG_DIR/6a_smoke_factory.log" | sed 's/^/    /'
fi

# 6d. Smoke-Test des Bau-Modus (M5.9 Paket UI): B, Hotbar, Ghost, Setzen, Band ziehen, Undo, Karte.
if [[ -f tools/smoke_build.tscn ]]; then
  run_step "6d Smoke Bau-Modus" "$LOG_DIR/6d_smoke_build.log" -- "$GODOT" --headless --audio-driver Dummy res://tools/smoke_build.tscn
  grep -E '^SMOKE BAU' "$LOG_DIR/6d_smoke_build.log" | sed 's/^/    /'
fi

bench_step
run_step "6c Export-Ton (Paket)" "$LOG_DIR/6c_export_audio.log" -- "${EXPORT_AUDIO_CMD[@]}"
grep -E '^EXPORT_AUDIO: alle' "$LOG_DIR/6c_export_audio.log" 2>/dev/null | sed 's/^/    /'

else
  mapfile -t GUT_FILES < <(find test -name 'test_*.gd' | sort)
  declare -a SHARD_LIST SHARD_LOAD
  for ((n = 0; n < GUT_SHARDS; n++)); do SHARD_LIST[n]=""; SHARD_LOAD[n]=0; done
  # Gierig: schwerste Datei zuerst in den leichtesten Teil.
  mapfile -t GUT_SORTED < <(for f in "${GUT_FILES[@]}"; do echo "${GUT_WEIGHT[$(basename "$f")]:-1} $f"; done | sort -rn)
  for row in "${GUT_SORTED[@]}"; do
    w="${row%% *}"; f="${row#* }"; best=0
    for ((n = 1; n < GUT_SHARDS; n++)); do (( SHARD_LOAD[n] < SHARD_LOAD[best] )) && best=$n; done
    SHARD_LIST[best]+="${SHARD_LIST[best]:+,}res://$f"; SHARD_LOAD[best]=$(( SHARD_LOAD[best] + w ))
  done
  DO_GUT=1; DO_SIM=1; DO_SIMFULL=1; DO_SMOKE=1; declare -A DO_SIMG=()
  [[ "$VERIFY_PART" == "gut" ]] && DO_SIM=0
  [[ "$VERIFY_PART" == sim* ]] && DO_GUT=0
  case "$VERIFY_PART" in
    sim_1) DO_SIMFULL=0; DO_SMOKE=0; DO_SIMG[a]=1 ;;
    sim_2) DO_SIMFULL=0; DO_SMOKE=0; DO_SIMG[c]=1 ;;
    sim_3) DO_SIMFULL=0; DO_SMOKE=0; DO_SIMG[b]=1 ;;
    sim_4) DO_SIMFULL=0 ;;
  esac
  for ((n = 0; n < GUT_SHARDS && DO_GUT == 1; n++)); do
    run_bg "4 GUT-Tests (Teil $((n + 1))/$GUT_SHARDS)" "$LOG_DIR/4_gut_$n.log" -- "$GODOT" --headless --audio-driver Dummy \
      -s res://addons/gut/gut_cmdln.gd -gconfig= -gtest="${SHARD_LIST[n]}" -gprefix=test_ -gsuffix=.gd -gexit -glog=1 -gpre_run_script=res://test/helpers/pre_run.gd
  done
  if [[ $DO_SIM -eq 1 ]]; then
  rm -f "$LOG_DIR"/5_sim.log "$LOG_DIR"/5_sim_[abc].log
  if [[ -f tools/balance_sim.gd ]]; then
    [[ $DO_SIMFULL -eq 1 ]] && run_bg "5 Balancing-Simulator" "$LOG_DIR/5_sim.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/balance_sim.gd
    for g in a b c; do
      [[ "${DO_SIMG[$g]:-0}" -eq 1 ]] && run_bg "5 Balancing-Simulator (Gruppe $g)" "$LOG_DIR/5_sim_$g.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/balance_sim.gd -- --group=$g
    done
  fi
  if [[ $DO_SMOKE -eq 1 ]]; then
  [[ -f tools/smoke_test.tscn ]] && run_bg "6 Smoke-Test" "$LOG_DIR/6_smoke.log" -- "$GODOT" --headless --audio-driver Dummy res://tools/smoke_test.tscn
  [[ -f tools/smoke_factory.gd ]] && run_bg "6a Smoke Fabrik F3" "$LOG_DIR/6a_smoke_factory.log" -- "$GODOT" --headless --audio-driver Dummy -s res://tools/smoke_factory.gd
  [[ -f tools/smoke_build.tscn ]] && run_bg "6d Smoke Bau-Modus" "$LOG_DIR/6d_smoke_build.log" -- "$GODOT" --headless --audio-driver Dummy res://tools/smoke_build.tscn
  run_bg "6c Export-Ton (Paket)" "$LOG_DIR/6c_export_audio.log" -- "${EXPORT_AUDIO_CMD[@]}"
  fi
  fi
  finish_bg
  for ((n = 0; n < GUT_SHARDS && DO_GUT == 1; n++)); do cat "$LOG_DIR/4_gut_$n.log"; done | awk '/^(Tests|Passing Tests|Failing Tests|Asserts) /{k=$0; sub(/[ \t]+[0-9]+[ \t]*$/, "", k); v[k]+=$NF} END {for (k in v) printf "    %-20s%d\n", k, v[k]}' | sort
  cat "$LOG_DIR"/5_sim.log "$LOG_DIR"/5_sim_[abc].log 2>/dev/null | grep -E '^SIM' | sed 's/^/    /'
  grep -E '^SMOKE' "$LOG_DIR/6_smoke.log" 2>/dev/null | sed "s|$ROOT/||; s/^/    /"
  grep -E '^SMOKE FABRIK' "$LOG_DIR/6a_smoke_factory.log" 2>/dev/null | sed 's/^/    /'
  grep -E '^SMOKE BAU' "$LOG_DIR/6d_smoke_build.log" 2>/dev/null | sed 's/^/    /'
  grep -E '^EXPORT_AUDIO: alle' "$LOG_DIR/6c_export_audio.log" 2>/dev/null | sed 's/^/    /'
  record "6b Ego-Benchmark (nicht im Teil tests; VERIFY_PART=bench oder VERIFY_FULL=1 VERIFY_PART=all)" SKIP
fi
[[ "$VERIFY_PART" == "bench" ]] && bench_step

# 7. Screenshots (Vulkan: lokale GPU bzw. Mesa lavapipe unter Xvfb); im Standardlauf nur mit SHOTS.
if [[ $NO_SHOTS -eq 1 ]]; then
  record "7 Screenshots (--no-screenshots)" SKIP
elif [[ "$VERIFY_PART" != "all" && "$VERIFY_PART" != "shots" ]]; then
  record "7 Screenshots (VERIFY_PART=$VERIFY_PART: im Teil shots)" SKIP
elif [[ "$VERIFY_FULL" != "1" && -z "$SHOTS" ]]; then
  record "7 Screenshots (Standardlauf; SHOTS=... oder VERIFY_FULL=1)" SKIP
elif ! have_display; then
  record "7 Screenshots (xvfb-run fehlt)" FAIL
else
  [[ -z "$SHOTS" ]] && rm -f "$SHOT_DIR"/*.png
  # Startbild (neues Spiel) nur DE 1280x720; das HUD in allen Größen/Sprachen zeigt hud_zu_fuss.
  SHOT_ARGS=(--scene=res://scenes/main.tscn --out="$SHOT_DIR/main" --sizes=1280x720 --locales=de)
  [[ $IS_WINDOWS -eq 1 ]] || export LIBGL_ALWAYS_SOFTWARE=1
  if [[ -z "$SHOT_SHARD" || "$SHOT_SHARD" == 1/* ]]; then
    run_step "7 Screenshots" "$LOG_DIR/7_shots.log" -- \
      "${DISPLAY_RUN[@]}" "$GODOT" --rendering-driver vulkan --audio-driver Dummy res://tools/screenshot.tscn -- "${SHOT_ARGS[@]}"
    grep -E '^SCREENSHOT' "$LOG_DIR/7_shots.log" | sed 's/^/    /'
  fi
  if [[ -f tools/screenshot_suite.sh ]]; then
    # shellcheck disable=SC1091
    source tools/screenshot_suite.sh
  fi
fi

# 8. Rendering-Spike (M0.5, eigenes Godot-Projekt unter spikes/rendering, Wegwerf-Code)
if [[ "$VERIFY_PART" != "spike" && ( "$VERIFY_FULL" != "1" || "$VERIFY_PART" != "all" ) ]]; then
  record "8 Rendering-Spike (nur VERIFY_PART=spike oder VERIFY_FULL=1 VERIFY_PART=all)" SKIP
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
  elif ! have_display; then
    record "8d Spike: Screenshots (xvfb-run fehlt)" FAIL
  else
    [[ $IS_WINDOWS -eq 1 ]] || export LIBGL_ALWAYS_SOFTWARE=1
    run_step "8d Spike: Screenshots + Picking" "$LOG_DIR/8d_spike_shots.log" -- \
      "${DISPLAY_RUN[@]}" "$GODOT" --path "$SPIKE" --rendering-driver opengl3 --audio-driver Dummy -- \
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

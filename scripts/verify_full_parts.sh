#!/usr/bin/env bash
# Voller Lauf in Teilen (Regel: kein Befehl > 15 min). Ruft scripts/verify.sh je Teil nacheinander
# mit timeout 900 im Vordergrund auf, schreibt build/verify_parts/<teil>.log und druckt am Ende eine Tabelle.
# Nutzung: scripts/verify_full_parts.sh [teil...]   (Default: import gut sim bench spike shots_1 ... shots_N)
#   VERIFY_SHOT_SHARDS=n  Zahl der Screenshot-Teile (Default 4), "shots_i" = SHOT_SHARD i/n
#   PART_TIMEOUT=900      Zeitlimit je Teil in Sekunden
# Hinweis: Das Werkzeug-Zeitlimit des Aufrufers muss >= Summe aller Teile sein; sonst Teile einzeln
# aufrufen (z. B. scripts/verify_full_parts.sh tests).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
N="${VERIFY_SHOT_SHARDS:-4}"
PART_TIMEOUT="${PART_TIMEOUT:-900}"
OUT="build/verify_parts"
mkdir -p "$OUT"
PARTS=("$@")
if [[ ${#PARTS[@]} -eq 0 ]]; then
  PARTS=(import gut sim_1 sim_2 sim_3 sim_4 bench spike)
  for ((i = 1; i <= N; i++)); do PARTS+=("shots_$i"); done
fi
ROWS=(); BAD=0
for p in "${PARTS[@]}"; do
  log="$OUT/$p.log"; t0=$SECONDS
  case "$p" in
    shots_*) env VERIFY_FULL=1 VERIFY_PART=shots SHOT_SHARD="${p#shots_}/$N" timeout --kill-after=10 "$PART_TIMEOUT" scripts/verify.sh >"$log" 2>&1 ;;
    import|tests|gut|sim|sim_1|sim_2|sim_3|sim_4|bench|spike) env VERIFY_FULL=1 VERIFY_PART="$p" timeout --kill-after=10 "$PART_TIMEOUT" scripts/verify.sh >"$log" 2>&1 ;;
    *) echo "unbekannter Teil: $p" >"$log"; false ;;
  esac
  code=$?; dt=$((SECONDS - t0))
  [[ $code -eq 124 ]] && echo "TIMEOUT nach ${PART_TIMEOUT}s" >>"$log"
  if [[ $code -eq 0 ]]; then st="gruen"; else st="ROT (exit $code)"; BAD=1; fi
  ROWS+=("$(printf '%-10s %-16s %4ds  %s' "$p" "$st" "$dt" "$log")")
  echo "${ROWS[-1]}"
done
echo
echo "== verify_full_parts =="
printf '  %s\n' "${ROWS[@]}"
[[ $BAD -eq 0 ]] && echo "ALLE TEILE GRUEN" || echo "MINDESTENS EIN TEIL ROT"
exit $BAD

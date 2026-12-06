---
name: integrieren
description: Fertige Agenten-Branches in integration/next zusammenführen, prüfen, Windows-exe (normal + Debug) bauen und PR-Text pro Meilenstein schreiben. Nutzen, wenn ein Branch fertig ist oder eine neue exe gebraucht wird.
---

# Integrieren, prüfen, exe bauen

Alle Befehle in **Git Bash** im Repo-Ordner. Regeln aus `CLAUDE.md` gelten (kein Force-Push, LF, Dateilimit 1000 Zeilen).

## 1. Zusammenführen
1. `git checkout integration/next && git status --short` – Arbeitskopie muss sauber sein.
2. `git merge --no-ff <branch>`; Konflikte so lösen, dass **beide Absichten** erhalten bleiben.
   - `data/balance.json`, `data/i18n/strings.csv`, `docs/PLAN.md`: beide Seiten behalten.
   - Spielstand-Migrationen beider Seiten verketten, `SAVE_VERSION` ggf. erhöhen.
3. CRLF normalisieren: `git ls-files -m | xargs -r sed -i 's/\r$//'`.
4. Checkpoints neu erzeugen, wenn Balancing oder Leiter sich ändern:
   `"$GODOT" --headless -s res://tools/make_checkpoints.gd`.
5. Code-Karte neu erzeugen und mitcommitten: `python tools/codemap.py` (sonst schlägt verify Schritt 3b fehl).

## 2. Prüfen
- Lokal (Pflicht vor jedem Commit): `STEP_TIMEOUT=4800 SHOTS="<nur betroffene Zustände>" scripts/verify.sh`.
  Bei vielen parallelen Agenten ist der PC langsam: nur die eigenen Screenshot-Zustände rendern.
- Voller Lauf lokal nur auf Anfrage und nur in Teilen (kein Befehl > 15 min): `scripts/verify_full_parts.sh`
  (import, gut, sim_1..4, bench, spike, shots_1..4, je `timeout 900`, Logs in `build/verify_parts/`, Tabelle am Ende).
  Einzelne Teile: `scripts/verify_full_parts.sh tests bench`. Nie `VERIFY_FULL=1 scripts/verify.sh` in einem Befehl.
- Danach den Branch pushen (kein Force). Die GitHub-CI läuft auf jedem Push mit `VERIFY_FULL=1`
  (alle Screenshots, Spike). Ergebnis mit `gh run list --branch <branch> -L 1` prüfen
  (`export PATH="$PATH:/c/Program Files/GitHub CLI"`).
- Screenshots aus `build/screenshots/` mit dem Read-Tool streng ansehen (AAA-Anspruch).

## 3. exe bauen (normal + Debug)
```bash
G="$LOCALAPPDATA/Programs/Godot/Godot_v4.7.2-stable_win64_console.exe"
mkdir -p build/export/windows build/export/windows_debug
"$G" --headless --export-release "Windows Desktop" build/export/windows/kahlschlag.exe
"$G" --headless --export-debug   "Windows Desktop" build/export/windows_debug/kahlschlag_debug.exe
```
Debug-exe: F3 FPS-Anzeige, F4 Debug-/Cheat-Menü. Dem User beide Pfade nennen.

## 4. PR pro Meilenstein
Nur ein PR pro Meilenstein, Text auf Deutsch: Was drin ist, Abnahme-Checkliste aus `docs/PLAN.md`
Abschnitt 5 (offene Punkte ehrlich als `[ ]`), Playtest-Fragen. Vorlage: `build/PR_M5.8.md`.
Abweichungen vom Plan in den Änderungslog von `docs/PLAN.md`.

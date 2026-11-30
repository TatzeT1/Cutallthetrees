# Cut All the Trees

(Arbeitstitel bis M5.7: KAHLSCHLAG; Dateinamen wie `kahlschlag.exe` und der Spielstand-Ordner `app_userdata\KAHLSCHLAG` bleiben.)

Satirisches 3D-Incremental-Game (Godot 4.7.2): Rode den Amazonas – 390 Milliarden Bäume.
Plan und Arbeitsweise: [`docs/PLAN.md`](docs/PLAN.md), Konventionen: [`CLAUDE.md`](CLAUDE.md).

## Spielen
- **Build:** GitHub → Actions → letzter grüner Lauf → Artefakt `kahlschlag-windows` (bzw. `-linux`, `-macos`) herunterladen, entpacken, starten.
- **Editor:** Godot 4.7.2 (Standard, nicht .NET) öffnen → Projekt importieren → F5.
- **Debug-Build (ab M2):** Artefakt `kahlschlag-windows-debug` → `kahlschlag_debug.exe`. **F3** öffnet das Debug-Menü: Kapital ×10, Zeit vorspulen (+1 min/+10 min/+1 h) und Zeitraffer ×10/×100, nächste Produzenten- bzw. Aufstiegsstufe, **Checkpoints P3 und P5** laden, eigener Slot, zurück zum Spielstand, Telemetrie an/aus. Eine Checkpoint-Partie speichert nie, der eigene Spielstand bleibt erhalten. Im Editor (F5) ist das Menü ebenfalls da, im normalen Build nicht.
- **Telemetrie (ab M2):** lokale CSV pro Spielsitzung unter `%APPDATA%\Godot\app_userdata\KAHLSCHLAG\telemetry\` (Linux: `~/.local/share/Godot/app_userdata/KAHLSCHLAG/telemetry/`): Zeitstempel, Käufe, Ereignisse, alle 30 s Rate, Kapital und Fortschritt. Nichts wird übertragen; nach einem Playtest bitte die neueste Datei schicken. Standardmäßig an; abschalten lässt sie sich im Debug-Menü (die Einstellung gilt dann auch für den normalen Build).
- **Ego-Benchmark (ab M2):** `benchmark_starten.bat` neben `kahlschlag.exe` (oder `kahlschlag.exe -- --benchmark`), Ergebnis in `...\KAHLSCHLAG\benchmark\benchmark_latest.txt`.
- **Rendering-Spike (M0.5):** Artefakt `spike-rendering-windows` → `benchmark_starten.bat`. Anleitung und welche Werte zurückzumelden sind: [`spikes/rendering/README.md`](spikes/rendering/README.md).

## Entwickeln
```bash
scripts/verify.sh            # Import, Parse-Prüfung, Linter, Tests, Simulator, Smoke-Test, Screenshots
scripts/verify.sh --no-screenshots
```
Checkpoints nach Änderungen an `data/balance.json` neu erzeugen (ein GUT-Test meldet veraltete Dateien):
`godot --headless -s res://tools/make_checkpoints.gd` (Prüfen ohne Schreiben: `-- --check`).
Smoke-Test einzeln: `godot --headless --audio-driver Dummy res://tools/smoke_test.tscn`,
Screenshot-Suite einzeln: `bash tools/screenshot_suite.sh` (unter Linux mit `xvfb-run`).

Benötigt: `godot` 4.7.2 im PATH (oder `GODOT=/pfad/zu/godot`), `xvfb-run` + Mesa, `pip install "gdtoolkit==4.*"`.
Einrichtung eines frischen Linux-Containers: `scripts/setup_env.sh`.

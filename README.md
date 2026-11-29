# KAHLSCHLAG

Satirisches 3D-Incremental-Game (Godot 4.7.2): Rode den Amazonas – 390 Milliarden Bäume.
Plan und Arbeitsweise: [`docs/PLAN.md`](docs/PLAN.md), Konventionen: [`CLAUDE.md`](CLAUDE.md).

## Spielen
- **Build:** GitHub → Actions → letzter grüner Lauf → Artefakt `kahlschlag-windows` (bzw. `-linux`, `-macos`) herunterladen, entpacken, starten.
- **Editor:** Godot 4.7.2 (Standard, nicht .NET) öffnen → Projekt importieren → F5.
- **Rendering-Spike (M0.5):** Artefakt `spike-rendering-windows` → `benchmark_starten.bat`. Anleitung und welche Werte zurückzumelden sind: [`spikes/rendering/README.md`](spikes/rendering/README.md).

## Entwickeln
```bash
scripts/verify.sh            # Import, Parse-Prüfung, Linter, Tests, Simulator, Smoke-Test, Screenshots
scripts/verify.sh --no-screenshots
```
Benötigt: `godot` 4.7.2 im PATH (oder `GODOT=/pfad/zu/godot`), `xvfb-run` + Mesa, `pip install "gdtoolkit==4.*"`.
Einrichtung eines frischen Linux-Containers: `scripts/setup_env.sh`.

# Code-Karte (generiert: `python tools/codemap.py`; nicht von Hand ändern)

Architektur in Kürze (Godot 4.7.2, GDScript, statisch typisiert):
- `src/core/` = reine Logik (`RefCounted`), keine Nodes/Szenen. Hier liegen Regeln, Zustand, Defs und fast alle Tests.
- `src/world/` = 3D-Ansicht (Nodes, Meshes, Kamera). `src/world/base/` = Basis-Stationen (Kasino, Gym, Hand-Stationen, Teleporter).
- `src/ui/` = Control-Overlays/HUD/Menüs. `src/autoload/` = GameManager, SaveManager, AudioManager.
- `src/main.gd` = Hauptszene (Laden, Welt+UI verbinden). `SceneHost` zeigt je Spieler Basis (`BaseWorld`) oder Welt (`GameWorld`).
- Befehle: Welt/UI -> `GameManager.submit()` -> `GameSession.apply(cmd: Dictionary) -> CommandResult`; Befehle baut `GameCommand`
  (JSON-taugliche Dictionaries), Fach-Befehle in `*_commands.gd` / `*_command.gd`. Zustand: `GameState` (+ `*_state.gd`).
- Daten: nur `data/balance.json`, geladen/validiert von `Defs` (`DefsReader`-Kette; Teile in `defs_*.gd`). Texte nur als Keys in `data/i18n/strings.csv`.
- Spielstand: nur JSON über `SaveCodec` (Versionen/Migration), Dateizugriff in `SaveStore`/`SaveManager`.
- `tools/` = verify-Helfer: `balance_*` (Simulator), `smoke_*`, `screenshot_*`, `parse_check.gd`, Asset-/Audio-Generatoren. `scripts/verify.sh` = Prüflauf.
- `test/unit/test_*.gd` = GUT-Tests (je Core-Datei meist ein Test), `test/helpers/` = Fixtures. Dateilimit 1000 Zeilen.
- Suchtipp: erst Index am Ende (Thema -> Dateien), dann Datei öffnen; `src/core/<thema>_*.gd` + `src/world/<thema>_*.gd` + `src/ui/<thema>_*.gd` gehören meist zusammen.

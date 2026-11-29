# Rendering – Messwerte je Aufstiegsstufe (M3)

Stand: 2026-11-28 (M3 Teil D). Quelle: Ego-Benchmark (`kahlschlag -- --benchmark`,
`src/world/ego_benchmark.gd`, Szenarien in `src/world/benchmark_run.gd`).

## Wie gemessen wurde

- Container ohne GPU: Mesa **llvmpipe** (Software-Rasterizer) unter Xvfb, Compatibility-Renderer
  (OpenGL 3), Fenster 1600 × 900, 2 s Messzeit je Szenario plus 1 s Aufwärmen:
  ```
  LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
    --resolution 1600x900 res://scenes/main.tscn -- --benchmark --bench-seconds=2 --quit-when-done
  ```
- **Dreiecke und Draw-Calls** stammen aus `Viewport.get_render_info` (sichtbar bzw. Schattenpass)
  und hängen nicht von der GPU ab. Sie sind die belastbare Größe dieser Messung.
- **fps sind unter llvmpipe bedeutungslos** (Plan 1.4). Die echte Bildrate misst der User lokal
  (Playtest #2); der Benchmark läuft auf jedem Rechner mit `benchmark_starten.bat` und dauert
  mit 31 Szenarien gut 3 Minuten (5 s je Szenario).
- Die Kamera dreht sich je Szenario einmal im Kreis; die Werte sind Mittelwerte über alle
  Blickrichtungen. Start/Mitte/Ende einer Stufe entsprechen der Screenshot-Serie bei
  0/50/100 % sichtbar gefälltem Anteil (`ForestMapping.felled_at_progress`).
- Headless (verify.sh Schritt 6b) läuft derselbe Ablauf nur als Funktionstest; dort meldet der
  Dummy-Renderer keine Dreiecke.

## Budget (Plan 3.4)

- ≤ **3 Mio. sichtbare Dreiecke** je Bild. **Wir zählen den Schattenpass mit** (sichtbar + Schatten ≤ 3 Mio.): Auf der Ziel-Hardware (Iris Xe) kostet jedes Dreieck im Schattenpass Vertex-Arbeit wie im Hauptpass. Plan 3.4 nennt nur „sichtbar“; die strengere Lesart steht im Änderungslog von `docs/PLAN.md`.
- Fern-LOD ≤ 60–100 Dreiecke je Baum bzw. Gruppe
- Schatten nur im Nahbereich
- Ziel 60 fps auf Mittelklasse-PC bzw. Intel Iris Xe (nur lokal messbar)

## Ergebnis je Stufe

Sichtbare Dreiecke (Mio.), Draw-Calls und Dreiecke im Schattenpass (Mio.). Stand nach den Review-Nacharbeiten (Schatten-Stellvertreter für Nahbäume ab 16 m); die Werte sind Mittel über wenige Bilder (llvmpipe) und schwanken je Lauf um einige Prozent.

| Stufe | Standort | Szenario | gefällt | sichtbar | Draw-Calls | Schatten |
|---|---|---|---|---|---|---|
| 1 | zu Fuß | `foot_start` (Start-Lichtung) | 0 | 1,73 | 223 | 0,74 |
| 1 | zu Fuß | `foot_canopy` (Blick ins Kronendach) | 0 | 1,71 | 218 | 0,70 |
| 1 | zu Fuß | `foot_clearing` | 600 | 1,05 | 198 | 0,35 |
| 1 | zu Fuß | `foot_felling` (8 fallende Bäume, Späne, Tiere) | 600 | 1,10 | 238 | 0,32 |
| 1 | zu Fuß | `foot_end` | 999 | 0,94 | 202 | 0,24 |
| 2 | Harvester-Kabine | `cabin_start` | 1.000 | 1,01 | 214 | 0,19 |
| 2 | Harvester-Kabine | `cabin_mid` | 6.000 | 0,91 | 126 | 0 |
| 2 | Harvester-Kabine | `cabin_edge` | 11.500 | 0,79 | 116 | 0 |
| 3 | Hubsteiger | `lift_start` (Waldrand nah, Baumgruppen) | 13.000 | 0,79 | 127 | – |
| 3 | Hubsteiger | `lift_mid` | 50.000 | 0,56 | 96 | – |
| 3 | Hubsteiger | `lift_end` | 139.860 | 0,52 | 85 | – |
| 4 | Hubschrauber | `heli_start` / `heli_mid` / `heli_end` | 140 Tsd. – 1,7 Mio. | 0,39 / 0,28 / 0,25 | 77 / 57 / 48 | – |
| 5 | Kleinflugzeug | `plane_start` / `plane_mid` / `plane_end` | 1,7 – 20 Mio. | 0,27 / 0,16 / 0,13 | 53 / 31 / 22 | – |
| 6 | Frachtflugzeug | `cargo_start` / `cargo_mid` / `cargo_end` | 20 – 240 Mio. | 0,15 / 0,04 / 0,04 | 31 / 12 / 9 | – |
| 7 | Stratosphärenballon | `balloon_start` / `_mid` / `_end` | 240 Mio. – 2,8 Mrd. | 0,04 | 6 | – |
| 8 | Suborbital-Kapsel | `capsule_start` / `_mid` / `_end` | 2,8 – 33 Mrd. | 0,08 | 7 | – |
| 9 | Orbitalstation | `station_start` / `_mid` / `_end` | 33 – 390 Mrd. | 0,07 | 8 | – |

Belastungstests ohne LOD (bewusst kein Budgetfall): `foot_no_lod` 7,12 Mio. sichtbar,
0,57 Mio. Schatten, 308 Draw-Calls; `lift_no_lod` 8,33 Mio. sichtbar, 90 Draw-Calls.

„–“: ab Stufe 3 (Augenhöhe über 12 m) ist der Schatten aus (Plan 3.4 „Schatten nur nah“).

**Alle Szenarien mit LOD liegen auch mit Schattenpass unter 3 Mio. Dreiecken.** Am teuersten ist der
Spielbeginn zu Fuß mitten im Wald (≈ 1,7 Mio. sichtbar plus ≈ 0,7 Mio. im Schattenpass, zusammen
≈ 2,4–2,5 Mio., also gut 15 % Reserve; vorher 2,98 Mio.),
weil dort die Quaternius-Nahbäume (≈ 3.200–4.100 Dreiecke je Baum) dicht um die Kamera stehen.
Ab Stufe 4 sinkt die Last stetig; aus Ballon, Kapsel und Station zeichnet fast nur noch der
Boden-Shader (Kronendach-Impostor) mit dem Boden-Gitter (≈ 37.000 Dreiecke) und der
Atmosphären-Hülle.

## Wo die Dreiecke herkommen

| Ebene | Reichweite | Modell (Dreiecke) |
|---|---|---|
| Nahbäume (dynamisch, stehende Bäume; Schatten selbst bis 16 m, danach über das Mittelmodell) | bis 28 m | Quaternius CommonTree 3/4/5 (3.505 / 4.066 / 3.182), Kenney-Palme |
| Mittelbäume je Chunk und Art | bis 110 m | Kenney `tree_default`/`tree_oak`/`tree_plateau`/`tree_palmTall` (114–215) |
| Fern-LOD je Chunk | bis 360 m | Kenney `tree_fat` (50) |
| Stümpfe, liegende Stämme | bis 150 m | Kenney (96 / 120) |
| Unterholz | bis 55 m | Quaternius Farn, Großblatt, Blütenbusch, Blumen (288–1.368) |
| Baumgruppen-Kacheln | 360 m – 16,9 km | 8 Kenney-Kronen bzw. Kronendach-Hügel (~40) |
| Boden | bis zur Fernebene | Polar-Gitter (~37.000), Shader zeichnet Rodung, Felder, Kronendach |

Budgets je Modell stehen in `data/asset_map.json` (`max_triangles`), ein GUT-Test
(`test_asset_map.gd`) prüft sie.

## Änderungen in M3 Teil D

- **Schatten-Stellvertreter (Review-Nacharbeit):** Die Quaternius-Nahbäume werfen nur bis 16 m
  um die Kamera selbst Schatten. Zwischen 16 und 28 m zeichnet je Art ein Nah-MultiMesh ohne
  Schatten, und das Kenney-Mittelmodell derselben Art (114–215 Dreiecke) wirft als
  `SHADOW_CASTING_SETTING_SHADOWS_ONLY` den Schatten. `foot_start`: Schattenpass 1,36 → 0,74 Mio.,
  zusammen 2,98 → 2,47 Mio.; +27 Draw-Calls. In den Screenshots der Stufen 1–2 ist kein
  Unterschied zu sehen (die Schatten fern der Kamera sind weich und klein).

- **Schatten mit zwei statt vier Kaskaden** (`directional_shadow_mode = PARALLEL_2_SPLITS`) und
  50 m statt 60 m Reichweite (`scenes/main.tscn`). Vorher: 2,58 Mio. Dreiecke im Schattenpass
  bei `foot_start` und 248 Draw-Calls, nachher 1,36 Mio. und 196. Im Screenshot-Vergleich der
  Stufen 1–2 ist kein Unterschied zu sehen.
- Ego-Benchmark mit Start, Mitte und Ende jeder Stufe (31 Szenarien) und neuer Spalte
  `avg_shadow_triangles` in der CSV.

## Export (Windows)

Lokal mit den Export-Templates 4.7.2 gebaut (`godot --headless --export-release "Windows Desktop"`):

| Datei | Größe |
|---|---|
| `kahlschlag.exe` (Template + eingebettetes PCK mit allen genutzten Assets) | **119,8 MB** (119.750.304 Byte) |
| davon Windows-Template (`windows_release_x86_64.exe`) | 109,3 MB |
| davon PCK (Spiel, Daten, Modelle, Texturen) | ≈ 10,5 MB |
| `kahlschlag.x86_64` (Linux, zum Vergleich) | 84,0 MB |

Vor M3 Teil D exportierte das Preset alle Dateien unter `assets/vendor/` (`all_resources`), die
`.exe` war **206,5 MB** groß. Jetzt schließt `exclude_filter` ungenutzte Pakete (Medieval, Mechs,
Farm, Animation Library, Kenney Car) und ungenutzte Modellfamilien aus. `test_export_presets.gd`
prüft, dass jedes Modell aus `data/asset_map.json` samt Abhängigkeiten (Texturen) im Export
bleibt.

Geprüft: Das eingebettete PCK der `.exe` lädt mit der Linux-Engine
(`godot --main-pack kahlschlag.exe -- --benchmark`) alle Szenen und Modelle ohne Fehler; der
Linux-Export läuft unter Xvfb den kompletten Benchmark mit denselben Dreieckszahlen. Ein Start
der `.exe` selbst unter Wine war im Container nicht möglich (Wine 9.0 bricht schon beim Anlegen
des Präfix ab); den Start unter Windows prüft der User (Playtest #2).

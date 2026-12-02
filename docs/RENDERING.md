# Rendering – Messwerte (M3, M5, M5.5)

> **Seit 2026-12-02 (M5.12) rendert das Projekt mit Forward+ (Vulkan).** Alle Messwerte unten stammen aus der Compatibility-Zeit (OpenGL 3, llvmpipe); Draw-Calls und Dreiecke sind vergleichbar, fps nicht. Vergleich: `docs/SPIKE_FORWARD_PLUS.md` (Branch `spike/forward-plus`).

Stand: 2026-11-29 (M3 Teil D, Nachmessungen M5 Teil A und Teil B; **seit M5.5 freie Welt: aktuelle Werte im Abschnitt „M5.5b Teil 3 – Kompakte Welt“ unten (davor „M5.5b Teil 1 – Eigene Modelle“ und „M5.5 Teil 6 – Abnahme“)** (Gesamtmessung aller Szenarien), die Tabellen je Aufstiegsstufe sind historisch). Quelle: Ego-Benchmark (`kahlschlag -- --benchmark`,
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
  mit 35 Szenarien (M5.5 Teil 6) gut 3,5 Minuten (5 s je Szenario). Einzelne Szenarien:
  `-- --benchmark --bench-only=foot_start,orbit`.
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
| Fern-LOD je Chunk | bis 330–415 m um die Kamera (M5.5) | Kenney `tree_fat` (50) |
| Stümpfe, liegende Stämme | bis 150 m | Kenney (96 / 120) |
| Unterholz | bis 55 m | Quaternius Farn, Großblatt, Blütenbusch, Blumen (288–1.368) |
| Baumgruppen-Kacheln | 372 m – 16,9 km um die Kamera (M5.5: Blöcke) | 8 Kenney-Kronen bzw. Kronendach-Hügel (~40) |
| Boden | bis zur Fernebene | Polar-Gitter (~37.000), Shader zeichnet Rodung, Felder, Kronendach, Wolkenschatten |
| Wolkenschicht (M5) | ab Frachtflugzeug, bis zur Fernebene | Polar-Gitter (~16.000), halbtransparent |
| Atmosphären-Hülle | ab Kapsel | Polar-Gitter (~16.000), additiv |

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

## Änderungen in M5 Teil A (Farbpalette, Licht, Look)

Nachmessung mit demselben Aufruf (2 s je Szenario, llvmpipe, 1600 × 900). Die Dreieckszahlen
sind praktisch unverändert; neu sind nur die Wolkenschicht (Polar-Gitter 128 × 64 ≈ 16.000
Dreiecke, ab dem Frachtflugzeug sichtbar) und die verschobene Atmosphären-Hülle (gleiches Gitter,
ab der Kapsel).

| Szenario | sichtbar (Mio.) M3 → M5 | Draw-Calls M3 → M5 | Schatten (Mio.) M3 → M5 |
|---|---|---|---|
| `foot_start` | 1,73 → 1,68 | 223 → 215 | 0,74 → 0,74 |
| `foot_canopy` | 1,71 → 1,70 | 218 → 216 | 0,70 → 0,70 |
| `foot_felling` | 1,10 → 1,08 | 238 → 231 | 0,32 → 0,30 |
| `cabin_start` | 1,01 → 1,01 | 214 → 215 | 0,19 → 0,19 |
| `lift_start` | 0,79 → 0,78 | 127 → 123 | – |
| `heli_start` | 0,39 → 0,39 | 77 → 80 | – |
| `cargo_start` / `_mid` | 0,15 / 0,04 → 0,16 / 0,06 | 31 / 12 → 31 / 14 | – |
| `balloon_*` | 0,04 → 0,05 | 6 → 7 | – |
| `capsule_*` / `station_*` | 0,08 / 0,07 → 0,07 / 0,07 | 7 / 8 → 8 / 9 | – |

**Weiter alle Szenarien mit LOD unter 3 Mio. Dreiecken inklusive Schattenpass** (teuerster Fall
`foot_start` 1,68 + 0,74 = 2,42 Mio.).

Was sich an der **Pixel-Last** ändert (nur lokal messbar, Playtest #4):
- **Toon-Licht** (`src/world/shaders/toon_light.gdshaderinc`) als eigene `light()`-Funktion in
  Boden-, Laub- und Mesh-Shadern: etwa so teuer wie Lambert.
- **Boden-Shader:** Kronendach mit 4 statt 7 Voronoi-Ebenen (billiger), dafür Patchwork-Felder,
  Straßenprofil, Wolkenschatten (8 Rauschwerte, nur ab dem Frachtflugzeug) und Erdrand-Dunst.
- **Wolkenschicht:** ein halbtransparentes Vollbild-Gitter mit zweimal 6 Rauschwerten je
  Bildpunkt, nur ab dem Frachtflugzeug (dort zeichnet sonst fast nur der Boden).
- **Himmel:** eigener Sky-Shader ohne `TIME`, die Radiance-Map wird nur bei Farbänderungen neu
  berechnet; das Umgebungslicht kommt jetzt aus einer Farbe statt aus dem Himmel.
- **MSAA 2×** geprüft: glättet Kanten sichtbar, verdoppelt unter llvmpipe aber die
  Screenshot-Zeit; bleibt aus und wird eine Option der Grafikqualität (M6).

**Befund Licht:** Im Compatibility-Renderer zählt die Sonne mit eingeschalteten Schatten doppelt
(gemessen: Boden ×2,0, Werkzeug ×1,8 heller). Weil die Schatten ab 12 m Augenhöhe aus sind,
waren alle Stufen ab dem Hubsteiger halb so hell wie Stufe 1–2 – die Hauptursache für den
braun-grauen Eindruck. `WorldLook.NO_SHADOW_SUN_GAIN` (= 2) gleicht das aus; ob der Übergang
Kabine → Hubsteiger auf echter GPU gleich hell bleibt, fragt Playtest #4 ab.

## Änderungen in M5 Teil B (Modelle: Cockpits, Werkzeuge, Statisten, Palmen)

Nachmessung mit demselben Aufruf (2 s je Szenario, llvmpipe, 1600 × 900). **Neu: Der Benchmark
setzt in jedem Szenario P1–P9 auf je 1.000 Einheiten** (`EgoBenchmark.EXTRAS_STOCK`), damit jede
Art der Maschinen-Statisten mit ihrer Höchstzahl im Bild steht (schlimmster Fall); dafür steht
die Spielzeit im Benchmark (`GameManager.frozen`), sonst verschöbe die Produktion den Fortschritt.

| Szenario | sichtbar (Mio.) A → B | Draw-Calls A → B | Schatten (Mio.) A → B |
|---|---|---|---|
| `foot_start` | 1,68 → 1,62 | 215 → 249 | 0,74 → 0,72 |
| `foot_canopy` | 1,70 → 1,65 | 216 → 247 | 0,70 → 0,67 |
| `foot_clearing` | – → 1,10 | – → 231 | – → 0,43 |
| `foot_felling` | 1,08 → 1,13 | 231 → 265 | 0,30 → 0,39 |
| `cabin_start` | 1,01 → 1,13 | 215 → 253 | 0,19 → 0,46 |
| `cabin_mid` / `cabin_edge` | – → 1,03 / 0,94 | – → 142 / 134 | – → 0,25 / 0,24 |
| `lift_start` / `_mid` / `_end` | 0,78 → 0,98 / 0,76 / 0,71 | 123 → 146 / 114 / 102 | – |
| `heli_start` / `_mid` / `_end` | 0,39 → 0,63 / 0,49 / 0,44 | 80 → 110 / 82 / 70 | – |
| `plane_start` / `_mid` / `_end` | – → 0,51 / 0,39 / 0,35 | – → 84 / 57 / 44 | – |
| `cargo_start` / `_mid` / `_end` | 0,16 → 0,35 / 0,23 / 0,22 | 31 → 57 / 35 / 28 | – |
| `balloon_*` | 0,05 → 0,12–0,13 | 7 → 19–25 | – |
| `capsule_*` / `station_*` | 0,07 / 0,07 → 0,10 / 0,07–0,09 | 8 / 9 → 10 / 8–10 | – |

**Weiter alle Szenarien mit LOD unter 3 Mio. Dreiecken inklusive Schattenpass.** Teuerster Fall
bleibt `foot_start` mit 1,62 + 0,72 = 2,34 Mio.; die Kabine steigt durch die Statisten mit
Schatten auf 1,13 + 0,46 = 1,59 Mio. Belastungstests ohne LOD: `foot_no_lod` 6,38 Mio.,
`lift_no_lod` 8,35 Mio. (bewusst kein Budgetfall).

Woher die neuen Dreiecke kommen:

| Teil | Dreiecke | Hinweis |
|---|---|---|
| Statisten (alle Arten bei Höchstzahl) | ≈ 0,15–0,25 Mio. | Kenney-Fahrzeuge 2.000–2.700, Holzpolter 310, Farm-Gebäude 2.500–4.300, Drohnen 1.600 / 3.400, Mechs 6.000 (Szenen), Fabrik 1.400 / 2.800, Rauchsäule 1.452, Laser 88; je Art ein MultiMesh, nur in ihren Aufstiegsstufen sichtbar, Schatten nur in Stufe 1–2 |
| Cockpitrahmen | 800 – 10.500 je Standort | Kabine 2.558 (mit Kranarm), Korb 1.873, Kanzel 1.640, Flugzeug 812, Laderaum 1.410, Ballon 1.800, Kapsel 10.470 (davon Maskottchen ≈ 8.600, Szene), Station 4.818; ein Toon-Mesh je Rahmen (ein Draw-Call) plus wenige Paket-Teile; GUT-Test: höchstens 30.000 je Rahmen |
| Werkzeuge | Axt 470–520, Motorsäge 920, Tablet 144, Fällkopf 1.172 (Kranarm im Kabinenwert) | Toon-Material, ohne Schatten |
| Fünfte Baumart `palm_bend` | 200 (Nah = Mittel) | Kenney `tree_palmBend`, Fern-LOD wie alle (`tree_fat`, 50) |
| Zwergpalmen im Unterholz | 336 | Kenney `tree_palmDetailedShort`, bis 55 m |

Pixel-Last (nur lokal messbar, Playtest #4): Die Rauchsäulen sind undurchsichtige Toon-Meshes
(keine Transparenz), der Laser ist unbeleuchtet. Die Mechs laufen als animierte Szenen
(höchstens 6, Skinning auf der GPU).

## M5.5 Teil 1 – freie Welt (Streaming um die Kamera)

Keine festen Standorte mehr: Einzelbäume streamen in Chunks um die Kamera
(`src/world/forest_streamer.gd`), Baumgruppen-Kacheln liegen in Blöcken um die Kamera, und die
Sicht folgt stetig der Augenhöhe (`src/core/view_envelope.gd`). Neue Benchmark-Szenarien:
zu Fuß wie bisher, `walk_forest` (Sprint 8,5 m/s geradeaus durch dichten Wald), `stream_2km`
(2 km in 10 s, Streaming-Last wie ein Fahrzeug) und `fly_60m` … `fly_400km` im Debug-Freiflug
(Höhen der früheren Standorte, Fortschritt in der Mitte der passenden Stufe). Messung wie oben
(llvmpipe, Xvfb, 1600 × 900, 2 s je Szenario, 15 Szenarien):

| Szenario | gefällt | sichtbar (Mio.) | Schatten (Mio.) | zusammen | Draw-Calls | stehende Einzelbäume |
|---|---|---|---|---|---|---|
| `foot_start` (Start-Lichtung) | 0 | 1,66 | 0,72 | **2,38** | 240 | 30.702 |
| `foot_canopy` | 0 | 1,68 | 0,68 | 2,36 | 240 | 30.702 |
| `foot_clearing` | 600 | 1,19 | 0,49 | 1,68 | 233 | 30.103 |
| `foot_felling` | 600 | 1,20 | 0,37 | 1,57 | 253 | 30.103 |
| `walk_forest` | 0 | 1,42 | 0,58 | 2,00 | 192 | 31.214 |
| `stream_2km` | 0 | 0,46 | 0,11 | 0,57 | 66 | 5.120 |
| `fly_60m` | 50.000 | 0,85 | – | 0,85 | 107 | 388 |
| `fly_300m` | 600.000 | 0,53 | – | 0,53 | 69 | 0 |
| `fly_1500m` | 7 Mio. | 0,40 | – | 0,40 | 50 | 0 |
| `fly_5km` | 80 Mio. | 0,24 | – | 0,24 | 32 | 0 |
| `fly_20km` | 1 Mrd. | 0,13 | – | 0,13 | 20 | 0 |
| `fly_100km` / `fly_400km` | 12 / 150 Mrd. | 0,09 | – | 0,09 | 7 | 0 |

Belastungstests ohne LOD: `foot_no_lod` 8,71 Mio. sichtbar + 0,60 Mio. Schatten, 354 Draw-Calls;
`fly_60m_no_lod` 9,77 Mio., 114 Draw-Calls (kein Budgetfall).

**Abnahme Teil 1 (≤ 2,5 Mio. zu Fuß inkl. Schatten) erfüllt: `foot_start` 2,38 Mio.** (vorher
2,47 Mio.). Zwei Befunde beim Umbau:
- **Kachel-Nah/Fern je Kachel statt je Block:** Ein Block der ersten Ebene ist 384 m groß; über
  `visibility_range` des Blocks wären Kacheln am Lochrand (372 m) als Nah-Gruppe (1.177 Dreiecke)
  statt als Kronendach-Hügel (42) gezeichnet worden – rund +1 Mio. Dreiecke. Jetzt entscheidet
  der Abstand jeder Kachel beim Filtern (alle 24 m Kamerabewegung neu), ob sie im Nah- oder im
  Fern-MultiMesh steht; wie vorher erscheinen Nah-Gruppen erst, wenn der Einzelbaum-Radius in
  der Höhe schrumpft.
- **Lade-Radius = Einzelbaum-Radius − halber Chunk:** Chunks werden geladen, wenn ihr nächster
  Punkt näher als 330 m liegt; die Bäume reichen damit je nach Richtung 330–415 m weit, im
  Mittel wie der frühere 360-m-Kreis (30.700 statt 28.500 stehende Bäume, ohne Abzug ~34.000).
  Das Kachel-Loch bleibt bei 360 + 12 m.

Streaming: Chunk-Daten und Instanz-Puffer baut der `WorkerThreadPool`; der Hauptthread übernimmt
höchstens 2 fertige Chunks je Bild (`ForestStreamer.build_ms_main` misst die Zeit dafür). Beim
Laufen (8,5 m/s) kommen ~1,7 neue Chunks je Sekunde, bei `stream_2km` (200 m/s) ~40 je Sekunde (bei 60 fps reichen 2 je Bild für 120).
fps und Ruckler sind unter llvmpipe nicht aussagekräftig; den Lauf über 2 km ohne Ruckler
> 50 ms misst der User lokal (Playtest-Frage).

## M5.5 Teil 2 – Gelände, Wasser, Boden

Neu im Bild: Geometrie-Clipmap des Bodens (14 Ringe à 64 × 64 Zellen, 2 m … 16 km, ~88.000
Dreiecke, 14 Draw-Calls; die Höhe rechnet der Vertex-Shader aus `terrain.gdshaderinc`, dahinter
das flache Polar-Netz mit Loch), Wasserspiegel (eine Scheibe, 1 Draw-Call, die Tiefe kommt aus
der Höhenfunktion – keine Tiefentextur), Grasbüschel (56 × 56 à 12 Dreiecke ≈ 38.000, 1 Draw-Call,
Platzierung im Vertex-Shader, kein CPU-Aufwand), Steine (je Chunk und Art ein MultiMesh bis
170 m). Dafür sinkt die Nah-Kapazität der Quaternius-Bäume von 420 auf 320 (Konzept 6.4/11).
Neue Szenarien: `lake_shore` (zu Fuß am Seeufer, Wasser, Ufer, Gras) und `mesa_view` (Freiflug
300 m vor dem nächsten Tafelberg). Messung wie oben (llvmpipe, Xvfb, 1,5 s je Szenario):

| Szenario | gefällt | sichtbar (Mio.) | Schatten (Mio.) | zusammen | Draw-Calls | stehende Einzelbäume |
|---|---|---|---|---|---|---|
| `foot_start` (Start-Lichtung) | 0 | 1,72 | 0,72 | **2,44** | 271 | 29.861 |
| `foot_canopy` | 0 | 1,77 | 0,68 | 2,45 | 274 | 29.861 |
| `foot_clearing` | 600 | 1,28 | 0,46 | 1,74 | 266 | 29.262 |
| `foot_felling` | 600 | 1,28 | 0,37 | 1,64 | 289 | 29.262 |
| `walk_forest` | 0 | 1,58 | 0,58 | 2,17 | 239 | 29.861 |
| `stream_2km` | 0 | 0,35 | 0,00 | 0,35 | 46 | 6.144 |
| `lake_shore` (neu) | 0 | 1,29 | 0,52 | 1,81 | 230 | 23.257 |
| `fly_60m` | 50.000 | 0,90 | – | 0,90 | 141 | 788 |
| `fly_300m` | 600.000 | 0,60 | – | 0,60 | 83 | 0 |
| `mesa_view` (neu, Hochland) | 600.000 | 1,15 | – | 1,15 | 134 | 0 |
| `fly_1500m` | 7 Mio. | 0,48 | – | 0,48 | 67 | 0 |
| `fly_5km` | 80 Mio. | 0,31 | – | 0,31 | 44 | 0 |
| `fly_20km` | 1 Mrd. | 0,18 | – | 0,18 | 30 | 0 |
| `fly_100km` / `fly_400km` | 12 / 150 Mrd. | 0,11 | – | 0,11 | 10–11 | 0 |

Belastungstests ohne LOD: `foot_no_lod` 7,21 Mio. sichtbar + 0,56 Mio. Schatten, 386 Draw-Calls;
`fly_60m_no_lod` 9,46 Mio., 137 Draw-Calls (kein Budgetfall).

**Abnahme Teil 2 (≤ 2,7 Mio. zu Fuß inkl. Schatten) erfüllt: `foot_start` 2,44 Mio.** (Teil 1:
2,38 Mio.; + Clipmap, Gras und Wasser ≈ 0,13 Mio., − Nah-Kapazität 320). Die Draw-Calls bleiben
unter 400. Das Gelände nach Nachtrag 6.1b (Hochland, Gebirge bis ~2.500 m, Höhenstufen) kostet
keine zusätzliche Geometrie; die Clipmap-Hüllquader reichen bis 3.600 m. Befunde beim Umbau:
- **Clipmap ohne Schürzen:** Jeder Ring rastet auf seine doppelte Zellgröße ein; damit liegt der
  Rand des feineren Rings immer auf ganzen Zellen des gröberen, und das Loch kann nur um eine
  Zelle wandern (neun fertige Netze statt Neubau beim Laufen). An den Ringrändern mittelt der
  Vertex-Shader die Höhe der ungeraden Randpunkte aus ihren Nachbarn – die Kante liegt genau auf
  der Kante des gröberen Rings, es gibt keine Risse.
- **Parität CPU ↔ GPU:** Die Detailkachel hat die Periode des gleitenden Ursprungs (2.048 m) und
  wird im Shader mit lokalen Koordinaten über `texelFetch` gelesen und von Hand bilinear
  interpoliert; Hügel, Flüsse und Tafelberge rechnen beide Seiten mit denselben float32-Koeffizienten.
  Bäume, Stümpfe und Steine sitzen damit sichtbar auf dem Boden (Test: 10.000 Zufallszellen ≤ 10 cm);
  auf groben Ringen (ab ~250 m) weicht das Dreiecksnetz um einige Dezimeter von der Formel ab.
- **Kacheln an Steilwänden** stehen nicht mehr: 86-m-Kacheln am Tafelberg-Rand standen als
  grüne Klötze vor der Felswand.
- **Wasser in jeder Entfernung** (Nachtrag 6.1b): Kacheln, die Wasser oder einen Flussarm
  überdecken, entfallen; Seen (nach der Netzhöhe) und Flussarme (analytisch, mindestens ein
  Bildpunkt breit) zeichnet der Boden-Shader auch jenseits des Wasserspiegels (30 km bzw. 40 km
  Augenhöhe). Die Kachel-Prüfung (Mitte + 4 Ecken) kostet im Gebirge bis ~40 ms je Block auf dem
  Hauptthread; seit Teil 6 läuft sie im Worker-Thread (siehe unten).
- **Uferstreifen** nur bis ~1,5 km: weiter weg liegen die groben Ringe über dem echten Ufer, der
  Streifen zeichnete dort dunkle Ringe ohne Wasser.

## M5.5 Teil 3 – Fuhrpark

Neu im Bild: Außenmodelle der Fahrzeuge (je ein verschmolzenes Mesh mit dem Toon-Material,
ein Draw-Call; Pick-up 6.432 Dreiecke, Hubschrauber 1.041 + Rotor, Kleinflugzeug 584 + Propeller,
Frachtjet 1.772, Raumgleiter 280, Orbitalfähre 264, Bulldozer/Harvester wie die Statisten),
Basislager (Parkplatz, Landeplätze, Flugfeld, Windsack: drei Meshes) und Feldbüro (Container,
Fahne, Bahn), im Fahrzeug der Cockpitrahmen statt des Werkzeugs (wenige Tausend Dreiecke, kein
Schatten). Neue Szenarien: `drive_road` (Pick-up mit 30 m/s durch die Rodung), `heli_low`
(Hubschrauber in 40 m über der Front, 2 Mio. gefällt) und `base_fleet` (zu Fuß am Basislager mit
allen acht Fahrzeugen). Messung wie oben (llvmpipe, Xvfb, 1,5 s je Szenario):

| Szenario | gefällt | sichtbar (Mio.) | Schatten (Mio.) | zusammen | Draw-Calls | stehende Einzelbäume |
|---|---|---|---|---|---|---|
| `foot_start` (Start-Lichtung) | 0 | 1,72 | 0,72 | **2,44** | 271 | 29.861 |
| `foot_canopy` | 0 | 1,77 | 0,68 | 2,45 | 274 | 29.861 |
| `foot_clearing` | 600 | 1,27 | 0,46 | 1,73 | 266 | 29.262 |
| `walk_forest` | 0 | 1,57 | 0,60 | 2,17 | 240 | 29.861 |
| `lake_shore` | 0 | 1,29 | 0,52 | 1,81 | 230 | 23.257 |
| `drive_road` (neu, Pick-up) | 200.000 | 0,72 | – | 0,72 | 117 | 0 |
| `heli_low` (neu, 40 m) | 2 Mio. | 1,01 | – | 1,01 | 177 | 16.527 |
| `base_fleet` (neu, 8 Fahrzeuge) | 300.000 | 0,78 | 0,01 | 0,79 | 134 | 0 |
| `fly_60m` | 50.000 | 0,88 | – | 0,88 | 141 | 788 |
| `fly_1500m` | 7 Mio. | 0,47 | – | 0,47 | 67 | 0 |
| `fly_400km` | 150 Mrd. | 0,11 | – | 0,11 | 10 | 0 |

**Budget eingehalten:** zu Fuß unverändert 2,44 Mio. inkl. Schatten (≤ 2,7 Mio. aus Teil 2, Ziel
≤ 3 Mio.); Fahrzeuge und Lager kosten außerhalb des Waldes höchstens ~0,02 Mio. Der Tiefflug im
Hubschrauber (1,01 Mio.) liegt unter dem Fußgänger-Fall, weil ab 12 m Augenhöhe keine Schatten
mehr gerechnet werden und der Einzelbaum-Radius mit der Höhe schrumpft. Ruckler beim Wechsel
zwischen Boden und Höhe (Streaming-Radius 360 m → 0 zwischen 60 und 250 m) lassen sich unter
llvmpipe nicht beurteilen (Playtest-Frage).

## M5.5 Teil 4 – Belegschaft (Crews, Fall-Welle)

Neu im Bild: die Crews an der Front nahe dem Spieler (Quaternius-Figuren, je **ein** Draw-Call:
alle Flächen einer Figur sind zu einer verschmolzen, Farbe als Vertex-Farbe, Skinning bleibt;
Schatten nur bis 25 m), die von Crews bearbeiteten Bäume als eigene Instanz (Nah-Modell bis
60 m), Harvester (≈5.500 Dreiecke) und die nächsten acht Drohnen als animierte Szenen, ferne
Drohnen, Lkw, Kolonnen, Flammen, Rauch und Strahlen als MultiMesh (je ein Draw-Call). Die
Fall-Welle kostet keine Dreiecke (Vertex-Shader); ein MultiMesh, in dem gerade ein Baum fällt,
hat eine eigene Material-Kopie (kein `instance uniform`, siehe Änderungslog). Die
Benchmark-Szenarien setzen **jeden** Produzenten P1–P9 auf 1.000 Einheiten, also stehen ab jetzt
in jedem Szenario zu Fuß auch alle Crews an ihrer Obergrenze im Bild (schlimmster Fall).
Messung wie oben (llvmpipe, Xvfb, 1,5 s je Szenario):

| Szenario | gefällt | sichtbar (Mio.) | Schatten (Mio.) | zusammen | Draw-Calls | Crews (Dreiecke) |
|---|---|---|---|---|---|---|
| `foot_start` (Start, alle Crews an der Obergrenze) | 0 | 1,87 | 0,85 | **2,72** | 398 | – |
| `foot_canopy` | 0 | 1,85 | 0,73 | 2,58 | 351 | – |
| `foot_clearing` | 600 | 1,33 | 0,40 | 1,72 | 336 | – |
| `walk_forest` | 0 | 1,61 | 0,60 | 2,21 | 246 | – |
| `lake_shore` | 0 | 1,39 | 0,52 | 1,90 | 242 | – |
| `heli_low` | 2 Mio. | 0,81 | – | 0,81 | 201 | – |
| `front_crews` (neu, an der Front, 47 Crew-Mitglieder) | 2 Mio. | 1,03 | 0,32 | 1,35 | 330 | 0,12 Mio., 9 sichtbare Skelette |
| `front_crews_p8` (neu, P8-Fortschritt) | 12 Mrd. | 1,27 | 0,39 | 1,66 | 359 | 0,10 Mio. |

**Budget eingehalten:** schlimmster Fall zu Fuß 2,72 Mio. Dreiecke inklusive Schatten
(Konzept-Abnahme ≤ 3,0 Mio.), Draw-Calls ≤ 400. Ohne Crews (Teil 3) waren es 2,44 Mio. und 271
Draw-Calls; die Differenz sind Figuren, gehaltene Bäume (Nah-Modell mit Schatten) und
Maschinen. Vor dem Verschmelzen der Figuren-Flächen lag `foot_start` bei 432 Draw-Calls.
Höchstens 24 Skelette (Test `test_crews_world`, schlimmster Fall mit allen Produzenten); die
Crew-Dreiecke bleiben unter 0,45 Mio. (Test). Animationskosten: Figuren bis 30 m jedes Bild, bis
60 m jedes zweite, bis 220 m jedes vierte, darüber unsichtbar; Baum-Auswahl höchstens zwei je
Bild; Hindernis-Abfrage gehender Figuren alle 0,3 s; die Wellen-Werte werden nur für Chunks mit
fallenden Bäumen gesetzt. Bildzeiten unter llvmpipe sind nicht aussagekräftig (Playtest-Frage).

## M5.5 Teil 5 – Cartoon-HUD und Wachstumsstrategie

Das neue HUD ist reine 2D-Oberfläche (keine Dreiecke in der 3D-Welt). Gemessen mit dem
Screenshot-Werkzeug (llvmpipe, 1280 × 720, `tools/screenshot.gd` schreibt seit Teil 5 Draw-Calls
und Dreiecke je Bild ins Log; Werte inklusive 2D):

| Bild | Draw-Calls | Dreiecke | Bemerkung |
|---|---|---|---|
| `hud_zu_fuss` (Checkpoint P3 an der Front, Bericht-Toast, Ticker-Blase) | 291 | 1,59 Mio. | HUD, Toast und Blase zusammen rund 40 Draw-Calls |
| `hud_hubschrauber` (800 m) | 112 | 0,36 Mio. | |
| `hud_orbit` (450 km) | 76 | 0,11 Mio. | |
| `baum_p1` (Wachstumsstrategie offen) | 251 | 0,02 Mio. | 3D-Welt aus |
| `baum_p5` | 783 | 0,05 Mio. | 3D-Welt aus |
| `baum_p10` (alle 75 Knoten sichtbar) | 1.267 | 0,08 Mio. | 3D-Welt aus |
| `kennzahlen` (Klemmbrett über der Welt) | 124 | 0,32 Mio. | Blick auf den Boden |

**Wachstumsstrategie:** Solange der Vollbild-Baum offen ist, zeichnet die Hauptszene die 3D-Welt
nicht (`Viewport.disable_3d`; die Partie läuft weiter). Der Baum selbst kostet bis ~1.300
2D-Draw-Calls (Knoten aus drei Kreisen, Ring, Icon, Pillen mit Kontur, Texte), das ist deutlich
billiger als das Waldbild dahinter (`foot_start` 2,72 Mio. Dreiecke). Gezeichnet wird nur bei
offenem Baum; die Zustände werden höchstens alle 0,25 s neu gelesen, die Positionen einmal je
Partie berechnet. **HUD:** Zahlen nur bei Wertänderung neu gesetzt (Hochzählen 0,3 s), Baum-Knopf
(bezahlbare Knoten, Empfehlung) höchstens alle 0,5 s, Kompass jedes zweite Bild. Die
Ego-Benchmark-Szenarien sind unverändert; das HUD ändert ihre 3D-Werte nicht.

## M5.5 Teil 6 – Abnahme (alle Szenarien, Fahrzeuge, P5/P8/P10, Grafik-Stufen)

Gesamtmessung nach Teil 5 (llvmpipe, Xvfb, 1600 × 900, 1,5 s je Szenario plus 1 s Aufwärmen;
`-- --benchmark --bench-seconds=1.5`). Neu in der CSV: **Bildzeit p95** und **Maximum**,
Streaming-Arbeit im Hauptthread je Bild (`avg_stream_ms`) und die Höchstzahl animierter Skelette
(`max_skeletons`). Alle Szenarien zu Fuß setzen weiterhin jeden Produzenten P1–P9 auf 1.000
Einheiten (schlimmster Fall der Crews). Neue Szenarien: `front_crews_p10`, `heli_front_p5/p8/p10`
(Hubschrauber 120 m über der Front), je Fahrzeug eines (`dozer_front`, `harvester_front` an der
Front; `heli_top`, `plane_top`, `jet_top`, `glider_top`, `orbit` auf der Gipfelhöhe aus
`balance.json`) sowie `foot_start_low` und `front_crews_low` (Grafik „Niedrig“).

| Szenario | gefällt | sichtbar (Mio.) | Schatten (Mio.) | zusammen | Draw-Calls | Skelette |
|---|---|---|---|---|---|---|
| `foot_start` (Start im dichten Wald, alle Crews) | 0 | 1,88 | 0,86 | **2,75** | 374 | 9 |
| `foot_canopy` | 0 | 1,87 | 0,75 | 2,63 | 346 | 9 |
| `foot_clearing` | 600 | 1,36 | 0,44 | 1,80 | 314 | 9 |
| `foot_felling` | 600 | 1,36 | 0,31 | 1,68 | 336 | 9 |
| `walk_forest` (Sprint 8,5 m/s) | 0 | 1,60 | 0,57 | 2,17 | 236 | 9 |
| `stream_2km` (200 m/s) | 0 | 0,46 | – | 0,46 | 53 | 0 |
| `lake_shore` | 0 | 1,43 | 0,51 | 1,94 | 237 | 0 |
| `mesa_view` (300 m) | 600 Tsd. | 1,15 | – | 1,15 | 109 | 0 |
| `front_crews` (P4/P5) | 2 Mio. | 1,07 | 0,32 | 1,39 | 301 | 9 |
| `front_crews_p8` | 12 Mrd. | 1,37 | 0,41 | 1,78 | 284 | 9 |
| `front_crews_p10` | 300 Mrd. | 1,24 | 0,35 | 1,59 | 275 | 9 |
| `heli_front_p5` (120 m über der Front) | 10 Mio. | 0,83 | – | 0,83 | 102 | 9 |
| `heli_front_p8` | 12 Mrd. | 0,99 | – | 0,99 | 108 | 9 |
| `heli_front_p10` | 300 Mrd. | 1,00 | – | 1,00 | 116 | 9 |
| `drive_road` (Pick-up 30 m/s) | 200 Tsd. | 0,70 | – | 0,70 | 101 | 0 |
| `dozer_front` (Bulldozer an der Front) | 200 Tsd. | 1,13 | 0,52 | 1,65 | 274 | 9 |
| `harvester_front` | 2 Mio. | 1,23 | 0,43 | 1,66 | 305 | 9 |
| `heli_low` (40 m) | 2 Mio. | 0,84 | – | 0,84 | 147 | 0 |
| `heli_top` (800 m) | 600 Tsd. | 0,74 | – | 0,74 | 97 | 0 |
| `plane_top` (5 km) | 80 Mio. | 0,35 | – | 0,35 | 45 | 0 |
| `jet_top` (20 km) | 1 Mrd. | 0,21 | – | 0,21 | 28 | 0 |
| `glider_top` (120 km) | 12 Mrd. | 0,12 | – | 0,12 | 11 | 0 |
| `orbit` (450 km) | 150 Mrd. | 0,11 | – | 0,11 | 13 | 0 |
| `base_fleet` (8 Fahrzeuge) | 300 Tsd. | 0,64 | 0,01 | 0,65 | 109 | 0 |
| `fly_60m` … `fly_400km` (Freiflug) | 50 Tsd. – 150 Mrd. | 0,79 … 0,11 | – | ≤ 0,79 | 124 … 10 | 0 |
| `foot_no_lod` / `fly_60m_no_lod` (Belastung ohne LOD, kein Budgetfall) | | 7,54 / 9,28 | 0,65 / – | | 470 / 126 | |
| `foot_start_low` (Grafik „Niedrig“; Vergleich „Hoch“ im selben Lauf: 1,80 + 0,82 = 2,62 / 363) | 0 | 1,62 | – | **1,62** | 184 | 9 |
| `front_crews_low` (Vergleich „Hoch“: 1,25 + 0,41 = 1,66 / 339) | 2 Mio. | 0,84 | – | 0,84 | 178 | 9 |

**Budget eingehalten:** Der teuerste Fall bleibt der Spielstart zu Fuß im dichten Wald mit allen
Crews an der Obergrenze (2,75 Mio. Dreiecke inklusive Schatten, 374 Draw-Calls; Grenze 3,0 Mio.
und 400 Draw-Calls). Jedes Fahrzeug und jede Höhe liegt darunter; ab dem Hubschrauber (über 12 m
Augenhöhe keine Schatten, Einzelbaum-Radius schrumpft mit der Höhe) höchstens 1,0 Mio. Die
P5/P8/P10-Fronten kosten zu Fuß 1,4–1,8 Mio., aus dem Hubschrauber 0,8–1,0 Mio.; höchstens 9
Skelette (Budget 24). **Streaming im Hauptthread:** im Mittel 0,83 ms je Bild beim 2-km-Lauf mit
200 m/s (Konzept-Grenze 3 ms), in den übrigen Szenarien praktisch 0, weil nichts nachgeladen wird.
**Bildzeit p95/Maximum:** unter llvmpipe entstehen in 1,5 s nur ein bis drei Bilder, p95 und
Maximum fallen deshalb zusammen (z. B. `foot_start` 1,27 s, `orbit` 0,18 s) und sagen über die
Ziel-Hardware nichts; die Spalten sind für den Lauf beim User gedacht (Playtest-Frage).

**Kachel-Blöcke im Worker-Thread (neu):** Die Prüfung der Kronendach-Kacheln gegen Wasser,
Steilhang und Flüsse (Mitte, vier Ecken, Flussabstand) kostete im Gebirge bis ~40 ms je Block auf
dem Hauptthread (Notiz aus Teil 2). `ForestTiles.block_data` läuft jetzt im `WorkerThreadPool`;
der Hauptthread übernimmt höchstens drei fertige Blöcke je Bild (`TILE_APPLY_PER_FRAME`), bis
dahin bleibt ein Block leer (weit draußen im Nebel). `flush()` (Start, Teleport, Screenshots)
wartet auf alle. Test: `test_tile_blocks_build_in_worker_threads`.

**Grafik-Stufen (neu, Einstellungsmenü):** „Hoch“ (Standard, alle Werte oben) und „Niedrig“:
Einzelbaum-Radius 240 m statt 360 m (die Kronendach-Kacheln beginnen entsprechend früher),
Nah-Modelle nur bis 18 m statt 28 m, keine Schatten, kein Gras, Crew-Figuren ab 30 m nur jedes vierte Bild animiert (Stop-Motion). Gespeichert
in `user://settings.cfg`, Abschnitt `[graphics]`. Gemessen wird immer auf „Hoch“, außer in den
beiden `_low`-Szenarien. Ergebnis: zu Fuß −38 % Dreiecke (2,62 → 1,62 Mio.) und halb so viele
Draw-Calls (363 → 184). Der kürzere Einzelbaum-Radius allein spart kaum Dreiecke (die
Kronendach-Kacheln rücken nach); die Ersparnis kommt aus Schattenpass und Nah-Radius.

## M5.5 Fix-Runde – Chunk-Übergänge, Stämme, Echtmaßstab, Budget-Prüfung

- **Stümpfe und liegende Stämme** (Konzept 0c.8): eigene Shader-Variante
  `AssetMeshes.debris_material` (`#define DIST_FADE`) blendet je Pixel per Dither zwischen 55 und
  105 m Abstand aus (`ForestDebris.FADE_BEGIN/END`). Die Sichtweite der Chunk-MultiMeshes bleibt
  150 m (Abstand zur Chunk-Mitte); damit ist die nächste Ecke eines Chunks (Mitte − 43 m) beim
  Wegschalten schon ausgeblendet – keine harten Vierecke mehr. `visibility_range_fade_mode` wird
  bewusst nicht benutzt (blendet je Instanz bzw. Chunk und hilft gegen die Vierecke nicht).
  Dreiecke unverändert (gleiche Chunks), Pixelarbeit etwas geringer (weniger Stümpfe sichtbar).
- **Abtransport der Stämme**: Die Stamm-MultiMeshes haben je Chunk ein eigenes Material
  (`#define HIDE_RANGE`), das die Instanzen `hide_from … hide_to−1` im Vertex-Shader auf einen
  Punkt zieht (`INSTANCE_ID`); die Schwelle kommt aus `LogCleanup` (180 s). Kein Neuschreiben
  von Puffern, keine Arbeit pro gefälltem Baum.
- **Echtmaßstab der Statisten** (0c.3): `STAGE_SCALE` entfernt. Aus großer Höhe sind die
  Statisten nun winzig; ihre Dreiecke zählen weiter (Obergrenzen je Art unverändert), fallen aber
  kaum ins Gewicht (< 0,1 Mio.).
- **Fäll-Animation des Spielers** (3.2b): genau ein zusätzlicher Baum (das Nah-Modell des
  bearbeiteten Baums, dafür fehlt er im Nah-MultiMesh) plus ein Kerben-Mesh (8 Dreiecke).
- **Budget-Prüfung in verify.sh**: `tools/screenshot.gd` meldet einen Fehler (`push_error`, von
  verify.sh als FAIL gewertet), wenn ein Bild mehr als 3 Mio. Dreiecke inkl. Schatten zeigt
  (`--no-budget` nimmt Belastungstests aus). Der headless Benchmark in Schritt 6b misst keine
  Dreiecke (Dummy-Renderer); er prüft nur den Ablauf und läuft seit der Fix-Runde mit 12 der 35
  Szenarien (`BENCH_ALL=1` für alle).

Nachmessung unter Xvfb/llvmpipe nach der Fix-Runde (1 s je Szenario, Grafik „Hoch“ außer
`foot_start_low`; Dreiecke inkl. Schatten = sichtbar + Schatten):

| Szenario | Dreiecke sichtbar | Schatten | Summe | Draw-Calls |
|---|---:|---:|---:|---:|
| `foot_start` | 1,89 Mio. | 0,86 Mio. | 2,75 Mio. | 380 |
| `foot_clearing` | 1,34 Mio. | 0,40 Mio. | 1,74 Mio. | 304 |
| `front_crews_p10` | 1,12 Mio. | 0,32 Mio. | 1,44 Mio. | 292 |
| `heli_front_p10` | 0,87 Mio. | 0 | 0,87 Mio. | 104 |
| `base_fleet` | 0,64 Mio. | 0,00 Mio. | 0,64 Mio. | 101 |
| `foot_start_low` | 1,71 Mio. | 0 | 1,71 Mio. | 196 |

Schlimmster Fall unverändert `foot_start` mit 2,75 Mio. (Grenze 3,0 Mio.); die Screenshot-Suite
liegt bei höchstens 2,51 Mio. je Bild.

## M5.5b Teil 1 – Eigene Modelle (Bäume mit LOD-Kette, Fuhrpark, Crews, Werkzeuge, Gebäude)

Nachmessung unter Xvfb/llvmpipe (1600 × 900, 1 s je Szenario, Grafik „Hoch“ außer
`foot_start_low`; Dreiecke inkl. Schatten = sichtbar + Schatten):

| Szenario | Dreiecke sichtbar | Schatten | Summe | Draw-Calls |
|---|---:|---:|---:|---:|
| `foot_start` | 1,83 Mio. | 0,81 Mio. | **2,64 Mio.** (vorher 2,75) | 661 (vorher 380) |
| `foot_clearing` | 1,49 Mio. | 0,45 Mio. | 1,94 Mio. | 631 |
| `front_crews_p10` | 1,06 Mio. | 0,29 Mio. | 1,35 Mio. | 383 |
| `harvester_front` | 1,50 Mio. | 0,39 Mio. | 1,89 Mio. | 481 |
| `dozer_front` | 1,21 Mio. | 0,45 Mio. | 1,65 Mio. | 398 |
| `heli_front_p10` | 1,01 Mio. | 0 | 1,01 Mio. | 215 |
| `base_fleet` (alle Fahrzeuge, Gebäude) | 0,72 Mio. | 0,01 Mio. | 0,73 Mio. | 177 |
| `fly_1500m` | 0,67 Mio. | 0 | 0,67 Mio. | 63 |
| `orbit` | 0,10 Mio. | 0 | 0,10 Mio. | 12 |
| `foot_start_low` | 1,73 Mio. | 0 | 1,73 Mio. | 377 |

Screenshot-Suite (Schnellmodus): teuerstes Bild `faellen_stumpf` mit 2,64 Mio. Dreiecken inkl.
Schatten (vorher höchstens 2,51 Mio.); **alle Bilder unter 3 Mio.**

Woher die Zahlen kommen:

| Teil | Dreiecke je Instanz | Hinweis |
|---|---:|---|
| Nah-Bäume (bis 28 m) | 300 (Palme) … 3.094 (Urwaldriese), meist ~2.000 | vorher Quaternius 3.200–4.100 |
| Mittel-Bäume (bis 110 m) | 107–206 | dieselbe Silhouette wie nah |
| Fern-Bäume (110–360 m) | 46–54, **je Art ein eigenes Modell** | vorher ein gemeinsamer Kenney-Baum (50–60); Jungbaum nur bis 170 m |
| Baumgruppen-Kachel nah | 8 × 46 = 368 | aus den Fern-Kronen, vorher Kenney-Kronen ≈ 1.200 |
| Baumgruppen-Kachel fern | 2 × 46 = 92 | vorher prozeduraler Hügel (42); kostet zu Fuß ~0,1 Mio. mehr |
| Stumpf / Stamm | 130–135 / 190 | |
| Fuhrpark-Fahrzeug | 1.800 (Hubschrauber) … 4.000 (Frachtjet, Orbitalfähre) | Szenen mit Animation, Echtmaßstab |
| Crew-Harvester + Rückezug | 5.492 + 4.344 | Rückezug hängt starr am Harvester |
| Holz-Lkw (nächste 4 als Szene) | 4.400 | übrige als MultiMesh (gebacken, mit Ladung) |
| Gebäude Basislager | 232 (Windsack) … 2.080 (Holzlager) | 8 Gebäude zusammen ≈ 9.300 |
| Ego-Werkzeug | 460–1.912 | Motorsäge mit Animation |

**Draw-Calls (Abweichung):** Zu Fuß im Wald steigen sie von ~380 auf ~660, weil jede der sechs
Baumarten jetzt ihr eigenes Fern-Modell hat (sechs statt einem Fern-MultiMesh je Chunk, dazu eine
sechste Art). Das ist der Preis für eine LOD-Kette ohne Stilbruch (Konzept 0b.8). Alle Aufrufe sind
instanzierte MultiMeshes mit einer Fläche und demselben Shader; auf der Ziel-Hardware ist das
billiger als die frühere Dreieckszahl. Die bisherige Leitlinie „400 Draw-Calls“ gilt zu Fuß nicht
mehr; Ausweg, falls der Playtest Ruckler zeigt: Fern-MultiMeshes von 2 × 2 Chunks zusammenfassen
oder die Grafik-Stufe „Niedrig“ (377 Draw-Calls). Aus der Höhe (ab Hubschrauber) bleiben es ≤ 215.

**LOD-Kette:** Nah-, Mittel- und Fern-Modell jeder Art kommen aus derselben Blender-Familie
(Test `test_tree_lod_chain_shares_style_and_size`), werden gleich normiert und mit demselben
Shader gezeichnet (Paletten-Farbe je Vertex, Paletten-Tönung, Toon-Licht, Wind, Fall-Welle). Die
Fern-Kacheln sind aus denselben Fern-Kronen gebaut. Screenshot-Reihe `baeume_20m`, `baeume_60m`,
`baeume_150m`, `baeume_400m` in `build/screenshots/`.

## M5.5b Teil 3 – Kompakte Welt (Konzessionsgebiet, Nachwuchs, Werkssiedlung)

Nachmessung wie oben (Xvfb/llvmpipe, 1600 × 900, 1 s je Szenario, Grafik „Hoch“ außer
`foot_start_low`; Summe = sichtbar + Schatten):

| Szenario | Dreiecke sichtbar | Schatten | Summe | Draw-Calls |
|---|---:|---:|---:|---:|
| `foot_start` | 1,72 Mio. | 0,80 Mio. | **2,52 Mio.** (vorher 2,64) | 651 |
| `foot_clearing` | 1,33 Mio. | 0,46 Mio. | 1,78 Mio. | 624 |
| `lake_shore` (neuer Ort: Südufer des Sees) | 1,16 Mio. | 0,64 Mio. | 1,80 Mio. | 378 |
| `harvester_front` | 1,37 Mio. | 0,52 Mio. | 1,89 Mio. | 276 |
| `dozer_front` | 1,02 Mio. | 0,26 Mio. | 1,28 Mio. | 415 |
| `front_crews_p10` (letzte Rotation im Nachwuchs) | 0,89 Mio. | 0,33 Mio. | 1,21 Mio. | 555 |
| `base_fleet` (Fahrzeuge, Gebäude, Werkssiedlung) | 0,89 Mio. | 0,00 Mio. | 0,89 Mio. | 163 |
| `mesa_view` (Tafelberg aus 300 m) | 0,63 Mio. | 0 | 0,63 Mio. | 225 |
| `heli_front_p10` | 0,46 Mio. | 0 | 0,46 Mio. (vorher 1,01) | 62 |
| `fly_1500m` | 0,29 Mio. | 0 | 0,29 Mio. (vorher 0,67) | 25 |
| `orbit` | 0,09 Mio. | 0 | 0,09 Mio. | 10 |
| `foot_start_low` | 1,43 Mio. | 0 | 1,43 Mio. | 311 |

Screenshot-Suite (voller Lauf, neue Bilder `kompakt_*`, Gelände-Posen an den neuen Orten): teuerstes
Bild mit 2,41 Mio. Dreiecken inkl. Schatten (vorher 2,64); **alle Bilder unter 3 Mio.**

Was sich geändert hat:

- **Weniger Fläche, weniger Kacheln:** Das Konzessionsgebiet ist rund 4 km² groß (280.000
  Weltbäume). Die Baumgruppen-Ebene mit 311-m-Kacheln (bis 17 km) entfällt; aus der Höhe zeigen nur
  noch die 24-m- und 86-m-Kacheln innerhalb des Umrisses Wald, dahinter Bergkranz und Hochplateau
  aus dem Boden-Shader. Deshalb sinken die Flug-Szenarien auf weniger als die Hälfte.
- **Nachwuchs:** je Chunk eine Plantagen-Schicht (Mittel- und Fern-Modell des Jungbaums, 2
  Draw-Calls je Chunk, nur sichtbar, wenn dort etwas nachwächst). In Folgerotationen ist der Urwald
  weg, dann zeichnet ein Chunk statt sechs Arten nur noch die Plantage: im Nachwuchs (`front_crews_p10`)
  weniger Dreiecke als im Urwald. Der Wuchs kommt im Vertex-Shader aus dem Rang der Instanz
  (`INSTANCE_CUSTOM.a`) und dem Stand der Front – keine Puffer-Neuaufbauten beim Wachsen.
- **Werkssiedlung:** 11 Gebäude als eigene Szenen (je 900–2.400 Dreiecke), Straßenkacheln,
  Laternen, Bänke und Mülleimer als je ein MultiMesh (5 Draw-Calls für rund 60 Kleinteile).
- **Glattes Ufer:** Der Boden-Shader rechnet nur nahe am Wasserspiegel (|Netzhöhe − Wasser| < 2,5 m)
  die Geländehöhe je Bildpunkt und verwirft Bildpunkte unter Wasser; die Kosten fallen nur am Ufer an.
- **Gleitender Ursprung:** bleibt (Regel R7), springt im Kessel aber nie (Verlagerung erst ab 3 km).

## Export (Windows)

Lokal mit den Export-Templates 4.7.2 gebaut (`godot --headless --export-release "Windows Desktop"`):

| Datei | Größe |
|---|---|
| `kahlschlag.exe` (Template + eingebettetes PCK mit allen genutzten Assets) | **154,1 MB** (154.145.520 Byte, M5.5 Teil 6; M5 Teil B: 122,2 MB; Konzept-Ziel ≤ 170 MB) |
| davon Windows-Template (`windows_release_x86_64.exe`) | 109,3 MB |
| davon PCK (Spiel, Daten, Modelle, Texturen, Ton) | ≈ 44,8 MB (M5 Teil B: 12,9 MB) |
| `kahlschlag.x86_64` (Linux, zum Vergleich) | 84,0 MB |

Zuwachs seit M5 Teil B (gemessen über die im Export-Log gespeicherten Dateien, 796 Dateien,
44,3 MB): Musik und Ambiente ≈ 21 MB (zehn Stücke als OGG, größtes 3,5 MB), Quaternius-Figuren
(Worker, Suit) und Rinden-/Laub-Texturen, die UI-Grafiken aus `assets/ui/` (Skill-Hintergrund
1,3 MB, 65 Icons, Klemmbrett), die Boden-Helligkeit `ground_luma.png` (1,2 MB), Fahrzeugmodelle
und Schriften. Ungenutzte Vendor-Pakete und Töne bleiben per `exclude_filter` draußen (Liste in
`export_presets.cfg`, geprüft von `test_export_presets.gd`). Weitere Einsparung wäre möglich über
Musik mit 96 kbit/s (Konzept 12) – derzeit nicht nötig.

Vor M3 Teil D exportierte das Preset alle Dateien unter `assets/vendor/` (`all_resources`), die
`.exe` war **206,5 MB** groß. Jetzt schließt `exclude_filter` ungenutzte Pakete (Medieval,
Animation Library) und ungenutzte Modelle bzw. Modellfamilien aus; seit M5 Teil B sind aus Car
Kit, Mechs und Farm nur die genutzten Modelle im Export (einzeln gelistete Ausschlüsse). `test_export_presets.gd`
prüft, dass jedes Modell aus `data/asset_map.json` samt Abhängigkeiten (Texturen) im Export
bleibt.

Geprüft: Das eingebettete PCK der `.exe` lädt mit der Linux-Engine
(`godot --main-pack kahlschlag.exe -- --benchmark`) alle Szenen und Modelle ohne Fehler; der
Linux-Export läuft unter Xvfb den kompletten Benchmark mit denselben Dreieckszahlen. Ein Start
der `.exe` selbst unter Wine war im Container nicht möglich (Wine 9.0 bricht schon beim Anlegen
des Präfix ab); den Start unter Windows prüft der User (Playtest #2).

# KAHLSCHLAG – Konzept „Freie Welt“ (Meilenstein M5.5, vor M6)

Stand: 2026-11-29 · Grundlage: `docs/PLAN.md` (2.x, 3.4, Abschnitt 5, Änderungslog bis M5 Teil B), `docs/RENDERING.md`, `data/balance.json`, `src/`. Nichts im Repo wurde geändert.

Nicht geprüft (bitte vor Teil 1 bzw. Teil 4 nachholen): die neuen Asset-Pakete des Users liegen noch nicht im Repo; Animationsnamen, Rig-Kompatibilität und Dreieckszahlen sind Annahmen aus der Paketbeschreibung. Ob der Compatibility-Renderer in 4.7.2 `instance uniform` unterstützt, ist ebenfalls offen (Ausweichlösung steht in 5.3).

---

## 0. Kurzfassung

| Feedback | Lösung |
|---|---|
| 1 HUD wirkt „KI-generiert“ | Cartoon-HUD: wenige große Plaketten mit Icon und hochzählender Zahl, dicke Konturen, runde Schrift, kaum Fließtext (Abschnitt 8) |
| 2 Skill-Tree statt „Beschaffung“ | Vollbild-Overlay „Wachstumsstrategie“: Skill-Leveling mit vier Pfaden (Belegschaft, Effizienz, Fuhrpark & Werkzeug, Veredelung) ab der Konzernzentrale, Rang-Knoten und Abzweige für Weichen (Abschnitt 7.1, 3. Runde). `ShopModel` bleibt die Kauf-Logik |
| 3 Immer First-Person, frei bewegen | Feste Standorte und Aufstiegsfahrt entfallen. Ein Spieler-Körper, acht steuerbare Fortbewegungsarten (zu Fuß bis Orbitalfähre). Die Höhe kommt aus der **Gipfelhöhe des Fahrzeugs**, nicht aus dem Fortschritt (Abschnitt 2) |
| 4 Maus immer gefangen | `MOUSE_MODE_CAPTURED` im Spiel; frei nur in Menüs (Esc, Tab, Dialoge) |
| 5 Fällen nur in Reichweite | Fadenkreuz-Ziel innerhalb der Werkzeug-Reichweite; ohne Ziel kein Ertrag. Fahrzeuge haben eigene Werkzeuge. Wirtschaftlich bleibt jeder Treffer ein `GameManager.click()` (Abschnitt 3) |
| 6 Sichtbare Crews | `CrewDirector`: repräsentative, animierte Trupps an der Rodungsfront nahe dem Spieler, Lkw auf den Hauptstraßen, dazu eine **Fall-Welle im Vertex-Shader** – kein Baum verschwindet mehr ohne zu kippen (Abschnitt 5) |
| 7 Springen | Leertaste, 1,1 m, eigene Bewegungslogik ohne Physik-Engine |
| 8 Berge, Seen, Boden | Höhenfeld (analytische Großformen + gebackene Detailkachel), Tafelberge, Seen und Flussarme, Boden mit vier ambientCG-Texturen als Helligkeit unter der Palette (Abschnitt 6) |

**Die drei tragenden Entscheidungen**

1. **Die Welt bleibt, wie sie ist: maßstabsgetreu, um den Ursprung zentriert, Rodung als reine Funktion von `(gefällt, seed)` über `ClearingPattern`.** Neu ist nur, dass alle Render-Ebenen der Kamera folgen statt dem Ursprung. Damit bleiben Simulator, Wahrzeichen, Fischgräte, Boden-Impostor und die Monte-Carlo-Tests gültig.
2. **Die Wirtschaft bleibt unangetastet.** Kein neuer Multiplikator. Fahrzeuge sind günstige Komfort-Käufe; ihre Werkzeuge sind die vorhandenen Klick-Upgrades `pN_click` mit neuem Text. Der Simulator bekommt zwei kleine Erweiterungen (Reichweiten-Faktor, Fahrzeugkäufe) und zwei neue Asserts.
3. **Sichtbarkeit des Ausmaßes über Fahrzeuge statt über Zwang:** Jedes neue Fahrzeug darf etwa so hoch, dass die jeweilige Stufenfläche ins Bild passt (die neun Höhen aus `vantage_point.gd` werden zu Gipfelhöhen). Der Spieler steigt selbst auf – und darf jederzeit wieder landen und zu Fuß gehen.

---

## 0b. Playtest-Feedback 2 (Zwischenstand A, 2026-11-29, verbindlich für Teil 3–6 und Abnahme)

1. **Maßstab der Maschinen:** Fahrzeuge/Statisten sind viel zu groß (Diorama-Überhöhung `STAGE_SCALE` aus M5). In der freien Welt gilt **Echtmaßstab** für alles, was der Spieler zu Fuß, im Fahrzeug oder in Flughöhe ≤ ~300 m sieht. Überhöhung höchstens weit weg/aus großer Höhe und dann weich eingeblendet, nie in Nahsicht. Die M5-Statisten werden durch die Crews (Teil 4) ersetzt bzw. auf Echtmaßstab gebracht.
2. **Menschen/Crews fehlen noch:** bestätigt – kommt in Teil 4 (Abschnitt 5.4b ist Abnahmekriterium). Ohne sichtbare arbeitende Menschen gilt Teil 4 nicht als abgenommen.
3. **Leistung bei hoher Automatisierung („laggt alles“):** Ab viel Abbau/vielen Produzenten bricht die Bildrate ein. Pflicht:
   - Profilieren mit den Debug-Checkpoints P5/P8/P10 (Szenarien im Ego-Benchmark), Ursachen messen (Statisten-Anzahl, Partikel, Fall-Animationen, Ticker/UI-Neuaufbau je Bild, Signale, Chunk-Neubau, Script-Zeit).
   - **Nur laden/aktualisieren, was sichtbar und nah ist:** harte Obergrenzen je Kategorie, Sichtweiten-Culling, Update-Raten nach Entfernung drosseln, keine Arbeit pro gefälltem Baum im Hauptthread (gebündelt, zeitbudgetiert), UI nur bei Wertänderung neu zeichnen, Objekt-Pools statt Erzeugen/Löschen.
   - Abnahme: Benchmark-Szenarien P5, P8, P10 zu Fuß und im Heli mit Bildzeit p95/Maximum in `docs/RENDERING.md`; keine Arbeit skaliert mit der Produktionsrate.
4. **Bäume mit mehr Textur:** Rinde mit Struktur (Toon-Rinde aus ambientCG-Helligkeit oder handgemalter Stripe-Textur), Laub mit Blattbüschel-Detail/Farbvariation statt glatter Flächen; Cartoon-Look bleibt, Dreiecksbudget bleibt.
5. **HUD oben zu groß und „KI-generiert“:** Teil 5 muss das HUD **klein, minimalistisch und comichaft** machen: wenige kompakte Plaketten (Kapital, Bäume/s, Fortschritt als schlanke Leiste), Zahlen groß, Beschriftung minimal/Icons statt Text, Comic-Rahmen aus `assets/ui/hud/` (neu: `progress_bar.png` als schlanke Fortschrittsleiste, `clipboard.png` als Hintergrund der Übersicht) und die kleinen Comic-Icons aus `assets/ui/hud_icons/`, Fredoka-Schrift. Alles Weitere (Fortschritts-Skala, Wahrzeichen, Baumarten, Produktlinie, Werkzeugleistung …) wandert in eine **Übersicht** (Taste z. B. O oder Tab-Reiter, Comic-Klemmbrett), die man bei Bedarf öffnet. Ereignis-Karten kompakt.
6. **Einstellungen erweitern** (Teil 6 bzw. M6, früher wenn Zeit): Audio-Ausgabegerät (`AudioServer.output_device`), Lautstärken (vorhanden), Fenstermodus/Auflösung/VSync/FPS-Limit, Grafikqualität-Voreinstellungen (Sichtweite, Schatten, Dichte von Unterholz/Crews), Maus-Empfindlichkeit, Y-Achse invertieren, Sichtfeld (FOV), Tastenbelegung, Sprache, Untertitel/Textgröße. Gespeichert in `user://settings.cfg`.
8. **Bäume sehen nur ganz nah gut aus, aus mittlerer und großer Entfernung „richtig schlecht“** (User, Zwischenstand B): Ursache ist der Stilbruch zwischen Nah-Modell (Quaternius, nur bis ~28 m) und Mittel/Fern-Modellen (Kenney, andere Form/Farbe) plus hartes Umschalten. Pflicht für Teil 6/Fix-Runde:
   - **Einheitliche LOD-Kette pro Baumart mit gleicher Silhouette und Farbe** (Mittel-/Fern-Variante aus dem Nah-Modell abgeleitet: vereinfachte Krone aus wenigen Blob-Klumpen, gleiche Palette), keine artfremden Ersatzmodelle.
   - **Weiche Übergänge:** Überblenden per Dither/Alpha-Hash (`visibility_range_fade_mode`) statt Popping; Nah-Distanz so weit wie das Budget erlaubt (Ziel ≥ 60–80 m), Hysterese.
   - **Fern-Impostor statt Billboard-Pappe:** aus dem Nah-Modell gebackene Impostor-Karten (mehrere Blickwinkel, gleiche Toon-Beleuchtung) bzw. Kronendach-Shader, der die Krone als weiche, schattierte Hügel zeigt.
   - **Abnahme:** Screenshot-Reihe zu Fuß mit Blick über 20 m / 60 m / 150 m / 400 m in denselben Wald; die Übergänge dürfen nicht als Stilbruch erkennbar sein; Dreiecksbudget gemessen.
   - **Die eigenen Blender-Bäume liegen vor und sind zu verwenden** (Branch `claude/machines-harvester-drone`, Commit `cf4d70e`, nach dem Workflow per Merge unter `assets/models/trees/`, CC0): `tree_emergent`, `tree_canopy_a`, `tree_canopy_b`, `tree_blossom`, `tree_palm`, `tree_young` jeweils mit `_mid` (≈170–210 Dreiecke) und `_far` (≈46–54), Nah 300–3.100 Dreiecke; dazu `stump_fresh`, `stump_old`, `log_cut`. Sie ersetzen die Quaternius-/Kenney-Bäume über `data/asset_map.json` (gleiche Silhouette über alle Stufen → kein Stilbruch). Laub-Shader/Palette und Wind darauf anwenden; Rinde/Laub-Textur gemäß Punkt 4 ergänzen.
7. Englische Texte sind bekannte Platzhalter (M6); die Sprache folgt dem System, in den Einstellungen umschaltbar.

## 0c. Playtest-Feedback 3 (Zwischenstand D, 2026-11-29, verbindlich – Pflicht in der Fix-Runde)

Lob: UI deutlich besser, Arbeiter-Animationen super. Fehler:
1. **Hubschrauber mit zwei Rotoren:** Das poly.pizza-Modell hat einen eigenen Rotor, zusätzlich dreht der Code einen zweiten → doppelt. Fahrzeugmodelle werden durch eigene Blender-Modelle ersetzt (User liefert, siehe Prompts im Chat / `docs/art/`), bis dahin den eingebauten Rotor nutzen bzw. keinen zweiten hinzufügen.
2. **Flugzeuge ohne Details/„verbuggt“:** ebenfalls durch eigene Blender-Modelle ersetzen.
3. **Gebäude/Statisten wachsen beim Hochfliegen mit (Diorama-Überhöhung):** VERBOTEN. Alles bleibt im Echtmaßstab wie in Satisfactory – aus der Höhe sind Gebäude, Fahrzeuge, Menschen winzig. `STAGE_SCALE`/Überhöhung für Statisten, Gebäude, Fahrzeuge komplett entfernen. Aus großer Höhe übernehmen Boden-Impostor/Straßen/Rauch die Lesbarkeit.
4. **Fahrzeuge fahren rückwärts** (Bulldozer, Lkw usw.): Modell-Vorwärtsrichtung korrigieren (Konvention: Godot −Z = vorne; pro Modell in `data/asset_map.json` ein `yaw_offset`), Test: Bewegungsrichtung · Modell-Vorne > 0.
5. **Fahrzeuge sollen etwas tun:** Bulldozer schiebt (Schild senkt sich, Bäume kippen vorne), Harvester greift/sägt, Lkw wird beladen/fährt Stämme ab, Räder drehen, Rotoren/Propeller drehen – mit den Animationen der Modelle.
6. **Reset und mehrere Spielstände:** Im Menü „Neues Spiel“ (mit Bestätigung) und **Spielstand-Slots** (mind. 3, mit Name/Zeit/Fortschritt, laden/speichern/löschen/wechseln). JSON wie bisher, Migration für bestehenden Einzelspielstand → Slot 1. Tests.
7. **Flüsse zu eckig:** Flussläufe als geglättete Kurven (Catmull-Rom/Spline mit Mäandern), Ufer weich, keine sichtbaren Polygonknicke; gleiche Lage CPU/GPU.
8. **Laden/Ferne „verbuggt“:** sichtbare **Vierecke aus Stümpfen/Stämmen** an Chunk-Grenzen beim Wegfliegen → Chunk-Übergänge weich (Dither-Fade, Ring-Überlappung), Fern-Darstellung der Rodung über Boden-Shader statt abgeschnittener Instanz-Kacheln. **Liegende Stämme verschwinden mit der Zeit** (Abtransport durch Lkw-Crews bzw. Ausblenden nach N Minuten, „Aufräumen“), Stümpfe in der Ferne nur noch als Bodentextur.
9. Englische Platzhalter bleiben bis M6 (bekannt).
10. **Grüner Riesenquader in Nahsicht** (Screenshot zu Fuß an der Rodungsfront, Zwischenstand D): Ein Fern-Stellvertreter (Baumgruppen-Kachel/Kronendach-Block) wird direkt vor dem Spieler gezeichnet und überlagert die Einzelbäume als glatter grüner Kasten. Ursache prüfen (Kachel-Sichtweite/Ring-Grenze nach Gelände/Ursprungsverschiebung, fehlende Mindestdistanz, Kachel nicht ausgeblendet, wo Einzelbäume stehen). Pflicht: Fern-Kacheln nie innerhalb der Einzelbaum-Distanz; Test, der für Spielerpositionen an der Front prüft, dass keine Kachel näher als die Einzelbaum-Reichweite sichtbar ist; Screenshot-Pose „frei_front_nah“ zur Abnahme.

## 0d. Playtest-Feedback 4 – Kompakte Welt (2026-11-29, verbindlich, eigener Folge-Durchlauf nach dem Workflow „Freie Welt“)

Der User: Die Welt ist zu riesig, zu viel Fläche und zu viele einzelne Bäume. Man kommt nicht von A nach B, und das wird zu verbuggt. Entscheidung:
1. **Kompakte Welt:** ein überschaubares Gebiet von wenigen km² mit Hügeln, durchgehendem Fluss, Tafelberg und Schneegipfeln am Rand. Alles ist zu Fuß oder per Fahrzeug in kurzer Zeit erreichbar. Weniger Streaming und weniger Chunk-Grenzen.
2. **Zähler bleibt satirisch:** 390 Mrd. bleiben das Ziel. Ein Baum in der Welt steht für N Bäume in der Statistik (Faktor steigt mit dem Fortschritt, „Konzernstatistik“). Der Simulator muss die Umrechnung abbilden; die Spieldauer-Ziele aus PLAN bleiben gültig.
3. **Baumklassen mit Holzwert (Festmeter):** Jungbaum (schnell, wenig), Kronenbaum (mittel), Urwaldriese (lang, schweres Gerät, viel). Fancy Bäume (Palme, Blüte) bleiben als seltene Sorten mit eigenem Holz. Ertrag je Baum statt „1 Baum = 1 Einheit“.
4. **Anbindung Holzwirtschaft:** Große Bäume liefern mehr und bessere Stämme; das Werk holt aus demselben Baum mehr Wert heraus (siehe `docs/HOLZWIRTSCHAFT.md`).
5. **Nachschub statt Endlosfläche:** zuerst Nachwachsen gerodeter Flächen („nachhaltige Forstwirtschaft“), später per Skill neue Konzessionsgebiete angrenzend („Konzessionsgebiet erweitert“). Kombination ist Standard, solange der User nichts anderes sagt.
6. **Leistung:** weniger, dafür detailliertere Bäume (Blender-Modelle aus `claude/machines-harvester-drone`), damit die Fäll-Animation schön ist und nichts ruckelt.

**Umsetzung (M5.5b Teil 3, 2026-11-28):** Konzessionsgebiet mit 280.000 Weltbäumen (rund 4 km², mittlerer Radius 1,13 km) in einem Talkessel mit Hügeln, einem durchgehenden, glatt mäandrierenden Fluss (0c.7), See, Tafelberg und Bergkranz mit Schneegipfeln; Konzernstatistik `src/core/concession.gd` (ein Weltbaum steht für N = max(1, gefällt / 49.800) Statistik-Bäume, am Ziel 7,8 Mio.); drei Rotationen mit Nachwuchs (Plantage) und Betriebsgelände ohne Nachwuchs; Baumklassen mit Festmetern (`balance.json` `world`); vorgebaute Werkssiedlung (`src/world/settlement.gd`); Konzessions-Erweiterung vorbereitet (`world.expansion_trees`, Skill-Knoten folgt in M6). Einzelheiten und Abweichungen: Änderungslog in `docs/PLAN.md`. Abschnitt 1.1–1.3 beschreibt noch die maßstabsgetreue Amazonas-Welt; Zahlen dort gelten für die Konzernstatistik, nicht mehr für die Fläche.

## 1. Welt-Grundlagen

### 1.1 Zahlen, die alles bestimmen

Rodungsradius ρ an den Stufengrenzen (`zoom_stages`, Dichte 0,07 Bäume/m²):

| Stufe | gefällt bis | ρ | passender Produzent |
|---|---|---|---|
| 1 | 1.000 | 67 m | P1 |
| 2 | 12.000 | 234 m | P2 |
| 3 | 140.000 | 0,8 km | P3 |
| 4 | 1,7 Mio. | 2,8 km | P4 |
| 5 | 20 Mio. | 9,5 km | P5 |
| 6 | 240 Mio. | 33 km | P6 |
| 7 | 2,8 Mrd. | 113 km | P7 |
| 8 | 33 Mrd. | 387 km | P8 |
| 9 | 390 Mrd. | 1.332 km | P9/P10 |

Folge 1: Die Front entfernt sich vom Startpunkt schneller, als man laufen kann. Fahrzeuge müssen pro Stufe rund ×3,5 schneller werden.
Folge 2: Die Front wandert mit `dρ/dt ≈ Rate / (0,07 · 2πρ)`: anfangs < 0,1 m/s, bei P6 um 1 m/s, bei P10 über 200 m/s. Crews zu Fuß sind also nur früh glaubwürdig; später müssen Maschinen, Feuer, Laser und Nanobots das Bild tragen (Abschnitt 5).

### 1.2 Gleitender Ursprung (`src/core/world_origin.gd`)

Auf der GPU sind Positionen `float32`. In 1.000 km Entfernung vom Ursprung beträgt die Auflösung nur noch ~6–12 cm; zu Fuß zittert dann alles.

- `WorldOrigin` hält den Render-Ursprung als zwei `float` (64 bit) in Weltmetern, gerastert auf **2.048 m** (= Periode der Detailkachel, damit Texturen nicht springen).
- Verlagerung, sobald der Spieler > 3 km vom Render-Ursprung entfernt ist. Alle Welt-Nodes hängen unter einem `WorldRoot` und werden um die Differenz verschoben; Shader bekommen `origin_cells` (ivec2, in 2.048-m-Schritten) und rechnen `p_welt = p_lokal + origin`.
- Core-Logik rechnet immer in Weltkoordinaten (64 bit). Nur `src/world/` kennt lokale Koordinaten.
- Tests: Hin- und Rückrechnung exakt; Verlagerung ändert keine Weltposition; Raster-Eigenschaft.

### 1.3 Streaming um die Kamera

Heute stehen Einzelbäume im 360-m-Kreis um den **Ursprung**, die Kachel-Ringe ebenfalls. Neu folgen beide der Kamera.

**`src/core/stream_grid.gd`** (reine Logik): Aus Kamerazelle, Lade-Radius und Entlade-Radius (Hysterese +1 Chunk) die Mengen „laden“, „behalten“, „entladen“; nach Entfernung sortiert. Für Bäume und Kacheln derselbe Code.

**Einzelbäume – `src/world/forest_streamer.gd`** (ersetzt den Einzelbaum-Teil von `forest_renderer.gd`):
- Chunk = 16 × 16 Zellen à 3,78 m (60,5 m), wie bisher. Weltweites, gejittertes Gitter; Position, Art, Größe und Tönung aus einem Hash von `(Zelle, LAYOUT_SEED)` statt aus einem einmal gebauten Kreis. `ForestLayout` wird zu `ForestCells` umgebaut (Chunk-weise statt Kreis, dieselben Maße und Picking-Formeln).
- Rang eines Baums = `ClearingPattern.rank(p)` (gibt es schon). Je Chunk nach Rang sortiert, sichtbar = Anzahl mit Rang ≥ wirksam gefällt (wie bisher über `visible_instance_count`).
- Lade-Radius nach Höhe h über Grund: 360 m bis h = 60 m, linear auf 0 bei h = 250 m. Darüber gibt es nur Kacheln und den Boden-Impostor.
- Aufbau der Puffer (Positionen, Ränge, `PackedFloat32Array`) im `WorkerThreadPool` – `ForestCells` ist reine Logik und damit threadfähig. Auf dem Hauptthread höchstens **2 fertige Chunks je Bild** in MultiMeshes übernehmen. Ziel: ≤ 3 ms Hauptthread je Bild für Streaming.
- Pool aus MultiMesh-Instanzen (keine Allokation beim Laufen).
- Bodennah gilt für alle Fahrzeuge höchstens 45 m/s, darüber wächst die Geschwindigkeit mit der Höhe (2.2). Bei 45 m/s kommen ~9 neue Chunks je Sekunde; das ist mit 2 je Bild gedeckt.

**Baumgruppen-Kacheln** (`forest_tiles.gd` bleibt als Logik, bekommt quadratische, an der Kachelgröße gerasterte Blöcke statt Sektor × Band): Ringe 24 m / 86 m / 311 m mit Außenradien 1,3 / 4,7 / 16,9 km **um die Kamera**. Innenradius des ersten Rings = aktueller Einzelbaum-Radius.

**Boden-Impostor** (`forest_ground.gdshader`): bleibt, bekommt `origin_cells` und die Höhenfunktion (6.1). Er rechnet schon jetzt das Muster je Bildpunkt aus Weltkoordinaten.

**Sicht-Parameter stetig statt je Standort** – `src/core/view_envelope.gd`: Nah-/Fernebene, Nebeldichte, Weltraum-Anteil des Himmels, Schatten an/aus als Funktion der Höhe über Grund, log-interpoliert zwischen den neun vorhandenen Stützstellen aus `vantage_point.gd` (1,7 m … 400 km). So bleiben die abgestimmten Werte erhalten. Test: monoton, Verhältnis Fern/Nah ≤ 2·10⁴, an den Stützstellen identisch zu heute.

### 1.4 Von Hand gefällte Bäume abseits der Front (`src/core/hand_felled.gd`)

Problem: Der Zustand ist eine Funktion von `gefällt`. Fällt der Spieler einen Baum irgendwo im Wald, muss genau dieser Baum weg sein – ohne dass an der Front zusätzlich einer fällt (sonst zählt die Welt doppelt). Das bisherige Tauschen (`ForestClearing.promote`) funktioniert nur im festen Kreis.

Lösung, reine Logik:
- **Einzelbäume:** Menge von Zellen-Schlüsseln mit ihrem Rang (`Dictionary[int, float]`, höchstens 20.000; die ältesten fallen heraus, sobald die Front sie überholt hat – dann sind sie ohnehin gerodet).
- **Flächen („Schneisen“)** für Fahrzeug-Werkzeuge: Liste aus Kreisen `(Mitte, Radius, Rang der Mitte)`, höchstens 256.
- **Wirksam gefällt fürs Muster:** `f_muster` so, dass `f_muster + (Bäume in Einträgen mit Rang ≥ f_muster) = gefällt`. Mit einer nach Rang sortierten Liste ist das eine kurze Suche. Überholt die Front einen Eintrag, zählt er wieder im Muster mit – stetig und exakt.
- Der Streamer behandelt Zellen in der Menge bzw. in einer Schneise als gefällt; der Boden-Shader bekommt die 16 nächsten Schneisen als Uniform-Array.
- Im Spielstand: die jüngsten 2.000 Einzelbäume und alle Schneisen (wenige kB).
- Tests: Summe bleibt exakt `gefällt`; Monotonie; Überholen; Kappung; Rundlauf im Spielstand.

---

## 2. Spieler, Fahrzeuge, Steuerung

### 2.1 Tastenbelegung

Im Spiel ist die Maus immer gefangen; Mausbewegung = Umsehen (Empfindlichkeit in den Einstellungen, Y umkehrbar).

| Taste | Zu Fuß | Bodenfahrzeug | Schweber (Heli, Orbitalfähre) | Flügler (Flugzeug, Jet, Raumgleiter) |
|---|---|---|---|---|
| Maus | Umsehen | Umsehen (Kopf frei, Fahrzeug folgt der Lenkung) | Blick = Kurs | Blick = Kurs (Nase folgt dem Fadenkreuz) |
| W/S | vor/zurück | Gas/Bremse | vor/zurück | Schub +/− |
| A/D | seitwärts | lenken | seitwärts | rollen/Kurve |
| Leertaste | **Springen** | Handbremse | steigen | steigen |
| Strg (oder C) | – | – | sinken | sinken |
| Umschalt | sprinten | – | Eilgang | Nachbrenner |
| Linke Maustaste | Werkzeug (Klick oder halten) | Fahrzeug-Werkzeug | Fahrzeug-Werkzeug | Fahrzeug-Werkzeug |
| E | einsteigen / ansprechen | aussteigen | aussteigen (am Boden) | Absprung mit Fallschirm bzw. Landung am Flugfeld |
| R (halten) | Fahrzeug-Rad: besessenes Fahrzeug anfordern | | | |
| T | Dienstreise (Schnellreise: Basis, Feldbüro) | | | |
| Tab | Wachstumsstrategie (Skill-Tree), Maus frei | | | |
| Q | empfohlenen Kauf sofort tätigen | | | |
| F | Ereignis-Aktion (Widerstand beilegen, Prüfer per Funk) | | | |
| J | Quartalsbericht öffnen | | | |
| Esc | Pause/Einstellungen, Maus frei | | | |
| F3 | Debug-Menü (wie bisher), Maus frei | | | |

Neue Input-Aktionen in `project.godot`: `jump`, `sprint`, `descend`, `interact`, `vehicle_wheel`, `fast_travel`, `toggle_tree`, `quick_buy`, `event_action`, `open_report`. `skip_ascent` und `toggle_shop` entfallen.

Öffnet der Spieler in der Luft ein Menü, hält ein **Autopilot** das Fahrzeug: Schweber stehen, Flügler kreisen (die Kreis-Bewegung aus `VantageMath` wird dafür weiterverwendet).

### 2.2 Fuhrpark

Neuer Abschnitt `vehicles` in `balance.json` (Validator in `defs.gd`): `id`, `name_key`, `desc_key`, `cost`, `req_producer`, `req_count`, `controller` (`walk|drive|hover|wing`), `speed_ground`, `speed_ref_height`, `ceiling`, `tool` (Verweis auf ein Fahrzeug-Werkzeug), `tool_upgrade` (Verweis auf vorhandenes `pN_click`).

Geschwindigkeit: `v_max(h) = speed_ground · (1 + h / speed_ref_height)`. In Bodennähe langsam (Streaming, Gefühl), in der Höhe schnell (sonst wäre der Kontinent nicht erreichbar). Das ist bewusst unrealistisch und wird nicht erklärt.

| Fahrzeug | frei ab | Kosten | Steuerung | v am Boden → an der Gipfelhöhe | Gipfelhöhe | ρ der Stufe / Anflug |
|---|---|---|---|---|---|---|
| Zu Fuß | Start | – | walk | 5,5 m/s (Sprint 8,5), Sprung 1,1 m | – | 234 m / 30 s |
| Pick-up | P2 ×1 | 1.500 $ | drive | 20 m/s auf Rodung und Straße | – | 0,8 km / 40 s |
| Bulldozer | P3 ×1 | 6.000 $ | drive | 6 m/s, fällt bei Berührung | – | (Werkzeug, kein Reisefahrzeug) |
| Harvester | P4 ×1 | 90.000 $ | drive | 8 m/s, Greifarm 10 m | – | (Werkzeug) |
| Hubschrauber | P5 ×1 | 1,2 Mio. $ | hover | 45 → 110 m/s | 800 m | 9,5 km / 90 s |
| Kleinflugzeug | P6 ×1 | 50 Mio. $ | wing | 90 → 390 m/s | 5 km | 33 km / 85 s |
| Frachtjet | P7 ×1 | 600 Mio. $ | wing | 250 m/s → 2 km/s | 20 km | 113 km / 57 s |
| Raumgleiter | P8 ×1 | 20 Mrd. $ | wing | 0,6 → 10 km/s | 120 km | 387 km / 38 s |
| Orbitalfähre | P9 ×1 | 900 Mrd. $ | hover | 2 → 30 km/s | 450 km | 1.332 km / 45 s |

Begründungen:
- **Kosten ≈ 25–35 % des Grundpreises des freischaltenden Produzenten**: sofort nach dem Freischalten bezahlbar, verzerren das Balancing nicht (Abschnitt 4).
- **Gipfelhöhen = die bisherigen Standort-Höhen** (300 m, 1,5 km, 5 km, 20 km, 100 km, 400 km, jeweils mit etwas Luft). Der bestehende Passungs-Test (`VantageMath.fit_ratio`: sichtbare Fläche zu Stufenfläche zwischen 0,5 und 2) wird auf „Blick von der Gipfelhöhe“ umgeschrieben.
- **Hubsteiger und Ballon** entfallen als Standorte. Der Hubsteiger wird ein besteigbarer Aussichtsturm am Basislager (E = hoch/runter, Rahmen und Modell vorhanden); der Ballon entfällt ersatzlos.
- Vier Steuerungsarten statt neun: `walk`, `drive`, `hover`, `wing`. Jedes Fahrzeug ist nur ein Datensatz plus Modell plus Cockpitrahmen.

**Ein- und Aussteigen:** E innerhalb von 3 m. Kurze Überblendung (0,25 s Kamerafahrt zum Sitz), Cockpitrahmen aus `cockpit_frames.gd` erscheint. Aussteigen stellt den Spieler links neben das Fahrzeug; das Fahrzeug bleibt in der Welt stehen (Position im Spielstand).
**Anfordern:** R halten öffnet ein Rad mit den besessenen Fahrzeugen; das gewählte wird binnen 2 s geliefert (Bodenfahrzeuge fahren vor, der Hubschrauber setzt auf). Flügler stehen nur an Flugfeldern (Basislager, Feldbüro). So ist niemand gestrandet.
**Flügler bewusst arcadig:** kein Strömungsabriss, Mindesthöhe 60 m über Grund (automatisch), Start als 3-s-Automatik vom Flugfeld, Landung per E über einem Flugfeld (Automatik) oder **Absprung mit Fallschirm** (E, überall; das Flugzeug fliegt allein zum Flugfeld zurück). Der Fallschirm ist zugleich der schnellste Weg von der Übersicht zurück in den Wald.
**Schweber:** landen überall auf freiem Boden mit Neigung < 15°.

### 2.3 Bewegungslogik ohne Physik-Engine

`src/core/player_motion.gd` (reine Logik, testbar): Zustand `(pos, vel, on_ground)`, Eingabe, `dt` → neuer Zustand.
- Boden = `Terrain.height(x, z)`; Schwerkraft 12 m/s², Sprung-Startgeschwindigkeit 5,1 m/s (1,1 m hoch, 0,85 s in der Luft), Luftsteuerung 40 %.
- Hänge: zu Fuß bis 45°, Bodenfahrzeuge bis 28°, darüber Abrutschen. Tafelberg-Wände sind damit nur aus der Luft erreichbar.
- Wasser: tiefer als 0,6 m bremst zu Fuß auf 50 %, tiefer als 1,4 m schwimmt man (Augenhöhe an der Oberfläche). Bodenfahrzeuge halten bei 0,5 m Tiefe an.
- Stämme: Kreis-Kollision gegen stehende Bäume der 3 × 3 Nachbarzellen (Stammradius × Größe + 0,3 m), ebenso große Felsen. Bulldozer: Berührung fällt statt zu blocken.
- `src/core/vehicle_motion.gd`: `drive` (Gas, Lenkwinkel, Haftung vereinfacht), `hover` (Trägheit, Höhe über Grund begrenzt durch Gipfelhöhe), `wing` (Kurs folgt Blick mit begrenzter Drehrate, Schub, Mindesthöhe).
- `src/core/fleet.gd`: besessene Fahrzeuge, Kauf über `Economy`-Kosten, Freischaltregel, Standorte.

`src/world/player_rig.gd` ersetzt `first_person_rig.gd`: Körper → Kopf → Kamera → Werkzeug; liest Eingaben, ruft die Core-Logik, setzt Sicht-Parameter aus `ViewEnvelope`. Werkzeug-Schwung, Kamera-Wackler, `HeldTool`, `HarvesterArm` werden übernommen.

### 2.4 Lager, Schnellreise, Orientierung

- **Basislager** am Ursprung (Startlichtung): Sägewerk-Attrappe, Holzpolter, Parkplatz, Flugfeld (ab Kleinflugzeug), Aussichtsturm. Seit dem Fabrik-Umbau (Paket C, 2026-12-02) stehen Baubüro, Tankstelle, Holzlager und Hangar nicht mehr (ohne Funktion; Modelle bleiben für eine spätere baubare Tankstelle/Hangar); gekaufte Fahrzeuge stellt der Spieler selbst ab (Ghost grün/rot, R dreht, Esc = Heimatplatz).
- **Feldbüro**: auf der dem Spieler nächsten Hauptstraße bei 0,9 · ρ. Zieht um, sobald ρ um den Faktor 1,25 gewachsen ist (Ticker-Meldung). Hat ein kleines Flugfeld.
- **Dienstreise (T):** Auswahl Basis / Feldbüro; 1,5 s Fahrt in Ego-Sicht (Beifahrersitz, Scheibe beschlagen) statt harter Schnitt. Nicht im Flug.
- **Kompass-Leiste** oben in der Mitte: Markierungen für Basis, Feldbüro, eigenes Fahrzeug, nächste Rodungsfront („Front 2,3 km“), Umweltprüfer. Keine Karte von oben – das war der Kritikpunkt.

### 2.5 Wie das Ausmaß sichtbar bleibt

1. Jedes Flugzeug darf höher; aus der Gipfelhöhe passt die aktuelle Stufenfläche ins Bild (Test wie bisher).
2. Die Fischgräte ist ab Hubschrauber-Höhe lesbar (Boden-Impostor und Kacheln sind unverändert).
3. Kompass-Entfernung zur Front und Höhenmesser machen die Größenordnung zur Zahl.
4. Die Maßstabsangabe („1 Waldstück ≈ … Bäume“, `scale_bar.gd`) erscheint, sobald man über 250 m fliegt.
5. Wahrzeichen bleiben Toast und Ticker.
6. Der stärkste Effekt entsteht von selbst: Wer am Basislager landet, steht in der Ödnis und braucht mit jedem Fahrzeug länger bis zum nächsten Baum.

---

## 3. Fällen in Reichweite

### 3.1 Regel

- Ziel = erster stehender Baum (bzw. erstes Waldstück) auf dem Strahl durch die Bildmitte **innerhalb der Reichweite** des aktiven Werkzeugs. Das Fadenkreuz zeigt drei Zustände: kein Ziel (klein, grau), Ziel in Reichweite (Ring), Treffer (Puls).
- Linksklick = ein Schlag. **Halten** = Dauerschlag mit 4 Schlägen/s; schnelles Einzelklicken bis 8/s wird angenommen. So bleibt Klicken belohnt, ohne Pflicht zu sein.
- Jeder Schlag mit Ziel ruft `GameManager.click()` – dieselbe Formel wie heute (`trees_per_click` + `click_rate_pct` × Bäume/s, Einkommen über `Economy.click_income`). **Ohne Ziel kein Ertrag**, nur der Schwung in die Luft. Die bisherige Ausnahme „freier Boden zählt trotzdem“ entfällt.
- Nanobot-Finale: Übertakten per Linksklick braucht kein Ziel (die Nanobots sind überall).

### 3.2 Werkzeuge

| Träger | Werkzeug | Reichweite | Wirkung eines Schlags | Schaltet frei |
|---|---|---|---|---|
| zu Fuß | K1–K3 Äxte | 3,0 m | Kerbe am Zielbaum; bei K1 fällt er mit dem 7. Schlag (wie heute) | `tools` |
| zu Fuß | K4 Motorsäge | 3,5 m | Dauerton beim Halten | `tools` |
| Bulldozer | Schild | Berührung, 4 m breit | je berührtem Baum ein Schlag, höchstens 4/s | `p3_click` |
| Harvester | Fällkopf (`harvester_arm.gd`) | 10 m | Arm greift den Zielbaum | `p4_click` |
| Hubschrauber | Hängesäge am Seil | Kreis 15 m unter dem Heli, Flughöhe ≤ 60 m | Schneise | `p5_click` |
| Kleinflugzeug | Drohnen-Abwurfbehälter | Zielpunkt bis 600 m voraus | Schneise | `p6_click` |
| Frachtjet | Palettenabwurf (Drohnenschwarm) | Zielpunkt bis 4 km | Schneise | `p7_click` |
| Raumgleiter | Roboter-Landekapsel | Zielpunkt | Schneise | `p8_click` |
| Orbitalfähre | Handsteuerung des Schneidelasers | Zielpunkt | Schneise | `p9_click` |
| alle | Nanobot-Übertaktung | überall | Wärmelast (Finale) | `p10_click` |

Vor dem Kauf des zugehörigen `pN_click` hat das Fahrzeug kein Werkzeug (man steigt aus und sägt selbst). `p1_click`, `p2_click` und `click_grip` bleiben Handwerkzeug-Verbesserungen. **Die Zahlen der Klick-Upgrades ändern sich nicht**, nur Name, Beschreibung und Icon. So bleibt jedes Klick-Upgrade bis zum Ende ein spürbarer Schritt: ein neues Werkzeug.

### 3.2b Fäll-Animation (User-Wunsch 2026-11-29, verbindlich)

Der Hieb muss sich gut anfühlen. Pro Schlag sichtbar und hörbar:
- **Schwung:** Axt-/Werkzeug-Animation in der Ego-Hand (vorhandenes `tool_swing.gd` weiterverwenden: Ausholen, Treffer-Stopp 40 ms „Hitstop“, Rückfedern), leichter Kamera-Wackler (`camera_shake.gd`).
- **Kerbe:** am Stamm wächst eine keilförmige Kerbe in Schlagrichtung (Tiefe = angesammelter Anteil 0…1, z. B. per Vertex-Shader-Einschnitt oder austauschbarem Kerben-Mesh), Späne-Partikel und 2–4 fallende Blätter aus der Krone, Stamm wackelt kurz (gedämpfte Feder).
- **Fortschritt:** dünner Ring am Fadenkreuz zeigt den Anteil bis zum Fall (Hiebe = ceil(1 / Bäume je Schlag)).
- **Kurz vor dem Fall** (letzter Hieb): Knarzen, Krone neigt sich 3–5°.
- **Fall:** Baum kippt **vom Spieler weg** (bzw. von der Crew weg), vorhandene Fall-Kurve (`fall_motion.gd`: Squash & Stretch, Hüpfer) mit Aufprall-Staub, Blätterwolke, Bodenwackler in Nähe, Baumfall-Sound 3D; der Stumpf bleibt mit heller Schnittfläche stehen, der Stamm liegt noch einige Sekunden (dann Ausblenden/Abtransport durch Lkw-Crew, falls in der Nähe).
- **Motorsäge:** Dauerton beim Halten, Funken/Späne-Strahl statt einzelner Kerben, Baum fällt nach kurzer Sägezeit; **Harvester:** Fällkopf greift sichtbar, sägt, legt den Stamm ab.
- **Mehr als ein Baum je Schlag:** Zielbaum mit voller Animation, Nachbarn kippen gestaffelt (Kette), ab Schneise übernimmt die Fall-Welle (Abschnitt 5.3).
- **Crews** nutzen dieselben Bausteine (Kerbe, Wackeln, Fall weg von der Figur), nur mit der Animationsbudget-Grenze aus 5.5.
- Reine Logik testbar in `src/core/` (z. B. `chop_state.gd`: Anteil, Hiebe bis zum Fall, Fallrichtung aus Spielerposition; Tests).
- Screenshots: Kerbe halb, Baum im Fall, Stumpf danach.

### 3.3 Wenn ein Schlag mehr als einen Baum wert ist

- Bis ~20 Bäume je Schlag: der Zielbaum fällt, die nächsten stehenden Bäume im Umkreis kippen als Kette hinterher (jeder ein Eintrag in `HandFelled`).
- Darüber: eine **Schneise** – Kreis um den Zielpunkt mit Fläche = Bäume / 0,07 je m². Solange der Spieler weiter auf oder an dieselbe Schneise zielt, wächst sie; ein neues Ziel beginnt eine neue. Beispiel: 1 % von 1 Mio. Bäumen/s = 10.000 Bäume je Schlag = Kreis mit 213 m Radius. Das ist aus dem Hubschrauber genau die richtige Größe.
- Schwebende Zahl am Zielpunkt wie bisher (`floating_numbers.gd`).

### 3.4 Rolle des Klickens im Incremental-Kern

- Minute 0–10: Hauptquelle. Hingehen, sieben Schläge, Baum fällt. Das ist die Verankerung des ganzen Spiels.
- Danach: 10–13 % Zusatz zum Einkommen (unverändert, siehe Änderungslog M1), Umweltprüfer, Übertakten im Finale. Wer nichts tut, verliert nichts; wer sägt, sieht es.
- Neu ist ein räumlicher Anreiz: Klicken geht nur dort, wo noch Wald steht. Wer klicken will, muss der Front folgen – dafür sind die Fahrzeuge da. Wer nicht will, schaut den Crews zu (Feedback 5: „später ist gerade cool, dass andere es übernehmen“).

### 3.5 Umweltprüfer und Widerstände in der Welt

- **Umweltprüfer** (`inspector_figure.gd`, künftig Quaternius `Suit_Male` mit Klemmbrett): erscheint zu Fuß oder im Bodenfahrzeug 8–14 m vor dem Spieler und läuft auf ihn zu; E oder Linksklick in 4 m Reichweite = Bestechung. In der Luft meldet er sich per Funk: HUD-Sprechblase, Taste F. Die 12 s Sichtbarkeit bleiben.
- **Widerstände**: HUD-Karte mit Taste F zum Beilegen (Maus bleibt gefangen). Bei Blockade stehen zusätzlich Absperrgitter und Fahrzeuge quer auf der nächsten Hauptstraße; die Crews an der Front stehen sichtbar herum (Leerlauf-Animation). Keine Demonstranten-Figuren (Ton-Regel: keine Witze über Opfer; die Blockade bleibt gesichtslos).

---

## 4. Balancing und Simulator

Ziel: 72 Asserts bleiben, Werte in `balance.json` möglichst unverändert.

| Änderung | Wo | Wirkung |
|---|---|---|
| Reichweiten-Faktor `click_duty` je Profil (aktiv 0,85 früh, 1,0 spät; ungeschickt 0,7 / 1,0) | `tools/balance_runner.gd` | früh ~15 % weniger Klick-Ertrag (Laufwege zwischen Bäumen); erwartet: P1–P2 wenige Sekunden später. Falls „erstes Werkzeug-Upgrade < 60 s“ reißt: K2 von 15 $ auf 12 $ |
| Fahrzeugkäufe: gekauft, sobald Kosten ≤ 20 % des Kapitals | `balance_runner.gd`, `Economy` | Kapitalsenke von ~0,3 Stufenkosten je Stufe; erwartete Verschiebung der Gesamtzeit < 2 % |
| Neuer Assert **„Fahrzeug bezahlbar“**: jedes Fahrzeug ≤ 120 s nach dem ersten Kauf seines Produzenten gekauft (aktiv) | `balance_sim.gd` | verhindert Stranden |
| Neuer Assert **„Anfahrt“**: zu jedem Messpunkt des Profils „aktiv“ gilt `ρ(gefällt) / v_reise ≤ 180 s` mit dem schnellsten besessenen Fahrzeug (v an dessen Gipfelhöhe bzw. am Boden) | `balance_sim.gd`, Formel in `src/core/fleet.gd` | sichert die Tabelle in 2.2 gegen spätere Balancing-Änderungen |
| Fahrzeuge zählen als „kaufbares Upgrade“ | Assert „nie länger als 3 min ohne Kauf“ | hilft eher |

Unverändert: Produzenten, Multiplikatoren, Veredelung, Weichen, Ereignisse, Finale, Offline-Rechnung, Wahrzeichen. `zoom_stages` bleibt für Wahrzeichen-Taktung, Maßstab und Crew-Auswahl bestehen, steuert aber keinen Standort mehr.

---

## 5. Sichtbare Crews

### 5.1 Grundsatz

Die Simulation bleibt analytisch; gezeigt werden **Repräsentanten**. Drei Schichten, die zusammen jeden gefällten Baum in Sichtweite erklären:

1. **Fall-Welle (GPU):** jeder Einzelbaum, dessen Rang überschritten wird, kippt um – ohne CPU-Kosten.
2. **Helden-Fälle (CPU):** die bis zu 12 kamera­nächsten Fälle laufen über die vorhandene `FallMotion` (Squash & Stretch, Späne, Ton, Kamera-Wackler).
3. **Crews (`CrewDirector`):** Figuren und Maschinen stehen an genau den Bäumen, die als Nächste fallen.

### 5.2 `src/core/crew_plan.gd` (reine Logik)

Eingabe: Produzentenbestand, Rate je Produzent, ρ, Spielerposition, Höhe, Widerstand aktiv. Ausgabe: Liste von `Unit(kind, site, slot)`.
- **Einsatzstellen:** bis zu 3 Punkte auf der Front, die dem Spieler am nächsten liegen (`MachineExtras.front_point` gibt es schon), dazu Hauptstraßen-Abschnitte und die Lager.
- **Anzahl je Art:** logarithmisch im Bestand wie `MachineExtras.count`, Obergrenzen siehe Tabelle. `machine_extras.gd` geht in `crew_plan.gd` auf (Bänder, Platzierung, Tests werden übernommen).
- **Ziele:** Jede Bodeneinheit beansprucht den stehenden Baum mit dem kleinsten Rang in 40 m Umkreis ihrer Stelle, der noch nicht vergeben ist (Abfrage an `ForestCells`). Fällt der Baum (Rang < wirksam gefällt), geht sie zum nächsten. Die Reihenfolge bestimmt weiter allein das Muster; die Figuren **folgen** der Simulation, sie steuern sie nicht. Deshalb ist nichts davon balancing-relevant und alles deterministisch testbar.
- **Darstellungs-Stufe nach Front-Tempo** `v_front = Rate / (0,07 · 2πρ)`: < 0,3 m/s Handarbeit sichtbar; 0,3–5 m/s Maschinenlinie; 5–50 m/s Feuer, Drohnen, Roboter; > 50 m/s Laser und Nanobot-Welle. Die niedrigeren Stufen bleiben als Beiwerk an Straßen und Lagern.
- Tests: Anzahlen, Obergrenzen, Determinismus, Ziele sind stehende Bäume mit minimalem Rang, keine Einheit im Wasser oder im stehenden Wald (außer Fällende am Rand), Leerlauf bei Widerstand.

### 5.3 Fall-Welle im Shader

- Je Instanz steht der Rang relativ zum Chunk (0…1) im freien Kanal von `INSTANCE_CUSTOM` (heute nur Tönung).
- Je Chunk zwei Werte: `fall_pos` = (wirksam gefällt − Rang-Minimum) / Spanne, `fall_width` = Rate × 1,4 s / Spanne.
- Vertex-Shader: Kippwinkel = `smoothstep` über `(fall_pos − rang) / fall_width`, Drehung um den Stammfuß in eine Hash-Richtung, am Ende leicht einsinken; der Stumpf (eigenes MultiMesh wie bisher) erscheint beim Aufprall.
- `visible_instance_count` zählt Bäume mit Rang ≥ gefällt − Fenster. Bei Sprüngen (Laden, Offline, Debug) ist das Fenster 0.
- Je-Chunk-Werte: bevorzugt `instance uniform`; falls der Compatibility-Renderer das in 4.7.2 nicht kann, ein `ShaderMaterial` je Chunk (jeder Chunk ist ohnehin ein eigener Draw-Call).
- Kacheln (Baumgruppen) bekommen dieselbe Technik als Einsinken + Staubring. Der Boden-Impostor zeichnet an der Front einen 1–2 Bildpunkte breiten hellen Saum (frisch geschlagen), damit die Bewegung auch aus 5 km Höhe sichtbar ist.
- Brandrodung und Nanobots sind Varianten derselben Welle: Verkohlen (dunkel, schrumpfen, Glut-Partikel) bzw. Zerfall zu grauem Staub.

### 5.4 Besetzung

| Produzent | Sichtbar an der Front | An Straße/Lager | Assets | Obergrenze |
|---|---|---|---|---|
| P1 Tagelöhner | Arbeiter mit Axt hacken am Zielbaum, tragen Stämme | – | Quaternius Ultimate Animated Character `Worker_Male` + Axt (poly.pizza bzw. Kenney Survival Kit) am `BoneAttachment3D`; Animationen `SwordSlash`, `Walk_Carry`, `Idle` | 8 |
| P2 Kettensägen-Trupp | Dreiergruppen mit Kettensäge, 3D-Ton | Pick-ups | `Worker_Male`-Varianten + Kettensäge (poly.pizza), Ton „Kettensäge“ | 9 |
| P3 Bulldozer | Bulldozer schieben eine Linie, Bäume kippen vor dem Schild | – | vorhandener Statist (Kenney/ToonMesh) | 6 |
| P4 Harvester | Harvester greifen, entasten, legen ab | Holz-Lkw im Pendelverkehr | vorhandener Harvester + `harvester_arm.gd`; Lkw und Muldenkipper (poly.pizza) | 6 + 12 Lkw |
| P5 Brandrodung | Flammensaum entlang der Front, Rauchsäulen | Tankwagen | Partikel + vorhandenes `smoke_mesh` | 1 Saum je Stelle |
| P6 Tochterfirma | – | Containerbüros, `Suit_Male` mit Klemmbrett, Lkw-Kolonnen, Schranke | Quaternius `Suit_Male`, Kenney Car Kit, Farm-Gebäude | 4 Figuren, 20 Lkw |
| P7 Laser-Drohnen | Schwarm über der Front, kurze Strahlen auf Kronen | – | Drohnen (poly.pizza), vorhandenes `laser_mesh` | 40 |
| P8 Roboterfabrik | Schreitroboter fällen im Gehen | Fabrik stößt Drohnen aus | Quaternius Mechs (vorhanden), Fabrik (vorhanden) | 6 |
| P9 Orbitallaser | Strahlen wandern die Front entlang, Glutspur | – | vorhandenes `laser_mesh` | 5 |
| P10 Nanobots | graue Welle frisst den Wald, glitzernder Schwarm | – | Wellen-Variante 5.3 + Partikel | – |

Fliehende Tiere (`fleeing_animals.gd`) bleiben und laufen jetzt vor der lokalen Front her.

### 5.4b Arbeitsabläufe statt Deko (User-Feedback nach Playtest 2026-11-29, verbindlich)

Der User hat den M5-Stand gespielt: Die Statisten „fahren nur herum“, man sieht nicht, wie Bäume abgebaut werden. **Abnahmekriterium für Teil 4:** Jeder sichtbare Produzent führt eine erkennbare, animierte Arbeitskette an echten Bäumen aus, und der Baum fällt genau dann, wenn die Arbeit erledigt ist.

- **Zustandsautomat je Crew-Mitglied** (reine Logik in `src/core/crew_plan.gd` bzw. `crew_task.gd`, getestet): `zum_Baum_gehen → Position_einnehmen → arbeiten (n Animationszyklen) → Baum_fällt (Fäll-Animation aus 3.2b: Kerbe, Wackeln, Fall weg von der Figur) → nächsten Baum wählen`. Bäume werden aus der Liste der als Nächstes fallenden Bäume reserviert (keine zwei Crews am selben Baum). Gehen mit Wegfindung auf dem Gelände (gerade Linie + Ausweichen um Stämme reicht), Füße auf Geländehöhe, Blick zum Baum.
- **P1 Tagelöhner:** Cartoon-Mensch (Quaternius `Worker_Male`/`Worker_Female`, Bauhelm oder Kappe) läuft hin, holt aus, **mehrere sichtbare Axthiebe** mit Spänen und Ton, Baum fällt, Arbeiter wischt sich die Stirn / geht weiter. Gelegentlich trägt einer einen Stamm weg.
- **P2 Kettensägen-Trupp:** 2–3 Figuren; einer sägt (Säge am Hand-Knochen, Vibration, Späne-Strahl, 3D-Kettensägen-Ton), einer sichert/zeigt die Fallrichtung, Baum fällt, Trupp zieht weiter; Pick-up parkt in der Nähe.
- **P3 Bulldozer:** fährt sichtbar gegen eine Baumreihe, Bäume kippen vor dem Schild in Fahrtrichtung.
- **P4 Harvester:** fährt an den Baum, **Kranarm greift**, sägt, Baum kippt in den Greifer, wird entastet und abgelegt; Holz-Lkw holt Stämme an der Straße ab (Polter wird kleiner).
- **Eigene Modelle (vom User per Blender erzeugt, CC0, Branch `claude/machines-harvester-drone`, nach dem Workflow per Merge unter `assets/models/machines/`):** `harvester.glb` (≈5.500 Dreiecke, Animationen `Drive`, `Reach`, `Grab`, `Cut`, `Lift`, `Idle`) und `drone.glb` (≈1.400 Dreiecke, `Hover`, `Fly`, `Fire` mit Laser). **Diese Modelle für P4-Harvester und P7-Drohnen verwenden** (statt Kenney-Traktor/Space-Kit-Schiffen), Echtmaßstab. Der Branch wird nach dem Workflow nach `milestone/m5` gemergt (Credits-/Plan-Eintrag und Export-Ausschluss kommen von dort; den Export-Ausschluss bei Nutzung aufheben).
- **P5 Brandrodung:** Flammensaum wandert sichtbar, Bäume verkohlen/kippen, Rauch.
- **P6 Tochterfirma:** `Suit_Male` mit Klemmbrett zeigt Arbeitern Bäume an, Lkw-Kolonnen.
- **P7 Laser-Drohnen:** Drohnen **deutlich sichtbar** (ausreichend groß, Rotoren drehen, Positionslichter), fliegen zum Baum, kurzer Laserstrahl, Baum fällt, Drohne fliegt weiter; Schwarmverhalten.
- **P8 Roboterfabrik:** Mechs stapfen hin, schlagen Bäume um (vorhandene `Punch`-Animation), Fabrik stößt Drohnen aus.
- **P9/P10:** wandernde Laser-Glutspur bzw. glitzernder Nanobot-Schwarm, der Bäume sichtbar „zersetzt“ (Partikel, Baum sinkt zusammen).
- **Aussehen der Menschen:** einheitlicher Cartoon-Look passend zu den UI-Icons (`assets/ui/skill_icons/p1.png`, `p2.png`: grüne Kappe/Bauhelm, Overall, freundlich). Quaternius-Figuren dürfen per Material-Override in diese Farben umgefärbt werden; Varianten (Bart, Helmfarbe, Größe) gegen Klon-Optik.
- **Animationen:** aus den Quaternius-Character-Clips (Walk, Run, Idle, SwordSlash/Punch als Hieb, Carry, Wave …). Fehlt eine passende Arbeits-Animation, wird sie prozedural auf das Rig gelegt (Knochen-Rotation per Tween auf Arme/Oberkörper), statt eine zweite Rig-Bibliothek zu mischen.
- **Wo:** Crews arbeiten an der echten Rodungsfront nahe dem Spieler (≤ 60 m volle Animation) und – damit man sie findet – an einem Kompass-Marker „Einsatzstelle“; aus der Luft sind die Maschinen (Harvester, Lkw, Drohnen) weiterhin als bewegte Instanzen sichtbar.
- **Screenshots (Pflicht):** Tagelöhner mitten im Axthieb an einem Baum mit Kerbe, Kettensägen-Trupp beim Sägen, Harvester mit gegriffenem Baum, Drohnen mit Laser auf eine Krone, Baum im Fall neben einer Crew.

### 5.5 Animationsbudget

| Entfernung | Darstellung | Höchstzahl | Dreiecke |
|---|---|---|---|
| ≤ 60 m | Figuren mit Skelett (ein gemeinsames Rig: Quaternius), `AnimationPlayer`; ab 30 m nur jedes zweite Bild aktualisiert | 24 | ~100.000 |
| 60–220 m | „Stop-Motion“-Stellvertreter: 3 gebackene Posen je Tätigkeit als starre Meshes im MultiMesh, Posenwechsel alle 0,25 s (Kenney Mini Characters als Vorlage oder aus dem Quaternius-Rig gebacken) | 300 | ~45.000 |
| > 220 m | keine Figuren | – | – |
| Maschinen ≤ 80 m | Szenen-Instanzen mit drehenden Rädern, Arm, Rotor | 8 | ~25.000 |
| Maschinen bis 1,5 km (× Überhöhung aus der Luft wie `STAGE_SCALE`) | starre MultiMesh-Instanzen, Transformation je Bild auf der CPU | 200 | ~250.000 (heutiger Wert) |
| Ton | 3D-Stimmen (Kettensäge, Motor, Baumfall) | 8 gleichzeitig | – |

Gesamt Crews ≤ 0,45 Mio. Dreiecke im schlimmsten Fall. KayKit Character Animations passt nur zum KayKit-Rig und wird **nicht** genutzt (ein Rig, eine Animationsbibliothek); Kenney Blocky Characters ebenfalls nicht.

### 5.6 Ton und Musik (kurz, Anschluss an M5 Schritt 4)

- Regenwald-Ambiente und Vögel: Lautstärke = Anteil stehenden Waldes im 150-m-Umkreis. In der Ödnis ist es still. Das ersetzt jeden Kommentar.
- Kettensäge, Baumfall, Hubschrauber, Propeller: 3D an Crews bzw. als Schleife am eigenen Fahrzeug.
- Musik (CC-BY, Namensnennung in `docs/CREDITS.md` und Lizenz-Screen): „Local Forecast – Elevator“ im Skill-Tree und in Dialogen (Fahrstuhlmusik zur Strategie), „Carefree“ / „Fluffing a Duck“ zu Fuß, „Monkeys Spinning Monkeys“ ab Maschinenphase, „Sneaky Snitch“ solange der Umweltprüfer sichtbar ist, „Wallpaper“ ab Raumgleiter.

---

## 6. Gelände, Wasser, Boden

### 6.1 Höhenfeld – `src/core/terrain.gd` (reine Logik)

`height(x, z) = makro(x, z) + maske(x, z) · detail(x, z)`
- **Makro (analytisch, identisch in GDScript und GLSL):** Summe aus 5 Sinus-Produkten mit Wellenlängen 3–40 km für sanftes Hügelland (±25 m) plus **Tafelberge**: wo eine zweite Sinus-Summe eine Schwelle überschreitet, hebt ein steiles `smoothstep` ein Plateau um 120–400 m an (etwa 1,5 % der Fläche, Durchmesser 1–4 km). Tafelberge passen zur Region, sind im Low-Poly-Stil billig und von jedem Flugzeug aus Landmarken.
- **Detail (gebacken):** eine kachelbare 256 × 256-Kachel (8 m je Texel, Periode 2.048 m), beim Start aus dem Seed erzeugt (Wertrauschen, 4 Oktaven, ±5 m), als `RF`-Textur für den Shader und als `PackedFloat32Array` für die CPU. Der Shader interpoliert von Hand mit `texelFetch` (bilinear, exakt wie die CPU) – so stehen Bäume, Figuren und Spieler nie über oder unter dem Boden.
- **Seen:** wo `height < −2,5 m` liegt Wasser. Die Detail-Amplitude ist so gewählt, dass ~3 % der Fläche Tümpel und kleine Seen (10–80 m) sind. **Flussarme:** zwei mäandernde Rinnen im Makro (Abstand zu einer Sinuskurve), 30–60 m breit; im Großen decken sie sich mit den Flüssen, die `forest_ground.gdshader` schon zeichnet (`rivers()`), deren Parameter nach `Terrain.shader_params()` wandern.
- **Schutzzone:** im Umkreis von 150 m um den Ursprung kein Wasser, bis 600 m keine Tafelberge (Tutorial, erste 1.000 Bäume, bestehende Tests).
- `normal(x, z)`, `slope(x, z)`, `water_depth(x, z)`, `ray_hit(from, dir, max)` (Schrittverfahren mit Bisektion) für Picking und Bewegung.
- Tests: Kachel nahtlos; Parität CPU-Formel ↔ Shader-Uniforms (wie beim Rodungsmuster); Schutzzone; Flächenanteile Wasser 2–4 %, Fels 1–3 %; `ray_hit` gegen analytische Fälle; Determinismus je Seed.

### 6.1b Nachtrag nach User-Feedback zu den Gelände-Screenshots (2026-11-29, verbindlich)

1. **Fehler – Flüsse und Seen enden an der Rodung:** Wasser ist eine Eigenschaft des Geländes, nicht des Waldes. Flüsse und Seen müssen unabhängig vom Rodungszustand durchgehend sichtbar sein (im Wald, auf gerodeter Fläche, in allen Höhen/LOD-Ebenen, Boden-Impostor eingeschlossen) und überall dieselbe Lage haben (CPU = GPU). Uferstreifen auch auf gerodeter Fläche (Schlamm/Sand). Test: Stichproben an Punkten mit `Terrain.water` müssen in allen Darstellungsebenen Wasser zeigen.
2. **Echte Höhenlandschaft statt fast flacher Ebene:** Der User wünscht „Terrain-Feeling“ mit höheren Gebieten und Bergen, gern auch Schnee, „ein bisschen wie Minecraft, aber größer“ (gemeint: abwechslungsreiche, dramatische Landschaft zum Erkunden, keine Voxel). Umsetzung:
   - **Regionen/Biome über große Distanzen** (deterministisch aus dem Seed, in `terrain.gd`): Tiefland mit sanften Hügeln und Flussarmen rund um den Start (bleibt gut begehbar), **Hochland mit Tafelbergen** (Guayana-Motiv) und am fernen Rand ein **Gebirgszug mit Gipfeln und Schneekappen** (Anden-Motiv). Höhen stilisiert und gut spürbar: Hügel 20–80 m, Tafelberge 150–400 m mit Steilwänden, Gebirge 800–2.500 m.
   - **Höhenstufen im Bewuchs:** Tieflandregenwald → Bergnebelwald (dichter, moosiger, kleinere Bäume) → Hochgras/Fels → Schnee über der Schneegrenze; keine Bäume oberhalb der Baumgrenze (Baumzahl-Abweichung wie bei Wasser über `forest_cells` erfassen, Rodungsmuster bleibt unverändert).
   - **Begehbarkeit:** Spieler läuft Hänge bis ~35° hoch, steiler rutscht er ab; Sprung hilft über Stufen; Fahrzeuge (Teil 3) überwinden mehr, Flugzeuge alles. Wasserfälle an Tafelberg-Kanten, Felsbrocken und Geröll an Hängen (Kenney/Quaternius/KayKit-Felsen).
   - **Optik:** Cartoon-Felswände mit Schichtbändern (Toon-Shading), Schnee weiß-bläulich, Nebel in Tälern; aus dem Heli und zu Fuß reizvoll.
   - **Leistung:** Clipmap muss die größeren Höhen ohne Löcher/Popping darstellen; Fernsicht auf Gebirge über Silhouetten im Horizont-Ring.
   - **Screenshots (Pflicht):** zu Fuß am Hang mit Blick ins Tal, Tafelberg mit Wasserfall, Gebirge mit Schneekappen aus dem Heli, Fluss durchgehend über Wald- und Rodungsfläche.
3. **Kamera-Hinweis:** Die Luftbilder entstehen bis Teil 3 über den Debug-Freiflug; im Spiel sieht man die Höhe später aus Hubschrauber/Flugzeug. Zu Fuß muss das Gelände genauso überzeugen.

### 6.2 Verträglichkeit mit Rodungsmuster und Picking

- Das Rodungsmuster ist eine Funktion von `(x, z)` und bleibt unberührt. Die Fläche-zu-gefällt-Tabelle und alle Monte-Carlo-Tests gelten weiter.
- In Wasser tiefer als 0,3 m und an Hängen über 40° stehen **keine Baum-Instanzen**. Die Zählung bleibt analytisch; „1 Instanz = 1 Baum“ gilt damit lokal nur noch auf ±5 %. Das ist eine bewusste Abweichung von Plan 3.4 (ins Änderungslog). Klicks bleiben exakt, weil jeder Schlag `gefällt` selbst erhöht.
- Picking: Strahl durch das Zellengitter wie bisher (`ray_tree`), Krone und Stamm um die Geländehöhe versetzt; Rückfall auf `Terrain.ray_hit` statt Bodenebene.
- Kacheln und Kronendach-Hügel sitzen auf der Geländehöhe ihres Mittelpunkts.

### 6.3 Boden-Mesh

Das heutige Polar-Gitter folgt der Kamera stufenlos; mit Höhenversatz würde das Relief „schwimmen“. Deshalb:
- **Geometrie-Clipmap** `src/world/terrain_clipmap.gd`: 14 quadratische Ringe à 64 × 64 Zellen, Zellgröße 2 m, 4 m, … 16 km; jeder Ring rastet auf seine doppelte Zellgröße ein, Ränder mit Schürzen gegen Risse. ~95.000 Dreiecke (heute 37.000).
- Dahinter bis zur Fernebene das bisherige Polar-Gitter ohne Höhenversatz (dort ist das Relief kleiner als ein Bildpunkt; die Erdkrümmung bleibt im Vertex-Shader beider Netze).
- Derselbe Fragment-Shader auf beiden.

### 6.4 Bodenbild

- Vier ambientCG-Texturen (CC0), auf 512 × 512 verkleinert, nur Albedo: `Ground037` (Waldboden), `Grass004` (Lichtung, frische Rodung), `Ground111` (ausgetrocknete Rodung), `Rock030` (steil, Tafelberg-Wände; triplanar).
- Wie beim Laub: die Textur liefert nur **Helligkeit**, in drei Stufen quantisiert; die Farbe kommt aus `Palette` und dem Rodungs- bzw. Stimmungszustand (`WorldMood`). So bleibt der Cartoon-Look und die Fotos fallen nicht als Fotos auf.
- Mischung nach Neigung, Höhe, Rodungszustand, Abstand zum Wasser (dunkler, feuchter Uferstreifen). Texturdetail blendet ab 80 m aus, dahinter der bisherige Impostor.
- **Streu:** Grasbüschel (12 Dreiecke, MultiMesh, 30 m Umkreis, ~3.000 Instanzen), Steine und Felsbrocken aus KayKit Forest Nature Pack bzw. Quaternius Nature (je Chunk aus dem Hash, bleiben nach der Rodung stehen; große blockieren Fahrzeuge), Seerosen und Schilf am Ufer (KayKit, bis 40 m).
- **Wasser:** eine flache Scheibe auf Wasserhöhe, die der Kamera folgt. Toon-Shader: zwei Blautöne nach Wassertiefe (aus der Höhenfunktion berechnet, keine Tiefentextur nötig – wichtig für den Compatibility-Renderer), weißer Schaumrand, langsame Wellenlinien, Himmelsfarbe im flachen Blickwinkel. In gerodeten Gebieten wird das Wasser brauner (`WorldMood`).

---

## 7. Skill-Tree „Wachstumsstrategie“

### 7.1 Bild – ÜBERARBEITET (3. Runde, verbindlich) nach User-Feedback

> **User-Entscheidung (2026-11-29, 3. Runde):** Kein Baum (weder gemalt noch als Ast-Metapher), sondern **Skill-Leveling mit Pfaden**: verschiedene Pfade, auf denen man Knoten für Knoten vorankommt. Icons bleiben **bunt im Cartoon-Stil**.

- **Mitte: Knoten „Konzernzentrale“** (Start). Von dort führen **vier farbige Pfade** nach außen (z. B. links, oben, rechts, unten bzw. als vier Spuren – Auto-Layout entscheidet nach Bildformat):
  1. **Belegschaft** (grün): die zehn Produzenten als große Meilenstein-Knoten, dazwischen deren Leistungs-Rang-Knoten.
  2. **Effizienz** (gelb): pro Produzent ein Rang-Knoten „Leistung 0/4“ (`pN_m1…m4` gebündelt) plus Sonderknoten (`p5_charcoal`, `p6_lobby1/2`, `p8_factory`) als kurze Abzweige.
  3. **Fuhrpark & Werkzeug** (türkis): Fahrzeuge als große Knoten, Werkzeug-Ränge (`pN_click`, K1–K4, `click_grip`) als kleine Knoten.
  4. **Veredelung** (koralle): die zehn Produkte als Kette.
- Jeder Pfad hat am Anfang ein Schild mit Name und investierten Rängen (z. B. „BELEGSCHAFT 21“). Man sieht auf einen Blick, wie weit man auf jedem Pfad ist; der jeweils **nächste Schritt** ist hervorgehoben.
- **Weichen** = kurze Abzweigung mit zwei Knoten im passenden Pfad; die gewählte Seite wird Teil des Pfads, die andere grau/durchgestrichen.
- **Knoten:** groß (Meilenstein/Produzent/Fahrzeug) und klein (Rang), runde Cartoon-Plaketten mit dicker Kontur, buntes Icon, Rang-Pille „x/n“ darunter. Zustände per Code: gesperrt = entsättigt + grau, verfügbar = Pfadfarbe als Kontur, pulsiert wenn bezahlbar, voll = gefüllt in Pfadfarbe mit Haken.
- **Verbindungen:** dicke, farbige, runde Pfadlinien (wie ein Spielbrett-Weg) für Erreichtes, dünn/gestrichelt grau für Kommendes.
- **Icons:** bunte Cartoon-Icons, **liegen bereits vor** in `assets/ui/skill_icons/<id>.png` (65 Stück, Zuordnung in `assets/ui/README.md`); Fallback auf eingebaute SVG-Platzhalter für fehlende IDs. Knoten-Rahmen und HUD-Rahmen in `assets/ui/hud/` (u. a. `node_locked/available/owned`, `plaque`, `log_bar`, `speech_bubble`, `compass_ring`, `round_button`) – fürs Cartoon-HUD (Abschnitt 8) verwenden.
- **Hintergrund:** `assets/ui/backgrounds/skill_paths_bg.jpg` (Comic: Dschungel links, Rodung rechts) mit leichter Abdunkelung/Weichzeichnung im Spiel, damit Pfade und Icons lesbar bleiben. `title_bg.jpg` für Titel/Hauptmenü.
- Erweiterbar: neue Skills = weiterer Rang-Knoten oder Abzweig an einem Pfad; Auto-Layout verlängert den Pfad, Pan/Zoom deckt beliebige Länge ab.

### 7.2 Daten und Logik

- `src/core/skill_tree.gd` (`SkillTree`, reine Logik): baut aus `Defs` die Knotenliste `Node(id, kind, ref_id, tier, branch, slot, parent_id)` mit `kind ∈ {producer, upgrade, tool, refinement, choice_option, vehicle}`. Zustand je Knoten: `hidden`, `teaser` (Umriss mit Schloss – nur die jeweils nächste Stufe), `locked`, `available`, `affordable`, `owned`, `cut` (abgewählte Weiche). Käufe gehen unverändert über `ShopModel.buy_producer / buy_upgrade_row / choose` und neu `Fleet.buy`.
- `src/core/skill_tree_layout.gd`: **Pfad-Auto-Layout** (vier Pfade von der Konzernzentrale aus; Position entlang des Pfads = Stufe/Kaufreihenfolge; kurze Abzweige für Sonderknoten und Weichen; Mindestabstände). Kein handgepflegtes Koordinaten-JSON, damit neue Upgrades automatisch einen Platz bekommen. Rang-Knoten bündeln mehrere `balance.json`-Upgrades (z. B. `pN_m1…m4`); gekauft wird immer das nächste Upgrade in Reihenfolge.
- `recommended()`: der günstigste verfügbare Knoten mit dem besten Verhältnis Ratenzuwachs/Kosten (die Kennzahl liefert `ShopModel._rate_gain` schon); wird im Baum mit einem Wackeln markiert und ist das Ziel von **Q**.
- Tests: jeder Eintrag aus `balance.json` kommt genau einmal vor; keine Überlappung (Mindestabstand); jedes Upgrade gehört zu genau einem Knoten bzw. Rang; Rang-Reihenfolge entspricht der Kaufreihenfolge; Kanten azyklisch, Eltern liegen näher an der Konzernzentrale; Zustandsübergänge; `recommended()` deterministisch; Weiche sperrt die Gegenoption.

### 7.3 Bedienung und Look

- **Tab** öffnet und schließt; die Maus ist frei; das Spiel läuft weiter (wie heute beim Shop), die Welt dahinter ist abgedunkelt und leicht entsättigt. Im Flug hält der Autopilot.
- Ziehen mit linker Maustaste oder WASD = verschieben, Mausrad = Zoom (0,5–2,0, auf den Zeiger), **Leertaste** = zum empfohlenen Knoten springen. Beim Öffnen steht die Ansicht auf der aktuellen Stufe.
- Knoten: runde Plaketten mit 5 px dunkler Kontur, Icon in der Mitte, Preis als kleines Fähnchen darunter. Bezahlbar = pulsiert und wirft Schatten; gesperrt = ausgegraut mit Schloss; gekauft = sattgrün mit Haken und einem Blatt, das aus dem Ast wächst.
- Kauf-Feedback: Knoten „ploppt“ (Skalierung 1,0 → 1,25 → 1,0), Münzen fliegen zur Kapital-Plakette, kurzer Holzklang.
- Tooltip als Karte neben dem Knoten: Name, **eine** Zeile Witz, Wirkung als Icon-Zeilen (`ShopModel.describe_effects`), Kosten, Voraussetzung. Die vorhandenen Texte werden weiterverwendet.
- Dateien: `src/ui/skill_tree_view.gd` (Zeichnen per `_draw`, eine Control-Fläche statt 100 Buttons: billig und frei formbar), `src/ui/skill_node_card.gd` (Tooltip), `scenes/ui/skill_tree.tscn`.
- Entfällt: `shop_panel.gd`, `shop_producer_row.gd`, `shop_upgrade_row.gd`, `shop_choice_card.gd`, `shop_style.gd`. `shop_model.gd` bleibt.
- Plan 2.6 nennt „tiefe Skill-Bäume“ als bewusst weggelassen. Das bleibt wahr: Es kommt kein neuer Inhalt dazu, nur eine neue Darstellung der vorhandenen Käufe. Ins Änderungslog.

---

## 8. HUD im Cartoon-Stil

### 8.1 Stilregeln (`src/ui/toon_theme.gd`, erzeugt ein `Theme` im Code)

- Runde, fette Schrift (Vorschlag: **Baloo 2** oder **Fredoka**, beide OFL; Plan M5 sieht „Schrift-OFL“ im Lizenz-Screen bereits vor. Der User muss die Datei liefern oder die Lizenz freigeben, da `CLAUDE.md` sonst nur CC0/CC-BY nennt).
- Jede Fläche: Füllfarbe aus `Palette`, 4 px Kontur in Dunkelbraun (#2B1D14), Eckenradius 14, harter Schlagschatten 0/4 px ohne Weichzeichner. Keine halbtransparenten grauen Kästen.
- Zahlen zählen hoch (Tween 0,3 s) und „hüpfen“ bei Sprüngen > 10 %. Icons statt Wörter; Wörter nur im Tooltip und in Karten.
- Höchstens sechs dauerhaft sichtbare Elemente. Alles andere erscheint bei Bedarf und geht wieder.
- Icons als eigene SVGs im vorhandenen Stil (`assets/icons/`, ~25 neue: Fahrzeuge, Werkzeuge, Tasten-Kappen, Kompass-Marken). Keine Emojis.

### 8.2 Aufbau (1280 × 720 als Mindestmaß)

| Ort | Element | Inhalt |
|---|---|---|
| oben links | **Kapital-Plakette** (groß) | Münz-Icon + Zahl; darunter zwei kleine Chips: Baum-Icon „/s“ und Preis je Baum |
| oben Mitte | **Kompass-Leiste** | Basis, Feldbüro, Fahrzeug, Front mit Entfernung, Prüfer; im Flug zusätzlich Höhenmesser |
| oben rechts | **Stamm-Leiste** | die Log-Leiste als liegender Baumstamm, der von links abgesägt wird (jede Kerbe ×10); Fähnchen = nächstes Wahrzeichen; darunter klein der Prozent-Gag als Stempel („99,9999997 % übrig“) |
| Mitte | **Fadenkreuz** | drei Zustände (3.1); Ring zeigt Schläge bis zum Fall |
| unten Mitte | **Kontext-Hinweis** | Tasten-Kappe + ein Wort: „E Einsteigen“, „E Bestechen“; verschwindet nach 3 s ohne Anlass |
| unten links | **Ticker** als Sprechblase eines kleinen Kofferradios | eine Meldung, blendet nach 8 s aus; kein Dauer-Laufband |
| unten rechts | **Baum-Knopf** | Tab-Kappe + Zahl der bezahlbaren Knoten (`ShopModel.affordable_count`), daneben die Q-Kappe mit Icon und Preis des empfohlenen Kaufs |
| rechts, bei Bedarf | **Ereignis-Karten** | Widerstand: Stempel-Karte mit Wirkung, Preis, F-Kappe. Prüfer in der Luft: Funk-Sprechblase mit F-Kappe und Ablaufring |
| oben Mitte, bei Bedarf | **Toasts** | Wahrzeichen, Erfolge (`achievement_toast.gd` neu eingekleidet), „Quartalsbericht liegt vor – J“ |
| nur im Finale | Wärmelast-Anzeige (`heat_gauge.gd`) | neu eingekleidet als Thermometer |

Entfällt aus dem Dauer-HUD: „Gefällt x von y“, Baumarten-Zähler, Wahrzeichen-Zähler, Sortiment, Werkzeugleistung, Steuerungs-Hinweiszeile. Diese Zahlen wandern in die **Klemmbrett-Ansicht** (Esc → Reiter „Kennzahlen“) und in den Quartalsbericht. Der Baumarten-Zähler bekommt dort seinen Platz und weiter seine Ticker-Meldungen.

**Quartalsbericht:** unterbricht nicht mehr (im Flug wäre das tödlich). Toast + Taste J; die Ansicht wird ein Klemmbrett mit Balken-Icons. Öffnet sich von selbst nur, wenn der Spieler zu Fuß und seit 5 s ohne Eingabe ist. `quarterly_report.gd` (Core) bleibt unverändert.
**Offline-Dialog, Ende, Finale-Karte:** bleiben modal, neu eingekleidet.

Dateien: `hud.gd` neu geschrieben; neu `src/ui/hud_badge.gd` (Plakette mit Zähl-Tween), `compass_bar.gd`, `stump_bar.gd` (ersetzt `log_bar.gd`, Rechnung weiter aus `ProgressTrack`), `key_hint.gd`, `ticker_bubble.gd` (ersetzt `news_ticker_bar.gd`), `vehicle_wheel.gd`, `clipboard_view.gd`. Core neu: `src/core/hud_model.gd` (welche Hinweise und Marken gerade gelten – testbar ohne UI), `src/core/compass_math.gd`.

### 8.3 Neue Texte – Tonbeispiele (DE; EN wird in M6 neu geschrieben)

| Key | Text |
|---|---|
| `TREE_TITLE` | Wachstumsstrategie |
| `HINT_NO_TARGET` | Kein Bestand in Reichweite. |
| `FLEET_BRANCH` | Dienstwagenregelung |
| `VEH_PICKUP_DESC` | Geländegängig. Privatfahrten sind zu dokumentieren. |
| `VEH_HELI_DESC` | Verschafft Überblick. Von oben sieht alles geordnet aus. |
| `VEH_ORBITAL_DESC` | Aus dieser Höhe sind keine Einzelfälle erkennbar. |
| `UPG_P5_CLICK_NAME` / `_DESC` | Hängesäge / Die Geschäftsführung legt selbst Hand an. Aus sicherer Höhe. |
| `HINT_BAIL_OUT` | Vorzeitiges Verlassen des Luftfahrzeugs |
| `TICKER_FIELD_OFFICE_MOVED` | Feldbüro verlegt. Der bisherige Standort gilt als abgeschlossen. |
| `FAST_TRAVEL_TITLE` | Dienstreise |
| `REPORT_READY` | Quartalsbericht liegt vor. |
| `JUMP_ACHIEVEMENT` | Eigeninitiative: 100 Sprünge. Kein Zusammenhang mit dem Ergebnis feststellbar. |

Zielscheibe bleibt die Konzernsprache. Keine Figuren, die Betroffene darstellen; die Tagelöhner sind Statisten ohne Pointe auf ihre Kosten (der Witz „Mindestlohn ist ein Vorschlag“ zielt auf den Arbeitgeber und bleibt).

---

## 9. Was entfällt, was bleibt

| Datei | Schicksal |
|---|---|
| `src/world/vantage_point.gd` | entfällt; die neun Parametersätze werden Stützstellen in `core/view_envelope.gd`, die Höhen werden Gipfelhöhen in `balance.json` → `vehicles` |
| `src/core/vantage_math.gd` | Geometrie (Kugel/Ebene, sichtbare Fläche, `fit_ratio`, Kreisen) bleibt und wandert nach `view_envelope.gd` bzw. Autopilot; Aufstiegsfahrt und `transition_kind` entfallen |
| `src/world/first_person_rig.gd` | ersetzt durch `player_rig.gd`; Werkzeug-Schwung, Wackler, Kopf/Kamera-Aufbau übernommen |
| Aufstiegsfahrt, `skip_ascent`, `HUD_ASCENT`, `--ascent=` | entfallen |
| `src/world/cockpit_frames.gd` | bleibt: Kabine → Harvester/Pick-up/Bulldozer, Kanzel → Hubschrauber, Hochdecker → Kleinflugzeug, Heckrampe → Frachtjet (Blick nach vorn ergänzen), Bullauge → Raumgleiter, Kuppel → Orbitalfähre, Gondel → Aussichtsturm; Ballonkorb entfällt |
| `src/world/forest_renderer.gd` | aufgeteilt: `forest_streamer.gd` (Einzelbäume), Kachel-Ringe und Boden bleiben als kleinerer `forest_renderer.gd`; Picking wandert in den Streamer |
| `src/world/forest_layout.gd`, `forest_clearing.gd` | umgebaut zu `core/forest_cells.gd` (Chunk-weise, Hash statt Kreis); `promote` entfällt zugunsten von `HandFelled`. Liegen heute in `src/world/`, sind aber reine Logik → nach `src/core/` |
| `src/world/forest_tiles.gd` | bleibt, quadratische Blöcke um die Kamera |
| `src/core/clearing_pattern.gd` | **unverändert** |
| `src/core/forest_mapping.gd` | `clear_radius`, `stage_for`, `snapped_floor` bleiben; `compute/View` nur noch für Maßstab und Crew-Auswahl |
| `forest_ground.gdshader` | bleibt; neu: Ursprung, Höhenfunktion, Bodentexturen, Schneisen, Front-Saum |
| `src/core/machine_extras.gd`, `world/machine_extras_view.gd` | gehen in `core/crew_plan.gd` und `world/crew_view.gd` auf (Platzierung, Modelle, Tests übernommen) |
| `src/world/game_world.gd` | bleibt Verbindungsstück, stark gekürzt (kein Standortwechsel); `click_at(screen_pos)` wird `use_tool()` |
| `fall_motion.gd`, `felling_effects.gd`, `tool_swing.gd`, `held_tool.gd`, `tool_models.gd`, `harvester_arm.gd`, `toon_mesh.gd`, `asset_map.gd`, `asset_meshes.gd`, `clump_meshes.gd`, `sky_shells.gd`, `world_look.gd`, `world_mood.gd`, `palette.gd`, `fleeing_animals.gd`, `inspector_figure.gd` | bleiben |
| `shop_model.gd` | bleibt (Kauf-Logik hinter dem Skill-Tree) |
| `shop_*.gd` (UI), `log_bar.gd`, `news_ticker_bar.gd` | ersetzt |
| `scale_bar.gd`, `floating_numbers.gd`, `crosshair.gd`, `event_panel.gd`, `quarterly_dialog.gd`, `offline_dialog.gd`, `end_screen.gd`, `finale_*.gd`, `achievement_toast.gd`, `debug_menu.gd` | bleiben, neu eingekleidet über das Theme |
| Economy, Simulation, GameState, GameSession, SaveCodec, Ticker, Reporting, Achievements, ChainPull | unverändert bis auf neue Felder |
| Spielstand | `SAVE_VERSION` 1 → 2 mit Migration: `player {x, z, yaw, vehicle}`, `fleet {owned[], parked{}}`, `hand_felled {trees[], swaths[]}`. Alte Stände starten am Basislager ohne Fahrzeuge; Fahrzeuge, deren Produzent schon gekauft ist, sind sofort kaufbar |
| `tools/screenshot.gd`, `screenshot_suite.sh` | Stufen-Serie (27 Bilder) ersetzt durch Posen-Serie: `--pose=x,z,h,yaw,pitch`, `--vehicle=` bei 3 Fortschrittsständen |
| `ego_benchmark.gd` | Szenarien neu (Abschnitt 11) |
| `smoke_test.gd`, `playthrough_bot.gd` | angepasst: hingehen, fällen, Skill-Tree-Kauf, einsteigen, fliegen, speichern/laden |
| Debug-Menü | neu: Teleport (Basis, Front, Koordinaten), jedes Fahrzeug geben, „Freiflug“ (Höhe frei) |

---

## 10. Aufteilung in sechs Teile (je eine Session, nacheinander)

Reihenfolge nach Risiko: erst die Welt-Grundlage, dann Gelände, dann Fahrzeuge, dann Crews, dann UI. Nach jedem Teil ist das Spiel lauffähig und `scripts/verify.sh` grün. Teil 5 hängt nur an Teil 3 (Fuhrpark-Knoten) und kann notfalls vorgezogen werden, wenn der User zuerst die UI sehen will.

### Teil 1 – Frei laufen
**Inhalt:** Maus gefangen; `player_motion.gd` (Gehen, Sprint, Sprung, Stamm-Kollision) auf noch flachem Boden; `world_origin.gd`; `stream_grid.gd`; `forest_cells.gd`; `forest_streamer.gd`; Kachel-Ringe um die Kamera; `view_envelope.gd`; `hand_felled.gd`; Fällen nur in Reichweite, Halten = Dauerschlag; Standorte, Aufstiegsfahrt und `promote` entfernt; Debug „Freiflug“ für Höhen-Tests; Spielstand v2; Simulator `click_duty`.
**Core-Tests:** `test_player_motion` (Sprunghöhe 1,1 m ± 2 cm, kein Durchdringen von Stämmen, Bildraten-unabhängig bei dt 1/30 und 1/144), `test_world_origin`, `test_stream_grid`, `test_forest_cells` (Chunk-Inhalt unabhängig von der Ladereihenfolge; innerhalb 360 m um den Ursprung dieselbe Baumzahl wie heute ± 1 %; Picking-Tests übernommen), `test_hand_felled`, `test_view_envelope`.
**Abnahme:**
- Man läuft 2 km in eine Richtung, ohne Ruckler > 50 ms und ohne Lücken im Wald (Benchmark „Lauf“).
- Ein Schlag ohne Baum in Reichweite bringt 0 $; der 7. Schlag mit K1 fällt genau den anvisierten Baum; `gefällt` und die Zahl fehlender Bäume im Umkreis stimmen überein.
- Bei 10⁶ m Entfernung vom Ursprung (Debug-Teleport) zittert nichts sichtbar (Screenshot-Paar im Abstand von einem Bild, Pixelabweichung unter Schwelle).
- Simulator: alle bisherigen Asserts grün; Abweichungen dokumentiert.
- Dreiecke `foot_start` ≤ 2,5 Mio. inkl. Schatten.

### Teil 2 – Gelände, Wasser, Boden
**Inhalt:** `terrain.gd`, Detailkachel, `terrain_clipmap.gd`, Höhenfunktion im Boden-Shader, Bäume/Kacheln/Stümpfe auf Geländehöhe, Picking mit `ray_hit`, Hänge und Wasser in `player_motion`, Wasser-Shader, vier Bodentexturen, Gras, Steine, Ufer-Pflanzen; `docs/CREDITS.md`.
**Core-Tests:** `test_terrain` (6.1), Erweiterung `test_player_motion` (Hanggrenzen, Waten, Schwimmen), Picking am Hang.
**Abnahme:**
- Screenshots: Hügel im Wald, See mit Ufer, Tafelberg aus 300 m und aus 5 km, gerodete Fläche mit Bodentextur, Nahaufnahme Boden zu Fuß.
- Kein Baum, Stumpf oder Stein schwebt oder steckt mehr als 10 cm im Boden (Test über 10.000 Zufallspunkte gegen `Terrain.height`).
- Startgebiet (150 m) ist eben und trocken.
- Budget ≤ 2,7 Mio. Dreiecke zu Fuß inkl. Schatten; dafür `NEAR_CAPACITY` 420 → 320 (spart ~0,3 Mio.).

### Teil 3 – Fuhrpark
**Inhalt:** `vehicles` in `balance.json` + Validator; `fleet.gd`; `vehicle_motion.gd` (drive, hover, wing); Ein-/Aussteigen, Fahrzeug-Rad, Fallschirm, Autopilot; Cockpitrahmen zuordnen; Außenmodelle (poly.pizza Pick-up, Hubschrauber, Kleinflugzeug, Flugzeug; Kenney Space Kit für Raumgleiter und Fähre; vorhandene Bulldozer/Harvester); Fahrzeug-Werkzeuge und Schneisen; `pN_click` umbenannt; Basislager, Feldbüro, Dienstreise; Kauf vorläufig über die bestehende Shop-Leiste (eigener Reiter); Simulator: Fahrzeugkäufe und zwei neue Asserts; Motoren-Ton am eigenen Fahrzeug.
**Core-Tests:** `test_fleet` (Freischaltung, Kauf, Spielstand), `test_vehicle_motion` (Gipfelhöhe hält, `v_max(h)`, Mindesthöhe der Flügler, Bodenfahrzeug hält vor Wasser und Steilhang), Passung „Gipfelhöhe ↔ Stufenfläche“ (0,5–2), Schneisen-Fläche = Bäume / Dichte, Feldbüro-Hysterese.
**Abnahme:**
- Mit jedem Fahrzeug vom Basislager zur Front des zugehörigen Checkpoints in ≤ 3 min (Bot-Test).
- Start – Flug auf Gipfelhöhe – Fallschirm – zu Fuß – Baum fällen läuft im Smoke-Test durch.
- Screenshot je Fahrzeug aus dem Cockpit auf Gipfelhöhe bei passendem Fortschritt: die Rodungsfläche ist im Bild.
- Alle Simulator-Asserts grün, darunter die zwei neuen.

### Teil 4 – Belegschaft
**Inhalt:** Fall-Welle im Shader (Bäume, Kacheln, Varianten Brand und Nanobots), Front-Saum im Impostor, `crew_plan.gd`, `crew_view.gd` (Skelett-Figuren, Stop-Motion-Stellvertreter, Maschinen, Lkw auf Hauptstraßen), Prüfer als `Suit_Male`, Blockade-Kulisse, 3D-Ton, Ambiente nach Waldanteil, Musik-Zuordnung; neue Pakete nach `assets/vendor/` + Credits + Export-Ausschlüsse.
**Core-Tests:** `test_crew_plan` (5.2), Fall-Fenster (Fensterbreite aus Rate, 0 bei Sprung, `visible_instance_count` konsistent), Ambiente-Lautstärke aus Waldanteil.
**Abnahme:**
- An der Front verschwindet in Sichtweite **kein** Baum ohne Kipp-Animation (Test: jeder Rang-Übergang im geladenen Bereich durchläuft das Fenster; Sprünge ausgenommen).
- Checkpoints P1, P3, P5, P7, P9 und Finale: Screenshot an der Front zeigt die Besetzung der Tabelle 5.4.
- Schlimmster Fall (alle Arten an der Obergrenze, zu Fuß an der Front) ≤ 3,0 Mio. Dreiecke inkl. Schatten; ≤ 24 Skelette.
- Widerstand aktiv → Crews im Leerlauf.

### Teil 5 – Wachstumsstrategie und HUD
**Inhalt:** `skill_tree.gd`, `skill_tree_layout.gd`, `skill_tree_view.gd`, Schnellkauf Q, `toon_theme.gd`, neues HUD (8.2), Kompass, Stamm-Leiste, Kontext-Hinweise, Ticker-Blase, Ereignis-Karten mit Taste F, Quartalsbericht als Toast + Klemmbrett, Dialoge neu eingekleidet, alte Shop-UI entfernt, neue Icons, Schrift.
**Core-Tests:** `test_skill_tree`, `test_skill_tree_layout` (7.2), `test_hud_model`, `test_compass_math`; `test_i18n_keys` deckt alle neuen Keys.
**Abnahme:**
- Jeder Kauf, der bisher über die Leiste ging, geht über den Baum (Bot kauft das ganze Spiel durch den Baum).
- Screenshots DE/EN bei 1280 × 720 und 1920 × 1080: HUD zu Fuß, im Hubschrauber, im Orbit; Baum bei P1, P5, P10; Weiche vor und nach der Wahl; Tooltip.
- Dauerhaft sichtbar sind höchstens sechs HUD-Elemente; kein hart codierter Text.
- Der User bestätigt am Screenshot, dass der Stil nicht mehr generisch wirkt (ausdrückliche Playtest-Frage).

### Teil 6 – Abnahme, Leistung, Feinschliff
**Inhalt:** Benchmark-Szenarien und Messwerte in `docs/RENDERING.md`, Grafik-Stufen (niedrig: Einzelbaum-Radius 240 m, keine Schatten, Stop-Motion ab 30 m, kein Gras), Balancing-Nachzug, kurze Einführung in den ersten 2 min (drei Kontext-Hinweise: laufen, fällen, Tab), Smoke-Test und Playthrough-Bot vollständig, Plan-Abschnitte 2.4, 3.4, 5 und Änderungslog aktualisiert, PR mit Checkliste.
**Abnahme:** kompletter Bot-Durchlauf im Zeitraffer inklusive Fahrzeugwechsel; alle Asserts grün; **Playtest**: 30 min ab Neustart plus Checkpoints P5 und P8.

**Playtest-Fragen an den User:** Fühlt sich Laufen/Springen richtig an (Tempo, Sprunghöhe)? Ist die Reichweite beim Fällen angenehm oder lästig? Welches Fahrzeug macht Spaß, welches nicht? Sieht man ohne Erklärung, wer die Bäume fällt? Ist der Baum-Bildschirm lesbar, findet man den nächsten Kauf? fps zu Fuß im Wald, im Tiefflug, an der Front? Fehlt eine Karte?

---

## 11. Leistung

Budget unverändert: ≤ 3 Mio. Dreiecke inklusive Schattenpass, 60 fps auf Iris Xe als Ziel, Messung der fps nur beim User.

| Posten | heute (`foot_start`) | Ziel zu Fuß an der Front |
|---|---|---|
| Einzelbäume nah/mittel/fern + Unterholz | ~1,55 Mio. | 1,25 Mio. (Nah-Kapazität 320) |
| Schattenpass | 0,72 Mio. | 0,65 Mio. |
| Boden | 0,04 Mio. | 0,10 Mio. (Clipmap) |
| Gras, Steine, Ufer | – | 0,10 Mio. |
| Wasser | – | < 0,01 Mio. |
| Crews und Maschinen | 0,15–0,25 Mio. | ≤ 0,45 Mio. |
| eigenes Fahrzeug + Cockpit | ≤ 0,03 Mio. | ≤ 0,04 Mio. |
| **Summe** | **2,34 Mio.** | **≤ 2,6 Mio.** (Rest Reserve) |

Neue Benchmark-Szenarien (`ego_benchmark.gd`, je 10 s, feste Bahn): `walk_forest` (Lauf 8,5 m/s durch dichten Wald), `drive_road` (Pick-up 20 m/s die Hauptstraße entlang zur Front), `front_crews` (stehend an der Front, alle Crews an der Obergrenze), `heli_low` (45 m/s in 40 m Höhe), `heli_top`, `plane_top`, `jet_top`, `glider_top`, `orbit`, `lake_shore`, `mesa_view`.
Neue Messgrößen neben Dreiecken und Draw-Calls: **Bildzeit p95 und Maximum**, Chunk-Aufbauzeit (Thread und Hauptthread), geladene Chunks, Skelett-Anzahl. Grenzen als GUT-Test auf der CSV, soweit unter llvmpipe aussagekräftig: Dreiecke, Draw-Calls ≤ 400, Hauptthread-Streaming ≤ 3 ms im Mittel.

---

## 12. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Streaming ruckelt in GDScript | Aufbau im Thread, 2 Chunks je Bild, MultiMesh-Pool, Radius sinkt mit Höhe und Grafikstufe; früh messen (Teil 1 hat dafür ein eigenes Abnahmekriterium). Notfalls Chunk 12 × 12 |
| Gleitender Ursprung bricht Shader (Muster, Baumraster) | Ursprung als ganzzahlige Zellen übergeben; Paritäts-Test CPU ↔ Uniforms; Zitter-Screenshot-Test bei 10⁶ m |
| Höhenfunktion CPU ≠ GPU (schwebende Bäume) | `texelFetch` + eigene Interpolation, analytisches Makro nur aus `sin`; Stichproben-Test gegen `Terrain.height` |
| Clipmap-Risse oder Schwimmen | Schürzen, Rasten auf doppelte Zellgröße; Screenshot-Paar bei 1 m Kameraversatz |
| `instance uniform` im Compatibility-Renderer | Ausweichlösung: Material je Chunk (5.3) |
| Flugsteuerung frustriert | arcadig, kein Absturz (Mindesthöhe, Tafelberge werden automatisch überflogen), Autopilot in Menüs, Fallschirm; eigene Playtest-Frage |
| Rigs der neuen Pakete passen nicht zusammen | nur das Quaternius-Rig verwenden; Posen für die Ferne daraus backen |
| Umfang: sechs Sessions | Teil 3 kann ohne Bulldozer und Raumgleiter abgenommen werden (Datensätze nachreichen); Teil 4 ohne P6-Kulisse; Teil 2 ohne Ufer-Pflanzen |
| Export wächst (heute 122 MB) | Texturen 512², nur genutzte Modelle exportieren (wie M5 Teil B), Musik als OGG ~96 kbit/s; Ziel ≤ 170 MB |
| Spieler findet die Front nicht | Kompass mit Entfernung, Dienstreise zum Feldbüro, Hauptstraßen führen immer hin |
| Abweichung „1 Instanz = 1 Baum“ durch Wasser und Fels | ≤ 5 %, nur optisch; im Änderungslog begründen |

---

## 13. Änderungen an `docs/PLAN.md` (für den umsetzenden Agenten)

- 2.4: „Aufstiegsstufen“ → „Fuhrpark mit Gipfelhöhen“.
- 2.6: Fällen in Reichweite; „tiefe Skill-Bäume weggelassen“ präzisieren (neue Darstellung, kein neuer Inhalt).
- 3.4: Kasten „Freie Welt“ – Streaming um die Kamera, gleitender Ursprung, Gelände, `HandFelled`; Steuerung neu.
- Abschnitt 5: neuer Meilenstein **M5.5 – Freie Welt (6 Sessions)** zwischen M5 und M6; Gesamtaufwand 21–24 Sessions.
- Änderungslog: je Teil ein Eintrag; ausdrücklich die Abweichungen (Standorte entfallen, Klick ohne Ziel zählt nicht mehr, Dichte lokal ±5 %, Schrift OFL, Skill-Tree).

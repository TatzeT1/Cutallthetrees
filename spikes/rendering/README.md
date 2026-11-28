# KAHLSCHLAG – Rendering-Spike (M0.5)

Wegwerf-Prototyp, der eine einzige Frage beantwortet: **Schafft dein PC den Wald?**
Er rendert 50.176 Platzhalter-Bäume und misst dabei die Bildrate. Der Code wird nicht ins Spiel übernommen, nur die Messwerte.

## Was der Spike zeigt
- 50.176 Bäume (224 × 224) in 196 Chunks (16 × 16 Bäume). Pro Chunk gibt es zwei `MultiMeshInstance3D`: ein Nah-Mesh mit 92 Dreiecken und ein Fern-LOD mit 14 Dreiecken. Umgeschaltet wird über `visibility_range` (ab 110 m). Jeder Chunk hat eine eigene `custom_aabb`.
- Die Instanzen sind nach Rodungsrang sortiert, gerodet wird von der Mitte nach außen. Gerodet wird nur über `visible_instance_count`, `instance_count` bleibt fest.
- Zwei Zoomstufen mit Kamerafahrt (Taste **Z**).
- Picking: Ein Gitter-Lookup entlang des Klick-Strahls findet die erste Krone, die der Strahl trifft (Rückfall: Bodenebene + Gitter, z. B. beim Klick auf einen Stamm). Der angeklickte Baum wird gerodet und mit einer roten Stange markiert.
- Overlay mit fps, Frame-Time (min/avg/max/p99 der letzten Sekunde), Dreiecken (sichtbarer Pass über `Viewport.get_render_info` sowie alle Pässe inkl. Schatten über `RenderingServer.get_rendering_info`), Draw-Calls, GPU, CPU, Auflösung und Fenstermodus.
- Frame-Time-Log: eine CSV-Zeile pro Frame.
- Benchmark mit 7 festen Szenarien, je 1,5 s Aufwärmen und 10 s Messung, insgesamt etwa 90 Sekunden.

## So testest du (Windows)
1. GitHub → **Actions** → den letzten grünen Lauf von „CI“ öffnen → unten bei *Artifacts* **`spike-rendering-windows`** herunterladen und entpacken.
2. Alle anderen Programme schließen (Browser, Videos, Spiele). Bei einem Laptop das **Netzteil anschließen**.
3. **`benchmark_starten.bat`** doppelklicken. Der Spike startet und beginnt sofort mit dem Benchmark.
   - Alternativ `kahlschlag_spike.exe` direkt starten und **B** drücken.
   - Windows-SmartScreen warnt eventuell („Unbekannter Herausgeber“): *Weitere Informationen* → *Trotzdem ausführen*.
4. Während des Benchmarks nichts anklicken (Regler und Knöpfe sind dann gesperrt). Mit **Esc** brichst du ab.
5. Am Ende erscheint eine Tabelle. Mit **„Ordner öffnen“** (oder Taste **O**) kommst du zu den Dateien.
6. Optional ein zweiter Durchlauf im **Vollbild**: Spike starten, **F11** drücken, dann **B**.

Linux: Artefakt `spike-rendering-linux`, dann `./benchmark_starten.sh`.

## Was du zurückmelden sollst
Am einfachsten schickst du den Inhalt der Datei **`benchmark_latest.txt`** (oder die Datei selbst). Darin steht schon alles. Fehlt etwas, brauche ich diese Werte:

| Wert | Wo steht er? |
|---|---|
| **avg fps pro Szenario** (alle 7) | Ergebnistabelle, Spalte „avg fps“ |
| **p99 Frame-Time pro Szenario** (ms) | Spalte „p99 ms“ (99 % der Bilder waren schneller) |
| **GPU-Modell** | Zeile „GPU“ (wenn dort „Microsoft Basic Render Driver“ oder „llvmpipe“ steht, fehlt der Grafiktreiber) |
| **CPU-Modell** | Zeile „CPU“ |
| **Auflösung** | Zeile „Auflösung“ (z. B. 1600x900) |
| **Fenster oder Vollbild** | Zeile „Fenster“ |
| Dreiecke (zur Info) | Spalte „Dr. sichtbar“ wird mit dem Budget (≤ 3 Mio.) verglichen; „Dr. inkl.Sch.“ enthält zusätzlich den Schattenpass |
| Treiber / Grafik-API | Zeilen „Treiber“ und „Grafik-API“ (opengl3 oder ANGLE) |
| Laptop oder Desktop, Netzteil an? | bitte von Hand dazuschreiben |
| Bildschirm-Bildwiederholrate (60/144 Hz …) | bitte von Hand dazuschreiben |

Idealerweise testest du auch auf einem **schwachen Laptop** (z. B. mit Intel-Grafik) und schickst beide Ergebnisse.

Bei Rucklern oder Abstürzen hilft zusätzlich die Datei `logs/frametimes_<Datum>.csv` aus demselben Ordner.

## Wo liegen die Dateien?
- **Windows:** `%APPDATA%\KahlschlagSpike\` (in die Adresszeile des Explorers eintippen), also meist `C:\Users\<Name>\AppData\Roaming\KahlschlagSpike\`
- **Linux:** `~/.local/share/KahlschlagSpike/`

Inhalt:
- `benchmark_latest.txt` / `.csv`: das letzte Benchmark-Ergebnis
- `benchmark_<Datum>.txt` / `.csv`: alle bisherigen Benchmarks
- `logs/frametimes_<Datum>.csv`: Frame-Time-Log jedes Starts (time_s, frame_ms, fps, visible_triangles, triangles, draw_calls, objects, visible_trees, cleared_pct, zoom, lod, scenario)

## Die Szenarien
| ID | Inhalt | Wofür |
|---|---|---|
| `1_nah_100` | Zoomstufe 1, voller Wald, Kamera kreist | Nahbereich mit Schatten (teuerster Normalfall) |
| `2_fern_100` | Zoomstufe 2, voller Wald | alle 50k Bäume im Bild, Fern-LOD |
| `3_zoomwechsel` | alle 2 s eine Kamerafahrt zwischen den Stufen | Ruckler beim LOD-Wechsel (auf p99 achten) |
| `4_fern_50` | Zoomstufe 2, halber Wald | |
| `5_fern_0` | Zoomstufe 2, kahl | Grundlast ohne Bäume |
| `6_auto_rodung` | Wald wird während der Messung von 100 % auf 0 % gerodet | Kosten der `visible_instance_count`-Updates |
| `7_stress_ohne_lod` | voller Wald, LOD aus (alle Bäume mit 92 Dreiecken, ~4,6 Mio. sichtbar) | Reserve: Wie weit sind wir vom Limit entfernt? |

**Ziel laut Plan:** 60 fps auf einem Mittelklasse-PC bzw. Intel Iris Xe, ≤ 3 Mio. sichtbare Dreiecke. Verglichen wird dafür die Spalte **„Dr. sichtbar“** (`avg_visible_triangles` / `max_visible_triangles` in der CSV, `visible_triangles` im Frame-Log); `avg_triangles` bzw. „Dr. inkl.Sch.“ zählt den Schattenpass mit und liegt im Nahbereich etwa doppelt so hoch. Szenario 7 darf das Ziel verfehlen, es misst nur die Reserve.

## Tasten
| Taste | Funktion |
|---|---|
| Z | Zoomstufe wechseln (Kamerafahrt) |
| Linksklick | Baum roden (Picking) |
| Leertaste / + / − | 1 % roden / 5 % aufforsten / 5 % roden (oder Regler unten) |
| A | Auto-Rodung an/aus |
| Q / E | Kamera drehen |
| R | Reset (voller Wald) |
| B | Benchmark starten (Esc bricht ab) |
| V | VSync an/aus (Standard: aus, damit die fps nicht bei 60 hängen bleiben) |
| F11 | Vollbild an/aus |
| L | LOD an/aus |
| S | Schatten an/aus |
| O | Ordner mit Logs und Ergebnissen öffnen |
| F1 | Overlay ein-/ausblenden |

## Startargumente (für Fortgeschrittene)
Alles nach `--`, zum Beispiel `kahlschlag_spike.exe -- --benchmark --bench-seconds=20`:
`--benchmark`, `--bench-seconds=10`, `--quit-when-done`, `--trees=100000`, `--chunk=16`, `--lod=110`, `--out=<Ordner>`, `--no-log`.
Mit `--trees=100000` lässt sich zum Beispiel prüfen, ob doppelt so viele Bäume noch gehen.

## Entwickler
Das ist ein eigenes Godot-Projekt. `spikes/.gdignore` sorgt dafür, dass das Hauptprojekt den Ordner ignoriert.
`scripts/verify.sh` (Schritt 8) importiert das Projekt, führt `self_test.gd` aus (Parse-Prüfung und Logik-Tests), startet einen kurzen headless Benchmark und macht Xvfb-Screenshots (`build/screenshots/spike_*.png`).
Die fps unter Xvfb/llvmpipe sagen nichts aus.

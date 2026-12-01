# Karte 1 „Amazonas-Konzession“ – Geländedaten

CC0, eigene Arbeit. Erzeugt von `scripts/blender/terrain_map1.py` (Daten, Selbstkontrolle) und
`scripts/blender/terrain_map1_scene.py` (Vorschau-Szene, Renders, `.blend`). Zielbild:
`docs/art/concept_map1.png`. Vorschauen: `docs/art/preview_map1_*.png`.

Neu erzeugen (Blender 4.x/5.x, headless, ca. 15 min mit GPU):

```
blender -b --factory-startup -P scripts/blender/terrain_map1.py -- --stages all
```

Nur Daten und Prüfung ohne Renders: `--stages gen,check,export`. Entwurf ohne Blender (numpy):
`python scripts/blender/terrain_map1.py --stages gen,check,quick --res 2049`
(Draufsicht nach `build/terrain_map1/`). Alle Gestaltungsparameter stehen oben im Skript; der Seed
ist fest (`SEED`), das Ergebnis ist reproduzierbar.

## Koordinaten

- Welt: x = Osten, z = Süden (Godot), y = Höhe; 1 Einheit = 1 m; Ursprung (0, 0) = Mitte des
  Basislagers, Höhe 0 = Lagerboden. Karte −4096 … +4096 m in x und z.
- Blender: X = Welt x, Y = −Welt z, Z = Höhe.
- Bilder: Spalte i → x = −4096 + i · Pixelgröße, Zeile j → z = −4096 + j · Pixelgröße. Zeile 0 ist
  Norden, Spalte 0 ist Westen. Pixelmitten liegen auf Gitterpunkten, die Kartenecken sind die Pixel
  (0, 0) und (n−1, n−1) – deshalb die ungeraden Größen 4097/2049/1025.
- Wasserspiegel des Hauptflusses und der Lagune: −2,5 m. Der Nebenfluss und die Tepui-Bäche haben
  einen eigenen, stufigen Spiegel (Höhe + Tiefe aus `water.png`).

## Dateien

| Datei | Größe | Inhalt |
|---|---|---|
| `heightmap.exr` | 4097², 2 m/px | Höhe in m, OpenEXR 32-bit float (ZIP), Kanal Y bzw. R=G=B |
| `heightmap_16.png` | 4097², 2 m/px | Höhe 16-bit Graustufen: `h = −20 + grau / 65535 · 1500` (≈ 2,3 cm Stufen). Godot liest 16-bit-PNG nur als 8 bit – im Spiel die EXR nehmen |
| `masks.png` | 2049², 4 m/px | R Fels/Steilwand, G Schlamm/Sumpf/Ufer, B Pfad/Gasse/Platz (zu Spielbeginn baumfrei), A Sand/Kies |
| `road_reserve.png` | 2049², 4 m/px | spätere Hauptstraßen-Korridore (≤ 6 %), zu Spielbeginn bewaldet |
| `water.png` | 2049², 4 m/px | R Wassertiefe (0..1 = 0..12 m), G Fließgewässer, B Wasserfall-Grundriss, A Gischt |
| `flow.png` | 1025², 8 m/px | R = 0,5 + 0,5·vx, G = 0,5 + 0,5·vz (Welt-Achsen), B = Geschwindigkeit 0..1 |
| `biome.png` | 1025², 8 m/px | Biom-ID = round(grau / 25): 0 Tieflandwald, 1 Überschwemmungswald, 2 Palmensumpf, 3 Bergnebelwald, 4 Fels, 5 Schnee, 6 Sandbank, 7 Dorf, 8 Basislager-Lichtung, 9 Wasser |
| `fog.png` | 1025², 8 m/px | Wahrscheinlichkeit für Bodennebel/Dunst (Täler, Flüsse, Bergnebelwald, Gischt) |
| `humidity.png` | 1025², 8 m/px | Feuchte (Senken, Ufer, Sumpf; topographischer Feuchteindex) |
| `ao.png` | 2049², 4 m/px | Umgebungsverdeckung nur aus dem Gelände (1 = offen); kein gebackenes Licht |
| `manifest.json` | – | Größen, Achsen, Höhenbereich, Spielflächen, wichtige Punkte (Spawn, Lager, Steg, Werksfläche, Dorf, Tepuis, Wasserfälle mit Ober-/Unterkante und Breite, Schlucht, Felsnadeln, Furten, Brückenstelle, Aussichtspunkte), Flüsse, Straßen und begehbare Routen als Polylinien, Ergebnisse der Selbstkontrolle, Abweichungen vom Auftrag |
| `source/map1.blend` | – | Vorschau-Szene (Gelände auf 8 m reduziert, Wald als Instanzen); `source/.gdignore` hält sie aus dem Godot-Import |

## Regeln für den Einbau (M5.13)

- Bäume nur auf Biom 0–3, nicht wo `masks.B > 0.5`, nicht in Wasser tiefer als 0,3 m, nicht steiler
  als 40°. Zu Spielbeginn ist nur die Lager-Lichtung (bis zum Ufer mit Steg), das Dorf, der Uferpfad
  und die Wasser-/Sand-/Felsflächen frei.
- Ebene Spielflächen (Toleranz ±0,3 m): Lager-Lichtung 70 × 50 m auf 0 m, Reservefläche (Radius
  260 m südlich des Flusses), Werksfläche X 80…240 / Z 30…190, Piste X −320…80 / Z 200…220.
- Der Rand (äußere 300 m) läuft auf ein Plateau von 250 m aus; nur das Durchbruchstal des
  Hauptflusses an Ost- und Westkante bleibt offen, damit die prozedurale Fernwelt den Fluss
  weiterführen kann.
- Licht, Schatten, Tag/Nacht und Regen rechnet die Engine; die Vorschau-Sonne gehört nicht zum Asset.

# KAHLSCHLAG – Konzept „Holzwirtschaft“ (Arbeitstitel, Meilenstein M5.7: nach M5.5 „Freie Welt“, vor M6)

> ## User-Entscheidungen (2026-11-29, verbindlich – gehen allen anderslautenden Stellen dieses Dokuments vor)
> 1. **Bauen direkt in der Ego-Sicht** (Satisfactory-artig), **nicht** per Tablet-Draufsicht: Bau-Modus (Taste B) blendet eine halbtransparente Vorschau („Ghost“) der gewählten Maschine bzw. des Bands vor dem Spieler ein, rastet auf das Werksraster ein, Drehen mit R, Setzen mit Linksklick, Abreißen mit Rechtsklick/X, Band-Ziehen per Halten von Punkt zu Punkt, Auswahlleiste (Hotbar 1–9) für Bauteile. Die Tablet-Abschnitte werden entsprechend umgedeutet (die Planer-Logik bleibt, nur die Bedienung ist Ego); „Musterwerk übernehmen“ bleibt als Knopf in der Hotbar. Mehraufwand ≈ eine Session ist akzeptiert. Tablet-Rahmen (Einzelbild 1) und Planer-Boden (Einzelbild 2) entfallen.
> 2. **Eigener fünfter Skill-Pfad „Fabrik“** (eigene Farbe, z. B. Lavendel/Violett; Plakette `path_factory`). Alle Werks- und Logistik-Knoten (Trage, Handkarren, Abholservice, Losgröße, Werksgelände, Bänder, Werksleiter, Fernwartung, Maschinenstufen) gehören in diesen Pfad; „Veredelung“ bleibt bei den zehn Produkten.
> 3. **Das Werk ist später essenziell: wer das Spiel durchspielen will, kommt ohne Werk nicht ans Ende.** Frühe Stufen (bis etwa P4) sind ohne Werk spielbar (Fremdvergabe-Anteil wie vorgeschlagen ~70 %); ab den späten Veredelungsstufen (etwa ab P5/P6) sinkt der ohne Werk realisierbare Anteil stark (Richtwert ≤ 10–20 %, bzw. die späten Produkte sind **nur** mit eigener Fertigungslinie verkaufbar), sodass ein Lauf ohne Werk nicht in vertretbarer Zeit endet. Simulator: der Lauf „werkmuffel“ wird umgedeutet zum Nachweis, dass er **nicht** bis zum Ende kommt (bzw. > 8 h braucht) – alle regulären Profile bauen das Werk (Musterwerk) und erfüllen die bisherigen Asserts.

Stand: 2026-11-29 · Grundlage: `CLAUDE.md`, `docs/PLAN.md` (2.x, 3.3, 5, Änderungslog), `docs/FREIE_WELT.md`, `docs/BALANCING.md`, `data/balance.json`, `src/core/economy.gd`, `game_session.gd`, `shop_model.gd`, `simulation.gd`, `game_state.gd`, `save_codec.gd`. Im Repo wurde nichts geändert.

Nicht geprüft: Alle Zahlen in diesem Dokument sind Startwerte aus Überschlagsrechnungen gegen die Tabellen in `docs/BALANCING.md`; kein Simulator-Lauf. Ob das Basislager im Gelände von M5.5 Teil 2 schon eben ist, habe ich nicht nachgesehen (Abschnitt 6.1). Die Paketinhalte der empfohlenen Downloads kenne ich nur aus der Erinnerung (Abschnitt 12).

---

> ## User-Entscheidung 2 (2026-11-29): Ketten etwas reicher (verbindlich)
> Der User hat den Ausbau freigegeben („hört sich super an, wenn wir das gut grafisch hinkriegen“):
> 1. **Drei Möbelrezepte statt „Möbel im Wechsel“:** Die Tischlerei wird pro Maschine auf ein Rezept eingestellt (Wahl per E an der Maschine bzw. in der Bau-Hotbar): **Stuhl** (wenig Bretter, schnell, günstig), **Tisch** (mittel), **Schrank** (viele Bretter, langsam, teuer). Jedes Rezept ist ein eigenes Gut (`chair`, `table`, `cabinet`) und geht einzeln in die Lackiererei (`fine_chair` usw. bzw. gemeinsames `fine_furniture` mit Mischpreis – Entscheidung im Teil 1 nach Balancing). Ziel: echte Entscheidung, wofür Kapazität genutzt wird; Simulator-Musterwerk nimmt einen festen Mix.
> 2. **Zweite Zutat Leim:** Neue Maschine **Leimküche** (frei mit Tropenedelholz, P3): `bark` → `glue`. Dafür kommt der **Entrinder** schon mit P3 (statt P6): `log` → `debarked` + `bark`. Die **Tischlerei braucht Bretter + Leim** (zwei Eingänge, Rezeptverhältnis je Möbel, z. B. Schrank mehr Leim). Ab P6 konkurriert die **Pelletpresse** um die Rinde → Weichen-Entscheidung, wie viel Rinde in Leim vs. Pellets geht. Der Fluss-Löser wird dafür auf Rezepte mit mehreren Eingängen und geteilte Güter erweitert (lineares Programm bzw. iterativer Max-Fluss mit Verhältnis-Bedingung; weiterhin nur bei Layout-Änderung, < 5 ms, deterministisch, getestet).
> 3. **Grafik ist Abnahmekriterium:** Maschinen, Bänder und Güter müssen gut aussehen und animiert sein (Kenney Factory Kit inkl. Förderbänder, Kenney/KayKit/Quaternius-Möbel als Produkte auf den Bändern, poly.pizza Sägewerk/Kreissäge/Gabelstapler, Icons in `assets/ui/factory_icons/`). Pflicht-Screenshots: Werk mit laufenden Bändern aus Ego-Sicht, Engpass-Anzeige, Bau-Vorschau (Ghost), Leimküche + Tischlerei mit zwei Zuläufen.
> Neue Icons für `glue`/Leimküche liegen noch nicht vor (Platzhalter; ggf. Prompt an den User).

## 0. Kurzfassung

| Wunsch des Users | Lösung |
|---|---|
| Holz einsammeln und zum Händler bringen | **Handphase** (Minute 0 bis ca. 10): Jeder selbst gefällte Baum hinterlässt einen Stamm. Stämme werden im Vorbeigehen aufgenommen (Rückentrage, 5 Stück) und am **Holzhändler** im Basislager automatisch verkauft. Später Pick-up-Ladefläche (20 Stück) und das Upgrade **Abholservice**, das das Tragen freiwillig macht. |
| Fabrik mit Maschinen und Förderbändern | **Das Werk** am Basislager: Raster 16 × 12 Felder, 7 Maschinentypen, Bänder, Weichen, Brücken, Verladerampe. Geplant wird in einer **Draufsicht auf dem Werksplaner-Tablet**, begangen und beobachtet wird das Ergebnis in der Ego-Sicht. |
| Schränke, Stühle, Tische | Frühe Kette physisch: Stamm → Sägewerk → Bretter → Tischlerei → Möbel → Lackiererei → „Edelholzmöbel“. Späte Kette satirisch: Späne → Papiermühle → Druckerei → Pachtverträge, CO₂-Zertifikate, Futures, Sauerstofflizenzen. |
| Skala bis 390 Mrd. Bäume | Auf den Bändern liegen **Lose**, keine einzelnen Stämme. Die **Losgröße** ist ein kaufbarer Rang (jeweils ×2). Das Layout bestimmt die Lose pro Sekunde, die Losgröße den absoluten Durchsatz. |
| Simulator bleibt grün | Die zehn Veredelungspreise bleiben unverändert. Das Werk entscheidet nur, **welcher Anteil** dieses Preises realisiert wird (70 % ohne Werk, 100 % bei voller Auslastung). Mehr als 100 % gibt es nicht. |

**Die vier tragenden Entscheidungen**

1. **Die Veredelungskette wird nicht ersetzt, sondern bekommt eine Fabrik darunter.** `refinements` in `balance.json` bleibt Wert für Wert stehen (das ist das Rückgrat der 72 Asserts). Der Kauf einer Veredelungsstufe gibt wie heute den Preis frei und schaltet zusätzlich die passenden Maschinen frei. Was das Werk nicht schafft, geht in die „Fremdvergabe“ (70 % des Stufenwerts).
2. **Das Werk ist ein Fluss-Löser, keine Item-Simulation.** `src/core` berechnet aus dem Layout je Veredelungsstufe eine Kapazität (maximaler Fluss). Die Stämme und Pakete auf den Bändern sind reine Darstellung dieses Flusses. Dadurch gibt es keine Lagerbestände im Geldkreislauf, die Offline-Rechnung bleibt geschlossen lösbar, und 600 bewegte Teile kosten keinen Simulationsschritt.
3. **Physisch ist nur, was der Spieler selbst in die Hand nimmt.** Crews liefern von Anfang an abstrakt (die Lkw aus `docs/FREIE_WELT.md` 5.4 fahren sichtbar zur Holzannahme). Stämme entstehen nur bei Schlägen bis 20 Bäume; ab der „Schneise“ (FREIE_WELT 3.3) geht alles direkt in den Strom.
4. **Niemand muss bauen.** Ein Knopf „Musterwerk übernehmen“ stellt je Stufe einen funktionierenden Standard-Bauplan hin. Wer selbst plant, braucht weniger Losgrößen-Ränge und spart damit Geld. Der Simulator spielt mit dem Musterwerk.

---

## 1. Wie verhält sich Tragen zu Milliarden Bäumen?

### 1.1 Drei Phasen

| Phase | Zeit (Profil „aktiv“) | Was der Spieler tut | Wie das Geld fließt |
|---|---|---|---|
| **A Handphase** | 0 bis ca. 10 min (bis Abholservice) | fällen, Stämme im Vorbeigehen aufnehmen, zum Holzhändler laufen | Werkzeug-Anteil des Schlags wird erst **bei Abgabe** bezahlt, mit Aufschlag ×1,25 („Direktanlieferung“) |
| **B Werksphase** | ca. 14 min (P2) bis ca. 60 min (P5) | Sägewerk, Möbellinie, Papierlinie bauen, Engpässe beheben; Stämme tragen ist freiwillig | alles sofort wie heute; der Preis je Baum hängt an der Auslastung des Werks |
| **C Konzernphase** | ab ca. 60 min | Losgröße kaufen, gelegentlich umbauen, Werksleiter automatisiert | wie B; das Werk läuft überwiegend von selbst |

Das passt zu FREIE_WELT 3.4: In den ersten zehn Minuten ist das Fällen von Hand die Hauptquelle, und genau dort trägt der Spieler Holz. Danach übernimmt die Belegschaft, und das Werk ist die neue aktive Beschäftigung zwischen zwei Produzentenstufen.

### 1.2 Regeln der Handphase (`src/core/hand_logs.gd`)

- **Stamm entsteht**, wenn ein Schlag des Spielers Bäume fällt und der Schlag höchstens 20 Bäume wert ist (dieselbe Grenze wie `HandFelled.SWATH_MIN_TREES`). Ein Baum = ein Stamm, er liegt am Stumpf (das liegende Stamm-Mesh aus FREIE_WELT 3.2b bleibt einfach liegen).
- **Aufnehmen ohne Taste:** Stämme im Umkreis von 2 m wandern in die Rückentrage (Startkapazität 5). Mit voller Trage sinkt das Sprinttempo von 8,5 auf 7 m/s; gehen bleibt gleich schnell.
- **Abgabe ohne Taste:** Betritt der Spieler die Zone des Holzhändlers (Radius 3 m, am Rand der Startlichtung, 10 m vom Startpunkt), wird die ganze Trage verkauft. Münzen fliegen zur Kapital-Plakette, Ton `cash.wav`.
- **Preis bei Abgabe:** `Stämme × Economy.price_per_tree() × hand_delivery_mult` (1,25). Maßgeblich ist der Preis im Moment der Abgabe. Wer Stämme hortet und erst nach dem Kauf von „Bauholz“ liefert, bekommt mehr; bei höchstens 200 liegenden Stämmen ist das unschädlich und ein nettes Detail.
- **Raten-Anteil des Schlags** (`click_rate_pct × Einkommen/s`) wird wie heute sofort bezahlt. Er steht für Holz, das die Belegschaft im selben Zug mitnimmt.
- **Fortschritt** (`state.felled`) zählt weiter im Moment des Fällens. Nur das Geld des Werkzeug-Anteils wartet auf die Abgabe.
- **Obergrenze:** 200 liegende Stämme. Der 201. löst den ältesten aus; der wird „vom Subunternehmer abgeholt“ und zum halben Preis gutgeschrieben. Es geht also nie Fortschritt verloren.
- **Pick-up** (ab P2, 1.500 $ laut FREIE_WELT 2.2): Ladefläche 20 Stämme, lädt im Umkreis von 4 m um das stehende Fahrzeug, entlädt in der Händlerzone oder an der Holzannahme. Die Stämme liegen sichtbar auf der Pritsche (bis zu 20 Instanzen).
- **Upgrade „Abholservice“** (`log_pickup`, ab P1 × 10, 400 $): Ab jetzt wird jeder Schlag wieder sofort und voll bezahlt (Faktor 1,0). Die Stämme bleiben 8 s liegen und werden dann von einer Tagelöhner-Figur weggetragen (`Walk_Carry`, FREIE_WELT 5.4). Hebt der Spieler in dieser Zeit selbst einen auf, bringt er beim Händler den Unterschied zum Aufschlag (0,25 × Preis). Tragen bleibt also möglich, ist aber keine Pflicht mehr.
- **Upgrades „Tragegurt“** (`haul_strap`, 40 $, Trage 5 → 8) und **„Handkarren“** (`haul_cart`, ab P1 × 1, 250 $, Trage 8 → 15, sichtbarer Karren vor dem Spieler).

Begründung für „ohne Taste“: Der Spieler hat in dieser Phase schon Zielen, Schlagen und Laufen. Ein vierter Handgriff je Stamm würde die ersten Minuten zäh machen; das Hinlaufen selbst ist die Mechanik.

### 1.3 Wirkung auf die frühen Asserts

Überschlag für „aktiv“: 5 Bäume mit K1 sind 35 Schläge, bei 5 Schlägen/s und Reichweiten-Faktor 0,85 etwa 8 s, dazu ein Gang zum Händler von etwa 6 s. Die erste Lieferung bringt nach etwa 14 s 6,25 $; mit den 10 $ Startkapital ist K2 (15 $) bezahlt. „Erster Kauf < 30 s“ und „erstes Werkzeug-Upgrade < 60 s“ sollten halten. Im Simulator bekommt das Profil einen Faktor `haul_duty` (aktiv 0,75, ungeschickt 0,6) auf den Werkzeug-Anteil, solange der Abholservice fehlt. 0,75 × 1,25 = 0,94: Die Handphase ist damit etwa 6 % schlechter als heute, der Abholservice holt das zurück. Reißt ein Assert doch, ist die erste Stellschraube `hand_delivery_mult` (bis 1,35), die zweite K2 von 15 $ auf 12 $ (dieselbe Reserve wie in FREIE_WELT Abschnitt 4).

---

## 2. Wirtschaftsmodell

### 2.1 Preis je Baum mit Werk

Heute: `Preis = P[level] × price_mult`. Neu, mit den Stufenpreisen `P[0..9]` aus `refinements` (unverändert) und `P[-1] = 0`:

```
Preis = price_mult × Σ (k = 0 … level)  (P[k] − P[k−1]) × ( o + (1 − o) × u[k] )
```

- `u[k]` = Auslastung der Stufe k, zwischen 0 und 1: `min(1, Kapazität[k] × Losgröße / Zulauf)`.
- `o` = `outsourcing_share` = 0,7 („Fremdvergabe“).
- `u[0]` ist immer 1 (Brennholz braucht keine Maschine).
- Sind alle `u[k] = 1`, ist der Preis exakt der heutige. Ganz ohne Werk sind es 70 % des heutigen.
- Weil die Preise je Stufe um ×3,25 wachsen, trägt die jeweils neueste Stufe 69 % des Preises. Alte Linien werden von selbst unwichtig; niemand muss sechs Stufen gleichzeitig pflegen.

**Zulauf** `S` = `Economy.trees_per_second()` (alle Produzenten, ohne Klicks). Im Nanobot-Finale explodiert `S`, die Auslastung fällt auf 0 und der Preis auf die 70 %. Das ist gewollt: Das Kapital im Finale soll klein bleiben (BALANCING 7), und die Dauer des Finales hängt nicht am Geld.

**Warum keine Prämie über 100 %?** Das Profil „aktiv“ endet heute nach 2:05:02, die Untergrenze des Asserts ist 2:00:00. Jede Mechanik, die den aktiven Spieler um mehr als 4 % beschleunigt, reißt den Assert. Das Werk ist deshalb der Weg, den bestehenden Preis zu verdienen, und eine Kapitalsenke. Erwartung: „aktiv“ wird 3 bis 5 % langsamer (ca. 2:09 bis 2:12), „idle“ und „ungeschickt“ etwas mehr; alle bleiben in ihren Fenstern.

### 2.2 Losgröße

- Auf den Bändern liegen Lose. Ein Los enthält `L = 8 × 2^n` Bäume, `n` = Rang „Losgröße“ (`state.factory.lot_level`, Start 0).
- Alle Maschinen- und Bandkapazitäten stehen in **Losen pro Sekunde** und hängen nur am Layout und an den Maschinenstufen. Der Kauf eines Rangs verdoppelt den Durchsatz des ganzen Werks, ohne dass etwas umgebaut wird.
- Kosten von Rang n (n ≥ 1): `lot_cost_base × lot_cost_growth^n` mit 1.050 $ und 3,53. Herleitung: Das automatische Einkommen wächst über das ganze Spiel etwa mit `S^1,82` (57 $/s bei 57 Bäumen/s, 8,76e11 $/s bei 2,26e7 Bäumen/s; BALANCING 5). Eine Verdopplung von `S` bedeutet ×3,53 Einkommen. Mit 1.050 $ kostet jeder Rang etwa 15 s des Einkommens, bei dem er gebraucht wird.
- Bedarf über das Spiel: von 64 Bäumen/s (Musterwerk Stufe 1 bei Rang 0) bis 2,26e7 Bäume/s sind es 18,4 Verdopplungen, also 18 bis 19 Käufe in etwa 105 Minuten, einer alle 5 bis 6 Minuten. Ein gutes Layout mit parallelen Linien spart 2 bis 3 Ränge.
- Anzeige: „1 Los = 512 Stämme“. Das Modell eines Loses wächst mit dem Rang in fünf Schritten (ein Stamm, Bündel, Palette, Container, Containerstapel), damit die Skala sichtbar wird.

### 2.3 Auslastung wird „gemeldet“ (Latch)

Damit `Simulation.tick` für jedes `dt` exakt bleibt (BALANCING 2) und die Offline-Rechnung geschlossen lösbar ist, wird `u[k]` nicht stetig gerechnet, sondern festgehalten:

- `state.factory.u` (Array mit 10 Werten) wird neu berechnet bei jedem Kauf, jeder Layout-Änderung und an jeder vollen 10. Sekunde der Spielzeit („Schichtmeldung“, `factory.latch_s = 10`).
- `Simulation.time_to_next_event()` kennt die nächste Schichtmeldung als Ereignisgrenze. Zwischen zwei Grenzen ist der Preis konstant, alle heutigen geschlossenen Formen (auch P8 → P7) gelten unverändert.
- Offline: 2 h sind höchstens 720 Abschnitte; das kostet Millisekunden. „Offline wird nie gekauft“ gilt auch für das Werk und den Werksleiter.
- Test: Ein Tick über 60 s liefert dasselbe wie 600 Ticks über 0,1 s (bitgleich bis auf die vorhandene Toleranz).

### 2.4 Kosten im Überblick

| Posten | Kosten | Anmerkung |
|---|---|---|
| Bänder, Weichen, Brücken | 0 $ | Umbauen soll nichts kosten |
| Maschine | Festpreis je Typ (Abschnitt 3.2) | etwa 15 bis 50 % des Grundpreises des Produzenten, der die Stufe freischaltet; später sind alte Maschinen praktisch gratis |
| Abriss | volle Erstattung | kein Risiko beim Ausprobieren |
| Maschinenstufe 2 bis 4 | Typpreis × 2,5 / 6 / 15, mal `2^lot_level × 0,2` Aufschlag | je Stufe ×1,5 Durchsatz; gezieltes Beheben eines Engpasses |
| Losgröße | siehe 2.2 | die eigentliche Dauer-Senke |
| Geländeerweiterung, Schnellband, Werksleiter, Fernwartung | Abschnitt 8 | einmalig |

Summe über ein Spiel: grob 5 bis 8 % der Ausgaben. Neuer Assert dazu in Abschnitt 9.

---

## 3. Das Werk

### 3.1 Güter

Alle Mengen sind auf den Baum normiert: Aus einem Los Stämme wird ein Los jedes Folgeprodukts. Die angezeigte Stückzahl („1 Los = 4 Schränke“) ist reine Beschriftung (`display_per_tree`).

| ID | Name (DE) | entsteht in | geht nach |
|---|---|---|---|
| `log` | Stamm | Holzannahme | Sägewerk, Entrinder, Verladerampe |
| `debarked` | Rundholz | Entrinder | Sägewerk |
| `bark` | Rinde | Entrinder | Pelletpresse |
| `planks` | Bretter | Sägewerk | Tischlerei, Verladerampe |
| `chips` | Späne | Sägewerk | Papiermühle |
| `furniture` | Möbel (Stuhl, Tisch, Schrank im Wechsel) | Tischlerei | Lackiererei |
| `fine_furniture` | Edelholzmöbel | Lackiererei | Verladerampe |
| `pellets` | Pellets | Pelletpresse | Verladerampe |
| `paper` | Papier | Papiermühle | Druckerei |
| `securities` | Wertpapiere | Druckerei | Verladerampe |

Jedes Gut hat genau einen Verbrauchertyp. Dadurch konkurrieren zwei Stufen nie um dasselbe Material, und jede Stufenkapazität ist ein einfaches Max-Fluss-Problem.

### 3.2 Bauteile

| ID | Name | Fläche | Rezept | Lose/s (Stufe 1) | Preis | frei mit |
|---|---|---|---|---|---|---|
| `intake` | Holzannahme | 2 × 2 | Quelle für `log`; drei Ausgänge | unbegrenzt | 1. gratis, weitere 2.000 $ | Start |
| `dock` | Verladerampe | 2 × 1 | Senke für alles | 16 | 100 $ | Start |
| `belt` | Förderband | 1 × 1 | nimmt von hinten und von den Seiten, gibt nach vorn | 8 | 0 | Start |
| `splitter` | Weiche | 1 × 1 | ein Eingang, bis zu drei Ausgänge, verteilt nach freier Kapazität | 8 | 0 | Start |
| `bridge` | Bandbrücke | 1 × 1 | zwei Bänder kreuzen sich | 8 je Richtung | 0 | Start |
| `sawmill` | Sägewerk | 2 × 2 | `log` oder `debarked` → `planks` + `chips` | 4 | 300 $ | Bauholz (P2) |
| `carpentry` | Tischlerei | 2 × 2 | `planks` → `furniture` | 4 | 9.000 $ | Tropenedelholz (P3) |
| `paint` | Lackiererei | 2 × 2 | `furniture` → `fine_furniture` | 4 | 12.000 $ | Tropenedelholz (P3) |
| `pulp` | Papiermühle | 2 × 2 | `chips` → `paper` | 4 | 150.000 $ | Palmöl-Flächen (P4) |
| `print` | Druckerei | 2 × 2 | `paper` → `securities` | 4 | 250.000 $ | Palmöl-Flächen (P4) |
| `debarker` | Entrinder | 1 × 2 | `log` → `debarked` + `bark` | 8 | 2e7 $ | Biomasse (P6) |
| `pellet` | Pelletpresse | 2 × 2 | `bark` → `pellets` | 4 | 5e7 $ | Biomasse (P6) |

Zwölf Bauteile, davon sieben Maschinen. Jede Maschine hat einen Eingang hinten und Ausgänge vorn (Hauptprodukt) und rechts (Nebenprodukt). **Nebenprodukte blockieren nie:** Ohne Abnehmer landen sie auf einem Haufen neben der Maschine („Reststoffe werden sachgerecht neben der Halle zwischengelagert“). Der Haufen ist zugleich der Hinweis, dass hier etwas zu holen wäre.

### 3.3 Veredelungsstufe → Werk

| k | Veredelung (unverändert) | Auslastung `u[k]` misst | Neuer Bau nötig? | Satire-Dreh (Text wird in Teil 5 neu geschrieben) |
|---|---|---|---|---|
| 0 | Brennholz | immer 1 | nein | Der Händler nimmt alles. |
| 1 | Bauholz | erzeugte `planks` / Zulauf | Sägewerk | |
| 2 | Tropenedelholz | erzeugte `fine_furniture` / Zulauf | Tischlerei, Lackiererei | Edelholz ist eine Frage der Lackierung. Möbel gehen an „FLACHPACK – Wohnen zum Selbstaufbau“: Die Endmontage übernimmt der Kunde, unbezahlt. |
| 3 | Palmöl-Flächen | erzeugte `securities` / Zulauf | Papiermühle, Druckerei | Druckvorlage „Pachtvertrag“. Das Papier stammt aus dem Wald, über dessen Fläche es verfügt. |
| 4 | CO₂-Zertifikate | wie 3 | nein, neue Druckvorlage | „Zertifikate aus 100 % Regenwald.“ |
| 5 | Biomasse | erzeugte `pellets` / Zulauf | Entrinder, Pelletpresse | „Klimaneutral, weil nachwachsend. Rechnerisch.“ |
| 6 | Bodenschatzrechte | wie 3 | nein, Druckvorlage „Schürfrecht“ | |
| 7 | Biodiversitätspunkte | wie 3 | nein, Druckvorlage | Jede eingestellte Art ein Punkt. |
| 8 | Regenwald-Futures | wie 3 | nein, Druckvorlage | Lieferbar, solange Vorrat reicht. |
| 9 | Sauerstofflizenzen | wie 3 | nein, Druckvorlage | |

Die Druckerei druckt alle freigegebenen Vorlagen im Sammeldruck; es gibt keine Rezeptwahl. Das Modell auf dem Band zeigt die jeweils neueste Vorlage (Siegelfarbe wechselt).

**Begründung für diesen Zuschnitt**

- Die ersten 40 Minuten (P2 bis P4) bringen drei echte Bauaufgaben in wachsender Größe: eine Maschine, dann eine Linie aus zwei Maschinen, dann ein Nebenstrom, der abgezweigt werden muss. Das ist die Zeit, in der der Spieler am Boden ist und im Basislager vorbeikommt.
- Ab P5 kommt alle 11 bis 14 Minuten eine neue Stufe, und der Spieler fliegt. Ein Zwang zum Umbau je Stufe würde ihn dauernd ins Lager zurückholen. Deshalb sind fünf der sechs späten Stufen nur eine neue Druckvorlage; die Biomasse-Stufe (P6) ist der eine späte Umbau.
- Die Pointe steckt in der Mechanik: Am Ende sind die Möbel für 1 % des Preises verantwortlich, und der Konzern verdient mit bedrucktem Sägemehl. Kein Text muss das erklären.
- Die vorhandenen Texte, Icons (`ref_<id>.png`) und Preise der Veredelungskette bleiben nutzbar.

### 3.4 Fluss-Löser (`src/core/factory_flow.gd`)

- Eingabe: `FactoryLayout` (Zellen), `Defs`, Bandstufe. Ausgabe `Result`: `stage_cap` (Lose/s je Veredelungsstufe), `cell_flow` (Lose/s je Zelle und Gut bei Sättigung), `bottlenecks` (Zellen im minimalen Schnitt je Stufe), `spill` (Maschinen mit unverbundenem Ausgang), `warnings` (Band ins Leere, Maschine ohne Eingang).
- Verfahren: Aus dem Raster wird ein gerichteter Graph mit Knotenkapazitäten. Je Zielgut ein Max-Fluss (Edmonds-Karp) von allen Holzannahmen zu allen Maschinen, die das Gut erzeugen; gezählt wird nur Fluss, der eine Verladerampe oder einen Verbraucher erreicht (Hauptprodukte stauen zurück, Nebenprodukte nicht). Bei höchstens 384 Zellen und 5 Zielgütern dauert das unter 1 ms.
- Gerechnet wird nur bei Layout-Änderung, Stufenkauf oder Laden; das Ergebnis liegt im Cache der `GameSession`.
- `u[k] = min(1, stage_cap[k] × L / S)`.
- Für die Darstellung bei kleinerem Zulauf wird `cell_flow` mit `min(1, S / (stage_cap × L))` skaliert.

Tests (`test/unit/test_factory_flow.gd`): leeres Raster → alle Kapazitäten 0; eine Linie Annahme → Sägewerk → Rampe → 4 Lose/s; zwei Sägewerke hinter einer Weiche → 8; drei → 8 (Band begrenzt), mit zweitem Ausgang der Annahme → 12; Schleife aus Bändern → kein Absturz, Kapazität 0; Nebenprodukt ohne Abnehmer blockiert nicht; Hauptprodukt ohne Rampe → 0 und Warnung; Engpass ist die erwartete Zelle; Drehung des ganzen Layouts um 90° ändert das Ergebnis nicht; Determinismus.

### 3.5 Engpässe sichtbar machen

- **In der Welt:** Über der Engpass-Maschine dreht sich ein orangefarbenes Zahnrad-Schild; auf dem Band davor liegen die Lose dicht an dicht, dahinter mit Lücken. Der Polter an der Holzannahme wächst mit `1 − u` der neuesten Stufe. Maschinen laufen mit Animationstempo = Auslastung; eine unterforderte Maschine steht sichtbar still.
- **Auf dem Tablet:** je freigegebener Stufe ein Balken „Bretter 64 %“, daneben das Icon der Engpass-Zelle; ein Klick springt hin. Zellenfarbe: grün (unter 80 % ausgelastet), ocker (bis 99 %), koralle (begrenzend).
- **Im HUD:** kein neues Dauer-Element (FREIE_WELT 8.1: höchstens sechs). Der vorhandene Chip „Preis je Baum“ bekommt ein kleines Zahnrad, sobald die neueste Stufe unter 90 % liegt. Fällt sie zum ersten Mal unter 70 %, kommt ein Toast: „Optimierungspotenzial im Werk – B“.

---

## 4. Bauen: Draufsicht-Tablet, Begehen in der Ego-Sicht

**Entscheidung: Geplant wird auf dem „Werksplaner“, einem Tablet mit Draufsicht auf das Raster. Kein Ghost-Bau in der Ego-Sicht.**

Gründe:
- Bänder zieht man über viele Felder. In der Ego-Sicht mit gefangener Maus heißt das zielen, laufen, umschauen; in der Draufsicht ist es eine Mausbewegung. Das ist der Unterschied zwischen „mal eben umbauen“ und Arbeit.
- Das Projekt hat das Muster schon: Tab öffnet die Wachstumsstrategie, die Maus ist frei, das Spiel läuft weiter, gezeichnet wird in einer `_draw`-Fläche (FREIE_WELT 7.3). Der Planer ist dieselbe Art Overlay.
- Die Planer-Logik (`FactoryPlanner`) ist node-frei testbar; der Smoke-Test kann per Bot bauen.
- Der Einwand „keine Karte von oben“ (FREIE_WELT 2.4) betraf die Orientierung in der Welt. Hier ist es ein Bauplan in der Hand der Spielfigur: Die Welt bleibt rund um das Tablet sichtbar, und das Ergebnis steht danach als begehbares 3D-Werk da. Das soll der User trotzdem bestätigen (offene Frage 1).

**Bedienung**

| Eingabe | Wirkung |
|---|---|
| **B** (neue Aktion `toggle_planner`) | Planer öffnen und schließen. Geht auf dem Werksgelände und im Umkreis von 60 m; mit „Fernwartung“ überall. Im Flug hält der Autopilot. |
| Linksklick auf Palette (unten) oder Tasten 1 bis 9 | Bauteil wählen |
| Linksklick ins Raster | setzen; **Ziehen** legt Bänder als Linie, Ecken entstehen von selbst |
| **R** oder Mausrad | drehen (90°) |
| Rechtsklick, Rechts-Ziehen | abreißen (einzeln, Rechteck) |
| Mittelklick oder Q | Pipette: Bauteil unter dem Zeiger übernehmen |
| Linksklick auf Maschine | Karte: Auslastung, Rezept, „Stufe erhöhen“, drehen, abreißen |
| Strg+Z | letzten Schritt rückgängig (20 Schritte) |
| Knopf „Musterwerk“ | Standard-Bauplan für alle freigegebenen Stufen; fragt nach, bevor er Vorhandenes ersetzt |
| WASD, Mausrad mit Strg | verschieben, zoomen |

- Änderungen wirken sofort (kein Bau-Timer). In der Welt „ploppen“ neue Bauteile mit der Skalierung 0 → 1,15 → 1.
- Ungültige Plätze (belegt, außerhalb, zu teuer) zeigt der Zeiger in Koralle mit einem Icon für den Grund.
- **In der Ego-Sicht** bleibt ein Schnelleingriff: Maschine ansehen und **E** öffnet dieselbe Karte wie im Planer. Stämme aus der Trage kann man direkt an der Holzannahme abgeben. Mehr nicht.
- **Musterwerk** (`factory.blueprints` in `balance.json`): je Veredelungsstufe eine Liste von Zellen. Es ist absichtlich brav: eine Linie je Stufe, 8 Lose/s. Ein eigenes Layout mit drei Ausgängen der Annahme und parallelen Maschinen schafft 16 bis 24 Lose/s auf derselben Fläche.

Zugänglichkeit: alles per Maus allein bedienbar; alle Zustände haben Form und Icon, nicht nur Farbe (M6 Punkt 1); die Rastergröße folgt der UI-Skalierung.

---

## 5. Architektur

### 5.1 Neue Dateien in `src/core/` (alle `RefCounted`, node-frei)

| Datei | Inhalt |
|---|---|
| `defs_factory.gd` | Loader und Validator für `items`, `machines`, `factory`, `hand_logs` (ausgelagert wie `defs_events.gd`, weil `defs.gd` schon 34 KB hat) |
| `factory_layout.gd` | `FactoryLayout`: Raster, `Cell(x, y, type, rot, level)`; `can_place`, `place`, `remove`, `rotate`, `footprint`, `to_dict` / `from_dict`, `sanitize(defs)` |
| `factory_flow.gd` | Fluss-Löser (3.4) |
| `factory.gd` | `Factory`: Auslastungen, Preisformel (2.1), Latch (2.3), Kosten und Käufe (`buy_machine`, `sell_machine`, `level_up`, `buy_lot`, `apply_blueprint`), Werksleiter-Regel |
| `factory_planner.gd` | Zustand des Planers: gewähltes Bauteil, Drehung, Zieh-Pfad für Bänder (L-förmig, Ecken automatisch), Undo-Stapel, Gründe für „geht nicht“ |
| `factory_visual.gd` | zustandslose Darstellung: aus `cell_flow` und der Zeit die Positionen der sichtbaren Lose (5.3), Los-Modell je Rang, Animationstempo je Maschine |
| `hand_logs.gd` | `HandLogs`: liegende Stämme, Trage, Pritsche, Aufnehmen, Abgabe, Obergrenze, Abholservice |

### 5.2 Änderungen an Bestehendem

- `economy.gd`: `price_per_tree()` ruft `Factory.price_factor_sum(state)` (Formel 2.1, liest nur `state.factory.u`); `click_many()` bekommt den Schalter, ob der Werkzeug-Anteil sofort bezahlt wird; neu `fell_by_hand()` gibt Bäume und Stämme zurück. `Modifiers` bekommt nichts Neues.
- `simulation.gd`: Schichtmeldung als Ereignisgrenze; `integrate_offline` läuft über dieselben Grenzen.
- `game_session.gd`: besitzt `factory: Factory` und `hand_logs: HandLogs`; `poll_factory()` liefert neue Engpass-Meldungen für Toast und Ticker.
- `shop_model.gd` und `skill_tree.gd` (aus M5.5 Teil 5): neue Knotenart `factory_upgrade` und der Rang-Knoten „Losgröße“; `recommended()` bewertet Losgröße über den Einkommenszuwachs wie jeden anderen Kauf.
- `crew_plan.gd` (M5.5 Teil 4): Ziel der Holz-Lkw ist die Zelle der Holzannahme; abfahrende Händler-Lkw starten an der Verladerampe.
- `fleet.gd` (M5.5 Teil 3): Pick-up bekommt `bed_capacity`.
- `telemetry_log.gd`: Spalten `u_top`, `lot_level`, `factory_spend`, `hand_delivered`.
- `debug_tools.gd`: „Musterwerk setzen“, „Losgröße +1“, „Werk leeren“.

### 5.3 Darstellung und Leistung

| Posten | Technik | Obergrenze | Dreiecke |
|---|---|---|---|
| Bänder, Weichen, Brücken | 3 MultiMeshes (gerade, Kurve, Weiche), Laufrichtung über UV-Scroll im Shader | 384 Instanzen | ca. 60 je Stück, höchstens 25.000 |
| Lose auf Bändern | 1 MultiMesh je Gut (10), Positionen je Frame aus `FactoryVisual` | **zusammen 600**, je Bandzelle höchstens 3 | ca. 40 je Stück, höchstens 24.000 |
| Maschinen | einzelne Szenen, höchstens zwei bewegte Teile je Maschine (Sägeblatt, Presse, Walze), kein Skelett | 40 | ca. 1.500 je Stück, höchstens 60.000 |
| Haufen, Polter, Lkw an der Rampe | MultiMesh | 60 | höchstens 15.000 |
| **Summe mit Schattenpass (×2)** | | | **höchstens 0,25 Mio.** |

- Das passt in die Reserve von 0,4 Mio. aus FREIE_WELT 11 (Ziel 2,6 von 3,0 Mio.). Am Basislager steht nach der 14. Minute ohnehin kein Wald mehr, das Baum-Budget ist dort weitgehend frei.
- **Lose sind zustandslos:** Position eines Loses auf einer Bandzelle = `fract(t × Bandtempo + i / n)` mit `n = round(3 × Fluss / Kapazität)`. Es gibt keine Liste bewegter Objekte, nichts zu speichern, und nach dem Laden sieht es sofort richtig aus.
- **Stufen nach Entfernung:** über 80 m keine Lose, über 300 m Maschinen ohne bewegte Teile, über 1,5 km nur noch ein gemeinsames Hallen-Mesh. Ab dem Hubschrauber sieht man das Werk als Gebäudegruppe mit Rauchfahne.
- Draw-Calls: höchstens 60 zusätzlich (Grenze 400 aus FREIE_WELT 11).
- Neue Benchmark-Szenarien: `factory_walk` (Gang durchs volle Musterwerk, alle Stufen), `factory_max` (384 Zellen belegt, 600 Lose), `planner_open`.
- Ton: höchstens 6 gleichzeitige 3D-Schleifen (die nächsten Maschinen), Rest stumm. Vorhanden sind `sfx/buzzsaw_springspring.ogg`, `sfx/loops_rubberduck/machine_01…11.ogg`, `rolling.ogg` (Band), `saw.ogg`, `pump_*.ogg`.

---

## 6. Welt, Crews, Fahrzeuge, HUD

### 6.1 Werksgelände
- Lage: östlich des Basislagers, Rastermitte bei (40 m, 0 m), Feldgröße 2 m, Start 16 × 12 Felder (32 × 24 m). Ausbau auf 20 × 14 und 24 × 16.
- Die Fläche muss eben sein: `Terrain` braucht eine Planierung im Umkreis von 45 m um die Rastermitte (weicher Rand über 15 m). **Vor Teil 3 prüfen**, ob das Basislager aus M5.5 Teil 2 das schon leistet.
- Zu Spielbeginn stehen dort Bäume. Die Fläche ist spätestens gerodet, wenn das Sägewerk freigeschaltet wird (P2: über 40.000 gefällte Bäume, Rodungsradius über 400 m). Bis dahin stehen nur der Holzhändler und die Holzannahme in der Startlichtung; die Holzannahme zieht beim ersten Öffnen des Planers auf das Raster um.
- Das Gelände hat einen Bauzaun, ein Werkstor zur Hauptstraße und ein Schild mit dem aktuellen Rang der Losgröße.

### 6.2 Holzhändler
- Stand mit Waage und Figur (`Casual_Male` aus `quaternius_characters`), 10 m östlich des Startpunkts. Kompass-Marke „Händler“ nur in der Handphase.
- Mit dem ersten Sägewerk wird der Stand zur „Warenannahme“ des Werks; die Figur bleibt. Der Händler hat keine Pointe auf seine Kosten.

### 6.3 Crews und Lkw
- Holz-Lkw (FREIE_WELT 5.4, P4 und P6) fahren Front → Hauptstraße → Werkstor → Holzannahme, kippen ab (2 s), fahren zurück. Anzahl wie dort geregelt; nichts davon ist balancing-relevant.
- An der Verladerampe steht immer ein Lkw (`kenney_car/truck-flat.glb` oder `delivery-flat.glb`), der alle `8 / Durchsatz` Sekunden (begrenzt auf 4 bis 20 s) abfährt und ersetzt wird.
- Tagelöhner tragen mit dem Abholservice die Stämme des Spielers weg (1.2).
- Bei einem Widerstand (Blockade, Lieferketten-Prüfung) stehen die Bänder still. Das ist nur Darstellung: Der Ereignis-Faktor wirkt schon auf die Baumrate und darf nicht doppelt zählen.

### 6.4 HUD (Ergänzung zu FREIE_WELT 8.2)
- Trage-Anzeige: Stamm-Icon mit „3/5“ rechts unter dem Fadenkreuz, nur sichtbar, solange etwas getragen wird oder Stämme in 10 m Umkreis liegen.
- Kontext-Hinweise: „B Werksplaner“ auf dem Gelände, „E Maschine“ vor einer Maschine.
- Zahnrad am Preis-Chip und Engpass-Toast (3.5).
- Klemmbrett-Reiter „Kennzahlen“: Auslastung je Stufe, Losgröße, Anteil Fremdvergabe, von Hand geliefertes Holz.
- Quartalsbericht: eine Zeile „Wertschöpfungstiefe 83 %“ (Mittel der Auslastung der neuesten Stufe im Quartal).

---

## 7. Daten

### 7.1 `data/balance.json` (neue Abschnitte; `refinements` bekommt nur zwei Felder dazu)

```json
"refinements": [
  {"id": "firewood", "cost": 0.0, "price_per_tree": 1.0, "stage_item": "", "unlocks": []},
  {"id": "lumber", "cost": 1870.0, "price_per_tree": 3.25, "stage_item": "planks", "unlocks": ["sawmill"]},
  {"id": "tropical", "stage_item": "fine_furniture", "unlocks": ["carpentry", "paint"]},
  {"id": "palmoil", "stage_item": "securities", "unlocks": ["pulp", "print"]},
  {"id": "co2", "stage_item": "securities", "unlocks": []},
  {"id": "biomass", "stage_item": "pellets", "unlocks": ["debarker", "pellet"]}
],
"items": [
  {"id": "log", "name_key": "ITEM_LOG_NAME", "display_per_tree": 1.0},
  {"id": "planks", "name_key": "ITEM_PLANKS_NAME", "display_per_tree": 6.0}
],
"machines": [
  {"id": "sawmill", "name_key": "MACH_SAWMILL_NAME", "desc_key": "MACH_SAWMILL_DESC",
   "size": [2, 2], "cost": 300.0, "lots_per_s": 4.0,
   "inputs": ["log", "debarked"], "output": "planks", "byproduct": "chips"},
  {"id": "belt", "size": [1, 1], "cost": 0.0, "lots_per_s": 8.0, "kind": "belt"}
],
"factory": {
  "outsourcing_share": 0.7,
  "latch_s": 10.0,
  "lot_base_trees": 8.0, "lot_cost_base": 1050.0, "lot_cost_growth": 3.53, "lot_max_level": 30,
  "level_speed_mult": 1.5, "level_cost_mult": [1.0, 2.5, 6.0, 15.0], "level_lot_surcharge": 0.2,
  "areas": [{"w": 16, "h": 12}, {"w": 20, "h": 14}, {"w": 24, "h": 16}],
  "belt_levels": [8.0, 16.0, 32.0],
  "max_cells": 384,
  "blueprints": [{"refinement": "lumber", "cells": [[2, 5, "intake", 0, 1], [4, 5, "belt", 0, 1]]}]
},
"hand_logs": {
  "max_per_strike": 20, "world_cap": 200, "pickup_radius": 2.0, "carry_base": 5,
  "truck_bed": 20, "hand_delivery_mult": 1.25, "overflow_price_factor": 0.5, "service_linger_s": 8.0
}
```

Die einmaligen Werks-Upgrades (Abschnitt 8) stehen als normale Einträge in `upgrades` mit neuen Effekt-Typen `carry_add`, `log_service`, `factory_area`, `belt_level`, `factory_auto`, `planner_remote`. Der Validator prüft: jedes `stage_item` wird von einer Maschine erzeugt; jedes Gut hat höchstens einen Verbrauchertyp; jede Maschine in `unlocks` existiert; jedes Musterwerk ist platzierbar und erreicht für seine Stufe mindestens 8 Lose/s (Test über den Fluss-Löser).

### 7.2 Spielstand

Version: **die nächste freie nach M5.5** (heute steht `SAVE_VERSION = 2` im Working Tree; die Teile 3 bis 5 von M5.5 können weitere verbrauchen). Hier „vN+1“ genannt.

```json
"factory": {
  "lot_level": 3, "area_level": 0, "belt_level": 0,
  "cells": [[2, 5, "intake", 0, 1], [4, 5, "belt", 0, 1], [5, 4, "sawmill", 0, 2]],
  "u": [1.0, 0.82, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
  "spent": 18400.0
},
"hand_logs": {
  "carried": 3, "truck": 0, "delivered": 212,
  "world": [[12.5, -3.0], [14.1, -2.2]]
}
```

- Zelle = `[x, y, typ, drehung 0–3, stufe 1–4]`. Laden ist tolerant wie überall: unbekannter Typ, Überlappung, außerhalb der Fläche oder mehr als 384 Zellen → Zelle wird verworfen und ihr Preis gutgeschrieben; `u` wird nach dem Laden ohnehin neu gerechnet (gespeichert ist es nur für die Offline-Abrechnung vor dem ersten Tick).
- `world` höchstens 200 Einträge, Koordinaten über `GameState._signed` begrenzt.
- **Migration vN → vN+1 (`_migrate_vN_to_vN1`): Bestandsschutz.** Ein alter Spielstand mit `refinement_level ≥ 1` würde sonst auf 70 % Preis fallen. Die Migration legt deshalb das Musterwerk für alle freigegebenen Stufen an und setzt `lot_level` so, dass die neueste Stufe bei der gespeicherten Baumrate voll ausgelastet ist; nichts wird berechnet. Einmalige Ticker-Meldung: „Werk schlüsselfertig übergeben. Die Abnahme erfolgte in Ihrer Abwesenheit.“ Weil die Migration `Defs` braucht (Musterwerk), setzt sie nur die Marke `"factory": {"grant": true}`; aufgelöst wird sie in `GameState.sanitize(defs)`.
- Tests: Hin- und Rückweg bitgleich; Migration von v1 und v2; kaputte Zellen; Bestandsschutz ergibt `u = 1` für die neueste Stufe.
- Die Checkpoints `data/checkpoints/p3.json`, `p5.json`, `p10.json` werden aus dem Simulator neu erzeugt.

---

## 8. Skill-Pfade

**Entscheidung: kein fünfter Pfad. Der Pfad „Veredelung“ (koralle) wird zu „Veredelung & Werk“.** Die zehn Produkte bleiben die großen Knoten; die Werks-Käufe hängen als kleine Knoten und kurze Abzweige dazwischen. Gründe: Das Vier-Pfad-Bild mit Hintergrund und Plaketten ist gerade erst (dritte Runde) abgenommen; die Werks-Käufe gehören inhaltlich genau zu den Produkten; der Pfad Veredelung ist mit zehn Knoten bisher der kürzeste. Ein Plaketten-Icon `path_factory` wird trotzdem mit erzeugt (Abschnitt 12.3), falls der User lieber einen eigenen Pfad will (offene Frage 2).

| Knoten | ID | frei ab | Kosten | Wirkung |
|---|---|---|---|---|
| Tragegurt | `haul_strap` | Start | 40 $ | Trage 5 → 8 |
| Handkarren | `haul_cart` | P1 × 1 | 250 $ | Trage 8 → 15 |
| Abholservice | `log_pickup` | P1 × 10 | 400 $ | Schläge werden sofort bezahlt (1.2) |
| **Losgröße** (Rang-Knoten „x/30“) | `lot` | Bauholz | 1.050 $ × 3,53^n | Durchsatz des Werks ×2 |
| Werksgelände II / III | `area_2`, `area_3` | P4 / P7 | 400.000 $ / 2 Mrd. $ | Raster 20 × 14 / 24 × 16 |
| Schnellband / Turboband | `belt_fast`, `belt_turbo` | P4 / P7 | 500.000 $ / 3 Mrd. $ | alle Bänder 16 / 32 Lose/s, ohne Umbau |
| Werksleiter | `plant_manager` | P5 × 1 | 5 Mio. $ | kauft Losgröße selbst, wenn die neueste Stufe unter 90 % liegt und der Rang höchstens 10 % des Kapitals kostet (nur live) |
| Fernwartung | `planner_remote` | P5 × 1 | 2 Mio. $ | Planer überall |

Maschinen und Maschinenstufen kauft man im Planer, nicht im Skill-Bild. Im Pfad „Fuhrpark & Werkzeug“ zeigt der Pick-up-Knoten zusätzlich „Ladefläche 20“.

---

## 9. Simulator und Asserts

Änderungen in `tools/balance_runner.gd` und `tools/balance_sim.gd`:

| Änderung | Wirkung |
|---|---|
| Faktor `haul_duty` auf den Werkzeug-Anteil bis zum Abholservice (aktiv 0,75; ungeschickt 0,6), mal `hand_delivery_mult` | Handphase ca. 6 % schwächer (1.3) |
| Abholservice, Tragegurt, Handkarren: Kauf nach Regel (sobald Kosten ≤ 20 % des Kapitals), nicht nach Nutzen | wie die Fahrzeugkäufe in FREIE_WELT Abschnitt 4 |
| Nach jedem Veredelungskauf: Musterwerk der Stufe (aktiv sofort; idle und ungeschickt beim nächsten Besuch; ungeschickt lässt mit 30 % Wahrscheinlichkeit eine Stufe aus) | Maschinenkosten als Senke |
| Losgröße ist ein normales Angebot für den gierigen Käufer (Einkommenszuwachs über `Economy.income_per_second`) | hält `u` von selbst nahe 1 |
| Der Werksleiter wird gekauft, wenn bezahlbar; seine Regel läuft im Simulator mit | „idle“ hängt nicht am Werk |

**Bestehende Asserts:** bleiben alle. Erwartete Verschiebungen: Gesamtzeit „aktiv“ +3 bis 5 %; Stufenabstände je +0,3 bis 0,6 min (P5 liegt heute mit 18,0 min am nächsten an der Grenze von 20 min und ist der Wert, den Teil 1 als Erstes ansehen muss); „Einkommen ×20–30 je Stufe“ unverändert, solange „aktiv“ `u ≈ 1` hält; „nie länger als 3 min ohne Angebot“ wird leichter, weil Losgröße und Maschinen als Angebot zählen.

**Neue Asserts**

| Assert | Gilt für | Grenze |
|---|---|---|
| Auslastung der neuesten Stufe, zeitgewichtet ab P2 | aktiv | ≥ 0,90 |
| dieselbe | idle, ungeschickt (Warnung) | ≥ 0,70 |
| Ausgaben für das Werk / alle Ausgaben | aktiv | 3 bis 12 % |
| Losgröße-Käufe bis P10 | aktiv | 14 bis 24 |
| Variante „werkmuffel“ (aktiv, kauft nie etwas fürs Werk) | eigener Lauf | endet in unter 4 h, Finale ≤ 10 min, hängt nie fest |
| Jedes Musterwerk erreicht ≥ 8 Lose/s für seine Stufe | Daten | über den Fluss-Löser |
| Handphase: Zeit bis zum Abholservice | aktiv | ≤ 12 min |

**Stellschrauben, falls etwas reißt** (in dieser Reihenfolge): `outsourcing_share` 0,7 → 0,8; `lot_cost_base` 1.050 → 700; `hand_delivery_mult` 1,25 → 1,35; erst danach Produzenten- oder Veredelungswerte. Jede Änderung an Werten kommt mit Begründung ins Änderungslog und nach `docs/BALANCING.md`.

---

## 10. Ton und Texte

Zielscheibe ist die Konzernsprache. Kein reales Möbelhaus, auch keine erkennbare Anspielung: keine pseudo-skandinavischen Produktnamen, kein blau-gelbes Logo. Die Möbel heißen wie in einer Stückliste. Keine Figur stellt Betroffene dar; Händler und Träger sind Statisten.

| Key | Text (DE; EN wird in M6 neu geschrieben) |
|---|---|
| `FACTORY_TITLE` | Werksplaner |
| `HAND_TRADER_NAME` | Holzannahme. Bar auf die Hand. |
| `UPG_LOG_PICKUP_DESC` | Tagelöhner tragen Ihr Holz. Wegezeit ist keine Arbeitszeit. |
| `FACTORY_OUTSOURCING` | Fremdvergabe: Der Dienstleister behält 30 %. Er gehört dem Dienstleister. |
| `FACTORY_BOTTLENECK_TOAST` | Optimierungspotenzial im Werk identifiziert. |
| `FACTORY_SPILL` | Reststoffe werden sachgerecht neben der Halle zwischengelagert. |
| `MACH_PAINT_DESC` | Edelholz ist eine Frage der Oberfläche. |
| `MACH_CARPENTRY_DESC` | Fertigt Sitzlösung S-1, Ablagefläche T-2 und Stauraum-Modul K-3. |
| `ITEM_FINE_FURNITURE_DESC` | Wohnen zum Selbstaufbau. Die Endmontage übernimmt der Kunde, unbezahlt. |
| `MACH_PRINT_DESC` | Zertifikate aus 100 % Regenwald. |
| `MACH_PELLET_DESC` | Klimaneutral, weil nachwachsend. Rechnerisch. |
| `UPG_LOT_DESC` | Größere Lose. Der einzelne Stamm verliert an Bedeutung. |
| `UPG_PLANT_MANAGER_DESC` | Trifft Investitionsentscheidungen. Sie unterschreiben. |
| `BLUEPRINT_BUTTON` | Musterwerk übernehmen (Best Practice) |
| `TICKER_FACTORY_01` | Konzern lobt eigene Wertschöpfungstiefe. |
| `TICKER_FACTORY_02` | Neue Möbelserie ausverkauft. Aufbauanleitung folgt. |
| `QR_FACTORY_LINE` | Wertschöpfungstiefe: {0} %. Der Rest wurde ausgelagert. |
| `ACH_ALL_FURNITURE` | Vollsortiment: Stuhl, Tisch, Schrank. |
| `ACH_SPILL` | Zwischenlager: 10 Minuten Reststoffe neben der Halle. |

Die Effektwerte in Beschreibungen prüft der vorhandene Test in `test_i18n_keys.gd` gegen `balance.json` („behält 30 %“ gegen `outsourcing_share`).

---

## 11. Aufteilung in fünf Teile (je eine Session, nacheinander)

Vor jedem Commit `scripts/verify.sh` grün; je Teil ein PR mit Checkliste und Playtest-Fragen; Abweichungen ins Änderungslog von `docs/PLAN.md`. Vor Teil 1 kommt dieses Konzept als `docs/HOLZWIRTSCHAFT.md` ins Repo, und der Meilenstein wird in PLAN Abschnitt 5 eingetragen (2.1 Kernschleife, 2.6 „bewusst weggelassen“ und 3.3 anpassen).

### Teil 1 – Kern und Balancing (keine Grafik)
- `defs_factory.gd`, `factory_layout.gd`, `factory_flow.gd`, `factory.gd`; Daten in `balance.json` samt Musterwerken; Preisformel in `Economy`; Schichtmeldung in `Simulation`; Spielstand vN+1 mit Migration und Bestandsschutz; Simulator-Käufer und neue Asserts; Checkpoints neu; `docs/BALANCING.md` nachgeführt.
- Im Spiel sichtbar ist nur: Der Preis hängt am Werk, und das Debug-Menü kann das Musterwerk setzen.
- **Abnahme:** alle alten und neuen Asserts grün (oder begründet angepasst und dokumentiert); Tests zu Fluss-Löser, Layout, Preisformel (alle `u = 1` ergibt bitgleich den alten Preis), Tick-Teilung, Offline, Migration; Abdeckung der öffentlichen Core-Funktionen weiter ≥ 90 %.

### Teil 2 – Handholz und Händler
- `hand_logs.gd`; `Economy.fell_by_hand`; in der Welt: liegende Stämme (MultiMesh), Aufnehmen, Trage am Rücken, Händlerstand mit Figur, Abgabe-Effekt, Pick-up-Pritsche, Träger des Abholservice; Upgrades Tragegurt, Handkarren, Abholservice; Trage-Anzeige und Kompass-Marke; Simulator-Faktor `haul_duty`.
- **Abnahme:** Bot-Test: fünf Bäume fällen, zum Händler laufen, Kapital steigt um 5 × Preis × 1,25; Obergrenze 200 ohne Verlust; Speichern und Laden mit liegenden Stämmen; Schneise erzeugt keine Stämme. Screenshots: Stämme an Stümpfen, volle Trage, Händler bei der Abgabe, beladener Pick-up. Die Asserts „erster Kauf“ und „erstes Werkzeug“ sind grün.

### Teil 3 – Das Werk in der Welt
- Planierung, Zaun und Tor; `factory_visual.gd`; `src/world/factory_view.gd` (Bänder, Lose, Maschinen mit bewegten Teilen, Haufen, Polter, Rampen-Lkw), Entfernungsstufen; Engpass-Schild; 3D-Ton; Lkw-Ziel in `crew_plan.gd`; E-Karte an der Maschine (Stufe erhöhen); Benchmarks `factory_walk` und `factory_max`.
- Gebaut wird in diesem Teil nur über das Musterwerk (Debug-Menü und ein vorläufiger Knopf an der Holzannahme).
- **Abnahme:** Dreiecke und Draw-Calls in den Grenzen aus 5.3 (Test auf der Benchmark-CSV); 600 Lose sichtbar in Bewegung; Engpass in der Welt erkennbar. Screenshots: Musterwerk der Stufen 1, 2, 3 und 5 aus der Ego-Sicht, Engpass mit gestautem Band, Reststoff-Haufen, Werk aus 300 m Höhe.

### Teil 4 – Werksplaner
- `factory_planner.gd`; `src/ui/factory_planner_view.gd` (eine `_draw`-Fläche) und `scenes/ui/factory_planner.tscn`; Palette, Ziehen, Drehen, Abreißen, Pipette, Undo, Maschinenkarte, Musterwerk-Knopf, Auslastungsbalken; Aktion `toggle_planner`; Knoten im Skill-Pfad (Losgröße, Gelände, Bänder, Werksleiter, Fernwartung); HUD-Zahnrad und Toast; erste Tutorial-Hinweise („B: Sägewerk aufstellen“ nach dem Kauf von Bauholz).
- **Abnahme:** Der Smoke-Test baut per Bot Annahme → Band → Sägewerk → Band → Rampe, und der Preis steigt; Tests zu Zieh-Pfad, Undo, Ablehnungsgründen; alles mit der Maus allein bedienbar. Screenshots in DE und EN bei 1280 × 720 und 1920 × 1080: leerer Planer, Musterwerk, Engpass-Ansicht, Maschinenkarte. **Playtest:** 20 Minuten ab Checkpoint P2.

### Teil 5 – Inhalt, Feinschliff, Abnahme
- Texte neu schreiben (Veredelung, Maschinen, Ticker, Quartalsbericht, Erfolge); Druckvorlagen als Modellwechsel; Los-Modelle je Rang; Werk im Finale (Annahme überlastet, Bänder verstauben); Telemetrie-Spalten; `docs/CREDITS.md` und Lizenz-Screen; Balancing-Feinschliff mit den Stellschrauben aus 9; kompletter Bot-Durchlauf mit Werk.
- **Abnahme:** `verify.sh` vollständig grün; alle Asserts grün; Ton-Regeln geprüft (keine Marke, kein Moral-Text); **Playtest:** 30 Minuten ab Neustart, dazu die Checkpoints P5 und P8.

Teil 2 hängt nicht an Teil 3 und 4. Wenn der Meilenstein gekürzt werden muss, ist die Reihenfolge 1 → 3 → 4 → 5 ohne Handholz spielbar, und 1 → 2 allein liefert schon „einsammeln und verkaufen“.

---

## 12. Assets

### 12.1 Im Repo vorhanden und verwendbar

| Zweck | Datei |
|---|---|
| Stamm (liegend, getragen, auf dem Band) | `kenney_nature/log.glb`, `log_large.glb`; `kenney_survival_kit/tree-log.glb`, `tree-log-small.glb` |
| Polter | `kenney_nature/log_stack.glb`, `log_stackLarge.glb` |
| Bretter, Holzbündel | `kenney_survival_kit/resource-planks.glb`, `resource-wood.glb` |
| Kisten, Fässer (Lose, Pellets, Verpackung) | `kenney_survival_kit/box.glb`, `box-large.glb`, `box-open.glb`, `barrel.glb`, `chest.glb`; `quaternius_medieval/Prop_Crate.gltf`; `kenney_car/box.glb`; `quaternius_space/Pickup_Crate.gltf` |
| Werkbänke (Kern der Tischlerei) | `kenney_survival_kit/workbench.glb`, `workbench-anvil.glb`, `workbench-grind.glb` |
| Hallen, Dächer, Wände | `kenney_survival_kit/structure-metal*.glb`, `structure-roof.glb`, `metal-panel*.glb`; `quaternius_farm/OpenBarn.obj`, `SmallBarn.obj`, `Silo.obj` (Pelletsilo), `WaterTower.obj` |
| Maschinenteile | `kenney_space_kit/machine_generator.glb`, `machine_generatorLarge.glb`, `machine_barrel*.glb`, `pipe_*.glb`, `chimney.glb`, `chimney_detailed.glb` |
| Büro für die Druckerei | `kenney_space_kit/desk_computer*.glb`, `desk_chair*.glb` |
| Händlerstand | `kenney_survival_kit/tent-canvas-half.glb`, `structure-canvas.glb`, `signpost.glb`; `kenney_nature/sign.glb` |
| Zaun und Tor | `kenney_survival_kit/fence.glb`, `fence-doorway.glb`; `kenney_nature/fence_gate.glb` |
| Handkarren | `quaternius_medieval/Prop_Wagon.gltf` |
| Lkw | `kenney_car/truck-flat.glb`, `truck.glb`, `delivery-flat.glb`; `polypizza/truck_Quaternius_CC0.glb`, `pickup-truck_Quaternius_CC0.glb`, `dump-truck_jeremy_CC-BY.glb` |
| Figuren | `quaternius_characters/Casual_Male.gltf` (Händler), `Worker_Male` / `Worker_Female` (Träger), `Suit_Male` (Werksleiter) |
| Säge-Detail | `polypizza/hand-saw_CreativeTrio_CC0.glb`; Sägeblatt und Walzen aus `ToonMesh` |
| Ton | `sfx/buzzsaw_springspring.ogg`, `sfx/loops_rubberduck/machine_01…11.ogg`, `rolling.ogg`, `saw.ogg`, `pump_01/02.ogg`, `alarm_*.ogg`, `sfx/gen/cash.wav`, `ui_click.wav`, `ui_tap.wav`, `success.wav` |
| UI | `assets/ui/skill_icons/ref_<id>.png` (zehn Produkte), `p8_factory.png`, `efficiency.png`, `rank_up.png`, `upgrade_up.png`, `cycle.png`, `speed.png`, `locked.png`; `assets/ui/hud/plaque.png`, `signboard.png`, `round_button.png`, `speech_bubble.png`, `node_*.png` |

### 12.2 Fehlt – bitte herunterladen

| Paket | Wofür | Lizenz | Sicherheit |
|---|---|---|---|
| **Kenney – Conveyor Kit** (kenney.nl/assets/conveyor-kit) | Förderbänder gerade, Kurve, Weiche; Kisten; Roboterarme; Scanner-Tore (als Lackiererei brauchbar) | CC0 | sicher |
| **Kenney – Furniture Kit** (kenney.nl/assets/furniture-kit) | Stuhl, Tisch, Schrank, Regal, Kartons als Güter auf dem Band | CC0 | sicher |
| **Kenney – City Kit (Industrial)** (kenney.nl/assets/city-kit-industrial) | Fabrikhallen, Schornsteine, Tanks für die Maschinengehäuse und die Fernansicht | CC0 | sicher |
| **Kenney – Fantasy Town Kit** (kenney.nl/assets/fantasy-town-kit) | Marktstand für den Holzhändler, Karren | CC0 | sicher, dass es das Paket gibt; Stand-Modelle bitte kurz prüfen |
| **Kenney – Impact Sounds** (kenney.nl/assets/impact-sounds) | Holz-Aufschläge für Aufnehmen, Ablegen, Bauen | CC0 | sicher |
| **Kenney – Interface Sounds** (kenney.nl/assets/interface-sounds) | Planer: setzen, drehen, abreißen, Fehler | CC0 | sicher |
| **Kenney – Input Prompts** (kenney.nl/assets/input-prompts) | Tasten-Kappen B, R, Q, Maustasten für Hinweise im Planer | CC0 | sicher |
| KayKit – Furniture Bits (kaylousberg.itch.io) | Alternative Möbel im KayKit-Stil, passend zu `kaykit_forest` | CC0 | **prüfen** (Name und Lizenz) |
| KayKit – Resource Bits (kaylousberg.itch.io) | Stämme, Bretter, Stapel in mehreren Größen (Los-Modelle je Rang) | CC0 | **prüfen** |
| KayKit – City Builder Bits (kaylousberg.itch.io) | Industriegebäude, Lagerhallen | CC0 | **prüfen** |
| Quaternius – Furniture Pack (quaternius.com) | weitere Möbel | CC0 | **prüfen** |
| Einzelgeräusche von freesound.org, nur CC0 filtern | Druckmaschine oder Nadeldrucker (Schleife), Stempel, Sprühlack-Zischen, Hydraulikpresse, Rückfahr-Piepen eines Lkw, Papierrascheln | CC0 | Dateien einzeln prüfen |

Mindestumfang, wenn nur drei Pakete geladen werden sollen: Conveyor Kit, Furniture Kit, Impact Sounds. Alles andere lässt sich aus dem Vorhandenen und `ToonMesh` bauen. Jedes neue Paket kommt beim Einchecken sofort nach `docs/CREDITS.md` (`CLAUDE.md`).

Selbst zu bauen (kein Download): Papierrolle, Wertpapier-Bündel mit Siegel, Pelletsack, Rindenhaufen, Spänehaufen, Engpass-Schild, Rückentrage. Das sind einfache Formen aus `src/world/toon_mesh.gd`.

### 12.3 Bildgenerator-Prompts (zum Kopieren)

Zerschneiden und Freistellen wie bei den vorhandenen Icons; Ablage unter `assets/ui/factory_icons/<id>.png` (höchstens 256 px, RGBA), Eintrag in `assets/ui/README.md`.

**Blatt A – Güter (16 Icons).** Dateinamen zeilenweise: `item_log`, `item_debarked`, `item_bark`, `item_planks` / `item_chips`, `item_chair`, `item_table`, `item_cabinet` / `item_fine_furniture`, `item_flatpack`, `item_pellets`, `item_paper` / `item_securities`, `item_pallet`, `item_firewood`, `item_container`.

```
A sprite sheet of 16 playful cartoon game icons arranged in a clean 4x4 grid, each icon centered in its own cell with generous empty space around it, all the same size. Style: chunky rounded shapes, thick dark navy outlines (#1f2a44), soft cel shading with one highlight and one shadow tone, friendly mobile game look. Color palette: leaf green #4caf50, turquoise #2ec4b6, coral #ff6b5a, warm ochre #f4a259, cream #fff3d6, plus warm wood browns. Transparent background, no text, no letters, no numbers, no logos, no frames, no drop shadows on the background.
Row 1: a single tree log with bark and visible growth rings; a smooth debarked pale log; a small pile of curled bark pieces; a neat stack of wooden planks.
Row 2: a small heap of sawdust and wood chips; a simple wooden chair; a simple wooden table; a tall wooden cabinet with two doors.
Row 3: a glossy dark red lacquered cabinet with a sparkle highlight; a flat cardboard furniture box tied with string; a paper sack overflowing with small wood pellets; a large roll of cream paper.
Row 4: a bundle of cream certificates tied with a ribbon and a round coral wax seal; a wooden pallet stacked with cardboard boxes; a bundle of split firewood tied with rope; a turquoise shipping container.
```

**Blatt B – Maschinen und Bauteile (16 Icons).** Dateinamen: `mach_intake`, `mach_sawmill`, `mach_carpentry`, `mach_paint` / `mach_pulp`, `mach_print`, `mach_debarker`, `mach_pellet` / `mach_dock`, `trader`, `belt_straight`, `belt_curve` / `belt_splitter`, `belt_bridge`, `spill_pile`, `path_factory`.

```
A sprite sheet of 16 playful cartoon game icons arranged in a clean 4x4 grid, each icon centered in its own cell with generous empty space around it, all the same size. Style: chunky rounded shapes, thick dark navy outlines (#1f2a44), soft cel shading with one highlight and one shadow tone, friendly mobile game look, slight three-quarter view. Color palette: leaf green #4caf50, turquoise #2ec4b6, coral #ff6b5a, warm ochre #f4a259, cream #fff3d6, plus warm wood browns and light grey metal. Transparent background, no text, no letters, no numbers, no logos, no frames, no drop shadows on the background.
Row 1: a log weighing station with a big scale and a pile of logs; a sawmill machine with a large circular saw blade cutting a log; a carpentry workbench with a hammer, a saw and a half-built chair; a paint spray booth with a spray gun and a glossy cabinet.
Row 2: a paper mill with two big rollers and a vat; a printing press pushing out a stack of certificates; a debarking drum machine peeling a log; a pellet press with a funnel and small pellets falling out.
Row 3: a loading dock with a ramp and the open back of a delivery truck; a small market stall with a striped awning, a scale and stacked logs; a straight piece of conveyor belt with one box on it; a curved piece of conveyor belt.
Row 4: a conveyor belt junction splitting into three directions with small arrows; a small conveyor bridge crossing over another conveyor; a messy pile of sawdust and bark next to a wall; a round badge showing a little factory building with a chimney and a gear.
```

**Blatt C – Werkzeuge des Planers und Werks-Upgrades (16 Icons).** Dateinamen: `tool_build`, `tool_rotate`, `tool_demolish`, `tool_pipette` / `tool_blueprint`, `tool_undo`, `warn_bottleneck`, `gauge_utilization` / `upg_lot`, `upg_machine_level`, `upg_belt_fast`, `upg_area` / `upg_plant_manager`, `upg_remote`, `upg_haul`, `upg_log_pickup`.

```
A sprite sheet of 16 playful cartoon game icons arranged in a clean 4x4 grid, each icon centered in its own cell with generous empty space around it, all the same size. Style: chunky rounded shapes, thick dark navy outlines (#1f2a44), soft cel shading with one highlight and one shadow tone, friendly mobile game look. Color palette: leaf green #4caf50, turquoise #2ec4b6, coral #ff6b5a, warm ochre #f4a259, cream #fff3d6. Transparent background, no text, no letters, no numbers, no logos, no frames, no drop shadows on the background.
Row 1: a hammer crossed over a rolled blueprint; two curved arrows forming a rotation circle; a coral wrecking ball smashing a small crate; an eyedropper pipette.
Row 2: a blue blueprint sheet showing a tiny factory floor plan with a green check mark; a single curved arrow pointing back to the left; an ochre gear inside a warning triangle; a round gauge dial with a needle in the green zone.
Row 3: a stack of three crates growing in size with an upward arrow; a gear with an upward arrow; a conveyor belt with speed lines and a box flying along; a fenced plot of land with four arrows pointing outward.
Row 4: a friendly manager in a suit wearing a hard hat and holding a clipboard; a tablet computer showing a tiny factory with a wireless signal symbol; a wooden backpack frame loaded with three logs; a cheerful worker in a green cap carrying a log on the shoulder.
```

**Einzelbild 1 – Tablet-Rahmen** (`assets/ui/hud/tablet_frame.png`, als NinePatch):

```
A single playful cartoon game UI frame: a rugged construction-site tablet seen straight from the front, landscape format, chunky rounded corners, thick dark navy outline (#1f2a44), warm ochre (#f4a259) rubber bumper with turquoise (#2ec4b6) corner protectors, one round button on the right edge, a completely empty flat cream (#fff3d6) screen filling most of the image. Soft cel shading, friendly mobile game look. Transparent background around the tablet, no text, no letters, no icons on the screen, no reflections, perfectly symmetrical so it can be stretched.
```

**Einzelbild 2 – Rasterboden des Planers** (`assets/ui/backgrounds/planner_ground.jpg`, kachelbar):

```
A seamless tileable top-down cartoon texture of flattened light beige dirt on a construction site, very subtle soft cel shading, a few tiny pebbles and faint tyre marks, low contrast so that icons placed on top stay readable, warm cream and ochre tones (#fff3d6, #f4a259 at low saturation), no grid lines, no objects, no text, square format, edges tile perfectly.
```

---

## 13. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Gesamtzeit „aktiv“ oder der Stufenabstand vor P5 rutscht aus dem Fenster | Teil 1 hat keine Grafik und nur diese Aufgabe; Stellschrauben in 9 |
| Das Werk fühlt sich als Strafe an („ohne Bauen nur 70 %“) | Musterwerk mit einem Klick; Anzeige immer als Zugewinn („Bretter +18 %“), nie als Abzug; Playtest-Frage in Teil 4 |
| Tragen nervt nach drei Minuten | Abholservice früh und billig; Aufnehmen und Abgabe ohne Taste; Playtest-Frage in Teil 2 |
| Der Planer bricht die Ego-Regel des Users | offene Frage 1; Ausweichlösung wäre Ghost-Bau in der Ego-Sicht auf derselben `FactoryPlanner`-Logik (eine Session mehr) |
| Späte Stufen sind langweilig (nur Losgröße kaufen) | gewollt: Der Spieler fliegt dann; Werksleiter automatisiert; der Umbau bei P6 und zwei Geländeausbauten setzen Akzente |
| Meilenstein wächst (fünf Sessions vor M6) | Teil 2 und die Teile 3/4 sind trennbar (Abschnitt 11) |

---

## 14. Offene Fragen an den User

1. **Bauen in der Draufsicht auf einem Tablet: in Ordnung, obwohl das Spiel sonst immer in der Ego-Sicht bleibt?** Das Werk selbst steht in der Welt und ist begehbar; nur das Planen wäre von oben. Die Alternative (Ghost-Vorschau aus der Ego-Sicht) ist fummeliger und kostet etwa eine Session mehr.
2. **Eigener fünfter Skill-Pfad „Fabrik“ oder Einbau in „Veredelung & Werk“?** Vorgeschlagen ist der Einbau, damit das Vier-Pfad-Bild bleibt.
3. **Darf das Werk Pflicht sein?** Vorgeschlagen: Ohne Werk bekommt man 70 % des Preises, mit Musterwerk (ein Klick) nahezu 100 %. Die Alternative wäre ein reiner Bonus obendrauf; dann müssten die Veredelungspreise gesenkt und das Spiel neu balanciert werden.


## 15. User-Entscheidung 3: Planieren, Fundamente, eigene Bauten, Siedlungen (2026-11-29, verbindlich)

1. **Boden planieren:** Gerodete Flächen lassen sich in der Ego-Sicht einebnen und säubern (Stümpfe roden, Steine weg, Gelände auf eine Höhe ziehen). Das Werkzeug ist ein Planierraupe/Bagger oder ein Bau-Modus; der Geländechunk speichert die geänderten Höhen (Deltas im Spielstand-JSON, nur bearbeitete Zellen).
2. **Fundamente/Plattformen:** Satisfactory-artige Fundamentplatten im Raster (z. B. 4 m), stapelbar, mit Rampen, Treppen, Geländern und Wänden. Maschinen und Förderbänder rasten auf Fundamenten ein. Das Werk soll damit sauber und schön aussehen.
3. **Eigene Gebäude:** modulare Haus-Teile (Wand, Fenster, Tür, Dach, Ecke) auf Fundamenten; rein kosmetisch oder mit kleinem Bonus (z. B. Crew-Unterkunft).
4. **Vorgebaute Siedlungen:** kleine Firmensiedlungen/Orte in der kompakten Welt (Satire: „Werkssiedlung“, Kantine, Verwaltung, Tankstelle). Händler und Aufträge sitzen dort.
5. **Einordnung:** Planieren und Fundamente gehören in den Meilenstein Holzwirtschaft (Teil Werk-Bau); Häuser und Siedlungen als eigener Teil danach. Modelle kommen per Blender-Prompt vom User (Konventionen wie bei V1–V5: Echtmaßstab, Front +Y, eine Paletten-Textur).

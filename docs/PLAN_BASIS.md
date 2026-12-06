# Plan „Basis & Welten“ (Meilenstein M6.2)

Stand: 2026-12-05 · Status: **Planung, noch nicht umgesetzt; offene Fragen am 2026-12-05 vom User entschieden (Abschnitt 7)** · Grundlage: User-Idee vom 2026-12-05 (verbindliche Antworten, Abschnitt 0.1) und die Ergänzung „Erst Handarbeit, dann Automatisierung“ (Abschnitt 0.2).
Bezug: `docs/PLAN.md` (Vision, 3.2 Koop-Regeln R1–R10, Abschnitt 5), `docs/HOLZWIRTSCHAFT.md` (Fabrik F3), `docs/FORTSCHRITT.md` (Charakter, Skilltree, Logistik), `docs/MULTIPLAYER.md`, `docs/PLAN_ERSTE_KETTE.md`, `docs/art/REF_PROMPTS_2026-12-04.md`.

Dieser Plan ersetzt Teile von M5.11 (Fundamente/Planieren in der Welt, Hafen, Werksbahn), M5.13 Punkt 5 (Siedlung) und M7 (Prestige und zweite Karte) und gilt vor ihnen. Die Übernahme in `docs/PLAN.md` (Abschnitt 5 und Änderungslog) erledigt Paket B0.

---

## 0. Ausgangslage und verbindliche Vorgaben

### 0.1 User-Entscheidungen 2026-12-05 (verbindlich)
1. Der Spieler hat eine **Basis** (geschlossener Innenraum). **Spielstart und jedes Laden beginnen in der Basis.** Dort: Gym, Werkzeugstand, alle Fabriken.
2. **Fabriken, Plattformen, Bänder, Splitter, Rampen nur noch in der Basis.** In der Welt bleiben: Fällen, Crew einstellen und zuweisen (HR-Tafel), Fahrzeuge, **Annahmestellen**.
3. **Holz-Transport:** Annahmestelle in der Welt → in der Basis fällt das Holz animiert aus einer **Röhre/einem Schacht** aufs Band.
4. **Übergang:** Kartentisch in der Basis (Welt wählen) → Spielfigur betritt einen **Teleporter** und wird gewarpt; die Animation kaschiert die Ladezeit. Getrennte Szenen (Leistung).
5. **Welt-Reset:** Geld, Basis/Fabrik, Werkzeuge und Fähigkeiten bleiben; **die Crew muss neu eingestellt und zugewiesen werden**; alle Bäume stehen wieder. **Plantagen, Setzlinge, Nachwachsen fallen komplett weg.**
6. **Basis-Ausbau:** Räume freischalten (neue Hallen hinter Türen, jeder Raum ein Bauraster); Optik in mehreren Stufen **Bruchbude → Hightech** (Start: verrostete Lagerhalle mit Planen und Neonröhren; Ende: Konzernlabor mit Glas und LED).
7. **Fabriken laufen allein**, keine Basis-Crew (gilt je Verarbeitungsschritt erst nach dessen Automatisierung, siehe 0.2).
8. **Spielstände: Neustart.** Keine Migration alter Stände, sauber ablehnen mit Hinweis. **Koop wird später angepasst.**
9. **Später, Architektur jetzt vorbereiten:** weitere Welten (Winter, echter Regenwald) mit mehr Geld pro Baum, freischaltbar; Hochleveln über bessere Wälder.
10. Ton-Regeln aus `CLAUDE.md` gelten unverändert.

### 0.2 Ergänzung des Users: Erst Handarbeit, dann Automatisierung (verbindlich)
Jeder Verarbeitungsschritt kommt **zuerst als Handarbeit** in der Basis (Stamm an die Säge tragen, Bretter per Interaktion schneiden, Ware selbst zum Verkauf bringen). Später schaltet man frei, **genau diesen Schritt voll zu automatisieren** (Maschine + Band) – der Aha-Moment „das läuft jetzt allein“. Dann kommt der nächste Schritt wieder zuerst von Hand. „Fabriken laufen allein“ gilt je Schritt erst nach seiner Automatisierung. Details: Abschnitt 2.

### 0.3 Was heute da ist (Bestand `integration/next`, 023798cd)
- **Eine Szene** `scenes/main.tscn` (`src/main.gd`, 881 Zeilen) mit `GameWorld` (`src/world/game_world.gd`): Wald-Streaming, Gelände, Siedlung (`Settlement`, begehbare Gebäude), Gym-Halle (`GymHall`), Händler (`TradeSite`, `StandModel`), Werk F3 in der Welt (`FactoryWorld`, `FactoryPartsView`, Bau-Modus `BuildMode`), Polter/Abholer (`PileView`, `HaulerView`), Plantage (`PlantationView`, `PlantControl`, `PlantStaffView`).
- **Kern:** `GameState` (SAVE_VERSION 9, ein großes Dictionary), Migrationen v0→v9 in `save_codec.gd` und `migration_b2/factory/ladder/v7/vehicles.gd`. Zwei Werks-Systeme: Altbestand F2 (`Factory`, `FactoryLayout`, `DefsFactory`, `FactoryFlow`, `FactoryCommands`, `FactoryVisual`, `interim_autobuild`) und F3 (`FactoryWorks` unter `maps.amazon.factory`, `FactoryMap` im weltweiten 2-m-Raster, `FactorySim` 10 Hz, `FactoryStack`, `FactoryLand`, `FactoryClearing`, `FactoryPads`, `FactoryHarbor`, `FactoryLogistics`).
- **Holz-Fluss heute:** Crews → Rückstand → Abholer (`HaulSim`, `LogPiles`) → `IntakeSink.offer()` an die Annahmen des Werks (Rest als Rohholz zum Händler); HR-Tafel (`HrBoard`, Befehl `hr_assign`) teilt Abholer-Köpfe Annahmen zu. **Diese Schnittstelle (`IntakeSink`) ist der natürliche Anschluss für die Röhre.**
- **Handbetrieb existiert schon ansatzweise:** Einlegen von Hand (E nimmt, F legt ein), Sägewerk mit Lampe „Handbetrieb“, Trage des Spielers (`FactoryCarry`, `HandLogs`).
- **Welt-Logik:** `Concession` (280.000 Weltbäume, Statistik-Faktor N, `offset` für die Plantage), `HandFelled` (Bitsets je Chunk), `FrontLog`, `ClearingPattern`; `world.rotations` = 1.
- **Tests:** 211 GUT-Dateien in `test/unit`, Checkpoints `data/checkpoints/p3|p5|p10.json`, Simulator `tools/balance_*.gd` (Profile normal/aktiv/ungeschickt/werkmuffel/…), Smoke-Tests `tools/smoke_*.gd`, Screenshot-Zustände `tools/screenshot_*.gd`.
- **Laufende Arbeit anderer Agenten:** Gym-Minigames, Grafik Wasser/Licht (`origin/grafik-wasser-licht`), Grafik Boden/Vegetation. Einfluss: Abschnitt 5.4.

---

## 1. Neuer Spielablauf und Progression

### 1.1 Ablauf in einem Satz je Phase
1. **Start (Basis, Stufe 1 „Bruchbude“):** Man wacht in einer verrosteten Lagerhalle auf. Werkzeugstand (Zahnstocher liegt bereit), Kartentisch mit einer einzigen Karte („Amazonas – Konzession 1“), Teleporter, ein toter Schacht in der Wand, eine wacklige Handsäge-Bank, eine Verkaufsklappe.
2. **Erster Ausflug (Welt):** Kartentisch → Teleporter-Warp → Ankunft am **Landepad** im Amazonas. Dort: HR-Tafel, die **Haupt-Annahmestelle** (fest, mit Röhren-Einlass) und der Wald. Fällen mit dem Zahnstocher, Stamm zur Annahmestelle tragen. Alternative von Anfang an: **Rohverkauf** an der Annahmestelle (wenig Geld, sofort).
3. **Zurück (Basis):** Teleporter → der Stamm poltert aus dem Schacht. Von Hand zur Säge tragen, sägen (Minigame), Bretter zur Verkaufsklappe bringen → deutlich mehr Geld als Rohverkauf. Das ist die Kernschleife der ersten Stunde.
4. **Ausbau:** Werkzeuge kaufen, Crews in der Welt einstellen (sie liefern über Abholer in die Röhre, während man in der Basis sägt), Gym, erster Automatisierungs-Knoten („Sägestraße“) → Säge und Band laufen allein. Nächster Schritt (Entrinden/Hacken …) wieder von Hand. Neue Räume, Optik-Stufen.
5. **Welt-Reset („Konzession erneuern“):** Wenn der Wald weit weg und dünn ist, am Kartentisch die nächste Konzession unterschreiben: alle Bäume wieder da, Crew-Verträge enden (neu einstellen), Annahmestellen werden zurückgebaut (Gutschrift), Geld/Basis/Werkzeuge/Skills/Fahrzeuge bleiben. Jede Konzession zählt mehr Statistik-Bäume (1.3).
6. **Finale Amazonas:** Der Zähler „390 Mrd. Bäume“ ist kumulativ über alle Amazonas-Konzessionen. Bei Erreichen: Kettenzug-Finale und Abspann wie heute.
7. **Später (nicht in M6.2):** Am Kartentisch erscheinen weitere Welten (Winter-Taiga, „echter“ Regenwald) mit höherem Preis je Baum, eigenem Zähler, freischaltbar über Geld + Voraussetzung. Hochleveln über bessere Wälder.

### 1.2 Was von der heutigen Progression bleibt, was neu gedacht wird

| Heute | Neu | Begründung |
|---|---|---|
| Ziel 390 Mrd. Bäume, Konzernstatistik-Faktor N (`Concession`) | **Bleibt**, aber kumulativ über Konzessionen; `Concession.offset` (heute Plantage) wird zum **Lauf-Offset** (Statistik-Bäume vor dieser Konzession) | Gleiche Mathematik, Plantagen-Offset war schon dieselbe Idee |
| Produzenten P1–P10 (Crews) mit Kaufzählern `bought`/`produced` | **Je Konzession neu einstellen**: `bought`/`produced` liegen im Welt-Lauf, Kostenkurve startet je Lauf neu; Freischaltung über Skill-Pfade bleibt dauerhaft | User: Crew muss neu eingestellt werden; Freischaltungen sind „Fähigkeiten“ |
| Werkzeug-Leiter Zahnstocher → Kettensäge, Fahrzeuge | **Bleibt dauerhaft** (Konzernbesitz); Werkzeugstand in der Basis statt Händler in der Welt | User: Tools bleiben |
| Skilltree sechs Pfade, Upgrades | **Bleibt dauerhaft.** Pfad „Forst“ (Pflanzen, Plantage, Gärtner, Raupe, Erntetrupp) **entfällt**; frei werdende Plätze für Basis-Knoten (Räume, Röhren-Durchsatz, Automatisierungen) | Plantage entfällt |
| Fabrik-Pfad mit Freischaltungen je Produktlinie (`factory3.unlocks`) | **Je Verarbeitungsschritt zwei Knoten: Hand-Station, dann Automatisierung** (Abschnitt 2) | User-Ergänzung 0.2 |
| Etagen/Fundamente/Planieren (u. a. Etagenbau-Freischaltung ≈ 1,25 M$), Werk auf gerodetem Land | **Räume** ersetzen Bauland; Planieren und Bauland-Rodung entfallen; Plattformen/Rampen/Stapeln bleiben **innerhalb der Raumhöhe**; „Etagen“ = Raum mit hoher Decke (Hochregalhalle) als Raum-Freischaltung | User: Plattformen nur in der Basis, jeder Raum ein Raster |
| Hafen, Werksbahn, Lkw-Routen zum Händler, Verladestation | **Entfallen in der Basis.** Verkauf über **Verkaufsklappe (Hand)** → **Versandschacht** (automatisch, „sell_point“ im Raum) | Basis ist ein Innenraum; Logistik nach draußen ist die Röhre |
| Händler-Bude (Rohholz) in der Welt | **Rohverkauf an der Annahmestelle** (Überlauf, Notfall, Spielanfang); Händler-Figur steht dort | Weniger Gebäude in der Welt, Überlauf-Logik gibt es schon (`IntakeSink`-Rest) |
| Shop (vier Reiter), Gym in der Siedlung | **In der Basis:** Werkzeugstand (Shop), Gym-Ecke | User |
| Siedlung mit begehbaren Gebäuden | **Kulisse ohne Funktion**, Innenräume raus, Wachturm bleibt begehbar (Entscheidung 7.1) | Leistung |
| Plantage, Setzlinge, Gärtner, Pflanz-Raupe, Erntetrupp, Stumpf-Verrottung, Rotationen | **Entfällt komplett.** Stümpfe bleiben bis zum Reset stehen | User |
| Werk offline still, Crews offline 2 h / 50 % | Bleibt. Neu: Crew-Holz läuft offline in den **Röhren-Puffer** (gedeckelt) und wird bei Rückkehr verarbeitet | 3.3 |
| Endlos nach dem Abspann (`Endless`) | Bleibt vorerst unverändert; mit „weiteren Welten“ später neu bewerten | Kein Muss für M6.2 |
| Quartalsbericht, Ticker, Wahrzeichen, Gegenwind | Bleiben; Gegenwind-Ereignisse mit Bezug aufs Werk (Baum auf Band, Stromausfall) wirken in der Basis, Proteste/Prüfer in der Welt | |

### 1.3 Grobe Struktur des Durchlaufs (Feintuning macht der User)
Leitprofil „normal“ bleibt ≈ 20 h bis 390 Mrd. (Fenster 15–28 h), „aktiv“ ≈ 10 h. Neue Strukturziele für den Simulator (Startwerte, nicht Endwerte):

| Abschnitt | Ziel „normal“ | Inhalt |
|---|---|---|
| Erstes Brett verkauft | ≤ 8 min | Zahnstocher → erster Stamm → Teleport → sägen → Klappe |
| Erste Automatisierung (Sägestraße) | 35–60 min | Aha-Moment 1 |
| Konzession 1 | 3–4 h | Hand-Phase, Crews P1–P3, 2–3 Automatisierungen, Raum 2 |
| Konzessionen 2–4 | je 2–3 h | jede schneller (Werkzeuge, Skills, Werk bleiben), neue Ketten |
| Konzessionen 5–8 | je 1–1,5 h | Spätketten, Hightech-Stufe, P8–P10 |
| Finale | bei 390 Mrd. | Kettenzug, Abspann |

- **Anzahl Konzessionen im Leitprofil: 6–9.** Statistik-Faktor je Konzession k: `N_k` wächst mit dem kumulativen Stand (heutige Formel `N = max(1, gefällt/A)` bleibt, nur mit Lauf-Offset) – spätere Läufe „zählen“ automatisch mehr.
- **Reset-Schwelle:** Konzession erneuern ab **≥ 50 % gerodet** möglich (Entscheidung 7.3; Wert in `balance.json`); unter der Schwelle ausgegraut mit Grund. Kein Bonus für 100 % außer dem Holz selbst (einfach, keine Prestige-Währung).
- **Neu einstellen ohne Klickorgie:** Die HR-Tafel bietet nach dem Reset „Besetzung wie letzte Konzession“ (ein Knopf, kauft der Reihe nach, solange Geld reicht; satirisch „Wiedereinstellungsprogramm zu neuen Konditionen“).
- **Werkmuffel** (automatisiert nie): muss weiter ≥ 3 × normal brauchen; Hand-Verarbeitung skaliert nur mit Charakter-Werten.
- **Spätere Welten:** eigener Zähler und eigene Zielzahl je Welt; Preis je Baum × 3–10 gegenüber Amazonas (Startwert), Freischaltung über Kartentisch-Knoten (Geld + Amazonas-Konzession k erreicht). Nicht in M6.2 umgesetzt, nur Datenstruktur und Kartentisch-Anzeige „gesperrt“.

---

## 2. Erst Handarbeit, dann Automatisierung

### 2.1 Prinzip
- Jeder Verarbeitungsschritt hat **zwei Freischaltungen** im Pfad „Fabrik“: (a) **Hand-Station** (billig, sofort nützlich, braucht den Spieler) und (b) **Automatisierung** (teuer, Maschine + Band, läuft allein).
- **Umrüsten statt Ersetzen:** Die Automatisierung rüstet die vorhandene Hand-Station **an Ort und Stelle** zur Maschine um (Motor, Gehäuse, Statuslampe springt grün) und schaltet die Bänder für diesen Schritt frei. Eine kurze Kamerafahrt/Animation (2–3 s, überspringbar) zeigt, wie die Maschine das erste Stück allein verarbeitet: der Aha-Moment.
- **Reihenfolge:** Hand-Station des nächsten Schritts wird erst nach der Automatisierung des vorigen kaufbar (Kette Stamm → Bretter → …). Ausnahme: Zweige (Rinde → Leim) dürfen parallel zum Hauptstrang freigeschaltet werden.
- **Hand bleibt nützlich:** Auch nach der Automatisierung darf der Spieler an jeder Maschine von Hand nachhelfen (Einlegen/Minigame gibt einen kurzen Schub, „Überstunden“). So hat die Basis immer etwas zu tun.
- **Bänder** werden mit der ersten Automatisierung (Sägestraße) freigeschaltet; davor wird alles getragen (vorhandenes `FactoryCarry`). Splitter, Merger, Rampen, Plattformen folgen mit den nächsten Automatisierungen.

### 2.2 Progressionsleiter je Schritt (Startwerte, Kosten relativ)
Kosten-Struktur je Schritt (Faustregel für das Balancing): **Hand-Station ≈ Erlös von 10–20 Hand-Produkten** dieses Schritts; **Automatisierung ≈ 30–45 min Hand-Erlös auf dieser Stufe** (Profil normal); Maschinen danach je Stück wie heute (`factory3.parts`, Kostenkurve). Die Hand-Station des nächsten Schritts kostet ≈ 10–20 % der vorigen Automatisierung, damit nach dem Aha-Moment sofort das nächste Ziel da ist.

| # | Schritt (Rezept heute) | Hand-Version (Station, Interaktion) | Automatisierung (Knoten, Maschine) | Grobe Kosten |
|---|---|---|---|---|
| 0 | Holz in die Basis | Stamm selbst zur Annahmestelle tragen; im Schacht-Raum fällt er auf den Boden | „Abholer“ (Crew-Logistik, existiert) + **Röhren-Durchsatz**-Knoten; Schacht wirft aufs Band | heutige Abholer-Kosten |
| 1 | Sägen (`saw`: Stamm → 2 Bretter) | **Sägebock**: Stamm auflegen, Zug-Minigame (Takt) | **Sägestraße**: Sägewerk + erste Bänder | Hand 50 $ · Auto ≈ 4–6 k$ |
| 2 | Verkaufen | Bretter zur **Verkaufsklappe** tragen (Klappe klingelt, Münzen) | **Versandschacht** (`sell_point` am Band) | Auto ≈ 8–12 k$ |
| 3 | Hacken (`chip`: Stamm → Hackschnitzel) | **Häckselkurbel**: Kurbel-Minigame (Kreisbewegung) | **Hacker** (`chipper`) | ≈ 0,8 k$ / 25 k$ |
| 4 | Entrinden (`debark`, Nebenprodukt Rinde) | **Ziehmesser-Bank**: Wisch-Minigame | **Entrinder** (`debarker`) | ≈ 3 k$ / 90 k$ |
| 5 | Leim (`glue`: Rinde → Leim) | **Leimtopf**: Rühren, Temperatur im grünen Feld | **Leimküche** (`glue_kitchen`) | ≈ 5 k$ / 150 k$ |
| 6 | Tischlern (`chair`, `table`, …) | **Werkbank**: Nagel-Timing (Kreis schließt sich) | **Tischlerei** (`carpentry`) | ≈ 15 k$ / 600 k$ |
| 7 | Lackieren (`lacquer_*`) | **Sprühkabine**: Fläche abdecken | **Lackierstraße** (`paint`) | ≈ 60 k$ / 2 M$ |
| 8 | Platten (`board`) | **Handpresse**: Hebel halten bis Marke | **Plattenpresse** (`board_press`) | ≈ 0,2 M$ / 6 M$ |
| 9 | Köhlern (`kiln*`) | **Erdmeiler**: Luftklappe regeln | **Köhlerei** (`charcoal_kiln`) | ≈ 0,5 M$ / 15 M$ |
| 10 | Papier und Pachtverträge (`paper`, `lease`) | **Schöpfsieb** + **Stempeltisch** (Stempel-Rhythmus) | **Zellstoff** (`pulp`), **Druckerei** (`print`) | ≈ 2 M$ / 60 M$ |
| 11 | CO₂-Zertifikate (`co2`) | **Stempeltisch** „geprüft“ – je schneller, desto weniger wird geprüft (Satire über Prüfprozesse) | Druckerei-Rezept | ≈ 10 M$ / 0,3 Mrd. $ |
| 12 | Briketts, Pellets, Biomasse, Pyrolyse, Schürfrechte, Artenpunkte, Futures | je ein kurzes Minigame (Presse, Ventil, Unterschrift, Telefon-Hotline) | vorhandene Maschinen | Kurve × ≈ 4 je Stufe |

- **Strom:** Hand-Stationen brauchen keinen Strom. Die erste Automatisierung bringt das **Heizwerk** (Holz verfeuern) mit; Kraftwerke bleiben wie in F3, nur im Raum.
- **Setzlinge (`nursery`, `seedling`) entfallen** (User: Setzlinge komplett weg). Das Rezept `species` (Artenpunkte) bekommt statt Setzlingen ein anderes Eingangsgut (Vorschlag: 1 Schürfrecht + 2 Pachtverträge = „Gutachten“), Werte prüft B6.

### 2.3 Wie sich die Hand-Interaktionen anfühlen
- **Kurz:** ein Arbeitsgang 1,5–4 s, ein Produkt pro Gang (bzw. die Rezeptmenge). Kein Menü: E an der Station, das Minigame liegt als kleines Overlay **neben** dem Fadenkreuz, die Welt bleibt sichtbar.
- **Befriedigend:** sichtbare Wirkung am Modell (Säge frisst sich durch, Späne, Brett fällt auf den Stapel), Ton im Takt, **Perfekt-Treffer** (+50 % Tempo für den nächsten Gang, Funken/Glanz), Serien-Zähler (3 perfekte in Folge = „Akkord-Bonus“).
- **Minigame-artig, gemeinsamer Baukasten mit dem Gym:** Die Gym-Minigames (laufende Arbeit, Abschnitt 5.4) liefern die Grundtypen: **Takt** (Klick im Rhythmus), **Halten** (Balken in Zone halten), **Hämmern** (schnell klicken), **Kreisen** (Maus kreisen), **Timing-Ring** (Klick, wenn sich der Ring schließt). Jede Hand-Station wählt einen Typ und Parameter aus `balance.json` (`base.hand_stations[].minigame`).
- **Charakter wirkt:** Kraft verkürzt Hämmern/Halten, Tempo verbreitert die Perfekt-Zone, Ausdauer bestimmt, wie viele Gänge ohne Erschöpfung gehen. Das Gym bekommt damit einen direkten Nutzen in der Basis.
- **Pflicht bis zur Automatisierung, danach Bonus:** Bis ein Schritt automatisiert ist, geht er nur über das Minigame; es gibt **keine** Einstellung „automatisch“ (Entscheidung 7.7). Nach der Automatisierung ist Hand ein Bonus („Überstunden“), kein Zwang. Darum müssen die Minigames fair und kurz bleiben (Perfekt-Zone nie unter 15 % der Leiste, Fehler kosten nur Tempo, nie Material).
- **Determinismus/Koop:** Das Minigame läuft im Client; an den Kern geht nur der Befehl `hand_work(player, part_id, grade)` mit `grade` ∈ {0 = normal, 1 = perfekt} und einer Mindestdauer, die der Kern prüft (kein Schnellfeuer-Betrug, R2).

### 2.4 Auswirkung auf Pakete und Aufwand
- Neuer Kern `HandStation`-Teile und Befehl `hand_work` (Paket **B5**, L).
- Minigame-Baukasten, Hand-Station-Ansichten und Umrüst-Animation (Paket **B10**, L).
- Fabrik-Pfad umbauen (je Schritt zwei Knoten), Aufgabenliste (`FactoryTasks`) neu als Leiter „Hand → Auto“ (in **B5**).
- Simulator: Hand-Rate je Schritt abhängig von Charakter und Anwesenheit in der Basis (Paket **B6**, ist dadurch XL).
- Assets: ca. 12 Hand-Stationen (einfache, kantige Modelle; Prompts in 6.10).
- **Mehraufwand gegenüber „Fabriken laufen allein von Anfang an“: ≈ +5 Sessions** (in den Summen in Abschnitt 4 enthalten).

---

## 3. Bestandsaufnahme: löschen, verschieben, umbauen, neu

Legende: **L** = löschen, **V** = verschieben (Szene/Ort), **U** = umbauen, **N** = neu.

### 3.1 Plantage, Setzlinge, Nachwachsen (L, Paket B1)
- Kern: `src/core/plantation.gd`, `plant_layout.gd`, `plantation_hud.gd`; Forst-Teile in `haul_sim.gd` (Plantagenernte, `apply_plant_world`), `progress_state.gd` (`plant_world`, `plantation`, `rot_hand`), `front_log.gd` (Verrottungs-Zeitleiste; Front-Zeitleiste prüfen, ob noch gebraucht), `concession.gd` (`offset` bleibt, wird Lauf-Offset), `defs_progress.gd` (`ForestryDef`), `shop_catalog.gd`/`shop_model.gd` (Setzlinge), Skill-Knoten Pfad „Forst“ in `skill_tree.gd`/`skill_tree_layout.gd`, `staff_*` (Aufgabe „Plantage pflegen“).
- Welt/UI: `src/world/plantation_view.gd`, `plant_control.gd`, `plant_staff_view.gd`, `forest_plants.gd` (prüfen: Jungbaum-Darstellung), Plantagen-Zeile im HUD.
- Daten: `balance.json` `forestry` (ganz), `world.rotations`, `world.regrow_keep_trees`, Shop-Artikel Setzling, Forst-Upgrades, Rezept `seedling` und Teil `nursery`; Achievements/Ticker zur Plantage; i18n ≈ 72 Keys (`PLANT*`, `SAPLING*`, `PLANTATION*`).
- Tests: `test_plantation*.gd` (5), `test_plant_layout.gd`, `test_shop_sapling.gd`, Plantagen-Teile in `test_haul_sim.gd`, `test_concession_goal.gd`; Simulator `tools/balance_forestry.gd`, Asserts zur Plantage in `balance_checks_b2.gd`; Benchmark `plantation_max`; Screenshot-Zustände Plantage.

### 3.2 Altbestand Werk F2 (L, Paket B1)
`src/core/factory.gd`, `factory_layout.gd`, `defs_factory.gd`, `factory_flow.gd`, `factory_commands.gd`, `factory_visual.gd`, `migration_factory.gd`, Block `factory` im Spielstand, `balance.json` `items`/`recipes`/`machines`/`power_plants`/`factory` (F2-Schema, **nicht** `factory3`), Schalter `interim_autobuild`, `tools/balance_factory.gd`, `test_factory.gd`, `test_defs_factory.gd`, `test_factory_flow.gd`, `test_factory_visual.gd`, `test_migration_factory.gd`. Vorher mit `grep` prüfen, welche F3-Stellen noch `Factory.enabled`/Auslastung lesen (u. a. `GameState.new_game`, `Simulation`), und auf F3 umstellen.

### 3.3 Werk F3 in der Welt (U/V, Pakete B4, B8)
- **Bleibt (Kern, unverändert oder klein angepasst):** `factory_map.gd` (Raster; Ursprung je Raum statt weltweit), `factory_net.gd`, `factory_nodes.gd`, `factory_segments.gd`, `factory_sim*.gd`, `factory_plan*.gd`, `factory_power*.gd`, `factory_stack.gd` (+ Deckenhöhe), `factory_stairs.gd`, `factory_blueprint.gd`, `factory_build*.gd`, `factory_carry.gd`, `factory_unlocks.gd`, `factory_tasks.gd` (U, Leiter Hand → Auto), `belt_router.gd`, `build_*.gd`, `recipe_*.gd`, `defs_factory3*.gd` (U: Teile `hand_*`, `chute`, `world_intake`; ohne Hafen/Bahn/Lkw).
- **Entfällt:** `factory_land.gd` (Bauland aus Gelände), `factory_clearing.gd` (geräumte Flächen), `factory_pads.gd`, `factory_pad_cmds.gd`, `factory_pad_mesh.gd` (Planieren), `factory_harbor.gd`, Lkw/Zug-Teile von `factory_logistics.gd` (Märkte bleiben als Preisquelle), `build_preview_ground.gd`, `src/world/factory_pad_view.gd`, `logistics_view.gd`, `logistics_models.gd`, `factory_vehicles_view.gd`, `benchmark_logistics.gd`; Teile `truck_station`, `fuel_bunker` (prüfen), Unlocks `trucks`, `rail`, `harbor`; Screenshot-Zustände Hafen/Logistik/Planieren.
- **Verschoben in die Basis-Szene:** `factory_world.gd`, `factory_view.gd`, `factory_parts_view.gd`, `factory_items_view.gd`, `factory_anim_view.gd`, `factory_fx_view.gd`, `factory_mm.gd`, `factory_meshes.gd`, `factory_geo.gd`, `factory_link.gd`, `factory_stairs_mesh.gd`, `machine_extras_view.gd`, `power_rings_view.gd`, `build_mode.gd`, `build_ghost_view.gd` (Boden = Raumboden statt Gelände, Höhe ≤ Decke), UI `build_*.gd`, `works_card.gd`, `factory_task_list.gd`, `recipe_book_window.gd`.
- **Spielstand:** `maps.amazon.factory` → `base.factory` (ein Werk für alle Welten).

### 3.4 Siedlung, Gym, Händler, Shop in der Welt (V/U, Pakete B9, B11)
- `src/world/gym_hall.gd`, `gym_control.gd`, `gym_figure.gd`, `src/core/gym_layout.gd` (Koordinaten relativ zum Basis-Raum statt Siedlung) → Basis.
- `shop_access.gd` (Ort = Werkzeugstand in der Basis), `shop_window.gd`, `shop_overlay.gd`, `shop_preview.gd`, `shop_art.gd` → Basis; mobiler Verkaufsstand (`progress.stand_cm`, `StandModel`) entfällt.
- `trade_site.gd`, `sale_handover*.gd`, `hand_logs.gd` (Händler-Teil) → **Rohverkauf an der Annahmestelle** in der Welt.
- `settlement.gd`, `base_buildings.gd`, `interior_layout.gd`, `building_mesh.gd`, Interior-Manifest → **Siedlung als Kulisse** (Entscheidung 7.1): Innenräume, Interior-Manifest und Türen-Logik entfernen, Gebäude als geschlossene Hüllen; Wachturm bleibt begehbar.
- `fast_travel_menu.gd` (Dienstreise T: Basislager/Feldbüro) → bleibt in der Welt, Ziel „Basislager“ heißt „Landepad“.
- `site_keepout.gd` → neue Sperrflächen (Landepad, Annahmestellen).

### 3.5 Holz-Fluss (U/N, Paket B3)
- `haul_sim.gd` (U): Lieferung an **Welt-Annahmestellen**; Überlauf = Rohverkauf. `intake_sink.gd` bleibt die Schnittstelle; neue Implementierung `TubeSink` (N) statt `FactoryWorks`.
- `log_piles.gd`, `hr_board.gd`, `hr_commands.gd`, `haul_traffic.gd`, `haul_mods.gd`: bleiben, aber im **Welt-Lauf** (je Konzession neu); HR-Ziele „Annahme Nr. n“ zeigen auf Welt-Annahmestellen.
- `src/world/hauler_view.gd`, `pile_view.gd`, `hauler_*` bleiben in der Welt.
- Neu: `src/core/tube.gd` (Röhren-Puffer und Durchsatz), `src/core/world_intakes.gd` (Annahmestellen eines Welt-Laufs), Teil `chute` in `factory3.parts` (Quelle im Werk).

### 3.6 Simulator, Checkpoints, Benchmarks (U, Paket B6)
- `tools/balance_profiles.gd`, `balance_runner.gd`, `balance_sim.gd`: neue Entscheidungen „wohin gehen“ (Basis/Welt), Hand-Arbeit, Reset-Strategie; Profile normal/aktiv/ungeschickt/werkmuffel/nur Charakter/nur Automatik neu geeicht.
- `balance_checks*.gd`: neue Asserts (1.3, B6), Plantagen-/Hafen-/Bahn-Asserts raus; `balance_factory3.gd`, `balance_intake.gd`, `balance_logistics.gd` (Lkw/Hafen raus), `balance_hand.gd` (Hand-Stationen).
- `tools/make_checkpoints.gd` + `data/checkpoints/`: alte p3/p5/p10 löschen; neu `k1_start`, `k1_saege_auto`, `k3_start`, `k6_spaet` (Namen vorläufig), Prüfung wie R4-03 (Kennzahlen mit Toleranz).
- `ego_benchmark.gd`, `benchmark_run.gd`: Szenarien `foot_start` (Welt), neu `base_s1_empty`, `base_s3_full` (volles Werk, Hightech-Stufe), `factory_max` wandert in die Basis.
- `playthrough_bot.gd`, `smoke_full_run.gd`: Bot mit Teleport, Hand-Arbeit, Reset.

### 3.7 Screenshot-Zustände (U, je Paket)
Entfallen: Plantage, Hafen, Logistik, Planieren, Werk in der Welt (`werk_*` außen), Gym/Shop in der Siedlung, Händler-Bude. Neu: `basis_s1_totale`, `basis_s2_totale`, `basis_s3_totale`, `basis_tuer_zu`, `basis_tuer_offen`, `basis_schacht_fall`, `basis_kartentisch`, `basis_werkzeugstand`, `basis_gym`, `basis_hand_saegen`, `basis_umruesten`, `teleport_warp_mitte`, `welt_landepad`, `welt_annahme`, `welt_rohverkauf`, `reset_dialog`. Pflicht: DE 1280×720, Stichprobe EN.

### 3.8 Tests (U)
- Löschen: alle Migrations-Tests (`test_migration_*.gd`, Migrationsfälle in `test_save_codec.gd`), Plantage, F2, Hafen/Planieren (`test_factory_logistics.gd` teilweise).
- Anpassen: `test_save_codec.gd` (v10, Ablehnung < 10), `test_save_slots.gd` (veraltete Plätze), `test_checkpoints.gd`, `test_haul_sim.gd`, `test_factory_session.gd`, `test_factory_tasks.gd`, `test_gym.gd`, `test_shop_access.gd`, `test_concession*.gd`.
- Neu: `test_world_run.gd`, `test_world_reset.gd`, `test_tube.gd`, `test_world_intakes.gd`, `test_base_rooms.gd`, `test_hand_station.gd`, `test_travel.gd`, `test_world_defs.gd`, Quelltext-Test „Basis-Szene lädt keinen Wald, Welt-Szene lädt kein Werk“.

### 3.9 i18n (U, alle Pakete)
`data/i18n/strings.csv` (1.830 Zeilen): Plantagen-, Hafen-, Bahn-, Planier-Keys entfernen; neue Präfixe `BASE_*`, `ROOM_*`, `TUBE_*`, `TRAVEL_*`, `WORLD_*`, `RESET_*`, `HAND_*`, `INTAKE_WORLD_*`. Gags pro Sprache neu (z. B. Reset: DE „Konzession verlängert. Der Wald wurde zu neuen Konditionen wiederhergestellt.“ – nüchtern, Konzernlogik).

### 3.10 Spielstand v10 (N, Paket B0/B2)
- **`SAVE_VERSION = 10`**, `save_codec.migrate()` und alle `migration_*.gd` werden **gelöscht**. `decode()` lehnt `version < 10` mit neuem `Problem.TOO_OLD` ab; Titelbild/Spielstand-Plätze zeigen „Spielstand aus einer älteren Version – mit diesem Update nicht mehr ladbar. Bitte neues Spiel starten.“ (Datei bleibt unangetastet, kein Löschen).
- **Aufteilung (Töpfe nach R4):**

```
{
  "version": 10,
  "company": {            # bleibt über Resets und Welten
    "capital", "total_earned", "play_time_s", "clicks", "tool_level", "upgrades",
    "landmark_times", "report", "finale", "counters", "progress"(Titel, owned, markers, ...),
    "fleet_owned", "sky", "incidents", "rng"
  },
  "players": { "<id>": { ...PlayerState, "loc": "base" | "world:amazon",
                         "base_pos": [x,y,z,yaw], "world_pos": {"amazon": [...]} } },
  "base": {               # Basis: ein Werk, Räume, Ausbaustufe, Röhre
    "stage": 1, "rooms": ["hall_a", ...], "factory": {FactoryWorks-Block},
    "tube": {"buffer": [...Lose], "rate_level": n}, "hand": {...Fortschritt je Station}
  },
  "worlds": {             # je Welt-Definition ein Eintrag, nur freigeschaltete
    "amazon": {
      "run": 3,                      # Konzessionsnummer
      "run_base_felled": 1.2e9,      # Statistik-Bäume vor diesem Lauf (Lauf-Offset)
      "felled": 4.6e9,               # kumulativ für den Zähler dieser Welt
      "seed": 20261128,
      "bought": {...}, "produced": {...},   # Crews dieses Laufs
      "hand_felled": {...}, "front_log": [...], "piles": {...}, "hr": {...},
      "intakes": [{"id", "x", "z", "level"}], "vehicles": [...], "inspector_at": {...}
    }
  },
  "sim": {"tick", "event_seq", "rng_seed", "rng_state", "next_vehicle"},
  "active_world": "amazon"
}
```
- Fahrzeug-Instanzen: Besitz im `company`, Standort je Welt im Welt-Block (nach Reset am Landepad).
- `GameState` wird dafür in `CompanyState`, `BaseState`, `WorldRun` zerlegt (eigene Dateien, je ≤ 600 Zeilen), `GameState` hält nur noch die Blöcke und `to_dict/from_dict/digest`. Ein Serialisierer bleibt (R10).

---

## 4. Architektur

### 4.1 Szenen
```
scenes/app.tscn  (App: Titel, Hauptmenü)
  └─ scenes/main.tscn  (GameRoot, src/main.gd umgebaut)
       ├─ UI-Schicht (HUD, Menüs, Dialoge – bleiben über den Wechsel bestehen)
       ├─ SceneHost (N, src/world/scene_host.gd): genau ein Kind
       │    ├─ scenes/base.tscn   (BaseWorld, N: Innenraum, Werk, Stationen)
       │    └─ scenes/world.tscn  (GameWorld ohne Werk/Siedlungsfunktion/Plantage)
       └─ TravelFx (N, src/ui/travel_fx.gd): Teleporter-Overlay
```
- **Wechsel:** `SceneHost.go(dest)` startet `ResourceLoader.load_threaded_request` sofort beim Betreten des Teleporters, spielt parallel die Warp-Animation (**Mindestdauer 2,2 s**, Ziel ≤ 4 s), instanziert die Zielszene verdeckt, wartet 2–3 Bilder (Shader-Kompilierung, Streaming der ersten Chunks im `WorkerThreadPool`), blendet auf. Die alte Szene wird erst danach freigegeben (`queue_free`).
- **Leistung:** Basis rendert keinen Wald, kein Gelände, keinen Himmel außer durch Fenster (Panorama-Textur); Welt rendert kein Werk. Erwartung: Welt-Draw-Calls zu Fuß sinken um die Werk- und Siedlungs-Anteile (Messung in B7, Budget ≤ 400 aus M5.12 Punkt 4).
- **Shader-Vorwärmen:** Beim ersten Start beide Szenen einmal unsichtbar instanzieren (hinter dem Titel), damit der erste Warp nicht ruckelt; Godot-Pipeline-Cache nutzen.

### 4.2 Zustand im Kern: Welt läuft im Hintergrund weiter (Empfehlung)
**Empfehlung: Der Kern simuliert immer alles – Firma, Basis-Werk und alle Welt-Läufe – im 10-Hz-Takt, unabhängig von der angezeigten Szene. Die Szene ist nur eine Ansicht.**
Begründung:
1. **Determinismus und Koop (R1, R8):** Der Host simuliert einen Zustand, egal wo die Spieler stehen; zwei Spieler an zwei Orten sind ohne Sonderfälle möglich.
2. **Kein Aufhol-Code:** Kein „Was ist passiert, während du weg warst?“ zwischen Szenen; Crew-Fällung und Abholer sind schon heute analytisch (`Concession`, `LogPiles`, `HaulSim`) und kosten fast nichts; das Werk (`FactorySim`) ist mit ≤ 2,5 ms/Takt gemessen (W7).
3. **Spielgefühl:** Genau das will die Idee: Während man in der Basis sägt, fällen die Crews draußen und das Holz poltert aus der Röhre.
4. **Szenen bauen aus dem Zustand auf:** Wald = Funktion von `felled` + Bitsets; Crews/Abholer/Polter sind reine Darstellung aus dem Kernzustand (wie heute nach dem Laden).
- **Offline** bleibt wie heute (Crews 2 h / 50 %, analytisch, ohne Käufe); neu: die Offline-Lieferung landet im **Röhren-Puffer** (gedeckelt, z. B. 4 × Losgröße × Durchsatz-Stufe), das Werk steht offline still, beim Laden startet man in der Basis und sieht den Schacht „ausspucken“. Dialog „Während du weg warst“ nennt „x Stämme im Schacht“.
- **Mehrere Welten später:** Es läuft immer nur **eine aktive Konzession je Welt**; alle freigeschalteten Welten werden simuliert (analytisch billig). Crews arbeiten nur in Welten, in denen welche eingestellt sind.

### 4.3 Holz-Fluss Annahmestelle → Röhre (Kern)
```
Crew fällt (Concession, analytisch) → Rückstand → Abholer (LogPiles/HaulSim, HR-Tafel)
  → WorldIntakes.offer(stems, value)        # Welt-Annahmestellen, je Stufe Kapazität
      ├─ angenommen → Tube.push(lot)         # Lose à lot_stems (12), Wert je Los
      └─ Rest/Überlauf → Rohverkauf (Preis × raw_factor, wie heute „zum Händler“)
Tube (Basis): Puffer (Kapazität), Durchsatz (Lose/min, Knoten „Röhren-Durchsatz I–V“)
  → Teil `chute` im FactorySim: Quelle, legt Stämme mit Takt aufs Band bzw. auf den Boden
     (vor der Sägestraße: Stapel neben dem Schacht, Spieler nimmt mit E)
Spieler trägt Stamm (HandLogs) → Annahmestelle in der Welt → sofort Tube.push
```
- Alles im Takt, deterministisch, im Spielstand (`base.tube`). Ereignis `tube_drop` (R9) treibt die Fall-Animation im Schacht (Darstellung zieht Stämme aus einer kleinen Warteschlange; bei hohem Durchsatz bündelt sie optisch wie `CrewFellQueue`).
- **Mehrere Schächte** (später, Knoten): weitere `chute`-Teile in anderen Räumen; `Tube` verteilt gleichmäßig.
- **HR-Tafel:** Ziele „Annahme Nr. n“ (Welt), „Rohverkauf“, „Bereitschaft“. Die Röhre selbst ist kein Ziel.

### 4.4 Raum-System mit Bauraster
- **Daten** (`balance.json` `base`):
  - `rooms[]`: `id`, `name_key`, `rect` (Felder in Basis-Koordinaten, 2-m-Raster wie `FactoryMap`), `height_m` (Decke), `doors[]` (Feld + Richtung, verbinden Räume; Bänder dürfen durch Türfelder), `unlock` (Preis, Voraussetzung: Knoten oder vorige Räume), `fixed[]` (feste Teile: Schacht, Teleporter, Kartentisch, Werkzeugstand, Gym-Geräte).
  - `stages[]`: Ausbaustufen der Optik (`id`, Preis, Voraussetzung, `look`-Schlüssel für die Darstellung), mindestens 4: `s1_ruin` (Rost, Planen, Neonröhren), `s2_workshop` (geflickt, Gitterroste, Industrielampen), `s3_plant` (saubere Fabrikhalle, Sicherheitsmarkierung), `s4_lab` (Konzernlabor, Glas, LED). Optik je Raum gekoppelt an die Basis-Stufe; ein neu freigeschalteter Raum kommt in der aktuellen Stufe.
  - Startwerte: 1 Start-Raum (Halle A, 24 × 16 Felder, Decke 8 m) + 5 Räume (Halle B, Kraftwerksraum, Hochregalhalle mit 20 m Decke statt „Etagenbau“, Labor, Großhalle) – genug Platz für das heutige `max_entities`.
- **Kern:** `src/core/base_rooms.gd` (N): `buildable(cell, level) -> bool` (Feld in freigeschaltetem Raum, nicht auf festen Teilen, Höhe ≤ Decke), `room_at(cell)`, `door_cells()`; Befehle `room_unlock`, `base_stage_up`. `FactoryBuild` fragt künftig eine Schnittstelle `BuildArea` statt `FactoryLand` (Übergangs-Implementierung `WorldBuildArea` bis B8, dann gelöscht).
- **Darstellung:** `src/world/base_world.gd` (N) baut Räume aus einem Modul-Kit (Wand-, Boden-, Decken-, Tür-, Fenstermodule je Stufe) als MultiMesh; verschlossene Räume zeigen eine zugesperrte Tür mit Preisschild-Symbol (kein Text im Modell; Preis als UI-Karte beim Anschauen). Freischalten: Tür fährt auf, Licht im neuen Raum flackert an (Neonröhren in Stufe 1, LED-Welle in Stufe 4).

### 4.5 Welt-Definitionen datengetrieben
- `balance.json` `worlds[]` (N): `id`, `name_key`, `scene` (`world.tscn` mit Parametern), `terrain` (Asset-Ordner, z. B. `assets/terrain/map1/`), `seed`, `concession_trees`, `tree_classes` (Mischung), `price_mult`, `target_trees` (Zähler-Ziel der Welt), `stat_A` (Statistik-Parameter), `look` (Himmel/Palette/Nebel-Schlüssel, `defs_sky`), `unlock` (Preis + Voraussetzung), `reset_min_share` (0,12, siehe 7.3).
- Amazonas = einziger Eintrag in M6.2 (heutige Werte aus `world`, `target_trees`, `tree_classes`). Winter und Regenwald als **gesperrte Einträge ohne Szene** (nur Kartentisch-Anzeige „demnächst“, Entscheidung 7.6) – in M6.2 umgesetzt (B9).
- Code liest Welt-Parameter nur über `WorldDef` (`src/core/defs_worlds.gd`, N); `Terrain`/`TerrainMap` bekommen den Asset-Pfad aus der Def statt aus einer Konstante. Damit ist eine zweite Welt später „nur“ Daten + Gelände + Look + Assets.

### 4.6 Teleporter-Übergang
- **Kern:** Befehl `travel(player, dest)`; prüft: in der Basis steht der Spieler im Teleporter-Feld; aus der Welt geht es **von überall** (Entscheidung 7.8), aber nicht während eines Sprungs/Falls und nicht in einem fahrenden Fahrzeug (beim Warp aus einem stehenden Fahrzeug parkt es an Ort und Stelle). Stämme reisen nie mit dem Spieler, sondern nur durch die Röhre: Trägt er beim Warp Stämme, bucht der Kern sie als Lieferung an die Haupt-Annahme (gehen in die Röhre). Setzt `player.loc`, Ereignis `travelled`.
- **Ablauf in der Basis:** Kartentisch (E) → Karte mit Welten → Auswahl → Teleporter-Tor fährt hoch, Bodenring leuchtet → Spieler läuft hinein (oder Auto-Lauf 1 s) → **Warp:** Ego-Kamera, Licht-Tunnel (Shader: radiale Streifen, Chromatik, FOV-Ruck 75° → 110°), Ton anschwellend, weißer Blitz → Ankunft: Landepad-Ring in der Welt, Dampf, Figur materialisiert (in Ego: Bild baut sich aus Scanlinien auf).
- **Zurück:** von Anfang an per Taste von überall (Vorschlag **H** „Heimkehr“, 1 s halten gegen Versehen) → gleicher Warp rückwärts. Kein Landepad-Zwang, kein Knoten „Rückruf-Sender“. Der Weg **in** die Welt endet immer am Landepad; der frei gewordene Knoten-Platz geht an „Ankunft am Feldbüro“ (Warp-Ziel wählbar: Landepad oder Feldbüro an der Front).
- **Satire leise:** Ticker beim ersten Warp: „Pendelzeit ist Arbeitszeit. Deshalb haben wir sie abgeschafft.“ (Beispiel; Texte in B15).

### 4.7 Welt-Reset (Kern)
Befehl `world_reset(world_id)` nur in der Basis am Kartentisch, nur wenn `share ≥ reset_min_share`, nur wenn kein Spieler in dieser Welt ist (Koop: alle in der Basis). Wirkung: `run += 1`, `run_base_felled = felled`, Crews (`bought`, `produced`), Polter, HR-Zuteilungen, Hand-Bitsets, Front-Zeitleiste, Welt-Annahmestellen werden zurückgebaut mit **100 % Gutschrift** (Entscheidung 7.2; die feste Haupt-Annahme am Landepad bleibt); Fahrzeuge **bleiben im Besitz** und stehen wieder am Landepad; Ereignis `world_reset`. Firma, Basis, Werk, Röhren-Puffer, Werkzeuge, Skills bleiben. Danach Dialog „Neue Konzession“ mit Kennzahlen und dem Knopf „Besetzung wie letzte Konzession“.

### 4.8 Koop: was bricht, wie wir es vorübergehend behandeln
- **Bricht:** (1) Spieler an zwei Orten – Clients müssen zwei Szenen kennen; (2) Reset während jemand in der Welt ist; (3) Spielstart „immer in der Basis“ beim Beitreten; (4) Werk ist jetzt Basis-weit, Bau-Rechte in Räumen; (5) Teleport-Synchronisation; (6) `MULTIPLAYER.md` 4.3 (Bäume/Welt-Deltas) hängt jetzt am Welt-Lauf.
- **Vorübergehend:** Koop bleibt ausgeblendet („Spiel beitreten“ ist es schon). Die Regeln R1–R10 gelten weiter und werden durch die neue Struktur **erfüllt**: `loc` je Spieler, alle Aktionen als Befehle (`travel`, `world_reset`, `room_unlock`, `base_stage_up`, `hand_work`, `intake_place`), Host simuliert alles (4.2). Der vorhandene Zwei-Spieler-Test wird um „ein Spieler Basis, einer Welt“ erweitert (gleicher Digest). `docs/MULTIPLAYER.md` bekommt in B15 einen Abschnitt „Basis & Welten“ mit diesen Punkten; der eigentliche Umbau bleibt M6.5.

---

## 5. Pakete, Aufwand, Reihenfolge

Aufwand: **S** ≈ ½ Session, **M** ≈ 1, **L** ≈ 2, **XL** ≈ 3 Agenten-Sessions (Sonnet, eine Session = ein Branch + PR in `integration/next`). Jedes Paket hält `scripts/verify.sh` grün (Standardlauf), passt die Tests an, die es bricht, und rendert seine eigenen Screenshot-Zustände (`SHOTS=...`).

### 5.1 Pakete

**B0 – Neustart-Format und Planübernahme (S)**
SAVE_VERSION 10, `Problem.TOO_OLD`, Hinweis im Titel/Spielstand-Plätzen, `migrate()` und `migration_*.gd` samt Tests löschen; `docs/PLAN.md`: Abschnitt 5 um M6.2 ergänzen, M5.11 Rest/M5.13 Punkt 5/M7 als „ersetzt durch M6.2“ markieren, Änderungslog.
Abnahme: alter v9-Stand wird mit Hinweis abgelehnt (Test), neues Spiel läuft, verify grün.

**B1 – Altlasten entfernen: Plantage, Setzlinge, Verrotten, F2-Werk (L)**
3.1 und 3.2 vollständig; Simulator-Asserts ohne Plantage neu geeicht (grob, Feineichung in B6); Checkpoints neu erzeugt.
Abnahme: `grep -ri "plant\|sapling\|FactoryLayout"` in `src/` leer (bis auf bewusste Ausnahmen, dokumentiert), verify grün, Smoke-Test bis Spielende.

**B2 – Kern: Firma / Basis / Welt-Lauf, Ort je Spieler, Welt-Definitionen (XL)**
`CompanyState`, `BaseState`, `WorldRun`, `defs_worlds.gd`, `PlayerState.loc`, Befehl `travel` (ohne Szene), Lauf-Offset in `Concession`, Simulation tickt Basis + alle Welt-Läufe; Spielstand v10 wie 3.10; Digest-/Rundlauf-Tests.
Abnahme: Rundlauf Speichern/Laden = gleicher Digest; zwei Spieler an zwei Orten deterministisch; Simulator läuft unverändert durch (Werte ± Toleranz).

**B3 – Holz-Fluss: Welt-Annahmestellen, Röhre, Schacht-Quelle (M)** — **erledigt 2026-12-05 (Branch `basis-b3`, Abweichungen im Änderungslog PLAN.md)**
`world_intakes.gd`, `tube.gd`, `TubeSink`, Teil `chute` in `factory3` und `FactorySim`, Rohverkauf-Überlauf, HR-Ziele, Offline in den Puffer, Ereignis `tube_drop`.
Abnahme: Test „Crew-Holz kommt als Lose am Schacht an“, Überlauf-Preis, Offline-Deckel; W6 (Item-Sim gegen Planungsrechner ± 3 %) weiter grün.

**B4 – Kern: Räume, Bauraster, Ausbaustufen (L)** – **erledigt 2026-12-05** (Branch `basis-b4`; Abweichungen im Änderungslog `docs/PLAN.md`, u. a. `enforce_rooms` bis B8, Hafen/Bahn/Lkw/Planieren erst mit B8)
`base_rooms.gd`, `BuildArea`-Schnittstelle (+ Übergangs-`WorldBuildArea`), Deckenhöhe in `FactoryStack`, Türfelder für Bänder, Befehle `room_unlock`, `base_stage_up`; `base` in `balance.json` mit Validator; Hafen/Bahn/Lkw/Planieren aus F3 entfernen (3.3).
Abnahme: Bau außerhalb freigeschalteter Räume abgelehnt, Band durch Tür erlaubt, Wand nicht; Stapeln bis Decke; verify grün.

**B5 – Kern: Hand-Stationen, `hand_work`, Leiter Hand → Auto (L)** – **erledigt 2026-12-05** (Branch `basis-b5` ab `basis-b3` + `basis-b4` + `basis-b2-fix`; Abweichungen im Änderungslog `docs/PLAN.md`: Stationen als Sidecar in `base.hand`, Klappe nach Kauf des Sägebocks, Pfad-Knoten und Überstunden offen)
Teile `hand_*` (Rezept, Dauer, Minigame-Typ), Befehl `hand_work` mit Mindestdauer-Prüfung, Umrüsten (`station_upgrade`: Hand-Station → Maschine an Ort und Stelle), Fabrik-Pfad mit zwei Knoten je Schritt (2.2), `FactoryTasks` als Leiter, Charakter-Einfluss.
Abnahme: Kette Stamm → Bretter → Klappe komplett von Hand im Test; Umrüsten erhält Position und Inhalt; kein Schnellfeuer (Test).

**B6 – Simulator und Balancing-Struktur (XL) – ERLEDIGT 2026-12-06 (Branch `basis-b6`, Details im Änderungslog `docs/PLAN.md`)**
Orts-Modell (Zeitanteile Basis/Welt je Profil, Warp-Kosten in Sekunden), Hand-Rate je Schritt, Reset-Strategie (ab Schwelle, wenn Front-Entfernung/Rate < x), „Besetzung wie zuletzt“; neue Asserts (erstes Brett ≤ 8 min, erste Automatisierung 35–60 min, 6–9 Konzessionen, keine Lücke > 3 min ohne Kauf/Aufgabe im Profil aktiv, werkmuffel ≥ 3 × normal); Checkpoints neu; `docs/BALANCING.md`.
Abnahme: alle Profile in ihren Fenstern **als Struktur** (Feintuning User), Bericht mit Kurven.

**B7 – Szenen-Architektur und Teleport-Grundgerüst (L) – ERLEDIGT 2026-12-05 (Branch `basis-b7`, Details im Änderungslog `docs/PLAN.md`)**
`GameRoot`, `SceneHost`, `scenes/base.tscn` als Graubox-Raum mit Teleporter-Feld, `scenes/world.tscn` (GameWorld ohne Werk/Plantage/Gym/Shop; Werk-Ansicht vorübergehend noch in der Welt via `WorldBuildArea`, falls B8 nicht fertig), Ladeablauf mit Platzhalter-Überblendung, Start immer in der Basis, HUD nach Ort (Kontext-Hinweise, Kompass nur Welt).
Abnahme: Smoke-Test Start → Basis → Warp → Welt → fällen → Warp zurück, ohne Fehler; Messung Draw-Calls Welt zu Fuß vorher/nachher; Wechsel ≤ 4 s unter Xvfb.

**B8 – Basis-Szene: Räume, Werk, Bau-Modus innen, Schacht (L) – ERLEDIGT 2026-12-05 (Branch `basis-b8`, Details und Abweichungen im Änderungslog `docs/PLAN.md`)**
`base_world.gd` mit Modul-Kit Stufe 1 (Platzhalter bis Assets), Werk-Ansichten aus der Welt in die Basis verschoben (3.3), Bau-Modus auf Raumboden mit Decke, Türen auf/zu, Schacht mit Fall-Animation; `WorldBuildArea` und Werk-Ansicht in der Welt löschen.
Abnahme: Screenshots `basis_s1_totale`, `basis_tuer_*`, `basis_schacht_fall`; Smoke-Build baut Sägestraße in Halle A und Band durch Tür nach Halle B; Benchmark `base_s3_full` ≤ 3 Mio. Dreiecke inkl. Schatten, ≤ 400 Draw-Calls.

**B9 – Basis-Stationen: Kartentisch, Werkzeugstand, Gym, Teleporter-Station (M)** – **erledigt** (Branch `basis-b9`, Änderungslog 2026-12-05)
Kartentisch-Fenster (Welten, Konzession, Reset-Knopf mit Schwelle), Werkzeugstand (Shop-Fenster an neuem Ort), Gym-Ecke (Geräte + Gym-Minigames aus der laufenden Arbeit), Teleporter-Modell mit Tor/Ring.
Abnahme: Smoke-Test kauft Werkzeug, trainiert, wählt Welt; Screenshots `basis_kartentisch`, `basis_werkzeugstand`, `basis_gym`.

**B10 – Hand-Interaktionen: Minigame-Baukasten, Stationen, Umrüst-Moment (L)** – **erledigt** (Branch `basis-b10`, Änderungslog 2026-12-06)
Gemeinsamer Baukasten mit den Gym-Minigames (`src/core/minigame.gd` Logik, `src/ui/minigame_overlay.gd`), Ansichten der ≈ 12 Hand-Stationen (Platzhalter bis Assets), Perfekt-Treffer, Akkord-Bonus, Ton, Umrüst-Animation mit Kamerafahrt (keine Auto-Einstellung, Entscheidung 7.7).
Abnahme: Screenshots `basis_hand_saegen`, `basis_umruesten`; Test der Minigame-Logik (Zonen, Takt) headless; Playtest-Frage „fühlt sich Sägen gut an?“.

**B11 – Welt anpassen: Landepad, Annahmestellen setzen, Rohverkauf, Siedlung (M) – ERLEDIGT 2026-12-05 (Branch `basis-b11`, Details im Änderungslog `docs/PLAN.md`)**
Landepad mit Teleporter und Haupt-Annahme, Mini-Bau-Modus nur für Annahmestellen (Ghost, auf gerodetem Boden, Anzahl per Knoten), Händler-Figur an der Annahme (Rohverkauf), HR-Tafel-Ziele, Siedlung als Kulisse (Innenräume raus, Wachturm begehbar), Taste „Heimkehr“, `site_keepout`.
Abnahme: Screenshots `welt_landepad`, `welt_annahme`, `welt_rohverkauf`; Smoke: Annahme setzen, Abholer liefern dorthin, Lose erscheinen im Schacht.

**B12 – Welt-Reset (M) – ERLEDIGT 2026-12-06 (Branch `basis-b12`, Details im Änderungslog `docs/PLAN.md`)**
Befehl `world_reset`, Dialog „Neue Konzession“, „Besetzung wie letzte Konzession“, Rückbau-Gutschrift, Ticker/Quartalsbericht-Bezug, Wald-Neuaufbau in der Szene (alle Chunks neu), Statistik je Konzession im Abschlussbericht.
Abnahme: Reset-Rundlauf (Reset → Speichern → Laden → Digest gleich), Wald vollständig, Crews 0, Geld/Werk/Skills unverändert; Screenshot `reset_dialog`.

**B13 – Ausbaustufen-Optik Bruchbude → Hightech (L, hängt an Assets) – ERLEDIGT 2026-12-06 (Branch `basis-b13`, Details im Änderungslog `docs/PLAN.md`)**
Modul-Kit je Stufe (4), Licht je Stufe (Neon flackernd → Industrie → LED-Linien), Deko (Planen, Eimer unter Tropfstellen → Glaswände, Bildschirme ohne Text), Stufen-Wechsel-Effekt.
Abnahme: `basis_s1/s2/s3(/s4)_totale` nebeneinander als Vergleichsbild; Benchmark je Stufe im Budget.

**B14 – Teleporter-Warp final und Audio (M)** – **erledigt 2026-12-06** (Branch `basis-b14`; Abweichungen im Änderungslog `docs/PLAN.md`; Playtest-Frage „wirkt der Warp cool?“ offen)
Warp-Shader, Materialisieren, Ton, Zwischenbild bei langsamer Ladezeit (Warp-Tunnel läuft weiter, kein Ladebalken), Shader-Vorwärmen beim ersten Start.
Abnahme: `teleport_warp_mitte`; kein Bild > 100 ms Hänger nach dem Warp (Frame-Log); Playtest-Frage „wirkt der Warp cool?“.

**B15 – Texte, Tutorial, Abnahme M6.2 (M)** – **erledigt 2026-12-06** (Branch `basis-b15`, Änderungslog `docs/PLAN.md`; Playtest-Fragen in 5.5 offen)
i18n DE/EN (Gags je Sprache neu), Aufgabenliste/Tutorial ab Spielstart in der Basis, `MULTIPLAYER.md` Abschnitt „Basis & Welten“, `VERIFY_FULL=1` grün, Playtest-Fragen.
Abnahme: siehe 5.5.

**Asset-Sessions (A1–A4, parallel ab Bild-Lieferung, je M; Blender-Runden max. 2 pro Modell laut User-Vorgabe):** A1 Basis-Modul-Kit Stufe 1 + Schacht + Teleporter + Kartentisch; A2 Hand-Stationen; A3 Kit Stufen 2–4; A4 Welt: Landepad, Annahmestelle, Werkzeugstand, Gym-Ecke-Deko.

### 5.2 Aufwand gesamt

| Paket | Größe | Sessions |
|---|---|---|
| B0 | S | 0,5 |
| B1 | L | 2 |
| B2 | XL | 3 |
| B3 | M | 1 |
| B4 | L | 2 |
| B5 | L | 2 |
| B6 | XL | 3 |
| B7 | L | 2 |
| B8 | L | 2 |
| B9 | M | 1 |
| B10 | L | 2 |
| B11 | M | 1 |
| B12 | M | 1 |
| B13 | L | 2 |
| B14 | M | 1 |
| B15 | M | 1 |
| **Code gesamt** | | **26,5** |
| A1–A4 Assets | 4 × M | 4 |
| **Gesamt** | | **≈ 30 Sessions** (davon ≈ 5 durch „Hand zuerst“) |

Gegenrechnung: Es entfallen aus dem bisherigen Plan M5.11 Rest (Fundamente/Planieren, Bahn ≈ 2), M5.13 Punkt 5 (Siedlung ≈ 1) und große Teile von M7 (zweite Karte wird „Daten + Gelände“, ≈ 2) – netto **≈ +25 Sessions** bis zum Release.

### 5.3 Reihenfolge und Parallelität
```
B0 ─► B1 ─► B2 ─┬─► B3 ──────────┬─► B5 ─┬─► B6 ───────────────┐
                ├─► B4 ──► B8 ───┤       ├─► B10 (nach Gym-Minigames)
                └─► B7 ──────────┴─► B9  ├─► B11 ─► B12         ├─► B15
                                         └─► B13, B14 (nach A1/A3)┘
Assets A1–A4: sobald die Referenzbilder da sind, unabhängig vom Code.
```
- **Seriell (Kern-Fundament):** B0 → B1 → B2. Grund: B2 zerlegt `GameState`; parallele Kernarbeit würde dauernd kollidieren.
- **Parallel nach B2:** B3 (Dateien `haul_sim`, `tube`, `world_intakes`, `factory_sim` nur Teil `chute`), B4 (`base_rooms`, `factory_build`, `factory_stack`), B7 (`main.gd`, `scene_host`, `game_world.gd`, Szenen). Datei-Besitz je Paket wie in `PLAN_ERSTE_KETTE.md` 5 festlegen; `balance.json` und `strings.csv` nur am Ende der Datei anhängen.
- **B5 nach B3 + B4** (braucht Schacht und Räume). **B8 nach B4 + B7.** **B9 nach B7.** **B11 nach B3 + B7.** **B12 nach B11.** **B6 nach B5** (braucht Hand-Leiter), kann aber mit B8–B12 parallel laufen. **B10 nach B5 und nach dem Merge der Gym-Minigames.** **B13/B14 nach B8 und Assets.** **B15 zuletzt.**
- Kritischer Pfad: B0 → B1 → B2 → B3/B4 → B5 → B6 → B15 ≈ 12,5 Sessions; mit drei parallelen Agenten realistisch **≈ 14–16 Kalender-Sessions**.

### 5.4 Laufende Arbeit anderer Agenten
- **Gym-Minigames:** Logik bleibt, nur der Ort wechselt (B9 verschiebt `GymHall` in die Basis). Bitte: Minigame-Logik als wiederverwendbare Klasse in `src/core/` (Typen Takt/Halten/Hämmern/Kreisen/Ring) und Overlay in `src/ui/`, nicht fest an Gym-Geräte gekoppelt. **B10 setzt darauf auf; vorher mergen.**
- **Grafik Wasser/Licht** (`grafik-wasser-licht`) und **Boden/Vegetation:** betreffen die Welt-Szene. **Vor B7 mergen** (B7 schneidet `game_world.gd`, `world_look.gd`, Szenenbaum um). Ihre Licht-Erkenntnisse (Forward+, Nebel, Belichtung) fließen in B13 (Innenraum-Licht, eigenes `WorldEnvironment` je Stufe, Fenster mit Tag/Nacht aus `SkyState`).
- **Offene Review-/Playtest-Pakete (R-Reihe):** abschließen und mergen vor B1; danach gilt ein Stopp für neue Arbeit am Werk in der Welt, Plantage, Hafen und Siedlung (wird gelöscht oder verschoben).

### 5.5 Abnahme M6.2 gesamt
`VERIFY_FULL=1` grün; Bot-Durchlauf bis Finale mit Warps, Hand-Arbeit, ≥ 3 Resets; Simulator-Profile in ihren Struktur-Fenstern; Determinismus (zweimal, Laden, Digest; zwei Spieler an zwei Orten); Screenshots aller neuen Zustände DE, Stichprobe EN; Benchmarks Welt zu Fuß und Basis voll im Budget; Ton-Regeln geprüft; **Playtest** 45 min ab Neustart (Fragen: Erster Ausflug verständlich? Sägen befriedigend? Aha-Moment der Sägestraße? Warp cool genug? Reset fair? Lust auf die nächste Raumtür?).

### 5.6 Risiken (Top zuerst)

| # | Risiko | Gegenmaßnahme |
|---|---|---|
| 1 | **Pacing des neuen Loops** (Hand → Auto, Pendeln, Resets) trifft 10–40 h nicht; Hand-Phasen ziehen sich oder sind sofort vorbei | B6 als XL mit Orts-Modell; Struktur-Asserts früh (erstes Brett, erste Automatisierung, Anzahl Konzessionen); Feintuning ausdrücklich beim User; Stellschrauben (Hand-Dauer, Automatisierungs-Preis, Reset-Schwelle, Röhren-Durchsatz) in `balance.json` |
| 2 | **Umbau des Kerns/Spielstands bricht Hunderte Tests und Checkpoints**, Pakete werden nicht grün | B0–B2 seriell und vor allem anderen; Übergangs-Schnittstelle `BuildArea`; alte Checkpoints gelöscht statt gerettet; Tests je Paket mitziehen |
| 3 | **Szenenwechsel ruckelt oder dauert zu lang** (Shader-Kompilierung Forward+, Wald-Streaming nach Ankunft) | Warp-Mindestdauer + Laden im Thread, Shader-Vorwärmen, erste Chunks vor dem Aufblenden; Messung in B7, B14 |
| 4 | Merge-Konflikte mit laufenden Agenten (Gym, Grafik) in `game_world.gd`, `main.gd` | Merge-Reihenfolge 5.4, Datei-Besitz je Paket |
| 5 | Asset-Menge (4 Stufen Innenraum, 12 Stationen, Teleporter) verzögert B13/B14 | Graubox-Platzhalter bis zuletzt spielbar; Stufen 2–3 notfalls nur Material-/Licht-Varianten |
| 6 | Koop-Umbau später teurer | Regeln R1–R10 jetzt einhalten, Zwei-Orte-Test in B2 |
| 7 | Spieler verliert beim Neustart den alten Stand | Klarer Hinweis, Datei bleibt erhalten, Patchnotes |

---

## 6. Asset-Liste und Bild-Prompts

Ablauf wie in `docs/art/REF_PROMPTS_2026-12-04.md`: **je Bild ein Prompt**, speichern unter `docs/art/ref/<ordner>/sheet.png` (Ordner steht beim Prompt); Prompt = **Stil-Block + Text**. Für Einzelteile gilt der vorhandene **Stil-Block T (Turnaround)** unverändert; für Räume, Szenen und Welten gilt der neue **Stil-Block U (Umgebung)**. Keine Marken, keine Schrift in den Bildern.

### 6.0 Stil-Blöcke

**Stil-Block T (Turnaround, unverändert aus REF_PROMPTS_2026-12-04):**
```
Orthographic model turnaround sheet on a plain light grey background, one object shown 6 times in a 3x2 grid: front, back, left side, right side, 3/4 top-front view, top-down view. Same scale and same lighting in every view, no perspective distortion, no shadows on the background, no text, no logos, no brand names. Style: stylized low-poly 3D game asset, flat shading, clean hard edges, chunky readable shapes, slightly toy-like proportions, saturated but warm color palette (forest green, warm orange, timber brown, off-white, dark navy), like a cozy satirical tycoon game. Include a small color palette strip of the 6 main colors at the bottom edge.
```

**Stil-Block U (Umgebung, neu, an jeden Raum-/Welt-Prompt anhängen):**
```
Environment concept art for a 3D game, single wide 16:9 image. Style: stylized low-poly 3D, flat shading, clean hard edges, chunky readable shapes, slightly toy-like proportions, saturated but warm color palette (forest green, warm orange, timber brown, off-white, dark navy), like a cozy satirical tycoon game. Soft global illumination, readable silhouettes, a human figure for scale (simple worker with yellow hard hat). No text, no letters, no numbers, no logos, no brand names, no signage with writing. Include a small color palette strip of the 6 main colors at the bottom edge.
```

### 6.1 Basis-Innenraum Stufe 1 „Bruchbude“
**U1a Totale** – Ordner `base_s1_wide`
```
Interior of a run-down rusty warehouse used as a makeshift company base, seen from a high corner at eye level of a second floor gallery. Corrugated steel walls with rust streaks, patched holes covered with blue and green tarps, a leaking roof with a bucket catching drips, flickering fluorescent tube lights hanging on chains, cracked concrete floor with painted grid lines (2 m squares, faded yellow). On the left a crooked hand-saw workbench with a log on it, in the back wall a large round metal pipe outlet (wood chute) with a small pile of logs below it, a shabby map table with an unfolded paper map, a homemade teleporter: a ring of scrap metal and cables on a round platform glowing faintly cyan, a small tool stall made of pallets, a corner with old weights and a punching bag. A closed heavy rolling door with chains and a padlock leads to a second hall.
```
**U1b Detail** – Ordner `base_s1_detail`
```
Close-up material and detail sheet of the run-down warehouse base: 6 square panels in a 3x2 grid showing a rusty corrugated wall segment with a tarp patch, a flickering fluorescent tube fixture on a chain, a cracked concrete floor tile with faded yellow grid paint, a wooden pallet shelf, a dripping roof corner with a bucket, a rusty roller door with chain and padlock. Same lighting in every panel, plain dark grey background between panels.
```

### 6.2 Basis Stufe 2 „Werkstatt“
**U2a Totale** – Ordner `base_s2_wide`
```
Interior of the same warehouse after a first renovation: walls repaired with new mismatched steel sheets, tarps gone, industrial dome lamps with warm light, steel grating walkways and a small mezzanine, painted safety lines in yellow and black on a sealed concrete floor, a working sawmill machine connected to conveyor belts carrying planks, the round wood chute in the back wall now with a steel funnel feeding a conveyor, a sturdier map table with a lamp, the teleporter rebuilt with a clean steel ring and thick orange cables, a tidy tool counter with pegboard, an open rolling door showing a second hall beyond.
```
**U2b Detail** – Ordner `base_s2_detail`
```
Close-up material and detail sheet of the renovated workshop base: 6 square panels in a 3x2 grid showing a patched steel wall with rivets, an industrial dome lamp, a steel grating walkway with yellow edge, a sealed concrete floor with yellow-black safety stripe, a conveyor belt section with planks, a pegboard with hanging tools. Same lighting in every panel, plain dark grey background between panels.
```

### 6.3 Basis Stufe 3 „Fabrikhalle“
**U3a Totale** – Ordner `base_s3_wide`
```
Interior of a clean modern factory hall of a timber corporation: tall white and navy painted walls, large skylights with daylight, bright LED high-bay lights, epoxy floor in light grey with orange walkway markings, several automated machines in a row (saw, chipper, glue kitchen, carpentry line) connected by conveyor belts with splitters and ramps on raised platforms, the wood chute as a polished steel pipe with a hydraulic gate, a large map table with a backlit glass top, the teleporter as a sleek arch with a glowing ring, glass partition walls to neighboring halls.
```
**U3b Detail** – Ordner `base_s3_detail`
```
Close-up material and detail sheet of the clean factory hall: 6 square panels in a 3x2 grid showing a painted wall with a navy band, a skylight frame, an epoxy floor with orange walkway marking, a raised platform edge with railing, a conveyor splitter, a glass partition with steel frame. Same lighting in every panel, plain dark grey background between panels.
```

### 6.4 Basis Stufe 4 „Konzernlabor“
**U4a Totale** – Ordner `base_s4_wide`
```
Interior of a futuristic corporate high-tech lab-factory: floor-to-ceiling glass walls, white glossy panels, thin cyan and warm white LED light lines along floor and ceiling, a polished dark floor with subtle reflections, fully automated machines in white housings with soft status lights, conveyor belts hidden in clean channels, the wood chute as a transparent glass tube where logs slide down lit from inside, a holographic map table showing a glowing 3D terrain, the teleporter as a large glowing ring portal on a raised dais, decorative potted plastic plants as an ironic touch, everything sterile and expensive.
```
**U4b Detail** – Ordner `base_s4_detail`
```
Close-up material and detail sheet of the corporate high-tech lab: 6 square panels in a 3x2 grid showing a white glossy wall panel with an LED line, a glass wall joint, a dark reflective floor tile with a light strip, a machine housing corner with a status light, a transparent glass tube section with a log inside, a potted plastic plant. Same lighting in every panel, plain dark grey background between panels.
```

### 6.5 Kartentisch
**T1 Kartentisch Stufe 1** – Ordner `map_table_s1`
```
A makeshift map table for a company base: an old wooden workbench on trestles, an unfolded paper map with green forest areas and a blue river held down by a coffee mug and stones, a small desk lamp with a bent arm, colored pins stuck in the map, a rolled up second map leaning against a leg.
```
**T2 Kartentisch Stufe 4** – Ordner `map_table_s4`
```
A high-tech holographic map table: a sleek white table with a dark glass top, a glowing low-poly 3D terrain hologram floating above it in cyan light (forest, river, mountains), thin LED edge lines, two small control panels with round buttons, no screens with text.
```

### 6.6 Teleporter und Warp
**T3 Teleporter Stufe 1** – Ordner `teleporter_s1`
```
A homemade scrap-metal teleporter: a round platform made of a steel plate with bolts, an upright ring built from welded pipes and scrap parts, bundles of colorful cables taped to it, a car battery and a small generator beside it, a faint cyan glow inside the ring, a hazard stripe on the platform edge.
```
**T4 Teleporter Stufe 4** – Ordner `teleporter_s4`
```
A sleek corporate teleporter portal: a large white ring arch on a raised round dais with three steps, inner rim lined with bright cyan light, thin orange accent lines, a small console pillar beside it with round buttons, polished surfaces, clean and expensive.
```
**U5 Warp-Moment** – Ordner `teleport_warp`
```
First-person view of a worker being teleported: the view looks through a glowing cyan ring into a tunnel of radial light streaks, slight chromatic color fringes at the edges, the worker's own gloved hands visible at the bottom raised in surprise, the warehouse interior behind dissolving into horizontal scanlines, dramatic but cheerful mood.
```
**U6 Ankunft Landepad** – Ordner `landing_pad_arrival`
```
A worker materializing on a teleporter landing pad in a rainforest clearing: a round concrete pad with a glowing cyan ring and hazard stripes, a cloud of steam around the figure, the figure half built from glowing scanlines, dense green rainforest and a wide river in the background, a simple log intake hopper next to the pad, morning mist.
```

### 6.7 Holz-Röhre / Schacht-Ausgang (Basis)
**T5 Schacht-Ausgang Stufe 1** – Ordner `wood_chute_s1`
```
A rusty wood chute outlet coming out of a wall: a large round steel pipe with a flared mouth and bolted rings, a rough wooden slide below it ending on the floor, two logs tumbling out mid-air, a small warning lamp on top, dents and rust stains.
```
**T6 Schacht-Ausgang Stufe 3** – Ordner `wood_chute_s3`
```
An industrial wood chute outlet: a polished steel pipe coming out of a wall with a hydraulic flap gate, a steel funnel guiding logs onto a short conveyor belt, a green and red status lamp, a small counter box without display text, yellow-black safety stripes around the opening.
```

### 6.8 Annahmestelle in der Welt
**T7 Annahmestelle mit Röhren-Einlass** – Ordner `world_intake`
```
A log intake station in a rainforest clearing that sends wood to a distant base: a sturdy steel hopper with yellow-black safety stripes, a short roller ramp feeding into a large round pipe that bends down into the ground, a glowing cyan ring around the pipe entrance (teleport tube), a small post with a green and red lamp, a wooden counter on the side with an old balance scale for selling raw logs, a few logs stacked beside it, concrete base plate.
```

### 6.9 Raum-Tür / Freischaltung
**T8 Raum-Tür Stufe 1** – Ordner `room_door_s1`
```
A heavy rusty rolling door between two warehouse halls: corrugated steel door panel, a thick chain with a big padlock, a blank metal plate where a price tag would be (no text), a red warning lamp above, scratched paint, a pallet leaning against the wall.
```
**T9 Raum-Tür Stufe 4** – Ordner `room_door_s4`
```
A sliding glass security door of a high-tech lab: two frosted glass panels in a white frame, a cyan LED strip on the frame, a round access panel with a single glowing button, an empty frame where a price display would be (no text), clean and sterile.
```
**U7 Freischalt-Moment** – Ordner `room_unlock_moment`
```
A rusty rolling door opening upward in a dark warehouse, revealing a large empty second hall beyond where fluorescent tube lights flicker on one row after another, dust particles in the light beams, a worker with a yellow hard hat standing in the doorway in silhouette.
```

### 6.10 Werkzeugstand innen und Hand-Stationen
**T10 Werkzeugstand innen** – Ordner `tool_stand_base`
```
An indoor tool stall inside a warehouse: a counter made of pallets and a plywood top, a pegboard wall behind it with axes, saws, a chainsaw, pruning shears and a giant toothpick, a small cash box, a hanging work lamp, a blank sign board without text, a red-and-white striped mini awning over the counter.
```
**T11 Hand-Sägebock** – Ordner `hand_saw_bench`
```
A simple manual saw bench: wooden trestle with two clamps holding a round log, a large two-handle bow saw resting on top, sawdust on the floor, a small stack of fresh planks beside it.
```
**T12 Häckselkurbel** – Ordner `hand_chipper`
```
A hand-cranked wood chipper: a steel funnel on a small frame, a big side crank with a wooden handle, a chute dropping wood chips into a metal bucket, orange paint with wear.
```
**T13 Werkbank (Tischlern)** – Ordner `hand_workbench`
```
A carpenter's workbench: thick wooden top with a vise, a half-built chair on it, a hammer, a box of nails, a glue pot with a brush, hand plane and shavings, tools hanging on a small rack at the back.
```
**T14 Stempeltisch (Zertifikate)** – Ordner `hand_stamp_desk`
```
An office desk in a factory corner for certifying papers: a tall stack of blank documents, a big rubber stamp with a wooden handle, an ink pad, an in-tray and an out-tray, a desk lamp, a cup of coffee, no writing on any paper.
```
**T15 Erdmeiler (Köhlern von Hand)** – Ordner `hand_kiln`
```
A small charcoal kiln for manual use: a dome of stacked logs covered with earth and turf, a small smoke vent on top with a wisp of smoke, an adjustable air flap at the bottom with a lever, a shovel leaning against it.
```
(Weitere Stationen – Ziehmesser-Bank, Leimtopf, Sprühkabine, Handpresse, Schöpfsieb – nach dem Muster T11–T15, sobald B5 die Liste festzurrt.)

### 6.11 Gym-Bereich innen
**U8 Gym-Ecke Stufe 1** – Ordner `base_gym_s1`
```
A makeshift gym corner inside a rusty warehouse: a weight bench made of a pallet and cinder blocks, dumbbells made from paint cans on a pipe, a punching bag hanging from a crane hook, an old treadmill with duct tape, a pull-up bar welded between two pillars, a tree stump with an axe for chopping practice, a rubber mat on the concrete floor, a fluorescent tube light above.
```
**U9 Gym-Ecke Stufe 4** – Ordner `base_gym_s4`
```
A corporate fitness area inside a high-tech lab: sleek white weight bench, chrome dumbbells on a rack, a modern treadmill, a pull-up station, a punching bag in navy, a polished wooden stump for chopping practice on a pedestal, a large window wall, LED light lines, a water dispenser, motivational wall panels with only abstract shapes and no text.
```

### 6.12 Spätere Welten (nur Richtung, Konzept)
**U10 Welt Winter-Taiga** – Ordner `world_winter_concept`
```
Key art of a snowy boreal forest concession: dense dark green conifers under heavy snow, a frozen river with ice floes, rolling hills and distant blue mountains, a teleporter landing pad with a glowing cyan ring and a log intake hopper in a cleared patch, a few felled logs with snow on them, low sun with long shadows, cold crisp air, aurora faintly in the sky.
```
**U11 Welt „echter“ Regenwald** – Ordner `world_deep_rainforest_concept`
```
Key art of a pristine deep rainforest concession: gigantic emergent trees with buttress roots towering over a closed canopy, hanging lianas, mist between layers of foliage, a waterfall falling from a mossy cliff, colorful birds, a small teleporter landing pad with a glowing cyan ring and a log intake hopper looking tiny in front of the giant trees, golden light rays through the mist.
```

---

## 7. Entscheidungen des Users (2026-12-05)
Die offenen Fragen sind beantwortet; die betroffenen Stellen im Plan sind angepasst.
1. **Siedlung:** bleibt als Kulisse ohne Funktion; Innenräume raus, Wachturm bleibt begehbar (3.4, B11).
2. **Reset:** Fahrzeuge bleiben (Konzernbesitz, stehen danach am Landepad); Annahmestellen werden zurückgebaut mit voller Gutschrift, die Haupt-Annahme am Landepad bleibt (4.7).
3. **Reset-Schwelle:** ab 12 % gerodet (1.3, `reset_min_share` = 0,12). Ursprünglich 50 %; der User hat am 2026-12-06 die 12 % aus B6 bestätigt (bei 280.000 Bäumen Welt ergeben 50 % nur 2 Konzessionen). Texte zeigen den Datenwert, keine feste Zahl.
4. *(siehe 2)*
5. **Rohverkauf an der Annahmestelle:** ja (1.2, 4.3).
6. **Gesperrte Welten am Kartentisch** („demnächst“): ja, in M6.2 (4.5, B9).
7. **Hand-Minigames abschaltbar:** nein. Keine Auto-Einstellung; die Minigames sind Pflicht bis zur Automatisierung des Schritts (2.3, B10).
8. **Rückkehr aus der Welt:** von Anfang an per Taste von überall, kein Landepad-Zwang; der Knoten „Rückruf-Sender“ entfällt, sein Platz geht an „Ankunft am Feldbüro“ (4.6, B11).

## 8. Starträume statt Einheitshalle (User-Entscheidung 2026-12-06, Branch `basis-raeume`)

Die Basis beginnt nicht mehr in einer großen Halle, sondern in vier kleinen, getrennten Räumen mit eigener Optik (Stilblatt `docs/art/ref/raeume/stilblatt.png`). Alle vier sind gratis und von Anfang an offen; die bisherige Halle A ist jetzt die **Maschinenhalle** (`hall_a`, 8000 $, braucht die Werkstatt, Tür in deren Südwand) für Fabrik und Automatik. Halle B, Kraftwerksraum, Kasino usw. hängen unverändert dahinter.

| Raum (`id`, `look`) | Feld-Rechteck, Maße, Höhe | Inhalt | Optik |
|---|---|---|---|
| Eingangsflur (`foyer`) | [19, -7, 5, 4], 10 x 8 m, 3,4 m | Teleporter [22, -5, 2, 2], Kartentisch [20, -7, 2, 1], Sicherungskasten, Ankunft/Spawn | Büroteppich (dunkel petrol), Gipsplatten, Leuchtstoffplatten, Weltkarte, Kaffeeautomat, Wasserspender, Garderobe, Stempeluhr, Pflanze, Wartebank, Fenster Ost |
| Annahme-Raum (`intake`) | [13, -9, 5, 6], 10 x 12 m, 4 m | Schacht [13, -9, 2, 3] mit Rutsche und Halde | Beton, Wellblech, gelb-schwarze Streifen, Lore auf Schienen mit Holz, Rundholz, Paletten, Kisten, Fässer, Kabel, Bedienkasten, Fenster Süd mit Geländer |
| Werkstatt (`workshop`) | [0, -9, 12, 8], 24 x 16 m, 3,6 m | Hand-Stationen (`base.hand_room`) auf festen Richtplätzen, Werkzeugstand [0, -6, 2, 2] | Sperrholz, Dielen, Balkendecke, Werkbank mit Lochwand (Nordwand, neben der Sägebock-Stelle), zweite Werkbank, Regale, Spinde, Kanister, Späne-Haufen, Absaugrohr, warme Hängelampen, zwei Fenster West |
| Betriebssport (`gym`) | [19, -13, 7, 5], 14 x 10 m, 3,5 m | Gym-Geräte [19, -13, 6, 4], Boxsack an Kette | Gummimatten, Beton, Konzernplakate ohne Text, Spinde, Mattenstapel, Hantelablage, kaltes Licht, Fenster Nord |

Die Räume haben je ein Feld (2 m) Wandspalte dazwischen, in der die Türen liegen: Werkstatt - Annahme (Spalte 12), Annahme - Flur (Spalte 18), Flur - Gym (Zeile -8), Werkstatt - Maschinenhalle (Zeile -1, Felder 1 und 2). Die Werkstatt ist die größte der vier, weil die 11 Hand-Stationen (je 4 x 4 m) in einem festen Raster stehen: vier Spalten nebeneinander (Schritt 2 Felder), drei Zeilen mit je einer Gasse von einem Feld ([HandSpots]); knapper geht es nicht, sonst wäre die mittlere Zeile außer Reichweite (3 m). Räume mit negativem Feld-`cz` liegen in Basis-Koordinaten bei positivem z; Hand-Stationen speichern deshalb vorzeichenbehaftete Felder.

Fenster: in jedem Raum breite Bänder (Flur Ost 5,4 m, Annahme Süd 7 m, Werkstatt West 5,4 und 5 m, Gym Nord 9 m, Pfosten alle 2,4 m) mit Panorama-Shader als Fallback. Hinter jeder Fensterwand sind 5 bis 15 m Außenraum frei (Annahme 6 m bis zur Maschinenhalle, sonst 15 m); je Fenster steht ein Knoten `outside_anchor` (Gruppe `outside_anchor`, -z zeigt nach draußen, Metadaten `free_m`, `width_m`, `sill_m`, `wall`) unter `Look_<raum>` für die späteren 3D-Bäume (Hybrid: nahe Bäume als Low-Poly, Ferne als 360-Grad-Kulisse). Obergeschosse: Raumhöhen 3,4 bis 4 m (Test `test_room_heights_leave_room_for_a_floor_above` verlangt mindestens 3,4 m), keine Dachgeometrie über der Decke, Außenraum frei; Treppen, Etagen und Fahrstühle bleiben ein eigenes Paket.

Türen zwischen gestylten Räumen ([RoomDoorLook]): schlichte Zarge im Rahmenton des Raums (dunkle Metallzarge, in der Werkstatt Holz), Durchgang mit Boden, Decke und Seitenwänden, Türblatt in gleichem Ton; das orange Stufen-Kit bleibt nur auf der Seite der Maschinenhalle.

**Technik.** `rooms[].look` wählt [RoomLook] (Boden, Wandflächen, Decke, Fenster, Lampen in Gruppe `base_lamp`, Requisiten aus [RoomBatch]-Kästen) statt des Stufen-Kits; Kollisionswände und Türrahmen bleiben im Kit. [RoomMats]: im Code erzeugte Texturen mit Weltkoordinaten-Kachelung, die Ausbaustufe tönt sie heller. Fenster: [WindowPane] mit `window_view.gdshader` (Blickrichtungs-Mapping, Panorama „im Unendlichen“), Bilder `assets/textures/fenster/blick_*.png` (Morgen, Gewitter, Abend, vom Projektinhaber erzeugt), Wahl über [WindowPanorama] aus [SkyLook] (BaseLook verteilt alle 2 s). `base.hand_room` legt den Raum der Hand-Stationen fest ([HandSpots] relativ zu seinem Rechteck).

**Abweichungen.** Markante Requisiten (Lochwand, Weltkarte, Lore, Poster) aus Primitiven und Code-Texturen statt Blender-Modellen (keine neuen Modelldateien, nichts in CREDITS außer den Fensterbildern).

## 9. Etagen: 1. Obergeschoss, Treppe, Balkon (User-Entscheidung 2026-12-06, Branch `etagen-balkon`)

Die Basis wächst in Etagen zum Freischalten, verbunden mit Treppen, später mit Fahrstühlen. Erster Schritt:

| Teil | Wert |
|---|---|
| Raum `upper` ("Vorstandsetage"), `storey` 1 | Feld-Rechteck [19, -13, 5, 10] = 10 x 20 m über Flur und Gym, 3,4 m hoch, Boden 3,7 m über dem Erdgeschoss (Decke 0,3 m); 250.000 $, braucht Halle B |
| Aufteilung | Lounge im Süden (über dem Flur, Dielen, Sofas, Theke, Fensterfront Ost 8 m mit Glastür), Büro im Norden (über dem Gym, Schreibtisch, Regalwand, Fensterband Nord 8,4 m), Trennwand bei z = 15 m mit 4 m Durchgang; Fahrstuhl-Platzhalter in der Nordost-Ecke |
| Treppe | im Flur, x 40,9 bis 42,9 m, Fuß bei z = 11 m, steigt nach Süden, 18 Stufen zu je 0,265 m Tiefe und 0,206 m Höhe, Handlauf beidseitig; Loch in der Flur-Decke |
| Absperrung | Band, Pfosten, Schild und Verschalung über dem Treppenloch; Sperrwände. E am Treppenfuß schaltet frei (`room_unlock`, Tür `stairs_foyer_upper`, `vertical`) |
| Balkon | Fläche [48,2; 7; 3; 6] m vor der Ostwand (Platte 0,2 m größer), Geländer, Glastür bei z = 10 m, eigener `outside_anchor` mit 30 m Bogen für die `OutsideView` |
| Frischluft-Pause | 6 s auf dem Balkon, dann Befehl `balcony_break`: Buff `fresh_air` (Erholung x1,5, Tempo x1,05) 240 s; Abklingzeit 900 s je Spieler; Meldung in der Hinweiszeile (`UPPER_NOTICE_*`) |
| Fahrstuhl | `base.upper.lift` (Preis 2,5 Mio. $, `enabled` false) und Schacht-Platzhalter mit Schild; keine Funktion |

**Technik.** `RoomDef.storey` trennt Geschosse: `BaseRooms.room_at`, `on_fixed` und die Überlappungsprüfung sehen nur gleiche Geschosse, `BaseRoomsView` baut nur `storey` 0. Das Geschoss baut [UpperFloorView] (`src/world/base/upper_floor_view.gd`) erst beim Freischalten und zeichnet es nur nahe der Kamera (32 m; Aussichten 24 m); die Treppe steht immer. Geometrie und Kollision liefert [UpperFloor] (`src/core/upper_floor.gd`): Rampe durch die Stufenmitten, Böden um das Treppenloch, Wände mit Höhenangabe. `BaseWorld` hängt sie an Wand- und Flächenliste und lässt im Obergeschoss (ab 2,9 m Höhe) nur dessen Wände gelten. `RoomLook` schneidet das Treppenloch (`RoomDef.ceiling_hole`) in Decke und neues Dach. Spielstand: Freischaltung in `base.rooms`, Bonus als Buff am Spieler, Abklingzeit in `base.balcony_ready` (optional).

**Abweichungen.** Die Aussicht hinter dem Balkon ist von oben der Himmelsverlauf aus den oberen Bildzeilen (grau über dem Panorama), weil das Panorama bei 15 Grad endet; Anpassung der Ferne bleibt Sache von `OutsideView`. Der Fahrstuhl bleibt ohne Funktion bis zu seinem Paket.

**Runde 2 (2026-12-06, Branch `etagen-balkon`).** Balkon-Blick: Der Rasen auf Augenhöhe kam von den Aussichten der Erdgeschoss-Fenster, deren Hang knapp unter dem Boden liegt. Im Obergeschoss ruhen diese Aussichten jetzt (`UpperFloorView`, Kamera höher als Boden minus 0,8 m). Der Balkon-Anker sitzt 10 m unter dem Boden, damit der Horizont des Bildes etwa auf Augenhöhe liegt; sein Hang beginnt rund 6,7 m unter der Platte, fällt mit 0,25 bis 30 m Tiefe und dann steil ins Tal, hat Gras bis 30 m und 45 Büsche (`OutsideView`: neue Einstellungen `slope_start_y`, `slope_flat_m`, `slope_flat_drop`, `grass_depth_m`, `slope_spread`, `bush_count`, übergeben über `attach(..., p_tune)`). Der Himmelsverlauf nimmt Farbe aus dem oberen Bildrand des genutzten Ausschnitts (Zenit nur dunkler, nicht grau) und der Zylinder blendet oben über 30 % statt 10 % aus: keine graue Kante mehr, für alle Fenster. Die dunkle Wand links ist die Nordwand der Hallen (Kit-Wand, nur innen gestaltet): sie bekommt eine Putzfassade (`UpperFloorView._facade`). Lounge: lesbare Wandschilder (Tafel mit Messingrand, Schrift 0,2 m, `UpperProps.plaque`, kürzere Texte), Pflanzen statt grüner Würfel, Ledersessel, Teppich, Bar mit Flaschenregal und Hockern, Kunst, Stehlampen (`src/world/base/upper_props.gd`).

## 10. Fassade: Außenhaut als Modulbausatz (User-Wunsch 2026-12-06, Branch `basis-fassade`)

Die Basis sah von außen schlecht aus: Vom Balkon stand links eine nackte, gekachelte Hallenwand (Kit-Wand ohne Außenseite) als Klotz im Bild. Jetzt hat jeder Raum eine echte Außenhaut aus einem **Modulbausatz** nach den Referenzen des Users (`docs/art/ref/fassade/gesamt_aussen.png`, `module.png`, `blick_balkon.png`: verwittertes Beton, türkises Wellblech, Fensterbänder mit warmem Innenlicht, Glasfront und auskragender Balkon im Obergeschoss, Dachaufbauten).

| Teil | Wert |
|---|---|
| Module | 16 GLBs in `assets/models/base/fassade/` (Generator `tools/blender/basis_fassade.py`, Blender 5.3 headless, Bau-Palette, Flat-Shading, je höchstens 400 Dreiecke): `beton_2m` (192), `wellblech_2m` (140), `paneel_dunkel_2m` (120), `fenster_2m` (216), `glas_2m` (144), `eckpfeiler_2m` (144), `dachkante_2m` (108, mit Rinne), `fallrohr_2m` (148), `rohre_2m` (308, Rohre und Kabeltrasse), `sockel_warn_2m` (35), `klima` (236), `lueftung` (204), `wandlampe` (36), `antenne` (168), `schuessel` (100), `pflanzkuebel` (52) |
| Raster | Wandmodule 2 m breit und hoch, stoßfrei kachelbar; je Feld (2 m) mit leichter Streckung eingepasst; Pfeiler 0,5 m; Wandebene = Außenfläche der Kit-Wand (Raumkante + 0,2 m) |
| Planung | `FacadeBuilder.plan(defs, freigeschaltete Räume, Seed)` (reine Logik, `src/world/base/facade_builder.gd`): je Raum (Erdgeschoss und Obergeschoss) und Seite jedes Kantenfeld als Außenfeld, Türfeld (Wandspalte) oder Spalt (gegenüber liegt ein offener Raum) einstufen; nur Außenfelder bekommen Haut. Läufe werden an den Fenstern (`RoomProps.windows`, dieselben Anker wie `outside_anchor`) geteilt |
| Aufbau Erdgeschoss | Sockel mit Warnstreifen (0,5 m), Betonband bis 1,7 m, darüber Wellblech (Hallen ab 8 m oben wieder Beton), Eckpfeiler an Außenecken, Zwischenpfeiler alle 4 Felder, Dachkante mit Rinne (außer unter dem Obergeschoss); Fensterbänder an den echten Fenstern mit warmem Innenlicht (Flur, Annahme, Werkstatt, Gym), an den Hallen als reine Kulisse (zwei Reihen ab 8 m) |
| Props | nach Seed (`FacadeBuilder.SEED`, für alle Spieler gleich) je Feld höchstens ein Wandprop (Fallrohr, Rohrtrasse, Klimagerät, Lüftungsgitter, Wandleuchte); Dach: Klimageräte nach Fläche (120 m² je Gerät), Antenne auf Hallen, Satellitenschüssel nach Würfel; nie über dem Obergeschoss oder dem Treppenloch |
| Obergeschoss | Wand aus dunklen Paneelen, Glasfront (dunkle Rahmen, Riegel, warmes Licht) vor dem Fensterband Nord, Fensterband Ost (Lounge, Balkontür) bleibt frei, Dachkante mit Rinne, Eckpfeiler, zwei Pflanzkübel auf dem Balkon, Holz-Untersicht mit drei Spots unter der Balkonplatte |
| Sichtbarkeit | `FacadeBuilder.outside_view`: nur bei Außenblick (Kamera außerhalb aller Räume, also Balkon und freie Kamera) oder bis 6 m von einem echten Fenster; sonst `visible = false` (kein Draw-Call). Statisch: je Modul ein MultiMesh (16 Draw-Calls), keine Schatten |
| Ersetzt | `UpperFloorView._facade` (Putzfassade) und die nackten Kit-Außenwände (Außenseite) |

**Abweichungen.** (1) Die Palette der Bau-Modelle hat nur 2 freie Einzelfarben, deshalb nutzen die Module nur vorhandene Farben (Türkis = Familie `turq`, Fensterlicht `sunset_yellow` und `lamp_amber`); `kahl_kit.py` bleibt unberührt. (2) Das Innenlicht der Fenster ist ein unbeleuchtetes Material (Godot ersetzt die Emission des GLB, weil der Toon-Shader sie nicht kennt). (3) Fensterband Ost des Obergeschosses bekommt keine Module: davor liegt der Balkon, die Glastür bleibt offen und der Blick in die Lounge bleibt echt. (4) Die Pflanzkübel haben keine Kollision. (5) Kein Rolltor, keine Hangtreppe und keine Holzrutsche am Gebäude (Referenz 1): spätere Kulisse. (6) Wellblech und Beton sind Farbflächen ohne Textur; die Verwitterung (Rostspuren, Fugen) ist Geometrie.

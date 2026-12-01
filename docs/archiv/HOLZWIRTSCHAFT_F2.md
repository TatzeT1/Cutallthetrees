# KAHLSCHLAG – Konzept „Holzwirtschaft“ (Meilenstein M5.7: Werk, Strom, Bauen; nach M5.6b, vor M6)

> **Archiv (seit 2026-12-01):** Diese Fassung 2 ist durch [`docs/HOLZWIRTSCHAFT.md`](../HOLZWIRTSCHAFT.md) (Fassung 3) ersetzt. Sie bleibt als Referenz für die umgesetzten Teile 1–3 von M5.7 (Werk-Kern, Handholz, Werk in der Welt) erhalten; die Teile 4–8 dieser Fassung werden nicht mehr umgesetzt.

Fassung 2 · Stand: 2026-11-30 · Grundlage: Industrie-Review Fassung 2 (Abschnitte 2 und 3) mit den verbindlichen User-Entscheidungen vom 2026-11-29 und 2026-11-30, `docs/PLAN.md` (2.x, 3.x, 5, Änderungslog), `docs/FREIE_WELT.md` 0d (kompakte Welt, Konzernstatistik), `docs/MULTIPLAYER.md` (R1–R11), `docs/BALANCING.md`, `data/balance.json` (Stand M5.6b), `src/core/` (`SAVE_VERSION = 5`), Simulator-Lauf M5.6b (`build/sim`, Profil „aktiv“ Spielende 2:10:26), Manifeste der Werk-Kits unter `assets/models/{factory,goods,yard,power,props/corporate,build,vehicles}/manifest.json`.

Diese Fassung **ersetzt die Abschnitte 0–11 und 14 der Fassung 1** (Tablet-Planer, Losgröße, vier Pfade, „Niemand muss bauen“). Abschnitte 12 (Assets), 13 (Risiken) und 15 (Planieren, Fundamente, Siedlungen) sind fortgeschrieben.

Nicht geprüft: Alle Zahlen sind **Startwerte** aus Überschlagsrechnungen gegen die Simulator-CSV des M5.6b-Stands; geeicht wird in Teil 1 gegen die Asserts aus Abschnitt 10.

> **Stand nach Teil 1 (2026-11-28, umgesetzt und geeicht):** Rezept-Raten und Werksnorm sind **doppelt** so hoch wie in den Tabellen 3.2 und 6.1 (Säge 40, Entrinder 80, Tisch 40, Druckerei 40, Köhlerofen 20, Pyrolyse 20, Waldbörse 80; Bänder 60/120/240/480 St/s), der Strombedarf je Maschine ist unverändert. Werksgelände 40 / 64 / 72 Felder (P2–P4 / P5–P6 / ab P7). Baureihe gilt auch für Kraftwerke. Fremdvergabe `o_k` = 0 / 0,7 / 0,7 / 0,55 / 0 / 0 / 0 / 0 / 0 / 0 (Tabelle 2.3 unten aktualisiert). Bis Teil 4 setzt der Ausbaustand je Veredelung (`factory.phases`) Werksnorm, Baureihe, Gelände, Diesel-Vertrag und Schichtmodell automatisch. Ergebnisse und Begründungen: `docs/BALANCING.md` 2b und Änderungslog in `docs/PLAN.md` (Eintrag „Umsetzung“). Die Laufzeit des Fluss-Rechners in GDScript ist geschätzt. Die Fläche östlich des Basislagers ist vermessen (Teil 3, `tools/factory_site.gd`, Abschnitt 4.2): Das Werksraster beginnt mit seiner Südwest-Ecke bei Welt x 88, z 40 und wächst nach Osten und Norden; alle drei Ausbaustufen liegen im Betriebsgelände.

> ## Verbindliche User-Entscheidungen (gehen allen anderslautenden Stellen vor)
>
> **2026-11-29**
> 1. **Bauen in der Ego-Sicht** (Satisfactory-artig): Bau-Modus B, Ghost mit Raster, R drehen, Linksklick setzen, Rechtsklick/X abreißen, Bänder ziehen, Hotbar 1–9. Kein Tablet-Planer.
> 2. **Fünfter Skill-Pfad „Fabrik“** (Lavendel, Plakette `path_factory`) für alle Werks- und Logistik-Knoten; „Veredelung“ bleibt bei den zehn Produkten.
> 3. **Das Werk ist später essenziell.** Früh (bis P4) ohne Werk spielbar, spät nicht in vertretbarer Zeit.
> 4. **Ketten reicher:** drei Möbelrezepte (Stuhl, Tisch, Schrank), Leimküche, Entrinder ab P3, Tischlerei mit zwei Eingängen (Bretter + Leim), Pelletpresse konkurriert um Rinde. Grafik ist Abnahmekriterium.
> 5. **Planieren, Fundamente, eigene Bauten, Siedlungen** (Abschnitt 15).
>
> **2026-11-30 (zum Industrie-Review)**
> 6. **Stromüberlast:** alle Maschinen werden anteilig gedrosselt, keine Sicherung.
> 7. **Keine Kohle- und Ölfundstellen in der Welt.** Holzkohle entsteht aus Holz im **Köhlerofen** (Holz/Hackschnitzel → Holzkohle + Asche), im Skill-Baum folgen **Presskohle** (Brikettpresse: Holzkohle + Späne) und am Ende **Holzöl per Pyrolyse** (Ölkraftwerk läuft mit Holzöl); **Gas ist Pyrolysegas** aus der Holzverflüssigung (Gasometer). Kraftwerksreihe: Holz → Diesel → Kohle (Holz-/Presskohle) → Öl (Holzöl) → Gas (Pyrolysegas) → Großblock. Satire: fossile Energie aus Regenwald, „Brückentechnologie“. Tagebau, Ölpumpe und Erkundung entfallen.
> 8. **Ohne Werk wird es ab einem gewissen Grad viel zu teuer:** ein kompletter Lauf ohne Werk dauert **> 40 h** (Simulator-Assert, Profil „werkmuffel“).
> 9. **Unternehmensberatung (Werksleiter baut selbst aus): gestrichen.**
> 10. **Ausgleichsbaumschule und Waldbörse** werden eingebaut. Die Waldbörse ist zusätzlich ein **Glücksspiel**: Geld setzen, mit Glück vermehren oder verlieren; deterministischer RNG im Spielstand, Koop-tauglich, Befehl über `GameSession` (Umsetzung Teil 7; Teil 1 sieht nur das Datenmodell vor).
> 11. **Kasino:** später, eigener Plan nach M5.7. Nicht jetzt.

---

## 0. Kurzfassung

| Wunsch des Users | Lösung |
|---|---|
| Holz einsammeln und zum Händler bringen | **Handphase** (Minute 0 bis ≈ 9): Jeder selbst gefällte Weltbaum hinterlässt einen Stamm; Trage 3 (Tragegurt 6, Handkarren 15, Pick-up 20) zum **Holzhändler**; ab dem **Abholservice** ist Tragen freiwillig (Abschnitt 7.3). |
| Fabrik mit Maschinen und Förderbändern, Satisfactory als Vorbild | **Das Werk** auf dem Werksgelände (24² → 36² → 48² Felder à 2 m): 15 Maschinentypen, Bänder Mk1–Mk4, Weichen, Zusammenführungen, Brücken, Rampen, Lifte, Fundamente und Etagen; gebaut in der **Ego-Sicht** (Abschnitt 4). |
| Schränke, Stühle, Tische | Früh physisch: Stamm → Entrinder → Sägewerk → Tischlerei (Bretter + Leim, drei Rezepte) → Lackiererei. Spät satirisch: Späne → Papier → Wertpapier-Rückgrat (Pacht → CO₂ → Schürfrecht → Artenpunkt → Future), jede Stufe mit **einer neuen Zutat** aus einem anderen Teil des Werks. |
| Strom (Holz bis Großblock) | **Ein Netz je Werksgelände** mit Bedarf, Angebot und **anteiliger Drosselung**. Alle Brennstoffe außer Diesel kommen **aus dem eigenen Holz**: Späne/Rinde → Holzkohle → Presskohle → Holzöl + Pyrolysegas (Abschnitt 5). |
| Skala bis 390 Mrd. Bäume | Das Werk rechnet in **Weltstämmen/s** (40–180 St/s über das ganze Spiel); ein Stamm auf dem Band steht für N Statistik-Bäume (vorhandene Konzernstatistik). Keine Losgröße zum Kaufen (Abschnitt 2.1). |
| Werk ist Pflicht | Fremdvergabe je Stufe `o_k` fällt von 0,7 (bis P4) auf 0 (ab P9). Ohne Werk bekommt man spät nur wenige Prozent des Preises; ein Lauf ohne Werk dauert > 40 h (Abschnitt 2.3, Assert F6). |
| Simulator bleibt grün | Veredelungspreise unverändert; das Werk bestimmt, welcher Anteil davon realisiert wird (höchstens 100 %). Simulator-Profile bauen Musterwerke; Profil „aktiv“ bleibt bei ≈ 2 h 15 min. |

### 0.1 Fünf Leitideen

1. **Das Werk rechnet in Weltstämmen.** Ein Stamm auf dem Band steht für `N = Concession.factor(felled)` Statistik-Bäume. Die Raten bleiben das ganze Spiel in einem baubaren Bereich, die Zahl auf dem Losgrößen-Schild wächst von 1 auf 7,8 Mio.
2. **Jede Stufe ist eine neue Linie, nicht mehr Durchsatz.** Wachstum kommt über neue Produkte, längere Ketten und mehr Strom. Die neueste Stufe trägt rund 70 % des Preises – also baut man sie.
3. **Strom ist der Taktgeber.** Holz → Diesel → Kohle → Öl → Gas → Großblock; jedes Kraftwerk löst ein Problem des vorigen (Platz, Brennstoff, Asche, Leistung). Der Brennstoff kommt aus dem Wald, den man gerade rodet – „Brückentechnologie“.
4. **Nichts ist Deko, alles hat zwei Verwendungen.** Späne, Rinde, Pellets, Asche, Holzkohle, Pyrolysegas: verheizen oder veredeln – das ist die Entscheidung.
5. **Rechnen nur bei Änderungen.** Ein deterministischer Gleichgewichts-Rechner im Core berechnet bei Layout-Änderung Kapazitäten und Strombilanz; zwischen zwei Schichtmeldungen ist der Preis konstant. Keine Item-Simulation, keine Lagerbestände, Offline geschlossen lösbar.

### 0.2 Was sich gegenüber Fassung 1 und dem Review geändert hat

| Thema | Fassung 1 | Review (Fassung 2) | Jetzt (verbindlich) |
|---|---|---|---|
| Bedienung | Tablet-Draufsicht | Ego-Bau | Ego-Bau |
| Skalierung | Losgröße als Kauf (×2 je Rang) | Weltstämme + Konzernstatistik | Weltstämme + Konzernstatistik |
| Pflicht | `o = 0,7` konstant | `o_k` 0,7 → 0,05, werkmuffel > 8 h | `o_k` 0,7 → 0, **werkmuffel > 40 h** |
| Strom | fehlt | Netz, sechs Kraftwerke, Kohle/Öl aus Fundstellen | Netz, sechs Kraftwerke, **alle Brennstoffe aus Holz** (Köhlerei, Presskohle, Pyrolyse, Gasometer) |
| Fundstellen | – | Tagebau, Ölpumpe, Erkundung | **entfallen** |
| Werksleiter | kauft Losgröße | Unternehmensberatung baut aus | **gestrichen** |
| Waldbörse | Druckvorlage | Maschine (Rechenzentrum) | Maschine + **Glücksspiel** (Teil 7) |
| Teile | 5 | 8 | 8 (Teil 5 „Strom und Holz-Brennstoffe“) |

---

## 1. Satisfactory-Abgleich

| Satisfactory | Hier | Begründung |
|---|---|---|
| Förderband Mk1–Mk6 | **übernommen, 4 Stufen** (30/60/120/240 St/s) als globale **Werksnorm** | Austausch Band für Band wäre Klickarbeit ohne Entscheidung. Engpässe entstehen trotzdem, weil Maschinen schneller wachsen (Baureihen, Schichtmodell). |
| Splitter, Merger | **übernommen** (Weiche, Zusammenführung), gleichmäßig teilen, Überlauf an freie Ausgänge | Kern des Verteil-Puzzles (Rinde für Leim, Pellets oder Köhlerofen). |
| Smart/Programmable Splitter | **teilweise:** Überlaufweiche ab P3; **keine** Sortierweiche | „Ein Band = ein Gut“ (Sortenreinheit) vereinfacht Rechner, Darstellung und Fehlersuche. |
| Rezepte mit Raten, Mehrfach-Eingänge, Nebenprodukte | **übernommen** | Mengenverhältnisse erzeugen die Bau-Rätsel. |
| Alternativrezepte | **verschoben** (nach M5.7) | mehr Inhalt, keine neue Mechanik |
| Stromnetz mit Sicherung | **übernommen mit Drosselung statt Sicherung** (User-Entscheidung 6) | Ein Idle-Spiel darf offline nicht stillstehen. |
| Strommasten und Kabel | **nur Kulisse** | Das Werksgelände ist ein Netz; Kabelziehen ist Arbeit ohne Entscheidung. |
| Generatoren verbrauchen lastabhängig | **übernommen** | fair und geschlossen rechenbar |
| Brennstoff-Veredelung (Biomasse, Öl → Fuel) erhöht den Brennwert | **übernommen als Holz-Brennstoffkette** | Köhlern, Pressen, Verflüssigen vervielfachen den Brennwert je Span; das ist der Grund, die Kette zu bauen (Abschnitt 5.3). |
| Übertakten mit Power Shards | **als „Schichtmodell“** 100/150/200/250 %, Leistung ∝ Takt^1,6, ohne Shards; Untertakten erlaubt | Kosten ist der Strom. Name „Übertakten“ ist im Spiel schon belegt (Nanobot-Finale). |
| Ressourcen-Knoten mit Minern | **verworfen** (User-Entscheidung 7) | Holz ist der einzige Rohstoff; Kohle und Öl entstehen im Werk. |
| Rohre, Flüssigkeiten | **verworfen**; Holzöl fährt in Fässern, Pyrolysegas in Flaschenbündeln auf dem Band, Diesel per Tankwagen | Ein zweites Logistiksystem verdoppelt Rechner und Bau-UI. |
| Züge, Lkw, Drohnen | **verworfen**; Lkw sind Darstellung | kompakte Welt, Fahrzeuge gibt es schon |
| Lager/Container als Puffer | **verworfen** | Gleichgewichts-Rechnung kennt keine Puffer; Reststoff-Haufen sind sichtbare Überläufe. |
| Fundamente, Raster, Stapeln, Rampen, Treppen | **übernommen** (4-m-Fundament-Set) | User-Entscheidung 5 |
| Bau-Pistole mit Hotbar, Ghost, „Zoop“ | **übernommen** | User-Entscheidung 1 |
| Abriss mit voller Erstattung | **übernommen** | Ausprobieren ohne Risiko |
| Blaupausen | **übernommen** (Rechteck kopieren, 16 Pläne) + **Musterwerk** je Stufe | späte Stufen sind Wiederholungen |
| Meilensteine im HUB | **als Skill-Pfad „Fabrik“** + Veredelungsstufen | passt zum vorhandenen Skill-Baum |
| Effizienz-Anzeige, Engpass | **übernommen** (Statusleuchte: läuft / fehlt Eingang / Ausgang voll / gedrosselt) | – |
| AWESOME Sink | **ist schon das Spiel**: Verladerampe + Händler | – |

---

## 2. Skalierung und Ökonomie

### 2.1 Weltstämme und Konzernstatistik

Seit M5.5b steht ein Weltbaum für `N = Concession.factor(felled)` Statistik-Bäume, und `Concession.world_rate(S, felled)` liefert die Rate in Weltbäumen. Aus der Simulator-Kurve „aktiv“ (M5.6b, ohne Klick-Anteil):

| Minute | 15 | 20 | 30 | 45 | 55 | 65 | 80 | 95 | 110 | 120 | 125 | 130 (Finale) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S (Bäume/s) | 25 | 75 | 186 | 847 | 9.747 | 6.470 | 1,2e5 | 3,7e5 | 1,9e6 | 4,3e6 | 2,1e7 | 3,9e8 |
| N | 1 | 1 | 3,6 | 16,6 | 57,7 | 171 | 751 | 4.167 | 26.803 | 75.858 | 1,8e5 | 3,0e6 |
| **wS = S / N** | 25 | 75 | 52 | 51 | 169 | 38 | 161 | 88 | 71 | 57 | 114 | 128 (steigt im Finale) |

**Regel:** Alle Kapazitäten im Werk sind **Stämme/s (St/s)**. Ein Los auf dem Band ist **ein Weltstamm**; alle Folgeprodukte sind je Stamm normiert. Die Auslastung einer Stufe ist `u_k = min(1, cap_k / wS)`.

- Der Bedarf liegt ab P2 bei **≈ 60–180 St/s** und wächst nicht mehr. Spitzen fängt man mit Schichtmodell oder einer zusätzlichen Maschine ab.
- Das Spiel-Wachstum (×7,8 Mio.) zeigt das **Losgrößen-Schild** am Werkstor (`rank_sign`): „1 Stamm = 75.858 Bäume (Konzernstatistik)“. Das Los-Modell wechselt automatisch mit N: `lot_rank1` (N < 10), `lot_rank2` (< 100), `lot_rank3` (< 1.000), `lot_rank4` (< 100.000), `lot_rank5`.
- Entfallen: Losgröße als Kauf, `lot_cost_*`, Werksleiter, Assert „14–24 Losgrößen-Käufe“.
- Wachstumsdruck im Werk: (a) eine neue Linie je Stufe, (b) steigender Strombedarf (25 → ≈ 1.000 MW), (c) Rezepte, die knappe Nebenprodukte teilen, (d) Spitzen der Weltbaum-Rate.

### 2.2 Preisformel

```
wS        = Concession.world_rate(S_auto, felled)            # Weltstämme/s, ohne Klick-Anteil
cap_k     = stage_cap[k] aus dem Fluss-Rechner (St/s, Vollast, inkl. Drosselung φ)
u_0 = 1;  u_k = min(1, cap_k / max(wS, 1e-9))  (k = 1 … 8);  u_9 = u_8
ΔP_k      = P_k − P_(k−1)  (P aus refinements, unverändert; P_(−1) = 0)
Preis     = price_mult × Σ_(k=0..L)  ΔP_k × ( o_k + (1 − o_k) × u_k )
o_k       = [—, 0,70, 0,70, 0,55, 0, 0, 0, 0, 0, 0]   # Fremdvergabe je Stufe (geeicht in Teil 1)
Wertschöpfungstiefe (Anzeige) = Preis / (price_mult × P_L)
```

- Stufe k ↔ Veredelung (`refinements`, unverändert): 0 `firewood`, 1 `lumber`, 2 `tropical`, 3 `palmoil`, 4 `co2`, 5 `biomass`, 6 `minerals`, 7 `offsets`, 8 `futures`, 9 `oxygen`.
- **Latch (Schichtmeldung):** `state.factory.u` wird neu berechnet bei jedem Kauf, jeder Werksänderung und jeder vollen 10. Sekunde Spielzeit (`factory.latch_s`). `Simulation.time_to_next_event()` kennt die Schichtmeldung als Ereignisgrenze; zwischen zwei Grenzen ist der Preis konstant, alle geschlossenen Formen (auch P8 → P7) gelten unverändert. Offline: 2 h = 720 Abschnitte; `cap_k` ändert sich offline nicht (offline wird nie gebaut, gekauft oder gewettet), nur `wS`.
- Alle `u = 1` ergibt **bitgleich** den heutigen Preis (Test). Über 100 % gibt es nichts.
- Hand-Stämme gehen nicht in wS ein (sie gehen zum Händler).
- **Gezählt wird die Erzeugung eines Stufenguts**, auch wenn es weiterverarbeitet wird (Bretter zählen für Stufe 1, auch wenn die Tischlerei sie verbraucht). Auf dem Wertpapier-Rückgrat sind die Stufen damit verschachtelt (`u_4 ≤ u_3`).

### 2.3 Werk ist Pflicht (User-Entscheidungen 3 und 8)

Preisanteil **ohne Werk** (alle `u_k = 0` für k ≥ 1) mit den Startwerten von `o_k`, je erreichter Veredelung:

| Veredelung | Bauholz | Tropenholz | Palmöl | CO₂ | Biomasse | Bodenschatz | Biodiv. | Futures | Sauerstoff |
|---|---|---|---|---|---|---|---|---|---|
| Phase | P2 | P3 | P4 | P5 | P6 | P7 | P8 | P9 | P10 |
| Preis ohne Werk | 2,58 | 7,72 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 |
| Anteil | 79 % | 73 % | 61 % | 19 % | 5,7 % | 1,8 % | 0,5 % | 0,2 % | 0,05 % |

- Bis P4 ist das Werk ein spürbarer Zugewinn (+21 % bis +65 %), ab P5 eine Notwendigkeit, ab P7 unverzichtbar. Der Simulator-Lauf „werkmuffel“ erreicht P8 nach gut 20 h und ist nach 40 h nicht fertig (Assert F6, Teil 1).
- **Stellschraube**, falls „werkmuffel“ früher fertig wird: zuerst `o_6..7` senken (bis 0), dann `o_5` (bis 0,05). Reißt dadurch ein Assert der regulären Profile, erst die Musterwerke prüfen (Abschnitt 10.3).
- Keine Strafe, sondern Anzeige als Zugewinn: Chip „Preis je Baum“ zeigt ein Zahnrad und „Werk: +2.400 %“; der Quartalsbericht nennt die „Wertschöpfungstiefe“.

### 2.4 Durchgerechnete Beispiele (Profil „aktiv“, Preise ohne `price_mult`)

**(a) Minute 20, P2, Bauholz:** S = 74,7, N = 1, wS = 74,7. Holzannahme, zwei Bänder Mk1 (je 30), drei Sägewerke (je 20) → cap_1 = 60, u_1 = 0,80. Preis = 1 + 2,25 × (0,7 + 0,3 × 0,8) = **3,115** (95,8 % von 3,25); ohne Werk 2,575 (79,2 %). Strom: 15 MW → ein Heizwerk (20 MW) verheizt 7,5 Späne/s von 120.

**(b) Minute 50, P4, Palmöl-Flächen:** S = 2.246, N = 30,6, wS = 73,4. Bänder Mk2: Entrinder 2 (80), Sägen 4 (80), Leimküche 1, Tischlerei 3 × Tisch (60), Lackiererei 3, Papier 4 (80), Druck Pacht 4 (80) → u_1 = 1, u_2 = 0,82, u_3 = 1. Preis = 1 + 2,25 + 7,35 × (0,7 + 0,3 × 0,82) + 23,7 = **33,90** (98,8 % von 34,3); ohne Werk 24,31 (70,9 %). Strom: 196 MW Maschinen + 1 Köhlerofen (2 MW) → 2 Kohlekraftwerke (300 MW, 66 % Last) verbrennen 8,3 Holzkohle/s; der Köhlerofen macht sie aus 12,4 Spänen/s (von 160, davon 80 fürs Papier). Asche ≈ 4,8/s – genau der Vorrat für CO₂ in P5.

**(c) Minute 105, P8, Biodiversitätspunkte:** S = 1,02e6, N = 13.241, wS = 77,2. P_0..7 = 1 / 3,25 / 10,6 / 34,3 / 112 / 363 / 1.180 / 3.830.
- Alle Linien ≥ 78 St/s: **3.830** (100 %).
- Neue Artenpunkt-Linie fehlt (u_7 = 0), Rest voll: 3.830 − 0,99 × 2.650 = **1.207** (32 %). Halb gebaut: 2.518 (66 %). → Die neueste Stufe zu bauen ist Pflicht im Wortsinn.
- Ganz ohne Werk: **152,2** (4,0 %).

**(d) Finale (P10, ab ≈ 2:06):** wS steigt auf > 1.400 St/s; mit cap_8 = 200: u_8 = 0,14, Preis fällt auf ≈ 15 % des Stufenwerts. Bewusst: P10 hat ohnehin Preisfaktor 0,02, die Finaldauer hängt nicht am Geld; im Finale wird nichts gebaut (`u_9 = u_8`). Ticker: „Werk meldet Überlast. Die Nanobots liefern unaufgefordert.“

### 2.5 Kosten

| Posten | Preis | Anmerkung |
|---|---|---|
| Maschine | `cost_frac × Kosten der Bezugs-Veredelung × 1,10^n` (`cost_frac` 0,03; n = Zahl dieses Typs im Werk) | Bezug: die Veredelung, mit der die Maschine frei wird; bei Freischaltung über einen Fabrik-Knoten die Veredelung derselben Phase |
| Kraftwerk | Heizwerk 40 $, Diesel-Aggregat 3.000 $; sonst `0,05 × Kosten der Veredelung der Phase × 1,25^n` (Großblock 0,10) | Kohle ≈ 52.000 $ (P4), Öl ≈ 27 Mio. $ (P6), Gas ≈ 285 Mio. $ (P7), Großblock ≈ 21 Mrd. $ (P8) |
| Bänder, Weichen, Zusammenführungen, Brücken, Rampen, Lifte | 0 $ | Umbauen soll nichts kosten |
| Fundament | 10 $ | kein Hindernis |
| Abriss | 100 % des zuletzt gezahlten Stückpreises (`base × g^(n−1)`) | Kauf und Abriss exakt symmetrisch |
| Fabrik-Knoten | Abschnitt 7.2 | einmalig |

Erwartung über ein Spiel: 3–12 % aller Ausgaben (Assert F5).

### 2.6 Ausnutzbarkeit (geprüft)

| Versuch | Ergebnis |
|---|---|
| Bauen/Abreißen im Kreis | Kauf = Erstattung exakt symmetrisch → 0 $ |
| Bauen kurz vor der Schichtmeldung | jede Änderung rechnet sofort neu; Zeitpunkt egal |
| Stufe überbauen (u > 1) | gekappt bei 1 |
| Hand-Stämme horten | Wert = Gewicht × N × Preis × 1,25; bei 200 Stämmen spät ≈ 0,1 s Einkommen; früh gewollt |
| Pellets verheizen statt verkaufen | senkt u_5; eine Entscheidung, kein Gewinn |
| Holzkohle aus Stämmen statt aus Spänen | spart Späne, kostet Bretter und Späne der Säge (u_1, u_2 und das Rückgrat sinken) – eine Entscheidung |
| Fake-Solar spammen | 0 Wirkung außer Erfolg |
| Schichtmodell hoch, Strom knapp | φ drosselt alles → Nettoeffekt kann negativ sein (gewollt) |
| Offline | nichts wird gebaut, gekauft oder gewettet; Brennstoff kostet nichts; nur wS ändert sich |
| Producer-Kauf senkt u | Einkommen steigt trotzdem (Steigung o_k × P); Anzeige „Werk am Limit“ |
| Waldbörse-Wette | Erwartungswert negativ, Einsatz gedeckelt, eine offene Wette je Spieler (Abschnitt 8.2) |
| Koop: zwei setzen auf dieselbe Zelle | Host-Reihenfolge, einer gewinnt (`docs/MULTIPLAYER.md` Teil 4) |

---

## 3. Güter und Rezepte

### 3.1 Güter

Alle Mengen je Stamm normiert. „Brennwert“ in MW·s je Einheit; Modelle aus `assets/models/goods/` (Abschnitt 12).

| ID | Name (DE) | Art | entsteht in | Verwendung | Brennwert | Modell |
|---|---|---|---|---|---|---|
| `log` | Stamm | Rohstoff | Holzannahme | Entrinder, Sägewerk, Köhlerofen, Heizwerk | 6 | `good_log` / `lot_rank1–5` |
| `debarked` | Rundholz | Zwischenprodukt | Entrinder | Sägewerk | – | `good_debarked` |
| `bark` | Rinde | Nebenprodukt | Entrinder | Leimküche, Pelletpresse, Köhlerofen, Heizwerk | 2 | `good_bark` |
| `planks` | Bretter | **Stufe 1** | Sägewerk | Tischlerei, Rampe | – | `good_planks` |
| `chips` | Späne (Hackschnitzel) | Nebenprodukt | Sägewerk (2 je Stamm) | Papiermühle, Pelletpresse, Brikettpresse, Köhlerofen, Pyrolyse, Baumschule, Heizwerk | 2 | `good_chips` |
| `glue` | Leim | Zwischenprodukt | Leimküche | Tischlerei | – | `good_glue` |
| `chair` / `table` / `cabinet` | Sitzlösung S-1 / Ablagefläche T-2 / Stauraum-Modul K-3 | Zwischenprodukt | Tischlerei | Lackiererei | – | `good_furniture_chair/_table/_cabinet` |
| `fine_chair` / `fine_table` / `fine_cabinet` | Edelholz-… | **Stufe 2** (Wertgewicht 0,8 / 1,0 / 1,3) | Lackiererei | Rampe | – | `good_fine_furniture` (Größe je Typ) |
| `paper` | Papier | Zwischenprodukt | Papiermühle | Druckerei | – | `good_paper` |
| `lease` | Pachtvertrag | **Stufe 3** | Druckerei (Vorlage Pacht) | Druckerei (CO₂), Rampe | – | `good_securities` (Siegel ocker) |
| `ash` | Asche | Nebenprodukt | Köhlerofen, Heizwerk, Kohlekraftwerk, Großblock | Druckerei (CO₂); später Dünger (M6) | – | `good_ash` |
| `co2cert` | CO₂-Zertifikat | **Stufe 4** | Druckerei (Vorlage CO₂) | Druckerei (Schürfrecht), Rampe | – | `good_securities` (Siegel grün) |
| `pellets` | Pellets | **Stufe 5** | Pelletpresse | Rampe **oder** Heizwerk | 8 | `good_pellets` |
| `charcoal` | Holzkohle | Brennstoff | Köhlerofen | Kohlekraftwerk, Großblock, Brikettpresse, Pyrolyse, Druckerei (Schürfrecht) | 24 | `good_charcoal` |
| `briquettes` | Presskohle | Brennstoff | Brikettpresse | Kohlekraftwerk, Großblock | 40 | `good_briquettes` |
| `mining_right` | Schürfrecht | **Stufe 6** | Druckerei (Vorlage Schürfrecht) | Druckerei (Artenpunkt), Rampe | – | `good_securities` (Siegel schwarz) |
| `wood_oil` | Holzöl | Brennstoff | Pyrolyse-Anlage | Ölkraftwerk | 60 | `good_wood_oil` |
| `raw_gas` | Pyrolyse-Rohgas | Nebenprodukt | Pyrolyse-Anlage (Seite) | Gasometer; sonst Fackel | – | `good_gas_bottles` (Kappen grau) |
| `pyrogas` | Pyrolysegas | Brennstoff | Gasometer | Gasturbine | 40 | `good_gas_bottles` |
| `seedling` | Ausgleichssetzling | Zwischenprodukt | Ausgleichsbaumschule | Druckerei (Artenpunkt) | – | `good_seedling` |
| `species_pt` | Biodiversitätspunkt | **Stufe 7** | Druckerei (Vorlage Artenpunkt) | Waldbörse, Rampe | – | `good_securities` (Siegel türkis) |
| `future` | Regenwald-Future (und Sauerstofflizenz) | **Stufe 8 (und 9)** | Waldbörse | Rampe | – | `good_future` |
| `diesel` | Diesel | Brennstoff, **nicht auf Bändern** | Tankstelle (Liefervertrag) | Diesel-Aggregat | 20 | Tankwagen `tanker_truck` |

**Wertgewicht:** Nur die Möbel haben unterschiedliche Gewichte (Stufe 2 zählt `Σ Rate × Gewicht`). Alle übrigen Stufengüter zählen 1,0.

### 3.2 Rezepte

Raten in Ausgabe-Einheiten/s bei Baureihe I und Schichtmodell 100 %. Baureihe II/III: ×2/×4 Rate und ×2/×4 Leistung. Schichtmodell s: Rate ×s, Leistung ×s^1,6. „Automatik je Eingangsgut“: Die Maschine wählt das Rezept nach dem Gut am Eingang.

| Rezept | Maschine | Eingang je Einheit | Ausgang je Einheit | Rate | MW | frei mit |
|---|---|---|---|---|---|---|
| Entrinden | Entrinder | 1 `log` | 1 `debarked` + 1 `bark` (Seite) | 40 | 4 | Tropenedelholz (P3) |
| Sägen | Sägewerk | 1 `log` **oder** 1 `debarked` | 1 `planks` + 2 `chips` (Seite) | 20 | 5 | Bauholz (P2) |
| Leim kochen | Leimküche | 1 `bark` | 1 `glue` | 20 | 6 | P3 |
| Stuhl | Tischlerei | 1 `planks` + 0,10 `glue` (in_2) | 1 `chair` | 30 | 6 | P3 |
| Tisch | Tischlerei | 1 `planks` + 0,25 `glue` | 1 `table` | 20 | 6 | P3 |
| Schrank | Tischlerei | 1 `planks` + 0,50 `glue` | 1 `cabinet` | 12 | 6 | P3 |
| Lackieren (Automatik) | Lackiererei | 1 Möbel | 1 Edel-Möbel gleichen Typs | 20 | 8 | P3 |
| Papier | Papiermühle | 1 `chips` | 1 `paper` | 20 | 20 | Palmöl-Flächen (P4) |
| Vorlage Pacht | Druckerei | 1 `paper` | 1 `lease` | 20 | 10 | P4 |
| **Köhlern** (Automatik) | Köhlerofen | 1,5 `chips` **oder** 1,5 `bark` **oder** 0,5 `log` | 1 `charcoal` + 0,1 `ash` (Seite) | 10 | 2 | Fabrik-Knoten Köhlerei (P4) |
| Vorlage CO₂ | Druckerei | 1 `lease` + 0,05 `ash` (in_2) | 1 `co2cert` | 20 | 10 | CO₂-Zertifikate (P5) |
| **Brikettieren** | Brikettpresse | 1 `charcoal` + 0,5 `chips` (in_2) | 1 `briquettes` | 20 | 6 | Fabrik-Knoten Presskohle (P5) |
| Pellets | Pelletpresse | 0,5 `bark` + 0,5 `chips` (in_2) | 1 `pellets` | 20 | 15 | Biomasse (P6) |
| **Pyrolyse** (Automatik) | Pyrolyse-Anlage | 1 `charcoal` **oder** 4 `chips` | 1 `wood_oil` + 1 `raw_gas` (Seite) | 10 | 20 | Fabrik-Knoten Holzverflüssigung (P6) |
| Vorlage Schürfrecht | Druckerei | 1 `co2cert` + 0,10 `charcoal` | 1 `mining_right` | 20 | 10 | Bodenschatzrechte (P7) |
| **Gas reinigen** | Gasometer | 1 `raw_gas` | 1 `pyrogas` | 20 | 2 | Fabrik-Knoten Pyrolysegas-Verstromung (P7) |
| Setzlinge pressen | Ausgleichsbaumschule | 1 `chips` | 1 `seedling` | 20 | 6 | Biodiversitätspunkte (P8) |
| Vorlage Artenpunkt | Druckerei | 1 `mining_right` + 0,25 `seedling` | 1 `species_pt` | 20 | 10 | P8 |
| Terminhandel | Waldbörse | 1 `species_pt` | 1 `future` | 40 | 150 | Regenwald-Futures (P9) |

**Warum diese Zuschnitte:**
- **Wertpapier-Rückgrat:** Pacht → CO₂ → Schürfrecht → Artenpunkt → Future. Jede späte Stufe ist das vorige Papier plus **eine neue Zutat** aus einem anderen Teil des Werks (Asche aus Köhlerei und Kraftwerk, Holzkohle aus dem Köhlerofen, Setzlinge aus Spänen, Rechenleistung aus dem Netz). Das ist je Stufe ein kleiner, eigener Umbau – und die Satire steckt in der Zutat: Zertifikate aus Asche, Schürfrechte gedeckt durch selbst gebrannte Kohle („Bodenschatz aus eigener Herstellung“), Artenpunkte aus gepresstem Sägemehl.
- **Möbelrezepte:** Stuhl ist maschinen-effizient (24 Wert/s je Tischlerei), aber bretter-ineffizient (0,8 je Brett → Stufe 2 höchstens 80 %, wenn nur Stühle). Schrank ist bretter-effizient (1,3), aber langsam und leimhungrig. Optimal ist Tisch oder ein Stuhl/Schrank-Mix.
- **Nebenprodukt-Bilanz je Stamm bei Vollausbau** (alle `u = 1`, Tische): Rinde 1 = Leim 0,25 + Pellets 0,5 + **0,25 frei**; Späne 2 = Papier 1 + Pellets 0,5 + Setzlinge 0,25 + **0,25 frei**; davon gehen 0,15 Span-Äquivalent in die Holzkohle fürs Schürfrecht. Es bleiben **≈ 0,35 Span-Äquivalent je Stamm** für den Strom (Abschnitt 5.4). Früh (P2–P5) sind Späne im Überfluss, ab P6/P8 werden sie knapp – genau dann kommen Pyrolyse und Großblock.
- **Finale:** Die Sauerstofflizenz (Stufe 9) erzeugt die Waldbörse ohne Umbau mit (`u_9 = u_8`): „Lizenzen werden direkt aus Futures abgeleitet.“

---

## 4. Bauteile und Bau-Mechanik

### 4.1 Bauteile

Raster 2 m. Ports aus den Manifesten (Front +Y; `in` hinten, `out_main` vorn, `out_side` rechts, `in_2` links hinten bei (−X/2, −1, 0,8)); der Validator prüft die Ports in `balance.json` gegen die Manifest-Empties (Abschnitt 9.5).

| ID | Name | Felder | Ports | Strom | Durchsatz (BR I) | frei mit | Modell |
|---|---|---|---|---|---|---|---|
| `intake` | Holzannahme | 2 × 2 | out_main, out_left, out_side | 0 | Quelle `log` = wS (mehrere Annahmen teilen wS) | Start (1. gratis, weitere 1.000 $) | `factory/intake` |
| `dock` | Verladerampe | 2 × 1 | in (+ `truck`) | 0 | Senke, je Rampe 2 × Bandstufe | Bauholz | `factory/dock` |
| `belt` | Förderband gerade/Kurve | 1 × 1 | in, out_main | 0 | Werksnorm 30/60/120/240 | Bauholz | `belt_straight`, `belt_curve` |
| `splitter` | Weiche | 1 × 1 | in, out_main, out_left, out_side | 0 | gleichmäßig, Überlauf | Bauholz | `splitter` |
| `merger` | Zusammenführung | 1 × 1 | in, in_left, in_side, out_main | 0 | gleichmäßig, nur gleiches Gut | Bauholz | `merger` |
| `splitter_overflow` | Überlaufweiche | 1 × 1 | wie Weiche | 0 | Vorrang geradeaus | P3 (Fabrik) | `splitter_overflow` |
| `bridge` | Bandbrücke | 1 × 1 | in/out_main unten, in_upper/out_upper oben (1,8 m) | 0 | je Richtung Bandstufe | P3 | `bridge` |
| `belt_ramp` | Bandrampe (+1 m) | 1 × 2 | in 0,8 m, out_main 1,8 m | 0 | Bandstufe | P3 (Betonwerk) | `belt_ramp` |
| `belt_lift` | Bandlift (+5 m) | 1 × 1 | in 0,8 m, out_main 5,8 m | 0 | Bandstufe | P5 (Etagenbau) | `belt_lift` |
| `debarker` | Entrinder | 1 × 2 | in, out_main, out_side | 4 MW | 40 | P3 | `debarker` |
| `sawmill` | Sägewerk | 2 × 2 | in, out_main, out_side | 5 MW | 20 | P2 | `sawmill` |
| `glue_kitchen` | Leimküche | 2 × 2 | in, out_main | 6 MW | 20 | P3 | `glue_kitchen` |
| `carpentry` | Tischlerei | 2 × 2 | in (Bretter), in_2 (Leim), out_main | 6 MW | 30/20/12 | P3 | `carpentry` |
| `paint` | Lackiererei | 2 × 2 | in, out_main | 8 MW | 20 | P3 | `paint` |
| `pulp` | Papiermühle | 2 × 2 | in, out_main | 20 MW | 20 | P4 | `pulp` |
| `print` | Druckerei | 2 × 2 | in, in_2 (Zutat), out_main | 10 MW | 20 | P4 | `print` |
| `charcoal_kiln` | Köhlerofen | 2 × 2 | in, out_main (Holzkohle), out_side (Asche) | 2 MW | 10 | P4 (Köhlerei) | `power/charcoal_kiln` |
| `briquette_press` | Brikettpresse | 2 × 2 | in (Holzkohle), in_2 (Späne), out_main | 6 MW | 20 | P5 (Presskohle) | `power/briquette_press` |
| `pellet` | Pelletpresse | 2 × 2 | in (Rinde), in_2 (Späne), out_main | 15 MW | 20 | P6 | `pellet` |
| `pyrolysis_plant` | Pyrolyse-Anlage („Holzverflüssigung“) | 3 × 3 | in, out_main (Holzöl), out_side (Rohgas; ohne Abnehmer Fackel) | 20 MW | 10 | P6 (Holzverflüssigung) | `power/pyrolysis_plant` |
| `gas_holder` | Gasometer | 2 × 2 | in, out_main | 2 MW | 20 | P7 (Pyrolysegas-Verstromung) | `power/gas_holder` |
| `nursery` | Ausgleichsbaumschule | 2 × 2 | in, out_main | 6 MW | 20 | P8 | `nursery` |
| `bourse` | Waldbörse (Rechenzentrum) | 3 × 3 | in, out_main | 150 MW | 40 | P9 | `bourse` (+ Kulisse `trading_terminal`, `ticker_board`, `bull_stump`, `bear_log`) |
| `fuel_bunker` | Diesel-Tanklager | 2 × 2 | Tankwagen am Empty `truck`; **kein Band** | 0 | versorgt alle Diesel-Aggregate bis zur Vertragsmenge | P3 (Diesel I) | `power/fuel_bunker` |
| `power_*` | Kraftwerke | Abschnitt 5.2 | in, out_side (Asche, wo vorhanden) | – | – | Abschnitt 5.2 | `power/power_*` |
| `transformer_box`, `grid_panel`, `power_pole_*` | Trafo, Netzleitstand, Masten | 1 × 1 / frei | – | – | Kulisse und Anzeige | P2 | vorhanden |
| `solar_panel_fake` | „Unser Beitrag“ | frei | – | +0,0003 MW | Kulisse | P6 (Fabrik) | vorhanden |
| `status_beacon` | Statusleuchte (automatisch auf jeder Maschine) | – | – | – | Anzeige | – | `status_beacon` |

Deko ohne Spielwirkung: `charcoal_mound` (Erdmeiler, raucht ab dem Kauf der Köhlerei am Werkstor: „Tradition seit der Rodung“), Bauzaun `site_fence_*`, Losgrößen-Schild `rank_sign`, Engpass-Schild `bottleneck_sign`.

**Nebenprodukte blockieren nie:** Ein Seitenausgang ohne Abnehmer kippt auf den Reststoff-Haufen (`residue_pile_1–3`); das Rohgas der Pyrolyse brennt an der Fackel ab („Pyrolysegas wird thermisch entsorgt“). **Hauptausgänge blockieren:** Ohne Abnehmer produziert die Maschine nichts – Status „Ausgang voll“.

### 4.2 Raster und Gelände

- **Werksraster 2 m** (Maschinen, Bänder). **Fundamente 4 m** = 2 × 2 Werksfelder, an geraden Feldkoordinaten (`foundation_4x4`).
- **Werksgelände** (Raster, Kompass-Marke, Bauzaun, Tor, Losgrößen-Schild): I 24 × 24 Felder (48 × 48 m) ab P2, II 36 × 36 (72 m) ab P5, III 48 × 48 (96 m) ab P7 (seit Teil 1 geeicht: 40 / 64 / 72 Felder = 80 / 128 / 144 m). Lage östlich des Basislagers im **Betriebsgelände** (12.000-Bäume-Zone ohne Nachwuchs).
- **Vermessung (Teil 3, `tools/factory_site.gd`, Seed 20261128):** Südwest-Ecke des Rasters bei **Welt x 88, z 40** (`FactoryVisual.SITE_ORIGIN`), 17 m östlich des Flugfelds (x 53 … 71), südlich bündig mit dem Holzlager; Feld (x, y) liegt bei (88 + 2x, 40 − 2y), die Werks-Front +y zeigt nach Norden (−z). Gemessen im 2-m-Raster: 80 m-Gelände Höhe 0,0 … 0,2 m, Steigung ≤ 0,4°, baumfrei ab Rang 7.712; 128 m: 0,0 … 1,0 m, ≤ 1,5°, ab 10.383; 144 m: 0,0 … 1,3 m, ≤ 1,7°, ab 11.979 Weltbäumen – alle drei unter der Grenze des Betriebsgeländes (12.000), kein Wasser, keine Überschneidung mit Parkplatz, Flugfeld, Siedlung oder Zufahrt. Verworfen: x 84 (größte Stufe ragt mit Rang 12.556 aus dem Betriebsgelände) und x 90 … 100 (dito). Auf dem größten Gelände liegen keine Stümpfe, Steine und kein Gras (`FactoryVisual.in_site`); ein Bauteil erscheint erst, wenn die Rodung seinen Platz erreicht hat.
- **Obergrenzen:** 1.000 Werks-Entitäten (jede Bandzelle zählt), 1.200 Fundamente, 16 Blaupausen à 128 Entitäten. Vollausbau P9 für 180 St/s: ≈ 35 Maschinen, 6–8 Kraftwerke, ≈ 450 Bandzellen → ≈ 750 Zellen im Gelände III (2.304 Felder).

### 4.3 Ebenen, Fundamente, Etagen

- Ebene 0 = planierter Boden (Bandhöhe 0,8 m). Fundament: Oberkante +1,0 m → Bandhöhe 1,8 m; Übergang mit `belt_ramp`.
- **Etage:** Fundament auf Stützen (`foundation_support`) oder Wänden 5 m über dem darunterliegenden; `belt_lift` hebt um 5 m. Höchstens 3 Etagen.
- Auf dem planierten Werksgelände sind Fundamente **Kür**: Sie lohnen sich am Hang (`foundation_4x4_skirt` gleicht bis 2 m aus), für Etagen, wenn das Gelände voll ist (ab ≈ P7), und für die Optik.

### 4.4 Planieren

- Werkzeug: **Bulldozer** (P3) im Bau-Modus „Planieren“: glättet Geländezellen (2-m-Raster) auf eine Zielhöhe und räumt Stümpfe und Steine. Zu Fuß nur mit dem Schaufel-Gag (`shovel`): „Planieren von Hand: 0,01 m²/s – Bulldozer empfohlen“.
- **Nur im Betriebsgelände** (die Nachwuchs-Mathematik der Plantage bleibt rein, `docs/MULTIPLAYER.md` R6). Speicherung: Höhen-Deltas als int16 (cm) je bearbeiteter 2-m-Zelle, chunkweise mit Revision; „gesäubert“ als Rechteck-Liste.
- Werksgelände I ist bei Spielbeginn eben; II/III brauchen Planieren oder Fundamente.

### 4.5 Bedienung (Ego, User-Entscheidung 1)

B Bau-Modus · 1–9 Hotbar (Bauteil-Gruppen, Mausrad blättert) · Ghost rastet ein, Koralle mit Grund-Icon bei ungültig · R drehen · Linksklick setzen · **Halten + Ziehen: Bänder als L-Pfad, Fundamente als Fläche („Zoop“, ≤ 16 × 16)** · Rechtsklick / X abreißen (Halten: Rechteck) · Q Pipette · E an Maschine: Karte mit Rezept, Schichtmodell, Status, Raten, Abriss · Strg+Z rückgängig (clientseitig, 9.1) · Strg+C/V Blaupause · Knopf „Musterwerk“ in der Hotbar · Tab bleibt Skill-Baum. Im Bau-Modus zeigt ein Overlay Raster, Flussrichtung und Status-Farben; Zahlen nur auf der E-Karte. Alles mit Form und Icon, nicht nur Farbe.

### 4.6 Musterwerk und Blaupausen

- **Musterwerk** je Veredelungsstufe in `balance.json` (`factory.blueprints`) in zwei Größen: „Grundausbau“ (≈ 60 St/s, Werksnorm der Stufe) und „Vollausbau“ (≥ 150 St/s mit der Baureihe der Phase), **jeweils mit eigener Stromversorgung** (Kraftwerke und Brennstoffkette der Phase). Absichtlich brav, mit Anschlusspunkten für die nächste Stufe. Setzt nur auf freie Felder, ersetzt nie etwas; fehlende Fläche oder fehlendes Geld → Ablehnung mit Grund. **Nur vor Ort** (Knopf in der Hotbar, Spieler auf dem Werksgelände).
- **Eigene Blaupausen:** Rechteck kopieren, benennen, bis 16 speichern; Einsetzen kostet die Summe der Teile. Blaupausen gehören dem Konzern (im Koop geteilt).
- Es gibt **keinen Werksleiter** und keine Automatik, die selbst ausbaut (User-Entscheidung 9). Übergangsregel nur für Teil 1–3 siehe Abschnitt 11.

---

## 5. Strom und Holz-Brennstoffe

### 5.1 Netz

- **Ein Netz je Werksgelände.** Alles auf dem Gelände ist angeschlossen; Masten (`power_pole_wood`, ab Großblock `power_pole_steel`), Trafos und Freileitungen sind Kulisse. Der **Netzleitstand** (`grid_panel`) am Werkstor zeigt die Last mit Zeiger und Lampen.
- **Bilanz** (im Fluss-Rechner, bei Vollast): Bedarf `D = Σ Maschinen-MW × Schicht^1,6 × Baureihe`, Angebot `A = Σ Kraftwerk-MW × min(1, Brennstoffzulauf / Volllastbedarf)`.
- **Drosselung statt Sicherung** (User-Entscheidung 6): `φ = min(1, A / D)`; alle Maschinen laufen mit `φ × Rate`. Anzeige: Chip „Netzlast 112 % – Werk drosselt auf 89 %“, Statusleuchten blau, Ticker „Netzstabilität wird durch Lastverzicht gewährleistet.“
- Kraftwerke verbrennen **lastabhängig**: Bei `D < A` sinkt der Verbrauch anteilig (Asche ebenso).
- Bänder, Weichen, Rampen, Annahme und Tanklager brauchen keinen Strom.

### 5.2 Kraftwerke (Reihe nach User-Entscheidung 7)

Verbrauch bei Volllast = MW / Brennwert; Asche 0,02 je MW·s bei Holz- und Kohlefeuerung.

| ID (Modell vorhanden) | Name | Felder | MW | Brennstoff bei Volllast (Automatik je Eingangsgut) | Asche | frei mit | Rolle |
|---|---|---|---|---|---|---|---|
| `power_wood` | Heizwerk „100 % Holz aus der Region“ | 2 × 2 | 20 | `chips`/`bark` 10/s, `log` 3,3/s, `pellets` 2,5/s | 0,4/s | Bauholz (P2) | Start; verheizt, was man veredeln könnte |
| `power_diesel` | Diesel-Aggregat | 1 × 2 | 30 | `diesel` 1,5/s aus dem Tanklager, **kein Band** | – | P3 + Diesel-Liefervertrag | kompakt, kein Brennstoffband; gedeckelt durch den Vertrag |
| `power_coal` | Kohlekraftwerk „Brückentechnologie seit 1890“ | 4 × 3 | 150 | `charcoal` 6,25/s oder `briquettes` 3,75/s | 3/s | P4 + Köhlerei | erste Großleistung; liefert Asche für CO₂ |
| `power_oil` | Ölkraftwerk | 4 × 3 | 250 | `wood_oil` 4,2/s | – | P6 + Holzverflüssigung | mehr Leistung, keine Asche |
| `power_gas` | Gasturbine „Übergangsweise sauber“ | 3 × 3 | 300 | `pyrogas` 7,5/s | – | P7 + Pyrolysegas-Verstromung | verwertet, was vorher abgefackelt wurde |
| `power_megablock` | Großblock „Energiepartner des Waldes“ | 6 × 5 | 1.500 | `briquettes` 25/s oder `charcoal` 41,7/s (Wirkungsgrad ×1,5) | 30/s | P8 + Großblock | Finale der Reihe, kompakt je MW, aber brennstoffhungrig; Skyline aus der Luft |

Diesel-Liefervertrag (Tankstelle der Werkssiedlung, Tankwagen zum Tanklager): I 6 Diesel/s (4 Aggregate), II 15/s, III 30/s.

**Brennstoff-Logik in einem Satz:** Holz ist gratis, aber verbraucht, was man veredeln könnte; Diesel braucht kein Band, ist aber gedeckelt; Holzkohle liefert Asche (für CO₂) und deckt Schürfrechte; Holzöl und Pyrolysegas holen aus jedem Span das Meiste heraus und sind „sauber“ im Sinne von „ohne Asche“ – wer ganz auf Öl und Gas umstellt, hat keine Asche mehr für CO₂-Zertifikate und muss einen Köhlerofen oder ein Kohlekraftwerk am Netz lassen. Pointe: „Für die Zertifikate brauchen wir die Kohle.“

### 5.3 Die Holz-Brennstoffkette (Köhlerei, Presskohle, Pyrolyse)

| Stufe | Maschine | Eingang → Ausgang | Brennwert je Span-Äquivalent | Satire |
|---|---|---|---|---|
| roh | Heizwerk | Span/Rinde direkt | 2 MW·s | „100 % Holz aus der Region. Die Region sind wir.“ |
| P4 Köhlerei | Köhlerofen | 1,5 Späne → 1 Holzkohle (+ 0,1 Asche) | 16 | „Kohlevorkommen im eigenen Ofen erschlossen.“ |
| P5 Presskohle | Brikettpresse | 1 Holzkohle + 0,5 Späne → 1 Presskohle | 20 (Kohlekraftwerk) / 30 (Großblock) | „Presskohle – fossil im Abgang.“ |
| P6 Holzverflüssigung | Pyrolyse-Anlage | 1 Holzkohle → 1 Holzöl + 1 Rohgas | 40 (nur Öl) / 67 (Öl + Gas) | „Synthetisches Rohöl aus nachwachsenden Quellen.“ |
| P7 Pyrolysegas | Gasometer | 1 Rohgas → 1 Pyrolysegas | (Teil der 67) | „Pyrolysegas – übergangsweise.“ |

- Wie in Satisfactory (Blätter → Biomasse, Öl → Fuel) **vervielfacht die Veredelung den Brennwert**; das ist der Grund, die Kette zu bauen. Die Zahlen sind Spielwerte, keine Physik.
- **Platz gegen Späne:** Pyrolyse + Ölkraftwerk + Gasometer + Gasturbine holen am meisten aus jedem Span, brauchen aber vier Maschinentypen und viel Fläche. Der Großblock ist kompakt, braucht aber rund doppelt so viele Späne je MW. Das ist die späte Bau-Entscheidung.
- Der Köhlerofen nimmt auch **Stämme** (0,5 je Holzkohle): spart Späne, kostet Bretter und die Späne der Säge (Abschnitt 2.6).

### 5.4 Strombedarf je Phase (Musterwerk für 100 St/s, BR I, Schicht 100 %)

| Phase | neu hinzu (Anzahl × MW) | Summe MW | gedeckt durch | Brennstoffbilanz |
|---|---|---|---|---|
| P2 | Sägewerk 5 × 5 | 25 | 2 Heizwerke (40) | 12,5 Späne/s von 200 |
| P3 | Entrinder 3 × 4, Leim 2 × 6, Tischlerei 5 × 6, Lack 5 × 8 | 119 | 4 Diesel (120) **oder** 6 Heizwerke | Diesel I reicht genau; 6 Heizwerke = 60 Späne/s |
| P4 | Papier 5 × 20, Druck 5 × 10, Köhlerofen 2 × 2 | 273 | 2 Kohlekraftwerke (300) | Holzkohle 11,4/s aus 17 Spänen/s; Späne: 100 Papier + 17 → 83 frei |
| P5 | Druck CO₂ 5 × 10, Brikettpresse 1 × 6 | 329 | 3 Kohlekraftwerke (450) oder 2 + Diesel | Asche ≈ 7/s ≥ Bedarf 5/s |
| P6 | Pelletpresse 5 × 15, Pyrolyse 1 × 20 | 424 | 2 Kohle + 1 Öl (550) | Späne 150 + Brennstoff von 200, Rinde 75 von 100 |
| P7 | Druck Schürfrecht 5 × 10, Gasometer 1 × 2 | 476 | + 1 Gasturbine (850) | Holzkohle +10/s fürs Schürfrecht |
| P8 | Baumschule 2 × 6, Druck Artenpunkt 5 × 10 | 538 | wie P7, Großblock vorbereitet | Späne ≈ 190 von 200 – Heizwerke müssen weg |
| P9 | Waldbörse 3 × 150 | ≈ 990 | Großblock (Presskohle) **oder** Öl + Gas | frei ≈ 35 Span-Äquivalent/s: Großblock braucht ≈ 33, Öl + Gas ≈ 15 |

Mit Schichtmodell und Spitzen (×1,8) verdoppelt sich der Bedarf – genau der Spielraum, den der nächste Kraftwerkstyp liefert. Assert F2 prüft, dass das Gesamt-Musterwerk P9 seinen Strom vollständig aus dem eigenen Holz (plus Diesel-Vertrag) deckt.

### 5.5 Fake-Solar

`solar_panel_fake`, 1 $, frei ab P6 („Nachhaltigkeitsoffensive“). Liefert 0,0003 MW (mittags; nachts 0). Wirkung: Quartalsbericht-Zeile „Anteil erneuerbarer Energien: 0,00003 %“, Erfolg „Energiewende“, Ticker „Konzern investiert in Zukunftstechnologie (1 Stück)“. Mehrere setzen geht; der Erfolg zählt sie. Keine weitere Wirkung. Es gibt keine echten Erneuerbaren.

---

## 6. Bänder, Logistik und der Fluss-Rechner

### 6.1 Regeln

- **Werksnorm** (Bandstufe, global): Mk1 30 St/s (P2), Mk2 60 (P3), Mk3 120 (P5), Mk4 240 (P7). Optisch: gleiche Modelle, Farbstreifen und Scroll-Tempo je Stufe.
- **Sortenreinheit:** Ein Band trägt genau ein Gut. Zusammenführungen nehmen nur gleiche Güter; der Ghost zeigt sonst „Sortenreinheit ist Konzernvorgabe“ in Koralle.
- **Weiche:** teilt gleichmäßig auf alle angeschlossenen Ausgänge; nimmt ein Ausgang weniger ab, geht der Rest an die anderen. **Überlaufweiche:** erst geradeaus, Rest zu den Seiten. **Zusammenführung:** gleichmäßiger Anteil je Eingang, wenn der Ausgang begrenzt.
- **Maschinen mit zwei Eingängen** arbeiten im Rezeptverhältnis; der knappere Eingang begrenzt (Status „fehlt Eingang: Leim“).
- **Automatik je Eingangsgut** (Heizwerk, Köhlerofen, Pyrolyse, Lackiererei, Kraftwerke): Das Rezept folgt dem Gut am Eingang; ein Band = ein Gut, also ein Rezept je Maschine.

### 6.2 Fluss-Rechner (`src/core/factory_flow.gd`)

Rechnet den **Gleichgewichtszustand bei Vollast** (Quellen unbegrenzt), nur bei Layout-, Rezept-, Schicht- oder Stufenänderung und beim Laden.

1. **Graph** aus dem Layout: Knoten = Bauteile mit Ports, Kanten = Bandverbindungen (Bandzellen zu Ketten mit Kapazität zusammengefasst). Ganzzahlige Zellen, Knoten-IDs nach `(Ebene, y, x)` sortiert.
2. **Rückwärts „Aufnahme“:** von Senken (Rampen, Kraftwerke, Fackel, Spill-Seitenausgänge) aufwärts die maximal abnehmbare Rate je Kante (Band-Kapazität, Maschinenrate × Verhältnis, blockierende Hauptausgänge).
3. **Vorwärts „Verteilung“:** von Quellen (Annahmen) in fester topologischer Reihenfolge (Zyklen per Knoten-ID aufgebrochen) mit Weichen-Semantik; Maschinenausgang = min(Rate × φ, knappster Eingang / Verhältnis, Aufnahme des Hauptausgangs).
4. Schritte 2–3 wiederholen, bis die größte Änderung < 1e-9 ist, höchstens 32-mal.
5. **Strom-Schleife außen:** φ = 1 starten; Bedarf und Angebot (Brennstoff hängt vom Fluss ab, z. B. Holzkohle vom Köhlerofen, der Späne vom Sägewerk bekommt) rechnen; φ = min(1, A/D); höchstens 16 Runden, φ nimmt monoton ab (größter Fixpunkt).
6. **Ausgabe:** `stage_cap[0..9]` (St/s, Möbel wertgewichtet), Rate und Status je Maschine, Engpass der neuesten Stufe, Strom D/A/φ, Brennstoff- und Nebenproduktbilanz, Spill und Fackel je Maschine, Warnungen.

Budget: ≤ 1.000 Zellen-Entitäten → geschätzt 5–20 ms in GDScript, nur bei Änderung. Liegt es darüber, wird nur der zusammenhängende Teilgraph der geänderten Zelle neu gerechnet. Feste Reihenfolge, `float` (double), keine Hash-Iteration über Dictionaries.

Tests (`test_factory_flow.gd`): leeres Werk → 0; Annahme → Säge → Rampe = 20; zwei Sägen hinter einer Weiche = 30 (Band Mk1); Überlaufweiche füllt geradeaus zuerst; Tischlerei mit zu wenig Leim begrenzt exakt im Verhältnis; Stuhl-Werk deckelt Stufe 2 bei 0,8 je Stamm; Nebenprodukt ohne Abnehmer blockiert nicht, Hauptprodukt ohne Rampe = 0; Heizwerk mit eigenen Spänen trägt sich selbst (Fixpunkt); Köhlerofen → Kohlekraftwerk versorgt die Säge, die ihm die Späne liefert (Fixpunkt); Pyrolyse ohne Gasometer fackelt ab und blockiert nicht; Öl-/Gas-only-Werk hat CO₂ = 0 (keine Asche); Drosselung φ exakt; Schleifen ohne Absturz; Drehung des Layouts um 90° und Verschiebung ändern nichts (Spiegelung entfällt, es gibt keine gespiegelte Platzierung, siehe PLAN-Änderungslog 2026-11-28 Teil 1, Review-Funde); sich selbst speisende Kette mit vielen leeren Sägen landet auf einem Fixpunkt; zweimal gerechnet bitgleich.

---

## 7. Freischalt-Zeitplan, Skill-Pfad „Fabrik“ und Verzahnung

### 7.1 Zeitplan (Minuten aus `build/sim`, Profil „aktiv“, M5.6b-Stand; mit Werk +3 bis +6 %)

| Zeit | Ereignis | Werk & Strom neu | Fabrik-Pfad (Knoten) | `o_k` der neuen Stufe |
|---|---|---|---|---|
| 0:00 | Zahnstocher, Händler | Holzhändler, Trage 3 | Tragegurt | – |
| 4:00 | P1 Tagelöhner | – | Handkarren, Abholservice (≈ 9 min) | – |
| 14:30 / 15:30 | P2 / **Bauholz** | Holzannahme, Sägewerk, Band Mk1, Weiche, Zusammenführung, Rampe, **Heizwerk** | Werksnorm I (gratis) | 0,70 |
| 32:00 / 32:45 | P3 / **Tropenedelholz** | Entrinder, Leimküche, Tischlerei, Lackiererei; **Diesel** (Tanklager) | Werksnorm II, Überlaufweiche, Betonwerk, Schichtmodell 150 %, Diesel I | 0,70 |
| 42:40 / 44:15 | P4 / **Palmöl-Flächen** | Papiermühle, Druckerei (Pacht), **Köhlerofen + Kohlekraftwerk** | Köhlerei, Diesel II, Blaupausen | 0,70 |
| 61:10 / 61:30 | P5 / **CO₂-Zertifikate** | Druck-Vorlage CO₂ (Asche!), **Brikettpresse** | Werksnorm III, Werksgelände II, Baureihe II, Presskohle, Etagenbau, Schichtmodell 200 %, Fernwartung, Diesel III | 0,40 |
| 76:00 / 77:45 | P6 / **Biomasse** | Pelletpresse, **Pyrolyse + Ölkraftwerk** (Rohgas an der Fackel) | Holzverflüssigung, Nachhaltigkeitsoffensive | 0,15 |
| 88:50 / 90:15 | P7 / **Bodenschatzrechte** | Druck-Vorlage Schürfrecht (Holzkohle!), **Gasometer + Gasturbine** | Werksnorm IV, Werksgelände III, Pyrolysegas-Verstromung, Schichtmodell 24/7 | 0,04 |
| 101:00 / 103:15 | P8 / **Biodiversitätspunkte** | Ausgleichsbaumschule, Druck-Vorlage Artenpunkt, **Großblock** | Baureihe III, Großblock | 0,01 |
| 111:50 / ≈ 119:30 | P9 / **Regenwald-Futures** | Waldbörse (150 MW je Stück); Händlerpult (Glücksspiel, Teil 7) | – | 0,00 |
| 126:20 | P10 Finale | nichts zu bauen; Sauerstofflizenz kommt aus der Waldbörse | – | 0,00 |

Abstände zwischen Bauaufgaben: 17 / 11 / 18 / 15 / 14 / 12 / 13 / 14 min – kein Loch länger als 18 min, keine Bauaufgabe im Finale.

**Die ersten 40 Minuten:** erster Baum mit dem Zahnstocher und Stämme zum Händler (Pflicht, einziges Einkommen) → Werkzeug-Leiter, Tagelöhner, Tragegurt → Abholservice (≈ 9 min, „Tragen ist jetzt freiwillig, +25 % bei Direktanlieferung“) → Bauholz (15:30): Toast „Sägewerk freigeschaltet – B: Bauen“, 3-Schritte-Tutorial (Sägewerk setzen, Band Annahme → Säge → Rampe, Heizwerk an den Späne-Ausgang), Anzeige als Zugewinn „Preis je Baum +21 %“ → zweite/dritte Säge, erste Weiche, erster Band-Engpass („Optimierungspotenzial – E an der Maschine“) → Tropenedelholz (32:45): Entrinder, Leimküche, Tischlerei, Lackiererei, Diesel; Rezeptwahl auf der E-Karte, Musterwerk-Knopf blinkt einmal → Bulldozer, erste Fundamente (optional), Band Mk2. Ab P5 wird das Werk spürbar (o = 0,4), ab P7 unverzichtbar (o ≤ 0,04). Wer nicht selbst planen will, setzt das **Musterwerk** (ein Knopf je Stufe, vor Ort).

### 7.2 Skill-Pfad „Fabrik“ (fünfter Pfad, Lavendel, Plakette `path_factory`)

Freischaltung über `req_producer`/`req_count` wie vorhandene Knoten. Preise sind Startwerte (≈ 1–3 min Einkommen bei Erscheinen).

| Knoten | ID | frei ab | Preis | Wirkung |
|---|---|---|---|---|
| Tragegurt | `haul_strap` | Start | 25 $ | Trage 3 → 6 |
| Handkarren | `haul_cart` | P1 × 4 | 150 $ | Trage → 15, Karren sichtbar |
| Abholservice | `log_pickup` | P1 × 10 | 400 $ | Schläge sofort bezahlt |
| Werksnorm I | `belt_mk1` | Bauholz | 0 (automatisch) | Bauen, Band 30, Heizwerk |
| Werksnorm II | `belt_mk2` | P3 × 1 | 30.000 $ | Band 60, Brücke |
| Überlaufweiche | `splitter_overflow` | P3 × 1 | 5.000 $ | – |
| Betonwerk | `foundations` | P3 × 1 | 8.000 $ | Fundamente, Rampen, Treppen, Bandrampe |
| Schichtmodell 150 % | `shift_150` | P3 × 5 | 60.000 $ | – |
| Diesel-Liefervertrag I / II / III | `diesel_1..3` | P3 × 1 / P4 × 1 / P5 × 1 | 15.000 $ / 300.000 $ / 5 Mio. $ | 6 / 15 / 30 Diesel/s, Tanklager |
| **Köhlerei** | `charcoal` | P4 × 1 | 400.000 $ | Köhlerofen, Kohlekraftwerk, Erdmeiler-Deko |
| Blaupausen | `blueprints` | P4 × 5 | 1 Mio. $ | Kopieren/Speichern |
| Werksnorm III | `belt_mk3` | P5 × 1 | 15 Mio. $ | Band 120 |
| Werksgelände II | `area_2` | P5 × 1 | 10 Mio. $ | 36 × 36 |
| Baureihe II | `series_2` | P5 × 5 | 40 Mio. $ | alle Maschinen ×2 Rate, ×2 MW |
| **Presskohle** | `briquettes` | P5 × 1 | 8 Mio. $ | Brikettpresse |
| Etagenbau | `floors` | P5 × 1 | 5 Mio. $ | Bandlift, 3 Etagen |
| Schichtmodell 200 % | `shift_200` | P5 × 10 | 30 Mio. $ | – |
| Fernwartung | `planner_remote` | P5 × 1 | 3 Mio. $ | Rezept/Schicht per Klemmbrett von überall; **gebaut wird nur vor Ort** |
| **Holzverflüssigung** | `pyrolysis` | P6 × 1 | 120 Mio. $ | Pyrolyse-Anlage, Ölkraftwerk |
| Nachhaltigkeitsoffensive | `fake_solar` | P6 × 1 | 1 $ | Fake-Solarmodul |
| Werksnorm IV | `belt_mk4` | P7 × 1 | 5 Mrd. $ | Band 240 |
| Werksgelände III | `area_3` | P7 × 1 | 3 Mrd. $ | 48 × 48 |
| **Pyrolysegas-Verstromung** | `pyrogas` | P7 × 1 | 2 Mrd. $ | Gasometer, Gasturbine |
| Schichtmodell „24/7“ | `shift_250` | P7 × 10 | 6 Mrd. $ | 250 % |
| Baureihe III | `series_3` | P8 × 5 | 400 Mrd. $ | ×4 Rate, ×4 MW |
| Großblock | `megablock` | P8 × 1 | 200 Mrd. $ | Großblock |

**Veredelungspfad (koralle):** unverändert zehn Produkte, Preise und Kosten unverändert; jeder Knoten zeigt zusätzlich „schaltet frei: Tischlerei, Lackiererei …“. Gestrichen gegenüber dem Review: Probebohrung, Ölförderung, Begleitgas-Verstromung, Werksleiter.

### 7.3 Handphase und Werkzeug-Leiter (M5.6b)

- Jeder **Weltbaum**, den der Spieler fällt, hinterlässt einen Stamm. Obergrenze 200 liegende Stämme; der 201. wird „vom Subunternehmer abgeholt“ und zum halben Preis gutgeschrieben.
- **Wert eines Stamms** = Gewicht der Baumklasse × N × `price_per_tree` × 1,25 bei Abgabe. Ein Urwaldriese (Gewicht 4,3) ist ein 4,3-facher Stamm – „Er passt in jede Trage. Laut Statistik.“
- **Trage 3** (Modell `back_carrier` mit drei Plätzen), Tragegurt 6, Handkarren 15 (`hand_cart`), Pick-up 20 (P2).
- Aufnehmen im Umkreis von 2 m und Abgabe in der Händlerzone (`trader_stand`, Waage „weigh“) ohne Taste. Der Werkzeug-Anteil wird bis zum Abholservice erst bei Abgabe bezahlt; der Raten-Anteil sofort. Simulator-Faktor `haul_duty` gegen die M5.6b-Asserts kalibrieren (erster Baum 40–90 s, zweites Werkzeug nach ≤ 2 Bäumen, erster Kauf < 3 min).
- Die Werkzeug-Leiter bleibt vom Werk unberührt; die Kettensäge (≈ Minute 44) fällt in die Köhlerei-Phase – kein Konflikt.

### 7.4 Crews, Fahrzeuge, Werkssiedlung

- Holz-Lkw der Crews fahren zur Holzannahme (Anzahl ∝ wS, Darstellung). Tankwagen (`tanker_truck`) pendeln Tankstelle → Diesel-Tanklager; an der Rampe holen Lkw die Ware ab (Takt ∝ Durchsatz).
- **Bulldozer** (P3): zweiter Zweck Planieren. **Pick-up** (P2): Ladefläche 20. **Hubschrauber** (P5) und später: Fernwartung erlaubt Einstellungen von überall, **gebaut wird nur vor Ort** – das Werk ist der Grund, alle ≈ 13 min heimzukommen.
- Werkssiedlung (vorhanden): Tankstelle = Diesel-Liefervertrag, Verwaltung = Kulisse für Quartalsbericht und Wertschöpfungstiefe, Kantine = spätere Bier-Senke.
- **Bier (M6 bzw. Erweiterung nach M5.7, jetzt nur Schnittstellen reservieren):** Gerstenfeld auf planiertem Betriebsgelände mit **Asche als Dünger**, Flusspumpe (`water_pump`) → Wasser, Werksbrauerei (6 × 4 Felder) mit Wasser + Gerste + **Spänen als Feuerung** → Kantine. Kein totes Ende: verbraucht Asche und Späne.
- Häuser/Siedlungen (Abschnitt 15.3/15.4): Teil 8, auf denselben Fundament-Befehlen.

### 7.5 Tote Enden, Doppelungen, Zeitlöcher

| Prüfpunkt | Befund | Lösung |
|---|---|---|
| Späne | 2 je Stamm | Heizwerk P2; Papier P4; Köhlerofen P4; Brikett P5; Pellets/Pyrolyse P6; Setzlinge P8; Brauerei später |
| Rinde | 1 je Stamm (ab P3) | Leim P3, Heizwerk, Köhlerofen P4, Pellets P6 |
| Pellets | Stufengut | verkaufen (Stufe 5) oder verheizen (Brennwert 8) |
| Asche | neu | CO₂ (P5), Dünger (später); sonst Reststoff-Haufen |
| Holzkohle | neu | Kohlekraftwerk (P4), Presskohle (P5), Pyrolyse (P6), Schürfrecht (P7), Großblock (P8) |
| Pyrolyse-Rohgas | neu | Fackel (P6) → Gasometer + Gasturbine (P7) |
| Fake-Solar | bewusst ohne Nutzen | Gag |
| Losgröße vs. Konzernstatistik | Doppelung | Losgröße als Kauf gestrichen |
| „Übertakten“ Finale vs. Satisfactory | Namensdoppelung | Schichtmodell |
| Werksleiter vs. Musterwerk | Doppelung | Werksleiter gestrichen (User-Entscheidung 9) |
| Fernwartung vs. Ego-Bau | Widerspruch | Fernwartung nur Einstellungen |
| Zeitloch P1 (0–15 min) | kein Werk | Handphase, Händler |
| Zeitloch Finale | Bau-Pflicht im Finale | `u_9 = u_8` |
| Unbenutzte Modelle | `coal_mine`, `oil_pump`, `node_marker`, `good_coal`, `good_oil_barrel` | bleiben im Repo, nicht eingebunden (Abschnitt 12.3) |

---

## 8. Ausgleichsbaumschule und Waldbörse (P8/P9)

### 8.1 Satire und Rolle im Werk

- **Ausgleichsbaumschule** (`nursery`, P8): Setzlinge aus gepresstem Sägemehl („Gelten als gepflanzt.“). Zutat für Biodiversitätspunkte.
- **Waldbörse** (`bourse`, P9, Rechenzentrum mit 150 MW): macht aus Biodiversitätspunkten Regenwald-Futures („Handelt Wald, der noch steht. Noch.“). Der Strombedarf ist der Gag und der Grund für den Großblock. Daneben stehen als Kulisse Händlerpult (`trading_terminal`), Kurstafel (`ticker_board`) und die Skulpturen „Wachstum“ (`bull_stump`) und „Korrektur“ (`bear_log`).

### 8.2 Waldbörse als Glücksspiel (User-Entscheidung 10; Umsetzung Teil 7, Datenmodell Teil 1)

- **Ablauf:** Am Händlerpult (E) setzt ein Spieler einen Betrag auf „Wachstum“ oder „Korrektur“. Nach 60 s Spielzeit wird abgerechnet: Gewinn ×2 des Einsatzes oder Verlust. Die Kurstafel zeigt eine Kurve, die zum Ergebnis passt (Darstellung aus dem Ergebnis, nicht umgekehrt).
- **Regeln (Startwerte in `balance.json` `bourse`):** Einsatz 1–10 % des Kapitals (`max_stake_frac` 0,1), höchstens eine offene Wette je Spieler, Gewinnwahrscheinlichkeit 0,47 (Erwartungswert −6 %: „Handelsgebühr“), nur mit mindestens einer gebauten Waldbörse, nur live (offline wird nie gewettet).
- **Determinismus und Koop:** Befehl `bourse_bet {player, stake, side}` über `GameSession.apply`; der Ausgang wird **beim Setzen** aus einem **eigenen RNG** (`bourse.rng_seed`/`rng_state` im Spielstand, hex64 wie `simulation.rng_state`) gezogen, damit Wetten das Ereignis-RNG nicht verschieben. Abrechnung per Takt (`settle_tick`), Ereignisse `bourse_bet_placed` / `bourse_bet_settled`. Offene Wetten überdauern Speichern und Laden; liegt der Abrechnungstakt beim Laden in der Vergangenheit, wird sofort mit dem festgelegten Ausgang abgerechnet. Digest enthält den Block.
- **Balancing:** Der Simulator wettet nie; Gewinne zählen nicht als Einkommen in den Asserts. Test: Erwartungswert < 0 über 10.000 Würfe, Einsatz-Deckel, Wiederholung mit gleichem Seed bitgleich.
- **Ton:** „Termingeschäfte auf Wald, der noch steht.“ / „Ihre Position wurde glattgestellt. Der Wald auch.“ Keine echten Börsen- oder Marken-Namen; kein Hinweis auf echtes Glücksspiel-Angebot.
- **Kasino:** kommt später als eigener Plan nach M5.7 (PLAN Abschnitt 5, Ideen). Es kann denselben RNG-Baustein (`bourse`-Muster) nutzen; jetzt nichts davon bauen.

---

## 9. Architektur, Koop, Spielstand, Daten, Leistung

### 9.1 Neue Dateien in `src/core/` (alle `RefCounted`, node-frei, deterministisch)

| Datei | Inhalt | Teil |
|---|---|---|
| `defs_factory.gd` | Loader und Validator für `items`, `recipes`, `machines`, `power_plants`, `factory`, `hand_logs`, `bourse`; Prüfung gegen die Modell-Manifeste | 1 |
| `factory_layout.gd` | Zellen mit Ebene, Drehung, Rezept, Schicht; Fundamente; Obergrenzen; `can_place` mit Grund; `to_dict`/`from_dict`; `sanitize(defs)` | 1 |
| `factory_flow.gd` | Fluss-Rechner + Strom (Abschnitt 6.2) | 1 |
| `factory.gd` | Preisformel mit `o_k`, wS über `Concession`, Latch, Käufe/Erstattung, Musterwerke | 1 |
| `hand_logs.gd` | liegende Stämme, Trage, Pritsche, Abgabe, Obergrenze, Abholservice | 2 |
| `factory_visual.gd` | zustandslose Lose, Los-Modell nach N, Animationstempo, Statusleuchten | 3 |
| `factory_build.gd` | Bau-Modus-Logik (Ghost-Gültigkeit, Zieh-Pfad, Gegenbefehle fürs Undo) | 4 |
| `terrain_edits.gd` | Höhen-Deltas, Stumpf-Räumung | 6 |
| `bourse.gd` | Wetten, eigener RNG, Abrechnung | 7 |

Änderungen an Bestehendem: `economy.gd` (`price_per_tree()` über `Factory`), `simulation.gd` (Schichtmeldung als Ereignisgrenze, Offline über dieselben Grenzen), `game_session.gd` (besitzt `Factory`, Rechner-Cache, Befehle), `game_command.gd` (neue Befehle), `game_state.gd` (v6), `skill_tree.gd`/`shop_model.gd` (fünfter Pfad, Teil 4), `telemetry_log.gd` (Spalten), `debug_tools.gd` („Musterwerk setzen“, „Werk leeren“).

### 9.2 Befehle (`GameCommand`, alle über `GameSession.apply`, flache Argumente ≤ 16)

| Befehl | Argumente | Teil |
|---|---|---|
| `factory_place` | `type, x, y, lvl, rot, recipe` | 1 |
| `factory_remove` | `x, y, lvl` bzw. `x0, y0, x1, y1, lvl` | 1 |
| `factory_belt` | `x0, y0, x1, y1, lvl, corner` (L-Pfad, ≤ 64 Zellen) | 1 |
| `factory_config` | `x, y, lvl, recipe?, shift?` | 1 |
| `factory_blueprint` | `id` bzw. `"model:k:size"`, `x, y, lvl, rot` | 1 (Musterwerk), 4 (eigene) |
| `factory_blueprint_save` | `x0, y0, x1, y1, lvl, name` | 4 |
| `hand_drop` | `where` | 2 |
| `foundation` | `x0, y0, x1, y1, lvl, remove` | 6 |
| `terrain_level` | `x0, y0, x1, y1, h_cm` | 6 |
| `bourse_bet` | `stake, side` | 7 |

Käufe weiter über `buy_node`. **Undo** ist clientseitig: Der Client merkt sich die Gegenbefehle seiner letzten 20 Befehle; der Host lehnt ab, wenn sich die Zelle inzwischen geändert hat. **Rechner:** Der Host rechnet; Ergebnis (`stage_cap`, Strom) liegt als Cache in der `GameSession`, `u` im Zustand. Clients dürfen zur Darstellung selbst rechnen, maßgeblich ist der Host-Zustand. **Digest:** Layout, Fundamente, Gelände-Deltas, Blaupausen exakt (ganzzahlig); `u`, Geld und `bourse` wie heute vom Host.

### 9.3 Spielstand v6 (nach v5 aus M5.6b)

```json
"factory": {
  "area": 1, "norm": 2, "series": 1,
  "entities": [[x, y, lvl, "sawmill", rot, "", 100], [x, y, 0, "carpentry", 1, "table", 150]],
  "foundations": [[lvl, x0, y0, x1, y1]],
  "blueprints": [{"name": "Sägestraße", "cells": [[dx, dy, dlvl, "belt", rot, "", 100]]}],
  "paid": {"sawmill": 6, "carpentry": 3},
  "u": [1.0, 0.82, 0.0, 0, 0, 0, 0, 0, 0, 0]
},
"terrain_edits": [[cx, cz, rev, "base64-int16-deltas"]],
"hand_logs": {"delivered": 212, "collected": 40, "overflow": 0, "earned": 1830.5, "world": [[x_cm, z_cm, cls, paid, due_tick]]},
"bourse": {"rng_seed": "…", "rng_state": "…", "bets": [[player_id, stake, side, settle_tick, win]]}
```

- Alle Blöcke gehören in den Topf **Konzern/Welt** (geteilt), Trage und Pritsche je Spieler unter `players[<id>].logs` bzw. `.truck` (Liste von Stamm-Codes: Klasse + 256 × bezahlt; umgesetzt in Teil 2, Regel 4 in PLAN 3.2).
- Teil 1 legt **alle Blöcke** an (leer bzw. mit Standardwerten), damit Teile 2, 6 und 7 keine weitere Version brauchen.
- Laden tolerant: unbekannte Typen, Überlappung, außerhalb, über Obergrenzen → verworfen und erstattet (höchstens bis `spent`); `u` wird neu gerechnet.
- `factory.free` zählt geschenkte Stücke je Typ (Bestandsschutz, Debug): Abrisse senken zuerst diese und erstatten dafür nichts. `factory.interim_s` ist der Takt des Interim-Ausbaus bis Teil 4.
- **Migration v5 → v6 (Bestandsschutz):** setzt nur die Marke `"factory": {"grant": true}`; `GameState.sanitize(defs)` legt für alle freigegebenen Stufen den **Vollausbau** samt Kraftwerken und Brennstoffkette an (Fabrik-Knoten der Phase gelten als gekauft), Ticker „Werk schlüsselfertig übergeben. Die Abnahme erfolgte in Ihrer Abwesenheit.“ Checkpoints p3/p5/p10 aus dem Simulator neu.

### 9.4 `balance.json` – Schema-Skizze

```json
"items": [
  {"id": "chips", "name_key": "ITEM_CHIPS_NAME", "kind": "byproduct", "fuel_mws": 2.0, "belt": true, "model": "goods/good_chips"},
  {"id": "charcoal", "kind": "fuel", "fuel_mws": 24.0, "belt": true, "model": "goods/good_charcoal"},
  {"id": "fine_cabinet", "kind": "stage", "stage": 2, "value_weight": 1.3, "model": "goods/good_fine_furniture"},
  {"id": "diesel", "kind": "fuel", "fuel_mws": 20.0, "belt": false}
],
"recipes": [
  {"id": "saw", "machine": "sawmill", "in": {"log|debarked": 1.0}, "out": {"planks": 1.0}, "side": {"chips": 2.0}, "rate": 20.0, "unlock": "lumber"},
  {"id": "kiln_chips", "machine": "charcoal_kiln", "in": {"chips": 1.5}, "out": {"charcoal": 1.0}, "side": {"ash": 0.1}, "rate": 10.0, "unlock": "charcoal"},
  {"id": "pyrolysis", "machine": "pyrolysis_plant", "in": {"charcoal": 1.0}, "out": {"wood_oil": 1.0}, "side": {"raw_gas": 1.0}, "side_sink": "flare", "rate": 10.0, "unlock": "pyrolysis"},
  {"id": "tpl_co2", "machine": "print", "in": {"lease": 1.0}, "in_2": {"ash": 0.05}, "out": {"co2cert": 1.0}, "rate": 20.0, "unlock": "co2"}
],
"machines": [
  {"id": "sawmill", "size": [2, 2], "ports": {"in": [-1, -2], "out_main": [-1, 2], "out_side": [2, 1]}, "power_mw": 5.0,
   "cost_frac": 0.03, "cost_ref": "lumber", "cost_growth": 1.10, "unlock": "lumber", "model": "factory/sawmill"}
],
"power_plants": [
  {"id": "power_coal", "size": [4, 3], "mw": 150.0, "fuels": ["charcoal", "briquettes"], "efficiency": 1.0, "ash_per_mws": 0.02,
   "cost_frac": 0.05, "cost_ref": "palmoil", "cost_growth": 1.25, "unlock_node": "charcoal", "model": "power/power_coal"}
],
"factory": {
  "outsourcing": [0.0, 0.7, 0.7, 0.7, 0.4, 0.15, 0.04, 0.01, 0.0, 0.0],
  "latch_s": 10.0, "stage_items": ["", "planks", "fine_*", "lease", "co2cert", "pellets", "mining_right", "species_pt", "future", "future"],
  "belt_norms": [30.0, 60.0, 120.0, 240.0], "series_mult": [1.0, 2.0, 4.0], "shift_steps": [1.0, 1.5, 2.0, 2.5], "shift_power_exp": 1.6,
  "diesel_contracts": [6.0, 15.0, 30.0],
  "areas": [24, 36, 48], "max_entities": 1000, "max_foundations": 1200, "max_blueprints": 16, "floor_height": 5.0,
  "lot_models_by_n": [[1, "lot_rank1"], [10, "lot_rank2"], [100, "lot_rank3"], [1000, "lot_rank4"], [100000, "lot_rank5"]],
  "blueprints": [{"refinement": "lumber", "size": "base", "cells": [[2, 5, 0, "intake", 0, "", 100]]}]
},
"hand_logs": {"world_cap": 200, "pickup_radius": 2.0, "carry": [3, 6, 15], "truck_bed": 20, "hand_delivery_mult": 1.25, "overflow_price_factor": 0.5, "service_linger_s": 8.0},
"bourse": {"max_stake_frac": 0.1, "min_stake": 1000.0, "win_chance": 0.47, "payout": 2.0, "duration_s": 60.0}
```

Die Fabrik-Knoten stehen als normale Einträge in `upgrades` mit neuen Effekt-Typen (`carry_add`, `log_service`, `factory_area`, `belt_norm`, `series`, `shift_max`, `unlock_parts`, `diesel_contract`, `planner_remote`) und Pfad `factory`.

### 9.5 Validator (`defs_factory.gd`)

- Jedes Stufengut wird von einem Rezept erzeugt; jedes Rezept-Gut existiert; jede Maschine eines Rezepts existiert; Freischaltung verweist auf eine Veredelung oder einen Fabrik-Knoten.
- **Gegen die Manifeste** (`assets/models/{factory,goods,power,yard,props/corporate,build,vehicles}/manifest.json`, gelesen als JSON): jedes Modell existiert; `size` × 2 m = Footprint des Manifests; jeder Port in `balance.json` entspricht einem Empty gleichen Namens (x, y auf 0,05 m genau; Höhe 0,8 m, Bandrampe 1,8 m, Bandlift 5,8 m, Brücke oben 1,8 m); jeder Port liegt auf dem Footprint-Rand; Maschinen mit `in_2` im Rezept haben ein `in_2`-Empty; Kraftwerke mit Asche haben `out_side`.
- Jedes Musterwerk ist platzierbar, erreicht seine Ziel-Kapazität und hat Strombilanz φ = 1 (über den Fluss-Rechner); `outsourcing` hat 10 Werte in [0, 1], monoton fallend ab k = 3; `bourse.win_chance × payout < 1`.

### 9.6 Leistung (Ziel bleibt ≤ 3 Mio. Dreiecke inkl. Schatten, ≤ 400 Draw-Calls)

| Posten | Technik | Obergrenze |
|---|---|---|
| Bänder, Weichen, Rampen | MultiMesh je Modell, Scroll im Shader | 1.000 Zellen ≈ 0,3 Mio. Dreiecke |
| Lose | zustandslos `fract(t × v + i/n)`, MultiMesh je Gut und Los-Rang | 600 sichtbar, nur < 80 m |
| Maschinen + Kraftwerke | Szenen, bewegte Teile per Action; > 300 m `_far` | 40 + 8 |
| Fundamente | MultiMesh, Schürzen nur am Rand | 1.200 |
| Rauch, Fackel | ein Partikelsystem je Schornstein/Fackel, ab 300 m nur Großblock/Kohle | 12 |
| Fernansicht > 1,5 km | `_far`-Modelle gebündelt (`factory_hall_far` reicht ab Gelände II nicht) | – |

Neue Benchmarks: `factory_walk` (Vollausbau P9), `factory_max` (1.000 Zellen, 600 Lose, 3 Etagen), `build_mode` (Ghost + Overlay).

---

## 10. Simulator, Asserts und Ton

### 10.1 Änderungen in `tools/balance_sim.gd` / `balance_runner.gd`

- Werk-Modell = derselbe Core (`Factory`, Fluss-Rechner, Latch). Profile bauen **Musterwerke**: aktiv sofort nach jedem Veredelungskauf den Grundausbau, Vollausbau sobald ≤ 20 % des Kapitals; idle beim nächsten „Besuch“ (alle 10 min); ungeschickt mit 15 min Verzug und lässt mit 30 % eine Ausbaustufe aus.
- Fabrik-Knoten nach Regel „kaufen, sobald ≤ 20 % des Kapitals und freigeschaltet“; Schichtmodell im Simulator 100 %; der Simulator wettet nie.
- `haul_duty` neu kalibriert (7.3).
- Neuer Lauf **„werkmuffel“** (Kaufverhalten wie aktiv, baut nie, kauft keine Fabrik-Knoten): Abbruch bei 40 h Spielzeit (+ 1 min); Laufzeit des Simulators bleibt im Budget von `verify.sh` (notfalls gröbere Ereignis-Schritte nur für diesen Lauf).
- CSV-Spalten: `wS`, `u_top`, `u_mean`, `power_d`, `power_a`, `phi`, `factory_spend`, `hand_delivered`.

### 10.2 Asserts

| # | Assert | gilt für | Grenze |
|---|---|---|---|
| F1 | Musterwerk Vollausbau jeder Stufe: cap_k ≥ 150 St/s, φ = 1 mit den Kraftwerken und der Brennstoffkette der Phase | Daten (Test) | – |
| F2 | Gesamtwerk P9 (alle Musterwerke): alle u = 1 bei wS = 150, Späne-/Rinde-/Holzkohle-/Asche-Bilanz ≥ 0, Strom nur aus eigenem Holz + Diesel-Vertrag, ≤ Gelände III, ≤ 1.000 Entitäten | Daten (Test) | – |
| F3 | u der neuesten Stufe, zeitgewichtet ab P2 | aktiv | ≥ 0,90 |
| F4 | dieselbe | idle, ungeschickt | ≥ 0,70 (Warnung) |
| F5 | Werksausgaben / alle Ausgaben | aktiv | 3–12 % |
| F6 | **werkmuffel**: kein Spielende vor 40 h; bis dahin mindestens P6 freigeschaltet und kein Stillstand (kauft weiter) | eigener Lauf | > 40 h |
| F7 | Preis ohne Werk / Preis mit vollem Werk bei P8 | Daten (Test) | ≤ 10 % |
| F8 | φ < 1 länger als 60 s am Stück | aktiv | nie |
| F9 | Abholservice gekauft | aktiv | ≤ 12 min |
| F10 | Tick-Teilung (60 s = 600 × 0,1 s) und Offline 2 h ≤ 720 Abschnitte | Test | bitgleich (Toleranz wie heute) |
| bestehend | Gesamtzeit aktiv 2–4 h (**Ziel ≈ 2 h 15 min**), Stufen 10–20 min, Einkommen ×20–30, Finale ≤ 10 min, alle M5.6b-Asserts | wie bisher | erwartete Verschiebung aktiv +3 bis +6 % |

### 10.3 Stellschrauben (Reihenfolge)

`outsourcing[1..3]` 0,7 → 0,8; Maschinen-`rate` ×1,25; `cost_frac` 0,03 → 0,02; `hand_delivery_mult` 1,25 → 1,35; für F6 `outsourcing[5..7]` weiter senken; Brennwerte der Kette (Abschnitt 5.3) für F2; erst danach Produzenten/Veredelung. Jede Änderung ins Änderungslog und nach `docs/BALANCING.md`.

### 10.4 Ton (Beispiele, DE; EN wird je Teil neu geschrieben, nicht übersetzt)

| Key | Text |
|---|---|
| `POWER_WOOD_DESC` | Heizwerk. 100 % Holz aus der Region. Die Region sind wir. |
| `POWER_COAL_DESC` | Brückentechnologie seit 1890. Die Brücke ist aus Holz. |
| `POWER_GAS_DESC` | Übergangsweise sauber. Der Übergang ist unbefristet. |
| `POWER_THROTTLE` | Netzstabilität wird durch Lastverzicht gewährleistet. |
| `MACH_KILN_DESC` | Kohlevorkommen im eigenen Ofen erschlossen. Fördergenehmigung folgt. |
| `MACH_BRIQUETTE_DESC` | Presskohle. Fossil im Abgang. |
| `MACH_PYROLYSIS_DESC` | Synthetisches Rohöl aus nachwachsenden Quellen. Sie wachsen nach. Irgendwo. |
| `MACH_GAS_HOLDER_DESC` | Pyrolysegas, übergangsweise gespeichert. |
| `TICKER_FLARE` | Pyrolysegas wird thermisch entsorgt. Die Wärme gilt als Nebenleistung. |
| `TPL_CO2_DESC` | Je Zertifikat eine Prise Asche. Für die Echtheit. |
| `TPL_MINING_DESC` | Bodenschatz aus eigener Herstellung. Das Recht dazu auch. |
| `MACH_NURSERY_DESC` | Setzlinge aus Sägespänen, gepresst. Gelten als gepflanzt. |
| `MACH_BOURSE_DESC` | Handelt Wald, der noch steht. Noch. |
| `BOURSE_BET_DESC` | Termingeschäfte auf Wald, der noch steht. |
| `BOURSE_LOST` | Ihre Position wurde glattgestellt. Der Wald auch. |
| `FACTORY_PURITY` | Sortenreinheit ist Konzernvorgabe. |
| `FACTORY_OUTSOURCING` | Fremdvergabe: Der Dienstleister behält {0} %. Er gehört dem Dienstleister. |
| `SHIFT_250_NAME` | Schichtmodell 24/7 – flexibel wie unsere Mitarbeiter. |
| `FAKE_SOLAR_DESC` | Unser Beitrag. |
| `QR_RENEWABLE` | Anteil erneuerbarer Energien: {0} %. Tendenz: vorhanden. |
| `QR_FACTORY_LINE` | Wertschöpfungstiefe: {0} %. Der Rest wurde ausgelagert. |
| `LOT_SIGN` | 1 Stamm = {0} Bäume (Konzernstatistik). |

Keine realen Marken, keine erkennbaren Möbelhäuser (Möbel heißen wie in einer Stückliste), keine Betroffenen als Pointe, kein Moral-Text. Effektwerte in Beschreibungen prüft `test_i18n_keys.gd` gegen `balance.json`.

---

## 11. Aufteilung in acht Teile (je eine Session, nacheinander)

Vor jedem Commit `VERIFY_FULL=1 scripts/verify.sh` grün; je Teil ein PR mit Checkliste und Playtest-Fragen; Abweichungen ins Änderungslog von `docs/PLAN.md`. Nichts aus späteren Teilen vorziehen außer Datenmodell-Vorsorge.

| Teil | Inhalt | Abnahme |
|---|---|---|
| **1 – Werk-Kern, Strom-Kern und Balancing** (keine Grafik) | Vorab: diese Doku und PLAN M5.7. `defs_factory.gd` (Güter, Rezepte inkl. Köhlerofen/Brikettpresse/Pyrolyse/Gasometer, Maschinen, Kraftwerke, Musterwerke, Validator gegen die Manifeste), `factory_layout.gd`, `factory_flow.gd` (Rechner + Strom + Drosselung), `factory.gd` (Preisformel mit `o_k`, wS über `Concession`, Latch, Käufe/Erstattung, Musterwerke), Befehle `factory_place/remove/belt/config/blueprint` in `GameCommand`, Spielstand v6 mit allen Blöcken (inkl. leerem `bourse`, `hand_logs`, `terrain_edits`) und Migration, Simulator (Profile bauen Musterwerke, Lauf werkmuffel, Spalten, Asserts F1–F10), Checkpoints neu, `docs/BALANCING.md`. **Übergang bis Teil 4:** Solange es keinen Bau-Modus gibt, setzt die `GameSession` nach jedem Veredelungskauf das Musterwerk (Grundausbau) als normalen Befehl, wenn `factory.interim_autobuild` gesetzt ist (Daten-Schalter, in Teil 4 aus) – sonst wäre das Spiel zwischen Teil 1 und Teil 4 ohne Werk nicht spielbar. | Alle alten und neuen Asserts grün oder begründet angepasst; Profil aktiv ≈ 2 h 15 min; werkmuffel > 40 h; Tests aus 6.2; „alle u = 1 ⇒ alter Preis bitgleich“; Tick-Teilung; Offline; Migration v5 → v6; Validator gegen Manifeste; Determinismus (zweimal, Drehung, Laden, Digest); Abdeckung Core ≥ 90 % |
| **2 – Handholz und Händler** | `hand_logs.gd`, Stammwert mit Baumklasse und N, Händlerstand (`trader_stand`, Waage), Trage (`back_carrier`), Handkarren, Pick-up-Pritsche, Abholservice mit Trägern, Trage-Anzeige, Kompass-Marke, `haul_duty`, Befehl `hand_drop` | Bot: Baum fällen, Stamm tragen, Kapital + Gewicht × N × Preis × 1,25; 200er-Grenze ohne Verlust; Speichern/Laden; M5.6b-Asserts grün. Screenshots: Stamm am Stumpf, volle Trage, Händler beim Wiegen, Handkarren, Pick-up |
| **3 – Werk in der Welt** | `factory_visual.gd`, `src/world/factory_view.gd` (werk-kit-Modelle, Bänder als MultiMesh, Kraftwerke mit Rauch, Reststoff-Haufen, Rampen-Lkw, Losgrößen-Schild, Zaun/Tor, Statusleuchten, `_far`-Stufen), Lkw-Ziele in `crew_plan.gd`; gebaut nur über Musterwerk/Debug | Benchmarks `factory_walk`, `factory_max` in den Grenzen (9.6); Screenshots: Musterwerk P2/P3/P4/P9 aus Ego-Sicht, Engpass mit gestautem Band, Reststoff-Haufen, Kraftwerk mit Rauch, Werk aus 300 m |
| **4 – Ego-Bau und Fabrik-Pfad** | Bau-Modus (Ghost, Hotbar, Raster, Drehen, Band-L-Pfad, Abriss mit Erstattung, Pipette, E-Karte mit Rezept/Schicht/Status, clientseitiges Undo, Musterwerk-Knopf, eigene Blaupausen), fünfter Skill-Pfad „Fabrik“ mit allen Knoten aus 7.2, HUD (Zahnrad am Preis-Chip, Netzlast-Chip, Engpass-Toast), Tutorial nach Bauholz; `interim_autobuild` aus | Smoke-Test baut per Befehlen Annahme → Band → Säge → Rampe + Heizwerk, Preis steigt; Tests Zieh-Pfad, Ablehnungsgründe, Undo-Gegenbefehle, Erstattung symmetrisch; Screenshots DE/EN 1280 × 720 und 1920 × 1080: Ghost gültig/ungültig, Hotbar, E-Karte, Skill-Pfad Fabrik. **Playtest:** 25 min ab Checkpoint P2 |
| **5 – Strom und Holz-Brennstoffe** | Kraftwerke bauen und befeuern, Netzlast-Anzeige und Netzleitstand, Drosselung sichtbar (blau), Freileitungen (Kulisse), Diesel per Tankwagen zum Tanklager, **Köhlerei** (Köhlerofen mit Glut, Erdmeiler-Deko), **Brikettpresse**, **Pyrolyse-Anlage mit Fackel**, **Gasometer** mit Glocke, Fake-Solar | Tests: Drosselung, Fackel ohne Gasometer, Brennstoffbilanz je Phase; Bot baut die Kette Späne → Köhlerofen → Kohlekraftwerk und später Pyrolyse → Ölkraftwerk + Gasometer → Gasturbine; Screenshots: Heizwerk mit Späne-Band, Diesel-Reihe mit Tankwagen, Köhlerei mit Rauch, Pyrolyse mit Fackel, Gasometer, Großblock aus der Luft, Netzlast 112 %, Fake-Solar |
| **6 – Fundamente, Etagen, Planieren** | 4-m-Fundamente (Zoop), Rampen, Treppen, Geländer, Wände/Dach vom Fundament-Set, Schürze am Hang, Bandrampe, Bandlift, Etagen im Rechner, Planieren mit dem Bulldozer (nur Betriebsgelände); Befehle `foundation`, `terrain_level` | Tests: Gelände-Deltas Hin- und Rückweg, Plantage unberührt (Concession-Test grün), Etagen-Fluss; Screenshots: Werk auf Fundamenten mit Geländer, zweite Etage mit Lift, Hang mit Schürze, vorher/nachher Planieren. **Playtest:** 20 min ab Checkpoint P5 |
| **7 – Späte Ketten, Waldbörse, Inhalt, Abnahme** | Ausgleichsbaumschule, Waldbörse mit Händlerpult, Kurstafel und **Glücksspiel** (`bourse.gd`, Befehl `bourse_bet`, eigener RNG), Druck-Vorlagen mit Siegelfarben, Finale-Verhalten, Texte (Ticker, Quartalsbericht „Wertschöpfungstiefe“, „Anteil Erneuerbare“, Erfolge), Telemetrie, CREDITS/Lizenz-Screen, Balancing-Feinschliff, kompletter Bot-Durchlauf mit Bauen | `verify.sh` voll grün, alle Asserts grün; Wett-Tests (Erwartungswert < 0, Deckel, Wiederholung bitgleich, Koop-Digest); Ton-Regeln geprüft; Screenshots je Stufe und Händlerpult; **Playtest:** 30 min ab Neustart + Checkpoints P5, P8 |
| **8 (danach) – Häuser und Siedlung** | Abschnitt 15.3/15.4 auf denselben Fundament-Befehlen | eigene Abnahme |

Abhängigkeiten: 1 → 3 → 4 → 5 → 6 → 7; Teil 2 ist unabhängig (nach 1 jederzeit). Kürzungsreihenfolge, falls nötig: Teil 6 (Etagen, Planieren) zuerst nach hinten; ohne Teil 6 ist das Spiel auf dem ebenen Gelände I–III vollständig.

---

## 12. Assets

### 12.1 Vorhanden: Werk-Kits (CC0, eigene Generatoren, `docs/CREDITS.md`)

Alle Modelle im Echtmaßstab, Front +Y, Ursprung unten mittig, 2-m-Raster, Öffnungen auf 0,8 m, Actions `work`/`idle`, Fern-Varianten `<id>_far.glb`; Maße, Footprints, Empties und Actions stehen in den Manifesten (Quelle für den Validator, 9.5).

| Ordner | Modelle | Verwendung |
|---|---|---|
| `assets/models/factory/` | intake, dock, belt_straight, belt_curve, splitter, splitter_overflow, merger, bridge, belt_ramp, belt_lift, debarker, sawmill, glue_kitchen, carpentry (`in_2`), paint, pulp, print (`in_2`, `zutat_field`), pellet (`in_2`), nursery, bourse, status_beacon, water_pump, factory_hall_far | Bauteile und Maschinen (4.1); water_pump für Bier später |
| `assets/models/power/` | power_wood, power_diesel, power_coal, power_oil, power_gas, power_megablock (mit Asche-`out_side`, wo Asche entsteht), **charcoal_kiln, charcoal_mound, briquette_press, pyrolysis_plant (Fackel `flare`), gas_holder (Glocke `bell`)**, fuel_bunker (Empty `truck`), grid_panel, transformer_box, power_pole_wood, power_pole_steel, solar_panel_fake | Strom und Holz-Brennstoffe (5) |
| `assets/models/goods/` | good_log, good_debarked, good_bark, good_planks, good_chips, good_glue, good_furniture_chair/_table/_cabinet, good_fine_furniture, good_paper, good_securities, good_ash, good_pellets, **good_charcoal, good_briquettes, good_wood_oil**, good_gas_bottles, good_seedling, good_future, lot_rank1–5 | Güter auf dem Band (3.1) |
| `assets/models/yard/` | back_carrier, hand_cart, trader_stand, residue_pile_1–3, rank_sign, bottleneck_sign, site_fence_4m, site_fence_gate | Handphase, Werksgelände |
| `assets/models/props/corporate/` | trading_terminal, ticker_board, bull_stump, bear_log (Waldbörse); award_trophy, coffee_machine, motivation_poster_a–c, pr_board, quarterly_cake, ribbon_cutting, donation_check, carbon_offset_tree | Waldbörse (8), Kulisse |
| `assets/models/build/` | foundation_4x4, _half, _skirt, foundation_support, ramp_4x4, _half, stairs_4m, railing_4m, railing_corner, wall_4m, _window, _door, pillar_4m, roof_4x4; `house/` (Holzhaus-Set) | Fundamente, Etagen (Teil 6), Häuser (Teil 8) |
| `assets/models/vehicles/` | tanker_truck | Diesel zum Tanklager |
| `assets/models/tools/gadgets/` | shovel, clipboard_kpi, seal_stamp u. a. | Schaufel-Gag (4.4), Klemmbrett (Fernwartung) |
| `assets/models/town/` | town_gas_station, town_admin, town_canteen, town_trader … | Werkssiedlung (Tankstelle = Diesel-Vertrag) |
| `assets/models/buildings/factory/` | brewery, distillery | Bier/Schnaps später; Empties auf 0,8 m und Grundfläche im 2-m-Raster nachbessern (brewery 6 × 4 Felder) |

Icons (`assets/ui/factory_icons/`, vorhanden): Güter (log, debarked, bark, planks, chips, chair, table, cabinet, fine_furniture, flatpack, pellets, paper, securities, pallet, firewood, container), Maschinen (intake, sawmill, carpentry, paint, pulp, print, debarker, pellet, dock), Bänder, trader, spill_pile, path_factory, Werkzeuge (build, rotate, demolish, pipette, blueprint, undo), warn_bottleneck, gauge_utilization, upg_area, upg_belt_fast, upg_haul, upg_haul_cart, upg_log_pickup, upg_remote. Ton: `sfx/buzzsaw_springspring.ogg`, `sfx/loops_rubberduck/machine_*.ogg`, `kenney_impact/`, `kenney_interface/`, `gen/cash.wav`.

### 12.2 Fehlt noch (Icons, Teil 4/5/7)

Icons für glue, ash, charcoal, briquettes, wood_oil, raw_gas/pyrogas, seedling, future, species_pt; Maschinen glue_kitchen, charcoal_kiln, briquette_press, pyrolysis_plant, gas_holder, nursery, bourse, merger, splitter_overflow, belt_ramp, belt_lift; Kraftwerke (sechs); Fabrik-Knoten (Köhlerei, Presskohle, Holzverflüssigung, Pyrolysegas, Werksnorm, Baureihe, Schichtmodell, Diesel-Vertrag, Betonwerk, Etagenbau, Fake-Solar, Großblock); Netzlast. Bis dahin Platzhalter aus vorhandenen Icons.

**Blatt D – Holz-Brennstoffe und späte Maschinen (16 Icons, zum Kopieren).** Dateinamen zeilenweise: `item_glue`, `item_ash`, `item_charcoal`, `item_briquettes` / `item_wood_oil`, `item_pyrogas`, `item_seedling`, `item_future` / `mach_glue_kitchen`, `mach_charcoal_kiln`, `mach_briquette_press`, `mach_pyrolysis` / `mach_gas_holder`, `mach_nursery`, `mach_bourse`, `power_grid`. Zerschneiden und Freistellen wie bei den vorhandenen Icons; höchstens 256 px, RGBA, Eintrag in `assets/ui/README.md`.

```
A sprite sheet of 16 playful cartoon game icons arranged in a clean 4x4 grid, each icon centered in its own cell with generous empty space around it, all the same size. Style: chunky rounded shapes, thick dark navy outlines (#1f2a44), soft cel shading with one highlight and one shadow tone, friendly mobile game look. Color palette: leaf green #4caf50, turquoise #2ec4b6, coral #ff6b5a, warm ochre #f4a259, cream #fff3d6, plus warm wood browns, charcoal greys and light grey metal. Transparent background, no text, no letters, no numbers, no logos, no frames, no drop shadows on the background.
Row 1: two glue buckets with lids and a drip; a grey big bag of ash with loops; an open jute sack full of black charcoal lumps; a small stack of rectangular briquettes wrapped in film.
Row 2: two black barrels on a pallet with an ochre band; a bundle of six gas bottles in a metal frame with orange caps; a seedling tray with twelve identical tiny plants; a thick binder with an upward curve and a round wax seal.
Row 3: a steaming kettle with a stirring paddle and a pile of bark; a brick kiln with iron bands, a glowing fire door and a short chimney; a hydraulic press pushing out briquettes; a horizontal reactor tank with a tall flare stack and a small flame.
Row 4: a telescopic gas holder with a rising bell; a plastic tunnel greenhouse with a small press in front; a container data center with three big roof fans; a round gauge with a needle in the red zone next to a power pylon.
```

### 12.3 Vorhanden, aber nicht verwendet

- `power/coal_mine`, `power/oil_pump`, `power/node_marker`, `goods/good_coal`, `goods/good_oil_barrel`: aus dem Review (Fundstellen), durch User-Entscheidung 7 überholt. Bleiben im Repo (Export-Filter), werden nicht eingebunden.
- Icons `upg_lot`, `upg_machine_level`, `upg_plant_manager` (Losgröße, Maschinenstufe, Werksleiter) und die Tablet-Prompts der Fassung 1: entfallen.
- `factory_hall_far` (32 × 24 m) nur noch als Fernmodell für Gelände I.

---

## 13. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Gesamtzeit „aktiv“ oder ein Stufenabstand rutscht aus dem Fenster | Teil 1 hat keine Grafik und nur diese Aufgabe; Stellschrauben 10.3 |
| werkmuffel endet doch vor 40 h | `o_5..7` weiter senken; Assert F6 hält es fest |
| Strombilanz spät nicht aus eigenem Holz zu decken | Assert F2; Brennwerte der Kette (5.3) und Setzling-/Schürfrecht-Verhältnisse sind die Stellschrauben |
| Das Werk fühlt sich als Strafe an | Musterwerk mit einem Knopf; Anzeige immer als Zugewinn; Playtest-Frage in Teil 4 |
| Spiel zwischen Teil 1 und Teil 4 ohne Bau-Modus unspielbar | Übergangs-Schalter `interim_autobuild` (Abschnitt 11) |
| Tragen nervt nach drei Minuten | Abholservice früh und billig; Aufnehmen und Abgabe ohne Taste; Playtest-Frage in Teil 2 |
| Fluss-Rechner zu langsam in GDScript | Komponenten-Cache, Rechnen nur bei Änderung; Benchmark in Teil 1 |
| Glücksspiel kippt Balancing oder Ton | Erwartungswert negativ, Einsatz-Deckel, Simulator wettet nie, keine echten Börsennamen |
| Meilenstein wächst (acht Sessions vor M6) | Teil 2 und Teil 6 sind trennbar (Abschnitt 11) |

---

## 14. Offene Fragen an den User

Die Fragen der Fassung 1 (Tablet, fünfter Pfad, Pflicht) und des Reviews (Überlast, Fundstellen, Härte, Unternehmensberatung, späte Maschinen) sind entschieden (Kasten oben). Offen, nur Geschmack, Vorschlag gilt bis zur Antwort:

1. **Waldbörse-Wette:** Laufzeit 60 s und Gewinnchance 47 % bei ×2 – oder lieber kürzer/länger bzw. mit mehreren Quoten (z. B. ×5 bei 18 %)?
2. **Pyrolyse in P6:** Holzöl kommt mit Biomasse (P6), Pyrolysegas-Verstromung mit P7 – passt das zu „am Ende“, oder soll die Pyrolyse erst mit P7/P8 kommen (dann ist die Strom-Lücke P6 mit mehr Kohlekraftwerken zu füllen)?

---

## 15. User-Entscheidung 3 (2026-11-29): Planieren, Fundamente, eigene Bauten, Siedlungen (verbindlich)

1. **Boden planieren:** Gerodete Flächen lassen sich in der Ego-Sicht einebnen und säubern (Stümpfe roden, Steine weg, Gelände auf eine Höhe ziehen). Werkzeug: Bulldozer im Bau-Modus; der Geländechunk speichert die geänderten Höhen (Deltas im Spielstand-JSON, nur bearbeitete Zellen). **Umsetzung:** Teil 6, nur im Betriebsgelände (4.4).
2. **Fundamente/Plattformen:** Satisfactory-artige Fundamentplatten im 4-m-Raster, stapelbar, mit Rampen, Treppen, Geländern und Wänden; Maschinen und Bänder rasten darauf ein. **Umsetzung:** Teil 6 mit dem vorhandenen Fundament-Set `assets/models/build/` (inkl. `foundation_4x4_skirt`, `foundation_support`; 4.3).
3. **Eigene Gebäude:** modulare Haus-Teile (Wand, Fenster, Tür, Dach, Ecke) auf Fundamenten; rein kosmetisch oder mit kleinem Bonus (z. B. Crew-Unterkunft). **Umsetzung:** Teil 8 mit dem vorhandenen Holzhaus-Set `assets/models/build/house/`.
4. **Vorgebaute Siedlungen:** kleine Firmensiedlungen in der kompakten Welt (Werkssiedlung, Kantine, Verwaltung, Tankstelle; vorhanden in `assets/models/town/` und `src/world/settlement.gd`). Händler und Aufträge sitzen dort; die Tankstelle ist Sitz des Diesel-Liefervertrags (5.2). **Umsetzung:** Teil 8.
5. **Einordnung:** Planieren und Fundamente gehören in den Meilenstein Holzwirtschaft (Teil 6); Häuser und Siedlungen als eigener Teil danach (Teil 8). Modelle per Blender-Prompt vom User (Echtmaßstab, Front +Y, eine Paletten-Textur).
6. **User-Wunsch aus dem Playtest (2026-11-30):** Die vorgebaute Werkssiedlung wirkt langweilig und zu gerade. Gewünscht ist eine **alte, gewachsene, leicht mittelalterliche Stadt** mit krummen Gassen und mehr Details. **Umsetzung:** Teil 8 (in Teil 2 nur vorgemerkt).

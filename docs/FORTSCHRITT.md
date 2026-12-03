# Cut All the Trees – Konzept „Fortschritt“ (Paket B: Charakter, Ausdauer, Händler, Holzlogistik, Forst, Personal, Gegenwind)

Fassung 2 · Stand: 2026-12-01 (Fassung 1 vom 2026-11-30 als Scratch-Konzept „Paket B“, jetzt korrigiert nach `docs/HOLZWIRTSCHAFT.md` Fassung 3, Abschnitt 12.2, und nach der Vision in `docs/PLAN.md`) · Meilensteine: **M5.8** (B1, B2), **M5.10** (B3–B5), **M5.11** (B6), Vision-Teile in **M6** und **M7** · Grundlage: User-Feedback vom 2026-11-30 (sieben Punkte, verbindlich), `docs/PLAN.md` (2.x, 3.2, 3.3, 5, Änderungslog bis M5.7 Teil 3), `docs/HOLZWIRTSCHAFT.md` (damals Fassung 2, heute `docs/archiv/HOLZWIRTSCHAFT_F2.md`; maßgeblich ist jetzt Fassung 3), `docs/BALANCING.md` (Stand M5.7 Teil 2), `data/balance.json`, `src/core/` (`SAVE_VERSION = 6`: `skill_tree.gd`, `economy.gd`, `concession.gd`, `forest_state.gd`, `hand_logs.gd`, `player_state.gd`, `player_motion.gd`, `game_command.gd`), `tools/balance_sim.gd`, `balance_runner.gd`, `balance_profiles.gd`, Simulator-CSV `build/sim/curves_aktiv.csv` (Stand M5.7 Teil 2), Manifeste `assets/models/{gym,merchant,vehicles,yard,trees,tools/*}`.

Beim Entwurf wurde nichts im Repo geändert. **Alle Zahlen sind Startwerte** aus Überschlagsrechnungen gegen die Simulator-CSV des Stands M5.7 Teil 2 (Durchlauf ≈ 2–3 h); mit dem Wechsel auf einen Durchlauf von ≈ 20 h (Vision, Stand 2026-12-01: 10–40 h) werden **alle Preise, Schwellen und XP-Werte** in Teil B1/B2 neu geeicht gegen die Asserts aus Abschnitt 12. Wo eine Formel steht, ist sie verbindlich, die Konstanten darin sind Stellschrauben.

> ## Verbindliche User-Entscheidungen (2026-11-30, gehen allen anderslautenden Stellen in PLAN, FREIE_WELT und HOLZWIRTSCHAFT vor)
>
> 1. **Automatisierung kommt später und ist anfangs schwächer.** Bis ins Midgame macht man viel selbst und levelt den eigenen Charakter; erst dann lohnt Automatisierung richtig.
> 2. **Der Skilltree kappt nichts:** keine Entweder-oder-Weichen, kein Zwang, einen Pfad zu kaufen, um einen anderen zu öffnen. Wer alles in den Charakter steckt, kommt langsamer, aber nie unmöglich weiter.
> 3. **Ausdauer:** Hacken, Sprinten und Tragen kosten Ausdauer. Ausdauer, Kraft und Tempo werden nach und nach gelevelt. **Gym** (Hantelbank, Kurzhanteln, Laufband, Klimmzug, Boxsack, Trainings-Hackstumpf). **Bier** = Boost, **Rauchen** = zusätzlicher Boost (Satire, Konzern-Euphemismus, kein Moralisieren).
> 4. **Crew-Holz zahlt nicht sofort:** Crews legen Holz als sichtbare **Polter** an der Front ab, Geld gibt es erst bei Anlieferung. Eigene **Abholer** in Stufen (Träger → Rückezug → Holz-Lkw), je mehr, desto schneller. Keine einzeln herumliegenden Stämme, auch nicht beim Handholz.
> 5. **Kein automatischer Nachwuchs.** Kahlflächen bleiben kahl, Stümpfe verrotten sichtbar und verschwinden. Pflanzen: erst von Hand, dann Gärtner, dann Pflanz-Raupe, am Ende automatisierbar. Plantagenholz ist erntbar (zweite Einnahmequelle). Der Urwald (390 Mrd.) ist endlich.
> 6. **Händler-Shop** mit witziger Figur zusätzlich zum Skilltree: Shop = Werkzeuge, Ausrüstung, Fahrzeuge, Verbrauchsgüter; Skilltree = Firmenstrategie + Charakter-Fertigkeiten. Kauf und Verkauf per E.
> 7. **Alles balanciert** (Simulator mit Profilen, Spielende-Zeiten, Asserts), koop-fähig (alle Aktionen als Befehle über `GameSession.apply`), Spielstand-Migration.

> ## Korrekturen und Vision (2026-12-01, verbindlich, gehen Fassung 1 vor)
>
> Grundlage: User-Entscheidungen vom 2026-11-30 (Holzwirtschaft Fassung 3, Entscheidung 2 und Abschnitt 12.2) und die Vision vom 2026-11-30/12-01 (`docs/PLAN.md`, Abschnitt „Vision (Stand 2026-12-01)“).
>
> - **V1 – Konzernstufen sind nur ein satirischer Titel, nirgends ein Gate.** Die Stufe K0–K10 aus dem Lebensumsatz bleibt sichtbar (Firmenschild, HUD-Plakette, Outfit, Ticker, Quartalsbericht, Preisindex der Verbrauchsgüter), prüft aber keine Freischaltung (Abschnitt 2).
> - **V2 – Freischalten über Skilltree-Pfade und Shop-Reihen: Vorgänger + Preis.** Werkzeug k setzt Werkzeug k−1 voraus, Fahrzeug k Fahrzeug k−1, P_k setzt P_(k−1) voraus, Rang r setzt Rang r−1 voraus; das Pacing kommt aus den Preisen (Abschnitt 2).
> - **V3 – Sechs Pfade statt sieben:** Die Veredelung geht als **Produktlinien** im Pfad „Fabrik“ auf (Abschnitt 4.1, `docs/HOLZWIRTSCHAFT.md` 8).
> - **V4 – Durchlauf 10–40 h** (neu gefasst 2026-12-01): gute Spieler ≈ 10 h, normal ≈ 20 h, schlecht geskillt bis 40 h; Leitprofil **„normal“ ≈ 20 h** (Fenster 15–28 h), „aktiv“ ≈ 10 h (Fenster 8–14 h, nie unter 7 h) (Abschnitte 1, 12).
> - **V5 – Werk nach Fassung 3:** Abholer liefern an die **Annahmen** (anteilig zum freien Platz), sonst an den Händler; `u_k` entfällt, das Werk zahlt über Warenverkauf; **offline steht das Werk** (Abschnitte 6.1, 8.1, 9.4).
> - **V6 – Prestige und mehrere Karten:** Finale + Prestige-Neustart auf neuer Karte, mitgenommen werden dauerhafte Boni, Blaupausen und Kosmetik (Abschnitt 18).
> - **V7 – Personal mit Zuweisung** zu Gebieten und Aufgaben; **Gegenwind** durch Proteste, Presse, Tiere und Natur, verhinderbar mit Personal (Abschnitt 18).
> - **V8 – Spielstand v7 gemeinsam mit dem Werk** (`docs/HOLZWIRTSCHAFT.md` 9.7).
>
> **Lesehinweis:** Wo in Tabellen dieser Fassung eine Konzernstufe K0–K10 steht (Spalte „Richtphase“ oder „ab Kx“), bezeichnet sie nur die **Phase, in der der Artikel bei Profil „normal“ etwa erschwinglich sein soll** (Eich-Ziel für den Preis), **keine Voraussetzung**.

---

## 0. Kurzfassung

| Wunsch des Users | Lösung |
|---|---|
| Automatisierung zu früh und zu stark | Freigeschaltet wird über **Vorgänger + Preis** in Skilltree-Pfaden und Shop-Reihen; die Preise sind so geeicht, dass der erste Tagelöhner bei Profil „normal“ nach ≈ 30 min erschwinglich wird. P1–P3 sind schwächer; Crew-Holz braucht Abholer. **Kipppunkt** (Crews verdienen mehr als die eigene Hand) bei 2,7–4,7 h. Die **Konzernstufe** K0–K10 aus dem Lebensumsatz ist nur ein satirischer Titel (Abschnitte 1, 2). |
| Skilltree kappt nichts | Die vier Entweder-oder-Paare werden je zwei normale Knoten (beide kaufbar, ohne Malus). Keine Voraussetzung zeigt mehr auf einen anderen Pfad: Werkzeuge, Fahrzeuge, Produktlinien (Fabrik) und Fertigkeiten hängen nur am eigenen Vorgänger und am Preis (Abschnitte 2, 4). |
| Nur Charakter muss gehen | Die Eigenleistung skaliert mit der Konzernstatistik: ein Schlag zählt `h × m × N^0,85` Statistik-Bäume. Profil **„nur Charakter“** (kauft nie eine Fäll-Crew) endet nach 1,5–3 × „normal“ (Assert G3). |
| Ausdauer, Leveln, Gym, Bier, Rauchen | Drei Werte **Kraft, Ausdauer, Tempo** (Stufe 0–25, mit Fertigkeiten bis 40), Ausdauerpunkte (SP) für Hieb, Sprint, Tragen; XP aus Arbeit und aus sechs Gym-Übungen; Bier, Zigaretten und Flachmann als Boosts mit Nebenwirkungen in Konzernsprache (Abschnitt 3). |
| Polter und Abholer | Hand- und Crew-Holz liegt nur in **Poltern**; Geld bei Anlieferung. Abholer **Träger 0,8 / Rückezug 10 / Holz-Lkw 32 Stämme/s**; Rückstand über 10 min Produktion holt der Subunternehmer zu 40 % (nie festhängen). Das Werk rechnet mit der **gelieferten** Menge (Abschnitt 6). |
| Kahlflächen, Verrotten, Pflanzen | `world.rotations = 1`, kein Nachwuchs mehr. Stümpfe: frisch 0–4 min, morsch 4–9, zerfallen 9–12, danach weg. **Plantage** in Losen je Chunk (Reih und Glied, 4-m-Raster), hiebsreif nach 12 min, voll nach 20 min; Plantagenholz zählt seit 2026-12-01 **voll zu den 390 Mrd.** (Abschnitt 7.5). |
| Händler-Shop | Händlerfigur `merchant` an der Bude `merchant_shop` im Basislager; E öffnet den Shop, E verkauft die Ladung. Sortiment: 13 Werkzeuge, 8 Ausrüstungen, 10 Fahrzeuge, 5 Verbrauchsgüter (Abschnitt 5). |
| Balanciert, Koop, Migration | Leitprofil **„normal“ ≈ 20 h**, neue Profile „nur Charakter“ und „nur Automatik“, Asserts G1–G15, Spielstand **v7** mit Bestandsschutz (Abschnitte 10, 12). Sechs Teile B1–B6 (Abschnitt 15). |
| Vision: Prestige, Karten, Personal, Gegenwind | Prestige-Neustart mit dauerhaften Boni, Blaupausen und Kosmetik; mehrere Karten; Personal wird Gebieten und Aufgaben zugewiesen; Proteste, Presse, Tiere und Natur stören, Personal verhindert es (Abschnitt 18). |

### 0.1 Fünf Leitideen

1. **Jede Freischaltung ist eine Geld-Entscheidung.** Gates sind nur Vorgänger im selben Pfad bzw. in derselben Shop-Reihe plus Preis; keine Voraussetzung zeigt in einen anderen Pfad. Jede Einnahme bringt den Spieler weiter, egal woher sie kommt. Das macht „nur Charakter“ möglich und beseitigt den Zwang, Tagelöhner für eine Gartenschere zu kaufen. Die Konzernstufe ist der Titel dazu, kein Schalter.
2. **Die Hand bleibt wichtig, weil die Statistik mitwächst.** Ein persönlich gefällter Baum zählt laut Konzernstatistik `N^0,85`-fach. Der Exponent unter 1 sorgt dafür, dass der Anteil der Hand von 100 % langsam auf 10–25 % sinkt, ohne je bedeutungslos zu werden (Abschnitt 3.5).
3. **Holz ist erst Geld, wenn es angekommen ist.** Polter und Abholer machen die Logistik sichtbar, kosten 2–10 % der Ausgaben und verzögern das Einkommen; offline und im Simulator bleibt alles in geschlossener Form rechenbar.
4. **Der Urwald ist endlich, die Plantage ist das Geschäftsmodell danach.** Die Front läuft genau einmal durch das Konzessionsgebiet. Was dahinter wächst, hat jemand gepflanzt.
5. **Nichts davon ist Pflicht.** Gym, Boosts, Plantage und Charakter-Fertigkeiten machen schneller, aber jedes Profil ohne sie endet (Asserts G3, G4, G11, G13).

### 0.2 Was sich gegenüber dem Stand M5.7 Teil 3 ändert

| Thema | bisher | neu (verbindlich) |
|---|---|---|
| Freischaltung | `req_producer`/`req_count` (Tagelöhner für Werkzeuge, P_k für Veredelung, Fahrzeuge, Fabrik) | Vorgänger im selben Pfad bzw. in derselben Shop-Reihe + Preis; Konzernstufe K0–K10 nur als Titel |
| Entweder-oder | 4 Paare, eine Option wird gekappt (`State.CUT`) | 8 normale Knoten, alle kaufbar, keine Malus-Effekte |
| Klick | Werkzeug (Statistik-Bäume) + `click_rate_pct` × Bäume/s | Werkzeug in Weltbäumen × Charakter × `N^0,85`; `click_rate_pct` entfällt |
| Werkzeuge, Fahrzeuge | Skill-Pfad „Fuhrpark & Werkzeug“ | Händler-Shop |
| Crew-Holz | sofort bezahlt | Polter an der Front, bezahlt bei Anlieferung durch Abholer |
| Handholz | einzelne Stämme (bis 200), Abholservice nach 8 s | Hand-Polter, Abholer, E am Händler (+25 %) |
| Wald | drei Rotationen mit automatischem Nachwuchs | eine Rodung, Kahlfläche, Plantage nur durch Pflanzen |
| Ausdauer | keine (Dauerschlag 4/s, Sprint unbegrenzt) | SP, Erschöpfung, Regeneration, Leveln |
| Spieldauer | aktiv ≈ 2 h 15 min | **normal ≈ 20 h** (Fenster 15–28 h), aktiv ≈ 10 h (Fenster 8–14 h), Gesamtfenster 10–40 h (Vision, 2026-12-01) |

---

## 1. Spielgefühl je Phase (Profil „normal“, Durchlauf ≈ 20 h, Zielwerte)

Fassung 1 rechnete mit einem Durchlauf von ≈ 2 h 40 min (Profil „aktiv“). Seit der Vision gilt ein Durchlauf von **10–40 h** (gute Spieler ≈ 10 h, normal ≈ 20 h, schlecht geskillt bis 40 h); Leitprofil ist **„normal“ ≈ 20 h** (`docs/HOLZWIRTSCHAFT.md` 11.3 und 12.1). Die Phasen unten sind auf diese Zeitachse proportional gestaucht (Faktor 2/3 gegenüber dem Stand von 30 h, gerundet; alle Zeitpunkte sind Startwerte); die Werkslinien liegen zeitgleich mit dem Werks-Zeitplan in `docs/HOLZWIRTSCHAFT.md` 12.1.

### 1.1 Phasen

| Phase | Zeit (h) | Titel (typisch) | Was der Spieler tut | Charakter K/A/T | Anteil Eigenleistung |
|---|---|---|---|---|---|
| **Erste Phase** (≈ erste 40 min) | 0–0,7 | K0 „Ich-AG“ → K1 | Zahnstocher (erster Baum 60–75 s), Stämme zum Händler tragen, Werkzeug-Leiter bis Rostige Axt und Axt, Tragegurt, Arbeitshandschuhe, Gym-Abo, erste Kaltgetränke; erste Erschöpfung nach ≈ 40 s Dauerschlag; erster Tagelöhner und erste Träger bei ≈ 30 min | 6 / 5 / 3 | 100 % bis zum ersten Tagelöhner |
| **Handphase** | 0,7–1,7 | K1–K2 | Handkarren, Schaufel und die ersten Setzlinge von Hand, regelmäßig Gym, Pick-up, Spaltaxt, mehr Träger, erstes Personal | 12 / 10 / 6 | ≥ 60 % bei 1,3 h |
| **Erstes Werk** | 1,7–5,7 | K2–K4 | Pfad „Fabrik“: Bauholz-Linie, Betonwerk, Tropenholz (Werks-Zeitplan); P2/P3, Gärtner, Rückezug, Bulldozer, Kettensägen-Trupps; Kipppunkt | 16 / 13 / 9 | ≥ 45 % bei 2,7 h; **Kipppunkt 2,7–4,7 h** |
| **Midgame** | 5,7–12 | K4–K7 | Kettensäge (nicht vor 30 % der Spielzeit, ≈ 6–6,5 h), Palmöl, CO₂ (ab hier ist das Werk Pflicht), Biomasse; Harvester, Hubschrauber, Holz-Lkw, Pflanz-Raupe, Raupen-Kolonne, Erntetrupps; Personal gegen Störungen | 20 / 17 / 13 | 45 % → 25 % |
| **Endgame** | 12–20 | K7–K10 | Schürfrecht, Artenpunkte, Futures; Kleinflugzeug, Frachtjet, Raumgleiter, Orbitalfähre, Plantagen-Vollautomatik, Waldbörse; P10-Finale ≤ 30 min; danach **Prestige-Neustart** (Abschnitt 18.2) | 25 / 22 / 18 | 25 % → 8–25 % bei P10 |

**Nur Charakter** (kauft nie eine Fäll-Crew): gleiche erste Stunde, danach steigt der Charakter bis 40 / 35 / 30; das Spiel endet nach **1,5–3 × „normal“** mit Orbitalfähre und Laser. **Nur Automatik** (kein Gym, keine Boosts, keine Fertigkeiten, klickt nur bis zum ersten Tagelöhner): endet nach **1,25–2,5 × „normal“**. **Normal** ist höchstens 0,8 × so lang wie beide (G5): Die Mischung lohnt sich. **Aktiv** (optimal) liegt bei ≈ 10 h (Fenster 8–14 h), nie unter 7 h.

Die Charakter-Werte sind Zielwerte; die XP-Kurve (3.1) wird in B1 so umgeeicht, dass die Obergrenze 25 bei „normal“ erst im Endgame erreicht wird (Stellschrauben `xp_base`, `xp_growth`).

### 1.2 Zeitplan der Freischaltungen und Titel (Startwerte, geeicht in B1/B2)

Die Konzernstufe ist ein **Titel** aus dem Lebensumsatz; sie schaltet nichts frei. Die rechte Spalte nennt, was in dieser Phase **erschwinglich** werden soll (Gate jeweils: Vorgänger + Preis, Abschnitt 2). Die Umsatz-Schwellen sind Startwerte aus Fassung 1 und werden auf die neue Zeitachse umgeeicht.

| Titel | Name | Lebensumsatz (Startwert) | normal (h) | in dieser Phase erschwinglich (Auswahl) |
|---|---|---|---|---|
| K0 | Ich-AG | 0 $ | 0:00 | Zahnstocher … Rostige Axt, Tragegurt, Arbeitshandschuhe, Gym-Abo, Kaltgetränk |
| K1 | Einzelunternehmen | 600 $ | 0:30 | P1, Träger, Axt, Handkarren, Sicherheitsschuhe, Schaufel, Setzlinge, Zigaretten, Fitnessuhr, Fertigkeiten Rang 1 |
| K2 | GmbH in Gründung | 9.000 $ | 1:40 | P2, Bauholz-Linie (Pfad „Fabrik“), Spaltaxt, Pick-up, Gärtner, Pflanztasche, Disposition I, Leistungsgrenze I |
| K3 | GmbH | 250.000 $ | 3:40 | P3, Tropenholz-Linie, Bulldozer, Rückezug, Flachmann, Personal Trainer, Fertigkeiten Rang 2 |
| K4 | Holding | 4 M$ | 5:40 | P4, Palmöl-Linie, Kettensäge, Harvester, Gehörschutz, Stubbenfräse, Turbo-Setzling I |
| K5 | AG | 50 M$ | 7:40 | P5, CO₂-Linie, Hubschrauber, Holz-Lkw, Pflanz-Raupe, Raupen-Kolonne, Fertigkeiten Rang 3 |
| K6 | Konzern | 1,5 Mrd. $ | 10:00 | P6, Biomasse-Linie, Kleinflugzeug, Erntetrupp, Profi-Kettensäge |
| K7 | Mischkonzern | 20 Mrd. $ | 12:00 | P7, Schürfrecht-Linie, Frachtjet, Fertigkeiten Rang 4 |
| K8 | Weltmarktführer | 600 Mrd. $ | 14:00 | P8, Artenpunkte-Linie, Raumgleiter, Plantagen-Vollautomatik |
| K9 | Systemrelevant | 25 Bio. $ | 16:00 | P9, Futures-Linie, Orbitalfähre, Goldene Kettensäge, Fertigkeiten Rang 5 |
| K10 | Alternativlos | 300 Bio. $ | 18:00 | P10, Sauerstofflizenz; Finale, danach Prestige |

- **Lebensumsatz** = `GameState.total_earned` (alle gutgeschriebenen Erlöse, auch Notabholung und Händler-Aufschlag; Waldbörse-Gewinne zählen **nicht**). Der Titel sinkt nie (`company.rank` im Spielstand).
- **Eich-Regel:** Der Preis jedes Artikels der rechten Spalte ist so gesetzt, dass Profil „normal“ ihn 0–15 min vor dem Zeitpunkt der Tabelle bezahlen kann. Neue Produzentenstufe alle 1–2 h (bestehender Assert, umgeeicht). Die Titel-Schwellen werden so gelegt, dass der Titel ungefähr zur Phase passt (reine Darstellung).
- Der Titel ist sichtbar: Firmenschild am Basislager, Plakette im HUD, Outfit der Spielfigur (`character/player.glb`): K0–K2 Tagelöhner, K3–K5 Vorarbeiter, K6–K8 Bereichsleiter, K9–K10 Vorstand.

---

## 2. Konzernstufen als Titel, Freischalten über Pfade (Fassung 2, verbindlich)

Fassung 1 machte die Konzernstufe zum einzigen Schalter (`req_rank`). Das ist durch die User-Entscheidung vom 2026-11-30 ersetzt (`docs/HOLZWIRTSCHAFT.md` Entscheidung 2 und 12.2):

- **Titel, kein Gate.** `company_ranks` in `balance.json` (11 Einträge: `id`, `name_key`, `turnover`, `ticker_key`, `outfit`) bleibt und liefert Firmenschild, HUD-Plakette, Outfit, Ticker („Umfirmierung abgeschlossen.“), Quartalsbericht und den Preisindex der Verbrauchsgüter (5.3). **Kein** Knoten, kein Shop-Artikel, kein Produzent, keine Produktlinie und kein Ereignis prüft die Stufe. In den Daten gibt es kein `req_rank`.
- **Gate = Vorgänger + Preis**, immer innerhalb derselben Reihe bzw. desselben Pfads:
  - **Shop:** Werkzeug k setzt Werkzeug k−1 voraus, Fahrzeug k Fahrzeug k−1 (Reihenfolge der Tabellen 3.4 und 5.2), Ausrüstung je Reihe (Tragegurt → Handkarren; Arbeitshandschuhe, Schuhe, Schaufel, Fitnessuhr, Gym-Abo ohne Vorgänger; Pflanztasche nach Schaufel; Gehörschutz nach Kettensäge). Verbrauchsgüter haben keinen Vorgänger.
  - **Belegschaft:** P_k setzt mindestens einen P_(k−1) voraus (alte Regel); die früheren Weichen-Optionen hängen an ihrem Produzenten (4.2).
  - **Effizienz:** Rang-Knoten `pN_m<k>` setzen Bestand des eigenen Produzenten voraus (der Rang wirkt nur auf ihn).
  - **Logistik, Forst, Charakter:** Rang r setzt Rang r−1 voraus; der erste Knoten jeder Reihe hat keinen Vorgänger.
  - **Fabrik:** Vorgänger im Pfad + Geld nach `docs/HOLZWIRTSCHAFT.md` 8.1/8.2; die früheren Veredelungen sind dort **Produktlinien**.
  - **Ereignisse** hängen am Besitz des auslösenden Produzenten (Umweltprüfer ab P1, Widerstand ab P3), wie vor Fassung 1.
- **Pacing aus den Preisen:** Die Zielzeitpunkte aus 1.2 werden über Preise geeicht (Beispiel: P1-Grundpreis 10 $ → ≈ 300–500 $, damit der erste Tagelöhner nach ≈ 30 min kommt).
- **Sichtbarkeit im Skilltree:** Knoten mit gekauftem Vorgänger sind sichtbar und kaufbar; der jeweils nächste Knoten jeder Reihe erscheint als Umriss mit Preis; `frontier_tier()` bleibt „höchster gekaufter Produzent + 1“.
- **Validator-Test (G12):** Keine Voraussetzung zeigt auf einen anderen Pfad, auf einen Produzenten außerhalb von Belegschaft/Effizienz oder auf eine Konzernstufe; jeder Knoten ist über seine Vorgängerkette erreichbar.

---

## 3. Charakter: Werte, Ausdauer, Leveln, Boosts

### 3.1 Drei Werte

| Wert | Stufe L (Start 0) | Wirkung je Stufe | bei L 25 | bei L 40 |
|---|---|---|---|---|
| **Kraft** | `lvl_str` | Hieb zu Fuß × (1 + 0,05 · L); Trage +1 Stamm je 5 L | × 2,25, +5 | × 3,0, +8 |
| **Ausdauer** | `lvl_sta` | SP-Max 100 + 8 · L; Regeneration 10 + 0,5 · L SP/s | 300 SP, 22,5 SP/s | 420 SP, 30 SP/s |
| **Tempo** | `lvl_spd` | Gehen/Sprint × (1 + 0,012 · L); Schlagtakt 4/s × (1 + 0,01 · L); Sprintkosten × (1 − 0,01 · L) | × 1,30; 5,0/s; −25 % | × 1,48; 5,6/s; −40 % |

- **Obergrenze** 25 je Wert; jede Stufe der Fertigkeit „Leistungsgrenze“ (I–III) hebt sie um 5 bis 40.
- **XP-Kurve:** `XP(L → L+1) = 40 · 1,15^L`. Summe bis L 10: 812 XP, bis L 25: 8.500 XP, bis L 40: 71.200 XP. Oberhalb L 25 zählt Gym-XP nur halb („Plateau“), Arbeits-XP voll.
- Charakter-Stufe im HUD = ⌊(Kraft + Ausdauer + Tempo) / 3⌋.

### 3.2 Ausdauer (SP)

| Anstrengung | Kosten |
|---|---|
| Hieb zu Fuß | `sp_cost` des Werkzeugs (Tabelle 3.4): 0,6 (leichte Werkzeuge) … 1,6 (Spaltaxt), Kettensäge 0,8 |
| Hieb aus einem Fahrzeug | 0 (Sitzplatz; dafür wirkt Kraft nicht) |
| Sprint | 10 SP/s × Sprintkosten-Faktor |
| Tragen (in Bewegung) | 0,3 SP/s je Stamm auf der Trage, 0,1 SP/s je Stamm im Handkarren |
| Pflanzen von Hand | 2 SP je Setzling |
| Gym | je Gerät 7–10 SP/s (3.3) |

- **Regeneration** nur, wenn 1,0 s keine Anstrengung war; im Gehen 40 % davon, im Fahrzeug und im Stehen 100 %.
- **Erschöpft** bei 0 SP, bis wieder 30 % erreicht sind: Schlagtakt × 0,35, kein Sprint, Gehen × 0,8 (Ticker „Leistungsträger in Regenerationsphase.“).
- **Schlag-Auslastung** (Simulator, Assert G6): Wer den Knopf hält, arbeitet im Mittel `duty = g / (g + d)` der Zeit (d = Schlagtakt × Kosten, g = Regeneration). Start mit Axt: 10 / (10 + 4,8) = 0,68; bei L 25 und Kaltgetränk ≈ 0,87. Dauerhaft maximal schnell ist damit nie möglich, aber spürbar besser mit Leveln.

### 3.3 XP-Quellen und Gym

**Arbeit (immer):** Kraft 1 XP je Treffer × `xp` des Werkzeugs (leicht 0,5, Äxte 1,0, Kettensägen 0,6; Fahrzeug 0); Ausdauer 0,1 XP je verbrauchtem SP; Tempo 0,12 XP je gesprintetem Meter und 0,05 XP je Meter mit Last; Pflanzen 1 Ausdauer-XP je Setzling. Profil „aktiv“: Kraft ≈ 1,5–2,8 XP/s beim Hacken.

**Gym** (Halle `gym/gym_hall` in der Werkssiedlung, Geräte an den Empties `slot_*`, Benutzung mit E am `use_spot`, Kamera `camera_use`; nur mit Gym-Abo). Eine Übung läuft, solange der Spieler am Gerät bleibt und SP hat, in Sätzen à 30 s; die Animation des Geräts läuft mit.

| Gerät | Modell / Action | Kraft XP/s | Ausdauer XP/s | Tempo XP/s | SP/s |
|---|---|---|---|---|---|
| Hantelbank | `gym_bench_press` / `bench_press_down`, `_up` | 8 | – | – | 10 |
| Kurzhanteln | `gym_dumbbell_rack` / `curl` | 5 | 2 | – | 7 |
| Laufband | `gym_treadmill` / `belt_run` | – | 6 | 3 | 9 |
| Klimmzugstange | `gym_pullup_bar` | 4 | 4 | – | 10 |
| Boxsack | `gym_punching_bag` / `swing` | 2 | – | 7 | 9 |
| Trainings-Hackstumpf | `gym_chop_stump` / `chop_training` | 3 | 2 | 2 | 8 |

- **Zirkeltraining:** Wechsel des Geräts binnen 60 s → +20 % XP auf den nächsten Satz. Fitnessuhr +10 %, Personal Trainer +25 %.
- Faustregel: Gym bringt je Minute etwa 3–5-mal so viel XP wie Hacken, kostet aber Zeit ohne Holz. Profil „normal“ trainiert in den ersten 2 h alle 15 min 90 s, danach alle 30 min 60 s; ein Lauf „normal ohne Gym“ ist 3–15 % langsamer (G13).
- Getränkeautomat (`vending_use`) und Aschenbecher (`ashtray_use`) der Halle verkaufen Kaltgetränk und Zigaretten zum Shop-Preis.

### 3.4 Werkzeuge in Weltbäumen

Die Werkzeug-Leiter bleibt (Modelle, Ticker), die Werte sind jetzt **Weltbäume (Ä) je Treffer** `h`. Jedes Werkzeug setzt das vorige der Tabelle voraus (Abschnitt 2); die Preise sind Startwerte für den alten 2,5-h-Durchlauf und werden in B1 auf ≈ 20 h gestreckt. Bis zum Knick der Konzernstatistik (N = 1) ist das zahlengleich mit dem M5.6b-Stand; ab der Axt sind sie gesenkt, weil N^0,85 die Hand später trägt.

| Werkzeug | Preis | Richtphase | h (Ä/Treffer) | sp_cost | xp | bisher (Statistik-Bäume) |
|---|---|---|---|---|---|---|
| Zahnstocher | 0 $ | Start | 0,0039 | 0,6 | 0,5 | 0,0039 |
| Bastelschere | 1,50 $ | K0 | 0,015 | 0,6 | 0,5 | 0,015 |
| Taschenmesser | 4 $ | K0 | 0,035 | 0,6 | 0,5 | 0,035 |
| Brotmesser | 8 $ | K0 | 0,07 | 0,7 | 0,5 | 0,07 |
| Gartenschere | 18 $ | K0 | 0,12 | 0,7 | 0,5 | 0,12 (vorher 2 Tagelöhner) |
| Fuchsschwanz | 40 $ | K0 | 0,2 | 0,8 | 0,5 | 0,2 (vorher 4 Tagelöhner) |
| Beil | 90 $ | K0 | 0,33 | 1,0 | 1,0 | 0,33 (vorher 6 Tagelöhner) |
| Rostige Axt | 200 $ | K0 | 0,5 | 1,2 | 1,0 | 0,5 (vorher 10 Tagelöhner) |
| Axt | 800 $ | K1 | 0,9 | 1,2 | 1,0 | 1,5 |
| Spaltaxt | 7.000 $ | K2 | 1,4 | 1,6 | 1,0 | 5 |
| Kettensäge | 80.000 $ | K4 | 2,5 | 0,8 | 0,6 | 15 |
| Profi-Kettensäge (neu) | 60 M$ | K6 | 3,5 | 0,8 | 0,6 | – |
| Goldene Kettensäge (neu, `tools/gadgets/golden_chainsaw`) | 2 Bio. $ | K9 | 5,0 | 0,8 | 0,6 | – („Für besondere Verdienste um die Fläche.“) |

**Fahrzeug-Werkzeuge** arbeiten ab Kauf (die Kopplung an `pN_click` entfällt), Takt höchstens 4/s, keine SP, Kraft wirkt nicht, dafür „Fahrzeugbeherrschung“:

| Fahrzeug | Werkzeug | h (Ä/Treffer) | Reichweite (unverändert) |
|---|---|---|---|
| Bulldozer | Schild | 1,5 | 4 m |
| Harvester | Fällkopf | 3 | 10 m |
| Hubschrauber | Hängesäge | 4 | 60 m |
| Kleinflugzeug | Abwurf | 5 | 600 m |
| Frachtjet | Abwurf | 6 | 4 km |
| Raumgleiter | Abwurf | 7 | 150 km |
| Orbitalfähre | Schneidelaser | 8 | 600 km |

### 3.5 Formel der Eigenleistung (verbindlich)

```
Statistik-Bäume je Treffer  S = h · m · N(F)^γ          γ = hand.stat_exponent = 0,85
Weltbäume je Treffer        W = S / N(F)                (Kerbe, Schneise, Stämme wie bisher)
m (zu Fuß)                  = Kraft (1 + 0,05 L) · Handschuhe 1,5 · Hiebtechnik (1 + 0,15 r) · Boosts
m (Fahrzeug)                = Fahrzeugbeherrschung (1 + 0,2 r) · Hiebtechnik (1 + 0,15 r)
N(F)                        = Concession.factor(F) (≥ 1, neu mit einer Rodung: Knick A ≈ 14.900)
```

**Warum γ = 0,85?** In der Simulator-Kurve gilt über das ganze Spiel F ≈ 800 s × R (Bäume/s der Crews). Daraus folgt für den Anteil der Hand bei s Treffern/s:

```
H / R ≈ 800 · s · h · m · A^(−γ) · F^(γ−1)
```

Mit γ = 1 wäre H/R über das ganze Spiel konstant (die Hand verlöre nie an Gewicht, oder sie wäre von Anfang an bedeutungslos). Mit γ = 0,85 fällt H/R von F = 1e6 bis 1e10 um den Faktor 4: bei 30 min (F ≈ 7e5, s · h · m ≈ 27) ≈ 0,8 → 45 % Anteil; bei P10 (F ≈ 1e10, s = 2, h · m ≈ 15) ≈ 0,2 → 17 %. **„Nur Charakter“** wächst dann polynomial statt exponentiell: `t ≈ F^(1−γ) · A^γ / ((1 − γ) · s · h · m)` ≈ 1,2e6 / (s · h · m) Sekunden ab dem Knick; mit s · h · m ≈ 60 (Fähre, Fertigkeiten, L 40) ≈ 5,6 h plus ≈ 30 min Handphase. Stellschrauben in dieser Reihenfolge: γ (0,80–0,90), h der Fahrzeuge, Hiebtechnik-Schritt.

**Bezahlt wird die Eigenleistung beim Händler oder durch Abholer** (Abschnitt 6), bewertet mit N zum Zeitpunkt des Fällens und dem Preis bei Anlieferung.

### 3.6 Boosts (Verbrauchsgüter, Satire)

Alle Wirkungen sind Takt-genaue Einträge in `PlayerState.buffs` (deterministisch, im Digest). Preise × Preisindex `PI = 3^K` (Abschnitt 5.3). Kern und Kauf kommen in B1/B3; die **sichtbare** Darstellung in der Ego-Hand (Trinken, Rauch, leere Flasche) und die Nebenwirkungs-Effekte kommen mit M6.

| Ware (Anzeige) | Modell | Preis | Wirkung | Dauer | Nebenwirkung |
|---|---|---|---|---|---|
| **Kaltgetränk** („isotonisch im weiteren Sinne“) | `tools/drinks/beer_bottle_full` → `_empty` | 4 $ | Regeneration +60 %, SP-Max +20 % | 180 s | Tempo −10 % während der Wirkung. Ab der 3. Flasche in 10 min **„Restalkohol“**: Fahrzeuge höchstens 60 % Tempo für 5 min („Fahrassistent aktiv“). Ab der 5. **„Betriebsausflug-Nachwirkung“**: Regeneration −40 % für 6 min. |
| **Konzentrationshilfe** (Zigarette, Schachtel 10) | `tools/smoking/cigarette`, `cigarette_pack`, `lighter` | 6 $ | sofort +35 SP, Schlagtakt +15 % | 90 s | Nur im Stehen (5 s Rauchpause, Glut sichtbar). Je Zigarette 20 min SP-Max −4 % (stapelt bis −24 %, „Lungenvolumen vorübergehend ausgelagert“), Sprintkosten +10 %. |
| **Betriebsklima** (Flachmann, Richtphase K3) | `tools/drinks/hip_flask` | 15 $ | sofort +100 SP, Hieb +20 % | 60 s | Danach 120 s Tempo −30 % und kein Fahrzeug („Fahrdienst nicht verfügbar“). |
| **Kaltgetränk, Kiste 20** | `props/drinks/beer_crate_full` | 70 $ | wie 20 Flaschen | – | – |
| **Setzlinge, Bündel 10** | `goods/good_seedling`, `tools/gadgets/seedling_pot` | 5 % des Plantagenwerts (7.4) | Pflanzgut | – | – |

- Bier und Zigarette **stapeln** (Feierabend-Kombi): Regeneration und Sofort-SP addieren sich, die Nebenwirkungen auch.
- Keine Wirkung ist Pflicht: Lauf „normal ohne Boosts“ ist höchstens 12 % langsamer (G11). Der Simulator raucht nur im Profil „ungeschickt“ und „aktiv“ (wenn SP < 20 % und Zigaretten im Inventar).
- Inventar je Spieler: höchstens 24 Kaltgetränke, 40 Zigaretten, 2 Flachmänner, 200 Setzlinge (Pflanztasche 600).
- Ton: Kein Hinweis auf Gesundheit, keine Warnung, kein Moral-Text. Die Pointe ist die Firmensprache („Rauchpause ist Arbeitszeit. Die Arbeitszeit ist Rauchpause.“).

---

## 4. Skilltree-Umbau

### 4.1 Pfade

Sechs Pfade (Fassung 2; Fassung 1 hatte sieben mit eigenem Pfad „Veredelung“):

| # | Pfad (Farbe, Plakette) | Inhalt | Herkunft |
|---|---|---|---|
| 1 | **Belegschaft** | P1–P10 (große Knoten), dazu die acht früheren Weichen-Optionen als normale Abzweige | wie bisher, ohne `CUT` |
| 2 | **Effizienz** | Rang-Knoten `pN_rank` (`pN_m1..4`), Lobby, PR-Abteilung (18.5), `p8_factory` | unverändert, plus PR |
| 3 | **Logistik** (neu, ocker, `path_logistics`) | Träger, Rückezug, Holz-Lkw (Rang-Knoten „anheuern“), Disposition I–III, Direktvermarktung, Holzplatz-Ordnung; Zuweisung der Fahrer (18.4) | ersetzt „Fuhrpark & Werkzeug“ |
| 4 | **Forst** (neu, grün, `path_forestry`) | Gärtner, Stubbenfräse, Turbo-Setzling I/II, Raupen-Kolonne, Erntetrupp, Zertifizierte Plantage I/II, Plantagen-Vollautomatik; Wildtier-Management (18.5) | neu |
| 5 | **Fabrik** (Lavendel, `path_factory`) | Knoten aus `docs/HOLZWIRTSCHAFT.md` 8.2, darunter die **zehn Produktlinien** (frühere Veredelungen, Preise als Anker unverändert), Werks-Personal (Disponent, Instandhaltung, Werkschutz) | M5.9 (Fabrik F3) |
| 6 | **Charakter** (neu, himmelblau, `path_character`) | Fertigkeiten (4.3) | neu |

Werkzeuge, Ausrüstung (Tragegurt, Handkarren, Griff) und Fahrzeuge wandern in den Shop (Abschnitt 5). Der Skilltree zeigt im Knoten „Fuhrpark“ der Konzernzentrale nur noch einen Verweis „Beim Händler erhältlich“.

### 4.2 Wegfall der Weichen

| Paar | bisher (eine von zwei) | neu: zwei Knoten, beide kaufbar | Preis je Knoten |
|---|---|---|---|
| c1 (K2) | Subunternehmer Rate ×1,5 / Preis ×0,8 – oder – Zertifiziert Preis ×1,5 / Rate ×0,85 | **Subunternehmer**: Crews ×1,25 · **Zertifiziertes Holz**: Preis ×1,25 | 5.670 $ (unverändert) |
| c2 (K4) | Fast-Track Klick +4 % der Rate – oder – Automatisierung Rate ×1,3 | **Automatisierung**: Crews ×1,3 · **Fast-Track**: Hieb +20 % (Charakter-Wirkung, ersetzt die Kopplung an die Rate) | 3,48 M$ |
| c3 (K6) | Lobby Ereigniskosten ×0,5 – oder – Greenwashing Preis ×1,4 | **Lobby**: Ereigniskosten ×0,5 · **Greenwashing**: Preis ×1,25 | 1,96 Mrd. $ |
| c4 (K8) | Selbstbau P8-Ausstoß ×2,5 – oder – Börse Preis ×1,5 | **Selbstbau**: P8-Ausstoß ×2 · **Börsengang**: Preis ×1,3 | 2,43 Bio. $ |

Netto steigen Rate und Preis bei Kauf beider Knoten gegenüber der besseren alten Option um ×1,0–1,2; das gleicht die längere Handphase und die Abholer-Kosten zum Teil aus und wird im Simulator geeicht (Stellschraube: die Werte der zweiten Knoten). `State.CUT` und `Economy.is_choice_option_locked` entfallen; `choices` in `balance.json` werden zu normalen `upgrades` mit Pfad `workforce` und `anchor` (Produzent, an dem der Abzweig hängt, nur Darstellung).

### 4.3 Charakter-Fertigkeiten (Pfad 6, Rang-Knoten, Kosten = „Weiterbildung“)

Rang r setzt Rang r−1 derselben Fertigkeit voraus; die K-Angaben sind Richtphasen (Lesehinweis im Kopf).

| Fertigkeit | Ränge (Preis / Richtphase) | Wirkung je Rang |
|---|---|---|
| Hiebtechnik | 300 $ K1 · 40 k$ K3 · 8 M$ K5 · 3 Mrd. $ K7 · 1,5 Bio. $ K9 | Hieb +15 % (zu Fuß und im Fahrzeug) |
| Atemtechnik | 500 $ K1 · 3 M$ K4 · 8 Mrd. $ K7 | Regeneration +15 % |
| Lauftechnik | 200 $ K1 · 200 k$ K3 · 600 M$ K6 | Sprintkosten −15 %, Gehen +5 % |
| Tragetechnik | 150 $ K1 · 100 k$ K3 · 50 M$ K5 | Trage +2 Stämme, Tragekosten −20 % |
| Arbeitsrhythmus | 2.000 $ K2 | Schlagtakt +10 % |
| Leistungsgrenze | 5.000 $ K2 · 20 M$ K5 · 50 Mrd. $ K8 | Stufen-Obergrenze aller Werte +5 |
| Personal Trainer | 20.000 $ K3 | Gym-XP +25 % |
| Fahrzeugbeherrschung | 150 k$ K4 · 2 Mrd. $ K6 · 4 Bio. $ K9 | Fahrzeug-Werkzeug +20 % |

Preisregel: Rang r kostet bei Erscheinen ≈ 10–20 min Einkommen des Profils „normal“; Summe aller Fertigkeiten < 3 % der Ausgaben bis P10 (G11-Nebenprüfung).

### 4.4 Logistik und Forst (Pfade 3 und 4)

| Knoten | Richtphase | Kosten | Wirkung |
|---|---|---|---|
| Träger anheuern („Werkstudent mit Rückentrage“) | K1 | 15 $ · 1,15^n, höchstens 30 | +0,8 Stämme/s Abholung |
| Rückezug anheuern (Modell `vehicles/forwarder`) | K3 | 20 k$ · 1,22^n, höchstens 16 | +10 St/s |
| Holz-Lkw anheuern (Modell `vehicles/logging_truck`) | K5 | 15 M$ · 1,25^n, höchstens 16 | +32 St/s |
| Disposition I / II / III | K2 / K5 / K7 | 2 k$ / 5 M$ / 20 Mrd. $ | Abholer +25 % je Rang |
| Direktvermarktung | K2 | 1.000 $ | Händler-Aufschlag 1,25 → 1,35 |
| Holzplatz-Ordnung | K3 | 50 k$ | Notabholung erst ab 20 statt 10 min Rückstand |
| Gärtner anheuern („Aufforstungsfachkraft, Teilzeit“) | K2 | 400 $ · 1,15^n, höchstens 40 | pflanzt 0,2 Bäume/s |
| Stubbenfräse | K4 | 300 k$ | Gärtner und Raupen pflanzen ohne Verrottungs-Wartezeit |
| Turbo-Setzling I / II | K4 / K7 | 2 M$ / 3 Mrd. $ | Wuchszeiten −20 % je Rang |
| Raupen-Kolonne anheuern | K5 | 8 M$ · 1,25^n, höchstens 10 | pflanzt 3 Bäume/s |
| Zertifizierte Plantage I / II | K5 / K8 | 50 M$ / 80 Mrd. $ | Plantagenpreis ×1,2 je Rang |
| Erntetrupp anheuern | K6 | 300 M$ · 1,25^n, höchstens 12 | erntet 2 hiebsreife Bäume/s |
| Plantagen-Vollautomatik („Kreislaufwirtschaft“) | K8 | 400 Mrd. $ | Geerntetes wird sofort nachgepflanzt, Setzlinge werden automatisch bezahlt; mit gebauter Ausgleichsbaumschule (Werk) kostenlos |

### 4.5 Kostenkurven

- Produzenten unverändert `base · 1,15^n`; **P1–P3 schwächer:** `base_rate` P1 0,1 → 0,05, P2 0,504 → 0,35, P3 3,09 → 2,6 (Rest unverändert, geeicht in B1).
- Anheuern: Träger und Gärtner ×1,15 (viele billige Leute), Rückezug ×1,22, Lkw/Raupen/Erntetrupp ×1,25.
- Einmalknoten: Preis ≈ 5–15 min Einkommen des Profils „normal“ bei Erscheinen (wie Fabrik-Pfad; Fassung 1: 1–3 min bei „aktiv“).
- **Empfehlung** (`SkillTree.recommended`) und Simulator rechnen Forst-Knoten über 1.800 s statt 600 s (Plantage zahlt erst nach 12–20 min).

---

## 5. Händler und Shop

### 5.1 Figur, Ort, Bedienung

- Bude `merchant/merchant_shop` (ersetzt `yard/trader_stand`, gleicher Ort `hand_logs.trader` = Weltmeter 6 / −3,5) mit Figur `merchant` am Empty `merchant_spot`; Fernmodell `merchant_shop_far`.
- Name im Spiel: **„Holzhandel & Bedarf Gebr. Ast“** (fiktiv). Die Figur spielt immer eine Action: `idle`; `wave`, wenn ein Spieler 8 m nahe kommt; `talk` beim Öffnen; `point_at_goods` beim Blättern; `weigh` und `take_logs` beim Verkauf (Waagteller `scale_plate`, Ablage `counter_drop`); `count_money` nach jedem Verkauf über 1.000 $; `thumbs_up` bei einem Kauf; `shrug` bei Ablehnung (zu wenig Geld); `sleep_standing` nachts bzw. nach 60 s ohne Kunden. Kasse: `open_till`, `ring`.
- **E am Tresen** (`customer_spot`, Radius 2,5 m): verkauft zuerst die Ladung (Trage, Handkarren; im Pick-up die Pritsche), danach öffnet ein zweites E den Shop. Das automatische Abgeben in der Händlerzone (M5.7 Teil 2) entfällt.
- Shop-Fenster: vier Reiter (Werkzeuge, Ausrüstung, Fahrzeuge, Verbrauch), jede Karte mit Icon, Preis, Vorgänger (falls noch nicht gekauft), Kurztext; gekaufte Fahrzeuge werden am Fuhrpark-Stellplatz bereitgestellt (wie bisher `vehicle_place`).
- Verkaufszeile: „Ankauf: 14 Stämme · Konzernstatistik 1 Stamm = 23 Bäume · 1.204 $“.

### 5.2 Sortiment und Preise

**Werkzeuge:** Tabelle 3.4 (13 Stück).

**Ausrüstung:**

| Artikel | Preis | Richtphase | Wirkung | Modell |
|---|---|---|---|---|
| Tragegurt | 25 $ | K0 | Trage 3 → 6 | `yard/back_carrier` |
| Arbeitshandschuhe (ersetzt `click_grip`) | 60 $ | K0 | Hieb zu Fuß ×1,5 | Ego-Hände `tools/hands` |
| Gym-Abo „Betriebssport“ | 50 $ | K0 | Gym nutzbar | – |
| Handkarren | 150 $ | K1 | Trage → 15, Tragekosten −66 % | `yard/hand_cart` |
| Sicherheitsschuhe | 120 $ | K1 | Tempo ×1,10, Sprintkosten −15 % | – |
| Schaufel | 30 $ | K1 | Pflanzen von Hand | `tools/gadgets/shovel` |
| Fitnessuhr „Leistungstracker“ | 500 $ | K1 | XP +10 %, zeigt XP im HUD | – |
| Pflanztasche | 2.000 $ | K2 | Setzlinge 200 → 600, Pflanzen ×2 schneller | – |
| Gehörschutz-Set | 40.000 $ | K4 | Kettensägen-SP −20 % | – |

**Fahrzeuge** (Preise wie `balance.json` `vehicles`, neu umgeeicht; Gate = voriges Fahrzeug der Tabelle; Pflanz-Raupe neu):

| Fahrzeug | Preis | Richtphase | Besonderheit |
|---|---|---|---|
| Pick-up | 180 $ | K2 | Pritsche 20 Stämme |
| Bulldozer | 6.000 $ | K3 | Schild 1,5 Ä, Planieren (Fabrik F3 Teil 6, M5.11) |
| Rückezug (eigener) | 40.000 $ | K3 | Pritsche 60 Stämme, Kran lädt Polter in 4 s |
| Harvester | 90.000 $ | K4 | Fällkopf 3 Ä |
| Pflanz-Raupe „Grünes Versprechen“ (neu) | 2 M$ | K5 | pflanzt beim Fahren 4 Bäume/s in einer 8-m-Bahn |
| Hubschrauber | 1,2 M$ | K5 | Hängesäge 4 Ä |
| Kleinflugzeug | 50 M$ | K6 | Abwurf 5 Ä |
| Frachtjet | 600 M$ | K7 | Abwurf 6 Ä |
| Raumgleiter | 20 Mrd. $ | K8 | Abwurf 7 Ä |
| Orbitalfähre | 900 Mrd. $ | K9 | Laser 8 Ä |

**Verbrauchsgüter:** Tabelle 3.6.

### 5.3 Preisindex der Verbrauchsgüter

`Preis = Grundpreis × 3^K` (K = Konzernstufe): Kaltgetränk 4 $ bei K0, 324 $ bei K4, 236.196 $ bei K10. Früh kostet ein Bier spürbar Holz, spät nichts mehr; begrenzend sind dann die Nebenwirkungen. Setzlinge folgen der Plantage (7.4), nicht dem Index. Der Titel wirkt hier nur als Preis-Faktor, nicht als Gate.

---

## 6. Holzlogistik: Polter und Abholer

### 6.1 Regeln

1. **Crews** (P1–P10) fällen wie bisher (Rate R in Statistik-Bäumen/s, Front als Funktion von F). Ihr Holz entsteht als **Rückstand** `B` (Stämme) mit Wert `V` (Statistik-Bäume, bewertet beim Fällen) und liegt sichtbar in Front-Poltern.
2. **Eigenes Holz** (Hand, Fahrzeug-Werkzeug, Plantagenernte von Hand) landet in **Hand-Poltern** (explizite Einträge mit Ort, Abschnitt 6.4).
3. **Stämme:** Ein Weltbaum ergibt `logs_per_tree = 3,2` Stämme (Abschnitte). Der Wert stammt aus der Rechnung `A_alt / A_neu` = 47.893 / 14.935: Damit bleiben die Weltstämme/s des Werks (`wS`, 40–180 St/s) und alle Werks-Asserts F1–F10 zahlengleich, obwohl die Front jetzt nur einmal durch das Gebiet läuft.
4. **Abholer** haben echte Laufwege: Eine Einheit schafft `load_st / (2 · d / speed_mps + handle_s)` St/s, mit `d` = Front-Radius × `road_factor` (1,3, Straßen-Umweg). Träger: 2 St, 1,5 m/s, 5 s; Rückezug: 36 St, 6 m/s, 40 s (Abweichung B2, `docs/BALANCING.md` 2e); Lkw: 120 St, 20 m/s, 120 s. Die Kapazität `H = Σ Anzahl · Leistung(d) · Disposition` St/s (`LogPiles.capacity`, bei Front und Hand-Polter gemischt: `capacity_mixed`) liefert an die **Annahmen** des Werks, anteilig zum freien Platz (feste Reihenfolge nach ID), sonst an den Händler (Rohholz); zugewiesene Fahrer beliefern zuerst ihre Annahme (18.4, `docs/HOLZWIRTSCHAFT.md` 4.3, 17.3). Sie leeren Front- und Hand-Polter anteilig zum Bestand (deterministisch).
5. **Bezahlt** wird bei Anlieferung am Händler: `geliefert (St) × V/B × Preis je Baum(jetzt)` als Rohholz. An einer Annahme wird nichts sofort bezahlt; die Annahme bildet Lose mit Etikett (Wert `V/B`), das Werk verdient über den **Warenverkauf** (`docs/HOLZWIRTSCHAFT.md` 1.2, 1.3). `u_k` aus Fassung 1 entfällt.
6. **Eigenes Tragen:** Der Spieler nimmt mit E am Polter bis zu seiner Trage auf und liefert mit E beim Händler: × 1,25 (Direktvermarktung 1,35). Mit E an einer Annahme abgeladene Stämme gehen in die Losbildung.
7. **Notabholung (Subunternehmer, nie festhängen):** Was über `10 min × Produktion` (Holzplatz-Ordnung: 20 min) im Rückstand liegt, holt der Subunternehmer sofort zu **40 %** des Werts, am Werk vorbei (Rohholz-Preis). Ticker: „Fremdlogistik hat übernommen. Konditionen marktüblich.“
8. **Grenzfall „Abholer unendlich“:** Mit `H = ∞`, ohne Hand-Polter und ohne Annahme ist das Einkommen bitgleich dem Rohholz-Einkommen ohne Logistik (GUT-Test).

### 6.2 Raten und Bedarf

| Phase (Profil „normal“) | Produktion der Crews (St/s) | Abholer (Ziel ≥ 1,1 × Produktion) | Kosten-Anteil |
|---|---|---|---|
| P1 (0,5–1,7 h) | 0,3–4 | 2–9 Träger | – |
| P2–P3 (1,7–5,7 h) | 5–60 | 9–60 Träger (bis etwa F 1.000), 1–5 Rückezüge | – |
| P4–P6 (5,7–12 h) | 40–70 | 5–60 Rückezüge (bis etwa F 5.000–8.000) | – |
| P7–P10 (12–20 h) | 45–180 | 17–45 Lkw | gesamt 2–10 % der Ausgaben bis P10 (G9) |

Begründung (User-Playtest 2026-12-01): Mit echten Laufwegen schafft ein Träger nur Bruchteile eines Stamms pro Sekunde, die Weltproduktion ab dem Knie liegt bei rund 13 St/s; deshalb braucht es viele Einheiten (Träger bis 60, Rückezüge bis 60, Lkw bis 48) und einen flachen Preisanstieg (`growth` 1,05–1,08). Die Pauschalraten (0,8 / 10 / 32 St/s) entfallen. Abholer werden einzeln gekauft; der Knoten `log_pickup` („Träger anheuern“) schaltet nur den Kauf der Träger frei und bringt allein nichts.

### 6.3 Geschlossene Form (Offline, Simulator, Takt)

Zwischen zwei Ereignisgrenzen ist R konstant und F = F0 + R·t. Für F > A gilt `p(t) = k · R · A / F(t)` St/s (k = 3,2), also die kumulierte Produktion `Q(t) = k · A · ln(F(t) / F0)` (für F ≤ A linear `k · R · t`). Rückstand `B(t) = B0 + Q(t) − H · t`, abgeschnitten bei 0 und bei der Notabholungs-Grenze. Weil `p` fällt, ist B konkav; die Nullstelle bzw. die Grenze findet eine Bisektion mit 40 festen Schritten (deterministisch, wie der Strom-Fixpunkt in `FactoryFlow`). Beide Zeitpunkte sind **Ereignisgrenzen** der Simulation (wie Umweltprüfer und Schichtmeldung). Offline wird nie angeheuert; die Abholer fahren weiter.

### 6.4 Datenmodell und Darstellung

- **Front-Polter** sind eine reine Funktion von (C, B): Alle 1.500 Ä Frontfortschritt entsteht ein **Polterplatz** (Lage: Rang-Mitte des Bands, auf die nächste Straße/den Rand gezogen; aus `ClearingPattern`, keine Daten). Der Rückstand füllt die jüngsten Plätze rückwärts mit je 60 Stämmen; höchstens 48 sichtbare Front-Polter.
- **Hand-Polter** sind Einträge `[id, x_cm, z_cm, art, stämme, wert, takt]` (Art `hand`, `plantation`). Ein zu Fuß oder vom Fahrzeug gefällter Baum wird nach der Fall-Animation (2 s) zum nächsten eigenen Polter im Umkreis von 20 m mit < 60 Stämmen „gerückt“ (sichtbar: der Stamm rutscht, Ton), sonst entsteht ein neuer Polter neben dem Stumpf (auf ebenen Boden gezogen). Höchstens 48 Hand-Polter; darüber wird in den nächsten zusammengelegt. Es gibt **keine** losen Stämme mehr.
- **Aussehen:** Polter = MultiMesh aus `trees/log_cut` (bzw. `goods/good_log`) in einem Keil 5-4-3-2-1 Lagen, Stirnseiten zur Straße, Länge nach Stammzahl; leere Polter verschwinden. Plantagen-Polter mit hellerem Holz.
- **Abholer sichtbar** (nur Darstellung, Anzahl = angeheuert, je Art höchstens 12): Träger laufen mit `back_carrier` und Action `carry_logs` zwischen Front-Polter und Händler; Rückezüge (`forwarder`) fahren Front ↔ Holzplatz; Lkw (`logging_truck`) fahren auf den Hauptstraßen zur Holzannahme bzw. zum Händler. Takt der Fahrten ∝ D/H.
- Die bisherigen Crew-„Holz-Lkw“ (`CrewPlan.Kind.TRUCK`, `CONVOY`) werden zu Abholer-Lkw und erscheinen nur noch, wenn welche angeheuert sind.

---

## 7. Kahlfläche, Verrotten, Pflanzen, Plantage

### 7.1 Ein Urwald, eine Rodung

- `world.rotations = 1`; `regrow_delay`, `regrow_growth`, `chop_min_growth` und `plantation_class` entfallen (Validator verlangt 1). `Concession` behält die Umrechnung `C = A · (1 + ln(F/A))` mit `C(Ziel) = P`; neuer Knick **A ≈ 14.935**, N am Ende ≈ 2,6e7. `regrow_keep_trees` (12.000, Betriebsgelände) bleibt als „nicht bepflanzbar“.
- Hinter der Front liegt **Kahlfläche**: Boden-Shader Erde/Lehm mit Fahrspuren, kein Grün mehr; das Plantagen-Grün kommt nur aus Pflanzungen.
- **Spielende**, wenn F = 390 Mrd. erreicht ist. ~~Plantagenernte zählt nie zu F.~~ **Ersetzt durch 7.5 (User 2026-12-01):** F = Urwald + Plantagenernte, danach Abspann und Endlos (7.6). Das Schlussbild ist die leere Ebene mit den Plantagen in Reih und Glied (Abspann unverändert, kein Moral-Text).

### 7.2 Stümpfe verrotten

| Zustand | Alter (Spielzeit) | Darstellung |
|---|---|---|
| frisch | 0–4 min | `trees/stump_fresh` |
| morsch | 4–9 min | `trees/stump_old`, dunkler |
| zerfällt | 9–12 min | `stump_old` sinkt 0,3 m ein, `nature/moss_cushion` daneben |
| weg | ab 12 min | nichts; Zelle ist **Kahlfläche** und bepflanzbar |

- Alter eines Front-Baums aus der **Front-Zeitleiste** `forest.front_log` (Ringpuffer: alle 15 s ein Paar `[takt, C]`, 64 Einträge = 16 min); Rang r fiel beim ersten Eintrag mit C ≥ r (linear interpoliert); älter als der Puffer = weg.
- Hand-gefällte Bäume: `forest.rot_hand` = Liste `[zellen_schlüssel, takt]` der letzten 1.024 Hand-Fällungen (älter = weg).
- Darstellung rein aus (C, Takt, Zeitleiste); kein weiterer Spielstand.

### 7.3 Pflanzen und Plantage

- **Pflanzraster:** 4 × 4 m je Chunk (Reih und Glied, ausgerichtet am Chunk), bis 225 Plätze je Chunk. Bepflanzbar, wenn: Kahlfläche (alle Urwald-Zellen im Umkreis 2 m gefallen und verrottet; von Hand mit Schaufel schon ab „morsch“; mit Stubbenfräse sofort), Hang < 25°, kein Wasser, nicht im Betriebsgelände, kein Werk/Fundament, keine Straße.
- **Plantagen-Lose:** Jede Pflanzung gehört zu einem Los `[cx, cz, takt, art, bits]` (Chunk, Pflanzzeit, Art hand/gärtner/raupe/auto, Bitset der 225 Plätze als Base64). Von Hand gepflanzte Bäume desselben Chunks innerhalb von 60 s teilen ein Los. Obergrenze 4.096 Lose (≈ 900.000 Plätze, mehr als das Gebiet).
- **Wachstum:** Sämling 0–4 min (nicht fällbar) · Jungbaum 4–12 min · **hiebsreif ab 12 min (Wert 50 %)** · **voll ab 20 min (100 %)**, danach unverändert. Modell `trees/tree_young`, Skala 0,25 → 1,0 bis 12 min, danach Plantagenbaum (neues Modell „Hybridpappel“, bis dahin `tree_young` × 1,4).
- **Wert eines vollen Plantagenbaums** (Statistik-Bäume): `0,57 (Gewicht, 1,2 fm Hybridpappel) × 0,8 (Plantagenholz) × Zertifizierung × N(F)`. Plantagenholz wird mit dem Konzernstatistik-Faktor des Urwalds bewertet („Das Gutachten liegt vor.“). Geerntet wird in Polter (Art `plantation`), bezahlt bei Anlieferung wie alles andere.
- **Ernte:** von Hand (Treffer auf einen hiebsreifen Plantagenbaum, Kerbe = sein Gewicht in Ä), durch Fahrzeug-Werkzeuge, durch Erntetrupps (2 Bäume/s je Trupp, reifste zuerst, ab 20 min bevorzugt) und mit Vollautomatik. Crews der Belegschaft ernten **nicht** (sie bleiben an der Urwaldfront).

### 7.4 Pflanz-Stufen

| Stufe | Richtphase | Rate | Setzlinge | Bemerkung |
|---|---|---|---|---|
| Hand (Schaufel) | K1 | 1 Setzling je 2,5 s (Pflanztasche 1,25 s), 2 SP | aus dem Inventar | E halten auf freiem Pflanzplatz; Ego-Animation mit `shovel` und `seedling_pot` |
| Gärtner | K2 | 0,2/s je Gärtner, höchstens 40 | automatisch gekauft | arbeiten Chunk für Chunk vom Basislager nach außen (ältestes Kahlland zuerst); Figur = Tagelöhner-Outfit mit Schaufel |
| Pflanz-Raupe (selbst fahren) | K5 | 4/s in einer 8-m-Bahn | automatisch | landwirtschaftliches Kettenfahrzeug mit Setzlings-Magazin |
| Raupen-Kolonne | K5 | 3/s je Raupe, höchstens 10 | automatisch | wie Gärtner, nur schneller |
| Erntetrupp | K6 | erntet 2/s je Trupp, höchstens 12 | – | Harvester-Figuren auf der Plantage |
| Vollautomatik | K8 | pflanzt nach, was geerntet wird; Ernte- und Pflanzrate bleiben die der Trupps | kostenlos mit Ausgleichsbaumschule | „Kreislaufwirtschaft“ |

- **Setzlingspreis** = 5 % des aktuellen Werts eines vollen Plantagenbaums (Ertrag 20 : 1 nach 20 min).
- **Gleichgewicht spät** (10 Raupen, 12 Erntetrupps): 24 Bäume/s gepflanzt und geerntet, Bestand ≈ 28.800 Bäume, Erlös ≈ 24 × 0,46 · N · Preis ≈ 11 Ä-Äquivalent/s gegenüber 15–55 Ä/s der Crews → **Plantagenanteil ≈ 15–25 %** (G10). Mitte (20 Gärtner, Handernte): 4/s → 5–12 %.

### 7.5 Plantagen-Kreislauf zählt zum Ziel (User 2026-12-01)

Ersetzt 7.1 „Plantagenernte zählt nie zu F“. Der Zielzähler **F** (390 Mrd.) besteht aus **Urwald plus Plantagenernte**; nach der ersten Rodung ist der Kreislauf (pflanzen, wachsen, ernten) der Weg zum Ziel. Schlussbild bleibt: Plantagen in Reih und Glied, kein nachwachsender Urwald (kein Moral-Text).

**Zähler und Konzession (eine Kurve, kein Knick).** Der Gesamtstand C in Weltbaum-Äquivalenten (Ä) bleibt `C(F) = A · (1 + ln(F / A))` für F > A, sonst `C = F`; N(F) = dF/dC = F / A. Neu: Das Ziel entspricht `world.goal_mult` = **1,15** mal den Weltbäumen des Urwalds (P ≈ 279.986), also `C(Ziel) = 1,15 · P ≈ 321.984`; der Knick wird dafür neu gelöst (**A ≈ 17.996**, vorher 15.521; N am Ziel ≈ 2,17e7, vorher 2,51e7). Die Plantagenernte addiert Ä, nicht Bäume: je geerntetem vollen Baum `world_weight` (**0,3**) mal Zertifizierungsfaktor (`plantation_price_mult`, siehe unten), und F wächst in geschlossener Form `F' = F · exp(ΔÄ / A)` (`Concession.advance_stat`, auch oberhalb des Ziels, ohne Kappung). Damit zählt ein Plantagenbaum wie ein Weltbaum: Grundwert 1 Baum (mal Gewicht), Zertifizierungs-Upgrades lassen ihn statistisch mehr zählen (User a). Der **Urwald-Rang** ist getrennt: `C_u = clamp(C(F) − C_p, 0, P)` mit `C_p` = Summe der Plantagen-Ä (`progress.plant_world`, `Concession.offset`). Ernten ändern C_u nicht (F und C_p wachsen gemeinsam), die Front bleibt stehen; Darstellung, Abholwege, Hand-Muster, Front-Zeitleiste und Feldbüro lesen nur C_u. Beweise im Test: `test_concession_goal.gd` (Umkehrbarkeit `raw_world`/`raw_stat`, `advance_stat`, Offset, N bleibt endlich und wächst über das Ziel).

**Der Urwald ist endlich.** Die Crews (und der Handschlag) fällen nur bis `C_u = P`, also bis `F_u = raw_stat(P + C_p)`; ohne jede Plantage wäre das bei **F ≈ 3,8e10 (9,7 % des Ziels)**. Danach laufen nur noch Plantage und Abholer (`Simulation._advance` / `_idle_advance`); Belegschafts-Crews bleiben im Urwald (j). Die Differenz `(goal_mult − 1) · P ≈ 42.000 Ä` muss die Plantage liefern: **Nachpflanzen wird nötig, wenn der Urwald knapp wird (ab etwa P5–P6, Assert G17), am Ende ist die Plantage der Hauptweg** (b). Hand: Beim Rest des Urwalds gekappt, danach kein Treffer mehr (`Economy.click_many`). **Das Nanobot-Finale endet mit dem Urwald** (`Simulation.urwald_exhausted`: kein Übertakten mehr, Finale-Karte weg, offline läuft die Wirtschaft wieder); ein Ticker-Hinweis („Der Urwaldbestand ist bilanziell abgeschlossen. Weiterer Zuwachs entsteht in der Plantage.“, einmal) weist auf die Plantage hin. Der Forst-Einstieg „Forstabteilung einrichten“ ist damit Pflicht für das Ziel (Simulator: nie ignoriert).

**Wachstum (c).** Hiebsreif 12 min (50 %), voll 20 min wie 7.3; Wuchszeiten mal Produkt der Knoten `plant_growth_mult`: Turbo-Setzling ×0,8 ×0,8, **Dünger** ×0,85 ×0,85 (halbiert zugleich den Bodenverschleiß je Stufe ×0,6), **Gentechnik** ×0,7 ×0,6 ×0,5 → Produkt 0,097, hiebsreif nach **≈ 70 s (~1 min)**. Neue Forst-Knoten (`balance.json`, Pfad Forst): `fertilizer_1/2` (8e6, 2e10 $), `soil_remediation_1/2` (5e9, 6e11 $), `gene_growth_1/2/3` (1e12, 3e13, 3e14 $), `cert_plantation_3/4` (3e12, 5e13 $).

**Zertifizierungsfaktor.** `cert_plantation_1…4` = ×1,2 ×1,2 ×1,5 ×1,5 = **×3,24**; er multipliziert Wert **und** Ä-Beitrag eines Plantagenbaums; Endlos-Upgrades (7.6) multiplizieren weiter.

**Bodenermüdung (e), je Plantagen-Chunk/Los.** Jedes Los trägt die Bodenqualität q (Promille, 1000 = unberührt) seines Chunks beim Pflanzen; das Alter des Loses zählt mit q (`Alter = Zeit · q`), q = 0,5 heißt doppelt so lange bis hiebsreif. Jede Ernte senkt den Chunk: eine volle Ladung (225 Bäume) kostet `wear_per_cycle` = **12 %**, Untergrenze `soil_floor` = **0,4**. Dünger multipliziert den Verschleiß mit ×0,6 (je Stufe), **Bodensanierung** hebt q um **+3 bzw. +6 Prozentpunkte je Minute** (Effekte `soil_wear_mult`, `soil_recovery`, `HaulMods`). Gleichgewicht (für den Simulator, `Plantation.steady_ripe_s`): `q* = clamp(T_reif · Sanierung / (6000 · Verschleiß), 0,4, 1)`. Spielstand: `plantation.lots[i][5]` (q) und `plantation.soil` (`"cx,cz" → [q, takt]`); die Plantage des Simulators und der Offline-Rechnung pflanzt auf dem **ältesten Boden zuerst neu**, damit sich die Ermüdung auswirkt.
**Pflanzfläche.** Die Plantage wächst mit der Kahlfläche: höchstens `slots_per_world_tree` (**0,1**) Plätze je Ä gerodeten Urwalds (C_u), bei C_u = 2e5 also 20.000 Bäume. Ertrag im Beharrungszustand = `min(Pflanzrate, Ernterate, Plätze / Reifezeit)`: Wuchs- und Boden-Upgrades zahlen sich also genau dort aus, wo die Fläche bindet (G17).

**Ernte-Stufen (j).** Erntetrupp (1,2/s, max. 12, 3e6 $), dann **Harvester-Kolonne `convoy`** (neu: **6/s** je Kolonne, max. 10, 2e9 $ · 1,3^n, braucht einen Erntetrupp), dann Vollautomatik (`plantation_cycle`, pflanzt nach, was geerntet wird). Pflanzen: von Hand, Gärtner, Pflanz-Raupen (d).

**HUD-Zeile (k).** „Plantage: 12,4k Bäume · reif in 3 min 20 s · Boden 74 %“ (`PlantationHud.line`, ein Chip unter dem Trage-Chip, Neuberechnung 1 × je Sekunde); bei erntereifem Bestand „erntereif“, ohne Bestand „noch ohne Bestand“; **Warnung „Ernte übersteigt Nachwuchs“**, wenn die Ernte-Rate der Trupps die Pflanzrate übersteigt und keine Vollautomatik läuft.

**Abspann.** Bei F = 390 Mrd. ist das Spiel wie bisher beendet (`FINISHED`, Endsequenz, Abschlussbericht); neu steht dort der Knopf **„Weiterwirtschaften“** (g, 7.6).

**Spielstand (v7, kein Versionssprung).** `progress.plant_world` (Ä der Plantage), `progress.credits_seen`, `progress.endless`, `progress.endless_level`, `progress.peak_rate`, `progress.endless_since_s`, Lose mit 6. Feld q, `plantation.soil`. `sanitize`/`from_dict` sind tolerant: fehlende oder kaputte Felder fallen auf die Standardwerte zurück (Los ohne q = 1000, Stände vor dieser Änderung laden unverändert, ein beendeter alter Stand zeigt den Abspann und bietet das Weiterwirtschaften an). Test: `test_endless.gd`, `test_plantation_soil.gd`.

**Simulator.** Profile laufen unverändert bis F = Ziel, jetzt über den Plantagen-Kreislauf; die Forst-Regel (`BalanceForestry`) hält bis zum Urwald-Ende den Zielanteil am Einkommen (P1–P4 6 %, P5–P7 5 %, ab P8 18 %) und baut danach ohne Zielanteil aus. Neue Asserts: **G17** (Anteil der Plantagen-Ä am Zuwachs des Ziels je Phase: P5–P6 ≥ 5 %, ab P8 ≥ 25 % und steigend; Urwald vor dem Ende erschöpft, Plantage trägt ≥ 5 % des Ziels), G15 neu (Plantagenernte zählt zu F, Urwald-Rang bleibt, Test `test_plantation_goal.gd`). Zeitziel normal ≈ 20 h (Fenster 15–28 h) bleibt; Ergebnis siehe `docs/BALANCING.md` 2f: normal 15:53 (wie vor der Änderung 15:44; ≈ 20 h verlangt eine Absenkung der Crew-Raten insgesamt, B6), aktiv 12:54, ungeschickt 34:53. „P10 bis Ende“ gilt jetzt bis 90 min (Finale und Plantagen-Endspurt), „nur Charakter“ kauft Forst-Personal.

### 7.6 Endlos nach dem Abspann

- **Abspann automatisch bei F = 390 Mrd.** (g); der Abschlussbericht bietet **„Weiterwirtschaften“** (Befehl `continue_endless`, setzt `progress.endless` und `credits_seen`; danach ist `is_finished()` falsch, `Simulation.goal_cap` = unendlich, `sanitize` kappt F nicht mehr). Nur einmal, nur nach dem Ziel.
- **Zähler läuft weiter** (f): F wächst über 390 Mrd. hinaus durch die Plantage (der Urwald ist weg); N(F) = F / A bleibt endlich (kein Knick, kein Sprung, `world_felled` bleibt auf P gekappt, `raw_world`/`advance_stat` laufen ohne Kappung).
- **Titel** (Endlos, nach dem Vielfachen von F / Ziel): 1 Bestandshalter · 2 Doppelter Planerfüller · 5 Zielübererfüller · 20 Kreislaufvorstand · 100 Dauerhafter Quartalssieger · 1000 Jenseits der Bilanz (`endless.titles`, HUD-Chip „Endlos: …“).
- **Rekorde:** `progress.peak_rate` (höchste Baumrate je Sekunde), Plantagenernte gesamt (`plantation.harvested`), Endlos-Stufe.
- **Erfolge** (`endless.achievements`, in `landmark_times` mit Präfix `endless_`, Ereignis `ENDLESS`): ×2, ×10, ×100 des Ziels, 5 Endlos-Upgrades, 1 Mio. geerntete Bäume, 1 Mrd. Bäume/s.
- **Endlos-Upgrades „Wachstumsrunde“** (Befehl `endless_upgrade`): Stufe n kostet `1e15 · 1,8^n` $ und multipliziert den Plantagenwert (Geld und Ä) mit `1,2^n`; unbegrenzt kaufbar, die Kosten wachsen schneller als der Ertrag (Endlos-Kurve, keine Obergrenze).
- Prestige und neue Gebiete bleiben M7 (User-Entscheidung 2026-12-01 (2)).
- Offline läuft Endlos wie bisher (Effizienz 50 %, kein Kauf); der Simulator spielt Endlos nicht (Spielende = Abspann), Tests decken sie ab.

---

## 8. Auswirkungen auf bestehende Systeme

### 8.1 Werk (Fabrik F3, `docs/HOLZWIRTSCHAFT.md`)

Fassung 1 bezog sich auf das Werk nach Holzwirtschaft Fassung 2 (Preisformel mit Auslastung `u_k`, Musterwerke). Maßgeblich ist jetzt **Fassung 3** (Item-Simulation, Warenverkauf):

- **Zulauf:** Abholer liefern an die Annahmen (6.1 Regel 4); was keine Annahme aufnimmt, geht als Rohholz an den Händler. Notabholung geht am Werk vorbei. `u_k`, Preisformel, Musterwerke und Interim-Ausbau entfallen mit M5.9 (`docs/HOLZWIRTSCHAFT.md` 12.2, 13).
- **Offline steht das Werk** (`docs/HOLZWIRTSCHAFT.md` 5.6); Abholer liefern offline an die Annahmen bis 200 Lose, der Rest geht als Rohholz zu 50 % an den Händler.
- **M5.7 Teil 2 (Handholz, umgesetzt):** `hand_logs.world` wird zu Hand-Poltern; `log_pickup` (Abholservice) wird zu „Träger anheuern“; `haul_strap`/`haul_cart` werden Shop-Artikel; die Abgabe ohne Taste wird E am Tresen; der Händlerstand wird die Händler-Bude. `world_cap` 200, Überlauf zum halben Preis und `service_linger_s` entfallen.
- **M5.7 Teil 3 (Werk in der Welt, umgesetzt):** Holz-Lkw zur Holzannahme sind jetzt die angeheuerten Abholer-Lkw (Anzahl statt ∝ wS).
- **Pfad „Fabrik“:** Vorgänger + Geld (Abschnitt 2), keine Konzernstufe.
- **Ausgleichsbaumschule (Fabrik F3 Teil 7):** Mit gebauter Baumschule pflanzt die Vollautomatik ohne Setzlingskauf (einzige Kopplung Werk ↔ Forst, optional).
- **Werkmuffel** bleibt über 3 × normal, also **> 60 h** (Assert W2); er baut nie, kauft aber Abholer und pflanzt wie „normal“.

### 8.2 Fahrzeuge

Alle Fahrzeuge kommen aus dem Shop; Fahrzeug-Werkzeuge arbeiten ab Kauf mit eigenem h (3.4). Neu: Pflanz-Raupe (Kauf) und Rückezug (Kauf zum Selberfahren und als Abholer-Crew). Kaltgetränk-„Restalkohol“ und Flachmann wirken auf Fahrzeuge (Tempo bzw. Sperre).

### 8.3 Waldbörse, Kasino, Ereignisse, Ticker

- Waldbörse (Teil 7) unverändert; Gewinne zählen nicht zum Lebensumsatz (sonst ließe sich der Titel erwürfeln). Kasino bleibt eine Idee ohne Meilenstein.
- Umweltprüfer: Bestechung gibt jetzt zusätzlich +50 SP („Gesprächsbereitschaft wirkt belebend.“).
- Quartalsbericht neu: „Eigenleistung der Geschäftsführung: {0} %“, „Aufforstungsquote: {0} Setzlinge je gerodetem Hektar“, „Logistikkosten: {0} %“.

### 8.4 Was entfällt

- Automatischer Nachwuchs, Rotationen 2–3, Jungbaum-Schicht als Funktion von C (`plant_age`, `plant_ranges`, `plant_bounds`, `forestry_stage` in heutiger Form), `world.regrow_*`.
- Entweder-oder (`choices`, `State.CUT`, `buy_choice`, `is_choice_option_locked`), Befehlsart `choice` im Skilltree.
- `click_rate_pct` und alle `pN_click`-Upgrades (Klick als Anteil der Bäume/s), `click_grip` als Upgrade (wird Shop-Artikel), `tool_upgrade` der Fahrzeuge.
- `req_producer`/`req_count` für Werkzeuge, Fahrzeuge, Veredelung und Fabrik (ersetzt durch Vorgänger in der eigenen Reihe, Abschnitt 2); `req_rank` aus Fassung 1 wird gar nicht erst eingeführt.
- Pfad „Fuhrpark & Werkzeug“; Abholservice `log_pickup`; Simulator-Faktor `haul_duty` (ersetzt durch Ausdauer-Duty und Trage-Modell).
- Sofortige Bezahlung von Crew-Holz; lose Stämme in der Welt; `trader_stand` als Händler (Modell bleibt im Repo).

---

## 9. Architektur und Koop

### 9.1 Neue bzw. geänderte Dateien in `src/core/` (alle `RefCounted`, node-frei, deterministisch)

| Datei | Inhalt | Teil |
|---|---|---|
| `company.gd` | Titel (Konzernstufe) aus Lebensumsatz, Preisindex; **kein** Gate | B1 |
| `character.gd` | Werte, XP-Kurve, SP-Bilanz je Takt, Erschöpfung, Duty, Buffs, Hieb-Multiplikator | B1 |
| `defs_progress.gd` | Loader/Validator für `company_ranks`, `character`, `gym`, `shop`, `consumables`, `haulers`, `forestry`, `hand` | B1 |
| `shop_catalog.gd` | Shop-Artikel, Kauf/Verkauf, Inventar (getrennt von `shop_model.gd`, das Skilltree-Käufe behält) | B1 |
| `log_piles.gd` | Rückstand, Hand-Polter, Abholer-Kapazität, Notabholung, geschlossene Form | B2 |
| `plantation.gd` | Pflanzraster, Lose, Wachstum, Ernte, Gärtner-/Raupen-Raten, Aggregat für Simulator | B2 |
| `front_log.gd` | Front-Zeitleiste, Stumpf-Alter | B2 |
| `endless.gd`, `defs_endless.gd`, `plantation_hud.gd` | Endlos (Weiterwirtschaften, Titel, Erfolge, Rekorde, Upgrades), Daten `endless`, HUD-Zeile der Plantage (7.5/7.6) | Kreislauf |
| geändert | `economy.gd` (Klickformel, Vorgänger-Gates, keine Choices), `concession.gd` (eine Rodung, `logs_per_tree`), `forest_state.gd` (Plantage stehend), `skill_tree.gd`/`skill_tree_layout.gd` (sechs Pfade), `hand_logs.gd` → in `log_piles.gd` aufgegangen, `simulation.gd` (Ereignisgrenzen Rückstand), `player_state.gd`, `game_state.gd` (v7), `crew_plan.gd` (Abholer, Gärtner, Raupen, Erntetrupps) | B1/B2 |

### 9.2 Befehle (alle über `GameSession.apply`, flache Argumente)

| Befehl | Argumente | Prüfung im Host |
|---|---|---|
| `shop_buy` | `item, qty` | Abstand zum Tresen ≤ 2,5 m (Körper oder Fahrzeug), Vorgänger gekauft, Geld, Inventargrenze |
| `shop_sell` | – | Abstand, Ladung > 0 |
| `continue_endless` | – | F ≥ Ziel und noch nicht Endlos (7.6) |
| `endless_upgrade` | – | Endlos, Geld ≥ `1e15 · 1,8^n` |
| `consume` | `item` | Inventar, Stehen (Zigarette), Regeln 3.6 |
| `gym` | `device, on` | Gym-Abo, Abstand zum `use_spot` ≤ 1 m, Gerät frei (Koop: ein Spieler je Gerät) |
| `pile_take` / `pile_put` | `pile` | Abstand ≤ 3 m, Trage frei bzw. Polter < 60 |
| `plant` | `cx, cz, slot` | Schaufel, Setzling, SP, Abstand ≤ 2 m bzw. Raupen-Bahn ≤ 4 m, bepflanzbar |
| `strike_plant` | `cx, cz, slot` | wie `strike`, Ziel hiebsreif |
| `body` (erweitert) | `x, z, yaw, run` | `run` = Sprint gemeldet; SP-Abzug im Takt durch den Host |
| `buy_node` | wie bisher | Rang-Knoten „anheuern“ zählen hoch |

### 9.3 Töpfe (Regel 4, PLAN 3.2)

- **Konzern/Welt:** Titel (Konzernstufe), Shop-Besitz von Werkzeugen und Ausrüstung mit Konzernwirkung (Werkzeugstufe bleibt Konzernbesitz wie heute), Fahrzeuge, Abholer-, Gärtner-, Raupen-, Erntetrupp-Zahlen, Rückstand, Polter, Front-Zeitleiste, Plantage.
- **Spieler:** SP, XP je Wert, Buffs, Inventar (Getränke, Zigaretten, Setzlinge), Trage, Gym-Gerät, Schaufel/Handschuhe/Schuhe/Fitnessuhr (persönliche Ausrüstung).
- **Client:** Rauch-Partikel, Flaschen-Animation, Kamera im Gym, Anzeige der Abholer-Fahrten.
- **Determinismus:** SP und Buffs ganzzahlig (Milli-SP, Takte); Sprint kommt über das `run`-Bit des `body`-Befehls und wirkt erst im nächsten Takt; Positionen bleiben aus dem Digest, SP/XP/Buffs gehen hinein.
- **Koop-Balancing:** Jeder Spieler hat eigene Ausdauer; die Hand-Einnahmen addieren sich. `coop`-Faktoren folgen in M6.5.

### 9.4 Offline

Produktion, Abholung (6.3), Wachstum und Verrotten laufen weiter; **das Werk steht** (`docs/HOLZWIRTSCHAFT.md` 5.6), Abholer füllen die Annahmen bis 200 Lose, der Rest wird Rohholz; Vollautomatik pflanzt und erntet in geschlossener Form (Raten konstant, Bestand nach Pflanztakt-Buckets). Nie offline: Kaufen, Anheuern, Training, Verbrauchen, Hand-Pflanzen. Beim Zurückkommen: SP voll, Buffs abgelaufen, Dialog „Während du weg warst“ zeigt zusätzlich „geliefert“, „Notabholung“, „geerntet“.

---

## 10. Spielstand v7 und Migration

### 10.1 Neue und geänderte Blöcke

Versionsregel: Fortschritt und Werk heben **gemeinsam** auf v7 (`docs/HOLZWIRTSCHAFT.md` 9.7). M5.8 legt v7 an und legt die Werks-Blöcke leer an; M5.9 füllt sie ohne neue Version.

```json
"version": 7,
"company": {"rank": 4},
"progress": {"owned": ["gloves", "gym_pass", "shovel"], "skills": {"chop": 2, "breath": 1},
             "plant_world": 5120.5, "credits_seen": false, "endless": false, "endless_level": 0,
             "peak_rate": 0.0, "endless_since_s": 0.0},   // Plantagen-Kreislauf und Endlos (7.5/7.6)
"haul": {"crews": {"carrier": 12, "forwarder": 3, "truck": 0}, "backlog_st": 210.5, "backlog_value": 1834.2,
         "delivered_st": 51230.0, "subcontracted_value": 0.0},
"piles": [[17, 1240, -880, "hand", 23, 412.0, 81230]],
"forest": {"front_log": [[81000, 41230.5], [81150, 41291.0]], "rot_hand": [[123456789, 80990]]},
"plantation": {"lots": [[3, -2, 76000, "gardener", "base64…", 1000]], "staff": {"gardener": 8, "crawler": 0, "harvest": 0},
               "auto": false, "planted": 1840, "harvested": 220, "earned": 9120.0,
               "soil": {"3,-2": [880.0, 76000]}},   // Lose: 6. Feld = Bodenqualität q (Promille), 7.5
"players": {"p-host": {"…": "wie v6", "sp": 182000, "xp": [5120.0, 3010.5, 990.0],
            "buffs": [["beer", 82990, 1], ["smoke_lung", 94000, 2]], "inv": {"beer": 3, "cig": 7, "sapling": 40}, "gym": ""}}
```

`hand_logs` (v6) entfällt; `choices` (v6) entfällt; `upgrades` enthält die umgewandelten Weichen-Knoten.

### 10.2 Migration v6 → v7 (Bestandsschutz, Test je Punkt)

1. **Titel (Konzernstufe)** = max(Stufe aus `total_earned`, höchster gekaufter Produzent, Stufe der höchsten Veredelung). Reine Darstellung, kein Bestandsschutz nötig.
2. **Weichen:** gewählte Option → gekaufter Knoten gleicher ID mit neuen Werten; die andere bleibt kaufbar.
3. **`pN_click`, `click_grip`:** `click_grip` → Arbeitshandschuhe; jedes `pN_click` wird zum Preis erstattet (Ticker „Restrukturierung: Klick-Prämien ausbezahlt.“). Erstattung zählt nicht zum Lebensumsatz.
4. **Charakter:** SP voll; Kraft-XP = min(0,5 × `strikes`, XP bis L 10); andere Werte 0 (das Gym ist neu).
5. **Logistik:** Wer schon P1 besitzt, bekommt Abholer mit Kapazität ≥ 1,2 × aktueller Produktion geschenkt (Träger, dann Rückezüge, dann Lkw; Ticker „Logistik schlüsselfertig übergeben.“); `log_pickup` gekauft → mindestens 4 Träger. Rückstand 0.
6. **Handholz:** lose Stämme der Welt → Hand-Polter (Clusterung im 20-m-Raster, Wert unverändert); Trage und Pritsche der Spieler bleiben.
7. **Wald:** F bleibt; C neu aus der neuen Konzession. Hand-Fällungen der Rotation 0 bleiben, spätere Rotationen werden verworfen. **Nachwuchs alter Stände wird Plantage:** je Chunk mit `plant_age ≥ 0` ein Los „legacy“ (Plätze im 4-m-Raster, Alter aus `plant_age`, höchstens 20 min). Ticker „Altbestand in Plantagenbewirtschaftung überführt.“
8. **Werkzeuge/Fahrzeuge:** Besitz bleibt, Werte nach Tabelle 3.4 (Axt bis Kettensäge sinken in h, dafür wirkt N^0,85).
9. Checkpoints p3/p5/p10 aus dem Simulator neu; Migrationstest mit je einem v6-Stand bei P2, P5, P9 (Digest nach Laden und Weiterspielen gleich wie nach Durchspielen).

---

## 11. `balance.json` – Schema-Skizze

```json
"company_ranks": [{"id": "k0", "name_key": "RANK_K0_NAME", "turnover": 0.0, "outfit": "day_laborer"},
                  {"id": "k1", "name_key": "RANK_K1_NAME", "turnover": 600.0, "outfit": "day_laborer", "ticker_key": "TICKER_RANK_K1"}],
"hand": {"stat_exponent": 0.85, "carry_bonus_per_str_levels": 5, "trader_mult": 1.25},
"character": {"level_cap": 25, "cap_per_skill": 5, "xp_base": 40.0, "xp_growth": 1.15, "gym_plateau_level": 25, "gym_plateau_mult": 0.5,
  "str": {"hit_per_level": 0.05}, "sta": {"sp_base": 100.0, "sp_per_level": 8.0, "regen_base": 10.0, "regen_per_level": 0.5, "regen_delay_s": 1.0, "walk_regen": 0.4},
  "spd": {"move_per_level": 0.012, "cadence_base": 4.0, "cadence_per_level": 0.01, "sprint_cost_per_level": 0.01},
  "costs": {"sprint_sp_s": 10.0, "carry_sp_s": 0.3, "cart_sp_s": 0.1, "plant_sp": 2.0}, "exhausted": {"until": 0.3, "cadence": 0.35, "walk": 0.8},
  "xp": {"per_hit": 1.0, "per_sp": 0.1, "per_sprint_m": 0.12, "per_carry_m": 0.05, "per_plant": 1.0}},
"gym": [{"id": "bench", "model": "gym/gym_bench_press", "xp": [8, 0, 0], "sp_s": 10.0}],
"shop": [{"id": "gloves", "cat": "gear", "cost": 60.0, "req": "", "effects": [{"type": "hit_mult_foot", "value": 1.5}]},
         {"id": "planting_crawler", "cat": "vehicle", "cost": 2000000.0, "req": "harvester", "vehicle": "planting_crawler"}],
"consumables": [{"id": "beer", "cost": 4.0, "price_index": 3.0, "duration_s": 180.0, "effects": [{"type": "regen_mult", "value": 1.6}],
                 "stack_rules": [{"count": 3, "window_s": 600, "buff": "residual", "duration_s": 300}]}],
"haulers": {"logs_per_tree": 3.2, "kinds": [{"id": "carrier", "rate_st": 0.8, "cost": 15.0, "growth": 1.15, "max": 30, "req": ""}],
            "rush_after_s": 600.0, "rush_factor": 0.4, "pile_size": 60, "front_pile_every": 1500.0, "max_piles": 48, "skid_radius": 20.0},
"forestry": {"grid_m": 4.0, "rot_s": [240, 540, 720], "growth_s": [240, 720, 1200], "harvest_value": [0.5, 1.0],
             "tree_weight": 0.57, "price_factor": 0.8, "sapling_cost_frac": 0.05, "max_lots": 4096, "max_slope_deg": 25.0,
             "kinds": [{"id": "gardener", "plant_s": 0.2, "cost": 400.0, "growth": 1.15, "max": 40, "req": ""}]}
```

`req` ist die ID des Vorgängers in derselben Reihe bzw. demselben Pfad (leer = keiner); ein `req_rank` gibt es nicht. `tools[]` bekommen `req`, `sp_cost`, `xp`; `trees_per_click` heißt in der Doku „Ä je Treffer“ (Feldname bleibt). `vehicles[]` bekommen `req`, `tool_trees`; `tool_upgrade` entfällt. `upgrades[]` bekommen `req` und `path`. Effekt-Typen neu: `hit_mult_foot`, `hit_mult`, `vehicle_hit_mult`, `regen_mult`, `sp_max_mult`, `cadence_mult`, `sprint_cost_mult`, `carry_add`, `xp_mult`, `gym_xp_mult`, `level_cap_add`, `hauler_mult`, `trader_mult`, `rush_after_add`, `plant_growth_mult`, `plantation_price_mult`, `plantation_auto`, `stump_grinder`. Effektwerte in Beschreibungen prüft `test_i18n_keys.gd`.

---

## 12. Simulator, Profile und Asserts

### 12.1 Erweiterungen in `tools/balance_sim.gd` / `balance_runner.gd` / `balance_profiles.gd`

- Derselbe Core (`Company`, `Character`, `ShopCatalog`, `LogPiles`, `Plantation`); keine eigene Formel.
- **Hand im Simulator:** Treffer/s = Profil-Klicks × Duty (3.2, mit Buffs) × Tempo-Faktor; Laufwege zum Händler über Trage-Modell (Trage voll → Hin- und Rückweg mit Gehtempo, Strecke aus Front-Radius), ab dem ersten Träger nur noch, wenn sich der Aufschlag lohnt.
- **XP und Gym** nach Profil-Plan; **Boosts** nach Profil-Regel; **Abholer** nach Regel „Kapazität ≥ 1,1 × Produktion, sonst nächster Abholer, wenn bezahlbar“ (aktiv), beim Besuch (idle).
- **Plantage** als Aggregat (Lose in Takt-Buckets von 30 s), Gärtner/Raupen/Erntetrupps gierig mit 1.800-s-Horizont.
- Laufzeit: Durchläufe von 10–90 h; „normal“, „aktiv“ und „idle“ mit 30-s-Schritten, „nur Charakter“, „nur Automatik“ und „werkmuffel“ mit 60-s- bzw. 10-min-Schritten; Abbruch „nur Charakter“ bei 3 × normal + 1 min, „nur Automatik“ bei 2,5 × normal + 1 min, „werkmuffel“ bei 90 h. Ziel: Simulator-Schritt im Standardlauf von `verify.sh` weiter ≤ 4 min (Profile auf parallele Prozesse verteilen, wie GUT; Langläufer notfalls nur in `VERIFY_FULL=1`).
- CSV-Spalten neu: `rank` (Titel), `hand_income`, `auto_income`, `plant_income`, `hand_share`, `duty`, `sp`, `lvl_str`, `lvl_sta`, `lvl_spd`, `backlog_st`, `haul_cap`, `delivered_st`, `rush_value`, `plant_stock`, `plant_mature`, `consumable_spend`, `gym_s`.

### 12.2 Profile

Leitprofil ist **„normal“** (Vision, `docs/HOLZWIRTSCHAFT.md` 11.3). Bauverhalten im Werk je Profil wie dort; hier steht das Fortschritts-Verhalten.

| Profil | Klicks | Charakter | Kaufverhalten | Ziel-Spielzeit |
|---|---|---|---|---|
| **normal** (neu, Leitprofil) | 4/s in der ersten Stunde, danach 1,5/s, Duty aus Ausdauer; spielt 2-h-Sitzungen mit Pausen (offline) | Gym 90 s alle 15 min (erste 2 h), danach 60 s alle 30 min; Bier, wenn Wirkung abgelaufen und ≤ 1 % Kapital | kauft binnen 20 min nach Erschwinglichkeit, Abholer ≥ 1,1 × Produktion, Forst mit 1.800-s-Horizont | **≈ 20 h** (Fenster 15–28 h) |
| **aktiv** | 5/s in der ersten Stunde, danach 2/s | Gym 90 s alle 10 min (erste 2 h), danach 60 s alle 20 min; Bier wie normal; Zigarette bei SP < 20 % | gierig, spielt am Stück | **≈ 10 h** (Fenster 8–14 h), nie unter 7 h |
| **idle** | 4/s bis zum ersten Tagelöhner, danach nie | kein Gym, keine Boosts | beim Besuch alle 1–2 h, Abholer zuerst | ≤ 2 × normal, nie festhängen |
| **ungeschickt** | 2/s → 0,5/s | Gym unregelmäßig; trinkt 4 Bier am Stück (Restalkohol, Nachwirkung), raucht | 40 % Spontankäufe, Abholer mit Verzug, kein Personal | **≤ 40 h**, nie festhängen |
| **werkmuffel** | wie normal | wie normal | wie normal, baut nie | ≥ 3 × normal, also **> 60 h** (W2) |
| **nur Charakter** | 5/s in der ersten Stunde, danach 4/s (Fahrzeug) | Gym 3 min alle 12 min bis zu den Obergrenzen, alle Fertigkeiten, Boosts wie aktiv | kauft **nie** Belegschaft oder Effizienz; Forst-Personal **ja** (7.5: ohne Plantage endet der Urwald vor dem Ziel); Shop, Logistik, Fabrik (Bot-Module wie normal) erlaubt | 1,5–3 × normal (Ergebnis ×1,44, Zielkonflikt) |
| **nur Automatik** | 4/s bis zum ersten Tagelöhner, danach nie | kein Gym, keine Boosts, keine Fertigkeiten | ständig anwesend, gierig, alles außer Charakter-Pfad und Verbrauchsgütern | 1,25–2,5 × normal |
| Varianten | „normal ohne Gym“, „normal ohne Boosts“ (je ein Lauf, für G11/G13) | | | |

### 12.3 Asserts

Alle Zeitgrenzen sind auf den Durchlauf von ≈ 20 h umgestellt (Stand 2026-12-01, alle Zahlen Startwerte) (Fassung 1: Minuten bei „aktiv“ ≈ 2:40).

| # | Assert | gilt für | Grenze |
|---|---|---|---|
| G1 | Anteil Eigenleistung am Einkommen (30-min-Mittel) | normal | 100 % bis zum ersten Tagelöhner; ≥ 60 % bei 1,3 h; ≥ 45 % bei 2,7 h; **Kipppunkt** (Crews ≥ Hand) bei 2,7–4,7 h; bei P10 5–25 % |
| G2 | Gesamtzeit | normal / aktiv + Streuung | normal ≈ 20 h (Fenster 15–28 h); aktiv ≈ 10 h (Fenster 8–14 h), nie unter 7 h; ungeschickt ≤ 40 h |
| G3 | **nur Charakter**: Spielende, kein Fäll-Crew-Kauf (Selbsttest), keine Lücke ohne Kauf > 3 h | eigener Lauf | 1,5–3 × normal |
| G4 | **nur Automatik**: Spielende, nie festgehangen | eigener Lauf | 1,25–2,5 × normal |
| G5 | Mischung lohnt | normal vs. G3/G4 | normal ≤ 0,8 × beide |
| G6 | Ausdauer spürbar, aber nicht lähmend: Duty im Mittel; Erschöpfungen in den ersten 30 min; Zeitanteil erschöpft | normal | 0,65–0,85; ≥ 3; ≤ 25 % |
| G7 | Charakter-Stufen | normal / nur Charakter | normal: Kraft ≥ 8 bei 1,3 h, ≥ 15 bei P5, ≤ 30 am Ende; nur Charakter: ein Wert erreicht 40 |
| G8 | Polter-Rückstand (zeitgewichtet, in Sekunden Produktion) | normal / idle | normal ≤ 120 s, nie > 600 s; idle: Einkommen nie 0 länger als 2 h nach dem ersten Tagelöhner |
| G9 | Logistik-Ausgaben / alle Ausgaben bis P10 | normal | 2–10 % |
| G10 | Plantagen-Anteil am Einkommen (P5 bis P10, Mittel) | normal | 10–30 %, keine Phase > 40 % |
| G11 | Boosts: Lauf ohne Boosts / normal; Verbrauchsgüter-Ausgaben | Variante / normal | ≤ 1,12; ≤ 3 % |
| G12 | Keine Weichen, keine Pfad-übergreifende Voraussetzung, kein `req_rank`, jeder Knoten über seine Vorgängerkette erreichbar | Daten (Test) | – |
| G13 | Gym: Lauf ohne Gym / normal | Variante | 1,03–1,15 |
| G14 | entfällt; ersetzt durch die Werks-Asserts W1–W12 (`docs/HOLZWIRTSCHAFT.md` 11.4); bis M5.9 gelten F1–F10 des umgesetzten Werks | – | – |
| G15 | Wald: ohne Pflanzen kein Baum hinter der Front (Test); **Plantagenernte zählt zu F, der Urwald-Rang bleibt (Test, 7.5)**; Spielende genau bei F = Ziel (Endlos: kein Spielende); Stumpf-Zustand aus Zeitleiste reproduzierbar (Test) | Test | – |
| G17 (neu, 7.5) | Plantagen-Kreislauf: Anteil der Plantagen-Ä am Zuwachs des Ziels je Phase; Urwald vor dem Ende erschöpft | normal | P5–P6 ≥ 5 %, ab P8 ≥ 25 % und steigend; Plantage trägt am Ende ≥ 5 % des Ziels |
| G16 (neu) | Gegenwind: Verlust durch Störungen ohne vorbeugendes Personal / mit passendem Personal (18.5) | normal | 5–15 % / ≤ 3 % |

**Bestehende Asserts, angepasst:** erster Baum 40–90 s (bleibt), Bastelschere nach ≤ 2 Bäumen (bleibt), erster Kauf < 3 min (bleibt), Kettensäge ≥ 30 % der Spielzeit (bleibt), in der ersten Stunde nie > 3 min und danach nie > 20 min ohne kaufbares Angebot (Shop zählt mit; Bauaufgaben zählen nach W11), neue Produzentenstufe alle 1–2 h (statt 10–20 min), P10 2–10 %, Finale ≤ 30 min (statt ≤ 10 min), Kapital ≤ 1e15 (bleibt), Start-Rate 60 s nach dem ersten Produzenten **0,02–0,4**, Baumrate je Stufe **×7–9,5**, Einkommen je Stufe ×20–30 (Hand + Crews + Plantage + Werk), Abholservice F9 → „erster Träger ≤ 10 min nach dem ersten Tagelöhner“, `haul_duty` entfällt.

### 12.4 Stellschrauben (Reihenfolge)

1. `hand.stat_exponent` γ (0,80–0,90) für G1/G3; 2. **Preise der Freischaltungen** (Vorgänger-Ketten, P1-Grundpreis) für die Zeitpunkte aus 1.2; 3. `base_rate` P1–P3 für den Kipppunkt; 4. Abholer-Raten und `rush_factor` für G8/G9; 5. Plantagen-`price_factor` für G10; 6. Ausdauer-Regeneration/Kosten für G6; 7. Gym-XP, XP-Kurve und Boost-Stärken für G7/G11/G13; 8. Störungsraten und Personal-Wirkung für G16; 9. erst danach Produzenten, Produktlinien, Werk. Jede Änderung ins Änderungslog und nach `docs/BALANCING.md` (neuer Abschnitt 2d).

---

## 13. Ton (Beispiele, DE; EN wird je Teil neu geschrieben, nicht übersetzt)

| Key | Text |
|---|---|
| `RANK_K0_NAME` … `RANK_K10_NAME` | Ich-AG · Einzelunternehmen · GmbH in Gründung · GmbH · Holding · AG · Konzern · Mischkonzern · Weltmarktführer · Systemrelevant · Alternativlos |
| `TICKER_RANK_UP` | Umfirmierung abgeschlossen. Die Verantwortung bleibt beim Vorgänger. |
| `MERCHANT_GREETING` | Holz rein, Geld raus. Fragen kosten extra. |
| `MERCHANT_SELL` | Gewogen, gezählt, statistisch hochgerechnet. |
| `MERCHANT_BROKE` | Bei dem Kontostand empfehle ich das Zahnstocher-Sortiment. |
| `CONS_BEER_DESC` | Kaltgetränk. Isotonisch im weiteren Sinne. |
| `CONS_BEER_RESIDUAL` | Restalkohol. Fahrzeuge fahren mit Assistenz. Der Assistent sind Sie. |
| `CONS_CIG_DESC` | Konzentrationshilfe mit Filter. Rauchpause ist Arbeitszeit. |
| `CONS_CIG_LUNG` | Lungenvolumen vorübergehend ausgelagert. |
| `CONS_FLASK_DESC` | Betriebsklima zum Mitnehmen. |
| `CHAR_EXHAUSTED` | Leistungsträger in Regenerationsphase. |
| `GYM_PASS_DESC` | Betriebssport. Die Teilnahme ist freiwillig verpflichtend. |
| `GYM_CHOP_STUMP_DESC` | Hackstumpf. Das einzige Holz, das hier bleibt. |
| `SKILL_CHOP_DESC` | Hiebtechnik. Weiterbildung auf eigene Rechnung. |
| `HAUL_CARRIER_DESC` | Werkstudent mit Rückentrage. Praktikumsvergütung nach Gewicht. |
| `HAUL_RUSH` | Fremdlogistik hat übernommen. Konditionen marktüblich. |
| `PILE_SIGN` | Polter Nr. {0} – Eigentum der Konzernstatistik. |
| `FOREST_GARDENER_DESC` | Aufforstungsfachkraft, Teilzeit. Pflanzt, was die Bilanz verlangt. |
| `FOREST_CRAWLER_DESC` | Pflanz-Raupe „Grünes Versprechen“. Hält, was sie verspricht: Reihen. |
| `FOREST_AUTO_DESC` | Kreislaufwirtschaft. Der Kreis ist die Plantage. |
| `PLANTATION_VALUE` | Plantagenholz wird nach Urwald-Statistik bewertet. Das Gutachten liegt vor. |
| `STUMP_ROTTED` | Stubben rückstandsfrei zurückgebaut. Natürlich. |
| `TICKER_LAST_PRIMARY_TREE` | Der Urwald ist vollständig in Wirtschaftswald überführt. |
| `QR_SELF` | Eigenleistung der Geschäftsführung: {0} %. |

Keine realen Marken (Bier ohne Etikett-Marke, Zigaretten als „Konzentrationshilfe“), keine Gesundheitswarnung und kein Moral-Text; Zielscheibe ist die Firmensprache, nicht der Spieler.

---

## 14. Assets

**Vorhanden (CC0, eigene Generatoren):** `gym/` (Halle, sechs Geräte mit Actions und Empties, `gym_hall_far`), `merchant/` (Figur mit zehn Actions, Bude mit `open_till`/`ring`/`weigh`, `_far`), `tools/drinks/` (Bierflasche voll/leer, Flachmann, Schnaps, Gläser), `tools/smoking/` (Zigarette, Schachtel, Feuerzeug, Aschenbecher, Kippen), `props/drinks/` (Bierkisten), `tools/gadgets/` (Schaufel, Setzlingstopf, goldene Kettensäge), `vehicles/forwarder`, `vehicles/logging_truck`, `yard/back_carrier`, `yard/hand_cart`, `trees/log_cut`, `stump_fresh`, `stump_old`, `tree_young`, `goods/good_log`, `good_seedling`, `nature/moss_cushion`, `character/player.glb` (vier Outfits, Actions `carry_logs`, `push_cart`). Alle bis zum Einbau im `exclude_filter` von `export_presets.cfg`; mit dem Einbau herausnehmen und in `docs/CREDITS.md` die Spalte „Verwendung“ fortschreiben.

**Fehlt (Blender-Prompts beim User anfragen, bis dahin Platzhalter):**
1. **Pflanz-Raupe** „Grünes Versprechen“ (+ `_far`): kleines Kettenfahrzeug, Fahrerkabine, Setzlings-Magazin hinten, Pflanzschar mit Empties `plant_l`/`plant_r`, Actions `drive`, `plant`. Platzhalter: `bulldozer` ohne Schild mit Kisten.
2. **Plantagenbaum „Hybridpappel“** mit `_mid`/`_far` (schlank, gleichförmig, 9 m). Platzhalter: `tree_young` × 1,4.
3. **Polter-Schild** (Holzpfahl mit Nummernschild) – optional, sonst `yard/rank_sign`.
4. **Ego-Animationen** Trinken, Rauchen, Pflanzen (Hände `tools/hands`): als Tween im Code möglich, keine Datei nötig.
5. **Icons** (Blatt E, 28 Stück): elf Konzernstufen-Plaketten, Ausdauer, Kraft, Tempo, Kaltgetränk, Zigarette, Flachmann, Schaufel, Setzling, Handschuhe, Schuhe, Fitnessuhr, Gym-Abo, Träger, Rückezug, Holz-Lkw, Gärtner, Raupe, Erntetrupp, Pfad-Plaketten `path_logistics`, `path_forestry`, `path_character`.

---

## 15. Aufteilung in sechs Teile (je eine Session)

Vor jedem Commit `scripts/verify.sh` grün (Standardlauf; bei Teilen mit Bildern `SHOTS=…`); je Teil ein PR mit Checkliste und Playtest-Fragen; Abweichungen ins Änderungslog von `docs/PLAN.md`; nichts aus späteren Teilen vorziehen außer Datenmodell-Vorsorge (alle v7-Blöcke kommen in B1).

**Zuordnung zu den Meilensteinen (`docs/PLAN.md` Abschnitt 5, Stand 2026-12-01):** B1 + B2 = **M5.8** (vor der Fabrik F3, damit der Pfad „Fabrik“ gleich mit Vorgänger-Gates gebaut wird); B3 + B4 + B5 = **M5.10**; B6 = Gesamtabnahme in **M5.11**. Sichtbares Trinken/Rauchen, Personal-Zuweisung und Gegenwind: **M6**; Prestige und mehrere Karten: **M7**.

| Teil | Inhalt | Abnahme |
|---|---|---|
| **B1 – Fortschritts-Kern und Charakter** (kaum Grafik) | `company.gd` (Titel), `character.gd`, `defs_progress.gd`, `shop_catalog.gd`; **Vorgänger-Gates** überall, Konzernstufe nur Titel; Weichen aufgelöst; Skilltree mit **sechs** Pfaden (Logistik und Forst zunächst mit Platzhalter-Knoten ohne Wirkung; Fabrik mit den Produktlinien, Werks-Knoten folgen in M5.9); Klickformel `h · m · N^γ`; Ausdauer im Takt (`body.run`), Erschöpfung (verlangsamt), XP, Buffs; Befehle `shop_buy`, `shop_sell`, `consume`, `gym` (Kern); provisorische Shop-Liste im Tab-Menü; **Spielstand v7 mit allen Blöcken** (Werks-, Personal- und Störungsblöcke leer) und Migration (Punkte 1–4, 8, 9); Simulator: Profil „normal“, „nur Charakter“, „nur Automatik“, Varianten, Asserts G1–G7, G11–G13, alle Zeitziele auf ≈ 20 h (Startwerte); Checkpoints; `docs/BALANCING.md` 2d | alle Asserts grün oder begründet; normal ≈ 20 h (Fenster 15–28 h), aktiv ≈ 10 h (Fenster 8–14 h, nie unter 7 h), ungeschickt ≤ 40 h; nur Charakter 1,5–3 × normal; Migration v6 → v7 (drei Stände); Determinismus (zweimal, Laden, Digest); Abdeckung Core ≥ 90 %; Graph-Test G12 (kein `req_rank`) |
| **B2 – Holzlogistik und Forst im Kern** | `log_piles.gd` (Rückstand, Hand-Polter, Abholer, Notabholung, geschlossene Form), `front_log.gd`, `plantation.gd`; `concession.gd` eine Rodung + `logs_per_tree`; Abholer liefern an Annahmen (sobald das Werk F3 sie hat) bzw. an den Händler; Befehle `pile_take/put`, `plant`, `strike_plant`; Logistik- und Forst-Knoten mit Wirkung; Migration Punkte 5–7; Simulator mit Plantage, Asserts G8–G10, G15 | „Abholer unendlich ⇒ Rohholz-Einkommen ohne Logistik bitgleich“; Offline 2 h mit Rückstand und Plantage; Bisektion deterministisch; Werks-Asserts des umgesetzten Stands grün (bis M5.9 F1–F10); werkmuffel > 60 h; Gesamt-Balancing aller Profile |
| **B3 – Händler, Shop und Ausdauer in der Welt** | Händler-Bude und Figur mit Actions, E-Interaktion (Verkauf, Shop), Shop-Fenster mit vier Reitern, Ausdauer-/Level-/Titel-HUD, Sprint und Tragen kosten sichtbar, Erschöpfungs-Effekt, Outfits nach Titel; Bier/Zigarette/Flachmann kaufbar und wirksam (Darstellung in der Ego-Hand folgt in M6) | Smoke-Test kauft und verkauft per Befehl am Tresen; Screenshots DE 1280 × 720: Händler (wave, weigh, count_money), Shop je Reiter, HUD erschöpft; **Playtest** 20 min ab Neustart |
| **B4 – Gym und Charakter-Pfad** | Gym-Halle in der Werkssiedlung (Front/Dach ausblenden innen), sechs Geräte mit `camera_use` und Geräte-Actions, Satz-Anzeige, XP-Leiste, Zirkeltraining, Getränkeautomat und Aschenbecher, Charakter-Pfad im Skilltree mit Icons | Bot trainiert an allen sechs Geräten (Befehle), XP und Stufe steigen wie die Formel; Screenshots: Halle außen/innen, jedes Gerät in Benutzung, Charakter-Pfad; **Playtest** 15 min ab Checkpoint P2 |
| **B5 – Polter, Abholer, Verrotten, Pflanzen in der Welt** | Polter-MultiMesh (Front und Hand), Rücken der gefällten Stämme, Träger/Rückezug/Lkw-Fahrten, Stumpf-Verrottung, Kahlflächen-Boden ohne Nachwuchs-Schicht, Pflanzen von Hand, Gärtner, Pflanz-Raupe (fahrbar), Raupen-Kolonne, Erntetrupps, Plantagen-Darstellung mit Wachstum | Benchmarks `foot_start`, `front_p5`, `plantation_max` ≤ 3 Mio. Dreiecke inkl. Schatten; Screenshots: Front-Polter mit Träger, Hand-Polter, Rückezug lädt, Lkw-Kolonne, Stumpf frisch/morsch/zerfallen, Kahlfläche, Hand-Pflanzung, Raupe in Fahrt, Plantage 4/12/20 min, Plantage aus 300 m; **Playtest** 20 min ab Checkpoint P5 |
| **B6 – Abnahme** (in M5.11) | Balancing-Feinschliff aller Profile zusammen mit dem Werk, Texte DE und EN (EN neu geschrieben), Ticker/Quartalsbericht/Erfolge, Telemetrie-Spalten, Durchlauf-Bot mit Shop, Gym, Abholern, Plantage und Werk bis zum Spielende, Checkpoints, CREDITS/Lizenz-Screen, `export_presets.cfg` | `VERIFY_FULL=1` grün; alle Asserts grün; Ton-Regeln geprüft; **Playtest** 30 min ab Neustart + Checkpoints P5, P8 |

Abhängigkeiten: B1 → B2 → B3 → B4; B5 nach B2 (parallel zu B3/B4 möglich); B6 zuletzt. Kürzungsreihenfolge: Flachmann, eigener Rückezug, Profi-/Goldene Kettensäge, Zirkeltraining.

**Verweise in anderen Dokumenten:** PLAN 2.2 (Werkzeug-Leiter, Weichen), 2.3 (Pacing-Ziele), 2.6 (MVP: „Upgrades inkl. Entweder-oder“ → „ohne Weichen“), 3.3 (v7) und `docs/FREIE_WELT.md` 0d (Rotationen) bekommen mit B1 je einen Verweis auf diese Doku.

---

## 16. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Handphase bis zum ersten Tagelöhner (≈ 30 min) fühlt sich zäh an | Acht Werkzeuge, Händler, Gym und Bier in der ersten halben Stunde; Assert „nie > 3 min ohne kaufbares Angebot“ zählt den Shop mit; Playtest-Frage B3 |
| Ausdauer nervt („ich will nur hacken“) | Duty-Fenster 0,65–0,85 (G6), Erschöpfung verlangsamt statt sperrt, Regeneration im Stehen schnell, Bier billig |
| γ-Formel macht die Hand spät zu stark oder zu schwach | G1 mit Fenster bei P10; Stellschraube γ zuerst; Fahrzeug-h getrennt einstellbar |
| „Nur Charakter“ dauert > 3 × normal | γ ↑, Leistungsgrenze früher, Fahrzeugbeherrschung stärker; G3 hält es fest |
| Abholer-Logistik als Strafe | Notabholung zu 40 % verhindert Stillstand; Migration schenkt Kapazität; Empfehlung zeigt „Rückstand: 3 min – Träger anheuern“ |
| Plantage dominiert das Einkommen | `price_factor` und Raten-Obergrenzen; G10 mit 40 %-Deckel je Phase |
| Spielstand-Migration verliert Wert | Erstattungen statt Löschen, Bestandsschutz-Geschenke, drei Migrationstests mit Digest |
| Simulator-Laufzeit sprengt den Standardlauf | 30-s-Schritte für die Langläufer, Profile auf zwei Prozesse, Seed-Streuung nur für aktiv/idle/ungeschickt |
| Rauchen/Trinken als Ton-Problem | Nur Firmensprache, keine Marken, keine Gesundheits-Pointe, keine Pflicht (G11); Annahme 4 |
| Meilenstein wächst | B5 und B4 sind trennbar; Kürzungsliste oben |
| 20 h ziehen sich (Fenster bis 40 h) | Linien alle 1–2 h, Personal, Gegenwind und Ausbau dazwischen; Asserts zu Angebotslücken und W11 |
| Gegenwind wirkt als Strafe | immer verhinderbar mit Personal, Zielwerte G16, Meldungen in Konzernsprache statt Warnton |

---

## 17. Offene Fragen an den User – Annahmen

Der User hat am 2026-12-01 alle fünf Annahmen bestätigt („Passt alles so“). Sie gelten jeweils als **bestätigt vom User 2026-12-01**.

1. **Spieldauer:** Handphase, Gym und Logistik verlängern den Durchlauf. Ist das in Ordnung?
   **Bestätigt vom User 2026-12-01:** **ja, aktiv darf länger dauern.** Durch die Vision ist die Frage ohnehin neu beantwortet: normal ≈ 20 h, aktiv ≈ 10 h, schlecht geskillt bis 40 h (Gesamtfenster 10–40 h).
2. **Reihenfolge:** Paket B als eigener Meilenstein vor dem Fabrik-Pfad?
   **Bestätigt vom User 2026-12-01:** **eigener Meilenstein.** B1/B2 bilden M5.8 vor der Fabrik F3 (M5.9), damit der Pfad „Fabrik“ nicht zweimal umgebaut wird; B3–B5 bilden M5.10.
3. **Koop – Besitz:** Werkzeuge und Fahrzeuge gehören dem Konzern, Charakter, Inventar und persönliche Ausrüstung je Spieler?
   **Bestätigt vom User 2026-12-01:** **ja, Konzern vs. Spieler** wie in 9.3: Werkzeugstufe und Fahrzeuge sind Konzernbesitz (alle nutzen dieselbe Stufe); Charakter, SP, XP, Buffs, Inventar und persönliche Ausrüstung (Handschuhe, Schuhe, Schaufel, Fitnessuhr) gehören dem Spieler.
4. **Rauchen sichtbar:** Zigarette in der Ego-Hand mit Rauch, Rauchpause nur im Stehen, nie in Fahrzeugen oder am Gerät?
   **Bestätigt vom User 2026-12-01:** **ja, sichtbar, ohne Marken** und ohne Warntext (Darstellung in M6).
5. **Erschöpfung:** Bei 0 Ausdauer Hacken verlangsamen oder sperren?
   **Bestätigt vom User 2026-12-01:** **verlangsamen** (Schlagtakt × 0,35, bis 30 % erreicht sind); Sperren wirkt im Dauerklick wie ein Fehler.

---

## 18. Vision-Ergänzungen (Stand 2026-12-01)

Grundlage: `docs/PLAN.md`, Abschnitt „Vision (Stand 2026-12-01)“. Im Werk gelten zusätzlich `docs/HOLZWIRTSCHAFT.md` 17.1–17.6.

### 18.1 Spieldauer und Pacing

- **Durchlauf 10–40 h** (gute Spieler ≈ 10 h, normal ≈ 20 h, schlecht geskillt bis 40 h), Leitprofil „normal“ ≈ 20 h (Abschnitte 1, 12). Der Satisfactory-artige Bauanteil (W4: 25–50 % der Spielzeit) und die Handphase füllen die Zeit; neue Produzentenstufen kommen alle 1–2 h, dazwischen liegen Ausbau, Logistik, Personal und Gegenwind.
- Kein „toter“ Abschnitt: In der ersten Stunde höchstens 3 min, danach höchstens 20 min ohne kaufbares Angebot; Bauaufgaben höchstens 90 min auseinander (W11).
- Offline: Crews, Abholer und Plantage laufen wie in 9.4 weiter, das Werk steht.

### 18.2 Prestige-Neustart

- Am Spielende (Finale, alle Bäume der Karte) wählt der Konzern eine **neue Karte** (z. B. Kongo, Borneo) und beginnt dort neu.
- **Mitgenommen:** dauerhafte Boni („Konzernerfahrung“), **Blaupausen** (`docs/HOLZWIRTSCHAFT.md` 17.2) und **Kosmetik** (Outfits, Lackierungen, Titel mit Prestige-Zusatz).
- **Neu beginnend:** Geld, Skilltree-Knoten, Shop-Besitz, Personal, Plantage, Polter, Werk (mit gratis Grundausstattung nach der Annahme in `docs/HOLZWIRTSCHAFT.md` 16).
- **Charakter (Vorschlag, Entscheidung in M7):** Die Werte beginnen wieder bei 0, die Konzernerfahrung gibt je Prestige +25 % XP und +5 auf die Stufen-Obergrenze (höchstens +15). So bleibt der Einstieg spürbar, geht aber schneller.
- Spielstand: gemeinsamer Block `prestige` (`docs/HOLZWIRTSCHAFT.md` 17.2) mit `level`, `bonuses`, `cosmetics`, `maps_done`.

### 18.3 Mehrere Karten

- Jede Karte ist kompakt und eigens gestaltet, mit eigenem Wald (eigene Zielzahl), eigener Konzession, Plantage, Poltern, Personal und eigenem Werk. Gereist wird per Flugzeug bzw. Hafen (Knoten im Pfad „Logistik“).
- Konzernbesitz (Werkzeugstufe, Fahrzeuge, Titel) gilt auf allen Karten; Personal und Bauten bleiben auf ihrer Karte.
- Simuliert wird nur die Karte, auf der der Host gerade ist; die übrigen ruhen wie offline (`docs/HOLZWIRTSCHAFT.md` 17.1). Im Koop reisen alle gemeinsam.

### 18.4 Personal mit Zuweisung

Alle angeheuerten Kräfte bleiben Rang-Knoten (Anzahl), können aber **Gebieten und Aufgaben zugewiesen** werden. Ohne Zuweisung arbeiten sie wie bisher (anteilig, vom Basislager nach außen); eine Zuweisung ist eine Optimierung, nie Pflicht.

| Rolle | Beispiel-Aufgabe | Wirkung der Zuweisung |
|---|---|---|
| Fäll-Crews (Belegschaft) | „dieses Feld roden“ | Schwerpunkt-Sektor der Front: Crews arbeiten zuerst im gewählten Sektor; das Rodungsmuster bleibt eine reine Funktion von (C, Sektor-Liste). *Vorschlag, Machbarkeit in M6 prüfen.* |
| Abholer (Logistik) | „diese Annahme beliefern“, „diesen Polterplatz räumen“ | Kapazität geht zuerst an das Ziel (`docs/HOLZWIRTSCHAFT.md` 17.3) |
| Gärtner, Raupen-Kolonne (Forst) | „diese Fläche bepflanzen“ | Pflanzen im Gebiet zuerst |
| Erntetrupps (Forst) | „diese Plantage pflegen“ | Ernte und Nachpflanzen im Gebiet zuerst |
| Sicherheitsdienst, Werkschutz | Gebiet oder Station | verhindert Proteste (18.5) |
| PR-Abteilung | Konzern | Presse und Proteste seltener |
| Wildtier-Management | Gebiet | verhindert Tier-Störungen (18.5) |

- Zuweisen per E-Karte am Objekt oder auf der großen Karte (M) mit Rechteck im 2-m-Raster (≤ 64 × 64 Felder); Befehle `staff_assign` und `staff_unassign` wie im Werk (`docs/HOLZWIRTSCHAFT.md` 17.3), gemeinsamer Spielstand-Block `maps.<karte>.staff`.
- Die Wirkung rechnet der Core über Zuweisungen, nicht über Figuren-Positionen (deterministisch, kein Pfadfinden im Core). Figuren gehen im Gebiet sichtbar Streife bzw. arbeiten dort.

### 18.5 Gegenwind: Proteste, Presse, Tiere und Natur

Mehr Gegenwind, bissiger im Ton (Vision), aber immer **verhinderbar mit Personal**. Alle Störungen kommen aus einem eigenen RNG im Spielstand, nur live, deterministisch (wie `docs/HOLZWIRTSCHAFT.md` 17.4).

| Störung | Wirkung | Vorbeugen |
|---|---|---|
| Umweltprüfer, Proteste an der Front | Fällen im Sektor 2–5 min langsamer bzw. gesperrt (bestehende Widerstands-Regeln, dunklerer Ton) | Sicherheitsdienst im Gebiet (−80 %), PR-Abteilung (−30 % konzernweit) |
| Presse | Preis −10 % für 10 min („Negativberichterstattung“) | PR-Abteilung |
| Affen klauen Werkzeug | Werkzeug fällt für 60 s auf die vorige Stufe zurück, Affe sichtbar mit Werkzeug | Wildtier-Management im Gebiet (−80 %) |
| Umgestürzte Bäume | blockieren Wege, Polterplätze und Bänder (`docs/HOLZWIRTSCHAFT.md` 17.4) | Instandhaltung, Randstreifen roden |
| Tropenregen, Gewitter | Abholer 20 % langsamer, Gewitter-Stromausfall im Werk | – (Wetter, siehe M5.13) |
| Waldbrand (M6) | verbrennt Polter und Plantagen-Lose in einem Gebiet | Brandschutz-Personal (*Vorschlag*) |

- **Zielwerte** (Assert G16, Profil „normal“): ohne vorbeugendes Personal 5–15 % Verlust, mit passendem Personal ≤ 3 %.
- **Umsetzung (M6 Teil 2, `docs/PLAN.md` Änderungslog 2026-12-02 „Gegenwind“):** `Incidents`, `balance.json` Abschnitt `incidents`; G16 als Ereignis-Lauf am echten Werk (ohne Personal 9,5 %, mit Personal 0,4 %). Brandschutz-Personal ist die Instandhaltung (`maintain` mit Abschlag `fire`), Proteste sind gesichtslos dargestellt.
- **Ton:** Zielscheibe ist die Konzernsprache („Natürliche Betriebsstörung. Die Natur wurde informiert.“). Tiere und Protestierende sind nie Opfer einer Pointe; keine realen Firmen oder Personen; kein Moral-Text.

### 18.6 Story und Figuren

Keine Quests; nur **kleine Sprüche** der Figuren (Händler, Prüfer, Crews, Personal) im Ticker und als Sprechblasen, je Sprache neu geschrieben.

### 18.7 Zuordnung

| Inhalt | Meilenstein |
|---|---|
| Zeitziele ≈ 20 h, Profil „normal“, Asserts | M5.8 (Kern), Feinschliff in M5.11 |
| Personal-Zuweisung, Gegenwind, G16, Waldbrand, sichtbares Trinken/Rauchen | M6 |
| Tag-Nacht, Regen, Gewitter | M5.13 |
| Prestige, mehrere Karten | M7 |

## Fabrik-Umbau Paket C (2026-12-02): Produzenten

Raten und Preise P1–P10 durch 10 geteilt und geglättet (Sprung <= x10, Bäume/s je Dollar streng fallend); 20 Plätze je Stufe (`producer_slots`), Ausbau über „Containerdorf I–III“ (Effekt `producer_slots_add`, je +10); Entlassen (Befehl `producer_dismiss`) erstattet 50 % der zuletzt gezahlten Stückpreise. Zahlen und Profilzeiten: `docs/PLAN.md` Änderungslog.

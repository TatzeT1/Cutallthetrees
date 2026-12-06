# Balancing – KAHLSCHLAG

Stand: 2026-11-28 (M4 Teil D, neu balanciert). Quelle der Werte: `data/balance.json`. Geprüft von `tools/balance_sim.gd`
(verify.sh Schritt 5). Alle Zahlen in diesem Dokument stammen aus einem Simulator-Lauf mit festem
Seed; die Tabellen und Diagramme erzeugt `scripts/plot_balance.py` aus den CSVs in `build/sim/`.

> **Nachtrag M5.6b (2026-11-30, Werkzeug-Leiter von ganz unten):** Start mit dem Zahnstocher und
> 0 $ (Abschnitt 2a). Simulator jetzt **85 Asserts, 0 verletzt, 12 Warnungen**; Spielende aktiv
> 2:10:26 (P1 0:04:00, P2 0:14:32, P10 2:06:18), idle 5:59:21, ungeschickt 5:26:42. Die Tabellen
> unten mit älterem Stand gelten sonst sinngemäß weiter; neue bzw. geänderte Zeilen sind markiert.

> **Nachtrag M5.7 Teil 1 (2026-11-28, Holzwirtschaft: Werk-Kern, Strom-Kern):** Der Preis je Baum
> hängt jetzt vom eigenen Werk ab (Abschnitt 2b). Simulator **95 Asserts, 0 verletzt, 13 Warnungen**
> (Laufzeit ca. 175 s inkl. Seed-Streuung und dem neuen Lauf „werkmuffel“); Spielende aktiv
> **2:16:35** (P10 2:12:26, Streuung 2:14:52–2:18:51), idle 7:01:05, ungeschickt 6:55:35,
> werkmuffel nach 40 h abgebrochen (P8 nach 20:26 h). Neue Warnung: F4 „ungeschickt“ (Auslastung
> 0,675 < 0,70, gewollt: baut mit 15 min Verzug und lässt Vollausbauten aus).

## 1. Kurzfassung

| Kennzahl | aktiv | idle | ungeschickt | Soll (Plan 2.3) |
|---|---|---|---|---|
| Spielende | 2:05:02 | 5:54:21 | 5:21:12 | aktiv 2–4 h, sonst ≥ 1:30:00, nie festhängen |
| P10 freigeschaltet | 2:00:52 | 5:45:51 | 5:13:15 | – |
| Fortschritt bei P10 | 3,01 % | 3,07 % | 5,54 % | 2–10 % (aktiv, idle als Assert) |
| Wald bei P10 übrig | 97,0 % | 96,9 % | 94,5 % | ≥ 50 % (alle) |
| P10 bis Spielende | 4:10 | 8:29 | 7:56 | ≤ 10 min |
| Baumrate bei P10 | 2,26e7/s | 5,9e6/s | 2,7e7/s | ~2–4e7 (aktiv) |
| Einkommen je Stufe (Mittel) | ×25,4 | – | – | ×20–30 (aktiv) |
| Kapital (max, ganzes Spiel) | 3,8e14 | 5,0e14 | 2,9e14 | ≤ ~1e15 |
| Erster Kauf / erstes Werkzeug (seit M5.6b) | 90 s / 90 s | – | – | < 3 min / < 3 min (aktiv) |
| Erster Baum mit dem Zahnstocher (M5.6b) | 60 s | – | – | 40–90 s (aktiv) |
| Kettensäge gekauft (M5.6b) | 44:08 (34 %) | – | – | ≥ 30 % der Spielzeit, vor P10 |
| Stufenabstände | 10,7–18,0 min | 22–52 min | 10–104 min | 10–20 min (aktiv) |
| Längste Zeit ohne bezahlbares Angebot | 90 s (seit M5.6b vor den Käufen gemessen) | – | – | ≤ 180 s (aktiv) |

Ergebnis (Stand M4 Teil D, nach dem Neu-Balancieren): **72 Asserts, 0 verletzt, 11 Warnungen**
(Laufzeit des Simulators ca. 85 s inkl. Seed-Streuung; vor Teil D: 12 Warnungen). Weg sind der
Wahrzeichen-Takt bei „aktiv“ (vorher Saarland 4,1 min) und die Ausreißer der Seed-Streuung von
„ungeschickt“ (Fortschritt bei P10 jetzt 3,5–12,6 % statt 4,8–43,9 %, Hauptlauf 5,5 % statt
19 % in M3). Die verbleibenden Warnungen sind in Abschnitt 7 einzeln begründet: einzelne
Stufenkosten außerhalb ×20–40 (7), Einkommen je Phase außerhalb ×20–30 (1, rechnerisch nicht
ganz behebbar), Wahrzeichen-Takt bei „idle“ und „ungeschickt“ (2) und die Seed-Streuung von
„ungeschickt“ (1).

## 2. Modell und Formeln

Der Simulator benutzt **dieselbe Core-Logik wie das Spiel** (`Economy`, `Simulation`,
`GameState`); er enthält keine eigene Wirtschaftsformel.

- **Kosten** des k-ten Stücks (k ab 0, nur gekaufte zählen): `cost(k) = base_cost · 1,15^k`.
  n Stück: `base · r^k · (r^n − 1)/(r − 1)`, Maximum über die Umkehrformel mit Nachkorrektur.
- **Baumrate** eines Produzenten: `base_rate · Einheiten · Upgrade-Mult · Meilenstein-Mult
  · globaler Mult · Ereignis-Mult`. Meilensteine bei 10/25/50/100 gekauften Stück
  (×1,25/×1,5/×1,5/×2), je Produzent vier Upgrades ×2 (bei 1/10/25/50 Stück).
- **Einkommen** = Bäume · $/Baum · Preisfaktor des Produzenten. $/Baum kommt aus der
  Veredelungskette (10 Stufen, je ×3,25: 1 $ → 40.500 $) mal Preis-Multiplikatoren aus den
  Entweder-oder-Paaren.
- **Preisfaktoren:** P5 (Brandrodung) 0,35; **P10 (Nanobots) 0,02** – die Nanobots zerlegen das
  Holz zu Staub. Das hält das Kapital im Finale klein (Abschnitt 7) und ist ein Mechanik-Gag.
- **Klick** = `Werkzeug · Klick-Mult + click_rate_pct · Bäume/s`. Seit M5.6b fällt der Zahnstocher
  1/255 Baum, die Kettensäge 15 Bäume (Werkzeug-Leiter, Abschnitt 2a).
  Je Stufe ein Upgrade „+1 % der Bäume/s pro Klick“ (9 Stück), Entweder-oder c2 bis +4 %.
  **Geld pro Klick** (`Economy.click_income`): Werkzeug-Anteil · $/Baum + `click_rate_pct ·
  Einkommen/s der Produktion`. Der Raten-Anteil wird also zum mittleren Preis der Produktion
  verkauft und umgeht die Preisfaktoren von P5 und P10 nicht.
- **P8 → P7:** jede Roboterfabrik baut 0,001 Drohnen/s; erzeugte Drohnen zählen nicht für
  Kosten und Meilensteine. Geschlossene Form: `n·t + s·t²/2`.
- **P10:** Verdopplung alle 30 s bis 1e12 Einheiten, nur live. Eine einzelne Einheit beendet
  das Spiel ab dem Kauf in gut 8 Minuten: `n0 · T/ln 2 · (2^(t/T) − 1) · 60.000 · Mult`.
- **Ereignisse:** Umweltprüfer alle 90–240 s für 12 s klickbar, Bonus ×3 für 30 s;
  Widerstand ab 15 min alle 10–20 min (seit M4 Teil C sechs Arten): Gerichtsstopp und Blockade
  −50 % bis bezahlt (60 bzw. 45 s Einkommen), ab P4 die Investigative Recherche (−25 %,
  erledigt sich nach 4 min), ab P5 die Lieferketten-Prüfung (−50 %, 75 s), ab P6
  Satellitenbilder (−40 %, 50 s), ab P8 der Klimagipfel (−25 %, erledigt sich nach 5 min).
  Die Art wird nur unter den schon möglichen Arten gewürfelt.
- **Aktives Nanobot-Finale (M4 Teil C):** Jeder Klick hebt die Wärmelast um 0,05; sie kühlt
  exponentiell ab (15 % je Sekunde). Bänder: ab 0 ×1, ab 0,25 ×1,3, ab 0,5 ×1,6, ab 0,8 ×2 auf
  das Tempo der Replikation (die Verdopplungszeit wird geteilt). Gleichgewicht bei c Klicks/s:
  h = c · 0,05 / 0,15, das oberste Band braucht also dauerhaft 2,4 Klicks/s, ab 3 Klicks/s
  droht die Notabschaltung (Wärmelast 1,0): 30 s nur Normalbetrieb (×1), Übertakten gesperrt.
  Weil die Notabschaltung nie langsamer als „gar nicht klicken“ ist, bleibt das Finale für jedes
  Profil höchstens so lang wie bei „idle“ (≤ 10 min). Der Faktor ändert sich nur an Bandgrenzen
  (t = ln(h / h_min) / k), die geschlossene Form gilt abschnittsweise weiter.
- **Startkapital 0 $** (seit M5.6b; vorher 10 $ = ein Tagelöhner). Man beginnt mit dem
  Zahnstocher; auch das Profil „idle“ fällt deshalb zu Beginn von Hand, bis der erste
  Tagelöhner gekauft ist.

Zeit läuft im Simulator über `Simulation.tick(state, dt)`, das für jedes dt exakt rechnet
(geschlossene Form zwischen Ereignisgrenzen). Kaufentscheidungen fallen zwischen zwei Schritten;
Schritte sind höchstens 15 s lang (aktiv: höchstens 5 s, damit er binnen 5 s auf Ereignisse
reagiert). Klicks werden je Schritt gebündelt (`Economy.click_many`). Ein Lauf bis 8 h Spielzeit
dauert 2–12 s.

## 2a. Werkzeug-Leiter von ganz unten (M5.6b)

Der Start war zu leicht (ein Baum in Sekunden). Jetzt beginnt man mit dem Zahnstocher und 0 $.
Ein Baum ist im Mittel 1 Holzwert-Baum (Kronenbaum 0,86, Urwaldriese 4,3, Jungbaum 0,14); bei
gehaltener Maustaste fallen 4 Schläge je Sekunde, das Profil „aktiv“ trifft anfangs 4,25-mal je
Sekunde. Werte aus `balance.json` `tools` (Schläge je mittlerem Baum = 1 / Bäume je Schlag):

| Stufe | Kosten | Bäume je Schlag | Schläge je Baum | Voraussetzung | gekauft (aktiv) |
|---|---|---|---|---|---|
| Zahnstocher | 0 $ | 0,0039 | 255 | – | Start |
| Bastelschere | 1,50 $ | 0,015 | 67 | – | 1:30 |
| Taschenmesser | 4 $ | 0,035 | 29 | – | 2:32 |
| Brotmesser | 8 $ | 0,07 | 14 | – | 3:26 |
| Gartenschere | 18 $ | 0,12 | 8 | 2 Tagelöhner | 5:05 |
| Fuchsschwanz | 40 $ | 0,2 | 5 | 4 Tagelöhner | 6:04 |
| Beil | 90 $ | 0,33 | 3 | 6 Tagelöhner | 7:46 |
| Rostige Axt | 200 $ | 0,5 | 2 | 10 Tagelöhner | 9:17 |
| Axt | 800 $ | 1,5 | < 1 (Kette) | 15 Tagelöhner | 11:03 |
| Spaltaxt | 7.000 $ | 5 | Kette | 1 Kettensägen-Trupp | 15:54 |
| Kettensäge | 80.000 $ | 15 | Kette | 1 Harvester (P4) | 44:08 (34 % der Spielzeit) |

**Herleitung:** Der erste Baum mit dem Zahnstocher dauert 60 s (255 Schläge bei 4,25/s) und bringt
1 $ (Brennholz). Die Bastelschere kostet 1,5 Bäume; das Assert verlangt „bezahlbar nach höchstens
2 Bäumen“. Danach wachsen die Werkzeuge um ×2 bis ×2,3 je Stufe, damit der erste Tagelöhner nach
etwa 4 min kommt (10 $). Die Voraussetzungen ab der Gartenschere (2/4/6/10/15 Tagelöhner) lenken
Geld in die Belegschaft: Ohne sie steckte der gierige Käufer alles in Werkzeuge, die automatische
Rate wüchse kaum, und die Phase P1 → P2 würde zu lang. Spaltaxt und Kettensäge hängen an P2 bzw.
P4; so kommt die Kettensäge als Mid-Game-Werkzeug nicht vor 30 % der Spielzeit (Assert, Streuung
≥ 33 %). Gegenüber der alten Leiter (K2 nach 7 s, Motorsäge nach 9 min) ist die erste
Viertelstunde langsamer; die Gesamtzeit „aktiv“ steigt nur von 2:08 auf 2:10, weil das Klicken ab
der Mitte des Spiels vom Anteil „+x % der Bäume/s“ lebt, nicht vom Werkzeug.

**Neue Asserts (Profil „aktiv“):** erster Baum mit dem Zahnstocher 40–90 s (Ist 60 s), Bastelschere
bezahlbar nach ≤ 2 von Hand gefällten Bäumen (Ist 1,5), erster Kauf und erstes Werkzeug < 3 min
(Ist 90 s, statt < 30 s / < 60 s), Kettensäge ≥ 30 % der Spielzeit und vor P10 (Ist 34 %).

## 2b. Holzwirtschaft: Werk, Strom, Preis (M5.7 Teil 1)

Konzept: `docs/archiv/HOLZWIRTSCHAFT_F2.md` (Fassung 2; Nachfolger `docs/HOLZWIRTSCHAFT.md` Fassung 3). Code: `src/core/defs_factory.gd` (Daten, Validator,
Abgleich mit den Modell-Manifesten), `factory_layout.gd` (Zellen, Ports, Spielstand),
`factory_flow.gd` (Gleichgewichts-Rechner, Strom), `factory.gd` (Preis, Schichtmeldung, Kosten,
Musterwerke), `factory_commands.gd` (Befehle). Musterwerke: `tools/make_blueprints.gd` →
`tools/splice_blueprints.py` → `balance.json` `factory.blueprints`.

**Preisformel.** Weltstämme `wS = Konzession.world_rate(automatische Baumrate ohne Ereignisse und
Klicks, gefällt)`, Kapazität `cap_k` je Stufe aus dem Fluss-Rechner (St/s bei Vollast, Möbel mit
Wertgewicht), Auslastung `u_k = min(1, cap_k / wS)`, `u_0 = 1`, `u_9 = u_8`:

```
Preis = price_mult · (P_L − Σ_(k=1..L) ΔP_k · (1 − o_k) · (1 − u_k))      ΔP_k = P_k − P_(k−1)
o_k   = 0 / 0,7 / 0,7 / 0,55 / 0 / 0 / 0 / 0 / 0 / 0
```

Bei allen `u = 1` ist das bitgleich der alte Preis `price_mult · P_L` (Test). `u` wird nur bei der
**Schichtmeldung** gesetzt (alle 10 s Spielzeit, nach jedem Kauf, nach jeder Werksänderung); dazwischen
ist der Preis konstant, die geschlossenen Formen der Simulation gelten unverändert (die Meldung ist
eine Ereignisgrenze wie Umweltprüfer und Widerstand). Offline: Abschnitte von 10 s Echtzeit (2 h =
720), gebaut wird offline nie.

**Preis ohne Werk** (alle `u_k = 0` ab k = 1):

| Veredelung | Bauholz | Tropenholz | Palmöl | CO₂ | Biomasse | Bodenschatz | Biodiv. | Futures |
|---|---|---|---|---|---|---|---|---|
| Phase | P2 | P3 | P4 | P5 | P6 | P7 | P8 | P9 |
| Preis ohne Werk | 2,58 | 7,72 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 |
| Anteil am vollen Preis | 79 % | 73 % | 61 % | 19 % | 5,7 % | 1,8 % | 0,5 % | 0,2 % |

**Herleitung `o_k`.** Mit den Startwerten der Doku (0,7 bis P4, dann 0,4 / 0,15 / 0,04 / 0,01) war
„werkmuffel“ nach 15:29 h fertig (P9 nach 10:15 h; ab P9 rodet die Baumrate den Wald auch ohne Geld).
Fremdvergabe ab P5 = 0 brachte 37:56 h, erst `o_3` = 0,55 statt 0,7 bringt > 40 h (P8 nach 20:26 h,
P9 nie). Bis P4 bleibt das Spiel ohne Werk spielbar (61–79 % des Preises).

**Werk-Daten.** Rezepte mit doppelten Raten gegenüber der Konzepttabelle (Säge 40, Entrinder 80,
Leim 40, Tisch 40, Lack 40, Papier 40, Druckerei 40, Köhlerofen 20, Brikett 40, Pellets 40,
Pyrolyse 20, Gasometer 40, Baumschule 40, Waldbörse 80 je s bei Baureihe I), Werksnorm 60 / 120 /
240 / 480 St/s, Baureihe ×1 / ×2 (P5) / ×4 (P8) für Maschinen **und** Kraftwerke, Gelände 40 / 64 /
72 Felder. Brennwerte: Span/Rinde 2, Stamm 6, Pellets 8, Holzkohle 24, Diesel 20, Presskohle 40,
Pyrolysegas 40, Holzöl 60 MW·s; Großblock Wirkungsgrad ×1,5; Asche 0,02 je MW·s (Holz, Kohle).

**Musterwerke** (Vollausbau je Stufe allein, mit der Baureihe der Phase; F1):

| Stufe | Aufbau (Gruppen) | Teile | cap | Strom (Bedarf / Angebot) | Kosten (aktiv) |
|---|---|---|---|---|---|
| 1 Bauholz | 4 × (Annahme, Säge, Rampe, Heizwerk am Späne-Ausgang) | 24 | 160 | 20 / 80 MW | wenige 1.000 $ |
| 2 Tropenholz | 4 × (Straße A: Entrinder → Säge, Rinde → Leimküche; Straße B: Säge → Tischlerei (Tisch, Leim an in_2) → Lack; 2 Heizwerke) | 112 | 160 | 136 / 160 | ≈ 1× Veredelung |
| 3 Palmöl | 2 × 2 Straßen (Säge, Späne über Weiche → Papier → Pacht; Köhlerofen → Kohlekraftwerk) | 74 | 160 | 148 / 300 | |
| 4 CO₂ | 2 × (Papierstraße bis CO₂; Köhlerofen aus Stämmen gibt Asche an in_2; Kohle → Kohlekraftwerk) | 82 | 160 | 188 / 600 | |
| 5 Biomasse | 2 × (Entrinder → Säge; Rinde + Späne einer 2. Säge → Pelletpresse; Pyrolyse → Ölkraftwerk, Rohgas → Fackel) | 108 | 160 | 196 / 1.000 | |
| 6 Bodenschatz | 2 × (Papierstraße bis Schürfrecht; Holzkohle an in_2 und in die Pyrolyse; Gasometer → Gasturbine) | 64 | 160 | 316 / 1.200 | |
| 7 Biodiv. | 1 × (Papierstraße bis Artenpunkt; Baumschule mit eigener Säge; Großblock aus Holzkohle) | 51 | 160 | 312 / 2.304 | |
| 8 Futures | wie 7, am Ende die Waldbörse | 53 | 160 | 912 / 2.304 | ≈ 1× Veredelung |
| gesamt (P9, Baureihe III) | alle Vollausbauten | 568 | ≥ 160 je Stufe | 3.840 / 12.368 | 1,42e13 $ |

Der Grundausbau ist jeweils die erste Gruppe (stromautark, ca. 80 St/s); in den Stufen 7 und 8 sind
Grund- und Vollausbau gleich.

**Kosten.** Bauteil = `cost_frac` × Kosten der Veredelung, ab der es gebaut werden darf, je weiteres
Stück ×1,10 (Kraftwerke ×1,25); Abriss erstattet den zuletzt gezahlten Stückpreis (symmetrisch).
`cost_frac` 0,03, kennzeichnende späte Teile mehr (Pellet/Pyrolyse 0,1, Gasometer 0,15, Baumschule
0,3, Waldbörse 1,0; Kraftwerke Kohle 0,05, Öl/Gas 0,1, Großblock 0,25). Holzannahme: erste gratis,
weitere 1.000 $.

**Profile.** „aktiv“ spart nach jedem Veredelungskauf auf den Grundausbau (kauft solange nichts
anderes) und setzt den Vollausbau, sobald er höchstens 20 % des Kapitals kostet; „idle“ baut beim
Besuch; „ungeschickt“ mit 15 min Verzug und lässt 30 % der Vollausbauten aus; **„werkmuffel“** spielt
wie „aktiv“, baut nie (Schritte bis 60 s, Abbruch nach 40 h + 1 min, keine Streuung). Ein
Veredelungskauf zählt für bauende Profile mit voller Auslastung der neuen Stufe.

**Asserts F1–F10 (Stand dieses Laufs):**

| # | Prüfung | Ist | Soll |
|---|---|---|---|
| F1 | Vollausbau jeder Stufe allein, eigene Brennstoffkette | ≥ 160 St/s, φ = 1 | ≥ 150, φ = 1 |
| F2 | Gesamtwerk P9 (alle Vollausbauten) | kleinste Stufe 160, φ = 1, 568 Teile | ≥ 150 bei wS = 150, ≤ 1.000 Teile |
| F3 | Auslastung der neuesten Stufe ab P2, zeitgewichtet (aktiv) | 0,940 | ≥ 0,90 |
| F4 | dieselbe (idle / ungeschickt) | ≈ 0,71 / 0,675 (Warnung) | ≥ 0,70 (Warnung) |
| F5 | Werksausgaben / alle Ausgaben bis P10 (aktiv) | 7,7 % (ganzes Spiel 2,2 %) | 3–12 % |
| F6 | werkmuffel: nach 40 h nicht fertig, ≥ P6, keine Lücke ohne Kauf über 8 h | 40:01 h, P8, längste Lücke 7:20 h | > 40 h |
| F7 | Preis ohne Werk bei P8 | 0,5 % | ≤ 10 % |
| F8 | Drosselung am Stück (aktiv) | 0 s | ≤ 60 s |
| F9 | Abholservice gekauft (aktiv, seit Teil 2) | 9:23 min | ≤ 12 min |
| F10 | Tick-Teilung (60 s = 600 × 0,1 s) und Offline 2 h in Abschnitten | GUT-Test grün | bitgleich |

**Wirkung auf das Pacing.** Spielende aktiv 2:16:35 statt 2:10:26 (+4,8 %, Ziel ≈ 2 h 15 min), alle
Stufenabstände 10,5–18,3 min. Die Wartezeit auf den Grundausbau kostet vor allem bei P9 Zeit
(Waldbörse ≈ 1,4e13 $; P9 → P10 jetzt 17,3 min statt 12,6 min). idle 7:01 h (+1:02 h: baut nur beim
Besuch, 10–15 min Verzug je Stufe), ungeschickt 6:56 h (+1:29 h).

**Stellschrauben (Reihenfolge):** `factory.outsourcing` (zuerst `o_3`, dann `o_1..2`), Waldbörse-
`cost_frac` (bestimmt F5 und den Abstand P9 → P10), `FULL_CAPITAL_SHARE` im Simulator, Rezept-Raten,
Brennwerte der Kette (F1/F2).

## 2c. Handholz und Händler (M5.7 Teil 2)

Konzept: `docs/archiv/HOLZWIRTSCHAFT_F2.md` 7.3, 9.3. Code: `src/core/hand_logs.gd` (liegende Stämme, Wert,
Überlauf, Abholservice, Spielstand), `src/core/hand_log_commands.gd` (Befehle `hand_pickup` und
`hand_drop`, Umstellung des Schlags), Daten `balance.json` `hand_logs` und die Knoten `haul_strap`,
`haul_cart`, `log_pickup`.

**Regel.** Bis zum Abholservice zahlt ein Schlag nichts; jeder von Hand gefällte Weltbaum legt einen
Stamm am Stumpf ab. Wert beim Händler `Gewicht × Edelholz-Faktor × N × Preis je Baum × 1,25`
(N und Preis bei der Abgabe). Die Trage fasst 3 (Tragegurt 6, Handkarren 15), die Pritsche des
Pick-ups 20. Höchstens 200 Stämme liegen; der nächste geht an den Subunternehmer (halber Wert, mit
Abholservice voller Wert). Mit Abholservice zahlt der Schlag sofort wie bisher, die Träger holen
liegende Stämme nach 8 s (alte, unbezahlte Stämme ×1, bezahlte ohne Erlös); wer selbst zum Händler
trägt, bekommt den Aufschlag von 25 %.

**Simulator.** Die Profile schlagen bis zum Abholservice mit `(1 − haul_duty)` der Schläge (Laufwege,
erst ab dem ersten ganzen Baum) und bekommen das Klick-Einkommen × 1,25 (Abgabe beim Händler).
Seit dem Review (M5.7 Teil 2) hält der Simulator den Erlös zurück, bis wieder ein ganzer Baum
gefallen ist (vorher kein Stamm, nichts zu verkaufen); mit dem Abholservice wird der Rest frei. `haul_duty` je Trage-Stufe 0,20 / 0,15 / 0,10, geeicht gegen die
M5.6b-Asserts (erster Baum 40–90 s, zweites Werkzeug nach ≤ 2 Bäumen, erster Kauf < 3 min); damit ist
das Tragen gegenüber dem Abholservice etwa neutral (0,8 × 1,25 = 1,0) bis leicht besser (Handkarren
1,125). Der Abholservice ist ein Komfort-Kauf wie ein Fahrzeug: gekauft, sobald er ≤ 20 % des
Kapitals kostet, gierige Profile sparen darauf, wenn das Einkommen ihn binnen 120 s bezahlt. Preis
250 $ statt 400 $ (Konzept), sonst lag das Profil „aktiv“ früh um ≈ 4 min Einkommen zurück.

**Ergebnis (aktiv):** erster Baum 60 s, erster Kauf (Schere) nach 135 s und genau 2,00 Bäumen
(Grenze ≤ 2: der Erlös des ersten Stamms reicht noch nicht für die Schere),
Tragegurt 8:33, Abholservice 10:03 (F9 ≤ 12 min), ≈ 400 Stämme beim Händler; Spielende 2:18:52
(Ziel ≈ 2 h 15 min), alle 96 Asserts grün. „ungeschickt“ hat bei Zufallskäufen einen langen
Schwanz (30 Seeds: vorher 1, jetzt 3 Läufe über 8 h); die Streuung über 8 Seeds duldet deshalb
einen Ausreißer als Warnung.

## 2d. Fortschritt auf ≈ 20 h (M5.8 Teil B1)

Grundlage `docs/FORTSCHRITT.md` 3, 4.5, 12. Alle Werte Stand 2026-12-01, Standardlauf des Simulators.

- **Geldmaßstab:** alle Geldbeträge gemeinsam ×0,25 gegenüber dem Zwischenstand (Tempo unverändert, Kapital ≤ 1e15).
- **Eigenleistung:** `hand.stat_exponent` γ = 0,87. Fahrzeug-Werkzeuge h = 0,6 (Bulldozer) … 3,2 (Orbitalfähre).
- **Crews:** `base_rate` P1 0,05, P2 0,3, P3 1,1; `base_cost` P8 4,9e10, P9 1,56e12, P10 8,45e13 $.
- **Ausdauer:** Regeneration 5,5 + 0,15 · L SP/s; `sp_cost` Beil 1,25 … Spaltaxt 2,5, Kettensäge 1,25.

| Profil | Ende | P1 | P3 | P5 | P8 | P10 |
|---|---|---|---|---|---|---|
| normal | 17:41 | 0:33 | 3:34 | 6:41 | 11:39 | 17:36 |
| aktiv | 13:58 | 0:31 | 2:36 | 4:34 | 8:10 | 13:53 |
| ungeschickt | 35:14 | 0:37 | 5:49 | 8:10 | 21:22 | 35:04 |
| nur Automatik | 21:33 | 0:19 | 6:18 | 7:54 | 12:46 | 21:28 |
| nur Charakter | 24:41 | – | – | – | – | – |
| idle | 56:27 | 0:19 | 10:03 | 18:15 | 34:07 | 56:17 |

**Zielkonflikte (Warnung statt Assert, User-Entscheidung 2026-12-01):** idle ≤ 2 × normal und Kaufpause ≤ 3 h, W2 werkmuffel > 60 h, Untergrenzen G3/G4, G5, Streuung „ungeschickt“ ≤ 40 h. Begründung im Änderungslog von `docs/PLAN.md`; Neubewertung mit dem Werk F3 (M5.9) und in B6.

## 2e. B2: Abholer, Plantage (M5.8 Teil B2)

Grundlage `docs/FORTSCHRITT.md` 6, 7, 12. Stand 2026-12-01, Standardlauf des Simulators. Vorher lag der
Rückstand dauerhaft an der Notabholungs-Grenze (Mittel 494 s Produktion), die Crews bekamen nur etwa 40 %.

**Befund (kein Rechenfehler):** `HaulSim.front_distance` (Front-Radius aus `ClearingPattern.DENSITY` 0,07 mal
`road_factor` 1,3: 80 m bei 700 Weltbäumen, 450 m bei 20.000, 1.450 m am Ende), die Einheiten (Weltstämme
je Sekunde) und `hauler_mult` stimmen. Die Weltproduktion der Crews liegt bei 1–25 St/s. Ein Träger schafft bei
450 m nur 0,003 St/s, 60 Träger decken also nur ≈ 0,2 St/s; Rückezüge zu 3 Mio. $ und Lkw zu 200 Mrd. $ waren
im ersten Drittel unbezahlbar. Es fehlte kein Code, sondern bezahlbare Zwischenstufen.

**Abholer (`haulers.kinds`):**

| Art | Ladung | Tempo | Laden | Preis (1. Einheit) | Wachstum | Höchstzahl |
|---|---|---|---|---|---|---|
| Träger | 2 St | 1,5 m/s | 5 s | 15 $ (unverändert) | 1,06 | 60 |
| Rückezug | 36 St (vorher 24) | 6 m/s (5) | 40 s (45) | 40 $ (3 Mio.) | 1,07 | 60 |
| Lkw | 120 St | 20 m/s | 120 s | 200.000 $ (200 Mrd.) | 1,35 (1,08) | 48 |

Weitere Knoten: `dispatch_2` 2 Mio. $ (vorher 5 Mio.). Der Lkw wird mit Wachstum 1,35 teuer: die 48. Einheit
kostet ≈ 1e11 $ (G9 siehe unten). Normal kauft ihn ab ≈ 6 h, wenn die Rückezüge am Weg scheitern.

**Eigenleistung und Crews (Nebenwirkung der voll bezahlten Crews):** `hand.stat_exponent` γ 0,75 (vorher 0,87);
Crews `base_rate` P2 ×2 (0,6), P3 ×3 (3,3), P4 5,0 (Test „Rate steigt“), `base_cost` P3 ×0,8 (16.560 $); `splitting_axe.trees_per_click`
1,0 (1,4); `sp_cost` Rostige Axt, Axt, Beil ×1,25 (G6). Plantage: `price_factor` 0,55 (0,8), Erntetrupp
`harvest_rate` 1,2 (2,0). Ohne diese Anpassung lief normal in 14,9 h (G2) und das Hand/Crew-Verhältnis (G1:
Kipppunkt, Eigenleistung bei P10) stimmte nicht mehr.

| Profil | Ende | P1 | P3 | P5 | P8 | P10 |
|---|---|---|---|---|---|---|
| normal | 15:44 | 0:31 | 3:03 | 5:54 | 9:58 | 15:39 |
| aktiv | 13:10 | 0:34 | 2:46 | 4:28 | 7:30 | 13:05 |
| ungeschickt | 32:59 | 0:35 | 4:53 | 8:49 | 20:19 | 32:49 |
| nur Automatik | 21:30 | 0:19 | 9:26 | 11:38 | 15:09 | 21:25 |
| nur Charakter | 37:50 | – | – | – | – | – |
| idle | 44:10 | 0:19 | 9:22 | 15:07 | 29:29 | 44:00 |
| werkmuffel | 50:21 | 0:31 | 3:21 | 6:01 | 18:21 | – |

**Abholer über die Zeit (normal, Kapazität gegen Crew-Produktion):** 1 h: Kapazität 0,1 St/s (Träger, vor dem
ersten Rückezug) bei 2 St/s Produktion; ab 1,9 h 2,6 St/s (Rückezüge), 3–5 h 9–10 St/s, ab 7 h 22–24 St/s (Lkw),
Ende 26 St/s; Verhältnis Kapazität/Produktion 1,2–2,3 (ab P8 3–9). Ausgaben für Abholer: 700 $ bis 2 h, 1,6e4 bis
4 h, 8,8e5 bis 5,6 h, 5e7 bis 7,5 h, 2e10 gesamt.

**G8–G10 (normal):** Rückstand Mittel 110 s, Spitze 606 s (Soll ≤ 120 / ≤ 600; die Spitze ist die
Grenze selbst, der Rückstand liegt in 7 % der Zeit an ihr, vor allem 0,7–1,4 h und kurz nach neuen Crews).
G9 0,0 % (Soll 2–10 %): **nicht erreichbar.** Bis P10 gehen 1,85e14 $ aus (P9/P10-Crews, Werk), die Abholer
brauchen 2e10 $; für 2 % müssten es 4e12 $ sein, das hieße Lkw für das Hundertfache, ohne dass sie gebraucht werden.
G10: Plantagenanteil P5 5 %, P6 9 %, P7 9 % (Soll Mitte 5–12 %), P8 23 %, P9 25 % (Soll spät 15–25 %), Deckel 40 % gehalten.

**Offen (harter Assert):** G13 (`normal_ohne_gym` ×0,997 statt ×1,03–1,15): Die Eigenleistung macht nur noch ≈ 17 % des Einkommens aus, der Gym-Unterschied (2 Kraft-Stufen) verschwindet im Rauschen (≈ ±2 %); eine Suche über γ 0,75–0,82 und `str.hit_per_level` 0,05–0,12 fand keine Einstellung, die G13 und G1/G2/G6 zugleich erfüllt. Entscheidung des Users nötig (G13 als Warnung oder Eigenleistung/Gym neu gewichten, B6).

**Zielkonflikte (nur Warnung):** G8-Spitze, G9, idle > 2 × normal (47:44 h gegen 40 h) und Kaufpause idle 3:44 h,
werkmuffel (50:53 h, Werk kommt in M5.9), F3 normal 0,86, F5, nur Charakter Kapital > 1e15, Stufenabstand außerhalb 1–2 h.
Ziel „normal ≈ 20 h“ wird mit 16 h (Fenster 15–28) knapp erreicht, aktiv 13,1 h (Fenster 8–14, Ziel ≈ 10 h)
liegt am oberen Rand; beide lassen sich nicht gleichzeitig mit nur Charakter ≥ 1,5 × normal (hier 2,4 ×) und G1
verschieben, weil alle Stellgrößen (γ, Crew-Raten, Abholer) dieselben Zeiten treiben. Die Simulation ist
sehr empfindlich: schon eine Änderung der Rückezug-Preise von 40 auf 150 $ verschiebt normal um ≈ 2 h.

**Simulator:** `tools/balance_checks_b2.gd` gibt zusätzlich Info-Zeilen (`SIM INFO`) mit G8–G10-Werten und
dem Plantagenanteil je Phase aus, auch wenn die Warnungen bestanden sind.

## 2f. Plantagen-Kreislauf zählt zum Ziel (User-Entscheidung 2026-12-01)

Grundlage `docs/FORTSCHRITT.md` 7.5/7.6, Branch `kreislauf`. Standardlauf des Simulators.

**Modell (Kurzfassung).** F = Urwald + Plantagenernte auf einer Kurve: `C(F) = A (1 + ln(F/A))`, Plantagenernte addiert Weltbaum-Äquivalente (Ä) `Σ Wertanteil × world_weight × Zertifizierung`, `F' = F · exp(ΔÄ/A)`. Das Ziel liegt bei `goal_mult · P` (P = 279.986 Ä Urwald); der Urwald endet bei `F = raw_stat(P + C_p)` (ohne Plantage bei 3,8e10 = 9,7 % des Ziels), die Differenz `(goal_mult − 1) · P ≈ 42.000 Ä` liefert die Plantage.

| Parameter | Wert | Wirkung / Begründung |
|---|---|---|
| `world.goal_mult` | **1,15** | Plantage trägt 13 % des Ziels (G17 ≥ 5 %). 1,12: Urwald-Ende und Finale fallen zusammen (G17 „ab P8“ knapp); 1,2: Baumrate je Stufe ×6,88 (Soll ×7–9,5), Plantagen-Endspurt 59 min; 1,3: Endspurt 2 h 12 min (normal 18:09). Knick A 15.521 → ≈ 18.000 (N am Ziel −15 %). |
| `forestry.world_weight` | **0,3** | Ä je Ernte; 0,22 senkte den Plantagenanteil P8–P9 auf 18,9 % (G17 ≥ 25 % verfehlt). |
| `forestry.wear_per_cycle` / `soil_floor` | 0,12 / 0,4 | 12 % Verschleiß je 225 Ernten, Boden nie schlechter als 0,4 (Wuchszeit ×2,5). |
| `forestry.slots_per_world_tree` | 0,1 | Pflanzfläche wächst mit der Kahlfläche (bei C_u = 2e5: 20.000 Bäume). |
| Forst-Knoten | Dünger 2×, Bodensanierung 2×, Gentechnik 3×, Zertifizierung III/IV, Kolonne (6/s) | Wuchszeit bis ≈ 70 s, Zertifizierungsfaktor ×3,24. |

**Ergebnis (Standardlauf):**

| Profil | Ende | P1 | P3 | P5 | P8 | P10 | vorher (2e) |
|---|---|---|---|---|---|---|---|
| normal | 15:53 | 0:31 | 3:13 | 6:09 | 10:03 | 15:19 | 15:44 |
| aktiv | 12:54 | 0:34 | 2:54 | 4:41 | 7:56 | 12:39 | 13:10 |
| ungeschickt | 34:53 | 0:36 | 5:50 | 8:34 | 18:30 | 31:33 | 32:59 |
| nur Automatik | 23:35 | 0:19 | 9:37 | 12:12 | 16:24 | 23:16 | 21:30 |
| nur Charakter | 22:52 | – | – | – | – | – | 37:50 |
| idle | 46:49 | 0:19 | 9:26 | 16:17 | 31:44 | 46:39 | 44:10 |
| werkmuffel | 36:19 | 0:31 | 3:21 | 6:01 | 18:51 | – | 50:21 |

**G17 (neu, hart, normal):** Plantagen-Ä am Zuwachs des Ziels je Phase P5 7 %, P6 7 %, P7 11 %, P8 18 %, P9 35 %, P10 27 %; P5–P6 7,1 % (Soll ≥ 5 %), P8–P9 26,4 % (Soll ≥ 25 % und steigend); Urwald erschöpft bei 15:25 (Ende 15:52), Plantage trägt 13,0 % des Ziels. G15 (Test): Plantagenernte zählt zu F, der Urwald-Rang bleibt. G10 (Einkommensanteil, Warnung) liegt bei 36,6 % (vorher 24,8 %): Die Forst-Regel hält den Zielanteil am Einkommen, die Plantage zahlt sich über den Zielzähler aus.

**Angepasste Asserts:** „P10 bis Ende“ 30 → **90 min** für normal und aktiv (Plantagen-Endspurt; bei anderen Profilen nur Warnung); G7 „nur Charakter“ (Wert 40) nur noch Warnung, weil die Plantage den Lauf auf 22:52 verkürzt (Wert 39). Der Forst-Einstieg („Forstabteilung einrichten“) wird auch von „ungeschickt“ nie ignoriert (Seed 2 fand ihn sonst nie: Urwald weg, kein Ziel, Abbruch nach 60 h; im Spiel weist der Ticker „Der Urwaldbestand ist bilanziell abgeschlossen …“ auf die Plantage hin). „nur Charakter“ kauft jetzt Forst-Personal (`Profile.buys_forest`; ohne Plantage endet der Urwald bei 9,7 % des Ziels), nie Belegschaft. Statischer Welt-Assert: Urwald-Ende statt Ziel gerodet, Ziel = goal_mult · Urwald.

**Zielkonflikte (nur Warnung):** G3 `nur Charakter` ×1,44 statt ≥ ×1,5 (Plantage hilft allen Profilen), G4 `nur Automatik` ×1,48 (Soll ≥ ×1,25, ok), G13 ohne Gym ×1,008 (Soll ×1,03–1,15), G10 Mitte, G8-Spitze, G9, idle > 2 × normal, W2 werkmuffel > 60 h (36:19: die Plantage ersetzt zum Teil das Werk), F3/F5. **Normal ≈ 20 h:** der Lauf liegt wie schon vor dieser Änderung bei ≈ 16 h (Fenster 15–28 h); eine Verlängerung auf 20 h verlangt, die Crew-Raten insgesamt zu senken (B6), nicht die Plantage.

**Rechenzeit.** Nach dem Urwald-Ende übertaktet das Profil nicht mehr (`BalanceForestry.finale_live`: kein 0,5-s-Schritt im Plantagen-Endspurt); ohne diese Regel lag „normal“ bei 105 s statt 36 s (Stand vor der Änderung: 28 s). Die Aggregat-Plantage pflanzt auf dem ältesten freien Chunk (`Plantation._free_chunks`) neu, damit sich Bodenermüdung auswirkt, ohne alle Lose abzusuchen. `verify.sh` braucht auf dem lokalen PC mit allen Schritten parallel länger als 900 s (auch vor dieser Änderung: Smoke-Test ≈ 11 min allein); dort `STEP_TIMEOUT=2400 scripts/verify.sh`.

## 2g. Neue Produzenten-Leiter (User-Entscheidung „Sci-Fi raus“, 2026-12-02)

P1 Termiten, P2 Specht, P3 Eichhörnchen, P4 Biber, P5 Tagelöhner, P6 Kettensägen-Trupp, P7 Bulldozer, P8 Harvester, P9 „Kontrollierte“ Brandrodung, P10 Kettenrodung. Die Stufen-IDs und Kosten-/Raten-Slots p1–p9 bleiben (pN bleibt pN, Besitz unverändert), nur Inhalt und Texte wandern; Spielstände laden über `MigrationLadder`.

| Parameter | Wert | Wirkung / Begründung |
|---|---|---|
| P9 (Brandrodung) | `price_factor` 0,35 (vorher auf P5), `base_rate` 75.000 | Der Preisabschlag wanderte mit der Brandrodung; 117.000 (gleiche Einkommensrate wie vorher) ließ den Urwald bei P10 zu weit gefallen sein (aktiv 11,7 %). |
| P10 (Kettenrodung) | 84,5 Bio. $, `base_rate` 5,6 Mio., `price_factor` 0,15, `live_only` | Keine Replikation mehr; der Kettenzug (Zugspannung, Bänder ×1…×2) multipliziert die Rate. Eine Einheit: ≈ 5,6 Mio. Bäume/s. Höhere Rate: G1 (Eigenleistung bei P10 ≥ 5 %) fällt, niedrigere Kosten: F5 (Werksausgaben) kippt. |
| `p10_m1…m3` | 8e13 / 2e14 / 4e14 | Billigere Verdopplungen holen den Urwald-Endspurt ohne höhere Startrate (G1). |
| `p9_m3` / `p9_m4` | 4e14 / 9e14, `p9_permit` (Widerstand −50 %), `p9_charcoal` (Holzkohle) | Der Widerstands-Effekt von `p9_m4` ist ein eigenes Upgrade, `p9_m4` ist jetzt ×2. |
| `gene_growth_1/2/3`, `cert_plantation_3/4` | 5e11 / 1,2e13 / 8e13, 2e12 / 2,5e13 | Frühere Wuchsstufen heben den Plantagenanteil P8–P9 (G17) von 24,5 % auf 29 % und kürzen den Plantagen-Endspurt. |
| `CAPITAL_MAX` (Check) | 5e15 (vorher 1e15) | Der Plantagen-Endspurt häuft ohne den Replikationssprung länger Kapital an (normal 1,5e15, idle 3,4e15). |

**Ergebnis** (Standardlauf, 97 Asserts, 0 verletzt, 17 Warnungen): normal **17:02** (P10 nach 15:44, Urwald erschöpft 16:17, P10 bis Ende 1:19), aktiv **13:11** (P10 9,4 %, P10 bis Ende 0:41), ungeschickt **38:43**, idle 49:40, nur Automatik 24:16, nur Charakter 22:46; G17 ok (P5–P6 7,1 %, P8–P9 29,0 %). Normal liegt mit 17 h im Korridor 15–28 h, aber noch unter dem Ziel ≈ 20 h.

## 2h. Eichung Werk F3 (2026-12-02)

Ursachen, Änderungen und Zielkonflikte stehen im Änderungslog von `docs/PLAN.md` (Eintrag „Eichung Werk F3“). Stellschrauben: `factory3.settings.money_scale` (7,0; Werkserlös je Baum, wirkt auf normal kaum, auf aktiv und die Stufentakte stark), `factory3.settings.outsourcing` (0; Rohholzpreis ohne Werk), P10-Kosten (50,7 Bio. $, steuert Fortschritt bei P10 und Länge des Endspurts), Waldbörse (4,0 Bio. $, steuert F5/W3), Bot: `SHARE_LATE` 0,3, `build_delay_s` 30 min für „normal“.

| Profil | Ende vorher | Ende nachher |
|---|---|---|
| normal | 36:03 | 18:17 |
| aktiv | ABBRUCH 20 h | 11:13 |
| ungeschickt | 32:24 | 29:58 |
| werkmuffel | 36:09 | 44:59 (Zielkonflikt W2) |
| idle | ABBRUCH 60 h | 55:02 |
| nur_automatik | ABBRUCH 60 h | 18:54 |
| nur_charakter | 27:35 | 36:14 |

## 2i. Basis-Umbau: Hand-Leiter, Konzessionen (Paket B6, 2026-12-06)

Der Simulator spielt die Hand-Leiter jetzt mit den echten Kern-Befehlen (`tools/balance_ladder.gd`: Rohverkauf, Schere, Messer, Stationen kaufen, `hand_work`, `travel` in die Röhre, `station_upgrade`). Das Ergebnis (`BalanceLadder.Result`) liefert erstes Brett, Säge, Klappe, Linie und erste Automatisierung. Der Hauptlauf zieht die erste Produktlinie auf den Zeitpunkt der Leiter vor (nur wenn das Werk bezahlbar ist) und erneuert die Konzession ab `reset_min_share` plus Profil-Aufschlag (Besetzung wie zuletzt); nach P10 erneuert niemand mehr. Neue Asserts: `tools/balance_checks_b6.gd`.

Datenänderungen: Startkapital 4,4 (statt 0), Sägebank Preis 1 und Ausbau 3000, Verkaufsklappe Preis 2, Röhren-Schacht ohne Freischaltung, `reset_min_share` 0,12 (statt 0,5; bei 280.000 Bäumen Welt ergeben 0,5 nur 2 Konzessionen). Die Rezept-Freischaltung blockiert das Handsägen nicht mehr (die gekaufte Station ist die Freischaltung, der Ausbau prüft die Maschine).

| Wert | vorher | nachher |
|---|---|---|
| normal erstes Brett | nicht messbar | 6:38 (Soll <= 8 min) |
| normal erste Automatisierung | nicht messbar | 55:46 (Soll 35–60 min) |
| normal Konzessionen | 1 | 6 (Soll 6–9) |
| normal Gesamtzeit | 13:33 im Fenster 12–28 h | 13:33, Fenster eng 12–20 h |
| aktiv Gesamtzeit | Fenster 7–14 h | 5:48, Fenster 5–14 h |
| ungeschickt Gesamtzeit | <= 40 h | 31:36, Brett 11:39, Automatisierung 1:11:39 |
| werkmuffel gegen normal | – | ×3,3 (Soll >= ×3) |
| aktiv längste Lücke | – | 80 s (Soll <= 3 min) |

Offen: normal liegt mit 13,5 h unter dem Plan-Ziel 15–28 h (Feintuning User). Fabrik-Pfad je Schritt zwei Knoten: B5 wählte eigene Preise, bleibt so. Röhren-Durchsatz-Knoten I–V für `rate_level` sind nicht Teil von B6 (die Leiter nutzt Stufe 0). Endlos-Modus nur dokumentiert, nicht entschieden. Gym-Eichung über `round_period` (echtes Spiel rund 2,7 x XP/s) ist nicht B6.

## 3. Spieler-Profile

| Profil | Klicks | Anwesenheit | Kaufverhalten | Ereignisse |
|---|---|---|---|---|
| **aktiv** | 5/s in den ersten 20 min, danach 2/s | ständig, Reaktion ≤ 5 s | gierig nach Nutzen/Kosten | klickt jeden Umweltprüfer, zahlt Widerstand sofort |
| **idle** | nur zu Beginn: 4/s (davon 85 % mit Ziel), bis der erste Tagelöhner gekauft ist (M5.6b), danach nie | anfangs ständig, danach alle 10–15 min (zufällig) | gierig, nur beim Besuch | ignoriert den Umweltprüfer, zahlt Widerstand beim Besuch |
| **ungeschickt** | 2/s in den ersten 15 min, danach 0,5/s | alle 20–40 s, höchstens 3 Käufe | 30 % der Upgrades beachtet es nie; 40 % der Käufe sind Spontankäufe (zufällig oder das teuerste Bezahlbare), sonst gierig | klickt jeden zweiten Umweltprüfer, zahlt Widerstand |
| **werkmuffel** (M5.7) | wie aktiv | wie aktiv, Schritte bis 60 s | wie aktiv, baut aber nie ein Werk | wie aktiv |

**Im Nanobot-Finale (seit M4 Teil C):** „aktiv“ klickt vor jedem Schritt (höchstens 0,5 s) auf
eine Wärmelast von 0,98 hoch und bleibt so im obersten Band, ohne zu überhitzen (Assert).
„idle“ klickt nie. „ungeschickt“ klickt bei jedem Besuch 12–22-mal auf einmal und überhitzt
dabei regelmäßig. Ergebnis (Stand Teil D): Finale aktiv 4:10 ohne Notabschaltung, idle 8:29, ungeschickt 7:56 mit
9 Notabschaltungen.

**Gieriger Käufer:** Für jedes Angebot im Shop (Produzent ×1, Upgrade, Option eines
Entweder-oder-Paares, nächstes Werkzeug, nächste Veredelung) wird der Einkommenszuwachs
berechnet: Produktion gemittelt über 600 s mit der geschlossenen Form (so zählen P8→P7 und
die Nanobot-Replikation richtig) plus das Klick-Einkommen des Profils, jeweils ohne
Ereignis-Faktoren. Gewählt wird das kleinste `Wartezeit bis bezahlbar + Kosten/Zuwachs`. Ist es
noch nicht bezahlbar, wird gespart. Angebote ohne Einkommenszuwachs (Lobby-Upgrades, die nur
Ereignis-Kosten senken) kauft der gierige Käufer nicht.

**Idle als „Online-Idle“:** Das Spiel läuft weiter, der Spieler ist nur selten da. Die
Offline-Regel (2 h, 50 %, Nanobots pausieren) wird hier bewusst **nicht** benutzt, weil ein
Spieler, der alle 10–15 min vorbeischaut, das Spiel offen hat. Die Offline-Regel ist in
`test_offline.gd` geprüft. Ein „Offline-Spieler“ wäre langsamer, aber nie festgehangen: Offline
läuft die Produktion mit halber Leistung weiter, nur das Finale braucht ihn live.

## 4. Budgets und Pacing-Asserts

Alle Grenzen stehen als Konstanten oben in `tools/balance_sim.gd`.

| Assert (Plan 2.3) | Gilt für | Wie gemessen | Ist (Seed fest) |
|---|---|---|---|
| Erster Kauf < 3 min (M5.6b, vorher < 30 s) | aktiv | Zeit des ersten Kaufs | 90 s (Bastelschere) |
| Erstes Werkzeug-Upgrade < 3 min (M5.6b, vorher < 60 s) | aktiv | erster Kauf eines Werkzeugs | 90 s |
| Erster Baum mit dem Zahnstocher 40–90 s (M5.6b) | aktiv | Zeit, bis die Schläge einen mittleren Baum ergeben | 60 s |
| Zweites Werkzeug nach ≤ 2 Bäumen bezahlbar (M5.6b) | aktiv | von Hand gefällte Bäume, wenn das Kapital erstmals den Preis der Bastelschere erreicht | 1,5 |
| Kettensäge ≥ 30 % der Spielzeit, vor P10 (M5.6b) | aktiv + Streuung | Kaufzeit / Gesamtzeit | 34 % (Streuung ≥ 33 %) |
| Neue Stufe alle 10–20 min | aktiv | Abstand der ersten Käufe von P(k) und P(k+1) | 10,7–18,0 min |
| Nie > 3 min ohne kaufbares Angebot | aktiv | längste Zeit, in der *kein* Angebot bezahlbar war (seit M5.6b vor den Käufen gemessen) | 90 s |
| Wald nicht leer vor P10 | alle + Streuung | beim ersten Kauf von P10 stehen noch ≥ 50 % des Waldes | 97,0 % / 96,9 % / 94,5 % |
| Fortschritt bei P10 2–10 % | aktiv, idle (ungeschickt: Warnung) | gerodeter Anteil beim ersten Kauf von P10 | 3,01 % / 3,07 % / 5,54 % |
| P10 bis Spielende ≤ 10 min | alle | Spielende − erster Kauf von P10 | 4:10 / 8:29 / 7:56 |
| Gesamtzeit 2–4 h | aktiv | Spielzeit bis gefällt = Ziel | 2:05:02 |
| Nicht < 1,5 h, nie festhängen | idle, ungeschickt | Ende vor 8 h; längste Zeit ohne Kauf vor P10 ≤ 60 min | 5:54 / 5:21; 27,8 / 5,0 min |
| Baumrate ×7–8 je Stufe | aktiv | geometrisches Mittel von der Startrate (automatische Rate nach 60 s) bis zur Rate beim Freischalten von P10, 9 Stufen | ×7,85 (Start 0,2/s) |
| Einzelstufen Baumrate (Richtwert) | aktiv | mittlere automatische Rate je Stufen-Phase, Verhältnis benachbarter Phasen in ×3,5–16 (P1 → P2 seit M5.6b bis ×25, die Phase P1 enthält den Aufbau aus der Handarbeit) | ×4,0–5,6, P1 → P2 ×18,2 |
| Start ~0,4 Bäume/s | aktiv | automatische Rate 60 s nach dem ersten Produzenten-Kauf (M5.6b; vorher nach 60 s Spielzeit), Band 0,1–0,8 | 0,2 |
| Baumrate bei P10 ~2–4e7 | aktiv | automatische Rate direkt vor dem ersten P10-Kauf | 2,26e7 |
| **Einkommen ×20–30 je Stufe** | aktiv | automatisches Einkommen (Produzenten, ohne Klicks und Ereignisse) von der ersten Spielminute bis zum Freischalten von P10, geometrisches Mittel über 9 Stufen | ×25,4 (Start 0,2 $/s, bei P10 8,8e11 $/s) |
| Einzelstufen Einkommen (Warnung) | aktiv | Phasenmittel des automatischen Einkommens, Verhältnis benachbarter Phasen in ×20–30 | ×11,6–32,4 (6 von 8 außerhalb, geometrisches Mittel ×18,6) |
| Preis/Baum ×2–4 je Stufe | Daten + aktiv | Veredelungskette (jede Stufe) und $/Baum beim Freischalten im Mittel | ×3,25 / ×3,75 |
| Stufenkosten ×20–40 | Daten | geometrisches Mittel der base_cost P1→P10 | ×29,5 |
| Einzelstufen Kosten (Warnung) | Daten | base_cost[k] / base_cost[k−1] in ×20–40 | ×10,9–62,4 (7 von 9 außerhalb) |
| Kapital ≤ ~1e15 | alle + Streuung | höchstes Kapital über das **ganze** Spiel, inkl. Nanobot-Finale | 3,8e14 / 5,0e14 / 2,9e14 (Streuung max. 6,2e14) |
| Wahrzeichen alle 5–8 min | alle (Warnung) | Abstände der Zeitpunkte, an denen gefällt die Schwellen überschreitet; „aktiv“ 5–8 min vor P10, im Finale nur ≤ 8 min; „idle“/„ungeschickt“ nur Obergrenze × Tempo (Zeit bis P10 / Zeit bis P10 „aktiv“) | aktiv 5,2–7,6 min (0 Verstöße), idle 3, ungeschickt 6 Verstöße, siehe 7 |

**Warum Phasenmittel für die Einzelstufen?** Die Rate im Moment des Freischaltens springt je
nachdem, ob ein ×2-Upgrade kurz davor oder danach gekauft wurde (in Versuchen zwischen ×2,7 und
×9,5 für dieselbe Stufe). Das Mittel über die Phase einer Stufe ist stabil. Das Plan-Budget
„×7–8“ ist als Mittel über das ganze Spiel geprüft; die ersten Stufen wachsen in der Praxis
schneller (viele billige Tagelöhner), die späteren langsamer (×4–6).

**Seed-Streuung:** Zusätzlich laufen aktiv mit 3, idle mit 4 und ungeschickt mit 8 weiteren
Seeds (Ereignisse, Besuchszeiten, Zufallskäufe). Für alle gilt: Ende erreicht, bei P10 noch
≥ 50 % Wald, Finale ≤ 10 min, Gesamtzeit im Soll, Kapital ≤ 1e15. Fortschritt bei P10: aktiv
2,9–3,2 %, idle 3,0–4,0 %, ungeschickt 3,5–12,6 % (nur Warnung, siehe 7).

**Warum das Einkommen ohne Klicks?** Genau wie die Baumrate misst das Budget die automatische
Wirtschaft. Mit Klick-Einkommen wäre die Startminute des aktiven Profils (5,2 $/s, fast nur
Klicks) der Bezugspunkt, und das Mittel fiele auf ×17,8, obwohl Kosten und Produktion im Takt
wachsen. Die Phasenmittel je Stufe schwanken stark (×11,6 bis ×32,4), weil in manchen Phasen
eine Veredelungsstufe oder ein Entweder-oder mit +50 % pro Baum fällt und in anderen nicht;
deshalb sind sie nur eine Warnung. Das Mittel über das ganze Spiel ist das, was die
Stufenzeiten stabil hält (Änderungslog: Kosten und Einkommen müssen gleich schnell wachsen).

## 5. Ergebnisse je Profil

Tabelle je Profil: erster Kauf jeder Stufe, Abstand zur vorigen Stufe, automatische Baumrate
und automatisches Einkommen direkt davor, $/Baum, gerodeter Anteil, Kapital (jeweils vor dem
Kauf).

#### Profil „aktiv“ (Spielende nach 2:05:02)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:00:11 | – | 0 | 0 | 1,00 | 0,0000 % | 10,00 |
| P2 | 0:14:21 | 14,2 min | 57,00 | 57,00 | 1,00 | 0,0000 % | 632,68 |
| P3 | 0:29:11 | 14,8 min | 308,60 | 1.504,43 | 4,88 | 0,0001 % | 20.707,42 |
| P4 | 0:39:54 | 10,7 min | 772,14 | 12.277,03 | 15,90 | 0,0002 % | 3,50e5 |
| P5 | 0:57:51 | 18,0 min | 5.955,70 | 3,06e5 | 51,45 | 0,0014 % | 7,37e6 |
| P6 | 1:12:26 | 14,6 min | 28.074,23 | 3,32e6 | 168,00 | 0,0062 % | 1,78e8 |
| P7 | 1:25:42 | 13,3 min | 1,23e5 | 6,88e7 | 762,30 | 0,0234 % | 1,93e9 |
| P8 | 1:37:36 | 11,9 min | 5,44e5 | 1,25e9 | 2.478,00 | 0,1103 % | 7,69e10 |
| P9 | 1:48:26 | 10,8 min | 2,08e6 | 2,32e10 | 12.064,50 | 0,4529 % | 3,28e12 |
| P10 | 2:00:52 | 12,4 min | 2,26e7 | 8,76e11 | 39.060,00 | 3,0124 % | 1,77e14 |

#### Profil „idle“ (Spielende nach 5:54:21)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:00:00 | – | 0 | 0 | 1,00 | 0,0000 % | 10,00 |
| P2 | 0:48:15 | 48,3 min | 24,75 | 24,75 | 1,00 | 0,0000 % | 3.863,21 |
| P3 | 1:40:15 | 52,0 min | 308,60 | 1.504,43 | 4,88 | 0,0001 % | 1,04e6 |
| P4 | 2:02:59 | 22,7 min | 772,14 | 12.277,03 | 15,90 | 0,0002 % | 1,52e6 |
| P5 | 2:54:44 | 51,8 min | 5.955,70 | 3,06e5 | 51,45 | 0,0021 % | 1,54e8 |
| P6 | 3:22:26 | 27,7 min | 27.992,98 | 3,30e6 | 168,00 | 0,0070 % | 7,33e8 |
| P7 | 3:50:03 | 27,6 min | 1,23e5 | 6,88e7 | 762,30 | 0,0244 % | 3,83e9 |
| P8 | 4:41:55 | 51,9 min | 7,31e5 | 1,71e9 | 2.478,00 | 0,2426 % | 5,63e11 |
| P9 | 5:04:18 | 22,4 min | 1,94e6 | 2,15e10 | 12.064,50 | 0,6622 % | 9,07e12 |
| P10 | 5:45:51 | 41,6 min | 5,95e6 | 2,26e11 | 39.060,00 | 3,0739 % | 2,61e14 |

#### Profil „ungeschickt“ (Spielende nach 5:21:12)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:00:47 | – | 0 | 0 | 1,00 | 0,0000 % | 26,79 |
| P2 | 0:10:47 | 10,0 min | 21,75 | 21,75 | 1,00 | 0,0000 % | 624,90 |
| P3 | 0:24:27 | 13,7 min | 75,58 | 368,46 | 4,88 | 0,0000 % | 24.664,56 |
| P4 | 0:36:09 | 11,7 min | 326,99 | 5.199,09 | 15,90 | 0,0000 % | 4,04e5 |
| P5 | 0:53:40 | 17,5 min | 1.136,13 | 58.454,06 | 51,45 | 0,0002 % | 4,77e6 |
| P6 | 1:21:29 | 27,8 min | 9.278,98 | 9,29e5 | 168,00 | 0,0022 % | 1,96e8 |
| P7 | 2:04:40 | 43,2 min | 29.072,39 | 1,19e7 | 544,50 | 0,0140 % | 2,27e9 |
| P8 | 3:01:52 | 57,2 min | 1,93e5 | 3,13e8 | 1.770,00 | 0,0945 % | 7,50e10 |
| P9 | 4:46:00 | 104,1 min | 2,18e6 | 1,84e10 | 8.617,50 | 1,3124 % | 3,15e12 |
| P10 | 5:13:15 | 27,3 min | 2,66e7 | 7,40e11 | 27.900,00 | 5,5414 % | 1,70e14 |

#### Wahrzeichen (Zeitpunkt des Erreichens, Stand M4 Teil D)

25 Wahrzeichen, Flächen in km² × 70.000 Bäume/km². P10 schaltet „aktiv“ nach 2:00:52 frei;
alles danach ist Finale (dichte Folge gewollt, siehe Abschnitt 7, Punkt 1).

| Wahrzeichen | Bäume | Fläche (km²) | aktiv | Abstand aktiv | idle | ungeschickt |
|---|---|---|---|---|---|---|
| football | 500 | 0,00714 | 0:01:54 | – | 0:24:00 | 0:04:00 |
| warehouse | 14.000 | 0,2 | 0:08:10 | 6,3 min | 0:50:00 | 0:15:09 |
| golf_course | 42.000 | 0,6 | 0:13:45 | 5,6 min | 1:04:00 | 0:24:45 |
| helgoland | 119.000 | 1,7 | 0:21:15 | 7,5 min | 1:18:00 | 0:34:00 |
| central_park | 238.700 | 3,41 | 0:28:26 | 7,2 min | 1:29:15 | 0:39:45 |
| gibraltar | 476.000 | 6,8 | 0:34:45 | 6,3 min | 1:42:30 | 0:48:30 |
| airport | 910.000 | 13 | 0:42:15 | 7,5 min | 2:01:15 | 0:55:30 |
| norderney | 1.841.000 | 26,3 | 0:48:13 | 6,0 min | 2:20:30 | 1:05:15 |
| mine | 3.500.000 | 50 | 0:54:06 | 5,9 min | 2:36:45 | 1:12:15 |
| sylt | 6.930.000 | 99 | 1:00:45 | 6,7 min | 2:50:45 | 1:18:45 |
| fehmarn | 12.950.000 | 185 | 1:06:41 | 5,9 min | 3:04:45 | 1:28:30 |
| malta | 22.120.000 | 316 | 1:12:05 | 5,4 min | 3:15:30 | 1:41:15 |
| ibiza | 40.040.000 | 572 | 1:17:24 | 5,3 min | 3:29:45 | 1:56:43 |
| hongkong | 77.420.000 | 1.106 | 1:24:00 | 6,6 min | 3:45:15 | 2:15:30 |
| saarland | 179.900.000 | 2.570 | 1:30:44 | 6,7 min | 4:01:30 | 2:42:30 |
| bali | 404.600.000 | 5.780 | 1:37:07 | 6,4 min | 4:19:30 | 3:04:40 |
| schleswig | 1.106.000.000 | 15.800 | 1:44:45 | 7,6 min | 4:44:45 | 3:40:15 |
| belgium | 2.148.230.000 | 30.689 | 1:50:00 | 5,2 min | 4:59:00 | 4:13:45 |
| bavaria | 4.938.500.000 | 70.550 | 1:56:50 | 6,8 min | 5:18:45 | 4:45:30 |
| uk | 17.052.700.000 | 243.610 | 2:02:58 | 6,1 min | 5:51:00 | 5:10:15 |
| germany | 25.032.000.000 | 357.600 | 2:03:30 | 0,5 min | 5:52:00 | 5:15:19 |
| france | 38.618.650.000 | 551.695 | 2:03:56 | 0,4 min | 5:52:30 | 5:18:45 |
| texas | 48.696.340.000 | 695.662 | 2:04:06 | 0,2 min | 5:52:45 | 5:19:10 |
| india | 230.108.410.000 | 3.287.263 | 2:04:50 | 0,7 min | 5:54:00 | 5:21:00 |
| amazon | 390.000.000.000 | 5.571.429 | 2:05:02 | 0,2 min | 5:54:21 | 5:21:12 |


## 6. Diagramme

Log-Skala für Baumrate, Einkommen, Kapital, Fortschritt und Preis. Senkrechte graue Linien: Freischaltungen
im Profil „aktiv“. Erzeugt mit `python3 scripts/plot_balance.py` aus `build/sim/*.csv`.

![Automatische Baumrate](balancing/trees_per_s.svg)

![Automatisches Einkommen](balancing/auto_income_per_s.svg)

![Gerodeter Anteil](balancing/progress.svg)

![Kapital](balancing/capital.svg)

![Preis pro Baum](balancing/price_per_tree.svg)

![Produzentenstufen über die Zeit](balancing/tier.svg)

Lesehilfe: Die Fortschrittskurve steht stundenlang unter 1 % und springt in den letzten
Minuten auf 100 % – das ist gewollt (Plan 2.4) und der Grund für Log-Leiste und Wahrzeichen.

## 7. Warnungen und bewusste Abweichungen

1. **Wahrzeichen-Takt (Warnung, M4 Teil B verteilt, Teil D nachgezogen):** 25 Wahrzeichen,
   ausgewählt an der Kurve „gefällt über Zeit“ des Profils „aktiv“ (Zielabstand ~6,5 min), dazu
   reale Orte oder typische Anlagen (Logistikzentrum, Großflughafen, Braunkohletagebau – keine
   realen Firmen) mit passender Fläche. Weil die Rodung vor P10 grob exponentiell wächst, liegen
   benachbarte Wahrzeichen ×1,7–×3 auseinander, also logarithmisch verteilt. Nach dem
   Neu-Balancieren in Teil D lag Saarland nur 4,1 min hinter Rhodos. Ein kleines Suchprogramm
   (dynamische Programmierung über ~60 reale Flächen, Kurven aus `build/sim/curves_*.csv`) hat
   die Folge zwischen Sylt und Saarland neu gewählt: Stuttgart, Usedom, Singapur und Rhodos sind
   ersetzt durch **Fehmarn (185 km²), Malta (316 km²), Ibiza (572 km²) und Hongkong
   (1.106 km²)** (neue Erfolge und Ticker-Meldungen, DE geschrieben, EN Platzhalter). Saarland
   und Belgien aus Plan 2.4 bleiben. Ergebnis „aktiv“: alle 19 Abstände vor P10 zwischen 5,2
   und 7,6 min, **keine Warnung**. Nach P10 (Vereinigtes Königreich bis Amazonas) folgen sie im
   Finale innerhalb von 4 min als Kaskade von Erfolgs-Toasts (Plan 2.4: über 95 % der Fläche
   fallen in den letzten 10 min); dort gilt nur die Obergrenze.
   **Verbleibende Warnungen (begründet, nicht behebbar über die Flächenliste):**
   - „idle“, 3 Abstände über 22,9 min (8 min × Tempo 2,86): Logistikzentrum 26,0 min,
     Schleswig-Holstein 25,2 min, Vereinigtes Königreich 32,2 min. Das Logistikzentrum ist die
     kleinste Fläche, die „aktiv“ mindestens 5 min nach dem Fußballfeld erreicht; „idle“ klickt
     nicht und startet mit einem einzigen Tagelöhner, ist in der ersten Stunde also viermal
     langsamer als im Mittel. Eine kleinere Fläche verletzt die Untergrenze bei „aktiv“, eine
     andere erste Fläche verbietet der Plan (Fußballfeld). Das Vereinigte Königreich fällt bei
     „idle“ ins Finale nach einer langen P9-Phase.
   - „ungeschickt“, 6 Abstände über 20,7 min zwischen Hongkong und dem Vereinigten Königreich:
     Das Profil hängt in der P8-Phase 104 min fest (aktiv: 11 min). Dieselben Flächen erreicht
     „aktiv“ in 5–8 min; jede zusätzliche Zwischenfläche würde dort die 5-min-Untergrenze
     reißen. Das ist eine Folge der Kaufentscheidungen (40 % Spontankäufe), nicht der Liste.
2. **Einzelne Stufenkosten (Warnung, 7 von 9):** Die base_cost-Verhältnisse liegen zwischen
   ×10,9 (P6 → P7) und ×62,4 (P1 → P2), im Mittel ×29,5 (Assert ×20–40 grün). Sie wurden in M1
   per Bisektion so gestellt, dass die Stufenabstände 10–20 min betragen; Raten, Upgrades und
   Veredelung je Stufe sind nicht gleichmäßig, also auch die Kosten nicht. In Teil D getestet:
   Basispreise einzelner Stufen auf ×20–40 ziehen (mit und ohne gleich skalierte Rate, z. B.
   P2 400 $, P4 ×1,25, P5 ×2,1, P7 ×1,9, Startkapital 16 $) verschiebt jedes Mal die
   Kaufzahlen und Meilensteine der Nachbarstufen und reißt Asserts (Stufenabstand < 10 min
   oder > 20 min, Baumraten-Phase < ×3,5, Gesamtzeit < 2 h). P9 → P10 ist von ×108 auf ×54
   gesunken (siehe Punkt 9). Maßgeblich sind der Mittelwert (Assert) und die Stufenabstände.
3. **Einkommen je Phase (Warnung, 6 von 8 außerhalb ×20–30):** Die Phasenmittel liegen bei
   ×11,6–32,4. Rechnerisch können nicht alle acht Verhältnisse ≥ 20 sein: Ihr Produkt ist das
   Verhältnis Phase 9 / Phase 1 des Einkommens (4,05e11 / 28,7 $/s), ihr geometrisches Mittel
   also nur **×18,6**. Die Phasenmittel stauchen die Spanne, weil Phase 1 schon weit über dem
   Start liegt (0,2 → 57 $/s) und Phase 9 unter dem Wert bei P10. Mehr Spanne ginge nur über
   (a) höhere Preise je Stufe (Assert „Preis/Baum beim Freischalten ×2–4“ steht schon bei
   ×3,75), (b) eine höhere Baumrate bei P10 (mehr gerodeter Wald vor P10, genau das, was
   Punkt 4 begrenzen soll) oder (c) mehr Kapital (Budget 1e15). Das Mittel über alle Stufen
   (Assert, ×25,4) hält die Stufenzeiten stabil.
3a. **Ungeschickt und das 2–10-%-Fenster (Warnung):** Ein ungeschickter Spieler spart nicht
   konsequent für P10 und kauft stattdessen P9-Einheiten und teure Upgrades. Vor Teil D lag
   sein Fortschritt bei P10 je nach Seed bei 4,8–43,9 %, jetzt bei **3,5–12,6 %** (Hauptlauf
   5,5 %, 7 von 9 Seeds im Fenster), siehe Punkt 9. Er erlebt das Finale immer (≥ 50 % Wald,
   Ende ≤ 10 min nach P10). Das Fenster bleibt für aktiv und idle ein Assert, für ungeschickt
   eine Warnung.
4. **Idle dauert 5,9–6,5 h.** Wer nur alle 10–15 min vorbeischaut, reinvestiert seltener; das
   Einkommen wächst im Spiel aber mit einer e-Fold-Zeit von ca. 5 min. Für den Plan ist nur
   „nicht < 1,5 h und nie festhängen“ gefordert. Ob 6 h für Idle-Spieler zu lang sind, ist eine
   Playtest-Frage.
5. **Startrate 0,2 statt ~0,4 Bäume/s:** Nach 60 s hat der aktive Spieler zwei Tagelöhner; er
   investiert die ersten Minuten in Werkzeuge (K2 nach 7 s, Griff-Upgrade), weil Klicken anfangs
   mehr bringt. Das Mittel ×7,85 je Stufe hängt an dieser Startrate.
6. **Späte Upgrades und Kapitalbudget (M4 Teil A):** Jedes Angebot muss im Kapitalbudget
   (≤ 1e15) liegen und eine erreichbare Voraussetzung haben (P8 ≤ 25, P9 ≤ 15, P10 ≤ 2 Stück;
   GUT-Test `test_content.gd`). Vorher waren `p8_m4`, `p9_m2`–`p9_m4`, alle P10-Upgrades und die
   letzte Veredelung („Sauerstoff-Nutzungslizenzen“) nie kaufbar (Kosten bis 6,7e17 oder
   Voraussetzung 25–50 Nanobot-Einheiten). Neu: `p7_m4` ab 40, `p8_m3`/`p8_m4` ab 20/25 (4,5e14),
   `p9_m2`/`p9_m3` ab 10/12 (3,12e14 / 9e14), P10-Upgrades ab 1/1/2 Einheiten (3e14 / 5e14 /
   7e14; billiger hob das Kapital von „idle“ im Finale auf 9,6e14), neues `p10_click` (Klick-Skalierung jetzt in allen zehn Stufen), Sauerstoff-Lizenzen
   9,9e14. `p9_m4` ist kein vierter Multiplikator mehr, sondern halbiert die Widerstandskosten
   („Weltraumrecht kreativ ausgelegt“): Ein vierter ×2 auf P9 schob das Kapital in einer
   Streuungs-Partie von „ungeschickt“ auf 1,3e15. Aus demselben Grund liegen `p9_m3` (9e14) und
   die Sauerstoff-Lizenzen (9,9e14) knapp unter dem Budget: Sie sind kaufbar, aber eine Senke,
   die das Kapital vor dem Ertragssprung fast vollständig bindet. Die Asserts bleiben grün, die
   Warnungen unverändert (Neu-Balancieren in Teil D, Punkt 9; `p7_m4` und `p8_m3` sind dort teurer geworden).
7. **Klickanteil:** 1 % der Bäume/s pro Klick-Upgrade (vorher 1,5 %). Mit 1,5 % brachten die
   Klicks des aktiven Profils im späten Spiel fast 40 % extra; das verlängerte das Spiel für
   Nicht-Klicker und schob den Fortschritt bei P10 über das Fenster.
8. **Aktives Finale und neue Widerstände (M4 Teil C):** Das Übertakten verkürzt das Finale von
   „aktiv“ von 7:47 auf 4:10 und damit die Gesamtzeit von 2:13:26 auf 2:07:29 (Soll 2–4 h, noch
   im Fenster). Die vier neuen Widerstandsarten verschieben die Zufallsfolgen aller Profile
   leicht. Asserts bleiben grün (72, neu: „aktiv übertaktet im Finale, ohne zu überhitzen“).
   Warnungen 12 statt 11: neu ist beim Profil „aktiv“ ein einzelner Wahrzeichen-Abstand von
   4,1 min (Saarland, Grenze 5 min), weil die zusätzlichen Widerstandsarten die Kurve leicht
   verschieben; die Streuung von „ungeschickt“ beim Fortschritt bei P10 liegt jetzt bei
   4,8–43,9 % (vorher 5,9–26,3 %). Den Wahrzeichen-Abstand behebt Teil D (Punkt 1), die Streuung
   verkleinert er deutlich (Punkt 9); Abschnitt 5 ist neu erzeugt.

9. **Neu-Balancieren (M4 Teil D):** Ursache der großen Streuung von „ungeschickt“ war die
   lange Sparphase vor P10: P10 kostete 430 s Einkommen beim Freischalten (×108 über P9), ein
   Spieler mit Spontankäufen kam kaum auf diese Summe und kaufte währenddessen P9-Einheiten,
   bis bis zu 44 % des Waldes fehlten. Änderungen in `balance.json` (ca. 40 Simulator-Läufe,
   jeweils mit 9 Seeds von „ungeschickt“):
   - P10 kostet **1,69e14 statt 3,37e14** (Stufenkosten P9 → P10 ×54 statt ×108).
   - P9 erzeugt **514.000 statt 321.000 Bäume/s** je Einheit, damit „aktiv“ bei P10 trotzdem
     2,26e7 Bäume/s erreicht (Assert ≥ 2e7).
   - Damit die P9-Phase für „aktiv“ ≥ 10 min bleibt: `p9_m1` 4,7e13 statt 3,12e13,
     Veredelung „Regenwald-Futures“ 1,39e13 statt 9,28e12.
   - `p7_m4` 2e14 statt 9,65e13 und `p8_m3` 2,2e14 statt 1,36e14: Beide kauft „aktiv“ vor P10
     nie; billiger als P10 waren sie für Spontankäufer eine Falle, die die Sparphase verlängerte.
   Ergebnis: Fortschritt bei P10 aktiv 3,0 % (vorher 4,3 %), idle 3,1 % (5,5 %), ungeschickt
   5,5 % (8,9 %), Streuung ungeschickt 3,5–12,6 % (4,8–43,9 %). Kapital max. 6,2e14 über alle
   Seeds (vorher 8,9e14). Gesamtzeit „aktiv“ 2:05:02 (Soll 2–4 h; Streuung 2:03:51–2:07:20) –
   knapp über der Untergrenze, weil das aktive Finale seit Teil C nur noch gut 4 min dauert.
   Ob 2 h für aktive Spieler zu kurz sind, ist eine Playtest-Frage; verlängern ließe es sich
   über die Stufenkosten (Abschnitt 8).

## 8. Stellschrauben

| Stellschraube (`balance.json`) | Wirkt auf | Faustregel aus den Iterationen |
|---|---|---|
| `producers[k].base_cost` (+ Upgrades, Veredelung und Entweder-oder derselben Stufe) | Abstand P(k−1) → P(k) | Alle Kosten ab Stufe k gemeinsam mit Faktor f skalieren: Abstand ändert sich um ca. 4–5 min · ln f; spätere Abstände bleiben fast gleich |
| `producers[k].base_rate` | Phasenmittel und Rate beim Freischalten der nächsten Stufe | Mehr Rate → mehr Einkommen → nächster Abstand kürzer; danach Kosten der nächsten Stufe nachziehen |
| `producers[p10].base_cost` | Abstand P9 → P10 **und** Fortschritt bei P10 | Teurer = mehr P9-Einheiten = höhere Rate bei P10, aber mehr gerodeter Wald; idle/ungeschickt reagieren 2–4× stärker. Teil D: billiger (1,69e14) plus stärkere P9-Rate verkürzt die Sparphase und damit die Streuung von „ungeschickt“ |
| `producers[p10].base_rate`, `replication` | Dauer des Finales | Eine Einheit allein muss das Spiel in < 10 min beenden (Idle kauft oft nur eine) |
| `producers[p10].price_factor` | Kapital im Finale | 0,02 hält das Finale unter 1e15 (gilt auch für Klicks, weil deren Raten-Anteil zum mittleren Produktionspreis verkauft wird) |
| `refinements[].price_per_tree` | Einkommen je Stufe, Kapital | ×3,25 je Stufe; höher sprengt das Kapitalbudget vor P10 |
| `click_rate_pct`-Upgrades | Abstand aktiv ↔ idle | Jeder Prozentpunkt × 2 Klicks/s ≈ +2 % Einkommen für Klicker |
| `start.capital` | Start ohne Klicks | 10 $ = genau ein Tagelöhner |
| `events.*` | Kapitalsenke, aktiver Bonus | Widerstand kostet 30–75 s Einkommen; Prüfer ×3 für 30 s |
| `finale.heat_per_click`, `cooling_per_s`, `bands` | Klickrate und Ersparnis im Finale | Klickrate für Band i = min_heat_i · k / heat_per_click; oberstes Band bei 2–4 Klicks/s (Test) |
| `finale.shutdown_s`, `shutdown_speed` | Risiko beim Überhitzen | `shutdown_speed` = 1 hält das Finale für alle ≤ der Dauer ohne Klicks (Assert ≤ 10 min); 0 ließ „ungeschickt“ in einem Probelauf 12:28 brauchen |

Iterationsverlauf (kurz): Die Startwerte aus Teil A kamen mit P9 aus, ohne P10 zu kaufen (der
Wald war nach 2:11 leer, weil P10 mit 120 s Bewertungshorizont nie lohnend aussah). Danach:
Bewertungshorizont 600 s, P10 stärker (60.000 statt 1.900 Bäume/s je Einheit) und mit
Preisfaktor 0,02; Stufenkosten Stufe für Stufe per Bisektion auf 11–15 min Abstand; Raten
Stufe für Stufe auf ein Phasenverhältnis von ca. ×5; Klick-Upgrades auf 1 %; P9-Rate erhöht
und P10-Kosten so gelegt, dass aktiv bei ~2e7 Bäumen/s und 4 % Fortschritt P10 kauft. Insgesamt
ca. 150 Simulator-Läufe (M4 Teil D: weitere ca. 40 Läufe, siehe Abschnitt 7, Punkt 9). Das Profil „ungeschickt“ wurde während der Arbeit umdefiniert: Ein
Käufer, der nie spart (nur zufällig Bezahlbares kauft), kam nach 16 h nicht ins Ziel – das ist
kein ungeschickter Spieler, sondern einer, der das Spielprinzip ignoriert.

## 9. Simulator laufen lassen

```bash
# Alles (Teil von verify.sh, Schritt 5): 4 Profile + Seed-Streuung, ca. 175 s
godot --headless --audio-driver Dummy -s res://tools/balance_sim.gd

# Ein Profil, ohne Streuung, mit anderer balance.json und anderem Ausgabeordner
godot --headless -s res://tools/balance_sim.gd -- --profile=aktiv --no-sweep \
  --balance=/pfad/zu/variante.json --out=/tmp/sim

# Diagramme (SVG nach docs/balancing/) und Tabellen für dieses Dokument
pip install matplotlib
python3 scripts/plot_balance.py --tables
```

Ausgabe: Zeilen mit Präfix `SIM` (`SIM OK`, `SIM FAIL`, `SIM WARN`, Zusammenfassung
`SIM ERGEBNIS`), Exit-Code 1 bei einem verletzten Assert. Dateien in `build/sim/`:
`curves_<profil>.csv` (alle 15 s: Zeit, gefällt, Fortschritt, Rest, Bäume/s, Klick-Bäume/s,
$/Baum, Kapital, Einkommen inkl. Klicks, Käufe, Stufe, P10-Einheiten, automatisches
Einkommen; seit M5.7 dazu `wS`, `u_top`, `u_mean`, `power_d`, `power_a`, `phi`, `factory_spend`,
`hand_delivered`), `unlocks.csv` (je Stufe auch das automatische Einkommen), `landmarks.csv`,
`summary.csv` (jeder Assert und jede Warnung mit Wert und Soll, dazu die Phasen-Einkommen als
`info`). Die CI lädt `build/sim/` als Artefakt hoch.

Code: `tools/balance_runner.gd` (Profile, Kaufentscheidungen, Kurven; Klasse `BalanceRunner`),
`tools/balance_sim.gd` (Asserts, CSV, Seed-Streuung). Kurztests: `test/unit/test_balance_runner.gd`.

## Anhang: Testabdeckung der Core-Funktionen

Abnahme M1: ≥ 90 % der öffentlichen Core-Funktionen getestet. Geprüft von
`test/unit/test_core_coverage.gd` (Heuristik: Der Funktionsname kommt als Aufruf `name(` in einer
Testdatei vor; innere Klassen eingeschlossen). Stand:

| Datei | Öffentliche Funktionen | getestet in |
|---|---|---|
| `debug_tools.gd` (9) | `multiply_capital`, `skip_time`, `unlock_next_producer`, `jump_to_next_stage`, `checkpoint_text`, `parse_checkpoint`, `load_checkpoint`, `checkpoint_meta`, `save_checkpoint` | debug_tools, checkpoints, game_manager |
| `defs.gd` (11) | `load_file`, `from_json_string`, `from_dict`, `is_valid`, `zoom_thresholds`, `producer_index`, `get_producer`, `get_upgrade`, `get_choice`, `get_resistance_kind`, `referenced_keys` | balance_runner, defs, defs_simulation, economy, forest_mapping, game_state, i18n_keys, simulation |
| `economy.gd` (41) | `cost_of_next`, `cost_of_n`, `max_affordable`, `is_producer_unlocked`, `producer_cost`, `max_buyable`, `bulk_amount`, `can_buy_producer`, `buy_producer`, `buy_producer_max`, `modifiers`, `milestone_mult`, `next_milestone`, `units`, `event_rate_mult`, `producer_unit_rate`, `producer_rate`, `trees_per_second`, `price_per_tree`, `income_per_second`, `spawn_rate`, `click_trees`, `click_income`, `click`, `click_many`, `is_upgrade_available`, `buy_upgrade`, `is_choice_available`, `is_choice_option_locked`, `buy_choice`, `next_tool`, `buy_next_tool`, `current_refinement` (M4), `next_refinement`, `is_refinement_available`, `buy_next_refinement`, `resistance_cost`, `pay_resistance`, `remaining_trees`, `progress`, `forest_remaining_fraction` | economy, offline, simulation |
| `game_session.gd` (14) | `start`, `advance`, `poll_finished`, `is_finished`, `mark_saved`, `seconds_since_save`, `click`, `wants_offline_dialog`, `bribe_inspector`, `pay_resistance`, `events`, `stats`, `has_resistance`, `has_bonus` | game_session, game_manager, game_world |
| `forest_mapping.gd` (7) | `compute`, `stage_for`, `visible_felled_instances`, `snapped_floor`, `clear_radius`, `felled_at_progress` (M3 Teil D), `layout_seed_for` | forest_mapping, clearing_pattern, benchmark_run |
| `clearing_pattern.gd` (11, M3) | `shared`, `outline`, `outline_radius`, `is_forest_land`, `effective_radius`, `gain`, `clear_radius`, `felled_at_radius`, `rank`, `is_cleared`, `shader_params` | clearing_pattern, forest_layout, forest_tiles, game_world |
| `game_state.gd` (8) | `new_game`, `get_bought`, `get_produced`, `has_upgrade`, `copy`, `to_dict`, `from_dict`, `sanitize` | defs, defs_simulation, economy, game_state, offline, save_codec, save_store, simulation |
| `number_format.gd` (11) | `set_locale`, `is_german`, `number`, `compact`, `integer`, `money`, `duration`, `distance`, `wants_notation_hint`, `percent_remaining`, `percent_decimals` | example, i18n_keys, number_format |
| `progress_track.gd` (7) | `compute`, `log_fraction`, `trees_at_fraction`, `next_landmark_index`, `segment_fraction`, `decade_values`, `landmark_fractions` | progress_track, game_manager |
| `save_codec.gd` (9) | `fail`, `serialize`, `encode`, `deserialize`, `decode`, `apply_exact_bits`, `detect_version`, `migrate`, `migrations` | save_codec, save_store |
| `save_store.gd` (9) | `ok`, `corrupt`, `tmp_path`, `backup_path`, `future_path`, `has_save`, `save_state`, `load_state`, `delete_all` | save_store |
| `shop_model.gd` (18) | `set_buy_mode`, `cycle_buy_mode`, `buy_mode_key`, `is_open`, `producer_rows`, `producer_row`, `buy_producer`, `upgrade_rows`, `buy_upgrade_row`, `choice_cards`, `choose`, `affordable_count`, `describe_effects`, `describe_effect`, `effect_value_text`, `signed_percent`, `upgrade_kind_key` (M4), `upgrade_tier` (M4) | shop_model, shop_panel, content |
| `telemetry_log.gd` (7) | `file_name_for`, `advance`, `format_row`, `escape`, `append`, `log_event`, `prune` | telemetry_log, game_manager |
| `vantage_math.gd` (24, M3) | `make`, `copy`, `stage_area`, `stage_radius`, `horizon_distance`, `horizon_dip`, `ground_distance`, `depression_of`, `screen_row`, `depression_for_row`, `fog_half_distance`, `view_distance`, `ground_area`, `visible_area`, `fit_ratio`, `fits`, `transition_kind`, `ascent_duration`, `ease_in_out`, `ascent_pose`, `log_lerp`, `orbit`, `pan`, `drive` | vantage_math, vantage_point, first_person_rig |
| `scale_math.gd` (4, M3) | `meters_per_pixel`, `nice_length`, `bar_pixels`, `trees_on` | scale_math |
| `world_mood.gd` (6, M3 Teil C) | `progress_of`, `compute`, `from_progress`, `ground_state_at`, `ground_color`, `tint_haze` | world_mood, game_world |
| `fall_motion.gd` (3, M3 Teil C) | `pose`, `is_done`, `crosses_impact` | fall_motion, felling_effects |
| `tool_swing.gd` (3, M3 Teil C) | `duration`, `pose`, `bob` | tool_swing, felling_effects |
| `camera_shake.gd` (4, M3 Teil C) | `add`, `advance`, `is_active`, `angles` | tool_swing |
| `flee_path.gd` (5, M3 Teil C) | `plan`, `distance_at`, `position_at`, `heading`, `is_done` | flee_path, felling_effects |
| `simulation.gd` (13) | `trees_at`, `income_at`, `rep_units`, `rep_integral`, `is_finished`, `tick`, `flow`, `time_to_next_event`, `click_inspector`, `is_inspector_visible`, `apply_offline`, `integrate_offline`, `live_only_active` | offline, simulation |

**221 von 221 öffentlichen Core-Funktionen getestet (100 %)**, Stand M3 Teil D (M3 Teil C: 220 von 220, M3 Teil B: 199 von 199, M3 Teil A: 183 von 183, M2 Teil D: 157 von 157, Teil C: 141 von 141, Teil B: 135 von 135, Teil A: 119 von 119, M1: 102 von 102). Die reine Welt-Logik in `src/world/` (`ForestLayout`, `ForestClearing`, `ForestTiles`, `AssetMap`, `VantagePoint`, `BenchmarkRun`, `FellingEffects`, `HeldTool`, `FleeingAnimals`, `WorldLook`) hat eigene Tests, zählt aber nicht zum Core.

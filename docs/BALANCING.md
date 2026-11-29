# Balancing – KAHLSCHLAG

Stand: 2026-11-28 (M1). Quelle der Werte: `data/balance.json`. Geprüft von `tools/balance_sim.gd`
(verify.sh Schritt 5). Alle Zahlen in diesem Dokument stammen aus einem Simulator-Lauf mit festem
Seed; die Tabellen und Diagramme erzeugt `scripts/plot_balance.py` aus den CSVs in `build/sim/`.

## 1. Kurzfassung

| Kennzahl | aktiv | idle | ungeschickt | Soll (Plan 2.3) |
|---|---|---|---|---|
| Spielende | 2:13:59 | 6:25:20 | 4:37:58 | aktiv 2–4 h, sonst ≥ 1:30:00, nie festhängen |
| P10 freigeschaltet | 2:05:38 | 6:16:52 | 4:29:43 | – |
| Fortschritt bei P10 | 4,28 % | 5,14 % | 19,16 % | 2–10 % (aktiv, idle als Assert) |
| Wald bei P10 übrig | 95,7 % | 94,9 % | 80,8 % | ≥ 50 % (alle) |
| P10 bis Spielende | 8:20 | 8:28 | 8:14 | ≤ 10 min |
| Baumrate bei P10 | 2,03e7/s | 1,0e7/s | 5,2e7/s | ~2–4e7 (aktiv) |
| Einkommen je Stufe (Mittel) | ×25,1 | – | – | ×20–30 (aktiv) |
| Kapital (max, ganzes Spiel) | 8,7e14 | 6,3e14 | 5,0e14 | ≤ ~1e15 |
| Erster Kauf / erstes Werkzeug | 7 s / 7 s | 0 s / – | 70 s / – | < 30 s / < 60 s (aktiv) |
| Stufenabstände | 10,7–18,7 min | 24–53 min | 7–65 min | 10–20 min (aktiv) |
| Längste Zeit ohne bezahlbares Angebot | 123 s | – | – | ≤ 180 s (aktiv) |

Ergebnis: **71 Asserts, 0 verletzt, 13 Warnungen** (Laufzeit des Simulators ca. 77 s inkl.
Seed-Streuung). Die Warnungen betreffen nur Dinge, die laut Plan zu M4 gehören oder bewusst
nur beobachtet werden (Abschnitt 7): Wahrzeichen-Takt (3), ungeschickt außerhalb 2–10 % (2),
einzelne Stufenkosten außerhalb ×20–40 (7) und Einkommen je Phase außerhalb ×20–30 (1).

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
- **Klick** = `Werkzeug · Klick-Mult + click_rate_pct · Bäume/s`. K1 fällt 1/7 Baum, K4 5 Bäume.
  Je Stufe ein Upgrade „+1 % der Bäume/s pro Klick“ (9 Stück), Entweder-oder c2 bis +4 %.
  **Geld pro Klick** (`Economy.click_income`): Werkzeug-Anteil · $/Baum + `click_rate_pct ·
  Einkommen/s der Produktion`. Der Raten-Anteil wird also zum mittleren Preis der Produktion
  verkauft und umgeht die Preisfaktoren von P5 und P10 nicht.
- **P8 → P7:** jede Roboterfabrik baut 0,001 Drohnen/s; erzeugte Drohnen zählen nicht für
  Kosten und Meilensteine. Geschlossene Form: `n·t + s·t²/2`.
- **P10:** Verdopplung alle 30 s bis 1e12 Einheiten, nur live. Eine einzelne Einheit beendet
  das Spiel ab dem Kauf in gut 8 Minuten: `n0 · T/ln 2 · (2^(t/T) − 1) · 60.000 · Mult`.
- **Ereignisse:** Umweltprüfer alle 90–240 s für 12 s klickbar, Bonus ×3 für 30 s;
  Widerstand ab 15 min alle 10–20 min, −50 % bis bezahlt (60 bzw. 45 s Einkommen).
- **Startkapital 10 $** (= ein Tagelöhner), damit auch ein Spieler, der nie klickt, beginnen
  kann. Ohne Startkapital hing das Profil „idle“ bei 0 fest.

Zeit läuft im Simulator über `Simulation.tick(state, dt)`, das für jedes dt exakt rechnet
(geschlossene Form zwischen Ereignisgrenzen). Kaufentscheidungen fallen zwischen zwei Schritten;
Schritte sind höchstens 15 s lang (aktiv: höchstens 5 s, damit er binnen 5 s auf Ereignisse
reagiert). Klicks werden je Schritt gebündelt (`Economy.click_many`). Ein Lauf bis 8 h Spielzeit
dauert 2–12 s.

## 3. Spieler-Profile

| Profil | Klicks | Anwesenheit | Kaufverhalten | Ereignisse |
|---|---|---|---|---|
| **aktiv** | 5/s in den ersten 20 min, danach 2/s | ständig, Reaktion ≤ 5 s | gierig nach Nutzen/Kosten | klickt jeden Umweltprüfer, zahlt Widerstand sofort |
| **idle** | nie | schaut alle 10–15 min vorbei (zufällig) | gierig, nur beim Besuch | ignoriert den Umweltprüfer, zahlt Widerstand beim Besuch |
| **ungeschickt** | 2/s in den ersten 15 min, danach 0,5/s | alle 20–40 s, höchstens 3 Käufe | 30 % der Upgrades beachtet es nie; 40 % der Käufe sind Spontankäufe (zufällig oder das teuerste Bezahlbare), sonst gierig | klickt jeden zweiten Umweltprüfer, zahlt Widerstand |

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
| Erster Kauf < 30 s | aktiv | Zeit des ersten Kaufs | 7,0 s (K2) |
| Erstes Werkzeug-Upgrade < 60 s | aktiv | erster Kauf eines Werkzeugs | 7,0 s |
| Neue Stufe alle 10–20 min | aktiv | Abstand der ersten Käufe von P(k) und P(k+1) | 10,7–18,7 min |
| Nie > 3 min ohne kaufbares Angebot | aktiv | längste Zeit, in der *kein* Angebot bezahlbar war | 123 s |
| Wald nicht leer vor P10 | alle + Streuung | beim ersten Kauf von P10 stehen noch ≥ 50 % des Waldes | 95,7 % / 94,9 % / 80,8 % |
| Fortschritt bei P10 2–10 % | aktiv, idle (ungeschickt: Warnung) | gerodeter Anteil beim ersten Kauf von P10 | 4,28 % / 5,14 % / 19,16 % |
| P10 bis Spielende ≤ 10 min | alle | Spielende − erster Kauf von P10 | 8:20 / 8:28 / 8:14 |
| Gesamtzeit 2–4 h | aktiv | Spielzeit bis gefällt = Ziel | 2:13:59 |
| Nicht < 1,5 h, nie festhängen | idle, ungeschickt | Ende vor 8 h; längste Zeit ohne Kauf vor P10 ≤ 60 min | 6:25 / 4:38; 28 / 3,7 min |
| Baumrate ×7–8 je Stufe | aktiv | geometrisches Mittel von der Startrate (automatische Rate nach 60 s) bis zur Rate beim Freischalten von P10, 9 Stufen | ×7,76 (Start 0,2/s) |
| Einzelstufen Baumrate (Richtwert) | aktiv | mittlere automatische Rate je Stufen-Phase, Verhältnis benachbarter Phasen in ×3,5–16 | ×3,6–7,9 |
| Start ~0,4 Bäume/s | aktiv | automatische Rate nach 60 s, Band 0,1–0,8 | 0,2 |
| Baumrate bei P10 ~2–4e7 | aktiv | automatische Rate direkt vor dem ersten P10-Kauf | 2,03e7 |
| **Einkommen ×20–30 je Stufe** | aktiv | automatisches Einkommen (Produzenten, ohne Klicks und Ereignisse) von der ersten Spielminute bis zum Freischalten von P10, geometrisches Mittel über 9 Stufen | ×25,1 (Start 0,2 $/s, bei P10 7,9e11 $/s) |
| Einzelstufen Einkommen (Warnung) | aktiv | Phasenmittel des automatischen Einkommens, Verhältnis benachbarter Phasen in ×20–30 | ×11,6–32,4 (6 von 8 außerhalb) |
| Preis/Baum ×2–4 je Stufe | Daten + aktiv | Veredelungskette (jede Stufe) und $/Baum beim Freischalten im Mittel | ×3,25 / ×3,75 |
| Stufenkosten ×20–40 | Daten | geometrisches Mittel der base_cost P1→P10 | ×31,8 |
| Einzelstufen Kosten (Warnung) | Daten | base_cost[k] / base_cost[k−1] in ×20–40 | ×10,9–108 (7 von 9 außerhalb) |
| Kapital ≤ ~1e15 | alle + Streuung | höchstes Kapital über das **ganze** Spiel, inkl. Nanobot-Finale | 8,7e14 / 6,3e14 / 5,0e14 (Streuung max. 8,9e14) |
| Wahrzeichen alle 5–8 min | alle (Warnung) | Abstände der Zeitpunkte, an denen gefällt die Schwellen überschreitet | siehe 7 |

**Warum Phasenmittel für die Einzelstufen?** Die Rate im Moment des Freischaltens springt je
nachdem, ob ein ×2-Upgrade kurz davor oder danach gekauft wurde (in Versuchen zwischen ×2,7 und
×9,5 für dieselbe Stufe). Das Mittel über die Phase einer Stufe ist stabil. Das Plan-Budget
„×7–8“ ist als Mittel über das ganze Spiel geprüft; die ersten Stufen wachsen in der Praxis
schneller (viele billige Tagelöhner), die späteren langsamer (×4–6).

**Seed-Streuung:** Zusätzlich laufen aktiv mit 3, idle mit 4 und ungeschickt mit 8 weiteren
Seeds (Ereignisse, Besuchszeiten, Zufallskäufe). Für alle gilt: Ende erreicht, bei P10 noch
≥ 50 % Wald, Finale ≤ 10 min, Gesamtzeit im Soll, Kapital ≤ 1e15. Fortschritt bei P10: aktiv
4,2–4,5 %, idle 5,4–8,4 %, ungeschickt 6,2–26,0 % (nur Warnung, siehe 7).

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

#### Profil „aktiv“ (Spielende nach 2:13:59)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:00:11 | – | 0 | 0 | 1,00 | 0,0000 % | 10,00 |
| P2 | 0:14:21 | 14,2 min | 57,00 | 57,00 | 1,00 | 0,0000 % | 632,68 |
| P3 | 0:29:11 | 14,8 min | 308,60 | 1.504,43 | 4,88 | 0,0001 % | 20.707,42 |
| P4 | 0:39:54 | 10,7 min | 772,14 | 12.277,03 | 15,90 | 0,0002 % | 3,50e5 |
| P5 | 0:58:37 | 18,7 min | 5.955,70 | 3,06e5 | 51,45 | 0,0014 % | 4,11e6 |
| P6 | 1:13:31 | 14,9 min | 28.074,23 | 3,32e6 | 168,00 | 0,0062 % | 1,77e8 |
| P7 | 1:27:16 | 13,8 min | 1,23e5 | 6,88e7 | 762,30 | 0,0238 % | 2,52e9 |
| P8 | 1:39:21 | 12,1 min | 5,44e5 | 1,25e9 | 2.478,00 | 0,1113 % | 8,39e10 |
| P9 | 1:53:09 | 13,8 min | 3,16e6 | 3,62e10 | 12.064,50 | 0,6088 % | 3,12e12 |
| P10 | 2:05:38 | 12,5 min | 2,03e7 | 7,86e11 | 39.060,00 | 4,2776 % | 3,43e14 |

#### Profil „idle“ (Spielende nach 6:25:20)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:00:00 | – | 0 | 0 | 1,00 | 0,0000 % | 10,00 |
| P2 | 0:49:06 | 49,1 min | 24,75 | 24,75 | 1,00 | 0,0000 % | 3.910,35 |
| P3 | 1:40:31 | 51,4 min | 308,60 | 1.504,43 | 4,88 | 0,0001 % | 1,15e6 |
| P4 | 2:05:03 | 24,5 min | 772,14 | 12.277,03 | 15,90 | 0,0002 % | 1,59e6 |
| P5 | 2:57:50 | 52,8 min | 5.955,70 | 3,06e5 | 51,45 | 0,0024 % | 1,74e8 |
| P6 | 3:25:32 | 27,7 min | 27.992,98 | 3,30e6 | 168,00 | 0,0064 % | 2,07e8 |
| P7 | 4:18:41 | 53,2 min | 1,62e5 | 9,84e7 | 762,30 | 0,0527 % | 2,73e10 |
| P8 | 4:56:16 | 37,6 min | 7,31e5 | 1,71e9 | 2.478,00 | 0,2344 % | 5,28e11 |
| P9 | 5:34:44 | 38,5 min | 3,40e6 | 3,91e10 | 12.064,50 | 0,9776 % | 1,17e13 |
| P10 | 6:16:52 | 42,1 min | 9,98e6 | 3,83e11 | 39.060,00 | 5,1427 % | 4,78e14 |

#### Profil „ungeschickt“ (Spielende nach 4:37:58)

| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum | Fortschritt | Kapital |
|---|---|---|---|---|---|---|---|
| P1 | 0:01:10 | – | 0 | 0 | 1,00 | 0,0000 % | 39,07 |
| P2 | 0:07:57 | 6,8 min | 4,25 | 4,25 | 1,00 | 0,0000 % | 691,48 |
| P3 | 0:23:02 | 15,1 min | 34,73 | 169,31 | 4,88 | 0,0000 % | 22.183,23 |
| P4 | 0:40:39 | 17,6 min | 362,55 | 5.764,49 | 15,90 | 0,0000 % | 3,90e5 |
| P5 | 1:01:40 | 21,0 min | 1.752,67 | 90.175,06 | 51,45 | 0,0004 % | 1,74e7 |
| P6 | 1:24:15 | 22,6 min | 10.654,56 | 1,02e6 | 168,00 | 0,0030 % | 1,97e8 |
| P7 | 1:55:53 | 31,6 min | 27.890,27 | 1,59e7 | 762,30 | 0,0129 % | 2,44e9 |
| P8 | 2:34:22 | 38,5 min | 1,42e5 | 3,28e8 | 2.478,00 | 0,0563 % | 8,89e10 |
| P9 | 3:39:21 | 65,0 min | 2,43e6 | 1,92e10 | 8.043,00 | 0,8703 % | 5,31e12 |
| P10 | 4:29:43 | 50,4 min | 5,19e7 | 1,35e12 | 26.040,00 | 19,1644 % | 3,59e14 |

#### Wahrzeichen (Zeitpunkt des Erreichens)

| Wahrzeichen | Bäume | aktiv | idle | ungeschickt |
|---|---|---|---|---|
| football | 500 | 0:01:54 | 0:24:15 | 0:04:15 |
| golf_course | 42.000 | 0:13:45 | 1:04:45 | 0:29:15 |
| monaco | 1e5 | 0:22:58 | 1:20:30 | 0:39:15 |
| central_park | 2e5 | 0:28:26 | 1:28:45 | 0:42:30 |
| gibraltar | 5e5 | 0:34:45 | 1:41:45 | 0:49:00 |
| sylt | 7e6 | 1:01:05 | 2:50:45 | 1:16:45 |
| liechtenstein | 1e7 | 1:05:55 | 3:01:45 | 1:23:45 |
| malta | 2e7 | 1:12:30 | 3:20:30 | 1:36:45 |
| berlin | 6e7 | 1:23:30 | 3:47:00 | 2:02:26 |
| saarland | 2e8 | 1:32:40 | 4:13:00 | 2:30:58 |
| mallorca | 3e8 | 1:34:42 | 4:23:15 | 2:37:45 |
| cyprus | 6e8 | 1:42:44 | 4:48:00 | 3:01:00 |
| schleswig | 1e9 | 1:46:39 | 5:00:30 | 3:17:30 |
| belgium | 2e9 | 1:52:08 | 5:17:00 | 3:31:15 |
| netherlands | 3e9 | 1:54:29 | 5:25:15 | 3:37:15 |
| austria | 6e9 | 1:59:35 | 5:43:45 | 3:50:30 |
| uk | 2e10 | 2:05:45 | 6:07:45 | 4:04:30 |
| germany | 2e10 | 2:09:10 | 6:21:45 | 4:09:45 |
| france | 4e10 | 2:10:56 | 6:23:15 | 4:17:30 |
| texas | 5e10 | 2:11:40 | 6:23:30 | 4:21:13 |
| mexico | 1e11 | 2:13:05 | 6:24:30 | 4:36:30 |
| india | 2e11 | 2:13:33 | 6:25:00 | 4:37:28 |
| amazon | 4e11 | 2:13:59 | 6:25:20 | 4:37:58 |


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

1. **Wahrzeichen-Takt (Warnung, M4):** Die 23 vorläufigen Schwellen (reale Flächen) fallen im
   Profil „aktiv“ zu Beginn zu selten (Golfplatz nach 11,8 min, Sylt-Lücke 26 min) und am Ende
   zu dicht (ab Großbritannien alle 0,2–4 min, das Finale fegt 6 Wahrzeichen in 8 min weg).
   Plan 2.4 verlangt 25–30 Wahrzeichen alle 5–8 min; das ist Inhalt von M4. Vorschlag für M4:
   mehr kleine Flächen zwischen Gibraltar und Sylt, im Finale die dichte Folge als Montage
   inszenieren.
2. **Einzelne Stufenkosten und Phasen-Einkommen (Warnung):** Die base_cost-Verhältnisse liegen
   zwischen ×10,9 (P6 → P7) und ×108 (P9 → P10), im Mittel ×31,8. Sie wurden per Bisektion so
   gestellt, dass die Stufenabstände 10–20 min betragen; Raten, Upgrades und Veredelung je Stufe
   sind nicht gleichmäßig, also auch die Kosten nicht. P9 → P10 ist absichtlich teuer: Der Preis
   von P10 legt fest, wie viele P9-Einheiten vorher gekauft werden, und damit Rate und Fortschritt
   beim Start des Finales. Die Phasenmittel des Einkommens (×11,6–32,4) schwanken aus demselben
   Grund. Maßgeblich sind die Mittelwerte (Asserts) und die Stufenabstände.
   *Früher stand hier:* Kapital im Finale > 1e15. Ursache war, dass Klicks zum vollen Preis
   verkauft wurden und den Preisfaktor 0,02 der Nanobots umgingen (aktiv 3,5e15). Seit der
   Korrektur (Abschnitt 2, „Geld pro Klick“) gilt Kapital ≤ 1e15 als Assert über das ganze Spiel.
3. **Ungeschickt und das 2–10-%-Fenster (Warnung):** Ein ungeschickter Spieler kauft zu viele
   P9-Einheiten und zu spät P10; je nach Seed liegt sein Fortschritt bei P10 zwischen 6,2 % und
   26,0 %. Er erlebt das Finale trotzdem (bei P10 noch ≥ 50 % Wald, Ende ≤ 10 min nach P10). Das
   Fenster ist deshalb für aktiv und idle ein Assert, für ungeschickt eine Warnung.
4. **Idle dauert 6–6,7 h.** Wer nur alle 10–15 min vorbeischaut, reinvestiert seltener; das
   Einkommen wächst im Spiel aber mit einer e-Fold-Zeit von ca. 5 min. Für den Plan ist nur
   „nicht < 1,5 h und nie festhängen“ gefordert. Ob 6 h für Idle-Spieler zu lang sind, ist eine
   Playtest-Frage.
5. **Startrate 0,2 statt ~0,4 Bäume/s:** Nach 60 s hat der aktive Spieler zwei Tagelöhner; er
   investiert die ersten Minuten in Werkzeuge (K2 nach 7 s, Griff-Upgrade), weil Klicken anfangs
   mehr bringt. Das Mittel ×7,76 je Stufe hängt an dieser Startrate.
6. **Klickanteil:** 1 % der Bäume/s pro Klick-Upgrade (vorher 1,5 %). Mit 1,5 % brachten die
   Klicks des aktiven Profils im späten Spiel fast 40 % extra; das verlängerte das Spiel für
   Nicht-Klicker und schob den Fortschritt bei P10 über das Fenster.

## 8. Stellschrauben

| Stellschraube (`balance.json`) | Wirkt auf | Faustregel aus den Iterationen |
|---|---|---|
| `producers[k].base_cost` (+ Upgrades, Veredelung und Entweder-oder derselben Stufe) | Abstand P(k−1) → P(k) | Alle Kosten ab Stufe k gemeinsam mit Faktor f skalieren: Abstand ändert sich um ca. 4–5 min · ln f; spätere Abstände bleiben fast gleich |
| `producers[k].base_rate` | Phasenmittel und Rate beim Freischalten der nächsten Stufe | Mehr Rate → mehr Einkommen → nächster Abstand kürzer; danach Kosten der nächsten Stufe nachziehen |
| `producers[p10].base_cost` | Abstand P9 → P10 **und** Fortschritt bei P10 | Teurer = mehr P9-Einheiten = höhere Rate bei P10, aber mehr gerodeter Wald; idle/ungeschickt reagieren 2–4× stärker |
| `producers[p10].base_rate`, `replication` | Dauer des Finales | Eine Einheit allein muss das Spiel in < 10 min beenden (Idle kauft oft nur eine) |
| `producers[p10].price_factor` | Kapital im Finale | 0,02 hält das Finale unter 1e15 (gilt auch für Klicks, weil deren Raten-Anteil zum mittleren Produktionspreis verkauft wird) |
| `refinements[].price_per_tree` | Einkommen je Stufe, Kapital | ×3,25 je Stufe; höher sprengt das Kapitalbudget vor P10 |
| `click_rate_pct`-Upgrades | Abstand aktiv ↔ idle | Jeder Prozentpunkt × 2 Klicks/s ≈ +2 % Einkommen für Klicker |
| `start.capital` | Start ohne Klicks | 10 $ = genau ein Tagelöhner |
| `events.*` | Kapitalsenke, aktiver Bonus | Widerstand kostet 45–60 s Einkommen; Prüfer ×3 für 30 s |

Iterationsverlauf (kurz): Die Startwerte aus Teil A kamen mit P9 aus, ohne P10 zu kaufen (der
Wald war nach 2:11 leer, weil P10 mit 120 s Bewertungshorizont nie lohnend aussah). Danach:
Bewertungshorizont 600 s, P10 stärker (60.000 statt 1.900 Bäume/s je Einheit) und mit
Preisfaktor 0,02; Stufenkosten Stufe für Stufe per Bisektion auf 11–15 min Abstand; Raten
Stufe für Stufe auf ein Phasenverhältnis von ca. ×5; Klick-Upgrades auf 1 %; P9-Rate erhöht
und P10-Kosten so gelegt, dass aktiv bei ~2e7 Bäumen/s und 4 % Fortschritt P10 kauft. Insgesamt
ca. 150 Simulator-Läufe. Das Profil „ungeschickt“ wurde während der Arbeit umdefiniert: Ein
Käufer, der nie spart (nur zufällig Bezahlbares kauft), kam nach 16 h nicht ins Ziel – das ist
kein ungeschickter Spieler, sondern einer, der das Spielprinzip ignoriert.

## 9. Simulator laufen lassen

```bash
# Alles (Teil von verify.sh, Schritt 5): 3 Profile + Seed-Streuung, ca. 80 s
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
Einkommen), `unlocks.csv` (je Stufe auch das automatische Einkommen), `landmarks.csv`,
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
| `economy.gd` (40) | `cost_of_next`, `cost_of_n`, `max_affordable`, `is_producer_unlocked`, `producer_cost`, `max_buyable`, `bulk_amount`, `can_buy_producer`, `buy_producer`, `buy_producer_max`, `modifiers`, `milestone_mult`, `next_milestone`, `units`, `event_rate_mult`, `producer_unit_rate`, `producer_rate`, `trees_per_second`, `price_per_tree`, `income_per_second`, `spawn_rate`, `click_trees`, `click_income`, `click`, `click_many`, `is_upgrade_available`, `buy_upgrade`, `is_choice_available`, `is_choice_option_locked`, `buy_choice`, `next_tool`, `buy_next_tool`, `next_refinement`, `is_refinement_available`, `buy_next_refinement`, `resistance_cost`, `pay_resistance`, `remaining_trees`, `progress`, `forest_remaining_fraction` | economy, offline, simulation |
| `game_session.gd` (14) | `start`, `advance`, `poll_finished`, `is_finished`, `mark_saved`, `seconds_since_save`, `click`, `wants_offline_dialog`, `bribe_inspector`, `pay_resistance`, `events`, `stats`, `has_resistance`, `has_bonus` | game_session, game_manager, game_world |
| `forest_mapping.gd` (7) | `compute`, `stage_for`, `visible_felled_instances`, `snapped_floor`, `clear_radius`, `felled_at_progress` (M3 Teil D), `layout_seed_for` | forest_mapping, clearing_pattern, benchmark_run |
| `clearing_pattern.gd` (11, M3) | `shared`, `outline`, `outline_radius`, `is_forest_land`, `effective_radius`, `gain`, `clear_radius`, `felled_at_radius`, `rank`, `is_cleared`, `shader_params` | clearing_pattern, forest_layout, forest_tiles, game_world |
| `game_state.gd` (8) | `new_game`, `get_bought`, `get_produced`, `has_upgrade`, `copy`, `to_dict`, `from_dict`, `sanitize` | defs, defs_simulation, economy, game_state, offline, save_codec, save_store, simulation |
| `number_format.gd` (11) | `set_locale`, `is_german`, `number`, `compact`, `integer`, `money`, `duration`, `distance`, `wants_notation_hint`, `percent_remaining`, `percent_decimals` | example, i18n_keys, number_format |
| `progress_track.gd` (7) | `compute`, `log_fraction`, `trees_at_fraction`, `next_landmark_index`, `segment_fraction`, `decade_values`, `landmark_fractions` | progress_track, game_manager |
| `save_codec.gd` (9) | `fail`, `serialize`, `encode`, `deserialize`, `decode`, `apply_exact_bits`, `detect_version`, `migrate`, `migrations` | save_codec, save_store |
| `save_store.gd` (9) | `ok`, `corrupt`, `tmp_path`, `backup_path`, `future_path`, `has_save`, `save_state`, `load_state`, `delete_all` | save_store |
| `shop_model.gd` (16) | `set_buy_mode`, `cycle_buy_mode`, `buy_mode_key`, `is_open`, `producer_rows`, `producer_row`, `buy_producer`, `upgrade_rows`, `buy_upgrade_row`, `choice_cards`, `choose`, `affordable_count`, `describe_effects`, `describe_effect`, `effect_value_text`, `signed_percent` | shop_model, shop_panel |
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

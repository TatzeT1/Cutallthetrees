# Plan „Erste Kette perfekt“ (Playtest 2026-12-03, Phase 1)

Stand: 2026-12-03 · Grundlage: `integration/next` @ `3096389`, `docs/BUGS_PLAYTEST_2026-12-03.md`
(Findings F1–F9, User-Entscheidungen), Vorgänger `docs/PLAN_FABRIK_UMBAU.md` (Pakete A–C umgesetzt),
`docs/HOLZWIRTSCHAFT.md`. Nur Plan, kein Code. Zeilenangaben am Stand `3096389`.

Phase 1 = F7 Verkauf, F4 Bänder, F5 Annahme-Erklärung, F6 Sägewerk läuft sichtbar, F9 Figuren
fällen sichtbar, F8 Aufgabenliste/Erklärungen. Phase 2 (F2, F1, F3) nur skizziert (Abschnitt 6).

| Paket | Branch | Findings | Aufwand |
|---|---|---|---|
| **K1** | `kette-1-verkauf` | F7, F5, F8 | mittel, ≈ 1,5 Sessions |
| **K2** | `kette-2-baender` | F4 | mittel bis groß, ≈ 1,5 Sessions |
| **K3** | `kette-3-leben` | F6, F9 | mittel bis groß, ≈ 1,5–2 Sessions |

Spielstand: **kein `SAVE_VERSION`-Wechsel nötig** (bleibt 9). Alle neuen Zähler sind abgeleitet
oder Sitzungs-Zustand; die Verkaufsstelle ist ein neuer Teil-Typ mit vorhandenem Speicherformat
(`FactoryNodes.Store` speichert `market` schon, `factory_nodes.gd:251-259`).

---

## 1. Ursachen (mit Datei:Zeile)

### F7 Lager: „Take“ wirkungslos, Verkauf unmöglich

1. **E am Lager legt die eben entnommenen Bretter sofort wieder hinein.**
   `src/core/interaction.gd:359-367` prüft `can_insert` **vor** `WORKS_TAKE` (`:368-370`). Nach dem
   ersten „Take“ (5 Bretter, `WORKS_TAKE_QTY`, `:66`) hat der Spieler Waren auf der Trage →
   `can_insert` ist wahr (`:380-382`) → Prompt springt auf „Insert goods“ (darum „Take“ nur kurz),
   der nächste E-Druck legt die Bretter zurück. Netto passiert nichts.
2. **Der Holzankauf bietet mit Brettern allein keinen Verkauf an.** `interaction.gd:274-281` nutzt
   `HandLogCommands.sale_preview` (`src/core/hand_log_commands.gd:212-237`), das nur **Stämme**
   (`probe.logs`) zählt. Nur Bretter → `pay.count == 0` → `TRADER_EMPTY`, keine E-Aktion. Der
   Befehl selbst könnte es (`progress_commands.gd:49-52`, `FactoryCarry.sell`), wird aber nie
   ausgelöst. Darum bleibt `TASK_STEP_8` offen.
3. **Bretter auf der Trage sind unsichtbar.** `src/world/carry_view.gd` (Kopf `:1-9`) zeigt nur
   Stämme; HUD/`hud_model.gd` kennt `p.goods` nicht. Rückmeldung nach „Take“ fehlt komplett.
4. **Es gibt keinen automatischen Verkauf ohne Lkw.** Die Sim kann es längst: Ein `Store` mit
   `market != ""` verkauft jedes ankommende Teil als Ereignis `sale` (`factory_sim.gd:483-486`,
   `:838-840`, `_sell` `:528-531`), `session_factory.gd:75-81,103-106` bucht das Geld. Aber
   `FactorySim.set_market` (`factory_sim.gd:310`) hat **keinen Aufrufer** und kein Bauteil setzt
   `market` (`factory_sim_build.gd:324-333` legt Stores ohne Markt an). Einziger Weg zu Geld ist
   die Verladestation mit Lkw-Route (Freischaltung `trucks`).

### F4 Bänder um Ecken unzuverlässig

1. **Nur L-Pfade.** `FactoryBuild._l_path` (`factory_build.gd:441-453`) kennt genau zwei Wege
   (erst x, erst z); `BuildPreview.belt` (`build_preview.gd:221-228`) probiert beide. Steht etwas im
   Weg (Maschine, Band, Bauland-Grenze), gibt es keinen Umweg → rot.
2. **Gegenläufige Port-Richtung = kein Pfad.** Erzwingt der Port die Richtung (`d0`/`d1` aus
   `port_snap`), läuft der L-Pfad aber zuerst entgegengesetzt, bricht `plan_belt_ex` mit `NO_PATH`
   ab (`factory_build.gd:413-415`, `in_dir == -out_dir`). Typisch: Ausgang zeigt nach Süden, Ziel
   liegt nördlich → nie verbindbar, obwohl ein U-Bogen trivial wäre.
3. **Einrasten nur, wenn genau AUF das Teil gezielt wird.** `BuildPick.port_snap`
   (`build_pick.gd:240-242`) liefert nichts, wenn das Zielfeld leer ist – zielt der Spieler auf
   das Feld **vor** dem Eingang (dort, wo der Port-Pfeil ist), endet das Band dort in Pfadrichtung
   und schließt nicht an. Belegte Außenfelder werden übersprungen (`:249-250`), auch wenn dort ein
   offenes Bandende liegt.
4. Vorschau-Farbe existiert (`build_ghost_view.gd:15-16,114-126`), zeigt aber nur gesamt rot/grün;
   **wo** es scheitert, sieht man nicht (nur ein Pfosten an `plan.check.cell`).

### F5 Holzannahme: woher kommt das Holz?

1. **Lieferungen werden unsichtbar teleportiert.** `HaulSim.settle` (`haul_sim.gd:236-240`) bucht
   einen Anteil der Abholer-Lieferung per `IntakeSink.offer` direkt in die Annahmen
   (`factory_works.gd:178-213`). Die sichtbaren Rückezüge fahren zum **Holzankauf**
   (`hauler_view.gd`, seit Paket C), nie zur Annahme. Kein Ereignis, keine Zahl, kein Pfeil.
2. Erklärung existiert nur als ein Satz in der Werks-Karte (`CARD_IO_INTAKE`, `strings.csv:1348`)
   und im Schritt `TASK_STEP_5` (`:1339`); ob überhaupt Abholer gekauft sind, wie viel zuletzt
   kam und dass man ohne Abholer **tragen muss**, steht nirgends.

### F6 Sägewerk ohne Betriebsanimation

1. **Werksteile sind statische MultiMeshes.** `FactoryPartsView` (`factory_parts_view.gd:3-10`)
   zeichnet jedes Modell als MultiMesh; die Animationen im Modell (`sawmill.glb`: Actions `work`,
   `idle`, Pivot `saw_blade`, `assets/models/factory/manifest.json:2024-2080`) werden nie
   abgespielt. Die einzige `work`-Wiedergabe (`factory_view.gd:616-621`) gehört zum alten
   F2-Diorama (`DefsFactory`), nicht zu F3.
2. **Handbetrieb zählt als „gedrosselt“.** Ohne Strom läuft die Säge mit 50 % →
   `ST_THROTTLED` (`factory_sim.gd:592`). Rauch/Effekte gibt es nur bei `ST_RUN`
   (`factory_fx_view.gd:313-316`), die Lampe leuchtet **blau** (`STATUS_COLORS[5]`, `:35`) – liest
   sich als „Fehler/kalt“. `sawmill` steht nicht in `SMOKE_TYPES` (`:14-24`) und hat keine
   Rauch-Empties.

### F9 Figuren stehen in der Gruppe, Bäume fallen woanders

Die Figuren **steuern das Fällen nicht, sie folgen nur** (bewusstes Design, `crew_task.gd:7-13`):
1. **Welcher Baum verschwindet, bestimmt allein der globale Rang.** Die Front `f`
   (`forest_streamer.front_eff`) räumt Bäume in Rangfolge des `ClearingPattern` rund um die ganze
   Rodung. Ein Mitglied darf seinen Baum erst fällen, wenn `t.rank < f` (`crew_view.gd:460`).
2. **In den Crew-Zonen kippt jeder fällige Baum von selbst.** Der Shader lässt Bäume mit
   erreichtem Rang **innerhalb** von 50 m um jede Einsatzstelle umkippen
   (`asset_meshes.gd:73-80`, `crew_view.gd:68, 413-421`), egal ob dort eine Figur steht. Das sind
   die „zufällig woanders fallenden“ Bäume direkt neben der untätigen Gruppe.
3. **Fällige Bäume sind für Figuren tabu.** `CrewPlan.claim` nimmt nur `rank ≥ f`
   (`crew_plan.gd:333`) – also genau die Bäume, die **noch nicht** fallen dürfen. Der Fix
   `fix-crew-start-idle` (Radius bis 100 m, `crew_plan.gd:349-359`) sorgt nur dafür, dass
   überhaupt einer gefunden wird; der Baum mit dem kleinsten Rang im Kreis liegt aber im Mittel
   viele Ring-Bäume hinter `f`.
4. **Paket C hat das verschärft:** Produzenten ≈ 10× schwächer (`PLAN_FABRIK_UMBAU.md` 4.1.4) →
   `f` wächst langsam → Wartezeit bis `due` Minuten statt Sekunden. Mitglieder ohne Ziel (Claim
   null → `CLAIM_RETRY_S`, `crew_view.gd:32, 501-504`; Weg leer → `SKIP_S` 20 s, `:520-524`;
   `sites` leer → `:482-483`) stehen am Spawnpunkt = „Gruppe zwischen Stümpfen“.
   **Welcher dieser Zweige im Playtest griff, ist nicht belegt** → K3 misst zuerst (3.3 Schritt 1).

### F8 Erklärungen

`FactoryTasks` (`factory_tasks.gd:12-24`) endet bei „Brett verkaufen“ ohne Weg dorthin; Schritt 8
zeigt auf den Händler (`:311-312`), dessen Prompt mit Brettern leer bleibt (F7.2). Jeder Schritt hat
nur eine Zeile „was“, nie „wie“.

---

## 2. Paket K1 – Verkauf, Annahme-Erklärung, Aufgaben (`kette-1-verkauf`)

### 2.1 Lösung

**F7.a Verkaufsstelle (baubar, Geld automatisch)** – neues Bauteil `sell_point`
(Arbeitsname DE „Direktvertrieb“, EN „Sales dock“; Name offen, Frage 1):
- `balance.json` `factory3.parts`: `{"id":"sell_point","kind":"storage","size":[3,2],
  "ports":{"in":[0,-2],"in_2":[-3,0]},"market":"trader","stacks":1,"stack_size":50,
  "unlock":"lumber", "cost": wie storage_s}` (Ports am Modell prüfen). Modell bis zum eigenen
  Blender-Modell: `truck_station` umgetönt + Schild (Frage 2).
- **Neues optionales Feld `market`** in `DefsFactory3.PartDef` (`defs_factory3.gd` ~`:254`,
  Parser ~`:648`), Validator (`defs_factory3_check.gd`): nur `kind = storage`, Markt muss in
  `factory3.markets` existieren und freigeschaltet sein.
- `factory_sim_build.gd:332-333`: beim Anlegen `st.market = def.market` (abgeleitet aus Defs,
  nicht im Spielstand → kein `SAVE_VERSION`). Kein Ausgang (`_store_out` läuft bei Markt nicht).
- `FactorySim.store_add` (`factory_sim.gd:256`): bei Markt-Store sofort `_sell` statt `add`
  (Einlegen per E an der Verkaufsstelle verkauft direkt).
- Planungsrechner `factory_plan.gd`/`factory_plan_core.gd`: Markt-Store = Senke „sold“ (W6-Orakel
  um Zelle „Säge → Lager → Verkaufsstelle“ ± 3 %).
- Erlös: `FactoryLogistics.market_value(..., "trader")` wie Lkw-Verkauf (Preis-Frage 1).
- `FactoryTasks._storages` schließt Markt-Stores aus (sonst zählt die Verkaufsstelle als Lager).
- Werks-Karte: Kopf „Verkaufsstelle Nr. n“, Zeile „Verkauft: x Bretter/min · $y/min“.

**F7.b Lager-E** (User: „Take nimmt Bretter in die Hand“): in `Interaction._works_part` an Lager
und Station **zuerst `WORKS_TAKE`**, wenn Ware im Lager und Platz auf der Trage; „Waren einlegen“
nur, wenn nichts zu entnehmen ist oder die Trage voll ist (Frage 3). Halten von E entnimmt weiter
(Halte-Logik wie Polter, `HOLD_DELAY_S`).

**F7.c Verkauf am Holzankauf:** `HandLogCommands.sale_preview` zählt Waren der Trage mit
(Anzahl + Wert über `FactoryCarry`-Wertformel, neue Hilfsfunktion `FactoryCarry.preview(s, p)`
ohne Buchung) → Prompt „E – Verkaufen: 5 Bretter ($x)“.

**F7.d Rückmeldung:** HUD-Zeile „Trage: 5 Bretter“ (`hud_model.gd` + `hud.gd`, Key
`HUD_CARRY_GOODS`), `carry_view.gd` zeigt Bretter (`assets/models/goods/good_planks.glb`) auf der
Trage, Floating-Text beim Entnehmen und Verkaufen (vorhandenes `GameEvent.HAND_LOGS`).

**F5 Annahme-Erklärung:**
- `FactoryWorks`: Sitzungs-Zähler je Annahme `fed_haul_milli`, `fed_hand`, `last_fed_tick`
  (nicht im Spielstand); `offer()` (`factory_works.gd:179`) und `FactoryCommands3.insert` zählen.
- `session_factory.gd` erzeugt aus der Differenz ein Ereignis `intake_fed` → Floating-Text an der
  Annahme „+12 Stämme von den Rückezügen“ (Anzeige in `main.gd`/Floating über vorhandenes
  `GameEvent.FACTORY`-Routing, ≤ 10 Zeilen).
- Werks-Karte Annahme (`works_card_model.gd:223-232`): Block „Zulauf“ mit drei Zeilen:
  Abholer x Stämme/min (zuletzt vor y s) · von Hand z · Hinweis je Lage: „Keine Abholer – Stämme
  selbst tragen und mit E einlegen“ / „Abholer liefern, solange Platz ist; der Rest geht an den
  Holzankauf“.
- Prompt an der Annahme ohne Stämme auf der Trage: Name + Status „Stämme n/120 · E mit Stämmen:
  einlegen“ (statt nur Name).

**F8 Aufgabenliste:** neun Schritte (`FactoryTasks.STEP_COUNT = 9`):
1 Bau-Modus · 2 Annahme · 3 Säge verbunden · 4 Lager verbunden · 5 Stämme in der Annahme ·
6 Säge läuft · 7 Brett im Lager · **8 Verkaufsstelle ans Lager angeschlossen** (`_reach` Lager →
Markt-Store) · **9 erstes Brett verkauft** (Sim-„sold“ oder `hand_sold`). Je Schritt eine
**„Wie“-Zeile** (`TASK_HOW_1..9`) unter dem aktuellen Schritt in `factory_task_list.gd`
(z. B. 5: „Rückezüge liefern automatisch, wenn du welche hast. Sonst: Stämme im Wald aufheben (E),
herbringen, an der Annahme E.“; 9: „Läuft von selbst über die Verkaufsstelle – oder Bretter am
Lager mit E nehmen und beim Holzankauf verkaufen.“). Pfeil (`task_arrow.gd` liest `Target`):
Schritt 8 → Bauplatz neben dem Lager (`suggest_cell` mit `sell_point`), Schritt 9 → Verkaufsstelle.
Texte DE/EN je Sprache neu, nüchtern-euphemistisch (Konzernton, z. B. „Wertschöpfung realisieren“).

### 2.2 Dateien (Besitz K1, exklusiv)

| Datei | Änderung |
|---|---|
| `src/core/defs_factory3.gd`, `src/core/defs_factory3_check.gd` | Feld `market` |
| `src/core/factory_sim.gd`, `src/core/factory_sim_build.gd` | Markt-Store aus Def, `store_add` verkauft |
| `src/core/factory_plan.gd`, `src/core/factory_plan_core.gd` | Senke „sold“ |
| `src/core/factory_works.gd`, `src/core/factory_commands3.gd`, `src/core/session_factory.gd` | Zulauf-Zähler, Ereignis `intake_fed` |
| `src/core/factory_carry.gd`, `src/core/hand_log_commands.gd` | `preview`, Verkauf mit Waren |
| `src/core/interaction.gd` | Take-Vorrang, Annahme-Status |
| `src/core/factory_tasks.gd`, `src/ui/factory_task_list.gd`, `src/world/task_arrow.gd` | 9 Schritte, Wie-Zeile, Ziele |
| `src/core/works_card_model.gd`, `src/ui/works_card.gd` | Zulauf-Block, Verkaufsstelle |
| `src/core/hud_model.gd`, `src/ui/hud.gd`, `src/world/carry_view.gd` | Trage mit Waren |
| `src/world/factory_link.gd` | Markt-Store als E-Ziel (falls Kind-Liste `:17` greift) |
| `src/main.gd` | ≤ 10 Zeilen: `intake_fed` → Floating-Text |
| `data/balance.json` | **nur** `factory3.parts` (neuer Eintrag `sell_point` am Ende) |
| `tools/screenshot_tasks.gd`, `tools/smoke_factory.gd`, `tools/factory_chain.gd` (nur ergänzen) | Zustände, Smoke verkauft über Verkaufsstelle |
| Tests: `test_interaction.gd`, `test_hand_log_commands.gd`, `test_factory_sim*.gd`, `test_factory_session.gd`, `test_defs_factory3.gd`, `test_factory_tasks.gd`, `test_works_card_model.gd`, `test_factory_plan.gd`, `test_factory_oracle.gd`, `test_hud_model.gd`, neu `test_factory_carry.gd` (falls nicht vorhanden) | |
| `docs/HOLZWIRTSCHAFT.md` | nur 4.3, 5.2, 7.8 |

### 2.3 Tests (GUT, `src/core`)
- `test_factory_sim`: Markt-Store nimmt Bretter vom Band, Ereignis `sale`, Bestand bleibt 0;
  `store_add` an Markt-Store verkauft.
- `test_factory_session`: Annahme → Säge → Lager → Verkaufsstelle **ohne Heizwerk, ohne Lkw**,
  Zulauf per `factory_insert`; nach 120 s `capital` gestiegen, `sold(planks) > 0`.
- `test_defs_factory3`: `market` nur bei `storage`, unbekannter Markt → Fehler.
- `test_interaction`: Lager mit Brettern, Spieler trägt Bretter, Platz frei → Aktion `WORKS_TAKE`
  (Regression F7.1); Trage voll → `WORKS_INSERT`; Holzankauf mit nur Brettern → `SELL` mit Anzahl
  und Geld (Regression F7.2).
- `test_hand_log_commands`: `sale_preview` zählt Waren; Wert = `FactoryCarry.sell`-Ergebnis.
- `test_factory_tasks`: neun Stufen; Verkaufsstelle zählt nicht als Lager; Schritt 8 offen ohne
  Kante Lager → Markt-Store; Pfeilziele 8/9.
- `test_works_card_model`: Zulauf-Zeilen (mit/ohne Abholer, Zähler aus `offer`/`insert`).
- `test_factory_oracle`: Zelle mit Verkaufsstelle ± 3 %.

### 2.4 Screenshots (`SHOTS="verkauf_*,annahme_*,aufgaben_*,einlegen_*,werk_handbetrieb"`)
Neu über `screenshot_tasks.gd` (`--hand=aufgabe:<spec>`): `verkauf_station` (Kette mit
Verkaufsstelle, Geld-Floating), `verkauf_lager_take` (Prompt „Entnehmen“, HUD-Trage, Bretter auf
der Trage), `verkauf_haendler_bretter` (Holzankauf-Prompt mit Brettern), `aufgaben_verkauf`
(Schritt 8 mit Wie-Zeile und Pfeil), `annahme_info` (Werks-Karte Annahme mit Zulauf),
`annahme_lieferung` (+n Stämme an der Annahme). Neu rendern: `aufgaben_*`, `einlegen_annahme`,
`werk_handbetrieb`.

### 2.5 Abnahme
- [ ] Verkaufsstelle baubar (Q-Menü Logistik), per Band am Lager/Sägewerk; Geld kommt ohne Zutun.
- [ ] Am Lager nimmt E Bretter (sichtbar auf der Trage + HUD), erneutes E nimmt weiter statt
      zurückzulegen; am Holzankauf verkauft E die Bretter.
- [ ] Annahme erklärt Herkunft (Karte, Prompt, Lieferhinweis); ohne Abholer klarer Hinweis „tragen“.
- [ ] Aufgabenliste 9 Schritte, je mit Wie-Zeile; Pfeil führt bis zur Verkaufsstelle; Liste
      endet erst nach echtem Verkauf.
- [ ] W6 ± 3 %, Simulator-Standardlauf grün; Smoke verkauft über die Verkaufsstelle.
- [ ] `scripts/verify.sh` grün, Screenshots angesehen.

---

## 3. Paket K2 – Bänder mit Auto-Pfad (`kette-2-baender`)

### 3.1 Lösung
- **Neuer Kern `src/core/belt_router.gd`** (`BeltRouter`, RefCounted, deterministisch, ganzzahlig):
  A* auf dem Zellraster einer Ebene, Zustand (Zelle, Richtung), Kosten 10 je Feld + 4 je Kurve,
  feste Tie-Break-Reihenfolge (Richtungen in `FactoryCommands3.DIRS`-Reihenfolge, dann Zelle
  lexikografisch). Start-/Endrichtung erzwungen (`dir0`, `dir_end`, U-Bögen erlaubt), Hindernis =
  `map.part_at` auf der Ebene oder Bauland-Ablehnung über `FactoryMap.can_place` mit `LandCtx`
  (zu teuer zählt **nicht** als Hindernis). Grenze `fd.max_belt_path` und Suchbudget (z. B. 4000
  Knoten) → sonst `NO_PATH`. Ebenenwechsel bleiben beim bisherigen L-Pfad (Fallback), wenn
  `a.z != b.z`.
- `factory_build.gd`: `plan_belt_ex` bekommt optional `cells: Array[Vector2i]` (statt
  `_l_path`); neuer Aufrufer `plan_belt_auto(...)` = Router + `plan_belt_ex`. Brücken über
  gekreuzte Bänder bleiben nur im L-Fallback; der Router weicht aus.
- **Befehl:** `GameCommand.f3_belt(..., corner)` bekommt `corner = 2` = „Auto“ (flaches Argument,
  keine neue Konstante im Spielstand; Koop: beide Seiten rechnen denselben Pfad). Alte Werte 0/1
  unverändert (Strg schaltet Auto → erst x → erst z).
- `BuildPreview.belt` (`build_preview.gd:189-252`): zuerst Auto, bei Fehlschlag L-Varianten;
  `Result` erhält `bad_index` (erste ungültige Zelle) für die Vorschau.
- **Einrasten** `BuildPick.port_snap` (`build_pick.gd:236-261`): (a) liegt das Zielfeld **vor**
  einem freien Port (Außenzelle eines Ports eines Nachbarteils), rastet es an diesem Port ein;
  (b) sonst bester freier Port im Umkreis 1 Feld; (c) belegtes Außenfeld mit offenem Bandende
  zählt als Anschluss (übergibt an `BuildBeltLink`).
- `build_belt_link.gd`: nutzt bei Start/Ende auf Bandstück ebenfalls den Router.
- `build_ghost_view.gd`: Zellen bis `bad_index` grün, ab dort rot, Pfosten an `bad_index`;
  eingerasteter Port pulsiert (Farben `COLOR_IN`/`COLOR_OUT`).
- Schild-Text: „Auto-Weg · Strg: Ecke wählen“ (neue Keys nach `BUILD_KEY_EXIT`).

### 3.2 Dateien (Besitz K2, exklusiv)
`src/core/belt_router.gd` **neu**, `src/core/factory_build.gd`, `src/core/factory_build_cmds.gd`,
`src/core/build_preview.gd`, `src/core/build_pick.gd`, `src/core/build_belt_link.gd`,
`src/core/build_tool.gd`, `src/core/build_text.gd` (nur neue Gründe/Hinweis-Keys),
`src/world/build_ghost_view.gd`, `tools/screenshot_build.gd`, Tests `test_belt_router.gd` **neu**,
`test_factory_build*.gd`, `test_build_preview.gd`, `test_build_pick.gd`, `test_build_belt_link.gd`,
`test_build_tool.gd`; `docs/HOLZWIRTSCHAFT.md` nur 7.4.
**Nicht anfassen:** alles aus K1 (insb. `factory_sim*`, `interaction.gd`, `balance.json`).

### 3.3 Tests (GUT)
- `test_belt_router`: gerade, eine Kurve, U-Bogen bei gegenläufigem Port, Umweg um 2×2-Maschine,
  Umweg um bestehendes Band, kein Weg (eingemauert) → `NO_PATH`, Länge > `max_belt_path` →
  `TOO_LONG`, Determinismus (zweimal gleich, Reihenfolge der Teile egal), Budget-Abbruch.
- `test_build_pick`: Ziel auf Außenzelle eines Eingangs → `ok`, Richtung in den Port; Ziel neben
  Maschine (1 Feld) → nächster freier Port.
- `test_build_preview`: Säge-Ausgang Süd → Lager im Norden verbindet (vorher `NO_PATH`); rote
  Vorschau mit `bad_index`; Preis = Felder × Bandpreis.
- `test_factory_build`: `f3_belt` mit `corner = 2` auf zwei Sitzungen → gleicher Digest (Koop).
- Netz-Probe: nach dem Setzen existiert Kante Säge → Lager (`FactoryNet.segment_from`).

### 3.4 Screenshots (`SHOTS="bau_band_*"`)
Neu: `bau_band_auto_u` (U-Bogen vom Südausgang zum Lager im Norden), `bau_band_auto_umweg`
(um eine Maschine herum), `bau_band_auto_rot` (eingemauert, rot ab Zelle k, Pfosten),
`bau_band_port_snap` (Ziel vor dem Eingang, Port pulsiert). Neu rendern: `bau_band_klick`,
`bau_band_kurve`, `bau_band_zusammenfuehrung`, `bau_band_ziehen`.

### 3.5 Abnahme
- [ ] Klick Anfang, Klick Ende: Band findet den Weg mit Kurven/U-Bögen selbst, Vorschau grün/rot
      mit Stelle des Problems.
- [ ] Zielen auf das Feld vor einem Port verbindet zuverlässig; Säge → Lager in jeder Lage.
- [ ] Koop-Digest gleich; Undo nimmt den ganzen Zug zurück.
- [ ] `scripts/verify.sh` grün, Screenshots angesehen.

---

## 4. Paket K3 – Sägewerk läuft, Figuren fällen (`kette-3-leben`)

### 4.1 Lösung F6 (nur „Maschine läuft“)
- Neuer Kern `src/core/factory_anim_pick.gd` (rein): wählt aus Teilen mit Status `ST_RUN` **oder
  `ST_THROTTLED`** die nächsten N (Standard 6, ≤ 50 m) mit animierbarem Modell; Tempo 1,0 bzw.
  `ph/1024` (Handbetrieb 0,5).
- Neue Ansicht `src/world/factory_anim_view.gd`: Pool instanziierter `glb`-Szenen (Toon wie
  `machine_extras_view.gd:215-235`), spielt `work` in Schleife mit `speed_scale`; das Teil wird im
  MultiMesh ausgeblendet (`factory_parts_view.gd`: neue Methode `set_hidden(ids)`, Instanz auf
  Null-Skala). Bei Stillstand Rückgabe an den Pool → statisches Modell, `idle`.
- Fehlt `work` im Modell (oder dreht es das Blatt nicht – Agent prüft `sawmill.glb` zuerst),
  Ersatz: Scheibe am Pivot `saw_blade` dreht prozedural (Pivot aus dem Manifest).
- `factory_fx_view.gd`: Sägemehl-Partikel am Empty `out_main` (eigene kleine Partikelquelle,
  zählt nicht gegen `MAX_SMOKE`), Rauch-/Effektbedingung `ST_RUN or ST_THROTTLED`; Lampe im
  Handbetrieb **grün blinkend** statt blau (`STATUS_COLORS[ST_THROTTLED]` nur bei Strommangel blau).
- `factory_world.gd`: Ansicht einhängen (≤ 5 Zeilen).

### 4.2 Lösung F9 (Kopplung Figur ↔ gefällter Baum, nur Darstellung, kein Spielstand)
Prinzip: **Was die Sim im Blick des Spielers fällt, fällt durch eine Figur.** Die Sim bleibt
Autorität über die Zahl (`f`), die Darstellung bestimmt, **welcher** Baum in Sichtweite fällt.
1. **Diagnose zuerst** (Schritt 1): Zähler je Zustand (`working_count`, `held_count`,
   `blocked_count` gibt es, `crew_view.gd:275-293`; neu `no_target_count`, `waiting_due_count`)
   in einer Screenshot-Zeile/Log ausgeben; Zweig aus 1.F9.4 benennen und im Bericht melden.
2. Neuer Kern `src/core/crew_fell_queue.gd` (`CrewFellQueue`, rein): rang-sortierte Baumliste
   für den Sichtkreis (Spieler-Front, Radius `VIEW_R` ≈ 120 m, gebaut wie `ClaimCache`);
   `advance(f)` liefert neu fällige Bäume (Rang zwischen altem und neuem `f`) als **wartend**;
   `take_nearest(pos, taken)` gibt einer Figur den nächsten wartenden Baum; Obergrenze
   `MAX_PENDING` (z. B. 48) und Höchstwartezeit `MAX_WAIT_S` (z. B. 25 s) → Überlauf.
3. `src/world/crew_pending.gd` **neu** (crew_view.gd steht bei 990 Zeilen): zeichnet wartende
   Bäume (ein MultiMesh, Mesh wie `_hold`, `crew_view.gd:687-711`) und reserviert sie im Streamer
   (`set_reserved`), damit sie trotz `rank < f` stehen bleiben; Überlauf fällt per
   `effects.fall_tree` ohne Figur (selten, gezählt).
4. `CrewPlan.claim` (`crew_plan.gd:317-371`): neuer Parameter `pending` → **wartende Bäume
   zuerst** (sie sind fällig, die Figur fällt nach `min_cycles` sofort); erst ohne wartende der
   bisherige Weg (nächster Rang, Figur arbeitet vor).
5. Shader `asset_meshes.gd:73-80`: Im Sichtkreis kein Selbst-Kippen mehr (`prog → 1`, sofort
   weg, weil die Figur bzw. `crew_pending` den Baum zeichnet); außerhalb wie bisher. Uniform
   `crew_zone_*` bekommt den Sichtkreis statt 50-m-Zonen (`crew_view._publish_zones`).
6. Einsatzstellen: `sites` liegen schon an der Front Richtung Spieler; Spawnpunkt einer Figur ohne
   Ziel = nächster wartender Baum statt Sammelpunkt (`_spawn_point`), damit keine Gruppe steht.
7. Hohe Stufen (Rate ≫ Figurenleistung): Überlauf-Fälle laufen wie heute als Welle (Frage 4).

### 4.3 Schritte
1. Diagnose (F9.1) + Bericht. 2. `CrewFellQueue` mit Tests. 3. Claim + crew_pending + Shader.
4. `factory_anim_pick` + Ansicht + Lampe/Sägemehl. 5. Screenshots, `verify.sh`, Commit, Push.

### 4.4 Dateien (Besitz K3, exklusiv)
`src/core/crew_fell_queue.gd` **neu**, `src/core/factory_anim_pick.gd` **neu**,
`src/core/crew_plan.gd`, `src/core/claim_cache.gd` (falls Liste geteilt wird),
`src/world/crew_view.gd` (nur Einhängung, ≤ 10 Zeilen netto), `src/world/crew_pending.gd` **neu**,
`src/world/asset_meshes.gd` (nur `fall_zone`), `src/world/forest_wave.gd` (falls nötig),
`src/world/factory_anim_view.gd` **neu**, `src/world/factory_fx_view.gd`,
`src/world/factory_parts_view.gd`, `src/world/factory_world.gd`, `tools/screenshot_anim.gd` **neu**,
`tools/screenshot_hand.gd` (nur je ein Zweig `"anim"` direkt nach den `"platz"`-Zweigen,
heute `:50` und `:132`), Tests `test_crew_fell_queue.gd` **neu**, `test_factory_anim_pick.gd`
**neu**, `test_crew_plan.gd`, `test_crew_task.gd`, `test_claim_cache.gd`; `docs/HOLZWIRTSCHAFT.md`
nur 10.2. **Nicht anfassen:** K1-/K2-Dateien, `game_world.gd` (976 Zeilen), `balance.json`.

### 4.5 Tests (GUT)
- `test_crew_fell_queue`: `advance` liefert genau die Bäume mit Rang in `[f_alt, f_neu)` im
  Kreis; außerhalb nichts; `take_nearest` exklusiv; Obergrenze und Wartezeit → Überlauf-Liste;
  Sprung (Laden/Offline, Fenster 0) → keine Warteliste.
- `test_crew_plan`: mit wartenden Bäumen nimmt `claim` einen wartenden (Rang < f); ohne wie bisher.
- `test_crew_task`: fälliger Baum fällt nach `min_cycles` (kein Warten).
- `test_factory_anim_pick`: `ST_THROTTLED` zählt als laufend (Tempo 0,5), `ST_OUT_FULL` nicht,
  höchstens N, die nächsten zuerst.

### 4.6 Screenshots (`SHOTS="werk_saege_*,crew_kopplung_*,crew_tageloehner,crew_baumfall,tier_termiten"`)
Neu (`--hand=anim:<spec>` bzw. bestehende `--crew/--watch`): `werk_saege_laeuft` (Handbetrieb,
Blatt in Arbeitsstellung, Sägemehl, Lampe grün), `werk_saege_steht` (Annahme leer: kein Sägemehl),
`crew_kopplung_p1` (`--felled=3000 --bought=p1:12 --pose=front --crew=18 --watch=termite,…`:
Figuren an fallenden Bäumen, keine Gruppe), `crew_kopplung_p5` (Tagelöhner). Neu rendern:
`crew_tageloehner`, `crew_baumfall`, `tier_termiten`, `werk_saege_baender`, `werk_handbetrieb`.

### 4.7 Abnahme
- [ ] Laufendes Sägewerk (auch Handbetrieb) sichtbar in Betrieb: Blatt/Animation, Sägemehl,
      grüne Lampe; steht es, ist alles still.
- [ ] Im Sichtkreis fällt kein Baum ohne Figur daneben (Stufen P1–P5); keine untätige Gruppe
      (Diagnose-Zähler `no_target` ≈ 0 nach 30 s).
- [ ] Frame-Budget: `benchmark`-Zahlen nicht schlechter als 5 % (CI-Vollauf).
- [ ] `scripts/verify.sh` grün, Screenshots angesehen.

---

## 5. Gemeinsame Dateien und Merge

| Datei | K1 | K2 | K3 |
|---|---|---|---|
| `data/i18n/strings.csv` | neue Zeilen direkt nach `TASK_DISMISS` (heute 1346) und nach `PART_TRUCK_STATION_DESC` (1386); ändert `TASK_STEP_8` | neue Zeilen direkt nach `BUILD_KEY_EXIT` (1247) | keine (sonst nach `CARD_CLOSE`, 1330) |
| `tools/screenshot_suite.sh` | Block nach `werk_handbetrieb` (381) | Block nach `bau_band_zusammenfuehrung` (459) | Block nach `crew_widerstand` (206) |
| `docs/HOLZWIRTSCHAFT.md` | 4.3, 5.2, 7.8 | 7.4 | 10.2 |
| `docs/PLAN.md` | keiner – Änderungslog-Text im Bericht, Koordinator trägt ein | | |

Regeln wie `PLAN_FABRIK_UMBAU.md` 5.1: Anker am Stand `3096389`, neue Zeilen direkt hinter dem
Anker; keine Datei über 1000 Zeilen (`crew_view.gd` 990, `game_world.gd` 976, `game_session.gd`
972, `defs.gd` 996 → neue Logik in neue Dateien); statische Typisierung; DE/EN je Sprache neu
geschrieben, keine Emojis; Branch: `verify.sh` grün + eigene `SHOTS`, Push ohne Force, kein PR.

**Merge-Reihenfolge:** **K1 → K2 → K3.** K1 ändert Defs/Sim/`balance.json` (Simulator-Grundlage);
K2 ist reine Bau-Bedienung und profitiert von der Verkaufsstelle in Screenshots; K3 ist reine
Darstellung und kommt zuletzt, damit der CI-Vollauf (Benchmark, alle Screenshots) den Endstand
misst. Danach `VERIFY_FULL=1` (CI) und exe (Skill `integrieren`).

**Änderungslog `docs/PLAN.md` (Koordinator, vor Start):** „2026-12-03 Playtest-Plan Erste Kette:
baubare Verkaufsstelle (Store mit Markt, Geld automatisch, ohne Lkw), Lager-E entnimmt, Holzankauf
kauft Bretter; Bänder mit Auto-Pfad (A*, Port-Einrasten vor dem Port); Annahme erklärt Zulauf;
Sägewerk-Betriebsanimation; Crews fällen die fälligen Bäume im Sichtkreis selbst (Abweichung von
`crew_task.gd`-Prinzip „Crew folgt“, Grund F9). Kein SAVE_VERSION-Wechsel.“

---

## 6. Phase 2 (Skizze, nicht ausgeplant)

**F2 Fahrzeuge, HR-Tafel, Kollision.** Rückezüge (`hauler_view.gd`, Ziel seit Paket C der
Holzankauf) bekommen Ziele über eine **HR-Tafel** (neuer Kern `staff_assign` + UI-Tafel, Einträge
„frei / Fällgebiet / Annahme Nr. n / Verkauf“, Spielstand-Feld → `SAVE_VERSION` 10 mit Migration);
neue Einheiten starten „frei“. Ziel „Annahme“ macht F5 sichtbar (Lkw fährt hin, lädt schnell ab).
Kollision: Reservierung von Anfahrplätzen (ein Fahrzeug je Platz, sonst warten in einer Schlange),
Menschen als Hindernis in der vorhandenen `CrewSpread.vehicle_obstacles`-Logik umgekehrt
(Fahrzeug bremst vor Person); Ladung sichtbar als Stapel (`lot_rank*.glb`).

**F1 Unbekanntes Haus.** Nicht eindeutig ohne Bild zuzuordnen. Kandidaten am Spawn:
(1) Laden „Gebr. Ast“ `assets/models/merchant/merchant_shop.glb` (`trade_site.gd:14`, „offener
Verkaufsstand mit Tresen“, Kollision nur über `TradeSite.walls()`/`SHOP_COLS`, für Figuren/Fahrzeuge
nicht wirksam); (2) Mobiler Verkaufsstand `StandModel` (`stand_model.gd`, rot/cremefarben gestreifte
Markise, Kisten, Schild, ohne Kollision; erscheint nach `place_stand`, `trade_site.gd:274-287`);
(3) Holzankauf `assets/models/yard/trader_stand.glb` (`hand_log_view.gd:11,71`). Vorgehen: im Spiel
F3-Debug „Pick → Knotenpfad“ (oder Screenshot mit `--pose` an die Stelle und Knotenliste im Log),
dann entfernen bzw. Kollision nachrüsten. Achtung: Ist es (1), wäre „entfernen“ der Laden selbst
(Frage 5).

**F3 Altstadt.** Das früher generierte Kit liegt vollständig in **`assets/models/oldtown/`**
(Commits `eecd418` „Altstadt-Kit: Fachwerkhäuser, Wahrzeichen, krumme Gassen (CC0)“, `88e4826`,
`210d0a3` – Export bis zum Einbau ausgeschlossen): `oldtown_house_01..10`, `_san_01/02` je mit
`_open`-Innenraum und `_far`, `oldtown_tavern(_open)`, `oldtown_townhall`, `oldtown_chapel`,
`oldtown_gate`, `oldtown_fountain`, `oldtown_wall_8m`, Gassen `lane_*`, Plätze `plaza_*`, Stände
`oldtown_stall_*`, Props (`prop_barrel`, `prop_crate`, Laternen, Katzen), `manifest.json` mit
walk-Schema wie das Interior-Kit. Einbau: `settlement.gd` (baut heute `assets/models/town/` als
Raster) auf ein Altstadt-Layout umstellen, Gym (`gym_hall.gd`) und Kantine in Altstadt-Häuser mit
`_open`-Innenraum, Export-Ausschluss aufheben, `docs/CREDITS.md` prüfen.

---

## 7. Offene Fragen an den User
1. **Verkaufsstelle:** Name (Vorschlag „Direktvertrieb“/„Sales dock“) und Preis: gleich dem
   Lkw-Verkauf beim Holzankauf, oder Abschlag (z. B. 80 %), damit Tragen/Lkw lohnend bleiben?
2. **Modell:** bis zum eigenen Blender-Modell die Verladestation umgetönt nutzen, oder erst
   Referenzbild-Prompts + Blender-Modell (verzögert K1)?
3. **Lager-E:** E = Entnehmen; „Waren ins Lager einlegen“ dann nur bei voller Trage bzw. leerem
   Lager – oder ganz weglassen?
4. **F9 bei hohen Stufen:** Wenn die Rate die Figuren übersteigt (P8+), dürfen überzählige Bäume
   ohne Figur fallen (wie heute) – einverstanden?
5. **F1:** Ist das Haus der Laden, in dem du einkaufst („Gebr. Ast“), oder ein Stand daneben
   (Screenshot 4 genügt)? Danach entfernen oder nur Kollision nachrüsten.

## User-Entscheidungen 2026-12-04 (verbindlich für K1–K4)
- Umfang dieser Runde: K1–K3 und danach K4 (Phase 2 ohne Altstadt/HR-Tafel): F1 Haus ganz entfernen
  (falls es der Laden „Gebr. Ast“ ist: Laden bleibt, bekommt Kollision), F2 Rückezüge stauen/überlappen nicht,
  fahren nicht durch Menschen (warten oder außen herum, einfachste Lösung), laden voll, Abladen schnell.
- Verkaufsstelle: voller Marktpreis, vorerst umgefärbtes Modell der Verladestation.
- Lager: **E nimmt, F legt ein** (Prompt zeigt beide).
- Bäume: **optisch bündeln** – ein sichtbarer (größerer) Baum steht für viele Zählbäume, Faktor wächst mit
  der Produktionsrate, sodass die Figuren jeden sichtbaren Baum selbst fällen. 390 Mrd. bleibt, kein Neu-Balancing.
  Ersetzt die Frage „überzählige Bäume ohne Figur“.
- Tokens sparen: Sonnet für Umsetzung, Opus nur für Blender, verify-Standardlauf, eine exe am Ende.
- Referenzbilder (User erzeugt): Erste-Kette-Maschinen, Produzenten-Figuren, Fahrzeuge, Spawn-Gebäude.

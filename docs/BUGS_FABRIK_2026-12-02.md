# Fehlerbericht Fabrikbau und Playtest 2026-12-02

Nur Befunde und Ursachen, keine Reparatur, kein Commit. Grundlage ist `integration/next` auf Stand
`ef130c2` (Worktree, losgelöst ausgecheckt). Der Branch steht inzwischen auf `ac0f3eb`; die drei
neuen Commits ändern nur `src/core/crew_plan.gd` (Termiten) und die Export-Ausschlüsse, also nichts
an den Befunden hier.

**Wie geprüft wurde**

- **Gemessen (headless):** Diagnose-Skript mit `GameSession` + `BuildTool` (dieselben Befehle wie der
  Bau-Modus) für die Abläufe A bis G unten, und ein GUT-Probelauf mit der echten Hauptszene
  (`scenes/main.tscn`, `BuildMode`, `BuildUi`, Fadenkreuz-Strahl, Taste E). Die Skripte lagen unter
  `build/diag/` und sind wieder gelöscht; `git status` ist leer.
- **Aus dem Code geschlossen:** alles, was nicht ausdrücklich als gemessen markiert ist.
- **Nicht geprüft:** die exe selbst und alles Sichtbare (Modelle, Ghost-Optik). `scripts/verify.sh`
  lief nicht, weil nichts geändert wurde.
- Befunde 6 bis 8 stammen von zwei Unter-Agenten. Befund 6 stützt sich auf die Telemetrie des
  Playtests und einen Headless-Lauf, Befunde 7 und 8 nur auf Code (dort kam kein Lauf zustande).

## Übersicht

| Nr. | Befund | Schwere | Kern der Ursache |
|---|---|---|---|
| 3 | Sägewerk nimmt kein Holz | **kritisch** | Sägewerk hat keinen Strom; das Heizwerk lässt sich im Spiel nicht anheizen (`factory_insert` hat keinen Aufrufer) |
| 1 | Reihenfolge unklar, Tutorial hilft nicht | **hoch** | Tutorial verschweigt Strom/Anheizen, hängt in Schritt 2, endet beim Setzen des Lagers; kein Hinweis auf Taste B |
| 5 | Auf Fundamenten nichts baubar | **hoch** | Ebene bleibt 0, Strahl ignoriert Fundamente, Meldung „Plot already allocated“ |
| 2 | Info zeigt immer „Sawmill“ | mittel | Das Schild am Fadenkreuz zeigt das gewählte Bauteil, nicht das anvisierte; die Werks-Karte (E) ist korrekt |
| 4 | Bänder an Ecken | mittel | Zwei Züge über Eck verbinden nicht, kein T-Stück, Fehlmeldung beim Zielen auf ein Teil |
| 6 | Mitarbeiter zu stark | mittel (Balancing) | Lauf mit Debug-Geld; P9/P10 mit ×49/×75 Rate je Stufe |
| 8 | Dorf nur auf der Karte | mittel | Marker gehört zu einem nie gebauten „Flussdorf“; die echte Siedlung hat keinen Marker |
| 7 | Gebäude am Spawn ohne Sinn | niedrig | Reine Kulisse aus `SiteKeepout.BUILDINGS` |
| 9 | Weitere Stolpersteine | gemischt | siehe Abschnitt 9 |

---

## 3. Holz kommt am Sägewerk an, das Sägewerk nimmt es nicht (kritisch)

**Symptom:** Stämme laufen übers Band bis vor das Sägewerk und bleiben liegen.

**Ursache (gemessen):** Das Sägewerk steht auf „no power“. Es nimmt genau ein Los an und startet
dann nie, das Band staut sich dahinter. Port, Rezept und Annahme sind in Ordnung: Das Rezept `saw`
wird beim Setzen automatisch gewählt, und mit Strom läuft die Kette (Ablauf E: 4 Bretter im Lager
nach 60 s).

- Ablauf A (genau nach den Tutorial-Markern: Annahme, Sägewerk, Heizwerk, Lager) und Ablauf C
  (zusätzlich Band vom Späne-Ausgang zum Heizwerk): nach 60 s `sawmill status=no_power`,
  `contents={log: 1}`, Lager leer.
- Henne-Ei: Das Heizwerk brennt nur, was am Eingang ankommt (`src/core/factory_sim.gd:675-681`).
  Laut Tutorial kommen dort die Späne des Sägewerks an, die es ohne Strom nie gibt.
- Der vorgesehene Ausweg ist das Anheizen von Hand: `docs/HOLZWIRTSCHAFT.md:25` und `:656`
  („der Spieler legt Stämme per E von Hand aufs Band oder in eine Maschine“, `factory_insert`).
  Der Befehl ist im Kern fertig (`src/core/factory_commands3.gd:31`, `:94`), **aber im Spiel
  schickt ihn niemand:** `GameCommand.factory_insert` wird nur in `tools/factory_chain.gd:124`
  (`ignite`) und `test/unit/test_commands.gd:96` benutzt. `src/core/interaction.gd:341-353`
  kennt für Werksteile nur „Entnehmen“ (`WORKS_TAKE`), kein Einlegen.
- Darum fällt es in Tests und Screenshots nicht auf: `test/unit/test_factory_session.gd:27-31` und
  `tools/screenshot_build.gd:198-203` rufen `FactoryChain.ignite` auf.
- Einziger Weg, der im Spiel heute funktioniert (Ablauf D3, gemessen): ein Band von einem
  Seitenausgang der **Annahme** zum Heizwerk, das dann Stämme verbrennt (`fuels` enthält `log`,
  `data/balance.json` `factory3.parts.power_wood`). Nach 120 s 4 Bretter, nach 12 min 18. Das sagt
  dem Spieler niemand.

**Zur Meldung „irgendwas mit Planks“ (geschlossen, nicht am Bildschirm gesehen):** zwei Kandidaten.

1. Das Schild am Fadenkreuz. Mit gewähltem Sägewerk zeigt es beim Blick auf jedes Teil
   `Sawmill · $58.2 – Sawmill no. 2 · Plot already allocated (50, -38) · Recipe: Saw planks` mit
   rotem Kreuz (gemessen, siehe Befund 2).
2. Die Werks-Karte des Sägewerks: Zeile „Planks 0/min“ gegen Soll in Akzentfarbe
   (`src/ui/works_card.gd:392-420`), darüber der Status „no power“.

Der eigentliche Grund steht nur klein da: Status „no power“ in der Karte, „Bottleneck: unpowered
machine“ im Bau-HUD (gemessen) und ein Ticker-Satz ohne Handlungsanweisung
(`TICKER_FACTORY_NO_POWER`, `data/i18n/strings.csv:1055`).

**Betroffene Tests/Screenshots:** `test_factory_session.gd`, `test_commands.gd`,
`test/unit/test_build_tool.gd` (kein Test deckt den Kaltstart ohne `ignite` ab);
`bau_tutorial`, `bau_werkskarte`, `werk_kraftwerk_rauch`.

**Fix-Richtung:** Einlegen per E für Kraftwerk, Annahme und Maschine in `Interaction` und
`InteractControl` anschließen (Befehl existiert). Zusätzlich den Kaltstart ohne Handgriff möglich
machen oder im Tutorial zeigen, und „kein Strom“ am Teil selbst deutlich anzeigen.

---

## 1. Fabrikbau unverständlich, Tutorial hilft nicht (hoch)

**Symptom:** Der Spieler weiß nicht, was zuerst passieren muss.

**Ursachen:**

1. **Kein Hinweis auf den Bau-Modus.** Nach dem Kauf „Lumber“ sagt nichts „B drücken“. In
   `data/i18n/strings.csv` kommt die Taste B nur in der Legende des Bau-Modus vor
   (`BUILD_KEY_EXIT`, Zeile 1260). Tutorial und Marker gibt es erst **im** Bau-Modus
   (`src/ui/build_ui.gd:205-229`, `src/world/build_mode.gd:104-107`).
2. **Schritt 2 bleibt hängen (gemessen, Ablauf A).** `BuildTutorial.step` verlangt
   `count_type("belt") > 0` (`src/core/build_tutorial.gd:30`). An den Markern stoßen die Ports aber
   direkt aneinander (`COLUMN_STEP = 2`, Zeile 19), ein Band ist dort gar nicht nötig. Nach
   Annahme, Sägewerk und Heizwerk blieb der Schritt auf 2, und der Marker zeigte weiter „power_wood“
   auf das schon bebaute Feld (56, −38). Erst ein beliebiges gerades Band irgendwo schaltete weiter.
   Kurvenstücke (`belt_curve_l/r`) zählen nicht.
3. **Strom fehlt im Tutorial ganz.** Schritt 2 sagt nur „route the chip output to a wood-fired
   plant“ (`strings.csv:1268`). Dass das Heizwerk angeheizt werden muss und die Maschine in seinem
   Umkreis (40 m) stehen muss, steht nirgends. Mit genau dem Tutorial-Aufbau läuft nichts
   (Befund 3).
4. **Das Tutorial endet zu früh.** Sobald ein Lager steht, ist es `STEP_DONE`
   (`build_tutorial.gd:26-27`), egal ob etwas läuft. In Ablauf A stand am Ende „fertig“ bei
   `sawmill status=no_power`. Der Text von Schritt 3 („collect them with E, sell them at the trading
   post“) verschwindet damit genau in dem Moment, in dem er gebraucht würde.
5. **„Mit E am Lager holen“ geht im Bau-Modus nicht.** Dort öffnet E die Werks-Karte
   (`build_mode.gd:228-231`), und die Hinweise am Fadenkreuz sind ausgeblendet
   (`src/main.gd:670-673`). Entnehmen geht nur außerhalb des Bau-Modus; das sagt der Text nicht.
6. **Kein Schritt zum Zulauf.** Die Annahme bekommt Holz nur von den Abholern
   (`src/core/haul_sim.gd:235-240`). Von Hand getragene Stämme lassen sich nicht abgeben (Befund 3).
   Ohne Abholer bleibt die Annahme leer.
7. **Der Schritt hängt nur am Bestand, nicht am Zustand** (`build_tutorial.gd:1-8`): ob Ports
   verbunden sind, ob Strom da ist und ob Bretter ankommen, wird nie geprüft.

**Betroffene Tests/Screenshots:** kein eigener Test für `BuildTutorial`; `bau_tutorial`.

**Fix-Richtung:** Schritte am echten Zustand festmachen (Annahme steht, Sägewerk angeschlossen,
Strom da, erstes Brett im Lager, erstes Brett verkauft) und Strom/Anheizen als eigenen Schritt
aufnehmen. Dazu ein Hinweis außerhalb des Bau-Modus nach dem Kauf „Lumber“.

---

## 5. Fundamente lassen sich setzen, darauf aber nichts bauen (hoch)

**Symptom:** Auf dem Fundament wird jedes Bauteil abgelehnt.

**Ursache (gemessen, Ablauf F):**

- Fundamente stehen auf Ebene 1 (`src/core/build_tool.gd:168-175`), alles andere startet auf
  Ebene 0 (`tool.lvl = 0`). Ein Sägewerk auf einem Fundamentfeld mit Ebene 0 ergibt
  `reason=occupied`, im Spiel „Plot already allocated“. Die Regel steht in
  `src/core/factory_map.gd:530-533` (`_stack_blocked`: Boden-Teil unter einem Fundament der
  Ebene 1).
- Nach Umschalt+Mausrad (`build_tool.gd:207-210`) auf Ebene 1 klappte dasselbe Sägewerk sofort.
  Diese Bedienung steht nicht in der Tastenhilfe (`src/ui/build_ui.gd:15-25`), nur in der Doku.
- Die Ebene folgt dem Blick nicht. Der Strahl trifft das Gelände auf der Höhe der gewählten Ebene
  (`src/world/build_mode.gd:156-158`), Fundamente werden beim Zielen übersprungen
  (`src/core/build_pick.gd:126-140`, `skip_foundations = true`). Das widerspricht
  `docs/HOLZWIRTSCHAFT.md` 7.3 („Strahl gegen Gelände/Fundamente“).
- Folgefehler auf Ebene 1: Ragt ein 2 × 2-Teil über die Platte hinaus, kommt `NO_LAND`
  (`factory_map.gd:553-556`) mit dem Text „Site not yet developed – forest still present“, der dort
  nicht passt (geschlossen).

**Betroffene Tests/Screenshots:** `test_build_tool.gd:263-279` prüft nur das Setzen der Platten;
ein Test „Teil auf Fundament per Fadenkreuz“ fehlt. `bau_fundamente`, `bau_etagen`, `bau_rampe`.

**Fix-Richtung:** Trifft der Strahl ein Fundament, die Ebene automatisch auf dessen Oberkante
setzen. Eigene Meldungen für „hier steht ein Fundament, Ebene wechseln“ und „Fundament fehlt
darunter“, und Umschalt+Rad in die Legende.

---

## 2. Info-Fenster zeigt immer „Sawmill“ (mittel)

**Symptom:** Beim Blick auf die Annahme steht „Sawmill“, beim Sägewerk ebenso, es ändert sich nicht.

**Ursache (gemessen in der echten Szene):** Das ist das Schild am Fadenkreuz (`BuildTag`), nicht
die Werks-Karte. Es beschreibt immer das **in der Hotbar gewählte** Bauteil und nie das anvisierte:
`src/ui/build_ui.gd:218` übergibt `tool.preview`, Titel und Preis kommen aus `pv.type`
(`src/ui/build_tag.gd:101-103`, `:126-135`), dazu `Recipe: …` (`:156-160`).

Messwerte mit gewähltem Sägewerk:

| Blick auf | `hover_id` | Schild |
|---|---|---|
| Annahme | intake | `Sawmill · $58.2 – Sawmill no. 2 · Plot already allocated (50, -40) · Recipe: Saw planks` |
| Sägewerk | sawmill | `Sawmill · $58.2 – Sawmill no. 2 · Plot already allocated (50, -38) · Recipe: Saw planks` |
| Lager | storage_s | `Sawmill · $58.2 – Sawmill no. 2 · Plot already allocated (50, -35) · Recipe: Saw planks` |

**Die Werks-Karte ist in Ordnung (gemessen):** E auf die Annahme öffnet `type=intake`, auf das
Sägewerk `type=sawmill`, auf das Lager `type=storage_s`; ein zweites E schließt sie wieder. Das
anvisierte Teil wird also richtig erkannt (`build_mode.gd:163-166`), nur nirgends benannt.

**Nebenbefund (gemessen):** Bei flachem Blick (Neigung −0,1 rad) über ein Teil hinweg landet das
Zielfeld 12 m dahinter auf dem Boden (Feld 56 statt 50), weil Teile nur für Bänder und Abriss als
Ziel zählen (`build_mode.gd:169-176`). Der Ghost steht dann hinter der Maschine.

**Betroffene Tests/Screenshots:** kein Test für `BuildTag` gegen ein anvisiertes Teil;
`bau_ghost_ungueltig`, `bau_hotbar`.

**Fix-Richtung:** Liegt ein Teil im Fadenkreuz, dessen Namen und Status zeigen („Log intake no. 1 ·
E: works card“) und die Platzier-Vorschau zurücknehmen.

---

## 4. Förderbänder an Ecken, Bedienung beim Verbinden (mittel)

**Symptom:** Bänder verbinden sich an Ecken nicht sauber, die Bedienung ist unklar.

**Ursachen (gemessen, Abläufe G und G2):**

1. **Zwei Züge über Eck verbinden nicht.** Zug 1 gerade (60, −38) → (64, −38), Zug 2 ab dem Feld
   seitlich neben dem Ende (64, −37) → (64, −34): zwei getrennte Segmente, keine Meldung. Das letzte
   gerade Stück wird nie zu einer Kurve. Kurven entstehen nur innerhalb **eines** Zugs
   (`FactoryBuild.plan_belt_ex`, aufgerufen in `src/core/build_preview.gd:181`).
2. **Start auf dem Endfeld eines Bands gibt einen Haken.** Der Zug rastet auf das Feld vor dem
   Ausgang (`BuildPick.port_snap`, `build_preview.gd:165`), läuft dann als L zum Ziel und endet mit
   einer Kurve plus einem Stummel zurück: `belt_curve_l(65,-34)`, `belt(64,-34) r1`. Logisch ein
   Segment, sichtbar ein Knick mit totem Ende.
3. **Kein T-Stück.** Ein Zug seitlich auf ein bestehendes Band ergibt `cannot_cross` („Crossing not
   permitted here“, `src/core/factory_build.gd:614-629`). Eine Zusammenführung wird nicht
   eingesetzt und nicht vorgeschlagen.
4. **Fehlmeldung vor dem Ziehen (gemessen in der echten Szene).** Mit gewähltem Band und Blick auf
   ein Teil steht am Schild `Belt · parts: 0 · tier 1 · complimentary · No route found – switch
   corner (Ctrl) or reroute`. Drücken und zum Zielteil ziehen funktioniert trotzdem (Abläufe B
   und C: Start und Ende rasten an den Ports ein). Der Spieler bekommt also „geht nicht“ gezeigt,
   bevor er den richtigen Handgriff überhaupt versucht.
5. **Einzelklicks richten sich nicht aus.** Drei einzeln geklickte Bänder nebeneinander ergeben
   drei Segmente, alle mit der Drehung des Werkzeugs (`src/core/build_tool.gd:339-345`).
6. **Die Bedienung steht nur im Zug-Schild** („Ctrl: switch corner · Wheel: level“,
   `src/ui/build_tag.gd:161-162`). Die Legende nennt weder Strg noch das Mausrad, und Port-Pfeile
   an bestehenden Teilen gibt es beim Zielen nicht.

Optisch sind Kurven in den vorhandenen Screenshots sauber (`werk_saege_baender`). Ob die exe das
genauso zeigt, ist nicht geprüft. Bandrampen, Lifte und Brücken fehlten in der exe wegen der
Export-Ausschlüsse; das ist mit `bf56694` schon behoben und nicht Teil dieses Berichts.

**Betroffene Tests/Screenshots:** `test_build_tool.gd:184-215` (L-Pfad in einem Zug),
`test/unit/test_factory_build.gd`; `bau_band_ziehen`.

**Fix-Richtung:** Beim Anschluss an ein offenes Bandende das Endstück in eine Kurve umwandeln und
bei seitlichem Auftreffen eine Zusammenführung einsetzen oder anbieten. Beim Zielen auf ein Teil
„Ziehen: Band ab hier“ statt „No route found“ zeigen.

---

## 6. Mitarbeiter viel zu stark (mittel, Balancing)

**Symptom:** Mit 2 bis 3 Käufen Millionen Bäume.

**Ursache (Telemetrie des Playtests + Headless-Lauf):** Im Core kein Formel- oder Einheitenfehler.
Der Lauf nutzte **Debug-Geld**. Quelle:
`%APPDATA%\Godot\app_userdata\KAHLSCHLAG\telemetry\telemetry_20261202_212306.csv` und
`savegame_slot1.json`, Sitzung 21:23 bis 22:29 (Annahme: das ist die Playtest-Sitzung, es ist die
einzige lange des Tages).

- Bei 3712 s 21× Debug „money“ (×10 je Klick, `src/core/debug_tools.gd:212`) → 1,5e29 $, dann je
  eine Einheit P6 bis P9 in 34 s.
- P9 bei F = 70.260 gekauft, 15 s später 1,22 Mio. Dann 1× P10 → 5,68 Mio. Bäume/s.
- Kein `staff_hire` im Spielstand: Das M6-Personal war nicht beteiligt, gemeint sind die Produzenten
  P1 bis P10.

| Kauf (je 1 Einheit) | Kosten | Rate kumuliert (Bäume/s) | Zeit bis 1 Mio. |
|---|---|---|---|
| P1 | 200 $ | 0,05 | 231 Tage |
| P2 | 624 $ | 0,65 | 17,8 Tage |
| P3 | 16.560 $ | 3,95 | 70 h |
| P4 | 348.000 $ | 8,95 | 31 h |
| P5 | 4,1 Mio. $ | 22,87 | 12,1 h |
| P6 | 177 Mio. $ | 79,17 | 3,5 h |
| P7 | 1,93 Mrd. $ | 257,77 | 65 min |
| P8 | 49 Mrd. $ | 1.777,77 | 9,4 min |
| P9 | 1,56 Bio. $ | 76.777,77 | 13 s |
| P10 | 50,7 Bio. $ | 5.676.777,77 | 0,18 s |

Kosten aus `data/balance.json:136-209`; Raten bis P5 nachgemessen und deckungsgleich mit der
Telemetrie. Ohne Debug-Geld: 3× P1 bringen 0,15 Bäume/s; die Sim-CSV (Profil „normal“) erreicht
1 Mio. nach 6,3 h.

**Werte, die das Tempo treiben:**

1. `producers[p10].base_rate` 5,6e6 (×75 je Einheit gegenüber P9)
2. `producers[p9].base_rate` 75.000 (×49 gegenüber P8); die übrigen Sprünge liegen bei ×1,5 bis ×12
3. `base_cost` P9/P10 als einzige Bremse, weil die Freischaltung nur 1 Stück der Vorstufe verlangt
   (`src/core/economy.gd:103-107`)
4. Bäume je Dollar steigen oben wieder an (P8 0,031, P9 0,048, P10 0,110 Bäume/s je Mio. $)
5. `producers[p2].base_rate` 0,6 bei 624 $: zwölffache Rate von P1 für den 3,1-fachen Preis
6. Knick A ≈ 18.000 (`world.concession_trees`, `goal_mult`): Eine zu früh gekaufte Stufe räumt die
   sichtbare Welt in Sekunden (`src/core/concession.gd:205-213`)

**Simulator/Tests:** `tools/balance_runner.gd` hat nie mehr Geld, als es verdient; den Fall „Stufe
weit vor der Zeit“ gibt es dort nicht. `tools/balance_checks.gd:77-78, 564-570` prüft nur das
geometrische Mittel der Sprünge (×7,84) und verdeckt die Spanne ×1,5 bis ×75.
`test/unit/test_defs.gd:116` verlangt nur „Rate steigt“.

**Fix-Richtung:** Erst mit dem User klären, ob der Eindruck auch mit ehrlichem Geld besteht. Falls
gedämpft werden soll: P9/P10 glätten, bis kein Sprung über etwa ×10 liegt und Bäume je Dollar
monoton fallen, und das als statischen Assert in den Simulator aufnehmen.

---

## 7. Gebäude am Spawn ohne erkennbaren Sinn (niedrig, nur Code)

**Symptom:** Company Fuel Stop, Log Yard, Site Office und Hangar stehen am Start und tun nichts.

**Ursache:** Alle vier sind Kulisse. Tabelle `SiteKeepout.BUILDINGS`
(`src/core/site_keepout.gd:28-59`), aufgestellt in `src/world/base_buildings.gd:35-67`,
instanziiert in `src/world/fleet_view.gd:89-94`.

| Gebäude | Knoten | Zeile | Welt x/z | sichtbar ab Rodungsradius |
|---|---|---|---|---|
| Site office | `SiteOffice` | `site_keepout.gd:29` | −6 / −14 | ca. 24 m |
| Company fuel stop | `FuelStation` | `:30` | 4 / 20 | ca. 30 m |
| Log yard | `LogYard` | `:32` | 24 / 34 | ca. 60 m |
| Hangar | `Hangar` | `:33-44` | −40 / −24 | ca. 64 m |

**Keine Spielfunktion:**

- Fahrzeuge: Heimatplätze rechnet `src/core/fleet.gd:113ff` (Parkplatz, Landeplätze, Piste) ohne
  Bezug zum Hangar.
- Tankstelle: Es gibt keine Treibstoff-Logik für Fahrzeuge.
- Holzlager: nur zwei kosmetische Anbindungen. `src/world/hauler_view.gd:22` (`YARD_STOP`,
  sichtbares Ziel der Rückezüge) und die Stapel `pile_1..3` (`base_buildings.gd:79-84`,
  `data/balance.json:3808` `world.log_yard_piles`, `src/core/defs_world.gd`).
- Laden, Holzankauf und Mobiler Stand sind eigene Objekte (`src/world/trade_site.gd:63-73`,
  `src/world/stand_model.gd`) und hängen nicht daran. **Offen:** Was der User mit „Hangar mit
  Stand“ meint, sollte vor dem Entfernen geklärt werden; der Laden steht etwa 13 m neben dem Baubüro.

**Was daran hängt:**

- Interaktion: nur Namensanzeige (`src/world/interact_control.gd:115-122`,
  `src/core/interaction.gd:69-73`), Keys `BLD_SITE_OFFICE`, `BLD_FUEL_STATION`, `BLD_LOG_YARD`,
  `BLD_HANGAR` (`strings.csv:889-893`).
- Karte: Marker „Log yard“ aus `HaulerView.YARD_STOP` (`src/ui/map_ui.gd:109`,
  `src/core/map_model.gd:135-136`).
- Sperrflächen `SiteKeepout.boxes()/blocked()`: Stümpfe, Steine, Gras, Requisiten, Bauland
  (`src/core/factory_land.gd:72`), Mobiler Stand (`src/core/shop_access.gd:88`), Pflanzen. Nach dem
  Entfernen verschieben sich Stümpfe und Requisiten deterministisch, also auch Screenshots.
- Kollision und begehbares Inneres (`fleet_view.gd:190-227`, `base_buildings.gd:109-121`),
  Nachtlichter (`src/world/night_lights.gd:166-169`).
- Assets: `assets/models/interiors/{site_office,fuel_station,log_yard,garage_hangar}_open*` und
  `assets/models/interiors/manifest.json`.
- Doku: `docs/PLAN.md:505, 689, 777, 793`, `docs/FREIE_WELT.md:189, 211`, `docs/CREDITS.md`.

**Was beim Entfernen bricht:**

- `test/unit/test_own_models.gd:135-182, 247-251`
- `test/unit/test_site_keepout.gd:28-37`
- `test/unit/test_export_presets.gd:201-206, 227-248` und `test/unit/test_interiors.gd`, sobald das
  Manifest gekürzt wird
- `tools/smoke_world_checks.gd:283, 302`
- vermutlich `test/unit/test_i18n_keys.gd` bei verwaisten `BLD_`-Keys (nicht ausgeführt)
- Screenshots entfallen: `gebaeude_innen_baubuero`, `gebaeude_innen_halle`, `gebaeude_innen_kasse`,
  `gebaeude_innen_platzwart`, `gebaeude_tuer_baubuero`
- Screenshots ändern sich: `gebaeude_basislager`, `basislager_fuhrpark`, `fuhrpark_parkplatz`,
  `fuhrpark_heli`, `karte_gross`, `karte_markierung`, `minimap`

**Fix-Richtung:** Die vier Zeilen aus der Tabelle nehmen und Interaktion, Keys, `YARD_STOP` samt
Karten-Marker und `log_yard_piles` mitbereinigen. Die Rückezüge brauchen ein neues sichtbares Ziel,
zum Beispiel den Holzankauf.

---

## 8. Dorf nur auf der Karte, nicht in der Welt (mittel, nur Code)

**Symptom:** Die Karte zeigt ein Dorf, an der Stelle steht in 3D nichts.

**Ursache:** Der Marker gehört zu einem Dorf, das nie gebaut wurde, und meint nicht `settlement.gd`.

1. Der Marker kommt aus dem Gelände-Manifest: `src/core/map_model.gd:38-42, 146-150`, gelesen in
   `src/core/terrain_map.gd:167-172`. Lage `assets/terrain/map1/manifest.json:278-281`:
   x −564,1 / z 225,5, rund 565 m westlich des Spawns („Flussdorf“).
2. Dort erzeugt kein Code Geometrie. `village` wird sonst nur in `src/core/nature_spots.gd:326`
   gelesen; `BIOME_VILLAGE` (`terrain_map.gd:29`) hält nur den Wald fern. Der Bau ist
   `docs/PLAN.md:509` (M5.13 Punkt 5) und offen. Der Spieler findet eine leere Terrasse.
3. Die Werkssiedlung aus `src/world/settlement.gd` wird dagegen immer gebaut
   (`src/world/fleet_view.gd:95-98`), bei `Terrain.PAD_CENTER = (0, 200)`
   (`src/core/terrain.gd:63-64`). **Sie hat keinen Karten-Marker.**
4. Export ist nicht die Ursache: Der `exclude_filter` trifft nur die geschlossenen Originale
   `assets/models/town/town_*`; geladen werden `assets/models/interiors/town_*_open*`
   (`settlement.gd:66-89, 154-168`), abgesichert durch `test_export_presets.gd:186-206`.
5. Maßstab und Ursprungsverschiebung sind nicht die Ursache (beides Weltmeter).

**Verwandter Befund:** Der Marker „Airstrip“ kommt aus `runway_reserve` (−120/210,
`manifest.json:263-265`), die echte Piste liegt bei `Fleet.BASE_RUNWAY` (−240/210,
`src/core/fleet.gd:43`) und ist erst ab 400 m Rodungsradius sichtbar. Der Marker sitzt 120 m
daneben und erscheint zu früh.

**Betroffene Tests/Screenshots:** `test/unit/test_map_model.gd:127-135` erwartet genau ein
`K_VILLAGE`; `karte_gross`, `karte_markierung`, `personal_karte_zone`, `minimap`.

**Fix-Richtung:** `village` aus `MapModel.TERRAIN_POINTS` nehmen, bis das Flussdorf gebaut ist, und
stattdessen `Terrain.PAD_CENTER` als Siedlung markieren. Den Pisten-Marker auf
`Fleet.BASE_RUNWAY` legen und an die Sichtbarkeit koppeln.

---

## 9. Weitere Stolpersteine beim ersten Fabrikbau

Ablauf „Lumber gekauft → Annahme → Band → Sägewerk → Lager“, headless mit den echten Befehlen:

| Schritt | Ergebnis |
|---|---|
| Annahme am Marker (50, −40) | ok, gratis |
| Sägewerk am Marker (50, −38) | ok, 56 $, Rezept `saw` automatisch, rastet an die Annahme |
| Heizwerk am Marker (56, −38) | ok, 40 $; Tutorial bleibt auf Schritt 2 |
| Lager am Marker (50, −36) | ok, 10 $; Tutorial meldet fertig |
| 60 s Zulauf | Sägewerk `no_power`, 1 Los im Sägewerk, Lager leer |
| dazu Band Späne-Ausgang → Heizwerk | unverändert `no_power` |
| dazu Anheizen per `factory_insert` (im Spiel nicht erreichbar) | läuft, 4 Bretter nach 60 s |
| stattdessen Band Annahme-Seitenausgang → Heizwerk | läuft, 4 Bretter nach 120 s |

Befunde, die oben noch nicht stehen:

1. **Annahme ohne Abholer bleibt leer (hoch, geschlossen).** Zulauf nur über
   `HaulSim` (`src/core/haul_sim.gd:235-240`). Der Spieler kann eigene Stämme nicht abgeben.
2. **Tastenhilfe unvollständig und nicht übersetzt (mittel).** `src/ui/build_ui.gd:15-25` nennt
   weder Umschalt+Rad (Ebene), Strg (Ecke), Strg+Rad (Rezept, Bandstufe), 1–9 noch Entf. Die
   Tastennamen „Strg+Z/C/V“ sind hart codiert und stehen so auch in der englischen Fassung; das
   verstößt gegen die Regel „keine hart codierten UI-Texte“.
3. **Stromkreis ist nur beim Setzen sichtbar (mittel, geschlossen).** Der Umkreis des Heizwerks
   (40 m) erscheint als Ring am Ghost (`src/world/build_mode.gd:113-128`). Ein Sägewerk außerhalb
   bekommt keinen Hinweis beim Setzen, erst danach „unpowered machine“ im HUD.
4. **Erster Stau meldet nur „Optimisation potential – press E at the machine“ (niedrig).**
   `src/ui/build_ui.gd:283-285`, einmalig, ohne das Teil zu nennen.
5. **Annahme zieht Einkommen ab (niedrig, geschlossen).** Sobald eine Annahme steht, gehen
   gelieferte Stämme anteilig dorthin statt zum Händler (`haul_sim.gd:240`), bis ihr Puffer (200)
   voll ist. Bei einem Werk ohne Strom ist das ein kleiner, unerklärter Verlust.
6. **Prüffelder der Karte bleiben stehen (kosmetisch, gemessen).** `WorksCard.status_text` und
   `rates_text` behalten bei Annahme und Lager den Wert des zuletzt geöffneten Sägewerks
   (`src/ui/works_card.gd:372-380`). Sichtbar ist das nicht, weil die Zeilen dort ausgeblendet
   sind; es kann aber Tests täuschen.
7. **Marker-Lage folgt der Annahme ohne Prüfung (niedrig, geschlossen).** Die Marker für Sägewerk,
   Heizwerk und Lager sind feste Versätze zur ersten Annahme (`src/core/build_tutorial.gd:47-58`),
   ohne Rücksicht auf deren Drehung, auf Bauland oder belegte Felder.

**Fix-Richtung:** Punkte 1 bis 3 gehören in dasselbe Paket wie Befund 1 und 3 (Einlegen von Hand,
Strom sichtbar machen, Legende über Keys). Punkte 4 bis 7 sind Kleinarbeit danach.

---

## Vorschlag zur Reihenfolge für den Fix-Plan

1. Befund 3 (Einlegen per E, Kaltstart) zusammen mit Befund 1 (Tutorial am Zustand) und 9.1 bis 9.3.
2. Befund 5 (Ebene folgt dem Fundament) und Befund 2 (Schild benennt das anvisierte Teil); beide
   liegen in `build_mode.gd`, `build_tag.gd`, `build_pick.gd`.
3. Befund 4 (Ecken, T-Stück, Meldung beim Zielen).
4. Befund 8 (Karten-Marker) und Befund 7 (Kulissen entfernen), unabhängig vom Bau-Modus.
5. Befund 6 erst nach Rückfrage beim User.

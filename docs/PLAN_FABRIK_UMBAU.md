# Fix- und Umbauplan Fabrikbau (Playtest 2026-12-02)

Stand: 2026-12-02 · Grundlage: `integration/next` mit Commit `219c1f8` („Fehlerbericht Fabrikbau“),
`docs/BUGS_FABRIK_2026-12-02.md` (im Folgenden **Bericht**, Befunde B1 bis B9) und die
User-Entscheidungen vom 2026-12-02 (unten wörtlich zusammengefasst). Nur Plan, kein Code.

Umsetzung: drei Sonnet-Agenten parallel, je ein Worktree und ein Branch:

| Paket | Branch | Thema | Aufwand |
|---|---|---|---|
| **A** | `fabrik-a-bau` | Bau-Modus-Bedienung: Q-Menü, Schnellleiste 1–0, Bänder Klick→Klick, Fundamente, Schild am Fadenkreuz, Tastenhilfe | groß, ≈ 2 Sessions |
| **B** | `fabrik-b-kette` | Erste Kette ohne Strom-Pflicht, Einlegen per E, Aufgabenliste mit Pfeil, Werks-Karte | mittel, ≈ 1,5 Sessions |
| **C** | `fabrik-c-welt` | Spawn-Kulissen weg, Fahrzeuge selbst abstellen, Karten-Marker, Produzenten schwächer mit Plätzen und Entlassen | mittel bis groß, ≈ 1,5–2 Sessions (Simulator-Läufe) |

---

## 1. Ziel

Ein neuer Spieler kauft „Bauholz“, sieht sofort, dass **B** den Bau-Modus öffnet, baut mit einem
Satisfactory-artigen Menü (**Q**) Annahme → Sägewerk → Lager, verbindet sie mit zwei Klicks je Band,
legt eigene Stämme per **E** ein, sieht am Fadenkreuz, was er anvisiert und warum es steht, und
verkauft das erste Brett, ohne vorher ein Kraftwerk verstehen zu müssen. Nebenher verschwinden
die funktionslosen Spawn-Gebäude, Fahrzeuge werden selbst abgestellt, die Karte lügt nicht mehr,
und Produzenten kippen das Spiel nicht mehr mit zwei Käufen.

### 1.1 Verbindliche User-Entscheidungen (2026-12-02)

1. **Bau-Menü wie Satisfactory:** Im Bau-Modus öffnet **Q** ein großes Kategorien-Menü
   (Produktion, Logistik, Fundamente, Strom) mit Bild, Kosten, Beschreibung, dazu eine
   Schnellleiste **1–0**. Q = „Empfehlung kaufen“ nur noch außerhalb des Bau-Modus.
2. **Bänder:** Klick auf Anschluss → Klick auf Ziel-Anschluss; das Band rastet ein, legt sich
   selbst um Ecken, Vorschau grün/rot; Anschluss an ein offenes Bandende wird Kurve, seitliches
   Auftreffen setzt eine Zusammenführung. Port-Pfeile sichtbar.
3. **Abriss: 100 % Erstattung.**
4. **Fundamente freiwillig,** Maschinen rasten darauf ein (Ebene folgt automatisch dem
   anvisierten Fundament).
5. **Erste Kette einfach:** Annahme → Sägewerk → Lager läuft **ohne Heizwerk-Pflicht**
   (Strom/Späne erst späterer Ausbau). Einlegen von Stämmen per **E** (`factory_insert`) ins Spiel.
6. **Tutorial:** Aufgabenliste am Rand + Pfeil in der Welt, Schritte am echten Zustand (steht,
   verbunden, läuft, erstes Brett, verkauft); Hinweis „B: Bau-Modus“ nach Kauf „Bauholz“; jede
   Maschine zeigt, was sie braucht und liefert.
7. **Info:** Schild am Fadenkreuz + Werks-Karte (E): Name des **anvisierten** Teils, Ein-/Ausgang
   mit Rate, Grund für Stillstand, Rezept wählen, Puffer-Inhalt.
8. **Produzenten ≈ 10× schwächer,** P9/P10 so geglättet, dass kein Sprung über ≈ ×10 liegt und
   Bäume je Dollar monoton fallen (Simulator-Assert). **Entlassen mit 50 % Erstattung.**
   **Begrenzte Plätze** (z. B. 20, per Ausbau erweiterbar). Simulator-Zielzeiten anpassen und
   begründen. (Hinweis aus dem Bericht B6: der Playtest lief mit Debug-Geld; die Entscheidung gilt
   trotzdem.)
9. **Spawn:** Company Fuel Stop, Log Yard, Site Office, Hangar **entfernen** (Holzankauf und Laden
   „Gebr. Ast“ bleiben). Fahrzeuge werden nach dem Kauf **vom Spieler platziert** (Ghost,
   grün/rot). Tankstelle/Hangar als baubare Gebäude: eigener späterer Meilenstein, nur im PLAN.
10. **Dorf bleibt:** Karten-Marker reparieren (B8), Pisten-Marker ebenso.
11. **Tastenhilfe nur über Übersetzungs-Keys.**

### 1.2 Zuordnung Befund → Paket

| Befund (Bericht) | Paket |
|---|---|
| B3 Sägewerk ohne Strom, `factory_insert` ohne Aufrufer | **B** |
| B1 Tutorial (Hinweis B, Schritte am Zustand, Ende zu früh, Zulauf) | **B** (Liste, Pfeil, Hinweis), **A** (Tutorial-Tafel und Marker aus dem Bau-Modus entfernen) |
| B5 Fundamente | **A** |
| B2 Schild zeigt gewähltes statt anvisiertes Teil | **A** (Schild), **B** (Werks-Karte) |
| B4 Bänder, Ecken, T-Stück, Fehlmeldung, Port-Pfeile | **A** |
| B6 Produzenten | **C** |
| B7 Spawn-Gebäude | **C** |
| B8 Dorf- und Pisten-Marker | **C** |
| B9.1 Annahme ohne Abholer leer | **B** (Einlegen per E) |
| B9.2 Tastenhilfe unvollständig, hart codiert | **A** |
| B9.3 Stromkreis nur beim Setzen sichtbar | **B** (Karte/Schild-Text „Handbetrieb“), Rest entfällt durch Entscheidung 5 |
| B9.4 Erster Stau ohne Teilnamen | **B** (Aufgabenliste nennt das Teil) |
| B9.5 Annahme zieht Einkommen ab | offen (Abschnitt 7, Punkt 6) |
| B9.6 Prüffelder der Karte bleiben stehen | **B** |
| B9.7 Marker-Lage ohne Prüfung | **B** (Pfeil zielt auf Bauland-geprüftes Feld) |

---

## 2. Paket A – Bau-Modus-Bedienung (Branch `fabrik-a-bau`)

### 2.1 Umfang

1. **Q-Menü** (neu `BuildMenu`): großes Vollbild-Overlay mit Reitern **Produktion · Logistik ·
   Fundamente · Strom** (plus **Blaupausen**, sobald freigeschaltet). Jede Karte: Bild (Vorschau
   des Modells), Name, Preis des nächsten Stücks, gesperrt mit Freischalt-Hinweis
   (`BuildText.lock_hint`). Rechte Spalte beim Überfahren: Beschreibung (`BuildText.part_desc_key`),
   **„braucht → liefert“ mit Rate je Minute** aus dem Standard-Rezept, Strombedarf (oder
   „Handbetrieb möglich“, sobald B das Feld `unpowered_pct` liefert – siehe 2.7), Größe. Klick
   wählt das Teil und schließt das Menü; **Zahl 1–0 über einer Karte legt sie auf diesen Platz der
   Schnellleiste**. Offen: Maus frei, Welt ruht (wie die Werks-Karte, `blocks_world()`).
2. **Schnellleiste 1–0** statt der Gruppen 1–9: zehn Plätze, Standardbelegung
   `belt, intake, sawmill, storage_s, splitter, merger, power_wood, foundation, ramp, stairs`
   (gesperrte grau). Belegung nur für die Sitzung (kein Spielstand, siehe Abschnitt 7, Punkt 3).
3. **Pipette auf Mittelklick** (wie Satisfactory), weil Q jetzt das Menü ist. Q im Bau-Modus wird
   wie bisher in `BuildMode._input` verbraucht, der Schnellkauf in `main.gd` bleibt unberührt.
4. **Bänder Klick → Klick:** Mit gewähltem Band setzt der erste Linksklick den Anfang (rastet an den
   nächsten freien Ausgang des anvisierten Teils oder an ein offenes Bandende), danach folgt die
   Vorschau dem Fadenkreuz (L-Pfad, Ecke automatisch, Strg wechselt), der zweite Klick setzt;
   Rechtsklick/Esc bricht ab. Kein Halten mehr nötig. Zweiter Klick auf dasselbe Feld = ein Stück
   in Spielerdrehung.
   - **Offenes Bandende als Start oder Ziel:** Das Endstück wird ersetzt (Abriss mit voller
     Erstattung + Neuplanung ab diesem Feld mit der alten Laufrichtung), sodass eine Kurve entsteht
     statt eines Hakens (B4.1, B4.2).
   - **Seitliches Auftreffen** auf ein gerades Bandstück: das Stück wird durch eine
     **Zusammenführung** (`merger`, gleiche Drehung) ersetzt und das neue Band an deren Seiteneingang
     geführt; **seitlicher Start** aus einem Band ersetzt das Stück durch einen **Verteiler**
     (`splitter`). Ist der Knoten gesperrt, roter Ghost mit Freischalt-Hinweis statt `cannot_cross`.
   - Alle Teilbefehle einer Aktion bilden **eine Undo-Gruppe**; die Vorschau rechnet Preis minus
     Erstattung.
   - Vor dem ersten Klick zeigt das Schild **„Klick: Band ab hier“** statt „No route found“ (B4.4).
5. **Port-Pfeile:** Im Band-Werkzeug zeigt der Ghost Ein-/Ausgangspfeile (Farben `COLOR_IN`/
   `COLOR_OUT`) am anvisierten Teil und an allen Teilen im Umkreis von 12 m, freie Ports
   kräftig, belegte blass.
6. **Fundamente:** Der Zielstrahl trifft Fundament-Oberkanten (`BuildPick.ray_part` mit
   `skip_foundations = false` für einen eigenen Oberkanten-Test). Trifft er ein Fundament vor dem
   Gelände, wird die **Ebene automatisch** dessen Oberkante (`tool.lvl` folgt, Umschalt+Rad bleibt
   als manuelle Übersteuerung). Neue Ablehnungsgründe mit eigenen Texten: „Fundament darunter –
   Teil rastet oben ein“ statt „Plot already allocated“ (B5), „Ragt über die Platte hinaus“ statt
   „Site not yet developed“ auf Ebene ≥ 1.
7. **Schild am Fadenkreuz benennt das anvisierte Teil** (B2): Liegt im Setzen-Modus ein Teil im
   Fadenkreuz und ist **kein Band** gewählt, zeigt das Schild „<Name> Nr. n · <Status> · E:
   Werks-Karte“ und eine Zeile „braucht … → liefert …“; der Platzier-Ghost wird dann **nicht**
   hinter die Maschine gesetzt (Nebenbefund B2: Zielfeld 12 m dahinter). Status über die
   vorhandenen Keys (`BuildText.status_key`). Mit Band gewählt: Port-Hinweis (Punkt 4).
8. **Tastenhilfe nur über Keys** (B9.2): `KEY_ROWS` ohne hart codierte Tastennamen; die
   Tastenkappen kommen aus neuen Keys (`BUILD_CAP_*`, DE „Strg+Z“, EN „Ctrl+Z“). Neue Zeilen:
   Q Menü, 1–0 Schnellleiste, Mittelklick Pipette, Strg Ecke, Umschalt+Rad Ebene, Strg+Rad
   Rezept/Bandstufe, X/Rechtsklick Abriss **„volle Erstattung“**.
9. **Abriss 100 %:** ist im Kern schon so (`FactoryBuild.refund_of` = zuletzt gezahlter
   Stückpreis). Nur absichern (Test) und in Legende/Schild nennen.
10. **Tutorial aus dem Bau-Modus nehmen:** Tafel (`_build_tutorial`, `_update_tutorial`,
    Entf-Taste) und Marker (`BuildTutorial.marker` in `BuildMode._process`) entfernen; der
    Hinweis „Optimierungspotenzial“ beim ersten Stau geht an Paket B. `build_tutorial.gd` selbst
    **nicht** anfassen (gehört B und wird nach dem Merge gelöscht, Abschnitt 5.3).

### 2.2 Dateien (Besitz A)

| Datei | Änderung |
|---|---|
| `src/world/build_mode.gd` | Q → Menü, 1–0, Mittelklick, Klick→Klick-Band, Fundament-Ebene im Zielstrahl, kein Tutorial-Marker |
| `src/core/build_keys.gd` | neue Aktionen `MENU`, `SLOT` (1–0), `PIPETTE` auf Maus; `group_of` → `slot_of` |
| `src/core/build_tool.gd` | Band-Zustand „Anfang gesetzt“, Schnellleiste (`slots: PackedStringArray`, 10), `hover_id` als Feld (Schild), Auto-Ebene |
| `src/core/build_preview.gd` | Band-Vorschau nutzt neues `BuildBeltLink` (Ende/Seite) |
| `src/core/build_pick.gd` | `ray_foundation_top`, Port-Treffer für Pfeile |
| `src/core/build_palette.gd` | Kategorien statt Gruppen, `DEFAULT_SLOTS` |
| `src/core/build_text.gd` | nur `REASONS`/`reason_key`/`glyph_of` (neue Gründe); `STATUS_KEYS` nicht ändern |
| `src/core/factory_map.gd` | neue Grund-Konstanten (Fundament darunter, über die Platte) in `_stack_blocked`/Bauland-Prüfung |
| `src/core/factory_build.gd` | nur falls `plan_belt_ex` für „Start mit Laufrichtung ab Bandende“ einen Parameter braucht |
| `src/core/build_belt_link.gd` **neu** | reine Logik: Bandende erkennen, Kurven-Ersatz, Merger/Splitter-Einsatz → Befehlsliste |
| `src/core/build_menu_model.gd` **neu** | Kategorien, Karten (Name, Preis, gesperrt, braucht/liefert je min aus `DefsFactory3`-Rezepten) |
| `src/ui/build_menu.gd` **neu** | Overlay, Reiter, Kartenraster, Detailspalte, Zuweisen per Zahl |
| `src/ui/build_thumbs.gd` **neu** | Modell-Vorschaubilder per `SubViewport` einmal gerendert und gecacht; headless (Dummy-Renderer) Glyph-Ersatz |
| `src/ui/build_hotbar.gd` | Schnellleiste 1–0 |
| `src/ui/build_tag.gd` | anvisiertes Teil, Port-Hinweis, braucht/liefert |
| `src/ui/build_ui.gd` | Menü einhängen, `blocks_world()` inkl. Menü, Legende über Keys, Tutorial-Tafel raus |
| `src/world/build_ghost_view.gd` | Port-Pfeile im Umkreis, Marker-Parameter leer lassen |
| `tools/smoke_build.gd` | Tasten 1–0, Q-Menü, Klick→Klick |
| `tools/screenshot_build.gd`, `tools/screenshot_build_ground.gd` | neue Zustände, `tutorial`-Zustand entfernen |
| Tests: `test_build_keys.gd`, `test_build_palette.gd`, `test_build_tool.gd`, `test_build_text.gd`, `test_factory_build.gd`, neu `test_build_menu_model.gd`, `test_build_belt_link.gd`, `test_build_pick.gd` (falls nicht vorhanden neu) | |
| `docs/HOLZWIRTSCHAFT.md` | nur Abschnitte **7.2 bis 7.7** |
| `data/i18n/strings.csv` | siehe 5.1 (Zeilen `BUILD_KEY_*`, neue `BUILD_CAP_*`, `BUILD_MENU_*`, `BUILD_TAG_*`, `BUILD_REASON_*`) |
| `tools/screenshot_suite.sh` | nur der Block `bau_*` (heute Zeilen 433–455) |

**Nicht anfassen:** `src/main.gd`, `game_world.gd`, `build_tutorial.gd`, `works_card*.gd`,
`build_hud_model.gd`, `interaction.gd`, `factory_sim*.gd`, `factory_plan*.gd`, `balance.json`.

### 2.3 Schritte

1. `BuildKeys` + `BuildPalette` + `BuildTool.slots` umbauen, Tests zuerst (`test_build_keys`,
   `test_build_palette`), dann `smoke_build.gd` nachziehen.
2. `BuildMenuModel` (Core, getestet) → `BuildMenu` + `BuildThumbs` (UI) → in `BuildUi` einhängen,
   `blocks_world()` erweitern; Rückweg `_on_card_changed`-Muster für Maus/Welt wiederverwenden.
3. `BuildBeltLink` (Core): Fälle *Port→Port*, *Bandende→Port*, *Port→Bandende*, *Seite→Merger*,
   *Splitter aus Seite*, *gesperrt*; jeweils Befehlsliste aus vorhandenen Befehlen
   (`f3_remove`, `f3_place`, `f3_belt`) – **keine neuen GameCommands**. Dann `BuildTool`
   Klick→Klick und `BuildPreview.belt` darauf umstellen.
4. Port-Pfeile im Ghost; Schild: anvisiertes Teil, Port-Hinweis.
5. Fundament-Zielstrahl und Auto-Ebene; neue Gründe in `FactoryMap`/`BuildText`.
6. Legende über Keys; Tutorial-Tafel/Marker raus; tote Keys `BUILD_TUT_STEP`, `BUILD_TUT_JAM`,
   `BUILD_TUT_DISMISS` löschen, `BUILD_KEY_PIPETTE` umformulieren.
7. Screenshots, `scripts/verify.sh` mit `SHOTS`, Bilder ansehen, Commit, Push.

### 2.4 Tests (GUT)

- `test_build_keys`: Q → `MENU`, 1–0 → `SLOT` 0–9, Mittelklick → Pipette, Strg+Z/C/V unverändert.
- `test_build_menu_model`: vier Kategorien in fester Reihenfolge, jedes F3-Bauteil genau einmal,
  Sägewerk-Karte zeigt „log → planks“ mit Rate > 0, gesperrte Teile mit `unlock_id`.
- `test_build_belt_link`: (a) Annahme-Ausgang → Sägewerk-Eingang mit zwei Klicks = ein Segment,
  verbunden; (b) gerades Band (60,−38)→(64,−38), dann ab Ende nach (64,−34): **ein** Segment mit
  Kurve, kein Stummel (B4.1/B4.2); (c) Band seitlich auf ein gerades Band → Merger eingesetzt,
  Netz verbunden, Undo nimmt alles in einem Schritt zurück; (d) Merger gesperrt → `LOCKED`.
- `test_build_tool`: Klick→Klick-Ablauf, Abbruch mit Rechtsklick, **Abriss erstattet 100 %**
  (Kapital vorher = nachher bei Setzen+Abriss).
- `test_build_pick`/`test_build_tool`: Strahl auf Fundament Ebene 1 → Sägewerk auf Ebene 1 setzt
  ohne Umschalt+Rad (B5, Ablauf F); Teil über die Plattenkante → neuer Grund.
- `test_build_text`: alle neuen Gründe haben Keys; `KEY_ROWS` enthalten keine Literale außer Keys.
- `test_i18n_keys` grün (keine toten Keys).

### 2.5 Screenshots (`SHOTS="bau_*"`)

Neu rendern: `bau_ghost_gueltig`, `bau_ghost_ungueltig`, `bau_ghost_gesperrt`, `bau_band_ziehen`,
`bau_reihe`, `bau_hotbar`, `bau_abriss`, `bau_blaupause`, `bau_netz`, `bau_kraftwerk_ghost`,
`bau_fundamente`, `bau_etagen`, `bau_rampe`.
Neu: `bau_menue` (Reiter Produktion, Sägewerk überfahren), `bau_menue_logistik`,
`bau_schnellleiste`, `bau_band_klick` (Anfang gesetzt, Vorschau mit Port-Pfeilen),
`bau_band_kurve` (Fortsetzung am Bandende), `bau_band_zusammenfuehrung`,
`bau_fundament_maschine` (Sägewerk-Ghost rastet auf Fundament), `bau_schild_teil` (Schild nennt
die anvisierte Annahme). Entfällt: `bau_tutorial` (Ersatz in Paket B).
Befehl: `SHOTS="bau_*" scripts/verify.sh`.

### 2.6 Abnahme

- [ ] Q öffnet im Bau-Modus das Menü mit vier Kategorien (+ Blaupausen), Karten mit Bild, Preis,
      Beschreibung, braucht/liefert; außerhalb des Bau-Modus kauft Q weiter die Empfehlung.
- [ ] 1–0 wählt Plätze der Schnellleiste; Zahl über einer Menükarte belegt den Platz.
- [ ] Annahme → Sägewerk → Lager mit je zwei Klicks verbunden, ohne Halten, ohne „No route found“.
- [ ] Fortsetzung am offenen Bandende ergibt Kurve; seitlich auf ein Band ergibt Zusammenführung.
- [ ] Port-Pfeile sichtbar; Vorschau grün/rot.
- [ ] Sägewerk auf Fundament per Fadenkreuz ohne Ebenenwechsel; verständliche Meldungen.
- [ ] Schild nennt das anvisierte Teil (B2-Tabelle: Annahme/Sägewerk/Lager richtig).
- [ ] Legende vollständig, nur aus Keys, EN mit „Ctrl“.
- [ ] Abriss erstattet 100 % (Test).
- [ ] `scripts/verify.sh` grün, Screenshots angesehen, keine Datei > 1000 Zeilen.

### 2.7 Schnittstelle zu B (ohne Abhängigkeit)

A liest optional das Bauteil-Feld `unpowered_pct` (B führt es ein). Da A parallel arbeitet, liest
A es **nicht** über `DefsFactory3.PartDef`, sondern zeigt die Zeile „Handbetrieb möglich“ erst
nach dem Merge: A legt in `BuildMenuModel` eine Funktion `power_line(def) -> String` an, die heute
nur `power_kw` auswertet; der Koordinator ergänzt beim Merge eine Zeile (Abschnitt 5.3).

---

## 3. Paket B – Erste Kette, Einlegen, Aufgabenliste, Werks-Karte (Branch `fabrik-b-kette`)

### 3.1 Umfang

1. **Sägewerk ohne Strom-Pflicht** (Entscheidung 5, B3): neues optionales Bauteil-Feld
   **`unpowered_pct`** (0–100, Standard 0) in `factory3.parts`. Eine Maschine ohne Netz läuft mit
   diesem Anteil (Sägewerk: **50 %**, „Handbetrieb durch Praktikanten“), mit Strom bis 100 %.
   - Sim: in `FactorySim._step_machine` bei `m_net < 0` (oder φ kleiner) `ph = max(ph,
     unpowered_pct · 1024 / 100)`; Status `running` (bzw. `throttled` bei < 100 %), kein `no_power`.
     Wert in `factory_sim_build.gd` je Maschine ablegen (neues Packed-Array, nicht im Spielstand,
     aus den Defs abgeleitet → **kein SAVE_VERSION**).
   - Planungsrechner identisch (`factory_plan.gd`/`factory_plan_core.gd`): Maschinen ohne Netz mit
     `unpowered_pct > 0` zählen nicht als `unpowered`, Durchsatz mit dem Anteil (W6-Orakel ± 3 %
     muss halten). `build_hud_model.gd`: Engpass „unpowered“ nur für Maschinen mit 0 %.
   - Validator `defs_factory3_check.gd`: 0–100, nur für `kind = machine`.
   - Simulator `tools/balance_factory3.gd`: frühe Phase ohne Heizwerk erlaubt; Asserts W1–W12
     grün oder begründet.
   - **Kein Kaltstart-Problem mehr**; Heizwerk bleibt sinnvoll (Säge ×2, später Pflicht für die
     übrigen Maschinen, die 0 % behalten).
2. **Einlegen per E** (B3, B9.1): `Interaction._works_part` bietet bei Annahme, Maschine, Band und
   Kraftwerk in Reichweite mit Stämmen auf der Trage **„E – Stämme einlegen (n)“** (`WORKS_INSERT`),
   Befehl `GameCommand.factory_insert(id, n)` (Kern fertig, `factory_commands3.gd:94`). Halten von
   E legt nacheinander ein (wie Polter-Entnahme). Lager/Station: Waren der Trage hinein (gibt es im
   Kern). `InteractControl` zielt dafür auch auf Bänder, falls `world.factory.pick` sie nicht liefert.
3. **Aufgabenliste mit Pfeil** (Entscheidung 6, B1): neuer Kern `FactoryTasks` (reine Logik,
   Schritte aus dem echten Zustand, kein Spielstand-Eintrag):
   1. „B: Bau-Modus öffnen“ (erledigt, sobald der Bau-Modus einmal offen war **oder** eine Annahme
      steht; Sitzungs-Merker per Callable aus `main.gd`)
   2. Annahme steht
   3. Sägewerk steht **und ist mit der Annahme verbunden** (Netz-Kante Annahme → Sägewerk)
   4. Lager steht **und ist mit dem Sägewerk verbunden**
   5. Stämme in der Annahme („Trag Stämme her und leg sie mit E ein – oder warte auf die Abholer“)
   6. Sägewerk läuft (Status `running`/`throttled` einmal gesehen bzw. `st_tot` Bretter > 0)
   7. Erstes Brett im Lager
   8. Erstes Brett verkauft (Holzankauf; aus Verkaufsstatistik/`st_tot` „sold“ bzw. Verkauf von
      der Trage – B prüft, welche Zahl im Spielstand steht; **nur wenn keine existiert**, darf B
      ein Feld anlegen und ist dann allein für `SAVE_VERSION` zuständig)
   Danach ein einmaliger **Ausbau-Hinweis** „Heizwerk + Späne: Säge doppelt so schnell“. Beim
   ersten Stau nennt die Liste das Teil („Sägewerk Nr. 1: Ausgang voll – Lager anschließen“) (B9.4).
   - UI `FactoryTaskList` (neu, rechter Rand, Haken-/Kreis-Glyphen aus `BuildGlyph`, keine Emojis),
     sichtbar **innerhalb und außerhalb** des Bau-Modus ab Kauf „Bauholz“, ausgeblendet in Dialogen;
     **Entf** blendet sie für die Sitzung aus.
   - Weltpfeil `TaskArrow` (neu, 3D, über dem Ziel schwebend): Ziel ist das nächste sinnvolle Feld
     (Annahme-Vorschlag auf geprüftem Bauland nahe `START_CELL`, B9.7) bzw. das Teil, an dem etwas
     fehlt, bzw. der Holzankauf beim Verkaufsschritt.
   - **Hinweis „B: Bau-Modus“** außerhalb des Bau-Modus über `HudModel.context_hint` (Taste B,
     neuer Key), solange Schritt 1 offen ist. Vorher prüfen, dass B nicht mit `HINT_PLACE_STAND`
     kollidiert (der mobile Stand liegt auf K, der Hinweis-Text dort nennt „B“ – klären, siehe Abschnitt 7).
4. **Werks-Karte** (Entscheidung 7, B2, B9.6): Kopf „<Name> Nr. n“; Zeilen **Eingang/Ausgang mit
   Rate je Minute** (Ist gegen Soll, gibt es) für **alle** Teilarten mit Ports (auch Annahme und
   Lager); **Grund für Stillstand mit Handlungsanweisung** („wartet auf Stämme – Annahme leer“,
   „Ausgang voll – Lager anschließen“, „kein Strom – Heizwerk in 40 m“ nur bei 0-%-Maschinen,
   „Handbetrieb 50 % – mit Strom 100 %“); **Rezept wählen** (gibt es, Sichtbarkeit prüfen);
   **Puffer-Inhalt** je Gut. Prüffelder `status_text`/`rates_text` beim Öffnen zurücksetzen (B9.6).
   „Was braucht/liefert“ steht als Zeile unter dem Kopf.

### 3.2 Dateien (Besitz B)

| Datei | Änderung |
|---|---|
| `src/core/defs_factory3.gd`, `src/core/defs_factory3_check.gd` | Feld `unpowered_pct` |
| `src/core/factory_sim.gd`, `src/core/factory_sim_build.gd` | Handbetrieb |
| `src/core/factory_plan.gd`, `src/core/factory_plan_core.gd` | Handbetrieb im Planungsrechner |
| `src/core/build_hud_model.gd` | Engpass-Logik |
| `src/core/factory_tasks.gd` **neu** | Schritte, Ziel des Pfeils, Stau-Teil |
| `src/core/interaction.gd` | Aktion `WORKS_INSERT`, Prompt, Befehl, Halten |
| `src/world/interact_control.gd` | Ziel Band, Halten von E für Einlegen |
| `src/core/hud_model.gd` | Hinweis „B: Bau-Modus“ |
| `src/core/works_card_model.gd`, `src/ui/works_card.gd` | Karte |
| `src/ui/factory_task_list.gd` **neu**, `src/world/task_arrow.gd` **neu** | Liste, Pfeil |
| `src/main.gd` | **nur B**, ≤ 15 Zeilen: Liste und Pfeil einhängen, Callable „Bau-Modus war offen“, Situation-Feld für den Hinweis |
| `tools/factory_chain.gd` | nur ergänzen (Kette ohne Heizwerk), Signaturen unverändert (A und C nutzen sie) |
| `tools/smoke_factory.gd` | Kette **ohne** `ignite` und ohne Heizwerk läuft und verkauft |
| `tools/balance_factory3.gd` | Handbetrieb |
| `tools/screenshot_tasks.gd` **neu** | Zustände `aufgabe:*`, `einlegen:*` |
| `tools/screenshot_hand.gd` | nur je ein `match`-Zweig `"aufgabe"` direkt **nach** den `"bau"`-Zweigen (heute Zeilen 54–55 und 116–117) |
| `data/balance.json` | **nur** `factory3.parts[sawmill]`: `"unpowered_pct": 50` |
| Tests: `test_factory_sim*.gd`, `test_factory_power.gd`, `test_power_fuels.gd`, `test_power_report.gd`, `test_factory_plan.gd`, `test_factory_oracle.gd`, `test_factory_session.gd`, `test_factory_flow.gd`, `test_defs_factory3.gd`, `test_build_hud_model.gd`, `test_interaction.gd`, `test_hud_model.gd`, neu `test_factory_tasks.gd`, `test_works_card_model.gd` (falls vorhanden, sonst neu) | |
| `docs/HOLZWIRTSCHAFT.md` | nur Abschnitte **3, 6 und 7.8** (Handbetrieb, Anheizen, Aufgabenliste) |
| `data/i18n/strings.csv` | siehe 5.1 (neue Zeilen nach `CARD_CLOSE`) |
| `tools/screenshot_suite.sh` | neuer Block direkt nach `werk_grossblock` (heute Zeile 374) |

**Nicht anfassen:** `build_ui.gd`, `build_mode.gd`, `build_ghost_view.gd`, `build_tag.gd`,
`build_text.gd`, `build_tutorial.gd` (bleibt unverändert stehen, solange der alte `build_ui.gd` auf
diesem Branch ihn nutzt), `screenshot_build*.gd`, Fleet/Map/Economy-Dateien.

**Hinweis Testkollisionen:** Tests, die heute „Sägewerk ohne Strom = `no_power`“ prüfen, auf eine
Maschine mit 0 % umstellen (z. B. `chipper`). Bricht ein Test eines anderen Pakets (etwa
`test_balance_runner.gd`, Besitz C), nur die direkt betroffene Assert-Zeile anpassen und im
Bericht nennen.

### 3.3 Schritte

1. `unpowered_pct` in Defs + Validator + Test; `balance.json` Sägewerk 50.
2. Sim + Planungsrechner + HUD-Modell; W6-Orakel um eine Zelle „Säge ohne Netz“ ergänzen; alle
   Fabrik-Tests grün; `tools/balance_factory3.gd` und Simulator-Lauf (Standardlauf) prüfen.
3. Einlegen per E (Interaction, InteractControl, Test), `smoke_factory.gd` ohne `ignite`.
4. `FactoryTasks` (Tests zuerst), dann Liste, Pfeil, Hinweis B, Einbindung in `main.gd`.
5. Werks-Karte.
6. Screenshots, `verify.sh`, Bilder ansehen, Commit, Push.

### 3.4 Tests (GUT)

- `test_factory_session` (neu: **Kaltstart ohne `ignite`**): Annahme → Sägewerk → Lager ohne
  Heizwerk, Zulauf per `factory_insert` von der Trage, nach 60 s ≥ 2 Bretter im Lager; mit
  Heizwerk und Späne-Band ≈ doppelt so viele.
- `test_factory_oracle`: Zelle „Säge ohne Netz“ ± 3 %.
- `test_interaction`: Prompt „Stämme einlegen“ nur mit Stämmen auf der Trage und in Reichweite;
  Befehl `factory_insert`; ohne Stämme bleibt „Entnehmen“/Name.
- `test_factory_tasks`: jede der acht Stufen aus einem konstruierten Werk; Schritt 3 bleibt offen,
  solange Annahme und Sägewerk **nicht** verbunden sind (Gegenstück zu B1.2); Kurvenbänder zählen;
  Stau nennt das Teil; Pfeilziel auf freiem Bauland.
- `test_hud_model`: Hinweis „B“ nur nach Kauf „Bauholz“ und vor dem ersten Bau-Modus.
- `test_works_card_model`: Stillstandsgrund und Anweisung je Status; Puffer der Annahme; Felder
  nach Wechsel zurückgesetzt.

### 3.5 Screenshots

Neu: `aufgaben_start` (nach Kauf „Bauholz“, zu Fuß: Liste, Hinweis B, Pfeil),
`aufgaben_annahme` (Bau-Modus offen, Pfeil auf Bauland), `aufgaben_laeuft` (Kette ohne
Heizwerk läuft, Schritt „erstes Brett“), `einlegen_annahme` (Trage mit Stämmen vor der Annahme,
„E – Stämme einlegen“), `werk_handbetrieb` (Säge ohne Kraftwerk mit Bändern und Teilen).
Neu rendern: `bau_werkskarte`, `bau_werkskarte_band`, `werk_kraftwerk_rauch`, `werk_saege_baender`.
Befehl: `SHOTS="aufgaben_*,einlegen_*,werk_handbetrieb,bau_werkskarte*,werk_kraftwerk_rauch,werk_saege_baender" scripts/verify.sh`.

### 3.6 Abnahme

- [ ] Annahme → Sägewerk → Lager ohne Heizwerk läuft (Handbetrieb 50 %), mit Heizwerk 100 %.
- [ ] Stämme lassen sich per E in Annahme, Maschine und Band einlegen.
- [ ] Aufgabenliste am Rand + Pfeil, Schritte am echten Zustand (steht, verbunden, läuft, erstes
      Brett, verkauft), sichtbar auch außerhalb des Bau-Modus; Hinweis „B: Bau-Modus“.
- [ ] Werks-Karte: Name des Teils, Ein-/Ausgang mit Rate, Stillstandsgrund mit Anweisung, Rezept,
      Puffer; braucht/liefert.
- [ ] W6 ± 3 %, W7, W8 grün; Simulator-Standardlauf grün; Smoke baut und verkauft ohne Heizwerk.
- [ ] `scripts/verify.sh` grün, Screenshots angesehen.

---

## 4. Paket C – Welt und Wirtschaft (Branch `fabrik-c-welt`)

### 4.1 Umfang

1. **Spawn-Kulissen entfernen** (B7): `SiteOffice`, `FuelStation`, `LogYard`, `Hangar` aus
   `SiteKeepout.BUILDINGS` nehmen. Mitbereinigen: `base_buildings.gd` (Holzstapel `pile_1..3`,
   `pile_at`), `night_lights.gd:166-169`, `fleet_view.gd` (Kollision/Inneres, falls namentlich),
   `hauler_view.gd` `YARD_STOP` → **Holzankauf** als sichtbares Ziel der Rückezüge,
   `map_ui.gd:109`/`map_model.gd` Marker „Log yard“ weg, `balance.json` `world.log_yard_piles`
   und `defs_world.gd`. **Assets bleiben im Repo** (für den späteren Meilenstein „baubare
   Tankstelle/Hangar“), Manifest und `export_presets.cfg` unverändert → `test_export_presets`/
   `test_interiors` bleiben grün; `docs/CREDITS.md` unverändert. `interaction.gd`-Tabelle und
   `BLD_*`-Keys **nicht** anfassen (Besitz B bzw. nach dem Merge aufräumen, 5.3).
2. **Fahrzeuge selbst abstellen** (Entscheidung 9): Nach dem Kauf im Laden (`ShopCatalog` →
   `Fleet.buy`) startet beim nächsten freien Moment (zu Fuß, kein Dialog, kein Bau-Modus) ein
   **Platzier-Modus**: halbtransparenter Ghost des Modells vor dem Spieler, grün/rot nach
   `VehicleMotion.can_land_at` + Freiraum wie `FleetControl.free_spot` (keine Stämme, Gebäude,
   Maschinen, Fahrzeuge), Reichweite ≤ 30 m, **R** dreht, **Linksklick** setzt
   (`GameCommand.place`, gibt es), **Esc** stellt es wie bisher an den Heimatplatz. Flügler
   (Controller `wing`) bleiben automatisch an der Piste (Meldung). Kein Spielstand-Feld: die
   Instanz entsteht wie bisher am Heimatplatz und wird nur umgesetzt (`ensure_instances` bleibt).
   Neuer Knoten `VehiclePlacer` als Kind von `FleetControl` (kein Eingriff in `game_world.gd`
   oder `main.gd`; `FleetControl` erkennt neue Modelle selbst über `state.fleet_owned`).
3. **Karten-Marker** (B8, Entscheidung 10): `village` aus `MapModel.TERRAIN_POINTS` nehmen, bis
   das Flussdorf gebaut ist; die Werkssiedlung bei `Terrain.PAD_CENTER` als Siedlung markieren
   (neuer Key, z. B. `MAP_KIND_SETTLEMENT` „Werkssiedlung“). Pisten-Marker auf
   `Fleet.BASE_RUNWAY`, sichtbar erst ab dem Rodungsradius, ab dem die Piste sichtbar ist
   (≈ 400 m, Wert aus derselben Quelle wie `FleetView`).
4. **Produzenten** (Entscheidung 8, B6):
   - **Raten ÷ 10 und geglättet** (Startwerte, im Simulator zu prüfen):

     | Stufe | base_rate alt | neu | Sprung | Bäume/s je $ (neu) |
     |---|---|---|---|---|
     | P1 | 0,05 | 0,005 | – | 2,5e-5 |
     | P2 | 0,6 | 0,015 | ×3 | 2,4e-5 |
     | P3 | 3,3 | 0,15 | ×10 | 9,1e-6 |
     | P4 | 5,0 | 0,5 | ×3,3 | 1,4e-6 |
     | P5 | 13,92 | 1,392 | ×2,8 | 3,4e-7 |
     | P6 | 56,3 | 5,63 | ×4 | 3,2e-8 |
     | P7 | 178,6 | 17,86 | ×3,2 | 9,3e-9 |
     | P8 | 1520 | 152 | ×8,5 | 3,1e-9 |
     | P9 | 75 000 | 1500 | ×9,9 | 9,6e-10 |
     | P10 | 5,6e6 | 15 000 | ×10 | 3,0e-10 |

     P2 und P3 müssen mit, sonst halten „Sprung ≤ ×10“ (P3/P2) und „monoton fallend“ (P2 > P1)
     nicht. Kosten bleiben; wer statt der Rate lieber den Preis von P2 hebt, begründet es.
   - **Plätze:** je Stufe **20** (neuer Block `producer_slots: {base: 20}` in `balance.json`),
     erweiterbar über neue Upgrades im Pfad „Effizienz“ mit Effekt **`producer_slots_add`**
     (z. B. „Containerdorf I–III“, je +10, Preis nach Stufe). Kaufen über den Platz hinaus geht
     nicht (`Economy.can_buy_producer`, `max_buyable`, `buy_producer_max`); Anzeige
     „12/20 Plätze“ in Knoten-Karte und Shop-Zeile. Alte Spielstände über dem Limit behalten ihre
     Einheiten (kein Zwang, nur kein Nachkauf); keine Migration.
   - **Entlassen mit 50 % Erstattung:** neuer Befehl `producer_dismiss(id, n)` (GameCommand,
     Koop-tauglich, flache Argumente) → `Economy.dismiss_producer`: Erstattung 50 % der zuletzt
     gezahlten Stückpreise (`cost_of_n` rückwärts), Stückzahl sinkt, Meilenstein-Multiplikator
     rechnet neu, bereits gekaufte Upgrades bleiben. Knopf „Entlassen (+50 %)“ in
     `skill_node_card.gd`. Satire-Ton nüchtern („Freisetzung“, „Abfindung“), DE/EN neu geschrieben.
   - **Simulator:** neue statische Asserts „Sprung ≤ ×10“ und „Bäume je $ monoton fallend“ (statt
     nur geometrisches Mittel, `balance_checks.gd:77-78, 564-570`); Profile mit Plätzen; neuer Fall
     „Stufe weit vor der Zeit“ (Debug-Geld-Szenario: eine P9-Einheit mit 1e15 $ darf die sichtbare
     Welt nicht in < 10 min räumen). Danach **alle Profile neu messen**. Ziel: Vision bleibt
     (aktiv ≈ 10 h, normal ≈ 20 h, ungeschickt ≤ 40 h, werkmuffel > 60 h). Stellschrauben in
     dieser Reihenfolge: Upgrade-Multiplikatoren `producer_mult`, Platz-Upgrades, Meilensteine,
     Preise je Baum. **Liegt „normal“ danach außerhalb 15–28 h, nicht die Vision ändern**,
     sondern den gemessenen Stand und einen Vorschlag melden (Abschnitt 7, Punkt 1).
   - `test/unit/test_defs.gd:116` um Sprung- und Monotonie-Prüfung erweitern.

### 4.2 Dateien (Besitz C)

| Datei | Änderung |
|---|---|
| `src/core/site_keepout.gd`, `src/world/base_buildings.gd`, `src/world/fleet_view.gd`, `src/world/night_lights.gd`, `src/world/hauler_view.gd` | Kulissen weg, Rückezug-Ziel |
| `src/core/defs_world.gd` | `log_yard_piles` weg |
| `src/core/map_model.gd`, `src/ui/map_ui.gd`, ggf. `src/ui/map_style.gd` | Marker |
| `src/world/fleet_control.gd`, `src/world/vehicle_placer.gd` **neu**, `src/core/vehicle_place_check.gd` **neu** | Abstellen |
| `src/core/economy.gd`, `src/core/defs_slots.gd` **neu** (Parser `producer_slots` + Effekttyp; `defs.gd` nur 2–3 Zeilen Einhängung, Datei steht bei 988 Zeilen) | Plätze, Entlassen |
| `src/core/defs.gd` | nur Einhängung + Effekttyp-Konstante |
| `src/core/game_command.gd`, `src/core/game_session.gd` (964 Zeilen: höchstens ~10 Zeilen, Logik in `economy.gd`) | `producer_dismiss` |
| `src/core/shop_model.gd`, `src/core/skill_tree.gd`, `src/ui/skill_node_card.gd` | Plätze, Knopf (`skill_tree_view.gd` steht bei 999 Zeilen – **nicht** ändern) |
| `tools/balance_checks.gd` bzw. neu `tools/balance_checks_producers.gd`, `tools/balance_runner.gd` (993 Zeilen: Logik in neue Datei auslagern), `tools/balance_profiles.gd` | Asserts, Profile |
| `tools/smoke_fleet.gd`, `tools/smoke_world_checks.gd` | Gebäude, Abstellen |
| `tools/screenshot_place.gd` **neu** | Zustände `platz:<modell>[:bad]` |
| `tools/screenshot_hand.gd` | nur je ein Zweig `"platz"` direkt **nach** den `"trade"`-Zweigen (heute Zeilen 48–49 und 124–125) |
| `data/balance.json` | `producers` (Raten), neuer Block `producer_slots` direkt nach `producers`, neue Upgrades **am Ende** von `upgrades`, `world.log_yard_piles` entfernen |
| Tests: `test_site_keepout.gd`, `test_own_models.gd`, `test_map_model.gd`, `test_fleet.gd`, `test_fleet_world.gd`, `test_shop_access.gd`, `test_jungle_props.gd`/`test_nature_spots.gd` (falls Sperrflächen verschoben), `test_economy.gd`, `test_defs.gd`, `test_defs_simulation.gd`, `test_skill_tree.gd`, `test_shop_model.gd`, `test_balance_runner.gd`, neu `test_vehicle_place_check.gd`, `test_producer_slots.gd` | |
| `docs/FORTSCHRITT.md`, `docs/FREIE_WELT.md` (Zeilen 189, 211) | Produzenten, Spawn |
| `data/i18n/strings.csv` | siehe 5.1 (neue Zeilen nach `MAP_KIND_AIRSTRIP`) |
| `tools/screenshot_suite.sh` | Zeilen der Karten- (91–97), Fuhrpark- (168–171) und Gebäude-Zustände (303–316); neue Zustände nach `basislager_fuhrpark` |

**Nicht anfassen:** `interaction.gd`, `interact_control.gd`, `main.gd`, `game_world.gd`,
alle `build_*`-, `factory_*`- und `works_card*`-Dateien, `factory3` in `balance.json`.

### 4.3 Schritte

1. Kulissen raus, Tests/Smoke nachziehen (deterministische Verschiebung von Stümpfen und
   Requisiten erwartet; Prüfwerte in Tests nur dort ändern, wo sie an den Gebäuden hängen).
2. Karten-Marker + Test.
3. `VehiclePlaceCheck` (Core, getestet) → `VehiclePlacer` → Einbindung in `FleetControl`.
4. Produzenten: Defs (Plätze, Effekt), Economy (Cap, Entlassen), Befehl, UI-Knopf, Tests.
5. Raten in `balance.json`, Asserts im Simulator, **voller Simulator-Lauf aller Profile**
   (`VERIFY_FULL=1` nicht nötig; Simulator-Schritt reicht, Zeiten aus `build/sim/` ablesen),
   nachjustieren, Ergebnisse als Tabelle in den Bericht.
6. Screenshots, `verify.sh`, Bilder ansehen, Commit, Push.

### 4.4 Tests (GUT)

- `test_site_keepout`: vier Einträge weg, Wachturm/Landeplätze/Windsack bleiben.
- `test_map_model`: kein `K_VILLAGE` aus dem Manifest; Siedlungs-Marker bei `PAD_CENTER`;
  Piste bei `BASE_RUNWAY` erst ab Sichtbarkeits-Radius; kein Holzplatz-Marker.
- `test_vehicle_place_check`: frei/belegt (Stamm, Maschine, Fahrzeug, Gebäude), Hang zu steil,
  zu weit; Flügler automatisch.
- `test_economy`/`test_producer_slots`: Kauf bis 20, 21. scheitert; Upgrade +10 erlaubt 30;
  Entlassen erstattet genau 50 % der letzten Stückpreise; Zahl sinkt; Meilenstein fällt zurück.
- `test_defs`: Sprung ≤ ×10, Bäume/$ streng fallend, `producer_slots` validiert.
- `test_commands`/Koop-Determinismus: `producer_dismiss` über `GameSession.apply`, Digest gleich.

### 4.5 Screenshots

Entfallen (aus `screenshot_suite.sh` streichen): `gebaeude_innen_baubuero`,
`gebaeude_innen_halle`, `gebaeude_innen_kasse`, `gebaeude_innen_platzwart`,
`gebaeude_tuer_baubuero`.
Neu rendern: `gebaeude_basislager`, `basislager_fuhrpark`, `fuhrpark_parkplatz`, `fuhrpark_heli`,
`fuhrpark_flugfeld`, `karte_gross`, `karte_markierung`, `minimap`, `personal_karte_zone`.
Neu: `fahrzeug_platzieren` (Pickup-Ghost grün), `fahrzeug_platzieren_rot` (Ghost auf Stamm),
`baum_produzent_plaetze` (Knoten-Karte P1 mit „20/20 Plätze“ und „Entlassen“).
Befehl: `SHOTS="gebaeude_basislager,basislager_*,fuhrpark_*,karte_*,minimap,personal_karte_zone,fahrzeug_*,baum_produzent_*" scripts/verify.sh`.

### 4.6 Abnahme

- [ ] Fuel Stop, Log Yard, Site Office, Hangar stehen nicht mehr; Holzankauf und Laden stehen;
      Rückezüge fahren sichtbar zum Holzankauf.
- [ ] Gekauftes Fahrzeug wird per Ghost (grün/rot) selbst abgestellt; Esc = Heimatplatz.
- [ ] Karte: Siedlungs-Marker auf der Werkssiedlung, kein Marker auf leerer Terrasse; Piste am
      echten Ort und erst sichtbar, wenn die Piste sichtbar ist.
- [ ] Produzenten ≈ 10× schwächer, Sprünge ≤ ×10, Bäume/$ monoton (Assert); 20 Plätze je Stufe,
      Ausbau per Upgrade; Entlassen erstattet 50 %.
- [ ] Simulator: alle Profile gemessen, Tabelle alt/neu im Bericht; G-/W-Asserts grün oder
      begründet; Vorschlag für PLAN-Zielzeiten.
- [ ] `scripts/verify.sh` grün, Screenshots angesehen.

---

## 5. Gemeinsame Dateien und Merge-Regeln

### 5.1 Geteilte Dateien

| Datei | A | B | C |
|---|---|---|---|
| `data/i18n/strings.csv` | ändert Zeilen `BUILD_KEY_*` (heute 1251–1260), löscht `BUILD_TUT_STEP`, `BUILD_TUT_JAM`, `BUILD_TUT_DISMISS`; **neue Zeilen direkt nach `BUILD_KEY_EXIT`** | ändert **keine** bestehende Zeile; **neue Zeilen direkt nach `CARD_CLOSE`** (heute 1297) | darf `MAP_KIND_VILLAGE`/`MAP_KIND_YARD` ändern oder löschen; **neue Zeilen direkt nach `MAP_KIND_AIRSTRIP`** (heute 1478) |
| `data/balance.json` | – | nur `factory3.parts[sawmill]` | `producers`, neuer Block nach `producers`, `upgrades` am Ende, `world.log_yard_piles` |
| `tools/screenshot_suite.sh` | nur `bau_*`-Block | neuer Block nach `werk_grossblock` | Karte, Fuhrpark, Gebäude + neuer Block nach `basislager_fuhrpark` |
| `tools/screenshot_hand.gd` | – | Zweig `"aufgabe"` nach `"bau"` | Zweig `"platz"` nach `"trade"` |
| `docs/HOLZWIRTSCHAFT.md` | 7.2–7.7 | 3, 6, 7.8 | – |
| `docs/PLAN.md` | **keiner** – Änderungslog-Text in den Abschluss-Bericht; der Koordinator trägt ein | | |
| `src/main.gd` | – | ≤ 15 Zeilen | – |
| `src/core/game_state.gd` (`SAVE_VERSION`) | – | nur falls unvermeidbar (Abschnitt 3.1.3) | – |

Regeln:
- Zeilen-Anker gelten am Stand `219c1f8`; neue Zeilen immer **direkt hinter** dem Anker, nie am
  Dateiende.
- Keine Datei über 1000 Zeilen; nahe am Limit: `game_world.gd` (976), `screenshot.gd` (995),
  `skill_tree_view.gd` (999), `defs.gd` (988), `defs_progress.gd` (994), `balance_runner.gd` (993),
  `game_session.gd` (964) – neue Logik in neue Dateien.
- Neue `class_name`s eindeutig mit Paket-Vorsilbe im Kopf-Kommentar („Fabrik-Umbau Paket X“).
- Fremd-Tests nur minimal und im Bericht genannt.
- Jeder Branch: `scripts/verify.sh` (Standardlauf) grün + eigene `SHOTS`, Commit, **Push ohne
  Force**, **kein PR** (der Koordinator merged mit Skill `integrieren`).

### 5.2 Reihenfolge beim Merge

1. **B** zuerst: berührt den Werk-Kern (Sim, Planungsrechner, Defs) und ändert die Simulator-
   Grundlage, auf der C misst.
2. **A** danach: entfernt die alte Tutorial-Tafel aus dem Bau-Modus; erst mit B ist die neue
   Aufgabenliste da. Erwartete Konflikte: keine in Code; in `strings.csv`/`screenshot_suite.sh`
   nur bei verletzten Ankern.
3. **C** zuletzt; danach **Simulator erneut laufen lassen** (Bs Handbetrieb verschiebt die frühe
   Werksphase). Weichen die Profile um mehr als 5 % von Cs Bericht ab, kleine Nachkalibrierung
   (C-Agent fortsetzen).
4. Danach `VERIFY_FULL=1 scripts/verify.sh` (CI) und exe (normal + Debug).

### 5.3 Aufräumen im Merge-Commit (Koordinator)

- `src/core/build_tutorial.gd` (+ `.uid`) löschen, den Tutorial-Test in
  `test/unit/test_build_hud_model.gd` (`test_tutorial_steps_follow_the_stock`) entfernen, Zeilen
  `BUILD_TUT_1..3` löschen (nach A und B tot).
- Optional: Einträge `SiteOffice`, `FuelStation`, `LogYard`, `Hangar` aus der Tabelle in
  `interaction.gd` (Zeilen 69–73) und die Keys `BLD_SITE_OFFICE`, `BLD_FUEL_STATION`,
  `BLD_LOG_YARD`, `BLD_HANGAR` löschen (nach C tot).
- `BuildMenuModel.power_line` um `unpowered_pct` ergänzen (Schnittstelle 2.7), Key aus B nutzen.
- `test_i18n_keys` (keine toten Keys) muss danach grün sein.

### 5.4 Risiken

| Risiko | Wirkung | Gegenmittel |
|---|---|---|
| Handbetrieb verschiebt W-Asserts und Simulator-Zeiten | B rot oder Cs Zahlen veralten | B misst W1–W12; C misst nach dem Merge neu (5.2.3) |
| Produzenten ÷10 + 20 Plätze → Finale (390 Mrd.) in 40 h nicht erreichbar | Vision verletzt | Stellschrauben-Reihenfolge 4.1.4; sonst melden statt Vision ändern (Abschnitt 7, Punkt 1) |
| Klick→Klick-Bänder mit Ersatz von Bandstücken: Teile auf dem ersetzten Stück gehen verloren, Undo-Gruppen | Datenverlust klein, Undo unvollständig | Test (c) in 2.4; Teile vorher auf das Nachbarstück schieben ist nicht nötig, aber im Bericht nennen |
| Modell-Vorschaubilder im Menü (SubViewport) kosten Zeit beim ersten Öffnen | Ruckler | einmalig, gecacht, in Häppchen über Bilder verteilt |
| Screenshots verschieben sich durch das Entfernen der Gebäude (Sperrflächen) | viele Bilder neu | nur die in 4.5 genannten prüfen; CI-Vollauf nach dem Merge |
| Taste B: Hinweis „B: Bau-Modus“ vs. `HINT_PLACE_STAND` („B“ im Hinweis, Aktion `place_stand`) | widersprüchliche Hinweise | B prüft die echte Belegung von `place_stand` und gleicht Hinweise an |
| Alte Spielstände mit > 20 Einheiten | Anzeige „80/20“ | erlaubt (kein Nachkauf), Anzeige „voll“; Screenshot-Argumente mit `--bought=p1:80` unverändert lassen |
| Paralleler Test-Bruch in fremden Dateien | Merge-Konflikt | nur Assert-Zeilen, im Bericht nennen |

---

## 6. Änderungslog-Einträge für `docs/PLAN.md` (Koordinator)

**Vor dem Start der Agenten** (unter „Änderungslog“ am Ende anhängen):

> - 2026-12-02 (Fabrik-Umbau nach Playtest, Planung): Fehlerbericht `docs/BUGS_FABRIK_2026-12-02.md`
>   und User-Entscheidungen: Bau-Menü auf **Q** wie Satisfactory (Kategorien Produktion, Logistik,
>   Fundamente, Strom; Schnellleiste 1–0; Q = Schnellkauf nur außerhalb des Bau-Modus); Bänder per
>   Klick → Klick mit Einrasten, Kurve am Bandende, Zusammenführung bei seitlichem Auftreffen,
>   Port-Pfeile; Abriss 100 % Erstattung; Fundamente freiwillig mit automatischer Ebene; **erste
>   Kette ohne Heizwerk-Pflicht** (Sägewerk im Handbetrieb 50 %, Abweichung von
>   `docs/HOLZWIRTSCHAFT.md` 6/7.8, Grund: Henne-Ei beim Anheizen, Befund 3); Einlegen per E;
>   Aufgabenliste mit Weltpfeil am echten Zustand statt Tutorial-Tafel; Schild am Fadenkreuz nennt
>   das anvisierte Teil; Produzenten ≈ 10× schwächer, Sprünge ≤ ×10, Bäume/$ monoton, 20 Plätze je
>   Stufe (Ausbau per Upgrade), Entlassen mit 50 % Erstattung; Spawn-Kulissen (Fuel Stop, Log Yard,
>   Site Office, Hangar) entfernt, Fahrzeuge werden nach dem Kauf selbst abgestellt; Karten-Marker
>   für Siedlung und Piste korrigiert. Umsetzung in drei parallelen Paketen
>   (`docs/PLAN_FABRIK_UMBAU.md`).

**In Abschnitt 5** (nach M5.11, vor M5.12) einen Block „Fabrik-Umbau nach Playtest 2026-12-02
(Pakete A–C)“ mit Verweis auf dieses Dokument; **unter „Ideen“** neu: „Baubare Tankstelle und
Hangar (eigener Meilenstein; Assets `interiors/fuel_station_open`, `garage_hangar_open` liegen
bereit; Tanken als Spielmechanik offen)“ und bei M5.13 Punkt 5 der Vermerk „Flussdorf: Karten-
Marker erst mit dem Bau zurück“.

**Nach jedem Merge** (Text liefern die Agenten im Bericht, der Koordinator kürzt):
- Paket B: Handbetrieb `unpowered_pct` (Werte, W6-Zelle, W-Asserts), Einlegen per E,
  `FactoryTasks` (Schritte), ggf. `SAVE_VERSION`.
- Paket A: Q-Menü, Schnellleiste, Pipette auf Mittelklick (Abweichung von HOLZWIRTSCHAFT 7.2: Q
  war Pipette), Klick→Klick-Bänder, Auto-Ebene, Legende über Keys.
- Paket C: Raten-Tabelle alt/neu, Plätze, Entlassen, **gemessene Profilzeiten alt/neu** und die
  daraus folgenden Zielzeiten in Vision/Abschnitt 2.3 (begründet), entfernte Kulissen,
  Fahrzeug-Abstellen, Marker.

---

## 7. Offene Punkte (Rückfrage beim User)

1. **Spielzeit nach dem Produzenten-Umbau:** Erreicht „normal“ mit ÷10 und 20 Plätzen das Finale
   nicht in 15–28 h, soll dann (a) die Vision länger werden, (b) das Werk/die Hand mehr Bäume
   bringen oder (c) die Platz-Upgrades stärker sein? C misst und schlägt vor.
2. **Personal M6** (Werks-Rollen, Crews über `staff_hire`) ist von „10× schwächer“ ausgenommen,
   weil der Bericht zeigt, dass nur P1–P10 gemeint waren. Stimmt das?
3. **Schnellleiste speichern?** Heute nur je Sitzung. Soll sie in den Spielstand (dann
   `SAVE_VERSION`) oder in die Einstellungen?
4. **Plätze je Stufe oder gesamt?** Plan: 20 je Stufe. Alternative: ein gemeinsamer Pool.
5. **Handbetrieb-Anteil 50 %** und ob außer dem Sägewerk weitere frühe Maschinen (Entrinder,
   Hacker) ohne Strom laufen dürfen.
6. **B9.5** Annahme zieht gelieferte Stämme vom Händler ab, auch wenn das Werk steht – lassen,
   abschaltbar machen oder nur bei laufendem Werk?
7. **Fahrzeug-Abstellen auch beim Herbeirufen** (Fahrzeug-Rad) statt automatischer Lieferung?
   Plan: nur nach dem Kauf.
8. **Tankstelle/Hangar als baubare Gebäude:** eigener Meilenstein, Einordnung (vor/nach M6.5)
   offen.

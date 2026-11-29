# KAHLSCHLAG – Projektplan (Arbeitstitel)

> Ein satirisches 3D-Incremental-Game: Rode den gesamten Amazonas-Regenwald – von der stumpfen Axt bis zu selbstreplizierenden Nanobots.

Stand: 2026-11-28 · Status: **Planung v2 (Review eingearbeitet, wartet auf Freigabe durch den User)**

---

## 0. Zusammenfassung

| Thema | Entscheidung |
|---|---|
| Engine | **Godot 4.7.2 (stable)**, GDScript mit statischer Typisierung |
| Renderer | **Compatibility (OpenGL 3)** – läuft auf fast jedem PC, und Cloud-Screenshots sehen so aus wie beim User. Forward+ ist eine spätere Option. |
| Grafikstil | Low-Poly-Diorama, bunt und „niedlich“ als bewusster Kontrast zum düsteren Thema |
| Assets | Anfangs prozedurale Platzhalter, danach CC0-Pakete (Quaternius, KayKit, Kenney); per Skript in Blender erzeugte Modelle nur optional |
| Ziel | **390 Milliarden Bäume** (realer Schätzwert für Amazonien), endlich, Spielzeit **2–4 h** |
| Zahlen | `float` (64 bit) hinter einem Formatter; Kapital realistisch ≤ 1e15 |
| Balancing-Daten | **`data/balance.json`** (eine Datei, wird von Hand und vom Simulator bearbeitet), beim Start in typisierte Def-Klassen geladen |
| Tests | GUT (headless), Balancing-Simulator mit festen Bedingungen, Smoke-Tests, Xvfb-Screenshots |
| Builds | **Ab M0** baut die CI eine Windows-`.exe` (plus Linux); macOS nur „best effort“ (unsigniert) |
| Arbeitsweise | Claude entwickelt in der Cloud und prüft sich selbst; der User spielt lokal (Build-Download oder Editor) und gibt pro Meilenstein Playtest-Feedback |

### Annahmen (vom User noch nicht bestätigt – bitte prüfen)
1. **3D-Diorama** statt 2D.
2. **Satirischer Ton** (Konzernsprache, News-Ticker, schwarzer Humor). Die Kritik steckt in der Mechanik, ohne Moralpredigt. Ton-Regeln siehe 2.5.
3. **Endliches Spiel** mit Abspann bei 0 %. „Neuer Wald“ (NG+) erst nach dem MVP.
4. **Hybrid**: anfangs aktiv, später überwiegend idle. Offline-Fortschritt **max. 2 h bei 50 % Effizienz**, die Nanobot-Phase läuft nur live.
5. **Plattformen**: Windows zuerst, Linux nebenher, macOS „best effort“.
6. **Sprache**: Deutsch zuerst, Englisch bis M4 als Platzhalter; alle Texte über Übersetzungs-Keys.

---

## 1. Erkenntnisse aus der Recherche

### 1.1 Vergleichsspiele
- **Moon Sweepers** (Okt. 2026, ~77 % positiv): Die absurde Prämisse kommt an. **Hauptkritik: Die Werkzeug-Leiter endet weit vor dem Ziel, und der Prozentbalken bewegt sich kaum.** → Die letzte Stufe (Nanobots) beendet das Spiel garantiert, und der Fortschritt wird primär **logarithmisch** gezeigt (2.4).
- **Drink the Ocean**: Fortschritt ist physisch sichtbar (Wahrzeichen tauchen auf); danach kommt ein neuer Ozean (NG+). → Wir übernehmen Wahrzeichen und später „neuer Wald“.
- **Clearing** (itch.io, ~30 min): Kritik „nur ein Clicker“ und fehlende Zahlen. → Automatisierung, klare Zahlen, aktive Mechaniken bis zum Ende (2.6).
- **Universal Paperclips / Plague Inc.**: Satire über nüchterne Mechanik und eine Welt, die reagiert (Ticker).

### 1.2 Inkrementelle Mathematik (Pecorella, „The Math of Idle Games“)
- Kosten: `cost(k) = base · r^k`, r = 1.12–1.15; n Stück: `base · r^k · (r^n − 1)/(r − 1)`; Maximum: `n = floor(log(geld·(r−1)/(base·r^k) + 1) / log r)`
- Produktion linear in der Anzahl; Meilenstein-Multiplikatoren nötig.
- **Achtung (Review K1):** Pecorellas Faustwerte (Produktion ×8–20 pro Stufe) gelten für *offene* Spiele. Bei einem **festen Ziel** von 3,9e11 wäre der Wald damit schon bei P7/P8 leer. Für uns gelten deshalb die Budgets in 2.3.

### 1.3 Echte Zahlen
- ~**390 Mrd.** Bäume, ~**16.000 Baumarten** (ter Steege et al. 2013, *Science*)
- ~5,5 Mio. km² → ca. 70.000 Bäume/km²
- Reale Abholzung (Brasilien, PRODES 2024/25): ~5.800 km²/Jahr ≈ 400 Mio. Bäume/Jahr → Satire-Meilenstein „Du rodest jetzt schneller als die gesamte reale Holzindustrie.“

### 1.4 Technik
- **Bäume:** `MultiMeshInstance3D`, Instanzen nach **Rodungsrang sortiert**, dann genügt `visible_instance_count`. `instance_count` wird zur Laufzeit nie geändert.
- **`--headless` erzeugt keine Pixel.** Screenshots daher mit `xvfb-run` + `--rendering-driver opengl3` + Mesa llvmpipe. **fps unter llvmpipe sind nicht aussagekräftig.**
- **Spielstände nur als JSON**, niemals als `Resource`, `str_to_var` oder `get_var(true)` (Code-Ausführung beim Laden).
- **MCP / Skills:** Im Katalog gibt es keine Godot-Skills. Community-MCPs (Coding-Solo/godot-mcp, Erodenn/godot-mcp-runtime) **nutzen wir vorerst nicht**: `verify.sh` genügt und spart eine Abhängigkeit. hibi/godot-claude-kit dient nur als Vorlage für unsere Skripte.

---

## 2. Game Design

### 2.1 Kernschleife
```
Bäume fällen (Klick/Automatik) → Holz verkaufen → Kapital ($) → Maschinen/Upgrades
      ↑                                                            ↓
 Wahrzeichen, Ereignisse, Ticker  ←  Wald schrumpft sichtbar  ←  mehr Bäume/s
```
- **Eine Hauptwährung**: Kapital. Einnahmen = Bäume × `preis_pro_baum`.
- **Zwei getrennte Fortschrittsachsen** (Review K1):
  1. **Baumrate** (Bäume/s) – bestimmt den Fortschritt zum Ziel.
  2. **Preis pro Baum** – steigt über die Veredelungskette: Brennholz → Bauholz → Tropenedelholz → Palmöl-Flächen → CO₂-Zertifikate „aus nachhaltiger Rodung“ → Biomasse-Derivate …
  
  So kann das Einkommen stark wachsen, ohne dass der Wald zu früh leer ist.

### 2.2 Werkzeug-Leiter

**Klick-Werkzeuge:** K1 Stumpfe Scheiß-Axt (7 Klicks pro Baum, der Griff wackelt) → K2 Rostige Axt → K3 Stahlaxt → K4 Motorsäge.
**Klick-Stärke danach:** Basis **+ x % der aktuellen Bäume/s**, in jeder Produzentenstufe upgradebar. Dadurch bleibt Klicken bis zum Ende relevant.

| # | Produzent | Besonderheit / Satire |
|---|---|---|
| P1 | Tagelöhner | „Mindestlohn ist ein Vorschlag“ |
| P2 | Kettensägen-Trupp | |
| P3 | Bulldozer | |
| P4 | Harvester | |
| P5 | „Kontrollierte“ Brandrodung | Hohe Baumrate, aber **weniger $/Baum** (das Holz verbrennt) – kleiner Mechanik-Gag |
| P6 | Holzkonzern-Tochterfirma | Lobby-Upgrades senken Ereignis-Kosten |
| P7 | Laser-Drohnenschwarm | |
| P8 | Roboterfabrik | Produziert P7. Gekaufte und produzierte P7 werden **getrennt gezählt**; Kosten und Meilensteine zählen nur die gekauften. |
| P9 | Orbitaler Schneidelaser | |
| P10 | Selbstreplizierende Nanobots | Echt exponentiell; beendet das Spiel in ≤ 10 min, **nur live** |

**Upgrades je Produzent (MVP):** 3–4 Multiplikatoren, Meilensteine bei 10/25/50/100 Stück, dazu **3–4 Entweder-oder-Upgrades** über das ganze Spiel verteilt. Beispiel: „Subunternehmer (+Rate, −$/Baum)“ vs. „Zertifiziertes Holz (+$/Baum, −Rate)“. **Synergien zwischen Produzenten erst nach dem MVP.**

### 2.3 Balancing-Budgets & Pacing-Ziele (werden vom Simulator geprüft)

**Budgets pro Produzentenstufe (Richtwerte):**
- Effektive Baumrate (Basis × Anzahl × alle Multiplikatoren): **×7–8 pro Stufe**
- Start ~0,4 Bäume/s → beim Freischalten von P10 **~2–4e7 Bäume/s**
- Preis pro Baum: **×2–4 pro Stufe** (Veredelung)
- Einkommen damit ×20–30 pro Stufe, passend zu Stufenkosten ×20–40
- Kapital bleibt ≤ ~1e15

**Pacing-Ziele (Asserts im Simulator):**
- Erster Kauf nach < 30 s, erstes Werkzeug-Upgrade nach < 60 s
- Neue Produzentenstufe alle 10–20 min (Profil „aktiv“)
- Nie länger als 3 min ohne kaufbares Upgrade (aktiv)
- **Der Wald ist nicht leer, bevor P10 freigeschaltet wird**
- **Fortschritt beim Freischalten von P10: zwischen 2 % und 10 %**
- Nach dem Freischalten von P10: ≤ 10 min bis 0 %
- Gesamtzeit: 2–4 h für das Profil „aktiv“; die Profile „idle“ und „kauft ungeschickt“ dürfen es nicht in < 1,5 h schaffen und nie festhängen

### 2.4 Den Fortschritt lebendig halten (Review K2)
Rechnerisch steht der lineare Balken stundenlang bei ~0 %, und über 95 % fallen in den letzten 10 Minuten. Das ist **gewollt und Teil der Satire**, muss aber bewusst inszeniert werden:
- **Primäre Anzeige: die Log-Leiste** (Größenordnungen) plus **„Nächstes Wahrzeichen“** mit eigenem Balken
- Die Prozentzahl ist der Gag: „99,9999997 % Regenwald übrig“ (berechnet direkt aus `gefällt/ziel`, nicht als `100 − x`, wegen der Genauigkeit)
- **Wahrzeichen logarithmisch verteilt, etwa alle 5–8 min eines** (~25–30 Stück): Fußballfeld → Central Park → Monaco → Berlin → Saarland → Belgien → Deutschland → … → „Der ganze Amazonas“. Jedes bringt eine Ticker-Meldung und ein Achievement.
- **Zoomstufen** (8–10, siehe 3.4), etwa eine pro Produzentenstufe
- **Welt-Feedback**: Boden von sattem Grün zu Beige und Grau, Smog-Nebel, fliehende Tiere am Rand (Wirkung im Playtest gezielt abfragen)
- Icons als Texturen, **keine Emojis** im UI (die Standardschrift stellt sie nicht dar)

### 2.5 Satire-Ebene & Ton-Regeln
- **News-Ticker** mit eskalierenden Meldungen („Experten empfehlen, weniger zu atmen“)
- **Quartalsbericht-Pop-up** etwa alle 15 min
- **Baumarten-Zähler**: „Baumarten eingestellt: 4.112 / 16.000“
- Die Upgrade-Texte werden mit der Zeit immer „corporater“
- **Ende**: Der letzte Baum fällt live, Stille, eine leere Ebene, danach Statistik (Spielzeit, Baumarten, CO₂). Keine Moralpredigt.
- **Ton-Regeln (kommen in `CLAUDE.md`):**
  - keine realen Firmen, Marken oder Politiker
  - keine Witze über Indigene oder Opfer
  - Zielscheibe ist allein die Konzernlogik, nicht der Spieler
  - Gags werden pro Sprache neu geschrieben, nicht übersetzt

### 2.6 Funktionsumfang

**MVP (Pflicht):**
- Klicken (mit Skalierung über die Bäume/s), 10 Produzenten, Kaufen ×1/×10/×Max, Upgrades inkl. Entweder-oder
- Veredelungskette ($/Baum)
- **Ereignisse**:
  - „Umweltprüfer“ erscheint → anklicken = „Bestechung“ = zeitlich begrenzter Bonus (Belohnung für aktives Spiel)
  - Widerstand (Gerichtsstopp, Blockade): −50 % Produktion, bis bezahlt wird (Kapitalsenke und Satire)
- **Aktives Finale**: Klicks oder „Überhitzen“ beschleunigen die Nanobot-Replikation (mit Risiko), statt 10 min nur zuzusehen
- Autosave, Offline-Fortschritt (2 h / 50 %, siehe 3.3) mit „Während du weg warst“-Dialog
- Zahlenformat (an die Locale gekoppelt; ab 1e15 umschaltbar auf wissenschaftlich)
- Wahrzeichen + Wahrzeichen-Achievements, Ticker, Quartalsberichte, Ende + Statistik
- Einstellungen (Lautstärke, Zahlenformat, Sprache, Grafikqualität, Fenster)
- Lizenz-Screen im Spiel

**Nach dem MVP:** Weitere Achievements, Synergien, NG+ „Neuer Wald“ (Kongo, Borneo, Taiga) mit Prestige, Steam/itch.io, Web-Export.
**Bewusst weggelassen:** Mehrere Währungen, tiefe Skill-Bäume, Multiplayer.

---

## 3. Technische Architektur

### 3.1 Ordnerstruktur
```
regenwald-incremental/
├── project.godot
├── export_presets.cfg         # ab M0 (Windows, Linux, macOS)
├── CLAUDE.md                  # Konventionen, Ton-Regeln, Verify-Befehle
├── docs/                      # PLAN.md, BALANCING.md, CREDITS.md
├── addons/gut/                # Testframework (eingecheckt)
├── data/
│   ├── balance.json           # Produzenten, Upgrades, Veredelung, Ereignisse, Wahrzeichen
│   └── i18n/strings.csv       # Übersetzungen DE/EN
├── src/
│   ├── core/                  # REINE Logik (RefCounted), keine Nodes → unit-testbar
│   │   ├── defs.gd            # typisierte Def-Klassen + Loader/Validator für balance.json
│   │   ├── economy.gd         # Kosten-/Produktionsformeln, buy_max
│   │   ├── game_state.gd      # Datenmodell (serialisierbar)
│   │   ├── simulation.gd      # tick(dt), analytische Offline-Integration
│   │   ├── forest_mapping.gd  # (gefällt, seed) → Zoomstufe + sichtbare Instanzen
│   │   └── number_format.gd
│   ├── autoload/              # GameManager, SaveManager, EventBus, Debug
│   ├── world/                 # ForestRenderer, Kamera, Effekte, Picking
│   └── ui/                    # HUD, Shop, Ticker, Dialoge, Debug-Menü
├── scenes/
├── assets/{models,textures,audio,fonts}
├── tools/
│   ├── balance_sim.gd         # Headless-Simulator (mehrere Spieler-Profile, fester Seed)
│   ├── smoke_test.tscn
│   └── screenshot.tscn
├── scripts/
│   ├── verify.sh
│   └── blender/*.py           # optional
├── test/                      # GUT-Tests
└── .github/workflows/ci.yml
```

### 3.2 Schichten
1. **Core** (reines GDScript): Formeln, Zustand, `tick(dt)`, Abbildung von Fortschritt auf Instanzen. Keine Abhängigkeit von Szenen. Hier liegen ~80 % der Tests.
2. **GameManager** (Autoload): Logik-Takt mit fester Rate (10 Hz), Signale über den EventBus.
3. **Präsentation** (World + UI): liest den Zustand nur und reagiert auf Signale.

### 3.3 Daten, Spielstand & Offline (Review K4, W4)
- **Statische Spieldaten** in `data/balance.json`: handgeschriebene `.tres` sind ohne Editor fehleranfällig und für Parameter-Sweeps unhandlich. Der Loader validiert das Schema beim Start und in Tests.
- **Spielstand** als JSON in `user://savegame.json`:
  - Feld `version` + Migrationsfunktionen (mit Test)
  - atomar schreiben (Temp-Datei → umbenennen; **Verhalten unter Windows vor M1 prüfen**) und eine `.bak`-Kopie behalten
  - Autosave alle 30 s und beim Schließen (`NOTIFICATION_WM_CLOSE_REQUEST`)
- **Offline-Fortschritt:**
  - `dt = clamp(jetzt − last_saved, 0, 2 h)`, Effizienz 50 %
  - **analytisch integriert** (geschlossene Formen inkl. P8→P7-Kette)
  - **offline wird nie gekauft**
  - **Die Nanobot-Phase wird offline nicht simuliert**: Ist P10 aktiv, pausiert sie bis zur Rückkehr. Der letzte Baum fällt immer vor den Augen des Spielers.

### 3.4 Wald-Rendering (Review K3, W2, W8)
- **8–10 Zoomstufen** mit Faktor ~10–15 je Stufe, etwa eine pro Produzentenstufe (Stufe 1: ~1.000 Bäume … letzte Stufe: 390 Mrd.).
- **Der Renderzustand ist eine reine Funktion von `(gefällt, seed)`** (`forest_mapping.gd`):
  - Zoomstufe *s* = kleinste Stufe mit `gefällt < C_s`
  - sichtbar gefällte Anteile = `gefällt / C_s`
  - Sprünge (Offline, Debug-Zeitraffer, Laden) überspringen Stufen ohne Animation
  - testbar ohne Grafik
- **Rodungsmuster:** von der gerodeten Mitte bzw. von Straßen **nach außen** (Fischgräte). Der Startzustand jeder Stufe ist exakt `1/Faktor` der Fläche gerodet; das ist die vorherige Stufe, verkleinert sichtbar.
- **Instanzen je MultiMesh nach Rodungsrang sortiert** → nur `visible_instance_count` wird gesetzt. Tauschen nur für frei angeklickte Bäume in Stufe 1–2.
- **Maßstab:**
  - Stufen 1–2: Einzelbäume + Stümpfe + Fall-Animation
  - ab Stufe 3: **Baumgruppen- bzw. Kronendach-Meshes**, dazu eine eingeblendete Maßstabsangabe („1 Symbol = 1 km²“)
  - Der Klick trifft dann ein Waldstück und bringt Klick-Stärke × Effekt (Späne, Rauch, Zahl)
- **Picking:** MultiMesh-Instanzen haben keine eigenen Collider. Stattdessen Strahl gegen die Bodenebene und Gitter-Lookup der nächsten Instanz bzw. Kachel. `custom_aabb` pro Chunk setzen.
- **Leistungsbudget:**
  - ≤ **3 Mio. sichtbare Dreiecke**
  - Fern-LOD ≤ 60–100 Dreiecke pro Baum/Gruppe (über `visibility_range`)
  - Schatten nur im Nahbereich
  - Ziel 60 fps auf Mittelklasse-PC bzw. Intel Iris Xe; **wird nur lokal beim User gemessen**
- Boden-Zustände, Smog-Nebel, Sättigung und Wind-Shader hängen am Fortschritt.

### 3.5 Zahlen
- `float` reicht (Ziel 3,9e11, Kapital ≤ ~1e15).
- `NumberFormat`: an die Locale gekoppelt (DE: Dezimalkomma, Tsd./Mio./Mrd./Bio.; EN: K/M/B/T); wissenschaftliche oder technische Notation umschaltbar.
- Texte ohne Pluralabhängigkeit formulieren (das CSV-Übersetzungsformat kann keine Pluralformen).

---

## 4. Entwicklungs- und Prüf-Workflow

### 4.1 Rollen
- **Claude (Cloud):** Code, Tests, Balancing, Screenshots, CI
- **User (lokal):** den Build aus GitHub Actions herunterladen *oder* `git pull` → Godot-Editor → F5. Pro Meilenstein Playtest-Checkliste (5–8 Fragen), bei Bedarf Telemetrie-CSV schicken.

### 4.2 `scripts/verify.sh` – ein Befehl, ein Ergebnis
1. `godot --headless --import`
2. **Parse-Prüfung**: alle `.gd`/`.tscn` laden. `SCRIPT ERROR`/`ERROR:` im Log = Fehlschlag, mit **Erlaubnisliste** für harmlose Meldungen. `--audio-driver Dummy`. **GDScript-Warnungen als Fehler** (untypisierte Deklarationen u. a.).
3. **gdlint/gdformat** (gdtoolkit)
4. **GUT-Tests** (Core, Speichern/Laden, Migration, Formatter, Offline, `forest_mapping`, **Prüfung der Übersetzungs-Keys**, Schema von `balance.json`)
5. **Balancing-Simulator** (fester Seed, Profile aktiv/idle/ungeschickt, Laufzeitbudget) → prüft die Asserts aus 2.3 und schreibt CSV-Kurven
6. **Smoke-Test**: Hauptszene ca. 600 Frames, simulierte Klicks, Debug-Zeitraffer bis zum Ende
7. **Screenshots** (`xvfb-run`, opengl3, nach `frame_post_draw` und einigen Aufwärm-Frames): Weltansicht pro Zoomstufe + UI in DE/EN bei 1280×720 und 1920×1080 (Textüberlauf); Prüfung auf leere Bilder. Claude sieht sich die PNGs an.

### 4.3 CI (GitHub Actions) – ab M0
`chickensoft-games/setup-godot` (Templates im Cache) → `verify.sh` → Export Windows `.exe` + Linux (+ macOS best effort) → Builds als Artefakte.

### 4.4 Die Mitte des Spiels testbar machen (Review W6)
- **Debug-Menü** (nur in Debug-Builds): Zeitraffer ×10/×100, Kapital setzen, **Checkpoint-Spielstände pro Produzentenstufe** laden
- **Telemetrie-CSV lokal ab M2** (Zeitstempel, Käufe, Rate, Fortschritt), die der User nach Playtests schicken kann

---

## 5. Meilensteine

Aufwand grob in „Sessions“ (eine konzentrierte Arbeitssession mit Claude). Jeder Meilenstein endet mit einem Abnahmekriterium und einem Git-Tag.

### M0 – Fundament, Werkzeuge & Export (1–2 Sessions)
1. GitHub-Repo anlegen und an die Session anhängen
2. Godot 4.7.2 (offizielles Release), Xvfb, Mesa und gdtoolkit im Container installieren. **Braucht die Freigabe des Users.** Prüfen, ob GUT zu 4.7.2 passt.
3. Godot-Projekt: Compatibility-Renderer, 1600×900, Ordnerstruktur, `.gitignore`
4. GUT + Beispieltest, `verify.sh` (Schritte 1–4, 7) + Screenshot-Szene
5. `CLAUDE.md`: Stil, statische Typisierung, Core ohne Nodes, Texte nur über Keys, Ton-Regeln
6. **Export-Presets + CI mit Windows-/Linux-Build als Artefakt**
7. Optional: Speichern per Umbenennen unter Windows im CI-Windows-Runner testen

**Abnahme:** `verify.sh` ist grün (lokal + CI), ein Screenshot liegt vor, **der User startet die CI-`.exe`** auf seinem PC.

### M0.5 – Rendering-Machbarkeitsspike (1 Session, Wegwerf-Code)
1. 50k Instanzen in Chunks mit Platzhalter-Mesh im Dreiecksbudget, sortiert nach Rodungsrang, Rodung per `visible_instance_count`
2. Ein Zoomstufen-Wechsel mit Kamerafahrt, Picking über Bodenebene + Gitter
3. fps-Anzeige + Frame-Time-Log

**Abnahme:** Der User meldet fps auf seiner Hardware (und idealerweise auf einem schwachen Laptop). Wird das Ziel verfehlt, Budget und Instanzzahl **vor M3** anpassen.

### M1 – Ökonomie-Kern ohne Grafik (2 Sessions)
1. `balance.json` + Loader/Validator, erste Werte nach den Budgets aus 2.3
2. `economy.gd`: Kosten, ×1/×10/×Max, Produktion, Multiplikatoren, Meilensteine, Veredelung, Entweder-oder-Logik
3. `simulation.gd`: `tick`, P8→P7-Kette (getrennt gezählt), Nanobots mit Kappung, Ereignisse (Grundlogik), analytische Offline-Integration (ohne P10)
4. `forest_mapping.gd` (reine Funktion) + Tests
5. `number_format.gd` (Locale), SaveManager (JSON, atomar, Version, Migration, Backup)
6. **Balancing-Simulator** + `docs/BALANCING.md` (Kurven als CSV/Diagramm)
7. GUT-Tests: Formeln gegen Hand-Rechnung, buy_max-Grenzfälle, Speichern→Laden-Rundlauf, Offline (inkl. negativer Zeit, keine Käufe, P10-Pause), Spielende genau bei 0

**Abnahme:** Alle Asserts aus 2.3 grün für alle Profile; ≥ 90 % der öffentlichen Core-Funktionen getestet.

### M2 – Spielbarer Graubox-Prototyp (2 Sessions)
1. HUD: Kapital, Bäume/s, $/Baum, **Log-Leiste + nächstes Wahrzeichen** primär, Prozent-Gag
2. Shop: Produzenten, Upgrades, Entweder-oder-Karten, ×1/×10/×Max, Tooltips
3. 3D-Szene auf Basis des Spikes (Stufen 1–2 mit Einzelbäumen), Klick per Picking, Stumpf, schwebende Zahlen (Icons statt Emojis)
4. Umweltprüfer-Ereignis (klickbar), „Während du weg warst“-Dialog
5. **Debug-Menü + Checkpoint-Spielstände + Telemetrie-CSV**
6. Smoke-Test + UI-Screenshots in `verify.sh`

**Abnahme:** Lokal spielbar von 100 % bis ca. P4. **Playtest #1** (erste 15 min: Klick-Gefühl, Tempo) + Checkpoint-Test P3→P5 (Mitte des Spiels).

### M3 – Wald-Rendering & Zoomstufen (3 Sessions)
1. ForestRenderer produktionsreif: 8–10 Stufen, Gruppen-/Kronendach-Meshes ab Stufe 3, Maßstabsangabe
2. Fischgräten-Rodungsmuster von der Mitte nach außen, Übergänge zwischen den Stufen
3. Boden-Zustände, Smog, Sättigung, Wind-Shader
4. Fall-Animation (Squash & Stretch), Späne-Partikel, leichter Kamera-Wackler
5. Screenshots aller Stufen bei 0/50/100 %

**Abnahme:** Die Screenshot-Serie ist plausibel, das Leistungsbudget eingehalten, **Playtest #2** (fps + Verständlichkeit der Zoomstufen).

### M4 – Inhalt & Satire (2 Sessions)
1. Alle 10 Produzenten mit Upgrades, Veredelungskette, Entweder-oder-Upgrades; Texte DE
2. ~25–30 Wahrzeichen (logarithmisch verteilt), Ticker-System, Quartalsberichte, Baumarten-Zähler
3. Widerstands-Ereignisse (Gerichtsstopp, Blockade)
4. **Aktives Nanobot-Finale** + Endsequenz + Statistik
5. Neu balancieren (Simulator), Achievements für Wahrzeichen

**Abnahme:** Kompletter Durchlauf im Smoke-Test (Zeitraffer), alle Simulator-Asserts grün, **Playtest #3** (Humor, Ton, Finale).

### M5 – Grafik & Audio (2 Sessions)
1. Farbpaletten-Atlas, Toon-Shader, Licht und Nebel
2. CC0-Bäume (Quaternius Stylized Nature MegaKit, KayKit Forest), umgefärbt; Palmen ergänzen; LODs im Dreiecksbudget
3. Maschinen-Statisten im Diorama aus CC0 (Kenney Fahrzeuge, Quaternius Mechs/Sci-Fi). **Optional:** Blender-Skripte für fehlende Teile (Harvester, Drohne)
4. Sound (Kenney, freesound **nur CC0**), Musik CC0/CC-BY
5. `docs/CREDITS.md` + **Lizenz-Screen im Spiel** (Godot-MIT + Drittlizenzen, Schrift-OFL, Asset-Credits)

**Abnahme:** Screenshot-Vergleich vorher/nachher, alle Lizenzen dokumentiert, **Playtest #4**.

### M6 – Feinschliff, Englisch & Balancing (1–2 Sessions)
1. Tutorial-Hinweise (erste 2 min), Einstellungen vervollständigen, Barrierefreiheit (Schriftgröße, farbenblind-freundliche Farben)
2. **Englische Texte neu schreiben** (nicht übersetzen); die Prüfung der Übersetzungs-Keys wird jetzt verpflichtend
3. Balancing-Feinschliff anhand der Telemetrie
4. Beschädigter Spielstand → Backup laden; Grenzfälle

**Abnahme:** Vollständiger Playtest (2–4 h) ohne Blocker-Bugs.

### M7 – Release (1 Session)
1. App-Icon (Windows: rcedit über Wine in CI bzw. die eingebaute Lösung)
2. Tag `v*` → GitHub Release mit Builds
3. Optional: Windows-Installer (Inno Setup), itch.io-Seite; vorher Namenskollisionen des Titels prüfen

**Abnahme:** Der User installiert die `.exe` auf einem frischen PC und spielt ohne Editor.

### Nach dem MVP
NG+ „Neuer Wald“ mit Prestige · Synergien · weitere Achievements · Steam · Web-Export

**Gesamt: ca. 15–18 Sessions bis zum Release.**

---

## 6. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Zahlenmodell verfehlt das feste Ziel (zu früh leer oder Stillstand) | Getrennte Budgets (Rate/Preis), Simulator-Asserts inkl. „nicht leer vor P10“ und „2–10 % bei P10“ |
| Moon-Sweepers-Falle: der Fortschritt fühlt sich tot an | Log-Leiste + Wahrzeichen alle 5–8 min als primäre Anzeige, Zoomstufen pro Produzentenstufe, Nanobots als garantierter Abschluss |
| Aktives Spiel stirbt in der Mitte | Klick skaliert mit Bäume/s, klickbare Ereignisse, Entweder-oder-Upgrades, aktives Finale |
| Performance auf schwacher Hardware | Spike in M0.5 *vor* dem produktiven Rendering, Dreiecksbudget, LOD, Qualitäts-Einstellung |
| Cloud-Screenshots ≠ echte GPU, fps nicht messbar | Compatibility + opengl3 für die Optik; fps nur lokal beim User |
| Godot darf im Container nicht installiert werden | Freigabe beim User; Fallback: nur die CI prüft, Claude liest die Logs |
| Handgeschriebene Ressourcen kaputt ohne Editor | `balance.json` + Validator statt `.tres` |
| Nicht genug tropische CC0-Bäume | Pakete umfärben, prozedurale Gruppen-Meshes |
| Lizenzen unvollständig | Lizenz-Screen im Spiel, nur CC0/CC-BY, `CREDITS.md` ab dem ersten Asset |
| Ton kippt (geschmacklos/predigend) | Ton-Regeln in `CLAUDE.md`, Playtest #3 gezielt zum Humor |
| macOS-Build wird von Gatekeeper blockiert | „Best effort“, Anleitung (Rechtsklick → Öffnen) |
| Godot-Versionswechsel (4.8) | Version in CI und `CLAUDE.md` festlegen |

---

## 7. Offene Entscheidungen für den User
1. Annahmen 1–6 (oben) bestätigen oder korrigieren
2. **Repo:** Name, öffentlich oder privat; legst du es an, oder soll ich das per `gh` tun?
3. **Freigabe** zum Installieren von Godot 4.7.2, Xvfb, Mesa, gdtoolkit (optional Blender) im Cloud-Container
4. Arbeitstitel „KAHLSCHLAG“ ok? (Alternativen: „Rodung Inc.“, „Clear Cut“, „Lunge der Erde“)
5. Welche Hardware hast du (für das fps-Ziel)? Gibt es einen schwachen Laptop zum Gegentesten?

---

## Änderungslog
- 2026-11-28: Plan, `CLAUDE.md` und `docs/START-PROMPTS.md` ins Repo übernommen. Das Repo heißt `tatzet1/cutallthetrees` (nicht `kahlschlag`). Abschnitt „Änderungslog“ ergänzt, weil `CLAUDE.md` darauf verweist.
- 2026-11-28 (M0): Der User hat „Starte alles hier“ ohne Korrekturen gesagt → Annahmen 1–6 und der Arbeitstitel gelten bis auf Widerruf. Alle Meilensteine laufen in **einer** Session nacheinander; Branches `milestone/<mx>` bauen aufeinander auf, jeder PR zielt auf den Branch des vorigen Meilensteins (M0 → `main`). Playtests können erst nachträglich erfolgen; Playtest-Fragen stehen in den PRs.
- 2026-11-28 (M0): GUT **9.7.1** läuft mit Godot 4.7.2 ohne Anpassungen.
- 2026-11-28 (M0): „Warnungen als Fehler“ umgesetzt über `debug/gdscript/warnings/*=2` in `project.godot` (alle Standard-Warnungen + `untyped_declaration`, `unsafe_property_access`, `unsafe_method_access`, `unsafe_call_argument`). `addons/` ist ausgenommen. `unsafe_cast`, `inferred_declaration` und `return_value_discarded` bleiben aus (zu viel Rauschen ohne Mehrwert).
- 2026-11-28 (M0): `verify.sh` hat pro Schritt einen Timeout (`STEP_TIMEOUT`, Standard 900 s), weil Godot bei Skriptfehlern in Szenen sonst nicht beendet wird.
- 2026-11-28 (M0): Erzeugte `.translation`-Dateien werden nicht eingecheckt (entstehen beim Import). Die Fehlermeldung beim allerersten Import steht in `scripts/log_allowlist.txt`.
- 2026-11-28 (M0): Speichern per Umbenennen wird in der CI auf `windows-latest` per GUT-Test geprüft (Plan 3.3).
- 2026-11-28 (M0.5): Der Rendering-Spike ist ein **eigenes Godot-Projekt** unter `spikes/rendering/` (eigene `project.godot` mit Compatibility-Renderer und eigene `export_presets.cfg` für Windows + Linux). Eine leere `spikes/.gdignore` sorgt dafür, dass das Hauptprojekt den Ordner ignoriert. So bleibt der Wegwerf-Code aus `src/` und aus den Spiel-Builds heraus.
- 2026-11-28 (M0.5): **UI-Texte im Spike sind ausnahmsweise hart codiert** (keine Übersetzungs-Keys). Begründung: Wegwerf-Code, der nur der fps-Messung beim User dient; es wird nichts davon übernommen. Statische Typisierung und „Warnungen als Fehler“ gelten auch im Spike.
- 2026-11-28 (M0.5): Die Spike-Tests laufen als eigener Selbsttest (`spikes/rendering/self_test.gd`, Parse-Prüfung + Logik-Tests ohne GUT), damit das Spike-Projekt eigenständig bleibt. `verify.sh` hat dafür Schritt 8: Import, Selbsttest, kurzer headless Benchmark und Xvfb-Screenshots (`build/screenshots/spike_*.png`) inkl. Picking-Prüfung. Die CI exportiert den Spike als Artefakte `spike-rendering-windows` und `spike-rendering-linux`.
- 2026-11-28 (M0.5): Spike-Parameter: 224 × 224 = **50.176 Bäume** (Gitter statt exakt 50.000), Chunks à 16 × 16 Bäume (196 Chunks), Nah-Mesh **92 Dreiecke**, Fern-LOD **14 Dreiecke**, LOD-Wechsel per `visibility_range` ab **110 m**, Schatten nur durch das Nah-Mesh (`directional_shadow_max_distance` 120 m). Mit 28 × 28 Bäumen pro Chunk und 90 m war die LOD-Grenze mitten im Nahbild sichtbar (Chunk-Mittelpunkte zu weit weg), deshalb kleinere Chunks. Unter llvmpipe gemessen (sichtbarer Pass / inkl. Schattenpass): nah ~0,45 / ~1,1 Mio., fern ~0,7 / ~0,7 Mio., ohne LOD (Stress-Szenario) ~4,6 / ~4,6 Mio. Dreiecke.
- 2026-11-28 (M0.5): Im Spike ist **VSync standardmäßig aus** (Taste V), damit die gemessenen fps nicht an der Bildwiederholrate des Monitors kleben. Spike-Daten liegen in einem eigenen User-Ordner (`%APPDATA%\KahlschlagSpike` bzw. `~/.local/share/KahlschlagSpike`).
- 2026-11-28 (M0.5): Startargumente des Spikes müssen nach `--` stehen (`kahlschlag_spike.exe -- --benchmark`), weil Godot selbst eine Option `--benchmark` hat. Die CI legt dafür `benchmark_starten.bat` bzw. `.sh` neben die Builds.
- 2026-11-28 (M0.5): CI auf Node-24-Actions umgestellt (Node 20 ist abgekündigt): `actions/checkout@v6`, `actions/upload-artifact@v6`, `softprops/action-gh-release@v3` (per `git ls-remote --tags` geprüft: für checkout und upload-artifact existieren v5, v6 und v7; laut `runs.using` in der jeweiligen `action.yml` läuft `checkout@v5` bereits auf node24, `upload-artifact@v5` noch auf node20, beide v6 auf node24. Gewählt wurde einheitlich v6, die aktuelle Major-Version auf Node 24). `chickensoft-games/setup-godot@v2` läuft bereits auf Node 24.
- 2026-11-28 (M0.5): Spike-Messung der Dreiecke: Das Budget aus 3.4 (≤ 3 Mio. *sichtbare* Dreiecke) wird mit dem sichtbaren Pass verglichen (`Viewport.get_render_info(RENDER_INFO_TYPE_VISIBLE, …)`, Spalte `avg_visible_triangles`). `RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME` enthält den Schattenpass und wird nur zusätzlich angezeigt/geloggt.
- 2026-11-28 (M0.5): Spike-Picking trifft die **Krone** statt nur die Bodenebene: Gitter-Lookup entlang des Klick-Strahls gegen Kronenkugeln (erster stehender Baum gewinnt), Rückfall auf Bodenebene + Gitter. Reines Bodenebenen-Picking landet in der Nahsicht ~2,7 m hinter der angeklickten Krone (mehr als eine Gitterzelle). Für M3 heißt das: Picking braucht die Baumhöhe, nicht nur die Bodenposition.
- 2026-11-28 (M0.5): Fehlerkorrektur aus M0: In `project.godot` fehlte ein Zeilenumbruch vor `gdscript/warnings/directory_rules`, dadurch war die Ausnahme für `addons/` wirkungslos. Behoben.

---

## Anhang A – Änderungen durch das Review (v1 → v2)
Ein unabhängiger Review-Agent (Fable) hat v1 geprüft. Urteil: „Bereit mit Änderungen“. Eingearbeitet:
- **K1** Pecorella-Werte kollidieren mit dem festen Ziel → getrennte Budgets für Baumrate (×7–8) und Preis (×2–4), neue Simulator-Asserts
- **K2** Linearer Balken steht stundenlang bei ~0 % → Log-Leiste und Wahrzeichen als primäre Anzeige, Wahrzeichen logarithmisch verteilt
- **K3** Zoomstufen zu grob und widersprüchlich → 8–10 Stufen, Rodung nach außen, Renderzustand als reine Funktion, Gruppen-Meshes ab Stufe 3, sortierte Instanzen
- **K4** Offline und Nanobots undefiniert → 2 h / 50 %, analytische Integration, keine Käufe, Nanobots nur live; P7 getrennt gezählt
- **W1** Aktive Mechaniken bis zum Ende (Klick-Skalierung, Ereignisse, Entweder-oder, aktives Finale)
- **W2** Rendering-Spike M0.5 + Dreiecksbudget; fps nur lokal
- **W3** Export und CI-Builds ab M0; macOS best effort
- **W4** `balance.json` statt handgeschriebener `.tres`
- **W5** verify.sh erweitert (Erlaubnisliste, Warnungen als Fehler, Linter, Simulator-Profile, UI-Screenshots DE/EN, Key- und Migrations-Tests)
- **W6** Debug-Menü, Checkpoints, Telemetrie ab M2
- **W7** Aufwand realistischer (15–18 Sessions), Blender optional, Synergien und die meisten Achievements nach dem MVP
- **W8** Picking über Bodenebene + Gitter, `custom_aabb`
- Nice-to-haves: Lizenz-Screen, kein ™, keine Emojis, Ton-Regeln, Lokalisierung neu schreiben statt übersetzen, Prozent direkt berechnen, Brandrodung mit niedrigerem $/Baum, MCP vorerst gestrichen

## Quellen (Auswahl)
- Pecorella, *The Math of Idle Games* I–III – gamedeveloper.com
- ter Steege et al. 2013, *Hyperdominance in the Amazonian Tree Flora*, Science 342
- Moon Sweepers Review – gamerblurb.com; Drink the Ocean – playgama.com; Clearing – itch.io
- Godot Docs 4.7: MultiMesh, Visibility Ranges, Export; GDQuest: Spielstände in Godot 4
- bitwes/Gut, chickensoft-games/setup-godot, hibi/godot-claude-kit, Coding-Solo/godot-mcp, ChronoDK/GodotBigNumberClass
- Quaternius, KayKit, Kenney (CC0)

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
- **Aufstiegsstufen** (8–10, siehe 3.4), etwa eine pro Produzentenstufe: Die Kamera bleibt immer in der **Ego-Sicht**, der Standort steigt (zu Fuß → Harvester-Kabine → … → Orbitalstation)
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
> **Seit 2026-11-28: First-Person** (siehe Änderungslog). Die „Zoomstufen“ unten sind jetzt **Aufstiegsstufen**: Jede Stufe ist ein Ego-Standort mit eigener Augenhöhe und Sichtweite, aus dem etwa `C_s` Bäume sichtbar sind. Die Mechanik (`forest_mapping.gd`, Rodung nach außen, sortierte Instanzen, Leistungsbudget) bleibt gleich. Neu:
> - **Standorte (Entwurf):** 1 zu Fuß mit Werkzeug in der Hand (Augenhöhe 1,7 m) · 2 Harvester-Kabine (~4 m) · 3 Hubsteiger/Wachturm (~30 m) · 4 Hubschrauber (~300 m) · 5 Kleinflugzeug (~1,5 km) · 6 Frachtflugzeug (~5 km) · 7 Stratosphärenballon (~20 km) · 8 Suborbital-Kapsel (~100 km) · 9 Orbitalstation (~400 km, ganzer Amazonas). Höhe und Sichtfeld so wählen, dass die sichtbare Fläche zur Stufengrenze passt.
> - **Aufstieg:** Beim Freischalten einer Stufe eine kurze Ego-Kamerafahrt zum neuen Standort (überspringbar); Sprünge (Laden, Offline, Debug) ohne Fahrt.
> - **Steuerung:** Umsehen mit gehaltener rechter Maustaste (oder Mitte), linke Maustaste fällt am Cursor, damit Shop und HUD mit der Maus bedienbar bleiben. In Stufe 1 zusätzlich Gehen (WASD) innerhalb der Lichtung; ab Stufe 2 nur Umsehen und begrenzte Bewegung (Fahrzeug/Gondel).
> - **Horizont:** Bodennahe Ego-Sicht zeigt den Horizont: Nebel, Fern-Impostor-Ring bzw. Kronendach-Kacheln jenseits der Sichtweite; Leistungsbudget unverändert, aber **neu messen** (Spike war Schrägsicht).
> - **Picking** unverändert: Strahl von der Kamera durch den Cursor, Kronen entlang des Strahls, Fallback Bodenebene + Gitter.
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
3. 3D-Szene auf Basis des Spikes in **First-Person** (Stufe 1 zu Fuß mit Werkzeug-Platzhalter in der Hand, Stufe 2 Harvester-Kabine; Einzelbäume), Umsehen per rechter Maustaste, Gehen in Stufe 1, Klick per Picking am Cursor, Stumpf, schwebende Zahlen (Icons statt Emojis); Benchmark-Szenario für die bodennahe Ego-Sicht
4. Umweltprüfer-Ereignis (klickbar), „Während du weg warst“-Dialog
5. **Debug-Menü + Checkpoint-Spielstände + Telemetrie-CSV**
6. Smoke-Test + UI-Screenshots in `verify.sh`

**Abnahme:** Lokal spielbar von 100 % bis ca. P4. **Playtest #1** (erste 15 min: Klick-Gefühl, Tempo) + Checkpoint-Test P3→P5 (Mitte des Spiels).

### M3 – Wald-Rendering & Aufstiegsstufen (3 Sessions)
1. ForestRenderer produktionsreif: 8–10 Ego-Standorte (siehe 3.4), Aufstiegs-Kamerafahrten, Horizont/Impostor-Ring, Gruppen-/Kronendach-Meshes ab Stufe 3, Maßstabsangabe
2. Fischgräten-Rodungsmuster von der Mitte nach außen, Übergänge zwischen den Stufen
3. Boden-Zustände, Smog, Sättigung, Wind-Shader
4. Fall-Animation (Squash & Stretch), Späne-Partikel, Werkzeug-Schwung in der Hand, leichter Kamera-Wackler
5. Screenshots aller Stufen bei 0/50/100 %

**Abnahme:** Die Screenshot-Serie ist plausibel, das Leistungsbudget eingehalten, **Playtest #2** (fps + Verständlichkeit der Aufstiegsstufen, Ego-Steuerung).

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
- 2026-11-28 (M1): **Schema von `balance.json` (Version 1)**: Upgrades und Entweder-oder-Optionen haben eine Liste `effects` (`producer_mult`, `producer_price_mult`, `spawn_mult` mit Ziel-Produzent; `global_rate_mult`, `price_mult`, `click_mult`, `click_rate_pct`, `event_cost_mult` ohne Ziel). Die Veredelungskette speichert den **absoluten** Preis pro Baum je Stufe (statt Faktoren), damit die Kurve direkt lesbar ist. Entweder-oder-Paare stehen in einer eigenen Liste `choices` (genau 2 Optionen, Wahl endgültig). Felder mit `_` am Anfang (z. B. `_doc`) ignoriert der Loader, damit die Datei kommentierbar ist; jedes andere unbekannte Feld ist ein Fehler (Tippfehler-Schutz).
- 2026-11-28 (M1): Freischaltregel für Produzenten: P(k) ist kaufbar, sobald mindestens ein P(k−1) **gekauft** wurde. Meilensteine und Kosten zählen nur gekaufte Einheiten; erzeugte Einheiten (P8 → P7, P10-Replikation) stehen getrennt in `GameState.produced`.
- 2026-11-28 (M1): `Economy` ist eine Instanz-Klasse (`Economy.new(defs)`) mit statischen, reinen Kostenformeln (`cost_of_next`, `cost_of_n`, `max_affordable`). Für den Simulator lassen sich die aggregierten Multiplikatoren (`Economy.Modifiers`) einmal berechnen und weiterreichen. `max_affordable` liefert 0 für Geld ≤ 0, NaN oder unendlich und kappt bei `MAX_BULK` = 1.000.000 Stück; nach der geschlossenen Form wird mit der Summenformel nachkorrigiert, damit Rundung nie einen unbezahlbaren Kauf erlaubt.
- 2026-11-28 (M1): `GameState` enthält schon die Ereignis-Felder (`inspector_bonus_s`, `resistance_kind`), weil die Produktionsformel sie braucht; die Ereignis-Logik selbst folgt in `simulation.gd`. `GameState.from_dict` ist tolerant (falsche Typen, negative oder nicht endliche Zahlen → Standardwerte), `sanitize(defs)` entfernt unbekannte IDs. Die Migration zwischen Spielstand-Versionen übernimmt der SaveManager.
- 2026-11-28 (M1): **Wahrzeichen** (Inhalt M4) stehen schon als vorläufige Liste mit 23 Schwellen in `balance.json` (reale Flächen × 70.000 Bäume/km², Abschnitt 1.3), damit der Simulator die 5–8-min-Taktung als Warnung prüfen kann. Texte und Achievements kommen in M4.
- 2026-11-28 (M1): Die ersten Werte in `balance.json` wurden mit einem groben Wegwerf-Modell (gieriger Käufer, 4 Klicks/s, Python, nicht eingecheckt) vorab eingestellt: P10 nach ~2,5 h bei ~7 % Fortschritt und ~3e7 Bäumen/s. Maßgeblich ist der GDScript-Simulator `tools/balance_sim.gd`; die Werte werden dort nachjustiert. Wichtigste Erkenntnis: Stufenkosten und Stufeneinkommen müssen im Mittel gleich schnell wachsen (Basis-Kosten ×~26 je Stufe, Einzelstufen zwischen ×12 und ×55; Basis-Rate ×5,6; Preis ×3,25), sonst schaukeln sich die Stufenzeiten über das Spiel auf.
- 2026-11-28 (M1): `gdlintrc` im Projektordner erhöht `max-public-methods` von 20 auf 40, weil `Economy` alle Formeln bündelt (Plan 3.1). Alle anderen gdlint-Regeln bleiben auf Standard.
- 2026-11-28 (M1): Englische Texte für die neuen Keys sind Platzhalter mit der Markierung „[EN placeholder]“ (Plan 2.6/M6: wird neu geschrieben, nicht übersetzt). Ein GUT-Test prüft, dass jeder in `balance.json` referenzierte Key in `strings.csv` steht und einen deutschen Text hat.
- 2026-11-28 (M1): **`simulation.gd`** rechnet `tick(state, dt)` für jedes dt exakt statt mit Euler-Schritten: Zwischen zwei Zustandswechseln (Ereignis beginnt/endet, Wald leer) wird die Produktion in geschlossener Form integriert (konstante Produzenten linear, P8→P7 quadratisch, P10 exponentiell mit Kappung). Damit ist ein großer Schritt identisch mit vielen 0,1-s-Schritten (auch mit Ereignissen, weil die Zufallszahlen in derselben Reihenfolge gezogen werden), und der Simulator darf große Zeitschritte nehmen. Der genaue Zeitpunkt des Spielendes wird per Bisektion bestimmt; danach steht `gefällt` exakt auf dem Ziel. Auch `Economy.click` setzt beim letzten Baum `gefällt = Ziel` direkt (kein Rundungsrest).
- 2026-11-28 (M1): Validator-Regel für die geschlossene Form: Die P8→P7-Kette hat genau eine Stufe. Ein erzeugter Produzent darf selbst nichts erzeugen oder replizieren, und ein Erzeuger darf weder replizieren noch erzeugt werden.
- 2026-11-28 (M1): **Ereignis-Grundlogik:** Die Timer stehen im Spielstand (`inspector_next_s`, `inspector_visible_s`, `resistance_next_s`) und laufen nur, solange die Voraussetzung (`req_producer`) erfüllt ist. Der erste Umweltprüfer kommt nach `interval_min_s`, der erste Widerstand nach `first_after_s`, danach gewürfelte Abstände (fester Seed pro `Simulation`). Der Umweltprüfer ist `visible_s` lang anklickbar; ein Klick setzt den Bonus auf `bonus_duration_s` (stapelt nicht). Ein Widerstand bleibt aktiv, bis `Economy.pay_resistance` bezahlt; währenddessen steht sein Timer. Die Spielstand-Version bleibt 1, weil es noch keine gespeicherten Spielstände gibt.
- 2026-11-28 (M1): **Offline-Details** (Plan 3.3 präzisiert): 50 % Effizienz gilt für Produktion **und** P8→P7 und ist damit exakt „volle Leistung über die halbe Zeit“. Ereignisse laufen offline nicht: Ein aktiver Widerstand bleibt bestehen (−50 %), der Umweltprüfer-Bonus wirkt nicht und läuft in Echtzeit ab (auch wenn offline wegen P10 oder Spielende nichts produziert wird), die Ereignis-Timer stehen. **Hat P10 Einheiten, pausiert offline alles** (nicht nur P10), damit der letzte Baum immer live fällt. Zusätzlich hält die Offline-Rechnung 1 Baum vor dem Ende an. `apply_offline` setzt `last_saved_unix` auf die übergebene Zeit, damit ein zweiter Aufruf nichts doppelt gutschreibt; bei negativer Zeit gibt es nichts.
- 2026-11-28 (M1): **Zoomstufen** stehen als `zoom_stages` in `balance.json`: 9 Stufen von 1.000 bis 3,9e11 Bäume, Faktor 11,7–12,1 je Stufe. Der Validator prüft nur „aufsteigend, letzte = `target_trees`“; die Plan-Vorgaben (8–10 Stufen, Faktor 10–15) prüft ein GUT-Test an den echten Daten. `ForestMapping.compute(gefällt, seed, grenzen)` liefert Stufe (0-basiert), sichtbar gefällten Anteil, Startanteil (1/Faktor) und einen Layout-Seed pro Stufe für das Rodungsmuster in M3.

- 2026-11-28 (M1): **`NumberFormat`** (`src/core/number_format.gd`) liest die Sprache nicht selbst aus dem TranslationServer, sondern bekommt sie gesetzt (testbar, deterministisch). Die Abkürzungen (DE „Tsd./Mio./Mrd./Bio./Brd./Trill.“, EN „K/M/B/T/Qa/Qi“), Dezimal- und Tausendertrenner stehen als Zahlenschreibweise der Sprache im Code und nicht in `strings.csv`: Sie sind Teil des Zahlenformats wie das Dezimalkomma, hängen nie von der Anzahl ab und werden nicht übersetzt. Jenseits der Tabelle (≥ 1e21) wird automatisch wissenschaftlich formatiert. Kurzschreibweise mit 3 signifikanten Stellen und fester Stellenzahl ab 1.000 („1,50 Mio.“, damit die HUD-Zahl nicht springt); DE mit geschütztem Leerzeichen vor Abkürzung, `$` und `%`. „Ab 1e15 umschaltbar“ (2.6) ist als Abfrage `wants_notation_hint()` umgesetzt; der Hinweistext steht unter `NUM_HINT_SCIENTIFIC` in `strings.csv`, die Umschaltung selbst kommt mit dem Optionsmenü (M2/M6).
- 2026-11-28 (M1): **Prozent-Gag**: `percent_remaining(gefällt, ziel)` rechnet Rest/Ziel und zeigt so viele Nachkommastellen (2 bis 12), dass die erste gültige Ziffer des gefällten **und** des verbleibenden Anteils sichtbar ist („99,9999997 %“ bei ca. 1.170 Bäumen, „0,0000000002 %“ beim letzten Baum). Es wird abgerundet und begrenzt: Ist ein Baum gefallen, steht nie „100 %“; steht noch einer, nie „0 %“.
- 2026-11-28 (M1): **Spielstand-Aufteilung**: `SaveCodec` (core, reine Logik: serialisieren, Version erkennen, Migration, fehlende Felder), `SaveStore` (core, Datei-I/O mit Pfad-Parameter: atomar über `.tmp` + Umbenennen, `.bak`-Kopie, Rückfall auf das Backup) und der Autoload `SaveManager` als dünne Hülle (fester Pfad `user://savegame.json`, Systemuhr). Autosave alle 30 s und beim Schließen kommen mit dem GameManager in M2. Das Backup entsteht nur aus einem **lesbaren** bisherigen Stand, damit eine beschädigte Hauptdatei nie ein gutes Backup überschreibt. Ein Stand aus einer neueren Spielversion gilt als unlesbar (Rückfall auf das Backup); beim nächsten Speichern wird er nach `<pfad>.future` kopiert statt überschrieben (wer nach einem Update ein älteres Build startet, verliert ihn nicht). Hinweise an den Spieler folgen in M6.
- 2026-11-28 (M1): **Migration**: `SAVE_VERSION` bleibt 1. Version 0 ist ein künstliches Vorab-Format ohne Feld `version` (andere Feldnamen, Upgrades als Dictionary), nie ausgeliefert, nur Muster und Test für die Kette `SaveCodec.migrations()`. Fehlende Felder werden beim Laden mit den Startwerten eines neuen Spiels gefüllt (u. a. die Ereignis-Timer aus Teil B, sonst käme das erste Ereignis sofort); fehlt `last_saved_unix`, gilt der Stand als gerade gespeichert (keine geschenkte Offline-Zeit).
- 2026-11-28 (M1): **Float-Genauigkeit im Spielstand**: Godots JSON-Parser (4.7.2) rundet Dezimalzahlen nicht immer korrekt; in einem Test mit 100.000 Zufallszahlen kamen ca. 17 % mit 17 Stellen um einige ULP verändert zurück (ganze Zahlen bis 2^53 sind exakt). Der Rundlauf-Test aus Teil A traf zufällig nur exakte Werte. Deshalb schreibt `SaveCodec` jede Gleitkommazahl zusätzlich bitgenau als Hex-Text ins Feld `exact_bits` (Pfad → 16 Hex-Zeichen). Beim Laden gilt der Hex-Wert nur, wenn er zur lesbaren Zahl passt (relative Abweichung ≤ 1e-12); eine von Hand geänderte Zahl gewinnt. Der Spielstand bleibt lesbar und editierbar, der Rundlauf ist bitgenau (GUT-Test mit 2.000 Zufallsständen).
- 2026-11-28 (M1): **Balancing-Simulator** (`tools/balance_sim.gd` + `tools/balance_runner.gd`, Details in `docs/BALANCING.md`): spielt die Profile mit der echten Core-Logik, große Zeitschritte über `Simulation.tick`, Klicks gebündelt über die neue Core-Funktion `Economy.click_many`. Profil „idle“ ist als **Online-Idle** modelliert (Spiel läuft, Besuch alle 10–15 min), nicht über die Offline-Regel. Profil „ungeschickt“ kauft meist gierig, beachtet 30 % der Upgrades nie und macht 40 % Spontankäufe; ein Käufer, der nie spart, kam nicht ins Ziel und ist kein sinnvolles Profil. Zusätzlich eine Seed-Streuung (3/4/8 weitere Seeds).
- 2026-11-28 (M1): **Auslegung der Asserts aus 2.3:** „×7–8 je Stufe“ wird als geometrisches Mittel von der Startrate (automatische Rate nach 60 s, Plan „Start ~0,4“; gemessen 0,2) bis zur Rate beim Freischalten von P10 geprüft; einzelne Stufen über das Phasenmittel der Rate mit Band ×3,5–16, weil der Momentwert beim Freischalten je nach Upgrade-Reihenfolge um Faktor 3 springt. „Nie > 3 min ohne kaufbares Upgrade“ = längste Zeit, in der kein Angebot bezahlbar war. „Nie festhängen“ = Ende vor 8 h und höchstens 60 min ohne Kauf vor P10. „Freischalten“ einer Stufe = erster Kauf.
- 2026-11-28 (M1): **Fortschritt 2–10 % bei P10** ist für aktiv und idle ein Assert, für „ungeschickt“ nur eine Warnung: Ein ungeschickter Spieler kauft je nach Seed P10 erst bei 7–39 % Fortschritt, erlebt das Finale aber trotzdem (bei P10 steht noch ≥ 50 % Wald, Finale ≤ 10 min). **Kapital ≤ 1e15** ist über das ganze Spiel ein Assert, auch im Nanobot-Finale (siehe Eintrag „Klick-Einkommen“ unten). Der Wahrzeichen-Takt (5–8 min) ist eine Warnung, bis M4 die Liste überarbeitet.
- 2026-11-28 (M1): **Werte-Änderungen durch das Balancing:** Startkapital 10 $ (ein Tagelöhner, sonst hängt „idle“ ohne Klicks bei 0 fest); P10 mit 60.000 statt 1.900 Bäumen/s je Einheit und **Preisfaktor 0,02** (Nanobots zerlegen Holz zu Staub, Text von `PROD_P10_DESC` angepasst); Klick-Upgrades 1 % statt 1,5 % der Bäume/s (Texte angepasst); alle Stufenkosten und Raten P2–P9 per Bisektion neu (Stufenkosten im Mittel ×31,8). Ergebnis aktiv (nach der Korrektur des Klick-Einkommens, siehe unten): Ende nach 2:14, P10 nach 2:06 bei 4,3 % und 2,0e7 Bäumen/s, Stufenabstände 10,7–18,7 min.
- 2026-11-28 (M1): **Klick-Einkommen** (Review-Fund): Der Anteil eines Klicks aus `click_rate_pct` wird zum **mittleren Preis der Produktion** verkauft (`click_rate_pct · income_per_second`, neue Core-Funktion `Economy.click_income`), der Werkzeug-Anteil wie bisher zum vollen Preis pro Baum. Vorher umgingen Klicks (+9–13 % der Bäume/s) die Preisfaktoren von P5 (0,35) und P10 (0,02); das aktive Profil erreichte im Finale 3,5e15 $. Jetzt bleibt das Kapital in allen Profilen und Seeds unter 1e15 (max. 8,9e14), und die frühere Ausnahme „1e18-Schutzgrenze im Finale“ entfällt. Am Waldrest gekappte Klicks bringen anteilig Geld. Folge-Anpassung: P5 `base_cost` 4,35e6 → 4,1e6 (sonst lag P4 → P5 bei 20,4 min).
- 2026-11-28 (M1): **Weitere Simulator-Asserts aus 2.3** (Review-Fund): „Einkommen ×20–30 je Stufe“ ist jetzt ein Assert, gemessen wie die Baumrate: automatisches Einkommen (Produzenten, ohne Klicks und Ereignisse) von der ersten Spielminute bis zum Freischalten von P10, geometrisches Mittel über 9 Stufen (Ist: ×25,1). Die Phasenmittel je Stufe schwanken zwischen ×11,6 und ×32,4 und sind nur eine Warnung, ebenso einzelne Stufenkosten außerhalb ×20–40 (Ist: ×10,9 bis ×108; P9 → P10 ×108 ist gewollt, weil der Preis von P10 über die Zahl der P9-Einheiten den Fortschritt bei P10 steuert). Maßgeblich bleiben die Mittelwerte; die Einzelstufen wurden per Bisektion auf 10–20 min Abstand gestellt, nicht auf das Kostenband. „Wald nicht leer vor P10“ konnte nie fehlschlagen (gemessen beim P10-Kauf, nach Spielende wird nichts mehr gekauft) und ist ersetzt durch „bei P10 stehen noch ≥ 50 % des Waldes“ für alle Profile und Seeds. Kapital ≤ 1e15 wird auch in der Seed-Streuung geprüft.
- 2026-11-28 (M1): **Effektwerte in Beschreibungen:** Die DE-Texte nennen Effekte im Klartext („doppelt so viel“, „60 % mehr“), weil Gag und Wirkung zusammengehören. Damit `balance.json` und `strings.csv` nicht auseinanderlaufen, prüft ein GUT-Test in `test_i18n_keys.gd` jede Upgrade- und Options-Beschreibung gegen ihre `effects` (beide Richtungen: jeder Effekt steht im Text, jede Prozentangabe bzw. „doppelt“/„Hälfte“ gehört zu einem Effekt). Platzhalter, die die UI füllt, bleiben eine Option für M2.
- 2026-11-28 (M1): `docs/.gdignore` (leer): Godot importiert die Dokumentations-Diagramme in `docs/balancing/` nicht als Texturen (keine `.svg.import`-Dateien im Repo).
- 2026-11-28 (M1): **Testabdeckung**: `test/unit/test_core_coverage.gd` prüft, dass ≥ 90 % der öffentlichen Funktionen in `src/core/` in Tests aufgerufen werden (Stand: 102 von 102); die Liste steht im Anhang von `docs/BALANCING.md`. Werkzeug: `matplotlib` (pip) für `scripts/plot_balance.py`, das die SVG-Diagramme in `docs/balancing/` erzeugt; nicht Teil von verify.sh.
- 2026-11-28 (vor M2, Entscheidung des Users): **Komplett First-Person statt Draufsicht.** Die Zoomstufen werden zu **Aufstiegsstufen**: Ego-Standorte, die mit jeder Produzentenstufe höher liegen (zu Fuß mit Axt → Harvester-Kabine → … → Orbitalstation über dem Amazonas), sodass das Ausmaß weiter sichtbar wird. First- statt Third-Person, weil keine Spielfigur und Animationen nötig sind. Folgen: 2.4 und 3.4 ergänzt, M2 Schritt 3 und M3 angepasst; Maus bleibt für Shop/HUD frei (Umsehen mit rechter Maustaste); die Rendering-Messung aus M0.5 gilt nur für die Schrägsicht, darum misst M2 die bodennahe Ego-Sicht neu. M0–M1 (Core, Simulator, `forest_mapping.gd`) bleiben unverändert gültig. Werkzeug- und Cockpit-Modelle kommen mit M5.
- 2026-11-28 (M2): **Spielschleife (Teil A):** Die Logik der laufenden Partie liegt node-frei in `src/core/game_session.gd` (`GameSession`: Start neu/aus Spielstand inkl. Offline-Rechnung, 10-Hz-Akkumulator über `advance(echtzeit)`, Autosave-Uhr 30 s, Spielende genau einmal melden, HUD-Kennzahlen). Der Autoload `GameManager` misst nur die Echtzeit (`Time.get_ticks_usec`), speichert über den `SaveManager` (Autosave, `NOTIFICATION_WM_CLOSE_REQUEST`, Spielende) und sendet Signale. **Er startet nicht von selbst**, sondern erst über `ensure_started()` aus der Hauptszene: Autoloads laufen auch in GUT, Simulator und Werkzeugen, die nie den echten Spielstand laden oder schreiben dürfen (Werkzeuge nutzen `start_new(false)`). Liegen zwischen zwei Frames mehr als 60 s (Ruhezustand, angehaltener Prozess, Debugger-Halt; gemessen an Monotonuhr **und** Wanduhr), laufen 60 s live und der Überhang wird sofort über die Offline-Regel abgerechnet (2 h / 50 %, Dialog „Während du weg warst“, danach Speichern), siehe Review-Eintrag unten. Der Dialog „Während du weg warst“ soll ab 60 s angerechneter Abwesenheit erscheinen (`wants_offline_dialog`). Der Ereignis-Seed einer Partie ist zufällig (nur der Simulator braucht feste Seeds).
- 2026-11-28 (M2): **Log-Leiste** (`src/core/progress_track.gd`): Anteil = ln(1 + gefällt) / ln(1 + Ziel), damit 0 Bäume exakt 0 und das Ziel exakt 1 ist (jede Zehnerpotenz gleich breit). Der Balken „Nächstes Wahrzeichen“ ist ebenfalls logarithmisch zwischen vorigem und nächstem Wahrzeichen, weil die Wahrzeichen ×2–×10 auseinanderliegen und ein linearer Balken lange bei ~0 stünde. Ein Wahrzeichen genau auf der Schwelle gilt als erreicht. Die Restbäume heißen „Restbestand bis dahin“ (keine Pluralform nötig, Plan 3.5). Neue Core-Funktion `NumberFormat.compact` (ohne abschließende Nullen: „1 Tsd.“, „390 Mrd.“) für die Achsenbeschriftung.
- 2026-11-28 (M2): `tools/parse_check.gd` arbeitet jetzt in `_initialize()` statt `_init()`: Erst dann sind die Autoloads als globale Namen registriert (sonst „Identifier not found: GameManager“). `tools/screenshot.gd` startet vor dem Rendern ein neues Spiel ohne Speichern und kennt `--felled=<n>` für Screenshots mitten im Spiel. Der Platzhalter-Wald (`placeholder_diorama.gd`) ist bis zum ForestRenderer (Teil C) auf Lebensgröße skaliert (Lichtung, Bäume ~8 m, Nebel), damit die Ego-Sicht aus 1,7 m schon nach Wald aussieht. Icons sind selbst erstellte SVGs (CC0, `docs/CREDITS.md`).
- 2026-11-28 (M2): **Shop (Teil B):** UI-unabhängige Schicht `src/core/shop_model.gd` (`ShopModel`, gehört zur `GameSession`) liefert Zeilen-Objekte und führt Käufe aus; Preise, Raten und Regeln kommen ausschließlich aus `Economy` (der Raten-Zuwachs eines Kaufs wird mit `Economy.trees_per_second` auf dem kurz geänderten Bestand berechnet, damit Meilensteine exakt wirken). Ergänzungen zum Plan: (1) **Werkzeug (K2–K4) und Veredelungsstufen** stehen im Reiter „Optimierungen“ neben den Upgrades, weil der Plan keinen eigenen Ort vorsah und sie ohne Shop nicht kaufbar wären. (2) **Sichtbarkeit:** alle freigeschalteten Produzenten plus der erste gesperrte; alle kaufbaren Upgrades plus je freigeschaltetem Produzent ein gesperrter Ausblick; bei Entweder-oder offene Karten zuerst, dann die nächste gesperrte, entschiedene zuletzt. So bleibt die Liste bei 1280×720 lesbar. (3) ×10 kauft genau 10 oder nichts (wie `Economy.can_buy_producer`), ×Max zeigt ohne Geld den Preis für ein Stück. (4) Das Panel sitzt rechts unter der HUD-Leiste (460 von 1600 Einheiten Breite, endet über dem Steuerungshinweis), ist per Pfeil-Button oder **Taste B** (Input-Aktion `toggle_shop` in `project.godot`) einklappbar und zeigt eingeklappt die Zahl der bezahlbaren Angebote. (5) Effekt-Werte im Tooltip: Faktoren ab ×2 als „×n“, sonst als Prozent-Änderung („+50 %“, „−20 %“). (6) `tools/screenshot.gd` kennt zusätzlich `--bought=`, `--capital=` und `--shop=producers|upgrades|choices|closed` für die Screenshot-Suite (Teil D). Teil C muss beim Picking Klicks über dem Panel ignorieren (die Zeilen fangen Mausereignisse ab, `_unhandled_input` genügt).
- 2026-11-28 (M2): **Ego-Welt (Teil C), Wald:** `ForestRenderer` (`src/world/`) stellt die Bäume in **realer Dichte** auf (Plan 1.3: ~3,8 m Abstand, **1 Instanz = 1 Baum**), in einem Kreis von 360 m um den Spieler (~28.500 Bäume) außerhalb einer 8-m-Start-Lichtung. Chunks à 16 × 16 Zellen mit je Nah-MultiMesh (92 Dreiecke), Fern-LOD (14 Dreiecke, ab 75 m, ohne Schatten) und Stumpf-MultiMesh (16 Dreiecke), alle mit `custom_aabb`; gerodet wird nur über `visible_instance_count`. Rang und Picking-Gitter liegen node-frei in `ForestLayout`/`ForestClearing` (aus dem Spike neu geschrieben, mit Tests). Abbildung über `ForestMapping`: Die Stufen 1–2 (bis 12.000 Bäume) liegen ganz im gerenderten Kreis und werden 1:1 gezeigt; **ab Stufe 3 weicht der Waldrand bis M3 stetig weiter zurück** (siehe Review-Eintrag unten; M3 bringt höhere Standorte und Gruppen-Meshes). Horizont: Nebel je Standort, dahinter ein Fern-Ring aus Kronen-Silhouetten mit anschließendem Kronendach. Der Boden zeigt die Rodungsfläche per Shader (kein zweites Mesh, kein Z-Fighting). Gemessen unter llvmpipe (Xvfb, 1600 × 900): ~0,13–0,23 Mio. sichtbare Dreiecke mit LOD, ~1 Mio. ohne LOD (Budget 3 Mio.); fps nur beim User aussagekräftig.
- 2026-11-28 (M2): **Picking in der Ego-Sicht:** Der Strahl testet Kronen (Ellipsoid) **und Stämme** (Zylinder), weil ein waagerechter Strahl in Augenhöhe nie den Boden trifft. Rückfall Boden: stehender Baum in 3 m Umkreis um den Treffpunkt. Abweichung: Trifft der Strahl in Reichweite nur freien Boden, zählt der Klick trotzdem (es fällt der nächste Baum in Rodungsreihenfolge), damit Klicken auch ohne Baum in Reichweite möglich bleibt (z. B. wenn in der Kabine der Waldrand außer Reichweite liegt); ein Klick in den Himmel bewirkt nichts. Ein angeklickter Baum wird per Tausch zum nächsten in der Reihenfolge (Plan 3.4); bei K1 fällt er nach 7 Klicks. Die Tausche werden nicht gespeichert: Nach dem Laden sind genau die ersten Ränge gefällt. Klicks über Shop, HUD und Dialogen erreichen die Welt nicht (`_unhandled_input` plus Prüfung des Hover-Elements). Reichweite: zu Fuß 60 m, Kabine 260 m.
- 2026-11-28 (M2): **FirstPersonRig und Standorte:** Standorte stehen als Code-Daten in `src/world/vantage_point.gd` (`VantagePoint.all()`), nicht in `balance.json`, weil sie Darstellung und keine Spielbalance sind; M3 ergänzt dort weitere Einträge. M2: zu Fuß (1,7 m, Werkzeug-Platzhalter unten rechts, WASD bzw. Pfeiltasten, Laufradius = freier Radius der Lichtung − 1,2 m, höchstens 70 m) und Harvester-Kabine (4 m, Platzhalter-Rahmen aus Säulen, Dach, Armaturenbrett und Fahrgestell). Die Kabine bleibt beim Umsehen stehen, nur der Kopf dreht sich. In der Kabine gibt es in M2 noch keine Bewegung („begrenzte Bewegung“ folgt mit den Fahrzeugen in M3). Umsehen mit gehaltener rechter oder mittlerer Maustaste (Maus gefangen, danach an alter Stelle frei), Nicken begrenzt je Standort. Standortwechsel springen ohne Fahrt (Aufstiegsfahrten in M3). Neue Input-Aktionen `move_forward/back/left/right` in `project.godot`.
- 2026-11-28 (M2): **Ereignisse (Teil C):** Der Umweltprüfer erscheint **in der Welt** (Platzhalter-Figur mit schwebender Markierung, vor dem Spieler in Blickrichtung) **und** als Karte im HUD; beides ruft `GameManager.bribe_inspector()`. Widerstände erscheinen als HUD-Karte mit Wirkung, Preis und Button „Beilegen“ (gesperrt, solange das Geld fehlt). Die Logik bleibt im Core (`GameSession.events()`, `bribe_inspector()`, `pay_resistance()`), der GameManager meldet `event_resolved`. Dialog „Während du weg warst“: Abwesenheit, angerechnete Zeit mit Auslastung, gefällte Bäume, Erlöse, erzeugte Einheiten und Hinweise (auf 2 h begrenzt, Nanobots pausiert, kurz vor dem Ende angehalten); er blockiert solange Klicks in die Welt. Neue Core-Funktion `NumberFormat.duration` („2 h 07 min“; h/min/s sind wie die Zahlenabkürzungen Teil der Zahlenschreibweise und stehen nicht in `strings.csv`).
- 2026-11-28 (M2): **Ego-Benchmark:** im Hauptspiel per `kahlschlag.exe -- --benchmark` (Optionen `--bench-seconds=`, `--bench-out=`, `--quit-when-done`), auf einem neuen Spiel ohne Speichern. Sechs Szenarien (zu Fuß: Start, Blick ins Kronendach, halbe Lichtung, ohne LOD; Kabine: mittlere Lichtung, Waldrand weit weg), je 1 s Aufwärmen + 10 s Messung mit einer vollen Drehung; Ergebnis als CSV/Text unter `user://benchmark/`. Die CI legt `benchmark_starten.bat`/`.sh` neben die Spiel-Builds. `verify.sh` hat dafür Schritt **6b** (headless, prüft nur Ablauf und vollständige CSV). `tools/screenshot.gd` kennt zusätzlich `--event=inspector|bonus|<widerstand>`, `--offline=<s>`, `--look=<gier>,<nick>` und `--clicks=<n>` für die Screenshot-Suite (Teil D).
- 2026-11-28 (M2): **Debug-Menü (Teil D)** (`scenes/ui/debug_menu.tscn`, `src/ui/debug_menu.gd`, Logik in `src/core/debug_tools.gd`): F3 (neue Aktion `toggle_debug`), nur in Debug-Builds (`OS.is_debug_build()`, sonst entfernt es sich selbst). Aktionen: Kapital ×10 (ab mindestens 10 $), Zeit vorspulen +1 min/+10 min/+1 h (live über `Simulation.tick`, es wird nichts gekauft) und Zeitraffer ×1/×10/×100 (neuer Parameter `sim_scale` in `GameSession.advance`; die Autosave-Uhr bleibt bei Echtzeit), „Stufe freischalten“ in zwei Varianten (nächste **Produzentenstufe**: 1 Einheit gratis; nächste **Aufstiegsstufe**: Sprung auf deren Grenze, ohne Kamerafahrt wie in 3.4 vorgesehen), Checkpoints P3/P5 laden, eigener Slot (`user://checkpoints/debug_slot.json`), „Zurück zum Spielstand“, Telemetrie an/aus. Plan 4.4 nennt „Kapital setzen“; umgesetzt ist „Kapital ×10“ wie in der Aufgabe. **Abweichung:** Eine geladene Checkpoint- oder Slot-Partie **speichert nie** (auch kein Autosave), damit ein Checkpoint-Test den Spielstand des Spielers nicht überschreibt; „Zurück zum Spielstand“ lädt ihn wieder. Weil die CI-Builds Release-Builds ohne Debug-Menü sind, exportiert die CI zusätzlich `kahlschlag_debug.exe` (`--export-debug`, Artefakt `kahlschlag-windows-debug`) für den Checkpoint-Test P3 → P5.
- 2026-11-28 (M2): **Checkpoint-Spielstände** `data/checkpoints/p3.json` und `p5.json` erzeugt `tools/make_checkpoints.gd` aus dem Balancing-Simulator: Profil „aktiv“ bis **direkt nach dem ersten Kauf** von P3 (29 min Spielzeit) bzw. P5 (59 min). Dafür hat `BalanceRunner.Profile` das Feld `stop_after_tier` (Standard −1, ändert die Simulator-Läufe nicht). Die Dateien sind normale Spielstände (`SaveCodec`) mit einem Zusatzfeld `checkpoint` (Herkunft), das der Loader ignoriert. Ein GUT-Test (`test_checkpoints.gd`) prüft, dass beide laden, zur Stufe passen, weiterspielbar sind und **exakt dem aktuellen Simulator-Ergebnis entsprechen**: Nach jeder Änderung an `balance.json` müssen sie neu erzeugt werden (`-- --check` prüft ohne Schreiben). `export_presets.cfg` nimmt `data/checkpoints/*.json` ausdrücklich in den Export auf.
- 2026-11-28 (M2): **Telemetrie-CSV** (`src/core/telemetry_log.gd`, Plan 4.4): eine Datei je Spielsitzung unter `user://telemetry/telemetry_JJJJMMTT_hhmmss.csv`, höchstens 20 Dateien (älteste werden gelöscht). Zeilen: Sitzungsstart (neu/geladen/Checkpoint), Offline-Zeit, alle 30 s Echtzeit eine Messzeile, jeder Kauf (`producer:p1`, `tool:k2`, `choice:c1=…` mit Stückzahl), Umweltprüfer, Widerstand, Debug-Aktionen, Spielende, Fenster geschlossen. Spalten: Zeit, Spielzeit, Ereignis, Detail, Menge, Kapital, gefällt, Fortschritt, Bäume/s, $/Baum, Einkommen/s, Klickleistung, Klicks, Produzentenstufe, Werkzeug, Veredelung, Aufstiegsstufe; Zahlen immer mit Punkt. **Keine Netzwerk-Übertragung.** Geschrieben wird nur in der Partie des Spielers (aus der Hauptszene gestartet), nie in Tests, Werkzeugen, Screenshots oder im Benchmark. Standardmäßig an, damit der User nach einem Playtest die Datei schicken kann; die Einstellung „an/aus“ liegt als `ConfigFile` in `user://settings.cfg` (kein Spielstand). `GameManager.notify_purchased(was, menge)` nimmt dafür jetzt Art und Stückzahl mit.
- 2026-11-28 (M2): **Smoke-Test** (`tools/smoke_test.tscn`, verify.sh Schritt 6) mit eigenem Spielstand- und Telemetrie-Pfad unter `user://smoke/` (wird danach gelöscht): Hauptszene starten, 600 Frames, Baum per Picking fällen, P1 über den Button im Shop-Panel kaufen, 1,5 s Echtzeit-Ticks, speichern, laden, Debug-Menü per F3 (Geld, +10 min, Aufstiegsstufe, Checkpoint P3, zurück zum Spielstand und prüfen, dass er unberührt ist), Telemetrie-Datei prüfen, **Durchlauf von 100 % bis P4 über die echte Spiellogik** und Spielende. Der Durchlauf nutzt `tools/playthrough_bot.gd` (`PlaythroughBot`): `GameSession.advance` im 10-Hz-Takt, Klicks, Käufe nur über das `ShopModel` der Partie (günstigstes bezahlbares Angebot, 4 Klicks/s), Ereignisse über die Session; Ergebnis: P2 nach ~8 min, P3 nach ~29 min, P4 nach ~65 min, längste Kaufpause ~1,5 min (der gierige Simulator-Spieler ist schneller). Abweichung von Plan 4.2 („Debug-Zeitraffer bis zum Ende“): Ohne Käufe kommt kein Zeitraffer ans Ende, deshalb setzt der Smoke-Test den Wald auf fast leer und lässt dann den Zeitraffer ×100 in Echtzeit laufen; geprüft wird, dass das Ende genau einmal gemeldet wird. Ein GUT-Test (`test_playthrough.gd`) spielt zusätzlich bis P3.
- 2026-11-28 (M2): **Screenshot-Suite** (`tools/screenshot_suite.sh`, von verify.sh in Schritt 7 eingebunden): je Zustand ein eigener Godot-Lauf in DE/EN bei 1280×720 und 1920×1080 – Ego-Sicht Stufe 1 (`main_*`), Ego-Sicht Stufe 2 (`ego_stufe2_*`), Shop offen, Reiter Optimierungen, Entweder-oder-Karte, Umweltprüfer, Widerstand, „Während du weg warst“, Debug-Menü. `tools/screenshot.gd` kennt dafür zusätzlich `--debug-menu`.
- 2026-11-28 (M2): **Review-Funde behoben.** (1) **Rodung ab Stufe 3:** Statt „alle gerenderten Bäume gefällt“ (Sprung von ~16.500 Bäumen bei 12.000 und leere Welt bis P4) gilt `ForestMapping.rendered_felled_instances`: Stufen, die in den gerenderten Kreis passen, zeigen genau `gefällt` Bäume; danach halbiert sich der stehende Rest je Stufe (innerhalb der Stufe logarithmisch nach gefällt, in der letzten Stufe bis 0). Das ist stetig an jeder Grenze, monoton und lässt bis zum Spielende Wald zum Fällen stehen. Abweichung von Plan 3.4 („sichtbar = gefällt / C_s“): Mit 1 Instanz = 1 Baum würde diese Regel an jeder Stufengrenze gefällte Bäume wieder aufstellen (bei 12.000 → 140.000 von 12.000 auf ~2.400 gefällte Instanzen); bis M3 höhere Standorte bringt, ist das stetige Zurückweichen die ehrlichere Darstellung. Boden-Rodungsfläche und Fern-Ring folgen der sichtbaren Rodung. Neuer Screenshot `ego_checkpoint_p3_*` (Checkpoint P3, Kabine mit stehendem Wald). (2) **Gleitkomma beim Fällen:** 7 × 1/7 ergibt 0,99999…; `ForestMapping.snapped_floor` rundet mit Toleranz ab, damit der angeklickte Baum bei K1 mit genau dem 7. Klick fällt und (n / C) · C wieder n ergibt. Tests und Smoke-Test klicken jetzt genau so oft wie die Regel verlangt und prüfen den Stand vor dem letzten Klick. (3) **Lange Pausen:** `GameSession.advance(echtzeit, zeitraffer, wanduhr_sprung)` rechnet den Überhang über 60 s sofort per `Simulation.integrate_offline` ab; vorher ging er verloren, weil das nächste Autosave `last_saved_unix` neu setzte. Der GameManager meldet `offline_applied`, die Hauptszene zeigt den Dialog. (4) **Debug-Checkpoints:** `load_checkpoint` speichert vorher die Partie des Spielers; „Zurück zum Spielstand“ rechnet die Zeit in der Checkpoint-Partie nicht als Offline-Zeit an. (5) **Screenshot-Werkzeug:** Die Spielzeit steht während der Aufnahmen (`GameManager.frozen`), jede Aufnahme beginnt mit demselben Spielstand, und ein verlangtes Ereignis bzw. der Offline-Dialog muss bei der Aufnahme noch sichtbar sein (sonst Fehler, verify.sh rot). (6) **Benchmark-Banner:** zeigt nur übersetzte Zeilen (`BENCH_DONE`, `BENCH_RESULT_LINE` je Szenario); die TXT/CSV-Dateien sind technisch und sprachneutral (englische Feldnamen). Verworfen: Der Fund „3×3-Nachbarschaft beim Picking zu klein“ trifft nicht zu: Krone 3,38 m + Versatz 1,25 m + halber Abtastschritt 0,95 m = 5,58 m < 1,5 Zellen (5,67 m), also liegt immer ein Abtastpunkt in einer Nachbarzelle des getroffenen Baums. Das sichern jetzt drei Tests ab (Maß-Ungleichung, streifende Strahlen mit 0,95 × Kronenradius, Vergleich mit einer Rechnung über alle Bäume).
- 2026-11-28 (M3): **Aufstiegsstufen & Kamera (Teil A).** Alle neun Ego-Standorte aus 3.4 stehen in `src/world/vantage_point.gd`, die node-freie Rechnung in `src/core/vantage_math.gd` (Geometrie auf Erdkugel und Ebene, Passung, Aufstiegsfahrt, Kreisen/Schwenken/Fahren; Tests `test_vantage_math.gd`, `test_vantage_point.gd`, `test_first_person_rig.gd`). **Passung Höhe/Sichtfeld ↔ Stufengrenze C_s:** Fläche der Stufe A_s = C_s / 70.000 Bäume je km² (Plan 1.3), Radius R_s. Sichtweite D = Bodenentfernung der Bildzeile 30 % von oben bei der Grundneigung, höchstens die Nebel-Halbwertsweite ln 2 / Nebeldichte (Godots exponentieller Nebel) und der Horizont; sichtbare Fläche = Kugelkappe bzw. Kreis mit Radius D. Bedingung (GUT-Test für jede Stufe, Kugel **und** Ebene): 0,5 ≤ A_vis / A_s ≤ 2. In Bodennähe liegt die Bezugszeile über dem Horizont, dort bestimmt der Nebel die Sicht. Ergebnis (Augenhöhe · vertikales Sichtfeld · Grundneigung → D / R_s · Verhältnis Kugel/Ebene): 1 zu Fuß 1,7 m · 70° · −4° → 67 m / 67 m · 0,98 · 2 Harvester-Kabine 4 m · 72° · −6° → 231 m / 234 m · 0,98 · 3 Hubsteiger 60 m · 62° · −17,5° → 862 m / 798 m · 1,17/1,16 · 4 Hubschrauber 300 m · 60° · −19° → 2,9 km / 2,8 km · 1,06 · 5 Kleinflugzeug 1,5 km · 58° · −21° → 10,1 km / 9,5 km · 1,12/1,11 · 6 Frachtflugzeug (Blick aus der Heckrampe) 5 km · 56° · −21° → 32 km / 33 km · 0,94/0,91 · 7 Stratosphärenballon 20 km · 54° · −22° → 114 km / 113 km · 1,01/0,92 · 8 Suborbital-Kapsel 100 km · 52° · −27° → 392 km / 387 km · 1,02/0,81 · 9 Orbitalstation 400 km · 50° · −32° → 1.450 km / 1.332 km · 1,18/0,59. **Abweichung:** Der Hubsteiger steht auf **60 m** statt ~30 m, weil aus 30 m die Bezugszeile für R_3 ≈ 800 m fast am Horizont läge (Sichtfeld halb Himmel). Nah-/Fernebene je Standort mit Verhältnis ≤ 2·10⁴ (Tiefenpuffer), ab 1 km Höhe reicht die Fernebene bis hinter den Horizont. **Bewegung:** zu Fuß WASD in der Lichtung (wie M2); Kabine fährt (W/S Gas, A/D lenken) im gerodeten Bereich, höchstens 45 m um die Mitte; Hubsteiger-Gondel fährt und schwenkt im Umkreis von 30 m; Hubschrauber, Klein-, Frachtflugzeug und Ballon kreisen langsam „Nase zur Mitte“ (Radius 350 m–8 km, Umlauf 160–420 s, Radius < 0,35 R_s, damit das Ziel im Bild bleibt); Kapsel schwenkt ±10° in 50 s; Station nur Umsehen. Umsehen mit rechter Maustaste wie bisher, relativ zum Fahrzeug. **Aufstiegsfahrt:** nur beim Freischalten genau der nächsten Stufe im laufenden Spiel (`VantageMath.transition_kind`); Laden, Offline-Abrechnung, Debug-Aktionen, mehrere Stufen auf einmal und Rückschritte (Checkpoint) springen ohne Fahrt. Dauer 2,5–4 s (wächst mit ln des Höhenverhältnisses), Höhe, Nah-/Fernebene und Nebel logarithmisch, Blick nickt in der Mitte bis 12° nach unten, der Cockpitrahmen wechselt bei halber Fahrt. Überspringen mit Leertaste (neue Input-Aktion `skip_ascent`) oder Linksklick (fällt dabei nichts); während der Fahrt sind Fällen, Umsehen und Bewegung gesperrt, das HUD zeigt „Neuer Standort: … · Leertaste oder Klick: überspringen“ (`HUD_ASCENT`). Eine laufende Fahrt, die ein Sprung unterbricht, meldet trotzdem ihr Ende (Hinweis verschwindet). **Cockpitrahmen** (`src/world/cockpit_frames.gd`): je Standort ein eigener, dezenter Rahmen am Bildrand (Axt, Kabinensäulen, Gondel-Geländer, Kanzelstreben, Hochdecker-Streben, Heckrampe, Ballonkorb, rundes Bullauge, achteckiges Kuppelfenster); Bildmitte bleibt frei. Er hängt am Fahrzeug, nicht an der Kamera, und wird mit der Nahebene skaliert (gleiches Aussehen, genauer Tiefenpuffer auch in 400 km Höhe). **Abweichung:** Die Pakete enthalten keine Cockpit-Innenansichten; deshalb bleiben die Rahmen prozedural im Low-Poly-Stil, nur die Station nutzt Teile aus dem Ultimate Space Kit (Solarflügel, Antenne). **Vorgezogen (Horizont aus der Höhe, sonst wären die Stufen 4–9 nur Nebel):** Der Boden ist ein Polar-Gitter, das der Kamera folgt und bis zur Fernebene reicht; der Vertex-Shader senkt ihn um d²/2R (Erdkrümmung), aus der Höhe liegt der Horizont damit richtig (Kapsel, Station: sichtbarer Erdrand). Jenseits des Fern-Rings zeigt er ein Kronendach mit Rauschen über mehrere Größenordnungen. Ab Kapsel wird der Himmel zum Weltraum (`VantagePoint.space`, Farben der ProceduralSky werden überblendet, die Szene-Ressource bleibt unverändert) und eine additive Atmosphären-Hülle zeigt den blauen Saum am Erdrand. Schatten nur bis 12 m Augenhöhe (Plan 3.4). Der Umweltprüfer erscheint als Figur nur in Stufe 1–2, darüber nur als HUD-Karte. **Noch offen für die weiteren Teile von M3:** Rodung und Wald ab Stufe 3 sind noch Stand M2 (gerenderter 360-m-Kreis, Kronendach-Kacheln/Gruppen-Meshes und die großflächige Rodung folgen mit dem ForestRenderer). **Ego-Benchmark** um je ein Szenario für die Stufen 3–9 erweitert (13 Szenarien); unter llvmpipe (Xvfb, 1600 × 900) sichtbar: zu Fuß ~0,27 Mio. Dreiecke (Boden-Gitter +37.000), Stufen 3–9 0,04–0,12 Mio., ohne LOD ~1,0 Mio. (Budget 3 Mio.). **Screenshots:** die Suite nimmt zusätzlich alle neun Stufen (`stufe1_zu_fuss` … `stufe9_station`, nur DE 1280 × 720 wegen der Laufzeit) und eine angehaltene Aufstiegsfahrt (`aufstieg_fahrt`, DE/EN) auf; `tools/screenshot.gd` kennt dafür `--ascent=<0..1>` und hält Kreisen/Schwenken während der Aufnahmen an. Der Smoke-Test prüft eine echte Fahrt Kabine → Hubsteiger und dass der Debug-Sprung ohne Fahrt bleibt.
- 2026-11-28 (M3): **Wald-Rendering mit echten Assets (Teil B).** **Asset-Schicht:** `data/asset_map.json` ordnet Rollen (`tree_near_a/b/c`, `tree_near_palm`, `tree_mid_*`, `tree_far`, `stump_a/b`, `log`, `fern`, `plant_big`, `bush`, `flower`, `clump_crown_*`, `clump_palm`, `station_solar`, `station_antenna`) Modellen aus `assets/vendor/` zu, mit Zielmaßen (`height_m`, `width_m`), Dreiecksbudget (`max_triangles`) und Umfärbung (`recolor` → Palette); dazu Baumarten (`tree_variants`: Nah-/Mittel-Modell, Gewicht, Höhenstreckung), Laub- und Blütenfarben, Stümpfe, Unterholz und Kronen für Baumgruppen. Loader/Validator `src/world/asset_map.gd` (unbekannte Felder sind Fehler, Pfade müssen existieren), Mesh-Aufbau `src/world/asset_meshes.gd`: glTF-Szene instanzieren, alle `MeshInstance3D` mit Transformation einsammeln, auf die Zielmaße normieren; `baked` verschmilzt alle Flächen zu einer (ein Draw-Call je MultiMesh, Materialfarben als Vertex-Farben), `textured` behält die Paket-Materialien. Das Laub bekommt einen eigenen Shader (Textur nur als Helligkeit, Farbe aus der Regenwald-Palette × Instanzfarbe), so passen Quaternius-Laub (gelbgrün, rot bei den TwistedTrees) und Kenney-Laub (türkis) zur grünen Palette. Instanzfarben laufen über `INSTANCE_CUSTOM`, damit nur das Laub getönt wird. **Fund:** Der Compatibility-Renderer multipliziert `COLOR` immer mit der Instanzfarbe; ist nur `use_custom_data` an, ist sie 0 (alles schwarz). Deshalb sind Farb- und Custom-Puffer beide an, die Instanzfarbe ist weiß (20 Floats je Instanz). Gemessene Dreiecke: Quaternius `CommonTree_5/3/4` 3.182/3.505/4.066, Kenney-Mittelbäume 114–215, Fern-Baum `tree_fat` 50, Stümpfe 96/120, Unterholz 288–1.368; GUT-Test `test_asset_map.gd` prüft Budgets, Normierung, Pfade und den Validator. **Vorgezogen aus M5** (Wunsch des Users nach Cartoon-Look statt Platzhaltern): CC0-Bäume, -Stümpfe und -Pflanzen aus den Paketen, umgefärbt, mit LOD; die prozeduralen Platzhalter-Bäume (`tree_meshes.gd`) und der Fern-Ring aus M2 sind entfernt. Toon-Shader, Licht und Farbpaletten-Atlas bleiben M5. **Maßstabsgetreue Welt statt Zurückweichen (Abweichung von Plan 3.4 und vom M2-Eintrag):** Was gerodet ist, entscheidet überall dasselbe Rodungsmuster `src/core/clearing_pattern.gd` (reine Logik): Jeder Bodenpunkt hat einen wirksamen Radius r_eff = r / g(θ, r), gerodet ist er, sobald der Rodungsradius ρ(gefällt) größer ist. g enthält einen unregelmäßigen Rand (Wellen im log-polaren Raum, dadurch sieht jede Stufe aus wie die vorige, vergrößert), **fünf Hauptstraßen**, die der Front bis 1,85 · ρ vorauslaufen, und **Seitenstraßen** in logarithmischen Abständen (ln 1,12), die von der Straße aus nach außen gerodet werden (Fischgräte). Auf großer Skala geht die Form in einen **stilisierten Amazonas-Umriss** über (fünf Harmonische, Fläche = Ziel / 70.000 je km², R_A ≈ 1.332 km); Straßen und Wellen verschwinden zum Rand, sodass bei gefällt = Ziel genau der Wald im Umriss gerodet ist. Die Beziehung Fläche ↔ gefällt wird einmal numerisch integriert (log-polares Gitter 240 × 360, ~0,55 s, danach zwischengespeichert) und als monotone Tabelle gehalten; Monte-Carlo-Tests bestätigen „Fläche · Dichte = gefällt“ auf ±5 % von 1.000 bis 10¹¹ Bäumen und „Stufenstart = 1/Faktor“ auf ±1,2 Prozentpunkte. `ForestMapping` liefert dazu `clear_radius(gefällt, seed, Ziel)` und `View.clear_radius`, der Zustand bleibt eine reine Funktion von (gefällt, seed). Einzelbäume werden nach r_eff sortiert, genau `gefällt` Ränge sind gefällt (Klicks bleiben exakt); die Start-Lichtung ist das Muster bei der Fläche eines 8-m-Kreises. `ForestMapping.rendered_felled_instances` (Notlösung aus M2) ist entfernt: Ab ~28.500 Bäumen ist der 360-m-Kreis gerodet, der Wald steht weiter draußen als Baumgruppen. **Ebenen (Clipmap mit `visibility_range`, dadurch auch während der Aufstiegsfahrt stetige Übergänge):** (1) Einzelbäume im 360-m-Kreis, vier Baumarten (zwei Laubbäume, Überständer, Palme), Nah-Modelle (Quaternius bzw. Kenney-Palme) dynamisch für stehende Bäume bis 28 m um die Kamera, sonst je Chunk ein Mittel-Modell je Art bis 110 m und ein Fern-Modell für alle; Stümpfe (zwei Kenney-Modelle) und jeder neunte Baum als liegender Stamm bis 150 m; Unterholz (Farne, Großblattpflanzen, Blütenbüsche, Blumen) bis 55 m, verschwindet mit der Rodung. (2) Baumgruppen-Kacheln (`src/world/forest_tiles.gd`) in drei Ringen: 24 m (360 m–1,3 km), 86 m (–4,7 km), 311 m (–16,9 km); jede Kachel steht für Kachelfläche · 0,07 Bäume, Rang = Rang ihres Mittelpunkts, sortiert je Chunk (Sektor × Band). Nah eine Gruppe aus acht Kenney-Kronen (`src/world/clump_meshes.gd`, je Krone eine Palettenfarbe, selten blühend), fern ein gewellter Kronendach-Hügel (prozedural, ~40 Dreiecke); die Höhe wächst mit √(Kachelgröße) (Diorama-Überhöhung, sonst wäre der Waldrand aus der Höhe flach). Ein vierter Ring mit 1,1-km-Kacheln sah aus 20 km Höhe schlechter aus als der Boden-Impostor und ist verworfen. (3) Boden-Shader `src/world/shaders/forest_ground.gdshader` als Kronendach-Impostor bis zum Horizont: dieselbe Musterformel (Parameter aus `ClearingPattern.shader_params()`, ein Test vergleicht sie mit den Uniforms), Kronen-Kuppeln in sieben Größenordnungen (je nach Bildpunktgröße ausgeblendet), gerodeter Boden mit Stümpfen auf dem Baumraster, dunkler Schattensaum an der Waldkante, weit hinter der Front Felderteppich (Weide, Soja, rote Erde) als Folgenutzung, außerhalb des Umrisses Savanne, Anden (Westen) und Atlantik (Nordosten), dazu Amazonas mit zwei Nebenflüssen (stilisiert, mindestens 180 km von der Mitte entfernt). Die Grundrichtung der Kamera liegt zwischen zwei Hauptstraßen, damit aus der Höhe beide schräg im Bild liegen. **Picking ab Stufe 3 trifft Waldstücke:** Stufe 1–2 wie bisher (Kronen/Stämme, Tausch des angeklickten Baums); ab Stufe 3 schneidet der Strahl die Erdkugel (64-Bit-Rechnung, auch aus 400 km genau), steht dort Wald, ist es ein Waldstück (`PickKind.FOREST`, Ziel-Hervorhebung, Klick zählt), sonst gerodeter Boden. **Maßstabsangabe im HUD ab Stufe 3** (unten links, `src/ui/scale_bar.gd`, Rechnung in `src/core/scale_math.gd`): Balken mit runder Länge (1/2/5 · 10^k m, `NumberFormat.distance`) aus Meter je Bildpunkt in der Bildmitte und „1 Waldstück ≈ N Bäume“ (Stufe 3–5) bzw. „1 Bildpunkt ≈ N Bäume“ (Stufe 6–9); neue Keys `HUD_SCALE_TITLE`, `HUD_SCALE_TILE`, `HUD_SCALE_PIXEL`. **Leistung** (llvmpipe, Xvfb, 1600 × 900, sichtbare Dreiecke): zu Fuß ins Kronendach ~2,2 Mio. vor bzw. ~1,2 Mio. nach dem Ausdünnen des Unterholzes, halbe Lichtung ~1,2 Mio., Kabine ~0,8–0,9 Mio., Hubsteiger 0,5–0,75 Mio., Hubschrauber ~0,3 Mio., darüber 0,04–0,16 Mio. (Budget 3 Mio.); die Belastungstests ohne LOD liegen bei 7–9 Mio. und sind bewusst kein Budgetfall. Ego-Benchmark um `lift_start` (Waldrand mit nahen Baumgruppen) und `lift_no_lod` erweitert (15 Szenarien). fps misst nur der User.
- 2026-11-28 (M3): **Look & Effekte (Teil C).** **Licht und Himmel** (`scenes/main.tscn`, `src/world/world_look.gd`): warme Sonne (1,0 / 0,94 / 0,84, Energie 1,25), Farbverlauf-Himmel (kräftiges Blau oben, heller Horizont), getönter, blaugrüner Nebel, Sättigung 1,12 über `adjustment_saturation`. Filmic und ACES sind ausprobiert (Screenshot-Vergleich): beide hellen die Rodung zu Weiß auf und nehmen dem Laub die Farbe; gewählt ist deshalb Linear + Sättigung (kräftigste Cartoon-Farben). **Abweichung Nebel:** Gezeichnet wird mit halber Dichte der Standort-Sichtweite (`WorldLook.FOG_RENDER_SCALE` = 0,5); die Sichtweiten-Dichte aus Teil A bleibt Rechengröße für die Passung zu C_s (Tests unverändert). Mit voller Dichte war der Wald schon in 30–60 m pastellig grau. **Welt-Feedback** (`src/core/world_mood.gd`, reine Logik): logarithmischer Fortschritt p = log10(1 + gefällt) / log10(1 + Ziel) wie die Log-Leiste; daraus Bodenzustand (Rodung ab p = 0,2 von sattem Grün über Beige bis Grau bei p = 0,94; altes Rodungsland innen weiter als die Front, Faktor 1,4), Smog ab p = 0,36 (etwa Stufe 3: bräunlicher Dunst in Nebel und Horizont, Nebel bis ×1,9 dichter, Sonne wärmer und bis −22 % schwächer) und Sättigung von 1,12 auf 0,72. Der Boden-Shader bekommt `ground_fresh`/`ground_old`/`ground_state` (Erdflecken, rote Erde nur im mittleren Zustand, Felder vergrauen, großflächige Helligkeitsunterschiede aus dem Weltraum). Der Wald selbst bleibt grün (Ton-Regel: nüchtern, kein Endzeit-Look). **Wind:** Vertex-Shader in den Asset-Materialien (Laub-Shader und verschmolzene Meshes, `AssetMeshes.WIND_CODE`): Auslenkung mit Höhe², Phase aus der Instanzposition, feines Flattern; Stärke je Rolle über das neue optionale Feld `sway` in `data/asset_map.json` (Bäume 0,28 m, Palmen 0,4 m, Unterholz 0,06–0,12 m; Stümpfe, Stämme und Baumgruppen-Kacheln still). **Fall-Animation** (`src/core/fall_motion.gd` + `src/world/felling_effects.gd`): Ausholen (gestaucht, lehnt zurück), Kippen wie im freien Fall (gestreckt), Aufprall mit Stauchung und zwei Hüpfern, kurz liegen, „Puff“ und weg; eine Kopie fällt als eigenes MultiMesh mit einer Instanz (gleicher Laub-Shader und Instanzfarbe, nah das Quaternius-, sonst das Kenney-Modell, kein Formwechsel), der Renderer zeigt sofort den Stumpf. Es fallen der angeklickte Baum und in Stufe 1–2 auch die von Produzenten gefällten Bäume in bis zu 120 m (höchstens 3 neue je Abgleich, 8 gleichzeitig), schräg seitlich vom Spieler weg; Sprünge (Laden, Offline, Debug) zeigen keine Animation. `ForestRenderer.take_felled()` liefert dazu die zuletzt gefällten IDs (Rang-Reihenfolge). **Späne und Staub:** CPUParticles3D-Pools (läuft im Compatibility-Renderer), Späne beim Treffer, Staubwolke beim Aufprall, ab Stufe 3 Rauch und Späne am Waldstück in Bildgröße (Plan 3.4 „Späne, Rauch, Zahl“). **Werkzeug:** Die Pakete enthalten keine Axt (Medieval-Kit-Requisiten durchsucht), deshalb `src/world/tool_models.gd` im Quaternius-Stil (flach schattiert, kräftige Formen, Vertex-Farben): je Klick-Werkzeug ein Modell – stumpfe Axt mit Scharten und Klebeband (der Kopf schlackert nach jedem Schlag, Plan 2.2 „der Griff wackelt“), rostige Axt, Stahlaxt mit rotem Griff, Motorsäge (K4). Schwung als reine Zeitkurve (`src/core/tool_swing.gd`: ausholen, Schlag nach vorn unten, federnd zurück; Säge drückt und rüttelt), Wippen beim Gehen; `src/world/held_tool.gd` ersetzt den Platzhalter aus M2. **Kamera-Wackler** (`src/core/camera_shake.gd`, Trauma²-Prinzip, deterministisch): Klick 0,16, Waldstück 0,1, Aufprall in der Nähe bis 0,45, klingt in < 1 s ab. **Fliehende Tiere** (`src/world/fleeing_animals.gd`, Weg in `src/core/flee_path.gd`): Reh, Fuchs und Hirsch aus Quaternius Animals mit ihrer `Gallop`-Animation in Schleife, neue Rollen `animal_*` und Liste `fleeing_animals` (Gewicht, `speed_mps`) in `data/asset_map.json`; erstes Fällen einer Sitzung immer, danach mit 40 % je Fäll-Ereignis, frühestens alle 7 s, höchstens 3 gleichzeitig; sie springen im Blickfeld aus dem Waldrand und laufen schräg in den Wald. Nur Stufe 1–2 (darüber wären sie kleiner als ein Bildpunkt). **Asset-Schicht:** Stümpfe bekommen eine hellere Rinde (`stump_bark`), sonst wirkten sie aus dem Hubsteiger schwarz. **Ego-Benchmark:** neues Szenario `foot_felling` (Lichtung mit dauernd 8 fallenden Bäumen, Spänen und Tieren; 16 Szenarien). **Screenshots:** `tools/screenshot.gd` kennt `--fall=<s>`, `--swing=<s>`, `--animal=<s>`, `--tool=<0..3>`; die Suite nimmt zusätzlich Fall-Animation mit Tier, Stahlaxt im Schwung und Motorsäge auf (DE, 1280 × 720). **Smoke-Test:** prüft Fall-Animation und Werkzeug-Schwung beim Klick. Toon-Shader und Farbpaletten-Atlas bleiben M5.
- 2026-11-28 (M3): **Screenshots, Leistung, Feinschliff (Teil D).** **Screenshot-Serie aller Stufen bei 0/50/100 %** (M3 Schritt 5): `tools/screenshot_suite.sh` nimmt jede der neun Stufen dreimal auf (`stufe<s>_<standort>_000|050|100_de_1280x720.png`, 27 Bilder, nur DE 1280 × 720 wegen der Laufzeit); die bisherigen Einzelbilder je Stufe (Mitte) entfallen. Definition (`ForestMapping.felled_at_progress`, reine Funktion mit Tests): Prozent = sichtbar gefällter Anteil gefällt / C_s wie in 3.4, 0 % = Stufenstart C_(s-1) (Stufe 1: 0), 50 % = C_s / 2, 100 % = knapp unter C_s (C_s · 0,999, die Stufe gilt noch); `tools/screenshot.gd` kennt dafür `--stage=<s>:<prozent>`. **Befund:** Von 0 % auf 50 % ist der Fortschritt in jeder Stufe deutlich; von 50 % auf 100 % rückt der Waldrand wegen der Perspektive nur noch wenig (die äußere Hälfte der Fläche liegt nah am Horizont, z. B. Hubsteiger: Waldrand in 560 m bzw. 800 m Entfernung = 6,1° bzw. 4,3° unter der Waagerechten). Das ist so gewollt (100 % = die ganze sichtbare Fläche ist gerodet, danach zeigt der nächste Standort wieder Wald); eine mit dem Fortschritt steigende Kamera hätte jede Stufe gleich aussehen lassen und ist verworfen. **Look nach Durchsicht der Serie:** (1) Werkzeug empfängt keine Schatten mehr (`disable_receive_shadows`, wie ein Viewmodel), im Wald war die Axt fast schwarz. (2) Rodungsland aus der Höhe weniger eintönig: Großparzellen (Betriebe à 3 km, Regionen à 17 km) mit eigener Hauptnutzung, großflächige Flecken (1,8 km und 9 km) auf frischem Kahlschlag, Felder vergrauen mit dem Bodenzustand nur noch zu 40 % statt 75 %. (3) Smog schwächer und wärmer: Dunstanteil höchstens 0,5 statt 0,75, Nebel höchstens ×1,6 statt ×1,9, Smogfarbe ockerfarben statt graubraun, Sättigung am Ende 0,84 statt 0,72 (vorher wirkten Stufe 6–9 einheitlich mauve-grau). (4) Im Weltraum scheint die Sonne ungefiltert (`WorldLook.SPACE_SUN`), Stationsrahmen heller (0,78); vorher wirkten Fensterrahmen und Space-Kit-Teile ockerbraun wie Holz. (5) Kabinen-Fahrgestell endet knapp vor der Kabine statt 2,3 m davor, das gelbe Blech nahm ein Viertel des Bildes ein. **Leistung:** Schatten mit zwei statt vier Kaskaden und 50 m statt 60 m Reichweite (`scenes/main.tscn`): Schattenpass zu Fuß 2,58 → 1,36 Mio. Dreiecke, Draw-Calls 248 → 196, im Bild kein Unterschied. **Ego-Benchmark für alle Stufen:** Start, Mitte und Ende jeder Stufe (Start/Ende = 0/100 % der Serie, ein Test vergleicht die Werte mit `balance.json`), 31 Szenarien, neue CSV-Spalte `avg_shadow_triangles`; Standard-Messzeit 5 statt 10 s je Szenario, damit der Lauf beim User gut 3 Minuten dauert (`benchmark_starten.bat`-Hinweis in der CI angepasst). Dreiecke und Draw-Calls je Stufe stehen in **`docs/RENDERING.md`** (neu): alle Szenarien mit LOD unter 3 Mio. sichtbaren Dreiecken, am teuersten zu Fuß im Wald (1,6–1,7 Mio. sichtbar + 1,3 Mio. Schatten), ab Stufe 7 nur noch 0,04–0,08 Mio. **Smoke-Test:** fährt jetzt alle acht Aufstiege von zu Fuß bis zur Orbitalstation in Echtzeit (Hinweis, Ziel-Standort, Augenhöhe, Hinweis weg), überspringt die letzte Fahrt mit der Leertaste (`skip_ascent`) und eine weitere per Linksklick (fällt dabei nichts). **Windows-Export lokal getestet:** Mit `export_filter = all_resources` landeten alle ~200 MB aus `assets/vendor/` im Export (`.exe` 206,5 MB); jetzt schließt `exclude_filter` ungenutzte Pakete und Modellfamilien aus, die `.exe` ist **119,8 MB** groß (Template 109,3 MB + PCK ≈ 10,5 MB), Linux 84,0 MB. `test_export_presets.gd` prüft, dass jedes Modell der Asset-Schicht samt Texturen im Export bleibt. Das PCK der `.exe` lädt mit der Linux-Engine (`--main-pack`) alle Szenen fehlerfrei, der Linux-Export rendert unter Xvfb den ganzen Benchmark. Wine 9.0 (testweise per apt installiert und wieder entfernt) bricht im Container schon beim Anlegen des Präfix ab; den Start unter Windows prüft der User.
- 2026-11-28 (M3): **Review-Nacharbeiten.** **Walddichte:** Die Dichte 0,07 Bäume/m² (Plan 1.3) steht nur noch einmal als `ClearingPattern.DENSITY` in `src/core/`; `ScaleMath.DENSITY` und `VantageMath.TREES_PER_M2` verweisen darauf. Abweichung von „statische Spieldaten nur in balance.json“: Die Dichte ist der Weltmaßstab (wie die 390 Mrd. Bäume und die Amazonas-Fläche), kein Balancing-Wert; Simulator und Wirtschaft nutzen sie nicht, und sie steckt in Konstanten (Rodungsmuster-Tabelle, Maßstab, Standort-Passung), die statisch ausgewertet werden. Eine Verlagerung nach balance.json hätte alle drei Klassen auf Instanzen mit geladenen Defs umgestellt; das lohnt erst, wenn die Dichte je Spielmodus variieren soll. **Fischgräte in Stufe 3–5 lesbar:** Seitenstraßen länger (0,5 statt 0,3 der Abzweig-Entfernung), breiter (halbe Breite 0,016 statt 0,011) und mit mehr Vorsprung (0,7 statt 0,6); im Boden-Shader bleiben sie hinter der Front als helle Pisten sichtbar (ab q > 0,3 statt 0,55). GUT-Test: Bei C_3/2 und C_4/2 gibt es gerodete Seitenstraßen-Punkte knapp vor ρ. **Boden ohne Dreiecksfacetten:** Die Betriebe (3 km) im Felderteppich sind Voronoi-Zellen statt je Block gedrehter Raster (die sich an den Blockgrenzen zu Dreiecken zerschnitten); die Bodenfläche je Bildpunkt wird aus Abstand und Blickwinkel berechnet statt aus fwidth(p), das an jeder Kante des gekrümmten Bodennetzes springt. **Schattenpass im Budget:** Plan 3.4 nennt 3 Mio. *sichtbare* Dreiecke; wir zählen den Schattenpass jetzt mit (Iris Xe zahlt ihn genauso). Nahbäume werfen nur bis 16 m selbst Schatten, dahinter (bis 28 m) wirft das Kenney-Mittelmodell als reiner Schatten-Stellvertreter (`SHADOWS_ONLY`) den Schatten. Messwerte in docs/RENDERING.md. **Kleinere Korrekturen:** Kein verschachteltes `sync()` mehr während Aufstiegsfahrten (Sprünge bei Debug/Laden/Offline während einer Fahrt springen, eine neue Fahrt während einer Fahrt startet genau einmal mit dem Rahmen des alten Ziels); `ScaleMath.nice_length` rundet exakte Zehnerpotenzen nicht mehr ab; Maßstabszeile folgt dem Sprachwechsel; Aufprallpunkt fallender Bäume nicht mehr doppelt skaliert; LOD-Umschalter wählt die Nahbäume sofort neu; Bäume außerhalb des Umrisses (r_eff = INF) werden im Layout übersprungen; EN-Maßstabstexte ohne Platzhalter-Marker; Blüten-Tönung nur noch für Arten mit `bloom: true` in `data/asset_map.json` (nicht für die kantige Plateau-Krone und Palmen); CREDITS: ungenutzte Pakete als „derzeit ungenutzt und nicht exportiert“ markiert.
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

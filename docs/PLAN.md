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

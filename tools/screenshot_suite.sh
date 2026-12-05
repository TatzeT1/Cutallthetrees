#!/usr/bin/env bash
# KAHLSCHLAG – UI-Screenshot-Suite (Plan 4.2 Schritt 7, M2 Schritt 6).
# Wird von scripts/verify.sh in Schritt 7 per `source` eingebunden (nutzt GODOT, SHOT_DIR,
# LOG_DIR, run_step, record, SHOT_SIZES/SHOT_LOCALES und shot_wanted von dort). Im vollen Lauf
# (VERIFY_FULL=1) wird jeder Zustand in DE/EN bei 1280x720 und 1920x1080 aufgenommen, im
# Schnellmodus nur DE 1280x720; SHOTS="muster,…" filtert nach Namen: build/screenshots/<name>_<sprache>_<breite>x<hoehe>.png
#
# Einzeln aufrufbar: bash tools/screenshot_suite.sh   (setzt dann eigene Standardwerte)
# Die Ego-Sicht Stufe 1 (neues Spiel) nimmt verify.sh bereits als main_* auf.

if [[ -z "${SHOT_DIR:-}" ]]; then
  # Eigenständiger Aufruf: minimale Umgebung wie in verify.sh.
  set -uo pipefail
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  cd "$ROOT"
  GODOT="${GODOT:-godot}"
  STEP_TIMEOUT="${STEP_TIMEOUT:-900}"
  SHOTS="${SHOTS:-}"
  shot_wanted() { [[ -z "$SHOTS" ]] && return 0; local p; IFS=',' read -ra _p <<<"$SHOTS"; for p in "${_p[@]}"; do [[ "$1" == $p ]] && return 0; done; return 1; }
  SHOT_DIR="build/screenshots"
  LOG_DIR="build/logs"
  mkdir -p "$SHOT_DIR" "$LOG_DIR"
  run_step() { # name logfile -- command...
    local name="$1" log="$2"; shift 3
    timeout --kill-after=10 "$STEP_TIMEOUT" "$@" >"$log" 2>&1
    local code=$?
    if [[ $code -ne 0 ]] || grep -qE 'SCRIPT ERROR|^ERROR:' "$log"; then
      echo "[FAIL] $name (exit $code)"; grep -E 'SCRIPT ERROR|^ERROR:' "$log" | head -20; return 1
    fi
    echo "[OK]   $name"
  }
fi
# Größen, Sprachen und Namensfilter aus verify.sh (Schnellmodus: nur DE 1280x720; SHOTS=Muster).
SHOT_SIZES="${SHOT_SIZES:-1280x720,1920x1080}"
SHOT_LOCALES="${SHOT_LOCALES:-de,en}"
# M5.5-Fix-Runde (Zeitbudget ~25 min für den vollen Lauf): Alle Zustände entstehen in DE
# 1280x720. Nur die textlastigen UI-Zustände (SHOT_EXTRA) kommen im vollen Lauf zusätzlich in DE
# 1920x1080 und EN 1280x720 dazu (in der kleinsten Größe laufen Texte zuerst über).
SHOT_SKIP="${SHOT_SKIP:-de:1280x720,en:1920x1080}"
SHOT_EXTRA=(hud_zu_fuss baum_tooltip kennzahlen einstellungen quartalsbericht endstatistik
  endlos_hud endlos_upgrades endlos_knapp
  hauptmenue hauptmenue_neu hauptmenue_laden hauptmenue_einstellungen esc_menue
  ticker_spaet baum_weiche_vor erfolg_toast offline_dialog interaktion_haendler
  shop_werkzeuge shop_ausruestung shop_fahrzeuge shop_verbrauch)
# Playtest-Runde 2 (A4, der User spielt auf Englisch): Diese Zustände kommen zusätzlich in EN
# 1920x1080 dazu – HUD, Ticker, Skill-Baum-Tooltip, Kennzahlen, Titelmenü, Händler-Hinweis.
SHOT_EXTRA_EN_HD=(hud_zu_fuss ticker_spaet baum_tooltip kennzahlen hauptmenue interaktion_haendler
  shop_werkzeuge shop_fahrzeuge)
# Einzelne Sprache/Größe (z. B. SHOT_LOCALES=en) gilt für alle Zustände; bei Listen (Voll-Lauf)
# bleibt es DE 1280x720, den Rest rendert der Extra-Block unten (vorher entstanden bei
# SHOT_LOCALES=en nur DE-Dateien, R5).
MAIN_LOCALES=de; [[ "$SHOT_LOCALES" != *,* ]] && MAIN_LOCALES="$SHOT_LOCALES"
MAIN_SIZES=1280x720; [[ "$SHOT_SIZES" != *,* ]] && MAIN_SIZES="$SHOT_SIZES"
if ! declare -F shot_wanted >/dev/null; then
  shot_wanted() { return 0; }
fi

# Name | Argumente für tools/screenshot.gd
SUITE_STATES=(
  "ego_front_6000|--felled=6000 --bought=p1:20,p2:6 --pose=front"
  # M5.5 Teil 5 (Cartoon-HUD und Wachstumsstrategie): HUD zu Fuß (mit Bericht-Toast und Ticker-
  # Blase), im Hubschrauber und im Lasten-Hubschrauber; der Baum bei P1, P5 und P10, eine Weiche vor und nach
  # der Wahl, die Tooltip-Karte der Empfehlung, das Klemmbrett „Kennzahlen“ (O).
  "hud_zu_fuss|--checkpoint=p3 --pose=front --toast=report --ticker=TICKER_FIELD_OFFICE_MOVED"
  "hud_hubschrauber|--felled=7e6 --bought=p1:80,p2:50,p3:25,p4:12,p5:6 --vehicle=helicopter --pose=0,0,800,20,-24"
  "hud_skycrane|--felled=1.5e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40,p7:30,p8:15,p9:4 --vehicle=skycrane --pose=0,0,1500,20,-30"
  # Der Baum deckt das ganze Bild ab: Blick auf den Boden spart das teure Waldbild.
  "baum_p1|--capital=40 --tree=open --pose=0,0,1.7,0,-60"
  "baum_p5|--checkpoint=p5 --tree=open --pose=0,0,1.7,0,-60"
  "baum_p10|--checkpoint=p10 --tree=open --pose=0,0,1.7,0,-60"
  "baum_weiche_vor|--bought=p1:25,p2:6 --capital=9000 --tool=2 --tree=hover:c1_subcontractor --pose=0,0,1.7,0,-60"
  "baum_weiche_nach|--bought=p1:25,p2:6 --capital=30000 --tool=2 --upgrade=c1_certified --tree=hover:c1_subcontractor --pose=0,0,1.7,0,-60"
  "baum_tooltip|--checkpoint=p3 --tree=hover:recommended --pose=0,0,1.7,0,-60"
  "kennzahlen|--checkpoint=p3 --overview --pose=0,0,1.7,0,-60"
  "umweltpruefer|--event=inspector --bought=p1:3"
  "widerstand|--event=court_stop --bought=p1:25,p2:12,p3:5 --capital=2000 --pose=30,6,1.7,90,2"
  "offline_dialog|--offline=9000 --bought=p1:25,p2:12,p3:5"
  "erfolg_toast|--toast=saarland --ticker=LM_SAARLAND_TICKER,TICKER_SPECIES_100 --bought=p1:80,p2:60,p3:40,p4:25,p5:12,p6:3 --felled=1.9e8 --capital=2e9 --refinement=4"
  "quartalsbericht|--report=6 --bought=p1:70,p2:50,p3:30,p4:15,p5:2 --felled=2.2e7 --capital=8e7 --refinement=3"
  "debug_menu|--debug-menu --bought=p1:25,p2:12,p3:5,p4:1 --capital=150000"
  "widerstand_recherche|--event=press_research --ticker=TICKER_RES_PRESS_START --bought=p1:60,p2:40,p3:20,p4:5 --felled=9e5 --capital=5000 --refinement=2"
  "widerstand_klimagipfel|--event=climate_summit --ticker=TICKER_RES_SUMMIT_START --bought=p1:100,p2:90,p3:80,p4:70,p5:60,p6:50,p7:35,p8:12 --felled=1.5e9 --capital=4e11 --refinement=7 --upgrades-below=2e12"
  "ticker_spaet|--bought=p1:100,p2:90,p3:80,p4:75,p5:65,p6:55,p7:40,p8:22,p9:6 --felled=9e9 --capital=6e13 --refinement=8 --upgrades-below=1e13"
  "kettenzug_steuerung|--checkpoint=p10 --finale-heat=0.86 --ticker=TICKER_FINALE_START"
  "kettenriss|--checkpoint=p10 --finale-shutdown=18 --ticker=TICKER_FINALE_SHUTDOWN"
  "erfolg_kaskade_finale|--checkpoint=p10 --felled=1.7e11 --finale-heat=0.6 --toast=uk,germany,france,texas,india --ticker=LM_INDIA_TICKER"
  "endsequenz|--checkpoint=p10 --finish --end=silence"
  "endstatistik|--checkpoint=p10 --finish --end=report"
  # Endlos nach dem Abspann: HUD mit Zähler über dem Ziel und Titel, Endlos-Bilanz (Upgrade
  # kaufbar bzw. Kapital knapp, Rekorde, Erfolge).
  "endlos_hud|--checkpoint=p10 --endless=hud --pose=front"
  "endlos_upgrades|--checkpoint=p10 --endless=panel --pose=0,0,1.7,0,-60"
  "endlos_knapp|--checkpoint=p10 --endless=panel_poor --pose=0,0,1.7,0,-60"
  # M6 Teil 4 (große Karte M und Minimap, tools/screenshot_map.gd): ganzes Konzessionsgebiet,
  # nah am Basislager mit Markierungen, HUD mit Minimap im Werksgelände.
  "karte_gross|--felled=6e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-140,40,1.7,60,0 --map=big"
  "karte_markierung|--felled=6e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-140,40,1.7,60,0 --map=markers"
  # M6 Teil 3 (Personal, tools/screenshot_map.gd): Liste, Einsätze, Karte mit Gebieten.
  "personal_liste|--felled=6e5 --bought=p1:40,p2:20,p3:6 --pose=-140,40,1.7,60,0 --map=staff"
  "personal_einsaetze|--felled=6e5 --bought=p1:40,p2:20,p3:6 --pose=-140,40,1.7,60,0 --map=staffdeploy"
  "personal_karte_zone|--felled=6e5 --bought=p1:40,p2:20,p3:6 --pose=-140,40,1.7,60,0 --map=staffzone"
  "minimap|--felled=6e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=70,34,1.7,-60,0 --map=mini"
  # Menüs decken das Bild fast ganz ab: Blick auf den Boden spart das teure Waldbild (M5.5 Teil 2).
  "einstellungen|--menu=settings --bought=p1:3 --pose=0,0,1.7,0,-60"
  # M5.6b Hauptmenü (Wurzel-Szene app.tscn, Titelbild, Beispiel-Spielstände): Start, Neues Spiel
  # mit Warnung vor dem Überschreiben, Spiel laden, Einstellungen; im Spiel das Esc-Menü.
  "hauptmenue|--scene=res://scenes/app.tscn --menu=title"
  "hauptmenue_neu|--scene=res://scenes/app.tscn --menu=title_new"
  "hauptmenue_laden|--scene=res://scenes/app.tscn --menu=title_load"
  "hauptmenue_einstellungen|--scene=res://scenes/app.tscn --menu=title_settings"
  "esc_menue|--menu=pause --bought=p1:3 --pose=30,6,1.7,90,2"
  "lizenzen_grafik_ton|--menu=licenses:0 --bought=p1:3 --pose=0,0,1.7,0,-60"
  "lizenzen_musik|--menu=licenses:1 --bought=p1:3 --pose=0,0,1.7,0,-60"
)

# M5.5 Teil 1 (freie Welt): Posen-Serie statt der früheren Standort-Serie, nur DE 1280x720,
# damit verify.sh im Zeitbudget bleibt. --pose=<x>,<z>,<Augenhöhe>,<Gier>,<Nick> bzw.
# front[,...] (vor der Rodungsfront) / far (1.000 km draußen). Höhen über 1,7 m = Debug-Freiflug
# mit dem Fortschritt der passenden Maßstabsstufe:
#   build/screenshots/frei_<name>_de_1280x720.png
# Name | Argumente
SUITE_POSES=(
  "frei_im_wald|--pose=30,6,1.7,90,2 --bought=p1:3"
  # M5.5 Teil 6: derselbe Blick mit Grafik „Niedrig“ (240 m, keine Schatten, kein Gras).
  "frei_grafik_niedrig|--pose=30,6,1.7,90,2 --bought=p1:3 --quality=low"
  # M5.5-Fix-Runde (Konzept 0c.10): zu Fuß direkt an der Rodungsfront, keine Fern-Kachel im Bild.
  "frei_front_nah|--felled=6e5 --bought=p1:40,p2:20,p3:6 --pose=front"
  "frei_front_p3|--checkpoint=p3 --pose=front --crew=8 --watch=site,30,8,1"
  "frei_front_p5|--checkpoint=p5 --pose=front --crew=8 --watch=site,40,14,1"
  # Kompakte Welt (M5.5b Teil 3): am Rand des Konzessionsgebiets vor dem Bergkranz.
  "frei_konzessionsrand|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=-600,-500,6,45,3"
  "frei_hoehe_60m|--felled=5e4 --bought=p1:40,p2:20,p3:6 --pose=0,0,60,20,-17.5"
  # Weltgrenze (User-Entscheidung 2026-12-05): Zaun mit Flatterband und Schildern aus Spielerhöhe
  # (53 m und 13 m davor, Blick nach Osten, Grenze dort bei x = 1.408 m), aus 100 m und 450 m Luft,
  # und der ganze Ring von oben mit Minimap-Karte.
  "grenze_zaun_boden|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=1355,0,1.7,-90,2"
  "grenze_zaun_nah|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=1394,0,1.7,-90,3"
  "grenze_luft_100m|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=1250,0,100,-90,-15"
  "grenze_luft_450m|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=900,0,450,-90,-25"
  "grenze_karte|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=1355,0,1.7,-90,2 --map=big"
  # Grafik-Runde 2026-12-05 (Boden, Gras, Vegetation; gfx_quality): Waldboden und Gras nah, derselbe
  # Boden bei fast ausgetrockneter Welt (WorldMood), Dschungel mit Wind, Rodungsrand im Detail.
  "grafik_boden_wald|--felled=0 --bought=p1:3 --pose=30,6,1.7,90,-38"
  "grafik_gras_nah|--felled=0 --bought=p1:3 --pose=24,-4,1.0,100,-4"
  "grafik_trocken_boden|--felled=1e10 --bought=p1:3 --pose=0,3,1.7,20,-40"
  "grafik_trocken_front|--felled=1e10 --bought=p1:3 --pose=front"
  "grafik_rodungsrand|--felled=6000 --bought=p1:20,p2:6 --pose=0,3,1.7,200,-25"
  "grafik_dschungel_wind|--felled=0 --bought=p1:3 --pose=-377.9,-241.2,2.0,24.2,4"
  # M5.13 Punkt 4 (Tag/Nacht, Regen, Gewitter, Morgennebel; --sky=<zeit>[,<wetter>]): derselbe
  # Waldblick zu Mittag, Abend, nachts und im Morgennebel, das Werk nachts mit Lichtern, die
  # Rodungsfront im Regen, ein Gewitter über der Siedlung (Blitz im Bild).
  "tag_mittag|--pose=30,6,1.7,90,2 --bought=p1:3 --sky=mittag"
  "tag_abend|--pose=30,6,1.7,90,2 --bought=p1:3 --sky=abend"
  "nacht_wald|--pose=30,6,1.7,90,2 --bought=p1:3 --sky=nacht"
  "regen_front|--felled=6e5 --bought=p1:40,p2:20,p3:6 --pose=front --sky=mittag,regen"
  "gewitter|--felled=3e5 --bought=p1:3 --pose=0,60,3,180,8 --sky=nacht,gewitter"
  "morgennebel|--pose=30,6,1.7,90,2 --bought=p1:3 --sky=morgen,nebel"
  "nacht_pickup|--felled=3e5 --bought=p1:40,p2:20,p3:6 --vehicle=pickup:speed=9:pitch=-13 --pose=6,48,1.7,25,-3 --sky=nacht"
  # M5.5b (eigene Bäume, Konzept 0b.8): derselbe Wald über 20 m / 60 m / 150 m / 400 m – Nah-,
  # Mittel- und Fern-Modell und die Fern-Kacheln dürfen keinen Stilbruch zeigen.
  "baeume_20m|--felled=500 --bought=p1:3 --pose=20,0,1.7,90,2"
  "baeume_60m|--felled=3000 --bought=p1:3 --pose=40,0,1.7,90,4"
  "baeume_150m|--felled=6000 --bought=p1:3 --pose=0,0,8,90,0"
  "baeume_400m|--felled=3.5e4 --bought=p1:3 --pose=0,0,20,90,-2"
  # M5.5 Teil 3 (Fuhrpark): je Fahrzeug aus dem Cockpit, Flugzeuge auf Gipfelhöhe bei passendem
  # Fortschritt (die Rodungsfläche ist im Bild); dazu Basislager mit Fuhrpark, Fahrzeug-Rad,
  # Dienstreise. Ersetzt die Freiflug-Höhen 300 m bis 400 km. Hubschrauber und Lasten-Hubschrauber stehen
  # seit Teil 5 als hud_hubschrauber/hud_skycrane bei den UI-Zuständen (DE/EN, zwei Größen).
  "fahrzeug_pickup|--felled=2e5 --bought=p1:40,p2:20,p3:5 --vehicle=pickup --pose=780,40,1.7,-95,-3"
  "fahrzeug_bulldozer|--felled=6e5 --bought=p1:60,p2:30,p3:15 --vehicle=bulldozer --pose=front"
  "fahrzeug_harvester|--felled=2e6 --bought=p1:60,p2:30,p3:15,p4:6 --vehicle=harvester --pose=front"
  "fahrzeug_kleinflugzeug|--felled=8e7 --bought=p1:100,p2:70,p3:40,p4:25,p5:12,p6:6 --vehicle=small_plane --pose=0,0,5000,20,-24"
  "fahrzeug_frachtjet|--felled=1e9 --bought=p1:100,p2:80,p3:60,p4:40,p5:25,p6:12,p7:8 --vehicle=cargo_jet --pose=0,0,20000,20,-27"
  "fahrzeug_wasserflugzeug|--felled=1.2e10 --bought=p1:100,p2:90,p3:70,p4:55,p5:40,p6:25,p7:20,p8:6 --vehicle=seaplane --pose=0,0,1500,20,-24"
  "fahrzeug_skycrane|--felled=1.5e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40,p7:30,p8:15,p9:4 --vehicle=skycrane --pose=0,0,300,20,-24"
  # Playtest-Runde 2, Paket A: jedes Fahrzeug in der Verfolgerkamera (Hero-Modell, Spielfigur am
  # Fahrersitz, Zielmarke des Werkzeugs), dazu der Pick-up von der Seite und das optionale Cockpit.
  "verfolger_pickup|--felled=3e5 --bought=p1:40,p2:20,p3:6 --vehicle=pickup:speed=9:steer=0.6:pitch=-13 --pose=6,48,1.7,25,-3"
  "verfolger_pickup_seite|--felled=3e5 --bought=p1:40,p2:20,p3:6 --vehicle=pickup:steer=-0.8:orbit=115:zoom=0.7:pitch=-10 --pose=6,48,1.7,25,-3"
  "verfolger_pickup_cockpit|--felled=3e5 --bought=p1:40,p2:20,p3:6 --vehicle=pickup:cockpit --pose=6,48,1.7,25,-3"
  "verfolger_bulldozer|--felled=6e5 --bought=p1:60,p2:30,p3:15 --vehicle=bulldozer:tool:speed=3:pitch=-16 --pose=front"
  "verfolger_harvester|--felled=2e6 --bought=p1:60,p2:30,p3:15,p4:6 --vehicle=harvester:tool:pitch=-15 --pose=front"
  "verfolger_hubschrauber|--felled=7e6 --bought=p1:80,p2:50,p3:25,p4:12,p5:6 --vehicle=helicopter:tool:speed=20:pitch=-22 --pose=0,0,40,20,-20"
  "verfolger_kleinflugzeug|--felled=8e7 --bought=p1:100,p2:70,p3:40,p4:25,p5:12,p6:6 --vehicle=small_plane:tool:turn=0.35:pitch=-18 --pose=0,0,600,20,-18"
  "verfolger_frachtjet|--felled=1e9 --bought=p1:100,p2:80,p3:60,p4:40,p5:25,p6:12,p7:8 --vehicle=cargo_jet:tool:turn=-0.2:pitch=-18 --pose=0,0,2500,20,-18"
  "verfolger_wasserflugzeug|--felled=1.2e10 --bought=p1:100,p2:90,p3:70,p4:55,p5:40,p6:25,p7:20,p8:6 --vehicle=seaplane:tool:turn=0.25:pitch=-18 --pose=0,0,500,20,-18"
  "verfolger_skycrane|--felled=1.5e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40,p7:30,p8:15,p9:4 --vehicle=skycrane:tool:hook:pitch=-22 --pose=0,0,60,20,-22"
  # M5.5b: eigene Fahrzeug- und Gebäudemodelle von außen (Parkplatz, Flugfeld, Landeplatz).
  "fuhrpark_parkplatz|--felled=3e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-10,34,3.5,42,-8"
  "fuhrpark_flugfeld|--felled=2e6 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-130,238,9,70,-8"
  "fuhrpark_heli|--felled=3e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-60,30,4,30,-6"
  "basislager_fuhrpark|--felled=3e5 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=5,55,14,25,-24"
  # Fabrik-Umbau Paket C: Fahrzeug nach dem Kauf selbst abstellen (Ghost grün/rot, tools/screenshot_place.gd)
  # und die Knoten-Karte eines Produzenten mit Plätzen und Entlassen.
  "fahrzeug_platzieren|--felled=3e5 --bought=p1:3 --hand=platz:pickup"
  "fahrzeug_platzieren_rot|--felled=3e5 --bought=p1:3 --hand=platz:pickup:bad"
  "baum_produzent_plaetze|--bought=p1:20 --capital=40 --tree=hover:p1 --pose=0,0,1.7,0,-60"
  "fahrzeug_rad|--felled=3e5 --bought=p1:40,p2:20,p3:6 --fleet=all --menu=wheel --pose=0,0,1.7,0,-60"
  "dienstreise|--felled=2e6 --bought=p1:60,p2:30,p3:15,p4:6 --menu=travel --pose=0,0,1.7,0,-60"
  # M5.5 Teil 4 (Belegschaft): Pflicht-Bilder aus Konzept 5.4b – Tagelöhner mitten im Axthieb,
  # Baum im Fall neben der Crew, Kettensägen-Trupp, Harvester greift; dazu die Front bei P9
  # (Flammensaum, verkohlende Welle), die Tiere der Stufen P1–P4 bei der Arbeit, die Kettenrodung
  # (P10) und der Kettenzug im Finale sowie die Blockade (Crews stehen herum). --crew lässt die
  # Crews arbeiten, --watch stellt die Kamera.
  "crew_tageloehner|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,4,1.7,1"
  "crew_baumfall|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,9,1.7,-1 --crew-fall=0.7"
  # Fix Fällen: Vorwarn-Wackeln (Ausschlag am stärksten) und mittlerer Fall neben dem Fäller; die
  # Warteschlange zeigt stehende, wartende Bäume und die Crew bei der Arbeit am Stamm.
  "faellen_vorwarnung|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,13,3.0,-1 --crew-fall=0.63"
  "faellen_kippt|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,13,3.0,-1 --crew-fall=1.5"
  "faellen_warteschlange|--felled=3000 --bought=p5:12 --pose=front --crew=90 --watch=laborer,7,2.0,1"
  "crew_kettensaege|--felled=20000 --bought=p5:20,p6:8 --pose=front --crew=9 --watch=sawyer,4,1.6,1"
  "crew_harvester|--felled=1.5e5 --bought=p5:60,p6:30,p7:15,p8:6 --pose=front --crew=12 --watch=harvester,22,7,1"
  "crew_front_p9|--felled=1.5e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40,p7:30,p8:15,p9:4 --pose=front --crew=6 --watch=site,45,22,1"
  # Neue Leiter (2026-12-02): je Tier eine Szene bei der Arbeit, die Kettenrodung von oben und nah, der
  # Kettenzug im Finale.
  "tier_termiten|--felled=2000 --bought=p1:12 --pose=front --crew=18 --watch=termite,1.6,0.9,1,0.15"
  "tier_specht|--felled=3000 --bought=p1:12,p2:12 --pose=front --crew=14 --watch=woodpecker,2.6,1.2,1,0.9"
  "tier_eichhoernchen|--felled=9000 --bought=p1:12,p2:12,p3:12 --pose=front --crew=9.3 --watch=squirrel,2.6,1.0,1,0.3"
  "tier_biber|--felled=2e5 --bought=p1:12,p2:12,p3:12,p4:12 --pose=front --crew=14 --watch=beaver,3.4,1.2,1,0.5"
  "kettenrodung_nah|--felled=1e10 --bought=p5:20,p7:3,p10:1 --pose=front --crew=12 --watch=chain,21,3,1,1.2"
  "kettenrodung_oben|--felled=1e10 --bought=p5:20,p7:8,p10:2 --pose=front --crew=12 --watch=chain,34,48,1,0"
  "kettenzug_finale|--felled=1e10 --bought=p1:60,p2:50,p3:40,p4:30,p5:30,p6:25,p7:20,p8:10,p9:4,p10:1 --pose=front --crew=4 --watch=site,60,45,1"
  # Regression Kettenzug-Finale: Paare stehen fest in der Welt (zweite Aufnahme 40 m entlang der Front verschoben, Paare wandern im Bild um 40 m).
  "kettenzug_fest_a|--felled=1e10 --bought=p1:60,p2:50,p3:40,p4:30,p5:30,p6:25,p7:20,p8:10,p9:4,p10:1 --pose=front,35,0,-22"
  "kettenzug_fest_b|--felled=1e10 --bought=p1:60,p2:50,p3:40,p4:30,p5:30,p6:25,p7:20,p8:10,p9:4,p10:1 --pose=front:40,35,0,-22"
  # Playtest-Runde 2 (A2): Maschinen am Baum aus Bodennähe, aus 60 m und aus 300 m (Fernstufe statt
  # Verschwinden), Tagelöhner am Hang (Füße auf dem Boden), Bulldozer am Baum.
  "crew_bulldozer|--felled=1.5e5 --bought=p5:60,p6:30,p7:15,p8:6 --pose=front --crew=12 --watch=bulldozer,14,2.2,1"
  "crew_harvester_60m|--felled=1.5e5 --bought=p5:60,p6:30,p7:15,p8:6 --pose=front --crew=12 --watch=harvester,45,60,1"
  "crew_luft_300m|--felled=1.5e5 --bought=p5:60,p6:30,p7:15,p8:6 --pose=front --crew=12 --watch=harvester,160,300,1"
  # Paket Q (N10): Nahaufnahme einer Figur bei der Arbeit, Blick auf die Füße (stehen auf dem Boden).
  "crew_figur_fuesse|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,2.6,1.7,1,0.3"
  "crew_hang|--felled=5e5 --bought=p5:40 --pose=-631,642,1.7,136,-7 --crew=10 --watch=laborer,10,2.4,-1"
  "crew_widerstand|--event=blockade --felled=2e6 --bought=p5:60,p6:30,p7:15,p8:6 --capital=5000 --pose=front --crew=6 --watch=site,30,10,1"
  # Paket K3 (Erste Kette, Leben): Figuren fällen die fälligen Bäume im Sichtkreis selbst (Warteliste,
  # Bündelfaktor); das laufende Sägewerk zeigt Blatt, Sägemehl und grüne Lampe, das stehende nichts.
  "crew_kopplung_p1|--felled=3000 --bought=p1:12 --pose=front --crew=18 --watch=termite,3,1.2,1,0.15"
  # Figuren Gruppe B (Referenzblaetter 2026-12-04): je Tierart eine Nahaufnahme an der Fällfront
  "crew_tier_specht|--felled=3000 --bought=p2:8 --pose=front --crew=18 --watch=woodpecker,2.2,1.3,1,0.6"
  "crew_tier_eichhoernchen|--felled=3000 --bought=p3:8 --pose=front --crew=18 --watch=squirrel,2.4,1.2,1,0.4"
  "crew_tier_biber|--felled=3000 --bought=p4:8 --pose=front --crew=18 --watch=beaver,3.2,1.3,1,0.5"
  "crew_kopplung_p5|--felled=3000 --bought=p5:12 --pose=front --crew=9.3 --watch=laborer,6,2.2,1,0.3"
  "werk_saege_laeuft|--felled=3e5 --hand=anim:laeuft"
  "werk_saege_steht|--felled=3e5 --hand=anim:steht"
  # M5.13: Orte der Blender-Karte (assets/terrain/map1/manifest.json: Lagune, Tepui-Fälle, Schlucht,
  # Felsnadeln, Lookout-Hügel); Yaw 0 = Norden, positiv = nach links.
  # M5.5 Teil 2 (Gelände), seit M5.5b Teil 3 kompakte Welt (Seed 20261128, Orte aus
  # tools/terrain_stats.gd): Hügel, zu Fuß am Hang, See mit Ufer, glatter Fluss von oben (0c.7),
  # Fluss durch Rodung und Wald, Tafelberg, Bergkranz mit Schneegipfeln aus dem Heli, Boden zu Fuß.
  "gelaende_huegel|--felled=5e5 --bought=p1:3 --pose=-195,520,40,180,-8"
  "gelaende_hang_zu_fuss|--felled=5e5 --bought=p1:3 --pose=-190,560,1.7,180,-7"
  "gelaende_see|--bought=p1:20,p2:6 --pose=193,-450,150,0,-45"
  "gelaende_fluss_120m|--bought=p1:3 --pose=0,100,120,0,-40"
  "gelaende_fluss_rodung|--felled=2e6 --bought=p1:3 --pose=0,300,600,0,-30"
  # Paket Q (H5): vom Fuß eines Wasserfalls (Waterfalls, dritter Fall) zur Wand hinauf, damit
  # Fall, Becken und Gischt im Bild sind (vorher lag kein Wasserfall im Bild).
  "gelaende_tafelberg_wasserfall|--bought=p1:3 --pose=600,110,30,-135,22"
  "gelaende_tafelberg_wand|--bought=p1:3 --pose=640,140,100,-150,10"
  "gelaende_gebirge_heli|--felled=6e5 --bought=p1:3 --pose=0,-300,600,0,-12"
  # M5.5b Teil 3 (kompakte Welt, FREIE_WELT 0d): Überblick aus dem Hubschrauber, Fluss zu Fuß,
  # Werkssiedlung, Baumklassen (gefällter Urwaldriese mit Festmetern), nachwachsende Fläche zu
  # Fuß und von oben, zweite Rotation im Nachwuchs.
  "kompakt_heli_ueberblick|--felled=3e5 --bought=p1:40,p2:20,p3:6,p4:2 --vehicle=helicopter --pose=0,700,500,0,-28"
  "kompakt_fluss|--felled=3e5 --bought=p1:3 --pose=100,-30,4,0,-5"
  "kompakt_siedlung|--bought=p1:3 --pose=0,120,60,180,-25"
  "kompakt_siedlung_strasse|--bought=p1:3 --pose=-70,206,1.7,-90,0"
  "kompakt_baumklassen|--felled=3000 --bought=p1:3 --pose=0,0,9,0,-6"
  "kompakt_nachwuchs|--felled=1e6 --bought=p1:40,p2:20,p3:6 --pose=0,-300,1.7,0,2"
  "kompakt_nachwuchs_oben|--felled=1e6 --bought=p1:40,p2:20,p3:6 --pose=0,-150,60,0,-25"
  "kompakt_rotation2|--felled=2e7 --bought=p1:60,p2:40,p3:20,p4:8,p5:2 --pose=0,900,700,0,-30"
  "gelaende_boden_nah|--felled=6000 --bought=p1:20,p2:6 --pose=0,3,1.7,20,-40"
  # Playtest-Runde 2, Paket W2 (Dschungel-Gelände): Nebenfluss mit Wasserfall-Set in der
  # Schlucht zu Fuß, die Schlucht mit ihren Stufen aus dem Hubschrauber, Hügelketten, Riesenbäume
  # über dem Kronendach, Karstnadel auf gerodeter Fläche.
  # M5.13, dritter Schritt (Bildprüfung des Koordinators): Straßen der Karte aus der Höhe, die
  # Piste auf dem ebenen Streifen westlich der Siedlung, die beiden Bäche der Karte aus 80 m.
  "strassen_ueberblick|--felled=2e6 --bought=p1:3 --pose=0,40,560,180,-42"
  "flugfeld_ansicht|--felled=2e6 --bought=p1:40,p2:20,p3:6 --fleet=all --pose=-95,260,40,40,-22"
  "schlucht_nebenfluss_80m|--felled=3e5 --bought=p1:3 --pose=-230,-440,80,0,-35"
  "schlucht_tepui_bach_80m|--felled=3e5 --bought=p1:3 --pose=556,100,55,0,-50"
  "gelaende_nebenfluss_fall|--felled=3e5 --bought=p1:3 --pose=-195,-640,45,25,-22"
  "gelaende_schlucht_heli|--felled=3e5 --bought=p1:3 --pose=-230,-500,100,0,-25"
  "gelaende_huegelketten|--felled=1e6 --bought=p1:3 --pose=-150,250,160,120,-12"
  "gelaende_riesenbaum|--felled=6000 --bought=p1:3 --pose=-557,-760,70,0,-6"
  "gelaende_karstnadel|--felled=1e6 --bought=p1:3 --pose=-500,-560,30,27,8"
  # M5.13 (Felsbögen, Baumstamm-Brücke, Mangrove, Faultier; NatureSpots): Orte aus tools/nature_probe.gd.
  "natur_felsbogen|--felled=0 --bought=p1:3 --pose=-417.4,368.2,1.7,-104.4,8"
  "natur_baumbruecke|--felled=0 --bought=p1:3 --pose=573.9,18.1,2,-32,-8"
  "natur_mangrove|--felled=0 --bought=p1:3 --pose=52.8,-525.5,2.5,0,-5"
  "natur_faultier|--felled=0 --bought=p1:3 --pose=-377.9,-241.2,6.3,24.2,6"
  # Playtest-Runde 2, Paket W3 (Fernwelt): Blick über den Bergkranz aus 60 m und 856 m, der große
  # Fluss im Durchbruch nach außen, Bergland mit Flüssen aus dem Kleinflugzeug (1,5 und 5 km), der
  # Horizont aus 30 km und der Erdrand aus dem Orbit (dunkler Himmel, runde Erde).
  "fernwelt_60m|--felled=5e4 --bought=p1:40,p2:20,p3:6 --pose=0,0,60,200,-3"
  "fernwelt_856m|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=-900,-900,856,225,-6"
  "fernwelt_856m_gebirge|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=0,0,856,20,-8"
  "fernwelt_fluss_durchbruch|--felled=3e5 --bought=p1:40,p2:20,p3:6 --pose=-2600,-1400,500,240,-12"
  "fernwelt_flugzeug|--felled=8e7 --bought=p1:100,p2:70,p3:40,p4:25,p5:12,p6:6 --vehicle=small_plane --pose=0,0,1500,200,-14"
  "fernwelt_flugzeug_horizont|--felled=8e7 --bought=p1:100,p2:70,p3:40,p4:25,p5:12,p6:6 --vehicle=small_plane --pose=0,0,5000,20,-5"
  "fernwelt_30km|--felled=1e9 --bought=p1:100,p2:80,p3:60,p4:40,p5:25,p6:12,p7:8 --pose=0,0,30000,20,-8"
)

# Weitere Ego-Zustände: M3 Teil C: Fall-Animation mit fliehendem Tier, Werkzeug-Schwung und
# Motorsäge (seit M5.5 hingehen und in Reichweite fällen). Name | Argumente (Standard DE).
# Grafik-Runde 2026-12-05 (Wasser, Licht, Weltstimmung): Zustände für den Vorher/Nachher-Vergleich.
SUITE_GRAFIK=(
  "grafik_see_trocken|--felled=3e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40 --pose=193,-450,150,0,-45"
  "grafik_fluss_trocken|--felled=3e11 --bought=p1:100,p2:90,p3:80,p4:70,p5:55,p6:40 --pose=0,100,120,0,-40"
  "grafik_see_abend|--bought=p1:20,p2:6 --pose=193,-450,40,0,-12 --sky=abend"
  "grafik_see_nah|--bought=p1:20,p2:6 --pose=100,-30,1.8,-35,-6"
  "grafik_see_mittel|--bought=p1:20,p2:6 --pose=193,-450,150,0,-45 --quality=medium"
  "grafik_see_niedrig|--bought=p1:20,p2:6 --pose=193,-450,150,0,-45 --quality=low"
  "grafik_wald_nebel|--pose=30,6,1.7,90,2 --bought=p1:3 --sky=morgen,nebel"
)

SUITE_STAGES=(
  "faellen_fall_tier|--felled=0 --locales=$SHOT_LOCALES --fall=0.75"
  # M5.5-Fix-Runde (Konzept 3.2b): Kerbe halb mit Fortschrittsring, Stumpf und Stamm danach.
  "faellen_kerbe|--felled=0 --tool=4 --chop=4 --pose=30,6,1.7,90,0"
  "faellen_stumpf|--felled=0 --fall=6"
  # M5.6b Werkzeug-Leiter: jedes Werkzeug in der Hand (Index wie balance.json), dazu Schlag-
  # Momente der Schere (Klinge offen), des Brotmessers, des Beils, der Spaltaxt und der Axt.
  "werkzeug_zahnstocher|--felled=0 --tool=0 --pose=30,6,1.7,90,0"
  # Paket Q (H4): Ego-Hand – Zahnstocher beim Stochern, Begutachten nach dem Kauf, Spaltaxt im Schlag.
  "werkzeug_zahnstocher_stochern|--felled=0 --tool=0 --swing=0.07 --pose=30,6,1.7,90,0"
  "werkzeug_axt_begutachten|--felled=0 --tool=8 --swing=i0.6 --pose=30,6,1.7,90,0"
  "werkzeug_spaltaxt_schlag|--felled=0 --tool=9 --swing=0.36 --pose=30,6,1.7,90,0"
  "werkzeug_bastelschere|--felled=0 --tool=1 --pose=30,6,1.7,90,0"
  "werkzeug_bastelschere_schnitt|--felled=0 --tool=1 --swing=0.1 --pose=30,6,1.7,90,0"
  "werkzeug_taschenmesser|--felled=0 --tool=2 --pose=30,6,1.7,90,0"
  "werkzeug_brotmesser|--felled=0 --tool=3 --pose=30,6,1.7,90,0"
  "werkzeug_gartenschere|--felled=0 --tool=4 --pose=30,6,1.7,90,0"
  "werkzeug_fuchsschwanz|--felled=0 --tool=5 --pose=30,6,1.7,90,0"
  "werkzeug_beil|--felled=0 --tool=6 --pose=30,6,1.7,90,0"
  "werkzeug_rostige_axt|--felled=0 --tool=7 --pose=30,6,1.7,90,0"
  "werkzeug_axt_schwung|--felled=0 --tool=8 --swing=0.1 --pose=30,6,1.7,90,0"
  "werkzeug_spaltaxt|--felled=0 --tool=9 --pose=30,6,1.7,90,0"
  "werkzeug_spaltaxt_ausholen|--felled=0 --tool=9 --swing=0.2 --pose=30,6,1.7,90,0"
  "werkzeug_kettensaege|--felled=0 --tool=10 --pose=30,6,1.7,90,0"
  "werkzeug_tablet|--felled=1e9 --bought=p1:100,p2:80,p3:60,p4:40,p5:25,p6:12,p7:8 --vehicle=cargo_jet --swing=0.08 --pose=0,0,900,20,-27"
  # Treffer-Effekte (Änderungslog 2026-11-30): Splitter, Staubflocke und Blitz 0,06 s nach dem
  # Treffer, je Werkzeug skaliert (Zahnstocher winzig, Axt kräftig, Kettensäge Sägemehl-Strahl).
  "treffer_zahnstocher|--felled=0 --tool=0 --hit=0.06 --pose=30,6,1.7,90,0"
  "treffer_brotmesser|--felled=0 --tool=3 --hit=0.06 --pose=30,6,1.7,90,0"
  "treffer_axt|--felled=0 --tool=8 --hit=0.06 --pose=30,6,1.7,90,0"
  "treffer_kettensaege|--felled=0 --tool=10 --hit=0.1 --pose=30,6,1.7,90,0"
  # M5.7 Teil 2b (Handholz und Händler): Stamm am Stumpf, volle Trage (Tragegurt), Händler beim
  # Wiegen, Handkarren, Pick-up mit Pritsche; Kollision: zwei Sekunden auf eine Hauswand zu.
  "handholz_stamm_stumpf|--felled=0 --hand=stump --pose=30,6,1.7,90,0"
  "handholz_trage_voll|--felled=0 --hand=carry:6 --pose=0,0,1.7,200,-8"
  "handholz_haendler|--felled=0 --hand=trader:1"
  "handholz_handkarren|--felled=0 --hand=cart:15 --pose=0,0,1.7,200,-32"
  "handholz_pickup|--felled=0 --hand=truck:20"
  "kollision_gebaeude|--bought=p1:3 --hand=wall:Admin"
  # Playtest-Runde 2, Paket W1: begehbare Gebäude (innen, offene Tür) und der Wachturm (Treppe,
  # Blick von der Plattform), dazu das Basislager mit den neuen Gebäuden von außen.
  "gebaeude_innen_verwaltung|--bought=p1:3 --hand=inside:Admin"
  "gebaeude_innen_kantine|--bought=p1:3 --hand=inside:Canteen"
  "gebaeude_innen_haendler|--bought=p1:3 --hand=inside:Trader"
  "gebaeude_innen_tankstelle|--bought=p1:3 --hand=inside:GasStation"
  "gebaeude_innen_haus|--bought=p1:3 --hand=inside:HouseA1"
  "gebaeude_tuer_verwaltung|--bought=p1:3 --hand=door:Admin"
  "turm_treppe|--felled=3e5 --bought=p1:3 --hand=tower:stairs"
  "turm_blick|--felled=3e5 --bought=p1:3 --hand=tower:top"
  "gebaeude_basislager|--felled=3e5 --bought=p1:3 --pose=-2,-60,9,160,-14"
  # Playtest-Runde 2, Paket A, Teil 3: Tasten-Hinweis neben dem Fadenkreuz am Baum, am Stamm, am
  # Händler mit voller Trage, am Pick-up (einsteigen bzw. umladen) und die Übergabe mitten im Flug.
  "interaktion_baum|--felled=0 --hand=look_tree --pose=30,6,1.7,90,0"
  "interaktion_stamm|--felled=0 --hand=look_log --pose=30,6,1.7,90,0"
  "interaktion_haendler|--felled=0 --hand=look_trader:3"
  "interaktion_uebergabe|--felled=0 --hand=handover:3"
  "interaktion_fahrzeug|--felled=0 --hand=look_vehicle"
  "interaktion_umladen|--felled=0 --hand=look_vehicle:3"
  # M5.7 Teil 3 (Werk in der Welt, östlich des Basislagers): Musterwerke P2/P3/P4/P9 aus der
  # Ego-Sicht, Engpass mit gestautem Band (Rampe fehlt), Reststoff-Haufen (Heizwerk fehlt),
  # Kohlekraftwerk mit Rauch, das ganze Werk aus 300 m (Fern-Modelle).
  "werk_p2|--felled=3e5 --bought=p1:3 --werk=p2"
  "werk_p3|--felled=3e5 --bought=p1:3 --werk=p3"
  "werk_p4|--felled=3e6 --bought=p1:3 --werk=p4"
  "werk_p9|--felled=1.2e10 --bought=p1:3 --werk=p9"
  "werk_engpass|--felled=3e5 --bought=p1:3 --werk=jam"
  "werk_reststoff|--felled=3e5 --bought=p1:3 --werk=spill"
  "werk_kraftwerk_rauch|--felled=3e6 --bought=p1:3 --werk=plant"
  "werk_rampen_lkw|--felled=3e6 --bought=p1:3 --werk=docks"
  "werk_300m|--felled=1.2e10 --bought=p1:3 --werk=far"
  # M5.13 Punkt 4: das Werk nachts (Leuchtpunkte, Lichter, Fenster) und im Regen (nasse Bänder).
  "nacht_werk|--felled=1.2e10 --bought=p1:3 --werk=f3saw --sky=nacht"
  "regen_werk|--felled=1.2e10 --bought=p1:3 --werk=f3saw --sky=abend,regen"
  # M6 Teil 2 (Gegenwind, --hand=gegenwind:<art>, ScreenshotGegenwind): Protest vor der Annahme,
  # Baum auf dem Band, Affen am Lager, Waldbrand zwischen Poltern, Stromausfall nach Blitzschlag.
  "gegenwind_protest|--felled=1.2e10 --bought=p1:3 --hand=gegenwind:protest"
  "gegenwind_baum_auf_band|--felled=1.2e10 --bought=p1:3 --hand=gegenwind:baum"
  "gegenwind_affen_lager|--felled=1.2e10 --bought=p1:3 --hand=gegenwind:affen"
  "gegenwind_waldbrand|--felled=3e4 --bought=p1:20,p2:6 --hand=gegenwind:brand"
  "gegenwind_stromausfall|--felled=1.2e10 --bought=p1:3 --hand=gegenwind:strom --sky=nacht,gewitter"
  # M5.9 Teil 2 (Fabrik F3 in der Welt, Demo-Werk aus tools/data/sim_modules.json): Sägestraße mit
  # Brettern und Spänen auf den Bändern, gemischtes Band, Stau vor der vollen Säge, Lieferwagen
  # an der Station, das Werk aus 150 m und 400 m (Nah/Fern je Bauteil).
  "werk_saege_baender|--felled=1.2e10 --bought=p1:3 --werk=f3saw"
  "werk_gemischtes_band|--felled=1.2e10 --bought=p1:3 --werk=f3mixed"
  "werk_stau|--felled=1.2e10 --bought=p1:3 --werk=f3jam"
  "werk_lkw_station|--felled=1.2e10 --bought=p1:3 --werk=f3truck"
  "werk_150m|--felled=1.2e10 --bought=p1:3 --werk=f3150"
  "werk_400m|--felled=1.2e10 --bought=p1:3 --werk=f3400"
  # Neue Modelle (Lager, Verladestation, Hacker, Presse) und die Weltabbildung z = −y (Schrift lesbar).
  "werk_neue_teile|--felled=1.2e10 --bought=p1:3 --werk=f3parts"
  "werk_lagerhalle|--felled=1.2e10 --bought=p1:3 --werk=f3hall"
  "werk_hacker|--felled=1.2e10 --bought=p1:3 --werk=f3chipper"
  "werk_presse|--felled=1.2e10 --bought=p1:3 --werk=f3press"
  # M5.11 Teil 2 (Strom und Holz-Brennstoffe, mit Versorgungskreisen): alle Kraftwerke samt Fake-Solar,
  # Köhlerei mit Brikettpresse und Kohlekraftwerk, Pyrolyse mit Fackel und Gasometer, überlastetes
  # Netz (Drosselung), Großblock mit 400-m-Kreis.
  # M5.11 Teil 1 (Logistik und Verkauf in der Welt): Verladestation mit beladenem Lieferwagen, Lkw auf
  # der Piste zum Händler, Überseekai mit Schiff, Kran und Kisten.
  "logistik_verladestation|--felled=1.2e10 --bought=p1:3 --werk=f3logi_station"
  "logistik_lkw_route|--felled=1.2e10 --bought=p1:3 --werk=f3logi_route"
  "logistik_hafen|--felled=1.2e10 --bought=p1:3 --werk=f3logi_hafen"
  "werk_kraftwerke|--felled=1.2e10 --bought=p1:3 --werk=f3plants"
  "werk_koehlerei|--felled=1.2e10 --bought=p1:3 --werk=f3kiln"
  "werk_pyrolyse|--felled=1.2e10 --bought=p1:3 --werk=f3pyro"
  "werk_drosselung|--felled=1.2e10 --bought=p1:3 --werk=f3throttle"
  "werk_grossblock|--felled=1.2e10 --bought=p1:3 --werk=f3mega"
  # Fabrik-Umbau Paket B (erste Kette ohne Strom-Pflicht): Aufgabenliste mit Pfeil und Hinweis B zu Fuß,
  # im Bau-Modus, die Kette läuft im Handbetrieb, Stämme per E einlegen, Säge ohne Kraftwerk.
  "aufgaben_start|--felled=3e5 --hand=aufgabe:start"
  "aufgaben_ereigniskarte|--felled=3e5 --hand=aufgabe:ereigniskarte"
  "aufgaben_annahme|--felled=3e5 --hand=aufgabe:annahme"
  "aufgaben_laeuft|--felled=3e5 --hand=aufgabe:laeuft"
  "einlegen_annahme|--felled=3e5 --hand=aufgabe:einlegen"
  "werk_handbetrieb|--felled=3e5 --hand=aufgabe:handbetrieb"
  "verkauf_station|--felled=3e5 --hand=aufgabe:verkauf_station"
  "verkauf_modell|--felled=3e5 --hand=aufgabe:verkauf_modell"
  "verkauf_lager_take|--felled=3e5 --hand=aufgabe:verkauf_lager"
  "verkauf_haendler_bretter|--felled=3e5 --hand=aufgabe:verkauf_haendler"
  "aufgaben_verkauf|--felled=3e5 --hand=aufgabe:verkauf_liste"
  "annahme_info|--felled=3e5 --hand=aufgabe:annahme_info"
  "annahme_lieferung|--felled=3e5 --hand=aufgabe:annahme_lieferung"
  "logistik_rueckezug_annahme|--felled=6e5 --bought=p1:20 --hand=aufgabe:rueckezug_annahme"
  "hr_tafel|--felled=6e5 --bought=p1:20 --hand=aufgabe:hr_tafel"
  # M5.10 Teil B4 (Gym und Charakter-Pfad): Halle außen, Tür, innen, Schnitt von oben, jedes der
  # sechs Geräte in Benutzung (Kamera camera_use, Satz-Anzeige, XP-Leisten), ohne Abo, Pfad.
  "gym_aussen|--felled=0 --hand=gym:outside"
  "gym_tuer|--felled=0 --hand=gym:door"
  "gym_innen|--felled=0 --hand=gym:inside"
  "gym_schnitt|--felled=0 --hand=gym:cutaway"
  "gym_hantelbank|--felled=0 --hand=gym:use:bench"
  "gym_kurzhanteln|--felled=0 --hand=gym:use:dumbbells"
  "gym_laufband|--felled=0 --hand=gym:use:treadmill"
  "gym_klimmzug|--felled=0 --hand=gym:use:pullup"
  "gym_boxsack|--felled=0 --hand=gym:use:punching_bag"
  "gym_hackstumpf|--felled=0 --hand=gym:use:chop_stump"
  "gym_ohne_abo|--felled=0 --hand=gym:pass"
  "gym_spiel_hantelbank|--felled=0 --hand=gym:play:bench"
  "gym_spiel_hackstumpf|--felled=0 --hand=gym:play:chop_stump"
  "gym_ergebnis_hantelbank|--felled=0 --hand=gym:result:bench"
  "gym_ergebnis_hackstumpf|--felled=0 --hand=gym:result:chop_stump"
  # Gym-Minigames Teil 2: Laufband (Rhythmus), Klimmzug (Halten), Boxsack (Kombos), Kurzhanteln
  # (Kreisen), je mitten im Spiel und am Rundenende.
  "gym_spiel_laufband|--felled=0 --hand=gym:play:treadmill"
  "gym_spiel_klimmzug|--felled=0 --hand=gym:play:pullup"
  "gym_spiel_boxsack|--felled=0 --hand=gym:play:punching_bag"
  "gym_spiel_kurzhanteln|--felled=0 --hand=gym:play:dumbbells"
  "gym_ergebnis_laufband|--felled=0 --hand=gym:result:treadmill"
  "gym_ergebnis_klimmzug|--felled=0 --hand=gym:result:pullup"
  "gym_ergebnis_boxsack|--felled=0 --hand=gym:result:punching_bag"
  "gym_ergebnis_kurzhanteln|--felled=0 --hand=gym:result:dumbbells"
  "haendler_laden_aussen|--felled=0 --hand=trade:shop_outside"
  "haendler_ankauf|--felled=0 --hand=trade:yard"
  "haendler_tresen_offen|--felled=0 --capital=800 --shop=tool --hand=trade:counter"
  "hud_erschoepft|--felled=0 --hand=trade:tired"
  "tab_gesperrt|--felled=0 --hand=trade:locked"
  "tab_ohne_haendler|--felled=0 --tree=open --hand=trade:tab"
  "tab_mit_hotline|--felled=0 --tree=open --hand=trade:tab_hotline"
  "haendler_stand|--felled=0 --hand=trade:stand"
  # M5.10 B5 (Polter, Abholer, Verrottung, Pflanzen): Zustände aus tools/screenshot_logs.gd.
  "logistik_front_polter|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:front"
  "logistik_hand_polter|--felled=3e5 --hand=logs:hand"
  "logistik_traeger_haendler|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:carrier"
  "logistik_traeger_karre|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:cart"
  "logistik_rueckezug|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:forwarder"
  "fahrzeug_rueckezug_voll|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:load"
  "fahrzeug_rueckezug_buchten|--felled=6e5 --bought=p1:20,p2:6 --hand=logs:bays"
  "logistik_stamm_ruecken|--felled=3e5 --hand=logs:slide"
  "logistik_lkw_kolonne|--felled=6e5 --bought=p1:20,p2:6,p3:8,p4:12,p8:12 --hand=logs:trucks"
  "verrottung_stumpf|--felled=6e5 --hand=logs:rot"
  "verrottung_kahlflaeche|--felled=6e5 --hand=logs:bare"
  "pflanzen_hand|--felled=6e5 --hand=logs:plant_hand"
  "pflanzen_raupe|--felled=6e5 --hand=logs:staff:crawler"
  "pflanzen_gaertner|--felled=6e5 --hand=logs:staff:gardener"
  "plantage_4min|--felled=6e5 --hand=logs:plant:4"
  "plantage_12min|--felled=6e5 --hand=logs:plant:12"
  "plantage_20min|--felled=6e5 --hand=logs:plant:20"
  "plantage_aus_300m|--felled=6e5 --hand=logs:plant_far"
  # M6 Teil 1 (Bier und Zigaretten sichtbar, tools/screenshot_pause.gd): Ego-Hand beim Trinken,
  # leere Flasche fällt, Zug mit Glut, Rauch, Flachmann, Nebenwirkungen (Farbstich, Dunst).
  "pause_bier|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:beer"
  "pause_bier_offen|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:beer_open"
  "pause_bier_leer|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:beer_drop"
  "pause_zigarette|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:cig"
  "pause_zigarette_rauch|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:cig_smoke"
  "pause_zigarette_faden|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:cig_wisp"
  "pause_flachmann|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:flask"
  "pause_schwanken|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:sway"
  "pause_dunst|--pose=30,6,1.7,90,2 --bought=p1:3 --hand=pause:haze"
  "charakter_pfad|--checkpoint=p5 --tree=hover:skill_chop --pose=0,0,1.7,0,-60"
  # M5.10 (Shop-Fenster als Katalogseite im Tab-Menü): je Reiter; gesperrte und zu teure Artikel
  # sind in Ausrüstung und Fahrzeugen zu sehen, die Vorschau steht auf 3/4-Ansicht.
  "shop_werkzeuge|--capital=3000 --tool=4 --shop=tool --pose=0,0,1.7,0,-60"
  "shop_ausruestung|--capital=40 --shop=gear:strap --pose=0,0,1.7,0,-60"
  "shop_ausruestung_symbol|--capital=40 --shop=gear:fitness_watch --pose=0,0,1.7,0,-60"
  "shop_fahrzeuge|--capital=100 --shop=vehicle:pickup --pose=0,0,1.7,0,-60"
  "shop_fahrzeuge_gesperrt|--capital=100 --shop=vehicle:helicopter --pose=0,0,1.7,0,-60"
  "shop_verbrauch|--capital=50 --shop=consumable:beer --pose=0,0,1.7,0,-60"
  # M5.9 Paket UI (Bau-Modus in der Ego-Sicht, tools/screenshot_build.gd): Ghost gültig/ungültig/
  # gesperrt, Band und Reihe im Zug, Hotbar, Abriss, Werks-Karte (Maschine und Band), Blaupause. Der Spieler steht westlich des Werks und blickt nach Osten.
  "bau_ghost_gueltig|--felled=3e5 --hand=bau:ghost_ok"
  "bau_ghost_ungueltig|--felled=3e5 --hand=bau:ghost_bad"
  "bau_ghost_gesperrt|--felled=3e5 --hand=bau:ghost_locked"
  "bau_band_ziehen|--felled=3e5 --hand=bau:belt"
  "bau_reihe|--felled=3e5 --hand=bau:row"
  "bau_hotbar|--felled=3e5 --hand=bau:hotbar"
  "bau_abriss|--felled=3e5 --hand=bau:demolish"
  "bau_werkskarte|--felled=3e5 --hand=bau:card"
  "bau_werkskarte_band|--felled=3e5 --hand=bau:card_belt"
  "bau_blaupause|--felled=3e5 --hand=bau:blueprint"
  # Fabrik-Umbau Paket A (Q-Menü, Schnellleiste 1 bis 0, Bänder Klick -> Klick, Schild am Fadenkreuz):
  # die Tutorial-Tafel (bau_tutorial) ist entfallen, Ersatz ist die Aufgabenliste von Paket B.
  "bau_menue|--felled=3e5 --hand=bau:menue"
  "bau_menue_logistik|--felled=3e5 --hand=bau:menue_logistik"
  "bau_schnellleiste|--felled=3e5 --hand=bau:schnellleiste"
  # Playtest W4 bis W6 (tools/screenshot_info.gd): Menü-Suche, Schnellleiste mit Gegenständen,
  # Inventar, Gegenstands-Leiste im Spiel, Rezeptbuch und Produktbaum.
  "bau_menue_suche|--felled=3e5 --hand=bau:menue_suche"
  "bau_hotbar_bier|--felled=3e5 --hand=bau:hotbar_bier"
  "bau_inventar|--felled=3e5 --hand=bau:inventar"
  "bau_itemleiste|--felled=3e5 --hand=bau:itemleiste"
  "bau_rezeptbuch|--felled=3e5 --hand=bau:rezeptbuch"
  "bau_produktbaum|--felled=3e5 --hand=bau:produktbaum"
  "bau_band_klick|--felled=3e5 --hand=bau:band_klick"
  "bau_band_kurve|--felled=3e5 --hand=bau:band_kurve"
  "bau_band_zusammenfuehrung|--felled=3e5 --hand=bau:band_zusammenfuehrung"
  # Kette 2 (Auto-Pfad): U-Bogen, Umweg um eine Maschine, rot ab der Sperrstelle, Port-Einrasten.
  "bau_band_auto_u|--felled=3e5 --hand=bau:band_auto_u"
  "bau_band_auto_umweg|--felled=3e5 --hand=bau:band_auto_umweg"
  "bau_band_auto_rot|--felled=3e5 --hand=bau:band_auto_rot"
  "bau_band_port_snap|--felled=3e5 --hand=bau:band_port_snap"
  "bau_schild_teil|--felled=3e5 --hand=bau:schild_teil"
  # M5.11 Teil 2: Versorgungskreise im Bau-Modus (überlastetes Netz mit Netz-Chip, Kraftwerk-Ghost).
  "bau_netz|--felled=3e5 --hand=bau:net"
  "bau_kraftwerk_ghost|--felled=3e5 --hand=bau:plant_ghost"
  # M5.11 Teil 3 (tools/screenshot_build_ground.gd): Fundamente, Etagen, Rampe, Planieren, Räumen.
  "bau_fundamente|--felled=3e5 --hand=bau:fundamente"
  "bau_fundament_maschine|--felled=3e5 --hand=bau:fundament_maschine"
  "bau_etagen|--felled=3e5 --hand=bau:etagen"
  "bau_rampe|--felled=3e5 --hand=bau:rampe"
  "bau_plattform_stapel|--felled=3e5 --hand=bau:stapel"
  "bau_rampenturm|--felled=3e5 --hand=bau:rampenturm"
  "bau_planieren_vorher|--felled=3e5 --hand=bau:planieren_vorher"
  "bau_planieren_nachher|--felled=3e5 --hand=bau:planieren_nachher"
  "bau_raeumen_vorher|--felled=3e5 --hand=bau:raeumen_vorher"
  "bau_raeumen_nachher|--felled=3e5 --hand=bau:raeumen_nachher"
)

# M5: Farbpaletten-Atlas (headless, kein Rendering nötig).
if [[ -z "${SHOT_SHARD:-}" || "$SHOT_SHARD" == 1/* ]]; then
  run_step "7 Screenshots: palette_atlas" "$LOG_DIR/7_shots_palette_atlas.log" -- \
    "$GODOT" --headless --audio-driver Dummy -s res://tools/palette_atlas.gd -- --out="$SHOT_DIR/palette_atlas.png"
  grep -E '^PALETTE' "$LOG_DIR/7_shots_palette_atlas.log" | sed 's/^/    /'
fi

# M5.5 Teil 2: die Zustände laufen gebündelt in wenigen Godot-Prozessen (tools/screenshot.gd
# --batch), statt je Zustand die Engine neu zu starten (spart rund 6 s je Zustand). Die
# UI-Zustände sind in Gruppen zu je STATE_CHUNK geteilt, damit kein Schritt STEP_TIMEOUT reißt.
[[ $IS_WINDOWS -eq 1 ]] || export LIBGL_ALWAYS_SOFTWARE=1
SHOT_ROOT="${ROOT:-$(pwd)}"
STATE_CHUNK="${STATE_CHUNK:-6}"
SHOT_STATE_BUDGET="${SHOT_STATE_BUDGET:-45}" # Sekunden je Zustand und Größe/Sprache
shot_filter() { # Einträge "name|args" -> nur gewünschte (verify.sh: SHOTS)
  local e
  for e in "$@"; do shot_wanted "${e%%|*}" && printf '%s\n' "$e"; done
}
mapfile -t POSE_LINES < <(shot_filter "${SUITE_POSES[@]}" "${SUITE_GRAFIK[@]}" "${SUITE_STAGES[@]}")
mapfile -t STATE_LINES < <(shot_filter "${SUITE_STATES[@]}")
# SHOT_SHARD=i/n (CI): nur jeder n-te Zustand ab Nummer i (1-basiert), reihum; Posen und UI-Zustände
# getrennt gezählt, damit alle Teile ähnlich lang laufen. Die Zusatzläufe (EXTRA) folgen derselben Auswahl.
if [[ -n "${SHOT_SHARD:-}" ]]; then
  _shard_i="${SHOT_SHARD%/*}"; _shard_n="${SHOT_SHARD#*/}"
  shard_pick() {
    local k=0 e
    for e in "$@"; do
      (( k % _shard_n == _shard_i - 1 )) && printf '%s\n' "$e"
      k=$((k + 1))
    done
  }
  mapfile -t POSE_LINES < <(shard_pick "${POSE_LINES[@]}")
  mapfile -t STATE_LINES < <(shard_pick "${STATE_LINES[@]}")
fi

if [[ ${#POSE_LINES[@]} -gt 0 ]]; then
  POSE_BATCH="$SHOT_ROOT/$LOG_DIR/7_shots_posen.batch"
  printf '%s\n' "${POSE_LINES[@]}" >"$POSE_BATCH"
  # Zeitlimit wächst mit der Zahl der Zustände (CI 2026-12-01: 103 Zustände > 900 s; R4-04:
  # lavapipe braucht in der CI mehr als 15 s je Zustand, daher 45 s).
  POSE_TIMEOUT=$((${#POSE_LINES[@]} * SHOT_STATE_BUDGET > STEP_TIMEOUT ? ${#POSE_LINES[@]} * SHOT_STATE_BUDGET : STEP_TIMEOUT))
  STEP_TIMEOUT="$POSE_TIMEOUT" run_step "7 Screenshots: Posen und Ego-Zustände (${#POSE_LINES[@]})" "$LOG_DIR/7_shots_posen.log" -- \
    "${DISPLAY_RUN[@]}" "$GODOT" --rendering-driver vulkan --audio-driver Dummy \
    res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR" \
    --sizes="$MAIN_SIZES" --locales="$MAIN_LOCALES" --batch="$POSE_BATCH"
  grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_posen.log" | grep -v 'Zustand ' | sed 's/^/    /'
fi

for ((start = 0; start < ${#STATE_LINES[@]}; start += STATE_CHUNK)); do
  part=$((start / STATE_CHUNK + 1))
  chunk=("${STATE_LINES[@]:start:STATE_CHUNK}")
  STATE_BATCH="$SHOT_ROOT/$LOG_DIR/7_shots_zustaende_$part.batch"
  printf '%s\n' "${chunk[@]}" >"$STATE_BATCH"
  run_step "7 Screenshots: UI-Zustände Teil $part (${#chunk[@]})" "$LOG_DIR/7_shots_zustaende_$part.log" -- \
    "${DISPLAY_RUN[@]}" "$GODOT" --rendering-driver vulkan --audio-driver Dummy \
    res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR" \
    --sizes="$MAIN_SIZES" --locales="$MAIN_LOCALES" --batch="$STATE_BATCH"
  grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_zustaende_$part.log" | grep -v 'Zustand ' | sed 's/^/    /'
done

# Voller Lauf: textlastige Zustände zusätzlich in den übrigen Größen/Sprachen (auch Ego-Zustände
# wie der Händler-Hinweis aus SUITE_STAGES).
if [[ "$SHOT_SIZES" == *,* || "$SHOT_LOCALES" == *,* ]]; then
  EXTRA_LINES=()
  EN_HD_LINES=()
  for e in "${STATE_LINES[@]}" "${POSE_LINES[@]}"; do
    for x in "${SHOT_EXTRA[@]}"; do [[ "${e%%|*}" == "$x" ]] && EXTRA_LINES+=("$e"); done
    for x in "${SHOT_EXTRA_EN_HD[@]}"; do [[ "${e%%|*}" == "$x" ]] && EN_HD_LINES+=("$e"); done
  done
  if [[ ${#EN_HD_LINES[@]} -gt 0 && "$SHOT_SIZES" == *1920x1080* && "$SHOT_LOCALES" == *en* ]]; then
    EN_HD_BATCH="$SHOT_ROOT/$LOG_DIR/7_shots_en_hd.batch"
    printf '%s\n' "${EN_HD_LINES[@]}" >"$EN_HD_BATCH"
    run_step "7 Screenshots: UI-Zustände EN 1920x1080 (${#EN_HD_LINES[@]})" "$LOG_DIR/7_shots_en_hd.log" -- \
      "${DISPLAY_RUN[@]}" "$GODOT" --rendering-driver vulkan --audio-driver Dummy \
      res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR" \
      --sizes=1920x1080 --locales=en --batch="$EN_HD_BATCH"
    grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_en_hd.log" | grep -v 'Zustand ' | sed 's/^/    /'
  fi
  if [[ ${#EXTRA_LINES[@]} -gt 0 ]]; then
    EXTRA_BATCH="$SHOT_ROOT/$LOG_DIR/7_shots_extra.batch"
    printf '%s\n' "${EXTRA_LINES[@]}" >"$EXTRA_BATCH"
    # R4-04: Jeder Zustand wird je Größe und Sprache gerendert; das Zeitlimit wächst mit.
    IFS=',' read -ra _sz <<<"$SHOT_SIZES"
    IFS=',' read -ra _lc <<<"$SHOT_LOCALES"
    EXTRA_TIMEOUT=$((${#EXTRA_LINES[@]} * ${#_sz[@]} * ${#_lc[@]} * SHOT_STATE_BUDGET))
    (( EXTRA_TIMEOUT > STEP_TIMEOUT )) || EXTRA_TIMEOUT="$STEP_TIMEOUT"
    STEP_TIMEOUT="$EXTRA_TIMEOUT" run_step "7 Screenshots: UI-Zustände DE 1920x1080 / EN (${#EXTRA_LINES[@]})" "$LOG_DIR/7_shots_extra.log" -- \
      "${DISPLAY_RUN[@]}" "$GODOT" --rendering-driver vulkan --audio-driver Dummy \
      res://tools/screenshot.tscn -- --scene=res://scenes/main.tscn --out="$SHOT_DIR" \
      --sizes="$SHOT_SIZES" --locales="$SHOT_LOCALES" --skip="$SHOT_SKIP" --batch="$EXTRA_BATCH"
    grep -E '^SCREENSHOT' "$LOG_DIR/7_shots_extra.log" | grep -v 'Zustand ' | sed 's/^/    /'
  fi
fi

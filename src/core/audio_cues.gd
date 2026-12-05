class_name AudioCues
extends RefCounted
## Tabelle der Geräusche (M5 Schritt 4, reine Daten und Logik): welche Datei, welcher Bus,
## welcher Ausschnitt, wie laut, wie stark die Tonhöhe streut und wie oft ein Geräusch
## höchstens kommen darf. Echte Aufnahmen aus assets/audio (CC0), nur fehlende kurze
## UI-Klänge sind mit tools/gen_audio.py synthetisiert (assets/audio/sfx/gen/, CC0).
##
## Die Tabelle ist Darstellung wie data/asset_map.json, deshalb nicht in balance.json.

const SFX: String = "res://assets/audio/sfx/"
const LOOPS: String = "res://assets/audio/sfx/loops_rubberduck/"
const GEN: String = "res://assets/audio/sfx/gen/"
const AMB: String = "res://assets/audio/ambience/"

## Cue-IDs.
const AXE_HIT: String = "axe_hit"
const SAW_HIT: String = "saw_hit"
const HARVESTER_HIT: String = "harvester_hit"
const TABLET_TAP: String = "tablet_tap"
const TREE_FALL: String = "tree_fall"
## Knarzen vor dem letzten Hieb (Konzept 3.2b).
const TREE_CREAK: String = "tree_creak"
const BUY: String = "buy"
const RESOLVED: String = "resolved"
const SUCCESS: String = "success"
const REPORT: String = "report"
const RESISTANCE: String = "resistance"
const FINALE_START: String = "finale_start"
const FINALE_SHUTDOWN: String = "finale_shutdown"
const UI_CLICK: String = "ui_click"
## Axthieb eines Tagelöhners (M5.5 Teil 4): 3D am Baum, leiser als der eigene.
const CREW_AXE: String = "crew_axe"
## Übergabe beim Holzankauf (Playtest-Runde 2, Paket A, Teil 3): Stamm landet auf Waage bzw.
## Trage (3D), Münzen fliegen zum Spieler.
const LOG_KNOCK: String = "log_knock"
const COIN: String = "coin"
## Teleporter-Warp (B14): Abflug (steigendes Schwirren bis zum Schlag beim Szenentausch) und
## Ankunft (Materialisieren).
const WARP_OUT: String = "warp_out"
const WARP_IN: String = "warp_in"

## Ambiente-Schleifen: Grundrauschen, Vögel, einzelne Rufe (Pegel = Vögel · CALLS_SCALE).
const AMBIENCE_BED: String = AMB + "rainforest_4cairnz.ogg"
const AMBIENCE_BIRDS: String = AMB + "rainforest_birds_coalcon.ogg"
const AMBIENCE_CALLS: String = AMB + "forest_bird_sama66.ogg"
const AMBIENCE_CALLS_SCALE: float = 0.6
## Dröhnen der Kettenzüge im Finale (Schleife, Tonhöhe folgt der Wärmelast).
const FINALE_HUM: String = LOOPS + "machine_08.ogg"
const FINALE_HUM_DB: float = -10.0
## Motorton am eigenen Fahrzeug (M5.5 Teil 3, neu in Playtest-Runde 2 Paket A): Schichten je
## Antrieb. `idle` (Pflicht) und `load` (nur Bodenfahrzeuge) mit Datei, Grundpegel `db` und dem
## gemessenen Mittelpegel der Datei `rms_db` (ffmpeg volumedetect; bei WAV prüft der Test ihn
## nach). Ursache „kein Motorton“ (User 2026-11-30): Die alte Schleife `machine_06.ogg` hat im
## Mittel −25 dBFS, mit −14 dB Grundpegel und 0,35 Leerlauf-Faktor kam sie bei etwa −48 dBFS an,
## gut 10 dB unter dem Regenwald-Ambiente. Ziel jetzt: Leerlauf bei etwa −19 dBFS, über dem
## Ambiente und unter den Werkzeug-Treffern. [EngineSound] rechnet die Pegel der Schichten.
const ENGINES: Dictionary[String, Dictionary] = {
	"motor":
	{
		"idle": {"path": GEN + "engine_idle.wav", "db": -12.0, "rms_db": -6.7},
		"load": {"path": GEN + "engine_load.wav", "db": -9.0, "rms_db": -9.0},
	},
	"heli": {"idle": {"path": SFX + "heli_wuxiascrub.ogg", "db": 6.0, "rms_db": -26.2}},
	"propeller":
	{"idle": {"path": SFX + "propeller_cartoon_mish7913.ogg", "db": -8.0, "rms_db": -12.1}},
	"jet": {"idle": {"path": LOOPS + "noise_01.ogg", "db": 6.0, "rms_db": -26.9}},
}
## Reifen und Fahrtwind (dezent, [EngineSound]): Datei, Grundpegel, gemessener Mittelpegel.
const TIRE_LOOP: Dictionary = {"path": GEN + "tire_roll.wav", "db": -10.0, "rms_db": -16.8}
const WIND_LOOP: Dictionary = {"path": GEN + "wind.wav", "db": -12.0, "rms_db": -17.0}
## Hupe (Taste H im Fahrzeug).
const HORN: String = "horn"
## Donner (M5.13 Punkt 4): nah, mittel, fern; Regen-Schleife (Pegel folgt dem Niederschlag).
const THUNDER: String = "thunder"
const RAIN_LOOP: String = GEN + "rain_loop.wav"
const RAIN_DB: float = -8.0
## Pegel des Donners nach Entfernung (m): nah ([constant THUNDER_NEAR_M]) 0 dB, fern
## ([constant THUNDER_FAR_M]) um [constant THUNDER_FAR_DB] leiser; dazwischen linear in dB.
const THUNDER_NEAR_M: float = 300.0
const THUNDER_FAR_M: float = 2200.0
const THUNDER_FAR_DB: float = -14.0
## 3D-Schleifen an den Crews (M5.5 Teil 4, Konzept 5.6): Kettensäge, Fällkopf, Motor, Drohne.
const CREW_LOOPS: Dictionary[String, Dictionary] = {
	"saw": {"path": SFX + "chainsaw_druki.ogg", "db": -6.0},
	"buzz": {"path": SFX + "buzzsaw_springspring.ogg", "db": -8.0},
	"motor": {"path": LOOPS + "machine_06.ogg", "db": -10.0},
	"drone": {"path": SFX + "propeller_cartoon_mish7913.ogg", "db": -14.0},
}
## Antrieb je Fahrzeug (IDs aus balance.json `vehicles`).
const VEHICLE_ENGINES: Dictionary[String, String] = {
	"pickup": "motor",
	"bulldozer": "motor",
	"harvester": "motor",
	"helicopter": "heli",
	"small_plane": "propeller",
	"cargo_jet": "jet",
	"seaplane": "propeller",
	"skycrane": "heli",
}

## Felder je Variante: path, from (s), from_range (zufälliger Zusatz-Startversatz, s),
## length (s, 0 = ganze Datei), db. Felder je Cue: bus, variants, jitter (Tonhöhe ±),
## min_interval (s), positional (3D am Ort des Geschehens).
const CUES: Dictionary[String, Dictionary] = {
	AXE_HIT:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": SFX + "chop_tree_fall_kheetor.ogg", "length": 0.32, "db": -1.0}],
		"jitter": 0.08,
		"min_interval": 0.05,
	},
	CREW_AXE:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": SFX + "chop_tree_fall_kheetor.ogg", "length": 0.32, "db": -6.0}],
		"jitter": 0.1,
		"min_interval": 0.12,
		"positional": true,
	},
	SAW_HIT:
	{
		"bus": AudioMix.BUS_SFX,
		"variants":
		[
			{
				"path": SFX + "chainsaw_druki.ogg",
				"from": 0.5,
				"from_range": 10.0,
				"length": 0.5,
				"db": -5.0
			}
		],
		"jitter": 0.04,
		"min_interval": 0.05,
	},
	HARVESTER_HIT:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": SFX + "buzzsaw_springspring.ogg", "db": -3.0}],
		"jitter": 0.06,
		"min_interval": 0.05,
	},
	TABLET_TAP:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "ui_tap.wav", "db": -4.0}],
		"jitter": 0.03,
		"min_interval": 0.04,
	},
	TREE_FALL:
	{
		"bus": AudioMix.BUS_SFX,
		"variants":
		[
			{"path": SFX + "chop_tree_fall_kheetor.ogg", "from": 1.45, "length": 1.05, "db": 0.0},
			{"path": SFX + "tree_fall_aabbccddee123.ogg", "db": 16.0},
		],
		"jitter": 0.07,
		"min_interval": 0.12,
		"positional": true,
	},
	TREE_CREAK:
	{
		"bus": AudioMix.BUS_SFX,
		"variants":
		[{"path": SFX + "chop_tree_fall_kheetor.ogg", "from": 1.05, "length": 0.4, "db": -3.0}],
		"jitter": 0.05,
		"min_interval": 0.3,
		"positional": true,
	},
	LOG_KNOCK:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "log_knock.wav", "db": -6.0}],
		"jitter": 0.12,
		"min_interval": 0.05,
		"positional": true,
	},
	COIN:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "coin.wav", "db": -9.0}],
		"jitter": 0.1,
		"min_interval": 0.06,
	},
	BUY:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "cash.wav", "db": -5.0}],
		"jitter": 0.02,
		"min_interval": 0.09,
	},
	RESOLVED:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "cash.wav", "db": -3.0}],
		"jitter": 0.0,
		"min_interval": 0.2,
	},
	SUCCESS:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "success.wav", "db": -4.0}],
		"jitter": 0.0,
		"min_interval": 0.4,
	},
	REPORT:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "gong.wav", "db": -4.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	RESISTANCE:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": LOOPS + "alarm_01.ogg", "db": -10.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	FINALE_START:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": LOOPS + "weird_02.ogg", "db": -6.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	FINALE_SHUTDOWN:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": LOOPS + "alarm_03.ogg", "db": -9.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	HORN:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "horn.wav", "db": -4.0}],
		"jitter": 0.0,
		"min_interval": 0.35,
	},
	THUNDER:
	{
		"bus": AudioMix.BUS_SFX,
		"variants":
		[
			{"path": GEN + "thunder_near.wav", "db": -2.0},
			{"path": GEN + "thunder_mid.wav", "db": -2.0},
			{"path": GEN + "thunder_far.wav", "db": -2.0},
		],
		"jitter": 0.04,
		"min_interval": 0.8,
	},
	WARP_OUT:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "warp_out.wav", "db": -5.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	WARP_IN:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "warp_in.wav", "db": -5.0}],
		"jitter": 0.0,
		"min_interval": 1.0,
	},
	UI_CLICK:
	{
		"bus": AudioMix.BUS_SFX,
		"variants": [{"path": GEN + "ui_click.wav", "db": -8.0}],
		"jitter": 0.05,
		"min_interval": 0.03,
	},
}


## Eine aufgelöste Variante (was der AudioManager abspielt).
class Shot:
	extends RefCounted
	var cue: String = ""
	var path: String = ""
	var bus: String = AudioMix.BUS_SFX
	var from_s: float = 0.0
	## 0 = bis zum Ende der Datei.
	var length_s: float = 0.0
	var volume_db: float = 0.0
	var pitch: float = 1.0
	var positional: bool = false


static func has_cue(id: String) -> bool:
	return CUES.has(id)


## Löst Cue [param id] zu einem [Shot] auf; [param roll_variant], [param roll_from] und
## [param roll_pitch] (je 0..1) wählen Variante, Startversatz und Tonhöhe. null, wenn der
## Cue unbekannt ist.
static func resolve(id: String, roll_variant: float, roll_from: float, roll_pitch: float) -> Shot:
	if not CUES.has(id):
		return null
	var cue: Dictionary = CUES[id]
	var variants: Array = cue["variants"]
	var n: int = variants.size()
	var v: Dictionary = variants[mini(int(clampf(roll_variant, 0.0, 1.0) * n), n - 1)]
	var s: Shot = Shot.new()
	s.cue = id
	s.path = v["path"]
	s.bus = cue["bus"]
	s.from_s = (
		(v.get("from", 0.0) as float)
		+ (v.get("from_range", 0.0) as float) * clampf(roll_from, 0.0, 1.0)
	)
	s.length_s = (v.get("length", 0.0) as float)
	s.volume_db = (v.get("db", 0.0) as float)
	s.pitch = AudioMix.jittered_pitch(1.0, cue.get("jitter", 0.0) as float, roll_pitch)
	s.positional = cue.get("positional", false) as bool
	return s


## Mindestabstand (s) zwischen zwei Auslösungen desselben Cues.
static func min_interval(id: String) -> float:
	return (CUES.get(id, {}) as Dictionary).get("min_interval", 0.0) as float


## Antrieb des Fahrzeugs [param vehicle_id] ("" = unbekannt bzw. zu Fuß).
static func engine_for(vehicle_id: String) -> String:
	return VEHICLE_ENGINES.get(vehicle_id, "") as String


## Schicht [param layer] ("idle", "load") des Antriebs [param kind] ({} = keine).
static func engine_layer(kind: String, layer: String) -> Dictionary:
	return (ENGINES.get(kind, {}) as Dictionary).get(layer, {}) as Dictionary


## Alle Dateien des Motortons (Schichten aller Antriebe, Reifen, Wind, Hupe).
static func engine_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	for kind: String in ENGINES:
		for layer: String in ENGINES[kind]:
			out.append(str((ENGINES[kind][layer] as Dictionary)["path"]))
	out.append(str(TIRE_LOOP["path"]))
	out.append(str(WIND_LOOP["path"]))
	out.append(GEN + "horn.wav")
	return out


## Donner-Variante zur Entfernung [param dist_m]: nah, mittel oder fern (Index in den Varianten).
static func thunder_variant(dist_m: float) -> int:
	if dist_m < 700.0:
		return 0
	return 1 if dist_m < 1400.0 else 2


## Pegel (dB, relativ) des Donners in [param dist_m] Entfernung.
static func thunder_db(dist_m: float) -> float:
	var f: float = clampf(inverse_lerp(THUNDER_NEAR_M, THUNDER_FAR_M, dist_m), 0.0, 1.0)
	return lerpf(0.0, THUNDER_FAR_DB, f)


## Geräusch zum Werkzeug-Treffer.
static func tool_cue(kind: ToolSwing.Kind) -> String:
	match kind:
		ToolSwing.Kind.SAW:
			return SAW_HIT
		ToolSwing.Kind.HARVESTER:
			return HARVESTER_HIT
		ToolSwing.Kind.TABLET:
			return TABLET_TAP
	return AXE_HIT


## Alle Dateien, die der Ton braucht (Cues, Ambiente, Finale, Musik), ohne Doppelte.
static func all_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	for id: String in CUES:
		for v: Dictionary in CUES[id]["variants"]:
			var p: String = v["path"]
			if not out.has(p):
				out.append(p)
	for p: String in [AMBIENCE_BED, AMBIENCE_BIRDS, AMBIENCE_CALLS, FINALE_HUM, RAIN_LOOP]:
		if not out.has(p):
			out.append(p)
	for ep: String in engine_paths():
		if not out.has(ep):
			out.append(ep)
	for id: String in CREW_LOOPS:
		var cp: String = CREW_LOOPS[id]["path"]
		if not out.has(cp):
			out.append(cp)
	for id: String in MusicPlan.TRACKS:
		out.append(MusicPlan.TRACKS[id])
	return out

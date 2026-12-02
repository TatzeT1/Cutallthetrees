class_name DefsSky
extends RefCounted
## Parsen und Prüfen des Abschnitts "sky" von balance.json (M5.13 Punkt 4: Tag/Nacht, Tropenregen,
## Gewitter, Morgennebel; `docs/HOLZWIRTSCHAFT.md` 17.5) für [Defs]. Ausgelagert wie [DefsWorld]
## (gdlint: höchstens 1.000 Zeilen je Datei). Reine Logik ohne Nodes.
##
## Wetter und Tageszeit sind reine Optik und Atmosphäre ("Wir arbeiten wetterunabhängig."); die
## Daten bestimmen nur Länge und Wahrscheinlichkeiten. Fehlt der Abschnitt (kleine Test-Daten),
## gelten die Standardwerte von [SkyDef].

const KEYS: PackedStringArray = [
	"day_length_s",
	"start_phase",
	"start_mist",
	"sunrise",
	"sunset",
	"twilight",
	"noon_elevation_deg",
	"mist_chance",
	"fade_s",
	"wet_dry_s",
	"transitions",
	"kinds",
	"thunder",
]
const KIND_KEYS: PackedStringArray = ["min_s", "max_s", "strength_min", "strength_max"]
const THUNDER_KEYS: PackedStringArray = [
	"strike_min_s", "strike_max_s", "dist_min_m", "dist_max_m", "speed_mps"
]
## Wetterarten in der Reihenfolge ihrer Nummer im Spielstand ([SkyState.kind]).
const KIND_IDS: PackedStringArray = ["clear", "rain", "storm"]


## Eine Wetterart: Dauer einer Episode (s) und Stärke (0..1) des Niederschlags.
class KindDef:
	extends RefCounted
	var min_s: float = 240.0
	var max_s: float = 600.0
	var strength_min: float = 0.0
	var strength_max: float = 0.0


## Der Abschnitt "sky".
class SkyDef:
	extends RefCounted
	## Länge eines Tages in Sekunden Spielzeit (Takt: [constant Simulation.TICK_HZ]).
	var day_length_s: float = 1500.0
	## Tageszeit beim Start eines neuen Spiels (0 = Mitternacht, 0,5 = Mittag).
	var start_phase: float = 0.27
	## Der erste Morgen beginnt mit Nebel.
	var start_mist: bool = true
	## Tageszeit von Sonnenauf- und -untergang; dazwischen ist Tag.
	var sunrise: float = 0.26
	var sunset: float = 0.78
	## Breite der Dämmerung (Anteil des Tages) um Auf- und Untergang.
	var twilight: float = 0.05
	## Sonnenhöhe zur Mittagszeit (Grad); 45 ist der Winkel der Szenen-Sonne.
	var noon_elevation_deg: float = 45.0
	## Wahrscheinlichkeit je Tag für Morgennebel (0..1).
	var mist_chance: float = 0.4
	## Dauer der Übergänge Regen an/aus (s).
	var fade_s: float = 20.0
	## So lange (s) bleibt es nach dem Regen nass (Abtrocknen).
	var wet_dry_s: float = 150.0
	## Übergänge: aktuelle Art → (nächste Art → Gewicht). Gewichte relativ, mindestens ein Eintrag.
	var transitions: Dictionary[String, Dictionary] = {}
	var kinds: Dictionary[String, KindDef] = {}
	## Gewitter: Abstand der Blitze (s), Entfernung (m) und Schallgeschwindigkeit (m/s).
	var strike_min_s: float = 4.0
	var strike_max_s: float = 14.0
	var dist_min_m: float = 150.0
	var dist_max_m: float = 2200.0
	var speed_mps: float = 340.0

	func kind_index(id: String) -> int:
		return KIND_IDS.find(id)

	## Länge eines Tages in Takten.
	func day_ticks() -> int:
		return maxi(roundi(day_length_s * Simulation.TICK_HZ), 1)


## Standard ohne Abschnitt.
static func default_sky() -> SkyDef:
	var s: SkyDef = SkyDef.new()
	s.transitions = {
		"clear": {"rain": 0.7, "storm": 0.3},
		"rain": {"clear": 0.8, "storm": 0.2},
		"storm": {"clear": 0.6, "rain": 0.4},
	}
	var clear: KindDef = KindDef.new()
	var rain: KindDef = KindDef.new()
	rain.min_s = 90.0
	rain.max_s = 240.0
	rain.strength_min = 0.5
	rain.strength_max = 1.0
	var storm: KindDef = KindDef.new()
	storm.min_s = 60.0
	storm.max_s = 150.0
	storm.strength_min = 0.85
	storm.strength_max = 1.0
	s.kinds = {"clear": clear, "rain": rain, "storm": storm}
	return s


## Liest den optionalen Abschnitt "sky" in [param data].
static func parse(d: Defs, data: Dictionary) -> void:
	d.sky = default_sky()
	if not data.has("sky"):
		return
	var e: Dictionary = d._req_dict(data, "sky", "")
	var p: String = "sky"
	d._check_keys(e, KEYS, p)
	var s: SkyDef = default_sky()
	s.day_length_s = d._opt_num(e, "day_length_s", p, s.day_length_s)
	s.start_phase = d._opt_num(e, "start_phase", p, s.start_phase)
	s.start_mist = d._opt_bool(e, "start_mist", p, s.start_mist)
	s.sunrise = d._opt_num(e, "sunrise", p, s.sunrise)
	s.sunset = d._opt_num(e, "sunset", p, s.sunset)
	s.twilight = d._opt_num(e, "twilight", p, s.twilight)
	s.noon_elevation_deg = d._opt_num(e, "noon_elevation_deg", p, s.noon_elevation_deg)
	s.mist_chance = d._opt_num(e, "mist_chance", p, s.mist_chance)
	s.fade_s = d._opt_num(e, "fade_s", p, s.fade_s)
	s.wet_dry_s = d._opt_num(e, "wet_dry_s", p, s.wet_dry_s)
	if e.has("transitions"):
		s.transitions = _parse_transitions(d, d._req_dict(e, "transitions", p), p + ".transitions")
	if e.has("kinds"):
		var ks: Dictionary = d._req_dict(e, "kinds", p)
		for id: Variant in ks.keys():
			var kp: String = "%s.kinds.%s" % [p, str(id)]
			if not KIND_IDS.has(str(id)):
				d._err(kp, "unbekannte Wetterart (erlaubt: clear, rain, storm)")
				continue
			if typeof(ks[id]) != TYPE_DICTIONARY:
				d._err(kp, "muss ein Objekt sein")
				continue
			var kd: Dictionary = ks[id]
			d._check_keys(kd, KIND_KEYS, kp)
			var k: KindDef = s.kinds[str(id)]
			k.min_s = d._opt_num(kd, "min_s", kp, k.min_s)
			k.max_s = d._opt_num(kd, "max_s", kp, k.max_s)
			k.strength_min = d._opt_num(kd, "strength_min", kp, k.strength_min)
			k.strength_max = d._opt_num(kd, "strength_max", kp, k.strength_max)
	if e.has("thunder"):
		var td: Dictionary = d._req_dict(e, "thunder", p)
		var tp: String = p + ".thunder"
		d._check_keys(td, THUNDER_KEYS, tp)
		s.strike_min_s = d._opt_num(td, "strike_min_s", tp, s.strike_min_s)
		s.strike_max_s = d._opt_num(td, "strike_max_s", tp, s.strike_max_s)
		s.dist_min_m = d._opt_num(td, "dist_min_m", tp, s.dist_min_m)
		s.dist_max_m = d._opt_num(td, "dist_max_m", tp, s.dist_max_m)
		s.speed_mps = d._opt_num(td, "speed_mps", tp, s.speed_mps)
	d.sky = s


static func _parse_transitions(d: Defs, e: Dictionary, p: String) -> Dictionary[String, Dictionary]:
	var out: Dictionary[String, Dictionary] = {}
	for from: Variant in e.keys():
		var fp: String = "%s.%s" % [p, str(from)]
		if not KIND_IDS.has(str(from)):
			d._err(fp, "unbekannte Wetterart (erlaubt: clear, rain, storm)")
			continue
		if typeof(e[from]) != TYPE_DICTIONARY:
			d._err(fp, "muss ein Objekt sein")
			continue
		var row: Dictionary = e[from]
		var w: Dictionary = {}
		for to: Variant in row.keys():
			if not KIND_IDS.has(str(to)):
				d._err("%s.%s" % [fp, str(to)], "unbekannte Wetterart")
				continue
			w[str(to)] = d._as_num(row[to], "%s.%s" % [fp, str(to)])
		out[str(from)] = w
	return out


## Wertebereiche und Querverweise.
static func validate(d: Defs) -> void:
	var s: SkyDef = d.sky
	var p: String = "sky"
	d._in_range(s.day_length_s, 60.0, 86400.0, p + ".day_length_s")
	d._in_range(s.start_phase, 0.0, 0.9999, p + ".start_phase")
	d._in_range(s.sunrise, 0.1, 0.45, p + ".sunrise")
	d._in_range(s.sunset, 0.55, 0.9, p + ".sunset")
	d._in_range(s.twilight, 0.005, 0.15, p + ".twilight")
	d._in_range(s.noon_elevation_deg, 20.0, 85.0, p + ".noon_elevation_deg")
	d._in_range(s.mist_chance, 0.0, 1.0, p + ".mist_chance")
	d._in_range(s.fade_s, 1.0, 120.0, p + ".fade_s")
	d._in_range(s.wet_dry_s, 1.0, 1200.0, p + ".wet_dry_s")
	for id: String in KIND_IDS:
		var k: KindDef = s.kinds.get(id, null)
		var kp: String = "%s.kinds.%s" % [p, id]
		if k == null:
			d._err(kp, "Wetterart fehlt")
			continue
		d._positive(k.min_s, kp + ".min_s")
		if k.max_s < k.min_s:
			d._err(kp + ".max_s", "muss >= min_s sein")
		d._in_range(k.strength_min, 0.0, 1.0, kp + ".strength_min")
		if k.strength_max < k.strength_min or k.strength_max > 1.0:
			d._err(kp + ".strength_max", "muss in [strength_min, 1] liegen")
		var row: Dictionary = s.transitions.get(id, {})
		var total: float = 0.0
		for to: Variant in row.keys():
			var wv: float = row[to]
			total += wv
			if wv < 0.0:
				d._err("%s.transitions.%s.%s" % [p, id, str(to)], "darf nicht negativ sein")
		if not total > 0.0:
			d._err("%s.transitions.%s" % [p, id], "Gewichte müssen zusammen > 0 sein")
	d._positive(s.strike_min_s, p + ".thunder.strike_min_s")
	if s.strike_max_s < s.strike_min_s:
		d._err(p + ".thunder.strike_max_s", "muss >= strike_min_s sein")
	d._positive(s.dist_min_m, p + ".thunder.dist_min_m")
	if s.dist_max_m < s.dist_min_m:
		d._err(p + ".thunder.dist_max_m", "muss >= dist_min_m sein")
	d._positive(s.speed_mps, p + ".thunder.speed_mps")

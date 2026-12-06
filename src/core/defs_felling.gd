class_name DefsFelling
extends RefCounted
## Parsen und Prüfen des Abschnitts "felling" von balance.json (Fäll-Mindestzeiten, Fix Fällen
## 2026-12-05) für [Defs]. Reine Logik ohne Nodes. Fehlt der Abschnitt, gelten die Standardwerte
## von [FellTiming].

const KEYS: PackedStringArray = [
	"min_work_s", "walk_allowance_s", "max_lag_s", "hand_fell", "domino"
]
## Größte erlaubte Mindestzeit (s) und kleinste (nie schneller als ein Hieb-Zyklus).
const MIN_LIMIT_S: float = 3.0
const MAX_LIMIT_S: float = 600.0


class FellingDef:
	extends RefCounted
	var enabled: bool = false
	## Mindestzeit (s) der Arbeit am Baum je Art (Schlüssel = kleingeschriebener Kind-Name).
	var min_work_s: Dictionary[String, float] = {}
	var walk_allowance_s: float = FellTiming.WALK_ALLOWANCE_S
	var max_lag_s: float = FellTiming.MAX_LAG_S
	## Hand-Fällen als Minigame (Entscheidung 2026-12-06, [DefsHandFell]).
	var hand: DefsHandFell.HandFellDef = DefsHandFell.HandFellDef.new()
	## Domino-Fällen (Entscheidung 2026-12-06, [DefsDomino]).
	var domino: DefsDomino.DominoDef = DefsDomino.DominoDef.new()

	## Mindestzeit der Art [param kind] (s); fehlt sie in den Daten, gilt der Standardwert.
	func min_work(kind: CrewPlan.Kind) -> float:
		var key: String = FellTiming.kind_key(kind)
		if min_work_s.has(key):
			return min_work_s[key]
		return FellTiming.default_min_work(kind)


static func parse(d: Defs, data: Dictionary, out: FellingDef) -> void:
	if not data.has("felling"):
		return
	var e: Dictionary = d._req_dict(data, "felling", "")
	var p: String = "felling"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.walk_allowance_s = d._opt_num(e, "walk_allowance_s", p, out.walk_allowance_s)
	out.max_lag_s = d._opt_num(e, "max_lag_s", p, out.max_lag_s)
	if e.has("hand_fell"):
		DefsHandFell.parse(d, d._req_dict(e, "hand_fell", p), out.hand)
	if e.has("domino"):
		DefsDomino.parse(d, d._req_dict(e, "domino", p), out.domino)
	var m: Variant = e.get("min_work_s", {})
	if typeof(m) != TYPE_DICTIONARY:
		d._err(p + ".min_work_s", "muss ein Objekt {Art: Sekunden} sein")
		return
	for k: Variant in m as Dictionary:
		out.min_work_s[str(k)] = d._as_num((m as Dictionary)[k], p + ".min_work_s." + str(k))


static func validate(d: Defs, f: FellingDef) -> void:
	if not f.enabled:
		return
	var p: String = "felling"
	d._at_least(f.walk_allowance_s, 0.0, p + ".walk_allowance_s")
	d._at_least(f.max_lag_s, 0.0, p + ".max_lag_s")
	DefsHandFell.validate(d, f.hand)
	DefsDomino.validate(d, f.domino)
	var known: PackedStringArray = FellTiming.claiming_keys()
	for k: String in f.min_work_s:
		if not known.has(k):
			d._err(p + ".min_work_s." + k, "unbekannte Art (erlaubt: %s)" % ", ".join(known))
		d._in_range(f.min_work_s[k], MIN_LIMIT_S, MAX_LIMIT_S, p + ".min_work_s." + k)
	for k: String in known:
		if not f.min_work_s.has(k):
			d._err(p + ".min_work_s." + k, "Pflichtfeld fehlt")
	# Stimmigkeit: Motorsäge schneller als Axt, Axt schneller als die Tiere.
	if f.min_work_s.has("sawyer") and f.min_work_s.has("laborer"):
		if not f.min_work_s["sawyer"] < f.min_work_s["laborer"]:
			d._err(p + ".min_work_s.sawyer", "Motorsäge muss schneller sein als die Axt")

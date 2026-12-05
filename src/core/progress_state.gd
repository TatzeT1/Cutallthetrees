class_name ProgressState
extends RefCounted
## Fortschritts-Blöcke des Spielstands v7 (M5.8 Teil B1, `docs/FORTSCHRITT.md` 10.1): Titel
## (Konzernstufe), Händler-Besitz des Konzerns und die für spätere Teile reservierten Blöcke.
## Reine Daten, keine Logik außer (De-)Serialisierung (Topf Konzern/Welt).
##
## Seit B2 (Basis & Welten) gehören Polter und HR-Tafel zum Welt-Lauf ([WorldRun]): [member piles]
## und [member hr] zeigen auf den Lauf in [member run] (die aktive Welt, gesetzt von
## [GameState]); sie werden mit dem Lauf gespeichert, nicht mehr hier.
##
## Seit B2 typisiert: `haul`/`piles` ([LogPiles]), `forest` (Front-Zeitleiste und Hand-Fällungen,
## sie laufen beim Laden durch die typisierten
## `from_dict` (damit der Rundlauf den Digest nicht ändert, JSON liest jede Zahl als float).
## Seit M6 Teil 3 typisiert: `staff` ([StaffRoster]). Weiterhin roh und leer: `disturbances`
## (Gegenwind, M6 Teil 2).

## Weiterhin reservierte Blöcke (roh, M6) und ihr leerer Anfangswert.
const RESERVED: Dictionary[String, Variant] = {
	"disturbances": {},
}
## Grenzen beim Laden (Schutz vor absurden Werten).
const MAX_PILES: int = 256
const MAX_PILE_CODES: int = 4096
const MAX_CREW: int = 1000
const MAX_COORD_CM: float = 1.0e9
const MAX_ENDLESS_LEVEL: int = 10_000

## Titel (Konzernstufe, sinkt nie).
var rank: int = 0
## Händler-Artikel im Konzernbesitz (Ausrüstung mit scope = company), in Kaufreihenfolge.
var owned: PackedStringArray = []
## Skilltree im Tab-Menü freigeschaltet (sobald P1 bezahlbar war; M5.10 B3, bleibt dauerhaft).
var tree_unlocked: bool = false
## Mobiler Verkaufsstand in der Welt: [x, z] in cm (leer = keiner aufgestellt).
var stand_cm: PackedInt32Array = []
## Endlos (FORTSCHRITT 7.6): Abspann gezeigt, „Weiterwirtschaften“ gewählt, Stufe der
## Endlos-Upgrades, Rekord der Baumrate (Statistik-Bäume/s) und Spielzeit beim Weiterwirtschaften.
var credits_seen: bool = false
var endless: bool = false
var endless_level: int = 0
var peak_rate: float = 0.0
var endless_since_s: float = 0.0
## Welt-Lauf, auf den [member piles] und [member hr] zeigen (die aktive Welt).
var run: WorldRun = WorldRun.new()
## Eigene Markierungen der großen Karte (Block `markers`, [MapMarkers]).
var markers: MapMarkers = MapMarkers.new()
## Personal und Zuweisungen (Block `staff`, [StaffRoster]).
var roster: StaffRoster = StaffRoster.new()
## Noch reservierte Blöcke (roh).
var blocks: Dictionary = {}
## Holzlogistik des aktiven Welt-Laufs: Rückstand, Abholer, Hand-Polter ([LogPiles]).
var piles: LogPiles:
	get:
		return run.piles
	set(v):
		run.piles = v
## HR-Tafel des aktiven Welt-Laufs: Ziele der Abholer-Gruppen ([HrBoard]).
var hr: HrBoard:
	get:
		return run.hr
	set(v):
		run.hr = v


func _init() -> void:
	for k: String in RESERVED:
		blocks[k] = _copy(RESERVED[k])


static func _copy(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			return (v as Dictionary).duplicate(true)
		TYPE_ARRAY:
			return (v as Array).duplicate(true)
	return v


func owns(id: String) -> bool:
	return owned.has(id)


## Block `progress` der Firma (Titel, Besitz, Personal, Markierungen und reservierte Blöcke).
func to_dict() -> Dictionary:
	var out: Dictionary = {"rank": rank, "owned": Array(owned)}
	out["credits_seen"] = credits_seen
	out["endless"] = endless
	out["endless_level"] = endless_level
	out["peak_rate"] = peak_rate
	out["endless_since_s"] = endless_since_s
	out["tree_unlocked"] = tree_unlocked
	out["stand"] = Array(stand_cm)
	for k: String in RESERVED:
		out[k] = _copy(blocks[k])
	out["staff"] = roster.to_dict()
	var mk: Dictionary = markers.to_dict()
	if not mk.is_empty():
		out["markers"] = mk
	return out


## Liest den Block `progress` tolerant (Polter und HR-Tafel gehören zum [WorldRun]).
static func from_dict(pr: Dictionary) -> ProgressState:
	var s: ProgressState = ProgressState.new()
	s.rank = mini(GameState._int(pr, "rank", 0), 64)
	var own: Variant = pr.get("owned", [])
	if typeof(own) == TYPE_ARRAY:
		for v: Variant in own as Array:
			var id: String = GameState._str(v)
			if id != "" and not s.owned.has(id) and s.owned.size() < 256:
				s.owned.append(id)
	s.credits_seen = _flag(pr, "credits_seen")
	s.endless = _flag(pr, "endless")
	s.endless_level = mini(GameState._int(pr, "endless_level", 0), MAX_ENDLESS_LEVEL)
	s.peak_rate = GameState._num(pr, "peak_rate")
	s.endless_since_s = GameState._num(pr, "endless_since_s")
	s.tree_unlocked = pr.get("tree_unlocked", false) == true
	var st: Variant = pr.get("stand", [])
	if typeof(st) == TYPE_ARRAY and (st as Array).size() == 2:
		var sx: Variant = _number((st as Array)[0])
		var sz: Variant = _number((st as Array)[1])
		if (
			sx != null
			and sz != null
			and absf(sx as float) <= MAX_COORD_CM
			and absf(sz as float) <= MAX_COORD_CM
		):
			s.stand_cm = PackedInt32Array([int(sx as float), int(sz as float)])
	s.markers = MapMarkers.from_dict(pr.get("markers", null))
	s.roster = StaffRoster.from_dict(pr.get("staff", null))
	for k: String in RESERVED:
		var v: Variant = pr.get(k, null)
		if typeof(v) == typeof(RESERVED[k]):
			s.blocks[k] = GameState._ints(v)
	return s


## Wahrheitswert [param key] (fehlt oder falscher Typ = false).
static func _flag(d: Dictionary, key: String) -> bool:
	var v: Variant = d.get(key, false)
	return typeof(v) == TYPE_BOOL and v as bool


## Zahl aus [param v] (null, wenn keine endliche Zahl).
static func _number(v: Variant) -> Variant:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return null
	var f: float = v
	if not is_finite(f):
		return null
	return f


static func clean_haul(h: Dictionary) -> Dictionary:
	var out: Dictionary = {"next_id": maxi(GameState._int(h, "next_id", 1), 1)}
	for k: String in [
		"backlog_st", "backlog_value", "delivered_st", "subcontracted_value", "hand_carry"
	]:
		out[k] = GameState._num(h, k)
	var cr: Dictionary = {}
	var raw: Variant = h.get("crews", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for id: Variant in raw as Dictionary:
			if typeof(id) == TYPE_STRING:
				cr[id] = mini(GameState._int(raw as Dictionary, id, 0), MAX_CREW)
	out["crews"] = cr
	return out


static func clean_piles(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for e: Variant in raw as Array:
		if out.size() >= MAX_PILES:
			break
		var n: PackedFloat64Array = HandFelled.numbers(e, 3)
		var a: Array = e if typeof(e) == TYPE_ARRAY else []
		if (
			n.is_empty()
			or a.size() < 6
			or typeof(a[3]) != TYPE_STRING
			or typeof(a[4]) != TYPE_ARRAY
		):
			continue
		var takt: Variant = _number(a[5])
		if takt == null or absf(n[1]) > MAX_COORD_CM or absf(n[2]) > MAX_COORD_CM:
			continue
		var codes: Array = []
		for c: Variant in a[4] as Array:
			var cv: Variant = _number(c)
			if cv != null and codes.size() < MAX_PILE_CODES:
				codes.append(clampi(int(cv as float), 0, 511))
		out.append([int(n[0]), int(n[1]), int(n[2]), a[3], codes, int(takt as float)])
	return out

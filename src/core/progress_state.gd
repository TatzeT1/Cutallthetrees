class_name ProgressState
extends RefCounted
## Fortschritts-Blöcke des Spielstands v7 (M5.8 Teil B1, `docs/FORTSCHRITT.md` 10.1): Titel
## (Konzernstufe), Händler-Besitz des Konzerns und die für spätere Teile reservierten Blöcke.
## Reine Daten, keine Logik außer (De-)Serialisierung (Topf Konzern/Welt).
##
## Seit B2 typisiert: `haul`/`piles` ([LogPiles]), `forest` (Front-Zeitleiste und Hand-Fällungen,
## [FrontLog]) und `plantation` ([Plantation]); sie laufen beim Laden durch die typisierten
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
const MAX_LOTS: int = 4096
const MAX_CREW: int = 1000
const MAX_COORD_CM: float = 1.0e9
const MAX_ENDLESS_LEVEL: int = 10_000

## Titel (Konzernstufe, sinkt nie).
var rank: int = 0
## Händler-Artikel im Konzernbesitz (Ausrüstung mit scope = company), in Kaufreihenfolge.
var owned: PackedStringArray = []
## Spielstand-Version, aus der migriert wurde und deren Schritte noch Spieldaten brauchen
## (0 = nichts offen; [method GameState.sanitize] erledigt sie, [Migration7]).
var migrated_from: int = 0
## Skilltree im Tab-Menü freigeschaltet (sobald P1 bezahlbar war; M5.10 B3, bleibt dauerhaft).
var tree_unlocked: bool = false
## Mobiler Verkaufsstand in der Welt: [x, z] in cm (leer = keiner aufgestellt).
var stand_cm: PackedInt32Array = []
## Offene Migration v7 → v8 (Marke, nicht Zähler): Der Pfad „Fabrik“ bekommt die Knoten, die die
## Veredelungsstufe bisher freigab ([method MigrationFactory.sanitize]).
var fab_grant: bool = false
## Erstattung der Migration (zählt nicht zum Lebensumsatz; für den Ticker, nicht gespeichert).
var refund_now: float = 0.0
## Plantagen-Kreislauf (FORTSCHRITT 7.5): Weltbaum-Äquivalente der Plantagenernte (zählen zum
## Ziel; der Urwald-Rang ist Gesamtstand minus dieser Wert, [member Concession.offset]).
var plant_world: float = 0.0
## Endlos (FORTSCHRITT 7.6): Abspann gezeigt, „Weiterwirtschaften“ gewählt, Stufe der
## Endlos-Upgrades, Rekord der Baumrate (Statistik-Bäume/s) und Spielzeit beim Weiterwirtschaften.
var credits_seen: bool = false
var endless: bool = false
var endless_level: int = 0
var peak_rate: float = 0.0
var endless_since_s: float = 0.0
## Holzlogistik (Block `haul` und `piles`): Rückstand, Abholer, Hand-Polter.
var piles: LogPiles = LogPiles.new()
## Plantage (Block `plantation`): Lose, Personal, Zähler.
var plantation: Plantation = Plantation.new()
## Front-Zeitleiste `[takt:int, c:float]` und Hand-Fällungen `[schlüssel:int, takt:int]`
## (Block `forest`, [FrontLog]).
var front_log: Array = []
var rot_hand: Array = []
## Ticker-Merker der Migration, nicht gespeichert: Logistik übergeben (Punkt 5), Altbestand in
## die Plantage überführt (Punkt 7).
var handover_now: bool = false
var legacy_now: bool = false
## Eigene Markierungen der großen Karte (Block `markers`, [MapMarkers]).
var markers: MapMarkers = MapMarkers.new()
## Personal und Zuweisungen (Block `staff`, [StaffRoster]).
var roster: StaffRoster = StaffRoster.new()
## HR-Tafel: Ziele der Abholer-Gruppen (Block `hr`, [HrBoard]).
var hr: HrBoard = HrBoard.new()
## Noch reservierte Blöcke (roh).
var blocks: Dictionary = {}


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


## Felder für [method GameState.to_dict] (oberste Ebene).
func to_dict() -> Dictionary:
	var hp: Dictionary = piles.to_dict()
	var hand: Variant = hp["hand_piles"]
	hp.erase("hand_piles")
	var fl: Array = []
	for e: Array in front_log:
		fl.append([e[0] as int, float(e[1] as float)])
	var rh: Array = []
	for e: Array in rot_hand:
		rh.append([e[0] as int, e[1] as int])
	var progress: Dictionary = {"owned": Array(owned), "migrated_from": migrated_from}
	progress["plant_world"] = plant_world
	progress["credits_seen"] = credits_seen
	progress["endless"] = endless
	progress["endless_level"] = endless_level
	progress["peak_rate"] = peak_rate
	progress["endless_since_s"] = endless_since_s
	progress["tree_unlocked"] = tree_unlocked
	progress["stand"] = Array(stand_cm)
	if fab_grant:
		progress["fab_grant"] = true
	var out: Dictionary = {
		"company": {"rank": rank},
		"progress": progress,
		"haul": hp,
		"piles": hand,
		"forest": {"front_log": fl, "rot_hand": rh},
		"plantation": plantation.to_dict(),
	}
	for k: String in RESERVED:
		out[k] = _copy(blocks[k])
	out["staff"] = roster.to_dict()
	var mk: Dictionary = markers.to_dict()
	if not mk.is_empty():
		out["markers"] = mk
	var hd: Dictionary = hr.to_dict()
	if not hd.is_empty():
		out["hr"] = hd
	return out


## Liest die Blöcke tolerant aus einem Spielstand-Dictionary.
static func from_dict(d: Dictionary) -> ProgressState:
	var s: ProgressState = ProgressState.new()
	s.rank = mini(GameState._int(GameState._dict(d, "company"), "rank", 0), 64)
	var pr: Dictionary = GameState._dict(d, "progress")
	var own: Variant = pr.get("owned", [])
	if typeof(own) == TYPE_ARRAY:
		for v: Variant in own as Array:
			var id: String = GameState._str(v)
			if id != "" and not s.owned.has(id) and s.owned.size() < 256:
				s.owned.append(id)
	s.migrated_from = GameState._int(pr, "migrated_from", 0)
	s.plant_world = GameState._num(pr, "plant_world")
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
	s.fab_grant = pr.get("fab_grant", false) == true
	s.refund_now = GameState._num(pr, "refund")
	var haul: Dictionary = _clean_haul(GameState._dict(d, "haul"))
	haul["hand_piles"] = _clean_piles(d.get("piles", []))
	s.piles = LogPiles.from_dict(haul)
	s.plantation = Plantation.from_dict(_clean_plantation(GameState._dict(d, "plantation")))
	var fo: Dictionary = GameState._dict(d, "forest")
	s.front_log = _clean_pairs(fo.get("front_log", []), true, FrontLog.MAX_ENTRIES)
	s.rot_hand = _clean_pairs(fo.get("rot_hand", []), false, FrontLog.MAX_HAND)
	s.markers = MapMarkers.from_dict(d.get("markers", null))
	s.roster = StaffRoster.from_dict(d.get("staff", null))
	s.hr = HrBoard.from_dict(d.get("hr", null))
	for k: String in RESERVED:
		var v: Variant = d.get(k, null)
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


static func _clean_haul(h: Dictionary) -> Dictionary:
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


static func _clean_piles(raw: Variant) -> Array:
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


static func _clean_pairs(raw: Variant, second_float: bool, limit: int) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for e: Variant in raw as Array:
		var n: PackedFloat64Array = HandFelled.numbers(e, 2)
		if n.is_empty():
			continue
		out.append([int(n[0]), n[1]] if second_float else [int(n[0]), int(n[1])])
	return out.slice(maxi(out.size() - limit, 0)) if out.size() > limit else out


static func _clean_plantation(p: Dictionary) -> Dictionary:
	var lots: Array = []
	var raw: Variant = p.get("lots", [])
	if typeof(raw) == TYPE_ARRAY:
		for e: Variant in raw as Array:
			var n: PackedFloat64Array = HandFelled.numbers(e, 3)
			var a: Array = e if typeof(e) == TYPE_ARRAY else []
			if n.is_empty() or a.size() < 5 or lots.size() >= MAX_LOTS:
				continue
			var q: int = 1000
			if a.size() > 5 and _number(a[5]) != null:
				q = clampi(int(_number(a[5]) as float), 1, 1000)
			lots.append(
				[int(n[0]), int(n[1]), int(n[2]), GameState._str(a[3]), GameState._str(a[4]), q]
			)
	var staff: Dictionary = {}
	var rs: Variant = p.get("staff", {})
	if typeof(rs) == TYPE_DICTIONARY:
		for id: Variant in rs as Dictionary:
			if typeof(id) == TYPE_STRING:
				staff[id] = mini(GameState._int(rs as Dictionary, id, 0), MAX_CREW)
	var raw_auto: Variant = p.get("auto", false)
	var auto: bool = typeof(raw_auto) == TYPE_BOOL and raw_auto as bool
	return {
		"lots": lots,
		"soil": p.get("soil", {}),
		"staff": staff,
		"auto": auto,
		"planted": GameState._int(p, "planted", 0),
		"harvested": GameState._int(p, "harvested", 0),
		"earned": GameState._num(p, "earned"),
	}

class_name ProgressState
extends RefCounted
## Fortschritts-Blöcke des Spielstands v7 (M5.8 Teil B1, `docs/FORTSCHRITT.md` 10.1): Titel
## (Konzernstufe), Händler-Besitz des Konzerns und die für spätere Teile reservierten Blöcke.
## Reine Daten, keine Logik außer (De-)Serialisierung (Topf Konzern/Welt).
##
## Reserviert (in B1 leer angelegt und unverändert durchgereicht, damit Fortschritt und Werk
## gemeinsam auf v7 heben, `docs/HOLZWIRTSCHAFT.md` 9.7): `haul` und `piles` (Holzlogistik,
## B2), `forest` (Front-Zeitleiste, Verrotten, B2), `plantation` (B2), `staff` und
## `disturbances` (Personal und Gegenwind, M6).

## Reservierte Blöcke und ihr leerer Anfangswert.
const RESERVED: Dictionary[String, Variant] = {
	"haul":
	{
		"crews": {},
		"backlog_st": 0.0,
		"backlog_value": 0.0,
		"delivered_st": 0.0,
		"subcontracted_value": 0.0,
	},
	"piles": [],
	"forest": {"front_log": [], "rot_hand": []},
	"plantation": {"lots": [], "staff": {}, "auto": false, "planted": 0, "harvested": 0},
	"staff": {},
	"disturbances": {},
}

## Titel (Konzernstufe, sinkt nie).
var rank: int = 0
## Händler-Artikel im Konzernbesitz (Ausrüstung mit scope = company), in Kaufreihenfolge.
var owned: PackedStringArray = []
## Spielstand-Version, aus der migriert wurde und deren Schritte noch Spieldaten brauchen
## (0 = nichts offen; [method GameState.sanitize] erledigt sie, [Migration7]).
var migrated_from: int = 0
## Erstattung der Migration (zählt nicht zum Lebensumsatz; für den Ticker, nicht gespeichert).
var refund_now: float = 0.0
## Reservierte Blöcke (roh).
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
	var out: Dictionary = {
		"company": {"rank": rank},
		"progress": {"owned": Array(owned), "migrated_from": migrated_from},
	}
	for k: String in RESERVED:
		out[k] = _copy(blocks[k])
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
	s.refund_now = GameState._num(pr, "refund")
	for k: String in RESERVED:
		var v: Variant = d.get(k, null)
		if typeof(v) == typeof(RESERVED[k]):
			s.blocks[k] = _like(RESERVED[k], v)
	return s


## [param v] mit den Zahl-Typen der Vorlage [param tpl] (JSON liest jede Zahl als float; damit
## der Rundlauf den Digest nicht ändert): Felder der Vorlage behalten float, alles Unbekannte
## wird wie in [method GameState._ints] auf ganze Zahlen gebracht.
static func _like(tpl: Variant, v: Variant) -> Variant:
	if typeof(tpl) == TYPE_FLOAT and (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT):
		var f: float = v
		return f
	if typeof(tpl) == TYPE_DICTIONARY and typeof(v) == TYPE_DICTIONARY:
		var t: Dictionary = tpl
		var out: Dictionary = {}
		for key: Variant in v as Dictionary:
			var e: Variant = (v as Dictionary)[key]
			out[key] = _like(t[key], e) if t.has(key) else GameState._ints(e)
		return out
	return GameState._ints(v)

class_name DefsUpper
extends RefCounted
## Daten des 1. Obergeschosses (Abschnitt `base.upper`, `docs/PLAN_BASIS.md` Abschnitt 9): Lage von
## Geschoss, Treppe, Balkon samt Pause-Bonus und die Vorbereitung des Fahrstuhls. Das Geschoss
## selbst ist ein Raum mit `storey` 1 in `base.rooms` (Freischalten wie jeder Raum, Tür-Hinweis
## an der Treppe). Fehlt der Abschnitt (kleine Test-Daten), gibt es kein Obergeschoss. Reine Logik.

const KEYS: PackedStringArray = [
	"room", "host_room", "floor_m", "slab_m", "stairs", "balcony", "lift"
]
const STAIRS_KEYS: PackedStringArray = ["x0", "x1", "z_foot", "steps", "tread_m"]
const BALCONY_KEYS: PackedStringArray = [
	"rect_m", "dwell_s", "buff", "buff_s", "cooldown_s", "margin_m"
]
const LIFT_KEYS: PackedStringArray = ["id", "price", "requires", "enabled", "shaft_m"]
const MAX_STEPS: int = 40


## Gerade Treppe im Flur: Breite in x, Fuß bei [member z_foot], steigt nach -z (zur Südwand).
class StairsDef:
	extends RefCounted
	var x0: float = 40.9
	var x1: float = 42.9
	var z_foot: float = 11.0
	var steps: int = 18
	var tread_m: float = 0.265


## Balkon vor der Fensterfront (Weltrechteck in m) und der Pause-Bonus „Frischluft“.
class BalconyDef:
	extends RefCounted
	var rect: Rect2 = Rect2()
	## So lange (s) muss der Spieler auf dem Balkon stehen, bis die Pause zählt.
	var dwell_s: float = 6.0
	## Buff aus `progress.buffs` und seine Dauer (s).
	var buff: String = ""
	var buff_s: float = 240.0
	## Abklingzeit (s) je Spieler, gerechnet ab der letzten Pause.
	var cooldown_s: float = 900.0
	## Rand (m), um den das Rechteck für die Prüfung der Lage wächst (Körperradius).
	var margin_m: float = 0.2


## Fahrstuhl (späteres Upgrade): nur Eintrag und Platzhalterschacht, `enabled` bleibt false.
class LiftDef:
	extends RefCounted
	var id: String = "lift"
	var price: float = 0.0
	var requires: PackedStringArray = []
	var enabled: bool = false
	## Schacht im Obergeschoss (Weltrechteck in m).
	var shaft: Rect2 = Rect2()


class UpperDef:
	extends RefCounted
	## Raum-ID des Obergeschosses und der Raum darunter, in dem die Treppe steht.
	var room: String = "upper"
	var host_room: String = "foyer"
	## Oberkante des Obergeschoss-Bodens über dem Boden (m) und Dicke der Decke (m).
	var floor_m: float = 3.7
	var slab_m: float = 0.3
	var stairs: StairsDef = StairsDef.new()
	var balcony: BalconyDef = BalconyDef.new()
	var lift: LiftDef = LiftDef.new()

	## Höhe einer Stufe (m).
	func rise_m() -> float:
		return floor_m / float(maxi(stairs.steps, 1))

	## Treppenlauf im Grundriss: x0..x1 und vom Kopf (z_foot minus Lauf) bis zum Fuß.
	func stair_rect() -> Rect2:
		var run: float = float(stairs.steps) * stairs.tread_m
		return Rect2(Vector2(stairs.x0, stairs.z_foot - run), Vector2(stairs.x1 - stairs.x0, run))


static func parse(d: Defs, b: Dictionary, out: DefsBase.BaseDef) -> void:
	if not b.has("upper"):
		return
	var u: Dictionary = d._req_dict(b, "upper", "base")
	d._check_keys(u, KEYS, "base.upper")
	var o: UpperDef = UpperDef.new()
	o.room = d._opt_str(u, "room", "base.upper", o.room)
	o.host_room = d._opt_str(u, "host_room", "base.upper", o.host_room)
	o.floor_m = d._opt_num(u, "floor_m", "base.upper", o.floor_m)
	o.slab_m = d._opt_num(u, "slab_m", "base.upper", o.slab_m)
	if u.has("stairs"):
		var s: Dictionary = d._req_dict(u, "stairs", "base.upper")
		d._check_keys(s, STAIRS_KEYS, "base.upper.stairs")
		o.stairs.x0 = d._opt_num(s, "x0", "base.upper.stairs", o.stairs.x0)
		o.stairs.x1 = d._opt_num(s, "x1", "base.upper.stairs", o.stairs.x1)
		o.stairs.z_foot = d._opt_num(s, "z_foot", "base.upper.stairs", o.stairs.z_foot)
		o.stairs.steps = d._opt_int(s, "steps", "base.upper.stairs", o.stairs.steps)
		o.stairs.tread_m = d._opt_num(s, "tread_m", "base.upper.stairs", o.stairs.tread_m)
	if u.has("balcony"):
		_parse_balcony(d, d._req_dict(u, "balcony", "base.upper"), o.balcony)
	if u.has("lift"):
		_parse_lift(d, d._req_dict(u, "lift", "base.upper"), o.lift)
	out.upper = o


static func _parse_balcony(d: Defs, c: Dictionary, o: BalconyDef) -> void:
	var p: String = "base.upper.balcony"
	d._check_keys(c, BALCONY_KEYS, p)
	o.rect = _rect_m(d, c, "rect_m", p)
	o.dwell_s = d._opt_num(c, "dwell_s", p, o.dwell_s)
	o.buff = d._opt_str(c, "buff", p, o.buff)
	o.buff_s = d._opt_num(c, "buff_s", p, o.buff_s)
	o.cooldown_s = d._opt_num(c, "cooldown_s", p, o.cooldown_s)
	o.margin_m = d._opt_num(c, "margin_m", p, o.margin_m)


static func _parse_lift(d: Defs, c: Dictionary, o: LiftDef) -> void:
	var p: String = "base.upper.lift"
	d._check_keys(c, LIFT_KEYS, p)
	o.id = d._opt_str(c, "id", p, o.id)
	o.price = d._opt_num(c, "price", p, o.price)
	o.enabled = d._opt_bool(c, "enabled", p, false)
	o.requires = DefsBase._ids(d, c, "requires", p)
	o.shaft = _rect_m(d, c, "shaft_m", p)


## Rechteck [x, z, breite, tiefe] in Metern.
static func _rect_m(d: Defs, e: Dictionary, key: String, p: String) -> Rect2:
	var v: Variant = e.get(key, null)
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != 4:
		d._err("%s.%s" % [p, key], "[x, z, breite, tiefe] in m erwartet")
		return Rect2()
	var n: Array[float] = []
	for x: Variant in v as Array:
		if typeof(x) != TYPE_FLOAT and typeof(x) != TYPE_INT:
			d._err("%s.%s" % [p, key], "nur Zahlen")
			return Rect2()
		var f: float = x
		n.append(f)
	return Rect2(n[0], n[1], n[2], n[3])


static func validate(d: Defs) -> void:
	var u: UpperDef = d.base.upper
	if u == null:
		return
	var p: String = "base.upper"
	var room: DefsBase.RoomDef = d.base.room(u.room)
	if room == null or room.storey < 1:
		d._err(p + ".room", "Raum '%s' fehlt oder liegt nicht im Obergeschoss" % u.room)
	var host: DefsBase.RoomDef = d.base.room(u.host_room)
	if host == null or host.storey != 0:
		d._err(p + ".host_room", "Raum '%s' fehlt oder liegt nicht im Erdgeschoss" % u.host_room)
	d._in_range(u.floor_m, 3.0, 12.0, p + ".floor_m")
	d._in_range(u.slab_m, 0.1, 1.0, p + ".slab_m")
	if host != null and u.floor_m - u.slab_m < float(host.height_cm) * 0.01 - 0.001:
		d._err(p + ".floor_m", "Boden liegt unter der Decke des Raums darunter")
	var s: StairsDef = u.stairs
	d._in_range(float(s.steps), 4.0, float(MAX_STEPS), p + ".stairs.steps")
	d._in_range(s.tread_m, 0.2, 0.5, p + ".stairs.tread_m")
	if s.x1 - s.x0 < 0.9:
		d._err(p + ".stairs", "Treppe braucht mindestens 0,9 m Breite")
	if u.rise_m() > 0.3:
		d._err(p + ".stairs", "Stufenhöhe über 0,3 m (Schrittweite des Spielers)")
	var b: BalconyDef = u.balcony
	if b.rect.size.x <= 0.0 or b.rect.size.y <= 0.0:
		d._err(p + ".balcony.rect_m", "Balkonfläche fehlt")
	d._in_range(b.dwell_s, 0.5, 120.0, p + ".balcony.dwell_s")
	d._in_range(b.buff_s, 1.0, 3600.0, p + ".balcony.buff_s")
	d._at_least(b.cooldown_s, b.buff_s, p + ".balcony.cooldown_s")
	if b.buff != "" and d.progress.buff(b.buff) == null:
		d._err(p + ".balcony.buff", "unbekannter Buff '%s'" % b.buff)
	d._at_least(u.lift.price, 0.0, p + ".lift.price")
	for rid: String in u.lift.requires:
		if d.base.room(rid) == null:
			d._err(p + ".lift.requires", "unbekannter Raum '%s'" % rid)

class_name DefsBase
extends RefCounted
## Daten der Basis (Paket B4, `docs/PLAN_BASIS.md` 4.4): Abschnitt `base` von balance.json mit
## Räumen (Rechteck im 2-m-Raster, Deckenhöhe, Freischaltung, feste Teile), Türen (Felder in der
## Wand zwischen zwei Räumen) und Ausbaustufen der Optik. Fehlt der Abschnitt (kleine Test-Daten),
## ist die Basis leer; [BaseRooms] erlaubt dann kein Bauen. Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"start_room",
	"hand_room",
	"start_stage",
	"enforce_rooms",
	"rooms",
	"doors",
	"stages",
	"hand",
	"hand_stations",
	"station_reach_m",
	"upper",
]
const ROOM_KEYS: PackedStringArray = [
	"id", "name_key", "rect", "height_m", "unlock", "fixed", "look", "storey"
]
## Bekannte Raum-Looks (eigene Verkleidung je Startraum, [RoomLook]); "" = Kit der Ausbaustufe.
const LOOKS: PackedStringArray = ["", "foyer", "intake", "workshop", "gym"]
const UNLOCK_KEYS: PackedStringArray = ["price", "requires"]
const FIXED_KEYS: PackedStringArray = ["id", "rect"]
const DOOR_KEYS: PackedStringArray = ["id", "rooms", "axis", "cells"]
const STAGE_KEYS: PackedStringArray = ["id", "name_key", "price", "requires_rooms", "look"]
const MAX_ROOMS: int = 32
const MAX_STAGES: int = 16
const MAX_DOOR_CELLS: int = 8
## Deckenhöhe in Metern (Grenzen der Daten).
const HEIGHT_MIN_M: float = 3.0
const HEIGHT_MAX_M: float = 40.0


## Festes Teil eines Raums (Schacht, Teleporter, Kartentisch ...): sperrt sein Rechteck.
class FixedDef:
	extends RefCounted
	var id: String = ""
	var rect: Rect2i = Rect2i()


## Ein Raum der Basis.
class RoomDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	## Felder (cx, cz) und Größe im Raster des Werks ([FactoryMap]).
	var rect: Rect2i = Rect2i()
	var height_cm: int = 0
	## Freischalt-Preis ($) und Räume, die schon offen sein müssen.
	var price: float = 0.0
	var requires: PackedStringArray = []
	var fixed: Array[FixedDef] = []
	## Eigene Optik des Raums (Material, Decke, Licht; siehe [constant LOOKS]).
	var look: String = ""
	## Geschoss: 0 = Erdgeschoss (Werk, Bauland), 1 = Obergeschoss ([DefsUpper]). Räume über dem
	## Erdgeschoss liegen im Raster über anderen Räumen und zählen nicht für Bauland und Feldsuche.
	var storey: int = 0
	## Loch in der Decke (Weltrechteck in m), z. B. für die Treppe nach oben; leer = geschlossen.
	var ceiling_hole: Rect2 = Rect2()


## Tür in der Wand zwischen zwei Räumen. [member axis]: Richtung des Durchgangs (1, 0) = in x,
## (0, 1) = in z; Bänder dürfen die Türfelder nur gerade in dieser Richtung kreuzen.
class DoorDef:
	extends RefCounted
	var id: String = ""
	var room_a: String = ""
	var room_b: String = ""
	var axis: Vector2i = Vector2i(1, 0)
	var cells: Array[Vector2i] = []
	## true: verbindet zwei Geschosse (Treppe); keine Wandtür, nur der Hinweis am Treppenfuß.
	var vertical: bool = false


## Ausbaustufe der Optik (Bruchbude ... Hightech).
class StageDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var price: float = 0.0
	var requires_rooms: PackedStringArray = []
	var look: String = ""


class BaseDef:
	extends RefCounted
	var start_room: String = BaseState.START_ROOM
	## Raum der Hand-Stationen (Werkstatt); leer = Start-Raum.
	var hand_room: String = ""
	var start_stage: int = BaseState.START_STAGE
	## true: gebaut wird nur in freigeschalteten Räumen ([RoomBuildArea]); false: offene, flache
	## Fläche (kleine Test-Daten; das Spiel setzt ab Paket B8 immer true).
	var enforce_rooms: bool = false
	## Wie weit (m) neben dem Rechteck eines festen Teils (Kartentisch, Werkzeugstand, Gym,
	## Teleporter) der Spieler stehen darf, damit E und Käufe gehen (Paket B9, [BaseLayout]).
	var station_reach_m: float = 3.5
	var rooms: Array[RoomDef] = []
	var doors: Array[DoorDef] = []
	var stages: Array[StageDef] = []
	## Hand-Stationen und ihre Regeln (Paket B5, [DefsHandStations]).
	var hand: DefsHandStations.HandStationsDef = DefsHandStations.HandStationsDef.new()
	## Kasino-Regeln (Abschnitt `casino`, [DefsCasino]); ohne Abschnitt abgeschaltet.
	var casino: DefsCasino.CasinoDef = DefsCasino.CasinoDef.new()
	## Obergeschoss, Treppe, Balkon ([DefsUpper]); null ohne Abschnitt `base.upper`.
	var upper: DefsUpper.UpperDef = null

	func room(id: String) -> RoomDef:
		for r: RoomDef in rooms:
			if r.id == id:
				return r
		return null

	## Raum der Hand-Stationen (Werkstatt, sonst der Start-Raum).
	func hand_room_def() -> RoomDef:
		var r: RoomDef = room(hand_room) if hand_room != "" else null
		return r if r != null else room(start_room)

	func stage(n: int) -> StageDef:
		return stages[n - 1] if n >= 1 and n <= stages.size() else null


static func parse(d: Defs, data: Dictionary) -> void:
	if not data.has("base"):
		return
	var b: Dictionary = d._req_dict(data, "base", "")
	d._check_keys(b, KEYS, "base")
	var out: BaseDef = BaseDef.new()
	out.start_room = d._opt_str(b, "start_room", "base", BaseState.START_ROOM)
	out.hand_room = d._opt_str(b, "hand_room", "base", "")
	out.start_stage = d._opt_int(b, "start_stage", "base", BaseState.START_STAGE)
	out.enforce_rooms = d._opt_bool(b, "enforce_rooms", "base", false)
	out.station_reach_m = d._opt_num(b, "station_reach_m", "base", 3.5)
	for e: Dictionary in d._req_list(b, "rooms", "base"):
		out.rooms.append(_parse_room(d, e, "base.rooms[%d]" % out.rooms.size()))
	for e: Dictionary in d._opt_list(b, "doors", "base"):
		out.doors.append(_parse_door(d, e, "base.doors[%d]" % out.doors.size()))
	for e: Dictionary in d._opt_list(b, "stages", "base"):
		out.stages.append(_parse_stage(d, e, "base.stages[%d]" % out.stages.size()))
	for o: DoorDef in out.doors:
		var ra: RoomDef = out.room(o.room_a)
		var rb: RoomDef = out.room(o.room_b)
		o.vertical = ra != null and rb != null and ra.storey != rb.storey
	DefsHandStations.parse(d, b, out)
	DefsUpper.parse(d, b, out)
	if out.upper != null:
		var host: RoomDef = out.room(out.upper.host_room)
		if host != null:
			var hole: Rect2 = out.upper.stair_rect()
			host.ceiling_hole = hole
	out.casino = DefsCasino.parse(d, data)
	d.base = out


static func _parse_room(d: Defs, e: Dictionary, p: String) -> RoomDef:
	d._check_keys(e, ROOM_KEYS, p)
	var r: RoomDef = RoomDef.new()
	r.id = d._req_id(e, p)
	r.name_key = d._req_key(e, "name_key", p)
	r.rect = _rect(d, e, "rect", p)
	r.height_cm = roundi(d._req_num(e, "height_m", p) * 100.0)
	r.look = d._opt_str(e, "look", p, "")
	r.storey = d._opt_int(e, "storey", p, 0)
	if e.has("unlock"):
		var u: Dictionary = d._req_dict(e, "unlock", p)
		d._check_keys(u, UNLOCK_KEYS, p + ".unlock")
		r.price = d._opt_num(u, "price", p + ".unlock", 0.0)
		r.requires = _ids(d, u, "requires", p + ".unlock")
	for f: Dictionary in d._opt_list(e, "fixed", p):
		var fp: String = "%s.fixed[%d]" % [p, r.fixed.size()]
		d._check_keys(f, FIXED_KEYS, fp)
		var fx: FixedDef = FixedDef.new()
		fx.id = d._req_id(f, fp)
		fx.rect = _rect(d, f, "rect", fp)
		r.fixed.append(fx)
	return r


static func _parse_door(d: Defs, e: Dictionary, p: String) -> DoorDef:
	d._check_keys(e, DOOR_KEYS, p)
	var o: DoorDef = DoorDef.new()
	o.id = d._req_id(e, p)
	var rs: PackedStringArray = _ids(d, e, "rooms", p)
	if rs.size() == 2:
		o.room_a = rs[0]
		o.room_b = rs[1]
	else:
		d._err(p + ".rooms", "genau zwei Räume nötig")
	var ax: String = d._req_str(e, "axis", p)
	if ax == "x":
		o.axis = Vector2i(1, 0)
	elif ax == "z":
		o.axis = Vector2i(0, 1)
	else:
		d._err(p + ".axis", "'x' oder 'z' erwartet")
	var cl: Variant = e.get("cells", null)
	if typeof(cl) != TYPE_ARRAY or (cl as Array).is_empty():
		d._err(p + ".cells", "Liste von [cx, cz] nötig")
		return o
	for c: Variant in cl as Array:
		var v: Variant = _int_pair(c)
		if v == null:
			d._err(p + ".cells", "jeder Eintrag muss [cx, cz] sein")
		else:
			o.cells.append(v as Vector2i)
	return o


static func _parse_stage(d: Defs, e: Dictionary, p: String) -> StageDef:
	d._check_keys(e, STAGE_KEYS, p)
	var s: StageDef = StageDef.new()
	s.id = d._req_id(e, p)
	s.name_key = d._req_key(e, "name_key", p)
	s.price = d._opt_num(e, "price", p, 0.0)
	s.requires_rooms = _ids(d, e, "requires_rooms", p)
	s.look = d._req_str(e, "look", p)
	return s


## Rechteck [cx, cz, breite, tiefe] in Feldern.
static func _rect(d: Defs, e: Dictionary, key: String, p: String) -> Rect2i:
	var v: Variant = e.get(key, null)
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != 4:
		d._err("%s.%s" % [p, key], "[cx, cz, breite, tiefe] erwartet")
		return Rect2i()
	var n: Array[int] = []
	for x: Variant in v as Array:
		if typeof(x) == TYPE_FLOAT and is_equal_approx(x as float, roundf(x as float)):
			n.append(roundi(x as float))
		elif typeof(x) == TYPE_INT:
			n.append(x as int)
		else:
			d._err("%s.%s" % [p, key], "nur ganze Zahlen")
			return Rect2i()
	return Rect2i(n[0], n[1], n[2], n[3])


static func _int_pair(c: Variant) -> Variant:
	if typeof(c) != TYPE_ARRAY or (c as Array).size() != 2:
		return null
	var a: Array = c
	for x: Variant in a:
		if typeof(x) != TYPE_INT and typeof(x) != TYPE_FLOAT:
			return null
	return Vector2i(roundi(a[0] as float), roundi(a[1] as float))


static func _ids(d: Defs, e: Dictionary, key: String, p: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var v: Variant = e.get(key, [])
	if typeof(v) != TYPE_ARRAY:
		d._err("%s.%s" % [p, key], "muss eine Liste von IDs sein")
		return out
	for x: Variant in v as Array:
		if typeof(x) != TYPE_STRING:
			d._err("%s.%s" % [p, key], "nur IDs (Text)")
		else:
			out.append(x as String)
	return out


## Wertebereiche und Querverweise (Räume überlappen nicht, Türen liegen in der Wand).
static func validate(d: Defs) -> void:
	var b: BaseDef = d.base
	d._in_range(b.station_reach_m, 0.5, 12.0, "base.station_reach_m")
	DefsHandStations.validate(d)
	DefsCasino.validate(d)
	if b.rooms.is_empty():
		return
	DefsUpper.validate(d)
	if b.rooms.size() > MAX_ROOMS or b.stages.size() > MAX_STAGES:
		d._err("base", "zu viele Räume (%d) oder Stufen (%d)" % [MAX_ROOMS, MAX_STAGES])
	var ids: Dictionary[String, String] = {}
	for i: int in b.rooms.size():
		_validate_room(d, b, i, ids)
	if b.room(b.start_room) == null:
		d._err("base.start_room", "unbekannter Raum '%s'" % b.start_room)
	elif b.room(b.start_room).price > 0.0:
		d._err("base.start_room", "der Start-Raum ist gratis (unlock.price 0)")
	if b.hand_room != "" and b.room(b.hand_room) == null:
		d._err("base.hand_room", "unbekannter Raum '%s'" % b.hand_room)
	if b.start_stage < 1 or b.start_stage > maxi(b.stages.size(), 1):
		d._err("base.start_stage", "ausserhalb der Stufen")
	var door_ids: Dictionary[String, String] = {}
	for i: int in b.doors.size():
		_validate_door(d, b, i, door_ids)
	var stage_ids: Dictionary[String, String] = {}
	for i: int in b.stages.size():
		var p: String = "base.stages[%d]" % i
		d._unique(b.stages[i].id, p, stage_ids)
		d._at_least(b.stages[i].price, 0.0, p + ".price")
		for rid: String in b.stages[i].requires_rooms:
			if b.room(rid) == null:
				d._err(p + ".requires_rooms", "unbekannter Raum '%s'" % rid)


static func _validate_room(d: Defs, b: BaseDef, i: int, ids: Dictionary[String, String]) -> void:
	var r: RoomDef = b.rooms[i]
	var p: String = "base.rooms[%d]" % i
	d._unique(r.id, p, ids)
	d._at_least(r.price, 0.0, p + ".unlock.price")
	d._in_range(float(r.height_cm) / 100.0, HEIGHT_MIN_M, HEIGHT_MAX_M, p + ".height_m")
	if not LOOKS.has(r.look):
		d._err(p + ".look", "unbekannter Look '%s'" % r.look)
	if r.rect.size.x < 1 or r.rect.size.y < 1:
		d._err(p + ".rect", "Breite und Tiefe müssen >= 1 sein")
	for rid: String in r.requires:
		if rid == r.id or b.room(rid) == null:
			d._err(p + ".unlock.requires", "unbekannter oder eigener Raum '%s'" % rid)
	d._in_range(float(r.storey), 0.0, 3.0, p + ".storey")
	for j: int in i:
		var o: RoomDef = b.rooms[j]
		# Eine Zelle Wand bleibt zwischen Räumen im selben Geschoss frei.
		if o.storey == r.storey and r.rect.grow(1).intersects(o.rect):
			d._err(p + ".rect", "überlappt oder berührt Raum '%s' (Wand fehlt)" % o.id)
	for f: FixedDef in r.fixed:
		if not r.rect.encloses(f.rect) or f.rect.size.x < 1 or f.rect.size.y < 1:
			d._err(p + ".fixed", "'%s' liegt nicht im Raum" % f.id)


static func _validate_door(d: Defs, b: BaseDef, i: int, ids: Dictionary[String, String]) -> void:
	var o: DoorDef = b.doors[i]
	var p: String = "base.doors[%d]" % i
	d._unique(o.id, p, ids)
	var ra: RoomDef = b.room(o.room_a)
	var rb: RoomDef = b.room(o.room_b)
	if ra == null or rb == null or o.room_a == o.room_b:
		d._err(p + ".rooms", "zwei verschiedene bekannte Räume nötig")
		return
	if o.cells.is_empty() or o.cells.size() > MAX_DOOR_CELLS:
		d._err(p + ".cells", "1 bis %d Felder nötig" % MAX_DOOR_CELLS)
	if ra.storey != rb.storey:
		# Treppe zwischen den Geschossen: die Felder liegen im unteren Raum (Hinweis am Treppenfuß).
		var low: RoomDef = ra if ra.storey < rb.storey else rb
		for c2: Vector2i in o.cells:
			if not low.rect.has_point(c2):
				d._err(p + ".cells", "Feld (%d, %d) liegt nicht im unteren Raum" % [c2.x, c2.y])
		return
	for c: Vector2i in o.cells:
		# Ein Türfeld liegt in der Wand: seine Nachbarn in Durchgangsrichtung gehören je einem
		# der beiden Räume, es selbst gehört keinem.
		var before: Vector2i = c - o.axis
		var after: Vector2i = c + o.axis
		var inside: bool = ra.rect.has_point(c) or rb.rect.has_point(c)
		var ok: bool = (
			(ra.rect.has_point(before) and rb.rect.has_point(after))
			or (rb.rect.has_point(before) and ra.rect.has_point(after))
		)
		if inside or not ok:
			d._err(
				p + ".cells",
				"Feld (%d, %d) liegt nicht in der Wand zwischen den Räumen" % [c.x, c.y]
			)

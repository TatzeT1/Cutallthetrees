class_name FactoryMap
extends RefCounted
## Teile des Werks im weltweiten 2-m-Raster (M5.9 Teil 1, Paket A; Konzept
## `docs/HOLZWIRTSCHAFT.md` 7.1, 9.1, 9.7): jedes Teil hat eine feste ID ([member next_id] zählt
## im Spielstand, nie wiederverwendet), Weltfeld (cx, cz) = ⌊x/2⌋, ⌊z/2⌋, Ebene, Drehung,
## Rezept, Bandstufe, Schichtmodell und Sortierfilter. Daten aus [DefsFactory3].
##
## Ein Teil steht mit seiner kleinsten Zelle (cx, cz) auf Ebene lvl; Drehung rot = 0 … 3 in
## 90°-Schritten gegen den Uhrzeigersinn (Front +Y = +z). Ebenen: 0 = Gelände, 1 = Fundament
## (+1 m), danach je Etage +5 m ([method DefsFactory3.Factory3Def.level_height_cm]). Ein Fundament
## ([constant DefsFactory3.KIND_FOUNDATION], 2 × 2 an geraden Koordinaten) mit lvl = n trägt die
## Ebene n (Teil 6 baut es aus); Teile auf Ebene n ≥ 1 brauchen ein Fundament auf jedem Feld.
##
## Deterministisch: Iteration nur über [method ids] (aufsteigend); Dictionaries dienen nur dem
## Nachschlagen. Alles ganzzahlig. Reine Logik ohne Nodes. Der Chunk-Index fasst
## [member DefsFactory3.Factory3Def.chunk_cells] × chunk_cells Felder zusammen.

## Gründe, warum ein Teil nicht gesetzt werden kann ([method can_place]).
const OK: String = ""
const OCCUPIED: String = "occupied"
const NO_LAND: String = "no_land"
const UNEVEN: String = "uneven"
const LIMIT: String = "limit"
const LOCKED: String = "locked"
## Basis (Paket B4): das Teil ragt über die Decke des Raums bzw. durch eine Tür darf nur ein gerades
## Band in Durchgangsrichtung.
const CEILING: String = "ceiling"
const DOOR: String = "door"
const TOO_EXPENSIVE: String = "too_expensive"
## Unbekannter Typ, ungültige Drehung/Ebene/Stufe/Rezept/Schicht/Filter oder Fundament-Ausrichtung.
const INVALID: String = "invalid"
## Größte Feldkoordinate (Schutz vor absurden Werten aus Spielständen und Befehlen).
const COORD_MAX: int = 1000000
## Anzahl der Filter einer Sortierweiche (Ausgänge links, geradeaus, rechts).
const FILTER_COUNT: int = 3
## Höchstzahl der Güter in einem Filter.
const FILTER_GOODS_MAX: int = 4
## Marker für "keine gültige Ganzzahl" bei [method as_int].
const BAD_INT: int = -2147483648

## Zählt jede Änderung (Darstellung, Cache, Netz).
var rev: int = 0
## Nächste freie ID.
var next_id: int = 1
## Teile, die [method from_dict] bzw. [method sanitize] verworfen hat (zum Erstatten).
var dropped: Array[Part] = []
## Feste Teile des Raums (Schacht, [BaseFixed]): nur zur Laufzeit, nicht im Spielstand; sie lassen
## sich nicht abreißen.
var fixed_ids: Dictionary[int, bool] = {}

var _fd: DefsFactory3.Factory3Def
var _parts: Dictionary[int, Part] = {}
var _ids: PackedInt32Array = []
var _occ: Dictionary[Vector3i, int] = {}
var _floor: Dictionary[Vector3i, int] = {}
## Geländer an Fundamentkanten: (cx, cz, Ebene, Drehung) -> ID (belegen keine Felder).
var _edge: Dictionary[Vector4i, int] = {}
var _chunks: Dictionary[Vector2i, PackedInt32Array] = {}
var _by_type: Dictionary[String, int] = {}
var _by_group: Dictionary[String, int] = {}
## Halte-Graph der Platten und Rampen ([FactoryStack.Graph]), lazy; null = noch nicht gebaut.
var _stack: FactoryStack.Graph = null


## Ein Teil im Werk.
class Part:
	extends RefCounted
	var id: int = 0
	var type: String = ""
	var cx: int = 0
	var cz: int = 0
	var lvl: int = 0
	var rot: int = 0
	var recipe: String = ""
	## Bandstufe (Bänder 1 … 4, sonst 1).
	var mk: int = 1
	## Schichtmodell in Prozent (100 = Normalbetrieb).
	var shift: int = 100
	## Sortierweiche: je Ausgang (links, geradeaus, rechts) ein Filter: "" = nichts,
	## "*" = Rest, "!" = Überlauf, sonst bis zu vier Güter "a|b|c|d".
	var filters: PackedStringArray = []

	static func make(
		p_type: String,
		p_cx: int,
		p_cz: int,
		p_lvl: int = 0,
		p_rot: int = 0,
		p_recipe: String = "",
		p_mk: int = 1,
		p_shift: int = 100
	) -> Part:
		var p: Part = Part.new()
		p.type = p_type
		p.cx = p_cx
		p.cz = p_cz
		p.lvl = p_lvl
		p.rot = p_rot
		p.recipe = p_recipe
		p.mk = p_mk
		p.shift = p_shift
		return p

	func clone() -> Part:
		var p: Part = Part.make(type, cx, cz, lvl, rot, recipe, mk, shift)
		p.id = id
		p.filters = filters.duplicate()
		return p

	func same_as(o: Part) -> bool:
		return (
			o != null
			and id == o.id
			and type == o.type
			and cx == o.cx
			and cz == o.cz
			and lvl == o.lvl
			and rot == o.rot
			and recipe == o.recipe
			and mk == o.mk
			and shift == o.shift
			and filters == o.filters
		)

	## Zeile [id, typ, cx, cz, lvl, rot, rezept, mk, schicht, filter] (Spielstand v7).
	func to_array() -> Array:
		return [id, type, cx, cz, lvl, rot, recipe, mk, shift, ";".join(filters)]

	## Teil aus einer Zeile (9 oder 10 Werte) oder null bei kaputten Daten.
	static func from_array(v: Variant) -> Part:
		if typeof(v) != TYPE_ARRAY:
			return null
		var a: Array = v
		if a.size() != 9 and a.size() != 10:
			return null
		var nums: PackedInt32Array = []
		for i: int in [0, 2, 3, 4, 5, 7, 8]:
			var n: int = FactoryMap.as_int(a[i])
			if n == FactoryMap.BAD_INT:
				return null
			nums.append(n)
		if typeof(a[1]) != TYPE_STRING or typeof(a[6]) != TYPE_STRING:
			return null
		if a.size() == 10 and typeof(a[9]) != TYPE_STRING:
			return null
		var p: Part = Part.new()
		p.id = nums[0]
		p.type = (a[1] as String).left(48)
		p.cx = nums[1]
		p.cz = nums[2]
		p.lvl = nums[3]
		p.rot = nums[4]
		p.recipe = (a[6] as String).left(48)
		p.mk = nums[5]
		p.shift = nums[6]
		if a.size() == 10 and (a[9] as String) != "":
			p.filters = (a[9] as String).left(512).split(";")
		return p


## Was der Aufrufer über das Gelände weiß (Core bleibt ohne Welt-Abhängigkeit, testbar mit
## Lambdas): [member is_clear] (cx, cz) -> bool = Bauland; [member height] (cx, cz) -> int =
## Geländehöhe am Feldmittelpunkt in cm; [member unlocked] (type, mk) -> bool;
## [member affordable] (type) -> bool für den nächsten Stückpreis; [member recipe_open] (recipe)
## -> bool für das Rezept einer Maschine; [member max_lvl] höchste freie Ebene. Ungültige Callables
## gelten als "ja" bzw. "eben".
class LandCtx:
	extends RefCounted
	var is_clear: Callable = Callable()
	var height: Callable = Callable()
	var unlocked: Callable = Callable()
	var affordable: Callable = Callable()
	var recipe_open: Callable = Callable()
	## Höchste freie Ebene (Etagenbau); Standard: alle.
	var max_lvl: int = 99
	## Deckenhöhe (cm) über dem Boden am Feld ([code](cx, cz) -> int[/code]); ≤ 0 oder ungültig =
	## keine Decke (Paket B4, Basis-Räume).
	var ceiling: Callable = Callable()
	## Durchgangsrichtung eines Türfelds ([code](cx, cz) -> Vector2i[/code], (1, 0) = x, (0, 1) = z);
	## [constant Vector2i.ZERO] oder ungültig = keine Tür.
	var door: Callable = Callable()
	## Hält das Objekt am Leben, dessen Methoden die Callables oben sind (ein Callable hält ein
	## [RefCounted] nicht fest); wird beim Kopieren mitgenommen.
	var keep: RefCounted = null

	## Alles Bauland, flach auf [param h_cm], alles freigeschaltet und bezahlbar.
	static func flat(h_cm: int = 0) -> LandCtx:
		var c: LandCtx = LandCtx.new()
		c.is_clear = func(_cx: int, _cz: int) -> bool: return true
		c.height = func(_cx: int, _cz: int) -> int: return h_cm
		return c

	func clear_at(cx: int, cz: int) -> bool:
		if not is_clear.is_valid():
			return true
		var r: bool = is_clear.call(cx, cz)
		return r

	func height_at(cx: int, cz: int) -> int:
		if not height.is_valid():
			return 0
		var h: int = height.call(cx, cz)
		return h

	func ceiling_at(cx: int, cz: int) -> int:
		if not ceiling.is_valid():
			return 0
		var h: int = ceiling.call(cx, cz)
		return h

	func door_at(cx: int, cz: int) -> Vector2i:
		if not door.is_valid():
			return Vector2i.ZERO
		var a: Vector2i = door.call(cx, cz)
		return a

	## Kopie von Boden, Decke und Türen ohne Freischaltung und Preisprüfung.
	func geometry() -> LandCtx:
		var g: LandCtx = LandCtx.flat()
		g.is_clear = is_clear
		g.height = height
		g.ceiling = ceiling
		g.door = door
		g.keep = keep
		return g

	func is_unlocked(type: String, mk: int) -> bool:
		if not unlocked.is_valid():
			return true
		var r: bool = unlocked.call(type, mk)
		return r

	func is_recipe_open(recipe: String) -> bool:
		if not recipe_open.is_valid():
			return true
		var r: bool = recipe_open.call(recipe)
		return r

	func can_afford(type: String) -> bool:
		if not affordable.is_valid():
			return true
		var r: bool = affordable.call(type)
		return r


func _init(fd: DefsFactory3.Factory3Def = null) -> void:
	_fd = fd if fd != null else DefsFactory3.Factory3Def.new()


# --- Geometrie -------------------------------------------------------------------------------


## [param v] um rot × 90° gegen den Uhrzeigersinn gedreht.
static func rotate(v: Vector2i, rot: int) -> Vector2i:
	match posmod(rot, 4):
		1:
			return Vector2i(-v.y, v.x)
		2:
			return Vector2i(-v.x, -v.y)
		3:
			return Vector2i(v.y, -v.x)
	return v


## Grundfläche in Feldern nach der Drehung.
static func rotated_size(def: DefsFactory3.PartDef, rot: int) -> Vector2i:
	return Vector2i(def.size.y, def.size.x) if posmod(rot, 2) == 1 else def.size


## Mittelpunkt der Grundfläche von [param p] in Metern (Weltraster, 1 Feld = 2 m).
static func center_m(def: DefsFactory3.PartDef, p: Part) -> Vector2i:
	var s: Vector2i = rotated_size(def, p.rot)
	return Vector2i(2 * p.cx + s.x, 2 * p.cz + s.y)


## Chunk-Index des Felds (cx, cz) bei [param n] Feldern je Chunk-Kante.
static func chunk_of(cx: int, cz: int, n: int) -> Vector2i:
	var m: int = maxi(n, 1)
	return Vector2i(floori(float(cx) / float(m)), floori(float(cz) / float(m)))


## Ganzzahl aus einem JSON-Wert (Zahl, ganz, endlich, ≤ 1e9) oder [constant BAD_INT].
static func as_int(v: Variant) -> int:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return BAD_INT
	var f: float = v
	if not is_finite(f) or f != floorf(f) or absf(f) > 1.0e9:
		return BAD_INT
	return int(f)


## Felder von [param p]: Fundamente belegen Boden-Zellen (Ebene = getragene Ebene), alles andere
## die Ebenen lvl … lvl + levels − 1. Leer bei unbekanntem Typ.
func cells_of(p: Part) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var def: DefsFactory3.PartDef = _fd.part(p.type)
	if def == null:
		return out
	var s: Vector2i = rotated_size(def, p.rot)
	if def.piece == DefsFactory3.PIECE_RAILING:
		return out
	var levels: int = 1 if def.kind == DefsFactory3.KIND_FOUNDATION else maxi(def.levels, 1)
	for l: int in levels:
		for dz: int in s.y:
			for dx: int in s.x:
				out.append(Vector3i(p.cx + dx, p.cz + dz, p.lvl + l))
	return out


## Höhe der Ebene des Teils in cm über dem Gelände.
func base_height_cm(p: Part) -> int:
	return _fd.level_height_cm(p.lvl)


# --- Abfragen --------------------------------------------------------------------------------


## Teil mit der ID [param id] oder null.
func part(id: int) -> Part:
	return _parts.get(id)


## Teil, das Feld (cx, cz) auf Ebene [param lvl] belegt (ohne Fundamente), oder null.
func part_at(cx: int, cz: int, lvl: int = 0) -> Part:
	return _parts.get(_occ.get(Vector3i(cx, cz, lvl), -1))


## Fundament, das die Ebene [param lvl] über Feld (cx, cz) trägt, oder null.
func floor_at(cx: int, cz: int, lvl: int) -> Part:
	return _parts.get(_floor.get(Vector3i(cx, cz, lvl), -1))


## Geländer auf der Kante (cx, cz, Ebene, Drehung) oder null ([method edge_key]).
func edge_at(key: Vector4i) -> Part:
	return _parts.get(_edge.get(key, -1))


## Geländer, deren Streifen das Feld (cx, cz) auf Ebene [param lvl] berührt (zum Abreißen).
func edges_at_cell(cx: int, cz: int, lvl: int) -> Array[Part]:
	var out: Array[Part] = []
	if _edge.is_empty():
		return out
	for r: int in 4:
		for o: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var e: Part = edge_at(Vector4i(cx + o.x, cz + o.y, lvl, r))
			if e == null or out.has(e):
				continue
			var def: DefsFactory3.PartDef = _fd.part(e.type)
			var s: Vector2i = rotated_size(def, e.rot)
			if cx >= e.cx and cx < e.cx + s.x and cz >= e.cz and cz < e.cz + s.y:
				out.append(e)
	return out


## Schlüssel des Geländers [param p] in der Kantenliste.
static func edge_key(p: Part) -> Vector4i:
	return Vector4i(p.cx, p.cz, p.lvl, posmod(p.rot, 4))


## Anzahl der Geländer.
func edge_count() -> int:
	return _edge.size()


## Alle IDs aufsteigend (Kopie).
func ids() -> PackedInt32Array:
	return _ids.duplicate()


## Alle Teile in ID-Reihenfolge.
func parts_sorted() -> Array[Part]:
	var out: Array[Part] = []
	for id: int in _ids:
		out.append(_parts[id])
	return out


## Teile, die den Chunk ([param ccx], [param ccz]) berühren, nach ID sortiert.
func chunk_parts(ccx: int, ccz: int) -> Array[Part]:
	var out: Array[Part] = []
	var list: PackedInt32Array = _chunks.get(Vector2i(ccx, ccz), PackedInt32Array())
	for id: int in list:
		out.append(_parts[id])
	return out


## Anzahl aller Teile.
func count() -> int:
	return _ids.size()


## Anzahl der Teile vom Typ [param type].
func count_type(type: String) -> int:
	return _by_type.get(type, 0)


## Anzahl der Teile einer Grenzen-Gruppe ("machines", "nodes", "stations", "foundations").
func count_group(group: String) -> int:
	return _by_group.get(group, 0)


## true, wenn auf dem Fundament [param id] etwas steht (Teil auf der getragenen Ebene oder ein
## Fundament darüber).
func has_load(id: int) -> bool:
	var p: Part = part(id)
	if p == null:
		return false
	var def: DefsFactory3.PartDef = _fd.part(p.type)
	if def == null or def.kind != DefsFactory3.KIND_FOUNDATION:
		return false
	for c: Vector3i in cells_of(p):
		if _occ.has(c) or _floor.has(Vector3i(c.x, c.y, c.z + 1)):
			return true
		for r: int in 4:
			if _edge.has(Vector4i(c.x, c.y, c.z, r)):
				return true
	return false


# --- Platzieren ------------------------------------------------------------------------------


## Grund, warum [param p] nicht gesetzt werden kann ("" = geht): [constant INVALID],
## [constant OCCUPIED], [constant NO_LAND], [constant UNEVEN], [constant LOCKED],
## [constant LIMIT], [constant TOO_EXPENSIVE] (in dieser Reihenfolge geprüft).
func can_place(fd: DefsFactory3.Factory3Def, p: Part, land: LandCtx) -> String:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null or _config_problem(fd, def, p) != "":
		return INVALID
	var ctx: LandCtx = land if land != null else LandCtx.flat()
	var why: String = _shape_problem(def, p)
	if why == OK:
		why = _occupancy_problem(def, p, cells_of(p))
	if why == OK:
		why = _land_problem(fd, def, p, ctx)
	if why == OK:
		why = _room_problem(fd, def, p, ctx)
	if why == OK and not ctx.is_unlocked(p.type, p.mk):
		why = LOCKED
	if why == OK and _limit_reached(fd, def):
		why = LIMIT
	if why == OK and not ctx.can_afford(p.type):
		why = TOO_EXPENSIVE
	return why


## Fundament-Ausrichtung (gerade Koordinaten, Ebene ≥ 1) und Koordinatengrenzen.
func _shape_problem(def: DefsFactory3.PartDef, p: Part) -> String:
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		if posmod(p.cx, 2) != 0 or posmod(p.cz, 2) != 0 or p.lvl < 1:
			return INVALID
	elif def.kind == DefsFactory3.KIND_PIECE and not _piece_shape_ok(def, p):
		return INVALID
	if absi(p.cx) > COORD_MAX or absi(p.cz) > COORD_MAX:
		return NO_LAND
	return OK


## Bauteile (Rampe, Treppe, Geländer): Ebene und Ausrichtung zum 4-m-Raster der Fundamente.
func _piece_shape_ok(def: DefsFactory3.PartDef, p: Part) -> bool:
	var ex: bool = posmod(p.cx, 2) == 0
	var ez: bool = posmod(p.cz, 2) == 0
	var ok: bool = false
	match def.piece:
		DefsFactory3.PIECE_RAMP:
			# Ebene 0: Boden; ab Ebene 1 auf dem 4-m-Raster (Rampen an Platten und Rampen).
			ok = p.lvl == 0 or (ex and ez and p.lvl <= _fd.max_level)
		DefsFactory3.PIECE_STAIRS:
			ok = p.lvl == 0
		DefsFactory3.PIECE_STAIRS_TALL:
			ok = ex and ez and p.lvl >= 1 and p.lvl < _fd.max_level
		DefsFactory3.PIECE_RAILING:
			ok = p.lvl >= 1 and _rail_parity_ok(ex, ez, p.rot)
	return ok


## Geländer: Streifen auf der Kante des Fundament-Blocks (Außen-Normale = Front, gedreht).
static func _rail_parity_ok(ex: bool, ez: bool, rot: int) -> bool:
	var ok: bool = ex and ez
	match posmod(rot, 4):
		0:
			ok = ex and not ez
		3:
			ok = not ex and ez
	return ok


## Setzt [param p] (neue ID, Rezept bei Maschinen mit Vorgabe) und gibt die ID zurück; −1, wenn
## der Typ unbekannt ist oder ein Feld schon belegt ist. Prüft weder Bauland noch Grenzen
## ([method can_place] tut das).
func add(p: Part) -> int:
	var def: DefsFactory3.PartDef = _fd.part(p.type)
	if def == null:
		return -1
	if def.piece == DefsFactory3.PIECE_RAILING and _edge.has(edge_key(p)):
		return -1
	for c: Vector3i in cells_of(p):
		if (_floor if def.kind == DefsFactory3.KIND_FOUNDATION else _occ).has(c):
			return -1
	p.id = next_id
	next_id += 1
	if def.is_machine() and p.recipe == "":
		var rs: Array[DefsFactory3.RecipeDef] = _fd.recipes_for(def.id)
		p.recipe = rs[0].id if not rs.is_empty() else ""
	_insert(p, def)
	if _stack != null and FactoryStack.is_node(def):
		FactoryStack.add_node(_fd, self, _stack, p)
	rev += 1
	return p.id


## Entfernt das Teil [param id]; false, wenn es keins gibt. Die ID wird nie wieder vergeben.
func remove(id: int) -> bool:
	var p: Part = _parts.get(id)
	if p == null:
		return false
	_unindex(p)
	if _stack != null:
		FactoryStack.remove_node(_stack, id)
	rev += 1
	return true


## Ändert eine Einstellung: [param key] "recipe" (String), "shift" (int), "mk" (int, Bänder) oder
## "filters" (PackedStringArray, Sortierweiche). false bei ungültigem Wert; ohne Änderung wird
## [member rev] nicht erhöht.
func configure(fd: DefsFactory3.Factory3Def, id: int, key: String, value: Variant) -> bool:
	var p: Part = _parts.get(id)
	var def: DefsFactory3.PartDef = fd.part(p.type) if p != null else null
	if def == null:
		return false
	var trial: Part = p.clone()
	if not _apply_key(trial, key, value) or _config_problem(fd, def, trial) != "":
		return false
	if not trial.same_as(p):
		_stack = null
		p.recipe = trial.recipe
		p.shift = trial.shift
		p.mk = trial.mk
		p.filters = trial.filters
		rev += 1
	return true


## Setzt [param key] auf [param value] in [param trial]; false bei falschem Schlüssel oder Typ.
func _apply_key(trial: Part, key: String, value: Variant) -> bool:
	var t: int = typeof(value)
	if key == "recipe" and t == TYPE_STRING:
		trial.recipe = value
	elif key == "shift" and t == TYPE_INT:
		trial.shift = value
	elif key == "mk" and t == TYPE_INT:
		trial.mk = value
	elif key == "filters" and t == TYPE_PACKED_STRING_ARRAY:
		trial.filters = value
	else:
		return false
	return true


## Entfernt alles (IDs laufen weiter).
func clear() -> void:
	_reset_index()
	rev += 1


func _occupancy_problem(def: DefsFactory3.PartDef, p: Part, cells: Array[Vector3i]) -> String:
	var foundation: bool = def.kind == DefsFactory3.KIND_FOUNDATION
	if def.piece == DefsFactory3.PIECE_RAILING and _edge.has(edge_key(p)):
		return OCCUPIED
	for c: Vector3i in cells:
		if (_floor if foundation else _occ).has(c) or _stack_blocked(foundation, p, c):
			return OCCUPIED
	if FactoryStack.clash(_fd, self, p):
		return OCCUPIED
	return OK


## Schichtung: Boden-Teile unter einem Fundament der Ebene 1, Treppenloch und Lift-Schacht (darüber
## kein Fundament), Fundamente über einem mehrstöckigen Teil.
func _stack_blocked(foundation: bool, p: Part, c: Vector3i) -> bool:
	if foundation:
		return (p.lvl == 1 and _occ.has(Vector3i(c.x, c.y, 0))) or _occ.has(c)
	return (p.lvl == 0 and _floor.has(Vector3i(c.x, c.y, 1))) or (c.z > p.lvl and _floor.has(c))


func _land_problem(
	fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part, ctx: LandCtx
) -> String:
	var foundation: bool = def.kind == DefsFactory3.KIND_FOUNDATION
	var s: Vector2i = rotated_size(def, p.rot)
	var on_ground: bool = p.lvl == 0 or (foundation and p.lvl == 1)
	if not on_ground and (foundation or FactoryStack.is_ramp(def)):
		# Stapeln: Platte darunter, Nachbarplatte oder Rampenende tragen (Kette bis zum Boden).
		var anchors: Array[Part] = FactoryStack.anchors(fd, self, p)
		if anchors.is_empty():
			return NO_LAND
		return _hang_problem(fd, foundation, p, s, ctx, anchors)
	var lo: int = 1 << 30
	var hi: int = -(1 << 30)
	for dz: int in s.y:
		for dx: int in s.x:
			var cx: int = p.cx + dx
			var cz: int = p.cz + dz
			if on_ground:
				if not ctx.clear_at(cx, cz):
					return NO_LAND
				var h: int = ctx.height_at(cx, cz)
				lo = mini(lo, h)
				hi = maxi(hi, h)
			else:
				var below: int = p.lvl - 1 if foundation else p.lvl
				if not _floor.has(Vector3i(cx, cz, below)):
					return NO_LAND
	if on_ground:
		var limit: int = fd.max_slope_foundation_cm if foundation else fd.max_slope_cm
		if hi - lo > limit:
			return UNEVEN
	return OK


## Basis-Räume (Paket B4): Oberkante des Teils unter der Decke ([member LandCtx.ceiling]) und auf
## Türfeldern ([member LandCtx.door]) nur ein Band der Ebene 0, gerade in Durchgangsrichtung.
func _room_problem(
	fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part, ctx: LandCtx
) -> String:
	if not ctx.ceiling.is_valid() and not ctx.door.is_valid():
		return OK
	var top: int = top_cm(fd, def, p)
	var s: Vector2i = rotated_size(def, p.rot)
	var dir: Vector2i = FactoryBuild.dir_of(p.rot)
	for dz: int in s.y:
		for dx: int in s.x:
			var cx: int = p.cx + dx
			var cz: int = p.cz + dz
			var ceil_cm: int = ctx.ceiling_at(cx, cz)
			if ceil_cm > 0 and top > ceil_cm:
				return CEILING
			var axis: Vector2i = ctx.door_at(cx, cz)
			if axis != Vector2i.ZERO:
				var along: bool = absi(dir.x) == axis.x and absi(dir.y) == axis.y
				if not (def.is_belt() and p.lvl == 0 and along):
					return DOOR
	return OK


## Oberkante (cm über dem Boden) des Teils samt Kopffreiheit: Platten und Maschinen brauchen
## [constant FactoryStack.CLEAR_CM] über ihrer Standfläche, Bänder 1 m, Rampen über ihrer hohen
## Kante, Geländer 1 m; mehrstöckige Teile zählen ihre oberste Ebene.
static func top_cm(fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part) -> int:
	if FactoryStack.is_ramp(def):
		return FactoryStack.high_cm(fd, p) + FactoryStack.CLEAR_CM
	var lvl: int = p.lvl
	if def.kind == DefsFactory3.KIND_PIECE:
		if def.piece == DefsFactory3.PIECE_RAILING:
			return fd.level_height_cm(lvl) + FactoryStack.RISE_CM
		if def.piece == DefsFactory3.PIECE_STAIRS or def.piece == DefsFactory3.PIECE_STAIRS_TALL:
			lvl += 1
	elif def.kind != DefsFactory3.KIND_FOUNDATION:
		lvl += maxi(def.levels, 1) - 1
	var head: int = FactoryStack.RISE_CM if def.is_belt() else FactoryStack.CLEAR_CM
	return fd.level_height_cm(lvl) + head


## Hängende Platte oder Rampe (Befund R1-02): jedes Feld ohne Platte darunter muss Bauland sein
## (kein Wald, Wasser, keine Basis, Sperrzone oder Plantage), das Gelände darunter darf nicht
## steiler sein als bei einem Teil am Boden, und es darf höchstens [code]max_slope_cm[/code]
## höher oder tiefer liegen als das Gelände beim tragenden Nachbarn (die Darstellung setzt die
## Höhe aus dem Gelände je Feld, ein größerer Versatz risse Lücken in die Fläche).
func _hang_problem(
	fd: DefsFactory3.Factory3Def,
	foundation: bool,
	p: Part,
	s: Vector2i,
	ctx: LandCtx,
	anchors: Array[Part]
) -> String:
	var below: int = p.lvl - 1 if foundation else p.lvl
	var lo: int = 1 << 30
	var hi: int = -(1 << 30)
	for dz: int in s.y:
		for dx: int in s.x:
			var cx: int = p.cx + dx
			var cz: int = p.cz + dz
			if _floor.has(Vector3i(cx, cz, below)):
				continue
			if not ctx.clear_at(cx, cz):
				return NO_LAND
			var h: int = ctx.height_at(cx, cz)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	if hi < lo:
		return OK
	if hi - lo > (fd.max_slope_foundation_cm if foundation else fd.max_slope_cm):
		return UNEVEN
	for q: Part in anchors:
		if absi(hi - ctx.height_at(q.cx, q.cz)) <= fd.max_slope_cm:
			return OK
	return UNEVEN


func _limit_reached(fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef) -> bool:
	if count() >= fd.limit("parts"):
		return true
	return def.group != "" and count_group(def.group) >= fd.limit(def.group)


## "" oder Grund, warum Drehung, Ebene, Stufe, Rezept, Schicht oder Filter von [param p] nicht
## zu [param def] passen.
func _config_problem(fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part) -> String:
	if p.rot < 0 or p.rot > 3 or p.lvl < 0 or p.lvl > fd.max_level:
		return "rot_or_level"
	var mk_ok: bool = (p.mk >= 1 and p.mk <= fd.belts.size()) if def.is_belt() else p.mk == 1
	if FactoryStack.is_ramp(def):
		# Rampen tragen ihre Stufe in mk (1 + Stufe); auf dem Boden gibt es nur Stufe 0.
		mk_ok = p.mk >= 1 and p.mk <= (FactoryStack.steps(fd) if p.lvl >= 1 else 1)
	if not mk_ok:
		return "mk"
	if def.is_machine():
		return _machine_problem(fd, def, p)
	if p.recipe != "" or p.shift != 100:
		return "recipe"
	if def.kind == DefsFactory3.KIND_SORTER:
		return _filters_problem(fd, p.filters)
	return "filters" if not p.filters.is_empty() else ""


func _machine_problem(fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part) -> String:
	if p.recipe != "":
		var r: DefsFactory3.RecipeDef = fd.recipe(p.recipe)
		if r == null or r.machine != def.id:
			return "recipe"
	if not fd.shift_steps.has(p.shift):
		return "shift"
	return "filters" if not p.filters.is_empty() else ""


func _filters_problem(fd: DefsFactory3.Factory3Def, filters: PackedStringArray) -> String:
	if filters.is_empty():
		return ""
	if filters.size() != FILTER_COUNT:
		return "filters"
	for f: String in filters:
		if f == "" or f == "*" or f == "!":
			continue
		var goods: PackedStringArray = f.split("|")
		if goods.size() > FILTER_GOODS_MAX:
			return "filters"
		for g: String in goods:
			if fd.item(g) == null:
				return "filters"
	return ""


# --- Index -----------------------------------------------------------------------------------


func _insert(p: Part, def: DefsFactory3.PartDef) -> void:
	_parts[p.id] = p
	_ids.insert(_ids.bsearch(p.id), p.id)
	if def.piece == DefsFactory3.PIECE_RAILING:
		_edge[edge_key(p)] = p.id
	var foundation: bool = def.kind == DefsFactory3.KIND_FOUNDATION
	for c: Vector3i in cells_of(p):
		if foundation:
			_floor[c] = p.id
		else:
			_occ[c] = p.id
	var s: Vector2i = rotated_size(def, p.rot)
	var c0: Vector2i = chunk_of(p.cx, p.cz, _fd.chunk_cells)
	var c1: Vector2i = chunk_of(p.cx + s.x - 1, p.cz + s.y - 1, _fd.chunk_cells)
	for ccz: int in range(c0.y, c1.y + 1):
		for ccx: int in range(c0.x, c1.x + 1):
			var key: Vector2i = Vector2i(ccx, ccz)
			var list: PackedInt32Array = _chunks.get(key, PackedInt32Array())
			list.insert(list.bsearch(p.id), p.id)
			_chunks[key] = list
	_by_type[p.type] = _by_type.get(p.type, 0) + 1
	if def.group != "":
		_by_group[def.group] = _by_group.get(def.group, 0) + 1


func _unindex(p: Part) -> void:
	var def: DefsFactory3.PartDef = _fd.part(p.type)
	_parts.erase(p.id)
	var i: int = _ids.bsearch(p.id)
	if i < _ids.size() and _ids[i] == p.id:
		_ids.remove_at(i)
	if def == null:
		return
	if def.piece == DefsFactory3.PIECE_RAILING:
		_edge.erase(edge_key(p))
	for c: Vector3i in cells_of(p):
		if def.kind == DefsFactory3.KIND_FOUNDATION:
			_floor.erase(c)
		else:
			_occ.erase(c)
	var s: Vector2i = rotated_size(def, p.rot)
	var c0: Vector2i = chunk_of(p.cx, p.cz, _fd.chunk_cells)
	var c1: Vector2i = chunk_of(p.cx + s.x - 1, p.cz + s.y - 1, _fd.chunk_cells)
	for ccz: int in range(c0.y, c1.y + 1):
		for ccx: int in range(c0.x, c1.x + 1):
			var key: Vector2i = Vector2i(ccx, ccz)
			var list: PackedInt32Array = _chunks.get(key, PackedInt32Array())
			var j: int = list.bsearch(p.id)
			if j < list.size() and list[j] == p.id:
				list.remove_at(j)
			if list.is_empty():
				_chunks.erase(key)
			else:
				_chunks[key] = list
	_by_type[p.type] = _by_type.get(p.type, 1) - 1
	if def.group != "":
		_by_group[def.group] = _by_group.get(def.group, 1) - 1


## Halte-Graph des aktuellen Stands (wird beim ersten Zugriff gebaut und dann nachgeführt).
func stack_graph(fd: DefsFactory3.Factory3Def) -> FactoryStack.Graph:
	if _stack == null:
		_stack = FactoryStack.build_graph(fd, self)
	return _stack


func _reset_index() -> void:
	_stack = null
	_parts.clear()
	_ids = PackedInt32Array()
	_occ.clear()
	_floor.clear()
	_edge.clear()
	_chunks.clear()
	_by_type.clear()
	_by_group.clear()


# --- Spielstand ------------------------------------------------------------------------------


## Spielstand-Block `{"rev", "next_id", "parts": [[id, typ, cx, cz, lvl, rot, rezept, mk, schicht,
## filter], …]}` (Teile nach ID aufsteigend).
func to_dict() -> Dictionary:
	var rows: Array = []
	for id: int in _ids:
		rows.append(_parts[id].to_array())
	return {"rev": rev, "next_id": next_id, "parts": rows}


## Liest einen Block tolerant (fehlend oder kaputt = leeres Werk) und räumt ihn mit
## [method sanitize] auf; verworfene Teile stehen in [member dropped].
static func from_dict(v: Variant, fd: DefsFactory3.Factory3Def) -> FactoryMap:
	var m: FactoryMap = FactoryMap.new(fd)
	if typeof(v) != TYPE_DICTIONARY:
		return m
	var d: Dictionary = v
	var rows: Array[Part] = []
	var seen: Dictionary[int, bool] = {}
	var raw: Variant = d.get("parts", [])
	if typeof(raw) == TYPE_ARRAY:
		for r: Variant in raw as Array:
			var p: Part = Part.from_array(r)
			if p == null or p.id < 1 or seen.has(p.id):
				continue
			seen[p.id] = true
			rows.append(p)
	rows.sort_custom(func(a: Part, b: Part) -> bool: return a.id < b.id)
	var top: int = 0
	for p: Part in rows:
		top = maxi(top, p.id)
	m._load_rows(fd, rows)
	var nid: int = as_int(d.get("next_id", 0))
	m.next_id = maxi(maxi(nid, top + 1), 1)
	var rv: int = as_int(d.get("rev", 0))
	m.rev = maxi(rv, 0) if rv != BAD_INT else 0
	return m


## Räumt das Werk auf: ungültige Typen, Drehungen, Rezepte, Schichten, Filter, Überlappungen
## (die kleinere ID bleibt) und Überschreitungen der Grenzen fliegen raus; sie stehen danach in
## [member dropped] (Aufrufer erstattet) und die Zahl wird zurückgegeben. Bauland wird hier
## nicht geprüft (kein Gelände im Core).
func sanitize(fd: DefsFactory3.Factory3Def) -> int:
	var rows: Array[Part] = parts_sorted()
	var rv: int = rev
	_load_rows(fd, rows)
	rev = rv + (1 if not dropped.is_empty() else 0)
	return dropped.size()


func _load_rows(fd: DefsFactory3.Factory3Def, rows: Array[Part]) -> void:
	_fd = fd
	_reset_index()
	dropped = []
	for p: Part in rows:
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null or _config_problem(fd, def, p) != "" or _row_conflict(fd, def, p):
			dropped.append(p)
			continue
		_insert(p, def)


## true, wenn [param p] mit schon geladenen Teilen kollidiert oder eine Grenze sprengt.
func _row_conflict(fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: Part) -> bool:
	if _shape_problem(def, p) != OK or _limit_reached(fd, def):
		return true
	return _occupancy_problem(def, p, cells_of(p)) != OK

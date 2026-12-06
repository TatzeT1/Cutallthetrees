class_name BaseRoomsView
extends Node3D
## Räume der Basis aus dem Modul-Kit (Paket B8, `docs/PLAN_BASIS.md` 4.4): Boden, Decke, Wände,
## Ecken, Lampen und Türen der freigeschalteten Räume in der Optik der Ausbaustufe (`s1_ruin` bis
## `s4_lab`), je Modul-Art ein MultiMesh. Koordinaten wie das Werk: Feld (cx, cz) liegt bei
## Welt-x = 2 · cx, Welt-z = −2 · cz ([FactoryWorks.rect_world]); der Ursprung der Basis ist (0, 0).
##
## Wände bekommen Kollisionsboxen ([member walls], [WallBoxes]); Türen sind zu (Blatt unten, Box
## über die ganze Tür), solange ein Nachbarraum fehlt, und offen (Blatt hoch, Durchgang mit Boden,
## Decke und Seitenwänden), sobald beide Räume offen sind. Ein neu freigeschalteter Raum schaltet
## seine Lampen mit Flackern ein. Reine Ansicht auf [member BaseState.rooms] und [member
## BaseState.stage]; sie baut nur bei einer Änderung neu auf ([method refresh]).

## Stufe gesetzt: [param animate] false beim ersten Aufbau, true bei einem Stufenwechsel.
signal stage_set(stage: int, animate: bool)

const CELL_M: float = 2.0
## Lichte Breite der offenen Tür für die Kollision (m) und halbe Dicke der Wandbox (m).
const DOOR_OPEN_M: float = 3.4
const WALL_HALF_T: float = 0.2
## Höhe von Tür und Durchgang (m) = eine Wandlage.
const DOOR_H: float = 3.0
## Breite des Türblatt-Modells (m).
const LEAF_W: float = 2.45
## Raster der Lampen im Raum (m) und der echten Lichter (m).
const LAMP_STEP_M: float = 8.0
const LIGHT_STEP_M: float = 16.0
## Hubgeschwindigkeit des Türblatts (Anteil je Sekunde) und Dauer des Einschaltens (s).
const LIFT_SPEED: float = 1.2
const FADE_S: float = 1.6
## Lampen je Stufe: Modell und Abstand des Modell-Ursprungs von der Decke (m, nach unten).
const LAMP_MODELS: PackedStringArray = ["tube_light", "dome_lamp", "highbay", "led_line"]
const LAMP_DROP: PackedFloat32Array = [1.0, 0.0, 0.0, 0.6]
const LIGHT_COLORS: Array[Color] = [
	Color(0.82, 1.0, 0.88),
	Color(1.0, 0.86, 0.62),
	Color(0.96, 0.98, 1.0),
	Color(0.78, 0.9, 1.0),
]
## Gruppe aller Lampen-Lichter der Basis (raumunabhängig, [BaseLight]).
const LAMP_GROUP: StringName = &"base_lamp"
const LIGHT_ENERGY: PackedFloat32Array = [1.6, 1.3, 1.0, 0.9]

## Kollisionsboxen der Wände ([WallBoxes], Weltmeter).
var walls: PackedFloat32Array = PackedFloat32Array()
## Kennzahlen des Aufbaus (Tests, Messung): Dreiecke und Instanzen.
var tris: int = 0
var instances: int = 0

var _def: DefsBase.BaseDef = null
var _key: String = ""
var _rooms: PackedStringArray = PackedStringArray()
var _stage: int = 1
var _doors: Dictionary[String, Node3D] = {}
var _lift: Dictionary[String, float] = {}
var _goal: Dictionary[String, float] = {}
var _lights: Dictionary[String, Array] = {}
var _fade: Dictionary[String, float] = {}
var _built: bool = false
## true, solange ein Raum mit eigener Optik ([RoomLook]) aufgebaut wird: Kit-Wandflächen entfallen.
var _styled: bool = false
var _batches: Dictionary[Mesh, Array] = {}
var _drips: Array[Dictionary] = []
var _lines_mat: StandardMaterial3D = null
var _t: float = 0.0
## Leuchtmittel getauscht ([BaseLight]): ruhiges, wärmeres, helleres Licht.
var _bulb: bool = false


## Gleicht mit dem Spielstand ab; baut nur bei geänderten Räumen oder Stufe neu auf.
func refresh(defs: Defs, state: GameState) -> void:
	if state.base.bulb != _bulb:
		_bulb = state.base.bulb
		_apply_bulb()
	var stage: int = clampi(state.base.stage, 1, 4)
	var key: String = "%d|%s" % [stage, ",".join(state.base.rooms)]
	if key == _key:
		return
	var old: PackedStringArray = _rooms
	var old_stage: int = _stage
	_key = key
	_def = defs.base
	_stage = stage
	_rooms = state.base.rooms.duplicate()
	_rebuild()
	var changed: bool = stage != old_stage
	if _built:
		for id: String in _rooms:
			# Neue Räume und alle Räume nach einem Stufenwechsel schalten mit Flackern ein.
			if (changed or not old.has(id)) and _lights.has(id):
				_fade[id] = 0.0
	if changed or not _built:
		stage_set.emit(stage, _built)
	_built = true


## Zustand der Tür [param id]: {open, lift} (lift 0 = unten, 1 = ganz oben).
func door_state(id: String) -> Dictionary:
	return {"open": _goal.get(id, 0.0) > 0.5, "lift": _lift.get(id, 0.0)}


## Weltrechteck (x, z in m) des Raums [param room].
static func room_rect(room: DefsBase.RoomDef) -> Rect2:
	return FactoryWorks.rect_world(room.rect.position.x, room.rect.position.y, room.rect.size)


func _process(delta: float) -> void:
	_t += delta
	_animate_decor()
	for id: String in _doors:
		var goal: float = _goal.get(id, 0.0)
		var cur: float = _lift.get(id, 0.0)
		if not is_equal_approx(cur, goal):
			cur = move_toward(cur, goal, LIFT_SPEED * delta)
			_lift[id] = cur
			var leaf: Node3D = _doors[id]
			leaf.position.y = cur * DOOR_H
			leaf.visible = cur < 0.995
	for id: String in _fade.keys():
		var t: float = _fade[id] + delta
		var k: float = clampf(t / FADE_S, 0.0, 1.0)
		var flick: float = 1.0
		if k < 1.0:
			flick = k * (0.55 + 0.45 * sin(t * 47.0 + float(id.hash() % 7)))
		for l: OmniLight3D in _lights.get(id, []):
			l.light_energy = _energy_of(l) * maxf(flick, 0.0)
		if k >= 1.0:
			_fade.erase(id)
		else:
			_fade[id] = t
	for id2: String in _lights:
		if not _fade.has(id2):
			var seed_v: float = float(id2.hash() % 97)
			var lights: Array = _lights[id2]
			for i: int in lights.size():
				var l2: OmniLight3D = lights[i]
				var f: float = BaseLight.level(
					_stage,
					_t,
					seed_v + float(i) * 1.9,
					_bulb,
					LightFlickerSetting.enabled,
					BaseLight.lamp_flickers(id2.hash(), i)
				)
				l2.light_energy = _energy_of(l2) * f


func _energy() -> float:
	return BaseLight.energy(LIGHT_ENERGY[_stage - 1], _bulb)


func _color() -> Color:
	return BaseLight.tint(LIGHT_COLORS[_stage - 1], _bulb)


## Helligkeit der Lampe [param l]: eigene Lichter der Starträume tragen ihre Grundhelligkeit
## (Meta `base_energy`), alle anderen folgen der Ausbaustufe.
func _energy_of(l: OmniLight3D) -> float:
	if l.has_meta("base_energy"):
		return BaseLight.energy(l.get_meta("base_energy") as float, _bulb)
	return _energy()


func _color_of(l: OmniLight3D) -> Color:
	if l.has_meta("base_color"):
		return BaseLight.tint(l.get_meta("base_color") as Color, _bulb)
	return _color()


## Leuchtmittel gekauft (oder verworfen): Farbe aller Lampen sofort setzen; die Helligkeit
## setzt [method _process] je Bild.
func _apply_bulb() -> void:
	for list: Array in _lights.values():
		for l: OmniLight3D in list:
			l.light_color = _color_of(l)


func _rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_doors.clear()
	_lights.clear()
	_fade.clear()
	_batches.clear()
	_drips.clear()
	walls = PackedFloat32Array()
	tris = 0
	instances = 0
	for r: DefsBase.RoomDef in _def.rooms:
		# Das Obergeschoss baut [UpperFloorView]; hier nur das Erdgeschoss.
		if _rooms.has(r.id) and r.storey == 0:
			_room(r)
	for o: DefsBase.DoorDef in _def.doors:
		if not o.vertical:
			_door(o)
	_flush()


# --- Räume ---------------------------------------------------------------------------------


func _room(r: DefsBase.RoomDef) -> void:
	var h: float = float(r.height_cm) * 0.01
	var rect: Rect2 = room_rect(r)
	_styled = r.look != ""
	if not _styled:
		_floor_roof(rect, h)
	# Süd (kleines z) und Nord (großes z) laufen in x, West und Ost in z. Die Raumseite der
	# Kit-Wände liegt im Modell bei −z; der Gierwinkel dreht sie in den Raum (B13-Befund).
	var rr: Rect2i = r.rect
	_edge(r, h, true, rect.position.y, PI, rr.position.x, rr.end.x, "s")
	_edge(r, h, true, rect.end.y, 0.0, rr.position.x, rr.end.x, "n")
	_edge(r, h, false, rect.position.x, -PI * 0.5, rr.position.y, rr.end.y, "w")
	_edge(r, h, false, rect.end.x, PI * 0.5, rr.position.y, rr.end.y, "e")
	if _styled:
		_lights[r.id] = RoomLook.build(self, r, _door_rects(r), _stage)
		_styled = false
		return
	var corner: Mesh = BaseKit.part(_stage, "corner")
	for p: Vector2 in [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.position.x, rect.end.y),
		rect.end
	]:
		_stack(corner, Vector3(p.x, 0.0, p.y), h)
	_lamps(r, rect, h)
	_decor(r, rect, h)


## Weltrechtecke der Türen an Raum [param r] (je Tür die Vereinigung ihrer Felder).
func _door_rects(r: DefsBase.RoomDef) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for o: DefsBase.DoorDef in _def.doors:
		if o.vertical or (o.room_a != r.id and o.room_b != r.id):
			continue
		var u: Rect2 = Rect2()
		for i: int in o.cells.size():
			var c: Vector2i = o.cells[i]
			var cr: Rect2 = FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1))
			u = cr if i == 0 else u.merge(cr)
		out.append(u)
	return out


## Deko ([BaseDecor]): Kit-Teile in die MultiMeshes, Tropfstellen und Lichtbahnen als Knoten.
func _decor(r: DefsBase.RoomDef, rect: Rect2, h: float) -> void:
	var avoid: Array[Rect2] = []
	for f: DefsBase.FixedDef in r.fixed:
		avoid.append(
			FactoryWorks.rect_world(f.rect.position.x, f.rect.position.y, f.rect.size).grow(
				BaseDecor.KEEP_FIXED_M
			)
		)
	for o: DefsBase.DoorDef in _def.doors:
		if o.room_a == r.id or o.room_b == r.id:
			for c: Vector2i in o.cells:
				avoid.append(
					FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1)).grow(BaseDecor.KEEP_DOOR_M)
				)
	var d: Dictionary = BaseDecor.place(r.id, rect, h, _stage, avoid)
	for it: Dictionary in d["items"]:
		_add(it["mesh"] as Mesh, it["xf"] as Transform3D)
	for dr: Dictionary in d["drips"]:
		var top: float = dr["h"]
		_make_drip(dr["pos"] as Vector3, top)
	for ln: Rect2 in d["floor_lines"]:
		_make_line(ln)


func _make_drip(pos: Vector3, top: float) -> void:
	var sp: SphereMesh = SphereMesh.new()
	sp.radius = 0.035
	sp.height = 0.09
	sp.radial_segments = 6
	sp.rings = 3
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.75, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.65, 1.0)
	mat.emission_energy_multiplier = 0.8
	sp.material = mat
	var n: MeshInstance3D = MeshInstance3D.new()
	n.mesh = sp
	n.name = "Drip"
	n.position = pos + Vector3(0.0, top, 0.0)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_drips.append({"node": n, "x": pos, "top": top, "phase": float(_drips.size()) * 0.37})


## Lichtbahn im Boden (Stufe 4): flacher, selbstleuchtender Streifen.
func _make_line(rect: Rect2) -> void:
	if _lines_mat == null:
		_lines_mat = StandardMaterial3D.new()
		_lines_mat.albedo_color = Color(0.5, 0.9, 1.0)
		_lines_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lines_mat.emission_enabled = true
		_lines_mat.emission = Color(0.4, 0.85, 1.0)
		_lines_mat.emission_energy_multiplier = 1.8
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(rect.size.x, 0.03, rect.size.y)
	bm.material = _lines_mat
	var n: MeshInstance3D = MeshInstance3D.new()
	n.mesh = bm
	n.name = "FloorLine"
	n.position = Vector3(rect.get_center().x, 0.015, rect.get_center().y)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	tris += 12
	instances += 1


## Tropfen fallen lassen und Lichtbahnen pulsieren lassen.
func _animate_decor() -> void:
	for d: Dictionary in _drips:
		var n: Node3D = d["node"] as Node3D
		var phase: float = d["phase"]
		var top: float = d["top"]
		var u: float = fposmod(_t * 0.9 + phase, 1.0)
		# Tropfen beschleunigt (u^2), unten unsichtbar im Eimer.
		n.position.y = top * (1.0 - u * u)
		n.visible = u < 0.97
	if _lines_mat != null:
		_lines_mat.emission_energy_multiplier = 1.6 + 0.4 * sin(_t * 1.7)


func _floor_roof(rect: Rect2, h: float) -> void:
	var fl: Mesh = BaseKit.part(_stage, "floor")
	var rf: Mesh = BaseKit.part(_stage, "roof")
	var nx: int = maxi(ceili(rect.size.x / BaseKit.MODULE_M - 0.001), 1)
	var nz: int = maxi(ceili(rect.size.y / BaseKit.MODULE_M - 0.001), 1)
	var sx: float = rect.size.x / (float(nx) * BaseKit.MODULE_M)
	var sz: float = rect.size.y / (float(nz) * BaseKit.MODULE_M)
	var xbasis: Basis = Basis.from_scale(Vector3(sx, 1.0, sz))
	for i: int in nx:
		for j: int in nz:
			var cx: float = rect.position.x + (float(i) + 0.5) * rect.size.x / float(nx)
			var cz: float = rect.position.y + (float(j) + 0.5) * rect.size.y / float(nz)
			_add(fl, Transform3D(xbasis, Vector3(cx, 0.0, cz)))
			_add(rf, Transform3D(xbasis, Vector3(cx, h - BaseKit.LAYER_M, cz)))


## Eine Raumkante: Wandläufe mit Türlücken. [param along_x]: Kante läuft in x; [param line]:
## Weltkoordinate der Kante; [param a0], [param a1]: Felder entlang der Kante.
func _edge(
	r: DefsBase.RoomDef,
	h: float,
	along_x: bool,
	line: float,
	yaw: float,
	a0: int,
	a1: int,
	side: String
) -> void:
	var door_at: Dictionary[int, DefsBase.DoorDef] = {}
	for o: DefsBase.DoorDef in _def.doors:
		if o.vertical or (o.room_a != r.id and o.room_b != r.id):
			continue
		for c: Vector2i in o.cells:
			if _on_side(r.rect, o, c, side):
				door_at[c.y if o.axis.x == 1 else c.x] = o
	var wall: Mesh = BaseKit.part(_stage, "wall")
	var glass: Mesh = BaseKit.part(_stage, "wall_glass")
	var gate: Mesh = BaseKit.part(_stage, "wall_gate")
	var i: int = a0
	while i < a1:
		if door_at.has(i):
			var o: DefsBase.DoorDef = door_at[i]
			var n: int = 0
			while i + n < a1 and door_at.get(i + n) == o:
				n += 1
			_door_run(o, [gate, wall], along_x, line, yaw, i, n, h)
			i += n
			continue
		var n2: int = 0
		while i + n2 < a1 and not door_at.has(i + n2):
			n2 += 1
		_wall_run([wall, glass], along_x, line, yaw, i, n2, h)
		i += n2


## Liegt das Türfeld [param c] an der Kante [param side] ("s", "n", "w", "e") des Raums?
func _on_side(rect: Rect2i, o: DefsBase.DoorDef, c: Vector2i, side: String) -> bool:
	if o.axis.x == 1:
		if c.y < rect.position.y or c.y >= rect.end.y:
			return false
		return (c.x == rect.end.x and side == "e") or (c.x == rect.position.x - 1 and side == "w")
	if c.x < rect.position.x or c.x >= rect.end.x:
		return false
	# Größeres Feld-z = kleineres Welt-z: unterhalb des Rechtecks liegt die Südkante.
	return (c.y == rect.end.y and side == "s") or (c.y == rect.position.y - 1 and side == "n")


## Mitte eines Laufs ab Feld [param start] mit [param count] Feldern auf der Linie [param line].
func _at(along_x: bool, line: float, start: int, count: int, y: float) -> Vector3:
	if along_x:
		return Vector3(float(start * 2 + count), y, line)
	return Vector3(line, y, -float(start * 2 + count))


func _wall_run(
	meshes: Array, along_x: bool, line: float, yaw: float, start: int, count: int, h: float
) -> void:
	var wall: Mesh = meshes[0]
	var glass: Mesh = meshes[1]
	var length: float = float(count) * CELL_M
	var n: int = maxi(ceili(length / BaseKit.MODULE_M - 0.001), 1)
	var each: float = length / float(n)
	var layers: int = maxi(ceili(h / BaseKit.LAYER_M - 0.001), 1)
	var sy: float = h / (float(layers) * BaseKit.LAYER_M)
	var xbasis: Basis = (
		Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(each / BaseKit.MODULE_M, sy, 1.0))
	)
	for k: int in n:
		var mid: float = float(start) * CELL_M + (float(k) + 0.5) * each
		var p: Vector3 = Vector3(mid, 0.0, line) if along_x else Vector3(line, 0.0, -mid)
		for ly: int in layers:
			if _styled:
				break
			var m: Mesh = wall
			# Ab Stufe 3 Fensterbänder: jedes zweite Modul der zweiten Lage als Glas; in Stufe 4
			# sind alle Lagen über dem Sockel Glas (Laborfassade).
			var is_glass: bool = _stage >= 3 and ly == 1 and k % 2 == 1
			if _stage >= 4 and ly >= 1:
				is_glass = true
			if is_glass and glass != null:
				m = glass
			p.y = float(ly) * BaseKit.LAYER_M * sy
			_add(m, Transform3D(xbasis, p))
	_box(_at(along_x, line, start, count, 0.0), along_x, length * 0.5)


func _door_run(
	o: DefsBase.DoorDef,
	meshes: Array,
	along_x: bool,
	line: float,
	yaw: float,
	start: int,
	count: int,
	h: float
) -> void:
	var gate: Mesh = meshes[0]
	var wall: Mesh = meshes[1]
	var length: float = float(count) * CELL_M
	var xbasis: Basis = (
		Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(length / BaseKit.MODULE_M, 1.0, 1.0))
	)
	var c: Vector3 = _at(along_x, line, start, count, 0.0)
	if not _styled:
		_add(gate, Transform3D(xbasis, c))
	var rest: float = h - DOOR_H
	if rest > 0.05 and not _styled:
		var layers: int = maxi(ceili(rest / BaseKit.LAYER_M - 0.001), 1)
		var sy: float = rest / (float(layers) * BaseKit.LAYER_M)
		var b2: Basis = (
			Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(length / BaseKit.MODULE_M, sy, 1.0))
		)
		for ly: int in layers:
			c.y = DOOR_H + float(ly) * BaseKit.LAYER_M * sy
			_add(wall, Transform3D(b2, c))
	c.y = 0.0
	if _rooms.has(o.room_a) and _rooms.has(o.room_b):
		# Offen: zwei Pfosten links und rechts vom Durchgang.
		var side: float = (length - DOOR_OPEN_M) * 0.25
		var off: float = DOOR_OPEN_M * 0.5 + side
		var dir: Vector3 = Vector3(1.0, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, 1.0)
		for sgn: float in [-1.0, 1.0]:
			_box(c + dir * (sgn * off), along_x, side)
	else:
		_box(c, along_x, length * 0.5)


func _box(c: Vector3, along_x: bool, half: float) -> void:
	if along_x:
		WallBoxes.add(walls, c.x, c.z, half, WALL_HALF_T, 0.0)
	else:
		WallBoxes.add(walls, c.x, c.z, WALL_HALF_T, half, 0.0)


## Eine Säule aus gestapelten Modulen bis zur Höhe [param h].
func _stack(m: Mesh, at: Vector3, h: float) -> void:
	var layers: int = maxi(ceili(h / BaseKit.LAYER_M - 0.001), 1)
	var sy: float = h / (float(layers) * BaseKit.LAYER_M)
	var xbasis: Basis = Basis.from_scale(Vector3(1.0, sy, 1.0))
	for ly: int in layers:
		at.y = float(ly) * BaseKit.LAYER_M * sy
		_add(m, Transform3D(xbasis, at))


func _lamps(r: DefsBase.RoomDef, rect: Rect2, h: float) -> void:
	var lamp: Mesh = BaseKit.part(_stage, LAMP_MODELS[_stage - 1])
	var drop: float = LAMP_DROP[_stage - 1]
	var nx: int = maxi(roundi(rect.size.x / LAMP_STEP_M), 1)
	var nz: int = maxi(roundi(rect.size.y / LAMP_STEP_M), 1)
	for i: int in nx:
		for j: int in nz:
			var p: Vector3 = Vector3(
				rect.position.x + (float(i) + 0.5) * rect.size.x / float(nx),
				h - drop,
				rect.position.y + (float(j) + 0.5) * rect.size.y / float(nz)
			)
			var yaw: float = 0.0 if (i + j) % 2 == 0 else PI * 0.5
			_add(lamp, Transform3D(Basis(Vector3.UP, yaw), p))
	var lx: int = maxi(roundi(rect.size.x / LIGHT_STEP_M), 1)
	var lz: int = maxi(roundi(rect.size.y / LIGHT_STEP_M), 1)
	var list: Array[OmniLight3D] = []
	for i: int in lx:
		for j: int in lz:
			var l: OmniLight3D = OmniLight3D.new()
			l.position = Vector3(
				rect.position.x + (float(i) + 0.5) * rect.size.x / float(lx),
				h - 1.5,
				rect.position.y + (float(j) + 0.5) * rect.size.y / float(lz)
			)
			l.omni_range = LIGHT_STEP_M * 1.5 + h * 0.5
			l.light_color = _color()
			l.light_energy = _energy()
			l.shadow_enabled = false
			add_child(l)
			l.add_to_group(LAMP_GROUP)
			list.append(l)
	_lights[r.id] = list


# --- Türen -----------------------------------------------------------------------------------


func _door(o: DefsBase.DoorDef) -> void:
	var a: bool = _rooms.has(o.room_a)
	var b: bool = _rooms.has(o.room_b)
	if not a and not b:
		return
	var ra: DefsBase.RoomDef = _def.room(o.room_a)
	var rb: DefsBase.RoomDef = _def.room(o.room_b)
	var near: DefsBase.RoomDef = ra if a else rb
	var span: int = o.cells.size()
	var first: Vector2i = o.cells[0]
	var mid: Vector3
	var yaw: float
	if o.axis.x == 1:
		# Durchgang in x: Tür in der West-/Ost-Wand, Spalte first.x liegt zwischen den Räumen.
		var row0: int = first.y
		for c: Vector2i in o.cells:
			row0 = mini(row0, c.y)
		var east: bool = near.rect.end.x <= first.x
		var line: float = float(first.x) * CELL_M + (0.0 if east else CELL_M)
		yaw = PI * 0.5 if east else -PI * 0.5
		mid = Vector3(line, 0.0, -float(row0 * 2 + span))
		if a and b:
			_gap(Vector3(float(first.x) * CELL_M + CELL_M * 0.5, 0.0, mid.z), false, span, o)
	else:
		# Durchgang in z: Zeile first.y liegt zwischen den Räumen (kleineres z = größeres Feld-z).
		var col0: int = first.x
		for c2: Vector2i in o.cells:
			col0 = mini(col0, c2.x)
		var south: bool = near.rect.end.y <= first.y
		var line_z: float = -float(first.y) * CELL_M - (0.0 if south else CELL_M)
		yaw = PI if south else 0.0
		mid = Vector3(float(col0 * 2 + span), 0.0, line_z)
		if a and b:
			var cz: float = -float(first.y) * CELL_M - CELL_M * 0.5
			_gap(Vector3(mid.x, 0.0, cz), true, span, o)
	var goal: float = 1.0 if a and b else 0.0
	var look: String = RoomDoorLook.look_of(_def, o)
	var leaf: Node3D = null
	var leaf_mesh: Mesh = null
	if look != "":
		leaf = RoomDoorLook.leaf(look, float(span) * CELL_M * 0.85, yaw, o.id)
		tris += 60
	else:
		leaf_mesh = BaseKit.mesh("room_door_s%d" % _stage)
		if leaf_mesh == null:
			leaf_mesh = BaseKit.mesh("room_door_s1")
		if leaf_mesh == null:
			return
		var kit_leaf: MeshInstance3D = MeshInstance3D.new()
		kit_leaf.mesh = leaf_mesh
		kit_leaf.name = "Door_" + o.id
		var sx: float = float(span) * CELL_M * 0.85 / LEAF_W
		kit_leaf.basis = Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sx, 1.0, 1.0))
		kit_leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leaf = kit_leaf
		tris += BaseKit.tris(leaf_mesh)
	leaf.position = mid
	add_child(leaf)
	_doors[o.id] = leaf
	_goal[o.id] = goal
	if not _built or not _lift.has(o.id):
		_lift[o.id] = goal
	leaf.position.y = _lift[o.id] * DOOR_H
	leaf.visible = _lift[o.id] < 0.995
	instances += 1


## Durchgang in der Wandspalte: Stil des Raums ([RoomDoorLook]) oder Kit ([method _tunnel]).
func _gap(center: Vector3, along_z: bool, span: int, o: DefsBase.DoorDef) -> void:
	var look: String = RoomDoorLook.look_of(_def, o)
	if look == "":
		_tunnel(center, along_z, span)
		return
	RoomDoorLook.tunnel(self, look, RoomDoorLook.rect_of(o), _stage)
	tris += 160


## Durchgang zwischen zwei offenen Räumen: Boden, Decke, zwei Seitenwände samt Boxen.
## [param along_z]: Durchgang läuft in z (Tür in einer Nord-/Süd-Wand), sonst in x.
func _tunnel(center: Vector3, along_z: bool, span: int) -> void:
	var length: float = float(span) * CELL_M
	var fl: Mesh = BaseKit.part(_stage, "floor")
	var rf: Mesh = BaseKit.part(_stage, "roof")
	var wall: Mesh = BaseKit.part(_stage, "wall")
	var sx: float = length / BaseKit.MODULE_M
	var depth: float = CELL_M / BaseKit.MODULE_M
	var flat: Basis = Basis.from_scale(
		Vector3(sx, 1.0, depth) if along_z else Vector3(depth, 1.0, sx)
	)
	_add(fl, Transform3D(flat, center))
	_add(rf, Transform3D(flat, Vector3(center.x, DOOR_H - BaseKit.LAYER_M, center.z)))
	var half: float = DOOR_OPEN_M * 0.5 + 0.1
	for sgn: float in [-1.0, 1.0]:
		var at: Vector3 = center
		if along_z:
			# Durchgang in z, Wände entlang z bei x = Mitte ± half: Wandlänge 2 m.
			at.x += sgn * half
			var wb: Basis = (
				Basis(Vector3.UP, PI * 0.5 * sgn) * Basis.from_scale(Vector3(depth, 1.0, 1.0))
			)
			_add(wall, Transform3D(wb, at))
			WallBoxes.add(walls, at.x, at.z, 0.1, CELL_M * 0.5, 0.0)
		else:
			at.z += sgn * half
			var wb2: Basis = (
				Basis(Vector3.UP, PI if sgn < 0.0 else 0.0)
				* Basis.from_scale(Vector3(depth, 1.0, 1.0))
			)
			_add(wall, Transform3D(wb2, at))
			WallBoxes.add(walls, at.x, at.z, CELL_M * 0.5, 0.1, 0.0)


# --- MultiMesh -------------------------------------------------------------------------------


func _add(m: Mesh, xf: Transform3D) -> void:
	if m == null:
		return
	if not _batches.has(m):
		_batches[m] = []
	(_batches[m] as Array).append(xf)


func _flush() -> void:
	for m: Mesh in _batches:
		var list: Array = _batches[m]
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = list.size()
		for i: int in list.size():
			mm.set_instance_transform(i, list[i] as Transform3D)
		var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.name = "Kit"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 8.0
		add_child(mi)
		tris += BaseKit.tris(m) * list.size()
		instances += list.size()
	_batches.clear()

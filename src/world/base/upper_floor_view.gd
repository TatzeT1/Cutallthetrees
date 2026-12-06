class_name UpperFloorView
extends Node3D
## Ansicht des 1. Obergeschosses (Vorstandsetage, `docs/PLAN_BASIS.md` Abschnitt 9): Treppe im
## Flur (immer), Absperrband mit Hinweis und Verschalung vor dem Freischalten, danach Lounge, Büro,
## Fensterfront, Balkon mit Glastür, Fahrstuhl-Platzhalter und die Aussicht ([OutsideView]) hinter
## den Fenstern. Das Geschoss wird erst beim Freischalten aufgebaut (Leistung: vorher nur die
## Treppe), seine Aussichten sind nur nahe der Kamera aktiv. Die Balkon-Pause ([BalconyBreak])
## zählt hier die Wartezeit und schickt den Befehl `balcony_break`. Die Kollision (Wände, Flächen)
## kommt aus [UpperFloor]; die Basis hängt sie an ihre eigenen Listen.

## Meldung (Übersetzungs-Key) für die Hinweiszeile der Basis.
signal notice(key: String)
## Zustand der Freischaltung hat sich geändert (Basis baut die Kollisionslisten neu).
signal changed

const LAMP_GROUP: String = "base_lamp"
const OUTSIDE_GROUP: String = "outside_anchor"
const OUTSIDE_SCRIPT: String = "res://src/world/base/outside_view.gd"
## Entfernung (m) der Kamera, bis zu der die Aussichten des Obergeschosses zeichnen.
const VIEW_RANGE_M: float = 24.0
## Entfernung (m) der Kamera zur Mitte des Geschosses, bis zu der es gezeichnet wird.
const SHELL_RANGE_M: float = 32.0
## Takt (s) der Entfernungsprüfung.
const RANGE_CHECK_S: float = 0.3
## Breite (m) der Balkon-Aussicht: größerer Bogen als ein Fenster, damit der Blick seitlich trägt.
const BALCONY_VIEW_W: float = 30.0
## Fenster: Brüstungshöhe, Oberkante (m über Boden) und Rahmenstärke.
const SILL_M: float = 0.9
const TOP_M: float = 2.9
const FRAME_T: float = 0.08
## Treppengeländer und Absperrband.
const STEP_COLOR: Color = Color(0.34, 0.36, 0.38)
const TAPE_Y: float = 0.95

## Kollision (Weltmeter): Wände mit Höhenangabe und begehbare Flächen des Geschosses.
var walls: PackedFloat32Array = PackedFloat32Array()
var floors: PackedFloat32Array = PackedFloat32Array()
## Zähler der Änderungen (Schlüssel für die Basis).
var rev: int = 0
var open: bool = false
var dwell: BalconyBreak.Dwell = BalconyBreak.Dwell.new()

var _defs: Defs = null
var _rig: PlayerRig = null
var _stairs: Node3D = null
var _locked: Node3D = null
var _shell: Node3D = null
var _built: bool = false
var _was_on: bool = false
var _check_t: float = 0.0


## Höhe des Geschoss-Bodens (m).
func level_y() -> float:
	return UpperFloor.level_m(_defs) if _defs != null and UpperFloor.enabled(_defs) else INF


## Treppe aufbauen; [param p_rig] liefert den Körper für die Balkon-Pause.
func setup(defs: Defs, p_rig: PlayerRig) -> void:
	name = "UpperFloor"
	_defs = defs
	_rig = p_rig
	if not UpperFloor.enabled(defs):
		return
	dwell = BalconyBreak.Dwell.new(defs.base.upper.balcony.dwell_s)
	var b: RoomBatch = RoomBatch.new()
	_build_stairs(b)
	_stairs = Node3D.new()
	_stairs.name = "Stairs"
	add_child(_stairs)
	b.flush(_stairs, "Steps")
	_rails(_stairs)
	walls = UpperFloor.walls(defs, false)
	_locked = Node3D.new()
	_locked.name = "Locked"
	add_child(_locked)
	_build_locked(_locked)


## Mit dem Spielstand abgleichen (je Bild): baut das Geschoss beim Freischalten.
func sync(state: GameState) -> void:
	if _defs == null or not UpperFloor.enabled(_defs):
		return
	var now: bool = UpperFloor.unlocked(_defs, state)
	if now == open and _built == now:
		return
	open = now
	_built = now
	if _locked != null:
		_locked.visible = not now
	if now and _shell == null:
		_shell = Node3D.new()
		_shell.name = "Shell"
		add_child(_shell)
		_build_shell(_shell)
	if _shell != null:
		_shell.visible = now
		_shell.process_mode = Node.PROCESS_MODE_INHERIT if now else Node.PROCESS_MODE_DISABLED
	walls = UpperFloor.walls(_defs, now)
	floors = UpperFloor.floors(_defs, now)
	rev += 1
	changed.emit()


## Balkon-Pause je Bild: Wartezeit zählen, bei Erreichen den Befehl schicken.
func _process(delta: float) -> void:
	if not open or _rig == null or not GameManager.is_running():
		return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = RANGE_CHECK_S
		_apply_range()
	var pos: Vector3 = _rig.motion.pos
	var on: bool = UpperFloor.on_balcony(_defs, Vector2(pos.x, pos.z)) and pos.y > 1.0
	if on and not _was_on:
		notice.emit("UPPER_NOTICE_BALCONY")
	_was_on = on
	if dwell.advance(delta, on):
		var r: CommandResult = GameManager.submit(GameCommand.balcony_break())
		if r.ok:
			AudioManager.play(AudioCues.BUY)
			notice.emit("UPPER_NOTICE_BREAK")
		elif r.reason == BalconyBreak.COOLDOWN:
			notice.emit("UPPER_NOTICE_COOLDOWN")


## Geschoss nur zeichnen, wenn die Kamera nahe genug ist (Leistung in den Hallen).
func _apply_range() -> void:
	if _shell == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var sh: Rect2 = UpperFloor.shell(_defs)
	var c: Vector3 = Vector3(sh.get_center().x, level_y(), sh.get_center().y)
	_shell.visible = cam.global_position.distance_to(c) <= SHELL_RANGE_M


# --- Treppe ----------------------------------------------------------------------------------


func _build_stairs(b: RoomBatch) -> void:
	var u: DefsUpper.UpperDef = _defs.base.upper
	var s: DefsUpper.StairsDef = u.stairs
	var rise: float = u.rise_m()
	var step_mat: Material = RoomMats.flat(STEP_COLOR, 0.9)
	var edge: Material = RoomMats.flat(Color(0.8, 0.62, 0.12), 0.7)
	var metal: Material = RoomMats.flat(Color(0.12, 0.13, 0.14), 0.5, 0.4)
	var w: float = s.x1 - s.x0
	var xc: float = (s.x0 + s.x1) * 0.5
	for k: int in range(1, s.steps + 1):
		var zc: float = s.z_foot - (float(k) - 0.5) * s.tread_m
		var top: float = float(k) * rise
		b.box(step_mat, Vector3(xc, top * 0.5, zc), Vector3(w, top, s.tread_m))
		b.box(edge, Vector3(xc, top - 0.01, zc + s.tread_m * 0.5 - 0.03), Vector3(w, 0.03, 0.06))
	# Pfosten an beiden Seiten (der Handlauf steht in [method _rails]).
	for x: float in [s.x0 + 0.04, s.x1 - 0.04]:
		for k: int in range(1, s.steps + 1, 3):
			var zc: float = s.z_foot - (float(k) - 0.5) * s.tread_m
			b.box(metal, Vector3(x, float(k) * rise + 0.45, zc), Vector3(0.04, 0.9, 0.04))


## Schräger Handlauf auf beiden Seiten der Treppe (je ein Quader, geneigt).
func _rails(parent: Node3D) -> void:
	var u: DefsUpper.UpperDef = _defs.base.upper
	var s: DefsUpper.StairsDef = u.stairs
	var run: float = float(s.steps) * s.tread_m
	var rise_total: float = float(s.steps) * u.rise_m()
	var zc: float = s.z_foot - run * 0.5
	var mat: Material = RoomMats.flat(Color(0.12, 0.13, 0.14), 0.5, 0.4)
	for x: float in [s.x0 + 0.04, s.x1 - 0.04]:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.05, 0.05, sqrt(run * run + rise_total * rise_total))
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Handrail"
		mi.mesh = box
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(x, UpperFloor.stair_height(_defs, zc) + 0.9, zc)
		mi.rotation.x = atan2(rise_total, run)
		parent.add_child(mi)


# --- Absperrung ------------------------------------------------------------------------------


func _build_locked(parent: Node3D) -> void:
	var u: DefsUpper.UpperDef = _defs.base.upper
	var s: DefsUpper.StairsDef = u.stairs
	var b: RoomBatch = RoomBatch.new()
	var hazard: Material = RoomMats.tiled("hazard", 1)
	var post: Material = RoomMats.flat(Color(0.82, 0.64, 0.1), 0.6)
	var wood: Material = RoomMats.tiled("plywood", 1)
	var zt: float = s.z_foot + 0.25
	var w: float = s.x1 - s.x0
	var xc: float = (s.x0 + s.x1) * 0.5
	for x: float in [s.x0 - 0.12, s.x1 + 0.12]:
		b.box(post, Vector3(x, 0.55, zt), Vector3(0.08, 1.1, 0.08))
	for y: float in [TAPE_Y, TAPE_Y - 0.28]:
		b.box(hazard, Vector3(xc, y, zt), Vector3(w + 0.24, 0.1, 0.02))
	# Verschalung über dem Treppenloch (Höhe der Flur-Decke).
	var hole: Rect2 = UpperFloor.stair_rect(_defs)
	var ceil_y: float = float(_defs.base.room(u.host_room).height_cm) * 0.01
	var c: Vector2 = hole.get_center()
	b.box(
		wood, Vector3(c.x, ceil_y - 0.06, c.y), Vector3(hole.size.x + 0.1, 0.12, hole.size.y + 0.1)
	)
	b.flush(parent, "Tape")
	var sign_label: Label3D = Label3D.new()
	sign_label.name = "TapeSign"
	sign_label.text = tr("UPPER_TAPE_SIGN")
	sign_label.pixel_size = 0.0022
	sign_label.font_size = 56
	sign_label.outline_size = 8
	sign_label.modulate = Color(1.0, 0.86, 0.3)
	sign_label.position = Vector3(xc, 1.55, zt + 0.06)
	sign_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sign_label.width = 560.0
	parent.add_child(sign_label)


# --- Geschoss --------------------------------------------------------------------------------


func _build_shell(root: Node3D) -> void:
	var u: DefsUpper.UpperDef = _defs.base.upper
	var sh: Rect2 = UpperFloor.shell(_defs)
	var y0: float = u.floor_m
	var h: float = UpperFloor.height_m(_defs)
	var hole: Rect2 = UpperFloor.stair_rect(_defs)
	var b: RoomBatch = RoomBatch.new()
	var floor_a: Material = RoomMats.tiled("planks", 3)
	var floor_b: Material = RoomMats.tiled("concrete", 4)
	var wall: Material = RoomMats.flat(Color(0.8, 0.78, 0.74), 0.9)
	var ceil_m: Material = RoomMats.flat(Color(0.66, 0.66, 0.64), 0.95)
	var frame: Material = RoomMats.flat(Color(0.1, 0.11, 0.12), 0.45, 0.4)
	var skirt: Material = RoomMats.flat(Color(0.2, 0.2, 0.21), 0.8)
	var pz: float = UpperFloor.PARTITION_Z
	# Boden: Lounge (Süd) Dielen, Büro (Nord) Teppich, Treppenloch ausgespart.
	for r: Rect2 in _around_hole(sh, hole):
		var south: Rect2 = r.intersection(
			Rect2(sh.position, Vector2(sh.size.x, pz - sh.position.y))
		)
		var north: Rect2 = r.intersection(
			Rect2(Vector2(sh.position.x, pz), Vector2(sh.size.x, sh.end.y - pz))
		)
		if south.size.x > 0.01 and south.size.y > 0.01:
			b.slab(floor_a, south, y0, true)
		if north.size.x > 0.01 and north.size.y > 0.01:
			b.slab(floor_b, north, y0, true)
	var cb: RoomBatch = RoomBatch.new()
	cb.slab(ceil_m, sh, y0 + h, false)
	cb.flush(root, "Ceiling")
	# Balkonboden und Unterseite.
	var plat: Rect2 = UpperFloor.platform(_defs)
	b.slab(RoomMats.tiled("concrete", 3), plat, y0, true)
	b.box(
		RoomMats.tiled("concrete", 3),
		Vector3(plat.get_center().x, y0 - 0.1, plat.get_center().y),
		Vector3(plat.size.x, 0.2, plat.size.y)
	)
	# Wände: innen verkleidet, Sockel, Fensterfront Ost (mit Glastür), Nord, Trennwand.
	_walls(b, root, wall, frame, skirt, sh, y0, h)
	_props(b, root, y0)
	b.flush(root, "Shell")
	_lamps(root, y0, h)
	_balcony(root, plat, y0)
	_lift(root, y0)
	_views(root, sh, plat)


## Boden-Rechtecke um das Treppenloch (Gesamtfläche minus Loch).
func _around_hole(sh: Rect2, hole: Rect2) -> Array[Rect2]:
	return [
		Rect2(sh.position, Vector2(hole.position.x - sh.position.x, sh.size.y)),
		Rect2(Vector2(hole.end.x, sh.position.y), Vector2(sh.end.x - hole.end.x, sh.size.y)),
		Rect2(
			Vector2(hole.position.x, sh.position.y),
			Vector2(hole.size.x, hole.position.y - sh.position.y)
		),
		Rect2(Vector2(hole.position.x, hole.end.y), Vector2(hole.size.x, sh.end.y - hole.end.y)),
	]


func _walls(
	b: RoomBatch,
	root: Node3D,
	wall: Material,
	frame: Material,
	skirt: Material,
	sh: Rect2,
	y0: float,
	h: float
) -> void:
	var t: float = UpperFloor.WALL_HALF * 2.0
	var dz: float = UpperFloor.door_z(_defs)
	var d: float = UpperFloor.DOOR_HALF_M
	# Süd und West: volle Wände.
	b.box(
		wall, Vector3(sh.get_center().x, y0 + h * 0.5, sh.position.y), Vector3(sh.size.x + t, h, t)
	)
	b.box(wall, Vector3(sh.position.x, y0 + h * 0.5, sh.get_center().y), Vector3(t, h, sh.size.y))
	# Ost: Fensterband der Lounge (Süd) mit Glastür, Wand des Büros (Nord).
	var east: float = sh.end.x
	var win_lo: float = sh.position.y + 0.5
	var win_hi: float = UpperFloor.PARTITION_Z - 0.5
	_band(b, root, wall, frame, east, true, Vector2(win_lo, win_hi), y0, h, Vector2(dz, d))
	b.box(
		wall,
		Vector3(east, y0 + h * 0.5, (UpperFloor.PARTITION_Z + sh.end.y) * 0.5),
		Vector3(t, h, sh.end.y - UpperFloor.PARTITION_Z + 0.2)
	)
	b.box(
		wall,
		Vector3(east, y0 + h * 0.5, (sh.position.y + win_lo) * 0.5),
		Vector3(t, h, win_lo - sh.position.y)
	)
	b.box(
		wall,
		Vector3(east, y0 + h * 0.5, (win_hi + UpperFloor.PARTITION_Z) * 0.5),
		Vector3(t, h, UpperFloor.PARTITION_Z - win_hi)
	)
	# Nord: Fensterband über die Breite des Büros.
	var north_span: Vector2 = Vector2(sh.position.x + 0.8, sh.end.x - 0.8)
	_band(b, root, wall, frame, sh.end.y, false, north_span, y0, h, Vector2(-1.0, 0.0))
	b.box(wall, Vector3(sh.position.x + 0.4, y0 + h * 0.5, sh.end.y), Vector3(0.8, h, t))
	b.box(wall, Vector3(sh.end.x - 0.4, y0 + h * 0.5, sh.end.y), Vector3(0.8, h, t))
	# Trennwand mit Durchgang.
	var pz: float = UpperFloor.PARTITION_Z
	var x0: float = UpperFloor.OPENING_X0
	var x1: float = UpperFloor.OPENING_X1
	b.box(
		wall,
		Vector3((sh.position.x + x0) * 0.5, y0 + h * 0.5, pz),
		Vector3(x0 - sh.position.x, h, 0.2)
	)
	b.box(wall, Vector3((x1 + sh.end.x) * 0.5, y0 + h * 0.5, pz), Vector3(sh.end.x - x1, h, 0.2))
	b.box(wall, Vector3((x0 + x1) * 0.5, y0 + h - 0.35, pz), Vector3(x1 - x0, 0.7, 0.2))
	# Sockelleisten innen (Lounge und Büro).
	b.box(
		skirt,
		Vector3(sh.get_center().x, y0 + 0.07, sh.position.y + 0.21),
		Vector3(sh.size.x - 0.4, 0.14, 0.03)
	)
	b.box(
		skirt,
		Vector3(sh.position.x + 0.21, y0 + 0.07, sh.get_center().y),
		Vector3(0.03, 0.14, sh.size.y - 0.4)
	)


## Fensterband in einer Wand: [param along_z] true = Wand läuft in z (Ost). Zwischen [param lo] und
## [param hi] ([param span]) eine Öffnung von SILL_M bis TOP_M mit Pfosten; bei [param door]
## (z, halbe Breite) mit z >= 0 eine Glastür bis zum Boden.
func _band(
	b: RoomBatch,
	root: Node3D,
	wall: Material,
	frame: Material,
	line: float,
	along_z: bool,
	span: Vector2,
	y0: float,
	h: float,
	door: Vector2
) -> void:
	var lo: float = span.x
	var hi: float = span.y
	var door_z: float = door.x
	var door_half: float = door.y
	var t: float = UpperFloor.WALL_HALF * 2.0
	var width: float = hi - lo
	# Brüstung (ohne die Tür) und Sturz.
	if door_z >= 0.0:
		_seg(b, wall, line, along_z, lo, door_z - door_half, y0, y0 + SILL_M, t)
		_seg(b, wall, line, along_z, door_z + door_half, hi, y0, y0 + SILL_M, t)
	else:
		_seg(b, wall, line, along_z, lo, hi, y0, y0 + SILL_M, t)
	_seg(b, wall, line, along_z, lo, hi, y0 + TOP_M, y0 + h, t)
	# Rahmen oben und unten, Pfosten alle 2,4 m, Türzarge.
	_seg(b, frame, line, along_z, lo, hi, y0 + TOP_M - FRAME_T, y0 + TOP_M, t * 0.5)
	_seg(b, frame, line, along_z, lo, hi, y0 + SILL_M, y0 + SILL_M + FRAME_T, t * 0.5)
	var panes: int = maxi(roundi(width / 2.4), 1)
	for k: int in range(0, panes + 1):
		var p: float = lo + width * float(k) / float(panes)
		if door_z >= 0.0 and absf(p - door_z) < door_half + 0.4:
			continue
		_seg(
			b,
			frame,
			line,
			along_z,
			p - FRAME_T * 0.5,
			p + FRAME_T * 0.5,
			y0 + SILL_M,
			y0 + TOP_M,
			t * 0.5
		)
	if door_z >= 0.0:
		for s: float in [-1.0, 1.0]:
			var p2: float = door_z + s * door_half
			_seg(
				b,
				frame,
				line,
				along_z,
				p2 - FRAME_T * 0.5,
				p2 + FRAME_T * 0.5,
				y0,
				y0 + TOP_M,
				t * 0.5
			)
		# Offene Schiebetür: das Glasblatt steht seitlich vor der Wand.
		var leaf: float = door_z + door_half + 0.5
		_seg(
			b,
			frame,
			line - 0.15,
			along_z,
			leaf - 0.5,
			leaf + 0.5,
			y0 + 0.02,
			y0 + TOP_M - 0.05,
			0.02
		)
	# Glas: eine Scheibe je Feld (klar, Aussicht dahinter).
	var inward: Vector2 = Vector2(-1.0, 0.0) if along_z else Vector2(0.0, -1.0)
	var parts: Array[Vector2] = []
	if door_z >= 0.0:
		parts.append(Vector2(lo, door_z - door_half))
		parts.append(Vector2(door_z + door_half, hi))
		parts.append(Vector2(door_z - door_half, door_z + door_half))
	else:
		parts.append(Vector2(lo, hi))
	for i: int in parts.size():
		var pr: Vector2 = parts[i]
		var cc: float = (pr.x + pr.y) * 0.5
		var is_door: bool = door_z >= 0.0 and i == 2
		var ymin: float = y0 if is_door else y0 + SILL_M
		var ymax: float = y0 + TOP_M
		if is_door:
			continue
		var center: Vector3 = (
			Vector3(line, (ymin + ymax) * 0.5, cc)
			if along_z
			else Vector3(cc, (ymin + ymax) * 0.5, line)
		)
		WindowPane.build(root, center, Vector2(pr.y - pr.x, ymax - ymin), inward, true)


## Wandstück als Quader: Wand läuft in z ([param along_z]) oder x, von [param a] bis [param z],
## Höhe [param y0]..[param y1], Dicke [param t] (0 = 0,02 m).
func _seg(
	b: RoomBatch,
	mat: Material,
	line: float,
	along_z: bool,
	a: float,
	z: float,
	y0: float,
	y1: float,
	t: float
) -> void:
	var th: float = maxf(t, 0.02)
	var length: float = z - a
	if length <= 0.001 or y1 - y0 <= 0.001:
		return
	var c: float = (a + z) * 0.5
	if along_z:
		b.box(mat, Vector3(line, (y0 + y1) * 0.5, c), Vector3(th, y1 - y0, length))
	else:
		b.box(mat, Vector3(c, (y0 + y1) * 0.5, line), Vector3(length, y1 - y0, th))


# --- Einrichtung -----------------------------------------------------------------------------


func _props(b: RoomBatch, root: Node3D, y0: float) -> void:
	var sofa: Material = RoomMats.flat(Color(0.12, 0.3, 0.33), 0.9)
	var cushion: Material = RoomMats.flat(Color(0.16, 0.4, 0.43), 0.95)
	var wood: Material = RoomMats.flat(Color(0.3, 0.17, 0.1), 0.6)
	var dark: Material = RoomMats.flat(Color(0.08, 0.08, 0.09), 0.7)
	var leaf: Material = RoomMats.flat(Color(0.16, 0.4, 0.2), 0.9)
	var pot: Material = RoomMats.flat(Color(0.55, 0.5, 0.45), 0.8)
	# Lounge: Sofa vor der Westwand, zwei Sessel, Couchtisch, Theke an der Südwand, Pflanzen.
	_sofa(b, sofa, cushion, Vector3(39.4, y0, 11.5), 2.4, true)
	_sofa(b, sofa, cushion, Vector3(44.4, y0, 12.6), 1.0, false)
	_sofa(b, sofa, cushion, Vector3(46.2, y0, 12.6), 1.0, false)
	b.box(wood, Vector3(44.4, y0 + 0.2, 10.6), Vector3(1.8, 0.4, 0.9))
	b.box(wood, Vector3(45.6, y0 + 0.55, 6.7), Vector3(3.6, 1.1, 0.7))
	b.box(dark, Vector3(45.6, y0 + 1.12, 6.7), Vector3(3.7, 0.05, 0.8))
	for p: Vector2 in [Vector2(47.0, 13.4), Vector2(39.0, 14.4), Vector2(47.0, 25.0)]:
		b.box(pot, Vector3(p.x, y0 + 0.25, p.y), Vector3(0.5, 0.5, 0.5))
		b.box(leaf, Vector3(p.x, y0 + 0.95, p.y), Vector3(0.9, 0.9, 0.9))
	# Büro: Schreibtisch, Sessel, Regalwand an der Westwand, Besprechungstisch.
	b.box(wood, Vector3(43.0, y0 + 0.72, 21.5), Vector3(2.6, 0.06, 1.2))
	b.box(wood, Vector3(41.9, y0 + 0.36, 21.5), Vector3(0.1, 0.72, 1.1))
	b.box(wood, Vector3(44.1, y0 + 0.36, 21.5), Vector3(0.1, 0.72, 1.1))
	b.box(dark, Vector3(43.0, y0 + 0.5, 23.0), Vector3(0.7, 0.9, 0.7))
	b.box(dark, Vector3(39.1, y0 + 1.1, 20.5), Vector3(0.5, 2.2, 6.0))
	b.box(wood, Vector3(40.6, y0 + 0.74, 17.8), Vector3(2.0, 0.06, 1.0))
	b.box(dark, Vector3(40.6, y0 + 0.36, 17.8), Vector3(0.2, 0.72, 0.2))
	# Bild an der Trennwand (Lounge-Seite) und Schild am Durchgang.
	b.panel(RoomMats.picture("poster_a"), Vector3(39.9, y0 + 1.7, 14.88), Vector2(0, -1), 1.5, 1.0)
	_sign(root, "UPPER_LOUNGE_SIGN", Vector3(43.0, y0 + 2.55, 14.88), Vector2(0.0, -1.0))
	_sign(root, "UPPER_BALCONY_SIGN", Vector3(51.33, y0 + 0.62, 8.4), Vector2(-1.0, 0.0))


func _sofa(
	b: RoomBatch, mat: Material, cushion: Material, at: Vector3, length: float, along_z: bool
) -> void:
	var size: Vector3 = Vector3(0.9, 0.45, length) if along_z else Vector3(length, 0.45, 0.9)
	b.box(mat, at + Vector3(0.0, 0.225, 0.0), size)
	var back: Vector3 = Vector3(0.2, 0.5, length) if along_z else Vector3(length, 0.5, 0.2)
	var off: Vector3 = Vector3(-0.35, 0.65, 0.0) if along_z else Vector3(0.0, 0.65, 0.35)
	b.box(mat, at + off, back)
	var seat: Vector3 = (
		Vector3(0.6, 0.12, length - 0.2) if along_z else Vector3(length - 0.2, 0.12, 0.6)
	)
	b.box(cushion, at + Vector3(0.1 if along_z else 0.0, 0.5, 0.0 if along_z else -0.1), seat)


## Beschriftung (Label3D) an einer Wand; [param normal] zeigt in den Raum.
func _sign(root: Node3D, key: String, at: Vector3, normal: Vector2) -> void:
	var l: Label3D = Label3D.new()
	l.name = "Sign_" + key
	l.text = tr(key)
	l.pixel_size = 0.004
	l.font_size = 40
	l.outline_size = 6
	l.modulate = Color(0.92, 0.9, 0.82)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = 560.0
	l.position = at
	l.rotation.y = atan2(normal.x, normal.y)
	root.add_child(l)


func _lamps(root: Node3D, y0: float, h: float) -> void:
	var lamp_mat: Material = RoomMats.glow(Color(1.0, 0.95, 0.85), 2.0)
	var b: RoomBatch = RoomBatch.new()
	for p: Vector2 in [
		Vector2(41.0, 10.0), Vector2(45.5, 10.0), Vector2(41.5, 20.5), Vector2(45.0, 20.5)
	]:
		b.box(lamp_mat, Vector3(p.x, y0 + h - 0.03, p.y), Vector3(1.4, 0.05, 0.5))
		var l: OmniLight3D = OmniLight3D.new()
		l.light_color = Color(1.0, 0.93, 0.82)
		l.light_energy = 0.9
		l.omni_range = 9.0
		l.shadow_enabled = false
		l.position = Vector3(p.x, y0 + h - 0.5, p.y)
		l.set_meta("base_energy", 0.9)
		l.add_to_group(LAMP_GROUP)
		root.add_child(l)
	b.flush(root, "Lamps")


# --- Balkon, Schacht, Aussicht ---------------------------------------------------------------


func _balcony(root: Node3D, plat: Rect2, y0: float) -> void:
	var b: RoomBatch = RoomBatch.new()
	var metal: Material = RoomMats.flat(Color(0.12, 0.13, 0.14), 0.5, 0.4)
	var glass: Material = _rail_glass()
	var corners: Array[Vector3] = [
		Vector3(plat.end.x - 0.05, y0, plat.position.y + 0.05),
		Vector3(plat.end.x - 0.05, y0, plat.end.y - 0.05),
		Vector3(plat.position.x, y0, plat.end.y - 0.05),
		Vector3(plat.position.x, y0, plat.position.y + 0.05),
	]
	var rail_h: float = UpperFloor.RAIL_H
	for i: int in corners.size():
		var a: Vector3 = corners[i]
		var c: Vector3 = corners[(i + 1) % corners.size()]
		if i == 3:
			continue
		b.box(metal, a + Vector3(0.0, rail_h * 0.5, 0.0), Vector3(0.07, rail_h, 0.07))
		var mid: Vector3 = (a + c) * 0.5
		var span: Vector3 = (c - a).abs()
		b.box(
			metal,
			mid + Vector3(0.0, rail_h, 0.0),
			Vector3(maxf(span.x, 0.06), 0.06, maxf(span.z, 0.06))
		)
		b.box(
			metal,
			mid + Vector3(0.0, 0.1, 0.0),
			Vector3(maxf(span.x, 0.04), 0.04, maxf(span.z, 0.04))
		)
		var pane: Vector3 = Vector3(maxf(span.x, 0.02), rail_h - 0.15, maxf(span.z, 0.02))
		b.box(glass, mid + Vector3(0.0, rail_h * 0.5, 0.0), pane)
	b.box(
		metal,
		Vector3(plat.end.x - 0.05, y0 + rail_h * 0.5, plat.position.y + 0.05),
		Vector3(0.07, rail_h, 0.07)
	)
	# Zwei Stühle und ein Tisch laden zur Pause ein.
	var wood: Material = RoomMats.flat(Color(0.3, 0.17, 0.1), 0.6)
	b.box(
		wood,
		Vector3(plat.get_center().x + 0.6, y0 + 0.4, plat.get_center().y + 1.6),
		Vector3(0.7, 0.05, 0.7)
	)
	b.box(
		metal,
		Vector3(plat.get_center().x + 0.6, y0 + 0.2, plat.get_center().y + 1.6),
		Vector3(0.06, 0.4, 0.06)
	)
	b.box(
		metal,
		Vector3(plat.get_center().x + 0.6, y0 + 0.25, plat.get_center().y + 0.8),
		Vector3(0.45, 0.5, 0.45)
	)
	b.box(
		metal,
		Vector3(plat.get_center().x + 0.6, y0 + 0.25, plat.get_center().y + 2.4),
		Vector3(0.45, 0.5, 0.45)
	)
	b.flush(root, "Balcony")


## Klares Glas der Balkonbrüstung (durchsichtig, beidseitig).
func _rail_glass() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.9, 0.95, 0.16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.05
	return m


## Platzhalter des späteren Fahrstuhls: ein verkleideter Schacht mit Schild (nicht nutzbar).
func _lift(root: Node3D, y0: float) -> void:
	var lift: DefsUpper.LiftDef = _defs.base.upper.lift
	if lift.shaft.size.x <= 0.0:
		return
	var b: RoomBatch = RoomBatch.new()
	var h: float = UpperFloor.height_m(_defs)
	var c: Vector2 = lift.shaft.get_center()
	b.box(
		RoomMats.tiled("plywood", 3),
		Vector3(c.x, y0 + h * 0.5, c.y),
		Vector3(lift.shaft.size.x, h, lift.shaft.size.y)
	)
	b.box(
		RoomMats.tiled("hazard", 3),
		Vector3(c.x, y0 + 0.2, lift.shaft.position.y - 0.02),
		Vector3(lift.shaft.size.x, 0.3, 0.03)
	)
	b.flush(root, "LiftShaft")
	_sign(
		root,
		"UPPER_LIFT_SIGN",
		Vector3(c.x, y0 + 1.7, lift.shaft.position.y - 0.05),
		Vector2(0.0, -1.0)
	)


func _views(root: Node3D, sh: Rect2, plat: Rect2) -> void:
	if not ResourceLoader.exists(OUTSIDE_SCRIPT):
		return
	# Balkon: eigener Anker hinter der Platte, breiter Bogen. Büro: Anker hinter der Nordwand.
	_anchor(
		root,
		Vector3(plat.end.x + 0.35, 0.0, plat.get_center().y),
		Vector3(-1.0, 0.0, 0.0),
		BALCONY_VIEW_W,
		"E"
	)
	_anchor(
		root,
		Vector3(sh.get_center().x, 0.0, sh.end.y + 0.65),
		Vector3(0.0, 0.0, -1.0),
		sh.size.x - 1.6,
		"N"
	)


func _anchor(root: Node3D, at: Vector3, inward: Vector3, width: float, wall_id: String) -> void:
	var a: Node3D = Node3D.new()
	a.name = "outside_anchor"
	a.position = at
	a.rotation.y = atan2(inward.x, inward.z)
	a.set_meta("free_m", 15.0)
	a.set_meta("width_m", width)
	a.set_meta("sill_m", SILL_M)
	a.set_meta("wall", wall_id)
	a.set_meta("storey", 1)
	a.add_to_group(OUTSIDE_GROUP)
	root.add_child(a)
	var view: OutsideView = OutsideView.attach(a, &"morgen", width)
	view.attached_to_rooms = true
	view.active_range_m = VIEW_RANGE_M

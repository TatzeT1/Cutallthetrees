class_name WorldBorderView
extends Node3D
## Sichtbare Weltgrenze (User-Entscheidung Weltgrenze 2026-12-05, [WorldBorder]): ein Zaun aus
## Pfosten mit rot-weißem Flatterband rund um die Konzessionsfläche, alle [constant SIGN_EVERY]
## Pfosten ein gelbes Schild („Fläche nicht lizenziert“, Label3D nur an den nächsten Schildern).
## Der ganze Ring besteht aus ein paar MultiMesh/Mesh-Aufrufen und ist auch aus der Luft zu sehen.
## Dazu der Hinweistext am Rand ([signal hint]) und die Spielstand-Korrektur ([method valid_spot]).
## Einfache Geometrie, kein Fremd-Asset.

signal hint(key: String)

## Pfostenabstand entlang der Grenze (m) und Pfostenhöhe (m).
const POST_GAP: float = 10.0
const POST_HEIGHT: float = 3.4
## Flatterband: Höhe über Grund (m), Breite (m), Streifenlänge (m).
const TAPE_Y: float = 1.25
const TAPE_WIDTH: float = 0.3
const STRIPE: float = 1.7
const SIGN_EVERY: int = 3
const SIGN_SIZE: Vector3 = Vector3(6.0, 2.4, 0.08)
const SIGN_Y: float = 3.6
## Dünner roter Vorhang (Höhe m, Deckkraft unten): macht die Grenze aus der Luft und von Weitem
## lesbar, wo Pfosten und Band zu klein sind.
const CURTAIN_HEIGHT: float = 30.0
const CURTAIN_ALPHA: float = 0.2
## Schilder mit Text: nächste N innerhalb dieser Entfernung (m).
const LABELS: int = 4
const LABEL_RANGE: float = 140.0
const CHECK_INTERVAL: float = 0.25
## So lange (s) ruht der Hinweis nach dem Erscheinen.
const HINT_GAP: float = 9.0

var border: WorldBorder = null
var _origin: WorldOrigin = null
var _terrain: Terrain = null
var _camera: Callable = Callable()
var _signs: PackedVector3Array = PackedVector3Array()
var _sign_yaw: PackedFloat32Array = PackedFloat32Array()
var _labels: Array[Label3D] = []
var _expansions: int = -1
var _acc: float = 0.0
var _hint_left: float = 0.0
var _posts_mm: MultiMeshInstance3D = null
var _signs_mm: MultiMeshInstance3D = null
var _tape: MeshInstance3D = null
var _curtain: MeshInstance3D = null
var _mat_tape: StandardMaterial3D = null


## Baut Grenze und Ring für [param world] (Muster, Gelände, Spieler) und hängt sie ein.
static func attach(world: GameWorld) -> WorldBorderView:
	var expn: int = 0
	if GameManager.is_running():
		expn = GameManager.session.state.concession_expansions
	# Im Benchmark (--benchmark) läuft die Szene vor start_new: dann sind die Defs noch nicht da.
	var defs: Defs = GameManager.defs if GameManager.defs != null else Defs.load_file()
	var b: WorldBorder = WorldBorder.from_pattern(world.renderer.pattern, defs.world, expn)
	var v: WorldBorderView = WorldBorderView.new()
	world.add_child(v)
	var cam: Callable = func() -> Vector3: return world.rig.camera().global_position
	v.setup(b, world.origin, world.renderer.terrain, cam)
	world.rig.border = b
	world.rig.border_origin = world.origin
	v.hint.connect(func(key: String) -> void: world.interact.notice.emit(key))
	return v


## [param p_camera]: Callable() -> Vector3 (lokale Kameralage).
func setup(
	p_border: WorldBorder, p_origin: WorldOrigin, p_terrain: Terrain, p_camera: Callable
) -> void:
	border = p_border
	_origin = p_origin
	_terrain = p_terrain
	_camera = p_camera
	name = "WorldBorderView"
	for i: int in LABELS:
		var l: Label3D = Label3D.new()
		l.text = "BORDER_SIGN"
		l.font_size = 84
		l.pixel_size = 0.0075
		l.modulate = Color(0.12, 0.1, 0.08)
		l.outline_size = 0
		l.width = 740.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.shaded = false
		l.double_sided = false
		l.visible = false
		add_child(l)
		_labels.append(l)
	rebuild()


## Nach einer Änderung der Konzession: Ring neu bauen.
func rebuild() -> void:
	_expansions = border.expansions
	_clear()
	var n: int = maxi(ceili(_ring_length() / POST_GAP), 12)
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in n:
		var th: float = TAU * float(i) / float(n)
		var r: float = border.limit_at(th)
		var x: float = cos(th) * r
		var z: float = sin(th) * r
		pts.append(Vector3(x, _ground(x, z), z))
	_build_posts(pts)
	_build_tape(pts)
	_build_curtain(pts)
	_build_signs(pts)


func _ring_length() -> float:
	var pl: PackedVector2Array = border.polyline(48)
	var total: float = 0.0
	for i: int in pl.size():
		total += pl[i].distance_to(pl[(i + 1) % pl.size()])
	return total


func _ground(x: float, z: float) -> float:
	return _terrain.height(x, z) if _terrain != null else 0.0


func _clear() -> void:
	for n: Node in [_posts_mm, _signs_mm, _tape, _curtain]:
		if n != null:
			n.queue_free()
	_posts_mm = null
	_signs_mm = null
	_tape = null
	_curtain = null
	_signs = PackedVector3Array()
	_sign_yaw = PackedFloat32Array()


func _material(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _multi(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-4000, -300, -4000), Vector3(8000, 1200, 8000))
	add_child(inst)
	return inst


func _build_posts(pts: PackedVector3Array) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.16, POST_HEIGHT, 0.16)
	_posts_mm = _multi(box, _material(Color(0.42, 0.3, 0.18)), pts.size())
	for i: int in pts.size():
		var p: Vector3 = pts[i] + Vector3(0.0, POST_HEIGHT * 0.5 - 0.3, 0.0)
		_posts_mm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))


func _build_tape(pts: PackedVector3Array) -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	var red: Color = Color(0.82, 0.12, 0.1)
	var white: Color = Color(0.94, 0.94, 0.92)
	var n: int = pts.size()
	var k: int = 0
	for i: int in n:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % n]
		var parts: int = maxi(int(a.distance_to(b) / STRIPE), 1)
		for s: int in parts:
			var p0: Vector3 = a.lerp(b, float(s) / float(parts))
			var p1: Vector3 = a.lerp(b, float(s + 1) / float(parts))
			var c: Color = red if (k % 2) == 0 else white
			var base: int = verts.size()
			verts.append(p0 + Vector3(0.0, TAPE_Y - TAPE_WIDTH * 0.5, 0.0))
			verts.append(p1 + Vector3(0.0, TAPE_Y - TAPE_WIDTH * 0.5, 0.0))
			verts.append(p1 + Vector3(0.0, TAPE_Y + TAPE_WIDTH * 0.5, 0.0))
			verts.append(p0 + Vector3(0.0, TAPE_Y + TAPE_WIDTH * 0.5, 0.0))
			for _q: int in 4:
				cols.append(c)
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			k += 1
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4000, -300, -4000), Vector3(8000, 1200, 8000))
	_mat_tape = _material(Color.WHITE, 0.7)
	_mat_tape.vertex_color_use_as_albedo = true
	_mat_tape.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tape = MeshInstance3D.new()
	_tape.mesh = mesh
	_tape.material_override = _mat_tape
	_tape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tape)


func _build_curtain(pts: PackedVector3Array) -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	var low: Color = Color(0.9, 0.15, 0.1, CURTAIN_ALPHA)
	var high: Color = Color(0.9, 0.15, 0.1, 0.0)
	var n: int = pts.size()
	for i: int in n:
		var a: Vector3 = pts[i] - Vector3(0.0, 1.0, 0.0)
		var b: Vector3 = pts[(i + 1) % n] - Vector3(0.0, 1.0, 0.0)
		var base: int = verts.size()
		verts.append(a)
		verts.append(b)
		verts.append(b + Vector3(0.0, CURTAIN_HEIGHT, 0.0))
		verts.append(a + Vector3(0.0, CURTAIN_HEIGHT, 0.0))
		cols.append_array(PackedColorArray([low, low, high, high]))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4000, -300, -4000), Vector3(8000, 1200, 8000))
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	_curtain = MeshInstance3D.new()
	_curtain.mesh = mesh
	_curtain.material_override = m
	_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curtain)


func _build_signs(pts: PackedVector3Array) -> void:
	var count: int = ceili(float(pts.size()) / float(SIGN_EVERY))
	var plank: BoxMesh = BoxMesh.new()
	plank.size = SIGN_SIZE
	_signs_mm = _multi(plank, _material(Color(0.96, 0.78, 0.12), 0.6), count)
	for j: int in count:
		var p: Vector3 = pts[j * SIGN_EVERY]
		var inward: Vector2 = -Vector2(p.x, p.z).normalized()
		var yaw: float = atan2(inward.x, inward.y)
		var at: Vector3 = p + Vector3(inward.x, 0.0, inward.y) * 0.12 + Vector3(0.0, SIGN_Y, 0.0)
		_signs_mm.multimesh.set_instance_transform(j, Transform3D(Basis(Vector3.UP, yaw), at))
		_signs.append(at)
		_sign_yaw.append(yaw)


func _process(delta: float) -> void:
	# Der Ring liegt in Weltkoordinaten; der Render-Ursprung wandert beim Verlagern mit.
	position = Vector3(-_origin.x, 0.0, -_origin.z)
	_acc += delta
	_hint_left -= delta
	if _acc < CHECK_INTERVAL:
		return
	_acc = 0.0
	if GameManager.is_running():
		border.expansions = GameManager.session.state.concession_expansions
	if border.expansions != _expansions:
		rebuild()
	var eye: Vector3 = _camera.call()
	_place_labels(Vector2(eye.x + _origin.x, eye.z + _origin.z))
	if _hint_left <= 0.0 and border.warns(eye.x + _origin.x, eye.z + _origin.z):
		_hint_left = HINT_GAP
		hint.emit("HINT_BORDER")


func _place_labels(cam: Vector2) -> void:
	var best: Array[Vector2] = []
	for j: int in _signs.size():
		var d: float = Vector2(_signs[j].x, _signs[j].z).distance_to(cam)
		if d < LABEL_RANGE:
			best.append(Vector2(d, float(j)))
	best.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for i: int in _labels.size():
		var l: Label3D = _labels[i]
		l.visible = i < best.size()
		if not l.visible:
			continue
		var j: int = int(best[i].y)
		var rot: Basis = Basis(Vector3.UP, _sign_yaw[j])
		l.transform = Transform3D(rot, _signs[j] + rot.z * (SIGN_SIZE.z * 0.5 + 0.01))


## Nächster gültiger Spielpunkt (Welt-x/z) zu (wx, wz) – für den geladenen Spielstand.
func valid_spot(wx: float, wz: float) -> Vector2:
	return border.nearest_valid(Vector2(wx, wz))

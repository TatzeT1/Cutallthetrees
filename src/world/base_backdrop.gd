class_name BaseBackdrop
extends Node3D
## Panorama hinter den Glaswänden der Basis (Paket B13, ab Stufe 3): ein Ring aus Bergen mit
## Schneekappen und Tannenwald um das Gebäude, eine grüne Ebene darunter. Billige Kulisse
## (wenige hundert Dreiecke, ohne Schatten); Helligkeit nach der Tageszeit ([method set_day]).

const CENTER: Vector3 = Vector3(32.0, 0.0, -54.0)
const RING_M: float = 380.0
const MOUNTAINS: int = 22
const FOREST: int = 70
const SEED: int = 20261205

var _mats: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []


func _ready() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var ground: CylinderMesh = CylinderMesh.new()
	ground.top_radius = RING_M * 1.3
	ground.bottom_radius = RING_M * 1.3
	ground.height = 0.1
	ground.radial_segments = 24
	ground.rings = 1
	_spawn(ground, Color(0.22, 0.42, 0.2), Vector3(CENTER.x, -0.3, CENTER.z), 1.0)
	for i: int in MOUNTAINS:
		var a: float = TAU * (float(i) + rng.randf() * 0.7) / float(MOUNTAINS)
		var r: float = RING_M * rng.randf_range(0.85, 1.2)
		var hgt: float = rng.randf_range(90.0, 190.0)
		var w: float = hgt * rng.randf_range(0.9, 1.5)
		var pos: Vector3 = CENTER + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var cone: CylinderMesh = CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = w
		cone.height = hgt
		cone.radial_segments = 6
		cone.rings = 1
		_spawn(cone, Color(0.42, 0.5, 0.6), pos + Vector3(0.0, hgt * 0.5, 0.0), rng.randf())
		var cap: CylinderMesh = CylinderMesh.new()
		cap.top_radius = 0.0
		cap.bottom_radius = w * 0.34
		cap.height = hgt * 0.34
		cap.radial_segments = 6
		cap.rings = 1
		_spawn(cap, Color(0.94, 0.96, 1.0), pos + Vector3(0.0, hgt * 0.83, 0.0), 0.0)
	var tree: CylinderMesh = CylinderMesh.new()
	tree.top_radius = 0.0
	tree.bottom_radius = 7.0
	tree.height = 24.0
	tree.radial_segments = 5
	tree.rings = 1
	for i: int in FOREST:
		var a2: float = rng.randf() * TAU
		var r2: float = rng.randf_range(90.0, 260.0)
		var p: Vector3 = CENTER + Vector3(cos(a2) * r2, 12.0, sin(a2) * r2)
		var s: float = rng.randf_range(0.8, 1.7)
		_spawn(tree, Color(0.13, 0.32, 0.17), p, rng.randf(), Vector3(s, s, s))


func _spawn(
	m: PrimitiveMesh, color: Color, pos: Vector3, tint: float, scl: Vector3 = Vector3.ONE
) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.12 * tint)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if m is CylinderMesh else BaseMaterial3D.CULL_BACK
	_mats.append(mat)
	_base_colors.append(mat.albedo_color)
	m.material = mat
	var n: MeshInstance3D = MeshInstance3D.new()
	n.mesh = m
	n.position = pos
	n.scale = scl
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


## Helligkeit 0 (Nacht) .. 1 (Tag).
func set_day(day: float) -> void:
	var k: float = lerpf(0.12, 1.0, clampf(day, 0.0, 1.0))
	for i: int in _mats.size():
		var c: Color = _base_colors[i]
		_mats[i].albedo_color = Color(c.r * k, c.g * k, c.b * k * lerpf(1.3, 1.0, day))

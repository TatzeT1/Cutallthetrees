class_name FuseBox
extends Node3D
## Sicherungskasten an der Wand des Start-Raums (Upgrade „Leuchtmittel tauschen“, [BaseLight]):
## ein grauer Blechkasten mit Kontrollleuchte (rot, solange das Leuchtmittel fehlt; danach grün).
## Beantwortet die Blickprüfung ([method ray_hit]). Aus Quadern gebaut, ohne Modell-Datei.

const COLOR_BODY: Color = Color(0.42, 0.44, 0.43)
const COLOR_PANEL: Color = Color(0.3, 0.32, 0.31)
const COLOR_WARN: Color = Color(1.0, 0.25, 0.15)
const COLOR_OK: Color = Color(0.3, 1.0, 0.45)

## Hüllquader im Koordinatensystem des Kastens.
var box: AABB = AABB()

var _lamp_mat: StandardMaterial3D = null


## Baut den Kasten an Mitte [param center] (Basis-Koordinaten, x/z) in Höhe [member
## BaseLight.FUSE_Y]; die Vorderseite zeigt nach −z (in den Raum).
func build(center: Vector2, done: bool) -> void:
	name = "FuseBox"
	position = Vector3(center.x, BaseLight.FUSE_Y, center.y)
	var s: Vector3 = BaseLight.FUSE_SIZE
	box = AABB(-s * 0.5, s)
	_part(Vector3.ZERO, s, COLOR_BODY)
	_part(Vector3(0.0, 0.0, -s.z * 0.5 - 0.01), Vector3(s.x * 0.86, s.y * 0.86, 0.03), COLOR_PANEL)
	_part(Vector3(-0.28, -0.1, -s.z * 0.5 - 0.04), Vector3(0.05, 0.3, 0.04), COLOR_BODY)
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.emission_enabled = true
	var lamp: MeshInstance3D = MeshInstance3D.new()
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	lamp.mesh = mesh
	lamp.material_override = _lamp_mat
	lamp.position = Vector3(0.25, 0.38, -s.z * 0.5 - 0.04)
	add_child(lamp)
	set_done(done)


## Kontrollleuchte: grün nach dem Tausch, sonst rot.
func set_done(done: bool) -> void:
	if _lamp_mat == null:
		return
	var c: Color = COLOR_OK if done else COLOR_WARN
	_lamp_mat.albedo_color = c
	_lamp_mat.emission = c
	_lamp_mat.emission_energy_multiplier = 1.4


## Abstand (m) auf dem Blickstrahl, an dem er den Kasten trifft; −1 ohne Treffer.
func ray_hit(from: Vector3, dir: Vector3, max_t: float) -> float:
	return BaseModels.ray_box(self, box, from, dir, max_t)


func _part(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	m.metallic = 0.4
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	add_child(mi)

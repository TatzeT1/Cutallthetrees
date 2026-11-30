class_name AimMarker
extends MeshInstance3D
## Zielmarke am Boden für Fahrzeug-Werkzeuge in der Verfolgersicht (Playtest-Runde 2, Paket A):
## ein flacher Ring (Abwurf, Laser, Fällkopf, Hängesäge) bzw. eine flache Ellipse vor dem
## Räumschild. Abwurf/Laser ohne Tiefentest (auch hinter Kronen und aus großer Höhe sichtbar),
## nahe Marken mit Tiefentest; grün in Reichweite, orange außer Reichweite. Lage und Größe
## liefert [VehicleAim].

const SEGMENTS: int = 48
## Ringbreite als Anteil des Radius.
const RING_WIDTH: float = 0.16
const COLOR_OK: Color = Color(0.45, 0.95, 0.55, 0.85)
const COLOR_FAR: Color = Color(1.0, 0.55, 0.2, 0.85)
## Ellipse des Räumschilds: Tiefe je Halbbreite.
const BLADE_DEPTH: float = 0.45
## Leicht über dem Boden (m).
const LIFT: float = 0.15

## Letzte Marke (Tests).
var shown: VehicleAim.Marker = VehicleAim.Marker.new()
var _mat: StandardMaterial3D = null


func _init() -> void:
	name = "AimMarker"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _ring_mesh()
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.render_priority = 10
	_mat.disable_fog = true
	_mat.albedo_color = COLOR_OK
	material_override = _mat
	visible = false


## Zeigt die Marke [param m] (lokale Koordinaten, Kurs [param heading] für das Schild).
func show_marker(m: VehicleAim.Marker, heading: float = 0.0) -> void:
	shown = m
	if m.shape == VehicleAim.Shape.NONE or m.radius <= 0.0:
		visible = false
		return
	visible = true
	_mat.albedo_color = COLOR_OK if m.in_range else COLOR_FAR
	_mat.no_depth_test = m.overlay
	var depth: float = BLADE_DEPTH if m.shape == VehicleAim.Shape.BLADE else 1.0
	var b: Basis = (
		Basis(Vector3.UP, heading) * Basis.from_scale(Vector3(m.radius, 1.0, m.radius * depth))
	)
	transform = Transform3D(b, m.center + Vector3.UP * LIFT)


static func _ring_mesh() -> ArrayMesh:
	var verts: PackedVector3Array = []
	var inner: float = 1.0 - RING_WIDTH
	for i: int in SEGMENTS:
		var a0: float = TAU * float(i) / float(SEGMENTS)
		var a1: float = TAU * float(i + 1) / float(SEGMENTS)
		var o0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var o1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		verts.append_array(PackedVector3Array([o0, o1, o1 * inner, o0, o1 * inner, o0 * inner]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

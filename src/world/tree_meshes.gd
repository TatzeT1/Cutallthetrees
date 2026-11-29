class_name TreeMeshes
extends RefCounted
## Prozedurale Platzhalter-Bäume in Lebensgröße (flach schattiert, Vertex-Farben, eine
## Fläche = ein Draw-Call pro MultiMesh). Idee aus dem Spike (M0.5), Maße für die Ego-Sicht
## neu gewählt (siehe [ForestLayout]). Dreiecksbudget laut Plan 3.4: Nah-Mesh 92, Fern-LOD 14
## Dreiecke; Stumpf 16 Dreiecke. Echte Modelle kommen mit M5.

const TRUNK_COLOR: Color = Color(0.36, 0.23, 0.13)
const CROWN_COLOR: Color = Color(0.16, 0.43, 0.16)
const CROWN_DARK: Color = Color(0.08, 0.27, 0.1)
const CUT_COLOR: Color = Color(0.78, 0.64, 0.42)
const STUMP_HEIGHT: float = 0.55

var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()


## Nah-Mesh: sechseckiger Stamm (12) + einmal unterteiltes Ikosaeder als Krone (80).
static func near_mesh() -> ArrayMesh:
	var b: TreeMeshes = TreeMeshes.new()
	var r: float = ForestLayout.TRUNK_RADIUS
	b._prism(6, r, r * 0.7, 0.0, ForestLayout.TRUNK_HEIGHT, TRUNK_COLOR)
	b._icosphere(
		Vector3(0.0, ForestLayout.CROWN_CENTER_Y, 0.0),
		Vector3(
			ForestLayout.CROWN_RADIUS, ForestLayout.CROWN_HALF_HEIGHT, ForestLayout.CROWN_RADIUS
		),
		1
	)
	return b._commit()


## Fern-LOD: dreiseitiger Stamm (6) + Oktaeder-Krone (8).
static func far_mesh() -> ArrayMesh:
	var b: TreeMeshes = TreeMeshes.new()
	var r: float = ForestLayout.TRUNK_RADIUS
	b._prism(3, r * 1.2, r * 0.8, 0.0, ForestLayout.TRUNK_HEIGHT, TRUNK_COLOR)
	b._octahedron(
		Vector3(0.0, ForestLayout.CROWN_CENTER_Y, 0.0),
		Vector3(
			ForestLayout.CROWN_RADIUS * 1.05,
			ForestLayout.CROWN_HALF_HEIGHT * 1.1,
			ForestLayout.CROWN_RADIUS * 1.05
		)
	)
	return b._commit()


## Stumpf: sechseckiger Rest des Stamms (12) mit heller Schnittfläche (4).
static func stump_mesh() -> ArrayMesh:
	var b: TreeMeshes = TreeMeshes.new()
	var r: float = ForestLayout.TRUNK_RADIUS
	b._prism(6, r * 1.05, r * 0.95, 0.0, STUMP_HEIGHT, TRUNK_COLOR)
	b._cap(6, r * 0.95, STUMP_HEIGHT, CUT_COLOR)
	return b._commit()


static func triangle_count(mesh: ArrayMesh) -> int:
	var total: int = 0
	for s: int in mesh.get_surface_count():
		var n: int = mesh.surface_get_array_index_len(s)
		if n <= 0:
			n = mesh.surface_get_array_len(s)
		total += floori(n / 3.0)
	return total


## Material mit Vertex-Farbe als Albedo (die Instanzfarbe tönt zusätzlich).
static func material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	return mat


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# Godot nutzt im Uhrzeigersinn orientierte Vorderseiten.
	var n: Vector3 = (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c]:
		_verts.append(v)
		_normals.append(n)
		_colors.append(color)


func _prism(sides: int, r_bottom: float, r_top: float, y0: float, y1: float, color: Color) -> void:
	for i: int in sides:
		var a0: float = TAU * i / sides
		var a1: float = TAU * (i + 1) / sides
		var b0: Vector3 = Vector3(cos(a0) * r_bottom, y0, sin(a0) * r_bottom)
		var b1: Vector3 = Vector3(cos(a1) * r_bottom, y0, sin(a1) * r_bottom)
		var t0: Vector3 = Vector3(cos(a0) * r_top, y1, sin(a0) * r_top)
		var t1: Vector3 = Vector3(cos(a1) * r_top, y1, sin(a1) * r_top)
		_tri(b0, b1, t0, color)
		_tri(b1, t1, t0, color)


## Deckel eines Prismas (Fächer, nach oben gerichtet).
func _cap(sides: int, r: float, y: float, color: Color) -> void:
	var ring: Array[Vector3] = []
	for i: int in sides:
		var a: float = TAU * i / sides
		ring.append(Vector3(cos(a) * r, y, sin(a) * r))
	for i: int in range(1, sides - 1):
		_tri(ring[0], ring[i], ring[i + 1], color)


func _octahedron(center: Vector3, radius: Vector3) -> void:
	var top: Vector3 = center + Vector3(0.0, radius.y, 0.0)
	var bottom: Vector3 = center - Vector3(0.0, radius.y * 0.7, 0.0)
	var ring: Array[Vector3] = []
	for i: int in 4:
		var a: float = TAU * i / 4.0
		ring.append(center + Vector3(cos(a) * radius.x, 0.0, sin(a) * radius.z))
	for i: int in 4:
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % 4]
		_tri(top, p0, p1, CROWN_COLOR)
		_tri(bottom, p1, p0, CROWN_DARK)


func _icosphere(center: Vector3, radius: Vector3, subdivisions: int) -> void:
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = [
		Vector3(-1, t, 0),
		Vector3(1, t, 0),
		Vector3(-1, -t, 0),
		Vector3(1, -t, 0),
		Vector3(0, -1, t),
		Vector3(0, 1, t),
		Vector3(0, -1, -t),
		Vector3(0, 1, -t),
		Vector3(t, 0, -1),
		Vector3(t, 0, 1),
		Vector3(-t, 0, -1),
		Vector3(-t, 0, 1),
	]
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5),
		Vector3i(0, 5, 1),
		Vector3i(0, 1, 7),
		Vector3i(0, 7, 10),
		Vector3i(0, 10, 11),
		Vector3i(1, 5, 9),
		Vector3i(5, 11, 4),
		Vector3i(11, 10, 2),
		Vector3i(10, 7, 6),
		Vector3i(7, 1, 8),
		Vector3i(3, 9, 4),
		Vector3i(3, 4, 2),
		Vector3i(3, 2, 6),
		Vector3i(3, 6, 8),
		Vector3i(3, 8, 9),
		Vector3i(4, 9, 5),
		Vector3i(2, 4, 11),
		Vector3i(6, 2, 10),
		Vector3i(8, 6, 7),
		Vector3i(9, 8, 1),
	]
	for i: int in v.size():
		v[i] = v[i].normalized()
	for _s: int in subdivisions:
		var next: Array[Vector3i] = []
		for f: Vector3i in faces:
			var ab: int = v.size()
			v.append(((v[f.x] + v[f.y]) * 0.5).normalized())
			var bc: int = v.size()
			v.append(((v[f.y] + v[f.z]) * 0.5).normalized())
			var ca: int = v.size()
			v.append(((v[f.z] + v[f.x]) * 0.5).normalized())
			next.append(Vector3i(f.x, ab, ca))
			next.append(Vector3i(f.y, bc, ab))
			next.append(Vector3i(f.z, ca, bc))
			next.append(Vector3i(ab, bc, ca))
		faces = next
	for f: Vector3i in faces:
		var a: Vector3 = center + v[f.x] * radius
		var b: Vector3 = center + v[f.y] * radius
		var c: Vector3 = center + v[f.z] * radius
		var shade: float = clampf(((a + b + c) / 3.0 - center).normalized().y * 0.5 + 0.5, 0.0, 1.0)
		# Ikosaeder-Flächen sind gegen den Uhrzeigersinn definiert -> umdrehen.
		_tri(a, c, b, CROWN_DARK.lerp(CROWN_COLOR, shade))


func _commit() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	return mesh

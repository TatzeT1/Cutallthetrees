class_name TerrainClipmap
extends Node3D
## Geometrie-Clipmap des Bodens (M5.5 Teil 2, Konzept 6.3): [constant LEVELS] quadratische
## Ringe aus [constant CELLS]² Zellen, Zellgröße [constant BASE_CELL] m und je Ring doppelt so
## groß. Jeder Ring rastet auf seine doppelte Zellgröße ein; das Loch für den feineren Ring liegt
## damit immer auf ganzen Zellen und kann nur um eine Zelle wandern – dafür gibt es neun fertige
## Netze. Die Höhe rechnet der Boden-Shader (`terrain.gdshaderinc`); am Außenrand eines Rings
## mittelt er die Höhe der ungeraden Randpunkte aus den Nachbarn, damit die Kante genau auf der
## Kante des gröberen Rings liegt (keine Risse). Die Netze tragen UV.x = 1 (Clipmap-Modus des
## Boden-Shaders). Alles in lokalen Render-Koordinaten.

## Paket W3: 15 statt 14 Ringe (gut 1.000 km statt 524 km), damit aus der Höhe kein Rand des
## Netzes im Bild liegt; die Höhe überblendet im äußeren Teil jedes Rings zum gröberen
## ([ClipmapMorph], kein Springen der Berge beim Bewegen).
const LEVELS: int = 15
const CELLS: int = 64
const BASE_CELL: float = 2.0
## Hüllquader in y (m): Gelände plus Erdkrümmung am Außenrand.
const AABB_BOTTOM: float = -200000.0
const AABB_TOP: float = 3600.0

static var _meshes: Dictionary[int, ArrayMesh] = {}

var material: ShaderMaterial
var _levels: Array[MeshInstance3D] = []
var _variant: PackedInt32Array = PackedInt32Array()
var _outer_center: Vector2 = Vector2.ZERO


func build(mat: ShaderMaterial) -> void:
	material = mat
	for lv: int in LEVELS:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Level%d" % lv
		var cell: float = cell_size(lv)
		var key: int = -1 if lv == 0 else 4
		mi.mesh = grid_mesh(key)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var half: float = CELLS * 0.5 + 1.0
		mi.custom_aabb = AABB(
			Vector3(-half, AABB_BOTTOM / cell, -half),
			Vector3(2.0 * half, (AABB_TOP - AABB_BOTTOM) / cell, 2.0 * half)
		)
		mi.scale = Vector3(cell, cell, cell)
		add_child(mi)
		_levels.append(mi)
		_variant.append(key)


## Zellgröße (m) des Rings [param level].
static func cell_size(level: int) -> float:
	return BASE_CELL * pow(2.0, float(level))


## Mitte des Rings [param level] für die Kamera [param cam] (lokal): eingerastet auf die
## doppelte Zellgröße.
static func level_center(level: int, cam: Vector2) -> Vector2:
	var step: float = 2.0 * cell_size(level)
	return Vector2(roundf(cam.x / step) * step, roundf(cam.y / step) * step)


## Lage des Lochs (feinerer Ring) im Ring [param level] in Zellen: −1, 0 oder 1 je Achse.
static func hole_offset(level: int, cam: Vector2) -> Vector2i:
	if level <= 0:
		return Vector2i.ZERO
	var c: float = cell_size(level)
	var d: Vector2 = (level_center(level - 1, cam) - level_center(level, cam)) / c
	return Vector2i(clampi(roundi(d.x), -1, 1), clampi(roundi(d.y), -1, 1))


## Halbe Kantenlänge (m) des äußersten Rings.
static func outer_half() -> float:
	return CELLS * 0.5 * cell_size(LEVELS - 1)


## Folgt der Kamera [param eye] (lokal).
func follow(eye: Vector3) -> void:
	var cam: Vector2 = Vector2(eye.x, eye.z)
	for lv: int in _levels.size():
		var c: Vector2 = level_center(lv, cam)
		_levels[lv].position = Vector3(c.x, 0.0, c.y)
		if lv > 0:
			var off: Vector2i = hole_offset(lv, cam)
			var key: int = (off.x + 1) * 3 + (off.y + 1)
			if key != _variant[lv]:
				_variant[lv] = key
				_levels[lv].mesh = grid_mesh(key)
	_outer_center = level_center(LEVELS - 1, cam)


## Mitte (lokal) und halbe Kante des abgedeckten Quadrats, abzüglich einer Zelle Überlappung
## (für das Loch im Polar-Netz dahinter).
func covered_square() -> Vector3:
	return Vector3(_outer_center.x, _outer_center.y, outer_half() - cell_size(LEVELS - 1))


## Dreiecke aller Ringe (für Tests und Benchmark).
func triangle_count() -> int:
	var n: int = 0
	for mi: MeshInstance3D in _levels:
		n += int((mi.mesh as ArrayMesh).surface_get_array_index_len(0) / 3.0)
	return n


## Netz in Zelleinheiten (Ecken auf ganzen Zahlen, Mitte 0): [param key] = −1 volles Gitter,
## sonst Loch der Breite CELLS/2 um (key / 3 − 1, key % 3 − 1) Zellen versetzt.
static func grid_mesh(key: int) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var n: int = CELLS
	var half: int = n >> 1
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for z: int in n + 1:
		for x: int in n + 1:
			verts.append(Vector3(x - half, 0.0, z - half))
			uvs.append(Vector2(1.0, 0.0))
	var hole: bool = key >= 0
	var hx: int = int(key / 3.0) - 1 if hole else 0
	var hz: int = key % 3 - 1 if hole else 0
	var q: int = n >> 2
	var idx: PackedInt32Array = PackedInt32Array()
	for z: int in n:
		for x: int in n:
			var cx: int = x - half
			var cz: int = z - half
			if hole and cx >= hx - q and cx < hx + q and cz >= hz - q and cz < hz + q:
				continue
			var a: int = z * (n + 1) + x
			var b: int = a + 1
			var c: int = a + n + 1
			var d: int = c + 1
			# Diagonale abwechselnd (gleichmäßigere Facetten).
			if (cx + cz) & 1 == 0:
				idx.append_array(PackedInt32Array([a, b, d, a, d, c]))
			else:
				idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh

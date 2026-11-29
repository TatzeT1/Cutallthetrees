class_name ClumpMeshes
extends RefCounted
## Meshes der Baumgruppen-Kacheln (Plan 3.4 ab Stufe 3), Einheitskachel 1 × 1 (die Instanz
## skaliert auf die Kachelgröße):
## - [method near_clump]: mehrere Kronen aus dem Kenney Nature Kit (Rollen `clump_crowns`
##   der [AssetMap]) dicht an dicht, je Krone eine Laubfarbe der Regenwald-Palette, selten
##   eine blühende Krone. Ein Mesh, eine Fläche, Vertex-Farben.
## - [method far_clump]: Fern-Stufe als gewellter Kronendach-Hügel (prozedural, gleicher
##   Low-Poly-Stil, ~40 Dreiecke), weil die Pakete keine Gruppen-Impostoren enthalten.
## Höhen in Einheiten der Kachel: Kronen 0,55–1,0 (bei 24-m-Kacheln 13–24 m).

const NEAR_CROWNS: int = 8
const SEED: int = 7713


## Kronen-Gruppe aus den Paket-Bäumen.
static func near_clump(map: AssetMap = null) -> ArrayMesh:
	var m: AssetMap = map if map != null else AssetMap.shared()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var weights: PackedFloat32Array = AssetMap.weights_of(m.clump_crowns)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	# Gejittertes Raster, damit die Kronen die Kachel gleichmäßig füllen.
	var slots: Array[Vector2] = []
	for gz: int in 3:
		for gx: int in 3:
			slots.append(Vector2((gx - 1) * 0.33, (gz - 1) * 0.33))
	slots.shuffle()
	for i: int in mini(NEAR_CROWNS, slots.size()):
		var role_name: String = m.clump_crowns[AssetMap.pick_weighted(weights, rng.randf())].role
		var crown: ArrayMesh = AssetMeshes.mesh_for(role_name, m)
		if crown == null:
			continue
		var tint: Color = m.leaf_tints[rng.randi() % m.leaf_tints.size()]
		if rng.randf() < 0.12 and not m.bloom_tints.is_empty():
			tint = m.bloom_tints[rng.randi() % m.bloom_tints.size()]
		var h: float = rng.randf_range(0.55, 1.0)
		var w: float = rng.randf_range(0.42, 0.58)
		var off: Vector2 = (
			slots[i] + Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06))
		)
		var xf: Transform3D = Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w)),
			Vector3(off.x, 0.0, off.y)
		)
		_append(crown, xf, tint, verts, normals, colors, idx)
	return _commit(verts, normals, colors, idx)


## Gewellter Kronendach-Hügel: 4 × 4 Gitter oben, Rand nach unten gezogen.
static func far_clump(palette: Array[Color] = []) -> ArrayMesh:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var pal: Array[Color] = palette
	if pal.is_empty():
		pal = [Color(0.24, 0.61, 0.25), Color(0.49, 0.76, 0.24), Color(0.15, 0.5, 0.25)]
	var n: int = 4
	var grid: Array[Vector3] = []
	var cols: Array[Color] = []
	for gz: int in n:
		for gx: int in n:
			var edge: bool = gx == 0 or gz == 0 or gx == n - 1 or gz == n - 1
			var x: float = (float(gx) / (n - 1) - 0.5) * 1.05
			var z: float = (float(gz) / (n - 1) - 0.5) * 1.05
			var y: float = rng.randf_range(0.2, 0.35) if edge else rng.randf_range(0.6, 0.95)
			grid.append(Vector3(x, y, z))
			cols.append(
				pal[rng.randi() % pal.size()].lerp(Color.WHITE, rng.randf_range(0.08, 0.22))
			)
	var verts: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	for gz: int in n - 1:
		for gx: int in n - 1:
			var a: int = gz * n + gx
			var b: int = a + 1
			var c: int = a + n
			var d: int = c + 1
			_tri(verts, colors, grid[a], grid[b], grid[d], cols[a])
			_tri(verts, colors, grid[a], grid[d], grid[c], cols[d])
	# Seitenwände vom Rand bis zum Boden.
	var ring: Array[int] = []
	for gx: int in n:
		ring.append(gx)
	for gz: int in range(1, n):
		ring.append(gz * n + n - 1)
	for gx: int in range(n - 2, -1, -1):
		ring.append((n - 1) * n + gx)
	for gz: int in range(n - 2, 0, -1):
		ring.append(gz * n)
	for i: int in ring.size():
		var p: Vector3 = grid[ring[i]]
		var q: Vector3 = grid[ring[(i + 1) % ring.size()]]
		var dark: Color = cols[ring[i]].darkened(0.15)
		_tri(verts, colors, p, Vector3(q.x, 0.0, q.z), q, dark)
		_tri(verts, colors, p, Vector3(p.x, 0.0, p.z), Vector3(q.x, 0.0, q.z), dark)
	var normals: PackedVector3Array = PackedVector3Array()
	for i: int in range(0, verts.size(), 3):
		var nrm: Vector3 = (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
		normals.append_array(PackedVector3Array([nrm, nrm, nrm]))
	var idx: PackedInt32Array = PackedInt32Array()
	for i: int in verts.size():
		idx.append(i)
	return _commit(verts, normals, colors, idx)


static func _tri(
	verts: PackedVector3Array,
	colors: PackedColorArray,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	col: Color
) -> void:
	# Godot: Vorderseite im Uhrzeigersinn; die Normale wird danach aus der Reihenfolge
	# berechnet, deshalb so sortieren, dass sie nach außen/oben zeigt.
	var nrm: Vector3 = (c - a).cross(b - a)
	var center: Vector3 = (a + b + c) / 3.0
	var outward: Vector3 = Vector3(center.x, 0.5, center.z)
	if nrm.dot(outward) < 0.0:
		verts.append_array(PackedVector3Array([a, c, b]))
	else:
		verts.append_array(PackedVector3Array([a, b, c]))
	colors.append_array(PackedColorArray([col, col, col]))


static func _append(
	mesh: ArrayMesh,
	xf: Transform3D,
	tint: Color,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	idx: PackedInt32Array
) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var pc: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var pi: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb: Basis = xf.basis.inverse().transposed()
	var base: int = verts.size()
	for i: int in pv.size():
		verts.append(xf * pv[i])
		normals.append((nb * pn[i]).normalized())
		var c: Color = pc[i]
		# Laub ist in der Rolle weiß gebacken und bekommt die Kronenfarbe; Holz bleibt.
		colors.append(tint if c.r > 0.95 and c.g > 0.95 and c.b > 0.95 else c)
	for i: int in pi:
		idx.append(base + i)


static func _commit(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	idx: PackedInt32Array
) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# Variante mit Fall-Welle: Kacheln sinken an der Front ein (M5.5 Teil 4).
	mesh.surface_set_material(0, AssetMeshes.baked_material(0.0, 12.0, true))
	return mesh

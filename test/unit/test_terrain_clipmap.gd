extends GutTest
## TerrainClipmap (src/world, M5.5 Teil 2, Konzept 6.3): Ringe rasten auf die doppelte
## Zellgröße ein, das Loch jedes Rings deckt sich genau mit dem feineren Ring, Netze in
## ganzen Zelleinheiten, Dreieckszahl im Budget.


func test_hole_matches_finer_level_everywhere() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2
	for _i: int in 400:
		var cam: Vector2 = Vector2(
			rng.randf_range(-3000.0, 3000.0), rng.randf_range(-3000.0, 3000.0)
		)
		for lv: int in range(1, TerrainClipmap.LEVELS):
			var c: float = TerrainClipmap.cell_size(lv)
			var center: Vector2 = TerrainClipmap.level_center(lv, cam)
			var fine: Vector2 = TerrainClipmap.level_center(lv - 1, cam)
			var off: Vector2i = TerrainClipmap.hole_offset(lv, cam)
			assert_between(off.x, -1, 1)
			assert_between(off.y, -1, 1)
			# Loch (in Zellen des Rings) = Quadrat des feineren Rings.
			var q: float = TerrainClipmap.CELLS / 4.0
			assert_almost_eq(center.x + (off.x - q) * c, fine.x - q * c, 1e-3)
			assert_almost_eq(center.y + (off.y + q) * c, fine.y + q * c, 1e-3)
			# Die Kamera liegt immer im inneren Viertel des Rings.
			assert_lte(absf(cam.x - center.x), c + 1e-3)


func test_meshes_and_triangles() -> void:
	var full: ArrayMesh = TerrainClipmap.grid_mesh(-1)
	var hole: ArrayMesh = TerrainClipmap.grid_mesh(0)
	var n: int = TerrainClipmap.CELLS
	assert_eq(full.surface_get_array_index_len(0), n * n * 6)
	assert_eq(hole.surface_get_array_index_len(0), (n * n - (n >> 1) * (n >> 1)) * 6)
	var verts: PackedVector3Array = full.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = full.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for i: int in range(0, verts.size(), 97):
		assert_eq(verts[i].x, roundf(verts[i].x), "ganze Zellen")
		assert_eq(uvs[i].x, 1.0, "Clipmap-Modus im Shader")
	var cm: TerrainClipmap = TerrainClipmap.new()
	add_child_autofree(cm)
	cm.build(ShaderMaterial.new())
	cm.follow(Vector3(123.0, 0.0, -45.0))
	var tris: int = cm.triangle_count()
	assert_between(tris, 80000, 100000, "~95.000 Dreiecke (Konzept 6.3)")
	var sq: Vector3 = cm.covered_square()
	assert_gt(sq.z, 400000.0, "deckt mehrere hundert Kilometer ab")

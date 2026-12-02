extends GutTest
## Feuer, Rauch, Funken und Strahlen (Playtest-Runde 2, Paket Q, Teil 4: M4 „identische flache
## Flammenkegel, Rauch aus gestapelten Kugeln, halbtransparente Quadrate im Kettenzug-Finale“).


func _types(mesh: ArrayMesh) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	var uv2: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	for k: int in range(0, uv2.size(), 4):
		var t: int = floori(uv2[k].x + 0.001)
		out[t] = out.get(t, 0) + 1
	return out


func test_flames_have_bed_tongues_and_sparks_with_variation() -> void:
	var m: ArrayMesh = FireFx.flame_mesh()
	var types: Dictionary[int, int] = _types(m)
	assert_eq(types.get(0, 0) as int, 1, "Glutbett")
	assert_gte(types.get(1, 0) as int, 4, "mehrere Zungen")
	assert_gte(types.get(2, 0) as int, 5, "Funken")
	# Zungen unterschiedlich groß und mit eigenem Zufallswert (kein Kegel gleicht dem anderen).
	var uv2: PackedVector2Array = m.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var sizes: Dictionary[float, bool] = {}
	var seeds: Dictionary[float, bool] = {}
	for k: int in range(0, uv2.size(), 4):
		if floori(uv2[k].x + 0.001) == 1:
			sizes[snappedf(uv2[k].y, 0.01)] = true
			seeds[snappedf(fposmod(uv2[k].x, 1.0), 0.001)] = true
	assert_eq(sizes.size(), types[1], "jede Zunge eigene Größe")
	assert_eq(seeds.size(), types[1], "jede Zunge eigener Takt")
	assert_eq(m.surface_get_material(0), FireFx.material(), "ein Material")


func test_smoke_column_rises_from_a_fire_and_is_one_draw_call() -> void:
	var m: ArrayMesh = FireFx.smoke_mesh()
	var types: Dictionary[int, int] = _types(m)
	assert_gte(types.get(3, 0) as int, 16, "Schwaden")
	assert_gt(types.get(1, 0) as int, 0, "Feuer am Fuß")
	assert_eq(m.get_surface_count(), 1)
	var sh: Shader = (m.surface_get_material(0) as ShaderMaterial).shader
	assert_true(sh.code.contains("TIME"), "bewegt sich im Shader, nicht auf der CPU")


func test_textures_are_soft_without_hard_square_edges() -> void:
	var puff: Image = FireFx.puff_texture().get_image()
	assert_gt(puff.get_pixel(32, 32).a, 0.9, "Flocke innen deckend")
	assert_lt(puff.get_pixel(0, 0).a, 0.02, "Ecke durchsichtig")
	assert_lt(puff.get_pixel(32, 0).a, 0.1, "Rand durchsichtig")
	assert_true(puff.has_mipmaps(), "weich auch aus der Ferne")


func _flat(_x: float, _z: float) -> float:
	return 0.0


func test_wildfire_layout_front_ring_varied_and_within_budget() -> void:
	var small: ArrayMesh = FireLayout.flames(7, 8.5, _flat)
	var types: Dictionary[int, int] = _types(small)
	assert_gte(types.get(1, 0) as int, 14, "Front: viele Zungen")
	assert_gte(types.get(2, 0) as int, 8, "Funken an der Front")
	assert_gte(types.get(0, 0) as int, 4, "Glutflecken am Boden")
	var uv2: PackedVector2Array = small.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var sizes: Dictionary[float, bool] = {}
	for k: int in range(0, uv2.size(), 4):
		if floori(uv2[k].x + 0.001) == 1:
			sizes[snappedf(uv2[k].y, 0.1)] = true
	assert_gte(sizes.size(), 8, "unterschiedliche Höhen")
	# Budget: auch ein riesiger Brand bleibt bei wenigen hundert Sprites (ein Draw-Call).
	var huge: ArrayMesh = FireLayout.flames(7, 400.0, _flat)
	var hv: PackedVector3Array = huge.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var count: int = hv.size() >> 2
	assert_lt(count, 220, "Sprite-Budget")


func test_char_and_smoke_variants() -> void:
	var c: ArrayMesh = FireFx.char_mesh(8.0, _flat)
	var uv2: PackedVector2Array = c.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	assert_eq(floori(uv2[0].x + 0.001), 5, "Brandfläche")
	var cv: PackedVector3Array = c.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(cv.size(), 121)
	var low: Dictionary[int, int] = _types(FireFx.smoke_only_mesh(10, true))
	assert_eq(low.get(4, 0) as int, 10, "Bodenrauch")
	assert_false(low.has(1), "kein Feuer im Rauch")

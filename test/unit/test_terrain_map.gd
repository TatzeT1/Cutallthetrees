extends GutTest
## Gelände aus Blender (M5.13, [TerrainMap]): deterministisches Lesen der Höhenkarte, bilineare
## Abfrage in fester Reihenfolge, gleiche [Terrain]-API wie das Formel-Gelände, Rückfall auf die
## Formel, wenn die Karte fehlt; dazu Plausibilität der echten Karte (Spielflächen, Wasser, Fälle).

const SEED: int = 20261201

var _was_enabled: bool = true


func before_all() -> void:
	_was_enabled = Terrain.use_map
	Terrain.use_map = true


func after_all() -> void:
	Terrain.use_map = _was_enabled


## Kleine Karte: 33 × 33 Punkte über 64 m (Texel 2 m), Höhe 5 + 0,1 · x + 0,05 · z, im Süden Wasser.
func _fixture() -> TerrainMap:
	var n: int = 33
	var h: PackedFloat32Array = PackedFloat32Array()
	h.resize(n * n)
	for j: int in n:
		for i: int in n:
			var x: float = -32.0 + 2.0 * i
			var z: float = -32.0 + 2.0 * j
			h[j * n + i] = 5.0 + 0.1 * x + 0.05 * z
	# Wasser (unter dem Spiegel) im Süden: Zeilen 24 bis 32 (z = 16 … 32).
	for j: int in range(24, n):
		for i: int in n:
			h[j * n + i] = -6.0
	return TerrainMap.from_heights(h, n, 32.0)


func test_bilinear_is_exact_on_a_plane_and_clamps_at_the_edge() -> void:
	var m: TerrainMap = _fixture()
	assert_almost_eq(m.height_at(-32.0, -32.0), 0.2, 1e-5, "Ecke Nordwest")
	assert_almost_eq(m.height_at(0.0, 0.0), 5.0, 1e-5, "Mitte")
	assert_almost_eq(
		m.height_at(5.3, -7.9), 5.0 + 0.1 * 5.3 + 0.05 * -7.9, 1e-4, "zwischen den Gitterpunkten"
	)
	# Außerhalb der Karte gilt der Randwert.
	assert_almost_eq(m.height_at(-500.0, -32.0), m.height_at(-32.0, -32.0), 1e-9)
	assert_almost_eq(m.height_at(0.0, -900.0), m.height_at(0.0, -32.0), 1e-9)


func test_sample_is_deterministic_and_marks_steep_cells() -> void:
	var m: TerrainMap = _fixture()
	var a: Vector2 = m.sample(3.7, -9.1)
	var b: Vector2 = _fixture().sample(3.7, -9.1)
	assert_eq(a, b, "gleiche Daten, gleiches Ergebnis (bitgleich)")
	assert_eq(a.y, 0.0, "sanfte Ebene ist nicht steil")
	assert_eq(m.sample(0.0, 15.0).y, 1.0, "Ufer fällt 9 m auf 2 m")


func test_terrain_uses_the_map_with_the_same_api() -> void:
	var m: TerrainMap = _fixture()
	var t: Terrain = Terrain.new(1, m)
	assert_almost_eq(t.height(4.0, 2.0), 5.5, 1e-5)
	assert_eq(t.sample(4.0, 2.0), m.sample(4.0, 2.0))
	assert_almost_eq(t.max_height(), m.h_max, 1e-9)
	assert_almost_eq(t.min_height(), m.h_min, 1e-9)
	assert_eq(t.water_level_at(0.0, 0.0), Terrain.WATER_LEVEL, "ein Wasserspiegel")
	var gz: float = 28.0
	assert_gt(t.water_depth(0.0, gz), 3.0, "Südrand ist Wasser")
	assert_eq(t.water_depth(0.0, 0.0), 0.0)
	assert_lt(t.river_distance(0.0, gz), 0.0, "im Wasser negativ")
	assert_gt(t.river_distance(0.0, -20.0), 10.0, "weit weg vom Ufer positiv")
	assert_false(t.trib.active(), "kein Formel-Nebenfluss mit Karte")
	assert_false(t.trib.blocks(0.0, 0.0))
	var params: Dictionary = t.shader_params()
	assert_true(params.has("terrain_map_info"), "Shader bekommt die Karte")
	var on: float = params["terrain_map_on"]
	assert_eq(on, 1.0)


func test_tree_rules_on_the_map() -> void:
	var t: Terrain = Terrain.new(1, _fixture())
	var gz: float = 28.0
	assert_false(t.tree_allowed(0.0, gz, t.sample(0.0, gz)), "nicht im Wasser")
	assert_true(t.tree_allowed(10.0, -10.0, t.sample(10.0, -10.0)), "an Land")


func test_formula_remains_without_map() -> void:
	var f: Terrain = Terrain.new(SEED)
	assert_null(f.map)
	assert_true(f.trib.active(), "Formel-Nebenfluss ohne Karte")
	assert_null(TerrainMap.load_dir("res://assets/terrain/does_not_exist/"), "fehlende Karte: null")
	var prev: bool = Terrain.use_map
	Terrain.use_map = false
	assert_null(Terrain.shared(SEED).map, "use_map = false: Formel")
	Terrain.use_map = prev


func test_real_map_play_areas_and_water() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var t: Terrain = Terrain.shared(SEED)
	assert_not_null(t.map, "Terrain.shared nimmt die Karte")
	assert_eq(map.n, 4097)
	assert_almost_eq(map.texel, 2.0, 1e-9)
	# Lager-Lichtung 70 × 50 m und Spawn liegen auf 0 m.
	for x: int in range(-35, 36, 5):
		for z: int in range(-25, 26, 5):
			assert_almost_eq(t.height(float(x), float(z)), 0.0, 0.3, "Lager %d,%d" % [x, z])
	assert_almost_eq(t.height(0.0, 8.0), 0.0, 0.3, "Spawn")
	assert_eq(t.water_depth(0.0, 8.0), 0.0, "Spawn trocken")
	# Fluss nördlich des Lagers, Wasser auf −2,5 m.
	assert_gt(t.water_depth(0.0, -81.0), 1.0, "Fluss am Stegende")
	assert_almost_eq(t.water_level_at(0.0, -81.0), -2.5, 1e-9)
	assert_gt(
		t.water_depth(map.points["lagoon_center"].x, map.points["lagoon_center"].z), 1.0, "Lagune"
	)
	# Punkte aus dem Manifest liegen auf der Karte.
	for key: String in ["jetty_base", "village_square", "tepui_main", "factory_site"]:
		var p: Vector3 = map.points[key]
		assert_almost_eq(t.height(p.x, p.z), p.y, 0.3, key)


func test_real_map_is_bit_stable() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Karte nicht vorhanden")
		return
	# Gleiche Rohdaten, feste Rechenreihenfolge: derselbe Wert auf jedem Rechner. Die Höhen sind
	# float32 aus der EXR; die Interpolation rechnet in 64 bit nur mit +, − und ·.
	var a: float = map.height_at(-564.1, 225.5)
	var o: int = (roundi((225.5 + 4096.0) / 2.0)) * map.n + roundi((-564.1 + 4096.0) / 2.0)
	assert_almost_eq(a, map.heights[o], 2.0, "in der Nähe des Gitterwerts")
	var again: float = TerrainMap.load_dir(TerrainMap.DIR).height_at(-564.1, 225.5)
	assert_eq(a, again, "zweimal laden: bitgleich")


func test_real_map_trees_never_in_water_or_on_paths() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Karte nicht vorhanden")
		return
	var t: Terrain = Terrain.shared(SEED)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var allowed: int = 0
	for _i: int in 4000:
		var x: float = rng.randf_range(-1500.0, 1500.0)
		var z: float = rng.randf_range(-1500.0, 1500.0)
		var s: Vector2 = t.sample(x, z)
		if t.tree_allowed(x, z, s):
			allowed += 1
			assert_lte(t.water_depth(x, z), Terrain.TREE_MAX_DEPTH, "kein Baum im Wasser")
			assert_lt(map.mask_at(TerrainMap.MASK_PATH, x, z), 128, "kein Baum auf dem Weg")
			assert_true(map.forest_biome(x, z), "nur Waldbiome")
	assert_gt(allowed, 1000, "viel Wald")
	assert_false(t.tree_allowed(0.0, 0.0, t.sample(0.0, 0.0)), "Lager-Lichtung baumfrei")


func test_real_map_falls_come_from_the_manifest() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Karte nicht vorhanden")
		return
	var t: Terrain = Terrain.shared(SEED)
	var falls: Array[Waterfalls.Fall] = Waterfalls.of(t)
	assert_eq(falls.size(), map.falls.size())
	assert_lte(falls.size(), Waterfalls.SHADER_SLOTS, "passt in den Shader")
	for f: Waterfalls.Fall in falls:
		assert_gt(f.drop(), 5.0, "Fallhöhe")
		assert_true(Waterfalls.blocks(t, f.foot.x, f.foot.z), "Becken baumfrei")
		assert_almost_eq(f.lip.y, t.height(f.lip.x, f.lip.z), 2.0, "Kante liegt auf dem Gelände")
	assert_false(Waterfalls.blocks(t, 0.0, 0.0), "Basislager weit weg")


func test_masks_biomes_shore_and_images_of_the_real_map() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Karte nicht vorhanden")
		return
	var sq: Vector3 = map.points["village_square"]
	assert_eq(map.biome_at(0.0, 0.0), TerrainMap.BIOME_CAMP, "Basislager")
	assert_eq(map.biome_at(0.0, -81.0), TerrainMap.BIOME_WATER, "Fluss")
	assert_true(map.on_path(sq.x, sq.z), "Dorfplatz")
	assert_false(map.on_path(0.0, -200.0), "Wald ist kein Weg")
	assert_lt(map.shore_distance(0.0, -81.0), -5.0, "mitten im Fluss")
	assert_gt(map.shore_distance(0.0, 200.0), 100.0, "weit vom Ufer")
	assert_eq(map.height_image().get_width(), map.n, "Höhenbild")
	assert_eq(map.mask_image().get_width(), map.mask_n, "Maskenbild")
	assert_eq(map.water_image().get_width(), map.mask_n, "Wasserbild")


func test_manifest_reading_and_fall_building() -> void:
	var map: TerrainMap = TerrainMap.from_heights(PackedFloat32Array([0.0, 0.0, 0.0, 0.0]), 2, 4.0)
	var fall: Dictionary = {
		"name": "f",
		"top": {"x": 0.0, "y": 10.0, "z": 0.0},
		"bottom": {"x": 0.0, "y": 0.0, "z": 0.0},
		"width": 6.0,
		"direction": [0.0, 1.0],
	}
	map.read_manifest({"points": {"spawn": {"x": 1.0, "y": 2.0, "z": 3.0}}, "waterfalls": [fall]})
	assert_eq(map.points["spawn"], Vector3(1.0, 2.0, 3.0))
	assert_eq(map.falls.size(), 1)
	map.build_shore()
	assert_eq(map.shore_n, 2, "kleine Karte: Raster aus 2 × 2 Punkten")
	var t: Terrain = Terrain.new(1, map)
	# Ebene Karte ohne Wand: kein Fall findet eine Kante.
	assert_eq(Waterfalls.from_map(t).size(), 0)


func test_reset_shared_reloads_the_map() -> void:
	var first: TerrainMap = TerrainMap.shared()
	if first == null:
		pending("Karte nicht vorhanden")
		return
	TerrainMap.reset_shared()
	var again: TerrainMap = TerrainMap.shared()
	assert_not_null(again)
	assert_ne(again.get_instance_id(), first.get_instance_id(), "neu geladen")
	assert_eq(again.height_at(10.0, 10.0), first.height_at(10.0, 10.0), "gleiche Daten")


func test_main_roads_follow_the_map_corridors_and_stop_before_water_and_tepui() -> void:
	var map: TerrainMap = TerrainMap.shared()
	assert_not_null(map)
	var spokes: PackedFloat64Array = map.road_spokes()
	assert_eq(spokes.size(), ClearingPattern.SPOKES)
	assert_eq(
		ClearingPattern.spoke_angles_for(SEED), spokes, "Muster und Gelände: dieselben Straßen"
	)
	var pattern: ClearingPattern = ClearingPattern.new(SEED, 3.9e9)
	assert_eq(pattern.spoke_angles, spokes)
	for k: int in spokes.size():
		var theta: float = spokes[k]
		assert_gt(sin(theta), 0.0, "alle Straßen führen nach Süden, vom Fluss weg")
		var limit: float = pattern.spoke_len[k]
		assert_gt(limit, 400.0, "Straße %d ist lang genug" % k)
		# Auf der freien Strecke liegt weder Wasser noch Berg.
		var d: float = 60.0
		while d < limit:
			var h: float = map.height_at(cos(theta) * d, sin(theta) * d)
			assert_gt(h, map.water_level - 0.2, "kein Wasser auf Straße %d bei %.0f m" % [k, d])
			assert_lt(h, TerrainMap.ROAD_MAX_HEIGHT, "kein Berg auf Straße %d bei %.0f m" % [k, d])
			d += 40.0


func test_runway_lies_on_flat_dry_land_clear_of_settlement_and_roads() -> void:
	var t: Terrain = Terrain.shared(SEED)
	if t.map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var c: Vector2 = Fleet.BASE_RUNWAY
	var hl: float = Fleet.RUNWAY_LENGTH * 0.5
	var hw: float = Fleet.RUNWAY_HALF_WIDTH
	var x: float = c.x - hl
	while x <= c.x + hl:
		for dz: float in [-hw - 4.0, 0.0, hw + 4.0]:
			assert_almost_eq(t.height(x, c.y + dz), 0.0, 0.5, "Piste eben bei %.0f/%.0f" % [x, dz])
			assert_eq(t.water_depth(x, c.y + dz), 0.0, "Piste trocken")
		x += 10.0
	assert_false(Terrain.in_settlement(c.x + hl, c.y, hw + 40.0), "Abstand zur Siedlung")
	assert_false(FactoryVisual.in_site(c.x + hl, c.y, 40.0), "Abstand zum Werk")
	# Straßen (Strahlen vom Ursprung) queren die Piste nicht.
	for theta: float in t.map.road_spokes():
		var along: float = (c.y + 0.0) / sin(theta) if absf(sin(theta)) > 0.01 else INF
		var px: float = cos(theta) * along
		assert_true(
			absf(px - c.x) > hl + 12.0 or sin(theta) <= 0.0,
			"Straße quert die Piste nicht (%.2f)" % theta
		)
	# Die Plätze der Flügler stehen auf trockenem, ebenem Land und blicken in Startrichtung.
	var defs: Defs = Defs.load_file()
	for slot: int in 4:
		for d: DefsVehicles.VehicleDef in defs.vehicles:
			if d.controller != "wing":
				continue
			var h: PackedFloat64Array = Fleet.home_slot(defs, d.id, slot)
			assert_almost_eq(h[2], Fleet.RUNWAY_HEADING, 1e-9, "Kurs nach Westen")
			assert_eq(t.water_depth(h[0], h[1]), 0.0, "%s/%d trocken" % [d.id, slot])
			assert_lt(t.height(h[0], h[1]), 8.0, "%s/%d nicht im Hang" % [d.id, slot])

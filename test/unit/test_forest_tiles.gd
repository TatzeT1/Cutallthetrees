extends GutTest
## ForestTiles (src/world, reine Logik): Baumgruppen-Kacheln in Blöcken um die Kamera
## (M5.5 Teil 1), Rang nach dem Rodungsmuster, Sortierung je Block, Zählung per Binärsuche.

var cp: ClearingPattern
var ft: ForestTiles


func before_all() -> void:
	cp = ClearingPattern.shared(20261128, 3.9e11)
	ft = ForestTiles.new(24.0, cp, 7)


func test_block_fills_its_square() -> void:
	var blk: ForestTiles.Block = ft.block_data(Vector2i(1, -2))
	assert_eq(blk.count, ForestTiles.BLOCK_TILES * ForestTiles.BLOCK_TILES, "eine Kachel je Zelle")
	var half: float = ft.block_size() * 0.5
	for p: Vector3 in blk.local:
		assert_true(absf(p.x) <= half and absf(p.z) <= half)
	for i: int in range(1, blk.count):
		assert_true(blk.ranks[i - 1] >= blk.ranks[i], "Rang absteigend")
	assert_almost_eq(ft.trees_per_tile(), 24.0 * 24.0 * 0.07, 1e-6)


func test_blocks_are_deterministic_and_seamless() -> void:
	var other: ForestTiles = ForestTiles.new(24.0, cp, 7)
	var a: ForestTiles.Block = ft.block_data(Vector2i(3, 4))
	var b: ForestTiles.Block = other.block_data(Vector2i(3, 4))
	assert_eq(a.local, b.local)
	assert_eq(a.ranks, b.ranks)
	# Nachbarblöcke teilen sich keine Kachel (jede Zelle gehört zu genau einem Block).
	var seen: Dictionary[Vector2i, bool] = {}
	for key: Vector2i in [Vector2i(0, 0), Vector2i(1, 0)]:
		var blk: ForestTiles.Block = ft.block_data(key)
		for p: Vector3 in blk.local:
			var w: Vector2 = Vector2(ft.block_center_x(key) + p.x, ft.block_center_z(key) + p.z)
			var cell: Vector2i = Vector2i(floori(w.x / 24.0), floori(w.y / 24.0))
			assert_false(seen.has(cell), "Kachel doppelt")
			seen[cell] = true
	assert_eq(seen.size(), 2 * ForestTiles.BLOCK_TILES * ForestTiles.BLOCK_TILES)


func test_visible_count_follows_pattern() -> void:
	var blk: ForestTiles.Block = ft.block_data(Vector2i(1, 0))
	var ox: float = ft.block_center_x(blk.key)
	var oz: float = ft.block_center_z(blk.key)
	for f: float in [0.0, 30000.0, 90000.0, 200000.0]:
		var standing: int = 0
		for p: Vector3 in blk.local:
			if not cp.is_cleared(Vector2(ox + p.x, oz + p.z), f):
				standing += 1
		assert_almost_eq(
			blk.visible_count(f), standing, maxi(2, int(standing * 0.01)), "bei %s" % f
		)
	assert_gte(blk.visible_count(0.0), blk.visible_count(1e6), "monoton")


func test_outside_outline_has_no_tiles() -> void:
	var small: ClearingPattern = ClearingPattern.new(20261128, 1000.0)
	var st: ForestTiles = ForestTiles.new(100.0, small, 1)
	var far: ForestTiles.Block = st.block_data(Vector2i(10, 10))
	assert_eq(far.count, 0, "weit außerhalb des Umrisses kein Wald")
	var plain: ForestTiles = ForestTiles.new(100.0, null, 1)
	assert_eq(plain.block_data(Vector2i(0, 0)).count, 256, "ohne Muster überall")


# --- Gelände (M5.5 Teil 2, Nachtrag 6.1b) ----------------------------------------------


## Wasser ist eine Eigenschaft des Geländes: an jedem Punkt mit Wasser steht weder ein
## Einzelbaum noch überdeckt ihn eine Kachel irgendeiner Ebene (sonst verschwänden Flüsse und
## Seen im Wald unter dem Kronendach); Boden- und Wasser-Shader zeichnen es aus jeder Höhe.
func test_water_points_stay_visible_in_every_layer() -> void:
	var terrain: Terrain = Terrain.shared(20261128)
	var cells: ForestCells = ForestCells.new(cp, 20261128, [], PackedFloat32Array(), terrain)
	var levels: Array[ForestTiles] = []
	for lv: int in ForestRenderer.TILE_LEVELS.size():
		var size: float = ForestRenderer.TILE_LEVELS[lv].x
		levels.append(ForestTiles.new(size, cp, 20261128 + 101 * (lv + 1), terrain))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 13
	var checked: int = 0
	var guard: int = 0
	while checked < 40 and guard < 200000:
		guard += 1
		var x: float = rng.randf_range(-30000.0, 30000.0)
		var z: float = rng.randf_range(-30000.0, 30000.0)
		if terrain.water_depth(x, z) < 0.6:
			continue
		checked += 1
		var c: Vector2i = ForestCells.cell_of(x, z)
		var tree: ForestCells.TreeInfo = cells.tree_at(c.x, c.y)
		assert_true(
			tree == null or Vector2(tree.wx - x, tree.wz - z).length() > 1.5, "kein Baum im Wasser"
		)
		for ft2: ForestTiles in levels:
			var t: float = ft2.tile_size
			var bs: float = ft2.block_size()
			var key: Vector2i = Vector2i(floori(x / bs), floori(z / bs))
			var blk: ForestTiles.Block = ft2.block_data(key)
			var bx: float = ft2.block_center_x(key)
			var bz: float = ft2.block_center_z(key)
			for p: Vector3 in blk.local:
				var d: float = Vector2(bx + p.x - x, bz + p.z - z).length()
				assert_gt(d, t * 0.4, "keine %d-m-Kachel über dem Wasser" % int(t))
	assert_eq(checked, 40, "genug Wasserpunkte gefunden")
	var ground: String = FileAccess.get_file_as_string(ForestRenderer.GROUND_SHADER_PATH)
	assert_true(ground.contains("terrain_river_edge_at"), "Boden-Shader zeichnet Flussarme überall")
	assert_true(
		ground.contains("terrain_water_level - 0.4"), "Boden-Shader zeichnet Seen aus der Höhe"
	)
	var water: String = FileAccess.get_file_as_string(
		"res://src/world/shaders/water_body.gdshaderinc"
	)
	assert_true(water.contains("terrain_height"), "Wasserspiegel nach der Höhenfunktion")

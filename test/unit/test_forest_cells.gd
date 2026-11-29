extends GutTest
## ForestCells (src/core, M5.5 Teil 1): weltweites Baumgitter, Chunk-Inhalt unabhängig von
## der Ladereihenfolge, Baumzahl wie im früheren Kreis, Rang nach dem Rodungsmuster,
## Picking (Stamm, Krone, Gegenprobe) – übernommen aus den ForestLayout-Tests.

## Baumzahl des früheren Kreises (ForestLayout, 360 m, Start-Lichtung 8 m, M5 Teil B).
const OLD_CIRCLE_TREES: int = 28484

var cells: ForestCells
var cp: ClearingPattern


func before_all() -> void:
	cp = ClearingPattern.shared(20261128, 3.9e11)
	var specs: Array[Vector3] = [Vector3(3.0, 1.0, 1.2), Vector3(1.0, 1.5, 1.8)]
	cells = ForestCells.new(cp, 20261128, specs, PackedFloat32Array([2.0, 1.0]))


func _all_standing(_t: ForestCells.TreeInfo) -> bool:
	return true


## Nächster Baum zum Punkt (Brute Force über Zellen).
func _nearest(wx: float, wz: float) -> ForestCells.TreeInfo:
	return cells.nearest_tree(wx, wz, 30.0, _all_standing)


func test_hash_and_keys_roundtrip() -> void:
	for p: Vector2i in [Vector2i(0, 0), Vector2i(-5, 7), Vector2i(264550, -264550)]:
		var k: int = ForestCells.cell_key(p.x, p.y)
		assert_eq(ForestCells.key_gx(k), p.x)
		assert_eq(ForestCells.key_gz(k), p.y)
	assert_ne(ForestCells.cell_key(1, 0), ForestCells.cell_key(0, 1))
	assert_eq(ForestCells.hash32(12345), ForestCells.hash32(12345))
	assert_between(ForestCells.hash32(-77), 0, 0xFFFFFFFF)
	assert_eq(ForestCells.cell_of(-0.01, 3.79), Vector2i(-1, 1))
	assert_eq(ForestCells.chunk_of_cell(-1, 16), Vector2i(-1, 1))


func test_tree_at_is_deterministic_and_inside_cell() -> void:
	var other: ForestCells = ForestCells.new(
		cp, 20261128, cells.specs, PackedFloat32Array([2.0, 1.0])
	)
	for gx: int in range(30, 40):
		for gz: int in range(-5, 5):
			var a: ForestCells.TreeInfo = cells.tree_at(gx, gz)
			var b: ForestCells.TreeInfo = other.tree_at(gx, gz)
			assert_eq(a == null, b == null)
			if a == null:
				continue
			assert_eq(a.wx, b.wx)
			assert_eq(a.rank, b.rank)
			assert_eq(ForestCells.cell_of(a.wx, a.wz), Vector2i(gx, gz), "Baum in seiner Zelle")
			var spec: Vector3 = cells.specs[a.variant]
			assert_between(a.stretch, spec.y - 1e-6, spec.z + 1e-6)
			assert_almost_eq(a.height_scale(), a.scale * a.stretch, 1e-9)


func test_chunk_content_independent_of_load_order() -> void:
	var keys: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, 2), Vector2i(3, -4)]
	var first: Array[ForestCells.ChunkData] = []
	for k: Vector2i in keys:
		first.append(cells.chunk_data(k))
	keys.reverse()
	var fresh: ForestCells = ForestCells.new(
		cp, 20261128, cells.specs, PackedFloat32Array([2.0, 1.0])
	)
	for i: int in keys.size():
		var d: ForestCells.ChunkData = fresh.chunk_data(keys[i])
		var e: ForestCells.ChunkData = first[keys.size() - 1 - i]
		assert_eq(d.count, e.count)
		assert_eq(d.keys, e.keys)
		assert_eq(d.local, e.local)
		assert_eq(d.under_local, e.under_local)


func test_chunk_sorted_by_rank_and_inside_chunk() -> void:
	var d: ForestCells.ChunkData = cells.chunk_data(Vector2i(2, 1))
	assert_gt(d.count, 200, "fast jede Zelle trägt einen Baum")
	for i: int in range(1, d.count):
		assert_true(d.ranks[i - 1] >= d.ranks[i], "Rang absteigend")
	for i: int in range(1, d.under_count):
		assert_true(d.under_ranks[i - 1] >= d.under_ranks[i])
	var half: float = ForestCells.CHUNK_SIZE * 0.5
	for p: Vector3 in d.local:
		assert_true(absf(p.x) <= half and absf(p.z) <= half, "Position im Chunk")
	assert_almost_eq(float(d.under_count) / float(d.count), ForestCells.UNDER_PROB, 0.12)
	# Zählung per Binärsuche stimmt mit dem Abzählen überein.
	var f: float = d.ranks[floori(d.count / 2.0)]
	var n: int = 0
	for r: float in d.ranks:
		if r >= f:
			n += 1
	assert_eq(d.standing(f), n)
	assert_eq(d.standing(-1.0), d.count)
	assert_eq(d.standing(INF), 0)


func test_tree_count_around_origin_matches_old_circle() -> void:
	var r: float = 360.0
	var n: int = 0
	var c: int = ceili(r / ForestCells.CHUNK_SIZE) + 1
	for cz: int in range(-c, c):
		for cx: int in range(-c, c):
			var d: ForestCells.ChunkData = cells.chunk_data(Vector2i(cx, cz))
			var ox: float = ForestCells.chunk_center_x(d.key)
			var oz: float = ForestCells.chunk_center_z(d.key)
			for p: Vector3 in d.local:
				if Vector2(ox + p.x, oz + p.z).length() <= r:
					n += 1
	assert_almost_eq(float(n), float(OLD_CIRCLE_TREES), OLD_CIRCLE_TREES * 0.01, "± 1 %")


func test_start_clearing_and_outline_have_no_trees() -> void:
	var start_rho: float = cp.clear_radius(cells.start_trees)
	for gx: int in range(-3, 3):
		for gz: int in range(-3, 3):
			var t: ForestCells.TreeInfo = cells.tree_at(gx, gz)
			if t != null:
				assert_gte(cp.effective_radius(Vector2(t.wx, t.wz)), start_rho - 1e-6)
				assert_gte(t.rank, cells.start_trees)
	assert_almost_eq(cells.start_trees, 0.07 * PI * 64.0, 1e-9)
	var small: ClearingPattern = ClearingPattern.new(20261128, 1000.0)
	var sc: ForestCells = ForestCells.new(small, 7)
	var inside: int = 0
	for gx: int in range(-40, 40):
		for gz: int in range(-40, 40):
			var t: ForestCells.TreeInfo = sc.tree_at(gx, gz)
			if t != null:
				inside += 1
				assert_true(small.is_forest_land(Vector2(t.wx, t.wz)), "kein Baum außerhalb")
	assert_gt(inside, 0)


func test_rank_follows_pattern() -> void:
	var t: ForestCells.TreeInfo = cells.tree_at(60, -20)
	assert_not_null(t)
	assert_almost_eq(t.rank, cp.rank(Vector2(t.wx, t.wz)), 1e-6 * t.rank)
	assert_almost_eq(cells.rank_at_point(t.wx, t.wz), t.rank, 1e-6 * t.rank)
	var near: ForestCells.TreeInfo = cells.tree_at(3, 0)
	var far: ForestCells.TreeInfo = cells.tree_at(80, 0)
	assert_lt(near.rank, far.rank, "innen fällt zuerst")


func test_nearest_and_trees_in_radius() -> void:
	var t: ForestCells.TreeInfo = _nearest(20.0, 5.0)
	assert_not_null(t)
	var only_not: Callable = func(x: ForestCells.TreeInfo) -> bool: return x.key() != t.key()
	var other: ForestCells.TreeInfo = cells.nearest_tree(20.0, 5.0, 30.0, only_not)
	assert_ne(other.key(), t.key(), "nur stehende Bäume")
	var list: Array[ForestCells.TreeInfo] = cells.trees_in_radius(20.0, 5.0, 8.0, _all_standing)
	assert_gt(list.size(), 5)
	assert_eq(list[0].key(), t.key(), "nächster zuerst")
	var prev: float = 0.0
	for x: ForestCells.TreeInfo in list:
		var d: float = Vector2(x.wx - 20.0, x.wz - 5.0).length()
		assert_lte(d, 8.0)
		assert_gte(d, prev - 1e-9)
		prev = d


func test_ray_hits_trunk_at_eye_height() -> void:
	var t: ForestCells.TreeInfo = _nearest(30.0, 30.0)
	var ox: float = 30.0
	var oz: float = 30.0
	var from: Vector3 = Vector3(0.0, 1.7, 0.0)
	var base: Vector3 = t.local(ox, oz)
	var dir: Vector3 = (base + Vector3(0.0, 1.7, 0.0) - from).normalized()
	var hit: ForestCells.Hit = cells.ray_tree(ox, oz, from, dir, 100.0, _all_standing)
	assert_eq(hit.tree.key(), t.key(), "waagerechter Strahl trifft den Stamm")
	assert_lt(hit.distance, Vector2(base.x, base.z).length(), "vor der Stammachse")
	assert_almost_eq(hit.point.y, 1.7, 0.01)
	var skip: Callable = func(x: ForestCells.TreeInfo) -> bool: return x.key() != t.key()
	var h2: ForestCells.Hit = cells.ray_tree(ox, oz, from, dir, 200.0, skip)
	assert_true(h2.tree == null or h2.tree.key() != t.key(), "gefällter Baum übersprungen")
	var short: float = maxf(hit.distance - 0.5, 0.05)
	assert_null(cells.ray_tree(ox, oz, from, dir, short, _all_standing).tree, "außer Reichweite")


func test_ray_far_from_origin_is_exact() -> void:
	# 1.000 km draußen, Bezugspunkt nahe: Treffer auf den Zentimeter.
	var wx: float = 1.0e6 + 13.0
	var wz: float = 2.0e5 - 7.0
	var t: ForestCells.TreeInfo = cells.nearest_tree(wx, wz, 30.0, _all_standing)
	if t == null:
		pass_test("dort steht kein Wald")
		return
	var ox: float = snappedf(wx, 2048.0)
	var oz: float = snappedf(wz, 2048.0)
	var base: Vector3 = t.local(ox, oz)
	var from: Vector3 = base + Vector3(2.5, 1.7, 0.0)
	var hit: ForestCells.Hit = cells.ray_tree(
		ox, oz, from, Vector3(-1.0, 0.0, 0.0), 5.0, _all_standing
	)
	assert_not_null(hit.tree)
	assert_almost_eq(hit.distance, 2.5 - ForestCells.TRUNK_RADIUS * t.scale, 0.01)


func test_ray_into_sky_and_tree_hit_distance() -> void:
	var hit: ForestCells.Hit = cells.ray_tree(
		0.0, 0.0, Vector3(0.0, 1.7, 0.0), Vector3.UP, 500.0, _all_standing
	)
	assert_null(hit.tree)
	assert_null(cells.ray_tree(0.0, 0.0, Vector3.ZERO, Vector3.DOWN, 0.0, _all_standing).tree)
	var t: ForestCells.TreeInfo = _nearest(40.0, 0.0)
	var base: Vector3 = t.local(0.0, 0.0)
	var from: Vector3 = base + Vector3(10.0, 1.0, 0.0)
	var d: float = ForestCells.tree_hit_distance(t, base, from, Vector3(-1.0, 0.0, 0.0))
	assert_almost_eq(d, 10.0 - ForestCells.TRUNK_RADIUS * t.scale, 1e-3, "Stamm")
	assert_eq(ForestCells.tree_hit_distance(t, base, from, Vector3(1.0, 0.0, 0.0)), -1.0)
	assert_gt(ForestCells.crown_top(t, base).y, ForestCells.CROWN_CENTER_Y)


## Die 3×3-Nachbarschaft je Abtastpunkt reicht für Krone + Versatz + halben Schritt.
func test_ray_neighbourhood_covers_crown_reach() -> void:
	var sp: float = ForestCells.SPACING
	var reach: float = (
		ForestCells.CROWN_RADIUS * ForestCells.MAX_SCALE + ForestCells.JITTER * sp + sp * 0.25
	)
	assert_lt(reach, sp * 1.5)


## Gegenprobe gegen eine Rechnung über alle Bäume der Umgebung.
func test_ray_matches_brute_force() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var ox: float = 120.0
	var oz: float = -80.0
	var all: Array[ForestCells.TreeInfo] = cells.trees_in_radius(ox, oz, 75.0, _all_standing)
	var wrong: int = 0
	for i: int in 120:
		var from: Vector3 = Vector3(rng.randf_range(-6.0, 6.0), 1.7, rng.randf_range(-6.0, 6.0))
		var yaw: float = rng.randf() * TAU
		var pitch: float = rng.randf_range(-0.3, 1.2)
		var dir: Vector3 = Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch))
		var best: int = -1
		var best_d: float = INF
		for t: ForestCells.TreeInfo in all:
			var d: float = ForestCells.tree_hit_distance(t, t.local(ox, oz), from, dir)
			if d >= 0.0 and d < best_d and d <= 60.0:
				best = t.key()
				best_d = d
		var hit: ForestCells.Hit = cells.ray_tree(ox, oz, from, dir, 60.0, _all_standing)
		var got: int = hit.tree.key() if hit.tree != null else -1
		if got != best:
			wrong += 1
	assert_eq(wrong, 0, "Gitter-Strahl = Rechnung über alle Bäume")


# --- Gelände (M5.5 Teil 2) -------------------------------------------------------------


func _terrain_cells() -> ForestCells:
	var specs: Array[Vector3] = [Vector3(3.0, 1.0, 1.2), Vector3(1.0, 1.5, 1.8)]
	return ForestCells.new(
		cp, 20261128, specs, PackedFloat32Array([2.0, 1.0]), Terrain.shared(20261128)
	)


func test_nothing_floats_or_sinks_on_terrain() -> void:
	# Abnahme Teil 2: kein Baum, Stumpf oder Stein schwebt oder steckt mehr als 10 cm im Boden
	# (10.000 Zufallspunkte gegen Terrain.height).
	var tc: ForestCells = _terrain_cells()
	var t: Terrain = tc.terrain
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	var trees: int = 0
	var rocks: int = 0
	for _i: int in 10000:
		var gx: int = rng.randi_range(-30000, 30000)
		var gz: int = rng.randi_range(-30000, 30000)
		var tree: ForestCells.TreeInfo = tc.tree_at(gx, gz)
		if tree != null:
			trees += 1
			assert_lt(absf(tree.wy - t.height(tree.wx, tree.wz)), 0.1, "Baum auf dem Boden")
			assert_gte(
				tree.wy, Terrain.WATER_LEVEL - Terrain.TREE_MAX_DEPTH, "nicht im tiefen Wasser"
			)
			assert_eq(tree.local(0.0, 0.0).y, tree.wy)
		var rk: ForestCells.RockInfo = tc.rock_at(gx, gz)
		if rk != null:
			rocks += 1
			assert_lt(absf(rk.wy - t.height(rk.wx, rk.wz)), 0.1, "Stein auf dem Boden")
	assert_gt(trees, 9000, "fast überall Wald")
	assert_between(rocks, 200, 420, "Steine selten (~3 % der Zellecken)")
	# Chunk-Inhalt (Bäume = spätere Stümpfe, Unterholz, Steine) relativ zur Chunk-Mitte.
	for key: Vector2i in [Vector2i(40, -7), Vector2i(-120, 300), Vector2i(2, 2)]:
		var d: ForestCells.ChunkData = tc.chunk_data(key)
		var cx: float = ForestCells.chunk_center_x(key)
		var cz: float = ForestCells.chunk_center_z(key)
		for p: Vector3 in d.local + d.under_local + d.rock_local:
			assert_lt(absf(p.y - t.height(cx + p.x, cz + p.z)), 0.1, "Chunk %s" % key)
			assert_between(p.y, d.y_min - 1e-6, d.y_max + 1.0, "im Höhenbereich")


func test_no_trees_on_steep_mesa_walls() -> void:
	var tc: ForestCells = _terrain_cells()
	var t: Terrain = tc.terrain
	# Vom Tafelberg (Suche wie tools/terrain_stats.gd) bis zur Ebene: steile Zellen ohne Baum.
	var mesa: Vector2 = Vector2.INF
	var r: float = 1500.0
	while mesa == Vector2.INF and r < 90000.0:
		for i: int in 180:
			var a: float = TAU * i / 180.0
			if t.height(cos(a) * r, sin(a) * r) > 200.0 + Terrain.HIGHLAND_LIFT:
				mesa = Vector2(cos(a), sin(a)) * r
				break
		r *= 1.05
	assert_ne(mesa, Vector2.INF, "Tafelberg gefunden")
	var steep_cells: int = 0
	var dir: Vector2 = -mesa.normalized()
	for k: int in 1200:
		var p: Vector2 = mesa + dir * (k * 1.0)
		var c: Vector2i = ForestCells.cell_of(p.x, p.y)
		var tree: ForestCells.TreeInfo = tc.tree_at(c.x, c.y)
		if tree != null:
			assert_lte(t.slope_deg(tree.wx, tree.wz), Terrain.TREE_MAX_SLOPE_DEG + 1e-6)
		if t.slope_deg(p.x, p.y) > 50.0:
			steep_cells += 1
	assert_gt(steep_cells, 0, "Wand gekreuzt")


func test_tree_count_with_terrain_close_to_flat() -> void:
	# Konzept 6.2/6.1b: Wasser, Fels und Gebirge über der Baumgrenze nehmen Instanzen weg (gezählt
	# wird weiter analytisch). Um den Start (Tiefland mit Flussarm) ≥ 90 %, weltweit ≥ 88 %.
	var tc: ForestCells = _terrain_cells()
	var n_flat: int = 0
	var n_terrain: int = 0
	for gz: int in range(-400, 400, 6):
		for gx: int in range(-400, 400, 6):
			if cells.tree_at(gx, gz) != null:
				n_flat += 1
			if tc.tree_at(gx, gz) != null:
				n_terrain += 1
	assert_lte(n_terrain, n_flat)
	assert_gt(float(n_terrain), n_flat * 0.9, "≥ 90 % im 3-km-Quadrat um den Start")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8
	n_flat = 0
	n_terrain = 0
	for _i: int in 5000:
		var gx: int = rng.randi_range(-150000, 150000)
		var gz: int = rng.randi_range(-150000, 150000)
		if cells.tree_at(gx, gz) != null:
			n_flat += 1
			if tc.tree_at(gx, gz) != null:
				n_terrain += 1
	assert_gt(float(n_terrain), n_flat * 0.88, "≥ 88 % weltweit (Wasser, Fels, Baumgrenze)")
	gut.p("Instanzen mit Gelände: %.1f %% weltweit" % (100.0 * n_terrain / maxf(n_flat, 1.0)))


func test_ray_on_hillside_hits_trunk_and_stops_at_ground() -> void:
	var tc: ForestCells = _terrain_cells()
	var t: Terrain = tc.terrain
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4
	var hits: int = 0
	for _i: int in 40:
		var gx: int = rng.randi_range(200, 4000)
		var gz: int = rng.randi_range(-4000, -200)
		var tree: ForestCells.TreeInfo = tc.tree_at(gx, gz)
		if tree == null:
			continue
		# Bezugspunkt = Render-Ursprung irgendwo in der Nähe.
		var ox: float = snappedf(tree.wx, 2048.0)
		var oz: float = snappedf(tree.wz, 2048.0)
		var base: Vector3 = tree.local(ox, oz)
		var eye: Vector3 = base + Vector3(2.0, 0.0, 0.0)
		eye.y = t.height(ox + eye.x, oz + eye.z) + 1.7
		var target: Vector3 = base + Vector3(0.0, 1.3, 0.0)
		var hit: ForestCells.Hit = tc.ray_tree(
			ox, oz, eye, (target - eye).normalized(), 3.5, _all_standing
		)
		if hit.tree != null and hit.tree.key() == tree.key():
			hits += 1
		# Strahl steil in den Boden: kein Treffer hinter dem Boden.
		var down: ForestCells.Hit = tc.ray_tree(
			ox, oz, eye, Vector3(0.0, -1.0, 0.0), 30.0, _all_standing
		)
		assert_true(down.tree == null or down.distance <= 1.7 + 1e-3, "nicht durch den Boden")
	assert_gt(hits, 25, "Stamm am Hang getroffen")

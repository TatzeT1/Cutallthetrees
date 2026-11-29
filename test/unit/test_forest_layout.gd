extends GutTest
## ForestLayout (src/world): Positionen in realer Dichte, Rodungsrang von der Lichtung nach
## außen, Lauf-Grenze, Picking per Strahl (Krone und Stamm) und Bodenpunkt.

const RADIUS: float = 60.0
const CLEARING: float = 8.0

var layout: ForestLayout


func before_each() -> void:
	layout = ForestLayout.new()
	layout.build(RADIUS, CLEARING, 42)


func _all_standing(_id: int) -> bool:
	return true


func _nearest_id() -> int:
	var best: int = -1
	for id: int in layout.tree_count:
		if best < 0 or layout.distances[id] < layout.distances[best]:
			best = id
	return best


func test_tree_count_matches_real_density() -> void:
	var area: float = PI * (RADIUS * RADIUS - CLEARING * CLEARING)
	var expected: float = area / (ForestLayout.REAL_SPACING * ForestLayout.REAL_SPACING)
	assert_almost_eq(float(layout.tree_count), expected, expected * 0.06, "~70.000 Bäume/km²")


func test_trees_inside_ring_only() -> void:
	for id: int in layout.tree_count:
		var d: float = layout.distances[id]
		assert_true(d >= CLEARING and d <= RADIUS, "Baum %d bei %.1f m" % [id, d])
		if is_failing():
			return


func test_build_is_deterministic() -> void:
	var other: ForestLayout = ForestLayout.new()
	other.build(RADIUS, CLEARING, 42)
	assert_eq(other.tree_count, layout.tree_count)
	assert_eq(other.positions, layout.positions)
	assert_eq(other.rank, layout.rank)


func test_rank_is_permutation_and_inverse() -> void:
	var seen: Dictionary[int, bool] = {}
	for id: int in layout.tree_count:
		var r: int = layout.rank[id]
		assert_false(seen.has(r), "Rang doppelt")
		seen[r] = true
		assert_eq(layout.tree_by_rank[r], id)
		if is_failing():
			return
	assert_eq(seen.size(), layout.tree_count)


func test_clearing_grows_outward() -> void:
	var n: int = layout.tree_count
	var tenth: int = floori(n / 10.0)
	var first: float = 0.0
	var last: float = 0.0
	for r: int in tenth:
		first += layout.distances[layout.tree_by_rank[r]]
		last += layout.distances[layout.tree_by_rank[n - 1 - r]]
	assert_lt(first / tenth, last / tenth * 0.5, "die ersten Ränge liegen innen")


func test_edge_distance_monotonic() -> void:
	var prev: float = 0.0
	for r: int in range(0, layout.tree_count + 1, 7):
		var e: float = layout.edge_distance(r)
		assert_gte(e, prev, "nicht fallend")
		prev = e
	assert_almost_eq(layout.edge_distance(0), layout.distances[_nearest_id()], 1e-4)
	assert_eq(layout.edge_distance(layout.tree_count), INF, "alles gefällt: kein Rand")
	assert_eq(layout.edge_distance(-5), layout.edge_distance(0), "begrenzt")


func test_clearing_radius_for() -> void:
	assert_eq(layout.clearing_radius_for(0.0), CLEARING)
	assert_eq(layout.clearing_radius_for(-3.0), CLEARING)
	assert_eq(layout.clearing_radius_for(NAN), CLEARING)
	assert_gt(layout.clearing_radius_for(1000.0), layout.clearing_radius_for(100.0))
	var r: float = layout.clearing_radius_for(12000.0)
	assert_almost_eq(r, 234.0, 5.0, "12.000 Bäume ≈ 234 m Radius bei realer Dichte")


func test_chunks_cover_all_trees() -> void:
	var total: int = 0
	for c: int in layout.chunk_count():
		total += layout.chunk_trees[c].size()
		for id: int in layout.chunk_trees[c]:
			assert_eq(layout.chunk_of[id], c)
		if not layout.chunk_trees[c].is_empty():
			var aabb: AABB = layout.chunk_aabb(c)
			assert_gt(aabb.size.y, ForestLayout.CROWN_CENTER_Y, "AABB umfasst die Krone")
	assert_eq(total, layout.tree_count)


func test_nearest_tree_on_ground() -> void:
	var id: int = _nearest_id()
	var p: Vector3 = layout.positions[id] + Vector3(0.5, 0.0, -0.3)
	assert_eq(layout.nearest_tree(p, 3.0, _all_standing), id)
	var none: Callable = func(_i: int) -> bool: return false
	assert_eq(layout.nearest_tree(p, 3.0, none), -1, "nur stehende Bäume")
	assert_eq(layout.nearest_tree(Vector3.ZERO, 3.0, _all_standing), -1, "Lichtung ist leer")


func test_ray_hits_trunk_at_eye_height() -> void:
	var id: int = _nearest_id()
	var from: Vector3 = Vector3(0.0, 1.7, 0.0)
	var target: Vector3 = layout.positions[id] + Vector3(0.0, 1.7, 0.0)
	var hit: ForestLayout.Hit = layout.ray_tree(
		from, (target - from).normalized(), 100.0, _all_standing
	)
	assert_eq(hit.tree, id, "waagerechter Strahl trifft den Stamm")
	assert_lt(hit.distance, layout.distances[id], "Treffer vor der Stammachse")
	assert_almost_eq(hit.point.y, 1.7, 0.01)


func test_ray_hits_crown() -> void:
	var id: int = _nearest_id()
	var from: Vector3 = Vector3(0.0, 1.7, 0.0)
	var s: float = layout.scales[id]
	var crown: Vector3 = layout.positions[id] + Vector3(0.0, ForestLayout.CROWN_CENTER_Y * s, 0.0)
	var hit: ForestLayout.Hit = layout.ray_tree(
		from, (crown - from).normalized(), 100.0, _all_standing
	)
	assert_eq(hit.tree, id, "Strahl zur Krone trifft diesen Baum")
	assert_gt(hit.point.y, ForestLayout.TRUNK_HEIGHT * 0.5)


func test_ray_skips_felled_and_respects_reach() -> void:
	var id: int = _nearest_id()
	var from: Vector3 = Vector3(0.0, 1.7, 0.0)
	var target: Vector3 = layout.positions[id] + Vector3(0.0, 1.7, 0.0)
	var dir: Vector3 = (target - from).normalized()
	var skip: Callable = func(i: int) -> bool: return i != id
	assert_ne(layout.ray_tree(from, dir, 200.0, skip).tree, id, "gefällter Baum wird übersprungen")
	assert_eq(layout.ray_tree(from, dir, 3.0, _all_standing).tree, -1, "außer Reichweite")


func test_ray_into_sky_hits_nothing() -> void:
	var hit: ForestLayout.Hit = layout.ray_tree(
		Vector3(0.0, 1.7, 0.0), Vector3(0.0, 1.0, 0.0), 500.0, _all_standing
	)
	assert_eq(hit.tree, -1)
	assert_eq(layout.ray_tree(Vector3.ZERO, Vector3.DOWN, 0.0, _all_standing).tree, -1)


func test_tree_hit_distance_and_crown_top() -> void:
	var id: int = _nearest_id()
	var p: Vector3 = layout.positions[id]
	var from: Vector3 = p + Vector3(10.0, 1.0, 0.0)
	var d: float = layout.tree_hit_distance(id, from, Vector3(-1.0, 0.0, 0.0))
	assert_almost_eq(d, 10.0 - ForestLayout.TRUNK_RADIUS * layout.scales[id], 1e-3, "Stamm")
	assert_eq(layout.tree_hit_distance(id, from, Vector3(1.0, 0.0, 0.0)), -1.0, "weg vom Baum")
	assert_gt(layout.crown_top(id).y, ForestLayout.CROWN_CENTER_Y)
	assert_eq(layout.cell_of(layout.cell_center(3, 5)), Vector2i(3, 5))


## Die 3×3-Nachbarschaft je Abtastpunkt reicht: Krone (r · MAX_SCALE) + Versatz
## (JITTER · Abstand) + halber Abtastschritt (Abstand / 4) < 1,5 Zellen.
func test_ray_neighbourhood_covers_crown_reach() -> void:
	var sp: float = ForestLayout.REAL_SPACING
	var reach: float = (
		ForestLayout.CROWN_RADIUS * ForestLayout.MAX_SCALE + ForestLayout.JITTER * sp + sp * 0.25
	)
	assert_lt(reach, sp * 1.5)


## Strahl in Kronenhöhe, der die Krone nur streift (0,95 × Kronenradius neben der
## Stammachse), trifft genau diesen Baum – für viele Bäume und Richtungen.
func test_grazing_ray_hits_that_crown() -> void:
	var misses: int = 0
	var tested: int = 0
	for id: int in range(0, layout.tree_count, 7):
		var s: float = layout.scales[id]
		var center: Vector3 = (
			layout.positions[id] + Vector3(0.0, ForestLayout.CROWN_CENTER_Y * s, 0.0)
		)
		var only: Callable = func(i: int) -> bool: return i == id
		for k: int in 8:
			var ang: float = TAU * k / 8.0 + 0.3
			var dir: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
			var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
			var from: Vector3 = center + side * (0.95 * ForestLayout.CROWN_RADIUS * s) - dir * 30.0
			tested += 1
			if layout.ray_tree(from, dir, 60.0, only).tree != id:
				misses += 1
	assert_gt(tested, 100)
	assert_eq(misses, 0, "streifende Strahlen treffen ihre Krone")


## Gegenprobe gegen eine Rechnung über alle Bäume (auch schräg ins Kronendach).
func test_ray_matches_brute_force() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var wrong: int = 0
	for i: int in 300:
		var from: Vector3 = Vector3(rng.randf_range(-6.0, 6.0), 1.7, rng.randf_range(-6.0, 6.0))
		var yaw: float = rng.randf() * TAU
		var pitch: float = rng.randf_range(-0.3, 1.2)
		var dir: Vector3 = Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch))
		var best: int = -1
		var best_d: float = INF
		for id: int in layout.tree_count:
			var d: float = layout.tree_hit_distance(id, from, dir)
			if d >= 0.0 and d < best_d and d <= 60.0:
				best = id
				best_d = d
		if layout.ray_tree(from, dir, 60.0, _all_standing).tree != best:
			wrong += 1
	assert_eq(wrong, 0, "Gitter-Strahl = Rechnung über alle Bäume")


func test_pattern_layout_ranks_by_effective_radius() -> void:
	var cp: ClearingPattern = ClearingPattern.shared(20261128, 3.9e11)
	var specs: Array[Vector3] = [Vector3(3.0, 1.0, 1.2), Vector3(1.0, 1.5, 1.8)]
	var pl: ForestLayout = ForestLayout.new()
	pl.build(RADIUS, CLEARING, 42, ForestLayout.REAL_SPACING, 16, cp, specs)
	assert_eq(pl.variant_count, 2)
	var start_rho: float = cp.clear_radius(ForestLayout.start_trees(CLEARING))
	var counts: Array[int] = [0, 0]
	for r: int in range(1, pl.tree_count):
		var a: int = pl.tree_by_rank[r - 1]
		var b: int = pl.tree_by_rank[r]
		assert_true(pl.effective[a] <= pl.effective[b] + 1e-3, "Rang nach wirksamem Radius")
		if is_failing():
			return
	for id: int in pl.tree_count:
		assert_true(pl.effective[id] >= start_rho, "Start-Lichtung frei")
		var v: int = pl.variants[id]
		counts[v] += 1
		var spec: Vector3 = specs[v]
		assert_true(pl.stretches[id] >= spec.y - 1e-5 and pl.stretches[id] <= spec.z + 1e-5)
		assert_almost_eq(pl.height_scale(id), pl.scales[id] * pl.stretches[id], 1e-6)
		if is_failing():
			return
	assert_gt(counts[0], counts[1] * 2, "Gewichte 3:1")
	assert_almost_eq(ForestLayout.start_trees(8.0), 0.07 * PI * 64.0, 1e-6)


func test_pattern_layout_skips_land_outside_outline() -> void:
	# Kleines Ziel: Der Umriss (R_A ≈ 67 m) liegt innerhalb des Layout-Radius.
	var cp: ClearingPattern = ClearingPattern.new(20261128, 1000.0)
	var pl: ForestLayout = ForestLayout.new()
	pl.build(100.0, 2.0, 7, ForestLayout.REAL_SPACING, 16, cp)
	assert_gt(pl.tree_count, 0)
	var misordered: int = 0
	for id: int in pl.tree_count:
		var p: Vector3 = pl.positions[id]
		assert_true(cp.is_forest_land(Vector2(p.x, p.z)), "kein Baum außerhalb des Umrisses")
		assert_true(is_finite(pl.effective[id]))
		if is_failing():
			return
	for r: int in range(1, pl.tree_count):
		if pl.effective[pl.tree_by_rank[r - 1]] > pl.effective[pl.tree_by_rank[r]] + 1e-3:
			misordered += 1
	assert_eq(misordered, 0, "Ränge aufsteigend nach wirksamem Radius")

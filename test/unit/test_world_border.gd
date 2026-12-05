extends GutTest
## Weltgrenze (WorldBorder): Grenzradius, weiches Zurückschieben, gültiger Punkt.


func _circle(radius: float = 1000.0) -> WorldBorder:
	return WorldBorder.new(Callable(), 200.0, 250.0, 30.0, 0, radius)


func test_limit_is_outline_plus_margin() -> void:
	var b: WorldBorder = _circle()
	assert_almost_eq(b.limit_at(0.3), 1200.0, 1e-6)
	assert_almost_eq(b.max_limit(), 1200.0, 1e-6)


func test_outline_callable_is_used() -> void:
	var b: WorldBorder = WorldBorder.new(
		func(th: float) -> float: return 500.0 + 100.0 * cos(th), 0.0
	)
	assert_almost_eq(b.limit_at(0.0), 600.0, 1e-6)
	assert_almost_eq(b.limit_at(PI), 400.0, 1e-6)
	assert_almost_eq(b.limit_toward(-1.0, 0.0), 400.0, 1e-6)


func test_expansion_pushes_border_out() -> void:
	var b: WorldBorder = _circle()
	var before: float = b.limit_at(1.0)
	b.expansions = 2
	assert_almost_eq(b.limit_at(1.0), before + 500.0, 1e-6)


func test_edge_distance_and_inside() -> void:
	var b: WorldBorder = _circle()
	assert_almost_eq(b.edge_distance(1100.0, 0.0), 100.0, 1e-6)
	assert_true(b.is_inside(1100.0, 0.0))
	assert_false(b.is_inside(1300.0, 0.0))
	assert_true(b.warns(1150.0, 0.0))
	assert_false(b.warns(500.0, 0.0))


func test_soften_leaves_inner_points_alone() -> void:
	var b: WorldBorder = _circle()
	var p: Vector2 = Vector2(900.0, 100.0)
	assert_eq(b.soften(p, 0.016), p)
	assert_false(b.pushing(p))


func test_soften_pulls_back_gently() -> void:
	var b: WorldBorder = _circle()
	var p: Vector2 = Vector2(1190.0, 0.0)
	var q: Vector2 = b.soften(p, 0.016)
	assert_lt(q.x, p.x)
	assert_gt(q.x, p.x - 2.0)
	assert_true(b.pushing(p))


func test_soften_converges_inside_soft_zone() -> void:
	var b: WorldBorder = _circle()
	var p: Vector2 = Vector2(1195.0, 0.0)
	for i: int in 600:
		p = b.soften(p, 0.016)
	assert_almost_eq(p.x, 1170.0, 0.05)


func test_fast_flight_is_capped_behind_border() -> void:
	var b: WorldBorder = _circle()
	var p: Vector2 = Vector2(1190.0, 0.0)
	for i: int in 200:
		p = b.soften(p + Vector2(13.0, 0.0), 0.016)
	assert_lt(p.x, 1200.0 + WorldBorder.OVERSHOOT_CAP + 1e-3)


func test_far_point_lands_near_border() -> void:
	var b: WorldBorder = _circle()
	var q: Vector2 = b.soften(Vector2(1.0e6, 0.0), 0.016)
	assert_lt(q.x, 1215.0)


func test_nearest_valid() -> void:
	var b: WorldBorder = _circle()
	assert_eq(b.nearest_valid(Vector2(100.0, 50.0)), Vector2(100.0, 50.0))
	var q: Vector2 = b.nearest_valid(Vector2(5000.0, 5000.0))
	assert_true(b.is_inside(q.x, q.y))
	assert_almost_eq(q.length(), 1170.0, 1e-3)
	assert_eq(b.nearest_valid(Vector2.ZERO), Vector2.ZERO)


func test_polyline_on_limit() -> void:
	var b: WorldBorder = _circle()
	var pts: PackedVector2Array = b.polyline(12)
	assert_eq(pts.size(), 12)
	for p: Vector2 in pts:
		assert_almost_eq(p.length(), 1200.0, 1e-3)


func test_from_pattern_uses_outline() -> void:
	var pat: ClearingPattern = ClearingPattern.new(1, 280000.0)
	var w: DefsWorld.WorldDef = DefsWorld.default_world()
	var b: WorldBorder = WorldBorder.from_pattern(pat, w, 1)
	var th: float = 0.7
	assert_almost_eq(
		b.limit_at(th), pat.outline_radius(th) + w.border_margin_m + w.border_expansion_m, 1e-6
	)


func test_chunks_far_behind_outline_are_skipped() -> void:
	var pat: ClearingPattern = ClearingPattern.new(1, 280000.0)
	var cells: ForestCells = ForestCells.new(pat, 1)
	assert_true(cells.chunk_may_have_forest(Vector2i(0, 0)))
	var far: int = int(pat.amazon_radius * 2.0 / ForestCells.CHUNK_SIZE)
	assert_false(cells.chunk_may_have_forest(Vector2i(far, 0)))
	assert_false(cells.chunk_may_have_forest(Vector2i(0, -far)))
	# jeder Chunk mit Baum liegt im erlaubten Bereich
	var ok: bool = true
	for i: int in 40:
		var th: float = TAU * float(i) / 40.0
		var r: float = pat.outline_radius(th) * 0.98
		var key: Vector2i = Vector2i(
			floori(cos(th) * r / ForestCells.CHUNK_SIZE),
			floori(sin(th) * r / ForestCells.CHUNK_SIZE)
		)
		ok = ok and cells.chunk_may_have_forest(key)
	assert_true(ok)

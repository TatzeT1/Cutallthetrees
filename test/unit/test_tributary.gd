extends GutTest
## Tributary (src/core, Playtest-Runde 2, Paket W2): Nebenfluss mit Schlucht, Stromschnellen
## und Wasserfällen – deterministisch aus dem Seed, zwischen den Hauptstraßen, Stufen passend
## zum Wasserfall-Set, Wasser in Stufen, Schlucht nach unten offen (niemand bleibt stecken),
## Basislager, Siedlung und Werk unberührt.

const SEED: int = 20261128

var t: Terrain
var tb: Tributary


func before_all() -> void:
	t = Terrain.shared(SEED)
	tb = t.trib


func test_deterministic_per_seed() -> void:
	var again: Terrain = Terrain.new(SEED)
	assert_eq(again.trib.coef, tb.coef, "gleicher Seed, gleicher Bach")
	assert_eq(again.trib.risers, tb.risers)
	var other: Terrain = Terrain.new(SEED + 7)
	assert_ne(other.trib.coef, tb.coef, "anderer Seed, anderer Bach")
	for i: int in 40:
		var p: Vector2 = tb.point(tb.a_mouth() + i * 17.0)
		assert_eq(again.height(p.x, p.y), t.height(p.x, p.y), "Höhe deterministisch")


func test_float32_coefficients() -> void:
	for arr: PackedFloat32Array in [tb.coef, tb.risers]:
		assert_eq(arr, PackedFloat32Array(Array(arr)))


func test_runs_between_main_roads() -> void:
	var spokes: PackedFloat64Array = ClearingPattern.spoke_angles_for(SEED)
	var pattern: ClearingPattern = ClearingPattern.new(SEED, 1.0e6)
	assert_eq(spokes, pattern.spoke_angles, "gleiche Straßen wie das Rodungsmuster")
	var a: float = tb.a_mouth()
	while a < tb.a_source():
		var p: Vector2 = tb.point(a)
		var r: float = p.length()
		for s: float in spokes:
			var d: float = wrapf(atan2(p.y, p.x) - s, -PI, PI)
			if absf(d) < PI * 0.5:
				assert_gt(absf(r * sin(d)), 60.0, "Bach bei a = %.0f weit weg von der Straße" % a)
		a += 10.0
	assert_almost_eq(Tributary.gap_angle(PackedFloat64Array([-2.0, -1.0]), -1.5), -1.5, 1e-9)


func test_mouth_at_main_river_and_source_in_hills() -> void:
	var m: Vector2 = tb.point(tb.a_mouth())
	assert_between(t.river_distance(m.x, m.y), -0.5, 3.0, "Mündung am Ufer des Flusses")
	var src: Vector2 = tb.point(tb.a_source())
	var ring: float = t.ring_ratio(src.x, src.y, src.length())
	assert_between(ring, 0.9, 1.0, "Quelle am Fuß des Bergkranzes")
	assert_gt(tb.a_source() - tb.a_mouth(), 500.0, "ein langer Bach")


func test_falls_match_the_kit() -> void:
	var falls: Array[Tributary.Fall] = tb.falls()
	assert_eq(falls.size(), 3, "drei Wasserfälle")
	var drops: PackedFloat32Array = []
	for f: Tributary.Fall in falls:
		drops.append(snappedf(f.drop(), 0.01))
		# Fallhöhe − 1 m (Kante) ist eine Summe der Fall-Segmente 20/10/5 m.
		assert_eq(fmod(f.drop() - 1.0, 5.0), 0.0, "Fall %.0f m passt zum Set" % f.drop())
		# Oben steht Wasser im Bett, unten im Becken.
		var up: Vector2 = f.lip - f.down * 8.0
		assert_almost_eq(t.water_level_at(up.x, up.y), f.top, 0.01, "Spiegel oben")
		assert_gt(t.water_depth(up.x, up.y), 1.0, "Wasser oberhalb der Kante")
		var pool: Vector2 = f.pool()
		assert_almost_eq(t.water_level_at(pool.x, pool.y), f.bottom, 0.01, "Spiegel im Becken")
		assert_gt(t.water_depth(pool.x, pool.y), 1.0, "Becken unter dem Fall")
		# Die Stufe ist eine Wand (steil, keine Bäume).
		var face: Vector2 = f.lip - f.down * 2.2
		assert_gt(t.sample(face.x, face.y).y, 0.5, "Stufe ist Steilzone")
	assert_eq(drops, PackedFloat32Array([11.0, 16.0, 21.0]))
	assert_eq(tb.rapids().size(), 3, "drei Stromschnellen")


func test_water_rises_in_steps_and_ends_at_the_main_river() -> void:
	assert_almost_eq(tb.level(tb.a_mouth()), Terrain.WATER_LEVEL, 1e-6)
	var prev: float = -INF
	var a: float = tb.a_mouth() - 50.0
	while a < tb.a_source() + 100.0:
		var w: float = tb.level(a)
		assert_gte(w, prev - 1e-6, "Spiegel steigt bachauf")
		assert_lte(tb.ridge_level(a) + 1e-6, maxf(tb.ridge_level(a), w) + 1e-6)
		assert_gte(tb.ridge_level(a), w - 1e-4, "Rücken nimmt Stufen vorweg")
		prev = w
		a += 3.0
	assert_gt(tb.level(tb.a_source()), 50.0, "Quelle über 50 m")
	# Neben dem Bach gilt der allgemeine Wasserspiegel.
	var side: Vector2 = tb.point(800.0) + tb.tangent(800.0).orthogonal() * 120.0
	assert_eq(t.water_level_at(side.x, side.y), Terrain.WATER_LEVEL)


func test_gorge_is_deep_and_open_downstream() -> void:
	var a: float = tb.a_mouth() + 230.0
	var prev_floor: float = -INF
	while a < tb.a_source() - 20.0:
		var p: Vector2 = tb.point(a)
		var side: Vector2 = tb.tangent(a).orthogonal()
		var floor_p: Vector2 = p + side * (tb.ravine_half(a) - 2.0)
		var rim: Vector2 = p + side * (Tributary.RAVINE_HALF + Tributary.RAVINE_WALL + 4.0)
		var fl: float = t.height(floor_p.x, floor_p.y)
		assert_gt(
			t.height(rim.x, rim.y) - fl, Tributary.RAVINE_DEPTH * 0.7, "Schlucht bei %.0f" % a
		)
		# Bachab geht es nie bergauf (Stufen nur hinab): man kommt immer zur Mündung.
		assert_gte(fl, prev_floor - 0.35, "Schluchtboden steigt bachauf bei %.0f" % a)
		prev_floor = maxf(prev_floor, fl)
		a += 2.0


func test_keeps_base_settlement_and_factory_free() -> void:
	for p: Vector2 in [
		Vector2.ZERO,
		Terrain.PAD_CENTER,
		FactoryVisual.SITE_ORIGIN,
		Fleet.BASE_RUNWAY,
		Vector2(30.0, 6.0),
	]:
		assert_false(tb.blocks(p.x, p.y, 20.0), "frei bei %s" % p)
		assert_eq(t.water_level_at(p.x, p.y), Terrain.WATER_LEVEL)
	var c: Vector2 = tb.point(tb.a_mouth() + 300.0)
	assert_true(tb.blocks(c.x, c.y), "Schlucht sperrt Bäume")
	assert_false(t.tree_allowed(c.x, c.y, t.sample(c.x, c.y)), "kein Baum im Bach")


func test_smax_and_shapes() -> void:
	assert_almost_eq(Tributary.smax(10.0, 0.0, 4.0), 10.0, 1e-9, "weit auseinander: Maximum")
	assert_gt(Tributary.smax(5.0, 5.0, 4.0), 5.0, "gleich: weich darüber")
	assert_almost_eq(tb.half_width(tb.a_source() + 1.0), 0.0, 1e-6, "Quelle: kein Bett mehr")
	assert_almost_eq(tb.half_width(tb.a_mouth()), Tributary.HALF_MOUTH, 1e-6)
	for f: Tributary.Fall in tb.falls():
		var pa: float = f.a - Tributary.LIP_TO_POOL
		assert_almost_eq(tb.half_width(pa), Tributary.POOL_HALF, 0.05, "breit am Becken")
		assert_almost_eq(
			tb.ravine_half(f.a),
			Tributary.RAVINE_HALF - Tributary.RAVINE_NARROW,
			1e-6,
			"eng an der Stufe"
		)
	var params: Dictionary = tb.shader_params()
	assert_eq((params["terrain_trib_coef"] as PackedFloat32Array).size(), 10)
	assert_eq(
		(params["terrain_trib_risers"] as PackedFloat32Array).size(), Tributary.RISERS.size() * 3
	)

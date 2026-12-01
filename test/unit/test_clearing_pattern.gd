extends GutTest
## ClearingPattern (src/core): Rodungsmuster der maßstabsgetreuen Welt (M3 Teil B).
## Fläche ↔ gefällt, Stufenstart, Fischgräte, Amazonas-Umriss, Shader-Parameter.

const SEED: int = 20261128
const TARGET: float = 3.9e11
const SHADER: String = "res://src/world/shaders/forest_ground.gdshader"

var cp: ClearingPattern


func before_all() -> void:
	cp = ClearingPattern.shared(SEED, TARGET)


## Monte-Carlo-Fläche (m²) mit r_eff < rho in einem Quadrat um den Ursprung.
func _area(rho: float, samples: int = 12000) -> float:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var box: float = rho * 2.2
	var hits: int = 0
	for i: int in samples:
		var p: Vector2 = Vector2(rng.randf_range(-box, box), rng.randf_range(-box, box))
		if cp.effective_radius(p) < rho:
			hits += 1
	return float(hits) / samples * 4.0 * box * box


func test_shared_instance_is_cached_and_deterministic() -> void:
	assert_same(ClearingPattern.shared(SEED, TARGET), cp)
	var other: ClearingPattern = ClearingPattern.new(SEED, TARGET)
	assert_eq(other.spoke_angles, cp.spoke_angles)
	assert_eq(other.clear_radius(12345.0), cp.clear_radius(12345.0))
	var different: ClearingPattern = ClearingPattern.shared(SEED + 1, TARGET)
	assert_ne(different.spoke_angles, cp.spoke_angles, "anderer Seed, anderes Muster")


func test_amazon_area_matches_target() -> void:
	var area_km2: float = PI * cp.amazon_radius * cp.amazon_radius / 1e6
	assert_almost_eq(area_km2 * 70000.0, TARGET, TARGET * 1e-6, "Waldfläche · Dichte = Ziel")
	var sum: float = 0.0
	for i: int in 360:
		var o: float = cp.outline(TAU * i / 360.0)
		sum += o * o
		assert_gt(o, 0.4, "Umriss bleibt sternförmig")
	assert_almost_eq(sum / 360.0, 1.0, 0.01, "Mittel von o² = 1")


func test_clear_radius_monotone_and_invertible() -> void:
	var prev: float = 0.0
	for e: int in range(0, 23):
		var f: float = pow(10.0, e * 0.5)
		var rho: float = cp.clear_radius(f)
		assert_gt(rho, prev, "streng steigend bei %s" % f)
		prev = rho
		assert_almost_eq(cp.felled_at_radius(rho), f, f * 1e-6 + 1e-6, "Umkehrung bei %s" % f)
	assert_eq(cp.clear_radius(0.0), 0.0)
	assert_eq(cp.clear_radius(-5.0), 0.0)
	assert_eq(cp.clear_radius(NAN), 0.0)
	assert_eq(cp.clear_radius(TARGET), INF, "am Ziel ist alles gerodet")
	assert_eq(cp.felled_at_radius(0.0), 0.0)
	assert_eq(cp.felled_at_radius(cp.max_effective_radius * 2.0), TARGET)


func test_cleared_area_matches_real_density() -> void:
	for f: float in [1000.0, 140000.0, 2.0e7, 2.8e9, 1.0e11]:
		var trees: float = _area(cp.clear_radius(f)) * ClearingPattern.DENSITY
		assert_almost_eq(trees / f, 1.0, 0.05, "Fläche · Dichte ≈ gefällt bei %s" % f)


func test_stage_start_is_previous_stage() -> void:
	# Plan 3.4: Der Startzustand jeder Stufe ist 1/Faktor der Fläche (die vorige Stufe).
	var defs: Defs = Defs.load_file()
	var th: PackedFloat64Array = defs.zoom_thresholds()
	for s: int in range(1, th.size() - 1):
		var inner: float = _area(cp.clear_radius(th[s - 1]), 6000)
		var outer: float = _area(cp.clear_radius(th[s]), 6000)
		assert_almost_eq(inner / outer, th[s - 1] / th[s], 0.012, "Stufe %d" % (s + 1))


func test_rank_and_is_cleared_agree() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	for i: int in 300:
		var p: Vector2 = Vector2(rng.randf_range(-3000, 3000), rng.randf_range(-3000, 3000))
		var rk: float = cp.rank(p)
		assert_true(cp.is_cleared(p, rk * 1.001 + 1.0), "nach seinem Rang gerodet")
		if rk > 10.0:
			assert_false(cp.is_cleared(p, rk * 0.999 - 1.0), "davor steht Wald")
		if is_failing():
			return


func test_roads_lead_the_front() -> void:
	# Fischgräte: Auf einer Hauptstraße ist es weit vor der Front schon gerodet, genau
	# zwischen zwei Straßen nicht.
	var f: float = 2.0e7
	var rho: float = cp.clear_radius(f)
	var a: float = cp.spoke_angles[0]
	var on_road: Vector2 = Vector2(cos(a), sin(a)) * rho * 1.5
	assert_true(cp.is_cleared(on_road, f), "Straße 1,5 · ρ weit gerodet")
	var mid: float = a + PI / ClearingPattern.SPOKES
	var off_road: Vector2 = Vector2(cos(mid), sin(mid)) * rho * 1.5
	assert_false(cp.is_cleared(off_road, f), "zwischen den Straßen steht Wald")
	assert_gt(cp.gain(rho, a), cp.gain(rho, mid) * 1.5, "Vorsprung auf der Straße")


func test_side_roads_branch_off() -> void:
	# Seitenstraßen: Mindestens eine Stelle seitlich der Hauptstraße (außerhalb des
	# Korridors) vor der Front ist schon gerodet.
	var f: float = 2.8e9
	var rho: float = cp.clear_radius(f)
	var a: float = cp.spoke_angles[1]
	var dir: Vector2 = Vector2(cos(a), sin(a))
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var found: int = 0
	for i: int in 400:
		var along: float = rho * (1.05 + 0.5 * i / 400.0)
		var p: Vector2 = dir * along + side * along * 0.12
		if cp.is_cleared(p, f):
			found += 1
	assert_gt(found, 4, "gerodete Rippen seitlich der Straße")
	assert_lt(found, 380, "aber nicht alles")


func test_side_roads_visible_in_middle_stages() -> void:
	# Stufe 3 und 4 (gefällt = C_s / 2): In einem Ring knapp vor ρ gibt es gerodete
	# Seitenstraßen-Punkte außerhalb der Hauptstraßen-Korridore.
	var th: PackedFloat64Array = Defs.load_file().zoom_thresholds()
	for stage: int in [2, 3]:
		var f: float = th[stage] * 0.5
		var rho: float = cp.clear_radius(f)
		var found: int = 0
		for j: int in 4:
			var r: float = rho * (1.04 + 0.06 * j)
			for i: int in 3600:
				var theta: float = -PI + TAU * i / 3600.0
				var near_spoke: bool = false
				for k: int in ClearingPattern.SPOKES:
					var d: float = absf(wrapf(theta - cp.spoke_angles[k], -PI, PI))
					near_spoke = near_spoke or d < ClearingPattern.SPOKE_HALF_WIDTH * 3.0
				if not near_spoke and cp.is_cleared(Vector2(cos(theta), sin(theta)) * r, f):
					found += 1
		assert_gt(found, 40, "Stufe %d: Seitenstraßen laufen der Front voraus" % (stage + 1))


func test_outline_bounds_the_forest() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for i: int in 200:
		var th: float = rng.randf() * TAU
		var r_out: float = cp.outline_radius(th)
		var inside: Vector2 = Vector2(cos(th), sin(th)) * r_out * rng.randf_range(0.02, 0.98)
		var outside: Vector2 = Vector2(cos(th), sin(th)) * r_out * rng.randf_range(1.02, 1.5)
		assert_true(cp.is_forest_land(inside))
		assert_false(cp.is_forest_land(outside))
		assert_eq(cp.effective_radius(outside), INF, "außerhalb nie Wald")
		assert_true(cp.is_cleared(outside, 0.0), "außerhalb zählt als kein Wald")
		assert_true(cp.is_cleared(inside, TARGET), "am Ziel alles gerodet")
		assert_false(cp.is_cleared(inside, TARGET * 1e-9) and inside.length() > 1e5)
		if is_failing():
			return


func test_shader_params_match_shader_uniforms() -> void:
	var params: Dictionary = cp.shader_params()
	var code: String = FileAccess.get_file_as_string(SHADER)
	for key: String in params.keys():
		assert_true(code.contains("uniform") and code.contains(" " + key), "Uniform %s" % key)
	var spokes: PackedFloat32Array = params["spoke_angles"]
	assert_eq(spokes.size(), ClearingPattern.SPOKES)
	assert_true(code.contains("spoke_angles[%d]" % ClearingPattern.SPOKES))
	var outline_coef: PackedFloat32Array = params["outline_coef"]
	assert_true(code.contains("outline_coef[%d]" % outline_coef.size()))
	var waves: PackedFloat32Array = params["wave_coef"]
	assert_true(code.contains("wave_coef[%d]" % waves.size()))


func test_forest_mapping_exposes_clear_radius() -> void:
	var th: PackedFloat64Array = Defs.load_file().zoom_thresholds()
	var v: ForestMapping.View = ForestMapping.compute(5000.0, SEED, th)
	assert_almost_eq(v.clear_radius, cp.clear_radius(5000.0), 1e-9)
	assert_eq(ForestMapping.clear_radius(-1.0, SEED, TARGET), 0.0)
	assert_eq(ForestMapping.clear_radius(TARGET, SEED, TARGET), INF)


## Paket Q (M1): Innerhalb von [constant ClearingPattern.NEAR_FADE_START] m ist die Lichtung ein
## glatter Kreis. Vorher drängten sich die log(r)-Terme der Zweigstraßen und Wellen zur Mitte
## hin zu Ringen und die Speichen zu Säulen; der Boden-Shader zeichnete sie als helle Streifen
## und grüne „Glas-Säulen“ um den Startpunkt.
func test_start_clearing_is_a_smooth_circle() -> void:
	for i: int in 72:
		var th: float = TAU * i / 72.0
		for r: float in [0.5, 2.0, 5.0, 12.0, 25.0, ClearingPattern.NEAR_FADE_START]:
			assert_almost_eq(cp.gain(r, th), 1.0, 1e-9, "Kreis bei r=%s, θ=%s" % [r, th])
	# Weiter draußen wirken Straßen und Wellen wie bisher.
	var spread: float = 0.0
	for i: int in 360:
		spread = maxf(
			spread, absf(cp.gain(ClearingPattern.NEAR_FADE_END * 3.0, TAU * i / 360.0) - 1.0)
		)
	assert_gt(spread, 0.05, "außerhalb der Mitte bleibt die Fischgräte")
	# Der Rang steigt entlang jedes Strahls glatt mit dem Abstand (keine Ringe).
	for i: int in 12:
		var dir: Vector2 = Vector2.from_angle(TAU * i / 12.0)
		var last: float = -1.0
		for k: int in range(1, 60):
			var rk: float = cp.rank(dir * float(k))
			assert_gt(rk, last, "Rang wächst nach außen")
			last = rk

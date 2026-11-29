extends GutTest
## forest_mapping.gd: reine Funktion (gefällt, seed) -> Zoomstufe + sichtbar gefällter Anteil
## (Plan 3.4). Grenzen, Monotonie, Plan-Vorgaben für die Stufen in balance.json.

const EPS: float = 1e-12
const SMALL: PackedFloat64Array = [100.0, 1000.0, 10000.0]

var thresholds: PackedFloat64Array
var target: float


func before_all() -> void:
	var defs: Defs = Defs.load_file()
	assert_true(defs.is_valid(), "balance.json gültig")
	thresholds = defs.zoom_thresholds()
	target = defs.target_trees


func test_balance_stages_follow_plan() -> void:
	assert_between(thresholds.size(), 8, 10, "8–10 Zoomstufen")
	assert_eq(thresholds[thresholds.size() - 1], target, "letzte Stufe = ganzer Wald")
	assert_between(thresholds[0], 500.0, 2000.0, "Stufe 1: ~1.000 Bäume")
	for i: int in range(1, thresholds.size()):
		var factor: float = thresholds[i] / thresholds[i - 1]
		assert_between(factor, 10.0, 15.0, "Faktor Stufe %d -> %d" % [i, i + 1])


func test_hand_calc_small_thresholds() -> void:
	var v: ForestMapping.View = ForestMapping.compute(50.0, 1, SMALL)
	assert_eq(v.stage, 0)
	assert_eq(v.stage_count, 3)
	assert_almost_eq(v.felled_fraction, 0.5, EPS)
	assert_eq(v.threshold, 100.0)
	assert_eq(v.prev_threshold, 0.0)
	assert_eq(v.start_fraction, 0.0)
	v = ForestMapping.compute(550.0, 1, SMALL)
	assert_eq(v.stage, 1)
	assert_almost_eq(v.felled_fraction, 0.55, EPS)
	assert_almost_eq(v.start_fraction, 0.1, EPS)


func test_boundaries() -> void:
	for s: int in thresholds.size() - 1:
		var c: float = thresholds[s]
		var below: ForestMapping.View = ForestMapping.compute(c * (1.0 - 1e-12), 0, thresholds)
		assert_eq(below.stage, s, "knapp unter C_%d" % s)
		assert_almost_eq(below.felled_fraction, 1.0, 1e-9)
		var at: ForestMapping.View = ForestMapping.compute(c, 0, thresholds)
		assert_eq(at.stage, s + 1, "genau C_%d -> nächste Stufe" % s)
		assert_almost_eq(at.felled_fraction, c / thresholds[s + 1], EPS)
		assert_almost_eq(at.felled_fraction, at.start_fraction, EPS, "Start = 1/Faktor")


func test_start_and_end() -> void:
	var start: ForestMapping.View = ForestMapping.compute(0.0, 0, thresholds)
	assert_eq(start.stage, 0)
	assert_eq(start.felled_fraction, 0.0)
	var end: ForestMapping.View = ForestMapping.compute(target, 0, thresholds)
	assert_eq(end.stage, thresholds.size() - 1, "leerer Wald: letzte Stufe")
	assert_eq(end.felled_fraction, 1.0)
	var over: ForestMapping.View = ForestMapping.compute(target * 2.0, 0, thresholds)
	assert_eq(over.stage, thresholds.size() - 1)
	assert_eq(over.felled_fraction, 1.0)


func test_invalid_input() -> void:
	for f: float in [-5.0, NAN, -INF]:
		var v: ForestMapping.View = ForestMapping.compute(f, 0, thresholds)
		assert_eq(v.stage, 0)
		assert_eq(v.felled_fraction, 0.0)
	var inf: ForestMapping.View = ForestMapping.compute(INF, 0, thresholds)
	assert_eq(inf.stage, thresholds.size() - 1)
	assert_eq(inf.felled_fraction, 1.0)
	var empty: ForestMapping.View = ForestMapping.compute(10.0, 0, PackedFloat64Array())
	assert_eq(empty.stage_count, 0)
	assert_eq(ForestMapping.stage_for(10.0, PackedFloat64Array()), -1)


func test_monotonic_over_whole_game() -> void:
	var last_stage: int = 0
	var last_fraction: float = 0.0
	var steps: int = 5000
	var violations: int = 0
	for i: int in steps + 1:
		var felled: float = pow(10.0, 12.0 * float(i) / float(steps)) - 1.0
		var v: ForestMapping.View = ForestMapping.compute(felled, 3, thresholds)
		if v.stage < last_stage:
			violations += 1
		elif v.stage == last_stage and v.felled_fraction < last_fraction:
			violations += 1
		elif v.stage > last_stage and v.felled_fraction > 1.0 / 10.0 + 1e-9:
			violations += 1  # nach einem Stufenwechsel höchstens 1/Faktor sichtbar gerodet
		if v.felled_fraction < 0.0 or v.felled_fraction > 1.0:
			violations += 1
		last_stage = v.stage
		last_fraction = v.felled_fraction
	assert_eq(violations, 0, "Stufe und Anteil monoton")
	assert_eq(last_stage, thresholds.size() - 1, "alle Stufen durchlaufen")


func test_stage_for_matches_linear_search() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	for i: int in 2000:
		var felled: float = pow(10.0, rng.randf_range(-1.0, 12.0))
		var expected: int = thresholds.size() - 1
		for s: int in thresholds.size():
			if felled < thresholds[s]:
				expected = s
				break
		assert_eq(ForestMapping.stage_for(felled, thresholds), expected)


func test_pure_and_seeded() -> void:
	var a: ForestMapping.View = ForestMapping.compute(123456.0, 5, thresholds)
	var b: ForestMapping.View = ForestMapping.compute(123456.0, 5, thresholds)
	assert_eq(a.stage, b.stage)
	assert_eq(a.felled_fraction, b.felled_fraction)
	assert_eq(a.layout_seed, b.layout_seed, "deterministisch")
	var other_seed: ForestMapping.View = ForestMapping.compute(123456.0, 6, thresholds)
	assert_ne(a.layout_seed, other_seed.layout_seed, "Seed wirkt aufs Layout")
	assert_eq(a.felled_fraction, other_seed.felled_fraction, "nicht auf den Anteil")
	assert_ne(ForestMapping.layout_seed_for(5, 1), ForestMapping.layout_seed_for(5, 2))


func test_visible_felled_instances() -> void:
	assert_eq(ForestMapping.visible_felled_instances(0.0, 1000), 0)
	assert_eq(ForestMapping.visible_felled_instances(0.5, 1000), 500)
	assert_eq(ForestMapping.visible_felled_instances(0.9999, 1000), 999)
	assert_eq(ForestMapping.visible_felled_instances(1.0, 1000), 1000)
	assert_eq(ForestMapping.visible_felled_instances(2.0, 1000), 1000)
	assert_eq(ForestMapping.visible_felled_instances(-1.0, 1000), 0)
	assert_eq(ForestMapping.visible_felled_instances(NAN, 1000), 0)
	assert_eq(ForestMapping.visible_felled_instances(0.5, 0), 0)


func test_offline_jump_skips_stages() -> void:
	var before: ForestMapping.View = ForestMapping.compute(10.0, 0, thresholds)
	var after: ForestMapping.View = ForestMapping.compute(5.0e8, 0, thresholds)
	assert_gt(after.stage - before.stage, 1, "Sprung über mehrere Stufen ist erlaubt")


func test_visible_felled_instances_roundtrip_is_exact() -> void:
	var bad: int = 0
	for n: int in 12001:
		if ForestMapping.visible_felled_instances(n / 12000.0, 12000) != n:
			bad += 1
	assert_eq(bad, 0, "(n / C) · C ergibt wieder genau n")


func test_seven_k1_clicks_are_one_tree() -> void:
	var f: float = 0.0
	for i: int in 6:
		f += 1.0 / 7.0
	assert_eq(ForestMapping.snapped_floor(f), 0, "6 Klicks: noch kein Baum")
	f += 1.0 / 7.0
	assert_eq(ForestMapping.snapped_floor(f), 1, "7 Klicks: ein Baum (trotz 0,99999…)")
	assert_eq(ForestMapping.snapped_floor(6.5), 6)
	assert_eq(ForestMapping.snapped_floor(0.0), 0)


func test_felled_at_progress_small_thresholds() -> void:
	assert_eq(ForestMapping.felled_at_progress(0, 0.0, SMALL), 0.0, "Stufe 1 startet bei 0")
	assert_almost_eq(ForestMapping.felled_at_progress(0, 0.5, SMALL), 50.0, EPS)
	assert_almost_eq(ForestMapping.felled_at_progress(0, 1.0, SMALL), 99.9, 1e-9)
	assert_eq(ForestMapping.felled_at_progress(1, 0.0, SMALL), 100.0, "Start = vorige Grenze")
	assert_eq(ForestMapping.felled_at_progress(1, 0.05, SMALL), 100.0, "nie vor dem Start")
	assert_almost_eq(ForestMapping.felled_at_progress(2, 0.5, SMALL), 5000.0, EPS)


func test_felled_at_progress_invalid_input() -> void:
	assert_eq(ForestMapping.felled_at_progress(0, 0.5, PackedFloat64Array()), 0.0)
	assert_eq(ForestMapping.felled_at_progress(-3, 0.0, SMALL), 0.0, "Stufe < 0 -> Stufe 1")
	assert_almost_eq(ForestMapping.felled_at_progress(9, 0.5, SMALL), 5000.0, EPS)
	assert_eq(ForestMapping.felled_at_progress(1, NAN, SMALL), 100.0, "NaN zählt als 0")
	assert_almost_eq(ForestMapping.felled_at_progress(1, 7.0, SMALL), 999.0, 1e-9)


func test_felled_at_progress_stays_in_stage() -> void:
	for s: int in thresholds.size():
		var prev: float = -1.0
		for p: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var f: float = ForestMapping.felled_at_progress(s, p, thresholds)
			assert_eq(ForestMapping.stage_for(f, thresholds), s, "Stufe %d bei %.2f" % [s + 1, p])
			assert_true(f >= prev, "monoton in der Stufe %d" % (s + 1))
			prev = f
		var v: ForestMapping.View = ForestMapping.compute(
			ForestMapping.felled_at_progress(s, 0.5, thresholds), 1, thresholds
		)
		assert_almost_eq(
			v.felled_fraction, 0.5, 1e-9, "50 %% sichtbar gefällt (Stufe %d)" % (s + 1)
		)
	assert_true(
		ForestMapping.felled_at_progress(thresholds.size() - 1, 1.0, thresholds) < target,
		"100 % der letzten Stufe ist noch nicht das Spielende"
	)

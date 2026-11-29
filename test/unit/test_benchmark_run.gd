extends GutTest
## BenchmarkRun (src/world): Szenario-Ablauf, Kennzahlen, CSV/Text des Ego-Benchmarks.


func _two() -> Array[BenchmarkRun.Scenario]:
	var list: Array[BenchmarkRun.Scenario] = []
	list.append(BenchmarkRun.Scenario.make("a", 0.0, 0.0))
	list.append(BenchmarkRun.Scenario.make("b", 6000.0, -5.0, false))
	return list


func test_default_scenarios_cover_both_vantage_points() -> void:
	var list: Array[BenchmarkRun.Scenario] = BenchmarkRun.default_scenarios()
	assert_gte(list.size(), 5)
	var stages: Dictionary[String, bool] = {}
	var thresholds: PackedFloat64Array = Defs.load_file().zoom_thresholds()
	var has_no_lod: bool = false
	for sc: BenchmarkRun.Scenario in list:
		stages[VantagePoint.for_stage(ForestMapping.stage_for(sc.felled, thresholds)).id] = true
		assert_true(sc.name_key.begins_with("BENCH_SCN_"))
		has_no_lod = has_no_lod or not sc.lod
	assert_true(stages.has("foot") and stages.has("harvester_cabin"), "beide Standorte")
	assert_true(has_no_lod, "Stress-Szenario ohne LOD")


func test_run_through_scenarios() -> void:
	var run: BenchmarkRun = BenchmarkRun.new(1.0, _two())
	assert_eq(run.warmup_s, 1.0)
	run.start()
	assert_true(run.is_running())
	assert_eq(run.current().id, "a")
	assert_true(run.is_warming_up())
	var switched: int = 0
	var guard: int = 0
	while run.is_running() and guard < 10000:
		var tris: int = 1000 if run.index() == 0 else 3000
		if run.advance(10.0, tris, 20, 500):
			switched += 1
		guard += 1
	assert_true(run.is_done())
	assert_eq(switched, 2)
	assert_null(run.current())
	assert_eq(run.results.size(), 2)
	var r: BenchmarkRun.Result = run.results[0]
	assert_eq(r.id, "a")
	assert_almost_eq(r.frames, 100, 2, "1 s Messzeit à 10 ms")
	assert_almost_eq(r.avg_fps, 100.0, 0.5)
	assert_almost_eq(r.avg_ms, 10.0, 0.01)
	assert_almost_eq(r.avg_tris, 1000.0, 0.01)
	assert_eq(r.max_tris, 1000)
	assert_almost_eq(r.avg_draws, 20.0, 0.01)
	assert_eq(r.standing, 500)
	assert_almost_eq(run.results[1].avg_tris, 3000.0, 0.01)
	assert_false(run.advance(10.0, 0, 0, 0), "nach dem Ende passiert nichts")


func test_percentiles_and_low_fps() -> void:
	var list: Array[BenchmarkRun.Scenario] = [BenchmarkRun.Scenario.make("x", 0.0, 0.0)]
	var run: BenchmarkRun = BenchmarkRun.new(1.0, list)
	run.start()
	# Aufwärmen überspringen, dann 99 schnelle und ein langsames Bild.
	while run.is_warming_up():
		run.advance(10.0, 0, 0, 0)
	for i: int in 99:
		run.advance(5.0, 0, 0, 0)
	run.advance(100.0, 0, 0, 0)
	while run.is_running():
		run.advance(5.0, 0, 0, 0)
	var r: BenchmarkRun.Result = run.results[0]
	assert_eq(r.max_ms, 100.0)
	# ~200 Bilder: langsamstes 1 % = 2 Bilder (100 ms und 5 ms) -> ~19 fps.
	var worst: int = ceili(r.frames * 0.01)
	assert_almost_eq(r.low1_fps, 1000.0 / ((100.0 + 5.0 * (worst - 1)) / worst), 0.01)
	assert_lte(r.p99_ms, 100.0)
	assert_gt(r.avg_fps, r.low1_fps)
	assert_almost_eq(run.measure_progress(), 0.0, 1e-6, "nach dem Ende kein Szenario")


func test_csv_and_text() -> void:
	var run: BenchmarkRun = BenchmarkRun.new(0.1, _two())
	run.start()
	while run.is_running():
		run.advance(16.0, 10, 2, 7)
	var csv: PackedStringArray = run.results_csv().strip_edges().split("\n")
	assert_eq(csv.size(), 3, "Kopf + 2 Zeilen")
	assert_eq(csv[0], BenchmarkRun.CSV_HEADER)
	assert_true(csv[1].begins_with("a,"))
	assert_eq(csv[1].split(",").size(), BenchmarkRun.CSV_HEADER.split(",").size())
	var text: String = run.results_text(PackedStringArray(["Kopf"]))
	assert_true(text.begins_with("Kopf\n"))
	assert_true(text.contains("b "))
	assert_almost_eq(run.scenario_time(), 0.0, 1e-6)


func test_measure_time_has_minimum() -> void:
	var run: BenchmarkRun = BenchmarkRun.new(0.0)
	assert_eq(run.measure_s, 0.05)
	assert_eq(run.warmup_s, 0.05)
	assert_false(run.is_running(), "vor start()")
	assert_false(run.is_done())

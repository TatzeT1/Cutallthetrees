extends GutTest
## BenchmarkRun (src/world): Szenario-Ablauf, Kennzahlen, CSV/Text des Ego-Benchmarks.


func _two() -> Array[BenchmarkRun.Scenario]:
	var list: Array[BenchmarkRun.Scenario] = []
	list.append(BenchmarkRun.Scenario.make("a", 0.0, 0.0))
	list.append(BenchmarkRun.Scenario.make("b", 6000.0, -5.0, false))
	return list


func test_default_scenarios_cover_foot_walk_and_heights() -> void:
	var list: Array[BenchmarkRun.Scenario] = BenchmarkRun.default_scenarios()
	assert_gte(list.size(), 10)
	var has_no_lod: bool = false
	var has_walk: bool = false
	var heights: Dictionary[float, bool] = {}
	var ids: Dictionary[String, bool] = {}
	for sc: BenchmarkRun.Scenario in list:
		assert_true(sc.name_key.begins_with("BENCH_SCN_"))
		assert_false(ids.has(sc.id), "IDs eindeutig")
		ids[sc.id] = true
		has_no_lod = has_no_lod or not sc.lod
		has_walk = has_walk or sc.speed > 0.0
		heights[sc.height] = true
	assert_true(ids.has("foot_start"), "zu Fuß an der Start-Lichtung (Leistungsbudget)")
	assert_true(has_no_lod, "Stress-Szenario ohne LOD")
	assert_true(has_walk, "Laufen durch den Wald (Streaming)")
	for k: int in range(2, ViewEnvelope.knot_count()):
		assert_true(heights.has(ViewEnvelope.knot(k, 0)), "Höhe %s m" % ViewEnvelope.knot(k, 0))
	# M5.5 Teil 3: Fuhrpark (Fahren, Tiefflug, Basislager mit allen Fahrzeugen).
	var vehicles: Dictionary[String, String] = {}
	for sc: BenchmarkRun.Scenario in list:
		vehicles[sc.id] = sc.vehicle
	assert_eq(vehicles.get("drive_road", "") as String, "pickup")
	assert_eq(vehicles.get("heli_low", "") as String, "helicopter")
	assert_true(ids.has("base_fleet"), "Basislager mit Fuhrpark")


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
		if run.advance(10.0, tris, 20, 500, tris * 2, 0.5, 3 + run.index()):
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
	assert_almost_eq(r.avg_shadow_tris, 2000.0, 0.01, "Schattenpass")
	assert_almost_eq(r.avg_stream_ms, 0.5, 1e-4, "Streaming im Hauptthread je Bild")
	assert_eq(r.max_skeletons, 3)
	assert_almost_eq(run.results[1].avg_tris, 3000.0, 0.01)
	assert_eq(run.results[1].max_skeletons, 4)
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
	assert_eq(r.p95_ms, 5.0, "ein Ausreißer unter 200 Bildern verschiebt p95 nicht")
	assert_lte(r.p95_ms, r.p99_ms)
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


## M5.5: Die Höhen-Szenarien zeigen den Fortschritt der passenden Maßstabsstufe (früher
## Standort ↔ Stufe), also jeweils innerhalb der Stufe zur Höhen-Stützstelle.
func test_height_scenarios_match_their_stage() -> void:
	var thresholds: PackedFloat64Array = Defs.load_file().zoom_thresholds()
	for sc: BenchmarkRun.Scenario in BenchmarkRun.default_scenarios():
		if sc.height <= ViewEnvelope.EYE_HEIGHT + 0.01 or sc.vehicle != "":
			continue
		var stage: int = ForestMapping.stage_for(sc.felled, thresholds)
		assert_almost_eq(
			ViewEnvelope.knot(stage, 0),
			sc.height,
			1e-6,
			"%s: Höhe zur Stufe %d" % [sc.id, stage + 1]
		)


## M5.5 Teil 6 (Konzept 0b.3, 11): P5/P8/P10 zu Fuß und im Hubschrauber, jedes Fahrzeug einmal
## (Bodenfahrzeuge an der Front, Flieger auf ihrer Gipfelhöhe aus balance.json).
func test_acceptance_scenarios_cover_progress_and_every_vehicle() -> void:
	var defs: Defs = Defs.load_file()
	var by_id: Dictionary[String, BenchmarkRun.Scenario] = {}
	var vehicles: Dictionary[String, bool] = {}
	for sc: BenchmarkRun.Scenario in BenchmarkRun.default_scenarios():
		by_id[sc.id] = sc
		if sc.vehicle != "":
			vehicles[sc.vehicle] = true
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		assert_true(vehicles.has(v.id), "Fahrzeug %s im Benchmark" % v.id)
	for vs: Array in BenchmarkRun.VEHICLE_SCENARIOS:
		var vd: DefsVehicles.VehicleDef = defs.get_vehicle(vs[1] as String)
		var sc: BenchmarkRun.Scenario = by_id[vs[0] as String]
		if vd.controller == "drive":
			assert_true(sc.front, "%s steht an der Front" % sc.id)
			assert_almost_eq(sc.height, ViewEnvelope.EYE_HEIGHT, 1e-6)
		else:
			assert_almost_eq(sc.height, vd.ceiling, 1e-6, "%s auf Gipfelhöhe" % sc.id)
	var thresholds: PackedFloat64Array = defs.zoom_thresholds()
	for id: String in ["front_crews", "front_crews_p8", "front_crews_p10"]:
		assert_true(by_id.has(id) and by_id[id].front, id)
	for pair: Array in [["heli_front_p5", 4], ["heli_front_p8", 7], ["heli_front_p10", 8]]:
		var sc: BenchmarkRun.Scenario = by_id[pair[0] as String]
		assert_eq(sc.vehicle, "helicopter")
		assert_true(sc.front)
		assert_eq(ForestMapping.stage_for(sc.felled, thresholds), pair[1] as int, sc.id)
	assert_eq(ForestMapping.stage_for(by_id["front_crews_p10"].felled, thresholds), 8)
	assert_eq(by_id["foot_start_low"].quality, GraphicsQuality.LOW, "Grafik „Niedrig“ gemessen")
	assert_eq(by_id["foot_start"].quality, GraphicsQuality.HIGH)
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	for sc: BenchmarkRun.Scenario in BenchmarkRun.default_scenarios():
		assert_true(csv.contains("\n" + sc.name_key + ","), "Banner-Text %s" % sc.name_key)


func test_filtered_scenarios() -> void:
	var two: Array[BenchmarkRun.Scenario] = BenchmarkRun.filtered(["skycrane_top", "foot_start"])
	assert_eq(two.size(), 2)
	assert_eq(two[0].id, "foot_start", "Reihenfolge wie im Standard")
	var all: int = BenchmarkRun.default_scenarios().size()
	assert_eq(BenchmarkRun.filtered([]).size(), all, "leer = alle")
	assert_eq(BenchmarkRun.filtered(["gibt_es_nicht"]).size(), all, "ohne Treffer = alle")

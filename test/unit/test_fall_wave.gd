extends GutTest
## Fall-Welle (M5.5 Teil 4, src/core/fall_wave.gd): Fensterbreite aus der Rate, 0 bei Sprung,
## Listenplatz-Interpolation und vor allem: kein Baum verschwindet ohne Kipp-Animation.

const DESC: PackedFloat64Array = [100.0, 90.0, 80.0, 75.0, 60.0, 59.0, 40.0]


func test_window_from_rate_and_zero_on_jump() -> void:
	assert_almost_eq(FallWave.window(10.0), 14.0, 1e-9, "Rate × 1,4 s")
	assert_eq(FallWave.window(10.0, true), 0.0, "Sprung: kein Fenster")
	assert_eq(FallWave.window(0.0), 0.0)
	assert_eq(FallWave.window(-3.0), 0.0)
	assert_eq(FallWave.window(INF), 0.0)
	assert_eq(FallWave.count_threshold(500.0, 0.0, 10.0), 500.0, "ohne Fenster zählt f")
	assert_almost_eq(
		FallWave.count_threshold(500.0, 14.0, 10.0), 500.0 - 14.0 - 1.5, 1e-9, "Fenster + Puffer"
	)


func test_position_hits_list_places_and_is_monotonic() -> void:
	for j: int in DESC.size():
		assert_almost_eq(
			FallWave.position(DESC, DESC[j]), float(j), 1e-9, "p(Rang %d) = %d" % [j, j]
		)
	var last: float = -2.0
	var x: float = 130.0
	while x > 0.0:
		var p: float = FallWave.position(DESC, x)
		assert_gte(p, last, "monoton bei %s" % x)
		assert_between(p, -1.0, float(DESC.size()))
		last = p
		x -= 0.5
	assert_almost_eq(FallWave.position(DESC, 85.0), 1.5, 1e-9, "halb zwischen 90 und 80")
	assert_eq(FallWave.position(PackedFloat64Array(), 5.0), 0.0)


func test_params_progress_zero_at_crossing_and_one_at_window_end() -> void:
	var win: float = 6.0
	for j: int in DESC.size():
		var v: float = FallWave.instance_value(j)
		var at_cross: Vector2 = FallWave.params(DESC, DESC[j], win)
		assert_almost_eq(FallWave.progress(v, at_cross), 0.0, 1e-4, "Baum %d beginnt" % j)
		var at_end: Vector2 = FallWave.params(DESC, DESC[j] + win, win)
		assert_almost_eq(FallWave.progress(v, at_end), 1.0, 1e-4, "Baum %d liegt" % j)
	assert_eq(FallWave.params(DESC, 70.0, 0.0), Vector2.ZERO, "Sprung: Welle aus")
	assert_eq(FallWave.progress(-0.001, Vector2.ZERO), 0.0)
	assert_true(FallWave.has_falling(DESC, 78.0, 5.0), "80 fällt bei f = 78")
	assert_false(FallWave.has_falling(DESC, 70.0, 5.0), "zwischen 75 und 65 nichts")
	assert_false(FallWave.has_falling(DESC, 78.0, 0.0))


## Abnahme Teil 4: jeder Rang-Übergang durchläuft das Fenster sichtbar (Takt 0,1 s, Rate
## konstant): Solange der Baum noch gezählt wird, nimmt sein Fortschritt Zwischenwerte an und
## erreicht fast 1, bevor er aus der Liste fällt.
func test_no_tree_vanishes_without_tilting() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var ranks: Array[float] = []
	for _i: int in 200:
		ranks.append(rng.randf_range(0.0, 400.0))
	ranks.sort()
	ranks.reverse()
	var desc: PackedFloat64Array = PackedFloat64Array(ranks)
	for rate: float in [0.5, 3.0, 40.0]:
		var win: float = FallWave.window(rate)
		var seen_mid: PackedInt32Array = PackedInt32Array()
		var max_prog: PackedFloat64Array = PackedFloat64Array()
		seen_mid.resize(desc.size())
		max_prog.resize(desc.size())
		var f: float = 0.0
		while f < 420.0 + win * 1.5:
			var p: Vector2 = FallWave.params(desc, f, win)
			var thr: float = FallWave.count_threshold(f, win, rate)
			var visible: int = ForestCells.ChunkData._count_at_least(desc, thr)
			for j: int in visible:
				var prog: float = FallWave.progress(FallWave.instance_value(j), p)
				if prog > 0.02 and prog < 0.98:
					seen_mid[j] = 1
				max_prog[j] = maxf(max_prog[j], prog)
			f += rate * 0.1
		for j: int in desc.size():
			assert_eq(seen_mid[j], 1, "Rate %s: Baum %d kippt sichtbar" % [rate, j])
			assert_gt(max_prog[j], 0.95, "Rate %s: Baum %d liegt am Ende" % [rate, j])


func test_tilt_shrink_direction_and_display_felled() -> void:
	assert_eq(FallWave.tilt(0.0), 0.0)
	assert_almost_eq(FallWave.tilt(FallWave.TILT_END), PI * 0.5, 1e-6, "ganz umgekippt")
	assert_almost_eq(FallWave.tilt(1.0, FallWave.Style.CHAR), PI * 0.25, 1e-6, "verkohlt knickt")
	assert_eq(FallWave.tilt(0.5, FallWave.Style.DUST), 0.0, "Nanobots: zerfällt im Stehen")
	assert_eq(FallWave.shrink(0.5), 1.0)
	assert_almost_eq(FallWave.shrink(1.0), 0.0, 1e-6)
	var d: Vector3 = FallWave.fall_direction(0.0)
	assert_almost_eq(d.x, 1.0, 1e-6, "Modell-+X")
	assert_almost_eq(FallWave.fall_direction(PI * 0.5).z, -1.0, 1e-6)
	assert_almost_eq(FallWave.display_felled(10.0, 20.0, 0.05, 0.1), 15.0, 1e-9)
	assert_eq(FallWave.display_felled(10.0, 20.0, 1.0, 0.1), 20.0)
	assert_eq(FallWave.display_felled(30.0, 20.0, 0.05, 0.1), 20.0, "rückwärts: sofort")

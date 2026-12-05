extends GutTest
## Fäll-Mindestzeiten und Drossel der sichtbaren Front (Fix Fällen): harte Mindestzeit je Art,
## Daten und Validator, Leistung der Crews, Front folgt höchstens der Leistung.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _work_time(kind: CrewPlan.Kind, work_s: float = -1.0) -> float:
	var task: CrewTask = CrewTask.new(CrewTask.params_for(kind, work_s), Vector2(5.0, 3.0))
	task.assign(1, Vector2(5.0, 0.0))
	task.set_route(Vector2(5.0, 3.0), PackedVector2Array())
	var guard: float = 0.0
	while task.state != CrewTask.State.WORK and guard < 120.0:
		task.step(0.1, true, false, false, PackedVector3Array())
		guard += 0.1
	var t: float = 0.0
	while not task.fell_now and t < 400.0:
		task.step(0.05, true, false, false, PackedVector3Array())
		t += 0.05
	return t


func test_data_loaded_and_valid() -> void:
	assert_true(defs.errors.is_empty(), str(defs.errors))
	assert_true(defs.felling.enabled)
	for k: String in FellTiming.claiming_keys():
		assert_true(defs.felling.min_work_s.has(k), "Mindestzeit für " + k)


func test_tools_order_is_realistic() -> void:
	var f: DefsFelling.FellingDef = defs.felling
	assert_lt(f.min_work(CrewPlan.Kind.SAWYER), f.min_work(CrewPlan.Kind.LABORER), "Säge < Axt")
	assert_gte(f.min_work(CrewPlan.Kind.HARVESTER), 30.0, "Harvester 30-60 s")
	assert_lte(f.min_work(CrewPlan.Kind.HARVESTER), 60.0)
	assert_gt(f.min_work(CrewPlan.Kind.TERMITE), f.min_work(CrewPlan.Kind.LABORER))


func test_each_kind_needs_at_least_its_minimum() -> void:
	for k: int in FellTiming.DEFAULT_MIN_WORK_S.keys():
		var kind: CrewPlan.Kind = k as CrewPlan.Kind
		var need: float = FellTiming.min_work(kind, defs.felling)
		var took: float = _work_time(kind, need)
		assert_gte(
			took, need - 0.1, "%s nie schneller als %s s" % [FellTiming.kind_key(kind), need]
		)
		assert_lt(took, need + 4.0, "und nicht viel länger")


func test_long_hold_never_fells_before_min() -> void:
	# Auch ein lange fälliger Baum wird nie vor der Mindestzeit gefällt.
	var task: CrewTask = CrewTask.new(CrewTask.params_for(CrewPlan.Kind.LABORER), Vector2(5.0, 3.0))
	task.assign(1, Vector2(5.0, 0.0))
	task.set_route(Vector2(5.0, 3.0), PackedVector2Array())
	task.due_for = 100.0
	var t: float = 0.0
	while not task.fell_now and t < 200.0:
		task.step(0.05, true, false, false, PackedVector3Array())
		t += 0.05
	assert_gte(t, FellTiming.min_work(CrewPlan.Kind.LABORER, defs.felling) - 0.1)


func test_validator_rejects_bad_values() -> void:
	var data: Dictionary = (
		JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json")) as Dictionary
	)
	var felling: Dictionary = data["felling"] as Dictionary
	var mw: Dictionary = (felling["min_work_s"] as Dictionary).duplicate()
	mw["sawyer"] = 99.0
	felling["min_work_s"] = mw
	var d: Defs = Defs.from_dict(data)
	assert_false(d.errors.is_empty(), "Säge langsamer als Axt ist ein Fehler")
	mw["sawyer"] = 1.0
	d = Defs.from_dict(data)
	assert_false(d.errors.is_empty(), "unter der Untergrenze")
	mw["sawyer"] = 12.0
	mw.erase("harvester")
	d = Defs.from_dict(data)
	assert_false(d.errors.is_empty(), "Art fehlt")


func test_capacity_scales_with_crew_not_with_upgrades() -> void:
	var one: Array[int] = [int(CrewPlan.Kind.LABORER)]
	var three: Array[int] = [
		int(CrewPlan.Kind.LABORER), int(CrewPlan.Kind.LABORER), int(CrewPlan.Kind.LABORER)
	]
	var c1: float = FellTiming.capacity(one, defs.felling)
	assert_almost_eq(FellTiming.capacity(three, defs.felling), 3.0 * c1, 1e-9)
	assert_lt(c1, 1.0 / FellTiming.min_work(CrewPlan.Kind.LABORER, defs.felling), "inkl. Weg")
	var none: Array[int] = [int(CrewPlan.Kind.SPOTTER)]
	assert_eq(FellTiming.capacity(none, defs.felling), 0.0, "Einweiser fällen nicht")


func test_throttle_follows_at_capacity() -> void:
	var th: FellTiming.Throttle = FellTiming.Throttle.new()
	assert_eq(th.step(1000.0, 0.1, 0.5), 1000.0, "erster Aufruf: Stand übernehmen")
	var shown: float = th.step(1010.0, 1.0, 0.5)
	assert_almost_eq(shown, 1000.5, 1e-9, "höchstens Leistung mal Zeit")
	assert_almost_eq(th.lag(1010.0), 9.5, 1e-9)
	for i: int in 100:
		shown = th.step(1010.0, 0.5, 0.5)
	assert_eq(shown, 1010.0, "holt irgendwann auf, nie darüber")


func test_throttle_never_runs_ahead_or_back() -> void:
	var th: FellTiming.Throttle = FellTiming.Throttle.new()
	th.snap(50.0)
	assert_eq(th.step(50.0, 1.0, 5.0), 50.0)
	assert_eq(th.step(40.0, 1.0, 5.0), 40.0, "Rückschritt (Laden) folgt sofort")
	assert_eq(th.step(INF, 1.0, 5.0), INF, "Ende: sofort")


func test_throttle_max_lag_skips_forward() -> void:
	var th: FellTiming.Throttle = FellTiming.Throttle.new()
	th.snap(0.0)
	var shown: float = th.step(1.0e6, 1.0, 0.1, 100.0)
	assert_almost_eq(
		shown, 1.0e6 - FellTiming.MIN_LAG_TREES, 1e-3, "Rückstand höchstens Mindestgrenze"
	)
	assert_gt(th.skipped, 0)


func test_pending_queue_uses_capacity_not_fixed_rate() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	assert_eq(CrewFellQueue.factor(0.2, 0.2), 1.0, "Rate = Leistung: kein Bündeln")
	assert_gt(CrewFellQueue.factor(5.0, 0.2), 1.0)
	assert_eq(q.pending.size(), 0)


func test_seen_condition_range_and_cone() -> void:
	var cam: Vector3 = Vector3.ZERO
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	assert_true(FellTiming.seen(cam, fwd, Vector3(0, 0, -60)), "vor mir, nah")
	assert_false(FellTiming.seen(cam, fwd, Vector3(0, 0, -200)), "jenseits der Sichtweite")
	assert_false(FellTiming.seen(cam, fwd, Vector3(0, 0, 60)), "hinter mir")
	assert_false(FellTiming.seen(cam, fwd, Vector3(100, 0, 5)), "seitlich außerhalb des Kegels")
	assert_true(FellTiming.seen(cam, fwd, Vector3(40, 0, -40)), "schräg im Kegel")
	assert_true(FellTiming.seen(cam, fwd, Vector3(0, 0, 5)), "Schulterblick: ganz nah")


func test_throttle_never_skips_while_watched() -> void:
	var th: FellTiming.Throttle = FellTiming.Throttle.new()
	th.snap(0.0)
	var shown: float = th.step(1.0e6, 1.0, 0.1, 100.0, false)
	assert_almost_eq(shown, 0.1, 1e-9, "gesehen: nur Leistung mal Zeit, kein Nachspringen")
	assert_eq(th.skipped, 0)
	shown = th.step(1.0e6, 1.0, 0.1, 100.0, true)
	assert_gt(shown, 1.0e5, "ungesehen darf nachspringen")


func test_queue_keeps_seen_trees_and_expires_unseen() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	var seen_tree: ForestCells.TreeInfo = ForestCells.TreeInfo.new()
	var unseen_tree: ForestCells.TreeInfo = ForestCells.TreeInfo.new()
	unseen_tree.wx = 500.0
	unseen_tree.gx = 7
	for t: ForestCells.TreeInfo in [seen_tree, unseen_tree]:
		var item: CrewFellQueue.Item = CrewFellQueue.Item.new()
		item.tree = t
		q.pending[t.key()] = item
	var is_seen: Callable = func(t: ForestCells.TreeInfo) -> bool: return t.wx < 100.0
	var gone: Array[ForestCells.TreeInfo] = q.expire(CrewFellQueue.MAX_WAIT_S + 5.0, is_seen)
	assert_eq(gone.size(), 1, "nur der ungesehene verschwindet")
	assert_eq(gone[0], unseen_tree)
	assert_eq(q.pending.size(), 1, "der gesehene wartet weiter")


func test_arc_share_scales_front_rate() -> void:
	var a: float = FellTiming.arc_share(3, 28.0, 40.0, 300.0)
	assert_between(a, 0.05, 0.5, "Crews decken nur einen Teil des Rings ab")
	assert_gt(FellTiming.arc_share(3, 28.0, 40.0, 3000.0), 0.0)
	assert_eq(FellTiming.arc_share(3, 28.0, 40.0, 10.0), 1.0, "kleiner Ring: ganz abgedeckt")
	assert_eq(FellTiming.arc_share(0, 28.0, 40.0, 300.0), 1.0)
	assert_gte(FellTiming.arc_share(1, 1.0, 1.0, 1.0e9), FellTiming.MIN_ARC_SHARE)

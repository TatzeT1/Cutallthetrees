extends GutTest
## Sichtbare Belegschaft (M5.5 Teil 4, Konzept 5.2/5.4b): CrewPlan (Anzahlen, Obergrenzen,
## Einsatzstellen, Baum-Auswahl, Lkw-Strecke, Animationsbudget) und CrewTask (Arbeitsablauf:
## hingehen, arbeiten, Baum fällt erst nach getaner Arbeit, Leerlauf bei Widerstand).

## Kompakte Welt (M5.5b Teil 3): Bäume des Konzessionsgebiets (balance.json world).
const TARGET: float = 280000.0

var pattern: ClearingPattern
var cells: ForestCells
var terrain: Terrain
var defs: Defs


func before_all() -> void:
	pattern = ClearingPattern.shared(ForestRenderer.LAYOUT_SEED, TARGET)
	terrain = Terrain.shared(ForestRenderer.LAYOUT_SEED)
	cells = ForestCells.new(pattern, ForestRenderer.LAYOUT_SEED, [], PackedFloat32Array(), terrain)
	defs = Defs.load_file()


func _state(bought: Dictionary[String, int]) -> GameState:
	var st: GameState = GameState.new_game(defs)
	for id: String in bought:
		st.bought[id] = bought[id]
	return st


func test_front_speed_and_bands() -> void:
	assert_eq(CrewPlan.front_speed(10.0, 0.0), 0.0)
	assert_eq(CrewPlan.front_speed(10.0, INF), 0.0)
	var v: float = CrewPlan.front_speed(100.0, 1000.0)
	assert_almost_eq(v, 100.0 / (0.07 * TAU * 1000.0), 1e-9)
	assert_eq(CrewPlan.band_for(0.1), CrewPlan.Band.HAND)
	assert_eq(CrewPlan.band_for(1.0), CrewPlan.Band.MACHINES)
	assert_eq(CrewPlan.band_for(20.0), CrewPlan.Band.FIRE)
	assert_eq(CrewPlan.band_for(500.0), CrewPlan.Band.CHAINS)


func test_counts_grow_logarithmically_and_respect_caps() -> void:
	for k: CrewPlan.Kind in CrewPlan.KINDS.keys():
		var cap: int = CrewPlan.KINDS[k]["cap"] as int
		assert_eq(CrewPlan.count(k, 0.0), 0, "ohne Bestand keine Einheit (%d)" % k)
		assert_eq(CrewPlan.count(k, 1.0), maxi(1, CrewPlan.count(k, 1.0)), "ab 1 mindestens 1")
		var last: int = 0
		for owned: float in [1.0, 3.0, 10.0, 100.0, 1e4, 1e9]:
			var n: int = CrewPlan.count(k, owned)
			assert_between(n, 1, cap, "Obergrenze %d" % k)
			assert_gte(n, last, "monoton")
			last = n
		assert_eq(CrewPlan.count(k, 1e12), cap, "Höchstzahl bei großem Bestand (%d)" % k)
	# Beiwerk: Tagelöhner bleiben in der Ketten-Stufe, aber weniger.
	var full: int = CrewPlan.count(CrewPlan.Kind.LABORER, 500.0, CrewPlan.Band.HAND)
	var side: int = CrewPlan.count(CrewPlan.Kind.LABORER, 500.0, CrewPlan.Band.CHAINS)
	assert_lt(side, full)
	assert_gte(side, 1)


func test_plan_follows_stock_and_is_deterministic() -> void:
	var st: GameState = _state({"p1": 10, "p2": 5, "p5": 10, "p6": 4, "p8": 3, "p10": 6})
	st.progress.piles.crews = {"truck": 6}
	var units: Array[CrewPlan.Unit] = CrewPlan.plan(st, 1.0, 120.0)
	var t: Dictionary[CrewPlan.Kind, int] = CrewPlan.tally(units)
	var n_lab: int = t.get(CrewPlan.Kind.LABORER, 0)
	var n_saw: int = t.get(CrewPlan.Kind.SAWYER, 0)
	var n_spot: int = t.get(CrewPlan.Kind.SPOTTER, 0)
	var n_carry: int = t.get(CrewPlan.Kind.CARRIER, 0)
	var n_harv: int = t.get(CrewPlan.Kind.HARVESTER, 0)
	var n_truck: int = t.get(CrewPlan.Kind.TRUCK, 0)
	var n_term: int = t.get(CrewPlan.Kind.TERMITE, 0)
	var n_wood: int = t.get(CrewPlan.Kind.WOODPECKER, 0)
	var n_chain: int = t.get(CrewPlan.Kind.CHAIN, 0)
	var n_dozer: int = t.get(CrewPlan.Kind.BULLDOZER, 0)
	assert_gt(n_lab, 0, "P5: Tagelöhner")
	assert_eq(n_saw, n_spot, "Trupps vollständig")
	assert_eq(n_saw, n_carry)
	assert_gt(n_harv, 0, "P8: Harvester")
	assert_gt(n_truck, 0, "P8: Holz-Lkw")
	assert_gt(n_term, 0, "P1: Termiten")
	assert_gt(n_wood, 0, "P2: Specht")
	assert_gt(n_chain, 0, "P10: Kettenpaar")
	assert_eq(n_dozer, 0, "ohne P7 kein Bulldozer")
	var again: Array[CrewPlan.Unit] = CrewPlan.plan(st, 1.0, 120.0)
	assert_eq(again.size(), units.size())
	var ids: Dictionary[int, bool] = {}
	for i: int in units.size():
		assert_eq(units[i].id(), again[i].id(), "gleiche Reihenfolge")
		assert_false(ids.has(units[i].id()), "Kennung eindeutig")
		ids[units[i].id()] = true
		assert_between(units[i].site, 0, CrewPlan.SITE_COUNT - 1)
	assert_eq(CrewPlan.plan(null, 1.0, 10.0).size(), 0)
	assert_almost_eq(CrewPlan.owned_units(st, "p5"), 10.0, 1e-9)


## Schlimmster Fall: alle Arten an der Obergrenze; Skelett-Figuren bleiben unter dem Budget,
## sobald die Darstellung die nächsten auswählt.
func test_worst_case_counts() -> void:
	var all: Dictionary[String, int] = {}
	for i: int in 10:
		all["p%d" % (i + 1)] = 100000
	var st: GameState = _state(all)
	st.progress.piles.crews = {"truck": 99}
	var units: Array[CrewPlan.Unit] = CrewPlan.plan(st, 0.1, 1000.0)
	var total: int = 0
	var skel: int = 0
	for k: CrewPlan.Kind in CrewPlan.KINDS.keys():
		var cap: int = CrewPlan.KINDS[k]["cap"] as int
		if k == CrewPlan.Kind.TRUCK:
			cap = mini(cap, CrewPlan.HAULER_MAX_SHOWN)
		total += cap
		if CrewPlan.is_skeletal(k):
			skel += CrewPlan.KINDS[k]["cap"] as int
	assert_eq(units.size(), total, "alle an der Obergrenze")
	assert_true(CrewPlan.is_skeletal(CrewPlan.Kind.LABORER))
	assert_false(CrewPlan.is_skeletal(CrewPlan.Kind.TRUCK))
	assert_lte(skel, CrewPlan.SKELETON_BUDGET + 4, "Skelett-Arten knapp am Budget")


func test_sites_are_on_cleared_dry_ground_near_the_player() -> void:
	for rho: float in [30.0, 250.0, 700.0]:
		for theta: float in [0.4, 2.0, -1.2]:
			var px: float = cos(theta) * rho * 0.6
			var pz: float = sin(theta) * rho * 0.6
			var s: Array[Vector2] = CrewPlan.sites(pattern, terrain, rho, px, pz)
			assert_gt(s.size(), 0, "Stellen bei ρ=%s θ=%s" % [rho, theta])
			for p: Vector2 in s:
				var re: float = pattern.effective_radius(p)
				assert_lt(re, rho, "gerodet (nicht im stehenden Wald)")
				assert_gt(re, rho * 0.6, "nahe an der Front")
				assert_lte(terrain.water_depth(p.x, p.y), 0.05, "nicht im Wasser")
				var dth: float = absf(wrapf(atan2(p.y, p.x) - theta, -PI, PI))
				var lim: float = maxf(0.9, 1.1 * CrewPlan.SITE_SPACING / rho * 2.0)
				assert_lt(dth, lim, "in Richtung des Spielers")
	assert_eq(CrewPlan.sites(pattern, terrain, 0.0, 0.0, 0.0).size(), 0)
	assert_eq(CrewPlan.sites(null, terrain, 50.0, 0.0, 0.0).size(), 0)


func test_claim_takes_the_next_tree_of_the_pattern() -> void:
	var f: float = pattern.felled_at_radius(60.0) + cells.start_trees
	var site: Vector2 = CrewPlan.sites(pattern, terrain, 60.0, 0.0, -50.0)[0]
	var taken: Dictionary[int, bool] = {}
	var hand: HandFelled = HandFelled.new()
	var t: ForestCells.TreeInfo = CrewPlan.claim(cells, hand, f, site.x, site.y, 40.0, taken)
	assert_not_null(t, "an der Front steht Wald")
	assert_gte(t.rank, f, "stehender Baum")
	var check: Callable = func(x: ForestCells.TreeInfo) -> bool:
		var at: Vector2 = Vector2(x.wx, x.wz)
		var q: Vector2 = at + (site - at).normalized() * CrewPlan.EDGE_CHECK
		return x.rank >= f and pattern.rank(q) < f
	for o: ForestCells.TreeInfo in cells.trees_in_radius(site.x, site.y, 40.0, check):
		assert_gte(o.rank, t.rank, "kleinster Rang unter den Randbäumen im Umkreis")
	var tq: Vector2 = (
		Vector2(t.wx, t.wz) + (site - Vector2(t.wx, t.wz)).normalized() * CrewPlan.EDGE_CHECK
	)
	assert_lt(pattern.rank(tq), f, "am Waldrand, von der Rodung aus erreichbar")
	taken[t.key()] = true
	var t2: ForestCells.TreeInfo = CrewPlan.claim(cells, hand, f, site.x, site.y, 40.0, taken)
	assert_ne(t2.key(), t.key(), "kein Baum doppelt vergeben")
	assert_gte(t2.rank, t.rank)
	hand.add_tree(t2.key(), t2.rank)
	var t3: ForestCells.TreeInfo = CrewPlan.claim(cells, hand, f, site.x, site.y, 40.0, taken)
	assert_ne(t3.key(), t2.key(), "von Hand gefällte zählen nicht")
	assert_null(CrewPlan.claim(null, hand, f, 0.0, 0.0, 40.0, taken))


func test_trucks_drive_on_the_main_road_back_and_forth() -> void:
	var spoke: float = CrewPlan.nearest_spoke(pattern, 300.0, 10.0)
	assert_true(pattern.spoke_angles.has(spoke), "eine der Hauptstraßen")
	var rho: float = 800.0
	var seen_out: bool = false
	var seen_in: bool = false
	var last_r: float = -1.0
	for i: int in 400:
		var p: Vector3 = CrewPlan.road_pose(spoke, rho, i * 1.0, 0.0, true)
		var r: float = Vector2(p.x, p.y).length()
		assert_between(r, rho * CrewPlan.ROAD_FROM - 3.0, rho * CrewPlan.ROAD_TO + 3.0)
		var lat: float = absf(Vector2(p.x, p.y).dot(Vector2(-sin(spoke), cos(spoke))))
		assert_lt(lat, CrewPlan.LANE_OFFSET + 0.01, "auf der Fahrbahn")
		if last_r >= 0.0:
			seen_out = seen_out or r > last_r
			seen_in = seen_in or r < last_r
		last_r = r
	assert_true(seen_out and seen_in, "pendelt zwischen Lager und Front")
	assert_eq(CrewPlan.nearest_spoke(null, 0.0, 0.0), CrewPlan.VIEW_THETA)


func test_animation_budget_strides() -> void:
	assert_eq(CrewPlan.anim_stride(10.0), 1, "nah: jedes Bild")
	assert_eq(CrewPlan.anim_stride(45.0), 2, "ab 30 m jedes zweite Bild")
	assert_eq(CrewPlan.anim_stride(150.0), 4)
	assert_eq(CrewPlan.anim_stride(300.0), 0, "jenseits 220 m keine Figuren")


# --- CrewTask ---------------------------------------------------------------------------


func _run(task: CrewTask, seconds: float, due: bool, blocked: bool = false) -> Dictionary:
	var hits: int = 0
	var fells: int = 0
	var t: float = 0.0
	while t < seconds:
		task.step(0.05, due, false, blocked, PackedVector3Array())
		hits += 1 if task.hit_now else 0
		fells += 1 if task.fell_now else 0
		t += 0.05
	return {"hits": hits, "fells": fells}


func test_task_walks_works_and_fells_only_when_due() -> void:
	var p: CrewTask.Params = CrewTask.params_for(CrewPlan.Kind.LABORER)
	var task: CrewTask = CrewTask.new(p, Vector2(10.0, 0.0))
	assert_true(task.needs_target())
	task.assign(42, Vector2(0.0, 0.0))
	assert_eq(task.anim(), CrewTask.Anim.WALK)
	var r: Dictionary = _run(task, 12.0, false)
	assert_almost_eq(task.pos.distance_to(Vector2.ZERO), p.stand_dist, 0.2, "am Standplatz")
	assert_eq(task.state, CrewTask.State.WORK, "arbeitet, solange der Baum nicht fällig ist")
	assert_eq(task.anim(), CrewTask.Anim.WORK)
	var hits: int = r["hits"]
	var fells: int = r["fells"]
	assert_gt(hits, 3, "mehrere sichtbare Hiebe")
	assert_eq(fells, 0, "kein Fall ohne Simulation")
	assert_between(task.cycle_phase(), 0.0, 1.0)
	var r2: Dictionary = _run(task, float(p.min_cycles) * p.cycle_s + 1.2, true)
	var fells2: int = r2["fells"]
	assert_eq(fells2, 1, "fällig + genug Hiebe: fällt nach dem laufenden Hieb")
	assert_eq(task.felled, 1)
	_run(task, CrewTask.FELL_S + p.rest_s + 0.2, false)
	assert_true(task.needs_target(), "nächster Baum")


func test_task_needs_minimum_work_and_holds_at_most_max_hold() -> void:
	var p: CrewTask.Params = CrewTask.params_for(CrewPlan.Kind.LABORER)
	var task: CrewTask = CrewTask.new(p, Vector2(1.2, 0.0))
	task.assign(1, Vector2.ZERO)
	# Sofort fällig: erst nach min_cycles Zyklen fällt er (Arbeit erledigt).
	var t: float = 0.0
	var fell_at: float = -1.0
	while t < 80.0 and fell_at < 0.0:
		task.step(0.05, true, false, false, PackedVector3Array())
		t += 0.05
		if task.fell_now:
			fell_at = t
	assert_gt(fell_at, p.min_cycles * p.cycle_s - 0.1, "nicht vor getaner Arbeit")
	assert_lt(
		fell_at, p.setup_s + p.min_cycles * p.cycle_s + p.cycle_s + 0.5, "ohne zusätzliches Warten"
	)
	# Weit weg und fällig: Er fällt NICHT ohne die Crew (Playtest-Runde 2, A2), sie beeilt sich
	# und fällt ihn erst am Standplatz.
	var far: CrewTask = CrewTask.new(p, Vector2(60.0, 0.0))
	far.assign(2, Vector2.ZERO)
	var r: Dictionary = _run(far, p.max_hold_s + 0.5, true)
	var fells: int = r["fells"]
	assert_eq(fells, 0, "kein Fall, solange die Einheit unterwegs ist")
	assert_eq(far.state, CrewTask.State.WALK)
	var fell_pos: Vector2 = Vector2.INF
	for _i: int in 3000:
		far.step(0.05, true, false, false, PackedVector3Array())
		if far.fell_now:
			fell_pos = far.pos
			break
	assert_ne(fell_pos.x, INF, "fällt nach getaner Arbeit")
	assert_almost_eq(fell_pos.distance_to(Vector2.ZERO), p.stand_dist, 0.05, "am Baum gefällt")


func test_machine_fells_only_at_the_tree_after_driving_its_route() -> void:
	var p: CrewTask.Params = CrewTask.params_for(CrewPlan.Kind.HARVESTER)
	assert_true(p.drives, "Harvester fährt")
	var task: CrewTask = CrewTask.new(p, Vector2(0.0, 30.0))
	task.heading = PI * 0.5
	task.assign(7, Vector2(0.0, 0.0))
	var stand: Vector2 = Vector2(0.0, p.stand_dist)
	# Um ein Hindernis herum über einen Zwischenpunkt.
	task.set_route(stand, PackedVector2Array([Vector2(12.0, 15.0), stand]))
	var max_turn: float = 0.0
	var last_h: float = task.heading
	var near_wp: bool = false
	var fell_at: Vector2 = Vector2.INF
	for _i: int in 2000:
		task.step(0.05, true, false, false, PackedVector3Array())
		max_turn = maxf(max_turn, absf(wrapf(task.heading - last_h, -PI, PI)) / 0.05)
		last_h = task.heading
		near_wp = near_wp or task.pos.distance_to(Vector2(12.0, 15.0)) < 1.5
		if task.fell_now:
			fell_at = task.pos
			break
	assert_true(near_wp, "fährt den Umweg")
	assert_lte(max_turn, p.turn_rate + 1e-3, "lenkt, statt sich auf der Stelle zu drehen")
	assert_ne(fell_at.x, INF, "Baum gefallen")
	assert_almost_eq(fell_at.distance_to(stand), 0.0, 0.05, "Fällzeitpunkt = Maschine am Ziel")


func test_stuck_unit_gives_up_instead_of_teleporting() -> void:
	var p: CrewTask.Params = CrewTask.params_for(CrewPlan.Kind.LABORER)
	var task: CrewTask = CrewTask.new(p, Vector2(0.0, 10.0))
	task.assign(3, Vector2.ZERO)
	# Die Einheit kommt nicht voran (Stillstand): nie schneller als die Grenze am Platz.
	task.yield_scale = 0.0
	var wall: PackedVector3Array = PackedVector3Array()
	for k: int in range(-30, 31):
		wall.append(Vector3(float(k) * 0.3, 5.0, 0.4))
	var t: float = 0.0
	while task.state == CrewTask.State.WALK and t < 200.0:
		task.step(0.1, false, false, false, wall)
		t += 0.1
	assert_ne(task.state, CrewTask.State.WALK, "nicht ewig festgefahren")
	assert_true(task.stuck_now, "festgefahren gemeldet")
	assert_true(task.needs_target(), "Ziel aufgegeben, neu planen")
	assert_almost_eq(task.pos.y, 10.0, 0.01, "nicht zum Standplatz versetzt")
	assert_lt(t, task.route_len / p.speed * CrewTask.STUCK_FACTOR + CrewTask.STUCK_EXTRA_S + 1.0)


func test_sites_stay_until_the_player_is_far_away() -> void:
	var rho: float = 600.0
	var a: float = CrewPlan.anchor_for(300.0, 10.0)
	assert_true(CrewPlan.keep_anchor(a, 300.0, 40.0, rho), "ein paar Meter: Stellen bleiben")
	assert_false(CrewPlan.keep_anchor(a, -300.0, 10.0, rho), "andere Seite: neu verteilen")
	assert_false(CrewPlan.keep_anchor(NAN, 300.0, 10.0, rho), "ohne Anker neu")
	assert_eq(CrewPlan.anchor_for(0.0, 0.0), CrewPlan.VIEW_THETA)
	var old: Array[Vector2] = [Vector2(0, 0), Vector2(50, 0), Vector2(-50, 0)]
	var fresh: Array[Vector2] = [Vector2(-48, 2), Vector2(2, 1), Vector2(52, -1), Vector2(99, 9)]
	var m: Array[Vector2] = CrewPlan.match_sites(old, fresh)
	assert_eq(m[0], Vector2(2, 1), "Index bleibt an der nächsten Stelle")
	assert_eq(m[1], Vector2(52, -1))
	assert_eq(m[2], Vector2(-48, 2))
	assert_eq(m[3], Vector2(99, 9), "übrige hinten an")
	assert_eq(CrewPlan.match_sites([] as Array[Vector2], fresh), fresh)


func test_claim_can_prefer_the_nearest_of_the_next_trees() -> void:
	var f: float = 3000.0
	var rho: float = pattern.clear_radius(f)
	var site: Vector2 = CrewPlan.sites(pattern, terrain, rho, 0.0, -100.0)[0]
	var taken: Dictionary[int, bool] = {}
	var first: ForestCells.TreeInfo = CrewPlan.claim(cells, null, f, site.x, site.y, 40.0, taken)
	var near: Vector2 = site + Vector2(30.0, 0.0)
	var picked: ForestCells.TreeInfo = CrewPlan.claim(
		cells, null, f, site.x, site.y, 40.0, taken, 4, near
	)
	assert_not_null(picked)
	assert_lte(
		Vector2(picked.wx, picked.wz).distance_to(near),
		Vector2(first.wx, first.wz).distance_to(near) + 1e-6,
		"unter den nächsten Bäumen der nächstgelegene"
	)


func test_claim_cache_gives_the_same_trees_and_builds_once() -> void:
	var f: float = pattern.felled_at_radius(60.0) + cells.start_trees
	var site: Vector2 = CrewPlan.sites(pattern, terrain, 60.0, 0.0, -50.0)[0]
	var cache: ClaimCache = ClaimCache.new()
	var taken: Dictionary[int, bool] = {}
	var hand: HandFelled = HandFelled.new()
	for round_i: int in 5:
		for pick: int in [1, 4]:
			var plain: ForestCells.TreeInfo = CrewPlan.claim(
				cells, hand, f, site.x, site.y, 40.0, taken, pick, site
			)
			var cached: ForestCells.TreeInfo = CrewPlan.claim(
				cells, hand, f, site.x, site.y, 40.0, taken, pick, site, cache
			)
			assert_not_null(cached)
			assert_eq(cached.key(), plain.key(), "gleicher Baum wie ohne Zwischenspeicher")
		taken[CrewPlan.claim(cells, hand, f, site.x, site.y, 40.0, taken).key()] = true
	assert_eq(cache.total_rebuilds, 1, "die Liste der Stelle wird nur einmal gebaut")
	cache.begin_frame()
	var far_site: Vector2 = site + Vector2(200.0, 0.0)
	var none: Array[ForestCells.TreeInfo] = cache.pick(
		cells,
		far_site.x,
		far_site.y,
		40.0,
		f,
		2,
		func(_t: ForestCells.TreeInfo) -> bool: return true
	)
	cache.pick(
		cells,
		site.x + 100.0,
		site.y,
		40.0,
		f,
		2,
		func(_t: ForestCells.TreeInfo) -> bool: return true
	)
	assert_lte(cache.rebuilds, 1, "höchstens eine neue Liste je Bild")
	assert_not_null(none)


func test_task_idles_when_blocked_and_drops_lost_trees() -> void:
	var task: CrewTask = CrewTask.new(CrewTask.params_for(CrewPlan.Kind.SAWYER), Vector2(6.0, 0.0))
	task.assign(5, Vector2.ZERO)
	var r: Dictionary = _run(task, 5.0, true, true)
	assert_eq(task.state, CrewTask.State.BLOCKED, "Widerstand: Leerlauf")
	assert_eq(task.anim(), CrewTask.Anim.IDLE)
	var fells: int = r["fells"]
	var hits: int = r["hits"]
	assert_eq(fells, 0)
	assert_eq(hits, 0)
	task.step(0.05, false, false, false, PackedVector3Array())
	assert_eq(task.state, CrewTask.State.WALK, "danach geht es weiter")
	task.step(0.05, false, true, false, PackedVector3Array())
	assert_true(task.needs_target(), "Baum weg (Spieler): neues Ziel")
	task.assign(6, Vector2.ZERO)
	task.drop()
	assert_false(task.has_target)
	task.assign(-77, Vector2.ZERO)
	assert_true(task.has_target, "negative Zellen-Schlüssel sind gültig")


func test_task_steers_around_trunks() -> void:
	var obstacles: PackedVector3Array = [Vector3(0.0, -1.0, 0.4)]
	var dir: Vector2 = CrewTask.steer(Vector2.ZERO, Vector2(0.0, -1.0), obstacles, Vector2(0, -5))
	assert_gt(absf(dir.x), 0.2, "weicht seitlich aus")
	var same: Vector2 = CrewTask.steer(Vector2.ZERO, Vector2(0.0, -1.0), obstacles, Vector2(0, -1))
	assert_almost_eq(same.x, 0.0, 1e-6, "der Zielbaum ist kein Hindernis")
	# Ein Gang durch einen kleinen Hain kommt an, ohne einen Stamm zu durchdringen.
	var task: CrewTask = CrewTask.new(CrewTask.params_for(CrewPlan.Kind.LABORER), Vector2(0.0, 8.0))
	task.assign(9, Vector2(0.0, -2.0))
	var grove: PackedVector3Array = [Vector3(0.1, 3.0, 0.45), Vector3(-0.6, 0.5, 0.4)]
	for _i: int in 400:
		task.step(0.05, false, false, false, grove)
		for o: Vector3 in grove:
			assert_gt(
				task.pos.distance_to(Vector2(o.x, o.y)), o.z - 0.05, "kein Stamm durchdrungen"
			)
	assert_eq(task.state, CrewTask.State.WORK, "angekommen")
	for k: CrewPlan.Kind in [CrewPlan.Kind.BULLDOZER, CrewPlan.Kind.HARVESTER, CrewPlan.Kind.CHAIN]:
		assert_gt(CrewTask.params_for(k).speed, 1.5, "Maschinen sind schneller")
		assert_true(CrewTask.params_for(k).drives, "Maschinen fahren")
	for k: CrewPlan.Kind in CrewPlan.ANIMALS:
		var p: CrewTask.Params = CrewTask.params_for(k)
		assert_almost_eq(p.speed, CrewPlan.walk_speed_of(k), 1e-9)
		assert_lt(p.speed, 4.5, "Tiere sind keine Maschinen")
		assert_true(p.add_trunk, "Tiere stehen am Stammrand")
		assert_almost_eq(p.stand_dist, CrewPlan.reach_of(k), 1e-9)
		assert_true(CrewPlan.is_skeletal(k) and CrewPlan.is_animal(k))
	assert_gte(CrewTask.params_for(CrewPlan.Kind.CHAIN).min_cycles, 2)


func test_road_trucks_only_with_hired_trucks() -> void:
	var st: GameState = _state({"p5": 10, "p8": 30})
	var none: Dictionary[CrewPlan.Kind, int] = CrewPlan.tally(CrewPlan.plan(st, 1.0, 120.0))
	assert_eq(none.get(CrewPlan.Kind.TRUCK, 0) as int, 0, "ohne angeheuerte Lkw keine Holz-Lkw")
	st.progress.piles.crews = {"truck": 3}
	var some: Dictionary[CrewPlan.Kind, int] = CrewPlan.tally(CrewPlan.plan(st, 1.0, 120.0))
	assert_lte(some.get(CrewPlan.Kind.TRUCK, 0) as int, 3, "höchstens so viele wie angeheuert")
	assert_gt(some.get(CrewPlan.Kind.TRUCK, 0) as int, 0)

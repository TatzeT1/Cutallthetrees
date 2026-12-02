extends GutTest
## Plantagen-Kreislauf im Simulationskern (FORTSCHRITT 7.5): Plantagenernte zählt zum Ziel F,
## der Urwald ist endlich (Crews fällen nur bis zum Urwald-Ende), Endlos läuft darüber hinaus.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	defs = Fixture.minimal_defs()
	defs.progress.haulers.enabled = false
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	f.enabled = true
	f.rot_s = PackedFloat64Array([240.0, 540.0, 720.0])
	f.growth_s = PackedFloat64Array([240.0, 720.0, 1200.0])
	f.harvest_value = PackedFloat64Array([0.5, 1.0])
	f.tree_weight = 0.5
	f.price_factor = 0.5
	f.world_weight = 1.0
	f.kinds = [_fk("gardener", 0.5, 0.0), _fk("harvest", 0.0, 2.0)]
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.bought["p1"] = 5


static func _fk(id: String, pr: float, hr: float) -> DefsProgress.ForestryKind:
	var k: DefsProgress.ForestryKind = DefsProgress.ForestryKind.new()
	k.id = id
	k.plant_rate = pr
	k.harvest_rate = hr
	return k


func _live(state: GameState, total: float, step: float = 5.0) -> void:
	var left: float = total
	while left > 1e-9:
		var d: float = minf(step, left)
		sim.tick(state, d)
		state.sim_tick += roundi(d / Simulation.TICK_DT)
		left -= d


func _staff() -> void:
	s.progress.plantation.staff = {"gardener": 40, "harvest": 5}
	s.progress.plantation.auto = true


func test_plantation_harvest_counts_toward_the_goal() -> void:
	var base: GameState = s.copy()
	_staff()
	_live(s, 1500.0)
	_live(base, 1500.0)
	var pl: Plantation = s.progress.plantation
	assert_gt(pl.harvested, 0, "geerntet")
	assert_gt(s.progress.plant_world, 0.0, "Weltbaum-Äquivalente gebucht")
	assert_gt(s.felled, base.felled, "Plantagenernte zählt zu F")
	assert_eq(base.progress.plant_world, 0.0)
	# Der Urwald-Rang ändert sich durch die Plantage nicht (Gesamtstand minus Plantage).
	var c_base: float = sim.eco.concession(base).world_felled(base.felled)
	var c_plant: float = sim.eco.concession(s).world_felled(s.felled)
	assert_almost_eq(c_plant, c_base, maxf(c_base * 0.02, 1.0))


func test_world_weight_and_certificate_scale_the_gain() -> void:
	_staff()
	var a: GameState = s.copy()
	_live(a, 1500.0)
	defs.progress.forestry.world_weight = 2.0
	var b: GameState = s.copy()
	_live(b, 1500.0)
	assert_almost_eq(
		b.progress.plant_world, a.progress.plant_world * 2.0, a.progress.plant_world * 0.03
	)
	defs.progress.forestry.world_weight = 1.0
	var m: Economy.Modifiers = sim.eco.modifiers(s)
	m.haul.plantation_price_mult = 3.0
	var c: GameState = s.copy()
	sim.haul.plantation_step(c, m, 1500.0, 0, 0.0)
	sim.haul.apply_plant_world(c, INF)
	var m1: Economy.Modifiers = sim.eco.modifiers(s)
	var d: GameState = s.copy()
	sim.haul.plantation_step(d, m1, 1500.0, 0, 0.0)
	sim.haul.apply_plant_world(d, INF)
	assert_almost_eq(
		c.progress.plant_world, d.progress.plant_world * 3.0, 1e-6 + c.progress.plant_world * 1e-9
	)


func test_gain_is_clamped_at_the_goal() -> void:
	_staff()
	s.felled = defs.target_trees - 1.0
	_live(s, 1500.0)
	assert_eq(s.felled, defs.target_trees, "nie über dem Ziel ohne Endlos")
	assert_true(sim.is_finished(s))
	var conc: Concession = sim.eco.concession(s)
	assert_almost_eq(
		conc.raw_world(s.felled) - s.progress.plant_world, conc.world_felled(s.felled), 1.0
	)


func test_apply_plant_world_edge_cases() -> void:
	sim.haul.apply_plant_world(s, INF)
	assert_eq(s.progress.plant_world, 0.0, "nichts offen")
	var m: Economy.Modifiers = sim.eco.modifiers(s)
	s.progress.plantation.staff = {"gardener": 100, "harvest": 100}
	s.progress.plantation.auto = true
	s.progress.plantation.advance_aggregate(defs.progress.forestry, 0.0, 0)
	sim.haul.plantation_step(s, m, 30.0, 0, 0.0)
	var before: float = s.felled
	sim.haul.apply_plant_world(s, before)
	assert_eq(s.felled, before, "Kappe unterhalb: nichts bewegt sich")


func test_urwald_is_finite_with_a_larger_goal() -> void:
	defs.world.goal_mult = 1.5
	sim = Simulation.new(defs, 7)
	var conc: Concession = sim.eco.concession(s)
	var cap: float = conc.urwald_cap()
	assert_lt(cap, defs.target_trees, "Urwald endet vor dem Ziel")
	s.felled = cap * 0.999
	s.bought["p1"] = 500
	_live(s, 600.0)
	# Crews stehen am Urwald-Ende, die Zeit läuft weiter.
	assert_almost_eq(s.felled, cap, cap * 1e-6, "F bleibt am Urwald-Ende ohne Plantage")
	assert_gt(s.play_time_s, 100.0, "die Zeit läuft")
	assert_almost_eq(sim.eco.concession(s).world_felled(s.felled), conc.urwald_world(), 1.0)
	# Mit Plantage geht es weiter bis zum Ziel.
	_staff()
	var f0: float = s.felled
	_live(s, 3000.0)
	assert_gt(s.felled, f0, "die Plantage liefert den Rest")
	assert_gt(s.progress.plant_world, 0.0)
	assert_almost_eq(
		sim.eco.concession(s).world_felled(s.felled), conc.urwald_world(), 1.0, "Front steht"
	)


func test_goal_reached_through_plantation_alone() -> void:
	defs.world.goal_mult = 1.5
	sim = Simulation.new(defs, 7)
	var conc: Concession = sim.eco.concession(s)
	s.felled = conc.urwald_cap()
	_staff()
	s.progress.plantation.staff["harvest"] = 40
	var guard: int = 0
	while not sim.is_finished(s) and guard < 400:
		_live(s, 60.0, 15.0)
		guard += 1
	assert_true(sim.is_finished(s), "Ziel allein aus der Plantage")
	assert_eq(s.felled, defs.target_trees)


func test_endless_goes_on_beyond_the_target() -> void:
	_staff()
	s.felled = defs.target_trees
	s.progress.endless = true
	var f0: float = s.felled
	_live(s, 1500.0)
	assert_gt(s.felled, f0, "Zähler läuft über das Ziel")
	assert_gt(s.progress.plant_world, 0.0)
	assert_false(sim.is_finished(s))
	# Offline: ebenfalls ohne Kappung am Ziel.
	var t0: float = 1_795_000_000.0
	s.last_saved_unix = t0
	var before: float = s.felled
	var r: Simulation.OfflineResult = sim.apply_offline(s, t0 + 3600.0)
	assert_gt(s.felled, before)
	assert_gt(r.harvested, 0)


func test_idle_advance_pays_and_harvests() -> void:
	defs.world.goal_mult = 1.5
	sim = Simulation.new(defs, 7)
	s.felled = sim.eco.concession(s).urwald_cap()
	_staff()
	s.capital = 100.0
	_live(s, 2400.0)
	assert_gt(s.progress.plantation.harvested, 0)
	assert_gt(s.total_earned, 0.0, "Erlös der Ernte auch ohne Crews")


func test_hand_felling_is_limited_by_the_urwald() -> void:
	defs.world.goal_mult = 1.5
	sim = Simulation.new(defs, 7)
	var cap: float = sim.eco.concession(s).urwald_cap()
	s.felled = cap - 0.25
	var got: float = sim.eco.click_many(s, 10)
	assert_lte(got, 0.25 + 1e-9, "höchstens der Rest des Urwalds")
	assert_almost_eq(s.felled, cap, 1e-6)
	assert_eq(sim.eco.click_many(s, 10), 0.0, "nichts mehr zu fällen")
	assert_lt(s.felled, defs.target_trees)


func test_plant_slots_follow_the_cleared_area() -> void:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	assert_eq(sim.haul.plant_slots(s, f), -1, "ohne Angabe unbegrenzt")
	f.slots_per_world_tree = 0.5
	s.felled = 1000.0
	var c: float = sim.eco.concession(s).world_felled(s.felled)
	assert_eq(sim.haul.plant_slots(s, f), floori(0.5 * c))
	s.felled = 2000.0
	assert_gt(sim.haul.plant_slots(s, f), floori(0.5 * c), "wächst mit der Kahlfläche")


func test_goal_cap_depends_on_endless() -> void:
	assert_eq(sim.goal_cap(s), defs.target_trees)
	s.progress.endless = true
	assert_true(is_inf(sim.goal_cap(s)))


func test_urwald_exhausted_ends_the_finale_and_frees_offline() -> void:
	var fd: Defs = Fixture.finale_defs()
	fd.world.goal_mult = 1.5
	var fs: Simulation = Simulation.new(fd, 7)
	var st: GameState = GameState.new_game(fd)
	st.bought["p4"] = 1
	assert_false(fs.urwald_exhausted(st))
	assert_true(fs.is_finale_active(st), "Nanobots und Urwald da: Finale läuft")
	st.felled = fs.eco.concession(st).urwald_cap()
	assert_true(fs.urwald_exhausted(st))
	assert_false(fs.is_finale_active(st), "ohne Urwald kein Finale mehr")
	# Offline läuft im Plantagen-Endspurt wieder (sonst bliebe das Spiel stehen).
	st.progress.plantation.staff = {"harvest": 5}
	st.last_saved_unix = 1_795_000_000.0
	var r: Simulation.OfflineResult = fs.apply_offline(st, 1_795_000_000.0 + 600.0)
	assert_false(r.paused_live_only, "nicht pausiert")
	# Mit Urwald dagegen pausiert die Live-only-Stufe die Zeit.
	var st2: GameState = GameState.new_game(fd)
	st2.bought["p4"] = 1
	st2.last_saved_unix = 1_795_000_000.0
	assert_true(fs.apply_offline(st2, 1_795_000_000.0 + 600.0).paused_live_only)
	# Ohne Mehrziel ist der Urwald nie vor dem Ziel erschöpft.
	var f1: Defs = Fixture.finale_defs()
	var s1: Simulation = Simulation.new(f1, 7)
	var st1: GameState = GameState.new_game(f1)
	st1.felled = f1.target_trees - 1.0
	assert_false(s1.urwald_exhausted(st1))

extends GutTest
## Offline-Fortschritt (Plan 3.3): dt = clamp(jetzt − last_saved, 0, 2 h), Effizienz 50 %,
## analytisch (inkl. P8->P7-Kette), nie Käufe, Kettenzug-Phase pausiert.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9
const T0: float = 1_795_000_000.0

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	defs = Fixture.minimal_defs()
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.last_saved_unix = T0


func test_offline_hand_calc() -> void:
	s.bought["p1"] = 2  # 1 Baum/s
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 1000.0)
	assert_almost_eq(r.seconds_away, 1000.0, EPS)
	assert_almost_eq(r.seconds_counted, 1000.0, EPS)
	assert_almost_eq(r.effective_seconds, 500.0, EPS, "50 % Effizienz")
	assert_almost_eq(r.felled, 500.0, 1e-9)
	assert_almost_eq(r.earned, 500.0, 1e-9)
	assert_almost_eq(s.felled, 500.0, 1e-9)
	assert_almost_eq(s.capital, 505.0, 1e-9)
	assert_eq(s.last_saved_unix, T0 + 1000.0, "last_saved wird nachgezogen")
	assert_eq(s.play_time_s, 0.0, "Offline-Zeit ist keine Spielzeit")


func test_negative_time_gives_nothing() -> void:
	s.bought["p1"] = 2
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 - 3600.0)
	assert_almost_eq(r.seconds_away, -3600.0, EPS)
	assert_eq(r.seconds_counted, 0.0)
	assert_eq(r.felled, 0.0)
	assert_eq(s.felled, 0.0)
	assert_eq(s.capital, 5.0)
	assert_eq(s.last_saved_unix, T0 - 3600.0)


func test_invalid_now_gives_nothing() -> void:
	s.bought["p1"] = 2
	for now: float in [NAN, INF, -INF]:
		var r: Simulation.OfflineResult = sim.apply_offline(s, now)
		assert_eq(r.felled, 0.0)
	assert_eq(s.felled, 0.0)
	assert_eq(s.last_saved_unix, T0, "unverändert bei ungültiger Zeit")


func test_more_than_two_hours_is_capped() -> void:
	s.bought["p1"] = 2
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 36000.0)
	assert_eq(r.seconds_counted, 7200.0)
	assert_eq(r.effective_seconds, 3600.0)
	assert_almost_eq(s.felled, 3600.0, 1e-9)


func test_apply_twice_does_not_double_count() -> void:
	s.bought["p1"] = 2
	sim.apply_offline(s, T0 + 100.0)
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 100.0)
	assert_eq(r.felled, 0.0)
	assert_almost_eq(s.felled, 50.0, 1e-9)


func test_offline_never_buys() -> void:
	s.capital = 1e9
	s.bought = {"p1": 30, "p2": 5, "p3": 2}
	var before: Dictionary = s.to_dict()
	sim.apply_offline(s, T0 + 7200.0)
	var after: Dictionary = s.to_dict()
	for key: String in ["upgrades", "progress", "tool_level", "refinement_level"]:
		var a: String = JSON.stringify((after["company"] as Dictionary)[key])
		var b: String = JSON.stringify((before["company"] as Dictionary)[key])
		assert_eq(a, b, "unverändert: " + key)
	var run_a: Dictionary = (after["worlds"] as Dictionary)["amazon"]
	var run_b: Dictionary = (before["worlds"] as Dictionary)["amazon"]
	assert_eq(
		JSON.stringify(run_a["bought"]), JSON.stringify(run_b["bought"]), "unverändert: bought"
	)
	assert_gt(s.capital, 1e9, "nur Einnahmen")


func test_live_only_producer_pauses_everything() -> void:
	defs = Fixture.replicating_defs()
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.last_saved_unix = T0
	s.bought = {"p1": 10, "p4": 1}
	s.produced["p4"] = 5.0
	var felled_before: float = s.felled
	var capital_before: float = s.capital
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 3600.0)
	assert_true(r.paused_live_only, "Kettenzug-Phase pausiert")
	assert_eq(r.felled, 0.0)
	assert_eq(r.earned, 0.0)
	assert_eq(s.felled, felled_before)
	assert_eq(s.capital, capital_before)
	assert_eq(s.get_produced("p4"), 5.0, "keine Replikation offline")


func test_live_only_pause_still_expires_inspector_bonus() -> void:
	# P10 aktiv: Produktion pausiert, aber Bonus und Prüfer laufen in Echtzeit ab.
	defs = Fixture.replicating_defs()
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.last_saved_unix = T0
	s.bought = {"p1": 10, "p4": 1}
	s.inspector_bonus_s = 30.0
	s.inspector_visible_s = 5.0
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 3600.0)
	assert_true(r.paused_live_only)
	assert_eq(s.inspector_bonus_s, 0.0, "Bonus überlebt die Abwesenheit nicht")
	assert_eq(s.inspector_visible_s, 0.0)
	s.inspector_bonus_s = 30.0
	r = sim.apply_offline(s, T0 + 3610.0)
	assert_almost_eq(s.inspector_bonus_s, 20.0, EPS, "kurze Pause: Rest bleibt")


func test_unlocked_but_unbought_live_only_does_not_pause() -> void:
	defs = Fixture.replicating_defs()
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.last_saved_unix = T0
	s.bought = {"p1": 2, "p3": 1}
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 100.0)
	assert_false(r.paused_live_only)
	assert_gt(r.felled, 0.0)


func test_analytic_matches_fine_numeric_integration() -> void:
	# Kette p3 -> p2 plus konstanter p1; Ereignisse bleiben aus (p2 nicht gekauft).
	s.bought = {"p1": 12, "p3": 2}
	s.refinement_level = 1
	var numeric: GameState = s.copy()
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 1000.0)
	assert_false(r.stopped_before_end, "Fixture-Wald reicht")
	# Explizites Euler-Verfahren mit halber Leistung über die vollen 1000 s, dt = 0,01 s.
	var eco: Economy = Economy.new(defs)
	var mods: Economy.Modifiers = eco.modifiers(numeric)
	var e: float = defs.offline.efficiency
	var dt: float = 0.01
	var felled: float = 0.0
	var earned: float = 0.0
	var spawn: float = eco.spawn_rate(numeric, "p3", mods)
	for i: int in roundi(1000.0 / dt):
		felled += e * eco.trees_per_second(numeric, mods) * dt
		earned += e * eco.income_per_second(numeric, mods) * dt
		numeric.produced["p2"] = numeric.get_produced("p2") + e * spawn * dt
	assert_lt(absf(r.felled - felled) / felled, 1e-4, "gefällt analytisch ≈ numerisch")
	assert_lt(absf(r.earned - earned) / earned, 1e-4, "Einkommen analytisch ≈ numerisch")
	assert_almost_eq(r.produced["p2"], numeric.get_produced("p2"), 1e-6, "erzeugte p2")


func test_offline_equals_live_ticks_at_half_time() -> void:
	# 50 % Effizienz == volle Leistung über die halbe Zeit (auch für die P8->P7-Kette).
	s.bought = {"p3": 3}
	var live: GameState = s.copy()
	sim.apply_offline(s, T0 + 1000.0)
	var live_sim: Simulation = Simulation.new(defs, 7)
	for i: int in 5000:
		live_sim.tick(live, 0.1)
	assert_lt(absf(s.felled - live.felled) / live.felled, 1e-9)
	assert_lt(absf(s.capital - live.capital) / live.capital, 1e-9)
	assert_almost_eq(s.get_produced("p2"), live.get_produced("p2"), 1e-6)


func test_offline_stops_before_last_tree() -> void:
	s.bought["p1"] = 2
	s.felled = defs.target_trees - 10.0
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 7200.0)
	assert_true(r.stopped_before_end)
	assert_eq(s.felled, defs.target_trees - Simulation.OFFLINE_MIN_REMAINING)
	assert_false(sim.is_finished(s), "der letzte Baum fällt live")
	assert_almost_eq(r.felled, 9.0, 1e-6)


func test_finished_game_gets_nothing() -> void:
	s.bought["p1"] = 2
	s.felled = defs.target_trees
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 7200.0)
	assert_eq(r.felled, 0.0)
	assert_eq(s.felled, defs.target_trees)


func test_active_resistance_stays_offline() -> void:
	s.bought["p1"] = 2
	s.resistance_kind = "court"
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 1000.0)
	assert_almost_eq(r.felled, 250.0, 1e-9, "-50 % bleibt, bis bezahlt wird")
	assert_eq(s.resistance_kind, "court")


func test_inspector_bonus_does_not_apply_offline() -> void:
	s.bought["p1"] = 2
	s.inspector_bonus_s = 20.0
	s.inspector_visible_s = 8.0
	var next_before: float = s.inspector_next_s
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 10.0)
	assert_almost_eq(r.felled, 5.0, 1e-9, "ohne Bonus x3")
	assert_almost_eq(s.inspector_bonus_s, 10.0, EPS, "Bonus läuft in Echtzeit ab")
	assert_eq(s.inspector_visible_s, 0.0, "Umweltprüfer ist weg")
	assert_eq(s.inspector_next_s, next_before, "Ereignis-Timer stehen offline")


func test_integrate_offline_reports_counted_time() -> void:
	s.bought["p1"] = 2
	var r: Simulation.OfflineResult = sim.integrate_offline(s, 99999.0)
	assert_eq(r.seconds_counted, 7200.0)
	r = sim.integrate_offline(s, -5.0)
	assert_eq(r.seconds_counted, 0.0)
	r = sim.integrate_offline(s, NAN)
	assert_eq(r.seconds_counted, 0.0)
	assert_eq(r.felled, 0.0)


func test_live_only_active() -> void:
	defs = Fixture.replicating_defs()
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	assert_false(sim.live_only_active(s))
	s.produced["p4"] = 0.5
	assert_true(sim.live_only_active(s), "auch erzeugte Einheiten zählen")
	s.produced.clear()
	s.bought["p4"] = 1
	assert_true(sim.live_only_active(s))

extends GutTest
## simulation.gd live: tick (dt-unabhängig), P8->P7-Kette, Nanobot-Replikation mit Kappung,
## Ereignis-Grundlogik und Spielende exakt bei 0 (Fixture-Daten, Hand-Rechnungen).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	_use_defs(Fixture.minimal_defs())


func _use_defs(d: Defs) -> void:
	defs = d
	assert_eq(defs.errors, PackedStringArray(), "Defs gültig")
	sim = Simulation.new(defs, 42)
	s = GameState.new_game(defs)


static func _rel(a: float, b: float) -> float:
	return absf(a - b) / maxf(absf(b), 1e-300)


# --- Grundlagen ---------------------------------------------------------------------------


func test_tick_hand_calc_constant_rate() -> void:
	s.bought["p1"] = 2  # 2 * 0.5 = 1 Baum/s, Preis 1 $
	var felled: float = sim.tick(s, 10.0)
	assert_almost_eq(felled, 10.0, EPS)
	assert_almost_eq(s.felled, 10.0, EPS)
	assert_almost_eq(s.capital, 15.0, EPS, "Startkapital 5 + 10")
	assert_almost_eq(s.total_earned, 10.0, EPS)
	assert_almost_eq(s.play_time_s, 10.0, EPS)


func test_tick_ignores_invalid_dt() -> void:
	s.bought["p1"] = 2
	assert_eq(sim.tick(s, 0.0), 0.0)
	assert_eq(sim.tick(s, -5.0), 0.0)
	assert_eq(sim.tick(s, NAN), 0.0)
	assert_eq(sim.tick(s, INF), 0.0)
	assert_eq(s.felled, 0.0)
	assert_eq(s.play_time_s, 0.0)


func test_tick_never_buys() -> void:
	s.capital = 1e12
	s.bought["p1"] = 3
	sim.tick(s, 500.0)
	assert_eq(s.bought.size(), 1)
	assert_eq(s.get_bought("p1"), 3)
	assert_eq(s.upgrades.size(), 0)
	assert_eq(s.tool_level, 0)
	assert_eq(s.refinement_level, 0)


func test_tick_dt_independent_with_events() -> void:
	# p1 schaltet den Umweltprüfer frei, p2 den Widerstand (ab 300 s), p3 erzeugt p2.
	s.bought = {"p1": 3, "p2": 2, "p3": 1}
	var fine: GameState = s.copy()
	var sim_fine: Simulation = Simulation.new(defs, 42)
	sim.tick(s, 2000.0)
	for i: int in 20000:
		sim_fine.tick(fine, Simulation.TICK_DT)
	assert_lt(_rel(fine.felled, s.felled), 1e-9, "gefällt gleich")
	assert_lt(_rel(fine.capital, s.capital), 1e-9, "Kapital gleich")
	assert_lt(_rel(fine.get_produced("p2"), s.get_produced("p2")), 1e-9, "erzeugte p2 gleich")
	assert_almost_eq(fine.play_time_s, s.play_time_s, 1e-6)
	assert_eq(fine.resistance_kind, s.resistance_kind, "Widerstand gleich")
	assert_eq(s.resistance_kind, "court", "Widerstand nach 300 s aktiv")
	assert_almost_eq(fine.inspector_next_s, s.inspector_next_s, 1e-6)
	assert_almost_eq(fine.inspector_visible_s, s.inspector_visible_s, 1e-6)


func test_same_seed_is_deterministic() -> void:
	s.bought = {"p1": 1, "p2": 1}
	var other: GameState = s.copy()
	var sim2: Simulation = Simulation.new(defs, 42)
	for i: int in 50:
		sim.tick(s, 97.0)
		sim2.tick(other, 97.0)
	assert_eq(other.to_dict(), s.to_dict())


# --- P8 -> P7 (Fixture: p3 erzeugt p2) ----------------------------------------------------


func test_spawn_chain_hand_calc() -> void:
	s.capital = 0.0
	s.bought["p3"] = 1
	# p3: 10 Bäume/s; erzeugt 0,25 p2/s; p2: 4 Bäume/s je Einheit, Preisfaktor 0,5.
	# 10 s: p3 = 100 Bäume; p2 = 4 * 0,25 * 10² / 2 = 50 Bäume.
	sim.tick(s, 10.0)
	assert_almost_eq(s.get_produced("p2"), 2.5, EPS)
	assert_almost_eq(s.felled, 150.0, 1e-9)
	assert_almost_eq(s.capital, 100.0 + 50.0 * 0.5, 1e-9)


func test_produced_units_do_not_count_for_cost_or_milestones() -> void:
	var eco: Economy = sim.eco
	s.produced["p2"] = 30.0
	assert_eq(s.get_bought("p2"), 0)
	assert_almost_eq(eco.producer_cost(s, "p2"), 100.0, EPS, "Kosten nur nach gekauften")
	assert_almost_eq(eco.producer_unit_rate(s, "p2"), 4.0, EPS, "kein Meilenstein durch erzeugte")
	assert_almost_eq(eco.producer_rate(s, "p2"), 120.0, EPS, "erzeugte produzieren mit")
	assert_false(eco.is_producer_unlocked(s, "p3"), "erzeugte schalten nichts frei")


func test_spawn_mult_upgrade_doubles_spawning() -> void:
	s.bought["p3"] = 2
	s.upgrades["p3_spawn"] = true
	sim.tick(s, 4.0)
	assert_almost_eq(s.get_produced("p2"), 2.0 * 0.25 * 2.0 * 4.0, EPS)


# --- Nanobots (Selbstreplikation mit Kappung) ---------------------------------------------


func test_replication_hand_calc() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 1
	sim.tick(s, 30.0)
	# n(t) = 2^(t/10): nach 30 s 8 Einheiten; Bäume = 10/ln2 * (8 - 1).
	assert_almost_eq(s.get_produced("p4"), 7.0, 1e-9)
	assert_almost_eq(s.felled, 70.0 / log(2.0), 1e-9)


func test_replication_is_capped() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 1
	sim.tick(s, 100.0)
	# Kappung 64 bei t = 60 s; danach linear mit 64 Einheiten.
	assert_almost_eq(sim.eco.units(s, "p4"), 64.0, 1e-9)
	assert_almost_eq(s.get_produced("p4"), 63.0, 1e-9)
	assert_almost_eq(s.felled, 10.0 / log(2.0) * 63.0 + 64.0 * 40.0, 1e-6)
	sim.tick(s, 1000.0)
	assert_almost_eq(sim.eco.units(s, "p4"), 64.0, 1e-9, "bleibt gekappt")


func test_replication_dt_independent() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 1
	var fine: GameState = s.copy()
	sim.tick(s, 90.0)
	for i: int in 900:
		sim.tick(fine, 0.1)
	assert_lt(_rel(fine.felled, s.felled), 1e-9)
	assert_lt(_rel(fine.get_produced("p4"), s.get_produced("p4")), 1e-9)


func test_replication_exponential_not_linear() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 1
	sim.tick(s, 10.0)
	var first: float = s.felled
	sim.tick(s, 10.0)
	assert_almost_eq((s.felled - first) / first, 2.0, 1e-9, "Verdopplung je 10 s")


func test_bought_units_above_cap_are_kept() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 100
	sim.tick(s, 50.0)
	assert_almost_eq(sim.eco.units(s, "p4"), 100.0, EPS)
	assert_eq(s.get_produced("p4"), 0.0)


# --- Ereignisse ---------------------------------------------------------------------------


func test_inspector_locked_without_requirement() -> void:
	sim.tick(s, 1000.0)
	assert_eq(s.inspector_visible_s, 0.0)
	assert_eq(s.inspector_next_s, 60.0, "Timer läuft erst mit p1")


func test_inspector_appears_and_bonus_is_time_limited() -> void:
	s.bought["p1"] = 1  # 0,5 Bäume/s
	sim.tick(s, 60.0)
	assert_true(sim.is_inspector_visible(s), "nach interval_min_s sichtbar")
	assert_almost_eq(s.inspector_visible_s, 10.0, EPS)
	assert_between(s.inspector_next_s, 60.0, 120.0, "nächster Abstand gewürfelt")
	assert_true(sim.click_inspector(s))
	assert_false(sim.is_inspector_visible(s))
	assert_almost_eq(s.inspector_bonus_s, 20.0, EPS)
	var before: float = s.felled
	sim.tick(s, 30.0)
	# 20 s mit Bonus x3 (1,5/s) + 10 s ohne (0,5/s) = 35 Bäume.
	assert_almost_eq(s.felled - before, 35.0, 1e-9)
	assert_eq(s.inspector_bonus_s, 0.0, "Bonus abgelaufen")


func test_inspector_disappears_when_ignored() -> void:
	s.bought["p1"] = 1
	sim.tick(s, 60.0)
	sim.tick(s, 10.0)
	assert_false(sim.is_inspector_visible(s))
	assert_false(sim.click_inspector(s), "zu spät")
	assert_eq(s.inspector_bonus_s, 0.0)


func test_click_inspector_needs_visible_inspector() -> void:
	assert_false(sim.click_inspector(s))
	assert_eq(s.inspector_bonus_s, 0.0)


func test_inspector_bonus_does_not_stack() -> void:
	s.inspector_visible_s = 5.0
	s.inspector_bonus_s = 15.0
	assert_true(sim.click_inspector(s))
	assert_almost_eq(s.inspector_bonus_s, 20.0, EPS, "Restzeit neu gesetzt, nicht addiert")


func test_resistance_halves_until_paid() -> void:
	s.bought["p2"] = 1  # 4 Bäume/s, Preisfaktor 0,5
	sim.tick(s, 300.0)
	assert_eq(s.resistance_kind, "court")
	var frozen_timer: float = s.resistance_next_s
	assert_between(frozen_timer, 600.0, 900.0)
	var before: float = s.felled
	sim.tick(s, 10.0)
	assert_almost_eq(s.felled - before, 20.0, 1e-9, "-50 %")
	sim.tick(s, 10000.0)
	assert_eq(s.resistance_kind, "court", "bleibt bis zur Zahlung")
	assert_eq(s.resistance_next_s, frozen_timer, "Timer steht, solange Widerstand aktiv")
	# Kosten: max(100, Einkommen ohne Ereignis 4 * 0,5 $ = 2 $/s * 60 s = 120) = 120.
	assert_almost_eq(sim.eco.resistance_cost(s, "court"), 120.0, 1e-9)
	s.capital = 120.0
	assert_true(sim.eco.pay_resistance(s))
	assert_eq(s.resistance_kind, "")
	assert_almost_eq(s.capital, 0.0, 1e-9)
	before = s.felled
	sim.tick(s, 10.0)
	assert_almost_eq(s.felled - before, 40.0, 1e-9, "volle Produktion")
	assert_almost_eq(s.resistance_next_s, frozen_timer - 10.0, 1e-9, "Timer läuft wieder")


func test_time_to_next_event() -> void:
	assert_eq(sim.time_to_next_event(s), INF, "nichts freigeschaltet")
	s.bought["p1"] = 1
	assert_almost_eq(sim.time_to_next_event(s), 60.0, EPS)
	s.inspector_bonus_s = 5.0
	assert_almost_eq(sim.time_to_next_event(s), 5.0, EPS)


# --- Spielende ----------------------------------------------------------------------------


func test_game_ends_exactly_at_zero() -> void:
	s.bought["p1"] = 2  # 1 Baum/s
	s.felled = defs.target_trees - 50.0
	var felled: float = sim.tick(s, 100.0)
	assert_eq(s.felled, defs.target_trees, "exakt das Ziel, kein Überschießen")
	assert_almost_eq(felled, 50.0, 1e-6)
	assert_true(sim.is_finished(s))
	assert_eq(sim.eco.remaining_trees(s), 0.0)
	assert_eq(sim.eco.forest_remaining_fraction(s), 0.0)
	assert_eq(sim.eco.progress(s), 1.0)
	assert_almost_eq(s.play_time_s, 50.0, 1e-6, "Spielzeit nur bis zum letzten Baum")
	assert_almost_eq(s.capital, 5.0 + 50.0, 1e-6, "Geld nur für echte Bäume")
	var t: float = s.play_time_s
	assert_eq(sim.tick(s, 10.0), 0.0, "danach passiert nichts mehr")
	assert_eq(s.play_time_s, t)


func test_game_ends_exactly_with_huge_dt_and_chain() -> void:
	s.bought = {"p1": 7, "p3": 3}
	sim.tick(s, 1.0e9)
	assert_eq(s.felled, defs.target_trees)
	assert_eq(sim.eco.remaining_trees(s), 0.0)


func test_game_ends_exactly_with_replication() -> void:
	_use_defs(Fixture.replicating_defs())
	s.bought["p4"] = 1
	s.felled = defs.target_trees - 12345.678
	sim.tick(s, 3600.0)
	assert_eq(s.felled, defs.target_trees)
	assert_lt(s.play_time_s, 3600.0)
	# Zeitpunkt prüfen: gefällte Bäume bis zum Ende = Rest.
	var f: Simulation.Flow = Simulation.Flow.new()
	f.rep_index.append(3)
	f.rep_n0.append(1.0)
	f.rep_cap.append(64.0)
	f.rep_doubling_s.append(10.0)
	f.rep_unit_rate.append(1.0)
	f.rep_unit_income.append(1.0)
	assert_almost_eq(f.trees_at(s.play_time_s), 12345.678, 1e-6)


func test_click_ends_game_exactly() -> void:
	s.felled = defs.target_trees - 0.3
	s.tool_level = 2  # 4 Bäume pro Klick
	assert_almost_eq(sim.eco.click(s), 0.3, 1e-6)
	assert_eq(s.felled, defs.target_trees)
	assert_true(sim.is_finished(s))


func test_real_target_ends_exactly() -> void:
	# Mit den echten Spieldaten (Ziel 3,9e11) darf kein Rundungsrest bleiben.
	var real: Defs = Defs.load_file()
	# Urwald = Ziel: die Crews fällen den Rest (Kreislauf: test_plantation_goal.gd).
	real.world.goal_mult = 1.0
	_use_defs(real)
	s.bought = {"p1": 50, "p9": 40, "p8": 30}
	s.felled = defs.target_trees * 0.999999
	sim.tick(s, 1.0e7)
	assert_eq(s.felled, defs.target_trees)
	assert_eq(sim.eco.forest_remaining_fraction(s), 0.0)


# --- Flow ---------------------------------------------------------------------------------


func test_flow_at_zero_and_matches_economy() -> void:
	s.bought = {"p1": 4, "p2": 2}
	s.refinement_level = 1
	var f: Simulation.Flow = sim.flow(s)
	assert_eq(f.trees_at(0.0), 0.0)
	assert_eq(f.income_at(0.0), 0.0)
	assert_almost_eq(f.trees_at(1.0), sim.eco.trees_per_second(s), 1e-9)
	assert_almost_eq(f.income_at(1.0), sim.eco.income_per_second(s), 1e-9)


func test_rep_integral_edge_cases() -> void:
	assert_eq(Simulation.Flow.rep_integral(0.0, 10.0, 5.0, 100.0), 0.0, "keine Einheiten")
	assert_almost_eq(Simulation.Flow.rep_integral(10.0, 10.0, 5.0, 3.0), 30.0, EPS, "gekappt")
	assert_almost_eq(Simulation.Flow.rep_units(1.0, 1e12, 30.0, 300.0), 1024.0, 1e-9)
	assert_almost_eq(Simulation.Flow.rep_units(1.0, 100.0, 30.0, 3000.0), 100.0, EPS)

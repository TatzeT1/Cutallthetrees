extends GutTest
## Aktives Kettenzug-Finale (M4 Teil C, Plan 2.6): Wärmelast, Bänder, exponentielles Abkühlen,
## Kettenriss, geschlossene Form in der Simulation (dt-unabhängig), Offline, GameSession
## und Validator. Fixture: p4 verdoppelt sich alle 10 s (1 Baum/s je Einheit), +0,1 Wärmelast
## je Klick, Halbwertszeit 10 s, Band ab 0,5 mit ×2, Kettenriss 20 s.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	_use(Fixture.finale_defs())


func _use(d: Defs) -> void:
	defs = d
	assert_eq(defs.errors, PackedStringArray(), "Defs gültig")
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)


static func _rel(a: float, b: float) -> float:
	return absf(a - b) / maxf(absf(b), 1e-300)


func _assert_error(d: Defs, fragment: String) -> void:
	assert_false(d.is_valid(), "Fehler erwartet: %s" % fragment)
	var found: bool = false
	for e: String in d.errors:
		found = found or e.contains(fragment)
	assert_true(found, "Meldung '%s' nicht in %s" % [fragment, str(d.errors)])


# --- Regeln -------------------------------------------------------------------------------


func test_defs_parse_finale() -> void:
	assert_true(defs.finale.enabled)
	assert_almost_eq(defs.finale.heat_per_click, 0.1, EPS)
	assert_eq(defs.finale.bands.size(), 2)
	assert_eq(defs.finale.bands[1].speed, 2.0)
	assert_true("FINALE_BAND_OVERCLOCKED" in defs.referenced_keys())
	assert_true("TICKER_FINALE_SHUTDOWN" in defs.referenced_keys())
	assert_false(Fixture.minimal_defs().finale.enabled, "ohne Abschnitt kein Finale")


func test_band_and_speed() -> void:
	assert_eq(ChainPull.band_index(defs, 0.0), 0)
	assert_eq(ChainPull.band_index(defs, 0.49), 0)
	assert_eq(ChainPull.band_index(defs, 0.5), 1)
	s.pull_tension = 0.7
	assert_eq(ChainPull.speed(defs, s), 2.0)
	s.pull_snap_s = 5.0
	assert_eq(ChainPull.speed(defs, s), 1.0, "Kettenriss: Normalbetrieb")
	assert_eq(ChainPull.speed(Fixture.minimal_defs(), s), 1.0, "ohne Finale-Daten")


func test_time_to_band_drop_hand_calc() -> void:
	# Halbwertszeit 10 s: von 0,8 auf 0,5 dauert es 10 · log2(1,6) s.
	assert_almost_eq(ChainPull.time_to_band_drop(defs, 0.8), 10.0 * log(1.6) / log(2.0), 1e-9)
	assert_eq(ChainPull.time_to_band_drop(defs, 0.3), INF, "unterstes Band")
	assert_eq(ChainPull.time_to_band_drop(defs, 0.0), INF)


func test_cool_snaps_below_band_edge() -> void:
	s.pull_tension = 0.8
	ChainPull.cool(defs, s, ChainPull.time_to_band_drop(defs, 0.8))
	assert_lt(s.pull_tension, 0.5, "landet sicher unter der Grenze")
	assert_almost_eq(s.pull_tension, 0.5, 1e-6)
	s.pull_tension = 0.3
	ChainPull.cool(defs, s, 10.0)
	assert_almost_eq(s.pull_tension, 0.15, 1e-9, "Halbwertszeit")
	s.pull_tension = 0.00005
	ChainPull.cool(defs, s, 0.1)
	assert_eq(s.pull_tension, 0.0, "kleine Reste werden 0")


func test_clicks_to_reach() -> void:
	assert_eq(ChainPull.clicks_to_reach(defs, 0.0, 0.95), 9)
	assert_eq(ChainPull.clicks_to_reach(defs, 0.5, 0.5), 0)
	assert_eq(ChainPull.clicks_to_reach(defs, 0.6, 0.3), 0)


# --- Übertakten und Kettenriss ----------------------------------------------------------


func test_overclock_only_during_finale() -> void:
	assert_false(sim.overclock(s, 3), "ohne Kettenrodung kein Finale")
	assert_eq(s.pull_tension, 0.0)
	s.bought["p4"] = 1
	assert_true(sim.is_finale_active(s))
	assert_false(sim.overclock(s, 3))
	assert_almost_eq(s.pull_tension, 0.3, EPS)
	assert_false(sim.overclock(s, 0), "0 Klicks")
	assert_almost_eq(s.pull_tension, 0.3, EPS)


func test_overheat_triggers_shutdown() -> void:
	s.bought["p4"] = 1
	sim.overclock(s, 6)
	assert_true(sim.overclock(s, 4), "1,0 erreicht")
	assert_eq(s.pull_tension, 0.0)
	assert_eq(s.pull_snap_s, 20.0)
	assert_eq(s.pull_snaps, 1)
	assert_false(sim.overclock(s, 3), "während der Kettenriss gesperrt")
	assert_eq(s.pull_tension, 0.0)
	sim.tick(s, 20.0)
	assert_eq(s.pull_snap_s, 0.0, "nach 20 s vorbei")
	sim.overclock(s, 2)
	assert_almost_eq(s.pull_tension, 0.2, EPS, "danach wieder möglich")


func test_no_overclock_after_the_end() -> void:
	s.bought["p4"] = 1
	s.felled = defs.target_trees
	assert_false(sim.is_finale_active(s))
	assert_false(sim.overclock(s, 5))


func test_mark_finale_once() -> void:
	s.play_time_s = 12.0
	assert_false(sim.mark_finale(s), "ohne Kettenrodung")
	s.bought["p4"] = 1
	assert_true(sim.mark_finale(s))
	assert_eq(s.finale_start_s, 12.0)
	s.play_time_s = 20.0
	assert_false(sim.mark_finale(s), "nur einmal")
	assert_eq(s.finale_start_s, 12.0)


# --- Simulation ---------------------------------------------------------------------------


func test_tick_hand_calc_with_heat() -> void:
	s.bought["p4"] = 1
	s.pull_tension = 0.8
	sim.tick(s, 20.0)
	# Bis t1 = 10·log2(1,6) läuft die Verdopplung mit 5 s, danach mit 10 s:
	# Einheiten = 2^(t1/5 + (20 − t1)/10) = 4 · 1,6 = 6,4.
	assert_almost_eq(sim.eco.units(s, "p4"), 6.4, 1e-9)
	# Bäume: 5/ln2 · (2,56 − 1) + 2,56 · 10/ln2 · (2,5 − 1) = 46,2 / ln2.
	assert_almost_eq(s.felled, 46.2 / log(2.0), 1e-9)
	assert_almost_eq(s.pull_tension, 0.2, 1e-6, "0,5 · 2^(−13,22/10)")


func test_tick_dt_independent_with_heat_and_shutdown() -> void:
	s.bought["p4"] = 1
	s.pull_tension = 0.95
	var fine: GameState = s.copy()
	var sim2: Simulation = Simulation.new(defs, 7)
	sim.tick(s, 15.0)
	sim.overclock(s, 9)
	sim.tick(s, 40.0)
	for i: int in 150:
		sim2.tick(fine, 0.1)
	sim2.overclock(fine, 9)
	for i: int in 400:
		sim2.tick(fine, 0.1)
	assert_lt(_rel(fine.felled, s.felled), 1e-8)
	assert_lt(_rel(fine.get_produced("p4"), s.get_produced("p4")), 1e-8)
	assert_almost_eq(fine.pull_tension, s.pull_tension, 1e-9)
	assert_almost_eq(fine.pull_snap_s, s.pull_snap_s, 1e-6)


func test_heat_speeds_up_replication() -> void:
	var cold: GameState = s.copy()
	s.bought["p4"] = 1
	cold.bought["p4"] = 1
	s.pull_tension = 0.9
	sim.tick(s, 5.0)
	sim.tick(cold, 5.0)
	assert_gt(sim.eco.units(s, "p4"), sim.eco.units(cold, "p4"), "übertaktet wächst schneller")


func test_shutdown_speed_zero_freezes_replication() -> void:
	_use(Fixture.finale_defs(0.0))
	s.bought["p4"] = 2
	s.pull_snap_s = 20.0
	assert_eq(sim.time_to_next_event(s), 20.0)
	sim.tick(s, 10.0)
	assert_almost_eq(sim.eco.units(s, "p4"), 2.0, EPS, "keine Replikation")
	assert_almost_eq(s.felled, 20.0, 1e-9, "die Einheiten fällen weiter")
	sim.tick(s, 20.0)
	assert_gt(sim.eco.units(s, "p4"), 2.0, "danach wieder Replikation")


func test_time_to_next_event_includes_band_drop() -> void:
	s.bought["p4"] = 1
	s.pull_tension = 0.8
	assert_almost_eq(sim.time_to_next_event(s), 10.0 * log(1.6) / log(2.0), 1e-9)


func test_offline_resets_heat_and_shutdown() -> void:
	s.bought["p4"] = 1
	s.pull_tension = 0.7
	s.pull_snap_s = 12.0
	var r: Simulation.OfflineResult = sim.integrate_offline(s, 600.0)
	assert_true(r.paused_live_only, "Finale pausiert offline")
	assert_eq(s.pull_tension, 0.0)
	assert_eq(s.pull_snap_s, 0.0)


func test_flow_divides_doubling_time() -> void:
	s.bought["p4"] = 1
	s.pull_tension = 0.6
	var f: Simulation.Flow = sim.flow(s)
	assert_eq(f.rep_doubling_s[0], 5.0)


func test_live_only_rate_follows_speed_without_replication() -> void:
	# Kettenrodung: Live-only ohne Replikation, die Zugstufe multipliziert die Rate.
	var d: Dictionary = Fixture.finale_dict()
	var producers: Array = d["producers"]
	(producers[producers.size() - 1] as Dictionary).erase("replication")
	_use(Defs.from_dict(d))
	s.bought["p4"] = 3
	var base: float = sim.flow(s).const_trees
	assert_gt(base, 0.0)
	s.pull_tension = 0.6
	assert_almost_eq(sim.flow(s).const_trees, base * 2.0, 1e-6, "Band ×2")
	s.pull_snap_s = 5.0
	assert_almost_eq(sim.flow(s).const_trees, base * defs.finale.shutdown_speed, 1e-6)


# --- GameSession ----------------------------------------------------------------------------


func test_session_finale_status_and_ticker() -> void:
	var session: GameSession = GameSession.new(defs, s, 3)
	var f: GameSession.FinaleStatus = session.finale()
	assert_false(f.active)
	s.bought["p4"] = 1
	session.advance(0.2)
	f = session.finale()
	assert_true(f.active)
	assert_eq(f.band_name_key, "FINALE_BAND_NORMAL")
	assert_eq(f.band_edges, PackedFloat64Array([0.0, 0.5]))
	assert_almost_eq(f.speed, 1.0, EPS)
	assert_gte(f.units, 1.0)
	assert_eq(session.ticker.next_key(10), "TICKER_FINALE_START", "Beginn im Ticker")
	session.overclock(6)
	f = session.finale()
	assert_eq(f.band, 1)
	assert_almost_eq(f.speed, 2.0, EPS)
	assert_true(session.overclock(4), "Kettenriss")
	assert_true(session.finale().is_shut_down())
	assert_eq(session.ticker.next_key(10), "TICKER_FINALE_SHUTDOWN")


func test_session_reports_finale_start_once() -> void:
	var session: GameSession = GameSession.new(defs, s, 3)
	s.bought["p4"] = 1
	var r: GameSession.AdvanceResult = session.advance(0.2)
	assert_true(r.has(GameEvent.FINALE_STARTED))
	r = session.advance(0.2)
	assert_false(r.has(GameEvent.FINALE_STARTED), "nur einmal")
	# Ein geladener Stand mit laufendem Finale meldet den Beginn nicht noch einmal.
	var again: GameSession = GameSession.new(defs, s.copy(), 3)
	assert_false(again.advance(0.2).has(GameEvent.FINALE_STARTED))


# --- Validator ------------------------------------------------------------------------------


func test_validator_finale_bands() -> void:
	var d: Dictionary = Fixture.finale_dict()
	var bands: Array = (d["finale"] as Dictionary)["bands"]
	(bands[0] as Dictionary)["min_heat"] = 0.1
	_assert_error(Defs.from_dict(d), "das erste Band muss bei 0 beginnen")
	d = Fixture.finale_dict()
	bands = (d["finale"] as Dictionary)["bands"]
	(bands[1] as Dictionary)["min_heat"] = 1.0
	_assert_error(Defs.from_dict(d), "muss < 1 sein")
	d = Fixture.finale_dict()
	bands = (d["finale"] as Dictionary)["bands"]
	(bands[1] as Dictionary)["speed"] = 0.5
	_assert_error(Defs.from_dict(d), "finale.bands[1].speed")
	_assert_error(Fixture.finale_defs(1.5), "finale.shutdown_speed")
	d = Fixture.finale_dict()
	(d["finale"] as Dictionary)["bands"] = []
	_assert_error(Defs.from_dict(d), "mindestens ein Band")
	d = Fixture.finale_dict()
	(d["finale"] as Dictionary)["heat_per_click"] = 0.0
	_assert_error(Defs.from_dict(d), "finale.heat_per_click")
	d = Fixture.finale_dict()
	(d["finale"] as Dictionary)["tempo"] = 2.0
	_assert_error(Defs.from_dict(d), "finale.tempo: unbekanntes Feld")


func test_balance_finale_is_sane() -> void:
	var real: Defs = Defs.load_file()
	assert_true(real.is_valid(), str(real.errors))
	var f: Defs.FinaleDef = real.finale
	assert_true(f.enabled, "balance.json hat ein Finale")
	assert_gte(f.bands.size(), 3, "mehrere Stufen")
	assert_eq(f.shutdown_speed, 1.0, "überhitzt nie langsamer als ohne Klicks (Finale <= 10 min)")
	# Gleichgewicht: c Klicks/s halten h = c · heat_per_click / k. Das oberste Band verlangt
	# eine spürbare, aber machbare Klickrate (2–4 Klicks/s).
	var top: float = f.bands[f.bands.size() - 1].min_heat
	var rate: float = top * f.cooling_per_s / f.heat_per_click
	assert_between(rate, 2.0, 4.0, "Klicks/s für das oberste Band: %.2f" % rate)

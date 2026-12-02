extends GutTest
## HaulSim: Holzlogistik und Plantage im Simulationskern (M5.8 B2, FORTSCHRITT 6.1-6.3, 7.3/7.4).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const T0: float = 1_795_000_000.0

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	defs = Fixture.minimal_defs()
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	h.enabled = true
	h.kinds = [_hk("carrier", 0.8), _hk("forwarder", 10.0)]
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	f.enabled = true
	f.rot_s = PackedFloat64Array([240.0, 540.0, 720.0])
	f.growth_s = PackedFloat64Array([240.0, 720.0, 1200.0])
	f.harvest_value = PackedFloat64Array([0.5, 1.0])
	f.kinds = [_fk("gardener", 0.2, 0.0), _fk("harvest", 0.0, 2.0)]
	sim = Simulation.new(defs, 7)
	s = GameState.new_game(defs)
	s.last_saved_unix = T0
	s.bought["p1"] = 5


static func _hk(id: String, rate: float) -> DefsProgress.HaulerKind:
	# Entfernungsunabhängig: schnelle Fahrt, Ladezeit 1/rate (Leistung = rate St/s je Einheit).
	var k: DefsProgress.HaulerKind = DefsProgress.HaulerKind.new()
	k.id = id
	k.load_st = 1.0
	k.speed_mps = 1.0e18
	k.handle_s = 1.0 / rate
	return k


static func _fk(id: String, pr: float, hr: float) -> DefsProgress.ForestryKind:
	var k: DefsProgress.ForestryKind = DefsProgress.ForestryKind.new()
	k.id = id
	k.plant_rate = pr
	k.harvest_rate = hr
	return k


func _mods(cap_mult: float = 1.0) -> Economy.Modifiers:
	var m: Economy.Modifiers = sim.eco.modifiers(s)
	m.haul.hauler_mult = cap_mult
	return m


## Live wie die Partie: tick, danach sim_tick weiter.
func _live(state: GameState, total: float, step: float) -> void:
	var left: float = total
	while left > 1e-9:
		var d: float = minf(step, left)
		sim.tick(state, d)
		state.sim_tick += roundi(d / Simulation.TICK_DT)
		left -= d


func test_capacity_and_routes() -> void:
	s.progress.piles.crews = {"carrier": 5}
	var m: Economy.Modifiers = _mods()
	assert_almost_eq(sim.haul.capacity(s, m), 4.0, 1e-12)
	assert_true(sim.haul.routes(s, m))
	assert_true(sim.haul.hauling())
	m.haul.hauler_mult = INF
	assert_true(is_inf(sim.haul.capacity(s, m)))
	assert_false(sim.haul.routes(s, m), "unendlich ohne Rückstand: alter Pfad")
	s.progress.piles.backlog_st = 3.0
	assert_true(sim.haul.routes(s, m), "mit Rückstand über den Rückstand")
	defs.progress.haulers.enabled = false
	assert_false(sim.haul.hauling())
	assert_false(sim.haul.routes(s, m))


func test_capacity_drops_as_front_moves_out() -> void:
	var k: DefsProgress.HaulerKind = DefsProgress.HaulerKind.new()
	k.id = "carrier"
	k.load_st = 1.0
	k.speed_mps = 1.3
	k.handle_s = 6.0
	defs.progress.haulers.kinds = [k]
	s.progress.piles.crews = {"carrier": 10}
	var m: Economy.Modifiers = _mods()
	var h: DefsProgress.HaulersDef = sim.haul.hauler_def(m)
	var near: float = sim.haul.capacity_at(s, m, 5.0, 0.0)
	var far: float = sim.haul.capacity_at(s, m, 5.0, 1.0e6)
	assert_gt(sim.haul.front_distance(s, 1.0e6, h), sim.haul.front_distance(s, 0.0, h))
	assert_lt(far, near, "Front weiter draußen: weniger Stämme/s")
	assert_eq(far, sim.haul.capacity_at(s, m, 5.0, 1.0e6), "deterministisch")
	# Hand-Polter in Händlernähe heben den Mittelwert gegenüber der weiten Front.
	var base: float = sim.haul.capacity_at(s, m, 5.0, 1.0e6)
	var t: Vector2 = defs.hand_logs.trader
	s.progress.piles.add_hand_log(1, roundi(t.x * 100.0), roundi(t.y * 100.0), "hand", 0, h)
	assert_gt(sim.haul.capacity_at(s, m, 5.0, 1.0e6), base)


func test_infinite_capacity_is_bit_identical() -> void:
	var legacy_defs: Defs = Fixture.minimal_defs()
	var legacy: Simulation = Simulation.new(legacy_defs, 7)
	var a: GameState = GameState.new_game(legacy_defs)
	a.bought["p1"] = 5
	var b: GameState = s
	b.progress.piles.crews = {"forwarder": 1}
	var m: Economy.Modifiers = _mods(INF)
	for i: int in 12:
		var dt: float = 3.7 + float(i)
		legacy.tick(a, dt)
		sim.tick(b, dt, m)
		b.sim_tick += roundi(dt / Simulation.TICK_DT)
	assert_gt(a.capital, 100.0)
	assert_eq(b.capital, a.capital, "Kapital bitgleich")
	assert_eq(b.total_earned, a.total_earned, "Verdienst bitgleich")
	assert_eq(b.felled, a.felled)
	assert_eq(b.progress.piles.backlog_st, 0.0)


func test_disabled_haulers_pay_directly() -> void:
	defs.progress.haulers.enabled = false
	var legacy_defs: Defs = Fixture.minimal_defs()
	var legacy: Simulation = Simulation.new(legacy_defs, 7)
	var a: GameState = GameState.new_game(legacy_defs)
	a.bought["p1"] = 5
	legacy.tick(a, 50.0)
	sim.tick(s, 50.0)
	assert_eq(s.capital, a.capital)
	assert_eq(s.progress.front_log.size(), 1, "Zeitleiste läuft trotz Forst-Daten")


func test_finite_capacity_delays_payment() -> void:
	var legacy_defs: Defs = Fixture.minimal_defs()
	var legacy: Simulation = Simulation.new(legacy_defs, 7)
	var a: GameState = GameState.new_game(legacy_defs)
	a.bought["p1"] = 5
	legacy.tick(a, 100.0)
	s.progress.piles.crews = {"carrier": 1}
	sim.tick(s, 100.0)
	assert_eq(s.felled, a.felled, "Fällung unabhängig von der Logistik")
	assert_lt(s.capital, a.capital, "weniger Geld, solange Holz im Rückstand liegt")
	assert_gt(s.progress.piles.backlog_st, 0.0)
	assert_gt(s.progress.piles.delivered_st, 0.0)


func test_rush_after_limit_and_boundary() -> void:
	# Ohne Abholer: Nach 600 s setzt die Notabholung ein; der Rückstand bleibt an der Grenze.
	sim.tick(s, 590.0)
	var piles: LogPiles = s.progress.piles
	assert_eq(piles.subcontracted_value, 0.0, "vor der Grenze keine Notabholung")
	var cap_before: float = s.capital
	sim.tick(s, 60.0)
	assert_gt(piles.subcontracted_value, 0.0, "danach holt der Subunternehmer")
	assert_gt(s.capital, cap_before)
	var backlog_1: float = piles.backlog_st
	sim.tick(s, 100.0)
	assert_almost_eq(piles.backlog_st / backlog_1, 1.0, 0.05, "Rückstand bleibt an der Grenze")


func test_rush_after_add_delays() -> void:
	var m: Economy.Modifiers = _mods()
	m.haul.rush_after_add = 600.0
	assert_eq(sim.haul.hauler_def(m).rush_after_s, 1200.0)
	sim.tick(s, 700.0, m)
	assert_eq(s.progress.piles.subcontracted_value, 0.0, "Holzplatz-Ordnung: später")
	m.haul.rush_after_add = 0.0
	assert_eq(sim.haul.hauler_def(m), defs.progress.haulers)


func test_boundary_backlog_empties() -> void:
	s.progress.piles.crews = {"forwarder": 1}
	s.progress.piles.backlog_st = 20.0
	s.progress.piles.backlog_value = 20.0
	var m: Economy.Modifiers = _mods()
	var fl: Simulation.Flow = sim.flow(s, m)
	var t: float = sim.haul.boundary(s, m, fl.trees_at, fl.rate_at_start(), 1000.0)
	assert_gt(t, 0.0)
	assert_lt(t, 1000.0, "Rückstand wird leer")
	sim.tick(s, 500.0, m)
	assert_eq(s.progress.piles.backlog_st, 0.0)
	assert_gt(s.progress.piles.delivered_st, 20.0)
	assert_true(is_inf(sim.haul.boundary(s, _mods(INF), fl.trees_at, 1.0, 100.0)))


func test_settle_books_value_at_price() -> void:
	s.progress.piles.crews = {"forwarder": 1}
	var m: Economy.Modifiers = _mods()
	var price: float = sim.eco.price_per_tree(s, m)
	var f0: float = s.felled
	s.felled = 10.0
	var money: float = sim.haul.settle(s, m, 50.0 * price, 10.0, 1.0, f0, price)
	assert_gt(money, 0.0)
	assert_lte(money, 50.0 * price + 1e-9, "höchstens der Wert des Abschnitts")


func test_live_chunking_matches_fine_steps() -> void:
	s.progress.piles.crews = {"carrier": 6}
	var fine: GameState = s.copy()
	_live(s, 600.0, 600.0)
	_live(fine, 600.0, Simulation.TICK_DT)
	assert_almost_eq(fine.felled / s.felled, 1.0, 1e-9)
	assert_almost_eq(fine.capital / s.capital, 1.0, 1e-6, "Kapital gleich")
	assert_almost_eq(
		fine.progress.piles.delivered_st / s.progress.piles.delivered_st, 1.0, 1e-6, "geliefert"
	)
	assert_almost_eq(
		fine.progress.piles.backlog_st / s.progress.piles.backlog_st, 1.0, 1e-6, "Rückstand"
	)


func test_same_run_is_deterministic() -> void:
	s.progress.piles.crews = {"carrier": 6}
	s.progress.plantation.staff = {"gardener": 5, "harvest": 1}
	var other: GameState = s.copy()
	var sim2: Simulation = Simulation.new(defs, 7)
	_live(s, 1800.0, 30.0)
	for i: int in 60:
		sim2.tick(other, 30.0)
		other.sim_tick += 300
	assert_eq(other.capital, s.capital)
	assert_eq(other.progress.plantation.harvested, s.progress.plantation.harvested)


func test_front_log_gets_entries() -> void:
	sim.tick(s, 20.0)
	assert_eq(s.progress.front_log.size(), 1, "erster Eintrag sofort")
	_live(s, 100.0, 1.0)
	assert_gte(s.progress.front_log.size(), 6, "alle 150 Takte (15 s) ein Eintrag")
	var buf: Array = s.progress.front_log
	for i: int in range(1, buf.size()):
		assert_gte((buf[i] as Array)[1] as float, (buf[i - 1] as Array)[1] as float)
	var big: GameState = s.copy()
	big.progress.front_log.clear()
	var m: Economy.Modifiers = _mods()
	var c0: float = 1.0
	sim.haul.front_log(big, 0, 20000, c0, 100.0)
	sim.haul.front_log(big, 0, 20000, c0, 100.0)
	assert_lte(big.progress.front_log.size(), FrontLog.MAX_ENTRIES)
	assert_not_null(m)


func test_plantation_harvest_feeds_backlog_and_counts_to_the_goal() -> void:
	var base: GameState = s.copy()
	s.progress.plantation.staff = {"gardener": 10, "harvest": 2}
	s.progress.plantation.auto = true
	var m: Economy.Modifiers = _mods()
	assert_true(sim.haul.forest_on(s))
	assert_true(sim.haul.tracks(s))
	_live(s, 1500.0, 30.0)
	_live(base, 1500.0, 30.0)
	var pl: Plantation = s.progress.plantation
	assert_gt(pl.planted, 0)
	assert_gt(pl.harvested, 0, "nach 12 min hiebsreif")
	assert_gt(pl.earned, 0.0)
	assert_gt(s.felled, base.felled, "Plantagenernte zählt zum Ziel F (FORTSCHRITT 7.5)")
	assert_gt(s.progress.plant_world, 0.0)
	assert_gt(s.total_earned, base.total_earned, "Ernte bringt Geld über Abholung")
	assert_not_null(m)


func test_plantation_step_direct_without_haulers_and_sapling_cost() -> void:
	defs.progress.haulers.enabled = false
	var m: Economy.Modifiers = _mods()
	s.progress.plantation.staff = {"gardener": 10}
	s.capital = 1000.0
	var direct: float = sim.haul.plantation_step(s, m, 60.0, 0, 0.0)
	assert_eq(direct, 0.0, "noch nichts erntereif")
	assert_gt(s.progress.plantation.planted, 0)
	assert_lt(s.capital, 1000.0, "Setzlinge kosten Geld")
	# Vollautomatik: kostenlos.
	s.progress.plantation.auto = true
	s.capital = 1000.0
	sim.haul.plantation_step(s, m, 60.0, 600, 60.0)
	assert_eq(s.capital, 1000.0)
	# Ernte ohne Abholer: Geld direkt.
	s.progress.plantation.staff = {"harvest": 1}
	var got: float = sim.haul.plantation_step(s, m, 30.0, 14000, 1000.0)
	assert_gt(got, 0.0, "Direkterlös ohne Abholer-Daten")


func test_growth_mult_speeds_up_forestry() -> void:
	var m: Economy.Modifiers = _mods()
	m.haul.plant_growth_mult = 0.5
	var f: DefsProgress.ForestryDef = sim.haul.forestry_def(m)
	assert_almost_eq(f.growth_s[1], 360.0, 1e-9)
	m.haul.plant_growth_mult = 1.0
	assert_eq(sim.haul.forestry_def(m), defs.progress.forestry)


func test_offline_two_hours_with_backlog_and_plantation() -> void:
	s.progress.piles.crews = {"carrier": 4}
	s.progress.piles.backlog_st = 500.0
	s.progress.piles.backlog_value = 100.0
	s.progress.plantation.staff = {"gardener": 20, "harvest": 2}
	s.progress.plantation.auto = true
	var twin: GameState = s.copy()
	var sim2: Simulation = Simulation.new(defs, 7)
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 7200.0)
	var r2: Simulation.OfflineResult = sim2.apply_offline(twin, T0 + 7200.0)
	assert_gt(r.felled, 0.0)
	assert_gt(r.earned, 0.0)
	assert_gt(r.delivered_st, 0.0, "Abholer liefern offline")
	assert_gt(r.harvested, 0, "Vollautomatik erntet offline")
	assert_eq(r.earned, r2.earned, "deterministisch")
	assert_eq(r.harvested, r2.harvested)
	assert_eq(s.capital, twin.capital)
	assert_eq(s.sim_tick, 36000, "Plantage altert offline mit (3600 s Produktionszeit)")
	assert_lt(r.earned, 1e9, "plausibel")
	# Ohne Abholer-Daten und Plantage bleibt die alte Rechnung.
	var legacy_defs: Defs = Fixture.minimal_defs()
	var l: Simulation = Simulation.new(legacy_defs, 7)
	var ls: GameState = GameState.new_game(legacy_defs)
	ls.bought["p1"] = 5
	ls.last_saved_unix = T0
	var lr: Simulation.OfflineResult = l.apply_offline(ls, T0 + 7200.0)
	assert_gt(lr.earned, r.earned * 0.0)
	assert_eq(lr.delivered_st, 0.0)

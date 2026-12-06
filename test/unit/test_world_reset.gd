extends GutTest
## Welt-Reset (Paket B12, `docs/PLAN_BASIS.md` 4.7): Bedingungen, Wirkung, Rückbau-Gutschrift,
## „Besetzung wie letzte Konzession“, Chronik und Rundlauf über Speichern und Laden.

const CX: int = 60
const CZ: int = -38
const WORLD: String = "amazon"

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = false


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.bought = {"p1": 20, "p2": 4}
	var s: GameSession = GameSession.new(defs, st, 5)
	assert_gt(FactoryChain.place(s, "chute", CX, CZ), 0)
	return s


## Setzt den Zähler der Welt so, dass [param share] der Konzession gerodet ist.
func _felled_to(s: GameSession, share: float) -> void:
	var c: Concession = WorldReset.conc_of(defs, s.state, WORLD)
	s.state.felled = c.stat_felled(c.total_world() * share)


func _intakes(s: GameSession) -> void:
	s.state.run().intakes = [
		{"id": 1, "x": 20.0, "z": 5.0, "level": 0}, {"id": 2, "x": -20.0, "z": 5.0, "level": 0}
	]


func _roundtrip(s: GameState) -> GameState:
	var text: String = SaveCodec.serialize(s, 1.0e9)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, 1.0e9)
	assert_true(r.ok, r.error)
	return r.state


func test_threshold_and_places() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var min_share: float = defs.get_world(WORLD).reset_min_share
	assert_eq(WorldReset.min_share(defs, WORLD), min_share)
	assert_gte(WorldReset.heads_of(WorldReset.crew_snapshot(s.state.run())), 0)
	WorldReset.park_fleet(defs, s.state)
	assert_not_null(s.state.host(), "Flotte geparkt, Host bleibt")
	_felled_to(s, min_share * 0.5)
	assert_eq(s.apply(GameCommand.world_reset(WORLD)).reason, WorldReset.TOO_EARLY)
	_felled_to(s, min_share + 0.1)
	assert_gt(WorldReset.share(defs, s.state, WORLD), min_share)
	assert_eq(s.apply(GameCommand.world_reset("nowhere")).reason, WorldReset.UNKNOWN_WORLD)
	p.loc = PlayerState.world_loc(WORLD)
	assert_eq(s.apply(GameCommand.world_reset(WORLD)).reason, WorldReset.NOT_IN_BASE)
	p.loc = PlayerState.LOC_BASE
	var other: PlayerState = PlayerState.new()
	other.id = "p-zwei"
	other.loc = PlayerState.world_loc(WORLD)
	s.state.players["p-zwei"] = other
	assert_eq(s.apply(GameCommand.world_reset(WORLD)).reason, WorldReset.PLAYER_IN_WORLD)
	assert_ne(WorldReset.problem(defs, s.state, null, WORLD), "")
	other.loc = PlayerState.LOC_BASE
	assert_eq(WorldReset.problem(defs, s.state, null, WORLD), "")


func test_reset_clears_the_run_and_keeps_the_company() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	_felled_to(s, 0.6)
	st.run().produced["p1"] = 3.0
	st.run().intakes = [{"id": 1, "x": 20.0, "z": 5.0, "level": 0}]
	st.progress.piles.crews = {"carrier": 6}
	assert_true(s.apply(GameCommand.hr_assign("carrier", HrBoard.TRADER, 2)).ok)
	st.hand.add_tree(ForestCells.cell_key(10, 10), 5.0, 1.0)
	st.hand_logs.world.append(HandLogs.Log.new())
	st.host().notch = 0.4
	var company: Dictionary = st.company.to_dict()
	var capital0: float = st.capital
	var base: Dictionary = st.base.to_dict()
	var felled: float = st.felled
	var refund: float = defs.tube.intake_cost * defs.tube.intake_refund
	var r: CommandResult = s.apply(GameCommand.world_reset(WORLD))
	assert_true(r.ok, r.reason)
	var run: WorldRun = st.run()
	assert_eq(run.run, 2)
	assert_eq(run.run_base_felled, felled, "Zähler der Welt bleibt, Front beginnt bei null")
	assert_eq(st.felled, felled)
	assert_almost_eq(WorldReset.share(defs, st, WORLD), 0.0, 1e-9)
	assert_true(run.bought.is_empty(), "Crews 0")
	assert_true(run.produced.is_empty())
	assert_true(run.piles.crews.is_empty(), "Abholer 0")
	assert_true(run.hr.to_dict().is_empty(), "HR-Zuteilungen weg")
	assert_true(run.intakes.is_empty())
	assert_true(st.hand.is_empty(), "Hand-Fällungen weg")
	assert_true(st.hand_logs.world.is_empty())
	assert_eq(st.host().notch, 0.0)
	assert_almost_eq(st.capital, capital0 + refund, 1e-6, "Rückbau-Gutschrift")
	assert_almost_eq(r.number("refund"), refund, 1e-6)
	assert_eq(int(r.number("run")), 2)
	assert_eq(int(r.number("crew")), 20 + 4 + 6)
	var after: Dictionary = st.company.to_dict()
	for k: String in ["capital", "vehicles"]:
		after.erase(k)
		company.erase(k)
	assert_eq(after, company, "Firma (Skills, Werkzeuge ...) unverändert")
	assert_eq(st.base.to_dict(), base, "Basis und Werk unverändert")
	assert_eq(run.history.size(), 1)
	var lc_b: Dictionary = run.last_crew["bought"]
	var lc_h: Dictionary = run.last_crew["haul"]
	assert_eq(lc_b, {"p1": 20, "p2": 4})
	assert_eq(lc_h, {"carrier": 6})
	assert_eq(r.events.size(), 1)
	assert_eq(GameEvent.type_of(r.events[0]), GameEvent.WORLD_RESET)


func test_roundtrip_keeps_the_digest() -> void:
	var s: GameSession = _session()
	_felled_to(s, 0.7)
	_intakes(s)
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	var back: GameState = _roundtrip(s.state)
	assert_eq(back.digest(), s.state.digest(), "Reset -> Speichern -> Laden: gleicher Digest")
	assert_eq(back.run().run, 2)
	assert_eq(back.run().history, s.state.run().history)
	assert_eq(back.run().last_crew, s.state.run().last_crew)
	assert_almost_eq(WorldReset.share(defs, back, WORLD), 0.0, 1e-9)


func test_refund_follows_the_price_series() -> void:
	var s: GameSession = _session()
	_intakes(s)
	var t: DefsTube.TubeDef = defs.tube
	var want: float = (t.intake_cost + t.intake_cost * t.intake_growth) * t.intake_refund
	assert_almost_eq(WorldReset.refund_for(defs, s.state.run()), want, 1e-6)


func test_rehire_buys_in_order_while_money_lasts() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	_felled_to(s, 0.6)
	assert_eq(s.apply(GameCommand.world_rehire(WORLD)).reason, WorldReset.NO_CREW)
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	var rich: float = st.capital
	var r: CommandResult = s.apply(GameCommand.world_rehire(WORLD))
	assert_true(r.ok, r.reason)
	assert_eq(st.bought, {"p1": 20, "p2": 4}, "Besetzung wie zuletzt")
	assert_eq(int(r.number("heads")), 24)
	assert_almost_eq(st.capital, rich - r.number("spent"), 1e-6)
	assert_gt(r.number("spent"), 0.0)
	assert_eq(s.apply(GameCommand.world_rehire(WORLD)).reason, WorldReset.FUNDS)


func test_rehire_with_little_money_buys_only_a_part() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	_felled_to(s, 0.6)
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	var p1: Defs.ProducerDef = defs.producers[0]
	st.capital = Economy.cost_of_n(p1.base_cost, p1.cost_growth, 0, 5)
	var r: CommandResult = s.apply(GameCommand.world_rehire(WORLD))
	assert_true(r.ok, r.reason)
	assert_between(st.get_bought("p1"), 5, 19)
	assert_eq(st.get_bought("p2"), 0)


func test_history_entries_and_cap() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	_felled_to(s, 0.6)
	var f1: float = st.run().felled_in_run()
	st.play_time_s = 1234.0
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	var row: Dictionary = st.run().history[0]
	var row_run: int = row["run"]
	var row_felled: float = row["felled"]
	var row_time: float = row["play_s"]
	assert_eq(row_run, 1)
	assert_almost_eq(row_felled, f1, 1e-6)
	assert_eq(row_time, 1234.0)
	for _i: int in WorldRun.MAX_HISTORY + 3:
		st.run().history.append({"run": 9, "felled": 1.0, "play_s": 1.0, "earned": 1.0})
	var back: GameState = _roundtrip(st)
	assert_lte(back.run().history.size(), WorldRun.MAX_HISTORY)


func test_fleet_is_parked_and_stays_owned() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	st.fleet_owned.append(defs.vehicles[0].id)
	Fleet.ensure_instances(defs, st)
	var v: VehicleInstance = st.vehicles[st.vehicle_ids()[0]]
	v.set_pose(500.0, 600.0, 1.0)
	_felled_to(s, 0.6)
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	assert_eq(st.fleet_owned.size(), 1)
	var h: PackedFloat64Array = Fleet.home_slot(defs, v.model, 0)
	assert_almost_eq(v.x, h[0], 1e-6)
	assert_almost_eq(v.z, h[1], 1e-6)


func test_reports_and_ticker_know_the_concession() -> void:
	var s: GameSession = _session()
	var st: GameState = s.state
	assert_true(EndReport.concession_rows(st).is_empty(), "vor dem ersten Reset keine Zeilen")
	assert_eq(QuarterlyReport.build(defs, st).concession, 1)
	_felled_to(s, 0.6)
	st.play_time_s = 1000.0
	st.total_earned = 500.0
	assert_true(s.apply(GameCommand.world_reset(WORLD)).ok)
	st.play_time_s = 1600.0
	st.total_earned = 900.0
	var rows: Array[Dictionary] = EndReport.concession_rows(st)
	assert_eq(rows.size(), 2)
	var r1: Dictionary = rows[0]
	var r2: Dictionary = rows[1]
	assert_eq(r1["run"] as int, 1)
	assert_eq(r1["time_s"] as float, 1000.0)
	assert_eq(r2["run"] as int, 2)
	assert_eq(r2["time_s"] as float, 600.0)
	assert_eq(r2["earned"] as float, 400.0)
	assert_eq(r2["trees"] as float, 0.0)
	assert_eq(EndReport.build(defs, st).concessions.size(), 2)
	var q: QuarterlyReport = QuarterlyReport.build(defs, st)
	assert_eq(q.concession, 2)
	assert_eq(QuarterlyReport.from_dict(q.to_dict()).concession, 2)
	var t: NewsTicker = NewsTicker.new(defs, 1)
	t.push_for_event(GameEvent.make(GameEvent.WORLD_RESET))
	t.push_for_event(GameEvent.make(GameEvent.WORLD_REHIRE))
	assert_eq(t.next_key(0), NewsTicker.RESET_TICKER_KEY)
	assert_eq(t.next_key(0), NewsTicker.REHIRE_TICKER_KEY)

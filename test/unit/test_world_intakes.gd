extends GutTest
## Welt-Annahmestellen (Paket B3): Ziele der HR-Tafel, Abgabe getragener Stämme, Reise mit
## Stämmen auf der Trage (Lieferung statt Ablehnung).

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(chute: bool) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	var s: GameSession = GameSession.new(defs, st, 3)
	if chute:
		assert_gt(FactoryChain.place(s, "chute", CX, CZ), 0)
	return s


func _carry(s: GameSession, n: int) -> void:
	var p: PlayerState = s.state.host()
	for _i: int in n:
		p.logs.append(HandLogs.code(0, false))


func test_ids_main_plus_run_intakes() -> void:
	var s: GameSession = _session(true)
	assert_eq(WorldIntakes.ids(s.state), PackedInt32Array([0]))
	s.state.run().intakes = [{"id": 2, "x": 1.0, "z": 2.0, "level": 1}, {"id": 0}, {"id": 2}, 7]
	assert_eq(WorldIntakes.ids(s.state), PackedInt32Array([0, 2]))
	assert_eq(WorldIntakes.offer_to(defs, s.state, 5, 12.0, 12.0), 0.0, "unbekannte Annahme")
	assert_eq(WorldIntakes.offer_to(defs, s.state, 2, 12.0, 12.0), 1.0)
	assert_eq(s.state.base.tube.lot_count(), 1)


func test_hr_assign_targets_world_intakes() -> void:
	var s: GameSession = _session(true)
	s.state.progress.piles.crews = {"carrier": 10}
	var ok: CommandResult = s.apply(GameCommand.hr_assign("carrier", HrBoard.intake_target(0), 4))
	assert_true(ok.ok, ok.reason)
	var bad: CommandResult = s.apply(GameCommand.hr_assign("carrier", HrBoard.intake_target(9), 1))
	assert_eq(bad.reason, HrBoard.BAD_TARGET)


func test_travel_with_logs_delivers_to_the_tube() -> void:
	var s: GameSession = _session(true)
	_carry(s, 5)
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_true(r.ok, r.reason)
	assert_eq(s.state.host().logs.size(), 0, "Stämme reisen nie mit")
	var d: Dictionary = r.data
	var delivered: int = d["delivered"]
	var sold_raw: int = d["sold_raw"]
	assert_eq(delivered, 5)
	assert_eq(sold_raw, 0)
	assert_eq(s.state.base.tube.stems(12), 5)
	assert_gt(s.state.base.tube.acc_value, 0)


func test_travel_with_logs_sells_the_rest_raw_when_the_tube_is_full() -> void:
	var s: GameSession = _session(true)
	var t: Tube = s.state.base.tube
	t.offer(defs.tube, 12, t.free_milli(defs.tube, 12) - 2000, 1)
	_carry(s, 5)
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_true(r.ok, r.reason)
	var d: Dictionary = r.data
	var delivered: int = d["delivered"]
	var sold_raw: int = d["sold_raw"]
	var earned: float = d["earned"]
	assert_eq(delivered, 2)
	assert_eq(sold_raw, 3)
	assert_gt(earned, 0.0)
	assert_almost_eq(s.state.capital - cap, earned, 1e-9)
	var direct: float = HandLogs.value(
		s.concession(),
		HandLogs.code(0, false),
		HandLogCommands.unit(s.eco, s.concession(), s.state, s.eco.modifiers(s.state)),
		1.0
	)
	assert_almost_eq(earned, 3.0 * direct * defs.tube.raw_factor, 1e-6)


func test_travel_with_logs_but_no_chute_is_still_rejected() -> void:
	var s: GameSession = _session(false)
	_carry(s, 2)
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_false(r.ok)
	assert_eq(r.reason, TravelCommand.CARRYING)
	assert_eq(s.state.host().logs.size(), 2)

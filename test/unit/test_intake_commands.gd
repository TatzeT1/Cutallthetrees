extends GutTest
## Annahmestellen setzen, Hand-Abgabe und Rohverkauf (Paket B11): Befehle `intake_place`,
## `intake_hand_in`, `intake_sell`, Ablehnungsgründe, Landepad-Daten, Hinweis der Taste E.

const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = false


## Spiel mit Schacht, Spieler am Landepad der Welt, weit gerodet.
func _session(chute: bool = true) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.felled = 3000.0
	var s: GameSession = GameSession.new(defs, st, 3)
	if chute:
		assert_gt(FactoryChain.place(s, "chute", CX, CZ), 0)
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_true(r.ok, r.reason)
	return s


func _carry(s: GameSession, n: int) -> void:
	for _i: int in n:
		s.state.host().logs.append(HandLogs.code(0, false))


func test_landing_data_and_arrival() -> void:
	var t: DefsTube.TubeDef = defs.tube
	assert_true(defs.is_valid(), str(defs.errors))
	assert_lt(t.pad_at.length(), 8.0, "Landepad in der Start-Lichtung")
	assert_lt(t.main_at.length(), 8.0, "Haupt-Annahme in der Start-Lichtung")
	assert_gte(t.pad_at.distance_to(t.main_at), WorldIntakes.PAD_RADIUS + 2.2, "ohne Überlappung")
	assert_eq(t.main_at, defs.hand_logs.trader, "Händler = Haupt-Annahme (Rohverkauf dort)")
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	assert_eq(Vector2(me.x, me.z), t.arrival_at, "Ankunft auf dem Pad")
	assert_eq(WorldIntakes.position(defs, s.state, WorldIntakes.MAIN_ID), t.main_at)


func test_place_intake_buys_and_registers() -> void:
	var s: GameSession = _session()
	var at: Vector2 = Vector2(20.0, 14.0)
	s.state.host().x = at.x
	s.state.host().z = at.y
	var cap: float = s.state.capital
	var cost: float = WorldIntakes.place_cost(defs, s.state)
	assert_eq(WorldIntakes.place_problem(defs, s.state, s.concession(), at), "")
	var r: CommandResult = s.apply(GameCommand.intake_place(at.x, at.y))
	assert_true(r.ok, r.reason)
	assert_eq(WorldIntakes.ids(s.state), PackedInt32Array([0, 1]))
	assert_eq(WorldIntakes.position(defs, s.state, 1), at)
	assert_almost_eq(cap - s.state.capital, cost, 1e-9)
	assert_gt(WorldIntakes.place_cost(defs, s.state), cost, "jede weitere kostet mehr")
	# Die Stufe 0 der Röhre erlaubt nur eine weitere Annahme.
	assert_eq(
		WorldIntakes.place_problem(defs, s.state, s.concession(), Vector2(20.0, -20.0)),
		WorldIntakes.NO_SLOT
	)
	s.state.base.tube.level = 2
	assert_eq(WorldIntakes.place_problem(defs, s.state, s.concession(), Vector2(20.0, -20.0)), "")


func test_intake_position_keeps_negative_coordinates() -> void:
	var s: GameSession = _session()
	s.state.run().intakes.append({"id": 1, "x": -12.5, "z": -30.0, "level": 0})
	assert_eq(WorldIntakes.position(defs, s.state, 1), Vector2(-12.5, -30.0))


func test_place_intake_rejections() -> void:
	var s: GameSession = _session()
	var conc: Concession = s.concession()
	var far: Vector2 = Vector2(5000.0, 0.0)
	assert_eq(WorldIntakes.place_problem(defs, s.state, conc, far), WorldIntakes.NOT_CLEARED)
	var near_pad: Vector2 = defs.tube.pad_at + Vector2(2.0, 0.0)
	assert_eq(WorldIntakes.place_problem(defs, s.state, conc, near_pad), WorldIntakes.TOO_CLOSE)
	assert_eq(
		WorldIntakes.place_problem(defs, s.state, conc, defs.tube.main_at + Vector2(3.0, 0.0)),
		WorldIntakes.TOO_CLOSE,
		"zu nah an der Haupt-Annahme"
	)
	var blocked: Vector2 = Vector2(-66.0, 4.0)
	assert_eq(WorldIntakes.place_problem(defs, s.state, conc, blocked), WorldIntakes.BLOCKED)
	var hit: Vector2 = Vector2(20.0, 14.0)
	s.state.capital = 1.0
	s.state.host().x = hit.x
	s.state.host().z = hit.y
	var poor: CommandResult = s.apply(GameCommand.intake_place(hit.x, hit.y))
	assert_eq(poor.reason, IntakeCommands.TOO_EXPENSIVE)
	assert_eq(WorldIntakes.ids(s.state).size(), 1)
	# Ohne Röhre (kein Schacht) keine weitere Annahme.
	var bare: GameSession = _session(false)
	assert_eq(
		WorldIntakes.place_problem(defs, bare.state, bare.concession(), hit), WorldIntakes.NO_SLOT
	)
	# In der Basis geht nichts.
	bare.apply(GameCommand.travel("base"))
	assert_eq(
		bare.apply(GameCommand.intake_place(hit.x, hit.y)).reason, IntakeCommands.NOT_IN_WORLD
	)


func test_hand_in_goes_into_the_tube() -> void:
	var s: GameSession = _session()
	_carry(s, 4)
	var me: PlayerState = s.state.host()
	me.x = defs.tube.main_at.x
	me.z = defs.tube.main_at.y
	var r: CommandResult = s.apply(GameCommand.intake_hand_in(WorldIntakes.MAIN_ID))
	assert_true(r.ok, r.reason)
	assert_eq(me.logs.size(), 0)
	var tube_n: int = r.data["tube"]
	var raw_n: int = r.data["raw"]
	assert_eq(tube_n, 4)
	assert_eq(raw_n, 0)
	assert_eq(s.state.base.tube.stems(12), 4)
	assert_eq(s.apply(GameCommand.intake_hand_in(0)).reason, IntakeCommands.NOTHING)


func test_hand_in_overflow_is_sold_raw_and_far_is_rejected() -> void:
	var s: GameSession = _session()
	var t: Tube = s.state.base.tube
	t.offer(defs.tube, 12, t.free_milli(defs.tube, 12) - 1000, 1)
	_carry(s, 3)
	var me: PlayerState = s.state.host()
	me.x = defs.tube.main_at.x + 40.0
	me.z = defs.tube.main_at.y
	assert_eq(s.apply(GameCommand.intake_hand_in(0)).reason, IntakeCommands.TOO_FAR_AWAY)
	me.x = defs.tube.main_at.x
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.intake_hand_in(0))
	assert_true(r.ok, r.reason)
	var tube_n: int = r.data["tube"]
	var raw_n: int = r.data["raw"]
	var earned: float = r.data["earned"]
	assert_eq(tube_n, 1)
	assert_eq(raw_n, 2)
	assert_gt(earned, 0.0)
	assert_almost_eq(s.state.capital - cap, earned, 1e-9)
	assert_eq(s.apply(GameCommand.intake_hand_in(9)).reason, CommandResult.NOT_POSSIBLE)


func test_raw_sale_pays_raw_factor_and_without_tube_too() -> void:
	var s: GameSession = _session(false)
	_carry(s, 5)
	var me: PlayerState = s.state.host()
	me.x = defs.tube.main_at.x
	me.z = defs.tube.main_at.y
	var unit: float = HandLogCommands.unit(s.eco, s.concession(), s.state, s.eco.modifiers(s.state))
	var want: float = HandLogs.value_of(s.concession(), me.logs, unit, 1.0) * defs.tube.raw_factor
	assert_almost_eq(IntakeCommands.raw_money(defs, s.concession(), me, unit), want, 1e-9)
	var cap: float = s.state.capital
	# Ohne Schacht geht auch „Abgeben“ als Rohverkauf weg.
	var r: CommandResult = s.apply(GameCommand.intake_hand_in(0))
	assert_true(r.ok, r.reason)
	assert_eq(me.logs.size(), 0)
	assert_almost_eq(s.state.capital - cap, want, 1e-6)
	_carry(s, 2)
	var sold: CommandResult = s.apply(GameCommand.intake_sell(0))
	assert_true(sold.ok, sold.reason)
	var what: String = sold.data["what"]
	assert_eq(what, "sell", "Haupt-Annahme: Übergabe-Animation")


func test_prompt_for_intake() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	me.x = defs.tube.main_at.x
	me.z = defs.tube.main_at.y
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.INTAKE, 3.0)
	t.id = "0"
	var info: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(info.action, Interaction.Action.INFO, "ohne Stämme nur der Name")
	_carry(s, 3)
	var pr: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(pr.action, Interaction.Action.INTAKE_HAND_IN)
	assert_eq(pr.cap, Interaction.CAP_E)
	assert_eq(pr.count, 3)
	assert_gt(pr.money, 0.0)
	assert_eq(pr.alt_action, Interaction.Action.INTAKE_SELL)
	var cmd_type: String = Interaction.command(pr, t)["type"]
	var alt_type: String = Interaction.alt_command(pr, t)["type"]
	assert_eq(cmd_type, GameCommand.INTAKE_HAND_IN)
	assert_eq(alt_type, GameCommand.INTAKE_SELL)
	me.x += 50.0
	var far: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(far.action, Interaction.Action.INFO, "zu weit weg: nur der Name")


func test_keepout_covers_pad_and_intakes() -> void:
	var pad: Vector2 = defs.tube.pad_at
	var main: Vector2 = defs.tube.main_at
	SiteKeepout.set_world_fixtures(pad, PackedVector3Array([Vector3(main.x, main.y, 0.0)]))
	assert_true(SiteKeepout.blocked(pad.x, pad.y), "Landepad")
	assert_true(SiteKeepout.blocked(main.x, main.y), "Haupt-Annahme")
	assert_false(SiteKeepout.blocked(pad.x - 9.0, pad.y - 9.0, 0.5), "frei daneben")
	SiteKeepout.set_world_fixtures(pad, PackedVector3Array())
	assert_false(SiteKeepout.blocked(main.x, main.y), "ohne Annahme frei")


func test_defs_validation_of_landing_block() -> void:
	var bad: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/balance.json")
	)
	(bad["tube"] as Dictionary)["landing"] = {"pad": [1.0, 2.0], "arrival": [0, 0, 0]}
	(bad["tube"] as Dictionary)["intake_slots"] = []
	var d: Defs = Defs.from_dict(bad)
	assert_false(d.is_valid())

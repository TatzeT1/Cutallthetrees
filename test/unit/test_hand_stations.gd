extends GutTest
## Hand-Stationen, `hand_work`, Leiter Hand -> Automatisierung (Paket B5,
## `docs/PLAN_BASIS.md` 2): Daten, Kauf, Arbeitsgang mit Mindestdauer, Umrüsten an Ort und
## Stelle, Kette Stamm -> Bretter -> Klappe von Hand, Befehls-Form, Spielstand-Rundlauf.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const PID: String = "p1"
## Felder in Halle A (frei von festen Teilen).
const SAW_AT: Vector2i = Vector2i(5, -14)
const HATCH_AT: Vector2i = Vector2i(9, -14)

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = true
	fd = defs.factory3


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e9
	st.refinement_level = 1
	return GameSession.new(defs, st, 7)


func _me(s: GameSession) -> PlayerState:
	return s.state.host()


## Stellt den Spieler an die Station [param id].
func _stand_at(s: GameSession, id: String) -> void:
	var rec: Dictionary = HandStations.record(s.state, id)
	var sd: DefsHandStations.StationDef = defs.base.hand.station(id)
	var c: Vector2 = HandStations.center_world(defs, rec, sd)
	var p: PlayerState = _me(s)
	p.x = c.x
	p.z = c.y


func _buy(s: GameSession, id: String, at: Vector2i) -> CommandResult:
	var r: CommandResult = s.apply(GameCommand.station_place(id, at.x, at.y))
	assert_true(r.ok, "%s gekauft: %s" % [id, r.reason])
	return r


## Wartet, bis der nächste Gang an [param id] erlaubt ist.
func _wait(s: GameSession, id: String) -> void:
	s.state.sim_tick += HandStations.ticks_until_ready(defs, s.state, _me(s), id)


func _logs(s: GameSession, n: int) -> void:
	var p: PlayerState = _me(s)
	for _i: int in n:
		p.logs.append(HandLogs.code(1, false))


## Ein Stamm in der Hand und leere Trage sonst (die Trage fasst am Anfang nur drei Waren).
func _one_log(s: GameSession) -> void:
	var p: PlayerState = _me(s)
	p.goods = {}
	p.logs = PackedInt32Array([HandLogs.code(1, false)])


func _goods(p: PlayerState, good: String) -> int:
	return (p.goods.get(good, [0, 0.0]) as Array)[0] as int


# --- Daten ----------------------------------------------------------------------------------


func test_defs_load_without_errors() -> void:
	assert_eq(defs.errors.size(), 0, str(defs.errors))
	assert_gte(defs.base.hand.stations.size(), 11)
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		assert_true(fd.part(sd.machine) != null, sd.id)
		assert_gte(
			sd.minigame_zone, defs.base.hand.hand.zone_min, "Perfekt-Zone >= 15 %%: %s" % sd.id
		)


func test_validator_rejects_cycles_and_unknown_machine() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var list: Array = (data["base"] as Dictionary)["hand_stations"]
	(list[0] as Dictionary)["requires"] = ["sell_hatch"]
	var d: Defs = Defs.from_dict(data)
	assert_true(str(d.errors).contains("im Kreis"), str(d.errors))
	data = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	list = (data["base"] as Dictionary)["hand_stations"]
	(list[0] as Dictionary)["machine"] = "nope"
	d = Defs.from_dict(data)
	assert_true(str(d.errors).contains("unbekanntes Bauteil"), str(d.errors))
	data = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	list = (data["base"] as Dictionary)["hand_stations"]
	((list[0] as Dictionary)["minigame"] as Dictionary)["zone"] = 0.05
	d = Defs.from_dict(data)
	assert_true(str(d.errors).contains("minigame.zone"), str(d.errors))


func test_command_shape_checks() -> void:
	assert_eq(GameCommand.check(GameCommand.hand_work("saw_bench", 1)), "")
	assert_eq(GameCommand.check(GameCommand.station_place("saw_bench", 5, 3, 1)), "")
	assert_eq(GameCommand.check(GameCommand.station_upgrade("saw_bench")), "")
	assert_eq(
		GameCommand.check(GameCommand.make(GameCommand.HAND_WORK, {"grade": 0})), "bad_station"
	)
	assert_eq(GameCommand.check(GameCommand.hand_work("saw_bench", 2)), "bad_grade")
	assert_eq(GameCommand.check(GameCommand.station_place("x", 1, 1, 4)), "bad_rot")


# --- Kauf und Leiter -------------------------------------------------------------------------


func test_buy_charges_price_and_blocks_cells() -> void:
	var s: GameSession = _session()
	var before: float = s.state.capital
	_buy(s, "saw_bench", SAW_AT)
	assert_eq(s.state.capital, before - defs.base.hand.station("saw_bench").price)
	var r: CommandResult = s.apply(GameCommand.station_place("saw_bench", 12, -14))
	assert_eq(r.reason, HandStations.ALREADY_OWNED)
	# Die Felder der Station sind für normalen Bau gesperrt.
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, w)
	assert_false(land.clear_at(SAW_AT.x, SAW_AT.y))
	assert_true(land.clear_at(SAW_AT.x + 8, SAW_AT.y))


func test_ladder_order_and_requirements() -> void:
	var s: GameSession = _session()
	assert_eq(
		HandStations.available_problem(defs, s.state, "chipper_crank"),
		HandStations.REQUIRES_STATION
	)
	assert_eq(
		HandStations.available_problem(defs, s.state, "sell_hatch"), HandStations.REQUIRES_STATION
	)
	assert_eq(HandStations.next_station(defs, s.state), "saw_bench")
	_buy(s, "saw_bench", SAW_AT)
	assert_eq(HandStations.row_state(defs, s.state, "saw_bench"), HandStations.ROW_OWNED)
	assert_eq(
		HandStations.available_problem(defs, s.state, "sell_hatch"), "", "Klappe nach dem Kauf"
	)
	assert_eq(
		HandStations.available_problem(defs, s.state, "chipper_crank"),
		HandStations.REQUIRES_STATION
	)
	var t: FactoryTasks.Result = FactoryTasks.evaluate(s, null, false)
	assert_eq(t.ladder_next, "saw_bench", "Leiter zeigt das Umrüsten der gekauften Station")
	assert_eq(t.ladder_state, HandStations.ROW_OWNED)
	assert_eq(t.ladder_auto, 0)


func test_too_expensive_is_rejected() -> void:
	var s: GameSession = _session()
	s.state.capital = 0.5
	var r: CommandResult = s.apply(GameCommand.station_place("saw_bench", SAW_AT.x, SAW_AT.y))
	assert_false(r.ok)
	assert_eq(r.reason, HandStations.TOO_EXPENSIVE)


# --- Arbeitsgang -----------------------------------------------------------------------------


func test_saw_turns_log_into_planks() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	var r: CommandResult = s.apply(GameCommand.hand_work("saw_bench"))
	assert_false(r.ok)
	assert_eq(r.reason, HandStations.NO_INPUT, "ohne Stamm geht nichts")
	_logs(s, 2)
	r = s.apply(GameCommand.hand_work("saw_bench"))
	assert_true(r.ok, r.reason)
	var p: PlayerState = _me(s)
	assert_eq(p.logs.size(), 1, "ein Stamm verbraucht")
	assert_eq(_goods(p, "planks"), 2)
	assert_lte(_goods(p, "chips"), 2, "Späne nur, soweit die Trage Platz hat")
	assert_lte(p.logs.size() + FactoryCarry.count(p), 3, "Tragegrenze gilt")


func test_sides_go_to_the_carry_when_there_is_room() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	_me(s).inv["x"] = 0
	_me(s).xp = PackedFloat64Array([1.0e9, 0.0, 0.0])
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = HandLogCommands.capacity(defs, m, s.state, _me(s))
	if cap < 5:
		pass_test("Trage zu klein für das Nebenprodukt in diesen Daten")
		return
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench")).ok)
	assert_eq(_goods(_me(s), "chips"), 2)


func test_no_rapid_fire_minimum_duration() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	_logs(s, 2)
	assert_true(s.apply(GameCommand.hand_work("saw_bench", 1)).ok)
	for _i: int in 5:
		var r: CommandResult = s.apply(GameCommand.hand_work("saw_bench", 1))
		assert_false(r.ok)
		assert_eq(r.reason, HandStations.TOO_FAST, "kein Schnellfeuer")
	assert_eq(_me(s).logs.size(), 1, "abgelehnte Gänge kosten nichts")
	var sd: DefsHandStations.StationDef = defs.base.hand.station("saw_bench")
	var floor_ticks: int = ceili(float(sd.min_ticks()) * defs.base.hand.hand.min_floor_frac)
	s.state.sim_tick += floor_ticks - 1
	assert_false(
		s.apply(GameCommand.hand_work("saw_bench")).ok, "unter dem Boden bleibt zu schnell"
	)
	_wait(s, "saw_bench")
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench")).ok)


func test_perfect_hit_speeds_up_next_gang_and_streak_bonus() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	var p: PlayerState = _me(s)
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench", 0)).ok)
	var normal: int = HandStations.ticks_until_ready(defs, s.state, p, "saw_bench")
	_wait(s, "saw_bench")
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench", 1)).ok)
	var fast: int = HandStations.ticks_until_ready(defs, s.state, p, "saw_bench")
	assert_lt(fast, normal, "Perfekt macht den nächsten Gang schneller")
	var streak: int = 1
	while streak < defs.base.hand.hand.streak_len:
		_wait(s, "saw_bench")
		_one_log(s)
		assert_true(s.apply(GameCommand.hand_work("saw_bench", 1)).ok)
		streak += 1
	var bonus: int = HandStations.ticks_until_ready(defs, s.state, p, "saw_bench")
	assert_lt(bonus, fast, "Akkord-Bonus nach der Serie")
	_wait(s, "saw_bench")
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench", 0)).ok)
	assert_eq(GameState._int(HandStations.record(s.state, "saw_bench"), "streak", -1), 0)


func test_out_of_range_and_wrong_place() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_logs(s, 1)
	var p: PlayerState = _me(s)
	p.x = 500.0
	p.z = 500.0
	var r: CommandResult = s.apply(GameCommand.hand_work("saw_bench"))
	assert_eq(r.reason, CommandResult.OUT_OF_RANGE)
	_stand_at(s, "saw_bench")
	p.loc = PlayerState.world_loc("x")
	r = s.apply(GameCommand.hand_work("saw_bench"))
	assert_false(r.ok, "nur in der Basis")


func test_strength_and_tempo_shorten_gang_and_widen_zone() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	var p: PlayerState = _me(s)
	var sd: DefsHandStations.StationDef = defs.base.hand.station("saw_bench")
	var rec: Dictionary = HandStations.record(s.state, "saw_bench")
	var gap0: int = HandStations.gap_ticks(defs, s.state, p, sd, rec)
	var zone0: float = HandStations.perfect_zone(defs, s.state, p, sd)
	p.xp = PackedFloat64Array([1.0e7, 0.0, 1.0e7])
	var gap1: int = HandStations.gap_ticks(defs, s.state, p, sd, rec)
	var zone1: float = HandStations.perfect_zone(defs, s.state, p, sd)
	assert_lte(gap1, gap0)
	assert_gt(zone1, zone0, "Tempo verbreitert die Perfekt-Zone")
	assert_lte(zone1, defs.base.hand.hand.zone_max)
	assert_gte(gap1, 1)


# --- Umrüsten --------------------------------------------------------------------------------


func test_upgrade_keeps_position_and_recipe_and_frees_cells() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	var rec: Dictionary = HandStations.record(s.state, "saw_bench")
	var before: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.station_upgrade("saw_bench"))
	assert_true(r.ok, r.reason)
	assert_eq(s.state.capital, before - defs.base.hand.station("saw_bench").upgrade_price)
	var w: FactoryWorks = s.state.works
	var part: FactoryMap.Part = w.map.part(r.data["part"] as int)
	assert_eq(part.type, "sawmill")
	assert_eq(Vector2i(part.cx, part.cz), SAW_AT, "Position bleibt")
	assert_eq(part.rot, GameState._int(rec, "rot", 0))
	assert_eq(part.recipe, "saw")
	assert_true(HandStations.is_automated(s.state, "saw_bench"))
	assert_eq(HandStations.row_state(defs, s.state, "saw_bench"), HandStations.ROW_AUTO)
	assert_eq(s.apply(GameCommand.station_upgrade("saw_bench")).reason, HandStations.AUTOMATED)
	_stand_at(s, "saw_bench")
	assert_eq(s.apply(GameCommand.hand_work("saw_bench")).reason, HandStations.AUTOMATED)
	assert_eq(HandStations.cells(defs, s.state).size(), 0, "Felder gehören jetzt der Maschine")
	assert_eq(
		HandStations.available_problem(defs, s.state, "chipper_crank"),
		HandStations.REQUIRES_STATION,
		"Hacker braucht zuerst die Klappe"
	)


func test_upgrade_rejects_without_money_or_station() -> void:
	var s: GameSession = _session()
	assert_eq(s.apply(GameCommand.station_upgrade("saw_bench")).reason, HandStations.NOT_OWNED)
	_buy(s, "saw_bench", SAW_AT)
	s.state.capital = 1.0
	assert_eq(s.apply(GameCommand.station_upgrade("saw_bench")).reason, HandStations.TOO_EXPENSIVE)
	assert_false(HandStations.is_automated(s.state, "saw_bench"))
	assert_eq(s.state.works.map.count_type("sawmill"), 0)


func test_upgrade_blocked_by_missing_unlock_keeps_station() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_buy(s, "sell_hatch", HATCH_AT)
	s.state.capital = 1.0e9
	assert_true(s.apply(GameCommand.station_upgrade("saw_bench")).ok)
	assert_true(s.apply(GameCommand.station_upgrade("sell_hatch")).ok)
	var why: String = HandStations.available_problem(defs, s.state, "chipper_crank")
	assert_eq(why, "", "nach Klappe automatisiert ist der Hacker kaufbar")
	_buy(s, "chipper_crank", Vector2i(13, -14))
	var up: String = HandStations.upgrade_problem(defs, s.state, "chipper_crank")
	assert_eq(up, HandStations.LOCKED, "Hacker-Maschine ist im Pfad noch nicht frei")
	assert_true(HandStations.is_owned(s.state, "chipper_crank"))


# --- Kette von Hand --------------------------------------------------------------------------


func test_chain_log_to_planks_to_hatch_by_hand() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_buy(s, "sell_hatch", HATCH_AT)
	var p: PlayerState = _me(s)
	var total: float = 0.0
	for round_i: int in 3:
		_stand_at(s, "saw_bench")
		_wait(s, "saw_bench")
		_one_log(s)
		assert_true(s.apply(GameCommand.hand_work("saw_bench", 1)).ok, "Sägen %d" % round_i)
		assert_eq(_goods(p, "planks"), 2)
		_stand_at(s, "sell_hatch")
		_wait(s, "sell_hatch")
		var before: float = s.state.capital
		var r: CommandResult = s.apply(GameCommand.hand_work("sell_hatch"))
		assert_true(r.ok, r.reason)
		assert_gt(r.data["earned"] as float, 0.0)
		assert_gt(s.state.capital, before, "Geld aus dem Verkauf der Bretter")
		assert_eq(_goods(p, "planks"), 0)
		total += r.data["earned"] as float
	assert_gt(total, 0.0)
	assert_eq(s.state.works.hand_sold, 6)
	_wait(s, "sell_hatch")
	assert_eq(s.apply(GameCommand.hand_work("sell_hatch")).reason, HandStations.NO_INPUT)
	assert_eq(s.apply(GameCommand.hand_work("sell_hatch")).reason, HandStations.NO_INPUT)


func test_hatch_is_too_fast_twice() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_buy(s, "sell_hatch", HATCH_AT)
	_stand_at(s, "saw_bench")
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench")).ok)
	_stand_at(s, "sell_hatch")
	assert_true(s.apply(GameCommand.hand_work("sell_hatch")).ok)
	_one_log(s)
	_me(s).goods["planks"] = [2, 2.0]
	assert_eq(s.apply(GameCommand.hand_work("sell_hatch")).reason, HandStations.TOO_FAST)


func test_carry_full_rejects_without_losing_logs() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = HandLogCommands.capacity(defs, m, s.state, _me(s))
	_logs(s, cap)
	_me(s).goods["planks"] = [1, 1.0]
	var r: CommandResult = s.apply(GameCommand.hand_work("saw_bench"))
	assert_false(r.ok)
	assert_eq(r.reason, HandStations.CARRY_FULL)
	assert_eq(_me(s).logs.size(), cap, "kein Stamm verloren")


# --- Spielstand ------------------------------------------------------------------------------


func test_save_roundtrip_keeps_stations_and_digest() -> void:
	var s: GameSession = _session()
	_buy(s, "saw_bench", SAW_AT)
	_stand_at(s, "saw_bench")
	_one_log(s)
	assert_true(s.apply(GameCommand.hand_work("saw_bench", 1)).ok)
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict()))
	var back: GameState = GameState.from_dict(d)
	assert_true(HandStations.is_owned(back, "saw_bench"))
	assert_eq(
		GameState._int(HandStations.record(back, "saw_bench"), "streak", 0),
		1,
		"Zähler bleiben erhalten"
	)
	var s2: GameSession = GameSession.new(defs, back, 7)
	assert_eq(s2.state.digest(), s.state.digest())


# --- Aufgabenliste ---------------------------------------------------------------------------


func test_tasks_treat_the_chute_as_the_intake() -> void:
	var d: Defs = OpenDefs.load_open()
	var st: GameState = GameState.new_game(d)
	st.capital = 1.0e6
	st.refinement_level = 1
	var s: GameSession = GameSession.new(d, st, 9)
	var why: Array[String] = []
	var before: FactoryTasks.Result = FactoryTasks.evaluate(s, null, false)
	assert_false(before.done[FactoryTasks.Step.INTAKE])
	var id: int = FactoryChain.place(s, "chute", 60, -38, 0, "", why)
	assert_gt(id, 0, "Schacht gebaut: %s" % why)
	var after: FactoryTasks.Result = FactoryTasks.evaluate(s, s.state.works, false)
	assert_true(after.done[FactoryTasks.Step.INTAKE], "Schacht zählt als Annahme")
	assert_eq(after.ladder_total, d.base.hand.stations.size())

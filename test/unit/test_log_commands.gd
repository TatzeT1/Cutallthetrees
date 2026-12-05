extends GutTest
## M5.8 B2 (`docs/FORTSCHRITT.md` 6.1, 6.4): Befehle `pile_take` und `pile_put` ([LogCommands]),
## Polter-Suche, Tragepunkt und die Kahlflächen-Prüfung (Stümpfe bleiben dauerhaft).

## Rostige Axt (0,5 Bäume je Schlag): ein Baum fällt nach wenigen Schlägen.
const RUSTY_AXE: int = 7

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	st.tool_level = RUSTY_AXE
	return GameSession.new(defs, st, 77)


func _pile_of(s: GameSession, art: String) -> Array:
	for e: Array in s.state.progress.piles.hand_piles:
		if (e[3] as String) == art:
			return e
	return []


func test_nearest_pile_pos_size_and_reach() -> void:
	var s: GameSession = _session()
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var piles: LogPiles = s.state.progress.piles
	var a: int = piles.add_hand_log(1, 0, 0, LogPiles.ART_HAND, 0, h)
	var b: int = piles.add_hand_log(1, 300, 0, LogPiles.ART_HAND, 0, h)
	piles.add_hand_log(2, 300, 0, LogPiles.ART_HAND, 0, h)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(0.2, 0.0), 1.0), a)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(2.9, 0.0), 1.0), b)
	assert_eq(
		LogCommands.nearest_pile(piles, Vector2(1.5, 0.0), 5.0), a, "gleich weit: kleinere ID"
	)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(50.0, 0.0), 5.0), -1)
	assert_eq(LogCommands.pile_pos(piles, b), Vector2(3.0, 0.0))
	assert_false(LogCommands.pile_pos(piles, 99).is_finite())
	assert_eq(LogCommands.pile_size(piles, b), 2)
	assert_eq(LogCommands.pile_size(piles, 99), 0)
	assert_almost_eq(LogCommands.pile_reach(defs), defs.hand_logs.pickup_radius + 1.5, 1e-9)


func test_carry_spot_on_foot_and_in_truck() -> void:
	var s: GameSession = _session()
	var seat: Array = []
	assert_true(s.apply(GameCommand.teleport(12.0, 7.0, 0.0)).ok)
	assert_eq(LogCommands.carry_spot(defs, s.state, s.state.host(), seat), Vector2(12.0, 7.0))
	assert_true(seat.is_empty(), "zu Fuß kein Sitz")
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 14.0, 7.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	var at: Vector2 = LogCommands.carry_spot(defs, s.state, s.state.host(), seat)
	assert_eq(seat.size(), 1)
	assert_almost_eq(at.x, 14.0, 0.01)


# --- pile_take / pile_put ------------------------------------------------------------------


func test_pile_put_makes_a_new_pile_and_take_empties_it() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.logs = PackedInt32Array([HandLogs.code(1, false), HandLogs.code(2, false)])
	assert_true(s.apply(GameCommand.teleport(30.0, 5.0, 0.0)).ok)
	var put: CommandResult = s.apply(GameCommand.pile_put(1))
	assert_true(put.ok)
	assert_eq(put.data["what"] as String, "put")
	assert_eq(p.logs, PackedInt32Array([HandLogs.code(1, false)]), "der obere Stamm liegt ab")
	assert_eq(s.state.progress.piles.hand_count(), 1)
	assert_eq(HandLogs.cls_of((_pile_of(s, LogPiles.ART_HAND)[4] as Array)[0] as int), 2)
	assert_eq(int(s.apply(GameCommand.pile_put(0)).number("count")), 1, "n = 0: alles")
	assert_eq(s.apply(GameCommand.pile_put()).reason, HandLogs.NOTHING, "Trage leer")
	var got: CommandResult = s.apply(GameCommand.pile_take())
	assert_true(got.ok)
	assert_eq(int(got.number("count")), 2)
	assert_eq(int(got.number("carried")), 2)
	assert_eq(s.state.progress.piles.hand_piles.size(), 0)


func test_pile_put_from_the_truck_bed_lays_at_the_truck() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 40.0, 40.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	s.state.host().truck_logs = PackedInt32Array([1, 1, 1])
	var pose: PackedFloat64Array = [40.0, 40.0, 0.0]
	assert_true(s.apply(GameCommand.body(40.0, 40.0, 0.0, pose)).ok)
	assert_true(s.apply(GameCommand.pile_put()).ok)
	assert_eq(s.state.host().truck_logs.size(), 0)
	var pile: Array = _pile_of(s, LogPiles.ART_HAND)
	assert_almost_eq(LogCommands.pile_pos_of(pile).x, 40.0, 0.5)
	assert_eq(int(s.apply(GameCommand.pile_take()).number("truck")), 3, "auf die Pritsche")


func test_clear_reason_only_blocked_by_standing_trees() -> void:
	var s: GameSession = _session()
	var fs: ForestState = s.forest()
	var t: ForestCells.TreeInfo = fs.cells().nearest_tree(
		40.0, 0.0, 30.0, fs.standing_check(s.state)
	)
	assert_not_null(t)
	var at: Vector2 = Vector2(t.wx, t.wz)
	assert_eq(LogCommands.clear_reason(s, at), LogCommands.NOT_CLEAR, "Urwald im Weg")
	assert_true(s.apply(GameCommand.teleport(t.wx + 1.5, t.wz, 0.0)).ok)
	for i: int in 400:
		var r: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
		if not (r.data["cells"] as Array).is_empty():
			break
	assert_false(fs.is_standing(s.state, t), "Baum gefallen")
	var others: Array[ForestCells.TreeInfo] = fs.cells().trees_in_radius(
		at.x, at.y, LogCommands.CLEAR_RADIUS_M, fs.standing_check(s.state)
	)
	if not others.is_empty():
		pending("Nachbarbaum im Umkreis des Stumpfs: Prüfung nicht eindeutig")
		return
	assert_eq(LogCommands.clear_reason(s, at), "", "der Stumpf blockiert nichts")
	s.state.sim_tick += 100000
	assert_eq(LogCommands.clear_reason(s, at), "", "Stümpfe verrotten nicht")

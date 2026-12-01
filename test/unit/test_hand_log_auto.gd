extends GutTest
## M5.7 Teil 2b: Automatik ([method HandLogCommands.auto_command]), Taste „Stämme“
## ([method HandLogCommands.key_command]), Trage-Anzeige und Händler-Marke im [HudModel] sowie die
## Wand-Kollision ([WallBoxes], Playtest-Rückmeldung 2026-11-30). Seit Playtest-Runde 2 (Paket A)
## verkauft und verlädt die Automatik nichts mehr (nur E, [Interaction]); Aufheben im
## Vorbeigehen nur mit dem Charakter-Skill `auto_pickup` (M5.10 B3).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	return GameSession.new(defs, st, 5)


func _auto(s: GameSession, walk: bool = true) -> Dictionary:
	return HandLogCommands.auto_command(defs, s.eco, s.state, s.state.host(), Vector2.INF, walk)


func _place(s: GameSession, x: float, z: float, n: int = 1) -> void:
	for i: int in n:
		s.state.progress.piles.add_hand_log(
			HandLogs.code(1, false),
			HandLogs.to_cm(x + 0.05 * i),
			HandLogs.to_cm(z),
			LogPiles.ART_HAND,
			s.state.sim_tick,
			defs.progress.haulers
		)


func test_auto_pickup_only_with_skill_and_never_sells() -> void:
	var s: GameSession = _session()
	_place(s, 60.0, 0.0, 4)
	assert_true(s.apply(GameCommand.teleport(80.0, 0.0, 0.0)).ok)
	assert_true(_auto(s).is_empty(), "nichts in der Nähe")
	assert_true(s.apply(GameCommand.body(60.5, 0.0, 0.0)).ok)
	assert_true(_auto(s, false).is_empty(), "Standard: kein Aufheben im Vorbeigehen")
	var cmd: Dictionary = _auto(s)
	assert_eq(str(cmd.get("type", "")), GameCommand.PILE_TAKE, "mit Skill")
	assert_true(s.apply(cmd).ok)
	assert_eq(s.state.host().logs.size(), 3)
	assert_true(_auto(s).is_empty(), "Trage voll: kein weiterer Befehl")
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 2.0, stand.y, 0.0)).ok)
	assert_true(_auto(s).is_empty(), "kein Verkauf ohne Taste (User 2026-11-30)")
	assert_eq(s.state.host().logs.size(), 3, "Trage bleibt voll")


func test_key_drop_is_not_undone_by_auto_pickup() -> void:
	# Reviewer-Fund: Die Automatik hob Abgelegtes sofort wieder auf.
	var s: GameSession = _session()
	_place(s, 60.0, 0.0, 2)
	assert_true(s.apply(GameCommand.teleport(60.3, 0.0, 0.0)).ok)
	assert_true(s.apply(_auto(s)).ok, "Automatik hebt auf")
	assert_eq(s.state.host().logs.size(), 2)
	var drop: Dictionary = HandLogCommands.key_command(defs, s.eco, s.state, s.state.host())
	assert_eq(str(drop.get("type", "")), GameCommand.PILE_PUT)
	assert_true(s.apply(drop).ok)
	var at: Vector2 = Vector2(60.3, 0.0)
	var blocked: Dictionary = HandLogCommands.auto_command(defs, s.eco, s.state, s.state.host(), at)
	assert_true(blocked.is_empty(), "am Ablege-Ort keine Auto-Aufnahme")
	var hold_m: float = LogCommands.pile_reach(defs) + HandLogs.SLACK_M
	var near: Vector2 = at + Vector2(hold_m - 0.1, 0.0)
	assert_true(HandLogCommands.drop_hold(defs, near, at), "Sperre gilt noch")
	var far: Vector2 = at + Vector2(hold_m + 0.1, 0.0)
	assert_false(HandLogCommands.drop_hold(defs, far, at), "weit genug weg: Sperre fällt")
	assert_false(HandLogCommands.drop_hold(defs, at, Vector2.INF), "ohne Ablegen keine Sperre")
	# Zurück an die Stämme (nachdem die Welt die Sperre gelöst hat): wieder automatisch.
	assert_eq(str(_auto(s).get("type", "")), GameCommand.PILE_TAKE)


func test_key_takes_from_the_pile_then_puts_back() -> void:
	var s: GameSession = _session()
	_place(s, 60.0, 0.0, 2)
	assert_true(s.apply(GameCommand.teleport(60.3, 0.0, 0.0)).ok)
	var key: Dictionary = HandLogCommands.key_command(defs, s.eco, s.state, s.state.host())
	assert_eq(str(key.get("type", "")), GameCommand.PILE_TAKE)
	assert_true(s.apply(key).ok)
	assert_eq(s.state.host().logs.size(), 2)
	var drop: Dictionary = HandLogCommands.key_command(defs, s.eco, s.state, s.state.host())
	assert_eq(str(drop.get("type", "")), GameCommand.PILE_PUT, "Taste legt in einen Polter ab")
	assert_true(s.apply(drop).ok)
	assert_eq(s.state.progress.piles.hand_count(), 2)
	assert_eq(s.state.hand_logs.world.size(), 0, "keine losen Stämme")
	assert_true(HandLogCommands.key_command(defs, s.eco, s.state, null).is_empty())


func test_no_auto_truck_load_but_truck_picks_up_while_driving() -> void:
	var s: GameSession = _session()
	_place(s, 70.0, 0.0, 3)
	_place(s, 120.0, 0.0, 5)
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 73.0, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.teleport(70.2, 0.0, 0.0)).ok)
	assert_true(s.apply(_auto(s)).ok)
	assert_eq(s.state.host().logs.size(), 3)
	assert_true(_auto(s).is_empty(), "neben dem Pick-up: Umladen nur mit E")
	assert_true(s.apply(GameCommand.hand_drop(HandLogs.WHERE_TRUCK)).ok)
	assert_eq(s.state.host().truck_logs.size(), 3)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	var pose: PackedFloat64Array = [120.0, 0.0, 0.0]
	assert_true(s.apply(GameCommand.body(120.0, 0.0, 0.0, pose)).ok)
	var up: Dictionary = _auto(s, false)
	assert_eq(str(up.get("type", "")), GameCommand.PILE_TAKE, "Pritsche lädt im Vorbeifahren")
	assert_true(s.apply(up).ok)
	assert_eq(s.state.host().truck_logs.size(), 8)


func test_auto_nothing_in_other_vehicles() -> void:
	var s: GameSession = _session()
	_place(s, 0.5, 0.0, 2)
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "bulldozer")).ok)
	assert_true(s.apply(GameCommand.board("bulldozer")).ok)
	assert_true(_auto(s).is_empty())
	assert_true(HandLogCommands.key_command(defs, s.eco, s.state, s.state.host()).is_empty())


func test_hud_carry_parts_and_trader_marker() -> void:
	assert_eq(HudModel.carry_parts(0, 3, 0, 20).size(), 0)
	assert_eq(HudModel.carry_parts(2, 3, 0, 20), PackedStringArray(["2/3"]))
	assert_eq(HudModel.carry_parts(6, 6, 11, 20), PackedStringArray(["6/6", "11/20"]))
	assert_true(HudModel.trader_marker_wanted(0, 0, false), "ohne Abholer immer")
	assert_false(HudModel.trader_marker_wanted(0, 0, true))
	assert_true(HudModel.trader_marker_wanted(1, 0, true), "mit Ladung immer")
	var targets: Dictionary[String, Vector2] = {HudModel.MARK_TRADER: Vector2(0.0, -10.0)}
	var m: Array[HudModel.Marker] = HudModel.compass_markers(Vector2.ZERO, 0.0, targets)
	assert_eq(m.size(), 1)
	assert_almost_eq(m[0].distance, 10.0, 1e-4, "Händler zeigt die Entfernung auch unter 50 m")


# --- Wand-Kollision ---------------------------------------------------------------------


func test_wall_push_out_axis_aligned() -> void:
	var w: PackedFloat32Array = []
	WallBoxes.add(w, 0.0, 0.0, 2.0, 1.0, 0.0)
	assert_eq(WallBoxes.count(w), 1)
	assert_eq(WallBoxes.resolve(w, Vector2(5.0, 0.0), 0.3), Vector2(5.0, 0.0), "weit weg")
	var p: Vector2 = WallBoxes.resolve(w, Vector2(2.1, 0.0), 0.3)
	assert_almost_eq(p.x, 2.3, 1e-5, "an die Wand geschoben")
	var inside: Vector2 = WallBoxes.resolve(w, Vector2(0.5, 0.8), 0.3)
	assert_almost_eq(inside.y, 1.3, 1e-5, "von innen zur nächsten Kante")
	var corner: Vector2 = WallBoxes.resolve(w, Vector2(2.1, 1.1), 0.3)
	assert_almost_eq(corner.distance_to(Vector2(2.0, 1.0)), 0.3, 1e-5, "Ecke rund")


func test_wall_rotated_box() -> void:
	var w: PackedFloat32Array = []
	# 90° gedreht: die lange Seite (lokal x) liegt entlang Welt-z.
	WallBoxes.add(w, 10.0, 0.0, 3.0, 0.5, PI * 0.5)
	assert_true(WallBoxes.hits(w, Vector2(10.0, 2.5), 0.3))
	assert_false(WallBoxes.hits(w, Vector2(11.5, 0.0), 0.3))
	var p: Vector2 = WallBoxes.resolve(w, Vector2(10.6, 0.0), 0.3)
	assert_almost_eq(p.x, 10.8, 1e-5)
	assert_eq(WallBoxes.count(WallBoxes.near(w, Vector2(100.0, 0.0), 2.0)), 0)
	assert_eq(WallBoxes.count(WallBoxes.near(w, Vector2(12.0, 0.0), 2.0)), 1)


func test_player_cannot_walk_through_wall() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	m.pos = Vector3(0.0, 0.0, 5.0)
	var w: PackedFloat32Array = []
	WallBoxes.add(w, 0.0, 0.0, 4.0, 1.0, 0.0)
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)  # vorwärts = −Z, auf die Wand zu
	for _i: int in 120:
		m.step(it, 1.0 / 60.0, PackedVector3Array(), w)
	assert_almost_eq(m.pos.z, 1.0 + PlayerMotion.WALL_RADIUS, 1e-3, "steht vor der Wand")
	assert_almost_eq(m.vel.z, 0.0, 1e-3, "kein Schub in die Wand")


func test_vehicle_stops_at_wall() -> void:
	var vm: VehicleMotion = VehicleMotion.new(defs.get_vehicle("pickup"))
	vm.pos = Vector3(0.0, 0.0, 12.0)
	var w: PackedFloat32Array = []
	WallBoxes.add(w, 0.0, 0.0, 4.0, 1.0, 0.0)
	var it: VehicleMotion.Intent = VehicleMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	for _i: int in 240:
		vm.step(it, 1.0 / 60.0, PackedVector3Array(), w)
	assert_gte(vm.pos.z, 1.0 + VehicleMotion.DRIVE_RADIUS - 1e-3, "Fahrzeug bleibt draußen")


func test_trader_stand_has_no_tree_inside_at_start() -> void:
	var s: GameSession = _session()
	var fs: ForestState = s.forest()
	var t: Vector2 = defs.hand_logs.trader
	var near: ForestCells.TreeInfo = fs.cells().nearest_tree(
		t.x, t.y, 2.2, fs.standing_check(s.state)
	)
	assert_null(near, "kein Stamm im Grundriss des Händlerstands (3 × 2 m)")

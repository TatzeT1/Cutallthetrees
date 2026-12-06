extends GutTest
## 1. Obergeschoss (Vorstandsetage), Treppe und Balkon-Pause: Daten, Freischalten, Treppe zu Fuß,
## Wartezeit, Bonus, Abklingzeit, Spielstand und Befehle ([UpperFloor], [BalconyBreak]).

const BALCONY: Vector2 = Vector2(49.6, 10.0)

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(capital: float = 1.0e7) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	var s: GameSession = GameSession.new(defs, st, 5)
	return s


## Session mit Halle B (Voraussetzung des Obergeschosses) und Kapital.
func _open_session() -> GameSession:
	var s: GameSession = _session()
	for id: String in ["hall_a", "hall_b"]:
		s.state.base.rooms.append(id)
	return s


func _on_balcony(s: GameSession) -> PlayerState:
	var me: PlayerState = s.state.host()
	me.x = BALCONY.x
	me.z = BALCONY.y
	return me


# --- Daten ---------------------------------------------------------------------------------


func test_data_describe_a_valid_upper_floor() -> void:
	assert_true(UpperFloor.enabled(defs))
	var u: DefsUpper.UpperDef = defs.base.upper
	var room: DefsBase.RoomDef = defs.base.room(u.room)
	assert_eq(room.storey, 1)
	assert_gt(room.price, 0.0)
	assert_true(room.requires.has("hall_b"), "nach Halle B")
	assert_lte(u.rise_m(), PlayerMotion.STEP_HEIGHT, "Stufen sind begehbar")
	assert_gte(u.floor_m - u.slab_m, float(defs.base.room(u.host_room).height_cm) * 0.01 - 0.001)
	assert_true(defs.base.room(u.host_room).ceiling_hole.has_area(), "Treppenloch in der Decke")
	assert_false(u.lift.enabled, "Fahrstuhl nur vorbereitet")
	assert_gt(u.lift.price, 0.0)
	assert_not_null(defs.progress.buff(u.balcony.buff))


func test_upper_rooms_do_not_count_as_ground_floor() -> void:
	# Das Obergeschoss liegt im Raster über Flur und Gym; Bauland und Feldsuche sehen nur unten.
	var foyer: DefsBase.RoomDef = BaseRooms.room_at(defs.base, 20, -6)
	assert_not_null(foyer)
	assert_eq(foyer.id, "foyer")
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.storey > 0:
			for cx: int in range(r.rect.position.x, r.rect.end.x):
				for cz: int in range(r.rect.position.y, r.rect.end.y):
					var g: DefsBase.RoomDef = BaseRooms.room_at(defs.base, cx, cz)
					assert_true(g == null or g.storey == 0)
	assert_true(defs.base.doors.any(func(o: DefsBase.DoorDef) -> bool: return o.vertical))


# --- Freischalten --------------------------------------------------------------------------


func test_unlock_needs_hall_b_and_capital() -> void:
	var s: GameSession = _session()
	assert_false(UpperFloor.unlocked(defs, s.state))
	assert_eq(s.apply(GameCommand.room_unlock("upper")).reason, BaseRooms.REQUIRES_ROOM)
	var poor: GameSession = _open_session()
	poor.state.capital = 10.0
	assert_eq(poor.apply(GameCommand.room_unlock("upper")).reason, BaseRooms.TOO_EXPENSIVE)


func test_unlock_pays_and_opens() -> void:
	var s: GameSession = _open_session()
	var price: float = defs.base.room("upper").price
	var before: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.room_unlock("upper"))
	assert_true(r.ok, r.reason)
	assert_true(UpperFloor.unlocked(defs, s.state))
	assert_eq(s.state.capital, before - price)
	assert_eq(s.apply(GameCommand.room_unlock("upper")).reason, BaseRooms.ALREADY_OPEN)


func test_stairs_door_is_the_unlock_target_while_closed() -> void:
	var door: DefsBase.DoorDef = RoomDoors.find(defs.base, "stairs_foyer_upper")
	assert_not_null(door)
	var s: GameSession = _open_session()
	assert_eq(RoomDoors.closed_room(defs.base, s.state, door).id, "upper")
	assert_true(RoomDoors.near(defs.base, door, UpperFloor.stair_foot(defs)))
	s.apply(GameCommand.room_unlock("upper"))
	assert_null(RoomDoors.closed_room(defs.base, s.state, door), "offen: kein Hinweis mehr")


# --- Treppe erreichbar ---------------------------------------------------------------------


func _walk(
	m: PlayerMotion, walls: PackedFloat32Array, flo: PackedFloat32Array, to: Vector2
) -> bool:
	for _i: int in 1200:
		var d: Vector2 = to - Vector2(m.pos.x, m.pos.z)
		if d.length() < 0.12:
			return true
		var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
		it.move = Vector2(0.0, 1.0)
		it.yaw = atan2(-d.x, -d.y)
		m.step(it, 1.0 / 60.0, PackedVector3Array(), walls, flo)
	return false


func test_player_climbs_the_stairs_to_the_lounge_and_balcony() -> void:
	var walls: PackedFloat32Array = UpperFloor.walls(defs, true)
	var flo: PackedFloat32Array = UpperFloor.floors(defs, true)
	var top: float = defs.base.upper.floor_m
	var m: PlayerMotion = PlayerMotion.new()
	var foot: Vector2 = UpperFloor.stair_foot(defs)
	m.pos = Vector3(foot.x, 0.0, foot.y + 0.6)
	assert_true(_walk(m, walls, flo, foot), "am Fuß")
	var head: Vector2 = UpperFloor.stair_head(defs)
	assert_true(_walk(m, walls, flo, Vector2(head.x, head.y + 0.2)), "Treppe hinauf")
	assert_almost_eq(m.pos.y, top, 0.3, "oben")
	assert_true(_walk(m, walls, flo, Vector2(43.8, 6.7)), "seitlich auf den Boden")
	assert_almost_eq(m.pos.y, top, 0.02)
	assert_true(_walk(m, walls, flo, Vector2(46.0, 10.0)), "durch die Lounge")
	assert_true(_walk(m, walls, flo, BALCONY), "durch die Glastür auf den Balkon")
	assert_almost_eq(m.pos.y, top, 0.02)
	assert_true(UpperFloor.on_balcony(defs, Vector2(m.pos.x, m.pos.z)))


func test_player_reaches_the_office_through_the_opening() -> void:
	var walls: PackedFloat32Array = UpperFloor.walls(defs, true)
	var flo: PackedFloat32Array = UpperFloor.floors(defs, true)
	var m: PlayerMotion = PlayerMotion.new()
	m.pos = Vector3(44.0, defs.base.upper.floor_m, 10.0)
	m.on_ground = true
	m.on_floor_surface = true
	assert_true(_walk(m, walls, flo, Vector2(43.0, 13.0)))
	assert_true(_walk(m, walls, flo, Vector2(43.0, 19.0)), "Durchgang in der Trennwand")
	assert_gt(m.pos.z, UpperFloor.PARTITION_Z)


func test_locked_stairs_stay_closed() -> void:
	var walls: PackedFloat32Array = UpperFloor.walls(defs, false)
	var flo: PackedFloat32Array = UpperFloor.floors(defs, false)
	assert_true(flo.is_empty(), "keine Treppenrampe vor dem Freischalten")
	var m: PlayerMotion = PlayerMotion.new()
	var foot: Vector2 = UpperFloor.stair_foot(defs)
	m.pos = Vector3(foot.x, 0.0, foot.y + 1.0)
	var head: Vector2 = UpperFloor.stair_head(defs)
	_walk(m, walls, flo, head)
	assert_lt(m.pos.y, 0.3, "nicht hinauf")
	assert_gt(m.pos.z, defs.base.upper.stairs.z_foot, "steht vor dem Absperrband")


func test_stair_height_matches_the_steps() -> void:
	var u: DefsUpper.UpperDef = defs.base.upper
	var z_first: float = u.stairs.z_foot - 0.5 * u.stairs.tread_m
	var z_last: float = u.stairs.z_foot - (float(u.stairs.steps) - 0.5) * u.stairs.tread_m
	assert_almost_eq(UpperFloor.stair_height(defs, z_first), u.rise_m(), 0.001)
	assert_almost_eq(UpperFloor.stair_height(defs, z_last), u.floor_m, 0.001)


# --- Balkon-Pause --------------------------------------------------------------------------


func test_dwell_fires_once_after_the_wait() -> void:
	var d: BalconyBreak.Dwell = BalconyBreak.Dwell.new(6.0)
	assert_false(d.advance(5.9, true))
	assert_true(d.advance(0.2, true), "nach 6 s")
	assert_false(d.advance(1.0, true), "nur einmal je Aufenthalt")
	assert_false(d.advance(1.0, false), "verlassen setzt zurück")
	assert_eq(d.seconds, 0.0)
	assert_almost_eq(d.fraction(), 0.0, 0.001)


func test_break_gives_the_bonus_after_waiting() -> void:
	var s: GameSession = _open_session()
	s.apply(GameCommand.room_unlock("upper"))
	var me: PlayerState = _on_balcony(s)
	var bc: DefsUpper.BalconyDef = defs.base.upper.balcony
	var plain: float = Character.mods(defs, s.state, me).f("regen_mult")
	var d: BalconyBreak.Dwell = BalconyBreak.Dwell.new(bc.dwell_s)
	var fired: bool = false
	var t: float = 0.0
	while not fired and t < bc.dwell_s + 1.0:
		fired = d.advance(0.5, true)
		t += 0.5
	assert_true(fired)
	assert_almost_eq(t, bc.dwell_s, 0.5)
	var r: CommandResult = s.apply(GameCommand.balcony_break())
	assert_true(r.ok, r.reason)
	assert_true(Character.has_buff(me, bc.buff, s.state.sim_tick))
	assert_gt(
		Character.mods(defs, s.state, me).f("regen_mult"), plain, "Ausdauer erholt sich schneller"
	)
	assert_gt(Character.mods(defs, s.state, me).f("move_mult"), 1.0, "etwas mehr Tempo")
	var secs: float = r.data["seconds"]
	assert_eq(secs, bc.buff_s)
	var end: int = s.state.sim_tick + roundi(bc.buff_s * float(Character.TICKS_PER_S)) + 1
	assert_false(Character.has_buff(me, bc.buff, end), "zeitlich begrenzt")


func test_break_needs_open_floor_and_balcony() -> void:
	var s: GameSession = _open_session()
	_on_balcony(s)
	assert_eq(s.apply(GameCommand.balcony_break()).reason, BalconyBreak.NOT_OPEN)
	s.apply(GameCommand.room_unlock("upper"))
	var me: PlayerState = s.state.host()
	me.x = 44.0
	me.z = 10.0
	assert_eq(s.apply(GameCommand.balcony_break()).reason, BalconyBreak.OFF_BALCONY)
	assert_false(Character.has_buff(me, defs.base.upper.balcony.buff, s.state.sim_tick))


func test_cooldown_blocks_a_second_break_until_it_ends() -> void:
	var s: GameSession = _open_session()
	s.apply(GameCommand.room_unlock("upper"))
	var me: PlayerState = _on_balcony(s)
	var bc: DefsUpper.BalconyDef = defs.base.upper.balcony
	assert_true(s.apply(GameCommand.balcony_break()).ok)
	assert_eq(s.apply(GameCommand.balcony_break()).reason, BalconyBreak.COOLDOWN)
	assert_almost_eq(BalconyBreak.cooldown_left_s(defs, s.state, me), bc.cooldown_s, 0.2)
	s.state.sim_tick += roundi((bc.cooldown_s - 1.0) * float(Character.TICKS_PER_S))
	assert_gt(BalconyBreak.cooldown_left_s(defs, s.state, me), 0.0)
	assert_eq(s.apply(GameCommand.balcony_break()).reason, BalconyBreak.COOLDOWN)
	s.state.sim_tick += 2 * Character.TICKS_PER_S
	assert_eq(BalconyBreak.cooldown_left_s(defs, s.state, me), 0.0)
	assert_true(s.apply(GameCommand.balcony_break()).ok, "wieder möglich")
	assert_gte(bc.cooldown_s, bc.buff_s, "kein Dauerbonus")


# --- Spielstand und Befehle ----------------------------------------------------------------


func test_save_round_trip_keeps_unlock_bonus_and_cooldown() -> void:
	var s: GameSession = _open_session()
	s.apply(GameCommand.room_unlock("upper"))
	var me: PlayerState = _on_balcony(s)
	assert_true(s.apply(GameCommand.balcony_break()).ok)
	var back: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict()))
	var st2: GameState = GameState.from_dict(back)
	st2.sanitize(defs)
	assert_true(st2.base.rooms.has("upper"), "Freischaltung")
	assert_eq(st2.base.balcony_ready, s.state.base.balcony_ready, "Abklingzeit")
	var me2: PlayerState = st2.host()
	assert_true(Character.has_buff(me2, defs.base.upper.balcony.buff, st2.sim_tick), "Bonus-Zeit")
	var s2: GameSession = GameSession.new(defs, st2, 5)
	me2.x = BALCONY.x
	me2.z = BALCONY.y
	assert_eq(s2.apply(GameCommand.balcony_break()).reason, BalconyBreak.COOLDOWN)
	assert_eq(me.id, me2.id)


func test_save_block_is_optional() -> void:
	var s: GameSession = _session()
	assert_false(s.state.base.to_dict().has("balcony_ready"), "kein Feld ohne Pause")
	assert_true(BaseState.from_dict({"stage": 1}).balcony_ready.is_empty(), "altes Format")
	var bad: BaseState = BaseState.from_dict({"balcony_ready": {"p": "x", "q": 5.0, "r": -9}})
	assert_eq(bad.balcony_ready, {"q": 5, "r": 0}, "nur Zahlen, nie negativ")


func test_commands_are_deterministic_and_valid() -> void:
	assert_eq(GameCommand.check(GameCommand.balcony_break()), "")
	assert_true(GameCommand.TYPES.has(GameCommand.BALCONY_BREAK))
	var digests: Array[String] = []
	for _i: int in 2:
		var s: GameSession = _open_session()
		for cmd: Dictionary in [
			GameCommand.room_unlock("upper"),
			GameCommand.balcony_break(),
			GameCommand.balcony_break()
		]:
			if cmd["type"] == GameCommand.BALCONY_BREAK:
				_on_balcony(s)
			s.apply(cmd)
		digests.append(s.state.digest())
	assert_eq(digests[0], digests[1], "gleiche Befehle, gleicher Zustand")

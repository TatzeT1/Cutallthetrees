extends GutTest
## Räume, Bauraster, Decke, Türen und Ausbaustufen der Basis (Paket B4,
## `docs/PLAN_BASIS.md` 4.4): Daten, Bauprüfung über [BuildArea], Befehle `room_unlock` und
## `base_stage_up`, Spielstand-Rundlauf.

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
	# Die Maschinenhalle ist offen (Tests bauen dort).
	st.base.rooms.append("hall_a")
	return GameSession.new(defs, st, 11)


func _land(rooms: PackedStringArray) -> FactoryMap.LandCtx:
	var area: RoomBuildArea = RoomBuildArea.new(defs.base, rooms)
	var c: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	c.keep = area
	c.is_clear = area.is_clear
	c.height = area.height_cm
	c.ceiling = area.ceiling_cm
	c.door = area.door_axis
	return c


func _belt(cx: int, cz: int, rot: int) -> FactoryMap.Part:
	return FactoryMap.Part.make("belt", cx, cz, 0, rot)


# --- Daten ----------------------------------------------------------------------------------


func test_defs_load_without_errors() -> void:
	assert_eq(defs.errors.size(), 0, str(defs.errors))
	assert_eq(defs.base.rooms.size(), 12, "mit dem 1. Obergeschoss")
	assert_eq(defs.base.stages.size(), 4)
	assert_eq(defs.base.start_room, "foyer")
	assert_eq(defs.base.room("foyer").price, 0.0)
	assert_eq(defs.base.hand_room, "workshop")
	assert_gt(defs.base.room("hall_a").price, 0.0, "Maschinenhalle kostet")


func test_validator_rejects_touching_rooms_and_bad_doors() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var b: Dictionary = data["base"]
	var rooms: Array = b["rooms"]
	(rooms[1] as Dictionary)["rect"] = [24, 0, 24, 16]
	var d: Defs = Defs.from_dict(data)
	assert_true(str(d.errors).contains("Wand fehlt"), str(d.errors))
	data = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	b = data["base"]
	var doors: Array = b["doors"]
	(doors[0] as Dictionary)["cells"] = [[23, 7]]
	d = Defs.from_dict(data)
	assert_true(str(d.errors).contains("nicht in der Wand"), str(d.errors))


# --- Bauland --------------------------------------------------------------------------------


func test_only_unlocked_rooms_are_buildable() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var a_only: PackedStringArray = ["hall_a"]
	var land: FactoryMap.LandCtx = _land(a_only)
	assert_eq(m.can_place(fd, _belt(5, 5, 0), land), FactoryMap.OK)
	assert_eq(
		m.can_place(fd, _belt(30, 5, 0), land), FactoryMap.NO_LAND, "Halle B ist noch gesperrt"
	)
	assert_eq(m.can_place(fd, _belt(-3, 5, 0), land), FactoryMap.NO_LAND, "draussen")
	var both: PackedStringArray = ["hall_a", "hall_b"]
	assert_eq(m.can_place(fd, _belt(30, 5, 0), _land(both)), FactoryMap.OK)


func test_fixed_parts_block_their_cells() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var land: FactoryMap.LandCtx = _land(["intake"])
	# Schacht [13, -9, 2, 3] im Annahme-Raum
	assert_eq(m.can_place(fd, _belt(14, -8, 0), land), FactoryMap.NO_LAND)
	assert_eq(m.can_place(fd, _belt(15, -8, 0), land), FactoryMap.OK)


func test_wall_is_not_buildable_but_door_takes_a_straight_belt() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var open: PackedStringArray = ["hall_a", "hall_b"]
	var land: FactoryMap.LandCtx = _land(open)
	# Tür a-b: Felder (24, 7), (24, 8), Durchgang in x. Wand (24, 3) bleibt zu.
	assert_eq(m.can_place(fd, _belt(24, 3, 1), land), FactoryMap.NO_LAND, "Wand")
	assert_eq(m.can_place(fd, _belt(24, 7, 1), land), FactoryMap.OK, "Band durch die Tür (-x)")
	assert_eq(m.can_place(fd, _belt(24, 8, 3), land), FactoryMap.OK, "Band durch die Tür (+x)")
	assert_eq(m.can_place(fd, _belt(24, 7, 0), land), FactoryMap.DOOR, "quer zur Tür")
	var closed: FactoryMap.LandCtx = _land(["hall_a"])
	assert_eq(m.can_place(fd, _belt(24, 7, 1), closed), FactoryMap.NO_LAND, "Tür zu")


func test_door_takes_only_belts() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var land: FactoryMap.LandCtx = _land(["hall_a", "hall_b"])
	var found: FactoryMap.Part = FactoryMap.Part.make("foundation", 24, 8, 1, 0)
	assert_ne(m.can_place(fd, found, land), FactoryMap.OK)
	var split: FactoryMap.Part = FactoryMap.Part.make("splitter", 24, 7, 0, 1)
	assert_ne(m.can_place(fd, split, land), FactoryMap.OK, "kein Splitter im Türfeld")


func test_belt_line_through_the_door_by_command() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.room_unlock("hall_b")).ok)
	for cx: int in range(22, 28):
		var r: CommandResult = s.apply(GameCommand.f3_place("belt", cx, 7, 3))
		assert_true(r.ok, "Feld %d: %s" % [cx, r.reason])


func test_command_rejects_building_outside_unlocked_rooms() -> void:
	var s: GameSession = _session()
	var cmd: Dictionary = GameCommand.f3_place("belt", 30, 5, 0)
	var r: CommandResult = s.apply(cmd)
	assert_false(r.ok)
	assert_eq(r.reason, FactoryMap.NO_LAND)
	assert_true(s.apply(GameCommand.room_unlock("hall_b")).ok)
	assert_true(s.apply(cmd).ok)


# --- Decke ----------------------------------------------------------------------------------


func test_ceiling_limits_stacking() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var all: PackedStringArray = ["hall_a", "hall_b", "power", "rack"]
	var land: FactoryMap.LandCtx = _land(all)
	# Halle A: 8 m. Ebene 1 (+1 m) mit 3 m Kopffreiheit passt, Ebene 2 (+6 m) nicht.
	var f1: FactoryMap.Part = FactoryMap.Part.make("foundation", 4, 4, 1, 0)
	assert_eq(m.can_place(fd, f1, land), FactoryMap.OK)
	assert_gt(m.add(f1), 0)
	var f2: FactoryMap.Part = FactoryMap.Part.make("foundation", 4, 4, 2, 0)
	assert_eq(m.can_place(fd, f2, land), FactoryMap.CEILING)
	# Hochregalhalle: 20 m. Ebene 4 (+16 m) + 3 m = 19 m passt.
	var rack_map: FactoryMap = FactoryMap.new(fd)
	for l: int in range(1, 5):
		var f: FactoryMap.Part = FactoryMap.Part.make("foundation", 30, 20, l, 0)
		assert_eq(rack_map.can_place(fd, f, land), FactoryMap.OK, "Ebene %d" % l)
		assert_gt(rack_map.add(f), 0)


func test_max_level_under_ceiling() -> void:
	assert_eq(BaseRooms.max_level_under(fd, defs.base.room("hall_a")), 1)
	assert_gte(BaseRooms.max_level_under(fd, defs.base.room("rack")), fd.max_level)


func test_ceiling_on_door_is_the_lower_room() -> void:
	assert_eq(BaseRooms.ceiling_cm(defs.base, 24, 7), 800)
	assert_eq(BaseRooms.ceiling_cm(defs.base, 5, 5), 800)
	assert_eq(BaseRooms.ceiling_cm(defs.base, 30, 5), 1000)
	assert_eq(BaseRooms.ceiling_cm(defs.base, 200, 5), 0)


# --- Freischalten und Stufen ----------------------------------------------------------------


func test_room_unlock_costs_money_and_needs_requirements() -> void:
	var s: GameSession = _session()
	var price: float = defs.base.room("hall_b").price
	var before: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.room_unlock("hall_b"))
	assert_true(r.ok, r.reason)
	assert_almost_eq(s.state.capital, before - price, 0.01)
	assert_true(s.state.base.rooms.has("hall_b"))
	assert_eq(s.apply(GameCommand.room_unlock("hall_b")).reason, BaseRooms.ALREADY_OPEN)
	assert_eq(
		s.apply(GameCommand.room_unlock("rack")).ok, true, "Halle B offen, Voraussetzung erfüllt"
	)
	assert_eq(s.apply(GameCommand.room_unlock("great_hall")).reason, BaseRooms.REQUIRES_ROOM)
	assert_eq(s.apply(GameCommand.room_unlock("nope")).reason, BaseRooms.NO_SUCH_ROOM)
	s.state.capital = 0.0
	assert_eq(s.apply(GameCommand.room_unlock("power")).reason, BaseRooms.TOO_EXPENSIVE)


func test_stage_up_needs_rooms_and_money() -> void:
	var s: GameSession = _session()
	assert_eq(s.state.base.stage, 1)
	assert_eq(s.apply(GameCommand.base_stage_up()).reason, BaseRooms.REQUIRES_ROOM)
	assert_true(s.apply(GameCommand.room_unlock("hall_b")).ok)
	var r: CommandResult = s.apply(GameCommand.base_stage_up())
	assert_true(r.ok, r.reason)
	assert_eq(s.state.base.stage, 2)
	for id: String in ["power", "lab"]:
		assert_true(s.apply(GameCommand.room_unlock(id)).ok, id)
	assert_true(s.apply(GameCommand.base_stage_up()).ok)
	assert_true(s.apply(GameCommand.base_stage_up()).ok)
	assert_eq(s.state.base.stage, 4)
	assert_eq(s.apply(GameCommand.base_stage_up()).reason, BaseRooms.MAX_STAGE)


func test_rooms_and_stage_survive_save_and_load() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.room_unlock("hall_b")).ok)
	assert_true(s.apply(GameCommand.base_stage_up()).ok)
	var back: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict()))
	var st2: GameState = GameState.from_dict(back)
	assert_eq(st2.base.stage, 2)
	assert_eq(st2.base.rooms, s.state.base.rooms)
	assert_true(st2.base.rooms.has("hall_b"))
	# Das Werk (fester Schacht) baut erst die Partie aus dem Block; erst dann stimmen die Digests.
	var s2: GameSession = GameSession.new(defs, st2, 11)
	assert_eq(s2.state.digest(), s.state.digest())


func test_sanitize_drops_unknown_rooms_and_keeps_start_room() -> void:
	var st: GameState = GameState.new_game(defs)
	st.base.rooms = PackedStringArray(["ghost", "lab"])
	st.base.stage = 99
	st.sanitize(defs)
	assert_true(st.base.rooms.has("foyer"))
	for id: String in BaseState.START_ROOMS:
		assert_true(st.base.rooms.has(id), "Startraum " + id)
	assert_false(st.base.rooms.has("ghost"))
	assert_eq(st.base.stage, 4)


func test_command_form_check() -> void:
	assert_eq(GameCommand.check(GameCommand.room_unlock("hall_b")), "")
	assert_eq(GameCommand.check(GameCommand.make(GameCommand.ROOM_UNLOCK)), "bad_room")
	assert_eq(GameCommand.check(GameCommand.base_stage_up()), "")

extends GutTest
## Direkte Aufrufe der Raum-Abfragen aus [BaseRooms] (Räume, Türen, Freischaltung, Ausbaustufe).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _first_door() -> DefsBase.DoorDef:
	return defs.base.doors[0]


func test_room_and_open_room_at() -> void:
	var r: DefsBase.RoomDef = defs.base.rooms[0]
	var p: Vector2i = r.rect.position
	assert_eq(BaseRooms.room_at(defs.base, p.x, p.y), BaseRooms.room_at(defs.base, p.x, p.y))
	assert_not_null(BaseRooms.room_at(defs.base, p.x, p.y))
	assert_null(BaseRooms.room_at(defs.base, 100000, 100000))
	assert_null(BaseRooms.open_room_at(defs.base, PackedStringArray(), p.x, p.y))
	var open: DefsBase.RoomDef = BaseRooms.open_room_at(
		defs.base, PackedStringArray([r.id]), p.x, p.y
	)
	assert_not_null(open)


func test_doors_open_only_with_both_rooms() -> void:
	var o: DefsBase.DoorDef = _first_door()
	var c: Vector2i = o.cells[0]
	assert_eq(BaseRooms.door_at(defs.base, c.x, c.y), o)
	assert_null(BaseRooms.door_at(defs.base, 100000, 100000))
	var both: PackedStringArray = PackedStringArray([o.room_a, o.room_b])
	assert_true(BaseRooms.door_open(o, both))
	assert_false(BaseRooms.door_open(o, PackedStringArray([o.room_a])))
	assert_eq(BaseRooms.door_axis(defs.base, both, c.x, c.y), o.axis)
	assert_eq(BaseRooms.door_axis(defs.base, PackedStringArray(), c.x, c.y), Vector2i.ZERO)
	assert_true(BaseRooms.door_cells(defs.base).has(c))
	assert_true(BaseRooms.buildable(defs.base, both, c.x, c.y))
	assert_false(BaseRooms.buildable(defs.base, PackedStringArray(), c.x, c.y))


func test_fixed_parts_block_building() -> void:
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.fixed.is_empty():
			continue
		var p: Vector2i = r.fixed[0].rect.position
		assert_true(BaseRooms.on_fixed(defs.base, p.x, p.y))
		assert_false(BaseRooms.buildable(defs.base, PackedStringArray([r.id]), p.x, p.y))
		return
	pending("kein Raum mit festem Teil")


func test_unlock_and_stage_problems() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 0.0
	assert_eq(BaseRooms.unlock_problem(defs, st, "nope"), BaseRooms.NO_SUCH_ROOM)
	var data: Dictionary = {}
	var why: String = BaseRooms.unlock(defs, st, "nope", data)
	assert_eq(why, BaseRooms.NO_SUCH_ROOM)
	st.capital = 1.0e12
	var next: DefsBase.StageDef = defs.base.stage(st.base.stage + 1)
	if next != null and next.requires_rooms.size() > 0:
		assert_eq(BaseRooms.stage_problem(defs, st), BaseRooms.REQUIRES_ROOM)
		assert_eq(BaseRooms.stage_up(defs, st, data), BaseRooms.REQUIRES_ROOM)
	for r: DefsBase.RoomDef in defs.base.rooms:
		if BaseRooms.unlock_problem(defs, st, r.id) == "":
			assert_eq(BaseRooms.unlock(defs, st, r.id, data), "")
			assert_true(st.base.rooms.has(r.id))
			assert_eq(BaseRooms.unlock_problem(defs, st, r.id), BaseRooms.ALREADY_OPEN)
			break

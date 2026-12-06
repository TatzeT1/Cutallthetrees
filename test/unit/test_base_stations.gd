extends GutTest
## Basis-Stationen (Paket B9): Lage der festen Teile in Basis-Koordinaten ([BaseLayout]), Käufe am
## Werkzeugstand ([ShopAccess]), Kartentisch-Auskunft ([MapTable]) und Hinweise ([Interaction]).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	return GameSession.new(defs, GameState.new_game(defs), 5)


# --- BaseLayout -------------------------------------------------------------------------------


func test_stations_come_from_the_fixed_parts_of_the_start_room() -> void:
	for id: String in BaseLayout.STATIONS:
		assert_true(BaseLayout.has(defs.base, id), "Station %s im Start-Raum" % id)
	var size: Vector2 = BaseLayout.room_size_m(defs.base)
	assert_eq(size, Vector2(18.0, 20.0), "Eingangsflur: 9 x 10 Felder à 2 m")
	# Rahmen des Werks: Feld (cx, cz) liegt bei x = 2 · cx, z = −2 · cz (Halle A: x 0..48, z −32..0).
	assert_eq(BaseLayout.origin_m(defs.base), Vector2.ZERO)
	assert_eq(BaseLayout.room_center(defs.base), Vector2(77.0, 14.0))
	assert_eq(BaseLayout.from_map(Vector2(4.0, 6.0)), Vector2(4.0, -6.0))
	for id: String in BaseLayout.STATIONS:
		var room: DefsBase.RoomDef = BaseLayout.room_of(defs.base, id)
		assert_not_null(room, id)
		var rr: Rect2 = BaseRoomsView.room_rect(room)
		assert_true(rr.encloses(BaseLayout.rect_m(defs.base, id)), "%s liegt im Raum" % id)
	assert_eq(BaseLayout.center(defs.base, BaseLayout.TELEPORTER), Vector2(81.0, 19.0))
	assert_eq(BaseLayout.center(defs.base, BaseLayout.MAP_TABLE), Vector2(76.0, 8.0))


func test_unknown_station_is_infinitely_far() -> void:
	assert_false(BaseLayout.has(defs.base, "nope"))
	assert_false(BaseLayout.center(defs.base, "nope").is_finite())
	assert_false(BaseLayout.near(defs.base, "nope", Vector2.ZERO))


func test_distance_and_near_use_the_rectangle_edge() -> void:
	var r: Rect2 = BaseLayout.rect_m(defs.base, BaseLayout.TOOL_STAND)
	assert_eq(BaseLayout.distance(defs.base, BaseLayout.TOOL_STAND, r.get_center()), 0.0)
	var reach: float = defs.base.station_reach_m
	var edge: Vector2 = Vector2(r.position.x - reach + 0.1, r.get_center().y)
	assert_true(BaseLayout.near(defs.base, BaseLayout.TOOL_STAND, edge), "knapp in Reichweite")
	var far: Vector2 = Vector2(r.position.x - reach - 0.5, r.get_center().y)
	assert_false(BaseLayout.near(defs.base, BaseLayout.TOOL_STAND, far), "knapp außerhalb")
	assert_eq(BaseLayout.station_at(defs.base, r.get_center()), BaseLayout.TOOL_STAND)
	assert_eq(BaseLayout.station_at(defs.base, Vector2(2.0, -2.0)), "", "mitten im Nichts")


func test_empty_base_data_has_no_stations() -> void:
	var empty: DefsBase.BaseDef = DefsBase.BaseDef.new()
	assert_false(BaseLayout.has(empty, BaseLayout.GYM))
	assert_eq(BaseLayout.room_size_m(empty), Vector2.ZERO)
	assert_eq(BaseLayout.station_at(empty, Vector2.ZERO), "")


# --- Werkzeugstand (Laden in der Basis) --------------------------------------------------------


func test_buy_at_tool_stand_in_base() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var item: String = defs.tools[1].id
	s.state.capital = 1000000.0
	me.x = 0.0
	me.z = 0.0
	assert_true(me.in_base())
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.NONE, "Raummitte: kein Laden")
	var r: CommandResult = s.apply(GameCommand.shop_buy(item))
	assert_eq(r.reason, ShopAccess.NO_ACCESS)
	ShopAccess.to_tool_stand(defs, me)
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.COUNTER)
	assert_true(s.apply(GameCommand.shop_buy(item)).ok, "am Werkzeugstand geht es")


func test_world_counter_does_not_count_in_base() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var c: Vector2 = defs.progress.shop_access.counter
	me.loc = PlayerState.LOC_BASE
	me.x = c.x
	me.z = c.y
	assert_eq(
		ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.NONE, "Tresen-Koordinate in der Basis"
	)
	ShopAccess.to_counter(defs, me)
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.COUNTER, "in der Welt am Tresen")
	assert_false(me.in_base())


func test_hotline_works_in_base_with_markup() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	s.state.upgrades["order_hotline"] = true
	me.x = 0.0
	me.z = 0.0
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.HOTLINE)


# --- Hinweise ---------------------------------------------------------------------------------


func _target(id: String) -> Interaction.Target:
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, 3.0)
	t.id = id
	t.name_key = "BASE_MAP_TABLE_NAME"
	return t


func _prompt(s: GameSession, t: Interaction.Target) -> Interaction.Prompt:
	return Interaction.resolve(defs, s.eco, s.concession(), s.state, s.state.host(), t)


func test_map_table_prompt_needs_reach() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var c: Vector2 = BaseLayout.center(defs.base, BaseLayout.MAP_TABLE)
	me.x = c.x
	me.z = c.y + 2.0
	var near: Interaction.Prompt = _prompt(s, _target(BaseLayout.MAP_TABLE))
	assert_eq(near.action, Interaction.Action.MAP_OPEN)
	assert_eq(near.cap, Interaction.CAP_E)
	me.x = 0.0
	me.z = 14.0
	var far: Interaction.Prompt = _prompt(s, _target(BaseLayout.MAP_TABLE))
	assert_eq(far.action, Interaction.Action.INFO, "weit weg nur der Name")


func test_tool_stand_prompt_opens_the_shop_only_at_the_stand() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	me.x = 0.0
	me.z = 0.0
	assert_eq(_prompt(s, _target(BaseLayout.TOOL_STAND)).action, Interaction.Action.INFO)
	ShopAccess.to_tool_stand(defs, me)
	assert_eq(_prompt(s, _target(BaseLayout.TOOL_STAND)).action, Interaction.Action.SHOP_OPEN)


func test_teleporter_prompt_shows_destination_as_status() -> void:
	var s: GameSession = _session()
	var t: Interaction.Target = _target(BaseLayout.TELEPORTER)
	t.status_key = "WORLD_AMAZON"
	var p: Interaction.Prompt = _prompt(s, t)
	assert_eq(p.action, Interaction.Action.INFO)
	assert_eq(p.key, "INTERACT_STATUS")
	assert_eq(p.status_key, "WORLD_AMAZON")


# --- Kartentisch ------------------------------------------------------------------------------


func test_map_table_lists_open_and_locked_worlds() -> void:
	var s: GameSession = _session()
	var rows: Array[MapTable.Row] = MapTable.rows(defs, s.state)
	assert_eq(rows.size(), defs.worlds.size())
	assert_eq(rows[0].id, "amazon")
	assert_eq(rows[0].status, MapTable.STATUS_OPEN)
	assert_true(rows[0].travelable)
	assert_true(rows[0].selected, "ohne Wahl ist die aktive Welt das Ziel")
	assert_eq(rows[0].run, 1)
	var locked: int = 0
	for r: MapTable.Row in rows:
		if r.status == MapTable.STATUS_SOON:
			locked += 1
			assert_false(r.travelable)
			assert_false(r.can_reset)
			assert_eq(r.reset_reason, MapTable.RESET_NOT_OPEN)
			assert_false(MapTable.can_select(defs, s.state, r.id))
	assert_eq(locked, 2, "Winter und Regenwald stehen als „demnächst“ da")


func test_reset_threshold_follows_share_cleared() -> void:
	var s: GameSession = _session()
	var w: DefsWorlds.WorldEntry = defs.get_world("amazon")
	var run: WorldRun = s.state.world_run("amazon")
	var row0: MapTable.Row = MapTable.row(defs, s.state, "amazon")
	assert_eq(row0.share, 0.0)
	assert_false(row0.can_reset)
	assert_eq(row0.reset_reason, MapTable.RESET_BELOW)
	# Die Hälfte der Weltbäume gefällt: am Konzessions-Rand der Schwelle.
	var c: Concession = w.concession(defs)
	run.felled = c.stat_felled(c.total_world() * w.reset_min_share + 1.0)
	var row1: MapTable.Row = MapTable.row(defs, s.state, "amazon")
	assert_gte(row1.share, w.reset_min_share)
	assert_true(row1.can_reset)
	assert_eq(row1.reset_reason, "")
	run.felled = c.stat_felled(c.total_world() * (w.reset_min_share - 0.05))
	assert_false(MapTable.row(defs, s.state, "amazon").can_reset)


func test_share_counts_from_the_run_offset() -> void:
	var s: GameSession = _session()
	var run: WorldRun = s.state.world_run("amazon")
	run.felled = 5.0e6
	run.run_base_felled = 5.0e6
	assert_almost_eq(MapTable.share_of(defs, s.state, "amazon"), 0.0, 1e-9, "neue Konzession: 0")
	assert_eq(MapTable.row(defs, s.state, "amazon").felled, 0.0)


func test_destination_falls_back_to_the_active_world() -> void:
	var s: GameSession = _session()
	assert_eq(MapTable.destination(s.state, ""), "amazon")
	assert_eq(MapTable.destination(s.state, "winter"), "amazon", "gesperrt oder unbekannt")
	assert_eq(MapTable.destination(s.state, "amazon"), "amazon")
	assert_true(MapTable.can_select(defs, s.state, "amazon"))
	assert_false(MapTable.can_select(defs, s.state, "unknown"))
	assert_null(MapTable.row(defs, s.state, "unknown"))


func test_offline_result_reports_tube_stems() -> void:
	var r: Simulation.OfflineResult = Simulation.OfflineResult.new()
	assert_eq(r.tube_stems, -1, "unbekannt, bis die Sitzung rechnet")


# --- Raumtüren (alle Räume) ---------------------------------------------------------------


func _stand_at_door(s: GameSession, door: DefsBase.DoorDef) -> void:
	var c: Vector2 = RoomDoors.rect(door).get_center()
	var me: PlayerState = s.state.host()
	me.x = c.x
	me.z = c.y


func test_every_closed_room_door_unlocks_with_e() -> void:
	var checked: int = 0
	for door: DefsBase.DoorDef in defs.base.doors:
		for closed_id: String in [door.room_a, door.room_b]:
			var open_id: String = door.room_b if closed_id == door.room_a else door.room_a
			var room: DefsBase.RoomDef = defs.base.room(closed_id)
			var s: GameSession = _session()
			s.state.base.rooms = PackedStringArray([open_id])
			s.state.base.rooms.append_array(room.requires)
			s.state.capital = room.price + 1.0
			_stand_at_door(s, door)
			var t: Interaction.Target = _target(door.id)
			var p: Interaction.Prompt = _prompt(s, t)
			assert_eq(
				p.action, Interaction.Action.ROOM_UNLOCK, "Tür %s -> %s" % [door.id, closed_id]
			)
			assert_eq(p.name_key, room.name_key)
			assert_eq(p.money, room.price)
			var r: CommandResult = s.apply(GameCommand.room_unlock(closed_id))
			assert_true(r.ok, "freigeschaltet: %s" % closed_id)
			assert_true(s.state.base.rooms.has(closed_id))
			assert_eq(_prompt(s, t).action, Interaction.Action.INFO, "offen: nur Name")
			checked += 1
	assert_gt(checked, 7, "alle Türen beider Richtungen geprüft")


func test_closed_room_door_refuses_without_money_or_prerequisite() -> void:
	var door: DefsBase.DoorDef = RoomDoors.find(defs.base, "door_b_casino")
	var s: GameSession = _session()
	s.state.base.rooms = PackedStringArray(["hall_a", "hall_b"])
	s.state.capital = 1.0
	_stand_at_door(s, door)
	assert_false(s.apply(GameCommand.room_unlock("casino")).ok, "ohne Geld")
	assert_eq(s.apply(GameCommand.room_unlock("casino")).reason, BaseRooms.TOO_EXPENSIVE)
	var far: DefsBase.DoorDef = RoomDoors.find(defs.base, "door_rack_great")
	var s2: GameSession = _session()
	s2.state.base.rooms = PackedStringArray(["hall_a", "hall_b", "rack"])
	s2.state.capital = 1.0e9
	var r: CommandResult = s2.apply(GameCommand.room_unlock("great_hall"))
	assert_eq(r.reason, BaseRooms.REQUIRES_ROOM, "Großhalle braucht auch das Labor")
	assert_not_null(far)
	assert_null(RoomDoors.closed_room(defs.base, s2.state, RoomDoors.find(defs.base, "door_a_b")))


func test_room_door_notice_keys_exist() -> void:
	for why: String in [
		BaseRooms.TOO_EXPENSIVE,
		BaseRooms.REQUIRES_ROOM,
		BaseRooms.ALREADY_OPEN,
		BaseRooms.NO_SUCH_ROOM
	]:
		var key: String = "ROOM_NOTICE_" + why.to_upper()
		assert_ne(tr(key), key, "Meldung %s" % key)

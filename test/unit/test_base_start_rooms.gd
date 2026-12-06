extends GutTest
## Starträume der Basis (Eingangsflur, Annahme, Werkstatt, Gym) und Fensterbilder: Daten, Lage der
## festen Teile, Türen, Raum-Looks, Spawn im Flur, Wahl des Panoramas nach Tageszeit und Wetter.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func test_four_start_rooms_are_free_open_and_styled() -> void:
	assert_eq(defs.errors.size(), 0, str(defs.errors))
	for id: String in BaseState.START_ROOMS:
		var r: DefsBase.RoomDef = defs.base.room(id)
		assert_not_null(r, id)
		assert_eq(r.price, 0.0, id)
		assert_eq(r.look, id, id)
		assert_true(DefsBase.LOOKS.has(r.look), id)
	assert_eq(defs.base.start_room, "foyer")
	assert_eq(defs.base.hand_room_def().id, "workshop")
	assert_eq(defs.base.room("hall_a").look, "", "Maschinenhalle bleibt im Kit")
	assert_gt(defs.base.room("hall_a").price, 0.0)


func test_stations_stand_in_their_rooms() -> void:
	var want: Dictionary[String, String] = {
		"teleporter": "foyer",
		"map_table": "foyer",
		"chute": "intake",
		"tool_stand": "workshop",
		"gym": "gym",
	}
	for id: String in want:
		assert_eq(BaseLayout.room_of(defs.base, id).id, want[id], id)


func test_start_rooms_are_connected_by_doors_and_hall_is_gated() -> void:
	var open: PackedStringArray = BaseState.START_ROOMS.duplicate()
	var reached: PackedStringArray = ["foyer"]
	var grew: bool = true
	while grew:
		grew = false
		for o: DefsBase.DoorDef in defs.base.doors:
			if not BaseRooms.door_open(o, open):
				continue
			if reached.has(o.room_a) != reached.has(o.room_b):
				reached.append(o.room_b if reached.has(o.room_a) else o.room_a)
				grew = true
	for id: String in BaseState.START_ROOMS:
		assert_true(reached.has(id), "%s vom Flur erreichbar" % id)
	assert_false(reached.has("hall_a"), "Maschinenhalle ist zu")
	var door: DefsBase.DoorDef = RoomDoors.find(defs.base, "door_workshop_a")
	assert_not_null(door)
	assert_false(BaseRooms.door_open(door, open))


func test_spawn_is_in_the_foyer_and_other_start_rooms_count() -> void:
	var rooms: PackedStringArray = BaseState.START_ROOMS
	var c: Vector2 = BaseLayout.station_room_center(defs.base, "teleporter")
	assert_true(BaseRooms.spawn_ok(defs.base, rooms, c, 1.0))
	assert_false(BaseRooms.spawn_ok(defs.base, ["foyer"], Vector2(20.0, 20.0), 1.0), "Werkstatt zu")
	assert_false(BaseRooms.spawn_ok(defs.base, rooms, Vector2(-10.0, -10.0), 1.0), "Halle A zu")


func test_window_panorama_follows_time_and_weather() -> void:
	var look: SkyLook = SkyLook.new()
	look.solar = 0.3
	look.day = 1.0
	assert_eq(WindowPanorama.dominant(WindowPanorama.weights(look)), WindowPanorama.MORNING)
	look.solar = 0.8
	assert_eq(WindowPanorama.dominant(WindowPanorama.weights(look)), WindowPanorama.EVENING)
	look.storm = 1.0
	look.rain = 1.0
	var w: PackedFloat32Array = WindowPanorama.weights(look)
	assert_eq(WindowPanorama.dominant(w), WindowPanorama.STORM)
	assert_almost_eq(w[0] + w[1] + w[2], 1.0, 0.001)
	assert_eq(WindowPanorama.dominant(WindowPanorama.weights(null)), WindowPanorama.MORNING)
	look.storm = 0.0
	look.rain = 0.0
	look.day = 0.0
	assert_almost_eq(WindowPanorama.brightness(look), WindowPanorama.NIGHT_FLOOR, 0.001)


func test_window_textures_exist() -> void:
	for f: String in WindowPanorama.FILES:
		assert_true(ResourceLoader.exists("res://assets/textures/fenster/%s.png" % f), f)


func test_every_start_room_has_a_big_window_with_free_outside_space() -> void:
	for id: String in BaseState.START_ROOMS:
		var r: DefsBase.RoomDef = defs.base.room(id)
		var wins: Array[Dictionary] = RoomProps.windows(
			r.look, BaseRoomsView.room_rect(r), float(r.height_cm) * 0.01
		)
		assert_gt(wins.size(), 0, "%s hat ein Fenster" % id)
		for w: Dictionary in wins:
			assert_gte(w["w"] as float, 4.0, "%s: breites Fenster" % id)
			assert_between(w["free"] as float, 5.0, 15.0, "%s: freier Außenraum" % id)


func test_room_heights_leave_room_for_a_floor_above() -> void:
	for id: String in BaseState.START_ROOMS:
		assert_gte(defs.base.room(id).height_cm, 340, "%s: Geschosshöhe für Treppen" % id)

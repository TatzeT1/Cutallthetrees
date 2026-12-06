extends GutTest
## Eigene Markierungen der großen Karte (M6 Teil 4): Core-Liste, Grenzen, Spielstand-JSON,
## Befehle `map_mark`/`map_unmark` über [GameSession.apply] (R2) im geteilten Konzernzustand (R4).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	return GameSession.new(defs, GameState.new_game(defs), 5)


func _wire(cmd: Dictionary) -> Dictionary:
	var back: Variant = JSON.parse_string(JSON.stringify(cmd))
	assert_eq(typeof(back), TYPE_DICTIONARY)
	return back


func test_add_remove_and_limits() -> void:
	var m: MapMarkers = MapMarkers.new()
	assert_true(m.is_empty())
	var why: Array[String] = [""]
	assert_eq(m.add("pin", 10.0, 20.0, "p1"), 1)
	assert_eq(m.add("cut", 30.0, 20.0, "p1"), 2)
	assert_eq(m.add("nope", 0.0, 0.0, "p1", why), -1)
	assert_eq(why[0], MapMarkers.BAD_KIND)
	assert_eq(m.add("pin", 10.5, 20.5, "p1", why), -1, "zu dicht an einer Marke")
	assert_eq(why[0], MapMarkers.TOO_CLOSE)
	assert_eq(m.add("pin", 9000.0, 0.0, "p1", why), -1)
	assert_eq(why[0], MapMarkers.OUTSIDE)
	assert_eq(m.add("pin", NAN, 0.0, "p1", why), -1)
	assert_eq(m.count(), 2)
	assert_eq(m.nearest(Vector2(11.0, 19.0), 5.0).id, 1)
	assert_null(m.nearest(Vector2(500.0, 500.0), 5.0))
	assert_true(m.remove(1))
	assert_false(m.remove(1))
	assert_eq(m.add("stock", 10.0, 20.0, "p2"), 3, "IDs werden nicht wiederverwendet")
	for i: int in MapMarkers.MAX_MARKERS:
		m.add("build", float(-4000 + i * 10), 1000.0, "p1")
	assert_eq(m.count(), MapMarkers.MAX_MARKERS)
	assert_eq(m.add("pin", -3000.0, -3000.0, "p1", why), -1)
	assert_eq(why[0], MapMarkers.FULL)


func test_json_roundtrip_and_tolerant_reading() -> void:
	var m: MapMarkers = MapMarkers.new()
	assert_eq(m.to_dict(), {}, "leer: kein Block im Spielstand")
	m.add("avoid", 12.34, -56.78, "p-host")
	m.add("pin", -300.0, 400.0, "p-zwei")
	m.remove(1)
	var back: MapMarkers = MapMarkers.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_eq(back.next_id, m.next_id)
	assert_eq(back.count(), 1)
	assert_eq(back.all()[0].id, 2)
	assert_eq(back.all()[0].owner, "p-zwei")
	assert_eq(back.all()[0].pos(), Vector2(-300.0, 400.0))
	var bad: MapMarkers = (
		MapMarkers
		. from_dict(
			{
				"next_id": 4,
				"list":
				[
					[1, "pin", 100, 200, "a"],
					[2, "kaputt", 1, 2, "a"],
					[3, "cut", "x", 2, "a"],
					[4, "cut", 99999999999, 2, "a"],
					"quatsch",
					[5, "cut", 5],
				]
			}
		)
	)
	assert_eq(bad.count(), 1, "nur die gültige Zeile bleibt")
	assert_eq(MapMarkers.from_dict("quatsch").count(), 0)
	assert_eq(MapMarkers.from_dict(null).next_id, 1)


func test_commands_roundtrip_apply_and_save() -> void:
	var s: GameSession = _session()
	var empty_digest: String = s.state.digest()
	var set_cmd: Dictionary = GameCommand.map_mark("build", 150.0, -80.0)
	assert_eq(GameCommand.check(_wire(set_cmd)), "")
	var r: CommandResult = s.apply(_wire(set_cmd))
	assert_true(r.ok, r.reason)
	assert_eq(r.number("id"), 1.0)
	assert_ne(s.state.digest(), empty_digest, "Marken sind im Zustands-Hash")
	var dup: CommandResult = s.apply(_wire(set_cmd))
	assert_false(dup.ok)
	assert_eq(dup.reason, MapMarkers.TOO_CLOSE)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict()))
	var back: GameState = GameState.from_dict(saved)
	back.sanitize(defs)
	assert_eq(back.digest(), s.state.digest(), "Rundlauf bitgleich")
	assert_eq(back.progress.markers.count(), 1)
	assert_true(s.apply(_wire(GameCommand.map_unmark(1))).ok)
	assert_eq(s.state.progress.markers.count(), 0)
	var gone: CommandResult = s.apply(GameCommand.map_unmark(1))
	assert_false(gone.ok)
	assert_eq(gone.reason, MapMarkers.UNKNOWN)


func test_bad_commands_are_rejected_by_the_form_check() -> void:
	assert_ne(GameCommand.check(GameCommand.make(GameCommand.MAP_MARK, {"x": 1.0, "z": 2.0})), "")
	assert_ne(GameCommand.check(GameCommand.map_mark("pin", INF, 2.0)), "")
	assert_ne(GameCommand.check(GameCommand.make(GameCommand.MAP_UNMARK, {"id": -3})), "")
	var s: GameSession = _session()
	assert_false(s.apply(GameCommand.map_mark("kaputt", 1.0, 1.0)).ok)
	assert_false(s.apply(GameCommand.map_mark("pin", 99999.0, 1.0)).ok)


func test_markers_are_shared_by_all_players_and_replay_equal() -> void:
	var a: GameSession = _session()
	var b: GameSession = _session()
	var join: Dictionary = GameCommand.join("Zweite")
	join["player"] = "p-zwei"
	var list: Array[Dictionary] = [
		join,
		GameCommand.map_mark("pin", 10.0, 10.0),
		GameCommand.map_mark("avoid", 60.0, 10.0),
		GameCommand.map_unmark(1),
	]
	list[2]["player"] = "p-zwei"
	list[3]["player"] = "p-zwei"
	for i: int in list.size():
		list[i]["seq"] = i + 1
		assert_true(a.apply(list[i].duplicate(true)).ok, str(list[i]["type"]))
		assert_true(b.apply(_wire(list[i])).ok)
	assert_eq(a.state.digest(), b.state.digest(), "Wiederholung ergibt denselben Hash")
	assert_eq(a.state.progress.markers.count(), 1)
	assert_eq(a.state.progress.markers.all()[0].owner, "p-zwei", "Marke des Kollegen bleibt")
	assert_null(a.state.progress.markers.get_marker(1), "der Kollege löschte die Marke des Hosts")

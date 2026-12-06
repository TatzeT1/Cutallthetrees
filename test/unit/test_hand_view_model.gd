extends GutTest
## Leiter-Zeilen, Richtplätze und Hinweise der Hand-Stationen (Paket B10).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = true


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e9
	st.refinement_level = 1
	return GameSession.new(defs, st, 7)


func test_ladder_rows_follow_state() -> void:
	var s: GameSession = _session()
	var rows: Array[HandLadder.Row] = HandLadder.rows(defs, s.state)
	assert_eq(rows.size(), defs.base.hand.stations.size())
	assert_eq(rows[0].id, "saw_bench")
	assert_true(rows[0].current)
	assert_eq(rows[0].state, HandStations.ROW_AVAILABLE)
	assert_eq(rows[0].how_key, "LADDER_HOW_BUY")
	assert_eq(rows[0].price, defs.base.hand.station("saw_bench").price)
	assert_eq(HandLadder.auto_count(defs, s.state), 0)
	var at: Vector2i = HandSpots.suggest(s, "saw_bench")
	assert_ne(at, HandSpots.NONE)
	assert_true(s.apply(GameCommand.station_place("saw_bench", at.x, at.y)).ok)
	rows = HandLadder.rows(defs, s.state)
	assert_eq(rows[0].state, HandStations.ROW_OWNED)
	assert_eq(rows[0].how_key, "LADDER_HOW_UPGRADE")
	assert_eq(rows[0].price, defs.base.hand.station("saw_bench").upgrade_price)
	var cur: int = 0
	for r: HandLadder.Row in rows:
		cur += 1 if r.current else 0
	assert_eq(cur, 1, "genau eine aktuelle Zeile")


func test_spots_lie_in_room_and_are_distinct() -> void:
	var s: GameSession = _session()
	var room: DefsBase.RoomDef = defs.base.room(defs.base.start_room)
	var seen: Dictionary[Vector2i, bool] = {}
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		var at: Vector2i = HandSpots.suggest(s, sd.id)
		assert_ne(at, HandSpots.NONE, sd.id)
		var size: Vector2i = defs.factory3.part(sd.machine).size
		assert_true(room.rect.encloses(Rect2i(at, size)), "%s im Raum" % sd.id)
		assert_false(seen.has(at), "Richtplätze verschieden")
		seen[at] = true
	assert_eq(HandSpots.suggest(s, "gibt_es_nicht"), HandSpots.NONE)


func test_center_world_is_base_frame_and_in_reach_there() -> void:
	var s: GameSession = _session()
	var at: Vector2i = HandSpots.suggest(s, "saw_bench")
	assert_true(s.apply(GameCommand.station_place("saw_bench", at.x, at.y)).ok)
	var sd: DefsHandStations.StationDef = defs.base.hand.station("saw_bench")
	var rec: Dictionary = HandStations.record(s.state, "saw_bench")
	var c: Vector2 = HandStations.center_world(defs, rec, sd)
	var half: Vector2 = BaseLayout.room_size_m(defs.base) * 0.5
	assert_lt(absf(c.x), half.x, "x im Raum (Basis-Koordinaten)")
	assert_lt(absf(c.y), half.y, "z im Raum")
	var p: PlayerState = s.state.host()
	p.x = c.x
	p.z = c.y + 2.5
	assert_true(HandStations.near(defs, rec, sd, p))
	p.z = c.y + 30.0
	assert_false(HandStations.near(defs, rec, sd, p))


func test_prompts_buy_work_upgrade_auto() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var spot: Interaction.Target = Interaction.Target.of(Interaction.Kind.HAND_SPOT, 3.0)
	spot.id = "saw_bench"
	spot.at = Vector2(HandSpots.suggest(s, "saw_bench"))
	var pr: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, p, spot)
	assert_eq(pr.action, Interaction.Action.HAND_BUY)
	assert_eq(pr.cap, Interaction.CAP_E)
	assert_eq(pr.money, defs.base.hand.station("saw_bench").price)
	var cmd: Dictionary = Interaction.command(pr, spot)
	assert_eq(str(cmd["type"]), GameCommand.STATION_PLACE)
	assert_true(s.apply(cmd).ok)
	var st: Interaction.Target = Interaction.Target.of(Interaction.Kind.HAND_STATION, 2.0)
	st.id = "saw_bench"
	pr = Interaction.resolve(defs, s.eco, s.concession(), s.state, p, st)
	assert_eq(pr.action, Interaction.Action.HAND_WORK)
	assert_eq(pr.alt_action, Interaction.Action.HAND_UPGRADE)
	var alt: Dictionary = Interaction.alt_command(pr, st)
	assert_eq(str(alt["type"]), GameCommand.STATION_UPGRADE)
	# Richtplatz einer gekauften Station: kein Kauf-Hinweis mehr.
	pr = Interaction.resolve(defs, s.eco, s.concession(), s.state, p, spot)
	assert_eq(pr.action, Interaction.Action.NONE)
	var rec: Dictionary = HandStations.record(s.state, "saw_bench")
	rec["auto"] = 1
	pr = Interaction.resolve(defs, s.eco, s.concession(), s.state, p, st)
	assert_eq(pr.action, Interaction.Action.INFO)
	assert_eq(pr.status_key, "HAND_STATUS_AUTO")

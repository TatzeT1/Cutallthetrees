extends GutTest
## Zustands-Blöcke (Paket B2, `docs/PLAN_BASIS.md` 3.10): Firma ([CompanyState]), Basis
## ([BaseState]) und Welt-Läufe ([WorldRun]) in [GameState]: Durchreichen unter den alten Namen,
## Spielstand-Layout v10, Rundlauf mit gleichem Digest, Toleranz, Bereinigung, Lauf-Offset.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _filled() -> GameState:
	var s: GameState = GameState.new_game(defs)
	s.capital = 1234.5
	s.total_earned = 99999.25
	s.felled = 4096.0
	s.bought = {"p1": 12, "p2": 3}
	s.produced = {"p2": 1.5}
	s.last_saved_unix = 1.0e9
	var run: WorldRun = s.run()
	run.run = 3
	run.run_base_felled = 1000.0
	run.intakes = [{"id": 1, "x": 120, "z": -40, "level": 2}]
	run.inspector_x = 12.5
	run.inspector_count = 4
	s.base.stage = 2
	s.base.rooms = PackedStringArray(["hall_a", "hall_b"])
	s.base.tube = Tube.from_dict(
		{"buffer": [40, 41], "rate_level": 1, "acc_stems": 3000, "carry": 120}
	)
	s.base.hand = {"saw": {"done": 7}}
	s.host().x = 5.0
	return s


func _roundtrip(s: GameState) -> GameState:
	var text: String = SaveCodec.serialize(s, 1.0e9)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, 1.0e9)
	assert_true(r.ok, r.error)
	return r.state


func test_new_game_has_the_blocks() -> void:
	var s: GameState = GameState.new_game(defs)
	assert_eq(s.active_world, "amazon")
	assert_eq(s.world_ids(), PackedStringArray(["amazon"]))
	assert_eq(s.run().id, "amazon")
	assert_eq(s.run().run, 1)
	assert_eq(s.run().run_base_felled, 0.0)
	assert_eq(s.run().seed_value, ForestState.DEFAULT_SEED)
	assert_eq(s.base.stage, BaseState.START_STAGE)
	assert_eq(s.base.rooms, PackedStringArray([BaseState.START_ROOM]))
	assert_null(s.base.works)
	assert_eq(s.host().loc, PlayerState.LOC_BASE, "Spielstart in der Basis")


func test_old_names_pass_through_to_the_blocks() -> void:
	var s: GameState = GameState.new_game(defs)
	s.capital = 5.0
	assert_eq(s.company.capital, 5.0)
	s.company.total_earned = 7.0
	assert_eq(s.total_earned, 7.0)
	s.felled = 11.0
	assert_eq(s.worlds["amazon"].felled, 11.0)
	s.bought["p1"] = 2
	assert_eq(s.worlds["amazon"].bought["p1"], 2, "Wörterbuch ist dasselbe Objekt")
	s.concession_expansions = 1
	assert_eq(s.run().expansions, 1)
	s.world_seed = 42
	assert_eq(s.run().seed_value, 42)
	assert_same(s.progress.piles, s.run().piles, "Polter gehören zum Welt-Lauf")
	assert_same(s.progress.hr, s.run().hr)
	var works: FactoryWorks = FactoryWorks.new(defs.factory3)
	s.works = works
	assert_same(s.base.works, works)
	assert_same(s.vehicles, s.company.vehicles)


func test_replacing_progress_rebinds_the_run() -> void:
	var s: GameState = GameState.new_game(defs)
	var fresh: ProgressState = ProgressState.new()
	s.progress = fresh
	assert_same(fresh.run, s.run())
	assert_same(s.progress.piles, s.run().piles)


func test_layout_of_the_save_blocks() -> void:
	var d: Dictionary = _filled().to_dict()
	for k: String in [
		"version", "last_saved_unix", "host_player", "company", "players", "base", "worlds", "sim"
	]:
		assert_true(d.has(k), "oberste Ebene: %s" % k)
	var aw: String = d["active_world"]
	assert_eq(aw, "amazon")
	var ver: int = d["version"]
	assert_eq(ver, 11)
	var co: Dictionary = d["company"]
	for k: String in [
		"capital",
		"total_earned",
		"play_time_s",
		"clicks",
		"tool_level",
		"upgrades",
		"landmark_times",
		"report",
		"finale",
		"counters",
		"progress",
		"fleet",
		"vehicles",
		"sky",
		"bourse"
	]:
		assert_true(co.has(k), "company.%s" % k)
	for k: String in [
		"bought", "produced", "felled", "hand_felled", "haul", "intakes", "inspector_at"
	]:
		assert_false(co.has(k), "company.%s gehört in die Welt" % k)
	var run: Dictionary = (d["worlds"] as Dictionary)["amazon"]
	for k: String in [
		"run",
		"run_base_felled",
		"felled",
		"seed",
		"bought",
		"produced",
		"hand_felled",
		"piles",
		"haul",
		"intakes",
		"inspector_at",
		"hand_logs",
		"terrain_edits"
	]:
		assert_true(run.has(k), "worlds.amazon.%s" % k)
	var base: Dictionary = d["base"]
	for k: String in ["stage", "rooms", "tube", "hand"]:
		assert_true(base.has(k), "base.%s" % k)
	assert_false(base.has("factory"), "ohne Werk kein Werks-Block")
	var sim: Dictionary = d["sim"]
	for k: String in ["tick", "event_seq", "rng_seed", "rng_state", "next_vehicle"]:
		assert_true(sim.has(k), "sim.%s" % k)
	var pl: Dictionary = (d["players"] as Dictionary)["p-host"]
	var loc: String = pl["loc"]
	assert_eq(loc, "base")


func test_roundtrip_keeps_every_block_and_the_digest() -> void:
	var s: GameState = _filled()
	var back: GameState = _roundtrip(s)
	assert_eq(back.digest(), s.digest(), "Rundlauf: gleicher Digest")
	assert_eq(back.capital, s.capital)
	assert_eq(back.felled, s.felled)
	assert_eq(back.bought, s.bought)
	assert_eq(back.run().run, 3)
	assert_eq(back.run().run_base_felled, 1000.0)
	assert_eq(back.run().intakes, s.run().intakes)
	assert_eq(back.run().inspector_x, 12.5)
	assert_eq(back.base.stage, 2)
	assert_eq(back.base.rooms, PackedStringArray(["hall_a", "hall_b"]))
	assert_eq(back.base.tube.to_dict(), s.base.tube.to_dict())
	assert_eq(back.base.tube.lot_count(), 2)
	assert_eq(back.base.hand, s.base.hand)
	assert_eq(back.active_world, "amazon")
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(s.to_dict()))


func test_roundtrip_of_two_worlds() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var w: Dictionary = (raw["worlds"] as Array)[1]
	w["active"] = true
	w["scene"] = "res://scenes/main.tscn"
	w["terrain"] = "res://assets/terrain/map1/"
	var two: Defs = Defs.from_dict(raw)
	assert_true(two.is_valid(), str(two.errors))
	var s: GameState = GameState.new_game(two)
	var winter: WorldRun = s.unlock_world(two, "winter")
	assert_not_null(winter)
	assert_eq(s.unlock_world(two, "winter"), winter, "zweites Freischalten: derselbe Lauf")
	assert_null(s.unlock_world(two, "gibtsnicht"))
	winter.felled = 777.0
	winter.bought = {"p1": 4}
	s.felled = 55.0
	assert_eq(s.world_ids(), PackedStringArray(["amazon", "winter"]))
	var back: GameState = SaveCodec.deserialize(SaveCodec.serialize(s, 1.0e9), two, 1.0e9).state
	assert_eq(back.digest(), s.digest())
	assert_eq(back.world_run("winter").felled, 777.0)
	assert_eq(back.world_run("winter").seed_value, two.get_world("winter").seed_value)
	assert_eq(back.felled, 55.0, "aktive Welt bleibt der Amazonas")
	assert_true(back.activate_world("winter"))
	assert_eq(back.felled, 777.0, "Durchreichen zeigen auf die Welt Nordwald")
	assert_eq(back.bought, {"p1": 4})
	assert_eq(back.progress.run, back.world_run("winter"), "Polter folgen der aktiven Welt")
	assert_false(back.activate_world("gibtsnicht"))
	assert_eq(back.active_world, "winter")


func test_digest_ignores_bodies_but_not_the_place() -> void:
	var s: GameState = _filled()
	var d0: String = s.digest()
	s.host().x = 99.0
	s.host().z = -3.0
	s.host().yaw = 1.0
	s.host().base_pos = PackedFloat64Array([1.0, 2.0, 3.0])
	s.host().world_pos["amazon"] = PackedFloat64Array([4.0, 5.0, 6.0])
	assert_eq(s.digest(), d0, "Körper und gemerkte Lage zählen nicht")
	s.host().loc = PlayerState.world_loc("amazon")
	assert_ne(s.digest(), d0, "der Ort schon")


func test_from_dict_tolerates_garbage_blocks() -> void:
	var s: GameState = (
		GameState
		. from_dict(
			{
				"company": "x",
				"base": {"stage": "hoch", "rooms": [3, "", "a", "a"], "tube": 5, "hand": []},
				"worlds": {"ok": {"run": -4, "felled": "x", "intakes": "kaputt"}, "böse id!": {}},
				"active_world": "gibtsnicht",
				"players": {"p1": {"loc": "mars", "base_pos": [1, "x"], "world_pos": {"a": [1]}}},
			}
		)
	)
	assert_eq(s.capital, 0.0)
	assert_eq(s.base.stage, 1)
	assert_eq(s.base.rooms, PackedStringArray(["a"]))
	assert_eq(s.base.tube.to_dict(), Tube.new().to_dict())
	assert_eq(s.world_ids(), PackedStringArray(["ok"]))
	assert_eq(s.active_world, "ok", "unbekannte aktive Welt: erste vorhandene")
	assert_eq(s.run().run, 1)
	assert_eq(s.run().felled, 0.0)
	assert_eq(s.run().intakes.size(), 0)
	assert_eq(s.player("p1").loc, PlayerState.LOC_BASE, "kaputter Ort: Basis")
	assert_true(s.player("p1").base_pos.is_empty())
	assert_true(s.player("p1").world_pos.is_empty())
	var empty: GameState = GameState.from_dict({})
	assert_eq(empty.world_ids(), PackedStringArray(["amazon"]), "ohne Welten: Standard-Lauf")
	assert_eq(empty.active_world, "amazon")


func test_sanitize_drops_unknown_and_locked_worlds_and_fixes_places() -> void:
	var s: GameState = GameState.new_game(defs)
	s.worlds["winter"] = WorldRun.create("winter")
	s.worlds["gibtsnicht"] = WorldRun.create("gibtsnicht")
	s.host().loc = PlayerState.world_loc("winter")
	s.host().world_pos["winter"] = PackedFloat64Array([1.0, 2.0, 3.0])
	s.felled = 1.0e13
	s.run().run_base_felled = 2.0e13
	s.bought["alt"] = 1
	s.sanitize(defs)
	assert_eq(
		s.world_ids(), PackedStringArray(["amazon"]), "gesperrte und unbekannte Welten fallen weg"
	)
	assert_eq(s.host().loc, PlayerState.LOC_BASE, "Ort in gesperrter Welt: Basis")
	assert_true(s.host().world_pos.is_empty())
	assert_eq(s.felled, defs.target_trees, "nicht mehr als das Ziel der Welt")
	assert_eq(s.run().run_base_felled, s.felled, "Lauf-Offset nie über dem Zähler")
	assert_false(s.bought.has("alt"))
	var only: GameState = GameState.new_game(defs)
	only.worlds.clear()
	only.sanitize(defs)
	assert_eq(only.world_ids(), PackedStringArray(["amazon"]), "mindestens der Standard-Lauf")


func test_run_offset_restarts_the_front_of_the_concession() -> void:
	var s: GameState = GameState.new_game(defs)
	var conc: Concession = Concession.for_state(defs, s)
	s.felled = 20000.0
	var first: float = conc.world_felled(s.felled)
	assert_gt(first, 0.0)
	assert_eq(conc.offset, 0.0, "erster Lauf: kein Versatz")
	s.run().run_base_felled = s.felled
	var conc2: Concession = Concession.for_state(defs, s)
	assert_gt(conc2.offset, 0.0)
	assert_eq(conc2.world_felled(s.felled), 0.0, "neue Konzession beginnt bei null")
	assert_eq(s.run().felled_in_run(), 0.0)
	s.felled = 30000.0
	assert_gt(conc2.world_felled(s.felled), 0.0)
	assert_gt(s.run().felled_in_run(), 0.0)
	assert_true(conc2.apply_run(0.0), "Offset geändert")
	assert_false(conc2.apply_run(0.0), "gleicher Offset: keine Änderung")
	assert_eq(conc2.offset, 0.0)
	assert_gt(conc2.urwald_cap(), 0.0)


func test_economy_and_session_follow_the_run_offset() -> void:
	var s: GameState = GameState.new_game(defs)
	var session: GameSession = GameSession.new(defs, s, 3)
	s.felled = 50000.0
	var before: float = session.eco.concession(s).world_felled(s.felled)
	assert_gt(before, 0.0)
	s.run().run_base_felled = 50000.0
	assert_eq(session.eco.concession(s).world_felled(s.felled), 0.0)
	assert_eq(session.concession().world_felled(s.felled), 0.0)
	assert_same(session.concession(), session.concession(), "zwischengespeichert")


func test_base_block_factory_roundtrip_and_empty_works() -> void:
	var b: BaseState = BaseState.new()
	assert_true(b.factory_block().is_empty())
	assert_false(b.to_dict().has("factory"))
	b.works = FactoryWorks.new(defs.factory3)
	assert_true(b.factory_block().is_empty(), "leeres Werk steht nicht im Spielstand")
	b.works = null
	b.factory_raw = {"spent": 5.0}
	assert_eq(b.factory_block(), {"spent": 5.0}, "geladener Block bleibt bis zur Bereinigung")
	var back: BaseState = BaseState.from_dict(b.to_dict())
	assert_eq(back.factory_raw, {"spent": 5.0})


func test_company_state_roundtrip_and_defaults() -> void:
	var c: CompanyState = CompanyState.new()
	c.capital = 3.5
	c.clicks = 9
	c.upgrades = {"x": true}
	c.landmark_times = {"a": 12.5}
	c.fleet_owned = PackedStringArray(["pickup"])
	c.report_quarter = 4
	var back: CompanyState = CompanyState.from_dict(c.to_dict())
	assert_eq(back.capital, 3.5)
	assert_eq(back.clicks, 9)
	assert_eq(back.upgrades, c.upgrades)
	assert_eq(back.landmark_times, c.landmark_times)
	assert_eq(back.fleet_owned, c.fleet_owned)
	assert_eq(back.report_quarter, 4)
	assert_eq(back.vehicle_ids(), PackedStringArray())
	var none: CompanyState = CompanyState.from_dict({})
	assert_eq(none.report_quarter, -1, "kein Berichtsblock: nicht eingerichtet")
	assert_eq(none.finale_start_s, -1.0)


func test_missing_company_timers_keep_the_start_values() -> void:
	var s: GameState = GameState.new_game(defs)
	var d: Dictionary = JSON.parse_string(SaveCodec.serialize(s, 1.0e9))
	(d["company"] as Dictionary).erase("inspector_next_s")
	(d["company"] as Dictionary).erase("resistance_next_s")
	var r: SaveCodec.DecodeResult = SaveCodec.decode(d, defs, 1.0e9)
	assert_true(r.ok, r.error)
	assert_eq(r.state.inspector_next_s, defs.inspector.interval_min_s)
	assert_eq(r.state.resistance_next_s, defs.resistance.first_after_s)


func test_world_run_roundtrip_is_tolerant() -> void:
	var w: WorldRun = WorldRun.create("amazon", 5)
	w.run = 2
	w.felled = 10.5
	w.bought = {"p1": 3}
	w.intakes = [{"id": 1}]
	var back: WorldRun = WorldRun.from_dict("amazon", w.to_dict())
	assert_eq(back.run, 2)
	assert_eq(back.felled, 10.5)
	assert_eq(back.seed_value, 5)
	assert_eq(back.bought, {"p1": 3})
	assert_eq(back.intakes, [{"id": 1}])
	var junk: WorldRun = WorldRun.from_dict("x", "kaputt")
	assert_eq(junk.id, "x")
	assert_eq(junk.run, 1)
	var many: Array = []
	for i: int in 100:
		many.append({"id": i})
	var capped: WorldRun = WorldRun.from_dict("x", {"intakes": many})
	assert_eq(capped.intakes.size(), WorldRun.MAX_INTAKES)

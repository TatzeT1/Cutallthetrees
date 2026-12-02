extends GutTest
## Endlos nach dem Abspann (FORTSCHRITT 7.6): Befehl „Weiterwirtschaften“, Titel, Erfolge,
## Rekorde, Endlos-Upgrades, Spielstand (v7 ohne Versionssprung) und Migration alter Stände.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _done_state() -> GameState:
	var st: GameState = GameState.new_game(defs)
	st.felled = defs.target_trees
	st.capital = 1.0e18
	return st


func _session(st: GameState) -> GameSession:
	return GameSession.new(defs, st, 5)


func test_defs_have_endless_data() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	var x: DefsEndless.EndlessDef = defs.progress.endless
	assert_true(x.enabled)
	assert_gt(x.titles.size(), 3)
	assert_gt(x.achievements.size(), 3)
	assert_not_null(x.achievement("endless_x2"))
	assert_null(x.achievement("nope"))
	assert_gt(x.upgrade_growth, 1.0)


func test_finished_blocks_until_continue() -> void:
	var s: GameSession = _session(_done_state())
	assert_true(s.is_finished(), "Abspann bei F = Ziel")
	assert_true(Endless.awaiting_choice(defs, s.state))
	assert_eq(s.sim.tick(s.state, 10.0), 0.0, "Spiel steht")
	var r: CommandResult = s.apply(GameCommand.continue_endless())
	assert_true(r.ok)
	assert_false(s.is_finished(), "nach Weiterwirtschaften läuft das Spiel")
	assert_true(s.state.progress.endless)
	assert_true(s.state.progress.credits_seen)
	var started: bool = false
	for e: Dictionary in r.events:
		if GameEvent.type_of(e) == GameEvent.ENDLESS and GameEvent.text(e, "what") == "start":
			started = true
	assert_true(started, "Ereignis")
	assert_false(s.apply(GameCommand.continue_endless()).ok, "nur einmal")


func test_continue_refused_before_the_goal() -> void:
	var st: GameState = GameState.new_game(defs)
	var s: GameSession = _session(st)
	assert_false(s.apply(GameCommand.continue_endless()).ok)
	assert_false(st.progress.endless)
	assert_false(Endless.continue_play(defs, st))


func test_counter_runs_past_the_target() -> void:
	var st: GameState = _done_state()
	var s: GameSession = _session(st)
	s.apply(GameCommand.continue_endless())
	# Der Urwald ist erschöpft (Ziel liegt darüber): nur die Plantage liefert, ihr Bestand ist reif.
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	for slot: int in Plantation.SLOTS:
		st.progress.plantation.plant(f, 0, 0, slot, "hand", 0)
	st.progress.plantation.staff = {"harvest": 12}
	st.sim_tick = 20000
	var before: float = st.felled
	s.sim.tick(st, 60.0)
	assert_gt(st.felled, before, "F läuft über das Ziel")
	assert_gt(Endless.multiple(defs, st), 1.0)
	assert_gt(st.progress.plant_world, 0.0)


func test_sanitize_keeps_overshoot_only_in_endless() -> void:
	var st: GameState = _done_state()
	st.felled = defs.target_trees * 3.0
	st.sanitize(defs)
	assert_eq(st.felled, defs.target_trees, "ohne Endlos auf das Ziel gekappt")
	st.progress.endless = true
	st.felled = defs.target_trees * 3.0
	st.sanitize(defs)
	assert_eq(st.felled, defs.target_trees * 3.0)


func test_titles_follow_the_multiple() -> void:
	var st: GameState = _done_state()
	assert_eq(Endless.title_index(defs, st), -1, "vor Endlos kein Titel")
	assert_eq(Endless.title_key(defs, st), "")
	st.progress.endless = true
	assert_eq(Endless.title_index(defs, st), 0)
	st.felled = defs.target_trees * 2.5
	assert_eq(Endless.title_index(defs, st), 1)
	st.felled = defs.target_trees * 5000.0
	assert_eq(Endless.title_index(defs, st), defs.progress.endless.titles.size() - 1)
	assert_ne(Endless.title_key(defs, st), "")


func test_achievements_collect_once() -> void:
	var st: GameState = _done_state()
	assert_true(Endless.collect_new(defs, st).is_empty(), "nur in Endlos")
	st.progress.endless = true
	st.felled = defs.target_trees * 12.0
	st.progress.endless_level = 5
	st.progress.plantation.harvested = 2000000
	st.progress.peak_rate = 2.0e9
	var got: Array[DefsEndless.AchievementDef] = Endless.collect_new(defs, st)
	assert_eq(got.size(), defs.progress.endless.achievements.size() - 1, "alle außer x100")
	assert_true(st.landmark_times.has("endless_x10"))
	assert_true(Endless.collect_new(defs, st).is_empty(), "je einmal")
	st.sanitize(defs)
	assert_true(st.landmark_times.has("endless_x10"), "Bereinigung behält Endlos-Erfolge")
	st.landmark_times["unbekannt"] = 1.0
	st.sanitize(defs)
	assert_false(st.landmark_times.has("unbekannt"))


func test_upgrades_cost_grows_and_pays_off() -> void:
	var st: GameState = _done_state()
	assert_false(Endless.buy_upgrade(defs, st), "nicht vor Endlos")
	assert_eq(Endless.yield_mult(defs, st), 1.0)
	st.progress.endless = true
	var c0: float = Endless.upgrade_cost(defs, st)
	assert_almost_eq(c0, defs.progress.endless.upgrade_base_cost, 1.0)
	var cap0: float = st.capital
	assert_true(Endless.buy_upgrade(defs, st))
	assert_almost_eq(st.capital, cap0 - c0, 1.0)
	assert_eq(st.progress.endless_level, 1)
	assert_gt(Endless.upgrade_cost(defs, st), c0, "wachsende Kosten")
	assert_almost_eq(Endless.yield_mult(defs, st), defs.progress.endless.yield_per_level, 1e-9)
	var m: Economy.Modifiers = Economy.new(defs).modifiers(st)
	assert_almost_eq(m.haul.plantation_price_mult, defs.progress.endless.yield_per_level, 1e-9)
	st.capital = 1.0
	assert_false(Endless.buy_upgrade(defs, st), "zu teuer")
	var s: GameSession = _session(_done_state())
	assert_false(s.apply(GameCommand.endless_upgrade()).ok)
	s.apply(GameCommand.continue_endless())
	assert_true(s.apply(GameCommand.endless_upgrade()).ok)


func test_records_only_rise() -> void:
	var st: GameState = _done_state()
	Endless.update_records(st, 5.0)
	assert_eq(st.progress.peak_rate, 0.0, "nur in Endlos")
	st.progress.endless = true
	Endless.update_records(st, 5.0)
	Endless.update_records(st, 3.0)
	Endless.update_records(st, INF)
	assert_eq(st.progress.peak_rate, 5.0)


func test_session_reports_achievement_events_and_records() -> void:
	var st: GameState = _done_state()
	var s: GameSession = _session(st)
	s.apply(GameCommand.continue_endless())
	st.felled = defs.target_trees * 3.0
	st.progress.endless_level = 5
	st.progress.plantation.harvested = 2000000
	st.bought["p5"] = 5
	var r: GameSession.AdvanceResult = s.advance(1.0)
	var seen: bool = false
	for e: Dictionary in r.events:
		if GameEvent.type_of(e) == GameEvent.ENDLESS and GameEvent.text(e, "id") == "endless_x2":
			seen = true
	assert_true(seen, "Erfolg gemeldet")
	assert_gt(st.progress.peak_rate, 0.0, "Rekord der Baumrate")


func test_save_round_trip_and_old_saves() -> void:
	var st: GameState = _done_state()
	st.progress.endless = true
	st.progress.credits_seen = true
	st.progress.endless_level = 7
	st.progress.peak_rate = 123.0
	st.progress.endless_since_s = 99.0
	st.progress.plant_world = 4321.5
	st.felled = defs.target_trees * 2.0
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict()))
	var back: GameState = GameState.from_dict(d)
	back.sanitize(defs)
	assert_true(back.progress.endless)
	assert_true(back.progress.credits_seen)
	assert_eq(back.progress.endless_level, 7)
	assert_eq(back.progress.peak_rate, 123.0)
	assert_eq(back.progress.endless_since_s, 99.0)
	assert_eq(back.progress.plant_world, 4321.5)
	assert_eq(back.felled, defs.target_trees * 2.0)
	assert_eq(back.version, GameState.SAVE_VERSION, "kein Versionssprung")
	# Alter Stand v7 ohne die neuen Felder: tolerant, Standardwerte.
	var old: Dictionary = JSON.parse_string(JSON.stringify(_done_state().to_dict()))
	(old["progress"] as Dictionary).erase("endless")
	(old["progress"] as Dictionary).erase("plant_world")
	(old["progress"] as Dictionary).erase("credits_seen")
	var o: GameState = GameState.from_dict(old)
	o.sanitize(defs)
	assert_false(o.progress.endless)
	assert_eq(o.progress.plant_world, 0.0)
	assert_true(o.progress.plantation.soil.is_empty())
	# Ein beendeter alter Stand zeigt den Abspann und bietet das Weiterwirtschaften an.
	assert_true(Endless.awaiting_choice(defs, o))
	# Kaputte Werte.
	var bad: Dictionary = JSON.parse_string(JSON.stringify(_done_state().to_dict()))
	bad["progress"] = {"endless": "ja", "endless_level": -4, "peak_rate": "x", "plant_world": -1}
	var b: GameState = GameState.from_dict(bad)
	assert_false(b.progress.endless)
	assert_eq(b.progress.endless_level, 0)
	assert_eq(b.progress.peak_rate, 0.0)
	assert_eq(b.progress.plant_world, 0.0)


func test_command_shapes() -> void:
	assert_eq(GameCommand.check(GameCommand.continue_endless()), "")
	assert_eq(GameCommand.check(GameCommand.endless_upgrade()), "")
	assert_true(GameCommand.TYPES.has(GameCommand.CONTINUE))
	assert_true(GameEvent.TYPES.has(GameEvent.ENDLESS))


func test_achievement_ids_list_all() -> void:
	var ids: PackedStringArray = Endless.achievement_ids(defs)
	assert_eq(ids.size(), defs.progress.endless.achievements.size())
	assert_true(ids.has("endless_x10"))


func test_session_reports_the_end_of_the_urwald_once() -> void:
	var st: GameState = GameState.new_game(defs)
	var s: GameSession = _session(st)
	st.felled = s.concession().urwald_cap()
	var count: int = 0
	for round_i: int in 3:
		var r: GameSession.AdvanceResult = s.advance(1.0)
		for e: Dictionary in r.events:
			if GameEvent.type_of(e) == GameEvent.FORESTRY:
				if GameEvent.texts(e, "keys").has(GameSession.URWALD_END_TICKER):
					count += 1
	assert_eq(count, 1, "Hinweis auf den Kreislauf genau einmal")
	assert_false(s.is_finished(), "das Ziel fehlt noch")
	assert_true(s.sim.urwald_exhausted(st))


func test_panel_helpers_next_title_and_upgrade() -> void:
	var st: GameState = _done_state()
	assert_eq(Endless.next_title_index(defs, st), -1, "ohne Endlos kein Titel")
	assert_false(Endless.can_buy_upgrade(defs, st), "ohne Endlos nicht kaufbar")
	Endless.continue_play(defs, st)
	assert_eq(Endless.next_title_index(defs, st), 1, "e1 erreicht, e2 folgt")
	st.felled = defs.target_trees * 7.0
	assert_eq(Endless.next_title_index(defs, st), 3, "bei 7-fach folgt e4 (20-fach)")
	st.felled = defs.target_trees * 5000.0
	assert_eq(Endless.next_title_index(defs, st), -1, "alle Titel erreicht")
	assert_true(Endless.can_buy_upgrade(defs, st))
	assert_almost_eq(
		Endless.next_yield_mult(defs, st), defs.progress.endless.yield_per_level, 1.0e-9
	)
	st.capital = Endless.upgrade_cost(defs, st) - 1.0
	assert_false(Endless.can_buy_upgrade(defs, st), "Kapital reicht nicht")


func test_panel_helpers_achievement_value() -> void:
	var st: GameState = _done_state()
	Endless.continue_play(defs, st)
	st.felled = defs.target_trees * 3.0
	st.progress.endless_level = 4
	st.progress.peak_rate = 123.0
	var x: DefsEndless.EndlessDef = defs.progress.endless
	assert_almost_eq(Endless.achievement_value(defs, st, x.achievement("endless_x2")), 3.0, 1e-9)
	assert_eq(Endless.achievement_value(defs, st, x.achievement("endless_lvl5")), 4.0)
	assert_eq(Endless.achievement_value(defs, st, x.achievement("endless_peak")), 123.0)
	assert_false(Endless.achieved(st, x.achievement("endless_x2")))
	Endless.collect_new(defs, st)
	assert_true(Endless.achieved(st, x.achievement("endless_x2")))

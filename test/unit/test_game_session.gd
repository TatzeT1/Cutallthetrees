extends GutTest
## GameSession: fester 10-Hz-Takt über Echtzeit, Offline beim Start, Autosave-Uhr,
## Spielende-Erkennung (genau einmal), Klicks und HUD-Kennzahlen. Fixture-Daten.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9
const NOW: float = 1_800_000_000.0

var defs: Defs


func before_each() -> void:
	defs = Fixture.minimal_defs()
	assert_eq(defs.errors, PackedStringArray(), "Fixture gültig")


func _session_with(p1: int) -> GameSession:
	var s: GameSession = GameSession.start(defs, null, NOW, 7)
	s.state.bought["p1"] = p1  # p1: 0,5 Bäume/s je Einheit, Preis 1 $
	return s


# --- Start ---------------------------------------------------------------------------------


func test_start_new_game() -> void:
	var s: GameSession = GameSession.start(defs, null, NOW, 1)
	assert_false(s.resumed)
	assert_eq(s.state.capital, defs.start_capital)
	assert_eq(s.state.felled, 0.0)
	assert_eq(s.state.last_saved_unix, NOW, "Startzeit gesetzt (keine geschenkte Offline-Zeit)")
	assert_eq(s.offline.seconds_counted, 0.0)
	assert_false(s.wants_offline_dialog())
	assert_false(s.is_finished())


func test_start_new_game_with_invalid_clock() -> void:
	var s: GameSession = GameSession.start(defs, null, NAN, 1)
	assert_eq(s.state.last_saved_unix, 0.0, "ungültige Uhr wird nicht übernommen")


func test_start_from_save_applies_offline() -> void:
	var loaded: GameState = GameState.new_game(defs)
	loaded.bought["p1"] = 2  # 1 Baum/s
	loaded.last_saved_unix = NOW - 600.0
	var s: GameSession = GameSession.start(defs, loaded, NOW, 1)
	assert_true(s.resumed)
	assert_same(s.state, loaded)
	assert_eq(s.offline.seconds_counted, 600.0)
	assert_almost_eq(s.offline.felled, 300.0, EPS, "600 s × 1 Baum/s × 50 %")
	assert_almost_eq(s.state.felled, 300.0, EPS)
	assert_eq(s.state.last_saved_unix, NOW)
	assert_true(s.wants_offline_dialog())


func test_short_absence_shows_no_dialog() -> void:
	var loaded: GameState = GameState.new_game(defs)
	loaded.last_saved_unix = NOW - 10.0
	var s: GameSession = GameSession.start(defs, loaded, NOW, 1)
	assert_true(s.resumed)
	assert_false(s.wants_offline_dialog(), "unter einer Minute kein Dialog")


func test_offline_is_capped_at_two_hours() -> void:
	var loaded: GameState = GameState.new_game(defs)
	loaded.last_saved_unix = NOW - 86400.0
	var s: GameSession = GameSession.start(defs, loaded, NOW, 1)
	assert_eq(s.offline.seconds_counted, defs.offline.max_seconds)


func test_loaded_finished_game_does_not_report_end_again() -> void:
	var loaded: GameState = GameState.new_game(defs)
	loaded.felled = defs.target_trees
	loaded.last_saved_unix = NOW
	var s: GameSession = GameSession.start(defs, loaded, NOW, 1)
	assert_true(s.is_finished())
	assert_false(
		_has(s.refresh(), GameEvent.FINISHED), "Ende wurde schon in der letzten Partie gemeldet"
	)
	assert_false(s.advance(1.0).has(GameEvent.FINISHED))


# --- Takt ----------------------------------------------------------------------------------


func test_advance_runs_whole_ticks_only() -> void:
	var s: GameSession = _session_with(2)
	var r: GameSession.AdvanceResult = s.advance(0.05)
	assert_eq(r.ticks, 0, "halber Schritt: noch nichts")
	assert_eq(s.state.felled, 0.0)
	r = s.advance(0.05)
	assert_eq(r.ticks, 1, "zusammen ein Schritt")
	assert_almost_eq(r.felled, 0.1, EPS)
	r = s.advance(0.35)
	assert_eq(r.ticks, 3)
	assert_almost_eq(s.state.felled, 0.4, EPS)
	r = s.advance(0.05)
	assert_eq(r.ticks, 1, "Rest von 0,05 s wurde aufgehoben")
	assert_almost_eq(s.state.play_time_s, 0.5, EPS)


func test_advance_matches_simulation_tick() -> void:
	var a: GameSession = _session_with(3)
	var ref: GameState = a.state.copy()
	var sim: Simulation = Simulation.new(defs, 7)
	for _i: int in 600:
		a.advance(1.0 / 60.0)
	# 600 Frames à 1/60 s = 10 s = 100 Schritte (bis auf Rundung des Akkumulators).
	sim.tick(ref, 10.0)
	assert_almost_eq(
		a.state.felled, ref.felled, 0.1 * 1.5 + EPS, "höchstens ein Schritt Unterschied"
	)
	assert_almost_eq(a.state.play_time_s, 10.0, 0.1 + EPS)


func test_advance_ignores_invalid_dt() -> void:
	var s: GameSession = _session_with(2)
	for dt: float in [0.0, -1.0, NAN, INF]:
		var r: GameSession.AdvanceResult = s.advance(dt)
		assert_eq(r.ticks, 0, "dt %s" % dt)
		assert_false(r.autosave_due)
	assert_eq(s.state.felled, 0.0)
	assert_eq(s.seconds_since_save(), 0.0)


func test_advance_caps_catchup_and_bills_rest_offline() -> void:
	var s: GameSession = _session_with(2)
	var r: GameSession.AdvanceResult = s.advance(3600.0)
	assert_eq(
		r.ticks, int(GameSession.MAX_CATCHUP_S * Simulation.TICK_HZ), "höchstens 60 s nachgeholt"
	)
	assert_not_null(r.offline, "Überhang über die Offline-Regel")
	assert_almost_eq(r.offline.seconds_counted, 3600.0 - GameSession.MAX_CATCHUP_S, EPS)
	assert_almost_eq(s.state.felled, 60.0 + 3540.0 * 0.5, 1e-6, "60 s live + 3540 s × 50 %")
	assert_true(r.autosave_due, "nach der Abrechnung sofort speichern")
	assert_same(s.offline, r.offline)
	assert_true(s.wants_offline_dialog())


func test_wall_clock_gap_counts_as_offline() -> void:
	# Monotonuhr stand im Ruhezustand (0,016 s), die Wanduhr sprang um 2 h.
	var s: GameSession = _session_with(2)
	var r: GameSession.AdvanceResult = s.advance(0.016, 1.0, 7200.0)
	assert_not_null(r.offline)
	assert_gt(r.offline.felled, 0.0, "Ertrag statt 0")
	assert_almost_eq(r.offline.seconds_counted, 7200.0 - GameSession.MAX_CATCHUP_S, EPS)
	assert_almost_eq(r.offline.seconds_away, 7200.0, EPS)
	assert_almost_eq(s.state.felled, 60.0 + 7140.0 * 0.5, 1e-6)


func test_offline_after_long_pause_is_capped() -> void:
	var s: GameSession = _session_with(2)
	var r: GameSession.AdvanceResult = s.advance(0.0, 1.0, 86400.0)
	assert_eq(r.offline.seconds_counted, defs.offline.max_seconds, "2-h-Grenze gilt")


func test_small_wall_clock_jitter_is_ignored() -> void:
	var s: GameSession = _session_with(2)
	var r: GameSession.AdvanceResult = s.advance(0.1, 1.0, 5.0)
	assert_null(r.offline)
	assert_eq(r.ticks, 1, "nur die gemessene Echtzeit zählt")


# --- Autosave ------------------------------------------------------------------------------


func test_autosave_every_30_seconds() -> void:
	var s: GameSession = _session_with(1)
	var due_at: PackedFloat64Array = []
	var t: float = 0.0
	for _i: int in 1000:  # 100 s in 0,1-s-Schritten
		t += 0.1
		if s.advance(0.1).autosave_due:
			due_at.append(t)
			s.mark_saved()
	assert_eq(due_at.size(), 3, "nach 30, 60, 90 s")
	assert_almost_eq(due_at[0], 30.0, 0.11)
	assert_almost_eq(due_at[2], 90.0, 0.31)


func test_autosave_stays_due_until_saved() -> void:
	var s: GameSession = _session_with(1)
	assert_true(s.advance(31.0).autosave_due)
	assert_true(s.advance(0.1).autosave_due, "ohne mark_saved weiter fällig")
	s.mark_saved()
	assert_eq(s.seconds_since_save(), 0.0)
	assert_false(s.advance(0.1).autosave_due)


# --- Spielende -----------------------------------------------------------------------------


func test_finished_reported_exactly_once() -> void:
	var s: GameSession = _session_with(0)
	s.state.bought["p2"] = 1000  # 4000 Bäume/s
	s.state.felled = defs.target_trees - 100.0
	var r: GameSession.AdvanceResult = s.advance(0.1)
	assert_true(r.has(GameEvent.FINISHED), "Wald in diesem Schritt leer")
	assert_eq(s.state.felled, defs.target_trees, "exakt auf dem Ziel")
	assert_true(s.is_finished())
	assert_false(s.advance(0.1).has(GameEvent.FINISHED), "nur einmal")
	assert_false(_has(s.refresh(), GameEvent.FINISHED))


func test_click_fells_and_can_finish() -> void:
	var s: GameSession = _session_with(0)
	var trees: float = s.click()
	assert_almost_eq(trees, 0.25, EPS, "Werkzeug k1")
	assert_eq(s.state.clicks, 1)
	assert_false(_has(s.refresh(), GameEvent.FINISHED))
	s.state.felled = defs.target_trees - 0.1
	assert_almost_eq(s.click(), 0.1, EPS, "am Waldrest gekappt")
	assert_true(_has(s.refresh(), GameEvent.FINISHED))
	assert_eq(s.click(), 0.0, "nach dem Ende bewirkt ein Klick nichts")
	assert_eq(s.state.clicks, 2)


# --- Kennzahlen ----------------------------------------------------------------------------


func test_stats_match_economy() -> void:
	var s: GameSession = _session_with(4)
	s.state.bought["p2"] = 1
	s.state.felled = 1234.0
	var st: GameSession.Stats = s.stats()
	assert_eq(st.capital, s.state.capital)
	assert_eq(st.felled, 1234.0)
	assert_eq(st.target, defs.target_trees)
	assert_almost_eq(st.trees_per_second, s.eco.trees_per_second(s.state), EPS)
	assert_almost_eq(st.price_per_tree, s.eco.price_per_tree(s.state), EPS)
	assert_almost_eq(st.income_per_second, s.eco.income_per_second(s.state), EPS)
	assert_almost_eq(st.click_trees, s.eco.click_trees(s.state), EPS)
	assert_almost_eq(st.trees_per_second, 4.0 * 0.5 + 4.0, EPS, "Hand-Rechnung")
	assert_eq(st.product_name_key, defs.refinements[0].name_key, "Sortiment: erste Stufe")
	s.state.refinement_level = 1
	assert_eq(s.stats().product_name_key, defs.refinements[1].name_key)


# --- Ereignisse ----------------------------------------------------------------------------


func test_events_empty_at_start() -> void:
	var s: GameSession = _session_with(0)
	var e: GameSession.EventStatus = s.events()
	assert_false(e.inspector_visible)
	assert_false(e.has_bonus())
	assert_false(e.has_resistance())
	assert_eq(e.inspector_left_s, 0.0)
	assert_eq(e.inspector_window_s, 10.0, "aus den Defs")
	assert_eq(e.bonus_rate_mult, 3.0)
	assert_false(s.bribe_inspector(), "ohne sichtbaren Prüfer")
	assert_false(s.pay_resistance(), "ohne Widerstand")


func test_bribe_inspector_starts_bonus() -> void:
	var s: GameSession = _session_with(1)
	s.state.inspector_visible_s = 4.0
	var e: GameSession.EventStatus = s.events()
	assert_true(e.inspector_visible)
	assert_eq(e.inspector_left_s, 4.0)
	var rate_before: float = s.stats().trees_per_second
	assert_true(s.bribe_inspector())
	e = s.events()
	assert_false(e.inspector_visible, "nach der Bestechung weg")
	assert_true(e.has_bonus())
	assert_eq(e.bonus_left_s, 20.0)
	assert_eq(e.bonus_duration_s, 20.0)
	assert_almost_eq(s.stats().trees_per_second, rate_before * 3.0, EPS, "Bonus wirkt")
	assert_false(s.bribe_inspector(), "nur einmal")


func test_inspector_appears_through_ticks() -> void:
	var s: GameSession = _session_with(1)
	s.advance(60.0)  # erster Prüfer nach interval_min_s
	s.advance(0.1)
	assert_true(s.events().inspector_visible, "erscheint nach interval_min_s")


func test_pay_resistance() -> void:
	var s: GameSession = _session_with(0)
	s.state.resistance_kind = "court"
	var e: GameSession.EventStatus = s.events()
	assert_true(e.has_resistance())
	assert_eq(e.resistance_name_key, "EVENT_COURT_STOP_NAME")
	assert_eq(e.resistance_desc_key, "EVENT_COURT_STOP_DESC")
	assert_eq(e.resistance_rate_mult, 0.5)
	assert_almost_eq(e.resistance_cost, s.eco.resistance_cost(s.state, "court"), EPS)
	assert_almost_eq(e.resistance_cost, 100.0, EPS, "min_cost greift")
	s.state.capital = 99.0
	assert_false(s.events().resistance_affordable)
	assert_false(s.pay_resistance(), "zu wenig Geld")
	s.state.capital = 150.0
	assert_true(s.events().resistance_affordable)
	assert_true(s.pay_resistance())
	assert_almost_eq(s.state.capital, 50.0, EPS)
	assert_false(s.events().has_resistance())


func test_events_after_end_are_inert() -> void:
	var s: GameSession = _session_with(1)
	s.state.felled = defs.target_trees
	s.state.inspector_visible_s = 5.0
	s.state.resistance_kind = "court"
	s.state.capital = 1e9
	assert_false(s.events().inspector_visible)
	assert_false(s.events().resistance_affordable)
	assert_false(s.bribe_inspector())
	assert_false(s.pay_resistance())


func test_sim_scale_speeds_up_ticks_but_not_autosave() -> void:
	var s: GameSession = GameSession.start(defs, null, NOW, 1)
	var r: GameSession.AdvanceResult = s.advance(1.0, 10.0)
	assert_eq(r.ticks, 100, "Zeitraffer ×10: 1 s = 100 Ticks")
	assert_almost_eq(s.state.play_time_s, 10.0, 1e-9)
	assert_almost_eq(s.seconds_since_save(), 1.0, 1e-9, "Autosave-Uhr in Echtzeit")
	r = s.advance(1.0, 1e9)
	assert_eq(r.ticks, int(GameSession.MAX_SIM_SCALE * 10.0), "Zeitraffer begrenzt")
	r = s.advance(1.0, NAN)
	assert_eq(r.ticks, 10, "ungültiger Faktor = Echtzeit")


func test_rate_notice_pushed_once_when_rate_crossed() -> void:
	var defs_real: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(defs_real)
	var session: GameSession = GameSession.new(defs_real, st, 1)
	var thr: float = defs_real.reporting.rate_notices[0].trees_per_s
	assert_lt(session.eco.trees_per_second(st), thr)
	assert_eq(_rate_keys(session.refresh()), PackedStringArray(), "noch zu langsam")
	while session.eco.trees_per_second(st) < thr:
		st.bought["p3"] = st.get_bought("p3") + 10
	assert_eq(_rate_keys(session.refresh()), PackedStringArray(["TICKER_RATE_INDUSTRY"]))
	assert_eq(session.ticker.next_key(0), "TICKER_RATE_INDUSTRY", "vorrangig im Ticker")
	assert_eq(st.rate_notice_level, 1)
	assert_eq(_rate_keys(session.refresh()), PackedStringArray(), "genau einmal")
	var back: GameState = GameState.from_dict(st.to_dict())
	assert_eq(back.rate_notice_level, 1, "überlebt Speichern")


func test_rate_notice_silent_for_older_saves() -> void:
	var defs_real: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(defs_real)
	st.bought["p5"] = 50
	var d: Dictionary = st.to_dict()
	((d["company"] as Dictionary)["report"] as Dictionary).erase("rate_level")
	var old: GameState = GameState.from_dict(d)
	assert_eq(old.rate_notice_level, -1, "älterer Spielstand")
	var session: GameSession = GameSession.new(defs_real, old, 1)
	assert_eq(old.rate_notice_level, 1, "still nachgetragen")
	assert_eq(_rate_keys(session.refresh()), PackedStringArray(), "keine Meldung beim Laden")


func _has(events: Array[Dictionary], type: String) -> bool:
	for e: Dictionary in events:
		if GameEvent.type_of(e) == type:
			return true
	return false


func _rate_keys(events: Array[Dictionary]) -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Dictionary in events:
		if GameEvent.type_of(e) == GameEvent.RATE_NOTICE:
			out.append_array(GameEvent.texts(e, "keys"))
	return out


## M5.6b: Ticker-Spruch je Werkzeug-Stufe: das Startwerkzeug beim neuen Spiel, jedes weitere
## beim Kauf (echte Daten); ein geladener Stand meldet sein Werkzeug nicht noch einmal.
func test_tool_tickers_on_new_game_and_purchase() -> void:
	var real: Defs = Defs.load_file()
	var s: GameSession = GameSession.start(real, null, NOW, 3)
	assert_eq(s.ticker.next_key(0), real.tools[0].ticker_key, "Zahnstocher-Meldung zu Beginn")
	s.state.capital = 100.0
	# Käufe gehen nur am Tresen des Ladens (M5.10 B3).
	s.state.host().x = real.progress.shop_access.counter.x
	s.state.host().z = real.progress.shop_access.counter.y
	var r: CommandResult = s.apply(GameCommand.shop_buy(real.tools[1].id))
	assert_true(r.ok, "Bastelschere gekauft")
	assert_eq(s.ticker.next_key(0), real.tools[1].ticker_key, "Meldung der neuen Stufe")
	var loaded: GameSession = GameSession.start(real, s.state, NOW, 3)
	assert_eq(loaded.ticker.pending(), 0, "beim Laden keine Werkzeug-Meldung")

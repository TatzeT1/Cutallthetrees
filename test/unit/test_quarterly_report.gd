extends GutTest
## Quartalsberichte (M4 Teil B): Takt über die live gespielte Zeit, Kennzahlen gegen
## Hand-Rechnung, Lage der Schlagzeile, Texte je Stufe, kein Bericht im Finale.

var defs: Defs
var st: GameState


func before_each() -> void:
	defs = Defs.load_file()
	assert_true(defs.is_valid(), str(defs.errors))
	st = GameState.new_game(defs)
	st.bought["p1"] = 10


func test_due_after_interval_of_play_time() -> void:
	assert_eq(defs.quarterly.interval_s, 900.0, "alle 15 min (Plan 2.5)")
	st.play_time_s = 899.9
	assert_false(QuarterlyReport.is_due(defs, st))
	assert_null(QuarterlyReport.poll(defs, st))
	st.play_time_s = 900.0
	assert_true(QuarterlyReport.is_due(defs, st))


func test_first_report_hand_calc() -> void:
	st.play_time_s = 905.0
	st.felled = 70000.0
	st.total_earned = 12345.0
	var r: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_not_null(r)
	assert_eq(r.quarter, 1)
	assert_eq(r.quarter_in_year, 1)
	assert_eq(r.year, 1)
	assert_eq(r.felled, 70000.0)
	assert_almost_eq(r.area_km2, 1.0, 1e-12)
	assert_eq(r.revenue, 12345.0)
	assert_false(r.has_growth, "kein Vorquartal")
	assert_almost_eq(r.co2_t, 77000.0, 1e-6)
	assert_eq(r.species_lost_total, Reporting.species_lost(defs, 70000.0))
	assert_eq(r.species_lost, r.species_lost_total, "alles in diesem Quartal")
	assert_eq(r.species_total, 16000)
	assert_eq(r.kind, "first")
	assert_eq(r.headline_key, "QR_HEAD_FIRST")
	assert_eq(r.tier, 1)
	assert_eq(r.note_keys.size(), QuarterlyReport.NOTE_COUNT)
	assert_ne(r.note_keys[0], r.note_keys[1], "zwei verschiedene Anmerkungen")
	assert_eq(r.outlook_key, "QR_OUTLOOK_EARLY")
	# Buchhaltung: nächstes Quartal beginnt jetzt.
	assert_eq(st.report_quarter, 1)
	assert_eq(st.report_base_felled, 70000.0)
	assert_eq(st.report_base_earned, 12345.0)
	assert_eq(st.report_prev_felled, 70000.0)
	assert_false(QuarterlyReport.is_due(defs, st))


func test_growth_kinds() -> void:
	st.play_time_s = 900.0
	st.felled = 1000.0
	QuarterlyReport.poll(defs, st)
	# Q2: 3.000 statt 1.000 -> +200 % = Rekord.
	st.play_time_s = 1800.0
	st.felled = 4000.0
	var r2: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_eq(r2.quarter, 2)
	assert_true(r2.has_growth)
	assert_almost_eq(r2.growth, 2.0, 1e-12)
	assert_eq(r2.kind, "record")
	assert_true(r2.headline_key.begins_with("QR_HEAD_RECORD_"))
	# Q3: 4.500 statt 3.000 -> +50 % = Wachstum.
	st.play_time_s = 2700.0
	st.felled = 8500.0
	var r3: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_eq(r3.kind, "growth")
	assert_true(r3.headline_key.begins_with("QR_HEAD_GROWTH_"))
	# Q4: 1.000 statt 4.500 -> Rückgang = Konsolidierung.
	st.play_time_s = 3600.0
	st.felled = 9500.0
	var r4: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_eq(r4.kind, "flat")
	assert_true(r4.headline_key.begins_with("QR_HEAD_FLAT_"))
	assert_eq(r4.quarter_in_year, 4)
	# Q5: neues Geschäftsjahr.
	st.play_time_s = 4500.0
	var r5: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_eq(r5.quarter_in_year, 1)
	assert_eq(r5.year, 2)


func test_texts_follow_tier() -> void:
	st.bought["p9"] = 1
	st.play_time_s = 900.0
	var r: QuarterlyReport = QuarterlyReport.build(defs, st)
	assert_eq(r.tier, 9)
	assert_true(r.outlook_key in ["QR_OUTLOOK_LATE", "QR_OUTLOOK_FINAL"])
	for key: String in r.note_keys:
		var ok: bool = false
		for n: Defs.TierTextDef in defs.quarterly.notes:
			ok = ok or (n.key == key and n.covers(9))
		assert_true(ok, "%s passt zu Stufe 9" % key)


func test_build_is_deterministic_and_pure() -> void:
	st.play_time_s = 950.0
	st.felled = 5000.0
	var a: QuarterlyReport = QuarterlyReport.build(defs, st)
	var b: QuarterlyReport = QuarterlyReport.build(defs, st)
	assert_eq(a.headline_key, b.headline_key)
	assert_eq(a.note_keys, b.note_keys)
	assert_eq(st.report_quarter, 0, "build ändert den Spielstand nicht")


func test_no_report_in_finale_but_quarter_closes() -> void:
	st.bought["p10"] = 1
	st.play_time_s = 950.0
	st.felled = 1.0e10
	assert_true(QuarterlyReport.is_suppressed(defs, st))
	assert_null(QuarterlyReport.poll(defs, st), "im Finale gibt es Wichtigeres")
	assert_eq(st.report_quarter, 1, "Quartal trotzdem abgeschlossen (kein Rückstau)")
	assert_eq(st.report_base_felled, 1.0e10)


func test_several_quarters_at_once_give_one_report() -> void:
	st.play_time_s = 3700.0
	st.felled = 9000.0
	var r: QuarterlyReport = QuarterlyReport.poll(defs, st)
	assert_not_null(r)
	assert_eq(r.felled, 9000.0, "ein Bericht für die ganze Spanne")
	assert_eq(st.report_quarter, 4)
	assert_false(QuarterlyReport.is_due(defs, st))


func test_ensure_started_only_for_old_saves() -> void:
	st.report_quarter = 3
	st.report_base_felled = 10.0
	QuarterlyReport.ensure_started(defs, st)
	assert_eq(st.report_quarter, 3, "bestehende Buchhaltung bleibt")
	st.report_quarter = -1
	st.play_time_s = 1000.0
	st.felled = 50.0
	QuarterlyReport.ensure_started(defs, st)
	assert_eq(st.report_quarter, 1)
	assert_eq(st.report_base_felled, 50.0)


func test_session_advance_delivers_report_and_ticker() -> void:
	var s: GameSession = GameSession.new(defs, st, 3)
	st.play_time_s = 899.95
	var r: GameSession.AdvanceResult = s.advance(0.1)
	assert_true(r.has(GameEvent.REPORT), "Bericht nach 15 min Spielzeit")
	var rep: QuarterlyReport = QuarterlyReport.from_dict(r.first(GameEvent.REPORT)["report"])
	assert_eq(rep.quarter, 1)
	assert_ne(rep.headline_key, "", "Bericht im Ereignis vollständig")
	var keys: PackedStringArray = []
	while s.ticker.pending() > 0:
		keys.append(s.ticker.next_key(s.tier()))
	assert_true("TICKER_QR_PUBLISHED" in keys, "Ticker meldet den Bericht")
	assert_false(s.advance(0.1).has(GameEvent.REPORT), "nur einmal")


func test_session_advance_reports_landmarks_once() -> void:
	var s: GameSession = GameSession.new(defs, st, 3)
	st.felled = defs.landmarks[1].trees
	var r: GameSession.AdvanceResult = s.advance(0.1)
	assert_eq(_of(r.events, GameEvent.LANDMARK).size(), 2)
	assert_eq(_of(s.advance(0.1).events, GameEvent.LANDMARK).size(), 0)
	assert_eq(s.stats().achievements, 2)
	assert_eq(s.stats().species_total, 16000)
	assert_eq(s.stats().species_lost, Reporting.species_lost(defs, st.felled))


func test_offline_progress_stays_out_of_the_quarter() -> void:
	# Live 300 s gespielt, dann 2 h weg: der Bericht zeigt nur das live Gefällte.
	var session: GameSession = GameSession.new(defs, st, 1)
	# In Schritten <= MAX_CATCHUP_S, sonst wäre schon das eine Offline-Pause.
	var res: GameSession.AdvanceResult = null
	for _i: int in 5:
		res = session.advance(GameSession.MAX_CATCHUP_S)
		assert_null(res.offline)
	var live_felled: float = st.felled - st.report_base_felled
	var live_earned: float = st.total_earned - st.report_base_earned
	assert_gt(live_felled, 0.0)
	res = session.advance(0.0, 1.0, 7200.0)
	assert_not_null(res.offline, "lange Pause wird offline abgerechnet")
	assert_gt(res.offline.felled, 0.0)
	var r: QuarterlyReport = QuarterlyReport.build(defs, st)
	var live_part: float = res.felled
	assert_almost_eq(r.felled, live_felled + live_part, 1e-6 * r.felled, "ohne Offline-Bäume")
	assert_lt(r.revenue, live_earned + res.offline.earned, "Offline-Umsatz nicht im Quartal")


func test_offline_on_start_stays_out_of_the_quarter() -> void:
	st.play_time_s = 100.0
	st.felled = 500.0
	st.total_earned = 50.0
	st.report_base_felled = 200.0
	st.report_base_earned = 20.0
	st.last_saved_unix = 1000.0
	var session: GameSession = GameSession.start(defs, st, 1000.0 + 3600.0, 1)
	assert_gt(session.offline.felled, 0.0)
	var r: QuarterlyReport = QuarterlyReport.build(defs, st)
	assert_almost_eq(r.felled, 300.0, 1e-6, "nur die 300 live gefällten Bäume")
	assert_almost_eq(r.revenue, 30.0, 1e-6)


func test_exclude_offline_ignores_unstarted_bookkeeping() -> void:
	st.report_quarter = -1
	st.report_base_felled = 0.0
	QuarterlyReport.exclude_offline(st, 100.0, 10.0)
	assert_eq(st.report_base_felled, 0.0)
	st.report_quarter = 0
	QuarterlyReport.exclude_offline(st, 100.0, NAN)
	assert_eq(st.report_base_felled, 100.0)
	assert_eq(st.report_base_earned, 0.0, "ungültige Werte zählen nicht")


func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if GameEvent.type_of(e) == type:
			out.append(e)
	return out

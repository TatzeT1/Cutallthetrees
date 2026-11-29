extends GutTest
## Endstatistik (M4 Teil C, Plan 2.5): Kennzahlen aus dem Spielstand ([EndReport]) und die
## DE-Texte des Abschlussberichts (nüchtern, ohne Moral).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const CSV_PATH: String = "res://data/i18n/strings.csv"


func _csv_de() -> Dictionary[String, String]:
	var de: Dictionary[String, String] = {}
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() >= 2:
			de[line[0]] = line[1]
	return de


func test_build_from_state() -> void:
	var defs: Defs = Defs.load_file()
	var s: GameState = GameState.new_game(defs)
	s.felled = defs.target_trees
	s.play_time_s = 7800.0
	s.total_earned = 1.2e15
	s.clicks = 12345
	s.inspector_bribes = 40
	s.resistances_faced = 7
	s.resistances_paid = 6
	s.finale_start_s = 7500.0
	s.nano_shutdowns = 2
	s.landmark_times["football"] = 110.0
	s.landmark_times["amazon"] = 7800.0
	var r: EndReport = EndReport.build(defs, s)
	assert_true(r.finished)
	assert_eq(r.play_time_s, 7800.0)
	assert_eq(r.felled, defs.target_trees)
	assert_almost_eq(r.area_km2, defs.target_trees / defs.reporting.trees_per_km2, 1.0)
	assert_eq(r.species_lost, defs.reporting.species_total, "alle Arten eingestellt")
	assert_almost_eq(r.co2_t, Reporting.co2_tonnes(defs, defs.target_trees), 1.0)
	assert_eq(r.total_earned, 1.2e15)
	assert_eq(r.clicks, 12345)
	assert_eq(r.achievements_total, defs.landmarks.size())
	assert_eq(r.achievements_unlocked(), 2)
	assert_eq(r.achievements[0].id, "football", "Reihenfolge der Wahrzeichen")
	assert_eq(r.achievements[1].time_s, 7800.0)
	assert_eq(r.inspector_bribes, 40)
	assert_eq(r.resistances_faced, 7)
	assert_eq(r.resistances_paid, 6)
	assert_eq(r.finale_s, 300.0)
	assert_eq(r.nano_shutdowns, 2)


func test_without_finale() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var s: GameState = GameState.new_game(defs)
	var r: EndReport = EndReport.build(defs, s)
	assert_false(r.finished)
	assert_eq(r.finale_s, -1.0, "kein Finale")
	assert_eq(r.species_lost, 0)


func test_session_end_report_after_playthrough() -> void:
	# Kurzer Durchlauf mit den Fixture-Daten bis zum letzten Baum über die Simulation.
	var defs: Defs = Fixture.finale_defs()
	var s: GameState = GameState.new_game(defs)
	var session: GameSession = GameSession.new(defs, s, 1)
	s.bought["p4"] = 1
	s.felled = defs.target_trees - 5000.0
	var guard: int = 0
	while not session.is_finished() and guard < 10000:
		session.overclock(1)
		session.advance(0.5)
		guard += 1
	assert_true(session.is_finished())
	var r: EndReport = session.end_report()
	assert_true(r.finished)
	assert_gt(r.finale_s, 0.0, "Finale gemessen")
	assert_eq(r.achievements_unlocked(), r.achievements_total, "alle Erfolge")


func test_end_texts_are_dry() -> void:
	var de: Dictionary[String, String] = _csv_de()
	var keys: PackedStringArray = [
		"END_SILENCE",
		"END_TITLE",
		"END_SUBTITLE",
		"END_FOOTER",
		"END_VIEW",
		"END_NEW_GAME",
		"END_NEW_GAME_CONFIRM",
		"END_ROW_TIME",
		"END_ROW_SPECIES",
		"END_ROW_CO2",
		"FINALE_TITLE",
		"FINALE_DESC",
		"FINALE_SHUTDOWN",
		"FINALE_SHUTDOWN_TITLE",
		"TICKER_FINALE_START",
		"TICKER_FINALE_SHUTDOWN",
	]
	# Kein Moral-Text am Ende (CLAUDE.md): keine Appelle, keine Ausrufezeichen.
	var preachy: PackedStringArray = ["sollten", "müssen wir", "denk", "zukunft", "schande"]
	for k: String in keys:
		var text: String = de.get(k, "") as String
		assert_ne(text.strip_edges(), "", "DE-Text für %s" % k)
		assert_false(text.contains("!"), "%s: ohne Ausrufezeichen" % k)
		for word: String in preachy:
			assert_false(text.to_lower().contains(word), "%s: nüchtern (%s)" % [k, word])

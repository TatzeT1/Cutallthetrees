extends GutTest
## Satire-Oberfläche in der Hauptszene (M4 Teil B, seit M5.5 Teil 5 im Cartoon-HUD): News-
## Ticker als Sprechblase, Erfolgs-Toast beim Wahrzeichen, Quartalsbericht als Toast mit
## Taste J (Fenster blockiert die Welt, wartet auf den Offline-Dialog), Baumarten-Zähler und
## Erfolgsliste im Klemmbrett. Headless, ohne Speichern.

const MAIN: PackedScene = preload("res://scenes/main.tscn")

var main: Node
var world: GameWorld
var ticker: TickerBubble
var toast: AchievementToast
var dialog: QuarterlyDialog


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	TranslationServer.set_locale("de")
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	ticker = main.get_node("UI/NewsTicker") as TickerBubble
	toast = main.get_node("UI/AchievementToast") as AchievementToast
	dialog = main.get_node("UI/QuarterlyDialog") as QuarterlyDialog
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()


func _landmark(id: String) -> Defs.LandmarkDef:
	for lm: Defs.LandmarkDef in GameManager.defs.landmarks:
		if lm.id == id:
			return lm
	return null


func test_ticker_bubble_cycles() -> void:
	await wait_process_frames(3)
	ticker.clear()
	ticker.advance(0.0)
	assert_eq(ticker.visible_keys().size(), 1, "eine Meldung in der Blase")
	var first: String = ticker.visible_keys()[0]
	assert_eq(ticker.item_text(0), tr(first), "übersetzter Text")
	assert_true(first in GameManager.session.ticker.eligible_keys(0), "passt zur Stufe 0")
	var shown: int = ticker.shown_count()
	ticker.advance(HudModel.TICKER_SECONDS + 0.01)
	assert_eq(ticker.visible_keys().size(), 0, "blendet nach 8 s aus")
	ticker.advance(TickerBubble.GAP_S + 0.01)
	assert_eq(ticker.visible_keys().size(), 1, "nach der Pause die nächste")
	assert_gt(ticker.shown_count(), shown)
	assert_eq(ticker.item_text(99), "", "ungültiger Index")


func test_ticker_shows_landmark_message_first() -> void:
	await wait_process_frames(2)
	ticker.clear()
	GameManager.session.state.felled = 600.0
	GameManager.submit(GameCommand.click()).number("trees")
	ticker.advance(0.0)
	assert_eq(ticker.visible_keys()[0], "LM_FOOTBALL_TICKER", "Wahrzeichen-Meldung zuerst")


func test_ticker_stands_still_when_frozen() -> void:
	GameManager.frozen = true
	ticker.clear()
	await wait_process_frames(2)
	assert_gt(ticker.visible_keys().size(), 0, "stehende Leiste von links gefüllt")
	var keys: PackedStringArray = ticker.visible_keys().duplicate()
	await wait_process_frames(3)
	assert_eq(ticker.visible_keys(), keys, "nichts bewegt sich")
	GameManager.frozen = false


func test_landmark_signal_shows_toast() -> void:
	watch_signals(GameManager)
	GameManager.session.state.felled = 50000.0
	GameManager.submit(GameCommand.click()).number("trees")
	assert_signal_emit_count(GameManager, "landmark_reached", 3, "Fußballfeld, Lager, Golf")
	assert_true(toast.is_showing())
	assert_eq(toast.current_id(), "football", "der Reihe nach")
	assert_eq(toast.queued(), 2)
	assert_string_contains(toast.text(), tr("LM_FOOTBALL_ACH"))
	assert_string_contains(toast.text(), tr("LM_FOOTBALL_NAME"))
	toast.advance(AchievementToast.SHOW_S + 0.01)
	assert_eq(toast.current_id(), "warehouse")
	toast.advance(AchievementToast.SHOW_S + 0.01)
	toast.advance(AchievementToast.SHOW_S + 0.01)
	assert_false(toast.is_showing(), "alle gezeigt")


func test_toast_collapses_a_jam() -> void:
	for lm: Defs.LandmarkDef in GameManager.defs.landmarks.slice(0, 8):
		toast.enqueue(lm)
	assert_eq(toast.current_id(), "football")
	toast.advance(AchievementToast.SHOW_S + 0.01)
	assert_eq(toast.current_id(), GameManager.defs.landmarks[7].id, "Stau: der neueste")
	assert_string_contains(toast.text(), tr("ACH_TOAST_MORE") % "6")
	assert_eq(toast.queued(), 0)


func test_quarterly_report_blocks_world_until_closed() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 10
	st.felled = 2.0e5
	st.play_time_s = 901.0
	var report: QuarterlyReport = QuarterlyReport.poll(GameManager.defs, st)
	assert_not_null(report)
	GameManager.quarterly_report.emit(report)
	assert_false(dialog.visible, "unterbricht nicht mehr: erst ein Toast")
	assert_true(world.input_enabled)
	assert_true(main.call("has_ready_report") as bool)
	assert_string_contains(toast.text(), tr("REPORT_READY"))
	assert_true(main.call("open_report") as bool, "Taste J öffnet ihn")
	assert_true(dialog.visible)
	assert_false(world.input_enabled, "Welt nimmt keine Klicks an")
	var text: String = dialog.text()
	assert_string_contains(text, tr("QR_TITLE") % ["1", "1"])
	assert_string_contains(text, tr(report.headline_key))
	assert_string_contains(text, tr(report.note_keys[0]))
	assert_string_contains(text, tr(report.outlook_key))
	assert_string_contains(text, tr("QR_GROWTH_NEW"), "erstes Quartal ohne Vergleich")
	assert_eq(dialog.shown_report(), report)
	dialog.close()
	assert_false(dialog.visible)
	assert_true(world.input_enabled)


func test_report_waits_for_offline_dialog() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 10
	var offline: OfflineDialog = main.get_node("UI/OfflineDialog") as OfflineDialog
	main.call("show_offline_dialog", GameManager.session.sim.integrate_offline(st, 600.0))
	st.play_time_s = 950.0
	var report: QuarterlyReport = QuarterlyReport.poll(GameManager.defs, st)
	GameManager.quarterly_report.emit(report)
	main.call("open_report")
	assert_false(dialog.visible, "wartet hinter dem Offline-Dialog")
	offline.close()
	assert_true(dialog.visible, "danach der Bericht")
	assert_false(world.input_enabled)
	dialog.close()
	assert_true(world.input_enabled)


func test_report_growth_row_and_language_switch() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 10
	st.report_quarter = 4
	st.report_base_felled = 1000.0
	st.report_prev_felled = 1000.0
	st.felled = 3500.0
	st.play_time_s = 4600.0
	var report: QuarterlyReport = QuarterlyReport.poll(GameManager.defs, st)
	dialog.show_report(report)
	assert_string_contains(
		dialog.text(), "+150" + NumberFormat.NBSP + "%", "geschütztes Leerzeichen"
	)
	assert_string_contains(dialog.text(), tr("QR_TITLE") % ["1", "2"], "Q1 im Jahr 2")
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_string_contains(dialog.text(), "Quarterly report")
	TranslationServer.set_locale("de")
	dialog.close()


func test_hud_species_counter_and_achievement_list() -> void:
	var board: ClipboardView = main.find_child("ClipboardView", true, false) as ClipboardView
	var st: GameState = GameManager.session.state
	st.felled = defs_landmark_trees("golf_course")
	GameManager.submit(GameCommand.click()).number("trees")
	board.set_open(true)
	var species: Label = board.value_label("SpeciesLabel")
	var fmt: NumberFormat = GameManager.number_format
	var lost: int = Reporting.species_lost(GameManager.defs, st.felled)
	assert_gt(lost, 0)
	assert_eq(species.text, tr("HUD_SPECIES") % [fmt.integer(lost), fmt.integer(16000)])
	assert_ne(species.tooltip_text, "")
	var count: Label = board.value_label("LandmarkCount")
	assert_string_contains(count.tooltip_text, tr("LM_GOLF_COURSE_ACH"))
	assert_string_contains(count.tooltip_text, tr("ACH_LIST_TITLE") % ["3", "25"])
	board.set_open(false)


func test_achievement_list_empty_at_start() -> void:
	var hud: Hud = main.get_node("UI/Hud") as Hud
	assert_string_contains(hud.achievements_text(), tr("ACH_LIST_EMPTY"))


func defs_landmark_trees(id: String) -> float:
	var lm: Defs.LandmarkDef = _landmark(id)
	return lm.trees if lm != null else 0.0


## Playtest-Runde 2 (A4): Keine Ticker-Meldung läuft in DE oder EN über drei Zeilen; lange
## Meldungen bekommen die breite Blase, statt mit der vierten Zeile in die runden Ecken zu laufen.
func test_ticker_messages_fit_the_bubble_in_both_languages() -> void:
	var keys: PackedStringArray = []
	var f: FileAccess = FileAccess.open("res://data/i18n/strings.csv", FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var key: String = f.get_csv_line()[0]
		if key.begins_with("TICKER_") or key.ends_with("_TICKER"):
			keys.append(key)
	assert_gt(keys.size(), 100, "plausible Anzahl Ticker-Meldungen")
	var too_long: PackedStringArray = []
	var most: int = 0
	for locale: String in ["de", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in keys:
			var lines: int = ticker.line_count(tr(key))
			most = maxi(most, lines)
			if lines < 1 or lines > TickerBubble.MAX_LINES:
				too_long.append("%s/%s: %d Zeilen" % [locale, key, lines])
	TranslationServer.set_locale("de")
	assert_eq(too_long, PackedStringArray(), "Ticker-Meldungen über drei Zeilen")
	assert_eq(most, TickerBubble.MAX_LINES, "lange Meldungen füllen die Blase (Messung greift)")


## Paket Q (H1): Der Text liegt mit Rand in der cremefarbenen Fläche der Blase (Textur 277 × 211,
## Creme x 28–249, y 22–141; Rahmen links, oben und rechts ungedehnt, unten 70 px).
func test_ticker_text_stays_inside_the_cream_area() -> void:
	GameManager.frozen = true
	await wait_process_frames(2)
	for key: String in [
		"TICKER_RES_PRESS_START", "LM_SAARLAND_TICKER", "TICKER_FIELD_OFFICE_MOVED"
	]:
		for locale: String in ["de", "en"]:
			TranslationServer.set_locale(locale)
			ticker._label.text = tr(key)
			ticker._layout()
			await get_tree().process_frame
			var r: Rect2 = ticker.text_rect_in_bubble()
			var b: Vector2 = ticker.bubble_size()
			var tag: String = "%s/%s" % [locale, key]
			assert_gte(r.position.x, 28.0 + 12.0, "%s: links Abstand zum Rahmen" % tag)
			assert_gte(r.position.y, 22.0 + 8.0, "%s: oben Abstand zum Rahmen" % tag)
			assert_lte(r.end.x, b.x - 28.0 - 12.0, "%s: rechts Abstand zum Rahmen" % tag)
			assert_lte(r.end.y, b.y - 70.0 - 8.0, "%s: unten über der Kante der Fläche" % tag)
			assert_lte(ticker.line_count(tr(key)), TickerBubble.MAX_LINES, tag)
	TranslationServer.set_locale("de")
	GameManager.frozen = false

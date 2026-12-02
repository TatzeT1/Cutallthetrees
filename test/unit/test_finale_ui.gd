extends GutTest
## Nanobot-Finale, Widerstände und Endsequenz in der Hauptszene (M4 Teil C): Karte
## „Replikationssteuerung“ mit Wärmelast und Button, Bildrand, Notabschaltung, Widerstandskarte
## mit eigenem Button-Text und Ablaufzeit, Endsequenz (Ausblenden, Stille, Abschlussbericht),
## „Ebene betrachten“, „Neue Partie“ und das Laden eines beendeten Spiels. Headless, ohne
## Speichern.

const MAIN: PackedScene = preload("res://scenes/main.tscn")

var main: Node
var world: GameWorld
var panel: EventPanel
var vignette: FinaleVignette
var end_screen: EndScreen
var hud: Hud
var _goal_mult: float = 1.0


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)  # lädt die Spieldaten
	# Urwald = Ziel: Finale und letzter Klick fällen den Wald (Mehrziel: test_plantation_goal).
	_goal_mult = GameManager.defs.world.goal_mult
	GameManager.defs.world.goal_mult = 1.0
	GameManager.start_new(false)
	TranslationServer.set_locale("de")
	await _instantiate()


func _instantiate() -> void:
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	panel = main.get_node("UI/EventPanel") as EventPanel
	vignette = main.get_node("UI/FinaleVignette") as FinaleVignette
	end_screen = main.get_node("UI/EndScreen") as EndScreen
	hud = main.get_node("UI/Hud") as Hud
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()
	GameManager.defs.world.goal_mult = _goal_mult


func _start_finale() -> GameState:
	var st: GameState = GameManager.session.state
	st.bought["p10"] = 1
	st.felled = 1.7e10
	GameManager.flush_events()
	panel.refresh()
	return st


func test_finale_card_hidden_before_nanobots() -> void:
	assert_false(panel.is_finale_shown())
	assert_false(vignette.visible)
	assert_false(GameManager.submit(GameCommand.overclock()).ok, "ohne Finale kein Übertakten")


func test_finale_card_and_overclock_button() -> void:
	watch_signals(GameManager)
	var st: GameState = _start_finale()
	assert_signal_emit_count(GameManager, "finale_started", 1)
	assert_true(panel.is_finale_shown())
	var card: FinaleCard = panel.finale_card()
	assert_string_contains(card.text(), "Replikationssteuerung")
	assert_string_contains(card.text(), "Normalbetrieb")
	card.overclock_button().pressed.emit()
	assert_almost_eq(st.nano_heat, GameManager.defs.finale.heat_per_click, 1e-9)
	assert_signal_emitted(GameManager, "finale_heated")
	for i: int in 16:
		card.overclock_button().pressed.emit()
	panel.refresh()
	assert_string_contains(card.text(), "Grenzwertig optimiert")
	assert_eq(card.gauge().heat, st.nano_heat)
	await get_tree().process_frame
	assert_true(vignette.visible, "Bildrand glüht")
	assert_gt(vignette.strength(), 0.4)


func test_overheat_shows_shutdown() -> void:
	watch_signals(GameManager)
	var st: GameState = _start_finale()
	var card: FinaleCard = panel.finale_card()
	for i: int in 25:
		card.overclock_button().pressed.emit()
	assert_signal_emit_count(GameManager, "finale_shutdown", 1)
	assert_eq(st.nano_shutdowns, 1)
	panel.refresh()
	assert_true(card.overclock_button().disabled)
	assert_string_contains(card.text(), "Ungeplante Wartungspause")
	assert_string_contains(card.text(), "Notabschaltungen bisher: 1")
	assert_false(GameManager.submit(GameCommand.overclock()).ok, "gesperrt")
	assert_gt(card.gauge().shutdown_fraction, 0.9, "Restzeit-Anzeige")


func test_world_click_heats_in_finale() -> void:
	var st: GameState = _start_finale()
	GameManager.submit(GameCommand.click()).number("trees")
	assert_almost_eq(st.nano_heat, GameManager.defs.finale.heat_per_click, 1e-9)


func test_resistance_card_pay_label_and_timer() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p4"] = 1
	GameManager.session.sim.start_resistance(st, "press_research")
	panel.refresh()
	assert_true(panel.is_resistance_shown())
	var text: String = panel.resistance_text()
	assert_string_contains(text, "Investigative Recherche")
	assert_string_contains(text, "Anzeigenstrecke buchen")
	var fmt: NumberFormat = GameManager.number_format
	assert_string_contains(text, "Erledigt sich ohne Zutun in " + fmt.duration(240.0))
	assert_string_contains(text, "−25")
	GameManager.session.sim.start_resistance(st, "court_stop")
	panel.refresh()
	text = panel.resistance_text()
	assert_string_contains(text, "Berufung finanzieren")
	assert_false(text.contains("Erledigt sich"), "bleibt bis zur Bezahlung")


func test_resistance_signal_on_pay() -> void:
	watch_signals(GameManager)
	var st: GameState = GameManager.session.state
	GameManager.session.sim.start_resistance(st, "blockade")
	GameManager.flush_events()
	st.capital = 1e6
	assert_true(GameManager.submit(GameCommand.pay_resistance()).ok)
	assert_signal_emitted_with_parameters(GameManager, "resistance_changed", ["", "blockade"])
	assert_eq(st.resistances_paid, 1)


func test_end_sequence_after_last_tree() -> void:
	var st: GameState = GameManager.session.state
	st.felled = GameManager.defs.target_trees - 0.001
	GameManager.submit(GameCommand.click()).number("trees")
	assert_true(GameManager.session.is_finished())
	assert_eq(end_screen.phase(), EndScreen.Phase.FADING, "Endsequenz beginnt")
	assert_false(world.input_enabled)
	await wait_seconds(EndScreen.FADE_S + 0.3)
	assert_eq(end_screen.phase(), EndScreen.Phase.SILENCE)
	assert_true(end_screen.is_silence_shown())
	assert_lt(hud.modulate.a, 0.01, "HUD ausgeblendet")
	# Ein Klick überspringt die Stille.
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	end_screen._unhandled_input(ev)
	assert_true(end_screen.is_report_shown())
	assert_string_contains(end_screen.text(), "Abschlussbericht")
	assert_string_contains(end_screen.text(), "16.000 von 16.000")


func test_view_plain_and_new_game() -> void:
	var st: GameState = GameManager.session.state
	st.felled = GameManager.defs.target_trees - 0.001
	GameManager.submit(GameCommand.click()).number("trees")
	end_screen.show_report()
	end_screen.view_button().pressed.emit()
	assert_eq(end_screen.phase(), EndScreen.Phase.VIEWING)
	assert_true(world.input_enabled, "Umsehen erlaubt")
	assert_true(end_screen.reopen_button().visible)
	end_screen.reopen_button().pressed.emit()
	assert_true(end_screen.is_report_shown())
	end_screen.new_game_button().pressed.emit()
	assert_true(GameManager.session.is_finished(), "erst Rückfrage")
	assert_string_contains(end_screen.new_game_button().text, "Wirklich")
	end_screen.new_game_button().pressed.emit()
	assert_false(GameManager.session.is_finished(), "neue Partie")
	assert_false(end_screen.visible)
	assert_almost_eq(hud.modulate.a, 1.0, 1e-6)
	assert_true(world.input_enabled)


func test_continue_button_starts_endless() -> void:
	var st: GameState = GameManager.session.state
	st.felled = GameManager.defs.target_trees
	end_screen.show_report()
	assert_true(GameManager.session.is_finished())
	assert_string_contains(end_screen.continue_button().text, "Weiterwirtschaften")
	end_screen.continue_button().pressed.emit()
	assert_false(GameManager.session.is_finished(), "Endlos läuft")
	assert_true(st.progress.endless)
	assert_false(end_screen.visible, "Endsequenz weg")
	assert_true(world.input_enabled)


func test_loading_finished_game_shows_report_directly() -> void:
	main.queue_free()
	await get_tree().process_frame
	var st: GameState = GameState.new_game(GameManager.defs)
	st.felled = GameManager.defs.target_trees
	st.play_time_s = 8000.0
	GameManager.start_with_state(st, false)
	await _instantiate()
	assert_true(end_screen.is_report_shown(), "Bericht ohne erneute Sequenz")
	assert_false(world.input_enabled)
	assert_string_contains(end_screen.text(), GameManager.number_format.duration(8000.0))


## Paket Q (N7): Die lange Erfolgsliste endet nicht hart an der Kante, sondern mit einem
## Verlauf, solange noch Einträge folgen; ganz unten ist er weg.
func test_end_report_list_fades_while_more_follows() -> void:
	main.queue_free()
	await get_tree().process_frame
	var st: GameState = GameState.new_game(GameManager.defs)
	st.felled = GameManager.defs.target_trees
	st.play_time_s = 8000.0
	for lm: Defs.LandmarkDef in GameManager.defs.landmarks:
		st.landmark_times[lm.id] = 100.0
	GameManager.start_with_state(st, false)
	await _instantiate()
	end_screen.size = Vector2(1280, 720)
	await wait_process_frames(3)
	var scroll: ScrollContainer = end_screen._ach_scroll
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	assert_gt(bar.max_value - bar.page, 1.0, "25 Erfolge passen nicht ohne Scrollen")
	assert_true(end_screen.list_fade_shown(), "Verlauf am unteren Rand")
	scroll.scroll_vertical = int(bar.max_value)
	await wait_process_frames(2)
	assert_false(end_screen.list_fade_shown(), "am Listenende kein Verlauf")

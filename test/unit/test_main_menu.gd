extends GutTest
## Hauptmenü und Esc-Menü (M5.6b): Titelbildschirm mit sechs Knöpfen (Spiel beitreten sichtbar,
## aber ausgegraut), Platzwahl mit Warnung vor dem Überschreiben, Laden mit Datum und
## Fortschritt, Löschen mit Rückfrage, Esc schließt Unterseiten; Esc-Menü im Spiel mit
## Weiterspielen, Speichern, Einstellungen, Zum Hauptmenü, Beenden; Wurzel-Szene [App]: Start
## über das Hauptmenü, zurück ins Hauptmenü ohne Leaks (Signalverbindungen, freigegebene
## Szene), danach eine andere Partie starten und die erste wieder laden.

const APP: PackedScene = preload("res://scenes/app.tscn")
const DIR: String = "user://test_main_menu"
const SETTINGS: String = "user://test_main_menu/settings.cfg"

var defs: Defs = Defs.load_file()
var _old_audio_settings: String = ""


func before_each() -> void:
	GameManager.stop()
	DirAccess.make_dir_recursive_absolute(DIR)
	SaveManager.slots = SaveSlots.new(DIR)
	SaveManager.use_slot(1)
	_wipe()
	GameManager.settings_path = SETTINGS
	_old_audio_settings = AudioManager.settings_path
	AudioManager.settings_path = SETTINGS
	TranslationServer.set_locale("de")


func after_each() -> void:
	GameManager.stop()
	_wipe()
	DirAccess.remove_absolute(SETTINGS)
	GameManager.settings_path = GameManager.SETTINGS_PATH
	AudioManager.settings_path = _old_audio_settings
	SaveManager.slots = SaveSlots.new("user://")
	SaveManager.use_path(SaveManager.DEFAULT_PATH)
	SaveManager.active_slot = 1
	TranslationServer.set_locale("de")


func _wipe() -> void:
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		SaveManager.slots.delete(i)


func _title() -> TitleScreen:
	var t: TitleScreen = TitleScreen.new()
	add_child_autofree(t)
	return t


func _esc() -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = PauseMenu.ACTION_TOGGLE
	ev.pressed = true
	return ev


func _save_slot(slot: int, felled: float) -> void:
	var s: GameState = GameState.new_game(defs)
	s.felled = felled
	s.play_time_s = 900.0
	assert_eq(SaveManager.slots.store(slot).save_state(s, 1.8e9), OK)


## Summe aller Signalverbindungen eines Objekts (Leak-Prüfung beim Szenenwechsel).
func _connections(obj: Object) -> int:
	var n: int = 0
	for sig: Dictionary in obj.get_signal_list():
		n += obj.get_signal_connection_list(str(sig["name"])).size()
	return n


func test_title_buttons_and_join_is_hidden_until_coop() -> void:
	var t: TitleScreen = _title()
	for id: String in ["New", "Load", "Settings", "Licenses", "Quit"]:
		assert_not_null(t.button(id), id)
		assert_true(t.button(id).visible, "%s sichtbar" % id)
		assert_false(t.button(id).text.begins_with("TITLE_"), "%s übersetzt" % id)
	# Paket Q (M7): kein ausgegrauter Platzhalter mit Plakette im ersten Bild.
	var join: Button = t.button("Join")
	assert_not_null(join)
	assert_false(join.visible, "Spiel beitreten bis zum Koop-Update (M6.5) ausgeblendet")
	assert_true(join.disabled)
	assert_null(join.find_child("JoinBadge", true, false), "keine schräge Plakette mehr")
	assert_true(t.button("Load").disabled, "nichts zu laden")
	assert_false(t.button("New").disabled)
	assert_eq((t.find_child("Title", true, false) as Label).text, "CUT ALL THE TREES")


## Paket Q (H3): Das Knopf-Panel schaute unter kürzeren Dialogen hervor; offen ist es jetzt aus.
func test_menu_panel_hidden_while_subpage_open() -> void:
	var t: TitleScreen = _title()
	assert_true(t.menu_shown())
	t.open_settings()
	assert_false(t.menu_shown(), "unter den Einstellungen")
	t.settings.close()
	t._process(0.0)
	assert_true(t.menu_shown(), "nach dem Schließen wieder da")
	t.open_new_game()
	assert_false(t.menu_shown(), "unter der Platzwahl")
	t.slots_panel.close()
	t._process(0.0)
	assert_true(t.menu_shown())
	t.open_licenses()
	assert_false(t.menu_shown(), "unter den Lizenzen")
	t.license_screen.close()
	t._process(0.0)
	assert_true(t.menu_shown())
	t.show_loading()
	assert_false(t.menu_shown(), "unter der Ladeanzeige")


func test_title_texts_in_english() -> void:
	TranslationServer.set_locale("en")
	var t: TitleScreen = _title()
	assert_eq(t.button("New").text, "New game")
	for l: Node in t.find_children("*", "Label", true, false):
		var text: String = (l as Label).text
		assert_false(text.begins_with("TITLE_") or text.begins_with("SLOT_"), "Key: %s" % text)


func test_new_game_warns_before_overwriting() -> void:
	_save_slot(1, 1.0e6)
	var t: TitleScreen = _title()
	watch_signals(t)
	assert_false(t.button("Load").disabled, "ein Stand ist ladbar")
	t.button("New").pressed.emit()
	var p: SaveSlotsPanel = t.slots_panel
	assert_true(p.visible and p.mode == SaveSlotsPanel.Mode.NEW)
	assert_false(p.delete_button(1).visible, "kein Löschen beim neuen Spiel")
	p.main_button(1).pressed.emit()
	assert_signal_not_emitted(t, "start_requested", "belegter Platz: erst warnen")
	assert_eq(p.armed_slot(), 1)
	assert_eq(p.main_button(1).text, tr("SLOT_OVERWRITE_CONFIRM"))
	assert_eq(p.detail_text(1), tr("SLOT_OVERWRITE_WARN"))
	p.main_button(1).pressed.emit()
	assert_signal_emitted_with_parameters(t, "start_requested", [1, true])
	assert_true(t.is_loading(), "Ladeanzeige")


## Alter Einzelstand (vor den Plätzen): erscheint im Menü als belegter Platz 1, damit
## „Neues Spiel“ dort warnt und „Spiel laden“ ihn anbietet (statt ihn stumm zu löschen).
func test_legacy_save_shows_as_slot_one() -> void:
	var legacy: SaveStore = SaveStore.new(SaveManager.slots.legacy_path())
	var s: GameState = GameState.new_game(defs)
	s.felled = 5.0e5
	assert_eq(legacy.save_state(s, 1.8e9), OK)
	var t: TitleScreen = _title()
	watch_signals(t)
	assert_false(legacy.has_save(), "nach Platz 1 übernommen")
	assert_true(SaveManager.slots.store(1).has_save())
	assert_false(t.button("Load").disabled, "alter Stand ist ladbar")
	assert_true(t.slots_panel.info(1).used)
	t.open_new_game()
	t.slots_panel.main_button(1).pressed.emit()
	assert_signal_not_emitted(t, "start_requested", "alter Stand: erst warnen")
	assert_eq(t.slots_panel.armed_slot(), 1)
	for path: String in [legacy.path, legacy.backup_path()]:
		DirAccess.remove_absolute(path)


func test_new_game_on_empty_slot_starts_at_once() -> void:
	var t: TitleScreen = _title()
	watch_signals(t)
	t.open_new_game()
	t.slots_panel.main_button(3).pressed.emit()
	assert_signal_emitted_with_parameters(t, "start_requested", [3, true])


func test_load_shows_date_and_progress_and_deletes_with_confirmation() -> void:
	_save_slot(2, 2.4e7)
	var t: TitleScreen = _title()
	watch_signals(t)
	t.button("Load").pressed.emit()
	var p: SaveSlotsPanel = t.slots_panel
	assert_true(p.visible and p.mode == SaveSlotsPanel.Mode.LOAD)
	assert_true(p.main_button(1).disabled, "leerer Platz nicht ladbar")
	assert_false(p.main_button(2).disabled)
	assert_true(p.detail_text(2).contains("Uhr"), "Datum: %s" % p.detail_text(2))
	assert_true(p.detail_text(2).contains("15"), "Spielzeit: %s" % p.detail_text(2))
	assert_almost_eq(p.info(2).felled, 2.4e7, 1e-6)
	var progress: Label = (
		p.find_child("Slot2", true, false).find_children("*", "Label", true, false)[2]
	)
	assert_true(progress.text.contains("Mio."), "Fortschritt: %s" % progress.text)
	assert_true(progress.text.contains(tr("TOOL_TOOTHPICK_NAME")), "Werkzeug")
	assert_true(progress.text.contains(tr("SLOT_PROGRESS_HAND").get_slice("·", 1).strip_edges()))
	# Löschen braucht zwei Klicks.
	p.delete_button(2).pressed.emit()
	assert_true(SaveManager.slots.store(2).has_save(), "erst nachfragen")
	assert_eq(p.detail_text(2), tr("SLOT_DELETE_WARN"))
	p.delete_button(2).pressed.emit()
	assert_false(SaveManager.slots.store(2).has_save(), "gelöscht")
	assert_true(t.button("Load").disabled, "nichts mehr zu laden")
	_save_slot(1, 10.0)
	t.reload_slots()
	p.main_button(1).pressed.emit()
	assert_signal_emitted_with_parameters(t, "start_requested", [1, false])


func test_esc_closes_title_subpages() -> void:
	var t: TitleScreen = _title()
	t.open_load_game()
	t._unhandled_input(_esc())
	assert_false(t.slots_panel.visible, "Esc schließt die Plätze")
	t.open_licenses()
	t._unhandled_input(_esc())
	assert_false(t.license_screen.visible, "Esc schließt die Lizenzen")
	t.open_settings()
	assert_true(t.settings.visible)
	t.settings._unhandled_input(_esc())
	assert_false(t.settings.visible, "Esc schließt die Einstellungen")
	assert_false(t.subpage_open())


func test_pause_menu_buttons_and_esc() -> void:
	var m: PauseMenu = PauseMenu.new()
	add_child_autofree(m)
	watch_signals(m)
	m._unhandled_input(_esc())
	assert_true(m.is_open(), "Esc öffnet")
	assert_signal_emitted(m, "opened")
	for id: String in ["Resume", "Save", "Settings", "MainMenu", "Quit"]:
		assert_not_null(m.button(id), id)
		assert_false(m.button(id).text.begins_with("PAUSE_"), "%s übersetzt" % id)
	m.button("Save").pressed.emit()
	assert_signal_emitted(m, "save_requested")
	m.button("MainMenu").pressed.emit()
	assert_signal_emitted(m, "main_menu_requested")
	m.button("Quit").pressed.emit()
	assert_signal_emitted(m, "quit_requested")
	m.button("Settings").pressed.emit()
	assert_true(m.settings.visible, "Einstellungen als Unterseite")
	m.settings._unhandled_input(_esc())
	assert_false(m.settings.visible, "Esc schließt zuerst die Einstellungen")
	assert_true(m.is_open(), "Esc-Menü bleibt")
	m.button("Resume").pressed.emit()
	assert_false(m.is_open(), "Weiterspielen schließt")
	assert_signal_emitted(m, "closed")
	m.can_open = func() -> bool: return false
	m._unhandled_input(_esc())
	assert_false(m.is_open(), "über anderen Dialogen nicht")


## Start über das Hauptmenü, Esc-Menü „Zum Hauptmenü“ (sichert, Szene frei, keine hängenden
## Verbindungen), dann ein neues Spiel auf einem anderen Platz und das erste wieder laden.
func test_app_round_trip_without_leaks() -> void:
	var app: App = APP.instantiate() as App
	add_child_autofree(app)
	await get_tree().process_frame
	assert_eq(app.screen(), App.SCREEN_TITLE, "Start im Hauptmenü")
	assert_false(GameManager.is_running(), "noch keine Partie")
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE, "Maus frei")
	var base_gm: int = _connections(GameManager)
	var base_audio: int = _connections(AudioManager)
	await app.start_game(1, true)
	assert_eq(app.screen(), App.SCREEN_GAME)
	assert_true(GameManager.is_running() and GameManager.persist, "Partie des Spielers")
	assert_eq(SaveManager.active_slot, 1)
	var game: Node = app.game
	assert_not_null(game.get_node("World"))
	assert_gt(_connections(GameManager), base_gm, "Spielszene hängt an den Signalen")
	await get_tree().process_frame
	GameManager.session.state.felled = 1234.0
	var pause: PauseMenu = game.get_node("UI/PauseMenu") as PauseMenu
	pause.open()
	pause.button("Save").pressed.emit()
	assert_true(pause.status_text().contains("Geschäftsjahr 1"), pause.status_text())
	GameManager.session.state.felled = 2345.0
	pause.button("MainMenu").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(app.screen(), App.SCREEN_TITLE, "zurück im Hauptmenü")
	assert_false(is_instance_valid(game), "Spielszene freigegeben")
	assert_false(GameManager.is_running(), "Partie beendet")
	assert_almost_eq(SaveManager.slots.info(1, GameManager.defs).felled, 2345.0, 1e-9, "gesichert")
	assert_eq(_connections(GameManager), base_gm, "keine Verbindungen übrig (GameManager)")
	assert_eq(_connections(AudioManager), base_audio, "keine Verbindungen übrig (AudioManager)")
	assert_false(get_viewport().disable_3d)
	assert_false(app.title.button("Load").disabled, "Platz 1 ladbar")
	# Andere Partie auf Platz 2, dann zurück und Platz 1 laden.
	await app.start_game(2, true)
	assert_almost_eq(GameManager.session.state.felled, 0.0, 1e-9, "neues Spiel")
	(app.game.get_node("UI/PauseMenu") as PauseMenu).main_menu_requested.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(app.screen(), App.SCREEN_TITLE)
	await app.start_game(1, false)
	assert_almost_eq(GameManager.session.state.felled, 2345.0, 1e-9, "Platz 1 geladen")
	assert_true(SaveManager.slots.store(2).has_save(), "Platz 2 bleibt")


func test_backgrounds_random_and_switch_on_loading() -> void:
	var t: TitleScreen = _title()
	assert_eq(TitleScreen.BG_PATHS.size(), 5)
	for path: String in TitleScreen.BG_PATHS:
		assert_not_null(ToonTheme.ui_texture(path), path)
	t.set_background(3)
	assert_eq(t.bg_index, 3)
	var bg: TextureRect = t.find_child("Background", true, false) as TextureRect
	assert_eq(bg.texture, ToonTheme.ui_texture(TitleScreen.BG_PATHS[3]))
	for i: int in 20:
		assert_ne(t.random_other_background(), 3)
	t.show_loading()
	assert_ne(t.bg_index, 3, "Ladebildschirm würfelt einen anderen Hintergrund")
	t.hide_loading()

extends GutTest
## Debug-Menü (M2 Teil D, scenes/ui/debug_menu.tscn): F4, Aktionen über den GameManager,
## Checkpoint laden, Texte übersetzt, in Release-Builds nicht vorhanden.

const SCENE: PackedScene = preload("res://scenes/ui/debug_menu.tscn")
const SLOT: String = "user://test_debug_menu/slot.json"

var menu: DebugMenu


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	menu = SCENE.instantiate() as DebugMenu
	menu.slot_path = SLOT
	add_child(menu)
	await get_tree().process_frame


func after_each() -> void:
	menu.queue_free()
	await get_tree().process_frame
	GameManager.stop()
	DirAccess.remove_absolute(SLOT)
	DirAccess.remove_absolute(SLOT.get_base_dir())


func test_available_in_debug_build_and_closed_by_default() -> void:
	assert_true(OS.is_debug_build(), "Tests laufen im Debug-Build")
	assert_true(menu.available)
	assert_false(menu.is_open())


func test_f4_toggles() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_F4
	ev.keycode = KEY_F4
	ev.pressed = true
	assert_true(ev.is_action_pressed("toggle_debug"), "F4 ist toggle_debug")
	menu._unhandled_key_input(ev)
	assert_true(menu.is_open())
	menu._unhandled_key_input(ev)
	assert_false(menu.is_open())


func test_actions_change_state() -> void:
	menu.set_open(true)
	var st: GameState = GameManager.session.state
	menu.press("money")
	assert_eq(st.capital, 100.0)
	assert_ne(menu.status_text(), "")
	st.bought["p1"] = 1
	menu.press("skip_60")
	assert_almost_eq(st.play_time_s, 60.0, 1e-6)
	menu.press("skip_3600")
	assert_almost_eq(st.play_time_s, 3660.0, 1e-6)
	menu.press("unlock_producer")
	assert_eq(st.get_bought("p2"), 1)
	menu.press("next_stage")
	assert_gte(st.felled, GameManager.defs.zoom_thresholds()[0])


func test_time_scale_buttons() -> void:
	menu.set_open(true)
	var b: Button = menu.find_child("Scale2", true, false) as Button
	assert_not_null(b)
	b.pressed.emit()
	assert_eq(GameManager.time_scale, 100.0)
	menu.refresh()
	assert_true(b.button_pressed, "aktive Stufe markiert")


func test_checkpoint_and_slot() -> void:
	menu.set_open(true)
	assert_true(menu.button("slot_load").disabled, "noch kein Slot")
	menu.press("load_p5")
	assert_gte(GameManager.session.state.get_bought("p5"), 1)
	assert_false(GameManager.persist)
	menu.press("slot_save")
	assert_true(FileAccess.file_exists(SLOT))
	GameManager.session.state.bought["p5"] = 0
	assert_false(menu.button("slot_load").disabled)
	menu.press("slot_load")
	assert_gte(GameManager.session.state.get_bought("p5"), 1)
	assert_true(menu.button("back_to_save").disabled, "Werkzeug-Partie hat keinen Spielstand")


func test_texts_are_translated() -> void:
	TranslationServer.set_locale("de")
	menu.set_open(true)
	for b: Node in menu.find_children("*", "Button", true, false):
		var text: String = (b as Button).text
		assert_false(text.begins_with("DEBUG_"), "übersetzt: %s" % text)
		assert_ne(text, "")
	var title: Label = menu.find_children("*", "Label", true, false)[0] as Label
	assert_eq(title.text, "Debug-Menü (F4)")


func test_removed_in_release_build() -> void:
	var m: DebugMenu = DebugMenu.new()
	m.available = false
	add_child(m)
	await get_tree().process_frame
	assert_false(is_instance_valid(m), "entfernt sich selbst")


## Paket Q (N5): Bei 1280x720 bleibt das Menü im Bild (der Inhalt scrollt), Knopftexte brechen
## um statt abgeschnitten zu werden.
func test_fits_on_a_small_screen() -> void:
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.size = Vector2(1280, 720)
	menu.set_open(true)
	await get_tree().process_frame
	var r: Rect2 = menu.panel_rect()
	assert_lte(r.end.y, 720.0, "unten im Bild: %s" % r)
	assert_lte(r.end.x, 1280.0)
	for b: Button in menu.find_children("Button_*", "Button", true, false):
		assert_false(b.clip_text, "%s abgeschnitten" % b.name)

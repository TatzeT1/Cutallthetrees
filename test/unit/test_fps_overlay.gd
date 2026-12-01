extends GutTest
## FPS-Overlay (Paket P): F3 blendet es ein und aus, Text über Übersetzungs-Key.

var overlay: FpsOverlay


func before_each() -> void:
	overlay = FpsOverlay.new()
	add_child(overlay)
	await get_tree().process_frame


func after_each() -> void:
	overlay.queue_free()
	await get_tree().process_frame


func test_f3_toggles_overlay() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_F3
	ev.keycode = KEY_F3
	ev.pressed = true
	assert_true(ev.is_action_pressed("toggle_fps"), "F3 ist toggle_fps")
	assert_false(overlay.visible, "standardmäßig aus")
	overlay._unhandled_key_input(ev)
	assert_true(overlay.visible)
	assert_ne(overlay.text, "", "Text gesetzt")
	assert_true(overlay.text.contains("FPS"))
	overlay._unhandled_key_input(ev)
	assert_false(overlay.visible)


func test_grouped_thousands() -> void:
	assert_eq(FpsOverlay._grouped(999), "999")
	assert_eq(FpsOverlay._grouped(1234567), "1 234 567")

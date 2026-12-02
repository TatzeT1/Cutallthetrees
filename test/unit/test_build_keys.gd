extends GutTest
## Tastenbelegung des Bau-Modus (M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2) und das Kürzel
## Strg+Z (Undo) ohne Fenster: Zuordnung Taste -> Aktion.


func test_toggle_rotate_pipette_demolish_card() -> void:
	assert_eq(BuildKeys.resolve(KEY_B), BuildKeys.Act.TOGGLE)
	assert_eq(BuildKeys.resolve(KEY_R), BuildKeys.Act.ROTATE)
	assert_eq(BuildKeys.resolve(KEY_R, false, true), BuildKeys.Act.ROTATE_BACK)
	assert_eq(BuildKeys.resolve(KEY_Q), BuildKeys.Act.PIPETTE)
	assert_eq(BuildKeys.resolve(KEY_X), BuildKeys.Act.DEMOLISH)
	assert_eq(BuildKeys.resolve(KEY_E), BuildKeys.Act.CARD)
	assert_eq(BuildKeys.resolve(KEY_ESCAPE), BuildKeys.Act.CANCEL)


func test_undo_copy_paste_need_ctrl() -> void:
	assert_eq(BuildKeys.resolve(KEY_Z, true), BuildKeys.Act.UNDO, "Strg+Z")
	assert_eq(BuildKeys.resolve(KEY_C, true), BuildKeys.Act.COPY, "Strg+C")
	assert_eq(BuildKeys.resolve(KEY_V, true), BuildKeys.Act.PASTE, "Strg+V")
	assert_eq(BuildKeys.resolve(KEY_Z), BuildKeys.Act.NONE, "Z allein tut nichts")
	assert_eq(BuildKeys.resolve(KEY_C), BuildKeys.Act.NONE)
	# Mit Strg gibt es kein R und kein Q (kein Drehen und keine Pipette aus Versehen).
	assert_eq(BuildKeys.resolve(KEY_R, true), BuildKeys.Act.NONE)
	assert_eq(BuildKeys.resolve(KEY_Q, true), BuildKeys.Act.NONE)


func test_ctrl_alone_switches_the_corner() -> void:
	assert_eq(BuildKeys.resolve(KEY_CTRL, true), BuildKeys.Act.CORNER)
	assert_eq(BuildKeys.resolve(KEY_CTRL), BuildKeys.Act.CORNER)


func test_digits_select_groups_one_to_nine() -> void:
	for i: int in 9:
		var key: Key = (KEY_1 + i) as Key
		assert_eq(BuildKeys.resolve(key), BuildKeys.Act.GROUP)
		assert_eq(BuildKeys.group_of(key), i)
	assert_eq(BuildKeys.group_of(KEY_0), -1)
	assert_eq(BuildKeys.group_of(KEY_B), -1)
	assert_eq(BuildKeys.resolve(KEY_1, true), BuildKeys.Act.NONE, "Strg+1 gehört nicht uns")
	assert_eq(BuildKeys.GROUP_KEYS.size(), BuildPalette.group_count())


func test_toggle_action_is_bound_to_b_and_free() -> void:
	assert_true(InputMap.has_action("toggle_build"), "Aktion toggle_build in project.godot")
	var keys: Array[int] = []
	for ev: InputEvent in InputMap.action_get_events("toggle_build"):
		keys.append((ev as InputEventKey).physical_keycode)
	assert_eq(keys, [KEY_B] as Array[int])
	# Keine andere Aktion liegt auf B.
	for action: StringName in InputMap.get_actions():
		if action == &"toggle_build" or String(action).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(action):
			var k: InputEventKey = ev as InputEventKey
			if k != null:
				assert_ne(k.physical_keycode, KEY_B, "B doppelt belegt: %s" % action)

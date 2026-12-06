extends GutTest
## Werkzeug-Rad und Werkzeug-Kacheln im Inventar (Entscheidung 2026-12-06): das Rad zeigt genau
## die gekauften Werkzeuge, Wählen rüstet über den Befehl `tool_equip` aus, die Taste ist belegt
## und kollidiert mit keiner anderen Aktion. Neues Spiel ohne Speichern.


func before_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()
	GameManager.start_new(false)
	_state().capital = 1.0e12


func after_each() -> void:
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _buy(id: String) -> void:
	ShopAccess.to_counter(GameManager.defs, _state().host())
	var r: CommandResult = GameManager.submit(GameCommand.shop_buy(id))
	assert_true(r.ok, "Kauf " + id + ": " + str(r.reason))


func test_wheel_lists_exactly_the_owned_tools() -> void:
	var defs: Defs = GameManager.defs
	var wheel: ToolWheel = ToolWheel.new()
	add_child_autofree(wheel)
	wheel.open()
	assert_eq(wheel.tool_ids(), PackedStringArray([defs.tools[0].id]), "am Anfang nur K1")
	wheel.close()
	_buy(defs.tools[3].id)
	wheel.open()
	assert_eq(wheel.tool_ids(), PackedStringArray([defs.tools[0].id, defs.tools[3].id]))
	assert_eq(wheel.active_id(), defs.tools[3].id, "Kauf macht das Werkzeug aktiv")


func test_choosing_equips_through_the_command() -> void:
	var defs: Defs = GameManager.defs
	_buy(defs.tools[3].id)
	var wheel: ToolWheel = ToolWheel.new()
	add_child_autofree(wheel)
	wheel.chosen.connect(func(id: String) -> void: GameManager.submit(GameCommand.tool_equip(id)))
	wheel.open()
	wheel.choose(defs.tools[0].id)
	assert_false(wheel.is_open(), "Wählen schließt das Rad")
	assert_eq(_state().tool_level, 0, "K1 ist wieder aktiv, obwohl K4 gekauft bleibt")
	assert_true(ToolKit.owns(_state(), 3))
	assert_eq(ToolKit.best(_state()), 3)


func test_tool_wheel_key_is_bound_and_unique() -> void:
	assert_true(InputMap.has_action(ToolWheel.ACTION))
	var mine: Array[int] = []
	for ev: InputEvent in InputMap.action_get_events(ToolWheel.ACTION):
		mine.append((ev as InputEventKey).physical_keycode)
	assert_eq(mine.size(), 1)
	for action: StringName in InputMap.get_actions():
		if action == StringName(ToolWheel.ACTION) or String(action).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(action):
			var k: InputEventKey = ev as InputEventKey
			if k != null:
				assert_ne(k.physical_keycode, mine[0], "Taste doppelt belegt: %s" % action)


func test_inventory_shows_owned_tools_and_equips_on_click() -> void:
	var defs: Defs = GameManager.defs
	_buy(defs.tools[2].id)
	var w: InventoryWindow = InventoryWindow.new()
	add_child_autofree(w)
	w.set_deferred("size", Vector2(1280, 720))
	assert_true(w.open())
	assert_eq(w.tool_ids, PackedStringArray([defs.tools[0].id, defs.tools[2].id]))
	assert_true(w.equip(defs.tools[0].id))
	assert_eq(_state().tool_level, 0)
	assert_true(w.equip(defs.tools[2].id))
	assert_eq(_state().tool_level, 2)
	assert_false(w.equip(defs.tools[5].id), "nicht gekauft: nicht ausrüstbar")
	assert_eq(_state().tool_level, 2)

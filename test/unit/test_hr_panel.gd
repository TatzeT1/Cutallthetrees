extends GutTest
## HR-Tafel (W3, [HrPanel]): Fenster öffnet, listet Gruppen und Ziele, Knöpfe teilen Köpfe zu
## (Befehl `hr_assign`), Texte in DE und EN.

var panel: HrPanel


func before_each() -> void:
	GameManager.stop()
	TranslationServer.set_locale("de")
	GameManager.start_new(false)
	GameManager.defs.base.enforce_rooms = false
	var st: GameState = GameManager.session.state
	st.capital = 1.0e6
	st.refinement_level = 1
	st.bought["p1"] = 5
	st.progress.piles.crews = {"carrier": 8, "forwarder": 3, "truck": 1}
	var s: GameSession = GameManager.session
	assert_gt(FactoryChain.place(s, "intake", 60, -38), 0)
	panel = HrPanel.new()
	add_child_autofree(panel)


func after_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()


func _line(kind: String, target: String) -> Control:
	var node: Node = panel.find_child("Line_%s_%s" % [kind, target.replace(":", "_")], true, false)
	return node as Control


func _press(line: Control, button: String) -> void:
	var b: Button = line.get_node(button) as Button
	assert_false(b.disabled, button + " bedienbar")
	b.pressed.emit()


func test_opens_and_lists_groups_and_targets() -> void:
	panel.set_open(true)
	assert_true(panel.is_open)
	assert_true(panel.visible)
	var text: String = panel.text()
	assert_string_contains(text, "Fäll-Crews")
	assert_string_contains(text, "Träger")
	assert_string_contains(text, "Rückezüge")
	assert_string_contains(text, "Lkw-Flotte")
	assert_string_contains(text, "Holzhändler")
	assert_string_contains(text, "Lager")
	var id: int = WorldIntakes.target_ids(GameManager.session.defs, GameManager.session.state)[0]
	assert_string_contains(text, "Annahme Nr. %d" % id)
	assert_not_null(_line("carrier", HrBoard.intake_target(id)))
	assert_null(_line("truck", HrBoard.intake_target(id)), "Lkw: keine Annahme als Ziel")
	assert_not_null(_line("truck", HrBoard.TRADER))


func test_buttons_assign_and_unassign() -> void:
	panel.set_open(true)
	var board: HrBoard = GameManager.session.state.progress.hr
	_press(_line("carrier", HrBoard.TRADER), "Plus")
	_press(_line("carrier", HrBoard.TRADER), "Plus")
	assert_eq(board.count("carrier", HrBoard.TRADER), 2)
	_press(_line("carrier", HrBoard.STORE), "All")
	assert_eq(board.count("carrier", HrBoard.STORE), 6, "Rest ins Lager")
	var plus: Button = _line("carrier", HrBoard.TRADER).get_node("Plus") as Button
	assert_true(plus.disabled, "keine freien Köpfe mehr")
	_press(_line("carrier", HrBoard.TRADER), "Minus")
	assert_eq(board.count("carrier", HrBoard.TRADER), 1)
	var auto: Label = panel.find_child("Auto_carrier", true, false).get_node("N") as Label
	assert_eq(auto.text, "1")


func test_english_texts() -> void:
	TranslationServer.set_locale("en")
	panel.set_open(true)
	var text: String = panel.text()
	assert_string_contains(text, "Timber buyer")
	assert_string_contains(text, "Standby")
	assert_string_contains(text, "Vehicles")
	assert_false(text.contains("HR_"), "keine rohen Keys")


func test_escape_and_not_running() -> void:
	panel.set_open(true)
	panel.set_open(false)
	assert_false(panel.visible)
	GameManager.stop()
	panel.set_open(true)
	assert_false(panel.is_open, "ohne Spiel kein Fenster")

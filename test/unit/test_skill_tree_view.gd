extends GutTest
## Wachstumsstrategie-Ansicht und Cartoon-HUD (M5.5 Teil 5): Öffnen per Tab, Knoten aus dem
## SkillTree, Kauf per Klick (meldet purchased), Zoom auf den Zeiger, Sprung zur Empfehlung,
## Tooltip-Karte, Kaufmodus; HUD mit höchstens sechs Dauer-Elementen, Hochzählen, Kompass,
## Kontext-Hinweis und Baum-Knopf. Neues Spiel ohne Speichern.

var view: SkillTreeView
var fmt: NumberFormat


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	fmt = GameManager.number_format
	view = (load("res://scenes/ui/skill_tree.tscn") as PackedScene).instantiate() as SkillTreeView
	add_child_autofree(view)
	await wait_process_frames(2)


func after_each() -> void:
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _press_tab() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.keycode = KEY_TAB
	ev.pressed = true
	view._unhandled_key_input(ev)


func test_tab_opens_and_closes() -> void:
	assert_false(view.is_open)
	assert_false(view.visible)
	watch_signals(view)
	_press_tab()
	assert_true(view.is_open)
	assert_true(view.visible)
	assert_signal_emitted(view, "toggled")
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_STOP, "fängt die Maus ab")
	view.can_open = func() -> bool: return false
	_press_tab()
	assert_false(view.is_open, "Schließen geht immer")
	_press_tab()
	assert_false(view.is_open, "can_open verhindert das Öffnen")


func test_nodes_and_buy_by_click() -> void:
	# P1 (800 $) und danach P2 (≈ 2.500 $) bezahlbar.
	_state().capital = 4000.0
	view.set_open(true)
	assert_not_null(view.layout())
	var s: SkillTree.Status = view.node_status("p1")
	assert_eq(s.state, SkillTree.State.AFFORDABLE)
	assert_eq(view.node_status("p3").state, SkillTree.State.HIDDEN, "zwei Stufen voraus verborgen")
	watch_signals(GameManager)
	var at: Vector2 = view.node_screen_position("p1")
	for pressed: bool in [true, false]:
		var mb: InputEventMouseButton = InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = at
		view._gui_input(mb)
	assert_eq(_state().get_bought("p1"), 1, "Klick auf den Knoten kauft")
	assert_signal_emitted(GameManager, "purchased")
	assert_eq(view.node_status("p2").state, SkillTree.State.AFFORDABLE, "neu bewertet")


func test_drag_pans_without_buying() -> void:
	_state().capital = 1000.0
	view.set_open(true)
	var before: Vector2 = view.pan
	var at: Vector2 = view.node_screen_position("p1")
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	view._gui_input(down)
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = at + Vector2(-120, 0)
	view._gui_input(move)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = at + Vector2(-120, 0)
	view._gui_input(up)
	assert_eq(_state().get_bought("p1"), 0, "Ziehen kauft nicht")
	assert_ne(view.pan, before, "Ziehen verschiebt")


func test_zoom_on_pointer_and_limits() -> void:
	view.set_open(true)
	var p: Vector2 = view.node_screen_position("p1")
	var tree_p: Vector2 = view.to_tree(p)
	view.zoom_at(p, 1.5)
	assert_almost_eq(view.to_tree(p).x, tree_p.x, 0.5, "der Punkt unter dem Zeiger bleibt stehen")
	for i: int in 30:
		view.zoom_at(p, 2.0)
	assert_eq(view.zoom, SkillTreeView.ZOOM_MAX)
	for i: int in 30:
		view.zoom_at(p, 0.5)
	assert_eq(view.zoom, SkillTreeView.ZOOM_MIN)


func test_recommended_focus_and_card() -> void:
	_state().capital = 1000.0
	view.set_open(true)
	var rec: String = view.recommended_node()
	assert_ne(rec, "")
	view.focus_recommended()
	# Mittig, höchstens um die Ausweichstrecke der Schilderleiste versetzt (M5.8: mit sechs Pfaden
	# liegt am Start oft ein Knoten unter der Leiste, die Ansicht weicht dann nach rechts aus).
	var tol: float = SkillTreeLayout.COLUMN_STEP * 0.6 * view.zoom + 1.0
	assert_almost_eq(view.node_screen_position(rec).x, view.size.x * 0.5, tol, "Empfehlung mittig")
	view.hover_node("p1")
	var card: SkillNodeCard = view.find_child("NodeCard", true, false) as SkillNodeCard
	assert_true(card.visible)
	assert_eq(card.node_id, "p1")
	var texts: String = ""
	for l: Node in card.find_children("*", "Label", true, false):
		texts += (l as Label).text + "|"
	assert_string_contains(texts, tr("PROD_P1_NAME"))
	assert_string_contains(texts, fmt.money(view.node_status("p1").cost))


## Paket Q (M5): Weit fortgeschritten sind die Pfad-Schilder links aus dem Bild. Statt
## angeschnittener Schilder steht dann die feste Leiste am Rand, keine Knoten stecken halb
## darunter, und ein Klick in die Leiste kauft nichts.
func test_rail_replaces_cut_signs_and_clears_its_edge() -> void:
	var st: GameState = _state()
	for p: String in ["p1", "p2", "p3", "p4", "p5", "p6", "p7"]:
		st.bought[p] = 40
	st.felled = 2.0e9
	st.capital = 1.0e15
	view.size = Vector2(1280, 720)
	view.set_open(true)
	assert_true(view.rail_active(), "Schilder wären angeschnitten: Leiste aktiv")
	assert_eq(view.nodes_cut_by_rail(), PackedStringArray(), "kein Knoten halb unter der Leiste")
	watch_signals(GameManager)
	for y: float in [150.0, 300.0, 450.0, 600.0]:
		var at: Vector2 = Vector2(SkillTreeRail.WIDTH * 0.5, y)
		view._gui_input(_click(at, true))
		view._gui_input(_click(at, false))
	assert_signal_not_emitted(GameManager, "purchased", "Klick in die Leiste kauft nichts")
	view.set_open(false)
	GameManager.stop()
	GameManager.start_new(false)
	view.set_open(true)
	assert_false(view.rail_active(), "am Anfang stehen die Schilder ganz im Bild")


func _click(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = at
	ev.pressed = pressed
	return ev


func test_buy_mode_buttons() -> void:
	_state().capital = 1.0e6
	view.set_open(true)
	var b: Button = view.find_child("Mode_10", true, false) as Button
	b.pressed.emit()
	assert_eq(GameManager.session.shop.buy_mode, 10)
	assert_true(view.buy_node("p1"))
	assert_eq(_state().get_bought("p1"), 10, "×10 kauft zehn")
	GameManager.session.shop.set_buy_mode(1)


func test_icons_resolve_for_every_node() -> void:
	for n: SkillTree.SkillNode in GameManager.session.tree.nodes():
		var path: String = SkillIcons.path_for(n)
		assert_true(ResourceLoader.exists(path), "%s hat ein Icon (%s)" % [n.id, path])
		assert_not_null(SkillIcons.texture(n))
	assert_true(
		SkillIcons.path_for(_fake_node()).begins_with(SkillIcons.FALLBACK_DIR), "Platzhalter"
	)
	assert_not_null(SkillIcons.hud("capital"))
	assert_null(SkillIcons.named("gibt_es_nicht"))


func _fake_node() -> SkillTree.SkillNode:
	var n: SkillTree.SkillNode = SkillTree.SkillNode.new()
	n.id = "neu"
	n.kind = SkillTree.KIND_UPGRADE
	n.icon_ids = ["gibt_es_nicht"]
	return n


func test_hud_permanent_elements_and_count_up() -> void:
	# Skilltree schon frei, damit die Meldung „eingerichtet“ den Hinweis unten nicht überlagert.
	_state().progress.tree_unlocked = true
	var hud: Hud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate() as Hud
	add_child_autofree(hud)
	await wait_process_frames(2)
	var perm: PackedStringArray = hud.permanent_elements()
	assert_lte(perm.size(), HudModel.MAX_PERMANENT, "höchstens sechs Dauer-Elemente: %s" % perm)
	for id: String in HudModel.PERMANENT:
		assert_true(perm.has(id), "%s dauerhaft sichtbar" % id)
	var capital: Label = hud.get_node("%CapitalValue") as Label
	assert_eq(capital.text, fmt.money(_state().capital))
	_state().capital += 5000.0
	hud.refresh()
	await wait_process_frames(1)
	assert_ne(capital.text, fmt.money(_state().capital), "zählt hoch statt zu springen")
	await wait_seconds(HudModel.COUNT_SECONDS + 0.1)
	assert_eq(capital.text, fmt.money(_state().capital))
	var h: HudModel.Hint = HudModel.Hint.new()
	h.cap = "E"
	h.key = "HINT_CAP_ENTER"
	h.arg_key = "VEH_PICKUP_NAME"
	hud.set_context(h)
	assert_string_contains(hud.hint_key(), tr("VEH_PICKUP_NAME"))
	hud.flash_hint("HINT_NO_TARGET")
	assert_eq(hud.hint_key(), "HINT_NO_TARGET")
	var targets: Dictionary[String, Vector2] = {HudModel.MARK_BASE: Vector2(0, -500)}
	hud.update_compass(0.0, Vector2.ZERO, targets, 120.0)
	assert_eq(hud.compass().markers.size(), 1)
	hud.set_vehicle_readout("800 m")
	assert_eq(hud.vehicle_readout(), "800 m")
	hud.refresh(true)
	var count: Label = hud.find_child("TreeCount", true, false) as Label
	assert_eq(count.text, str(GameManager.session.tree.affordable_count(fmt)))

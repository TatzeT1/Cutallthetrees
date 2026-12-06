extends GutTest
## Große Fenster (Kasino, Kartentisch inkl. Röhren-Ausbau, Inventar, Einstellungen, Personal,
## Werkzeug-Rad, Hand-Fäll-HUD) liegen bei jeder Inhaltsgröße vollständig im Bild. Die Inhaltsgröße
## ist durch `viewport 1600x900` + `expand` mindestens 1600x900; 1280x720 dient als Reserve.
## Vorbild: `test_shop_window.gd` (`test_window_fits_inside_viewport_sizes`).

const VIEWS: Array[Vector2] = [Vector2(1600, 900), Vector2(1600, 1200), Vector2(1280, 720)]
const TOL: float = 1.0


func before_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 1.0e12
	st.refinement_level = 3


func after_each() -> void:
	GameManager.stop()


func _host(view: Vector2) -> Control:
	var host: Control = Control.new()
	host.size = view
	add_child_autofree(host)
	return host


## Das zentrierte Fenster (Kind des Halters nach dem Abdunkler) eines Overlays.
func _panel_of(overlay: Control) -> Control:
	return overlay.get_child(1).get_child(0) as Control


func _inside(r: Rect2, view: Vector2) -> bool:
	return (
		r.position.x >= -TOL
		and r.position.y >= -TOL
		and r.end.x <= view.x + TOL
		and r.end.y <= view.y + TOL
	)


## Alle sichtbaren Knöpfe außerhalb von Bildlaufflächen liegen im Bild.
func _check_buttons(node: Node, view: Vector2, what: String) -> void:
	for c: Node in node.get_children():
		if c is ScrollContainer:
			continue
		var ctl: Control = c as Control
		if ctl != null and not ctl.visible:
			continue
		var b: BaseButton = c as BaseButton
		if b != null and b.is_visible_in_tree():
			var r: Rect2 = WindowFit.visual_rect(b)
			assert_true(_inside(r, view), "%s: Knopf %s außerhalb: %s" % [what, b.name, r])
		_check_buttons(c, view, what)


func _check_overlay(overlay: Control, view: Vector2, what: String) -> void:
	await wait_process_frames(3)
	var p: Control = _panel_of(overlay)
	var r: Rect2 = WindowFit.visual_rect(p)
	assert_true(_inside(r, view), "%s bei %s: Fenster %s" % [what, view, r])
	_check_buttons(p, view, what)


func test_window_fit_scale() -> void:
	assert_eq(WindowFit.scale_for(Vector2(500, 400), Vector2(800, 600)), 1.0, "passt: 1")
	assert_almost_eq(WindowFit.scale_for(Vector2(1000, 400), Vector2(800, 600)), 0.8, 0.001)
	assert_almost_eq(WindowFit.scale_for(Vector2(500, 1000), Vector2(800, 500)), 0.5, 0.001)
	assert_gte(WindowFit.scale_for(Vector2(5000, 5000), Vector2(100, 100)), WindowFit.MIN_SCALE)


func test_casino_fits() -> void:
	for view: Vector2 in VIEWS:
		for table: String in [CasinoLayout.ROULETTE, CasinoLayout.BLACKJACK]:
			var host: Control = _host(view)
			var c: CasinoOverlay = CasinoOverlay.new()
			host.add_child(c)
			assert_true(c.open(table), "Kasino öffnet: " + table)
			await _check_overlay(c, view, "Kasino " + table)


func test_map_table_fits_with_tube() -> void:
	GameManager.session.state.base.tube.level = 2
	for view: Vector2 in VIEWS:
		var host: Control = _host(view)
		var m: MapTableOverlay = MapTableOverlay.new()
		host.add_child(m)
		assert_true(m.open(), "Kartentisch öffnet")
		assert_not_null(m.find_child("TubeCard", true, false), "Röhren-Karte da")
		await _check_overlay(m, view, "Kartentisch")


func test_inventory_fits_with_many_tools() -> void:
	var st: GameState = GameManager.session.state
	for i: int in GameManager.defs.tools.size():
		ToolKit.grant(st, i)
	var me: PlayerState = st.host()
	for id: String in ["beer", "cig", "flask"]:
		me.inv[id] = 3
	for view: Vector2 in VIEWS:
		var host: Control = _host(view)
		var w: InventoryWindow = InventoryWindow.new()
		host.add_child(w)
		assert_true(w.open(), "Inventar öffnet")
		await _check_overlay(w, view, "Inventar")


func test_settings_fits() -> void:
	for view: Vector2 in VIEWS:
		var host: Control = _host(view)
		var s: SettingsMenu = SettingsMenu.new()
		host.add_child(s)
		s.open()
		await _check_overlay(s, view, "Einstellungen")


func test_tool_wheel_fits_with_all_tools() -> void:
	var st: GameState = GameManager.session.state
	for i: int in GameManager.defs.tools.size():
		ToolKit.grant(st, i)
	for view: Vector2 in VIEWS:
		var host: Control = _host(view)
		var w: ToolWheel = ToolWheel.new()
		host.add_child(w)
		w.open()
		await wait_process_frames(3)
		var ring: Control = w.find_child("Ring", true, false) as Control
		for b: Node in ring.get_children():
			if b is Button:
				var r: Rect2 = WindowFit.visual_rect(b as Control)
				assert_true(
					_inside(r, view), "Rad bei %s: %s liegt außerhalb: %s" % [view, b.name, r]
				)


func test_hand_fell_hud_fits() -> void:
	for view: Vector2 in VIEWS:
		var host: Control = _host(view)
		var h: HandFellView = HandFellView.new()
		host.add_child(h)
		await wait_process_frames(2)
		assert_true(_inside(h.panel_rect(), view), "Fäll-HUD bei %s: %s" % [view, h.panel_rect()])


func test_hand_fell_hints_fit_two_lines() -> void:
	var inner: float = HandFellView.PANEL_SIZE.x - 28.0
	for loc: String in ["de", "en"]:
		TranslationServer.set_locale(loc)
		for key: String in [
			"FELL_DIR_HINT", "FELL_NOTCH_HINT_HOLD", "FELL_NOTCH_HINT_TAP", "FELL_CUT_HINT"
		]:
			var w: float = (
				ToonTheme.font(600).get_string_size(tr(key), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
			)
			assert_lt(w, inner * 1.8, "Hinweis %s (%s) passt in zwei Zeilen: %s px" % [key, loc, w])
	TranslationServer.set_locale("de")

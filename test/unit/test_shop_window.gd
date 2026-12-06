extends GutTest
## Shop-Fenster (M5.10): Kacheln kommen aus ShopCatalog.offers, Reiter, Kauf per Befehl
## (Sofortkauf), gesperrte und zu teure Artikel, Auswahl mit Vorschau-Wechsel und Vergleich,
## Drehen der Vorschau, Bilder vorhanden. Neues Spiel ohne Speichern.

var win: ShopWindow


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	# Käufe gehen nur am Tresen des Ladens (M5.10 B3).
	ShopAccess.to_counter(GameManager.defs, _state().host())
	win = ShopWindow.new()
	add_child_autofree(win)
	win.size = Vector2(1500, 740)
	await wait_process_frames(2)


func after_each() -> void:
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _offers() -> Array[ShopCatalog.Offer]:
	return ShopCatalog.offers(
		GameManager.defs, _state(), _state().player(GameManager.local_player())
	)


func _expected_ids(cat: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if cat == DefsProgress.CAT_TOOL:
		for t: Defs.ToolDef in GameManager.defs.tools:
			out.append(t.id)
		return out
	for o: ShopCatalog.Offer in _offers():
		if o.cat == cat:
			out.append(o.id)
	return out


func test_tiles_come_from_offers_for_every_tab() -> void:
	for cat: String in ShopWindow.TABS:
		win.set_category(cat)
		assert_eq(win.tile_ids(), _expected_ids(cat), "Kacheln des Reiters " + cat)
	win.set_category(DefsProgress.CAT_VEHICLE)
	assert_eq(win.tile_ids().size(), GameManager.defs.vehicles.size(), "alle Fahrzeuge")
	assert_not_null(win.find_child("Tile_pickup", true, false))


func test_tools_tab_shows_every_tool_buyable() -> void:
	win.set_category(DefsProgress.CAT_TOOL)
	var defs: Defs = GameManager.defs
	assert_eq(win.tile_ids().size(), defs.tools.size())
	var lvl: int = _state().tool_level
	assert_true(win.offer(defs.tools[lvl].id).owned, "aktuelles Werkzeug gehört dem Konzern")
	for i: int in range(lvl + 1, defs.tools.size()):
		var o: ShopCatalog.Offer = win.offer(defs.tools[i].id)
		assert_true(o.unlocked, "kein Werkzeug gesperrt: " + o.id)
		assert_eq(o.req_key, "", "kein Vorgänger: " + o.id)
	assert_eq(win.selected, defs.tools[lvl + 1].id, "Standardwahl: das nächste Werkzeug")


func test_buy_is_instant_and_goes_through_the_command() -> void:
	_state().capital = 1.0e6
	win.set_category(DefsProgress.CAT_GEAR)
	var cost: float = ShopCatalog.price(GameManager.defs, _state(), "strap")
	var before: float = _state().capital
	assert_true(win.buy("strap"))
	assert_eq(_state().capital, before - cost, "Preis abgezogen")
	assert_true(win.offer("strap").owned)
	assert_eq(win.note_text(), tr("MERCHANT_BUY_OK"))
	assert_false(win.buy("strap"), "zweiter Kauf scheitert (schon gekauft)")
	var btn: Button = win.find_child("Tile_strap", true, false).find_child("Buy", true, false)
	assert_true(btn.disabled, "Kauf-Knopf der gekauften Kachel aus")


func test_buy_button_on_tile_buys() -> void:
	_state().capital = 1.0e6
	win.set_category(DefsProgress.CAT_TOOL)
	var level: int = _state().tool_level
	var next: String = GameManager.defs.tools[level + 1].id
	var btn: Button = win.find_child("Tile_" + next, true, false).find_child("Buy", true, false)
	btn.pressed.emit()
	assert_eq(_state().tool_level, level + 1, "Werkzeug gekauft")
	assert_true(win.offer(next).owned, "gekauft")
	assert_true(win.offer(GameManager.defs.tools[level + 2].id).unlocked, "nächstes folgt")


func test_locked_and_too_expensive_are_recognizable() -> void:
	_state().capital = 0.0
	win.set_category(DefsProgress.CAT_VEHICLE)
	win.refresh()
	var bulldozer: Node = win.find_child("Tile_bulldozer", true, false)
	assert_not_null(bulldozer.find_child("Lock", true, false), "gesperrt: Schloss")
	assert_true((bulldozer.find_child("Buy", true, false) as Button).disabled)
	var pickup: Node = win.find_child("Tile_pickup", true, false)
	assert_null(pickup.find_child("Lock", true, false), "frei, nur zu teuer: kein Schloss")
	var price: Label = pickup.find_child("Price", true, false) as Label
	assert_eq(price.get_theme_color("font_color"), ToonTheme.COLOR_BAD, "zu teuer: roter Preis")
	assert_true((pickup.find_child("Buy", true, false) as Button).disabled)
	assert_false(win.buy("bulldozer"), "Kauf gesperrt")
	_state().capital = 1.0e9
	win.refresh()
	assert_false(
		(
			(win.find_child("Tile_pickup", true, false).find_child("Buy", true, false) as Button)
			. disabled
		)
	)


func test_selection_switches_preview_and_compare() -> void:
	win.set_category(DefsProgress.CAT_VEHICLE)
	assert_eq(win.selected, "pickup", "erster Artikel gewählt")
	assert_eq(win.preview().item_id(), "pickup")
	assert_true(win.preview().shows_model(), "Pick-up hat ein 3D-Modell")
	var rows: int = win.compare_rows()
	assert_gt(rows, 0, "Vergleich vorhanden")
	win.select("bulldozer")
	assert_eq(win.selected, "bulldozer")
	assert_eq(win.preview().item_id(), "bulldozer")
	win.set_category(DefsProgress.CAT_GEAR)
	assert_true(win.tile_ids().has(win.selected), "Reiterwechsel wählt einen Artikel")
	assert_eq(win.preview().item_id(), win.selected)
	# Ausrüstung ohne Modell zeigt das Symbol statt des 3D-Modells.
	win.select("gym_pass")
	assert_false(win.preview().shows_model())


func test_tool_compare_shows_old_and_new() -> void:
	win.set_category(DefsProgress.CAT_TOOL)
	var old_name: Label = win.find_child("Row_SHOP_CMP_MODEL", true, false).find_child(
		"Old", true, false
	)
	var new_name: Label = win.find_child("Row_SHOP_CMP_MODEL", true, false).find_child(
		"New", true, false
	)
	var defs: Defs = GameManager.defs
	assert_eq(old_name.text, tr(defs.tools[_state().tool_level].name_key))
	assert_eq(new_name.text, tr(defs.tools[_state().tool_level + 1].name_key))


func test_preview_rotates_by_drag() -> void:
	var pv: ShopPreview = win.preview()
	pv.auto_spin = false
	var before: float = pv.yaw
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	pv._gui_input(down)
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.relative = Vector2(50.0, 0.0)
	pv._gui_input(move)
	assert_almost_eq(pv.yaw, before + 50.0 * ShopPreview.DRAG_RAD_PER_PX, 0.001)
	down.pressed = false
	pv._gui_input(down)
	pv._gui_input(move)
	assert_almost_eq(
		pv.yaw, before + 50.0 * ShopPreview.DRAG_RAD_PER_PX, 0.001, "ohne Taste kein Drehen"
	)


func test_art_exists_for_all_offers_and_tabs() -> void:
	for cat: String in ShopWindow.TABS:
		assert_not_null(ShopArt.category_icon(cat), "Reiter-Symbol " + cat)
	for o: ShopCatalog.Offer in _offers():
		assert_true(
			ShopArt.icon(o.id) != null or ShopArt.has_model(o.id), "Bild oder Modell für " + o.id
		)
	for id: String in ShopArt.RENDERED_ICONS:
		assert_true(ShopArt.has_model(id), "Modell für Symbol " + id)


func _tab_menu() -> SkillTreeView:
	var view: SkillTreeView = (
		(load("res://scenes/ui/skill_tree.tscn") as PackedScene).instantiate() as SkillTreeView
	)
	add_child_autofree(view)
	await wait_process_frames(2)
	return view


func test_close_button_emits_closed() -> void:
	watch_signals(win)
	(win.find_child("ShopClose", true, false) as Button).pressed.emit()
	assert_signal_emitted(win, "closed")


func test_tab_menu_hosts_the_window() -> void:
	var view: SkillTreeView = await _tab_menu()
	view.set_open(true)
	view.set_merchant_open(true)
	assert_true(view.merchant().visible)
	view.merchant().closed.emit()
	assert_false(view.merchant().visible, "Schließen im Fenster schließt den Shop")


func test_compare_colors_follow_direction() -> void:
	win.set_category(DefsProgress.CAT_TOOL)
	var trees: Label = win.find_child("Row_SHOP_CMP_TREES", true, false).find_child(
		"New", true, false
	)
	var sp: Label = win.find_child("Row_SHOP_CMP_SP", true, false).find_child("New", true, false)
	assert_eq(trees.get_theme_color("font_color"), ToonTheme.COLOR_GOOD, "mehr Bäume: grün")
	var defs: Defs = GameManager.defs
	var lvl: int = _state().tool_level
	if defs.tools[lvl + 1].sp_cost > defs.tools[lvl].sp_cost:
		assert_eq(sp.get_theme_color("font_color"), ToonTheme.COLOR_BAD, "mehr Ausdauer: rot")


func test_stock_badge_and_footer_help() -> void:
	win.set_category(DefsProgress.CAT_CONSUMABLE)
	assert_not_null(win.find_child("StockBadge", true, false))
	var view: SkillTreeView = await _tab_menu()
	var before: int = view.find_child("Help", true, false).get_child_count()
	view.set_open(true)
	view.set_merchant_open(true)
	assert_eq(
		view.find_child("Help", true, false).get_child_count(),
		ShopWindow.HELP.size() * 2,
		"eigene Hinweise im Shop"
	)
	view.set_merchant_open(false)
	assert_eq(view.find_child("Help", true, false).get_child_count(), before)


func test_window_fits_inside_viewport_sizes() -> void:
	# Fenster im Overlay-Layout (Ränder wie ShopOverlay) bei den Inhaltsgrößen der Auflösungen.
	for view: Vector2 in [Vector2(1600, 900), Vector2(1600, 1200), Vector2(1280, 720)]:
		var host: Control = Control.new()
		host.size = view
		add_child_autofree(host)
		var w: ShopWindow = ShopWindow.new()
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		w.offset_left = ShopOverlay.MARGIN
		w.offset_right = -ShopOverlay.MARGIN
		host.add_child(w)
		for cat: String in ShopWindow.TABS:
			w.set_category(cat)
			await wait_process_frames(2)
			var r: Rect2 = w.get_global_rect()
			assert_true(
				r.end.x <= view.x - ShopOverlay.MARGIN + 1.0 and r.position.x >= 0.0,
				"Fenster in der Breite %s, Reiter %s: %s" % [view.x, cat, r]
			)

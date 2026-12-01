extends GutTest
## Shop-Fenster (M5.10): Kacheln kommen aus ShopCatalog.offers, Reiter, Kauf per Befehl
## (Sofortkauf), gesperrte und zu teure Artikel, Auswahl mit Vorschau-Wechsel und Vergleich,
## Drehen der Vorschau, Bilder vorhanden. Neues Spiel ohne Speichern.

var win: ShopWindow


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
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


func test_tools_tab_offers_only_the_next_tool() -> void:
	win.set_category(DefsProgress.CAT_TOOL)
	assert_eq(win.tile_ids().size(), 1)
	assert_eq(win.tile_ids()[0], GameManager.defs.tools[1].id)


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
	var next: String = win.tile_ids()[0]
	var level: int = _state().tool_level
	var btn: Button = win.find_child("Tile_" + next, true, false).find_child("Buy", true, false)
	btn.pressed.emit()
	assert_eq(_state().tool_level, level + 1, "Werkzeug gekauft")
	assert_ne(win.tile_ids()[0], next, "nächstes Werkzeug folgt")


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
	assert_eq(win.selected, win.tile_ids()[0], "Reiterwechsel wählt den ersten Artikel")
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


func test_close_button_emits_closed() -> void:
	watch_signals(win)
	(win.find_child("ShopClose", true, false) as Button).pressed.emit()
	assert_signal_emitted(win, "closed")


func test_tab_menu_hosts_the_window() -> void:
	var view: SkillTreeView = (
		(load("res://scenes/ui/skill_tree.tscn") as PackedScene).instantiate() as SkillTreeView
	)
	add_child_autofree(view)
	await wait_process_frames(2)
	view.set_open(true)
	view.set_merchant_open(true)
	assert_true(view.merchant().visible)
	view.merchant().closed.emit()
	assert_false(view.merchant().visible, "Schließen im Fenster schließt den Shop")

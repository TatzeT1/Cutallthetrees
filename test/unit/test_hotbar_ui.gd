extends GutTest
## Oberfläche von Q-Menü, Inventar, Rezeptbuch und Gegenstands-Leiste (Playtest W4 bis W6): das
## Menü hat Reiter, Raster ohne Scrollen und ein Suchfeld, Gegenstände kommen per Inventar auf die
## Leiste und werden mit der Taste benutzt, das Rezeptbuch zeigt alle Rezepte samt Produktbaum.
## Neues Spiel ohne Speichern; geprüft wird das Verhalten, nicht das Aussehen (dafür die
## Screenshot-Zustände `bau_menue*`, `bau_inventar`, `bau_rezeptbuch*`).

var tool: BuildTool


func before_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()
	GameManager.start_new(false)
	var st: GameState = _state()
	st.capital = 1.0e6
	st.refinement_level = 1
	tool = BuildTool.new()
	tool.setup(GameManager.session, GameManager.submit)


func after_each() -> void:
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _player() -> PlayerState:
	return _state().player(GameManager.local_player())


func _menu() -> BuildMenu:
	var m: BuildMenu = BuildMenu.new()
	add_child_autofree(m)
	m.set_deferred("size", Vector2(1280, 720))
	return m


# --- Q-Menü ----------------------------------------------------------------------------------


func test_menu_shows_the_category_without_scrolling() -> void:
	var m: BuildMenu = _menu()
	assert_true(m.open(tool))
	await wait_process_frames(2)
	for cat: int in BuildPalette.category_count():
		m.set_category(cat)
		assert_lte(
			ceili(float(m.cards.size()) / float(BuildMenu.COLUMNS)),
			BuildMenu.ROWS,
			"Kategorie %d passt in %d Zeilen" % [cat, BuildMenu.ROWS]
		)


func test_menu_search_filters_all_categories() -> void:
	var m: BuildMenu = _menu()
	m.open(tool)
	m.set_search("säge")
	assert_gt(m.cards.size(), 0)
	assert_eq(m.cards[0].type, "sawmill")
	m.set_search("xyzxyz")
	assert_eq(m.cards.size(), 0)
	m.set_search("")
	assert_gt(m.cards.size(), 0, "leere Suche: zurück zur Kategorie")
	assert_eq(m.search_text(), "")


func test_menu_search_enter_chooses_the_first_unlocked_hit() -> void:
	var m: BuildMenu = _menu()
	m.open(tool)
	m.set_search("säge")
	watch_signals(m)
	m._on_search_submitted("säge")
	assert_signal_emitted_with_parameters(m, "chosen", ["sawmill"])
	assert_false(m.is_open)


func test_menu_assigns_by_drop_and_swaps_two_slots() -> void:
	var m: BuildMenu = _menu()
	m.open(tool)
	m._on_strip_dropped(9, "chipper", -1)
	assert_eq(tool.slots[9], "chipper", "Ablegen aus dem Raster belegt den Platz")
	assert_eq(_player().hotbar[9], "chipper", "und liegt im Spielstand")
	# Platz 1 (Band) und Platz 10 (Hacker) tauschen.
	m._on_strip_dropped(0, "chipper", 9)
	assert_eq(tool.slots[0], "chipper")
	assert_eq(tool.slots[9], "belt", "der alte Eintrag zieht auf den freien Platz")


func test_menu_right_click_empties_a_slot() -> void:
	var m: BuildMenu = _menu()
	m.open(tool)
	m._on_strip_clicked(2, MOUSE_BUTTON_RIGHT)
	assert_eq(tool.slots[2], "")


func test_menu_detail_lists_every_recipe_of_the_machine() -> void:
	var m: BuildMenu = _menu()
	m.open(tool)
	m.set_category(0)
	m.hover("carpentry")
	var joined: String = "\n".join(m.detail_lines)
	assert_true(joined.contains(tr("RECIPE_CHAIR_NAME")), joined)
	assert_true(joined.contains(tr("RECIPE_FLATPACK_NAME")), "auch gesperrte Rezepte")
	assert_true(joined.contains("→"))


# --- Inventar --------------------------------------------------------------------------------


func _inventory() -> InventoryWindow:
	var w: InventoryWindow = InventoryWindow.new()
	add_child_autofree(w)
	w.set_deferred("size", Vector2(1280, 720))
	return w


func test_inventory_shows_purchased_items_with_count() -> void:
	_player().inv["beer"] = 5
	var w: InventoryWindow = _inventory()
	assert_true(w.open())
	assert_eq(w.item_ids, PackedStringArray(["beer"]))
	assert_eq(w.selected, "beer", "erster Gegenstand ist vorgewählt")
	assert_true("\n".join(w.detail_lines).contains(tr("CONS_BEER_NAME")))


func test_inventory_empty_state() -> void:
	var w: InventoryWindow = _inventory()
	w.open()
	assert_eq(w.item_ids.size(), 0)
	assert_eq(w.selected, "")


func test_inventory_assigns_an_item_to_a_slot_by_key() -> void:
	_player().inv["beer"] = 2
	var w: InventoryWindow = _inventory()
	w.open()
	assert_true(w.assign(2, "beer"))
	assert_eq(_player().hotbar[2], "item:beer", "Bier auf Platz 3, im Spielstand")
	assert_eq(HotbarSlots.layout(_player())[2], "item:beer")
	assert_false(w.assign(3, "gibt_es_nicht"), "Unbekanntes lässt sich nicht belegen")


func test_inventory_use_consumes_through_the_command() -> void:
	_player().inv["beer"] = 2
	var w: InventoryWindow = _inventory()
	w.open()
	assert_true(w.use("beer"))
	assert_eq(_player().inv.get("beer", 0) as int, 1)
	assert_true(w.use("beer"))
	assert_false(w.use("beer"), "nichts mehr da")
	assert_eq(w.item_ids.size(), 0)


func test_inventory_drop_moves_an_item_between_slots() -> void:
	_player().inv["beer"] = 1
	var w: InventoryWindow = _inventory()
	w.open()
	w._on_slot_dropped(2, "item:beer", -1)
	assert_eq(_player().hotbar[2], "item:beer")
	w._on_slot_dropped(5, "item:beer", 2)
	assert_eq(_player().hotbar[5], "item:beer")
	assert_eq(_player().hotbar[2], "merger", "Platz 3 bekommt den Eintrag von Platz 6 zurück")


# --- Gegenstands-Leiste und Tasten -----------------------------------------------------------


func test_item_bar_hidden_without_items_and_shows_counts() -> void:
	var bar: ItemBar = ItemBar.new()
	add_child_autofree(bar)
	var defs: Defs = GameManager.defs
	assert_false(bar.refresh(defs, _state(), _player()), "ohne Gegenstand auf der Leiste nichts")
	GameManager.submit(GameCommand.hotbar_set(2, "item:beer"))
	_player().inv["beer"] = 3
	assert_true(bar.refresh(defs, _state(), _player()))


func test_info_ui_key_uses_the_item_on_the_slot() -> void:
	var ui: InfoUi = InfoUi.new()
	add_child_autofree(ui)
	ui.setup(self, null, null)
	_player().inv["beer"] = 2
	GameManager.submit(GameCommand.hotbar_set(2, "item:beer"))
	assert_false(ui.use_slot(0), "Platz 1 ist ein Bauteil: nichts zu benutzen")
	assert_true(ui.use_slot(2))
	assert_eq(_player().inv.get("beer", 0) as int, 1)


# --- Rezeptbuch ------------------------------------------------------------------------------


func _book() -> RecipeBookWindow:
	var w: RecipeBookWindow = RecipeBookWindow.new()
	add_child_autofree(w)
	w.set_deferred("size", Vector2(1280, 720))
	return w


func test_recipe_book_shows_the_recipes_of_the_machine() -> void:
	var w: RecipeBookWindow = _book()
	assert_true(w.open("sawmill"))
	assert_eq(w.machine, "sawmill")
	var joined: String = "\n".join(w.recipe_lines)
	assert_true(joined.contains(tr("RECIPE_SAW_NAME")), joined)
	assert_true(joined.contains(tr("RECIPE_SAW_ROUND_NAME")))
	assert_true(joined.contains("→"))
	w.set_machine("carpentry")
	assert_true("\n".join(w.recipe_lines).contains(tr("RECIPE_CHAIR_NAME")))


func test_recipe_book_arrow_keys_step_through_the_machines() -> void:
	var w: RecipeBookWindow = _book()
	w.open()
	var first: String = w.machine
	w._step_machine(1)
	assert_ne(w.machine, first)
	w._step_machine(-1)
	assert_eq(w.machine, first)


func test_recipe_tree_names_the_chain_of_a_good() -> void:
	var w: RecipeBookWindow = _book()
	w.open()
	w.select_good("planks")
	assert_eq(w.tab, RecipeBookWindow.Tab.TREE)
	assert_true(w.chain_text.contains(tr("ITEM_PLANKS_NAME")), w.chain_text)
	assert_true(w.chain_text.contains(tr("RECIPE_SAW_NAME")), "nennt das herstellende Rezept")
	w.select_good("log")
	assert_true(w.chain_text.contains(tr("RECIPES_TREE_RAW")), "Stamm: Rohstoff")

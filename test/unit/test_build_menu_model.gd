extends GutTest
## Daten des Q-Menüs (Fabrik-Umbau Paket A, `docs/PLAN_FABRIK_UMBAU.md` 2.1/2.4): Kategorien in
## fester Reihenfolge, jedes Bauteil genau einmal, Karten mit Preis, Sperre und „braucht →
## liefert“ je Minute aus dem Standard-Rezept.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _state(level: int = 1) -> GameState:
	var st: GameState = GameState.new_game(defs)
	st.refinement_level = level
	st.capital = 1.0e6
	return st


func _card(cards: Array[BuildMenuModel.Card], type: String) -> BuildMenuModel.Card:
	for c: BuildMenuModel.Card in cards:
		if c.type == type:
			return c
	return null


func test_categories_in_fixed_order() -> void:
	assert_eq(
		BuildMenuModel.categories(),
		PackedStringArray(["production", "logistics", "foundations", "power", "blueprints"])
	)


func test_every_f3_part_is_on_exactly_one_card_except_the_belt_pieces() -> void:
	var st: GameState = _state()
	var seen: Dictionary[String, int] = {}
	for cat: int in BuildPalette.category_count():
		for c: BuildMenuModel.Card in BuildMenuModel.cards(defs, st, null, cat):
			seen[c.type] = seen.get(c.type, 0) + 1
	var pieces: PackedStringArray = [
		"belt_curve_l",
		"belt_curve_r",
		"belt_ramp",
		"belt_ramp_down",
		"belt_lift",
		"belt_lift_down",
		"bridge",
	]
	for p: DefsFactory3.PartDef in defs.factory3.parts:
		if pieces.has(p.id):
			assert_false(seen.has(p.id), "Bandstück kommt beim Ziehen: %s" % p.id)
		else:
			var n: int = seen.get(p.id, 0)
			assert_eq(n, 1, "genau eine Karte: %s" % p.id)


func test_sawmill_card_shows_logs_in_planks_out_with_a_rate() -> void:
	var st: GameState = _state()
	var w: FactoryWorks = FactoryWorks.ensure(defs, st)
	var saw: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, w, 0), "sawmill")
	assert_not_null(saw)
	assert_eq(saw.recipe, "saw")
	assert_eq(saw.needs.size(), 1)
	assert_eq(saw.needs[0].item, "log")
	assert_almost_eq(saw.needs[0].per_min, 30.0, 1e-6, "1 Stamm je 2 s")
	assert_eq(saw.gives[0].item, "planks")
	assert_almost_eq(saw.gives[0].per_min, 60.0, 1e-6)
	assert_true(saw.has_flow())
	assert_eq(saw.size_m, Vector2i(4, 4))
	assert_almost_eq(saw.entry.price, 56.0, 1e-9, "Preis des nächsten Stücks")


func test_locked_cards_name_their_node_and_stay_listed() -> void:
	var st: GameState = _state()
	var chipper: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, null, 0), "chipper")
	assert_false(chipper.entry.unlocked)
	assert_eq(chipper.entry.unlock_id, "chipper")
	assert_eq(chipper.recipe, "chip", "auch gesperrte Teile zeigen ihr Rezept")


func test_parts_without_recipe_have_no_flow_and_a_power_line() -> void:
	var st: GameState = _state()
	var belt: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, null, 1), "belt")
	assert_false(belt.has_flow())
	assert_eq(belt.power_key, BuildMenuModel.POWER_NONE)
	var saw: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, null, 0), "sawmill")
	assert_eq(saw.power_key, BuildMenuModel.POWER_HAND, "Sägewerk: Handbetrieb")
	var chip: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, null, 0), "chipper")
	assert_eq(chip.power_key, BuildMenuModel.POWER_NEEDS)
	assert_eq(saw.power_kw, 5000)
	var plant: BuildMenuModel.Card = _card(BuildMenuModel.cards(defs, st, null, 3), "power_wood")
	assert_eq(plant.power_key, BuildMenuModel.POWER_PLANT)
	for key: String in [
		BuildMenuModel.POWER_NEEDS,
		BuildMenuModel.POWER_HAND,
		BuildMenuModel.POWER_NONE,
		BuildMenuModel.POWER_PLANT
	]:
		for loc: String in ["de", "en"]:
			TranslationServer.set_locale(loc)
			assert_ne(tr(key), key, "%s (%s)" % [key, loc])
	TranslationServer.set_locale("de")


func test_flow_of_uses_the_recipe_of_the_part() -> void:
	var st: GameState = _state()
	var def: DefsFactory3.PartDef = defs.factory3.part("sawmill")
	var std: BuildMenuModel.Card = BuildMenuModel.flow_of(defs, st, def, "")
	assert_eq(std.recipe, "saw")
	var round_saw: BuildMenuModel.Card = BuildMenuModel.flow_of(defs, st, def, "saw_round")
	assert_eq(round_saw.recipe, "saw_round")
	assert_eq(round_saw.needs[0].item, "debarked")
	assert_false(BuildMenuModel.flow_of(defs, st, defs.factory3.part("belt"), "").has_flow())


func test_blueprint_cards_come_from_the_book() -> void:
	var st: GameState = _state()
	var w: FactoryWorks = FactoryWorks.ensure(defs, st)
	assert_eq(BuildMenuModel.cards(defs, st, w, BuildPalette.CAT_BLUEPRINTS).size(), 0)
	var bp: FactoryBlueprint = FactoryBlueprint.new()
	bp.bp_name = "Säge klein"
	w.book.set_slot(1, bp)
	var cards: Array[BuildMenuModel.Card] = BuildMenuModel.cards(
		defs, st, w, BuildPalette.CAT_BLUEPRINTS
	)
	assert_eq(cards.size(), 1)
	assert_eq(cards[0].type, "bp:1")
	assert_false(cards[0].has_flow())


func test_helper_functions_directly() -> void:
	var st: GameState = _state()
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var saw: DefsFactory3.PartDef = fd.part("sawmill")
	assert_eq(BuildMenuModel.standard_recipe(defs, st, saw).id, "saw")
	assert_null(BuildMenuModel.standard_recipe(defs, st, fd.part("belt")), "Band hat kein Rezept")
	var rows: Array[BuildMenuModel.Rate] = BuildMenuModel.rates_of(
		fd, PackedStringArray(["log"]), PackedInt32Array([2]), 20
	)
	assert_eq(rows.size(), 1)
	assert_almost_eq(rows[0].per_min, float(2 * 60 * fd.tick_hz) / 20.0, 1e-9)
	assert_eq(BuildMenuModel.rates_of(fd, PackedStringArray(["log"]), PackedInt32Array([2]), 0), [])
	assert_eq(BuildMenuModel.power_line(saw), BuildMenuModel.POWER_HAND)
	var entry: BuildPalette.Entry = BuildPalette.entry_for(defs, st, null, "sawmill")
	var card: BuildMenuModel.Card = BuildMenuModel.card_of(defs, st, entry)
	assert_eq(card.type, "sawmill")
	assert_eq(card.power_kw, 5000)

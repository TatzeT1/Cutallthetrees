extends GutTest
## Rezeptbuch und Produktbaum (Playtest W4): alle Rezepte mit Eingang, Ausgang, Maschine, Rate und
## Stand, die Rezepte einer Maschine für die Bauteil-Karte, der Baum aus Gütern und Kanten (jede
## Kante läuft nach rechts, Stamm links) und die Suche im Q-Menü über Güter und Rezepte.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _state(level: int = 1) -> GameState:
	var st: GameState = GameState.new_game(defs)
	st.refinement_level = level
	st.capital = 1.0e6
	return st


func _fmt(v: float) -> String:
	return str(snappedf(v, 0.01))


func test_book_lists_every_recipe_once() -> void:
	var list: Array[RecipeBook.Entry] = RecipeBook.entries(defs, _state())
	assert_eq(list.size(), defs.factory3.recipes.size())
	var seen: Dictionary[String, bool] = {}
	for e: RecipeBook.Entry in list:
		assert_false(seen.has(e.id), "doppelt: %s" % e.id)
		seen[e.id] = true
		assert_ne(e.machine, "")
		assert_false(e.ins.is_empty(), "Eingang: %s" % e.id)
		assert_false(e.outs.is_empty(), "Ausgang: %s" % e.id)


func test_entries_are_grouped_by_machine_in_menu_order() -> void:
	var list: Array[RecipeBook.Entry] = RecipeBook.entries(defs, _state())
	var order: PackedStringArray = RecipeBook.machine_order(defs.factory3)
	var last: int = -1
	for e: RecipeBook.Entry in list:
		var at: int = order.find(e.machine)
		assert_gte(at, last, "Maschinen bleiben zusammen und in fester Reihenfolge")
		last = at
	assert_true(order.has("sawmill"))


func test_rates_per_minute_follow_the_cycle() -> void:
	var saw: RecipeBook.Entry = RecipeBook.entry_of(defs, _state(), "saw")
	assert_not_null(saw)
	assert_eq(saw.machine, "sawmill")
	assert_eq(saw.ins[0].item, "log")
	assert_eq(saw.ins[0].qty, 1)
	# Zyklus 2 s: ein Stamm je Zyklus = 30 je Minute, zwei Bretter = 60.
	assert_almost_eq(saw.cycle_s, 2.0, 0.001)
	assert_almost_eq(saw.ins[0].per_min, 30.0, 0.01)
	assert_eq(saw.outs[0].item, "planks")
	assert_almost_eq(saw.outs[0].per_min, 60.0, 0.01)
	assert_eq(saw.sides[0].item, "chips", "Nebenausgang")
	assert_eq(saw.side_sink, "spill")
	assert_true(saw.makes("chips") and saw.makes("planks"))
	assert_true(saw.needs("log") and not saw.needs("planks"))


func test_lock_state_follows_the_unlocks() -> void:
	var st: GameState = _state()
	var locked: RecipeBook.Entry = RecipeBook.entry_of(defs, st, "future")
	assert_false(locked.unlocked, "Futures sind zu Beginn gesperrt")
	assert_eq(locked.unlock_id, "futures")
	assert_null(RecipeBook.entry_of(defs, st, "gibt_es_nicht"))
	var before: int = RecipeBook.unlocked_count(RecipeBook.entries(defs, st))
	assert_lt(before, defs.factory3.recipes.size())


func test_for_machine_returns_all_of_its_recipes() -> void:
	var st: GameState = _state()
	var carpentry: Array[RecipeBook.Entry] = RecipeBook.for_machine(defs, st, "carpentry")
	assert_gte(carpentry.size(), 4, "Tischlerei hat mehrere Rezepte")
	for e: RecipeBook.Entry in carpentry:
		assert_eq(e.machine, "carpentry")
	assert_eq(RecipeBook.for_machine(defs, st, "belt").size(), 0, "Teil ohne Rezept")


func test_flow_text_joins_goods_with_rates() -> void:
	var saw: RecipeBook.Entry = RecipeBook.entry_of(defs, _state(), "saw")
	TranslationServer.set_locale("de")
	var real: String = RecipeBook.flow_text(saw, tr, _fmt)
	assert_true(real.contains("→"), real)
	assert_true(real.contains("Stamm") and real.contains("Bretter"), real)
	assert_true(real.contains("/min"), real)


# --- Produktbaum -----------------------------------------------------------------------------


func test_graph_has_a_node_per_good_and_forward_edges() -> void:
	var g: RecipeGraph = RecipeGraph.build(defs, _state())
	assert_eq(g.nodes.size(), defs.factory3.items.size())
	for e: RecipeGraph.Link in g.edges:
		assert_lt(
			g.node(e.from_item).col, g.node(e.to_item).col, "%s → %s" % [e.from_item, e.to_item]
		)
	assert_eq(g.node("log").col, 0, "Stamm steht links")
	assert_true(g.node("log").raw)
	assert_false(g.node("planks").raw)
	assert_gt(g.node("fine_chair").col, g.node("chair").col)
	assert_gt(g.node("chair").col, g.node("planks").col)


func test_graph_rows_are_unique_per_column() -> void:
	var g: RecipeGraph = RecipeGraph.build(defs, _state())
	for c: int in g.col_count:
		var rows: Dictionary[int, bool] = {}
		for n: RecipeGraph.Good in g.column(c):
			assert_false(rows.has(n.row), "Spalte %d: Zeile %d doppelt" % [c, n.row])
			rows[n.row] = true
		assert_lte(g.column(c).size(), g.max_rows)


func test_chain_runs_from_log_to_the_finished_good() -> void:
	var g: RecipeGraph = RecipeGraph.build(defs, _state())
	var up: PackedStringArray = g.upstream("fine_chair")
	assert_true(up.has("log") and up.has("planks") and up.has("chair") and up.has("glue"), str(up))
	var down: PackedStringArray = g.downstream("log")
	assert_true(down.has("fine_chair") and down.has("future"), "Stamm führt bis zum Future")
	var has_log_planks: bool = false
	for e: RecipeGraph.Link in g.chain_edges("fine_chair"):
		if e.from_item == "log" and e.to_item == "planks":
			has_log_planks = true
	assert_true(has_log_planks, "Kette enthält Stamm → Bretter")
	assert_true(g.recipes_making("planks").has("saw"))
	assert_true(g.recipes_using("planks").has("chair"))
	assert_eq(g.upstream("gibt_es_nicht").size(), 0)


func test_graph_marks_locked_goods_and_recipes() -> void:
	var g: RecipeGraph = RecipeGraph.build(defs, _state())
	assert_false(g.node("future").unlocked, "Future ohne Freischaltung gesperrt")
	assert_true(g.node("log").unlocked, "Rohstoff immer frei")
	var locked_edges: int = 0
	for e: RecipeGraph.Link in g.edges:
		if not e.unlocked:
			locked_edges += 1
	assert_gt(locked_edges, 0)
	var side: int = 0
	for e: RecipeGraph.Link in g.edges:
		if e.side:
			side += 1
	assert_gt(side, 0, "Nebenprodukte sind als solche markiert")


# --- Suche im Q-Menü -------------------------------------------------------------------------


func test_search_finds_parts_by_name_and_by_recipe_goods() -> void:
	TranslationServer.set_locale("de")
	var st: GameState = _state()
	var by_name: Array[BuildMenuModel.Card] = BuildMenuModel.search(defs, st, null, "säge", tr)
	assert_eq(by_name[0].type, "sawmill", "Name zuerst")
	var by_good: Array[BuildMenuModel.Card] = BuildMenuModel.search(defs, st, null, "Bretter", tr)
	var types: PackedStringArray = []
	for c: BuildMenuModel.Card in by_good:
		types.append(c.type)
	assert_true(types.has("sawmill"), "Gut „Bretter“ führt zum Sägewerk: %s" % str(types))
	assert_true(types.has("carpentry"), "… und zur Tischlerei, die Bretter braucht")
	assert_eq(BuildMenuModel.search(defs, st, null, "  ", tr).size(), 0, "leer: nichts")
	assert_eq(BuildMenuModel.search(defs, st, null, "xyzxyz", tr).size(), 0)
	var upper: Array[BuildMenuModel.Card] = BuildMenuModel.search(defs, st, null, "SÄGE", tr)
	assert_eq(upper[0].type, "sawmill", "ohne Groß/Klein")

extends GutTest
## Hotbar des Bau-Modus (M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2): neun Gruppen, jedes Teil
## in genau einer, gesperrte Teile bleiben sichtbar und nennen den Knoten, der sie freischaltet;
## die Freischaltung folgt dem Pfad „Fabrik“ und der Veredelungsstufe; Preise wachsen mit dem
## Bestand.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _state(level: int = 1, capital: float = 1.0e6) -> GameState:
	var st: GameState = GameState.new_game(defs)
	st.refinement_level = level
	st.capital = capital
	return st


func _entry(list: Array[BuildPalette.Entry], type: String) -> BuildPalette.Entry:
	for e: BuildPalette.Entry in list:
		if e.type == type:
			return e
	return null


func test_nine_groups_and_each_part_in_exactly_one() -> void:
	assert_eq(BuildPalette.group_count(), 9)
	assert_eq(BuildPalette.group_id(8), "blueprints")
	var auto: PackedStringArray = [
		"belt_curve_l",
		"belt_curve_r",
		"belt_ramp",
		"belt_ramp_down",
		"belt_lift",
		"belt_lift_down",
		"bridge",
	]
	var count: Dictionary[String, int] = {}
	for g: Dictionary in BuildPalette.GROUPS:
		for t: Variant in g["parts"] as Array:
			count[t as String] = count.get(t as String, 0) + 1
	for p: DefsFactory3.PartDef in defs.factory3.parts:
		if auto.has(p.id):
			assert_false(count.has(p.id), "Bandstück kommt beim Ziehen: %s" % p.id)
			assert_eq(BuildPalette.group_of(p.id), 0, "Pipette auf Bandstück -> Logistik")
		else:
			assert_eq(_i(count.get(p.id, 0)), 1, "in genau einer Gruppe: %s" % p.id)
			assert_eq(BuildPalette.group_of(p.id), _group_index(p.id))


func _group_index(type: String) -> int:
	for g: int in BuildPalette.GROUPS.size():
		if (BuildPalette.GROUPS[g]["parts"] as Array).has(type):
			return g
	return -1


func test_group_of_unknown_and_blueprint() -> void:
	assert_eq(BuildPalette.group_of("gibt_es_nicht"), -1)
	assert_eq(BuildPalette.group_of("bp:3"), BuildPalette.GROUP_BLUEPRINTS)
	assert_eq(BuildPalette.slot_of("bp:3"), 3)
	assert_eq(BuildPalette.slot_of("sawmill"), -1)


func test_before_bauholz_everything_is_locked_but_listed() -> void:
	var st: GameState = _state(0)
	for g: int in 8:
		for e: BuildPalette.Entry in BuildPalette.entries(defs, st, null, g):
			if e.unlock_id != "":
				assert_false(e.unlocked, "gesperrt vor Bauholz: %s" % e.type)
	assert_gt(BuildPalette.entries(defs, st, null, 1).size(), 0, "gesperrte Teile bleiben sichtbar")


func test_bauholz_opens_the_starting_parts_and_names_the_node_of_the_rest() -> void:
	var st: GameState = _state(1)
	var wood: Array[BuildPalette.Entry] = BuildPalette.entries(defs, st, null, 1)
	assert_true(_entry(wood, "intake").unlocked)
	assert_true(_entry(wood, "sawmill").unlocked)
	var chipper: BuildPalette.Entry = _entry(wood, "chipper")
	assert_false(chipper.unlocked, "Hacker braucht den Knoten")
	assert_eq(chipper.unlock_id, "chipper")
	var src: Dictionary = BuildText.unlock_source(defs, chipper.unlock_id)
	assert_eq(_s(src["kind"]), "node")
	var logistics: Array[BuildPalette.Entry] = BuildPalette.entries(defs, st, null, 0)
	assert_true(_entry(logistics, "belt").unlocked)
	assert_false(_entry(logistics, "sorter").unlocked)


func test_a_bought_node_opens_its_part() -> void:
	var st: GameState = _state(1)
	assert_false(_entry(BuildPalette.entries(defs, st, null, 0), "sorter").unlocked)
	st.upgrades["sorter"] = true
	assert_true(_entry(BuildPalette.entries(defs, st, null, 0), "sorter").unlocked)


func test_prices_grow_with_the_stock() -> void:
	var st: GameState = _state(1)
	var w: FactoryWorks = FactoryWorks.ensure(defs, st)
	var first: BuildPalette.Entry = _entry(BuildPalette.entries(defs, st, w, 1), "intake")
	assert_eq(first.price, 0.0, "die erste Annahme ist gratis")
	assert_true(w.map.add(FactoryMap.Part.make("intake", 60, -20)) > 0)
	var second: BuildPalette.Entry = _entry(BuildPalette.entries(defs, st, w, 1), "intake")
	assert_almost_eq(second.price, 250.0, 1e-9, "die zweite kostet den Grundpreis")
	var saw: BuildPalette.Entry = _entry(BuildPalette.entries(defs, st, w, 1), "sawmill")
	assert_almost_eq(saw.price, 56.0, 1e-9)


func test_blueprint_group_lists_the_book_and_needs_the_node() -> void:
	var st: GameState = _state(1)
	var w: FactoryWorks = FactoryWorks.ensure(defs, st)
	assert_eq(BuildPalette.entries(defs, st, w, BuildPalette.GROUP_BLUEPRINTS).size(), 0)
	var bp: FactoryBlueprint = FactoryBlueprint.new()
	bp.bp_name = "Säge klein"
	w.book.set_slot(2, bp)
	var list: Array[BuildPalette.Entry] = BuildPalette.entries(
		defs, st, w, BuildPalette.GROUP_BLUEPRINTS
	)
	assert_eq(list.size(), 1)
	assert_eq(list[0].type, "bp:2")
	assert_eq(list[0].label, "Säge klein")
	assert_true(list[0].is_blueprint())
	assert_false(list[0].unlocked, "ohne den Knoten Blaupausen gesperrt")
	st.upgrades["blueprints"] = true
	list = BuildPalette.entries(defs, st, w, BuildPalette.GROUP_BLUEPRINTS)
	assert_true(list[0].unlocked)


func test_index_of() -> void:
	var st: GameState = _state(1)
	var list: Array[BuildPalette.Entry] = BuildPalette.entries(defs, st, null, 1)
	assert_eq(BuildPalette.index_of(list, "sawmill"), 1)
	assert_eq(BuildPalette.index_of(list, "belt"), -1)


func _s(v: Variant) -> String:
	var out: String = v
	return out


func _i(v: Variant) -> int:
	var out: int = v
	return out


func _b(v: Variant) -> bool:
	var out: bool = v
	return out


func _c(v: Variant) -> Vector2i:
	var out: Vector2i = v
	return out

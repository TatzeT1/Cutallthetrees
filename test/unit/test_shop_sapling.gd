extends GutTest
## Setzling beim Händler (M5.8 B2, `docs/FORTSCHRITT.md` 7): Verbrauchsgut mit dynamischem Preis
## (5 % des aktuellen Werts eines vollen Plantagenbaums), käuflich mit Schaufel oder
## Forstabteilung, Menge in `inv.sapling`.

var defs: Defs = Defs.load_file()


func _expected_price(s: GameState) -> float:
	var eco: Economy = Economy.new(defs)
	var m: Economy.Modifiers = eco.modifiers(s)
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	var full: float = Plantation.full_value(
		f, eco.concession(s).factor(s.felled), m.haul.plantation_price_mult
	)
	return Plantation.sapling_cost(f, full * eco.price_per_tree(s, m))


func test_sapling_is_locked_without_shovel_or_gardener() -> void:
	var s: GameState = GameState.new_game(defs)
	s.capital = 1.0e9
	assert_false(ShopCatalog.is_unlocked(defs, s, s.host(), ShopCatalog.SAPLING))
	assert_eq(ShopCatalog.buy(defs, s, s.host(), ShopCatalog.SAPLING, 5), ShopCatalog.LOCKED)
	assert_eq(s.host().inv.get("sapling", 0) as int, 0)
	assert_eq(s.capital, 1.0e9)


func test_sapling_unlocked_by_shovel_or_hire_gardener() -> void:
	var a: GameState = GameState.new_game(defs)
	a.host().gear.append("shovel")
	assert_true(ShopCatalog.is_unlocked(defs, a, a.host(), ShopCatalog.SAPLING), "Schaufel")
	var b: GameState = GameState.new_game(defs)
	b.upgrades["hire_gardener"] = true
	assert_true(ShopCatalog.is_unlocked(defs, b, b.host(), ShopCatalog.SAPLING), "Forstabteilung")


func test_sapling_price_is_five_percent_of_full_tree_value() -> void:
	var s: GameState = GameState.new_game(defs)
	s.felled = 1.0e6
	var price: float = ShopCatalog.price(defs, s, ShopCatalog.SAPLING)
	assert_gt(price, 0.0)
	assert_almost_eq(price, _expected_price(s), price * 1e-9)
	var full: float = price / defs.progress.forestry.sapling_cost_frac
	var s2: GameState = GameState.new_game(defs)
	s2.felled = 1.0e9
	assert_gt(ShopCatalog.price(defs, s2, ShopCatalog.SAPLING), price, "wächst mit dem Wert")
	assert_gt(full, price)


func test_buy_saplings_fills_inventory_and_charges_price() -> void:
	var s: GameState = GameState.new_game(defs)
	s.host().gear.append("shovel")
	var price: float = ShopCatalog.price(defs, s, ShopCatalog.SAPLING)
	s.capital = price * 10.0
	assert_eq(ShopCatalog.buy(defs, s, s.host(), ShopCatalog.SAPLING, 4), "")
	assert_eq(s.host().inv["sapling"] as int, 4)
	assert_almost_eq(s.capital, price * 6.0, price * 1e-9)
	s.capital = 0.0
	assert_eq(ShopCatalog.buy(defs, s, s.host(), ShopCatalog.SAPLING, 1), ShopCatalog.NO_MONEY)
	assert_eq(s.host().inv["sapling"] as int, 4)


func test_sapling_is_not_consumable_and_listed_as_offer() -> void:
	var s: GameState = GameState.new_game(defs)
	s.host().gear.append("shovel")
	s.host().inv["sapling"] = 3
	assert_eq(Character.consume(defs, s, s.host(), "sapling", true), Character.NO_ITEM)
	assert_eq(s.host().inv["sapling"] as int, 3, "bleibt im Inventar")
	var found: bool = false
	for o: ShopCatalog.Offer in ShopCatalog.offers(defs, s, s.host()):
		if o.id == "sapling":
			found = true
			assert_true(o.unlocked)
			assert_eq(o.count, 3)
	assert_true(found)

extends GutTest
## HaulMods (src/core, M5.8 B2): Logistik- und Forst-Effekte, Delegation aus Economy.Modifiers und
## die Knoten aus balance.json.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _fx(type: String, value: float) -> Defs.EffectDef:
	var fx: Defs.EffectDef = Defs.EffectDef.new()
	fx.type = type
	fx.value = value
	return fx


func test_defaults_are_neutral() -> void:
	var h: HaulMods = HaulMods.new()
	assert_eq(h.hauler_mult, 1.0)
	assert_eq(h.rush_after_add, 0.0)
	assert_eq(h.plant_growth_mult, 1.0)
	assert_eq(h.plantation_price_mult, 1.0)
	assert_eq(h.trader_mult, 1.0)
	assert_false(h.plantation_auto)
	assert_false(h.stump_grinder)


func test_add_effect_accumulates() -> void:
	var h: HaulMods = HaulMods.new()
	assert_true(h.add_effect(_fx(Defs.EFFECT_HAULER_MULT, 1.25)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_HAULER_MULT, 1.25)))
	assert_almost_eq(h.hauler_mult, 1.5625, 1e-12)
	assert_true(h.add_effect(_fx(Defs.EFFECT_RUSH_AFTER_ADD, 600.0)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_RUSH_AFTER_ADD, 300.0)))
	assert_eq(h.rush_after_add, 900.0)
	assert_true(h.add_effect(_fx(Defs.EFFECT_PLANT_GROWTH_MULT, 0.8)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_PLANTATION_PRICE_MULT, 1.2)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_TRADER_MULT, 1.08)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_PLANTATION_AUTO, 1.0)))
	assert_true(h.add_effect(_fx(Defs.EFFECT_STUMP_GRINDER, 1.0)))
	assert_almost_eq(h.plant_growth_mult, 0.8, 1e-12)
	assert_almost_eq(h.plantation_price_mult, 1.2, 1e-12)
	assert_almost_eq(h.trader_mult * 1.25, 1.35, 1e-12, "Direktvermarktung 1,25 auf 1,35")
	assert_true(h.plantation_auto)
	assert_true(h.stump_grinder)


func test_unknown_effect_is_rejected() -> void:
	var h: HaulMods = HaulMods.new()
	assert_false(h.add_effect(_fx(Defs.EFFECT_CLICK_MULT, 2.0)))
	assert_eq(h.hauler_mult, 1.0)
	for t: String in HaulMods.TYPES:
		assert_true(t in Defs.GLOBAL_EFFECTS, "%s ist ein globaler Effekt" % t)


func test_modifiers_delegate_to_haul() -> void:
	var e: Economy = Economy.new(defs)
	var st: GameState = GameState.new_game(defs)
	assert_eq(e.modifiers(st).haul.hauler_mult, 1.0)
	for id: String in ["dispatch_1", "dispatch_2", "stump_grinder", "yard_order"]:
		st.upgrades[id] = true
	var m: Economy.Modifiers = e.modifiers(st)
	assert_almost_eq(m.haul.hauler_mult, 1.5625, 1e-12)
	assert_true(m.haul.stump_grinder)
	assert_eq(m.haul.rush_after_add, 600.0)
	assert_false(m.haul.plantation_auto)


func test_logistics_and_forestry_nodes_have_effects() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	for id: String in ["dispatch_1", "direct_marketing", "stump_grinder"]:
		var u: Defs.UpgradeDef = defs.get_upgrade(id)
		assert_not_null(u, id)
		assert_false(u.placeholder, "%s wirkt" % id)
		assert_eq(u.effects.size(), 1)
	assert_eq(defs.get_upgrade("direct_marketing").effects[0].value, 1.08)
	var gate: Defs.UpgradeDef = defs.get_upgrade("hire_gardener")
	assert_false(gate.placeholder, "Gärtner-Zulassung wirkt")
	assert_eq(gate.effects[0].type, Defs.EFFECT_GARDENER_ACCESS)
	var h: HaulMods = HaulMods.new()
	assert_true(h.add_effect(gate.effects[0]))
	assert_true(h.gardener_access)


func test_shop_text_for_new_effects() -> void:
	var fmt: NumberFormat = NumberFormat.new()
	assert_eq(ShopModel.effect_value_text(Defs.EFFECT_HAULER_MULT, 1.25, fmt).left(1), "+")
	assert_eq(ShopModel.effect_value_text(Defs.EFFECT_STUMP_GRINDER, 1.0, fmt), "")
	assert_eq(ShopModel.effect_value_text(Defs.EFFECT_RUSH_AFTER_ADD, 600.0, fmt), "+10")
	for t: String in HaulMods.TYPES:
		assert_true(ShopModel.FX_KEYS.has(t), "%s hat einen Beschreibungs-Key" % t)


func test_carrier_cart_triples_carrier_load() -> void:
	var u: Defs.UpgradeDef = defs.get_upgrade("carrier_cart")
	assert_not_null(u, "Knoten Karre fuer Traeger")
	assert_eq(u.effects[0].type, Defs.EFFECT_CARRIER_LOAD_MULT)
	var e: Economy = Economy.new(defs)
	var st: GameState = GameState.new_game(defs)
	assert_eq(e.modifiers(st).haul.carrier_load_mult, 1.0)
	st.upgrades["carrier_cart"] = true
	var mult: float = e.modifiers(st).haul.carrier_load_mult
	assert_eq(mult, 3.0)
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var carrier: DefsProgress.HaulerKind = h.kind("carrier")
	assert_eq(carrier.load_of(mult), carrier.load_st * 3.0)
	assert_eq(h.kind("truck").load_of(mult), h.kind("truck").load_st, "nur Traeger")
	var base: float = LogPiles.capacity(h, {"carrier": 10}, 1.0, 100.0)
	var cart: float = LogPiles.capacity(h, {"carrier": 10}, 1.0, 100.0, mult)
	assert_almost_eq(cart / base, carrier.rate_at(100.0, 3.0) / carrier.rate_at(100.0), 1e-12)
	assert_almost_eq(cart / base, 3.0, 1e-9, "Wege gleich, Ladung dreifach")
	var truck: float = LogPiles.capacity(h, {"truck": 1}, 1.0, 100.0)
	assert_eq(LogPiles.capacity(h, {"truck": 1}, 1.0, 100.0, mult), truck)

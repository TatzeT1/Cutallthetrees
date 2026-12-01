extends GutTest
## ShopModel (M2 Teil B): UI-unabhängige Shop-Schicht über Economy. Fixture-Daten:
## p1 10 $ (×1,5), p2 100 $ (×1,2, Preisfaktor 0,5), p3 1000 $ (erzeugt p2),
## Meilensteine 10 (×2) und 25 (×3), Werkzeuge k1–k3, Veredelung r0–r2, Abzweige c1_a/c1_b
## (frühere Weiche, M5.8). Werkzeuge kauft der Händler ([ShopCatalog]), nicht der ShopModel.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9
const NBSP: String = NumberFormat.NBSP

var defs: Defs
var eco: Economy
var state: GameState
var shop: ShopModel
var de: NumberFormat = NumberFormat.new("de")
var en: NumberFormat = NumberFormat.new("en")


func before_each() -> void:
	defs = Fixture.minimal_defs()
	assert_eq(defs.errors, PackedStringArray(), "Fixture gültig")
	eco = Economy.new(defs)
	state = GameState.new_game(defs)
	shop = ShopModel.new(eco, state)


func _ids_producers(rows: Array[ShopModel.ProducerRow]) -> PackedStringArray:
	var out: PackedStringArray = []
	for r: ShopModel.ProducerRow in rows:
		out.append(r.id)
	return out


func _ids_upgrades(rows: Array[ShopModel.UpgradeRow]) -> PackedStringArray:
	var out: PackedStringArray = []
	for r: ShopModel.UpgradeRow in rows:
		out.append(r.id)
	return out


func _find_upgrade(rows: Array[ShopModel.UpgradeRow], id: String) -> ShopModel.UpgradeRow:
	for r: ShopModel.UpgradeRow in rows:
		if r.id == id:
			return r
	return null


# --- Kaufmodus -----------------------------------------------------------------------------


func test_buy_mode_default_and_set() -> void:
	assert_eq(shop.buy_mode, 1)
	assert_true(shop.set_buy_mode(10))
	assert_eq(shop.buy_mode, 10)
	assert_true(shop.set_buy_mode(Economy.BUY_MAX))
	assert_eq(shop.buy_mode, Economy.BUY_MAX)
	assert_false(shop.set_buy_mode(5), "nur ×1/×10/×Max")
	assert_false(shop.set_buy_mode(0))
	assert_eq(shop.buy_mode, Economy.BUY_MAX, "ungültiger Wert ändert nichts")


func test_cycle_buy_mode() -> void:
	assert_eq(shop.cycle_buy_mode(), 10)
	assert_eq(shop.cycle_buy_mode(), Economy.BUY_MAX)
	assert_eq(shop.cycle_buy_mode(), 1)


func test_buy_mode_keys() -> void:
	assert_eq(ShopModel.buy_mode_key(1), "SHOP_MODE_X1")
	assert_eq(ShopModel.buy_mode_key(10), "SHOP_MODE_X10")
	assert_eq(ShopModel.buy_mode_key(Economy.BUY_MAX), "SHOP_MODE_MAX")


# --- Produzenten ---------------------------------------------------------------------------


func test_new_game_shows_first_producer_and_one_locked_teaser() -> void:
	var rows: Array[ShopModel.ProducerRow] = shop.producer_rows()
	assert_eq(_ids_producers(rows), PackedStringArray(["p1", "p2"]))
	assert_true(rows[0].unlocked)
	assert_eq(rows[0].unlock_req_key, "")
	assert_false(rows[0].affordable, "5 $ reichen nicht für 10 $")
	assert_almost_eq(rows[0].cost, 10.0, EPS)
	assert_false(rows[1].unlocked)
	assert_eq(rows[1].unlock_req_key, "PROD_P1_NAME", "Hinweis: erst eine Einheit p1")
	assert_false(rows[1].affordable)


func test_rows_grow_with_unlocks() -> void:
	state.bought["p1"] = 1
	assert_eq(_ids_producers(shop.producer_rows()), PackedStringArray(["p1", "p2", "p3"]))
	state.bought["p2"] = 1
	var rows: Array[ShopModel.ProducerRow] = shop.producer_rows()
	assert_eq(rows.size(), 3, "kein weiterer Produzent in der Fixture")
	assert_true(rows[2].unlocked)


func test_row_values_come_from_economy() -> void:
	state.bought["p1"] = 4
	state.bought["p2"] = 2
	state.capital = 10_000.0
	var m: Economy.Modifiers = eco.modifiers(state)
	for r: ShopModel.ProducerRow in shop.producer_rows():
		assert_eq(r.bought, state.get_bought(r.id))
		assert_almost_eq(r.cost, eco.producer_cost(state, r.id, 1), EPS, r.id)
		assert_almost_eq(r.unit_rate, eco.producer_unit_rate(state, r.id, m), EPS, r.id)
		assert_almost_eq(r.total_rate, eco.producer_rate(state, r.id, m), EPS, r.id)
	var p2: ShopModel.ProducerRow = shop.producer_row("p2")
	assert_almost_eq(p2.price_factor, 0.5, EPS)
	assert_eq(p2.name_key, "PROD_P2_NAME")
	assert_eq(p2.desc_key, "PROD_P2_DESC")
	assert_eq(p2.index, 1)
	assert_null(shop.producer_row("gibt_es_nicht"))


func test_amount_and_cost_per_mode() -> void:
	state.bought["p1"] = 2
	state.capital = 500.0
	shop.set_buy_mode(10)
	var r10: ShopModel.ProducerRow = shop.producer_row("p1")
	assert_eq(r10.amount, 10)
	assert_almost_eq(r10.cost, eco.producer_cost(state, "p1", 10), 1e-6)
	assert_false(r10.affordable, "10 Stück kosten mehr als 500 $")
	shop.set_buy_mode(Economy.BUY_MAX)
	var rmax: ShopModel.ProducerRow = shop.producer_row("p1")
	assert_eq(rmax.amount, eco.max_buyable(state, "p1"))
	assert_gt(rmax.amount, 1)
	assert_true(rmax.affordable)
	assert_lte(rmax.cost, state.capital)


func test_max_mode_without_money_shows_one_unit_price() -> void:
	state.capital = 0.0
	shop.set_buy_mode(Economy.BUY_MAX)
	var r: ShopModel.ProducerRow = shop.producer_row("p1")
	assert_eq(r.amount, 1, "Preisanzeige für ein Stück")
	assert_almost_eq(r.cost, 10.0, EPS)
	assert_false(r.affordable)


func test_rate_gain_includes_milestone() -> void:
	state.bought["p1"] = 9
	var r: ShopModel.ProducerRow = shop.producer_row("p1")
	# 9 × 0,5 = 4,5 Bäume/s -> 10 × 0,5 × 2 (Meilenstein 10) = 10 Bäume/s.
	assert_almost_eq(r.rate_gain, 5.5, EPS)
	assert_eq(state.get_bought("p1"), 9, "Zustand nach der Vorschau unverändert")


func test_rate_gain_leaves_missing_entry_missing() -> void:
	var r: ShopModel.ProducerRow = shop.producer_row("p1")
	assert_almost_eq(r.rate_gain, 0.5, EPS)
	assert_false(state.bought.has("p1"), "Vorschau legt keinen Eintrag an")
	var saved: Dictionary = state.to_dict()
	shop.producer_rows()
	assert_eq(state.to_dict(), saved, "producer_rows verändert den Spielstand nicht")


func test_next_milestone_and_spawns() -> void:
	state.bought["p1"] = 12
	state.bought["p2"] = 1
	state.produced["p2"] = 3.5
	assert_eq(shop.producer_row("p1").next_milestone, 25)
	assert_almost_eq(shop.producer_row("p1").next_milestone_mult, 3.0, EPS)
	state.bought["p1"] = 30
	assert_eq(shop.producer_row("p1").next_milestone, -1)
	assert_almost_eq(shop.producer_row("p1").next_milestone_mult, 1.0, EPS)
	assert_eq(shop.producer_row("p3").spawns_key, "PROD_P2_NAME")
	assert_eq(shop.producer_row("p1").spawns_key, "")
	assert_almost_eq(shop.producer_row("p2").produced, 3.5, EPS, "getrennt gezählt")


func test_buy_producer_single() -> void:
	state.capital = 25.0
	assert_eq(shop.buy_producer("p1"), 1)
	assert_eq(state.get_bought("p1"), 1)
	assert_almost_eq(state.capital, 15.0, EPS)
	assert_eq(shop.buy_producer("p1"), 1, "15 $ für das zweite Stück")
	assert_almost_eq(state.capital, 0.0, EPS)
	assert_eq(shop.buy_producer("p1"), 0, "kein Geld mehr")


func test_buy_producer_ten_is_all_or_nothing() -> void:
	state.capital = 100.0
	shop.set_buy_mode(10)
	assert_eq(shop.buy_producer("p1"), 0)
	assert_eq(state.get_bought("p1"), 0)
	assert_almost_eq(state.capital, 100.0, EPS)
	state.capital = eco.producer_cost(state, "p1", 10)
	assert_eq(shop.buy_producer("p1"), 10)
	assert_eq(state.get_bought("p1"), 10)


func test_buy_producer_max() -> void:
	state.capital = 1000.0
	shop.set_buy_mode(Economy.BUY_MAX)
	var expected: int = eco.max_buyable(state, "p1")
	assert_eq(shop.buy_producer("p1"), expected)
	assert_eq(state.get_bought("p1"), expected)
	assert_lt(state.capital, eco.producer_cost(state, "p1", 1), "Rest reicht nicht für mehr")


func test_buy_locked_producer_fails() -> void:
	state.capital = 1e6
	assert_eq(shop.buy_producer("p3"), 0, "p3 braucht erst p2")
	assert_eq(state.get_bought("p3"), 0)


# --- Upgrades ------------------------------------------------------------------------------


func test_upgrade_rows_new_game() -> void:
	var rows: Array[ShopModel.UpgradeRow] = shop.upgrade_rows(de)
	# Kaufbar (nach Preis): click_x 30 $, Veredelung r1 150 $ (Vorgänger r0), price 200 $.
	# Gesperrt: p1_m1 50 $ als einziger Ausblick für p1 (die Abzweige c1 warten dahinter).
	assert_eq(_ids_upgrades(rows), PackedStringArray(["click_x", "r1", "price", "p1_m1"]))
	assert_true(rows[0].available)
	assert_false(rows[0].affordable, "5 $ < 30 $")
	var teaser: ShopModel.UpgradeRow = _find_upgrade(rows, "p1_m1")
	assert_false(teaser.available)
	assert_eq(teaser.req_key, "PROD_P1_NAME")
	assert_eq(teaser.req_count, 1)
	assert_eq(teaser.req_have, 0)
	var ref: ShopModel.UpgradeRow = _find_upgrade(rows, "r1")
	assert_eq(ref.kind, ShopModel.KIND_REFINEMENT)
	assert_true(ref.available, "M5.8: Produktlinie hängt nur an ihrer Vorgängerin")


func test_upgrade_rows_only_one_teaser_per_producer() -> void:
	state.bought["p1"] = 1
	state.capital = 10_000.0
	var ids: PackedStringArray = _ids_upgrades(shop.upgrade_rows(de))
	assert_true(ids.has("p1_m1"), "jetzt kaufbar")
	assert_true(ids.has("c1_a") and ids.has("c1_b"), "beide früheren Weichen-Optionen kaufbar")
	assert_true(ids.has("p1_m2"), "nächster Ausblick für p1 (10 Stück)")
	assert_true(ids.has("p2_price"), "p2 ist freigeschaltet: billigster Ausblick")
	assert_false(ids.has("global"), "zweiter p2-Ausblick versteckt")
	assert_false(ids.has("p3_spawn"), "p3 noch gesperrt: kein Ausblick")


func test_placeholder_nodes_are_not_offered() -> void:
	var d: Dictionary = Fixture.minimal_dict()
	(
		(d["upgrades"] as Array)
		. append(
			{
				"id": "ph",
				"name_key": "UPG_PH_NAME",
				"desc_key": "UPG_PH_DESC",
				"cost": 1.0,
				"path": "forestry",
				"placeholder": true,
				"effects": [],
			}
		)
	)
	var d2: Defs = Defs.from_dict(d)
	assert_eq(d2.errors, PackedStringArray())
	var m: ShopModel = ShopModel.new(Economy.new(d2), GameState.new_game(d2))
	assert_false(_ids_upgrades(m.upgrade_rows(de)).has("ph"))
	assert_false(m.buy_upgrade_row(ShopModel.KIND_UPGRADE, "ph"))


func test_upgrade_row_values() -> void:
	state.bought["p1"] = 1
	state.capital = 60.0
	var r: ShopModel.UpgradeRow = _find_upgrade(shop.upgrade_rows(de), "p1_m1")
	assert_eq(r.kind, ShopModel.KIND_UPGRADE)
	assert_eq(r.name_key, "UPG_P1_M1_NAME")
	assert_eq(r.desc_key, "UPG_P1_M1_DESC")
	assert_almost_eq(r.cost, 50.0, EPS)
	assert_true(r.available)
	assert_true(r.affordable)
	assert_eq(r.effects.size(), 1)
	assert_eq(r.effects[0].key, "SHOP_FX_PRODUCER_MULT")
	assert_eq(r.effects[0].target_key, "PROD_P1_NAME")
	assert_eq(r.effects[0].value_text, "×2")


func test_bought_upgrade_disappears() -> void:
	state.bought["p1"] = 1
	state.capital = 60.0
	assert_true(shop.buy_upgrade_row(ShopModel.KIND_UPGRADE, "p1_m1"))
	assert_true(state.has_upgrade("p1_m1"))
	assert_almost_eq(state.capital, 10.0, EPS)
	assert_false(_ids_upgrades(shop.upgrade_rows(de)).has("p1_m1"))
	assert_false(shop.buy_upgrade_row(ShopModel.KIND_UPGRADE, "p1_m1"), "nicht doppelt")


func test_buy_refinement_rows() -> void:
	state.capital = 1000.0
	assert_false(shop.buy_upgrade_row(ShopModel.KIND_REFINEMENT, "r2"), "erst r1")
	assert_true(shop.buy_upgrade_row(ShopModel.KIND_REFINEMENT, "r1"))
	assert_eq(state.refinement_level, 1)
	var r2: ShopModel.UpgradeRow = _find_upgrade(shop.upgrade_rows(de), "r2")
	assert_true(r2.available, "Vorgänger r1 gekauft")
	assert_false(r2.affordable, "5.000 $ > 850 $")
	assert_false(shop.buy_upgrade_row("unbekannt", "r2"))
	assert_false(shop.buy_upgrade_row(ShopModel.KIND_REFINEMENT, "r2"), "zu teuer")


func test_refinement_effect_line() -> void:
	var ref: ShopModel.UpgradeRow = _find_upgrade(shop.upgrade_rows(de), "r1")
	assert_eq(ref.effects[0].key, ShopModel.FX_REFINEMENT_KEY)
	assert_eq(ref.effects[0].value_text, de.money(3.0))


func test_former_choice_options_have_their_own_effects() -> void:
	state.bought["p1"] = 1
	var a: ShopModel.UpgradeRow = _find_upgrade(shop.upgrade_rows(de), "c1_a")
	assert_eq(a.name_key, "UPG_C1_A_NAME")
	assert_almost_eq(a.cost, 100.0, EPS)
	assert_eq(a.effects.size(), 1)
	assert_eq(a.effects[0].key, "SHOP_FX_GLOBAL_RATE_MULT")
	assert_eq(a.effects[0].value_text, "+25" + NBSP + "%")


# --- Effekt-Texte --------------------------------------------------------------------------


func test_effect_value_text() -> void:
	var mult: String = Defs.EFFECT_PRODUCER_MULT
	assert_eq(ShopModel.effect_value_text(mult, 2.0, de), "×2")
	assert_eq(ShopModel.effect_value_text(mult, 2.5, de), "×2,5")
	assert_eq(ShopModel.effect_value_text(mult, 2.5, en), "×2.5")
	assert_eq(ShopModel.effect_value_text(mult, 1.5, en), "+50%")
	assert_eq(ShopModel.effect_value_text(mult, 0.85, de), "−15" + NBSP + "%")
	assert_eq(ShopModel.effect_value_text(Defs.EFFECT_EVENT_COST_MULT, 0.5, en), "−50%")
	assert_eq(ShopModel.effect_value_text(DefsProgress.FX_CARRY_ADD, 2.0, de), "+2")
	assert_eq(ShopModel.effect_value_text(DefsProgress.FX_LEVEL_CAP_ADD, 5.0, en), "+5")
	assert_eq(ShopModel.effect_value_text(DefsProgress.FX_GYM_ACCESS, 1.0, de), "", "Schalter")
	assert_eq(ShopModel.effect_value_text(DefsProgress.FX_HIT_MULT, 1.15, de), "+15" + NBSP + "%")


func test_signed_percent_rounds_float_noise() -> void:
	assert_eq(ShopModel.signed_percent((1.1 - 1.0) * 100.0, en), "+10%")
	assert_eq(ShopModel.signed_percent(0.0, en), "+0%")
	assert_eq(ShopModel.signed_percent(-33.333, de), "−33,3" + NBSP + "%")


func test_describe_every_effect_type_has_key() -> void:
	var all: PackedStringArray = Defs.TARGETED_EFFECTS + Defs.GLOBAL_EFFECTS
	for t: String in all:
		var fx: Defs.EffectDef = Defs.EffectDef.new()
		fx.type = t
		fx.target = "p1" if Defs.TARGETED_EFFECTS.has(t) else ""
		fx.value = 1.5
		var line: ShopModel.EffectLine = shop.describe_effect(fx, de)
		assert_ne(line.key, "", t)
		assert_eq(line.target_key, "PROD_P1_NAME" if fx.target != "" else "", t)
	var lines: Array[ShopModel.EffectLine] = shop.describe_effects(
		defs.get_upgrade("p2_price").effects, en
	)
	assert_eq(lines.size(), 1)
	assert_eq(lines[0].key, "SHOP_FX_PRODUCER_PRICE_MULT")
	assert_eq(lines[0].value_text, "+60%")


func test_effect_keys_exist_in_strings_csv() -> void:
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	var keys: Array[String] = []
	keys.assign(ShopModel.FX_KEYS.values())
	keys.append(ShopModel.FX_REFINEMENT_KEY)
	for mode: int in ShopModel.BUY_MODES:
		keys.append(ShopModel.buy_mode_key(mode))
	for k: String in keys:
		assert_true(csv.contains("\n" + k + ","), "Key %s in strings.csv" % k)


# --- Spielende und Zusammenfassung ---------------------------------------------------------


func test_affordable_count() -> void:
	state.bought["p1"] = 3
	state.capital = 1000.0
	# Produzenten: p1, p2 (p3 gesperrt) = 2. Upgrades: r1, click_x, p1_m1, price, c1_a, c1_b = 6.
	assert_eq(shop.affordable_count(de), 8)
	state.capital = 0.0
	assert_eq(shop.affordable_count(de), 0)


func test_closed_after_forest_is_gone() -> void:
	state.bought["p1"] = 3
	state.capital = 1e9
	assert_true(shop.is_open())
	state.felled = defs.target_trees
	assert_false(shop.is_open())
	assert_eq(shop.affordable_count(de), 0)
	assert_false(shop.producer_row("p1").affordable)
	assert_eq(shop.buy_producer("p1"), 0)
	assert_false(shop.buy_upgrade_row(ShopModel.KIND_UPGRADE, "c1_a"))
	assert_eq(state.get_bought("p1"), 3)


# --- Anbindung an GameSession und echte Spieldaten -----------------------------------------


func test_session_owns_shop_on_same_state() -> void:
	var s: GameSession = GameSession.start(defs, null, 1_800_000_000.0, 1)
	assert_not_null(s.shop)
	assert_same(s.shop.state, s.state)
	s.state.capital = 10.0
	assert_eq(s.shop.buy_producer("p1"), 1)
	assert_almost_eq(s.stats().trees_per_second, 0.5, EPS, "Kauf wirkt sofort im HUD")


func test_real_balance_all_keys_translated() -> void:
	var real: Defs = Defs.load_file()
	assert_true(real.is_valid())
	var st: GameState = GameState.new_game(real)
	for p: Defs.ProducerDef in real.producers:
		st.bought[p.id] = 1
	st.capital = 1e30
	var m: ShopModel = ShopModel.new(Economy.new(real), st)
	var keys: Array[String] = []
	for r: ShopModel.ProducerRow in m.producer_rows():
		keys.append_array([r.name_key, r.desc_key])
	for r: ShopModel.UpgradeRow in m.upgrade_rows(de):
		keys.append_array([r.name_key, r.desc_key])
		for l: ShopModel.EffectLine in r.effects:
			keys.append(l.key)
	assert_eq(m.producer_rows().size(), real.producers.size())
	TranslationServer.set_locale("de")
	for k: String in keys:
		assert_ne(tr(k), k, "übersetzt: %s" % k)


# --- M4: Art-Beschriftung, Stufenleitern, Sondermechaniken --------------------------------


func test_upgrade_tier_grows_with_producer_stage() -> void:
	# Echte Daten: 10 Produzenten, 5 Stufen -> je zwei Produzenten teilen sich eine Stufe.
	var tiers: Array[int] = []
	for i: int in 10:
		tiers.append(ShopModel.upgrade_tier(i, 10))
	assert_eq(tiers, [0, 0, 1, 1, 2, 2, 3, 3, 4, 4] as Array[int])
	assert_eq(ShopModel.upgrade_tier(-1, 10), 0, "unbekannter Produzent = unterste Stufe")
	assert_eq(ShopModel.upgrade_tier(3, 0), 0, "keine Produzenten")
	assert_eq(ShopModel.upgrade_tier(99, 10), 4, "nach oben begrenzt")
	# Fixture mit 3 Produzenten: p1 -> 0, p2 -> 1, p3 -> 3.
	assert_eq(ShopModel.upgrade_tier(1, 3), 1)
	assert_eq(ShopModel.upgrade_tier(2, 3), 3)


func test_upgrade_rows_carry_corporate_kind_key() -> void:
	state.bought["p1"] = 3
	state.capital = 1e9
	var rows: Array[ShopModel.UpgradeRow] = shop.upgrade_rows(de)
	var r: ShopModel.UpgradeRow = _find_upgrade(rows, "p1_m1")
	assert_not_null(r)
	assert_eq(r.kind_key, "SHOP_KIND_UPGRADE_T1")
	assert_eq(r.step, 0, "Upgrades haben keine Stufenleiter")
	assert_eq(shop.upgrade_kind_key(defs.get_upgrade("p1_m1")), "SHOP_KIND_UPGRADE_T1")


func test_real_balance_kind_keys_escalate() -> void:
	var real: Defs = Defs.load_file()
	var m: ShopModel = ShopModel.new(Economy.new(real), GameState.new_game(real))
	assert_eq(m.upgrade_kind_key(real.get_upgrade("p1_m1")), "SHOP_KIND_UPGRADE_T1")
	assert_eq(m.upgrade_kind_key(real.get_upgrade("p4_m1")), "SHOP_KIND_UPGRADE_T2")
	assert_eq(m.upgrade_kind_key(real.get_upgrade("p6_lobby1")), "SHOP_KIND_UPGRADE_T3")
	assert_eq(m.upgrade_kind_key(real.get_upgrade("p8_factory")), "SHOP_KIND_UPGRADE_T4")
	assert_eq(m.upgrade_kind_key(real.get_upgrade("p10_m1")), "SHOP_KIND_UPGRADE_T5")
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	for k: String in ShopModel.UPGRADE_TIER_KEYS:
		assert_true(csv.contains("\n" + k + ","), "Key %s in strings.csv" % k)


func test_refinement_row_shows_ladder_position() -> void:
	var ref: ShopModel.UpgradeRow = _find_upgrade(shop.upgrade_rows(de), defs.refinements[1].id)
	assert_eq(ref.kind_key, ShopModel.KIND_REFINEMENT_KEY)
	assert_eq([ref.step, ref.steps], [2, defs.refinements.size()])
	state.refinement_level = 1
	assert_eq(_find_upgrade(shop.upgrade_rows(de), defs.refinements[2].id).step, 3)


func test_producer_row_replication_and_live_only() -> void:
	var real: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(real)
	var m: ShopModel = ShopModel.new(Economy.new(real), st)
	var p10: ShopModel.ProducerRow = m.producer_row("p10")
	assert_eq(p10.doubling_s, real.get_producer("p10").replication_doubling_s)
	assert_gt(p10.doubling_s, 0.0)
	assert_true(p10.live_only)
	var p1: ShopModel.ProducerRow = m.producer_row("p1")
	assert_eq(p1.doubling_s, 0.0)
	assert_false(p1.live_only)

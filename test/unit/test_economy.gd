extends GutTest
## Formeln aus economy.gd gegen Hand-Rechnungen (Fixture-Daten, nicht balance.json).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-9

var defs: Defs
var eco: Economy
var s: GameState


func before_each() -> void:
	defs = Fixture.minimal_defs()
	assert_eq(defs.errors, PackedStringArray(), "Fixture gültig")
	eco = Economy.new(defs)
	s = GameState.new_game(defs)


# --- Reine Kostenformeln ----------------------------------------------------------------


func test_cost_of_next_hand_calc() -> void:
	assert_almost_eq(Economy.cost_of_next(10.0, 1.15, 0), 10.0, EPS)
	assert_almost_eq(Economy.cost_of_next(10.0, 1.15, 1), 11.5, EPS)
	assert_almost_eq(Economy.cost_of_next(10.0, 1.15, 2), 13.225, EPS)


func test_cost_of_n_hand_calc() -> void:
	# 10 + 11.5 + 13.225 = 34.725
	assert_almost_eq(Economy.cost_of_n(10.0, 1.15, 0, 3), 34.725, EPS)
	# ab Bestand 2: 13.225 + 15.20875 = 28.43375
	assert_almost_eq(Economy.cost_of_n(10.0, 1.15, 2, 2), 28.43375, EPS)
	# r = 2: 1 + 2 + 4 + 8 = 15
	assert_almost_eq(Economy.cost_of_n(1.0, 2.0, 0, 4), 15.0, EPS)


func test_cost_of_n_matches_sum_of_singles() -> void:
	var total: float = 0.0
	for k: int in range(7, 47):
		total += Economy.cost_of_next(3.5, 1.13, k)
	assert_almost_eq(Economy.cost_of_n(3.5, 1.13, 7, 40), total, total * 1e-12)


func test_cost_of_n_edge_cases() -> void:
	assert_eq(Economy.cost_of_n(10.0, 1.15, 5, 0), 0.0, "n = 0 kostet nichts")
	assert_eq(Economy.cost_of_n(10.0, 1.15, 5, -3), 0.0, "negatives n kostet nichts")
	assert_almost_eq(Economy.cost_of_n(10.0, 1.0, 5, 7), 70.0, EPS, "r = 1: linear")


func test_max_affordable_hand_calc() -> void:
	# 3 Stück kosten 10 + 11.5 + 13.225 = 34.725 (genaue Grenze: eigener Test unten).
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, 34.7251), 3)
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, 34.72), 2)
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, 9.99), 0)
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, 10.0), 1)
	assert_eq(Economy.max_affordable(1.0, 2.0, 0, 15.0), 4)
	assert_eq(Economy.max_affordable(1.0, 2.0, 0, 14.999), 3)
	assert_eq(Economy.max_affordable(10.0, 1.0, 0, 95.0), 9, "r = 1")


func test_max_affordable_exact_boundary_from_formula() -> void:
	for n: int in [1, 2, 5, 17, 60, 150]:
		var money: float = Economy.cost_of_n(7.0, 1.15, 3, n)
		assert_eq(Economy.max_affordable(7.0, 1.15, 3, money), n, "genau bezahlbar: %d" % n)
		var less: float = money * (1.0 - 1e-12)
		assert_eq(Economy.max_affordable(7.0, 1.15, 3, less), n - 1, "knapp zu wenig: %d" % n)


func test_max_affordable_degenerate_inputs() -> void:
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, 0.0), 0, "Geld 0")
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, -50.0), 0, "negatives Geld")
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, NAN), 0, "NaN")
	assert_eq(Economy.max_affordable(10.0, 1.15, 0, INF), 0, "unendlich")
	assert_eq(Economy.max_affordable(0.0, 1.15, 0, 100.0), 0, "Basis 0")
	assert_eq(Economy.max_affordable(10.0, 0.5, 0, 100.0), 0, "Wachstum < 1")
	assert_eq(Economy.max_affordable(10.0, 1.15, 10000, 1e300), 0, "Kosten laufen über")


func test_max_affordable_huge_amounts() -> void:
	assert_eq(Economy.max_affordable(1.0, 1.0, 0, 1e300), Economy.MAX_BULK, "gekappt")
	assert_eq(Economy.max_affordable(1.0, 1.0, 0, 1e300, 25), 25, "eigene Grenze")
	var n: int = Economy.max_affordable(1.0, 1.15, 0, 1e300)
	assert_gt(n, 4000)
	assert_true(Economy.cost_of_n(1.0, 1.15, 0, n) <= 1e300)
	assert_true(Economy.cost_of_n(1.0, 1.15, 0, n + 1) > 1e300)


func test_max_affordable_property_never_overspends() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4711
	for i: int in 3000:
		var base: float = pow(10.0, rng.randf_range(-2.0, 14.0))
		var growth: float = rng.randf_range(1.01, 1.3)
		var owned: int = rng.randi_range(0, 300)
		var money: float = pow(10.0, rng.randf_range(-3.0, 16.0))
		var n: int = Economy.max_affordable(base, growth, owned, money)
		if n > 0:
			assert_true(Economy.cost_of_n(base, growth, owned, n) <= money, "Fall %d" % i)
		assert_true(Economy.cost_of_n(base, growth, owned, n + 1) > money, "Fall %d" % i)


# --- Produzenten kaufen -------------------------------------------------------------------


func test_unlock_requires_previous_producer() -> void:
	assert_true(eco.is_producer_unlocked(s, "p1"))
	assert_false(eco.is_producer_unlocked(s, "p2"))
	assert_false(eco.is_producer_unlocked(s, "unbekannt"))
	s.bought["p1"] = 1
	assert_true(eco.is_producer_unlocked(s, "p2"))
	assert_false(eco.is_producer_unlocked(s, "p3"))


func test_buy_producer_single_and_bulk() -> void:
	s.capital = 100.0
	assert_true(eco.buy_producer(s, "p1"))
	assert_eq(s.get_bought("p1"), 1)
	assert_almost_eq(s.capital, 90.0, EPS)
	# nächste zwei: 15 + 22.5 = 37.5
	assert_almost_eq(eco.producer_cost(s, "p1", 2), 37.5, EPS)
	assert_true(eco.buy_producer(s, "p1", 2))
	assert_almost_eq(s.capital, 52.5, EPS)
	assert_eq(s.get_bought("p1"), 3)


func test_buy_producer_rejects_unaffordable_without_change() -> void:
	s.capital = 9.99
	assert_false(eco.buy_producer(s, "p1"))
	assert_eq(s.capital, 9.99)
	assert_eq(s.get_bought("p1"), 0)
	s.capital = 1e9
	assert_false(eco.buy_producer(s, "p2"), "gesperrt")
	assert_false(eco.buy_producer(s, "p1", 0), "0 Stück")
	assert_false(eco.buy_producer(s, "p1", -1), "negative Stückzahl")
	assert_false(eco.buy_producer(s, "xx"), "unbekannt")
	assert_eq(s.capital, 1e9)


func test_buy_exactly_all_money_leaves_zero_not_negative() -> void:
	s.capital = Economy.cost_of_n(10.0, 1.5, 0, 6)
	assert_eq(eco.buy_producer_max(s, "p1"), 6)
	assert_gte(s.capital, 0.0)
	assert_almost_eq(s.capital, 0.0, 1e-9)


func test_buy_max_property_capital_never_negative() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	s.bought["p1"] = 1
	s.bought["p2"] = 1
	for i: int in 500:
		s.capital = pow(10.0, rng.randf_range(0.0, 12.0))
		var id: String = ["p1", "p2", "p3"][i % 3]
		var bought: int = eco.buy_producer_max(s, id)
		assert_gte(s.capital, 0.0, "Fall %d" % i)
		if bought > 0:
			assert_false(eco.can_buy_producer(s, id), "danach nichts mehr bezahlbar (%d)" % i)


func test_bulk_amount_modes() -> void:
	s.capital = 34.0
	s.bought["p1"] = 0
	assert_eq(eco.bulk_amount(s, "p1", 1), 1)
	assert_eq(eco.bulk_amount(s, "p1", 10), 10)
	# 10 + 15 = 25 <= 34 < 25 + 22.5
	assert_eq(eco.bulk_amount(s, "p1", Economy.BUY_MAX), 2)
	assert_eq(eco.max_buyable(s, "p1"), 2)
	s.capital = 0.0
	assert_eq(eco.bulk_amount(s, "p1", Economy.BUY_MAX), 1, "Max zeigt mindestens 1 an")
	assert_eq(eco.max_buyable(s, "p1"), 0)
	assert_eq(eco.max_buyable(s, "p2"), 0, "gesperrt")


func test_purchased_count_drives_cost_not_produced() -> void:
	s.bought["p1"] = 1
	s.bought["p2"] = 2
	var before: float = eco.producer_cost(s, "p2")
	s.produced["p2"] = 50.0
	assert_eq(eco.producer_cost(s, "p2"), before, "erzeugte Einheiten zählen nicht für Kosten")
	assert_almost_eq(eco.units(s, "p2"), 52.0, EPS, "gekauft + erzeugt")
	assert_eq(eco.units(s, "p3"), 0.0)
	assert_almost_eq(before, 100.0 * 1.2 * 1.2, EPS)


# --- Produktion -------------------------------------------------------------------------


func test_base_production() -> void:
	s.bought["p1"] = 3
	assert_almost_eq(eco.producer_unit_rate(s, "p1"), 0.5, EPS)
	assert_almost_eq(eco.producer_rate(s, "p1"), 1.5, EPS)
	assert_almost_eq(eco.trees_per_second(s), 1.5, EPS)
	assert_eq(eco.producer_rate(s, "nope"), 0.0)


func test_upgrade_global_and_event_multipliers() -> void:
	s.bought["p1"] = 3
	s.bought["p2"] = 1
	s.upgrades["p1_m1"] = true  # p1 x2
	s.upgrades["global"] = true  # alles x1.5
	# p1: 0.5 * 3 * 2 * 1.5 = 4.5 ; p2: 4 * 1 * 1.5 = 6
	assert_almost_eq(eco.producer_rate(s, "p1"), 4.5, EPS)
	assert_almost_eq(eco.trees_per_second(s), 10.5, EPS)
	s.inspector_bonus_s = 5.0  # x3
	assert_almost_eq(eco.trees_per_second(s), 31.5, EPS)
	s.resistance_kind = "court"  # x0.5
	assert_almost_eq(eco.trees_per_second(s), 15.75, EPS)
	assert_almost_eq(eco.event_rate_mult(s), 1.5, EPS)


func test_milestones() -> void:
	assert_eq(eco.milestone_mult(9), 1.0)
	assert_eq(eco.milestone_mult(10), 2.0)
	assert_eq(eco.milestone_mult(24), 2.0)
	assert_eq(eco.milestone_mult(25), 6.0, "2 * 3")
	assert_eq(eco.milestone_mult(1000), 6.0)
	assert_eq(eco.next_milestone(0), 10)
	assert_eq(eco.next_milestone(10), 25)
	assert_eq(eco.next_milestone(25), -1)
	s.bought["p1"] = 10
	# 0.5 * 10 * 2 = 10
	assert_almost_eq(eco.producer_rate(s, "p1"), 10.0, EPS)


func test_milestones_count_only_purchased_units() -> void:
	s.bought["p1"] = 1
	s.bought["p2"] = 9
	s.produced["p2"] = 100.0
	# Einheiten 109, aber nur 9 gekauft -> kein Meilenstein: 4 * 109 = 436
	assert_almost_eq(eco.producer_rate(s, "p2"), 436.0, EPS)
	s.bought["p2"] = 10
	assert_almost_eq(eco.producer_rate(s, "p2"), 4.0 * 110.0 * 2.0, EPS)


func test_price_refinement_and_income() -> void:
	s.bought["p1"] = 2
	s.bought["p2"] = 1
	assert_eq(eco.price_per_tree(s), 1.0)
	# p1: 1 B/s * 1 $ ; p2: 4 B/s * 1 $ * 0.5 (Preisfaktor) = 2 -> 3 $/s
	assert_almost_eq(eco.income_per_second(s), 3.0, EPS)
	s.refinement_level = 1  # 3 $/Baum
	s.upgrades["price"] = true  # x2
	assert_almost_eq(eco.price_per_tree(s), 6.0, EPS)
	assert_almost_eq(eco.income_per_second(s), 18.0, EPS)
	s.upgrades["p2_price"] = true  # p2 x1.6 -> p2: 4 * 6 * 0.5 * 1.6 = 19.2
	assert_almost_eq(eco.income_per_second(s), 6.0 + 19.2, EPS)


func test_spawn_rate() -> void:
	assert_eq(eco.spawn_rate(s, "p1"), 0.0, "p1 erzeugt nichts")
	s.bought["p3"] = 4
	assert_almost_eq(eco.spawn_rate(s, "p3"), 1.0, EPS, "4 * 0.25")
	s.upgrades["p3_spawn"] = true
	assert_almost_eq(eco.spawn_rate(s, "p3"), 2.0, EPS)
	assert_eq(eco.spawn_rate(s, "xx"), 0.0)


func test_modifiers_can_be_reused() -> void:
	s.bought["p1"] = 3
	s.upgrades["p1_m1"] = true
	var m: Economy.Modifiers = eco.modifiers(s)
	assert_almost_eq(m.producer_mult[0], 2.0, EPS)
	assert_almost_eq(eco.trees_per_second(s, m), eco.trees_per_second(s), EPS)


# --- Klicken ------------------------------------------------------------------------------


func test_click_strength() -> void:
	assert_almost_eq(eco.click_trees(s), 0.25, EPS, "K1")
	s.tool_level = 1
	assert_almost_eq(eco.click_trees(s), 1.0, EPS, "K2")
	s.upgrades["click_x"] = true
	assert_almost_eq(eco.click_trees(s), 2.0, EPS, "Klick x2")
	s.bought["p1"] = 200
	s.upgrades["click_pct"] = true
	# Bäume/s: 0.5 * 200 * 6 (Meilensteine) = 600 ; 1.5 % davon = 9
	assert_almost_eq(eco.trees_per_second(s), 600.0, EPS)
	assert_almost_eq(eco.click_trees(s), 11.0, EPS)


func test_click_applies_trees_and_money() -> void:
	s.capital = 0.0
	s.refinement_level = 1
	var trees: float = eco.click(s)
	assert_almost_eq(trees, 0.25, EPS)
	assert_almost_eq(s.felled, 0.25, EPS)
	assert_almost_eq(s.capital, 0.75, EPS)
	assert_almost_eq(s.total_earned, 0.75, EPS)
	assert_eq(s.clicks, 1)


func test_click_income_uses_producer_price_factors_and_cap() -> void:
	# Werkzeug-Anteil zum vollen Preis, Raten-Anteil zum mittleren Preis der Produktion:
	# p2 hat Preisfaktor 0,5, damit kann ein Klick diesen Faktor nicht umgehen.
	s.refinement_level = 1
	s.bought["p2"] = 10
	s.upgrades["click_pct"] = true
	var m: Economy.Modifiers = eco.modifiers(s)
	var tool_part: float = eco.click_trees(s, m) - m.click_rate_pct * eco.trees_per_second(s, m)
	var expected: float = (
		tool_part * eco.price_per_tree(s, m) + m.click_rate_pct * eco.income_per_second(s, m)
	)
	assert_gt(m.click_rate_pct, 0.0)
	assert_almost_eq(eco.click_income(s), expected, EPS)
	assert_lt(eco.click_income(s), eco.click_trees(s) * eco.price_per_tree(s))
	var before: float = s.capital
	eco.click(s)
	assert_almost_eq(s.capital - before, expected, EPS)
	# Am Waldrest gekappt: Geld nur anteilig zu den gefällten Bäumen.
	var full: float = eco.click_trees(s)
	s.felled += eco.remaining_trees(s) - full * 0.25
	var per_click: float = eco.click_income(s)
	before = s.capital
	assert_almost_eq(eco.click(s), full * 0.25, 1e-6)
	assert_almost_eq(s.capital - before, per_click * 0.25, 1e-6)
	assert_eq(s.felled, defs.target_trees, "Spielende exakt")


func test_click_many_equals_repeated_clicks() -> void:
	s.refinement_level = 1
	s.bought["p1"] = 3
	var other: GameState = s.copy()
	for i: int in 7:
		eco.click(other)
	assert_almost_eq(eco.click_many(s, 7), other.felled, EPS)
	assert_almost_eq(s.felled, other.felled, EPS)
	assert_almost_eq(s.capital, other.capital, EPS)
	assert_eq(s.clicks, 7)
	assert_eq(eco.click_many(s, 0), 0.0, "0 Klicks")
	assert_eq(eco.click_many(s, -3), 0.0, "negative Klicks")
	assert_eq(s.clicks, 7)
	s.felled = defs.target_trees - 0.1
	assert_almost_eq(eco.click_many(s, 1000), 0.1, 1e-6, "nur der Rest")
	assert_eq(s.felled, defs.target_trees, "exakt auf dem Ziel")


func test_click_stops_at_empty_forest() -> void:
	s.felled = defs.target_trees - 0.1
	var trees: float = eco.click(s)
	assert_almost_eq(trees, 0.1, 1e-6)
	assert_eq(s.felled, defs.target_trees)
	assert_eq(eco.click(s), 0.0, "leerer Wald")
	assert_eq(eco.remaining_trees(s), 0.0)


# --- Upgrades, Entweder-oder, Werkzeuge, Veredelung ------------------------------------------


func test_upgrade_requirements_and_purchase() -> void:
	s.capital = 1000.0
	assert_false(eco.is_upgrade_available(s, "p1_m1"), "braucht 1x p1")
	assert_false(eco.buy_upgrade(s, "p1_m1"))
	assert_eq(s.capital, 1000.0)
	s.bought["p1"] = 1
	assert_true(eco.is_upgrade_available(s, "p1_m1"))
	assert_true(eco.buy_upgrade(s, "p1_m1"))
	assert_eq(s.capital, 950.0)
	assert_false(eco.buy_upgrade(s, "p1_m1"), "nur einmal")
	assert_false(eco.is_upgrade_available(s, "p1_m1"))
	assert_false(eco.buy_upgrade(s, "unbekannt"))
	assert_true(eco.is_upgrade_available(s, "price"), "ohne Voraussetzung")


func test_upgrade_too_expensive() -> void:
	s.capital = 199.0
	assert_false(eco.buy_upgrade(s, "price"))
	assert_eq(s.capital, 199.0)
	assert_false(s.has_upgrade("price"))


func test_choice_locks_other_option() -> void:
	s.capital = 1000.0
	assert_false(eco.is_choice_available(s, "c1"), "braucht 3x p1")
	s.bought["p1"] = 3
	assert_true(eco.is_choice_available(s, "c1"))
	assert_false(eco.buy_choice(s, "c1", "falsch"), "unbekannte Option")
	assert_true(eco.buy_choice(s, "c1", "c1_a"))
	assert_eq(s.capital, 900.0)
	assert_eq(s.choices["c1"], "c1_a")
	assert_true(eco.is_choice_option_locked(s, "c1", "c1_b"))
	assert_false(eco.is_choice_option_locked(s, "c1", "c1_a"))
	assert_false(eco.buy_choice(s, "c1", "c1_b"), "Wahl ist endgültig")
	assert_false(eco.is_choice_available(s, "c1"))
	assert_eq(s.capital, 900.0)


func test_choice_effects_apply_both_ways() -> void:
	s.bought["p1"] = 4
	s.choices["c1"] = "c1_a"  # Rate x1.5, Preis x0.8
	assert_almost_eq(eco.trees_per_second(s), 0.5 * 4 * 1.5, EPS)
	assert_almost_eq(eco.price_per_tree(s), 0.8, EPS)
	s.choices["c1"] = "c1_b"  # Preis x1.5, Rate x0.85
	assert_almost_eq(eco.trees_per_second(s), 0.5 * 4 * 0.85, EPS)
	assert_almost_eq(eco.price_per_tree(s), 1.5, EPS)


func test_choice_too_expensive() -> void:
	s.bought["p1"] = 3
	s.capital = 99.0
	assert_false(eco.buy_choice(s, "c1", "c1_a"))
	assert_false(s.choices.has("c1"))


func test_tools_progression() -> void:
	s.capital = 19.0
	assert_eq(eco.next_tool(s).id, "k2")
	assert_false(eco.buy_next_tool(s))
	s.capital = 520.0
	assert_true(eco.buy_next_tool(s))
	assert_true(eco.buy_next_tool(s))
	assert_eq(s.tool_level, 2)
	assert_eq(s.capital, 0.0)
	assert_null(eco.next_tool(s), "bestes Werkzeug erreicht")
	s.capital = 1e9
	assert_false(eco.buy_next_tool(s))


func test_refinement_progression() -> void:
	s.capital = 10000.0
	assert_false(eco.is_refinement_available(s), "braucht 2x p1")
	assert_false(eco.buy_next_refinement(s))
	s.bought["p1"] = 2
	assert_true(eco.buy_next_refinement(s))
	assert_eq(s.refinement_level, 1)
	assert_eq(s.capital, 9850.0)
	assert_false(eco.buy_next_refinement(s), "r2 braucht p3")
	s.bought["p2"] = 1
	s.bought["p3"] = 1
	assert_true(eco.buy_next_refinement(s))
	assert_null(eco.next_refinement(s))
	assert_false(eco.buy_next_refinement(s))
	assert_almost_eq(eco.price_per_tree(s), 9.0, EPS)


# --- Ereignis-Kosten und Fortschritt ------------------------------------------------------


func test_resistance_cost() -> void:
	assert_eq(eco.resistance_cost(s, "court"), 100.0, "Mindestkosten")
	s.bought["p1"] = 1
	s.bought["p2"] = 10
	# p2: 4 * 10 * 2 (Meilenstein) * 0.5 Preisfaktor = 40 $/s ; p1: 0.5 $/s -> 40.5 $/s
	assert_almost_eq(eco.income_per_second(s), 40.5, EPS)
	assert_almost_eq(eco.resistance_cost(s, "court"), 40.5 * 60.0, EPS)
	s.resistance_kind = "court"  # halbiert die Produktion, nicht die Kosten
	assert_almost_eq(eco.resistance_cost(s, "court"), 40.5 * 60.0, EPS)
	s.upgrades["lobby"] = true
	assert_almost_eq(eco.resistance_cost(s, "court"), 40.5 * 30.0, EPS, "Lobby x0.5")
	assert_eq(eco.resistance_cost(s, "gibtsnicht"), 0.0)


func test_pay_resistance() -> void:
	assert_false(eco.pay_resistance(s), "kein Widerstand aktiv")
	s.resistance_kind = "court"
	s.capital = 99.0
	assert_false(eco.pay_resistance(s))
	assert_eq(s.resistance_kind, "court")
	s.capital = 150.0
	assert_true(eco.pay_resistance(s))
	assert_eq(s.resistance_kind, "")
	assert_eq(s.capital, 50.0)


func test_progress_and_remaining_precision() -> void:
	var real: Defs = Defs.load_file()
	var e: Economy = Economy.new(real)
	var st: GameState = GameState.new_game(real)
	assert_eq(e.progress(st), 0.0)
	assert_eq(e.forest_remaining_fraction(st), 1.0)
	st.felled = 1.0
	assert_lt(e.forest_remaining_fraction(st), 1.0, "ein Baum ist sichtbar (kein 1 - x)")
	assert_almost_eq(e.forest_remaining_fraction(st), 1.0 - 1.0 / 3.9e11, 1e-15)
	st.felled = real.target_trees
	assert_eq(e.progress(st), 1.0)
	assert_eq(e.forest_remaining_fraction(st), 0.0)
	st.felled = real.target_trees * 2.0
	assert_eq(e.remaining_trees(st), 0.0, "nie negativ")


func test_real_data_all_upgrades_multiply() -> void:
	var real: Defs = Defs.load_file()
	var e: Economy = Economy.new(real)
	var st: GameState = GameState.new_game(real)
	for u: Defs.UpgradeDef in real.upgrades:
		st.upgrades[u.id] = true
	var m: Economy.Modifiers = e.modifiers(st)
	assert_almost_eq(m.producer_mult[0], 16.0, EPS, "P1: 4 x2")
	assert_almost_eq(m.producer_mult[9], 8.0, EPS, "P10: 3 x2")
	assert_lt(m.event_cost_mult, 1.0, "Lobby")
	assert_almost_eq(m.click_rate_pct, 0.10, EPS, "10 Klick-Upgrades à 1 % (eines je Stufe)")

extends GutTest
## Fabrik-Umbau Paket C (B6): Plätze je Produzentenstufe und Entlassen mit 50 % Abfindung
## ([DefsSlots], [method Economy.slot_limit], [method Economy.dismiss_producer], Befehl
## `producer_dismiss`). Echte Spieldaten aus balance.json.

var defs: Defs
var eco: Economy
var s: GameState


func before_each() -> void:
	defs = Defs.load_file()
	eco = Economy.new(defs)
	s = GameState.new_game(defs)
	s.capital = 1.0e30


func test_data_has_twenty_slots_and_expansion_upgrades() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_eq(defs.producer_slots.base, 20)
	assert_true(defs.producer_slots.limited())
	assert_false(DefsSlots.SlotsDef.new().limited(), "ohne Block kein Limit")
	var total: int = 0
	for u: Defs.UpgradeDef in defs.upgrades:
		total += ProducerSlots.slots_added(u)
	assert_gte(total, 30, "mindestens drei Ausbau-Upgrades je +10")


func test_buy_up_to_twenty_then_blocked() -> void:
	assert_eq(ProducerSlots.limit(defs, s), 20)
	assert_true(eco.buy_producer(s, "p1", 20))
	assert_eq(s.get_bought("p1"), 20)
	assert_eq(ProducerSlots.left(defs, s, "p1"), 0)
	assert_false(eco.can_buy_producer(s, "p1", 1), "21. scheitert")
	assert_false(eco.buy_producer(s, "p1", 1))
	assert_eq(eco.max_buyable(s, "p1"), 0)
	assert_eq(eco.buy_producer_max(s, "p1"), 0)
	# Die Plätze gelten je Stufe: P2 ist frei.
	assert_true(eco.buy_producer(s, "p2", 20))


func test_bulk_and_max_respect_free_slots() -> void:
	assert_true(eco.buy_producer(s, "p1", 15))
	assert_false(eco.can_buy_producer(s, "p1", 10), "x10 passt nicht mehr hinein")
	assert_eq(eco.max_buyable(s, "p1"), 5)
	assert_eq(eco.buy_producer_max(s, "p1"), 5)
	assert_eq(s.get_bought("p1"), 20)


func test_expansion_upgrade_adds_ten_slots() -> void:
	assert_true(eco.buy_producer(s, "p1", 20))
	s.upgrades["slots_1"] = true
	assert_eq(ProducerSlots.limit(defs, s), 30)
	assert_true(eco.buy_producer(s, "p1", 10))
	assert_false(eco.can_buy_producer(s, "p1", 1))
	s.upgrades["slots_2"] = true
	assert_eq(ProducerSlots.limit(defs, s), 40)


func test_old_saves_over_the_limit_keep_their_units() -> void:
	s.bought["p1"] = 80
	assert_eq(ProducerSlots.left(defs, s, "p1"), 0)
	assert_false(eco.can_buy_producer(s, "p1", 1))
	assert_eq(s.get_bought("p1"), 80, "kein Zwang")
	assert_gt(eco.producer_unit_rate(s, "p1"), 0.0)


func test_dismiss_refunds_half_of_the_last_prices() -> void:
	assert_true(eco.buy_producer(s, "p1", 5))
	var p: Defs.ProducerDef = defs.get_producer("p1")
	var capital: float = s.capital
	var expect: float = (
		0.5
		* (
			Economy.cost_of_next(p.base_cost, p.cost_growth, 3)
			+ Economy.cost_of_next(p.base_cost, p.cost_growth, 4)
		)
	)
	assert_almost_eq(ProducerSlots.dismiss_refund(defs, s, "p1", 2), expect, expect * 1e-9)
	var refund: float = ProducerSlots.dismiss(defs, s, "p1", 2)
	assert_almost_eq(refund, expect, expect * 1e-9)
	assert_almost_eq(s.capital, capital + expect, capital * 1e-12 + 1e-6)
	assert_eq(s.get_bought("p1"), 3)
	# Der nächste Kauf kostet wieder so viel wie das vierte Stück.
	assert_almost_eq(
		eco.producer_cost(s, "p1", 1), Economy.cost_of_next(p.base_cost, p.cost_growth, 3), 1e-9
	)


func test_dismiss_rejects_too_many_or_unknown() -> void:
	assert_true(eco.buy_producer(s, "p1", 3))
	assert_eq(ProducerSlots.dismiss(defs, s, "p1", 4), -1.0)
	assert_eq(ProducerSlots.dismiss(defs, s, "nope", 1), -1.0)
	assert_eq(ProducerSlots.dismiss(defs, s, "p1", 0), -1.0)
	assert_eq(s.get_bought("p1"), 3)


func test_milestone_falls_back_after_dismiss() -> void:
	assert_true(eco.buy_producer(s, "p1", 10))
	var with_ms: float = eco.producer_unit_rate(s, "p1")
	ProducerSlots.dismiss(defs, s, "p1", 1)
	assert_lt(eco.producer_unit_rate(s, "p1"), with_ms, "Meilenstein bei 10 fällt zurück")
	var step: float = eco.milestone_mult(10) / eco.milestone_mult(9)
	assert_gt(step, 1.0)
	assert_almost_eq(eco.producer_unit_rate(s, "p1") * step, with_ms, with_ms * 1e-9)


func test_dismiss_keeps_bought_upgrades_and_tier_unlock() -> void:
	assert_true(eco.buy_producer(s, "p1", 1))
	assert_true(eco.buy_producer(s, "p2", 1))
	s.upgrades["p1_m1"] = true
	ProducerSlots.dismiss(defs, s, "p1", 1)
	assert_true(s.has_upgrade("p1_m1"), "Upgrades bleiben")
	assert_true(eco.is_producer_unlocked(s, "p2"), "bereits gekaufte Stufe bleibt frei")


func test_command_is_deterministic_through_the_session() -> void:
	var a: GameSession = GameSession.new(defs, GameState.new_game(defs), 7)
	var b: GameSession = GameSession.new(defs, GameState.new_game(defs), 7)
	for sess: GameSession in [a, b]:
		sess.state.capital = 1.0e12
		assert_true(sess.eco.buy_producer(sess.state, "p1", 6))
		var r: CommandResult = sess.apply(GameCommand.producer_dismiss("p1", 2))
		assert_true(r.ok)
		assert_eq(sess.state.get_bought("p1"), 4)
		assert_false(sess.apply(GameCommand.producer_dismiss("p1", 9)).ok, "zu viele")
	assert_eq(a.state.to_dict(), b.state.to_dict(), "gleiche Befehle, gleicher Stand")


func test_bad_command_forms_are_rejected() -> void:
	var cmd: Dictionary = GameCommand.producer_dismiss("p1", 0)
	assert_ne(GameCommand.check(cmd), "")
	assert_eq(GameCommand.check(GameCommand.producer_dismiss("p1", 2)), "")


func test_skill_tree_status_and_card_show_slots() -> void:
	var sim: Simulation = Simulation.new(defs, 7)
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e30
	var shop: ShopModel = ShopModel.new(sim.eco, st)
	var tree: SkillTree = SkillTree.new(shop, sim)
	var fmt: NumberFormat = NumberFormat.new("de")
	assert_true(sim.eco.buy_producer(st, "p1", 12))
	var row: SkillTree.Status = tree.status("p1", fmt)
	assert_eq(row.slot_limit, 20)
	assert_gt(row.dismiss_refund, 0.0)
	assert_false(SkillNodeCard.is_full(tree.node("p1"), row))
	TranslationServer.set_locale("de")
	assert_eq(SkillNodeCard.level_text(tree.node("p1"), row, fmt), "12/20 Plätze")
	assert_true(sim.eco.buy_producer(st, "p1", 8))
	row = tree.status("p1", fmt)
	assert_true(SkillNodeCard.is_full(tree.node("p1"), row), "voll bei 20/20")
	assert_ne(row.state, SkillTree.State.AFFORDABLE, "voll ist nicht kaufbar")

extends GutTest
## SkillTree (M5.5 Teil 5, Konzept 7.2): jeder Eintrag aus balance.json genau einmal, Rang-
## Reihenfolge = Kaufreihenfolge, Zustandsübergänge, Weiche sperrt die Gegenoption, Käufe über
## das ShopModel, Empfehlung deterministisch. Echte Spieldaten (data/balance.json).

var defs: Defs = Defs.load_file()
var sim: Simulation
var state: GameState
var shop: ShopModel
var tree: SkillTree
var fmt: NumberFormat = NumberFormat.new("de")


func before_each() -> void:
	sim = Simulation.new(defs, 7)
	state = GameState.new_game(defs)
	shop = ShopModel.new(sim.eco, state)
	tree = SkillTree.new(shop, sim)


func _all_refs() -> Dictionary[String, int]:
	var seen: Dictionary[String, int] = {}
	for n: SkillTree.SkillNode in tree.nodes():
		for r: String in n.refs:
			seen[r] = (seen.get(r, 0) as int) + 1
	return seen


func test_every_balance_entry_exactly_once() -> void:
	var seen: Dictionary[String, int] = _all_refs()
	var expected: PackedStringArray = []
	for p: Defs.ProducerDef in defs.producers:
		expected.append(p.id)
	for u: Defs.UpgradeDef in defs.upgrades:
		expected.append(u.id)
	for t: Defs.ToolDef in defs.tools:
		expected.append(t.id)
	for r: Defs.RefinementDef in defs.refinements:
		expected.append(r.id)
	for c: Defs.ChoiceDef in defs.choices:
		for o: Defs.UpgradeDef in c.options:
			expected.append(o.id)
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		expected.append(v.id)
	for id: String in expected:
		assert_eq(seen.get(id, 0) as int, 1, "%s genau einmal im Baum" % id)
	assert_eq(seen.size(), expected.size(), "keine fremden Einträge")


func test_node_ids_unique_and_hq_first() -> void:
	var ids: Dictionary[String, bool] = {}
	for n: SkillTree.SkillNode in tree.nodes():
		assert_false(ids.has(n.id), "ID %s eindeutig" % n.id)
		ids[n.id] = true
	assert_eq(tree.nodes()[0].id, SkillTree.HQ_ID)
	assert_true(tree.has_node("p1"))
	assert_eq(tree.node("p3_rank").kind, SkillTree.KIND_RANK)


func test_paths_assignment() -> void:
	assert_eq(tree.node("p1").path, SkillTree.PATH_WORKFORCE)
	assert_eq(tree.node("c1_subcontractor").path, SkillTree.PATH_WORKFORCE)
	assert_eq(tree.node("c1_subcontractor").parent_id, "p2", "Weiche am Produzenten")
	assert_eq(tree.node("p5_rank").path, SkillTree.PATH_EFFICIENCY)
	assert_eq(tree.node("p5_charcoal").parent_id, "p5_rank", "Sonderknoten als Abzweig")
	assert_false(tree.node("p6_lobby1").main)
	assert_eq(tree.node("helicopter").path, SkillTree.PATH_FLEET)
	assert_eq(tree.node("p5_click").parent_id, "helicopter", "Fahrzeug-Werkzeug am Fahrzeug")
	assert_eq(tree.node("click_grip").parent_id, SkillTree.TOOLS_ID)
	assert_eq(tree.node("p1_click").path, SkillTree.PATH_FLEET)
	assert_eq(tree.node("lumber").path, SkillTree.PATH_REFINEMENT)
	assert_eq(tree.node_of_ref("p9_m4").id, "p9_rank", "Rang bündelt pN_m1…m4")
	assert_eq(tree.path_nodes(SkillTree.PATH_REFINEMENT).size(), defs.refinements.size())


func test_rank_order_is_purchase_order() -> void:
	for n: SkillTree.SkillNode in tree.nodes():
		if n.kind != SkillTree.KIND_RANK:
			continue
		for i: int in range(1, n.refs.size()):
			var a: Defs.UpgradeDef = defs.get_upgrade(n.refs[i - 1])
			var b: Defs.UpgradeDef = defs.get_upgrade(n.refs[i])
			assert_true(a.cost <= b.cost, "%s: Ränge nach Preis" % n.id)
	assert_eq(tree.node("p1_rank").refs, PackedStringArray(["p1_m1", "p1_m2", "p1_m3", "p1_m4"]))
	assert_true(SkillTree.is_rank_upgrade(defs.get_upgrade("p2_m3")))
	assert_false(SkillTree.is_rank_upgrade(defs.get_upgrade("p6_lobby1")))
	assert_true(SkillTree.is_click_upgrade(defs.get_upgrade("click_grip")))


func test_edges_acyclic_parents_closer_to_hq() -> void:
	var layout: SkillTreeLayout = SkillTreeLayout.compute(tree)
	for n: SkillTree.SkillNode in tree.nodes():
		if n.id == SkillTree.HQ_ID:
			continue
		var seen: Dictionary[String, bool] = {}
		var cur: String = n.id
		while cur != SkillTree.HQ_ID:
			assert_false(seen.has(cur), "kein Zyklus bei %s" % n.id)
			if seen.has(cur):
				break
			seen[cur] = true
			cur = tree.node(cur).parent_id
		var p: Vector2 = layout.positions[n.id]
		var q: Vector2 = layout.positions[n.parent_id]
		if n.main:
			assert_lt(q.x, p.x, "%s: Eltern näher an der Zentrale (entlang des Pfads)" % n.id)
		else:
			var lane: float = layout.lane_y[n.path]
			assert_gte(
				absf(p.y - lane),
				SkillTreeLayout.BRANCH_DIAG - 0.01,
				"%s: Abzweig neben der Spur" % n.id
			)


func test_new_game_states() -> void:
	assert_eq(tree.frontier_tier(), 1)
	state.capital = 0.0
	var s: SkillTree.Status = tree.status("p1", fmt)
	assert_eq(s.state, SkillTree.State.AVAILABLE, "ohne Kapital: verfügbar, nicht bezahlbar")
	assert_eq(tree.status("p2", fmt).state, SkillTree.State.TEASER, "nächste Stufe als Umriss")
	assert_eq(tree.status("p3", fmt).state, SkillTree.State.HIDDEN)
	assert_eq(tree.status(SkillTree.HQ_ID, fmt).state, SkillTree.State.OWNED)
	assert_eq(tree.status("firewood", fmt).state, SkillTree.State.OWNED, "Brennholz von Beginn")
	# M5.6b: Leiter je Stufe der Voraussetzung ein Knoten; der erste mit Zahnstocher bis Brotmesser.
	var tools: SkillTree.Status = tree.status(SkillTree.TOOLS_ID, fmt)
	assert_eq(tools.level, 1, "Zahnstocher von Anfang an")
	assert_eq(tools.max_level, tree.node(SkillTree.TOOLS_ID).refs.size())
	assert_eq(tools.next_id, "craft_scissors")
	assert_eq(tools.state, SkillTree.State.AVAILABLE, "0 $: noch nicht bezahlbar")
	assert_eq(tree.status("p1_rank", fmt).state, SkillTree.State.LOCKED, "erst 1 × P1")
	assert_null(tree.status("unbekannt", fmt))


func test_state_transitions_on_purchase() -> void:
	state.capital = 1.0e6
	assert_eq(tree.status("p1", fmt).state, SkillTree.State.AFFORDABLE)
	var p: SkillTree.Purchase = tree.buy("p1")
	assert_not_null(p)
	assert_eq(p.tag, "producer:p1")
	assert_eq(p.count, 1)
	assert_eq(state.get_bought("p1"), 1)
	assert_eq(tree.frontier_tier(), 2)
	assert_eq(tree.status("p2", fmt).state, SkillTree.State.AFFORDABLE)
	var rank: SkillTree.Status = tree.status("p1_rank", fmt)
	assert_eq(rank.state, SkillTree.State.AFFORDABLE)
	assert_eq(rank.next_id, "p1_m1")
	assert_eq(tree.buy("p1_rank").tag, "upgrade:p1_m1")
	rank = tree.status("p1_rank", fmt)
	assert_eq(rank.level, 1)
	assert_eq(rank.state, SkillTree.State.LOCKED, "m2 erst ab 10 × P1")
	assert_true(rank.is_visible() and rank.has_progress())
	assert_eq(rank.req_count, 10)
	assert_eq(tree.buy("tools").tag, "tool:craft_scissors")
	assert_eq(state.tool_level, 1)
	state.capital = 0.0
	assert_eq(tree.status("p1", fmt).state, SkillTree.State.OWNED, "Bestand, nicht bezahlbar")
	assert_null(tree.buy("p2"), "zu teuer")


## M5.6b: Die Werkzeug-Leiter verteilt sich nach ihren Voraussetzungen auf mehrere Rang-Knoten
## im Pfad „Fuhrpark & Werkzeug“; jeder Knoten kauft nur, wenn das nächste Werkzeug in ihm liegt,
## und nur bei erfüllter Voraussetzung.
func test_tool_ladder_nodes_follow_requirements() -> void:
	var tool_nodes: Array[SkillTree.SkillNode] = []
	for n: SkillTree.SkillNode in tree.nodes():
		if n.kind == SkillTree.KIND_TOOL:
			tool_nodes.append(n)
	assert_gt(tool_nodes.size(), 2, "mehrere Stufen-Knoten")
	var all: PackedStringArray = []
	var tier: int = -1
	for n: SkillTree.SkillNode in tool_nodes:
		assert_eq(n.path, SkillTree.PATH_FLEET)
		assert_true(n.main, "auf der Hauptlinie")
		assert_gt(n.tier, tier, "Knoten nach Stufe")
		tier = n.tier
		all.append_array(n.refs)
	var ids: PackedStringArray = []
	for t: Defs.ToolDef in defs.tools:
		ids.append(t.id)
	assert_eq(all, ids, "alle Werkzeuge in Leiter-Reihenfolge")
	var saw_node: SkillTree.SkillNode = tool_nodes[tool_nodes.size() - 1]
	assert_eq(saw_node.refs[saw_node.refs.size() - 1], "chainsaw")
	state.capital = 1.0e9
	var second: SkillTree.SkillNode = tool_nodes[1]
	assert_null(tree.buy(second.id), "das nächste Werkzeug liegt im ersten Knoten")
	var first: SkillTree.SkillNode = tool_nodes[0]
	for i: int in first.refs.size() - 1:
		assert_not_null(tree.buy(first.id), "Stufe %d" % (i + 2))
	assert_eq(tree.status(first.id, fmt).state, SkillTree.State.OWNED, "erster Knoten voll")
	assert_null(tree.buy(first.id))
	var st2: SkillTree.Status = tree.status(second.id, fmt)
	assert_eq(st2.state, SkillTree.State.LOCKED, "Voraussetzung fehlt")
	assert_eq(st2.next_id, second.refs[0])
	assert_ne(st2.req_key, "", "Voraussetzung angezeigt")
	assert_null(tree.buy(second.id))
	var req: Defs.ToolDef = defs.tools[tree.tool_index(second.refs[0])]
	state.bought[req.req_producer] = req.req_count
	assert_eq(tree.status(second.id, fmt).state, SkillTree.State.AFFORDABLE)
	var before: int = tree.invested(SkillTree.PATH_FLEET)
	assert_eq(tree.buy(second.id).tag, "tool:" + second.refs[0])
	assert_eq(tree.invested(SkillTree.PATH_FLEET), before + 1, "zählt im Pfad")
	assert_gt(tree.income_gain(second.id), 0.0, "nächste Stufe bringt mehr je Schlag")
	assert_eq(tree.tool_index("unbekannt"), -1)


func test_choice_locks_other_option() -> void:
	state.capital = 1.0e12
	state.bought["p1"] = 1
	state.bought["p2"] = 25
	var a: SkillTree.Status = tree.status("c1_subcontractor", fmt)
	assert_true(a.state == SkillTree.State.AFFORDABLE, "Weiche offen")
	var p: SkillTree.Purchase = tree.buy("c1_certified")
	assert_not_null(p)
	assert_eq(p.tag, "choice:c1=c1_certified")
	assert_eq(tree.status("c1_certified", fmt).state, SkillTree.State.OWNED)
	assert_eq(tree.status("c1_subcontractor", fmt).state, SkillTree.State.CUT)
	assert_null(tree.buy("c1_subcontractor"), "Gegenoption gesperrt")


func test_vehicle_and_refinement_buy() -> void:
	state.capital = 1.0e6
	state.bought["p1"] = 1
	state.bought["p2"] = 1
	assert_eq(tree.status("pickup", fmt).state, SkillTree.State.AFFORDABLE)
	assert_eq(tree.buy("pickup").tag, "vehicle:pickup")
	assert_true(Fleet.owns(state, "pickup"))
	assert_eq(tree.status("pickup", fmt).state, SkillTree.State.OWNED)
	assert_eq(tree.status("tropical", fmt).state, SkillTree.State.LOCKED, "erst nach Schnittholz")
	assert_eq(tree.buy("lumber").tag, "refinement:lumber")
	assert_eq(state.refinement_level, 1)
	assert_eq(tree.invested(SkillTree.PATH_REFINEMENT), 1)
	assert_eq(tree.invested(SkillTree.PATH_FLEET), 1)
	assert_eq(tree.invested(SkillTree.PATH_WORKFORCE), 2)


func test_affordable_count_and_closed_shop() -> void:
	state.capital = 1.0e6
	assert_gt(tree.affordable_count(fmt), 0)
	state.felled = defs.target_trees
	assert_eq(tree.affordable_count(fmt), 0, "leerer Wald: nichts mehr kaufbar")
	assert_null(tree.buy("p1"))
	assert_eq(tree.recommended(fmt), "")


func test_recommended_deterministic_and_prefers_cheap_vehicle() -> void:
	state.capital = 15.0
	var first: String = tree.recommended(fmt)
	assert_ne(first, "")
	assert_eq(tree.recommended(fmt), first, "deterministisch")
	assert_eq(state.capital, 15.0, "Empfehlung ändert den Zustand nicht")
	assert_eq(state.get_bought("p1"), 0)
	state.capital = 1.0e5
	state.bought["p1"] = 3
	state.bought["p2"] = 1
	assert_eq(tree.recommended(fmt), "pickup", "Fahrzeug unter 20 % des Kapitals geht vor")


func test_recommended_ignores_buy_mode() -> void:
	# Review-Fund: der Preis im Modus x10/xMax gilt für mehrere Einheiten, der Zuwachs für eine.
	var saw_producer: bool = false
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		state.fleet_owned.append(v.id)
	for setup: Array in [[2, 0, 60.0], [12, 3, 900.0], [30, 10, 2.0e4], [45, 22, 4.0e5]]:
		state.bought["p1"] = setup[0] as int
		state.bought["p2"] = setup[1] as int
		state.capital = setup[2] as float
		# Günstige Upgrades und Werkzeuge schon gekauft: Produzenten konkurrieren mit teuren.
		state.tool_level = defs.tools.size()
		state.refinement_level = defs.refinements.size()
		for u: Defs.UpgradeDef in defs.upgrades:
			if u.cost <= state.capital * 0.5:
				state.upgrades[u.id] = true
		var per_mode: PackedStringArray = []
		for mode: int in ShopModel.BUY_MODES:
			shop.set_buy_mode(mode)
			per_mode.append(tree.recommended(fmt))
		shop.set_buy_mode(1)
		assert_eq(per_mode[1], per_mode[0], "x10 wie x1 bei %s" % [setup])
		assert_eq(per_mode[2], per_mode[0], "xMax wie x1 bei %s" % [setup])
		var n: SkillTree.SkillNode = tree.node(per_mode[0])
		if n != null and n.kind == SkillTree.KIND_PRODUCER:
			saw_producer = true
	assert_true(saw_producer, "mindestens ein Fall empfiehlt einen Produzenten")


func test_statuses_cover_all_nodes() -> void:
	var st: Dictionary[String, SkillTree.Status] = tree.statuses(fmt)
	assert_eq(st.size(), tree.nodes().size())


func test_bot_buys_whole_game_through_the_tree() -> void:
	# Gieriger Bot über die echte Spiellogik, alle Käufe über SkillTree.buy (Abnahme Teil 5;
	# der Smoke-Test spielt so das ganze Spiel bis zum Ende).
	var session: GameSession = GameSession.new(defs, GameState.new_game(defs), 3)
	var bot: PlaythroughBot = PlaythroughBot.new(session)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	bot.step_s = 5.0
	bot.max_time_s = 2.0 * 3600.0
	var ok: bool = bot.play_until_bought("p5")
	assert_true(ok, "P5 über den Baum erreicht (%.0f s)" % session.state.play_time_s)
	assert_gt(bot.tree_purchases, 50, "Käufe über den Baum")
	assert_gt(bot.vehicle_times.size(), 0, "Fahrzeuge über den Baum gekauft")
	assert_eq(bot.purchases, bot.tree_purchases, "jeder Kauf ging über den Baum")

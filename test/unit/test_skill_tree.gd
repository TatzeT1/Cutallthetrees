extends GutTest
## SkillTree (M5.5 Teil 5, Konzept 7.2): jeder Eintrag aus balance.json genau einmal, Rang-
## Reihenfolge = Kaufreihenfolge, Zustandsübergänge, Käufe über das ShopModel, Empfehlung
## deterministisch. M5.8: sechs Pfade, keine Weichen, Vorgänger-Gates (G12). Echte Spieldaten.

## Knoten des Pfads Fabrik nach `docs/HOLZWIRTSCHAFT.md` 8.2 (Diesel I–III = ein Rang-Knoten).
const FACTORY_NODES: int = 34
## Vorgänger je Knoten (8.2); "" = Konzernzentrale.
const FACTORY_PARENTS: Dictionary[String, String] = {
	"lumber": "",
	"trucks": "lumber",
	"foundations": "lumber",
	"belt_mk2": "lumber",
	"tropical": "lumber",
	"splitter_overflow": "belt_mk2",
	"diesel": "tropical",
	"blueprints": "tropical",
	"board": "tropical",
	"shift_150": "tropical",
	"storage_l": "trucks",
	"palmoil": "tropical",
	"charcoal": "palmoil",
	"chipper": "palmoil",
	"power_node": "charcoal",
	"sorter": "splitter_overflow",
	"belt_mk3": "belt_mk2",
	"co2": "palmoil",
	"briquettes": "charcoal",
	"harbor": "co2",
	"floors": "foundations",
	"shift_200": "shift_150",
	"biomass": "co2",
	"pyrolysis": "briquettes",
	"fake_solar": "biomass",
	"rail": "harbor",
	"minerals": "biomass",
	"pyrogas": "pyrolysis",
	"belt_mk4": "belt_mk3",
	"shift_250": "shift_200",
	"offsets": "minerals",
	"megablock": "pyrogas",
	"futures": "offsets",
	"oxygen": "futures",
}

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
	for i: int in range(1, defs.refinements.size()):
		# Brennholz (Stufe 0) ist die Startstufe und hat keinen Knoten.
		expected.append(defs.refinements[i].id)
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
	assert_eq(tree.node("c1_subcontractor").parent_id, "p2", "Abzweig am Produzenten")
	assert_eq(tree.node("c1_certified").parent_id, "p2", "beide Abzweige am selben Knoten")
	assert_eq(tree.node("p5_rank").path, SkillTree.PATH_EFFICIENCY)
	assert_eq(tree.node("p9_charcoal").parent_id, "p9_rank", "Sonderknoten als Abzweig")
	assert_false(tree.node("p6_lobby1").main)
	assert_eq(tree.node("lumber").path, SkillTree.PATH_FACTORY, "Produktlinien im Pfad Fabrik")
	assert_eq(tree.node("skill_chop").kind, SkillTree.KIND_RANK)
	assert_eq(tree.node("skill_chop").path, SkillTree.PATH_CHARACTER)
	assert_eq(tree.node("log_pickup").path, SkillTree.PATH_LOGISTICS)
	assert_eq(tree.node("hire_gardener").path, SkillTree.PATH_FORESTRY)
	assert_eq(tree.node_of_ref("p9_m4").id, "p9_rank", "Rang bündelt pN_m1…m4")
	assert_eq(tree.node_of_ref("skill_chop_3").id, "skill_chop", "Fertigkeit bündelt ihre Ränge")
	assert_eq(tree.path_nodes(SkillTree.PATH_FACTORY).size(), FACTORY_NODES, "34 Knoten (8.2)")
	for path: String in SkillTree.PATHS:
		assert_gt(tree.path_nodes(path).size(), 0, "Pfad %s hat Knoten" % path)
	assert_eq(SkillTree.PATHS.size(), 6, "sechs Pfade (FORTSCHRITT 4.1)")


## G12 (`docs/FORTSCHRITT.md` 2, 12.3): keine Weichen, keine pfadübergreifende Voraussetzung,
## kein `req_rank`, jeder Knoten über seine Vorgängerkette erreichbar.
func test_graph_g12_predecessors_stay_in_their_path() -> void:
	var raw: String = FileAccess.get_file_as_string(Defs.DEFAULT_PATH)
	assert_false(raw.contains("req_rank"), "kein req_rank in balance.json")
	assert_false(raw.contains('"choices"'), "keine Weichen in balance.json")
	for u: Defs.UpgradeDef in defs.upgrades:
		assert_true(u.path in SkillTree.PATHS, "%s: bekannter Pfad" % u.id)
		if u.req_producer != "":
			assert_true(
				u.path in SkillTree.PRODUCER_PATHS, "%s: Produzent nur in Belegschaft" % u.id
			)
		var seen: Dictionary[String, bool] = {}
		var cur: Defs.UpgradeDef = u
		while cur.req != "":
			assert_false(seen.has(cur.id), "%s: Vorgängerkette ohne Zyklus" % u.id)
			if seen.has(cur.id):
				break
			seen[cur.id] = true
			if u.path == SkillTree.PATH_FACTORY and _is_line(cur.req):
				break
			var prev: Defs.UpgradeDef = defs.get_upgrade(cur.req)
			assert_not_null(prev, "%s: Vorgänger %s existiert" % [u.id, cur.req])
			if prev == null:
				break
			assert_eq(prev.path, u.path, "%s: Vorgänger %s im selben Pfad" % [u.id, prev.id])
			cur = prev
	for t: Defs.ToolDef in defs.tools:
		assert_false("req_producer" in t, "Werkzeuge ohne Produzenten-Gate")
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		assert_false("req_producer" in v, "Fahrzeuge ohne Produzenten-Gate")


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
	assert_false(tree.has_node("firewood"), "Brennholz ist die Startstufe ohne Knoten")
	# M5.8: Charakter-Fertigkeiten ohne Vorgänger sind sofort sichtbar (nur Preis).
	var chop: SkillTree.Status = tree.status("skill_chop", fmt)
	assert_eq(chop.state, SkillTree.State.AVAILABLE, "kein Gate, nur der Preis")
	assert_eq(chop.max_level, 5)
	var gate: SkillTree.Status = tree.status("hire_gardener", fmt)
	assert_false(gate.placeholder, "hire_gardener ist kein Platzhalter mehr")
	assert_eq(gate.state, SkillTree.State.AVAILABLE, "Forst-Einstieg ohne Vorgänger, nur der Preis")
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
	assert_eq(tree.buy("skill_chop").tag, "upgrade:skill_chop_1")
	assert_eq(tree.status("skill_chop", fmt).next_id, "skill_chop_2", "Rang 2 nach Rang 1")
	assert_eq(tree.buy("hire_gardener").tag, "upgrade:hire_gardener", "Forst-Einstieg kaufbar")
	state.capital = 0.0
	assert_eq(tree.status("p1", fmt).state, SkillTree.State.OWNED, "Bestand, nicht bezahlbar")
	assert_null(tree.buy("p2"), "zu teuer")


func test_former_choices_both_buyable() -> void:
	state.capital = 1.0e12
	state.bought["p1"] = 1
	state.bought["p2"] = 5
	assert_eq(tree.status("c1_subcontractor", fmt).state, SkillTree.State.AFFORDABLE)
	var p: SkillTree.Purchase = tree.buy("c1_certified")
	assert_not_null(p)
	assert_eq(p.tag, "upgrade:c1_certified")
	assert_eq(tree.status("c1_certified", fmt).state, SkillTree.State.OWNED)
	assert_eq(tree.status("c1_subcontractor", fmt).state, SkillTree.State.AFFORDABLE, "bleibt")
	assert_not_null(tree.buy("c1_subcontractor"), "beide kaufbar (keine Weiche)")


func test_refinement_buy_and_invested() -> void:
	state.capital = 1.0e6
	state.bought["p1"] = 1
	state.bought["p2"] = 1
	# Nur der nächste Knoten der Kette ist sichtbar (FORTSCHRITT 2), Tropenholz erst nach Schnittholz.
	assert_eq(tree.status("lumber", fmt).state, SkillTree.State.AFFORDABLE)
	assert_eq(tree.status("tropical", fmt).state, SkillTree.State.HIDDEN, "erst nach Schnittholz")
	assert_eq(tree.buy("lumber").tag, "refinement:lumber")
	assert_eq(state.refinement_level, 1)
	assert_eq(tree.invested(SkillTree.PATH_FACTORY), 1)
	assert_eq(tree.invested(SkillTree.PATH_WORKFORCE), 2)
	assert_not_null(tree.buy("skill_run"))
	assert_eq(tree.invested(SkillTree.PATH_CHARACTER), 1)


func test_affordable_count_and_closed_shop() -> void:
	state.capital = 1.0e6
	assert_gt(tree.affordable_count(fmt), 0)
	state.felled = defs.target_trees
	assert_eq(tree.affordable_count(fmt), 0, "leerer Wald: nichts mehr kaufbar")
	assert_null(tree.buy("p1"))
	assert_eq(tree.recommended(fmt), "")


func test_recommended_deterministic() -> void:
	state.capital = 15.0
	var first: String = tree.recommended(fmt)
	assert_ne(first, "")
	assert_eq(tree.recommended(fmt), first, "deterministisch")
	assert_eq(state.capital, 15.0, "Empfehlung ändert den Zustand nicht")
	assert_eq(state.get_bought("p1"), 0)


func test_recommended_ignores_buy_mode() -> void:
	# Review-Fund: der Preis im Modus x10/xMax gilt für mehrere Einheiten, der Zuwachs für eine.
	var saw_producer: bool = false
	for setup: Array in [[2, 0, 4800.0], [12, 3, 7.2e4], [30, 10, 1.6e6], [45, 22, 3.2e7]]:
		state.bought["p1"] = setup[0] as int
		state.bought["p2"] = setup[1] as int
		state.capital = setup[2] as float
		# Günstige Upgrades und Werkzeuge schon gekauft: Produzenten konkurrieren mit teuren.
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


func test_bot_buys_through_the_tree_and_the_merchant() -> void:
	# Gieriger Bot über die echte Spiellogik: Skilltree-Käufe über SkillTree.buy, Werkzeuge,
	# Ausrüstung und Fahrzeuge beim Händler (M5.8).
	var session: GameSession = GameSession.new(defs, GameState.new_game(defs), 3)
	var bot: PlaythroughBot = PlaythroughBot.new(session)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	bot.step_s = 5.0
	bot.max_time_s = 3.0 * 3600.0
	var ok: bool = bot.play_until_bought("p2")
	assert_true(ok, "P2 über den Baum erreicht (%.0f s)" % session.state.play_time_s)
	# M5.8: P1 kostet einige hundert $, bis P2 sind es nur wenige Baum-Käufe.
	assert_gt(bot.tree_purchases, 2, "Käufe über den Baum")
	assert_gt(bot.purchases, bot.tree_purchases, "auch beim Händler gekauft")
	assert_gt(session.state.tool_level, 3, "Werkzeuge beim Händler")


# --- Anheuern (M5.8 B2, FORTSCHRITT 6.2/7.4) ---


func _hire(id: String) -> SkillHire.Kind:
	for path: String in [SkillTree.PATH_LOGISTICS, SkillTree.PATH_FORESTRY]:
		for k: SkillHire.Kind in SkillHire.kinds(defs, path):
			if k.id == id:
				return k
	return null


func test_hire_nodes_exist_in_their_paths() -> void:
	var c: SkillTree.SkillNode = tree.node(SkillHire.node_id("carrier"))
	assert_eq(c.kind, SkillTree.KIND_HIRE)
	assert_eq(c.path, SkillTree.PATH_LOGISTICS)
	assert_true(c.refs.is_empty(), "keine balance.json-Upgrade-ID")
	assert_eq(tree.node(SkillHire.node_id("gardener")).path, SkillTree.PATH_FORESTRY)
	assert_eq(SkillHire.kinds(defs, SkillTree.PATH_FACTORY).size(), 0)
	assert_ne(SkillHire.name_key("carrier"), SkillHire.desc_key("carrier"))


func test_hire_gate_first_kind_needs_hire_node_next_needs_predecessor() -> void:
	var carrier: SkillHire.Kind = _hire("carrier")
	var forwarder: SkillHire.Kind = _hire("forwarder")
	state.capital = 1.0e15
	assert_false(SkillHire.unlocked(defs, state, carrier), "ohne Knoten log_pickup gesperrt")
	assert_eq(tree.status(SkillHire.node_id("carrier"), fmt).state, SkillTree.State.TEASER)
	assert_null(tree.buy(SkillHire.node_id("carrier"), 1))
	state.bought["p1"] = 1
	assert_false(SkillHire.unlocked(defs, state, carrier), "P1 allein genuegt nicht")
	assert_not_null(tree.buy("log_pickup"), "Knoten Traeger anheuern kaufen")
	assert_true(SkillHire.unlocked(defs, state, carrier))
	assert_false(SkillHire.unlocked(defs, state, forwarder), "Rueckezug braucht Traeger")
	assert_not_null(tree.buy(SkillHire.node_id("carrier"), 1))
	assert_eq(SkillHire.count(state, carrier), 1)
	assert_eq(state.progress.piles.crews["carrier"] as int, 1, "Zaehler in piles.crews")
	assert_true(SkillHire.unlocked(defs, state, forwarder))
	var gardener: SkillHire.Kind = _hire("gardener")
	assert_false(SkillHire.unlocked(defs, state, gardener), "Gaertner brauchen hire_gardener")
	assert_null(tree.buy(SkillHire.node_id("gardener"), 1))
	assert_not_null(tree.buy("hire_gardener"), "Knoten hire_gardener kaufen")
	assert_true(SkillHire.unlocked(defs, state, gardener))
	assert_not_null(tree.buy(SkillHire.node_id("gardener"), 1))
	assert_eq(state.progress.plantation.staff["gardener"] as int, 1, "Zaehler in plantation.staff")


func test_hire_cost_is_geometric_like_producers() -> void:
	var k: SkillHire.Kind = _hire("carrier")
	state.upgrades["log_pickup"] = true
	state.capital = 1.0e9
	var expect: float = Economy.cost_of_n(k.cost, k.growth, 0, 3) + k.cost * pow(k.growth, 3)
	var before: float = state.capital
	assert_eq(SkillHire.price(state, k, 1), k.cost)
	assert_true(SkillHire.buy(defs, state, k, 3))
	assert_true(SkillHire.buy(defs, state, k, 1))
	assert_almost_eq(before - state.capital, expect, 1e-6)
	assert_eq(SkillHire.count(state, k), 4)


func test_hire_modes_and_max() -> void:
	var k: SkillHire.Kind = _hire("carrier")
	state.upgrades["log_pickup"] = true
	state.capital = 1.0e12
	assert_eq(SkillHire.amount(state, k, 10), 10)
	assert_eq(SkillHire.amount(state, k, Economy.BUY_MAX), k.max_count, "x Max begrenzt durch max")
	assert_eq(tree.buy(SkillHire.node_id("carrier"), Economy.BUY_MAX).count, k.max_count)
	assert_eq(SkillHire.count(state, k), k.max_count)
	assert_eq(SkillHire.amount(state, k, 1), 0)
	assert_false(SkillHire.buy(defs, state, k, 1), "ueber max nicht kaufbar")
	var s: SkillTree.Status = tree.status(SkillHire.node_id("carrier"), fmt)
	assert_eq(s.state, SkillTree.State.OWNED)
	assert_eq(s.level, k.max_count)
	assert_eq(tree.invested(SkillTree.PATH_LOGISTICS) >= k.max_count, true)
	state.capital = 0.0
	state.upgrades["log_pickup"] = true
	var g: SkillHire.Kind = _hire("gardener")
	state.upgrades["hire_gardener"] = true
	assert_false(SkillHire.buy(defs, state, g, 1), "ohne Kapital nicht kaufbar")
	assert_eq(SkillHire.amount(state, g, Economy.BUY_MAX), 1, "x Max zeigt mindestens 1")


func test_hire_status_affordable_and_command() -> void:
	var id: String = SkillHire.node_id("carrier")
	state.upgrades["log_pickup"] = true
	state.capital = 0.0
	assert_eq(tree.status(id, fmt).state, SkillTree.State.AVAILABLE)
	state.capital = 15.0
	assert_eq(tree.status(id, fmt).state, SkillTree.State.AFFORDABLE)
	assert_eq(tree.recommended(fmt) != id, true, "Anheuern wird nie empfohlen")
	var gs: GameSession = GameSession.new(defs, state, 5)
	assert_true(gs.apply(GameCommand.buy_node(id, 1)).ok, "Kauf ueber den Befehl buy_node")
	assert_eq(gs.state.progress.piles.crews["carrier"] as int, 1)


func _is_line(id: String) -> bool:
	for i: int in range(1, defs.refinements.size()):
		if defs.refinements[i].id == id:
			return true
	return false


func test_factory_path_has_34_nodes_with_8_2_predecessors() -> void:
	var nodes: Array[SkillTree.SkillNode] = tree.path_nodes(SkillTree.PATH_FACTORY)
	assert_eq(nodes.size(), FACTORY_NODES)
	assert_eq(FACTORY_PARENTS.size(), FACTORY_NODES)
	for n: SkillTree.SkillNode in nodes:
		assert_true(FACTORY_PARENTS.has(n.id), "%s steht in 8.2" % n.id)
		var parent: String = FACTORY_PARENTS.get(n.id, "x")
		assert_eq(
			n.parent_id, parent if parent != "" else SkillTree.HQ_ID, "Vorgänger von %s" % n.id
		)
	assert_eq(tree.node("diesel").kind, SkillTree.KIND_RANK)
	assert_eq(tree.node("diesel").refs, PackedStringArray(["diesel_1", "diesel_2", "diesel_3"]))
	for line: String in [
		"lumber",
		"tropical",
		"palmoil",
		"co2",
		"biomass",
		"minerals",
		"offsets",
		"futures",
		"oxygen"
	]:
		assert_true(tree.node(line).main, "%s liegt auf der Hauptkette" % line)
		assert_eq(tree.node(line).kind, SkillTree.KIND_REFINEMENT)
	assert_false(tree.node("trucks").main)
	assert_false(tree.node("storage_l").main, "Abzweig von einem Abzweig")


func test_factory_gate_is_predecessor_plus_money() -> void:
	state.capital = 1.0e12
	# Ohne Bauholz-Linie ist nichts davon kaufbar.
	assert_eq(tree.status("trucks", fmt).state, SkillTree.State.HIDDEN, "Vorgänger fehlt")
	assert_null(tree.buy("trucks"))
	assert_eq(tree.status("lumber", fmt).state, SkillTree.State.AFFORDABLE)
	assert_not_null(tree.buy("lumber"))
	assert_eq(tree.status("trucks", fmt).state, SkillTree.State.AFFORDABLE)
	assert_eq(tree.status("storage_l", fmt).state, SkillTree.State.HIDDEN, "erst Lieferwagen")
	state.capital = 10.0
	assert_eq(tree.status("belt_mk2", fmt).state, SkillTree.State.AVAILABLE, "zu wenig Geld")
	assert_null(tree.buy("belt_mk2"))
	state.capital = 1.0e12
	assert_eq(tree.buy("trucks").tag, "upgrade:trucks")
	assert_not_null(tree.buy("storage_l"))
	assert_eq(tree.status("storage_l", fmt).state, SkillTree.State.OWNED)
	# Diesel-Rang-Knoten hängt an der Tropenholz-Linie und kauft I, II, III der Reihe nach.
	assert_eq(tree.status("diesel", fmt).state, SkillTree.State.HIDDEN)
	assert_not_null(tree.buy("tropical"))
	assert_eq(tree.buy("diesel").tag, "upgrade:diesel_1")
	assert_eq(tree.buy("diesel").tag, "upgrade:diesel_2")
	assert_eq(tree.buy("diesel").tag, "upgrade:diesel_3")
	assert_null(tree.buy("diesel"))
	# Eine Linie nach der anderen: Palmöl braucht Tropenholz (8.2), nicht den Konzern.
	assert_not_null(tree.buy("palmoil"))
	assert_eq(tree.status("charcoal", fmt).state, SkillTree.State.AFFORDABLE)


func test_factory_unlocks_follow_purchases() -> void:
	assert_eq(FactoryUnlocks.of(defs, state), PackedStringArray())
	state.capital = 1.0e12
	tree.buy("lumber")
	tree.buy("belt_mk2")
	tree.buy("diesel")
	assert_eq(FactoryUnlocks.of(defs, state), PackedStringArray(["lumber", "belt_mk2"]))
	tree.buy("tropical")
	tree.buy("diesel")
	tree.buy("diesel")
	tree.buy("shift_150")
	var open: PackedStringArray = FactoryUnlocks.of(defs, state)
	for id: String in ["lumber", "tropical", "belt_mk2", "diesel_1", "diesel_2", "shift_150"]:
		assert_true(open.has(id), id)
	for id: String in open:
		assert_true(defs.factory3.unlocks.has(id), "%s steht in factory3.unlocks" % id)
	var check: Callable = FactoryUnlocks.check(defs, state)
	var ok_belt: bool = check.call("belt", 2)
	var no_belt: bool = check.call("belt", 3)
	var saw: bool = check.call("sawmill", 1)
	var board: bool = check.call("board_press", 1)
	var nope: bool = check.call("nope", 1)
	assert_true(ok_belt)
	assert_false(no_belt, "Förderband III fehlt")
	assert_true(saw)
	assert_false(board, "Spanplatte fehlt")
	assert_false(nope)


func test_every_factory_upgrade_unlocks_something_known() -> void:
	var seen: Dictionary[String, bool] = {}
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != SkillTree.PATH_FACTORY:
			continue
		assert_eq(u.effects.size(), 1, u.id)
		assert_eq(u.effects[0].type, DefsProgress.FX_FACTORY_UNLOCK)
		assert_true(defs.factory3.unlocks.has(u.effects[0].target), u.id)
		assert_false(seen.has(u.effects[0].target), "Ziel %s doppelt" % u.effects[0].target)
		seen[u.effects[0].target] = true
		assert_gt(u.cost, 0.0)
	assert_eq(seen.size(), 27)


func test_legacy_grant_sets_nodes_of_the_stage_with_their_predecessors() -> void:
	state.refinement_level = 3
	var n: int = FactoryUnlocks.grant_legacy(defs, state)
	assert_gt(n, 8)
	for id: String in ["trucks", "foundations", "belt_mk2", "belt_mk3", "storage_l", "chipper"]:
		assert_true(state.has_upgrade(id), id)
		assert_eq(tree.status(id, fmt).state, SkillTree.State.OWNED, id)
	assert_false(state.has_upgrade("belt_mk4"), "Stufe 5")
	assert_false(state.has_upgrade("floors"), "nie freigegeben")
	assert_eq(FactoryUnlocks.grant_legacy(defs, state), 0, "zweimal ändert nichts")
	var open: PackedStringArray = FactoryUnlocks.of(defs, state)
	assert_true(open.has("belt_mk3"))
	assert_false(open.has("belt_mk4"))

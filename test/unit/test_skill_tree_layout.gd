extends GutTest
## SkillTreeLayout (M5.5 Teil 5, Konzept 7.2): Pfad-Auto-Layout ohne Koordinaten-JSON, keine
## Überlappung, Spuren je Pfad, gleiche Stufe = gleiche Spalte, Hochformat getauscht.

var defs: Defs = Defs.load_file()
var tree: SkillTree


func before_each() -> void:
	var sim: Simulation = Simulation.new(defs, 1)
	tree = SkillTree.new(ShopModel.new(sim.eco, GameState.new_game(defs)), sim)


func test_every_node_has_a_place_without_overlap() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	assert_eq(l.positions.size(), tree.nodes().size())
	assert_gt(l.min_gap(), SkillTreeLayout.MIN_GAP, "Mindestabstand der Knotenränder")
	assert_eq(l.positions[SkillTree.HQ_ID], Vector2.ZERO, "Konzernzentrale am Ursprung")
	assert_true(l.bounds.has_point(l.positions["p10"]))


func test_lanes_and_columns() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	assert_lt(l.lane_y[SkillTree.PATH_WORKFORCE], l.lane_y[SkillTree.PATH_FACTORY])
	assert_lt(l.lane_y[SkillTree.PATH_FACTORY], l.lane_y[SkillTree.PATH_CHARACTER])
	for n: SkillTree.SkillNode in tree.nodes():
		if n.main and n.kind != SkillTree.KIND_HQ:
			var dy: float = absf(l.positions[n.id].y - l.lane_y[n.path])
			assert_lte(dy, SkillTreeLayout.WOBBLE + 0.01, "%s liegt auf seiner Spur" % n.id)
	# Gleiche Stufe in allen Spuren in derselben Spalte: P3 über dem Rang-Knoten von P3.
	assert_almost_eq(l.positions["p3"].x, l.positions["p3_rank"].x, 0.01)
	assert_almost_eq(l.positions["p3"].x, l.positions["tropical"].x, 0.01)
	assert_lt(l.positions["p2"].x, l.positions["p3"].x, "Stufen von links nach rechts")
	assert_almost_eq(l.tier_center(3).x, l.positions["p3"].x, SkillTreeLayout.COLUMN_STEP)
	for path: String in SkillTree.PATHS:
		assert_true(l.sign_positions.has(path), "Schild für Pfad %s" % path)


func test_branches_hang_off_their_node() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	var a: Vector2 = l.positions["c1_subcontractor"]
	var b: Vector2 = l.positions["c1_certified"]
	var anchor: Vector2 = l.positions["p2"]
	assert_lt(a.y, anchor.y, "obere Spur: Weiche nach oben")
	assert_almost_eq(a.y, b.y, 0.01, "beide Optionen nebeneinander")
	assert_almost_eq((a.x + b.x) * 0.5, anchor.x, 0.01)


func test_hit_and_portrait() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	assert_eq(l.hit(l.positions["p4"] + Vector2(5, 5)), "p4")
	assert_eq(l.hit(Vector2(-5000, -5000)), "")
	assert_eq(l.hit(l.positions["p4"], {"p4": false}), "", "unsichtbare Knoten zählen nicht")
	var p: SkillTreeLayout = SkillTreeLayout.compute(tree, 0.6)
	assert_true(p.portrait)
	assert_almost_eq(p.positions["p3"].y, l.positions["p3"].x, 0.01, "Hochformat: getauscht")
	assert_gt(p.min_gap(), SkillTreeLayout.MIN_GAP)


## Paket Q (M5): Start-Ansicht ohne Knoten, die halb unter der festen Schilderleiste stecken.
func test_edge_clear_shift_avoids_half_cut_nodes() -> void:
	# Knoten 0 steckt halb unter der Leiste (Kante 60), Knoten 1 ist frei.
	var lefts: PackedFloat32Array = [20.0, 200.0]
	var rights: PackedFloat32Array = [80.0, 260.0]
	var s: float = SkillTreeLayout.edge_clear_shift(lefts, rights, 60.0, 8.0, 120.0)
	assert_almost_eq(s, -20.0, 0.01, "ganz unter die Leiste ist der kürzere Weg")
	assert_eq(SkillTreeLayout._cut_count(lefts, rights, 60.0, 8.0, s), 0)
	# Fast ganz sichtbar: lieber ein Stück nach rechts.
	lefts = [56.0, 200.0]
	rights = [116.0, 260.0]
	s = SkillTreeLayout.edge_clear_shift(lefts, rights, 60.0, 8.0, 120.0)
	assert_almost_eq(s, 12.0, 0.01)
	# Nichts angeschnitten: keine Verschiebung.
	lefts = [80.0, 200.0]
	rights = [140.0, 260.0]
	assert_eq(SkillTreeLayout.edge_clear_shift(lefts, rights, 60.0, 8.0, 120.0), 0.0)


func test_edge_clear_shift_on_a_real_tree_column_grid() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	var lefts: PackedFloat32Array = []
	var rights: PackedFloat32Array = []
	var zoom: float = 0.7
	# Ansicht wie beim Öffnen: Spalten zufällig zur Kante verschoben.
	for offset: float in [0.0, 23.0, 61.0, 97.0, 140.0]:
		lefts.clear()
		rights.clear()
		for id: String in l.positions:
			var x: float = (l.positions[id].x - 250.0) * zoom + offset
			var half: float = maxf(l.radii[id], 46.0) * zoom
			lefts.append(x - half)
			rights.append(x + half)
		var s: float = SkillTreeLayout.edge_clear_shift(lefts, rights, 62.0, 6.0, 140.0 * zoom)
		var before: int = SkillTreeLayout._cut_count(lefts, rights, 62.0, 6.0, 0.0)
		var after: int = SkillTreeLayout._cut_count(lefts, rights, 62.0, 6.0, s)
		gut.p("Versatz %.0f: %d -> %d (%.1f px)" % [offset, before, after, s])
		assert_lte(after, before, "Versatz %.0f" % offset)
		assert_lte(after, 1, "höchstens ein Abzweig bleibt angeschnitten")


## Pfad Fabrik (M5.9 Teil 3): 34 Knoten, Abzweige in eigenen Zeilen, Nachbarspuren weichen aus.
func test_factory_lane_branch_rows() -> void:
	var l: SkillTreeLayout = SkillTreeLayout.compute(tree)
	var lane: float = l.lane_y[SkillTree.PATH_FACTORY]
	var top: float = lane
	var bottom: float = lane
	for n: SkillTree.SkillNode in tree.path_nodes(SkillTree.PATH_FACTORY):
		var y: float = l.positions[n.id].y
		top = minf(top, y)
		bottom = maxf(bottom, y)
		if not n.main:
			assert_gte(
				absf(y - lane), SkillTreeLayout.ROW_STEP - 0.01, "%s in eigener Zeile" % n.id
			)
			assert_gt(
				l.positions[n.id].x, l.positions[n.parent_id].x, "%s rechts vom Vorgänger" % n.id
			)
	assert_gt(l.lane_y[SkillTree.PATH_CHARACTER] - bottom, SkillTreeLayout.SMALL_RADIUS * 2.0)
	assert_gt(top - l.lane_y[SkillTree.PATH_FORESTRY], SkillTreeLayout.SMALL_RADIUS * 2.0)
	for aspect: float in [16.0 / 9.0, 0.6]:
		assert_gt(SkillTreeLayout.compute(tree, aspect).min_gap(), SkillTreeLayout.MIN_GAP)

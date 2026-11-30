extends GutTest
## HandFelled (src/core, M5.5 Teil 1; seit M5.5b Teil 3 mit Gewichten, absoluten Rängen und
## Bitset je Chunk): Summe bleibt exakt C, Monotonie, Überholen durch die Front, Kerbe in Ä,
## Ketten, Schneisen, Rundlauf im Spielstand (Bitset + Revision), Deltas für Spiegel-Partien.

var cells: ForestCells
var conc: Concession


func before_all() -> void:
	conc = Concession.new(null, 3.9e11)
	cells = ForestState.make_cells(20261128, conc)


func _tree(wx: float, wz: float) -> ForestCells.TreeInfo:
	return cells.nearest_tree(wx, wz, 20.0, func(_t: ForestCells.TreeInfo) -> bool: return true)


func _rank(t: ForestCells.TreeInfo) -> float:
	return t.rank - cells.start_trees


func _one(_t: ForestCells.TreeInfo) -> float:
	return 1.0


func _always(_t: ForestCells.TreeInfo) -> bool:
	return true


func test_sum_is_exact_with_weights() -> void:
	var h: HandFelled = HandFelled.new()
	h.add_tree(ForestCells.cell_key(10, 10), 5000.0, 0.25)
	h.add_tree(ForestCells.cell_key(11, 10), 7000.0, 4.5)
	h.add_tree(ForestCells.cell_key(11, 10), 7000.0, 4.5)
	assert_eq(h.tree_count(), 2, "doppelt zählt einmal")
	assert_almost_eq(h.total(), 4.75, 1e-12, "Summe der Gewichte")
	for felled: float in [5.0, 100.0, 4000.0, 6000.0]:
		var f: float = h.pattern_felled(felled)
		var counted: float = 0.0
		if 5000.0 >= f and h.has_tree(ForestCells.cell_key(10, 10)):
			counted += 0.25
		if 7000.0 >= f:
			counted += 4.5
		assert_almost_eq(f + counted, felled, 1e-9, "f + Einträge = C bei %s" % felled)


func test_front_overtakes_entries_monotonic() -> void:
	var h: HandFelled = HandFelled.new()
	h.add_tree(ForestCells.cell_key(1, 1), 50.0, 2.0)
	h.add_tree(ForestCells.cell_key(2, 1), 60.0, 0.5)
	var prev: float = -1.0
	var felled: float = 0.0
	while felled < 100.0:
		var f: float = h.pattern_felled(felled)
		assert_gte(f, prev - 1e-9, "wirksam gefällt wächst bei %s" % felled)
		prev = f
		felled += 0.5
	assert_eq(h.tree_count(), 0, "beide überholt und entfernt")
	assert_almost_eq(h.pattern_felled(100.0), 100.0, 1e-9, "danach zählt alles im Muster")
	assert_true(h.is_empty())


func test_notch_fells_target_when_weight_reached() -> void:
	var h: HandFelled = HandFelled.new()
	var pl: PlayerState = PlayerState.create("p1")
	var t: ForestCells.TreeInfo = _tree(25.0, 3.0)
	var per: float = 1.0 / 7.0
	var heavy: Callable = func(_x: ForestCells.TreeInfo) -> float: return 2.0
	var felled: float = 0.0
	for i: int in 13:
		felled += per
		var s: HandFelled.Strike = h.strike(cells, t, per, _always, _rank, heavy, pl)
		assert_true(s.felled.is_empty(), "Schlag %d: steht noch" % (i + 1))
		assert_almost_eq(s.notch, felled / 2.0, 1e-9, "Kerbe als Anteil des Gewichts")
		assert_almost_eq(h.pattern_felled(felled, pl.notch), 0.0, 1e-6, "Front rührt sich nicht")
	felled += per
	var last: HandFelled.Strike = h.strike(cells, t, per, _always, _rank, heavy, pl)
	assert_eq(last.felled.size(), 1, "14. Schlag fällt einen Baum mit Gewicht 2")
	assert_eq((last.felled[0] as ForestCells.TreeInfo).key(), t.key(), "genau dieser Baum")
	assert_true(h.is_felled(t.key(), t.wx, t.wz))
	assert_almost_eq(h.pattern_felled(felled, pl.notch), 0.0, 1e-6, "an der Front fällt keiner")
	assert_eq(last.deltas.size(), 1, "ein Delta für den Chunk")


func test_switching_target_releases_notch() -> void:
	var h: HandFelled = HandFelled.new()
	var a: ForestCells.TreeInfo = _tree(25.0, 3.0)
	var b: ForestCells.TreeInfo = _tree(40.0, -9.0)
	var pl: PlayerState = PlayerState.create("p1")
	h.strike(cells, a, 0.4, _always, _rank, _one, pl)
	assert_almost_eq(pl.notch, 0.4, 1e-9)
	h.strike(cells, b, 0.3, _always, _rank, _one, pl)
	assert_almost_eq(pl.notch, 0.3, 1e-9, "neue Kerbe")
	assert_almost_eq(h.pattern_felled(0.7, pl.notch), 0.4, 1e-9, "alte Kerbe geht an die Front")


func test_two_players_keep_their_own_notch() -> void:
	var h: HandFelled = HandFelled.new()
	var a: ForestCells.TreeInfo = _tree(25.0, 3.0)
	var b: ForestCells.TreeInfo = _tree(40.0, -9.0)
	var p1: PlayerState = PlayerState.create("p1")
	var p2: PlayerState = PlayerState.create("p2")
	h.strike(cells, a, 0.6, _always, _rank, _one, p1)
	h.strike(cells, b, 0.6, _always, _rank, _one, p2)
	var s: HandFelled.Strike = h.strike(cells, a, 0.6, _always, _rank, _one, p1)
	assert_eq(s.felled.size(), 1, "Spieler 1 fällt seinen Baum")
	assert_almost_eq(p2.notch, 0.6, 1e-9, "Kerbe 2 unberührt")
	assert_almost_eq(h.pattern_felled(1.8, p1.notch + p2.notch), 0.0, 1e-9, "Summe exakt")


func test_pattern_value_matches_pruning() -> void:
	var h: HandFelled = HandFelled.new()
	for i: int in 50:
		h.add_tree(ForestCells.cell_key(i, 0), 10.0 + 3.0 * i, 0.5 + 0.1 * (i % 7))
	for felled: float in [5.0, 40.0, 90.0, 400.0]:
		var c: HandFelled = HandFelled.new()
		for i: int in 50:
			c.add_tree(ForestCells.cell_key(i, 0), 10.0 + 3.0 * i, 0.5 + 0.1 * (i % 7))
		var peek: float = c.pattern_value(felled, 0.25)
		assert_eq(c.tree_count(), 50, "pattern_value entfernt nichts")
		assert_almost_eq(peek, c.pattern_felled(felled, 0.25), 1e-9, "gleich bei %s" % felled)


func test_chain_fells_neighbours_by_weight() -> void:
	var h: HandFelled = HandFelled.new()
	var pl: PlayerState = PlayerState.create("p1")
	var t: ForestCells.TreeInfo = _tree(60.0, 10.0)
	var free: Callable = func(x: ForestCells.TreeInfo) -> bool: return not h.has_tree(x.key())
	var s: HandFelled.Strike = h.strike(cells, t, 5.0, free, _rank, _one, pl)
	assert_eq(s.felled.size(), 5, "Ziel + 4 Nachbarn")
	assert_eq((s.felled[0] as ForestCells.TreeInfo).key(), t.key())
	for x: ForestCells.TreeInfo in s.felled:
		assert_lte(Vector2(x.wx - t.wx, x.wz - t.wz).length(), HandFelled.CHAIN_RADIUS)
	assert_almost_eq(h.pattern_felled(5.0), 0.0, 1e-9)


func test_chain_skips_heavy_neighbour_and_fells_lighter_ones() -> void:
	var h: HandFelled = HandFelled.new()
	var pl: PlayerState = PlayerState.create("p1")
	var t: ForestCells.TreeInfo = _tree(60.0, 10.0)
	var free: Callable = func(x: ForestCells.TreeInfo) -> bool: return not h.has_tree(x.key())
	# Der nächste Nachbar ist schwerer als der ganze Schlag (20 Ä), alle anderen wiegen 1 Ä.
	var near: Array[ForestCells.TreeInfo] = cells.trees_in_radius(
		t.wx, t.wz, HandFelled.CHAIN_RADIUS, free
	)
	var giant: int = -1
	var best: float = INF
	for x: ForestCells.TreeInfo in near:
		var d: float = Vector2(x.wx - t.wx, x.wz - t.wz).length()
		if x.key() != t.key() and d < best:
			best = d
			giant = x.key()
	var w: Callable = func(x: ForestCells.TreeInfo) -> float:
		return 20.0 if x.key() == giant else 1.0
	var s: HandFelled.Strike = h.strike(cells, t, 15.0, free, _rank, w, pl)
	var sum: float = 0.0
	for x: float in s.weights:
		sum += x
	assert_gte(sum, 15.0 - 1.0, "Riese übersprungen, leichtere fallen weiter")
	assert_lte(sum, 15.0 + 1e-9)
	var keys: Array[int] = []
	for x: ForestCells.TreeInfo in s.felled:
		keys.append(x.key())
	assert_true(keys.has(t.key()), "Ziel fällt")
	assert_false(keys.has(giant), "Riese passt nicht in die Rest-Kerbe")


func test_swath_area_matches_trees() -> void:
	var h: HandFelled = HandFelled.new()
	var pl: PlayerState = PlayerState.create("p1")
	var t: ForestCells.TreeInfo = _tree(300.0, 300.0)
	var s: HandFelled.Strike = h.strike(cells, t, 10000.0, _always, _rank, _one, pl)
	assert_not_null(s.swath)
	assert_almost_eq(PI * s.swath.radius * s.swath.radius * ClearingPattern.DENSITY, 10000.0, 1e-6)
	assert_true(h.in_swath(t.wx + 50.0, t.wz))
	assert_false(h.in_swath(t.wx + 260.0, t.wz), "10.000 Bäume = 213 m Radius")
	var edge: ForestCells.TreeInfo = _tree(t.wx + s.swath.radius + 2.0, t.wz)
	var s2: HandFelled.Strike = h.strike(cells, edge, 10000.0, _always, _rank, _one, pl)
	assert_eq(h.swath_count(), 1)
	assert_almost_eq(s2.swath.count, 20000.0, 1e-9)
	assert_almost_eq(h.pattern_felled(20000.0), 0.0, 1e-9)


func test_bitset_roundtrip_is_lossless_and_resolves_ranks() -> void:
	var h: HandFelled = HandFelled.new()
	h.pass_trees = conc.pass_trees
	var trees: Array[ForestCells.TreeInfo] = cells.trees_in_radius(40.0, 40.0, 30.0, _always)
	assert_gt(trees.size(), 30)
	for i: int in trees.size():
		var t: ForestCells.TreeInfo = trees[i]
		# Jeder dritte als Nachwuchs (nächste Rodung in Rotation 1).
		var rot: int = 1 if i % 3 == 0 else 0
		h.add_tree(t.key(), rot * conc.pass_trees + _rank(t), 1.0)
	var pl: PlayerState = PlayerState.create("p1")
	h.strike(cells, _tree(300.0, 300.0), 5000.0, _always, _rank, _one, pl)
	var d: Dictionary = h.to_dict()
	for row: Variant in d["chunks"]:
		assert_eq((row as Array).size(), 5, "[cx, cz, Revision, Rotation, Bitset]")
		assert_eq(((row as Array)[4] as String).length(), 64, "256 Bit als Hex")
	var text: String = JSON.stringify(d)
	var back: HandFelled = HandFelled.from_dict(JSON.parse_string(text))
	assert_false(back.is_resolved(), "roh bis zum Auflösen")
	assert_eq(back.tree_count(), trees.size(), "Bits gezählt")
	assert_eq(JSON.stringify(back.to_dict()), text, "roh: gleicher Text")
	back.resolve(
		cells, conc.pass_trees, func(_t: ForestCells.TreeInfo, _r: float) -> float: return 1.0
	)
	assert_true(back.is_resolved())
	assert_eq(JSON.stringify(back.to_dict()), text, "aufgelöst: gleicher Text")
	for t: ForestCells.TreeInfo in trees:
		assert_almost_eq(back.rank_of(t.key()), h.rank_of(t.key()), 1e-6, "Rang aus Zelle")
	for c: float in [5.0, 3.0e4, conc.pass_trees + 200.0]:
		assert_almost_eq(
			back.pattern_value(c), h.pattern_value(c), 1e-6, "gleiche Front bei %s" % c
		)


func test_revision_counts_changes_per_chunk() -> void:
	var h: HandFelled = HandFelled.new()
	var a: int = ForestCells.cell_key(3, 3)
	var b: int = ForestCells.cell_key(4, 3)
	var ch: Vector2i = ForestCells.chunk_of_cell(3, 3)
	assert_eq(h.revision(ch), 0)
	h.add_tree(a, 100.0)
	h.add_tree(b, 200.0)
	assert_eq(h.revision(ch), 2)
	h.pattern_felled(150.0)
	assert_eq(h.revision(ch), 3, "Überholen ändert den Chunk")
	assert_eq(h.revision(ForestCells.chunk_of_cell(400, 3)), 0, "andere Chunks unberührt")


func test_deltas_rebuild_the_same_state() -> void:
	# Regel R6: Zustand A plus Delta-Folge = Zustand B (Spiegel-Partie bekommt nur Deltas).
	var host: HandFelled = HandFelled.new()
	var mirror: HandFelled = HandFelled.new()
	var pl: PlayerState = PlayerState.create("p1")
	var free: Callable = func(x: ForestCells.TreeInfo) -> bool: return not host.has_tree(x.key())
	var w: Callable = func(t: ForestCells.TreeInfo) -> float: return 0.5 + float(t.gx & 3) * 0.25
	var rw: Callable = func(t: ForestCells.TreeInfo, _r: float) -> float:
		return 0.5 + float(t.gx & 3) * 0.25
	for p: Vector2 in [Vector2(40, 40), Vector2(-60, 30), Vector2(10, -70)]:
		var s: HandFelled.Strike = host.strike(cells, _tree(p.x, p.y), 3.0, free, _rank, w, pl)
		for dl: Variant in s.deltas:
			mirror.apply_delta(dl as Array, cells, rw)
	assert_gt(host.tree_count(), 3)
	assert_eq(JSON.stringify(mirror.to_dict()), JSON.stringify(host.to_dict()), "gleicher Zustand")
	assert_almost_eq(mirror.total(), host.total(), 1e-9)


func test_tolerant_load() -> void:
	var broken: HandFelled = (
		HandFelled
		. from_dict(
			{
				"chunks": [[1, 2, 3, 0, "zz"], "x", [1, 2], [0, 0, 1, 0, "01".repeat(32)]],
				"swaths": [[1, 2, -3, 4, 5]],
				"trees": [[1, 2, 3.0]],
			}
		)
	)
	assert_eq(broken.tree_count(), 32, "nur die gültige Zeile (Bit 0 je Byte)")
	assert_eq(broken.swath_count(), 0)
	assert_true(HandFelled.from_dict("unsinn").is_empty())


func test_notch_rest_without_target_survives_save() -> void:
	var p: PlayerState = PlayerState.create("p1")
	p.notch = 0.4
	p.notch_key = -1
	var back: PlayerState = PlayerState.from_dict(
		"p1", JSON.parse_string(JSON.stringify(p.to_dict()))
	)
	assert_almost_eq(back.notch, 0.4, 1e-9)
	assert_eq(back.notch_key, -1)
	p.notch = 3.5
	p.notch_key = ForestCells.cell_key(3, -4)
	back = PlayerState.from_dict("p1", JSON.parse_string(JSON.stringify(p.to_dict())))
	assert_eq(back.notch_key, ForestCells.cell_key(3, -4), "Kerbe mit Ziel")
	assert_almost_eq(back.notch, 3.5, 1e-9, "Kerbe in Ä (Urwaldriese)")


func test_load_clamps_swaths() -> void:
	var sw: Array = []
	for i: int in HandFelled.MAX_SWATHS + 10:
		sw.append([float(i), 0.0, 5.0, 100.0 + i, 10.0])
	sw.append([1.0e30, -1.0e30, 1.0e20, 50.0, 1.0e40])
	var h: HandFelled = HandFelled.from_dict({"swaths": sw})
	assert_eq(h.swath_count(), HandFelled.MAX_SWATHS, "höchstens MAX_SWATHS")
	var last: HandFelled.Swath = h.swaths().back()
	assert_lte(absf(last.wx), HandFelled.MAX_COORD)
	assert_lte(last.count, HandFelled.MAX_SWATH_COUNT)
	assert_almost_eq(last.radius, HandFelled.radius_for(last.count), 1e-6, "Radius aus Anzahl")

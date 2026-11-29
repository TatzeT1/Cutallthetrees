extends GutTest
## HandFelled (src/core, M5.5 Teil 1): von Hand gefällte Bäume abseits der Front. Summe bleibt
## exakt `gefällt`, Monotonie, Überholen durch die Front, Kappung, Kerbe, Ketten, Schneisen,
## Rundlauf im Spielstand.

var cells: ForestCells
var cp: ClearingPattern


func before_all() -> void:
	cp = ClearingPattern.shared(20261128, 3.9e11)
	cells = ForestCells.new(cp, 20261128)


func _tree(wx: float, wz: float) -> ForestCells.TreeInfo:
	return cells.nearest_tree(wx, wz, 20.0, func(_t: ForestCells.TreeInfo) -> bool: return true)


func test_sum_is_exact() -> void:
	var h: HandFelled = HandFelled.new()
	h.add_tree(ForestCells.cell_key(10, 10), 5000.0)
	h.add_tree(ForestCells.cell_key(11, 10), 7000.0)
	h.add_tree(ForestCells.cell_key(11, 10), 7000.0)
	assert_eq(h.tree_count(), 2, "doppelt zählt einmal")
	for felled: float in [2.0, 100.0, 4000.0]:
		var f: float = h.pattern_felled(felled)
		var counted: float = 0.0
		if 5000.0 >= f:
			counted += 1.0
		if 7000.0 >= f:
			counted += 1.0
		assert_almost_eq(f + counted, felled, 1e-9, "f + Einträge = gefällt bei %s" % felled)


func test_front_overtakes_entries_monotonic() -> void:
	var h: HandFelled = HandFelled.new()
	h.add_tree(ForestCells.cell_key(1, 1), 50.0)
	h.add_tree(ForestCells.cell_key(2, 1), 60.0)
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


func test_cap_drops_oldest() -> void:
	var h: HandFelled = HandFelled.new()
	for i: int in HandFelled.MAX_TREES + 5:
		h.add_tree(ForestCells.cell_key(i, 0), 1.0e9 + i)
	assert_eq(h.tree_count(), HandFelled.MAX_TREES)
	assert_false(h.has_tree(ForestCells.cell_key(0, 0)), "ältester fiel heraus")
	assert_true(h.has_tree(ForestCells.cell_key(HandFelled.MAX_TREES + 4, 0)))
	assert_almost_eq(h.total(), float(HandFelled.MAX_TREES), 1e-9)


func test_notch_k1_fells_target_with_seventh_strike() -> void:
	var h: HandFelled = HandFelled.new()
	var t: ForestCells.TreeInfo = _tree(25.0, 3.0)
	var per: float = 1.0 / 7.0
	var felled: float = 0.0
	var always: Callable = func(_x: ForestCells.TreeInfo) -> bool: return true
	for i: int in 6:
		felled += per
		var s: HandFelled.Strike = h.strike(cells, t, per, always, cells.start_trees)
		assert_true(s.felled.is_empty(), "Schlag %d: steht noch" % (i + 1))
		assert_almost_eq(h.pattern_felled(felled), 0.0, 1e-6, "Front rührt sich nicht")
	felled += per
	var last: HandFelled.Strike = h.strike(cells, t, per, always, cells.start_trees)
	assert_eq(last.felled.size(), 1)
	assert_eq((last.felled[0] as ForestCells.TreeInfo).key(), t.key(), "genau dieser Baum")
	assert_true(h.is_felled(t.key(), t.wx, t.wz))
	assert_almost_eq(h.pattern_felled(felled), 0.0, 1e-6, "an der Front fällt keiner")


func test_switching_target_releases_notch() -> void:
	var h: HandFelled = HandFelled.new()
	var a: ForestCells.TreeInfo = _tree(25.0, 3.0)
	var b: ForestCells.TreeInfo = _tree(40.0, -9.0)
	var always: Callable = func(_x: ForestCells.TreeInfo) -> bool: return true
	h.strike(cells, a, 0.4, always, cells.start_trees)
	assert_almost_eq(h.notch, 0.4, 1e-9)
	h.strike(cells, b, 0.3, always, cells.start_trees)
	assert_almost_eq(h.notch, 0.3, 1e-9, "neue Kerbe")
	assert_almost_eq(h.pattern_felled(0.7), 0.4, 1e-9, "alte Kerbe geht an die Front")


func test_chain_fells_neighbours() -> void:
	var h: HandFelled = HandFelled.new()
	var t: ForestCells.TreeInfo = _tree(60.0, 10.0)
	var always: Callable = func(x: ForestCells.TreeInfo) -> bool: return not h.has_tree(x.key())
	var s: HandFelled.Strike = h.strike(cells, t, 5.0, always, cells.start_trees)
	assert_eq(s.felled.size(), 5, "Ziel + 4 Nachbarn")
	assert_eq((s.felled[0] as ForestCells.TreeInfo).key(), t.key())
	for x: ForestCells.TreeInfo in s.felled:
		assert_lte(Vector2(x.wx - t.wx, x.wz - t.wz).length(), HandFelled.CHAIN_RADIUS)
	assert_almost_eq(h.pattern_felled(5.0), 0.0, 1e-9)


func test_swath_area_matches_trees() -> void:
	var h: HandFelled = HandFelled.new()
	var t: ForestCells.TreeInfo = _tree(300.0, 0.0)
	var always: Callable = func(_x: ForestCells.TreeInfo) -> bool: return true
	var s: HandFelled.Strike = h.strike(cells, t, 10000.0, always, cells.start_trees)
	assert_not_null(s.swath)
	assert_almost_eq(PI * s.swath.radius * s.swath.radius * ClearingPattern.DENSITY, 10000.0, 1e-6)
	assert_true(h.in_swath(t.wx + 50.0, t.wz))
	assert_false(h.in_swath(t.wx + 260.0, t.wz), "10.000 Bäume = 213 m Radius")
	# Ein weiterer Schlag am Rand vergrößert dieselbe Schneise.
	var edge: ForestCells.TreeInfo = _tree(t.wx + s.swath.radius + 2.0, t.wz)
	var s2: HandFelled.Strike = h.strike(cells, edge, 10000.0, always, cells.start_trees)
	assert_eq(h.swath_count(), 1)
	assert_almost_eq(s2.swath.count, 20000.0, 1e-9)
	assert_almost_eq(h.pattern_felled(20000.0), 0.0, 1e-9)
	assert_almost_eq(HandFelled.radius_for(0.07 * PI * 100.0), 10.0, 1e-9)


func test_save_roundtrip_and_tolerance() -> void:
	var h: HandFelled = HandFelled.new()
	for i: int in HandFelled.SAVE_TREES + 10:
		h.add_tree(ForestCells.cell_key(i, -i), 1.0e6 + i)
	var t: ForestCells.TreeInfo = _tree(300.0, 0.0)
	h.strike(cells, t, 5000.0, func(_x: ForestCells.TreeInfo) -> bool: return true, 0.0)
	h.notch_key = ForestCells.cell_key(3, 4)
	h.notch = 0.5
	var text: String = JSON.stringify(h.to_dict())
	var back: HandFelled = HandFelled.from_dict(JSON.parse_string(text))
	assert_eq(back.tree_count(), HandFelled.MAX_TREES, "alle Einzelbäume gespeichert")
	assert_true(
		back.has_tree(ForestCells.cell_key(HandFelled.SAVE_TREES + 9, -HandFelled.SAVE_TREES - 9))
	)
	assert_false(back.has_tree(ForestCells.cell_key(0, 0)))
	assert_eq(back.swath_count(), 1)
	assert_almost_eq(back.swaths()[0].count, 5000.0, 1e-9)
	assert_eq(back.notch_key, ForestCells.cell_key(3, 4))
	assert_almost_eq(back.notch, 0.5, 1e-9)
	var felled: float = 5.0e5
	assert_almost_eq(
		back.pattern_felled(felled), h.pattern_felled(felled), 1e-6, "Front springt nicht"
	)
	var broken: HandFelled = HandFelled.from_dict(
		{"trees": [[1, 2], "x", [1, 2, NAN], [5, 6, 7.0]], "swaths": [[1, 2, -3, 4, 5]], "notch": 3}
	)
	assert_eq(broken.tree_count(), 1, "kaputte Einträge übersprungen")
	assert_eq(broken.swath_count(), 0)
	assert_true(HandFelled.from_dict("unsinn").is_empty())


func test_notch_rest_without_target_survives_save() -> void:
	var h: HandFelled = HandFelled.new()
	h.notch = 0.4
	h.notch_key = -1
	var back: HandFelled = HandFelled.from_dict(JSON.parse_string(JSON.stringify(h.to_dict())))
	assert_almost_eq(back.notch, 0.4, 1e-9)
	assert_eq(back.notch_key, -1)


func test_load_clamps_swaths() -> void:
	var sw: Array = []
	for i: int in HandFelled.MAX_SWATHS + 10:
		sw.append([float(i), 0.0, 5.0, 100.0 + i, 10.0])
	sw.append([1.0e30, -1.0e30, 1.0e20, 50.0, 1.0e40])
	var h: HandFelled = HandFelled.from_dict({"swaths": sw})
	assert_eq(h.swath_count(), HandFelled.MAX_SWATHS, "höchstens MAX_SWATHS")
	var last: HandFelled.Swath = h.swaths().back()
	assert_lte(absf(last.wx), HandFelled.MAX_COORD)
	assert_lte(absf(last.wz), HandFelled.MAX_COORD)
	assert_lte(last.count, HandFelled.MAX_SWATH_COUNT)
	assert_almost_eq(last.radius, HandFelled.radius_for(last.count), 1e-6, "Radius aus Anzahl")
	assert_almost_eq(
		h.swaths()[0].radius, HandFelled.radius_for(10.0), 1e-6, "Radius-Eingabe ignoriert"
	)

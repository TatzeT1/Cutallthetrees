extends GutTest
## Concession (src/core, M5.5b Teil 3, Konzept FREIE_WELT 0d): Konzernstatistik-Faktor,
## Umkehrbarkeit, Rotationen mit Nachwuchs (reine Funktion von C), Sichtbarkeits-Bereiche je
## Chunk, Baumklassen mit Holzwert, vorbereitete Konzessions-Erweiterung.

var defs: Defs
var conc: Concession


func before_all() -> void:
	defs = Defs.load_file()
	conc = Concession.from_defs(defs)


func test_balance_world_section_is_valid() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_eq(defs.world.tree_classes.size(), 5, "Jungbaum, Kronenbaum, Riese, Palme, Blüte")
	assert_eq(defs.world.plantation_class, "young")
	assert_between(defs.world.concession_trees, 1.0e5, 1.0e6, "einige 100.000 Weltbäume")


func test_mapping_hits_target_and_is_monotonic() -> void:
	assert_almost_eq(conc.world_felled(0.0), 0.0, 1e-12)
	assert_almost_eq(conc.world_felled(defs.target_trees), conc.total_world(), 1e-6, "Ende")
	assert_almost_eq(conc.world_felled(1000.0), 1000.0, 1e-9, "früh: ein Weltbaum = ein Baum")
	assert_almost_eq(conc.factor(10.0), 1.0, 1e-12)
	var prev_c: float = -1.0
	var prev_n: float = 0.0
	for e: int in range(0, 116):
		var f: float = pow(10.0, e * 0.1)
		var c: float = conc.world_felled(f)
		var n: float = conc.factor(f)
		assert_gte(c, prev_c, "C steigt bei %s" % f)
		assert_gte(n, prev_n - 1e-9, "Faktor steigt bei %s" % f)
		assert_gte(n, 1.0, "Faktor ≥ 1")
		assert_almost_eq(conc.stat_felled(c) / f, 1.0, 1e-6, "umkehrbar bei %s" % f)
		prev_c = c
		prev_n = n
	# Faktor = Ableitung dF/dC (numerisch).
	var f0: float = 5.0e7
	var dc: float = conc.world_felled(f0 * 1.001) - conc.world_felled(f0)
	assert_almost_eq((f0 * 0.001) / dc / conc.factor(f0), 1.0, 1e-3, "Faktor = dF/dC")
	assert_gt(conc.factor(defs.target_trees), 1.0e5, "spät steht ein Weltbaum für sehr viele")


func test_original_forest_only_ahead_of_first_rotation() -> void:
	var p: float = conc.pass_trees
	assert_true(conc.is_standing(p * 0.5, p * 0.4), "vor der Front steht Urwald")
	assert_false(conc.is_standing(p * 0.39, p * 0.4), "hinter der Front gerodet")
	assert_false(conc.is_plant(p * 0.39, p * 0.4), "Nachwuchs erst nach der Verzögerung")
	assert_eq(conc.original_threshold(p * 1.2), p * 2.0 + 1.0, "nach der Erstrodung kein Urwald")


func test_plantation_cycle_is_pure_function() -> void:
	var p: float = conc.pass_trees
	var r: float = p * 0.2
	assert_gt(r, conc.keep, "Testrang außerhalb des Betriebsgeländes")
	assert_false(conc.is_plant(conc.keep * 0.5, p * 0.9), "Betriebsgelände wächst nie nach")
	assert_lt(conc.plant_age(r, r + conc.delay * 0.5), 0.0, "noch Kahlschlag")
	assert_almost_eq(conc.plant_age(r, r + conc.delay + 10.0), 10.0, 1e-6, "Sämling")
	assert_false(conc.is_standing(r, r + conc.delay + 10.0), "Sämling nicht hiebsreif")
	assert_true(conc.is_standing(r, r + conc.delay + conc.growth), "ausgewachsen")
	assert_almost_eq(conc.growth_of(conc.growth * 2.0), 1.0, 1e-12)
	# Die zweite Rotation rodet ihn bei P + r wieder, danach wächst er erneut nach.
	assert_almost_eq(conc.next_clear(r, r + conc.delay + conc.growth), p + r, 1e-6)
	assert_false(conc.is_plant(r, p + r + 1.0), "in Rotation 2 wieder gerodet")
	assert_true(conc.is_plant(r, p + r + conc.delay + 1.0), "und wieder gepflanzt")
	# In der letzten Rotation wird nicht mehr gepflanzt: am Ende ist alles gerodet.
	var last: float = (conc.rotations - 1) * p
	assert_false(conc.is_plant(r, last + r + conc.delay + 5.0), "letzte Rotation ohne Nachwuchs")
	for x: float in [0.0, p * 0.3, p * 0.99]:
		assert_false(conc.is_standing(x, conc.total_world()), "Ende: nichts steht bei %s" % x)


func test_plant_ranges_match_plant_age() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var asc: PackedFloat64Array = PackedFloat64Array()
	for i: int in 300:
		var r: float = rng.randf() * conc.pass_trees
		if conc.can_regrow(r):
			asc.append(r)
	asc.sort()
	assert_lt(asc.size(), 300, "Betriebsgelände fehlt in der Nachwuchs-Schicht")
	for k: int in 40:
		var c: float = rng.randf() * conc.total_world() * 1.02
		var v: Vector3i = conc.plant_ranges(asc, c)
		for i: int in asc.size():
			var shown: bool = i < v.x and not (i >= v.y and i < v.z)
			assert_eq(shown, conc.is_plant(asc[i], c), "Instanz %d bei C = %.0f" % [i, c])


func test_tree_classes_weights_and_volumes() -> void:
	var mean: float = 0.0
	var share: float = 0.0
	for i: int in conc.shares.size():
		mean += conc.shares[i] * conc.weight(i)
		share += conc.shares[i]
	assert_almost_eq(mean / share, 1.0, 1e-6, "Gewichte im Mittel 1 (Summe bleibt exakt)")
	var young: int = defs.world.class_index("young")
	var giant: int = defs.world.class_index("emergent")
	var canopy: int = defs.world.class_index("canopy")
	assert_almost_eq(conc.volume(giant), 9.0, 1e-6, "Urwaldriese 9 fm")
	assert_gt(conc.weight(giant), conc.weight(canopy), "Riese braucht länger")
	assert_gt(conc.weight(canopy), conc.weight(young), "Jungbaum fällt schnell")
	assert_gt(conc.price_factor(defs.world.class_index("blossom")), 1.0, "Edelholz")
	assert_eq(conc.class_at(giant, conc.pass_trees * 1.5), young, "Nachwuchs ist Plantage")
	assert_eq(conc.class_at(giant, conc.pass_trees * 0.5), giant)


func test_classes_in_world_follow_shares() -> void:
	var cells: ForestCells = ForestState.make_cells(20261128, conc)
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(conc.shares.size())
	var n: int = 0
	for gz: int in range(-40, 40):
		for gx: int in range(-40, 40):
			var t: ForestCells.TreeInfo = cells.tree_at(gx + 30, gz + 30)
			if t == null:
				continue
			counts[t.cls] += 1
			n += 1
			assert_almost_eq(t.weight, conc.weight(t.cls), 1e-9)
	for i: int in counts.size():
		assert_almost_eq(float(counts[i]) / n, conc.shares[i], 0.03, "Anteil Klasse %d" % i)


func test_expansion_prepared() -> void:
	var w: DefsWorld.WorldDef = DefsWorld.WorldDef.new()
	w.tree_classes = defs.world.tree_classes
	w.plantation_class = "young"
	w.expansion_trees = 50000.0
	var a: Concession = Concession.new(w, defs.target_trees, -1.0, 0)
	var b: Concession = Concession.new(w, defs.target_trees, -1.0, 2)
	assert_almost_eq(b.pass_trees - a.pass_trees, 100000.0, 1e-6, "zwei Erweiterungen")
	assert_almost_eq(b.world_felled(defs.target_trees), b.total_world(), 1e-6)


func test_small_target_is_linear() -> void:
	var c: Concession = Concession.new(null, 1000.0)
	assert_almost_eq(c.world_felled(1000.0), c.total_world(), 1e-6)
	assert_almost_eq(c.stat_felled(c.world_felled(400.0)), 400.0, 1e-6)


func test_helpers_rotation_bounds_and_rates() -> void:
	var p: float = conc.pass_trees
	assert_almost_eq(Concession.world_trees(defs.world, 0), defs.world.concession_trees, 1e-9)
	assert_almost_eq(conc.pattern_target(), defs.world.concession_trees, 1e-9)
	assert_almost_eq(conc.world_rate(1000.0, 10.0), 1000.0, 1e-9, "früh Faktor 1")
	assert_lt(conc.world_rate(1000.0, 1.0e9), 1.0, "spät wenige Weltbäume je Sekunde")
	assert_eq(conc.rotation(p * 1.5), 1)
	assert_eq(conc.rotation(conc.total_world() * 2.0), conc.rotations - 1, "am Ende die letzte")
	assert_eq(Concession.count_at_most(PackedFloat64Array([1.0, 2.0, 2.0, 5.0]), 2.0), 3)
	var b0: Vector3 = conc.plant_bounds(p * 0.1)
	assert_eq(b0, Vector3(-1.0, -1.0, -1.0), "früh kein Nachwuchs")
	var b1: Vector3 = conc.plant_bounds(p * 0.8)
	assert_almost_eq(b1.x, p * 0.8 - conc.delay, 0.05, "Nachwuchs hinter der Front")
	var b2: Vector3 = conc.plant_bounds(p * 1.4)
	assert_almost_eq(b2.y, p * 0.4, 0.05, "Folgerotation: Front im Nachwuchs")
	assert_eq(conc.forestry_stage(0.0), 0)
	assert_eq(conc.forestry_stage(conc.delay + 1.0), 1, "Nachwuchs wächst")
	assert_eq(conc.forestry_stage(p * 1.2), 2, "zweite Rotation")
	assert_eq(conc.forestry_stage(conc.total_world()), conc.rotations, "letzte Rotation")
	assert_between(conc.pick_class(0.0), 0, conc.shares.size() - 1)
	assert_eq(conc.pick_class(0.999), conc.shares.size() - 1)


func test_defs_world_validation() -> void:
	var d: DefsWorld.WorldDef = DefsWorld.default_world()
	assert_eq(d.tree_classes.size(), 1, "ohne Abschnitt eine Klasse")
	var bad: Defs = Defs.load_file()
	bad.errors.clear()
	bad.world.regrow_delay = 0.8
	bad.world.regrow_growth = 0.5
	bad.world.plantation_class = "eiche"
	DefsWorld.validate(bad)
	assert_gt(bad.errors.size(), 1, "Verzögerung + Wuchs und unbekannte Plantagen-Klasse")


func test_forest_state_front_ranks_and_weights() -> void:
	var st: GameState = GameState.new_game(defs)
	var fs: ForestState = ForestState.new(20261128, conc)
	st.felled = 2.0e6
	fs.bind(st)
	assert_almost_eq(st.hand.pass_trees, conc.pass_trees, 1e-9, "Rotationen gebunden")
	assert_almost_eq(fs.front(st), conc.world_felled(2.0e6), 1e-6)
	assert_almost_eq(st.pattern_view(conc), fs.front(st), 1e-9)
	assert_almost_eq(
		fs.threshold(st), conc.original_threshold(fs.front(st)) + fs.start_trees(), 1e-6
	)
	assert_not_null(fs.pattern())
	var any: Callable = func(_t: ForestCells.TreeInfo) -> bool: return true
	var t: ForestCells.TreeInfo = fs.cells().nearest_tree(350.0, 350.0, 20.0, any)
	var r: float = fs.rank_check(st).call(t)
	var w: float = fs.weight_check(st).call(t)
	assert_gt(r, conc.pass_trees * 0.99, "im Nachwuchs: Rodung erst in Rotation 2")
	assert_eq(fs.class_of(st, t), conc.plantation_class, "Nachwuchs ist Plantage")
	assert_almost_eq(w, conc.weight(conc.plantation_class), 1e-9)
	var rw: float = fs.resolve_weight().call(t, 10.0)
	assert_almost_eq(rw, conc.weight(t.cls), 1e-9, "Rang in Rotation 0: Urwald-Klasse")


func test_cells_bind_render_variants_to_classes() -> void:
	var cells: ForestCells = ForestState.make_cells(20261128, conc)
	cells.variant_count = 3
	cells.bind_classes(PackedStringArray(["emergent", "canopy", "canopy"]))
	var canopy: int = defs.world.class_index("canopy")
	assert_eq(cells.class_variants[canopy], PackedInt32Array([1, 2]))
	assert_eq(cells.class_variants[defs.world.class_index("palm")].size(), 3, "ohne Art: alle")
	assert_eq(cells.variant_of_class(defs.world.class_index("emergent"), 0.7), 0)


func test_session_concession_and_hand_rotation_helpers() -> void:
	var s: GameSession = GameSession.new(defs, GameState.new_game(defs), 7)
	assert_almost_eq(s.concession().pass_trees, conc.pass_trees, 1e-9)
	var h: HandFelled = HandFelled.new()
	h.pass_trees = 100.0
	assert_eq(h.rotation_of(250.0), 2)
	assert_eq(HandFelled.cell_index(17, 33), (33 - 32) * 16 + 1)
	var sw: HandFelled.Swath = HandFelled.Swath.new()
	sw.count = 40.0
	sw.rank = 5.0
	h.add_swath(sw)
	assert_almost_eq(h.total(), 40.0, 1e-9)
	assert_eq(HandFelled.numbers([1, 2.5, "x"], 2), PackedFloat64Array([1.0, 2.5]))

extends GutTest
## JungleProps (src/core, Playtest-Runde 2, Paket W2): Dschungel-Deko deterministisch aus dem
## Seed, nicht auf Wegen, im Basislager, in der Siedlung, auf dem Werksgelände oder im Wasser;
## Bäume weichen aus, Spieler stoßen an; Wald-Deko verschwindet mit der Rodung.

const SEED: int = 20261128

var t: Terrain
var jp: JungleProps


func before_all() -> void:
	t = Terrain.shared(SEED)
	jp = JungleProps.of(t)


func test_deterministic_and_cached() -> void:
	var again: JungleProps = JungleProps.new()
	again.compute(Terrain.new(SEED))
	assert_eq(again.props.size(), jp.props.size(), "gleiche Zahl")
	for i: int in jp.props.size():
		var a: JungleProps.Prop = jp.props[i]
		var b: JungleProps.Prop = again.props[i]
		assert_eq(a.model, b.model)
		assert_eq(Vector3(a.x, a.y, a.z), Vector3(b.x, b.y, b.z), "gleiche Lage")
	assert_same(JungleProps.of(t), jp, "zwischengespeichert je Seed")
	assert_eq(JungleProps.of(null).props.size(), 0, "ohne Gelände keine Deko")


func test_counts_per_kind() -> void:
	var c: Dictionary[String, int] = jp.counts()
	var needles: int = (
		_n(c, "karst_needle_15") + _n(c, "karst_needle_25") + _n(c, "karst_needle_40")
	)
	assert_between(needles, 15, 70, "Karstnadeln")
	assert_between(_n(c, "kapok_giant"), 10, 60, "Riesenbäume")
	assert_eq(_n(c, "liana_curtain_14"), _n(c, "kapok_giant") * JungleProps.GIANT_LIANAS)
	assert_between(_n(c, "toucan_branch") + _n(c, "ara_branch"), 5, 80, "wenige Tiere")
	assert_gt(_n(c, "rock_boulder_f"), 20, "Felsbrocken")


func _n(c: Dictionary[String, int], key: String) -> int:
	return c[key] if c.has(key) else 0


func test_keeps_roads_sites_and_water_free() -> void:
	var spokes: PackedFloat64Array = ClearingPattern.spoke_angles_for(SEED)
	for p: JungleProps.Prop in jp.props:
		if p.block <= 0.0:
			continue
		var r: float = Vector2(p.x, p.z).length()
		assert_gt(r, Terrain.FLAT_RADIUS, "%s nicht im Basislager" % p.model)
		assert_false(SiteKeepout.blocked(p.x, p.z, p.block), "%s nicht auf Sperrflächen" % p.model)
		assert_false(Terrain.in_settlement(p.x, p.z, p.block), "%s nicht in der Siedlung" % p.model)
		assert_false(t.trib.blocks(p.x, p.z), "%s nicht in der Schlucht" % p.model)
		assert_eq(t.water_depth(p.x, p.z), 0.0, "%s nicht im Wasser" % p.model)
		assert_gt(t.river_distance(p.x, p.z), p.block, "%s nicht am Fluss" % p.model)
		assert_false(JungleProps.on_path_ring(t, p.x, p.z, p.block), "%s nicht auf Wegen" % p.model)
		for s: float in spokes:
			var d: float = wrapf(atan2(p.z, p.x) - s, -PI, PI)
			if absf(d) < PI * 0.5:
				assert_gt(absf(r * sin(d)), p.block + 10.0, "%s nicht auf der Straße" % p.model)


func test_big_props_keep_apart_and_sit_on_the_ground() -> void:
	var big: Array[JungleProps.Prop] = []
	for p: JungleProps.Prop in jp.props:
		# Lichtungen der Felsbögen und Brücken (ohne Modell) überlappen absichtlich.
		if p.model in ["arch_gap", "bridge_clear"]:
			continue
		if p.block >= JungleProps.BIG_BLOCK:
			for o: JungleProps.Prop in big:
				var d: float = Vector2(p.x - o.x, p.z - o.z).length()
				assert_gt(d, p.block + o.block, "%s und %s getrennt" % [p.model, o.model])
			big.append(p)
		if p.block > 0.0:
			# Fuß nie über dem Boden (eingesunken an der tiefsten Stelle).
			assert_lte(p.y, t.height(p.x, p.z) + 0.01, "%s schwebt nicht" % p.model)
	assert_gt(big.size(), 20)


func test_trees_and_rocks_make_room() -> void:
	var cells: ForestCells = ForestCells.new(
		ClearingPattern.shared(SEED, 3.9e11), SEED, [], PackedFloat32Array(), t
	)
	assert_same(cells.jungle, jp, "Wald kennt die Deko")
	var checked: int = 0
	for p: JungleProps.Prop in jp.props:
		if p.model != "kapok_giant" and not p.model.begins_with("karst"):
			continue
		var c: Vector2i = ForestCells.cell_of(p.x, p.z)
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var tree: ForestCells.TreeInfo = cells.tree_at(c.x + dx, c.y + dz)
				if tree != null:
					var d: float = Vector2(tree.wx - p.x, tree.wz - p.z).length()
					assert_gt(d, p.block, "kein Baum in %s" % p.model)
		checked += 1
	assert_gt(checked, 30)
	assert_true(jp.blocks(jp.props[0].x, jp.props[0].z), "Sperre am Teil")


func test_near_returns_colliders() -> void:
	var needle: JungleProps.Prop = null
	for p: JungleProps.Prop in jp.props:
		if p.model == "karst_needle_40":
			needle = p
			break
	assert_not_null(needle)
	var hits: PackedInt32Array = jp.near(needle.x + needle.hit + 0.5, needle.z, 1.0)
	assert_true(hits.has(jp.props.find(needle)), "Nadel im Umkreis")
	assert_eq(jp.near(0.0, 0.0, 30.0).size(), 0, "Basislager frei")
	for i: int in jp.near(needle.x, needle.z, 200.0):
		assert_gt(jp.props[i].hit, 0.0, "nur Teile mit Kollision")


func test_forest_props_are_giants_lianas_bamboo_moss() -> void:
	for p: JungleProps.Prop in jp.props:
		var forest: bool = (
			p.model
			in [
				"kapok_giant",
				"liana_curtain_14",
				"bamboo_group",
				"moss_cushion",
				"strangler_fig",
				"mangrove_roots",
				"sloth_hanging"
			]
		)
		assert_eq(p.forest, forest, "%s Wald-Deko" % p.model)


func test_player_collides_with_needle() -> void:
	var needle: JungleProps.Prop = null
	for p: JungleProps.Prop in jp.props:
		if p.model.begins_with("karst"):
			needle = p
			break
	var motion: PlayerMotion = PlayerMotion.new()
	motion.ground = PlayerMotion.TerrainGround.new(t, WorldOrigin.new())
	var start: Vector2 = Vector2(needle.x, needle.z) + Vector2(needle.hit + 6.0, 0.0)
	motion.pos = Vector3(start.x, t.height(start.x, start.y), start.y)
	var obstacles: PackedVector3Array = [Vector3(needle.x, needle.z, needle.hit)]
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	# Blick nach −X (zur Nadel): yaw = +90°.
	it.yaw = PI * 0.5
	for _i: int in 120:
		motion.step(it, 1.0 / 30.0, obstacles)
	var d: float = Vector2(motion.pos.x - needle.x, motion.pos.z - needle.z).length()
	assert_gt(d, needle.hit, "Spieler steckt nicht in der Nadel")


## Review-Fund Paket W: Die Sperre mit Zuschlag reicht über Eimergrenzen (Teil knapp vor der
## Grenze bei x = 64 m, Abfrage knapp dahinter).
func test_block_margin_crosses_bucket_border() -> void:
	var own: JungleProps = JungleProps.new()
	var p: JungleProps.Prop = JungleProps.Prop.new()
	p.model = "rock_boulder_e"
	p.x = JungleProps.BUCKET - 2.2
	p.z = 10.0
	p.block = 2.0
	own.add(p)
	assert_false(own.blocks(JungleProps.BUCKET + 0.1, 10.0), "ohne Zuschlag frei (2,3 m)")
	assert_true(own.blocks(JungleProps.BUCKET + 0.1, 10.0, 0.5), "mit 0,5 m gesperrt")
	assert_false(own.blocks(JungleProps.BUCKET + 0.4, 10.0, 0.5), "2,6 m: frei")
	assert_true(own.blocks(JungleProps.BUCKET - 1.0, 10.0), "im eigenen Eimer")


## Befund R3-08: Große Felsen werden schon aus dem Nachbar-Eimer gefunden (hit bis 7,8 m).
func test_near_finds_big_hit_across_bucket_border() -> void:
	var own: JungleProps = JungleProps.new()
	var p: JungleProps.Prop = JungleProps.Prop.new()
	p.model = "rock_boulder_e"
	p.x = JungleProps.BUCKET * 3.0 + 1.0
	p.z = 10.0
	p.block = 1.0
	p.hit = 7.5
	own.add(p)
	var found: PackedInt32Array = own.near(JungleProps.BUCKET * 3.0 - 6.0, 10.0, 1.0)
	assert_true(found.has(0), "7 m entfernt, anderer Eimer")
	assert_eq(own.near(JungleProps.BUCKET * 3.0 - 8.0, 10.0, 0.5).size(), 0, "zu weit")


## R4-01: Biom-Listen waren in Godot 4.7.2 kaputte Packed-Arrays (size() 24, has() zufällig je
## Prozess), die Deko war je Programmstart verschieden. Prüft Größe und Biom jeder Art. Über
## Prozesse hinweg prüft `tools/props_hash.sh`.
func test_biome_lists_are_valid_and_respected() -> void:
	var expected: Dictionary[String, int] = {
		"kapok_giant": 1,
		"termite_mound": 1,
		"bamboo_group": 2,
		"strangler_fig": 3,
		"deadwood_mushrooms": 4,
		"moss_cushion": 4,
		"rock_boulder_d": 3,
		"rock_boulder_e": 3,
		"rock_boulder_f": 3,
	}
	for k: String in expected:
		assert_eq(JungleProps.BIOMES[k].size(), expected[k], "Biome von %s" % k)
	if t.map == null:
		return
	for p: JungleProps.Prop in jp.props:
		if JungleProps.BIOMES.has(p.model) and p.block > 0.0:
			var b: int = t.map.biome_at(p.x, p.z)
			assert_true(b in JungleProps.BIOMES[p.model], "%s im Biom (%d)" % [p.model, b])


func test_crew_shapes_are_valid_packed_arrays() -> void:
	assert_eq(CrewSpacing.shapes[CrewPlan.Kind.HARVESTER].size(), 6)
	assert_eq(CrewSpacing.shapes[CrewPlan.Kind.BULLDOZER].size(), 2)
	assert_eq(CrewSpacing.shapes[CrewPlan.Kind.TRUCK].size(), 4)
	assert_eq(CrewSpacing.shapes[CrewPlan.Kind.CHAIN].size(), 4)

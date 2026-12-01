extends GutTest
## Wasserfälle am Tafelberg (Playtest-Runde 2, Paket Q, H5): feste Strahlen aus der Mitte des
## Tafelbergs mit Bach, Kante, Fall und Becken ([Waterfalls]); kein Baum, kein Unterholz und
## kein Stein im Wasser; Gischt am Fuß ([WaterfallMist]).

var terrain: Terrain


func before_all() -> void:
	terrain = Terrain.shared(ForestState.DEFAULT_SEED)


func test_falls_drop_down_the_mesa_wall() -> void:
	var falls: Array[Waterfalls.Fall] = Waterfalls.of(terrain)
	assert_eq(falls.size(), Waterfalls.COUNT, "alle Fälle gefunden")
	for f: Waterfalls.Fall in falls:
		assert_gt(f.drop(), Terrain.MESA_HEIGHT * 0.6, "Fallhöhe")
		assert_gt(f.foot_r, f.lip_r, "Fuß außerhalb der Kante")
		assert_lt(f.foot_r - f.lip_r, Terrain.MESA_RADIUS * 0.6, "Fuß nahe der Wand")
		# Kante auf dem Plateau, unmittelbar dahinter steil.
		var past: Vector2 = Vector2(f.lip.x, f.lip.z) + f.dir * 12.0
		assert_gt(f.lip.y - terrain.height(past.x, past.y), 20.0, "hinter der Kante geht es hinab")
		assert_lt(terrain.water_depth(f.foot.x, f.foot.z), 0.5, "Becken liegt nicht im See")


func test_falls_are_deterministic_and_spread_around_the_mesa() -> void:
	var a: Array[Waterfalls.Fall] = Waterfalls.compute(terrain)
	var b: Array[Waterfalls.Fall] = Waterfalls.compute(terrain)
	for i: int in a.size():
		assert_eq(a[i].foot, b[i].foot)
	for i: int in a.size():
		for j: int in range(i + 1, a.size()):
			assert_gt(absf(a[i].dir.angle_to(a[j].dir)), 1.0, "Fälle liegen auseinander")


func test_water_is_kept_free_of_trees_rocks_and_undergrowth() -> void:
	var cells: ForestCells = ForestState.make_cells(ForestState.DEFAULT_SEED, Concession.new())
	for f: Waterfalls.Fall in Waterfalls.of(terrain):
		assert_true(Waterfalls.blocks(terrain, f.foot.x, f.foot.z), "Becken")
		var stream: Vector2 = Vector2(f.lip.x, f.lip.z) - f.dir * Waterfalls.STREAM_LENGTH * 0.5
		assert_true(Waterfalls.blocks(terrain, stream.x, stream.y), "Bach")
		var side: Vector2 = Vector2(f.foot.x, f.foot.z) + Vector2(-f.dir.y, f.dir.x) * 60.0
		assert_false(Waterfalls.blocks(terrain, side.x, side.y), "neben dem Becken frei")
		var c: Vector2i = ForestCells.cell_of(f.foot.x, f.foot.z)
		for dz: int in range(-4, 5):
			for dx: int in range(-4, 5):
				var t: ForestCells.TreeInfo = cells.tree_at(c.x + dx, c.y + dz)
				if t != null:
					assert_false(Waterfalls.blocks(terrain, t.wx, t.wz), "kein Baum im Wasser")
				var rk: ForestCells.RockInfo = cells.rock_at(c.x + dx, c.y + dz)
				if rk != null:
					assert_false(Waterfalls.blocks(terrain, rk.wx, rk.wz), "kein Stein im Wasser")
		var key: Vector2i = ForestCells.chunk_of_cell(c.x, c.y)
		for kz: int in range(-1, 2):
			for kx: int in range(-1, 2):
				var k: Vector2i = key + Vector2i(kx, kz)
				var data: ForestCells.ChunkData = cells.chunk_data(k)
				var ccx: float = ForestCells.chunk_center_x(k)
				var ccz: float = ForestCells.chunk_center_z(k)
				for u: Vector3 in data.under_local:
					var hit: bool = Waterfalls.blocks(terrain, u.x + ccx, u.z + ccz)
					assert_false(hit, "kein Unterholz im Wasser")
	assert_false(Waterfalls.blocks(terrain, 0.0, 0.0), "Basislager weit weg")
	assert_false(Waterfalls.blocks(null, 0.0, 0.0), "ohne Gelände nichts")


func test_shader_params_fill_all_slots() -> void:
	var params: Dictionary = Waterfalls.shader_params(Waterfalls.of(terrain))
	var ray: PackedVector4Array = params["waterfall_ray"]
	var info: PackedVector4Array = params["waterfall_info"]
	assert_eq(ray.size(), Waterfalls.SHADER_SLOTS)
	assert_eq(info.size(), Waterfalls.SHADER_SLOTS)
	for i: int in Waterfalls.SHADER_SLOTS:
		assert_eq(info[i].w, 1.0 if i < Waterfalls.COUNT else 0.0, "aktiv")
	assert_gt(info[0].z, info[0].y, "Kante über dem Fuß")


func test_mist_sits_at_every_foot() -> void:
	var mist: WaterfallMist = WaterfallMist.new()
	add_child_autofree(mist)
	mist.build(terrain, WorldOrigin.new())
	var per: int = WaterfallMist.PUFFS + WaterfallMist.SPRAY
	assert_eq(mist.puff_count(), Waterfalls.COUNT * per)
	var falls: Array[Waterfalls.Fall] = Waterfalls.of(terrain)
	for i: int in mist.puff_count():
		var p: Vector3 = mist.puffs[i]
		var f: Waterfalls.Fall = falls[floori(i / float(per))]
		assert_lt(Vector2(p.x - f.foot.x, p.z - f.foot.z).length(), Waterfalls.POOL_RADIUS + 5.0)
		assert_gt(p.y, f.foot.y, "über dem Becken")
	var flat: WaterfallMist = WaterfallMist.new()
	add_child_autofree(flat)
	flat.build(null, WorldOrigin.new())
	assert_false(flat.visible, "ohne Gelände keine Gischt")

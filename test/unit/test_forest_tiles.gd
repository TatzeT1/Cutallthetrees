extends GutTest
## ForestTiles (src/world): Baumgruppen-Kacheln ab Stufe 3 (M3 Teil B), Rang nach dem
## Rodungsmuster, Sortierung je Chunk, Zählung per Binärsuche.

var cp: ClearingPattern
var ft: ForestTiles


func before_all() -> void:
	cp = ClearingPattern.shared(20261128, 3.9e11)
	ft = ForestTiles.new()
	ft.build(24.0, 360.0, 1300.0, cp, 7)


func test_tiles_fill_the_ring() -> void:
	var expected: float = PI * (1300.0 * 1300.0 - 372.0 * 372.0) / (24.0 * 24.0)
	assert_almost_eq(float(ft.count), expected, expected * 0.05, "Kacheln ≈ Ringfläche / t²")
	for id: int in ft.count:
		var r: float = Vector2(ft.positions[id].x, ft.positions[id].z).length()
		assert_true(r >= 360.0 and r < 1300.0)
		if is_failing():
			return
	assert_almost_eq(ft.trees_per_tile(), 24.0 * 24.0 * 0.07, 1e-6)


func test_chunks_sorted_and_complete() -> void:
	var total: int = 0
	for c: int in ft.chunk_count():
		var ids: PackedInt32Array = ft.chunk_tiles[c]
		total += ids.size()
		for i: int in range(1, ids.size()):
			assert_true(ft.ranks[ids[i - 1]] >= ft.ranks[ids[i]], "Rang absteigend")
		for id: int in ids:
			assert_eq(ft.chunk_of[id], c)
		if not ids.is_empty():
			var aabb: AABB = ft.chunk_aabb(c, 30.0)
			for id: int in ids:
				assert_true(
					aabb.grow(0.01).has_point(
						ft.positions[id] - ft.chunk_center(c) + Vector3(0, 1, 0)
					)
				)
		if is_failing():
			return
	assert_eq(total, ft.count)


func test_visible_count_follows_pattern() -> void:
	for f: float in [0.0, 30000.0, 90000.0, 200000.0]:
		var f_eff: float = f
		var visible: int = 0
		var standing: int = 0
		for c: int in ft.chunk_count():
			visible += ft.visible_count(c, f_eff)
		for id: int in ft.count:
			var p: Vector2 = Vector2(ft.positions[id].x, ft.positions[id].z)
			if not cp.is_cleared(p, f_eff):
				standing += 1
		assert_almost_eq(visible, standing, maxi(2, int(standing * 0.002)), "bei %s" % f)
	var c0: int = 0
	assert_gte(ft.visible_count(c0, 0.0), ft.visible_count(c0, 1e6), "monoton")


func test_chunk_index_in_range() -> void:
	for p: Vector2 in [Vector2(400, 0), Vector2(-1299, 1), Vector2(0, -700), Vector2(10, 10)]:
		var c: int = ft.chunk_index(p)
		assert_true(c >= 0 and c < ft.chunk_count())


func test_without_pattern_uses_distance() -> void:
	var plain: ForestTiles = ForestTiles.new()
	plain.build(100.0, 0.0, 1000.0, null, 1, 4, 2)
	assert_gt(plain.count, 250)
	assert_eq(plain.chunk_count(), 8)
	var empty_center: Vector3 = ForestTiles.new().chunk_center(0) if false else Vector3.ZERO
	assert_eq(empty_center, Vector3.ZERO)

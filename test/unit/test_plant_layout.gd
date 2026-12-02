extends GutTest
## PlantLayout (src/core, M5.10 B5): Kahlflächen-Chunks, Los-Zuordnung und Wuchsfaktor.


func test_ring_chunks_sorted_by_distance() -> void:
	var ring: Array[Vector2i] = PlantLayout.ring_chunks(100.0, 600.0)
	assert_gt(ring.size(), 20)
	var size: float = ForestCells.CHUNK_SIZE
	var last: float = 0.0
	for c: Vector2i in ring:
		var d: float = Vector2((c.x + 0.5) * size, (c.y + 0.5) * size).length()
		assert_gte(d, 100.0 + PlantLayout.MARGIN_M - 1e-6)
		assert_lte(d, 600.0 - PlantLayout.MARGIN_M + 1e-6)
		assert_gte(d, last - 1e-3, "nach Abstand sortiert")
		last = d


func test_ring_is_stable_when_front_grows() -> void:
	var small: Array[Vector2i] = PlantLayout.ring_chunks(100.0, 400.0)
	var big: Array[Vector2i] = PlantLayout.ring_chunks(100.0, 800.0)
	for i: int in small.size():
		assert_eq(big[i], small[i], "Chunk %d bleibt, wenn die Front wächst" % i)


func test_empty_ring() -> void:
	assert_true(PlantLayout.ring_chunks(500.0, 400.0).is_empty())
	assert_true(PlantLayout.ring_chunks(100.0, INF).is_empty())


func test_chunk_of_real_and_virtual_lots() -> void:
	var ring: Array[Vector2i] = [Vector2i(3, 4), Vector2i(5, 6)]
	var real: Array = PlantLayout.chunk_of([7, -2, 0, "hand", ""], ring)
	assert_true(real[0] as bool)
	assert_eq(real[1] as Vector2i, Vector2i(7, -2))
	var virt: Array = PlantLayout.chunk_of([Plantation.AGG_CX, 1, 0, "auto", ""], ring)
	assert_eq(virt[1] as Vector2i, Vector2i(5, 6))
	var off: Array = PlantLayout.chunk_of([Plantation.AGG_CX, 9, 0, "auto", ""], ring)
	assert_false(off[0] as bool, "Ring zu klein: kein Ort")


func test_growth_scale_steps() -> void:
	var g: PackedFloat64Array = PackedFloat64Array([240.0, 720.0, 1200.0])
	assert_almost_eq(PlantLayout.growth_scale(g, 0.0), 0.05, 1e-9)
	assert_almost_eq(PlantLayout.growth_scale(g, 240.0), 0.12, 1e-9)
	assert_almost_eq(PlantLayout.growth_scale(g, 720.0), 0.55, 1e-9)
	assert_almost_eq(PlantLayout.growth_scale(g, 1200.0), 1.0, 1e-9)
	assert_eq(PlantLayout.growth_scale(g, 5000.0), 1.0)
	assert_lt(PlantLayout.growth_scale(g, 100.0), PlantLayout.growth_scale(g, 400.0))

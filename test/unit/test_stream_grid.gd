extends GutTest
## StreamGrid (src/core, M5.5 Teil 1): Chunks um die Kamera laden/entladen mit Hysterese,
## nach Entfernung sortiert.


func test_wanted_is_sorted_and_within_radius() -> void:
	var g: StreamGrid = StreamGrid.new(60.0, 1.0)
	var list: Array[Vector2i] = g.wanted(10.0, 20.0, 200.0)
	assert_gt(list.size(), 20)
	var prev: float = -1.0
	for key: Vector2i in list:
		var d: float = g.distance_to(key, 10.0, 20.0)
		assert_lt(d, 200.0)
		assert_gte(d, prev, "nach Entfernung sortiert")
		prev = d
	assert_eq(list[0], Vector2i(0, 0), "eigener Chunk zuerst")
	assert_eq(g.wanted(0.0, 0.0, 0.0).size(), 0, "Radius 0: nichts")


func test_update_loads_and_unloads_with_hysteresis() -> void:
	var g: StreamGrid = StreamGrid.new(60.0, 1.0)
	var d1: StreamGrid.Delta = g.update(0.0, 0.0, 130.0)
	assert_eq(d1.loads.size(), g.loaded.size())
	assert_eq(d1.unload.size(), 0)
	var d2: StreamGrid.Delta = g.update(0.0, 0.0, 130.0)
	assert_eq(d2.loads.size(), 0, "nichts Neues am selben Ort")
	# Ein Stück weiter: neue Chunks vorne, hinten bleibt dank Hysterese erst noch etwas.
	var d3: StreamGrid.Delta = g.update(40.0, 0.0, 130.0)
	assert_gt(d3.loads.size(), 0)
	assert_eq(d3.unload.size(), 0, "Hysterese: noch nichts entladen")
	var d4: StreamGrid.Delta = g.update(400.0, 0.0, 130.0)
	assert_gt(d4.unload.size(), 0, "weit weg: entladen")
	for key: Vector2i in g.loaded:
		assert_lt(g.distance_to(key, 400.0, 0.0), 130.0 + 60.0)
	# Wer wieder geladen wird, ist in der Menge.
	for key: Vector2i in d4.loads:
		assert_true(g.loaded.has(key))


func test_chunk_of_negative_coordinates() -> void:
	var g: StreamGrid = StreamGrid.new(60.48)
	assert_eq(g.chunk_of(-0.1, 0.0), Vector2i(-1, 0))
	assert_eq(g.chunk_of(60.48, -60.49), Vector2i(1, -2))
	assert_eq(g.distance_to(Vector2i(0, 0), 30.0, 30.0), 0.0, "innen 0")

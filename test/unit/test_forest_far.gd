extends GutTest
## Fern-Gruppen des Waldes (M5.12 Punkt 4): Zusammenführen der Chunk-Puffer nach Rang,
## Gruppen-Schlüssel, Modus je Gruppe ohne Lücken und Doppel-Zeichnen.

const MAIN: PackedScene = preload("res://scenes/main.tscn")


func _buf(n: int, x: float) -> PackedFloat32Array:
	var b: PackedFloat32Array = PackedFloat32Array()
	b.resize(n * ForestFar.FLOATS_T)
	for i: int in n:
		b[i * ForestFar.FLOATS_T + 3] = x + i
		b[i * ForestFar.FLOATS_T + 11] = 5.0
	return b


func test_group_key_handles_negative_chunks() -> void:
	assert_eq(ForestFar.group_key(Vector2i(0, 1)), Vector2i(0, 0))
	assert_eq(ForestFar.group_key(Vector2i(1, 2)), Vector2i(0, 1))
	assert_eq(ForestFar.group_key(Vector2i(-1, -2)), Vector2i(-1, -1))
	assert_eq(ForestFar.group_key(Vector2i(-3, -4)), Vector2i(-2, -2))


func test_merge_descending_keeps_rank_order_and_offsets() -> void:
	var bufs: Array[PackedFloat32Array] = [_buf(3, 100.0), _buf(2, 200.0)]
	var ranks: Array[PackedFloat64Array] = [
		PackedFloat64Array([9.0, 5.0, 1.0]), PackedFloat64Array([7.0, 5.0])
	]
	var m: ForestFar.Merged = ForestFar.merge(
		bufs, ranks, PackedFloat32Array([10.0, -10.0]), PackedFloat32Array([0.0, 1.0]), true, true
	)
	assert_eq(m.ranks, PackedFloat64Array([9.0, 7.0, 5.0, 5.0, 1.0]))
	var xs: Array[float] = []
	for j: int in 5:
		xs.append(m.buf[j * ForestFar.FLOATS_T + 3])
	assert_eq(
		xs, [110.0, 190.0, 111.0, 191.0, 112.0] as Array[float], "Versatz, Tie: Chunk 0 zuerst"
	)
	assert_almost_eq(m.buf[1 * ForestFar.FLOATS_T + 11], 6.0, 1e-6, "z-Versatz")
	assert_almost_eq(m.buf[4 * ForestFar.FLOATS_T + 19], FallWave.instance_value(4), 1e-9)


func test_merge_ascending_for_plants() -> void:
	var bufs: Array[PackedFloat32Array] = [_buf(2, 0.0), _buf(2, 50.0)]
	var ranks: Array[PackedFloat64Array] = [
		PackedFloat64Array([1.0, 6.0]), PackedFloat64Array([2.0, 3.0])
	]
	var m: ForestFar.Merged = ForestFar.merge(
		bufs, ranks, PackedFloat32Array([0.0, 0.0]), PackedFloat32Array([0.0, 0.0]), false, false
	)
	assert_eq(m.ranks, PackedFloat64Array([1.0, 2.0, 3.0, 6.0]))


func test_merge_empty_members() -> void:
	var m: ForestFar.Merged = ForestFar.merge(
		[PackedFloat32Array()] as Array[PackedFloat32Array],
		[PackedFloat64Array()] as Array[PackedFloat64Array],
		PackedFloat32Array([0.0]),
		PackedFloat32Array([0.0]),
		true,
		true
	)
	assert_eq(m.buf.size(), 0)
	assert_eq(m.ranks.size(), 0)


## Jeder geladene Chunk zeigt genau ein Modell: Mittel (Gruppe im Mittel-Modus) oder Fern
## (Gruppe im Fern-Modus und gebaut) – keine Lücke, kein Doppel-Zeichnen.
func test_every_chunk_shows_exactly_one_model() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	var main: Node = MAIN.instantiate()
	add_child(main)
	await get_tree().process_frame
	var world: GameWorld = main.get_node("World") as GameWorld
	var s: ForestStreamer = world.renderer.streamer
	s.flush()
	assert_gt(s.far.groups.size(), 4, "mehrere Fern-Gruppen")
	var far_groups: int = 0
	for key: Vector2i in s._views.keys():
		var view: ForestChunkView = s._views[key]
		var g: ForestFar.Group = s.far.groups[ForestFar.group_key(key)]
		if g.far_mode:
			far_groups += 1
			assert_false(view.use_mid, "Fern-Modus: Chunk zeigt keine Mittel-Modelle")
			assert_true(g.built and not g.dirty, "Fern-Gruppe ist aktuell")
		else:
			assert_true(view.use_mid, "Mittel-Modus: Chunk zeigt Mittel-Modelle")
	assert_gt(far_groups, 0, "es gibt Fern-Gruppen im Fern-Modus")
	# Anzahl Fern-Instanzen = Summe der Chunks der Fern-Gruppen.
	for g: ForestFar.Group in s.far.groups.values():
		if not g.far_mode:
			continue
		var want: int = 0
		for key: Vector2i in s._views.keys():
			if ForestFar.group_key(key) == g.key:
				for r: PackedFloat64Array in (s._views[key] as ForestChunkView).far_ranks:
					want += r.size()
		var have: int = 0
		for mmi: MultiMeshInstance3D in g.fars:
			have += mmi.multimesh.instance_count
		assert_eq(have, want, "Gruppe %s hat alle Instanzen ihrer Chunks" % g.key)
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()

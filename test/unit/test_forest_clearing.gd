extends GutTest
## ForestClearing (src/world): gefällt = Rang < Zähler, Tausch angeklickter Bäume,
## sortierte Slot-Reihenfolgen und sichtbare Instanzen je Chunk.

var layout: ForestLayout
var clearing: ForestClearing


func before_each() -> void:
	layout = ForestLayout.new()
	layout.build(50.0, 8.0, 7)
	clearing = ForestClearing.new(layout)


func _sum_visible() -> Vector2i:
	var trees: int = 0
	var stumps: int = 0
	for c: int in layout.chunk_count():
		trees += clearing.visible_trees(c)
		stumps += clearing.visible_stumps(c)
	return Vector2i(trees, stumps)


func test_set_felled_by_rank() -> void:
	assert_true(clearing.set_felled(10))
	assert_false(clearing.set_felled(10), "keine Änderung")
	for r: int in 10:
		assert_false(clearing.is_standing(layout.tree_by_rank[r]))
	assert_true(clearing.is_standing(layout.tree_by_rank[10]))
	assert_eq(clearing.standing_count(), layout.tree_count - 10)
	assert_eq(_sum_visible(), Vector2i(layout.tree_count - 10, 10))
	assert_false(clearing.is_standing(-1))
	assert_false(clearing.is_standing(layout.tree_count))


func test_set_felled_is_clamped() -> void:
	clearing.set_felled(layout.tree_count + 50)
	assert_eq(clearing.felled_count, layout.tree_count)
	assert_eq(clearing.next_tree(), -1)
	clearing.set_felled(-3)
	assert_eq(clearing.felled_count, 0)
	assert_eq(clearing.next_tree(), layout.tree_by_rank[0])


func test_promote_makes_clicked_tree_next() -> void:
	clearing.set_felled(5)
	var far_tree: int = layout.tree_by_rank[layout.tree_count - 1]
	var displaced: int = clearing.next_tree()
	var touched: PackedInt32Array = clearing.promote(far_tree)
	assert_false(touched.is_empty(), "Chunks neu schreiben")
	assert_true(touched.has(layout.chunk_of[far_tree]))
	assert_true(touched.has(layout.chunk_of[displaced]))
	assert_eq(clearing.next_tree(), far_tree)
	assert_true(clearing.is_standing(far_tree), "steht noch, bis der Baum voll ist")
	clearing.set_felled(6)
	assert_false(clearing.is_standing(far_tree), "fällt als nächster")
	assert_true(clearing.is_standing(displaced), "der verdrängte Baum steht weiter")
	assert_eq(_sum_visible(), Vector2i(layout.tree_count - 6, 6))


func test_promote_noops() -> void:
	clearing.set_felled(3)
	assert_true(clearing.promote(layout.tree_by_rank[0]).is_empty(), "schon gefällt")
	assert_true(clearing.promote(clearing.next_tree()).is_empty(), "schon als nächster dran")
	assert_true(clearing.promote(-1).is_empty())


func test_orders_are_sorted_for_visible_instance_count() -> void:
	clearing.set_felled(40)
	clearing.promote(layout.tree_by_rank[layout.tree_count - 2])
	clearing.set_felled(41)
	for c: int in layout.chunk_count():
		var trees: PackedInt32Array = clearing.tree_order(c)
		var stumps: PackedInt32Array = clearing.stump_order(c)
		assert_eq(trees.size(), layout.chunk_trees[c].size())
		var v: int = clearing.visible_trees(c)
		for i: int in trees.size():
			assert_eq(clearing.is_standing(trees[i]), i < v, "stehende vorne (Chunk %d)" % c)
		var s: int = clearing.visible_stumps(c)
		for i: int in stumps.size():
			assert_eq(not clearing.is_standing(stumps[i]), i < s, "Stümpfe vorne (Chunk %d)" % c)
		if is_failing():
			return


func test_groups_per_variant_match_chunks() -> void:
	var cp: ClearingPattern = ClearingPattern.shared(20261128, 3.9e11)
	var specs: Array[Vector3] = [Vector3(1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 1)]
	var pl: ForestLayout = ForestLayout.new()
	pl.build(60.0, 8.0, 3, ForestLayout.REAL_SPACING, 8, cp, specs)
	var cl: ForestClearing = ForestClearing.new(pl)
	cl.set_felled(200)
	var target: int = -1
	for id: int in pl.tree_count:
		if cl.is_standing(id) and cl.rank[id] > 400:
			target = id
			break
	cl.promote(target)
	for c: int in pl.chunk_count():
		var sum: int = 0
		for v: int in pl.variant_count:
			sum += cl.visible_in_group(c, v)
			var order: PackedInt32Array = cl.group_order(c, v)
			for i: int in range(1, order.size()):
				assert_gt(cl.rank[order[i - 1]], cl.rank[order[i]], "Rang absteigend")
			for id: int in order:
				assert_eq(pl.variants[id], v)
				assert_eq(pl.chunk_of[id], c)
		assert_eq(sum, cl.visible_trees(c), "Summe der Arten = Chunk")
	assert_eq(cl.next_tree(), target, "vorgezogener Baum fällt als nächster")

class_name SpikeClearingState
extends RefCounted
## Reine Logik: welcher Baum ist gerodet? Ein Baum ist gerodet, wenn sein
## Rodungsrang < cleared_count ist oder er per Klick einzeln gerodet wurde.
## Pro Chunk liefert chunk_order() die Slot-Reihenfolge für das MultiMesh:
## zuerst die nicht angeklickten Bäume nach Rang absteigend (zuletzt gerodet
## vorne), dann die angeklickten. So genügt visible_instance_count.

var layout: SpikeForestLayout
var cleared_count: int = 0
var _manual: PackedByteArray = PackedByteArray()
var _manual_count: int = 0
## Pro Chunk: Ränge der nicht angeklickten Bäume, aufsteigend.
var _ranks_asc: Array[PackedInt32Array] = []
## Pro Chunk: angeklickte Baum-IDs in Klick-Reihenfolge.
var _picked: Array[PackedInt32Array] = []


func _init(p_layout: SpikeForestLayout) -> void:
	layout = p_layout
	_manual.resize(layout.tree_count)
	_manual.fill(0)
	_ranks_asc.clear()
	_picked.clear()
	for c: int in layout.chunk_count():
		var ranks: PackedInt32Array = PackedInt32Array()
		for id: int in layout.chunk_trees[c]:
			ranks.append(layout.rank[id])
		ranks.sort()
		_ranks_asc.append(ranks)
		_picked.append(PackedInt32Array())


func set_cleared_count(n: int) -> void:
	cleared_count = clampi(n, 0, layout.tree_count)


## Anteil gerodet nach Rang (0 = voller Wald, 1 = alles gerodet).
func set_cleared_fraction(f: float) -> void:
	set_cleared_count(roundi(clampf(f, 0.0, 1.0) * layout.tree_count))


func cleared_fraction() -> float:
	return float(cleared_count) / float(maxi(1, layout.tree_count))


func is_cleared(id: int) -> bool:
	return _manual[id] == 1 or layout.rank[id] < cleared_count


func is_manual(id: int) -> bool:
	return _manual[id] == 1


func manual_count() -> int:
	return _manual_count


## Anzahl sichtbarer Instanzen im Chunk = nicht angeklickte Bäume mit Rang >= cleared_count.
func visible_count(c: int) -> int:
	var ranks: PackedInt32Array = _ranks_asc[c]
	return ranks.size() - ranks.bsearch(cleared_count, true)


func total_visible() -> int:
	var total: int = 0
	for c: int in layout.chunk_count():
		total += visible_count(c)
	return total


## Slot-Reihenfolge der Baum-IDs im MultiMesh des Chunks.
func chunk_order(c: int) -> PackedInt32Array:
	var ranks: PackedInt32Array = _ranks_asc[c]
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(ranks.size() + _picked[c].size())
	var n: int = ranks.size()
	for i: int in n:
		out[i] = layout.tree_by_rank[ranks[n - 1 - i]]
	for j: int in _picked[c].size():
		out[n + j] = _picked[c][j]
	return out


## Rodet einen einzelnen Baum (Klick). Gibt den betroffenen Chunk zurück
## (dessen MultiMesh-Puffer neu geschrieben werden muss) oder -1.
func clear_tree(id: int) -> int:
	if id < 0 or id >= layout.tree_count or is_cleared(id):
		return -1
	var c: int = layout.chunk_of[id]
	var ranks: PackedInt32Array = _ranks_asc[c]
	var idx: int = ranks.bsearch(layout.rank[id], true)
	assert(idx < ranks.size() and ranks[idx] == layout.rank[id])
	ranks.remove_at(idx)
	_ranks_asc[c] = ranks
	var picked: PackedInt32Array = _picked[c]
	picked.append(id)
	_picked[c] = picked
	_manual[id] = 1
	_manual_count += 1
	return c


## Setzt alle Klick-Rodungen zurück. Gibt die betroffenen Chunks zurück.
func reset_manual() -> PackedInt32Array:
	var touched: PackedInt32Array = PackedInt32Array()
	for c: int in layout.chunk_count():
		if _picked[c].is_empty():
			continue
		var ranks: PackedInt32Array = _ranks_asc[c]
		for id: int in _picked[c]:
			ranks.append(layout.rank[id])
			_manual[id] = 0
		ranks.sort()
		_ranks_asc[c] = ranks
		_picked[c] = PackedInt32Array()
		touched.append(c)
	_manual_count = 0
	return touched


## Picking: nächster noch stehender Baum an einem Bodenpunkt, sonst -1.
func pick(point: Vector3) -> int:
	return layout.nearest_tree(point, layout.spacing * 0.75, is_cleared)


## Picking per Strahl: erster noch stehender Baum, dessen Krone der Strahl trifft, sonst -1.
func pick_ray(from: Vector3, dir: Vector3) -> int:
	return layout.ray_tree(
		from,
		dir.normalized(),
		SpikeTreeMeshes.CROWN_CENTER_Y,
		SpikeTreeMeshes.CROWN_RADIUS,
		is_cleared
	)

class_name ForestClearing
extends RefCounted
## Reine Logik: welche Bäume des [ForestLayout] sind gefällt? Gefällt sind genau die
## Bäume mit aktuellem Rang < [member felled_count] (Plan 1.4: sortierte Instanzen, nur
## visible_instance_count ändert sich).
##
## Ein angeklickter Baum, der noch nicht an der Reihe ist, wird per [method promote] mit
## dem nächsten Baum in der Reihenfolge getauscht (Plan 3.4: „Tauschen nur für frei
## angeklickte Bäume in Stufe 1–2“). So fällt beim nächsten ganzen Baum genau er, und die
## Instanzen bleiben sortiert.
##
## Pro Chunk liefern [method tree_order] (stehende zuerst, d. h. Rang absteigend) und
## [method stump_order] (Rang aufsteigend) die Slot-Reihenfolge der MultiMeshes.

var layout: ForestLayout
var felled_count: int = 0
## Aktueller Rang je Baum-ID (startet mit dem Rang des Layouts).
var rank: PackedInt32Array = PackedInt32Array()
## Umkehrung: tree_by_rank[r] = Baum-ID.
var tree_by_rank: PackedInt32Array = PackedInt32Array()
## Pro Chunk: aktuelle Ränge der Bäume, aufsteigend.
var _ranks_asc: Array[PackedInt32Array] = []
## Pro (Chunk, Baumart): aktuelle Ränge aufsteigend (ein MultiMesh je Art und Chunk).
var _group_ranks_asc: Array[PackedInt32Array] = []


func _init(p_layout: ForestLayout) -> void:
	layout = p_layout
	rank = layout.rank.duplicate()
	tree_by_rank = layout.tree_by_rank.duplicate()
	_ranks_asc.clear()
	for c: int in layout.chunk_count():
		var ranks: PackedInt32Array = PackedInt32Array()
		for id: int in layout.chunk_trees[c]:
			ranks.append(rank[id])
		ranks.sort()
		_ranks_asc.append(ranks)
	_group_ranks_asc.clear()
	for _g: int in layout.chunk_count() * layout.variant_count:
		_group_ranks_asc.append(PackedInt32Array())
	for id: int in layout.tree_count:
		_group_ranks_asc[_group(id)].append(rank[id])
	for g: int in _group_ranks_asc.size():
		_group_ranks_asc[g].sort()


## Setzt die Zahl gefällter Bäume (begrenzt auf 0..tree_count). true bei Änderung.
func set_felled(n: int) -> bool:
	var v: int = clampi(n, 0, layout.tree_count)
	if v == felled_count:
		return false
	felled_count = v
	return true


func is_standing(id: int) -> bool:
	return id >= 0 and id < layout.tree_count and rank[id] >= felled_count


func standing_count() -> int:
	return layout.tree_count - felled_count


## Macht den stehenden Baum [param id] zum nächsten, der fällt (Tausch mit dem Baum auf
## Rang felled_count). Gibt die Chunks zurück, deren Puffer neu geschrieben werden müssen
## (leer, wenn nichts zu tun war).
func promote(id: int) -> PackedInt32Array:
	var touched: PackedInt32Array = PackedInt32Array()
	if not is_standing(id) or felled_count >= layout.tree_count:
		return touched
	var r_old: int = rank[id]
	var r_new: int = felled_count
	if r_old == r_new:
		return touched
	var other: int = tree_by_rank[r_new]
	rank[id] = r_new
	rank[other] = r_old
	tree_by_rank[r_new] = id
	tree_by_rank[r_old] = other
	var c_id: int = layout.chunk_of[id]
	var c_other: int = layout.chunk_of[other]
	_replace_rank(c_id, r_old, r_new)
	_replace_rank(c_other, r_new, r_old)
	_replace_in(_group_ranks_asc, _group(id), r_old, r_new)
	_replace_in(_group_ranks_asc, _group(other), r_new, r_old)
	touched.append(c_id)
	if c_other != c_id:
		touched.append(c_other)
	return touched


## Der Baum, der als nächster fällt (-1, wenn alle gefällt sind).
func next_tree() -> int:
	if felled_count >= layout.tree_count:
		return -1
	return tree_by_rank[felled_count]


## Stehende Bäume im Chunk (= visible_instance_count des Baum-MultiMeshes).
func visible_trees(c: int) -> int:
	var ranks: PackedInt32Array = _ranks_asc[c]
	return ranks.size() - ranks.bsearch(felled_count, true)


## Gefällte Bäume im Chunk (= visible_instance_count des Stumpf-MultiMeshes).
func visible_stumps(c: int) -> int:
	return _ranks_asc[c].bsearch(felled_count, true)


## Baum-IDs im Chunk, Rang absteigend (stehende vorne).
func tree_order(c: int) -> PackedInt32Array:
	var ranks: PackedInt32Array = _ranks_asc[c]
	var n: int = ranks.size()
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(n)
	for i: int in n:
		out[i] = tree_by_rank[ranks[n - 1 - i]]
	return out


## Baum-IDs im Chunk, Rang aufsteigend (gefällte vorne).
func stump_order(c: int) -> PackedInt32Array:
	var ranks: PackedInt32Array = _ranks_asc[c]
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(ranks.size())
	for i: int in ranks.size():
		out[i] = tree_by_rank[ranks[i]]
	return out


## Stehende Bäume einer Baumart im Chunk.
func visible_in_group(c: int, variant: int) -> int:
	var ranks: PackedInt32Array = _group_ranks_asc[c * layout.variant_count + variant]
	return ranks.size() - ranks.bsearch(felled_count, true)


## Baum-IDs einer Baumart im Chunk, Rang absteigend (stehende vorne).
func group_order(c: int, variant: int) -> PackedInt32Array:
	var ranks: PackedInt32Array = _group_ranks_asc[c * layout.variant_count + variant]
	var n: int = ranks.size()
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(n)
	for i: int in n:
		out[i] = tree_by_rank[ranks[n - 1 - i]]
	return out


func _group(id: int) -> int:
	return layout.chunk_of[id] * layout.variant_count + layout.variants[id]


func _replace_rank(c: int, old_rank: int, new_rank: int) -> void:
	_replace_in(_ranks_asc, c, old_rank, new_rank)


static func _replace_in(
	lists: Array[PackedInt32Array], i: int, old_rank: int, new_rank: int
) -> void:
	var ranks: PackedInt32Array = lists[i]
	var idx: int = ranks.bsearch(old_rank, true)
	if idx < ranks.size() and ranks[idx] == old_rank:
		ranks.remove_at(idx)
	ranks.insert(ranks.bsearch(new_rank, true), new_rank)
	lists[i] = ranks

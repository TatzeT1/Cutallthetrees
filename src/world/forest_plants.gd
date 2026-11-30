class_name ForestPlants
extends RefCounted
## Hilfen des [ForestStreamer] (ausgelagert, gdlint: höchstens 1.000 Zeilen je Datei): die
## Nachwuchs-Schicht eines Chunks (M5.5b Teil 3, [Concession]) und die Liste der eben an der
## Front gefallenen Bäume (Aufprall-Geräusch der Fall-Welle). Greift auf den Zustand des
## Streamers zu, hält selbst keinen.


## Relative Ränge (zur Start-Lichtung) der Bäume [param ids] eines Chunks.
static func plant_ranks(
	s: ForestStreamer, d: ForestCells.ChunkData, ids: PackedInt32Array
) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	out.resize(ids.size())
	for j: int in ids.size():
		out[j] = d.ranks[ids[j]] - s.cells.start_trees
	return out


## Nachwuchs-Schicht ohne von Hand gefällte und von Crews gehaltene ([param held]) Bäume neu
## schreiben.
static func rewrite(
	s: ForestStreamer, view: ForestStreamer.ChunkView, held: Dictionary[int, bool]
) -> void:
	if s.conc == null:
		return
	var b: ForestChunkBuilder.Built = view.built
	var d: ForestCells.ChunkData = b.data
	var cx: float = ForestCells.chunk_center_x(view.key)
	var cz: float = ForestCells.chunk_center_z(view.key)
	var kept: PackedInt32Array = PackedInt32Array()
	for i: int in b.plant_ids:
		if held.has(i) or s.hand.is_felled(d.keys[i], cx + d.local[i].x, cz + d.local[i].z):
			continue
		kept.append(i)
	var buf: PackedFloat32Array = b.plant_buf
	if kept.size() != b.plant_ids.size():
		buf = s._builder.plant_buffer(d, kept)
	s._fill(view.plant_mid, buf)
	s._fill(view.plant_far, buf)
	view.plant_asc = plant_ranks(s, d, kept)


## Bäume, deren Rang zwischen [param f0] und [param f1] liegt, sind eben gefallen: in die Liste
## des Streamers (nächste zuerst, höchstens [constant ForestStreamer.FELLED_MEMORY]).
static func note_fresh(s: ForestStreamer, f0: float, f1: float) -> void:
	if f1 - f0 > ForestStreamer.JUMP_TREES:
		# Sprung (Laden, Offline, Debug): keine Animation.
		return
	var found: Array[ForestCells.TreeInfo] = []
	var dist: Dictionary[int, float] = {}
	for view: ForestStreamer.ChunkView in s._views.values():
		var d: ForestCells.ChunkData = view.built.data
		if d.count == 0 or d.ranks[d.count - 1] >= f1 or d.ranks[0] < f0:
			continue
		var hi: int = ForestCells.ChunkData._count_at_least(d.ranks, f0)
		var lo: int = ForestCells.ChunkData._count_at_least(d.ranks, f1)
		for i: int in range(lo, hi):
			var t: ForestCells.TreeInfo = s.cells.tree_at(
				ForestCells.key_gx(d.keys[i]), ForestCells.key_gz(d.keys[i])
			)
			if t == null or s.hand.is_felled(t.key(), t.wx, t.wz):
				continue
			found.append(t)
			dist[t.key()] = (
				(t.wx - s._cam_wx) * (t.wx - s._cam_wx) + (t.wz - s._cam_wz) * (t.wz - s._cam_wz)
			)
	found.sort_custom(
		func(a: ForestCells.TreeInfo, b: ForestCells.TreeInfo) -> bool:
			return dist[a.key()] < dist[b.key()]
	)
	s._fresh.append_array(found.slice(0, ForestStreamer.FELLED_MEMORY))
	if s._fresh.size() > ForestStreamer.FELLED_MEMORY:
		s._fresh = s._fresh.slice(0, ForestStreamer.FELLED_MEMORY)

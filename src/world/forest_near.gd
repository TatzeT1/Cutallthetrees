class_name ForestNear
extends RefCounted
## Puffer der Nah-Modelle für den [ForestStreamer] (aus ihm ausgelagert, M5.5-Fix-Runde, damit
## die Datei unter der gdlint-Grenze bleibt): Die vom Streamer gewählten stehenden Bäume im
## Nah-Radius kommen je Baumart in drei MultiMeshes – innen mit Schatten, außen ohne, dazu
## Schatten-Stellvertreter aus dem Mittel-Modell. Nach Rang absteigend (Fall-Welle).


## Füllt alle Nah-MultiMeshes des Streamers [param s] mit den gewählten Bäumen
## [param picked] (Index, Chunk x, Chunk z) um die Kamera [param eye] (lokal).
static func fill_all(s: ForestStreamer, eye: Vector3, picked: Array[Vector3i]) -> void:
	var s2: float = ForestStreamer.NEAR_SHADOW_RADIUS * ForestStreamer.NEAR_SHADOW_RADIUS
	var nr: float = s.near_radius
	var box: AABB = AABB(
		eye - Vector3(nr + 8.0, s._cam_h + 60.0, nr + 8.0),
		Vector3(2.0 * nr + 16.0, s._cam_h + 160.0, 2.0 * nr + 16.0)
	)
	for v: int in s._near.size():
		var inner_ids: Array[Vector3i] = []
		var outer_ids: Array[Vector3i] = []
		for p: Vector3i in picked:
			var view: ForestStreamer.ChunkView = s._views[Vector2i(p.y, p.z)]
			var d: ForestCells.ChunkData = view.built.data
			if d.variants[p.x] != v:
				continue
			var local: Vector3 = view.mids[0].position + d.local[p.x]
			if Vector2(local.x - eye.x, local.z - eye.z).length_squared() <= s2:
				inner_ids.append(p)
			else:
				outer_ids.append(p)
		_fill(s, s._near[v], inner_ids, box)
		_fill(s, s._near_outer[v], outer_ids, box)
		_fill(s, s._near_proxy[v], outer_ids, box)


static func _fill(
	s: ForestStreamer, mmi: MultiMeshInstance3D, ids: Array[Vector3i], box: AABB
) -> void:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ForestStreamer.NEAR_CAPACITY * ForestStreamer.FLOATS_T)
	var o: int = 0
	# Nach Rang absteigend, damit die Fall-Welle die Listenplätze nutzen kann.
	var sorted: Array[Vector3i] = ids.duplicate()
	var views: Dictionary[Vector2i, ForestStreamer.ChunkView] = s._views
	var rk: Callable = func(p: Vector3i) -> float:
		return views[Vector2i(p.y, p.z)].built.data.ranks[p.x]
	sorted.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return rk.call(a) > rk.call(b))
	var ranks: PackedFloat64Array = PackedFloat64Array()
	for p: Vector3i in sorted:
		var view: ForestStreamer.ChunkView = views[Vector2i(p.y, p.z)]
		var d: ForestCells.ChunkData = view.built.data
		var i: int = p.x
		var sc: float = d.scales[i]
		var b: Basis = Basis(Vector3.UP, d.yaws[i]).scaled(Vector3(sc, sc * d.stretches[i], sc))
		ForestRenderer.put(buf, o, b, view.mids[0].position + d.local[i], s._builder.tint(d, i))
		buf[o + 19] = FallWave.instance_value(ranks.size())
		ranks.append(d.ranks[i])
		o += ForestStreamer.FLOATS_T
	s._near_ranks[mmi] = ranks
	mmi.multimesh.buffer = buf
	mmi.multimesh.visible_instance_count = ids.size()
	mmi.visible = not ids.is_empty()
	mmi.custom_aabb = box

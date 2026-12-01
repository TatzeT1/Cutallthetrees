class_name ForestWave
extends RefCounted
## Fall-Welle der Einzelbäume (M5.5 Teil 4, Konzept 5.3) für den [ForestStreamer]: setzt je
## MultiMesh die Shader-Werte ([method FallWave.params], [method AssetMeshes.apply_fall]),
## solange darin ein Baum fällt, und setzt sie danach einmal zurück. Kein Zustand außer dem
## Merker [member ForestChunkView.wave_on] je Chunk.


## Alle geladenen Chunks [param views] und Nah-MultiMeshes ([param near_ranks]: MultiMesh ->
## Ränge absteigend) des Streamers [param s] bei „gefällt“ [param f_disp].
static func update(
	s: ForestStreamer,
	views: Array,
	near_ranks: Dictionary[MultiMeshInstance3D, PackedFloat64Array],
	f_disp: float
) -> void:
	var w: float = s.fall_window
	for view: ForestChunkView in views:
		var on: bool = false
		if w > 0.0:
			for fr: PackedFloat64Array in view.far_ranks:
				on = on or FallWave.has_falling(fr, f_disp, w)
		if not on and not view.wave_on:
			continue
		view.wave_on = on
		var style: float = float(style_at(s, view.key))
		for v: int in view.mids.size():
			apply(view.mids[v], view.mid_ranks[v], f_disp, w, style, on)
	for g: ForestFar.Group in s.far.groups.values():
		update_group(s, g, f_disp)
	var style_n: float = float(s.wave_style if s.wave_style == FallWave.Style.DUST else 0)
	for mmi: MultiMeshInstance3D in near_ranks.keys():
		apply(mmi, near_ranks[mmi], f_disp, w, style_n, w > 0.0)


## Fern-Gruppe: Welle nur im Fern-Modus (sonst zeigen die Chunks Mittel-Modelle).
static func update_group(s: ForestStreamer, g: ForestFar.Group, f_disp: float) -> void:
	var w: float = s.fall_window
	var on: bool = false
	if w > 0.0 and g.far_mode and g.built:
		for fr: PackedFloat64Array in g.ranks:
			on = on or FallWave.has_falling(fr, f_disp, w)
	if not on and not g.wave_on:
		return
	g.wave_on = on
	var style: float = float(style_at_pos(s, ForestFar.center_x(g.key), ForestFar.center_z(g.key)))
	for v: int in g.fars.size():
		apply(g.fars[v], g.ranks[v], f_disp, w, style, on)


## Shader-Werte eines MultiMeshes (Liste [param desc], absteigend).
static func apply(
	mmi: MultiMeshInstance3D, desc: PackedFloat64Array, f: float, w: float, style: float, on: bool
) -> void:
	var p: Vector2 = FallWave.params(desc, f, w) if on else Vector2.ZERO
	AssetMeshes.apply_fall(mmi, Vector4(p.x, p.y, style, 0.0))


## Welle eines Chunks abschalten (Entladen).
static func reset(view: ForestChunkView) -> void:
	for mmi: MultiMeshInstance3D in view.mids:
		AssetMeshes.apply_fall(mmi, Vector4.ZERO)


## Welle einer Fern-Gruppe abschalten (Freigabe).
static func reset_group(g: ForestFar.Group) -> void:
	for mmi: MultiMeshInstance3D in g.fars:
		AssetMeshes.apply_fall(mmi, Vector4.ZERO)


## Darstellung der Welle im Chunk [param key]: Nanobot-Zerfall überall im Finale, Verkohlen
## im Umkreis [constant ForestStreamer.CHAR_RADIUS] einer Brandrodungs-Stelle, sonst Kippen.
static func style_at(s: ForestStreamer, key: Vector2i) -> int:
	return style_at_pos(s, ForestCells.chunk_center_x(key), ForestCells.chunk_center_z(key))


## Wie [method style_at] für eine Weltposition.
static func style_at_pos(s: ForestStreamer, x: float, z: float) -> int:
	if s.wave_style == FallWave.Style.DUST:
		return FallWave.Style.DUST
	if s.char_sites.is_empty():
		return FallWave.Style.TILT
	var c: Vector2 = Vector2(x, z)
	for site: Vector2 in s.char_sites:
		if c.distance_to(site) < ForestStreamer.CHAR_RADIUS:
			return FallWave.Style.CHAR
	return FallWave.Style.TILT

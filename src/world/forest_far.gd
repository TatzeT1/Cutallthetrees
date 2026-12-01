class_name ForestFar
extends RefCounted
## Fern-Bäume in gröberen Kacheln (M5.12 Punkt 4, Draw-Call-Budget zu Fuß): Statt je Chunk und
## Baumart ein MultiMesh zeichnet der [ForestStreamer] jenseits von [constant
## SWITCH_DISTANCE] je [constant GROUP_CHUNKS]² Chunks ein MultiMesh je Baumart
## (Fern-Gruppe, vier Mal weniger Draws). Die Instanzen der Mitglieder werden nach Rang
## zusammengeführt, die Rodung bleibt ein Präfix ([member ForestChunkView.far_bufs]).
##
## - Mittel- und Fern-Modell wechseln je Gruppe nach dem Abstand ihrer Mitte (mit Hysterese),
##   nicht je Chunk per visibility_range: So gibt es weder Lücken noch Doppel-Zeichnen.
## - Fern-Daten werden nur für Gruppen im Fern-Modus neu gebaut (höchstens
##   [constant REBUILDS_PER_FRAME] je Bild); eine veraltete Gruppe wird beim Wechsel sofort
##   aktualisiert. Fällen oder Crew-Reservierungen in fernen Chunks markieren nur die Gruppe.

const GROUP_CHUNKS: int = 2
const FLOATS_T: int = ForestStreamer.FLOATS_T
## Umschalt-Abstand (m, Gruppen-Mitte) und Hysterese.
## 80 m statt 110 m: weniger Mittel-Draws; das Fern-Modell (46 Dreiecke) trägt dieselbe Silhouette.
const SWITCH_DISTANCE: float = 80.0
const SWITCH_HYSTERESIS: float = 8.0
const REBUILDS_PER_FRAME: int = 2
const REBUILD_BUDGET_US: int = 2500

var groups: Dictionary[Vector2i, Group] = {}
## Statistik für Tests und Benchmark.
var rebuilds: int = 0
var rebuild_ms: float = 0.0
var _s: ForestStreamer
var _free: Array[Group] = []


## Eine Fern-Gruppe: Knoten je Baumart und für den Nachwuchs.
class Group:
	extends RefCounted
	var key: Vector2i = Vector2i.ZERO
	var fars: Array[MultiMeshInstance3D] = []
	var ranks: Array[PackedFloat64Array] = []
	var plant: MultiMeshInstance3D
	var plant_asc: PackedFloat64Array = PackedFloat64Array()
	## true: Fern-Modell statt der Mittel-Modelle der Mitglieder.
	var far_mode: bool = false
	## Mitglieder haben sich geändert, die Knoten zeigen einen älteren Stand.
	var dirty: bool = true
	## Die Knoten zeigen einen Stand (mindestens einmal gebaut).
	var built: bool = false
	var wave_on: bool = false
	var y_min: float = 0.0
	var y_max: float = 0.0

	func all_nodes() -> Array[MultiMeshInstance3D]:
		var out: Array[MultiMeshInstance3D] = []
		out.append_array(fars)
		out.append(plant)
		return out


## Zusammengeführte Puffer (Ergebnis von [method merge]).
class Merged:
	extends RefCounted
	var buf: PackedFloat32Array = PackedFloat32Array()
	var ranks: PackedFloat64Array = PackedFloat64Array()


func _init(streamer: ForestStreamer) -> void:
	_s = streamer


static func group_key(chunk: Vector2i) -> Vector2i:
	return Vector2i(floori(chunk.x / float(GROUP_CHUNKS)), floori(chunk.y / float(GROUP_CHUNKS)))


## Weltkoordinate der Gruppen-Mitte (gemeinsame Ecke der Mitglieder).
static func center_x(gk: Vector2i) -> float:
	return (gk.x + 0.5) * GROUP_CHUNKS * ForestCells.CHUNK_SIZE


static func center_z(gk: Vector2i) -> float:
	return (gk.y + 0.5) * GROUP_CHUNKS * ForestCells.CHUNK_SIZE


## Führt Instanz-Puffer mehrerer Chunks nach Rang zusammen ([param desc]: absteigend, sonst
## aufsteigend); [param ox]/[param oz] verschieben die Mitglieder zur Gruppen-Mitte;
## [param reindex] schreibt den Listenplatz der Fall-Welle neu (Custom.a).
static func merge(
	bufs: Array[PackedFloat32Array],
	ranks: Array[PackedFloat64Array],
	ox: PackedFloat32Array,
	oz: PackedFloat32Array,
	desc: bool,
	reindex: bool
) -> Merged:
	var m: Merged = Merged.new()
	var n: int = ranks.size()
	var total: int = 0
	for r: PackedFloat64Array in ranks:
		total += r.size()
	m.ranks.resize(total)
	var out: PackedFloat32Array = PackedFloat32Array()
	var head: PackedInt32Array = PackedInt32Array()
	head.resize(n)
	for j: int in total:
		var best: int = -1
		var br: float = 0.0
		for q: int in n:
			var h: int = head[q]
			if h >= ranks[q].size():
				continue
			var r: float = ranks[q][h]
			if best < 0 or (r > br if desc else r < br):
				best = q
				br = r
		var so: int = head[best] * FLOATS_T
		head[best] += 1
		var item: PackedFloat32Array = bufs[best].slice(so, so + FLOATS_T)
		item[3] += ox[best]
		item[11] += oz[best]
		if reindex:
			item[19] = FallWave.instance_value(j)
		out.append_array(item)
		m.ranks[j] = br
	m.buf = out
	return m


# --- Gruppen ----------------------------------------------------------------------------


## Gruppe zu [param chunk] (legt sie an) mit dem Modus, den ihr Abstand verlangt.
func group_of(chunk: Vector2i) -> Group:
	var gk: Vector2i = group_key(chunk)
	if groups.has(gk):
		return groups[gk]
	var g: Group = _free.pop_back() if not _free.is_empty() else _new_group()
	g.key = gk
	g.dirty = true
	g.built = false
	g.far_mode = _wants_far(g, false)
	groups[gk] = g
	_place(g)
	return g


## Ein Mitglied hat sich geändert (geladen, entladen, neu geschrieben).
func mark(chunk: Vector2i) -> void:
	group_of(chunk).dirty = true


func _new_group() -> Group:
	var g: Group = Group.new()
	var pre: String = "F%d_" % (groups.size() + _free.size())
	var box: AABB = _s._chunk_aabb()
	for v: int in _s._far_meshes.size():
		var f: MultiMeshInstance3D = _s._make_mmi(pre + "Far%d" % v, _s._far_meshes[v], box)
		var fr: float = (
			_s.map.tree_variants[v].far_range if v < _s.map.tree_variants.size() else 0.0
		)
		f.visibility_range_end = fr if fr > 0.0 else ForestStreamer.FAR_RANGE
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		g.fars.append(f)
		g.ranks.append(PackedFloat64Array())
	g.plant = _s._make_mmi(pre + "PlantFar", _s._plant_far_mesh, box)
	g.plant.visibility_range_end = ForestStreamer.FAR_RANGE
	g.plant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.plant.material_override = AssetMeshes.plant_material(
		_s._plant_far_mesh.surface_get_material(0)
	)
	g.plant.visible = false
	return g


func _distance(g: Group) -> float:
	var dx: float = center_x(g.key) - _s._cam_wx
	var dz: float = center_z(g.key) - _s._cam_wz
	return sqrt(dx * dx + dz * dz + _s._cam_h * _s._cam_h)


func _wants_far(g: Group, hysteresis: bool) -> bool:
	if not _s.lod_enabled:
		return false
	var h: float = SWITCH_HYSTERESIS if hysteresis else 0.0
	return _distance(g) > SWITCH_DISTANCE + (-h if g.far_mode else h)


func _place(g: Group) -> void:
	var pos: Vector3 = _s.origin.to_local(center_x(g.key), 0.0, center_z(g.key))
	for mmi: MultiMeshInstance3D in g.all_nodes():
		mmi.position = pos


## Render-Ursprung verlagert.
func shift_origin() -> void:
	for g: Group in groups.values():
		_place(g)


## Pro Bild: Modi prüfen, Mitglieder umschalten, veraltete Fern-Gruppen neu bauen.
func process() -> void:
	var budget: int = REBUILDS_PER_FRAME
	var t0: int = Time.get_ticks_usec()
	for gk: Vector2i in groups.keys():
		var g: Group = groups[gk]
		if _members(g).is_empty():
			_release(g)
			continue
		var want: bool = _wants_far(g, true)
		if want != g.far_mode:
			if want and g.dirty and g.built:
				_rebuild(g)
			set_mode(g, want)
		if g.far_mode and g.dirty and budget > 0:
			_rebuild(g)
			budget -= 1
			# Zeitbudget (Perf-Runde): ein Neubau kostet bis zu 10 ms, zwei in einem Bild ein
			# Standbild; der zweite folgt im nächsten Bild.
			if Time.get_ticks_usec() - t0 > REBUILD_BUDGET_US:
				budget = 0


## Alle veralteten Fern-Gruppen sofort bauen (Start, Teleport, Tests).
func flush() -> void:
	for gk: Vector2i in groups.keys():
		var g: Group = groups[gk]
		if _members(g).is_empty():
			_release(g)
			continue
		set_mode(g, _wants_far(g, false))
		if g.far_mode and g.dirty:
			_rebuild(g)


func set_mode(g: Group, far: bool) -> void:
	g.far_mode = far
	for key: Vector2i in _members(g):
		var view: ForestChunkView = _s._views[key]
		view.use_mid = not far
		ForestDebris.update_mids(_s, view)
	update_counts(g)


## Modus aller Gruppen neu bestimmen (Fern-Modell an/aus).
func refresh_modes() -> void:
	for g: Group in groups.values():
		set_mode(g, _wants_far(g, false))


func _members(g: Group) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dz: int in GROUP_CHUNKS:
		for dx: int in GROUP_CHUNKS:
			var k: Vector2i = Vector2i(g.key.x * GROUP_CHUNKS + dx, g.key.y * GROUP_CHUNKS + dz)
			if _s._views.has(k):
				out.append(k)
	return out


func _release(g: Group) -> void:
	for mmi: MultiMeshInstance3D in g.all_nodes():
		mmi.visible = false
		mmi.multimesh.visible_instance_count = 0
	if g.wave_on:
		ForestWave.reset_group(g)
		g.wave_on = false
	g.built = false
	g.dirty = true
	groups.erase(g.key)
	_free.append(g)


func _rebuild(g: Group) -> void:
	var t0: int = Time.get_ticks_usec()
	var keys: Array[Vector2i] = _members(g)
	var ox: PackedFloat32Array = PackedFloat32Array()
	var oz: PackedFloat32Array = PackedFloat32Array()
	g.y_min = INF
	g.y_max = -INF
	for key: Vector2i in keys:
		ox.append(ForestCells.chunk_center_x(key) - center_x(g.key))
		oz.append(ForestCells.chunk_center_z(key) - center_z(g.key))
		var d: ForestCells.ChunkData = _s._views[key].built.data
		g.y_min = minf(g.y_min, d.y_min)
		g.y_max = maxf(g.y_max, d.y_max)
	for v: int in g.fars.size():
		var bufs: Array[PackedFloat32Array] = []
		var ranks: Array[PackedFloat64Array] = []
		for key: Vector2i in keys:
			var view: ForestChunkView = _s._views[key]
			bufs.append(view.far_bufs[v])
			ranks.append(view.far_ranks[v])
		var m: Merged = merge(bufs, ranks, ox, oz, true, true)
		g.ranks[v] = m.ranks
		_s._fill(g.fars[v], m.buf)
	var pb: Array[PackedFloat32Array] = []
	var pr: Array[PackedFloat64Array] = []
	for key: Vector2i in keys:
		var view: ForestChunkView = _s._views[key]
		pb.append(view.plant_buf)
		pr.append(view.plant_asc)
	var pm: Merged = merge(pb, pr, ox, oz, false, false)
	g.plant_asc = pm.ranks
	_s._fill(g.plant, pm.buf)
	_fit_aabb(g)
	_place(g)
	g.dirty = false
	g.built = true
	update_counts(g)
	rebuilds += 1
	rebuild_ms += (Time.get_ticks_usec() - t0) / 1000.0


func _fit_aabb(g: Group) -> void:
	var tall: AABB = _s._chunk_aabb()
	var half: float = ForestCells.CHUNK_SIZE * GROUP_CHUNKS * 0.5 + ForestStreamer.CROWN_MARGIN
	var lo: float = g.y_min - 2.0
	tall.position = Vector3(-half, lo, -half)
	tall.size = Vector3(2.0 * half, tall.size.y + g.y_max - lo, 2.0 * half)
	for mmi: MultiMeshInstance3D in g.all_nodes():
		ForestStreamer._set_aabb(mmi, tall)


## Sichtbare Anzahlen aus den Schwellen des Streamers (wie [method ForestDebris.update_counts]).
func update_counts(g: Group) -> void:
	var fc: float = minf(_s.count_eff, _s.felled_eff)
	var show: bool = g.far_mode and g.built and _s.lod_enabled
	for v: int in g.fars.size():
		var n: int = ForestCells.ChunkData._count_at_least(g.ranks[v], fc)
		var mm: MultiMesh = g.fars[v].multimesh
		mm.visible_instance_count = mini(n, mm.instance_count)
		g.fars[v].visible = n > 0 and show
	ForestDebris.update_plant_node(_s, g.plant, g.plant_asc, show)


func update_all_counts() -> void:
	for g: Group in groups.values():
		update_counts(g)

class_name PlantationView
extends Node3D
## Plantage in der Welt (M5.10 B5, `docs/FORTSCHRITT.md` 7.3): die Lose aus `progress.plantation`
## ([Plantation]) als Reihen aus Jungbäumen auf dem 4-m-Raster der Chunks. Drei MultiMeshes nach
## Abstand (Nah-, Mittel- und Fern-Modell von `tree_young`), der Wuchs 4/12/20 min läuft im
## Shader aus der Pflanzzeit ([method AssetMeshes.grow_material]); gebaut wird nur, wenn sich
## Lose oder Standort ändern. Lose von Gärtnern, Raupen und Trupps ohne Ort ([constant
## Plantation.AGG_CX]) liegen auf Kahlflächen-Chunks ([PlantLayout]).
##
## Nur Darstellung: liest den Spielstand, schreibt nichts.

## Entfernungen (m) der Modellstufen und Höchstzahl Bäume je Stufe.
const NEAR_M: float = 70.0
const MID_M: float = 170.0
const FAR_M: float = 420.0
const CAP_NEAR: int = 700
const CAP_MID: int = 2600
const CAP_FAR: int = 9000
## Neu bauen, wenn der Spieler sich so weit (m) bewegt hat.
const MOVE_M: float = 18.0
const FLOATS_T: int = 20

var defs: Defs = null
var pattern: ClearingPattern = null
var start_trees: float = 0.0
var keep_rank: float = 0.0
## Bodenhöhe (Weltmeter x/z) -> y; setzt die Welt (Gelände).
var ground: Callable = Callable()
## Bäume je Stufe im letzten Bau (Tests, Benchmark).
var shown_near: int = 0
var shown_mid: int = 0
var shown_far: int = 0

var _near: MultiMeshInstance3D = null
var _mid: MultiMeshInstance3D = null
var _far: MultiMeshInstance3D = null
var _ring: Array[Vector2i] = []
var _ring_key: String = ""
var _cache: Dictionary[String, Array] = {}
var _sig: String = ""
var _built_at: Vector2 = Vector2(INF, INF)
var _tint: Color = Color.WHITE
var _mats: Array[ShaderMaterial] = []


func build(p_defs: Defs) -> void:
	defs = p_defs
	name = "Plantation"
	var tint_col: Variant = AssetMap.shared().palette.get("plant", Color.WHITE)
	_tint = (tint_col as Color).lightened(0.1)
	_near = _make("PlantNear", "tree_young", true)
	_mid = _make("PlantMid", "tree_young_mid", false)
	_far = _make("PlantFar", "tree_young_far", false)


func setup(p_pattern: ClearingPattern, p_start: float, p_keep: float) -> void:
	pattern = p_pattern
	start_trees = p_start
	keep_rank = p_keep


func _make(node_name: String, role: String, shadow: bool) -> MultiMeshInstance3D:
	var mesh: ArrayMesh = AssetMeshes.mesh_for(role)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0
	mmi.multimesh = mm
	mmi.custom_aabb = AABB(Vector3(-8000.0, -50.0, -8000.0), Vector3(16000.0, 400.0, 16000.0))
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if mesh != null and mesh.get_surface_count() > 0:
		var mat: ShaderMaterial = AssetMeshes.grow_material(mesh.surface_get_material(0))
		mmi.material_override = mat
		_mats.append(mat)
	add_child(mmi)
	mmi.visible = false
	return mmi


## Zahl der Bäume im Bau (alle Stufen).
func shown() -> int:
	return shown_near + shown_mid + shown_far


## Überträgt die Plantage von [param state]; [param c_front] = Frontstand (Weltbäume Ä),
## [param forestry] = Forst-Daten mit den Wuchszeiten dieses Spiels, [param player] = Spieler
## (Weltmeter x/z), [param force] = sofort neu bauen (Screenshots).
func sync(
	state: GameState,
	c_front: float,
	forestry: DefsProgress.ForestryDef,
	player: Vector2,
	force: bool = false
) -> void:
	if defs == null or _near == null or not forestry.enabled:
		return
	var now_s: float = float(state.sim_tick) * Plantation.TICK_S
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("grow_now", now_s)
		m.set_shader_parameter(
			"grow_s", Vector3(forestry.growth_s[0], forestry.growth_s[1], forestry.growth_s[2])
		)
	var plant: Plantation = state.progress.plantation
	var sig: String = "%d|%d|%d" % [plant.lots.size(), plant.planted, plant.harvested]
	if not force and sig == _sig and player.distance_to(_built_at) < MOVE_M:
		return
	_sig = sig
	_built_at = player
	_update_ring(c_front)
	_rebuild(plant, forestry, player)


## Chunks der Plantage (echte Orte) in Los-Reihenfolge, neueste zuletzt, ohne Doppelte.
func lot_chunks(plant: Plantation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for lot_v: Variant in plant.lots:
		var res: Array = PlantLayout.chunk_of(lot_v as Array, _ring)
		if res[0] as bool:
			var c: Vector2i = res[1] as Vector2i
			var at: int = out.find(c)
			if at >= 0:
				out.remove_at(at)
			out.append(c)
	return out


func _update_ring(c_front: float) -> void:
	if pattern == null:
		return
	var r_max: float = pattern.clear_radius(c_front + start_trees)
	var r_min: float = pattern.clear_radius(keep_rank + start_trees)
	var key: String = "%d|%d" % [floori(r_min / 20.0), floori(minf(r_max, 1.0e7) / 20.0)]
	if key == _ring_key:
		return
	_ring_key = key
	_ring = PlantLayout.ring_chunks(r_min, r_max)
	_cache.clear()


func _lot_positions(lot: Array, chunk: Vector2i, forestry: DefsProgress.ForestryDef) -> Array:
	var bits: String = str(lot[4])
	var key: String = "%d,%d|%d|%s" % [chunk.x, chunk.y, lot[2] as int, str(lot[3])]
	if _cache.has(key):
		var c: Array = _cache[key]
		if c[0] == bits:
			return c
	var pos: PackedVector2Array = PackedVector2Array()
	for slot: int in Plantation.SLOTS:
		if Plantation.bits_get(bits, slot):
			pos.append(LogCommands.slot_pos(forestry, chunk.x, chunk.y, slot))
	var out: Array = [bits, pos]
	_cache[key] = out
	return out


func _rebuild(plant: Plantation, forestry: DefsProgress.ForestryDef, player: Vector2) -> void:
	var size: float = ForestCells.CHUNK_SIZE
	var half: float = size * 0.75
	var order: Array[Array] = []
	for lot_v: Variant in plant.lots:
		var lot: Array = lot_v as Array
		var res: Array = PlantLayout.chunk_of(lot, _ring)
		if not (res[0] as bool):
			continue
		var chunk: Vector2i = res[1] as Vector2i
		var centre: Vector2 = Vector2((chunk.x + 0.5) * size, (chunk.y + 0.5) * size)
		var d: float = centre.distance_to(player)
		if d > FAR_M + half:
			continue
		order.append([d, lot, chunk])
	order.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	var bufs: Array[PackedFloat32Array] = [
		PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()
	]
	var counts: Array[int] = [0, 0, 0]
	var caps: Array[int] = [CAP_NEAR, CAP_MID, CAP_FAR]
	for o: Array in order:
		var lot: Array = o[1] as Array
		var chunk: Vector2i = o[2] as Vector2i
		var cached: Array = _lot_positions(lot, chunk, forestry)
		var born: float = float(lot[2] as int) * Plantation.TICK_S
		var pos: PackedVector2Array = cached[1] as PackedVector2Array
		for p: Vector2 in pos:
			var dist: float = p.distance_to(player)
			if dist > FAR_M:
				continue
			var tier: int = 0 if dist <= NEAR_M else (1 if dist <= MID_M else 2)
			if counts[tier] >= caps[tier]:
				continue
			_put(bufs[tier], counts[tier], p, born)
			counts[tier] += 1
	_apply(_near, bufs[0], counts[0])
	_apply(_mid, bufs[1], counts[1])
	_apply(_far, bufs[2], counts[2])
	shown_near = counts[0]
	shown_mid = counts[1]
	shown_far = counts[2]


func _put(buf: PackedFloat32Array, index: int, p: Vector2, born: float) -> void:
	var o: int = index * FLOATS_T
	if buf.size() < o + FLOATS_T:
		buf.resize(maxi(buf.size() * 2, o + FLOATS_T * 64))
	var yaw: float = (
		float(posmod(roundi(p.x * 10.0) * 7919 + roundi(p.y * 10.0) * 104729, 6283)) * 0.001
	)
	var y: float = _ground(p)
	ForestRenderer.put(buf, o, Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y), _tint)
	buf[o + 19] = born


func _ground(p: Vector2) -> float:
	return ground.call(p.x, p.y) as float if ground.is_valid() else 0.0


func _apply(mmi: MultiMeshInstance3D, buf: PackedFloat32Array, n: int) -> void:
	var mm: MultiMesh = mmi.multimesh
	if mm.instance_count != n:
		mm.instance_count = n
	if n > 0:
		buf.resize(n * FLOATS_T)
		mm.buffer = buf
	mm.visible_instance_count = n
	mmi.visible = n > 0

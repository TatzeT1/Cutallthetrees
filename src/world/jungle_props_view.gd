class_name JunglePropsView
extends Node3D
## Darstellung der Dschungel-Deko ([JungleProps], Playtest-Runde 2, Paket W2): je Modell (und
## Detailstufe) ein MultiMesh. Die Sichtweite gilt je Instanz: Alle [constant CHECK_EVERY] s
## schreibt [method follow] nur die Instanzen in Reichweite in den Puffer; Ebenen ohne Instanz sind
## ausgeblendet (kein Draw-Call, keine Dreiecke). Wald-Deko (Riesenbäume, Lianen,
## Bambus) steht nach Rang absteigend, sichtbar sind die Instanzen mit Rang ≥ gefällt
## ([method set_felled_eff]) – wie die Bäume an derselben Stelle.
##
## Instanzen tragen Weltkoordinaten relativ zu (0, 0); [method follow] verschiebt den Knoten mit
## dem Render-Ursprung.

## Ebenen: Modell, Rolle in `asset_map.json`, Sichtweite von/bis (m), Schatten.
const LAYERS: Array[Array] = [
	["karst_needle_15", "jungle_karst_needle_15", 0.0, 650.0, true],
	["karst_needle_25", "jungle_karst_needle_25", 0.0, 650.0, true],
	["karst_needle_40", "jungle_karst_needle_40", 0.0, 650.0, true],
	["karst_needle_15", "jungle_karst_needle_15", 650.0, 3200.0, false],
	["karst_needle_25", "jungle_karst_needle_25", 650.0, 3200.0, false],
	["karst_needle_40", "jungle_karst_needle_40", 650.0, 3200.0, false],
	["rock_boulder_d", "jungle_rock_boulder_d", 0.0, 320.0, false],
	["rock_boulder_e", "jungle_rock_boulder_e", 0.0, 420.0, false],
	["rock_boulder_f", "jungle_rock_boulder_f", 0.0, 520.0, false],
	["termite_mound", "jungle_termite_mound", 0.0, 260.0, false],
	["deadwood_mushrooms", "jungle_deadwood_mushrooms", 0.0, 160.0, false],
	["moss_cushion", "jungle_moss_cushion", 0.0, 120.0, false],
	["kapok_giant", "jungle_kapok_giant", 0.0, 170.0, true],
	["kapok_giant", "jungle_kapok_giant_mid", 170.0, 750.0, false],
	["kapok_giant", "jungle_kapok_giant_far", 750.0, 3600.0, false],
	["liana_curtain_14", "jungle_liana_curtain_14", 0.0, 280.0, false],
	["bamboo_group", "jungle_bamboo_group", 0.0, 260.0, false],
	["toucan_branch", "jungle_toucan_branch", 0.0, 70.0, false],
	["ara_branch", "jungle_ara_branch", 0.0, 70.0, false],
	# M5.13 (Felsbögen, Brücken, Würgefeige, Mangrove, Faultier; [NatureSpots]).
	["rock_arch_a", "jungle_rock_arch_a", 0.0, 260.0, true],
	["rock_arch_a", "jungle_rock_arch_a", 260.0, 1800.0, false],
	["rock_arch_b", "jungle_rock_arch_b", 0.0, 260.0, true],
	["rock_arch_b", "jungle_rock_arch_b", 260.0, 2200.0, false],
	["log_bridge", "jungle_log_bridge", 0.0, 380.0, false],
	["strangler_fig", "jungle_strangler_fig", 0.0, 320.0, false],
	["mangrove_roots", "jungle_mangrove_roots", 0.0, 300.0, false],
	["sloth_hanging", "jungle_sloth_hanging", 0.0, 90.0, false],
]
## Instanzen in Sichtweite höchstens so oft neu schreiben (s).
const CHECK_EVERY: float = 0.25
## Floats je Instanz im Puffer von [method ForestRenderer.put].
const FLOATS: int = 20

var origin: WorldOrigin = WorldOrigin.new()
var data: JungleProps = null
## Je Ebene: Instanz, Indizes der Teile (Wald-Deko: Rang absteigend), Ränge, stehende und
## gezeigte Instanzen.
var _mmis: Array[MultiMeshInstance3D] = []
var _ids: Array[PackedInt32Array] = []
var _ranks: Array[PackedFloat64Array] = []
var _visible_n: PackedInt32Array = PackedInt32Array()
var _shown: PackedInt32Array = PackedInt32Array()
## Laubfarben der Instanzen (wie die Bäume, [member AssetMap.leaf_tints]).
var _tints: Array[Color] = []
var _check_t: float = 0.0


## Baut die Ebenen aus [param p_data]; [param cells] liefert den Rang der Wald-Deko (null: alle
## stehen immer).
func build(p_data: JungleProps, cells: ForestCells, map: AssetMap, p_origin: WorldOrigin) -> void:
	name = "JungleProps"
	data = p_data
	_tints = map.leaf_tints if map != null else []
	origin = p_origin
	for layer: Array in LAYERS:
		var model: String = layer[0]
		var pairs: Array[Vector2] = []
		for i: int in data.props.size():
			var p: JungleProps.Prop = data.props[i]
			if p.model != model:
				continue
			var rk: float = INF
			if p.forest and cells != null:
				rk = cells.rank_at(p.x, p.z)
				if rk < 0.0:
					continue
			pairs.append(Vector2(rk, i))
		pairs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
		var ids: PackedInt32Array = PackedInt32Array()
		var ranks: PackedFloat64Array = PackedFloat64Array()
		for pr: Vector2 in pairs:
			ids.append(int(pr.y))
			ranks.append(pr.x)
		_ids.append(ids)
		_ranks.append(ranks)
		_visible_n.append(ids.size())
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		var from_m: float = layer[2]
		mmi.name = "%s_%d" % [str(layer[1]), roundi(from_m)]
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		# Wie die Baum-Chunks: Farbe (weiß) und Custom (Tönung) je Instanz; ohne Instanzfarben
		# liest der Compatibility-Renderer COLOR nicht als Vertex-Farbe.
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = AssetMeshes.mesh_for(str(layer[1]), map)
		mm.instance_count = 0
		mmi.multimesh = mm
		var shadow: bool = layer[4]
		mmi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		mmi.visible = false
		add_child(mmi)
		_mmis.append(mmi)
		_shown.append(0)
	follow(Vector3.ZERO, p_origin)


## Rodungsstand (wirksam gefällt wie [member ForestStreamer.felled_eff]).
func set_felled_eff(f_eff: float) -> void:
	for l: int in _mmis.size():
		var ranks: PackedFloat64Array = _ranks[l]
		var n: int = 0
		while n < ranks.size() and ranks[n] >= f_eff:
			n += 1
		if n != _visible_n[l]:
			_visible_n[l] = n
			_check_t = 0.0


## Folgt Kamera [param eye] (lokal) und Render-Ursprung; alle [constant CHECK_EVERY] s werden die
## Instanzen in Sichtweite neu geschrieben (außerhalb kostet nichts, kein Draw-Call ohne Instanz).
func follow(eye: Vector3, p_origin: WorldOrigin, delta: float = 1.0) -> void:
	var moved: bool = (
		p_origin != origin or not origin.to_local(0.0, 0.0, 0.0).is_equal_approx(position)
	)
	origin = p_origin
	position = origin.to_local(0.0, 0.0, 0.0)
	_check_t -= delta
	if _check_t > 0.0 and not moved:
		return
	_check_t = CHECK_EVERY
	var eye_w: Vector3 = Vector3(origin.world_x(eye), eye.y, origin.world_z(eye))
	for l: int in _mmis.size():
		_refill(l, eye_w)


## Schreibt die Instanzen der Ebene [param l] in Sichtweite von [param eye_w] (Welt).
func _refill(l: int, eye_w: Vector3) -> void:
	var layer: Array = LAYERS[l]
	var lo: float = layer[2]
	var hi: float = layer[3]
	var ids: PackedInt32Array = _ids[l]
	var buf: PackedFloat32Array = PackedFloat32Array()
	var n: int = 0
	var box_lo: Vector3 = Vector3.INF
	var box_hi: Vector3 = -Vector3.INF
	for k: int in _visible_n[l]:
		var p: JungleProps.Prop = data.props[ids[k]]
		var d: float = Vector3(p.x - eye_w.x, p.y - eye_w.y, p.z - eye_w.z).length()
		if d < lo or d >= hi:
			continue
		var b: Basis = Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * p.scale)
		buf.resize((n + 1) * FLOATS)
		ForestRenderer.put(buf, n * FLOATS, b, Vector3(p.x, p.y, p.z), _tint(ids[k]))
		buf[n * FLOATS + 19] = 0.0
		box_lo = box_lo.min(Vector3(p.x, p.y, p.z))
		box_hi = box_hi.max(Vector3(p.x, p.y, p.z))
		n += 1
	var mmi: MultiMeshInstance3D = _mmis[l]
	_shown[l] = n
	mmi.visible = n > 0
	if n == 0:
		mmi.multimesh.instance_count = 0
		return
	var mm: MultiMesh = mmi.multimesh
	if mm.instance_count != n:
		mm.instance_count = n
	# Teile ragen bis ~55 m hoch (Riesenbaum) und ~20 m zur Seite.
	mm.custom_aabb = AABB(
		box_lo - Vector3(25.0, 5.0, 25.0), box_hi - box_lo + Vector3(50.0, 65.0, 50.0)
	)
	mm.buffer = buf


## Laubfarbe des Teils [param i] (wie die Bäume; Rollen ohne Paletten-Tönung ignorieren sie).
func _tint(i: int) -> Color:
	if _tints.is_empty():
		return Color.WHITE
	return _tints[(i * 7919) % _tints.size()].darkened(0.06)


## Gezeigte Instanzen je Modell (Tests).
func shown_count(model: String) -> int:
	var n: int = 0
	for l: int in _mmis.size():
		if LAYERS[l][0] == model:
			n += _shown[l]
	return n


## Stehende Teile je Modell (Wald-Deko nach dem Rodungsstand; erste Ebene; Tests).
func standing_count(model: String) -> int:
	for l: int in _mmis.size():
		if LAYERS[l][0] == model:
			return _visible_n[l]
	return 0


## Erste Ebene der Rolle [param role] (Tests).
func layer_node(role: String) -> MultiMeshInstance3D:
	for l: int in _mmis.size():
		if LAYERS[l][1] == role:
			return _mmis[l]
	return null

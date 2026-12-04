class_name PileView
extends Node3D
## Polter in der Welt (M5.10 B5, `docs/FORTSCHRITT.md` 6.4): Front-Polter ([LogPiles.front_piles],
## Modell `trees/log_cut`) und Hand-Polter ([member LogPiles.hand_piles], `goods/good_log`) als
## Keil 5-4-3-2-1 aus liegenden Stämmen, Stirnseite zur Straße, je ein MultiMesh. Plantagen-Polter
## sind heller. Leere Polter verschwinden. Das „Rücken“: ein gefällter Stamm rutscht nach 2 s vom
## Stumpf in seinen Platz im Polter.
##
## Nur Darstellung: liest den Spielstand ([method sync]), schreibt nichts zurück. Positionen sind
## Weltmeter relativ zum Wurzelknoten (der Elternknoten sitzt auf dem Render-Ursprung).

const FRONT_MODEL: String = "res://assets/models/trees/log_cut.glb"
const HAND_MODEL: String = "res://assets/models/goods/good_log.glb"
## Polter jenseits dieser Entfernung (m) vom Spieler werden nicht gezeichnet.
const RANGE_M: float = 260.0
## Höchstzahl gezeichneter Stämme je MultiMesh.
const MAX_INSTANCES: int = 2600
## Länge (m) eines Stamms im Polter (Front, Hand) und sein Durchmesser (m).
const FRONT_LEN: float = 4.5
const HAND_LEN: float = 1.8
const FRONT_DIA: float = 0.55
const HAND_DIA: float = 0.42
## Verzögerung (s) bis zum Rücken und Dauer (s) des Rutschens.
const SLIDE_DELAY_S: float = 2.0
const SLIDE_S: float = 1.4
## Plantagenholz ist heller.
const PLANTATION_TINT: Color = Color(1.35, 1.25, 1.05)


## Anpassung eines Stamm-Meshes: lange Achse (X oder Z im Mesh), Maßstab, Sohle und Mitte,
## Soll-Durchmesser (m).
class Fit:
	extends RefCounted
	var axis_x: bool = false
	var len_scale: float = 1.0
	var thick_scale: float = 1.0
	var base_y: float = 0.0
	var centre: Vector2 = Vector2.ZERO
	var dia: float = 0.5

	func setup(mesh: ArrayMesh, length: float, p_dia: float) -> void:
		dia = p_dia
		if mesh == null:
			return
		var bb: AABB = mesh.get_aabb()
		axis_x = bb.size.x > bb.size.z
		var long_side: float = bb.size.x if axis_x else bb.size.z
		var thick: float = maxf(bb.size.y, bb.size.z if axis_x else bb.size.x)
		len_scale = length / maxf(long_side, 0.01)
		thick_scale = p_dia / maxf(thick, 0.01)
		base_y = bb.position.y
		centre = Vector2(bb.position.x + bb.size.x * 0.5, bb.position.z + bb.size.z * 0.5)

	## Drehung und Maßstab für Kurs [param yaw]: die lange Achse zeigt nach (sin yaw, cos yaw).
	func basis_for(yaw: float) -> Basis:
		if axis_x:
			return (
				Basis(Vector3.UP, yaw + PI * 0.5)
				* Basis.from_scale(Vector3(len_scale, thick_scale, thick_scale))
			)
		return (
			Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(thick_scale, thick_scale, len_scale))
		)


static var _front_mesh: ArrayMesh = null
static var _hand_mesh: ArrayMesh = null

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null
var pattern: ClearingPattern = null
var start_trees: float = 0.0
var streamer: ForestStreamer = null
## Sichtbare Polter des letzten [method sync] (alle, nicht nur die nahen): Front und Hand.
var front_sites: Array[PilePlan.Site] = []
var hand_sites: Array[PilePlan.Site] = []
## Warteweg der Abholer, wenn es keinen Polter gibt (B1): vom Händler die nächste Hauptstraße zur
## Front (erster Punkt = Wartestelle an der Front); leer ohne Muster.
var wait_route: PackedVector2Array = PackedVector2Array()

var _front: MultiMeshInstance3D = null
var _hand: MultiMeshInstance3D = null
var _front_fit: Fit = Fit.new()
var _hand_fit: Fit = Fit.new()
var _shown_front: int = 0
var _shown_hand: int = 0
var _prev_counts: Dictionary[int, int] = {}
var _have_prev: bool = false
var _pending: Array[Vector2] = []
## Rutschende Stämme: {pile, from, to, basis, t0, node}.
var _sliders: Array[Dictionary] = []
var _hidden: Dictionary[int, int] = {}
var _last: Array = []
var _clock: float = 0.0
var _player: Vector2 = Vector2.ZERO
var _last_px: float = INF
var _last_pz: float = INF
var _wait_spoke: float = NAN
var _wait_c: float = NAN


## Gemeinsame Meshes (null, wenn das Modell fehlt).
static func front_mesh() -> ArrayMesh:
	if _front_mesh == null and ResourceLoader.exists(FRONT_MODEL):
		_front_mesh = Settlement.merged_mesh(FRONT_MODEL)
	return _front_mesh


static func hand_mesh() -> ArrayMesh:
	if _hand_mesh == null and ResourceLoader.exists(HAND_MODEL):
		_hand_mesh = Settlement.merged_mesh(HAND_MODEL)
	return _hand_mesh


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	name = "Piles"
	_front_fit.setup(front_mesh(), FRONT_LEN, FRONT_DIA)
	_hand_fit.setup(hand_mesh(), HAND_LEN, HAND_DIA)
	_front = _make_mm("FrontPiles", front_mesh())
	_hand = _make_mm("HandPiles", hand_mesh())


## Muster (Straßen, Rodungsradius) und Start-Lichtung für die Front-Polter.
func setup(
	p_pattern: ClearingPattern, p_start_trees: float, p_streamer: ForestStreamer = null
) -> void:
	pattern = p_pattern
	start_trees = p_start_trees
	streamer = p_streamer


## Gefällte Bäume (Weltpunkt x/z) merken: ein Stamm, der gleich danach in einen Polter kommt,
## rutscht von dort zum Polter.
func note_felled(trees: Array[ForestCells.TreeInfo]) -> void:
	for t: ForestCells.TreeInfo in trees:
		_pending.append(Vector2(t.wx, t.wz))
	while _pending.size() > 64:
		_pending.pop_front()


## Gezeichnete Stämme (Tests).
func shown_front() -> int:
	return _shown_front


func shown_hand() -> int:
	return _shown_hand


func sliding() -> int:
	return _sliders.size()


## Überträgt Front- und Hand-Polter aus [param state]; [param conc] rechnet den Frontstand,
## [param player] ist der Spieler (Weltmeter x/z) für die Reichweite.
func sync(state: GameState, conc: Concession, player: Vector2) -> void:
	if defs == null or not defs.progress.haulers.enabled or _front == null:
		return
	_player = player
	_update_rot(state)
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var piles: LogPiles = state.progress.piles
	var c_front: float = conc.world_felled(state.felled) if conc != null else 0.0
	front_sites = PilePlan.front_sites(
		h, pattern, start_trees, c_front, piles.backlog_st, defs.hand_logs.trader
	)
	hand_sites = _hand_sites(piles)
	_update_wait_route(c_front, player)
	_detect_slides()
	var key: Array = [front_sites.size(), hand_sites.size(), _signature()]
	var near: bool = player.distance_to(Vector2(_last_player_x(), _last_player_z())) < 20.0
	if key == _last and near and _sliders.is_empty():
		return
	_last = key
	_stamp_player()
	_fill_front()
	_fill_hand()


## Wartestelle der Abholer: auf der dem Spieler nächsten Hauptstraße an der Front (gleich weit
## wie die Front-Polter), Weg dorthin vom Händler ([method PilePlan.road_route]).
func _update_wait_route(c_front: float, player: Vector2) -> void:
	if pattern == null or pattern.spoke_angles.is_empty():
		wait_route = PackedVector2Array()
		return
	var spoke: float = CrewPlan.nearest_spoke(pattern, player.x, player.y)
	if not wait_route.is_empty() and is_equal_approx(_wait_spoke, spoke) and _wait_c == c_front:
		return
	_wait_spoke = spoke
	_wait_c = c_front
	var rho: float = pattern.clear_radius(c_front + start_trees)
	if is_inf(rho) or rho <= 0.0:
		wait_route = PackedVector2Array()
		return
	var reach: float = rho * PilePlan.FRONT_FRACTION
	var k: int = pattern.spoke_angles.find(spoke)
	if k >= 0 and k < pattern.spoke_len.size():
		reach = minf(reach, pattern.spoke_len[k] - 12.0)
	var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
	var at: Vector2 = dir * reach + Vector2(-dir.y, dir.x) * PilePlan.ROAD_SIDE_M
	wait_route = PilePlan.road_route(at, spoke, reach, defs.hand_logs.trader)


## Verrottungsgrenzen der Stümpfe aus der Front-Zeitleiste an den Streamer.
func _update_rot(state: GameState) -> void:
	if streamer == null:
		return
	var limits: PackedFloat64Array = PilePlan.rot_rank_limits(
		state.progress.front_log, defs.progress.forestry, state.sim_tick
	)
	streamer.set_rot(limits, float(state.sim_tick) * FrontLog.TICK_S)


func _process(delta: float) -> void:
	_clock += delta
	if _sliders.is_empty():
		return
	var done: bool = false
	for i: int in range(_sliders.size() - 1, -1, -1):
		var s: Dictionary = _sliders[i]
		var u: float = (_clock - (s["t0"] as float) - SLIDE_DELAY_S) / SLIDE_S
		var node: MeshInstance3D = s["node"] as MeshInstance3D
		if u <= 0.0:
			node.visible = false
			continue
		node.visible = true
		var e: float = smoothstep(0.0, 1.0, minf(u, 1.0))
		var from: Vector3 = s["from"] as Vector3
		var to: Vector3 = s["to"] as Vector3
		node.position = from.lerp(to, e) + Vector3(0.0, sin(e * PI) * 0.25, 0.0)
		node.basis = s["basis"] as Basis
		if u >= 1.0:
			var id: int = s["pile"] as int
			_hidden[id] = maxi((_hidden.get(id, 0) as int) - 1, 0)
			node.queue_free()
			_sliders.remove_at(i)
			done = true
	if done:
		_last = []
		_fill_hand()


# --- Aufbau -------------------------------------------------------------------------------


func _make_mm(node_name: String, mesh: ArrayMesh) -> MultiMeshInstance3D:
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = MAX_INSTANCES
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	mmi.custom_aabb = AABB(Vector3(-8000.0, -50.0, -8000.0), Vector3(16000.0, 400.0, 16000.0))
	add_child(mmi)
	return mmi


func _last_player_x() -> float:
	return _last_px


func _last_player_z() -> float:
	return _last_pz


func _stamp_player() -> void:
	_last_px = _player.x
	_last_pz = _player.y


func _signature() -> int:
	var sig: int = 17
	for s: PilePlan.Site in front_sites:
		sig = sig * 31 + s.id * 7 + s.count
	for s: PilePlan.Site in hand_sites:
		sig = sig * 31 + s.id * 13 + s.count + roundi(s.x * 3.0) + roundi(s.z * 5.0)
	return sig


func _hand_sites(piles: LogPiles) -> Array[PilePlan.Site]:
	var out: Array[PilePlan.Site] = []
	var trader: Vector2 = defs.hand_logs.trader
	for e: Array in piles.hand_piles:
		var n: int = (e[4] as Array).size()
		if n <= 0:
			continue
		var s: PilePlan.Site = PilePlan.Site.new()
		var pos: Vector2 = LogCommands.pile_pos_of(e)
		s.id = e[0] as int
		s.x = pos.x
		s.z = pos.y
		s.count = n
		s.art = e[3] as String
		var axis: Vector2 = -pos.normalized() if pos.length() > 0.5 else Vector2(0.0, 1.0)
		s.yaw = atan2(axis.x, axis.y)
		s.route = PackedVector2Array([pos, trader])
		out.append(s)
	return out


func _detect_slides() -> void:
	var now: Dictionary[int, int] = {}
	for s: PilePlan.Site in hand_sites:
		now[s.id] = s.count
	if _have_prev:
		for s: PilePlan.Site in hand_sites:
			var grown: int = s.count - (_prev_counts.get(s.id, 0) as int)
			for k: int in mini(grown, 3):
				_start_slide(s, s.count - 1 - k)
	_have_prev = true
	_prev_counts = now


func _start_slide(s: PilePlan.Site, index: int) -> void:
	var best: int = -1
	var best_d: float = 36.0 * 36.0
	for i: int in _pending.size():
		var d: float = _pending[i].distance_squared_to(Vector2(s.x, s.z))
		if d > 0.25 and d < best_d:
			best = i
			best_d = d
	if best < 0:
		return
	var from_w: Vector2 = _pending[best]
	_pending.remove_at(best)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = hand_mesh()
	node.visible = false
	add_child(node)
	var slot: Transform3D = _slot_transform(s, index, s.count, _hand_fit)
	var rot_basis: Basis = slot.basis
	_sliders.append(
		{
			"pile": s.id,
			"from": Vector3(from_w.x, _y(from_w.x, from_w.y) + 0.2, from_w.y),
			"to": slot.origin,
			"basis": rot_basis,
			"t0": _clock,
			"node": node
		}
	)
	_hidden[s.id] = (_hidden.get(s.id, 0) as int) + 1


## Stamm Nummer [param i] von [param n] im Polter [param s]: Transform im Weltraum. Die lange
## Achse der Stämme zeigt zur Straße (Drehung des Polters), der Keil liegt quer dazu.
func _slot_transform(s: PilePlan.Site, i: int, n: int, fit: Fit) -> Transform3D:
	var slot: Vector2 = PilePlan.wedge_slot(i, n)
	var along: Vector2 = Vector2(sin(s.yaw), cos(s.yaw))
	var lateral: Vector2 = Vector2(along.y, -along.x)
	var jit: float = float(posmod(i * 37 + s.id * 11, 9)) * 0.004 - 0.016
	var p: Vector2 = Vector2(s.x, s.z) + lateral * (slot.x * fit.dia + jit)
	var b: Basis = fit.basis_for(s.yaw + jit)
	var ground: float = _y(p.x, p.y) + slot.y * fit.dia
	var at: Vector3 = (
		Vector3(p.x, ground, p.y) + b * Vector3(-fit.centre.x, -fit.base_y, -fit.centre.y)
	)
	return Transform3D(b, at)


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0


func _near(s: PilePlan.Site) -> bool:
	return Vector2(s.x, s.z).distance_squared_to(_player) <= RANGE_M * RANGE_M


func _fill_front() -> void:
	var mm: MultiMesh = _front.multimesh
	var n: int = 0
	for s: PilePlan.Site in front_sites:
		if not _near(s):
			continue
		for i: int in s.count:
			if n >= mm.instance_count:
				break
			mm.set_instance_transform(n, _slot_transform(s, i, s.count, _front_fit))
			mm.set_instance_color(n, Color.WHITE)
			n += 1
	mm.visible_instance_count = n
	_shown_front = n
	_front.visible = n > 0


func _fill_hand() -> void:
	var mm: MultiMesh = _hand.multimesh
	var n: int = 0
	for s: PilePlan.Site in hand_sites:
		if not _near(s):
			continue
		var hid: int = _hidden.get(s.id, 0) as int
		var tint: Color = PLANTATION_TINT if s.art == LogPiles.ART_PLANTATION else Color.WHITE
		for i: int in maxi(s.count - hid, 0):
			if n >= mm.instance_count:
				break
			mm.set_instance_transform(n, _slot_transform(s, i, s.count, _hand_fit))
			mm.set_instance_color(n, tint)
			n += 1
	mm.visible_instance_count = n
	_shown_hand = n
	_hand.visible = n > 0

class_name HandLogView
extends Node3D
## Handholz in der Welt (M5.7 Holzwirtschaft Teil 2, [HandLogs]): liegende Stämme am Stumpf als
## ein MultiMesh (höchstens `world_cap` = 200 Instanzen, ein Draw-Call), der Händlerstand
## (`assets/models/yard/trader_stand.glb`) mit Waage-Animation „weigh“ beim Verkauf und die
## Träger des Abholservices (Belegschaft-Figuren mit Stamm), die liegende Stämme holen.
##
## Liest den Spielstand nur ([method sync]); Kinder tragen Weltkoordinaten relativ zum
## Weltursprung, der Wurzelknoten folgt dem gleitenden Render-Ursprung ([method shift_origin]).

const LOG_MODEL: String = "res://assets/models/goods/good_log.glb"
const TRADER_MODEL: String = "res://assets/models/yard/trader_stand.glb"
## Träger des Abholservices: höchstens so viele Figuren, Laufweg zum Stamm höchstens so weit
## (m), Rückweg mit Stamm (s), Sichtweite (m).
const MAX_CARRIERS: int = 4
const CARRIER_WALK_M: float = 14.0
const CARRIER_RETURN_S: float = 6.0
const CARRIER_RANGE: float = 90.0
## Grundriss des Händlerstands (m, halbe Breite/Tiefe) für die Kollision; Waage-Dauer (s).
const STAND_HALF: Vector2 = Vector2(1.5, 1.0)
## Liegender Stamm: Abstand der Mitte vom Stumpf (m), Grundwert plus Anteil der Größe.
const LAY_GAP: float = 0.35
const LAY_PER_SIZE: float = 0.25
## Halbe Höhe (m) des Stands für den Blickstrahl.
const STAND_HALF_H: float = 1.5

static var _log_mesh: ArrayMesh = null

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null
## Händlerstand (oder null, wenn das Modell fehlt) und sein Ort (Welt-x/z) und Drehung.
var stand: Node3D = null
var trader_at: Vector2 = Vector2.ZERO
var trader_yaw: float = 0.0
## Verkäufe, seit die Ansicht steht (Tests, Screenshots).
var sales: int = 0

var _logs: MultiMeshInstance3D = null
var _scale_log: MeshInstance3D = null
var _carriers: Array[Node3D] = []
## Rückwege: [Startzeit (s), von (Welt x/z), Figur-Index].
var _returns: Array[Array] = []
## Zuletzt gezeigte Stämme (Schlüssel x_cm/z_cm) für die Rückwege.
var _last_keys: Dictionary[int, Vector2] = {}
var _clock: float = 0.0
var _tick_clock: float = 0.0
var _last_tick: int = -1
var _state: GameState = null
var _player_world: Vector2 = Vector2.ZERO


## Gemeinsames Stamm-Mesh (Toon-Materialien, liegt längs Z, Fuß auf y = 0).
static func log_mesh() -> ArrayMesh:
	if _log_mesh == null and ResourceLoader.exists(LOG_MODEL):
		_log_mesh = Settlement.merged_mesh(LOG_MODEL)
	return _log_mesh


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	name = "HandLogs"
	_logs = MultiMeshInstance3D.new()
	_logs.name = "Logs"
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = log_mesh()
	var cap: int = defs.hand_logs.world_cap if defs != null and defs.hand_logs.enabled else 0
	mm.instance_count = maxi(cap, 1)
	mm.visible_instance_count = 0
	_logs.multimesh = mm
	add_child(_logs)
	if defs == null or not defs.hand_logs.enabled:
		return
	trader_at = defs.hand_logs.trader
	# Die Theke zeigt zum Basislager (Startpunkt am Ursprung).
	var d: Vector2 = -trader_at
	trader_yaw = atan2(-d.x, -d.y) if d.length() > 0.1 else 0.0
	if ResourceLoader.exists(TRADER_MODEL):
		stand = (load(TRADER_MODEL) as PackedScene).instantiate() as Node3D
		stand.name = "TraderStand"
		AssetMeshes.toonify(stand)
		stand.position = Vector3(trader_at.x, _y(trader_at.x, trader_at.y), trader_at.y)
		stand.rotation.y = trader_yaw
		add_child(stand)
		var ap: AnimationPlayer = VehicleModels.player_of(stand)
		if ap != null:
			if ap.has_animation("idle"):
				ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
				ap.play("idle")
			ap.animation_finished.connect(_on_anim_finished)
		var load_node: Node3D = stand.find_child("scale_load", true, false) as Node3D
		if load_node != null:
			_scale_log = MeshInstance3D.new()
			_scale_log.name = "ScaleLog"
			_scale_log.mesh = log_mesh()
			_scale_log.scale = Vector3.ONE * 0.35
			_scale_log.rotation.y = PI * 0.5
			_scale_log.visible = false
			load_node.add_child(_scale_log)
	_place_root()


## Überträgt die liegenden Stämme und den Abholservice aus [param state]; [param player] =
## Weltlage des eigenen Spielers (Sichtweite der Träger).
func sync(state: GameState, conc: Concession, player: Vector2) -> void:
	_state = state
	_player_world = player
	if _logs == null or defs == null or not defs.hand_logs.enabled:
		return
	var mm: MultiMesh = _logs.multimesh
	var w: Array[HandLogs.Log] = state.hand_logs.world
	var n: int = mini(w.size(), mm.instance_count)
	var keys: Dictionary[int, Vector2] = {}
	for i: int in n:
		var l: HandLogs.Log = w[i]
		var s: float = log_size(conc, l.code)
		var p: Vector2 = lay_pos(l.pos(), s)
		var b: Basis = Basis(Vector3.UP, log_yaw(l.pos())).scaled(Vector3.ONE * s)
		mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, _y(p.x, p.y), p.y)))
		keys[l.x_cm * 1000003 + l.z_cm] = l.pos()
	mm.visible_instance_count = n
	# Vom Abholservice geholte Stämme: ein Träger läuft mit dem Stamm zum Händler zurück.
	if state.sim_tick != _last_tick:
		var service: bool = state.hand_logs.collected > 0 or _any_due(w)
		for k: int in _last_keys:
			if not keys.has(k) and service and _returns.size() < MAX_CARRIERS:
				var from: Vector2 = _last_keys[k]
				if from.distance_to(player) <= CARRIER_RANGE:
					_returns.append([_clock, from])
		_last_tick = state.sim_tick
		_tick_clock = 0.0
	_last_keys = keys


## Größe eines liegenden Stamms mit Code [param code] (nach dem Gewicht seiner Baumklasse).
static func log_size(conc: Concession, code: int) -> float:
	if conc == null:
		return 1.0
	var w: float = conc.weight(HandLogs.cls_of(code))
	return clampf(pow(maxf(w, 0.05), 1.0 / 3.0), 0.8, 1.8)


## Drehung (rad) eines liegenden Stamms am Ort [param p] (fest aus dem Ort, je Zentimeter).
static func log_yaw(p: Vector2) -> float:
	return float(posmod(roundi(p.x * 100.0) * 7919 + roundi(p.y * 100.0) * 104729, 6283)) * 0.001


## Wo der Stamm vom Ort [param p] (Stumpf) sichtbar liegt: quer neben dem Stumpf statt darin
## (Playtest-Runde 2: der Stamm steckte im Stumpf); [param size] = [method log_size].
static func lay_pos(p: Vector2, size: float) -> Vector2:
	var yaw: float = log_yaw(p)
	return p + Vector2(cos(yaw), -sin(yaw)) * (LAY_GAP + LAY_PER_SIZE * size)


## Zahl der sichtbaren liegenden Stämme (Tests).
func shown_logs() -> int:
	return _logs.multimesh.visible_instance_count if _logs != null else 0


## Ein Verkauf: Waage wiegt (Animation „weigh“), ein Stamm liegt auf der Waagschale.
func weigh() -> void:
	sales += 1
	var ap: AnimationPlayer = VehicleModels.player_of(stand) if stand != null else null
	if ap == null or not ap.has_animation("weigh"):
		return
	ap.get_animation("weigh").loop_mode = Animation.LOOP_NONE
	ap.play("weigh")
	ap.seek(0.0, true)
	if _scale_log != null:
		_scale_log.visible = true


## true, solange die Waage wiegt.
func is_weighing() -> bool:
	var ap: AnimationPlayer = VehicleModels.player_of(stand) if stand != null else null
	return ap != null and ap.current_animation == "weigh" and ap.is_playing()


## Waage an den Anteil [param phase] (0..1) der Wiege-Animation stellen und anhalten
## (Screenshots).
func hold_weigh(phase: float) -> void:
	weigh()
	var ap: AnimationPlayer = VehicleModels.player_of(stand) if stand != null else null
	if ap != null and ap.current_animation == "weigh":
		ap.seek(clampf(phase, 0.0, 1.0) * ap.current_animation_length, true)
		ap.pause()


## Abstand auf dem Blickstrahl (global, [param dir] normiert) bis zum Händlerstand; −1 ohne
## Treffer oder ohne Stand (Interaktion per Blick, Playtest-Runde 2).
func trader_hit(from: Vector3, dir: Vector3) -> float:
	if stand == null:
		return -1.0
	var base: Vector3 = Vector3(trader_at.x, _y(trader_at.x, trader_at.y), trader_at.y)
	var half: Vector3 = Vector3(STAND_HALF.x, STAND_HALF_H, STAND_HALF.y)
	return Interaction.ray_box(to_local(from), dir, base, half, trader_yaw)


## Globaler Punkt auf der Waagschale (Ziel der Übergabe); ohne Stand die Theke am Boden.
func scale_global() -> Vector3:
	var n: Node3D = stand.find_child("scale_load", true, false) as Node3D if stand != null else null
	if n != null:
		return n.global_position + Vector3.UP * 0.12
	return to_global(Vector3(trader_at.x, _y(trader_at.x, trader_at.y) + 1.0, trader_at.y))


## Globaler Punkt an der Theke (Start des Geldflugs).
func counter_global() -> Vector3:
	var n: Node3D = stand.find_child("counter", true, false) as Node3D if stand != null else null
	if n != null:
		return n.global_position + Vector3.UP * 0.2
	return scale_global()


## Stamm auf der Waagschale zeigen (Übergabe: ab der ersten Landung bis nach dem Wiegen).
func set_scale_load(on: bool) -> void:
	if _scale_log != null:
		_scale_log.visible = on


## Kollision des Händlerstands: Rechteck in Weltkoordinaten ([WallBoxes]).
func trader_walls() -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	if stand != null:
		WallBoxes.add(out, trader_at.x, trader_at.y, STAND_HALF.x, STAND_HALF.y, trader_yaw)
	return out


## Zahl der sichtbaren Träger (Tests).
func carriers_visible() -> int:
	var n: int = 0
	for c: Node3D in _carriers:
		if c.visible:
			n += 1
	return n


func shift_origin(_delta: Vector3) -> void:
	_place_root()


func _process(delta: float) -> void:
	_clock += delta
	_tick_clock += delta
	if _state == null or defs == null or not defs.hand_logs.enabled:
		return
	_update_carriers(delta)


## Träger: zu den nächsten eingeplanten Stämmen (Weg in der Liegezeit) und mit Stamm zurück.
func _update_carriers(delta: float) -> void:
	var jobs: Array[Array] = []  # [Ort, Ziel, mit Stamm]
	var linger: float = float(HandLogs.linger_ticks(defs))
	var now: float = float(_state.sim_tick) + _tick_clock / Simulation.TICK_DT
	for l: HandLogs.Log in _state.hand_logs.world:
		if jobs.size() >= MAX_CARRIERS:
			break
		if l.due <= 0:
			continue
		var target: Vector2 = l.pos()
		if target.distance_to(_player_world) > CARRIER_RANGE:
			continue
		var u: float = clampf(1.0 - (float(l.due) - now) / maxf(linger, 1.0), 0.0, 1.0)
		var dir: Vector2 = (trader_at - target).limit_length(CARRIER_WALK_M)
		var start: Vector2 = target + dir
		jobs.append([start.lerp(target, smoothstep(0.0, 1.0, u)), target, false])
	var kept: Array[Array] = []
	for r: Array in _returns:
		var t: float = (_clock - (r[0] as float)) / CARRIER_RETURN_S
		if t >= 1.0:
			continue
		kept.append(r)
		if jobs.size() < MAX_CARRIERS:
			var from: Vector2 = r[1]
			var to: Vector2 = from + (trader_at - from).limit_length(CARRIER_WALK_M)
			jobs.append([from.lerp(to, t), to, true])
	_returns = kept
	while _carriers.size() < jobs.size():
		var fig: Node3D = CrewFigures.human(CrewPlan.Kind.CARRIER, _carriers.size())
		if fig == null:
			break
		fig.name = "Carrier%d" % _carriers.size()
		add_child(fig)
		_carriers.append(fig)
	for i: int in _carriers.size():
		var fig: Node3D = _carriers[i]
		fig.visible = i < jobs.size()
		if not fig.visible:
			continue
		var at: Vector2 = jobs[i][0]
		var to: Vector2 = jobs[i][1]
		var carrying: bool = jobs[i][2]
		var prev: Vector3 = fig.position
		fig.position = Vector3(at.x, _y(at.x, at.y), at.y)
		var d: Vector2 = to - at
		if d.length() > 0.05:
			fig.rotation.y = atan2(d.x, d.y)
		var moving: bool = prev.distance_to(fig.position) > delta * 0.2
		var lg: Node3D = fig.find_child("CarriedLog", true, false) as Node3D
		if lg != null:
			lg.visible = carrying
		CrewFigures.play(fig, "Walk_Carry" if carrying else ("Walk" if moving else "Idle"))
		CrewFigures.advance(fig, delta)


func _any_due(w: Array[HandLogs.Log]) -> bool:
	for l: HandLogs.Log in w:
		if l.due > 0:
			return true
	return false


func _on_anim_finished(anim: StringName) -> void:
	if anim != &"weigh":
		return
	if _scale_log != null:
		_scale_log.visible = false
	var ap: AnimationPlayer = VehicleModels.player_of(stand)
	if ap != null and ap.has_animation("idle"):
		ap.play("idle")


func _place_root() -> void:
	position = origin.to_local(0.0, 0.0, 0.0)


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0

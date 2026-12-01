class_name HandLogView
extends Node3D
## Handholz in der Welt (M5.7 Holzwirtschaft Teil 2, M5.8 B2): die Hand-Polter ([LogPiles]) als
## einfache Stapel in einem MultiMesh (höchstens [constant SHOWN_PER_PILE] Stämme je Polter, ein
## Draw-Call; die richtige Polter-Darstellung folgt in B5) und der Händlerstand
## (`assets/models/yard/trader_stand.glb`) mit Waage-Animation „weigh“ beim Verkauf.
##
## Liest den Spielstand nur ([method sync]); Kinder tragen Weltkoordinaten relativ zum
## Weltursprung, der Wurzelknoten folgt dem gleitenden Render-Ursprung ([method shift_origin]).

const LOG_MODEL: String = "res://assets/models/goods/good_log.glb"
const TRADER_MODEL: String = "res://assets/models/yard/trader_stand.glb"
## Grundriss des Händlerstands (m, halbe Breite/Tiefe) für die Kollision; Waage-Dauer (s).
const STAND_HALF: Vector2 = Vector2(1.5, 1.0)
## Stapel (Platzhalter bis B5): sichtbare Stämme je Polter, Stämme je Lage, Abstand (m).
const SHOWN_PER_PILE: int = 12
const PER_LAYER: int = 4
const PILE_STEP_M: float = 0.55
const PILE_LAYER_M: float = 0.4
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
## Laden, Händler-Figuren und Mobiler Stand (M5.10 B3, Kind dieses Knotens).
var trade: TradeSite = null
## Verkäufe, seit die Ansicht steht (Tests, Screenshots).
var sales: int = 0

var _logs: MultiMeshInstance3D = null
var _scale_log: MeshInstance3D = null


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
	var piles: int = (
		defs.progress.haulers.max_piles if defs != null and defs.hand_logs.enabled else 0
	)
	mm.instance_count = maxi(piles * SHOWN_PER_PILE, 1)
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


## Überträgt die Hand-Polter aus [param state] (Stapel aus höchstens [constant SHOWN_PER_PILE]
## Stämmen). [param conc] gibt die Stammgrößen vor; [param _player] = Weltlage des eigenen Spielers
## (Teil B5).
func sync(state: GameState, conc: Concession, _player: Vector2) -> void:
	if _logs == null or defs == null or not defs.hand_logs.enabled:
		return
	var mm: MultiMesh = _logs.multimesh
	var n: int = 0
	for e: Array in state.progress.piles.hand_piles:
		var codes: Array = e[4]
		var pos: Vector2 = LogCommands.pile_pos_of(e)
		var yaw: float = log_yaw(pos)
		var along: Vector2 = Vector2(cos(yaw), -sin(yaw))
		var across: Vector2 = Vector2(along.y, -along.x)
		for i: int in mini(codes.size(), SHOWN_PER_PILE):
			if n >= mm.instance_count:
				break
			var size: float = log_size(conc, codes[i] as int)
			var col: float = float(i % PER_LAYER) - (PER_LAYER - 1) * 0.5
			var p: Vector2 = pos + across * (col * PILE_STEP_M)
			var y: float = _y(p.x, p.y) + floorf(float(i) / PER_LAYER) * PILE_LAYER_M
			var b: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
			mm.set_instance_transform(n, Transform3D(b, Vector3(p.x, y, p.y)))
			n += 1
	mm.visible_instance_count = n


## Größe eines liegenden Stamms mit Code [param code] (nach dem Gewicht seiner Baumklasse).
static func log_size(conc: Concession, code: int) -> float:
	if conc == null:
		return 1.0
	var w: float = conc.weight(HandLogs.cls_of(code))
	return clampf(pow(maxf(w, 0.05), 1.0 / 3.0), 0.8, 1.8)


## Drehung (rad) eines liegenden Stamms am Ort [param p] (fest aus dem Ort, je Zentimeter).
static func log_yaw(p: Vector2) -> float:
	return float(posmod(roundi(p.x * 100.0) * 7919 + roundi(p.y * 100.0) * 104729, 6283)) * 0.001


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
	if trade != null:
		out.append_array(trade.walls())
	return out


func shift_origin(_delta: Vector3) -> void:
	_place_root()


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

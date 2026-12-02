class_name HandLogView
extends Node3D
## Holzlogistik in der Welt (M5.7 Teil 2, M5.8 B2, M5.10 B5): Händlerstand
## (`assets/models/yard/trader_stand.glb`) mit Waage-Animation „weigh“ beim Verkauf; die Polter
## ([PileView]) und die sichtbaren Abholer ([HaulerView]) hängen als Kinder darunter.
##
## Liest den Spielstand nur ([method sync]); Kinder tragen Weltkoordinaten relativ zum
## Weltursprung, der Wurzelknoten folgt dem gleitenden Render-Ursprung ([method shift_origin]).

const LOG_MODEL: String = "res://assets/models/goods/good_log.glb"
const TRADER_MODEL: String = "res://assets/models/yard/trader_stand.glb"
## Grundriss des Händlerstands (m, halbe Breite/Tiefe) für die Kollision; Waage-Dauer (s).
const STAND_HALF: Vector2 = Vector2(1.5, 1.0)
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

## Plantage sofort neu bauen (Screenshots, Tests).
var force_plantation: bool = false
## Polter und Abholer (B5).
var piles: PileView = null
var haulers: HaulerView = null
var plantation: PlantationView = null
var staff: PlantStaffView = null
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
	piles = PileView.new()
	add_child(piles)
	piles.build(defs, origin, terrain)
	haulers = HaulerView.new()
	add_child(haulers)
	plantation = PlantationView.new()
	add_child(plantation)
	plantation.build(defs)
	plantation.ground = terrain.height if terrain != null else Callable()
	staff = PlantStaffView.new()
	add_child(staff)
	staff.build(terrain)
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
	haulers.build(defs, origin, terrain, self)
	_place_root()


## Muster, Start-Lichtung, Streamer und Betriebsgelände-Rang für Polter, Verrottung, Plantage.
func setup_world(
	pattern: ClearingPattern, start_trees: float, streamer: ForestStreamer, keep_rank: float
) -> void:
	piles.setup(pattern, start_trees, streamer)
	plantation.setup(pattern, start_trees, keep_rank)


## Überträgt Polter und Abholer aus [param state]; [param conc] rechnet den Frontstand,
## [param player] = Weltlage des eigenen Spielers (Reichweite der Darstellung).
func sync(state: GameState, conc: Concession, player: Vector2) -> void:
	if piles == null or defs == null or not defs.hand_logs.enabled:
		return
	piles.sync(state, conc, player)
	haulers.sync(state, piles, player)
	if GameManager.is_running():
		var session: GameSession = GameManager.session
		var f: DefsProgress.ForestryDef = session.sim.haul.forestry_def(
			session.eco.modifiers(state)
		)
		plantation.sync(state, conc.world_felled(state.felled), f, player, force_plantation)
		force_plantation = false
		staff.sync(
			state.progress.plantation.staff,
			plantation.lot_chunks(state.progress.plantation),
			player
		)


## Größe eines liegenden Stamms mit Code [param code] (nach dem Gewicht seiner Baumklasse).
static func log_size(conc: Concession, code: int) -> float:
	if conc == null:
		return 1.0
	var w: float = conc.weight(HandLogs.cls_of(code))
	return clampf(pow(maxf(w, 0.05), 1.0 / 3.0), 0.8, 1.8)


## Drehung (rad) eines liegenden Stamms am Ort [param p] (fest aus dem Ort, je Zentimeter).
static func log_yaw(p: Vector2) -> float:
	return float(posmod(roundi(p.x * 100.0) * 7919 + roundi(p.y * 100.0) * 104729, 6283)) * 0.001


## Zahl der sichtbaren liegenden Stämme in Polter-Reichweite (Tests, Screenshots).
func shown_logs() -> int:
	return piles.shown_hand() + piles.shown_front() if piles != null else 0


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

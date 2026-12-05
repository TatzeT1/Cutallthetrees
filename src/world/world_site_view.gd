class_name WorldSiteView
extends Node3D
## Bauten der Welt am Landepad (Paket B11, `docs/PLAN_BASIS.md` 3.4, 4.3): das Landepad
## (`assets/models/world/landing_pad_arrival.glb`), die Haupt-Annahme und die aufgestellten
## Annahmestellen (`world_intake.glb`, Röhren-Einlass; der Abladeplatz liegt vor der Front, Modell
## +z) mit je einem Händler an der Waage (Rohverkauf, dieselbe Figur wie der Laden), dazu Blick-
## Treffer, Kollision und begehbare Flächen. Liest den Spielstand nur ([WorldIntakes]); die
## Sperrflächen für Stümpfe und Stämme setzt sie über [method SiteKeepout.set_world_fixtures].
##
## Hängt als Kind am [HandLogView]-Wurzelknoten: Kinder tragen Weltkoordinaten relativ zum
## Weltursprung.

const PAD_MODEL: String = "res://assets/models/world/landing_pad_arrival.glb"
const INTAKE_MODEL: String = "res://assets/models/world/world_intake.glb"
const FIGURE_MODEL: String = "res://assets/models/merchant/merchant.glb"
## Hüllquader der Annahme (halbe x, Höhe, halbe z; Modell) und ihres Landepads.
const INTAKE_HALF: Vector3 = Vector3(2.2, 1.55, 2.2)
const PAD_HALF: float = 3.5
## Begehbare Flächen des Landepads: Außenring und Platte (halbe Kante, Oberkante in m über Boden).
const PAD_RING: Vector2 = Vector2(3.4, 0.28)
const PAD_DECK: Vector2 = Vector2(2.7, 0.51)
## Händler-Platz neben dem Abladeplatz (Modell) und seine Drehung zum Spieler hin.
const FIGURE_SPOT: Vector3 = Vector3(1.5, 0.0, 1.3)
const FIGURE_YAW: float = PI * 0.85
const REFRESH_S: float = 0.4

var terrain: Terrain = null
var pad: Node3D = null
## Annahmen nach ID (0 = Haupt-Annahme) und ihre Händler.
var nodes: Dictionary[int, Node3D] = {}
var figures: Dictionary[int, Node3D] = {}
## Wie oft ein Händler gezählt hat (Tests, Screenshots).
var counts: int = 0

var _defs: Defs = null
var _key: String = ""
var _refresh: float = 0.0
var _queue: Dictionary[Node3D, Array] = {}


func setup(p_defs: Defs, p_terrain: Terrain) -> void:
	name = "WorldSite"
	_defs = p_defs
	terrain = p_terrain
	if p_defs == null or not p_defs.tube.enabled:
		return
	var at: Vector2 = p_defs.tube.pad_at
	pad = _load(PAD_MODEL, "LandingPad", at, p_defs.tube.pad_yaw)
	GameManager.hand_logs_changed.connect(_on_hand_logs)
	sync_now()


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh <= 0.0 and GameManager.is_running():
		_refresh = REFRESH_S
		sync_now()


## Stellt die Annahmen nach dem Spielstand auf (nur bei Änderung).
func sync_now() -> void:
	if _defs == null or not _defs.tube.enabled or not GameManager.is_running():
		return
	var st: GameState = GameManager.session.state
	var ids: PackedInt32Array = WorldIntakes.ids(st)
	var key: String = ""
	var fixtures: PackedVector3Array = PackedVector3Array()
	for id: int in ids:
		var at: Vector2 = WorldIntakes.position(_defs, st, id)
		var yaw: float = WorldIntakes.yaw(_defs, st, id)
		key += "%d:%.2f,%.2f;" % [id, at.x, at.y]
		fixtures.append(Vector3(at.x, at.y, yaw))
	if key == _key:
		return
	_key = key
	for id: int in nodes.keys():
		if not ids.has(id):
			nodes[id].queue_free()
			nodes.erase(id)
			figures.erase(id)
	for id: int in ids:
		if nodes.has(id):
			continue
		var at: Vector2 = WorldIntakes.position(_defs, st, id)
		var n: Node3D = _load(INTAKE_MODEL, "Intake%d" % id, at, WorldIntakes.yaw(_defs, st, id))
		if n == null:
			continue
		nodes[id] = n
		var f: Node3D = _make_figure(n)
		if f != null:
			figures[id] = f
	SiteKeepout.set_world_fixtures(_defs.tube.pad_at, fixtures)


func _load(path: String, node_name: String, at: Vector2, yaw: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	n.name = node_name
	AssetMeshes.toonify(n)
	n.position = Vector3(at.x, _y(at.x, at.y), at.y)
	n.rotation.y = yaw
	add_child(n)
	return n


# --- Händler --------------------------------------------------------------------------------


func _make_figure(parent: Node3D) -> Node3D:
	if not ResourceLoader.exists(FIGURE_MODEL):
		return null
	var f: Node3D = (load(FIGURE_MODEL) as PackedScene).instantiate() as Node3D
	f.name = "Merchant"
	AssetMeshes.toonify(f)
	f.position = FIGURE_SPOT
	f.rotation.y = FIGURE_YAW
	parent.add_child(f)
	var ap: AnimationPlayer = VehicleModels.player_of(f)
	if ap != null:
		for a: StringName in ap.get_animation_list():
			var loops: bool = a == &"idle" or a == &"sleep_standing"
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		ap.animation_finished.connect(_on_figure_done.bind(f))
		_idle(f)
	return f


func _idle(f: Node3D) -> void:
	var ap: AnimationPlayer = VehicleModels.player_of(f)
	if ap != null and ap.has_animation("idle"):
		ap.play("idle")


## Eine Action des Händlers [param f] abspielen, danach die Folge [param then], zuletzt „idle“.
func act(f: Node3D, action: String, then: Array = []) -> bool:
	var ap: AnimationPlayer = VehicleModels.player_of(f) if f != null else null
	if ap == null or not ap.has_animation(action):
		return false
	_queue[f] = then
	ap.play(action)
	ap.seek(0.0, true)
	return true


## Aktuelle Action des Händlers an der Annahme [param id] ("" = keine; Tests).
func action_of(id: int) -> String:
	var f: Node3D = figures.get(id) as Node3D
	var ap: AnimationPlayer = VehicleModels.player_of(f) if f != null else null
	return String(ap.current_animation) if ap != null else ""


func _on_figure_done(_anim: StringName, f: Node3D) -> void:
	var next: Array = _queue.get(f, [])
	if not next.is_empty():
		act(f, str(next[0]), next.slice(1))
		return
	_idle(f)


## Abgabe oder Rohverkauf: der Händler an dieser Annahme nimmt die Stämme und zählt das Geld.
func _on_hand_logs(e: Dictionary) -> void:
	var what: String = GameEvent.text(e, "what")
	if what != "sell" and what != "intake":
		return
	var id: int = int(GameEvent.number(e, "intake"))
	counts += 1
	act(figures.get(id) as Node3D, "take_logs", ["count_money"])


# --- Blick, Kollision, Boden -----------------------------------------------------------------


## Nächster Treffer des Blickstrahls (global) auf eine Annahme; null ohne Treffer.
func target_at(from: Vector3, dir: Vector3) -> Interaction.Target:
	if _defs == null or not GameManager.is_running():
		return null
	var st: GameState = GameManager.session.state
	var lf: Vector3 = to_local(from)
	var best: Interaction.Target = null
	for id: int in nodes:
		var at: Vector2 = WorldIntakes.position(_defs, st, id)
		var base: Vector3 = Vector3(at.x, _y(at.x, at.y), at.y)
		var t: float = Interaction.ray_box(lf, dir, base, INTAKE_HALF, nodes[id].rotation.y)
		if t >= 0.0 and (best == null or t < best.distance):
			best = Interaction.Target.of(Interaction.Kind.INTAKE, t, at)
			best.id = str(id)
			best.name_key = "INTAKE_NAME"
	return best


## Kollision (Weltkoordinaten, [WallBoxes]): die Annahmen als Grundriss.
func walls() -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	if _defs == null or not GameManager.is_running():
		return out
	var st: GameState = GameManager.session.state
	for id: int in nodes:
		var at: Vector2 = WorldIntakes.position(_defs, st, id)
		WallBoxes.add(out, at.x, at.y, INTAKE_HALF.x, INTAKE_HALF.z, nodes[id].rotation.y)
	return out


## Begehbare Flächen des Landepads in lokalen Render-Koordinaten ([WallBoxes.FLOOR_STRIDE]).
func floors(origin: WorldOrigin) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	if pad == null:
		return out
	var at: Vector2 = _defs.tube.pad_at
	var y: float = _y(at.x, at.y)
	WallBoxes.add_floor(out, at.x, at.y, PAD_RING.x, PAD_RING.x, 0.0, y + PAD_RING.y, y)
	WallBoxes.add_floor(out, at.x, at.y, PAD_DECK.x, PAD_DECK.x, 0.0, y + PAD_DECK.y, y)
	var d: Vector3 = origin.to_local(0.0, 0.0, 0.0)
	return WallBoxes.shifted(out, WallBoxes.FLOOR_STRIDE, d.x, d.z)


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0

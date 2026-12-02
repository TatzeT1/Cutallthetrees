class_name GameWorld
extends Node3D
## Die 3D-Welt der Hauptszene (Plan 3.2 „Präsentation“): verbindet GameManager,
## [ForestRenderer], [PlayerRig] und den Umweltprüfer. Seit M5.5 Teil 1 eine **freie Welt**
## (Konzept `docs/FREIE_WELT.md`): keine festen Standorte und keine Aufstiegsfahrt mehr; der
## Spieler läuft frei, der Wald streamt um die Kamera, der Render-Ursprung gleitet mit.
## Liest den Spielstand nur; jede Änderung läuft als Befehl über [method GameManager.submit]
## (M5.6, `docs/MULTIPLAYER.md` R2): Schlag (`strike` mit Zelle des Baums), Bestechung,
## Körpermeldung (`body`, Weltkoordinaten), Fahrzeug-Befehle über [FleetControl].
##
## - **Fällen nur in Reichweite** (Konzept 3.1): Ziel ist der erste stehende Baum auf dem
##   Strahl durch die Bildmitte innerhalb der Werkzeug-Reichweite. Ohne Ziel kein Ertrag (nur
##   der Schwung). Linksklick = ein Schlag, Halten = [constant HOLD_RATE] Schläge/s, schnelles
##   Klicken bis [constant MAX_CLICK_RATE]/s. Was ein Schlag fällt, entscheidet der Core
##   ([method GameSession.apply], [HandFelled]): genau der anvisierte Baum fällt, an der Front
##   entsprechend weniger.
## - Kettenzug-Finale: Linksklick übertaktet auch ohne Ziel (die Kettenrodung sind überall).
## - Fortschritt → Rodung (Muster minus von Hand gefällte Bäume), Fall-Animation der an der
##   Front gefallenen Bäume nahe der Kamera, Maschinen-Statisten, Stimmung, Umweltprüfer.
## - Fuhrpark (M5.5 Teil 3): [member fleet_view] zeigt abgestellte Fahrzeuge, Basislager und
##   Feldbüro, [member fleet] steuert Ein-/Aussteigen (E), Anfordern, Dienstreise und die
##   Fahrzeug-Werkzeuge.
## - Handholz (M5.7 Teil 2): [member logs] zeigt liegende Stämme, Händlerstand und Träger,
##   [member PlayerRig.carry_view] die Trage bzw. den Handkarren. Gebäude, Händlerstand und
##   geparkte Fahrzeuge sind Wände ([WallBoxes]).
## - Interaktion per Blick und Taste (Playtest-Runde 2, Paket A): [member interact] zeigt, was im
##   Fadenkreuz liegt, als Tasten-Hinweis und führt E aus (aufheben, verkaufen mit sichtbarer
##   Übergabe, umladen, einsteigen); dort liegt auch die Handholz-Automatik und die Taste G.
## - Belegschaft (M5.5 Teil 4): [member crews] zeigt die arbeitenden Crews an der Front nahe
##   dem Spieler; an der Front gefallene Bäume kippen über die Fall-Welle im Shader
##   ([FallWave]), ihr Aufprall ist zu hören. Die Maschinen-Statisten ([member extras]) sind
##   nur noch Luftbild-Kulisse ab [constant EXTRAS_MIN_HEIGHT].

## Ein Schlag hat etwas gefällt: Position, verdientes Geld, gefällte Bäume.
signal click_feedback(world_pos: Vector3, money: float, trees: float)
## Ein Baum ist gefallen (M5.5b Teil 3): Holzwert in Festmetern und Name-Key seiner Klasse.
signal wood_felled(world_pos: Vector3, fm: float, class_key: String)
## Der Umweltprüfer wurde in der Welt angeklickt (bestochen).
signal inspector_feedback(world_pos: Vector3)
## Im Fadenkreuz liegt ein fällbarer Baum bzw. der Umweltprüfer (oder nicht mehr).
signal target_changed(active: bool)
## Ein Schlag ins Leere (kein Baum in Reichweite).
signal missed
## Anteil bis zum Fall des Baums, an dem der Spieler hackt (0..1; Ring am Fadenkreuz, 3.2b).
signal chop_progress_changed(progress: float)
## Handholz (M5.7 Teil 2): Vorgang ([HandLogs], z. B. "sell", "pickup"), Stämme, Erlös und Ort
## (lokal) für die schwebende Anzeige.
signal logs_feedback(what: String, count: int, money: float, world_pos: Vector3)
## Maßstab aus der Höhe (Plan 3.4): Meter je Bildpunkt in der Bildmitte und Kachelgröße.
## [param shown] = false in Bodennähe.
signal scale_changed(shown: bool, m_per_px: float, tile_m: float)

## Abstand der Ziel-Prüfung (s).
const HOVER_INTERVAL: float = 0.05
## Reichweite (m) der Handwerkzeuge entlang des Blickstrahls (Konzept 3.2).
const REACH_AXE: float = 3.0
const REACH_SAW: float = 3.5
## Halten: Schläge je Sekunde; schnelles Einzelklicken höchstens so oft.
const HOLD_RATE: float = 4.0
const MAX_CLICK_RATE: float = 8.0
## Umweltprüfer: Reichweite der Bestechung (m); Ort und Abstand legt der Core fest.
const INSPECTOR_REACH: float = 4.0
## Aufprall der an der Front gefallenen Bäume (Fall-Welle): Umkreis (m) und je Abgleich
## höchstens so viele Geräusche/Staubwolken.
const FALL_RANGE: float = 120.0
const FALLS_PER_SYNC: int = 3
## Maschinen-Statisten erst ab dieser Augenhöhe (m); darunter zeigen die Crews den Betrieb in
## Echtmaßstab (Playtest-Feedback 2, Konzept 0b.1).
const EXTRAS_MIN_HEIGHT: float = 60.0
## Statisten-Arten, die die Crews (CrewView) in jeder Höhe selbst zeigen: Fahrzeuge, Mechs und
## Drohnen. Als Luftbild-Kulisse gab es sie nur ab [constant EXTRAS_MIN_HEIGHT] und sie
## verschwanden beim Näherkommen (Paket P, Punkt 2), deshalb zeigt die Kulisse sie nicht mehr.
const EXTRAS_CREW_COVERED: PackedStringArray = [
	"pickups",
	"saw_crews",
	"timber_trucks",
	"bulldozers",
	"harvesters",
]
## Von Hand gefällte Bäume: so viele kippen sichtbar (die übrigen einer Kette verschwinden).
const HAND_FALLS: int = 4
const SHAKE_CLICK: float = 0.16
const SHAKE_IMPACT: float = 0.45
const SHAKE_IMPACT_RANGE: float = 45.0
## Maßstabsangabe ab dieser Augenhöhe (Konzept 2.5).
const SCALE_MIN_HEIGHT: float = 250.0
## Basislager: Startpunkt und Blickrichtung (rad).
const BASE_YAW: float = 0.0

## false: Schläge, Bewegung und Ziel-Prüfung ruhen (Dialoge, Menüs).
var input_enabled: bool = true:
	set(v):
		input_enabled = v
		if rig != null:
			rig.controls_enabled = v
		if not v:
			_holding = false
var look: WorldLook = WorldLook.new()
var effects: FellingEffects = null
var animals: FleeingAnimals = null
var shells: SkyShells = null
var sky_view: SkyView = null
var extras: MachineExtrasView = null
var fleet_view: FleetView = null
var fleet: FleetControl = null
var crews: CrewView = null
## Finale: Bulldozer-Paare mit Ankerketten im Fächer ([ChainPullView]).
var chain_pull: ChainPullView = null
## Handholz in der Welt (M5.7 Teil 2).
var logs: HandLogView = null
## Das Werk in der Welt (M5.7 Teil 3).
var factory: FactoryView = null
## Werk der Fabrik F3 (nur mit `factory3.active`; sonst zeichnet [member factory]).
var works_link: FactoryLink = FactoryLink.new()
## Interaktion per Blick und Taste, Handholz-Automatik (Playtest-Runde 2, Paket A).
var interact: InteractControl = null
## Training an den Gym-Geräten (M5.10 Teil B4).
var gym: GymControl = null
## Pflanzen von Hand (E halten, B5).
var plant: PlantControl = null
## false: keine Handholz-Automatik (Screenshots stellen Zustände fest ein).
var auto_logs: bool = true
## Baum, an dem der Spieler gerade hackt (Kerbe, Wackeln, Neigung; Konzept 3.2b).
var chop: ChopTarget = null
## Gleitender Render-Ursprung (geteilt mit Renderer, Statisten, Spielerposition).
var origin: WorldOrigin = WorldOrigin.new()
## Grafik-Stufe (M5.5 Teil 6); die Hauptszene setzt sie über [method apply_quality].
var quality: GraphicsQuality = GraphicsQuality.new()
## Schläge mit Ziel bzw. ins Leere (Statistik, Tests).
var strikes: int = 0
var misses: int = 0

var _thresholds: PackedFloat64Array = PackedFloat64Array()
var _chop_shown: float = 0.0
var _hover_acc: float = 0.0
var _target_active: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _jump_pending: bool = true
var _syncing: bool = false
var _scale_sent: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _holding: bool = false
var _hold_acc: float = 0.0
var _last_strike_ms: int = -100000
var _hand: HandFelled = null
## Fall-Welle: „gefällt“ fürs Muster beim vorletzten und letzten Takt, Zeit seit dem Takt.
var _wave_prev: float = 0.0
var _wave_now: float = 0.0
var _wave_since: float = 0.0
## Geplante Aufprall-Geräusche der Welle: [Zeitpunkt (s), Ort lokal, Stärke].
var _impacts: Array[Array] = []
var _clock: float = 0.0
## Wände (Gebäude, Händlerstand, geparkte Fahrzeuge) in lokalen Koordinaten, je Bild einmal.
var _walls_cache: PackedFloat32Array = PackedFloat32Array()
var _walls_frame: int = -1
var _body_walls: PackedFloat32Array = PackedFloat32Array()
var _body_floors: PackedFloat32Array = PackedFloat32Array()
var _body_frame: int = -1
var _walls_own: int = 0
var _body_key: String = ""

@onready var renderer: ForestRenderer = $ForestRenderer
@onready var rig: PlayerRig = $PlayerRig
@onready var inspector: InspectorFigure = $InspectorFigure
@onready var environment: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	# Der Renderer ist als Kind schon gebaut; Ursprung und Hand-Fällungen teilen alle.
	renderer.build(origin, HandFelled.new())
	origin = renderer.origin
	_hand = renderer.hand
	effects = FellingEffects.new()
	add_child(effects)
	effects.impact.connect(_on_fall_impact)
	animals = FleeingAnimals.new()
	add_child(animals)
	shells = SkyShells.new()
	shells.name = "SkyShells"
	add_child(shells)
	shells.build(renderer.ground_material())
	extras = MachineExtrasView.new()
	extras.name = "MachineExtras"
	add_child(extras)
	extras.origin = origin
	extras.terrain = renderer.terrain
	extras.build(renderer.map, renderer.pattern)
	animals.terrain = renderer.terrain
	fleet_view = FleetView.new()
	fleet_view.name = "Fleet"
	add_child(fleet_view)
	fleet_view.build(GameManager.defs, origin, renderer.terrain)
	fleet = FleetControl.new()
	fleet.name = "FleetControl"
	add_child(fleet)
	fleet.setup(self)
	logs = HandLogView.new()
	add_child(logs)
	logs.build(GameManager.defs, origin, renderer.terrain)
	logs.setup_world(
		renderer.pattern, renderer.start_trees(), renderer.streamer, renderer.conc.keep
	)
	logs.trade = TradeSite.new()
	logs.add_child(logs.trade)
	logs.trade.setup(self, GameManager.defs, renderer.terrain, logs.stand)
	crews = CrewView.new()
	add_child(crews)
	crews.setup(origin, renderer.terrain, renderer.streamer, effects)
	crews.wall_source = walls_near
	chain_pull = ChainPullView.new()
	add_child(chain_pull)
	chain_pull.setup(origin, renderer.terrain, renderer.pattern, effects)
	factory = FactoryView.new()
	add_child(factory)
	factory.build(GameManager.defs, origin, renderer.terrain)
	factory.crews = crews
	works_link.setup(self, origin, renderer.terrain)
	interact = InteractControl.new()
	add_child(interact)
	interact.setup(self)
	gym = GymControl.new()
	add_child(gym)
	gym.setup(self)
	gym.notice.connect(func(key: String) -> void: interact.notice.emit(key))
	plant = PlantControl.new()
	add_child(plant)
	plant.setup(self)
	plant.notice.connect(func(key: String) -> void: interact.notice.emit(key))
	chop = ChopTarget.new()
	chop.streamer = renderer.streamer
	add_child(chop)
	rig.set_ground(PlayerMotion.TerrainGround.new(renderer.terrain, origin))
	rig.obstacle_source = renderer.streamer.obstacles
	rig.vehicle_obstacle_source = _vehicle_obstacles
	rig.wall_source = walls_near
	rig.body_wall_source = body_walls_near
	rig.floor_source = floors_near
	rig.controls_enabled = input_enabled
	GameManager.session_started.connect(_on_session_started)
	GameManager.offline_applied.connect(_on_offline_applied)
	GameManager.debug_applied.connect(_on_debug_applied)
	GameManager.ticked.connect(sync)
	GameManager.hand_logs_changed.connect(interact.on_hand_logs)
	GameManager.character_changed.connect(rig.consume_view.on_character)
	GameManager.event_resolved.connect(sync)
	GameManager.purchased.connect(sync)
	look.capture(environment, get_node_or_null("Sun") as DirectionalLight3D)
	sky_view = SkyView.new()
	add_child(sky_view)
	sky_view.setup(self)
	if GameManager.is_running():
		_on_session_started(GameManager.session.offline)
	else:
		teleport(0.0, 0.0, BASE_YAW)


# --- Spielstand -> Welt -------------------------------------------------------------------


## Überträgt den Spielstand auf die Welt (Rodung, Statisten, Stimmung, Umweltprüfer).
## [param jump] = true: Sprung ohne Fall-Animation (Laden, Debug, Werkzeuge).
func sync(jump: bool = false) -> void:
	if not GameManager.is_running() or _syncing:
		return
	_syncing = true
	_sync_now(jump)
	_syncing = false


func _sync_now(jump: bool) -> void:
	var session: GameSession = GameManager.session
	var jumped: bool = jump or _jump_pending
	_jump_pending = false
	if _thresholds.is_empty():
		_thresholds = session.defs.zoom_thresholds()
	var f_pattern: float = session.state.pattern_view(renderer.conc)
	# Konzernstatistik (Konzept 0d.2): die Welt sieht nur rate / N Weltbäume je Sekunde.
	var rate: float = renderer.conc.world_rate(
		session.eco.trees_per_second(session.state), session.state.felled
	)
	var win: float = FallWave.window(rate, jumped or session.is_finished())
	renderer.set_felled_trees(f_pattern, win, rate)
	_wave_prev = f_pattern if jumped else _wave_now
	_wave_now = f_pattern
	_wave_since = 0.0
	var stage: int = ForestMapping.stage_for(session.state.felled, _thresholds)
	shells.set_clear_radius(renderer.clear_radius)
	_update_extras(session.state, stage)
	var fresh: Array[ForestCells.TreeInfo] = renderer.streamer.take_felled()
	logs.piles.note_felled(fresh)
	if jumped:
		effects.clear()
		animals.clear()
		_impacts.clear()
		crews.reset()
	else:
		_schedule_impacts(fresh)
	var resistance: String = "" if session.is_finished() else session.state.resistance_kind
	crews.update_plan(
		session.state if not session.is_finished() else null,
		rate,
		renderer.front_radius,
		resistance
	)
	rig.set_tool_level(session.state.tool_level)
	rig.set_tool_hidden(session.is_finished() or plant.active())
	var mood: WorldMood = WorldMood.compute(session.state.felled, session.defs.target_trees)
	if look.set_mood(mood):
		renderer.set_mood(mood)
	_sync_inspector(session.events())
	fleet.sync(session.state)
	var me: PlayerState = session.state.player(GameManager.local_player())
	rig.sprint_allowed = me == null or Character.can_sprint(me)
	var fx: ConsumeFx.Look = ConsumeFx.look(me, session.state.sim_tick, BodyFxSetting.strength())
	rig.sway_target = fx.sway
	report_body()
	interact.sync_logs(session)
	factory.sync(session, renderer.pattern, renderer.clear_radius, renderer.conc)
	works_link.sync(session)


## Meldet den eigenen Körper in Weltkoordinaten an den Core (Befehl `body`, im Fahrzeug mit
## dessen Lage; [param jump] = true: Sprung `teleport`). Der Autosave nimmt ihn mit.
func report_body(jump: bool = false) -> void:
	if not GameManager.is_running():
		return
	var x: float = origin.world_x(rig.motion.pos)
	var z: float = origin.world_z(rig.motion.pos)
	if jump:
		GameManager.submit(GameCommand.teleport(x, z, rig.yaw))
	else:
		GameManager.submit(GameCommand.body(x, z, rig.yaw, fleet.vehicle_pose(), rig.last_sprint))


# --- Bewegung, Ursprung, Teleport ---------------------------------------------------------


## Stellt den Spieler an die Weltkoordinate (wx, wz) mit Blickrichtung [param yaw] (rad) und
## lädt die Umgebung sofort.
func teleport(wx: float, wz: float, yaw: float = 0.0) -> void:
	if rig.in_vehicle():
		fleet.leave_vehicle()
	rig.motion.parachute = false
	var delta: Vector3 = origin.recenter(wx, wz)
	if delta != Vector3.ZERO:
		_shift_all(delta)
	effects.clear()
	animals.clear()
	_impacts.clear()
	chop.release()
	rig.place(origin.to_local(wx, 0.0, wz), yaw, rig.pitch)
	# Nicht in einem Stamm landen: ein winziger Bewegungsschritt schiebt aus allen Stämmen.
	rig.move(PlayerMotion.Intent.new(), 1e-3)
	_apply_view()
	renderer.flush()
	crews.follow(rig.camera().global_position, wx, wz)
	crews.reset()
	report_body(true)


## Ein Platz knapp vor der Rodungsfront: [wx, wz, Blickrichtung] (Blick in den Wald); siehe
## [method FrontSpots.front_position].
func front_position(theta: float = 0.6) -> PackedFloat64Array:
	return FrontSpots.front_position(renderer, player_world(), theta)


## Am Rand des Konzessionsgebiets (Debug „weit draußen“); siehe [method FrontSpots.far_position].
func far_position(distance: float = 1.0e6) -> PackedFloat64Array:
	return FrontSpots.far_position(renderer, distance)


## Debug-Aktion aus dem Debug-Menü.
func debug_action(action: String) -> void:
	match action:
		"teleport_base":
			rig.set_flying(false)
			teleport(0.0, 0.0, BASE_YAW)
		"teleport_front":
			var f: PackedFloat64Array = front_position()
			rig.set_flying(false)
			teleport(f[0], f[1], f[2])
		"teleport_far":
			var g: PackedFloat64Array = far_position()
			teleport(g[0], g[1], g[2])
		"free_flight":
			if rig.in_vehicle():
				fleet.exit_vehicle()
			rig.set_flying(not rig.is_flying())
		"give_vehicles":
			GameManager.submit(GameCommand.debug("give_vehicles"))
	sync(true)


## Wände im Umkreis [param r] um [param center] (lokal) als [WallBoxes]-Liste: Gebäude des
## Basislagers und der Siedlung, Händlerstand, geparkte Fahrzeuge (Playtest-Rückmeldung
## 2026-11-30), Werks-Maschinen, Kraftwerke, Werkszaun (M5.7 Teil 3); einmal je Bild.
func walls_near(center: Vector3, r: float) -> PackedFloat32Array:
	var frame: int = Engine.get_process_frames()
	if frame != _walls_frame:
		_walls_frame = frame
		_walls_cache = fleet_view.walls(self)
		_walls_own = WallBoxes.count(_walls_cache)
		var tw: PackedFloat32Array = logs.trader_walls()
		tw.append_array(factory.walls())
		tw.append_array(works_link.walls())
		for i: int in WallBoxes.count(tw):
			var o: int = i * WallBoxes.STRIDE
			var c: Vector3 = origin.to_local(tw[o], 0.0, tw[o + 1])
			tw[o] = c.x
			tw[o + 1] = c.z
		_walls_cache.append_array(tw)
	return WallBoxes.near(_walls_cache, Vector2(center.x, center.z), r)


## Wände für den Spieler zu Fuß (Paket W): wie [method walls_near], aber begehbare Gebäude mit
## ihren Innenwänden (mit Höhe) statt des Grundrisses; [method floors_near] liefert die
## begehbaren Flächen (Böden, Treppen, Turm-Plattform).
func body_walls_near(center: Vector3, r: float) -> PackedFloat32Array:
	_update_body_lists()
	return WallBoxes.near(_body_walls, Vector2(center.x, center.z), r)


func floors_near(center: Vector3, r: float) -> PackedFloat32Array:
	_update_body_lists()
	return WallBoxes.near_floors(_body_floors, Vector2(center.x, center.z), r)


func _update_body_lists() -> void:
	var frame: int = Engine.get_process_frames()
	var key: String = fleet_view.interior_key()
	if frame == _body_frame and key == _body_key:
		return
	walls_near(Vector3.ZERO, 0.0)
	_body_frame = frame
	_body_key = key
	_body_walls = fleet_view.walls(self, false)
	_body_floors = PackedFloat32Array()
	fleet_view.player_lists(_body_walls, _body_floors)
	# Händlerstand, Werk und Werks-Lkw aus dem Wand-Zwischenspeicher (hinten angehängt).
	_body_walls.append_array(_walls_cache.slice(_walls_own * WallBoxes.STRIDE))


# --- Handholz (M5.7 Teil 2) ---------------------------------------------------------------


## Schwebende Anzeige zum Handholz melden ([signal logs_feedback]; ruft [InteractControl]).
func emit_logs_feedback(what: String, count: int, money: float, at: Vector3) -> void:
	logs_feedback.emit(what, count, money, at)


## Taste „Stämme“ (G): ablegen bzw. aufheben ([method InteractControl.logs_key]).
func logs_key() -> bool:
	return interact.logs_key()


## Hindernisse für Bodenfahrzeuge: Stämme und Felsen; mit arbeitendem Räumschild nur
## Felsen (die Bäume fällt das Schild).
func _vehicle_obstacles(center: Vector3, r: float) -> PackedVector3Array:
	return renderer.streamer.obstacles(center, r, not fleet.blade_active())


## Weltkoordinate der Füße (x, z) in 64 bit.
func player_world() -> PackedFloat64Array:
	return PackedFloat64Array([origin.world_x(rig.motion.pos), origin.world_z(rig.motion.pos)])


## Verlagert den Render-Ursprung, falls der Spieler zu weit weg ist.
func _maybe_rebase() -> void:
	var delta: Vector3 = origin.maybe_rebase(rig.motion.pos)
	if delta != Vector3.ZERO:
		_shift_all(delta)


func _shift_all(delta: Vector3) -> void:
	rig.shift_origin(delta)
	renderer.shift_origin(delta)
	extras.shift_origin(delta)
	fleet_view.shift_origin(delta)
	logs.shift_origin(delta)
	factory.shift_origin(delta)
	works_link.shift_origin(delta)
	interact.handover.shift_origin(delta)
	_walls_frame = -1
	_body_frame = -1
	crews.shift_origin(delta)
	chop.shift_origin(delta)
	inspector.position -= delta
	effects.clear()
	animals.clear()
	animals.center_offset = Vector2(origin.x, origin.z)
	shells.set_origin(Vector2(origin.x, origin.z))
	sky_view.shift_origin(delta)


# --- Fällen -------------------------------------------------------------------------------


## Reichweite des Werkzeugs in der Hand (m); im Fahrzeug die des Fahrzeug-Werkzeugs.
func reach() -> float:
	if rig.in_vehicle():
		return rig.vehicle.def.tool_reach + fleet.aim_extra()
	return REACH_SAW if rig.tool_kind() == ToolSwing.Kind.SAW else REACH_AXE


## Umweltprüfer zu Fuß in Werkzeug-Reichweite (Kontext-Hinweis „Bestechen“).
func inspector_in_reach() -> bool:
	if not inspector.visible or rig.in_vehicle():
		return false
	var p: Vector3 = inspector.feedback_position()
	var d: Vector2 = Vector2(p.x - rig.motion.pos.x, p.z - rig.motion.pos.z)
	return d.length() <= INSPECTOR_REACH + 1.0


## Ein Schlag mit dem Werkzeug auf das Ziel im Fadenkreuz. true, wenn etwas gefällt bzw.
## der Umweltprüfer bestochen wurde (oder im Finale übertaktet).
func use_tool() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished() or rig.station_lock:
		return false
	_last_strike_ms = Time.get_ticks_msec()
	if rig.in_vehicle():
		return fleet.use_tool()
	rig.swing_tool()
	var r: Array[Vector3] = rig.ray(rig.aim_screen_position())
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1].normalized()
	var t_ins: float = inspector.hit_distance(from, dir) if inspector.visible else -1.0
	var pick: ForestRenderer.Pick = renderer.pick(from, dir, reach())
	if t_ins >= 0.0 and t_ins <= INSPECTOR_REACH and t_ins <= pick.distance:
		if GameManager.submit(GameCommand.bribe()).ok:
			inspector_feedback.emit(inspector.feedback_position())
			sync()
			return true
	if pick.kind != ForestRenderer.PickKind.TREE:
		return strike_empty()
	return strike_tree(pick.tree, from, pick.point, rig.tool_kind())


## Ein Schlag auf den stehenden Baum [param tree] (Treffpunkt [param point], geschlagen von
## [param from]) mit dem Werkzeug [param kind] (Geräusch): Befehl `strike` mit der Zelle des
## Baums; der Core prüft (steht, in Reichweite), bucht den Ertrag und trägt die gefällten Bäume
## ein (Kerbe, Kette oder Schneise). Die Welt zeigt nur das Ergebnis.
func strike_tree(
	tree: ForestCells.TreeInfo, from: Vector3, point: Vector3, kind: ToolSwing.Kind
) -> bool:
	report_body()
	var res: CommandResult = GameManager.submit(
		GameCommand.strike(tree.gx, tree.gz, str(ToolSwing.Kind.keys()[kind]).to_lower())
	)
	if not res.ok:
		return false
	var trees: float = res.number("trees")
	strikes += 1
	var felled: Array[ForestCells.TreeInfo] = _resolve_cells(res.data.get("cells", []))
	var base: Vector3 = renderer.streamer.local_of(tree)
	if chop.on_hit(tree, from, res.number("notch"), res.number("per_hit"), not felled.is_empty()):
		AudioManager.play(AudioCues.TREE_CREAK, base + Vector3.UP * 2.0)
	var swath: PackedFloat64Array = HandFelled.numbers(res.data.get("swath", []), 3)
	if not swath.is_empty():
		renderer.streamer.refresh_area(swath[0], swath[1], swath[2])
	elif not felled.is_empty():
		renderer.streamer.refresh_trees(felled)
	AudioManager.play_tool_hit(kind)
	var toward: Vector3 = from - point
	# Am Treffpunkt (etwas vor der Rinde, auf dem Sichtstrahl), Profil je Werkzeug.
	var at: Vector3 = point + toward.normalized() * 0.06
	effects.hit(at, toward, HitFx.for_strike(kind, rig.tool_style()))
	rig.add_shake(SHAKE_CLICK)
	_animate_hand(felled)
	sync()
	click_feedback.emit(point + Vector3(0.0, 0.4, 0.0), res.number("earned"), trees)
	if not felled.is_empty() and res.number("fm") > 0.0:
		var cls: int = renderer.conc.world.class_index(str(res.data.get("class", "")))
		var key: String = renderer.conc.world.tree_classes[cls].name_key if cls >= 0 else ""
		wood_felled.emit(point + Vector3(0.0, 1.4, 0.0), res.number("fm"), key)
	return true


## Bäume zu den Zellen [[gx, gz], …] aus einem Befehlsergebnis (mit Arten der Darstellung).
func _resolve_cells(list: Variant) -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for e: Variant in list as Array:
		var c: PackedFloat64Array = HandFelled.numbers(e, 2)
		if c.is_empty():
			continue
		var t: ForestCells.TreeInfo = renderer.cells.tree_at(int(c[0]), int(c[1]))
		if t != null:
			out.append(t)
	return out


## Schlag ohne Baum: kein Ertrag (Konzept 3.1) – außer im Kettenzug-Finale (Befehl `click`).
func strike_empty() -> bool:
	var session: GameSession = GameManager.session
	if session.finale().active:
		var res: CommandResult = GameManager.submit(GameCommand.click())
		if res.ok:
			strikes += 1
			sync()
			var at: Vector3 = rig.camera().global_position + rig.forward() * 6.0
			click_feedback.emit(at, res.number("earned"), res.number("trees"))
			return true
	misses += 1
	missed.emit()
	return false


## true, wenn im Fadenkreuz ein fällbarer Baum oder der Umweltprüfer in Reichweite liegt.
## Liegt gerade ein Ziel in Reichweite im Fadenkreuz (Stand des letzten Bildes)?
func target_active() -> bool:
	return _target_active


func has_target() -> bool:
	if not GameManager.is_running():
		return false
	var r: Array[Vector3] = rig.ray(rig.aim_screen_position())
	var dir: Vector3 = r[1].normalized()
	if inspector.visible:
		var t_ins: float = inspector.hit_distance(r[0], dir)
		if t_ins >= 0.0 and t_ins <= INSPECTOR_REACH:
			return true
	if rig.in_vehicle() and rig.vehicle.def.tool != "grapple":
		return false
	return renderer.pick(r[0], dir, reach()).kind == ForestRenderer.PickKind.TREE


## Der anvisierte Baum (oder null), z. B. für Tests und Werkzeuge.
func target_tree() -> ForestCells.TreeInfo:
	var r: Array[Vector3] = rig.ray(rig.aim_screen_position())
	var p: ForestRenderer.Pick = renderer.pick(r[0], r[1], reach())
	return p.tree if p.kind == ForestRenderer.PickKind.TREE else null


## Richtet den Blick auf den Stamm von [param t] (Brusthöhe).
func aim_at(t: ForestCells.TreeInfo, height: float = 1.4) -> void:
	var cam: Vector3 = rig.camera().global_position
	var target: Vector3 = renderer.streamer.local_of(t) + Vector3(0.0, height, 0.0)
	var d: Vector3 = target - cam
	rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Stellt den Spieler [param dist] m vor den Baum [param t] (auf der Seite zur Kamera) und
## richtet den Blick auf den Stamm.
func step_to(t: ForestCells.TreeInfo, dist: float = 1.8) -> void:
	var base: Vector3 = renderer.streamer.local_of(t)
	var away: Vector3 = rig.motion.pos - base
	away.y = 0.0
	if away.length_squared() < 1e-6:
		away = Vector3(0.0, 0.0, 1.0)
	var stand: Vector3 = base + away.normalized() * dist
	rig.place(Vector3(stand.x, 0.0, stand.z), rig.yaw, rig.pitch)
	_apply_view()
	aim_at(t)


func _animate_hand(felled: Array[ForestCells.TreeInfo]) -> void:
	var eye: Vector3 = rig.camera().global_position
	var n: int = 0
	for t: ForestCells.TreeInfo in felled:
		if n >= HAND_FALLS:
			break
		var pos: Vector3 = renderer.streamer.local_of(t)
		var away: Vector3 = Vector3(pos.x - eye.x, 0.0, pos.z - eye.z)
		if away.length_squared() < 1e-4:
			away = rig.forward()
		# Der Zielbaum kippt vom Spieler weg (Konzept 3.2b), die Kette fächert seitlich auf.
		var side: float = _rng.randf_range(0.65, 1.15) * (1.0 if _rng.randf() < 0.5 else -1.0)
		if n == 0:
			side = _rng.randf_range(-0.15, 0.15)
		if effects.fall_tree(
			renderer.streamer.fall_mesh(t, eye),
			renderer.streamer.leaf_tint(t),
			pos,
			renderer.streamer.tree_basis(t),
			away.normalized().rotated(Vector3.UP, side),
			ForestCells.TREE_HEIGHT * t.height_scale()
		):
			n += 1
	if n > 0:
		animals.notice_felling(eye, rig.forward(), renderer.front_radius + 1.2)


## An der Front gefallene Bäume kippen über die Fall-Welle im Shader; hier werden nur für die
## nächsten der Aufprall (Staub, 3D-Geräusch, Bodenwackler) und die fliehenden Tiere geplant.
## Bäume, die eine Crew gerade bearbeitet, fallen dort selbst.
func _schedule_impacts(fresh: Array[ForestCells.TreeInfo]) -> void:
	if fresh.is_empty():
		return
	var eye: Vector3 = rig.camera().global_position
	var started: int = 0
	var delay: float = FallWave.DURATION_S * FallWave.TILT_END
	for t: ForestCells.TreeInfo in fresh:
		if started >= FALLS_PER_SYNC:
			break
		if renderer.streamer.reserved.has(t.key()):
			continue
		var pos: Vector3 = renderer.streamer.local_of(t)
		if Vector2(pos.x - eye.x, pos.z - eye.z).length() > FALL_RANGE:
			continue
		var h: float = ForestCells.TREE_HEIGHT * t.height_scale()
		var at: Vector3 = pos + FallWave.fall_direction(t.yaw) * h * FellingEffects.IMPACT_REACH
		_impacts.append([_clock + delay, at, clampf(h / 14.0, 0.3, 1.0)])
		started += 1
	if started > 0:
		animals.notice_felling(eye, rig.forward(), renderer.front_radius + 1.2)


func _run_impacts() -> void:
	while not _impacts.is_empty() and (_impacts[0][0] as float) <= _clock:
		var e: Array = _impacts.pop_front()
		var at: Vector3 = e[1]
		var strength: float = e[2]
		effects.dust(at, clampf(strength * 1.4, 0.6, 1.6))
		_on_fall_impact(at, strength)


## Maschinen-Statisten als Luftbild-Kulisse: erst ab [constant EXTRAS_MIN_HEIGHT]; die
## Augenhöhe wählt nur, welche Arten zu sehen sind. Größe immer Echtmaßstab (Konzept 0c.3).
func _update_extras(state: GameState, _progress_stage: int) -> void:
	var h: float = rig.current_eye_height()
	var stage: int = floori(ViewEnvelope.stage_of(h) + 1e-4)
	var counts: PackedInt32Array = MachineExtras.counts(extras.kinds, state, stage)
	if h < EXTRAS_MIN_HEIGHT:
		counts.fill(0)
	for i: int in mini(counts.size(), extras.kinds.size()):
		if EXTRAS_CREW_COVERED.has(extras.kinds[i].id):
			counts[i] = 0
	extras.update(counts, stage, renderer.clear_radius)


## Anteil stehenden Waldes im 150-m-Umkreis um den Spieler (Ambiente, Konzept 5.6).
func local_forest_share() -> float:
	if not GameManager.is_running():
		return -1.0
	var pw: PackedFloat64Array = player_world()
	var hits: Array[bool] = []
	for o: Vector2 in AudioMix.forest_sample_offsets():
		var wx: float = pw[0] + o.x
		var wz: float = pw[1] + o.y
		hits.append(renderer.is_forest_at(wx, wz) and renderer.terrain.water_depth(wx, wz) <= 0.3)
	return AudioMix.forest_share_of(hits)


## Effekte vorführen, ohne den Spielstand zu ändern (Benchmark): die nächsten stehenden
## Bäume vor der Kamera kippen, dazu Späne und ein Tier.
func demo_felling() -> void:
	var free_slots: int = FellingEffects.MAX_FALLING - effects.falling_count()
	if free_slots <= 0:
		return
	var eye: Vector3 = rig.camera().global_position
	var fwd: Vector3 = rig.forward()
	var cands: Array[ForestCells.TreeInfo] = []
	for t: ForestCells.TreeInfo in renderer.streamer.standing_near(eye, 60.0, 200):
		var d: Vector3 = renderer.streamer.local_of(t) - eye
		if Vector3(d.x, 0.0, d.z).normalized().dot(fwd) > 0.7:
			cands.append(t)
	cands.shuffle()
	for i: int in mini(free_slots, cands.size()):
		var t: ForestCells.TreeInfo = cands[i]
		var pos: Vector3 = renderer.streamer.local_of(t)
		var dir: Vector3 = Vector3(pos.x - eye.x, 0.0, pos.z - eye.z).normalized()
		effects.fall_tree(
			renderer.streamer.fall_mesh(t, eye),
			renderer.streamer.leaf_tint(t),
			pos,
			renderer.streamer.tree_basis(t),
			dir.rotated(Vector3.UP, 0.9),
			ForestCells.TREE_HEIGHT * t.height_scale()
		)
		effects.chips(pos + Vector3.UP, eye - pos)
	if animals.alive_count() < 2:
		animals.spawn(eye, fwd, renderer.front_radius + 1.2)


func _on_fall_impact(pos: Vector3, strength: float) -> void:
	AudioManager.play_tree_fall(pos, strength)
	var d: float = pos.distance_to(rig.camera().global_position)
	rig.add_shake(SHAKE_IMPACT * strength * clampf(1.0 - d / SHAKE_IMPACT_RANGE, 0.0, 1.0))


# --- Bild ---------------------------------------------------------------------------------


func _process(delta: float) -> void:
	var t0: int = FrameProf.begin()
	_maybe_rebase()
	FrameProf.end("rebase", t0)
	sky_view.update(delta)
	_apply_view()
	chain_pull.update(
		GameManager.is_running() and GameManager.session.finale().active,
		renderer.front_radius,
		delta
	)
	_clock += delta
	_wave_since += delta
	t0 = FrameProf.begin()
	renderer.update_wave(
		FallWave.display_felled(_wave_prev, _wave_now, _wave_since, Simulation.TICK_DT)
	)
	FrameProf.end("wave", t0)
	_run_impacts()
	_process_hold(delta)
	chop.update(delta, rig.motion.pos, reach())
	if not is_equal_approx(chop.progress(), _chop_shown):
		_chop_shown = chop.progress()
		chop_progress_changed.emit(_chop_shown)
	_hover_acc += delta
	if _hover_acc < HOVER_INTERVAL:
		return
	_hover_acc = 0.0
	_emit_scale()
	var active: bool = input_enabled and has_target()
	if active != _target_active:
		_target_active = active
		target_changed.emit(active)


func _process_hold(delta: float) -> void:
	if not _holding or not input_enabled or rig.station_lock:
		_hold_acc = 0.0
		return
	_hold_acc += delta
	var period: float = 1.0 / _hold_rate()
	while _hold_acc >= period:
		_hold_acc -= period
		use_tool()


## Schläge/s beim Halten: zu Fuß der Schlagtakt des Charakters (M5.8, erschöpft langsamer,
## [method Character.cadence]), im Fahrzeug [constant HOLD_RATE].
func _hold_rate() -> float:
	if rig.in_vehicle() or not GameManager.is_running():
		return HOLD_RATE
	var s: GameSession = GameManager.session
	var p: PlayerState = s.state.player(GameManager.local_player())
	if p == null or not s.defs.progress.enabled:
		return HOLD_RATE
	return clampf(
		Character.cadence(s.defs, p, Character.mods(s.defs, s.state, p)), 0.5, HOLD_RATE * 2.0
	)


func _unhandled_input(event: InputEvent) -> void:
	if (
		input_enabled
		and InputMap.has_action("interact")
		and event.is_action_pressed("interact", false, true)
	):
		interact.press()
		get_viewport().set_input_as_handled()
		return
	if InputMap.has_action("interact") and event.is_action_released("interact"):
		interact.release()
	if (
		input_enabled
		and InputMap.has_action("drop_logs")
		and event.is_action_pressed("drop_logs", false, true)
	):
		logs_key()
		get_viewport().set_input_as_handled()
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		_holding = false
		return
	if not input_enabled or rig.station_lock or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	_holding = true
	_hold_acc = 0.0
	if Time.get_ticks_msec() - _last_strike_ms >= int(1000.0 / MAX_CLICK_RATE):
		use_tool()
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_holding = false


## Maßstab der Bildmitte melden (nur bei Änderung über 1 %).
func _emit_scale() -> void:
	var info: Vector3 = scale_info()
	var key: Vector3 = Vector3(info.x, snappedf(info.y, maxf(info.y * 0.01, 1e-6)), info.z)
	if key == _scale_sent:
		return
	_scale_sent = key
	scale_changed.emit(info.x > 0.5, info.y, info.z)


## (sichtbar 0/1, Meter je Bildpunkt, Kachelgröße) für die Bildmitte; ab
## [constant SCALE_MIN_HEIGHT] Augenhöhe.
func scale_info() -> Vector3:
	var h: float = rig.current_eye_height()
	if h < SCALE_MIN_HEIGHT:
		return Vector3.ZERO
	var cam: Camera3D = rig.camera()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var r: Array[Vector3] = rig.ray(vp_size * 0.5)
	var dist: float = ForestRenderer.ground_hit_distance(r[0], r[1].normalized())
	if dist <= 0.0:
		return Vector3.ZERO
	var mpp: float = ScaleMath.meters_per_pixel(dist, cam.fov, vp_size.y)
	# Gebrochene Stufe mit kleiner Toleranz: 300 m in float32 sind 299,99998 m.
	var stage: int = floori(ViewEnvelope.stage_of(h) + 1e-4)
	var level: int = clampi(stage - 2, 0, ForestRenderer.TILE_LEVELS.size() - 1)
	return Vector3(1.0, mpp, renderer.tile_size(level))


## Umweltprüfer an den Ort, den der Core beim Erscheinen festgelegt hat (Weltkoordinaten,
## Bezugsspieler; `docs/MULTIPLAYER.md` Abschnitt 3 Punkt 8).
func _sync_inspector(e: GameSession.EventStatus) -> void:
	if rig.current_eye_height() > 30.0:
		# In der Höhe wäre die Figur winzig; die HUD-Karte bleibt.
		inspector.visible = false
		return
	var st: GameState = GameManager.session.state
	var on: bool = e.inspector_visible and st.inspector_player != ""
	if on:
		inspector.position = origin.to_local(st.inspector_x, 0.0, st.inspector_z)
		inspector.position.y = renderer.ground_y(inspector.position)
		inspector.rotation = Vector3(0.0, st.inspector_yaw, 0.0)
	inspector.visible = on


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_thresholds = PackedFloat64Array()
	_jump_pending = true
	_adopt_state(GameManager.session.state)
	sync(true)


## Übernimmt Spielerposition und von Hand gefällte Bäume aus dem Spielstand.
func _adopt_state(st: GameState) -> void:
	_hand = st.hand
	renderer.hand = _hand
	renderer.streamer.hand = _hand
	renderer.set_felled_trees(st.pattern_view(renderer.conc))
	renderer.streamer.refresh_all()
	if rig.in_vehicle():
		rig.exit_vehicle(rig.motion.pos, rig.yaw)
	rig.motion.parachute = false
	var me: PlayerState = st.player(GameManager.local_player())
	if me == null:
		me = st.host()
	var seat: String = me.vehicle
	var px: float = me.x
	var pz: float = me.z
	var pyaw: float = me.yaw
	teleport(px, pz, pyaw)
	fleet.adopt(st, seat)


## Lange Pause im Spiel: Der Überhang zählt als Sprung.
func _on_offline_applied(_offline: Simulation.OfflineResult) -> void:
	_jump_pending = true
	sync(true)


## Debug-Aktionen (Sprünge, Vorspulen) ohne Fall-Animation. Das Signal kommt vor
## [signal GameManager.ticked].
func _on_debug_applied(_action: String) -> void:
	_jump_pending = true


## Grafik-Stufe anwenden (M5.5 Teil 6): Einzelbaum-Radius, Schatten, Gras, Crew-Animation.
## Wirkt sofort; Chunks und Kacheln folgen mit dem nächsten Bild.
func apply_quality(q: GraphicsQuality) -> void:
	quality = q if q != null else GraphicsQuality.new()
	renderer.streamer.radius_scale = quality.trees_radius_scale()
	renderer.streamer.near_radius = quality.near_radius()
	renderer.grass().enabled = quality.grass()
	if sky_view != null:
		sky_view.apply_quality(quality)
	if crews != null:
		crews.stop_motion = quality.crew_stop_motion()


## Kamera-Lage auf Nebel, Himmel, Schatten, Boden und Streaming übertragen (jedes Bild).
func _apply_view() -> void:
	var cam: Camera3D = rig.camera()
	var v: ViewEnvelope.View = rig.view()
	var eye: Vector3 = cam.global_position if cam.is_inside_tree() else rig.motion.pos
	var t0: int = FrameProf.begin()
	renderer.follow_view(eye, cam.far, v.height)
	FrameProf.end("follow_view", t0)
	t0 = FrameProf.begin()
	extras.follow(eye)
	FrameProf.end("extras", t0)
	t0 = FrameProf.begin()
	if crews != null:
		crews.follow(eye, origin.world_x(rig.motion.pos), origin.world_z(rig.motion.pos))
		chain_pull.follow(eye, origin.world_x(rig.motion.pos), origin.world_z(rig.motion.pos))
	FrameProf.end("crews", t0)
	t0 = FrameProf.begin()
	var sun: DirectionalLight3D = look.sun
	var shadows: bool = v.shadows and quality.shadows()
	if sun != null and sun.shadow_enabled != shadows:
		look.set_shadows(shadows)
	look.apply(v.fog_density, v.space, v.height)
	renderer.set_haze(ViewEnvelope.far_haze(cam.far), look.haze_color())
	shells.follow(eye, renderer.ground_half_size())
	var sun_dir: Vector3 = sun.global_transform.basis.z if sun != null else Vector3.UP
	shells.apply(v.height, v.space, sun_dir)
	FrameProf.end("look_shells", t0)

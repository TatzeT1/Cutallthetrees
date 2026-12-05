class_name PlayerRig
extends Node3D
## Spieler-Körper in der Ego-Sicht (M5.5 Teil 1, Konzept 2.1–2.3). Ersetzt das
## `FirstPersonRig` mit seinen festen Standorten und der Aufstiegsfahrt.
##
## Aufbau: Rig (Füße, lokale Koordinaten zum [WorldOrigin]) → Body (Kurs; trägt später das
## Fahrzeug) → Head (Augenhöhe) → Camera3D (Nicken) → Werkzeug ([HeldTool]).
## - Umsehen **immer** mit der Maus, solange sie gefangen ist (kein Tastendruck nötig); die
##   Welt fängt und befreit die Maus ([method GameWorld.set_mouse_captured]).
## - Bewegung über [PlayerMotion] (reine Logik): WASD, Umschalt = Sprint, Leertaste =
##   Springen; Stämme blockieren (Hindernisse liefert [member obstacle_source]).
## - Debug „Freiflug“ ([member PlayerMotion.flying]): Leertaste steigt, Strg/C sinkt.
## - Sicht-Parameter (Nah-/Fernebene, Nebel, Weltraum-Anteil) folgen stetig der Augenhöhe
##   über Grund ([ViewEnvelope]).
## - **Fahrzeuge** (M5.5 Teil 3): [method enter_vehicle] setzt den Körper auf den Sitz eines
##   [VehicleMotion]; die Eingaben steuern dann das Fahrzeug, der Cockpitrahmen hängt an der
##   Kamera, das Werkzeug ist weg. Bodenfahrzeuge: Kopf frei, er dreht mit dem Fahrzeug mit.
##   Schweber und Flügler: Blick = Kurs. Sind die Eingaben gesperrt (Menü), fliegt der
##   Autopilot. [method bail_out] = Absprung mit Fallschirm ([member PlayerMotion.parachute]).
## - **Verfolgerkamera** (Playtest-Runde 2, Paket A): Im Fahrzeug steht die Kamera schräg
##   hinten oben ([ChaseCam]) und zeigt das Hero-Modell mit der Spielfigur ([DrivenVehicle]);
##   Mausblick umkreist das Fahrzeug, rechte Maustaste frei, Mausrad zoomt. Taste V schaltet auf
##   den Cockpitrahmen (optional) und zurück ([member chase_view]).

const MOUSE_SENSITIVITY: float = 0.0028
const PITCH_MIN: float = -85.0
const PITCH_MAX: float = 85.0
## Umkreis (m), in dem Stämme als Hindernisse abgefragt werden.
const OBSTACLE_RADIUS: float = 2.6
## Fahrzeug-Werkzeuge, die per Tablet ausgelöst werden (Abwurf, Laser): Im Cockpit liegt dann
## das Tablet in der Hand.
const TABLET_TOOLS: PackedStringArray = ["drop"]
## Kleinster Radius (m) der Sichtschneise der Verfolgerkamera durch die Bäume.
const CHASE_CUT_MIN: float = 2.5
## Geschwindigkeit, mit der das Schwanken ein- und ausblendet (Anteil je Sekunde).
const SWAY_RATE: float = 0.2

## Zuletzt gesetzter Wert von `chase_eye` (für Tests: headless liefert der RenderingServer
## globale Shader-Werte nicht zurück).
static var chase_eye_written: Vector4 = Vector4.ZERO

## Blickrichtung in der Welt (rad, wie rotation.y; 0 = −Z) und Nicken.
var yaw: float = 0.0
var pitch: float = deg_to_rad(-4.0)
var motion: PlayerMotion = PlayerMotion.new()
## false: keine Bewegung und kein Umsehen (Dialoge, Menüs, Endsequenz).
var controls_enabled: bool = true
## true: der Spieler steht an einem Gym-Gerät (M5.10 Teil B4): keine Bewegung, kein Blick; die
## Kamera der Übung ersetzt die Ego-Kamera ([GymControl]).
var station_lock: bool = false
## true: Das Werkzeug bleibt in seiner Pose stehen (Screenshots).
var freeze_tool: bool = false
## Liefert Stamm-Hindernisse: func(center: Vector3, radius: float) -> PackedVector3Array.
var obstacle_source: Callable = Callable()
## Mausempfindlichkeit (Faktor) und Y-Umkehr (Einstellungen).
var sensitivity: float = 1.0
var invert_y: bool = false
## Fahrzeug, in dem der Spieler sitzt (null = zu Fuß), und seine ID.
var vehicle: VehicleMotion = null
## Weltgrenze ([WorldBorder]) und Render-Ursprung (lokal -> Welt): sanftes Zurückschieben für
## Laufen, Fliegen und Fahrzeuge ([method _apply_border]); die Welt setzt beides.
var border: WorldBorder = null
var border_origin: WorldOrigin = null
## true, solange die Grenze den Spieler im letzten Bild zurückgeschoben hat.
var border_pushed: bool = false
var vehicle_id: String = ""
## Liefert Hindernisse für Bodenfahrzeuge (wie [member obstacle_source], größerer Umkreis).
var vehicle_obstacle_source: Callable = Callable()
## true: Das Fahrzeug steht still, auch der Autopilot ruht (Screenshots, Benchmark).
var vehicle_frozen: bool = false
## Liefert Wände (Gebäude, Händlerstand, geparkte Fahrzeuge) als [WallBoxes]-Liste in lokalen
## Koordinaten: func(center: Vector3, radius: float) -> PackedFloat32Array (M5.7 Teil 2).
var wall_source: Callable = Callable()
## Zu Fuß (Paket W): Wände mit Innenwänden der begehbaren Gebäude und begehbare Flächen
## ([WallBoxes]); gleiche Signatur wie [member wall_source]. Ungültig = [member wall_source]
## bzw. keine Flächen.
var body_wall_source: Callable = Callable()
var floor_source: Callable = Callable()
## Getragene Stämme (Trage an der Kamera, Handkarren vor den Füßen; M5.7 Teil 2).
var carry_view: CarryView = null
## Verfolgerkamera (Playtest-Runde 2, Paket A): Logik, gewünschte Sicht (true = Verfolger,
## false = Cockpit, Taste V), ob sie gerade aktiv ist (nur lesen) und das sichtbare eigene
## Fahrzeug (null zu Fuß; nur lesen).
var chase: ChaseCam = ChaseCam.new()
var chase_view: bool = true
var chase_on: bool = false
var driven: DrivenVehicle = null

## Werkzeug unter Menüs und Dialogen ausblenden (Paket Q, M8: die Axt ragte neben dem
## Klemmbrett ins Bild); unabhängig von [method set_tool_hidden].
var tool_covered: bool = false:
	set(v):
		if v != tool_covered:
			tool_covered = v
			if _tool != null:
				set_tool_hidden(_tool_hidden)

## Ziel des leichten Schwankens 0..1 (Bier, Flachmann; M6 Teil 1, [ConsumeFx.look]); die Kamera
## blendet weich dorthin über.
var sway_target: float = 0.0
## Verbrauchsgüter in der Hand (Trinken, Rauchpause), hängt an der Kamera.
var consume_view: ConsumeView = null

## Sprint erlaubt (M5.8: erschöpft kein Sprint, [method Character.can_sprint]) und zuletzt
## gesprintet (Sprint-Bit des Befehls `body`, kostet im Core Ausdauer).
var sprint_allowed: bool = true
var last_sprint: bool = false
var _body: Node3D
var _head: Node3D
var _camera: Camera3D
var _tool: HeldTool
var _view: ViewEnvelope.View = ViewEnvelope.at(ViewEnvelope.EYE_HEIGHT)
var _tool_level: int = 0
var _tool_level_set: bool = false
## true, solange im Fahrzeug das Tablet in der Hand liegt (Fahrzeug-Werkzeug Abwurf/Laser).
var _vehicle_tablet: bool = false
var _tool_hidden: bool = false
var _shake: CameraShake = CameraShake.new()
var _shake_applied: bool = false
var _sway_k: float = 0.0
var _sway_t: float = 0.0
var _sway_applied: bool = false
var _last_flat: Vector2 = Vector2.ZERO
var _frame: Node3D = null
## Kranarm in der Harvester-Kabine (nur beim Harvester sichtbar).
var _arm: HarvesterArm = null
## Radius der Sichtschneise (0 = aus) für [method _set_chase_cut]. Startet unbekannt (-1),
## damit der erste Aufruf je Rig einen veralteten globalen Wert sicher löscht.
var _cut_radius: float = -1.0


func _init() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, ViewEnvelope.EYE_HEIGHT, 0.0)
	_body.add_child(_head)
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = ViewEnvelope.FOV
	_head.add_child(_camera)
	_tool = CockpitFrames.build(CockpitFrames.Frame.TOOL) as HeldTool
	_camera.add_child(_tool)
	consume_view = ConsumeView.new()
	consume_view.blocked = func() -> bool: return not controls_enabled
	consume_view.allowed = func() -> bool: return vehicle == null and not chase_on
	_camera.add_child(consume_view)
	consume_view.started.connect(_refresh_tool)
	consume_view.finished.connect(_on_consume_finished)
	_tool.set_kind(ToolSwing.kind_for(0, HeldTool.foot_style(0)))
	carry_view = CarryView.new()
	_body.add_child(carry_view)
	carry_view.build(_camera)
	set_look(yaw, pitch)
	_apply_view()


func _ready() -> void:
	_camera.make_current()
	_clear_chase_cut()


## Die Sichtschneise ist ein globaler Shader-Parameter und überlebt den Abbau der Welt (Titel,
## Laden). Beim Verlassen des Baums deshalb immer hart löschen.
func _exit_tree() -> void:
	_clear_chase_cut()


func _clear_chase_cut() -> void:
	_cut_radius = -1.0
	_set_chase_cut(Vector3.ZERO, Vector3.ZERO, 0.0)


func camera() -> Camera3D:
	return _camera


# --- Lage ---------------------------------------------------------------------------------


## Setzt die Füße (lokal, x/z) und Blickrichtung (rad). Zu Fuß steht der Spieler auf dem Boden
## (bzw. schwimmt); im Freiflug bleibt die Höhe [param local_pos].y, mindestens Bodenhöhe.
## Begehbare Flächen (Paket W): Der Spieler steht auf der höchsten Fläche, die höchstens
## [constant InteriorLayout.PLINTH_MAX] über [param local_pos].y bzw. dem Gelände liegt (Hausboden,
## Podest; y = Plattformhöhe stellt ihn auf den Turm, y = 0 unter den Turm).
func place(local_pos: Vector3, p_yaw: float, p_pitch: float = deg_to_rad(-4.0)) -> void:
	motion.floors = PackedFloat32Array()
	if floor_source.is_valid():
		motion.floors = floor_source.call(local_pos, 2.0)
	var reach: float = maxf(local_pos.y, motion.floor_at(local_pos.x, local_pos.z))
	var floor_y: float = motion.support_at(
		local_pos.x, local_pos.z, reach + InteriorLayout.PLINTH_MAX
	)
	motion.on_floor_surface = floor_y > motion.floor_at(local_pos.x, local_pos.z)
	var y: float = maxf(local_pos.y, floor_y) if motion.flying else floor_y
	motion.pos = Vector3(local_pos.x, y, local_pos.z)
	motion.vel = Vector3.ZERO
	motion.on_ground = y <= floor_y + 1e-3
	position = motion.pos
	_last_flat = Vector2(local_pos.x, local_pos.z)
	set_look(p_yaw, p_pitch)
	_apply_view()


## Der Render-Ursprung wurde verlagert: lokale Lage um −[param delta] verschieben.
func shift_origin(delta: Vector3) -> void:
	chase.shift(delta)
	if vehicle != null:
		vehicle.pos -= delta
	motion.pos -= delta
	position = motion.pos
	_last_flat -= Vector2(delta.x, delta.z)


## Boden unter dem Spieler (Gelände); die Welt setzt ihn beim Start.
func set_ground(ground: PlayerMotion.Ground) -> void:
	motion.ground = ground
	place(motion.pos, yaw, pitch)


## Setzt die Blickrichtung (rad); das Nicken wird begrenzt.
func set_look(p_yaw: float, p_pitch: float) -> void:
	yaw = wrapf(p_yaw, -PI, PI)
	if chase_on:
		pitch = ChaseCam.clamp_pitch(p_pitch)
	else:
		pitch = clampf(p_pitch, deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	_body.rotation = Vector3(0.0, yaw, 0.0)
	_head.rotation = Vector3.ZERO
	if not chase_on:
		_camera.rotation = Vector3(pitch, 0.0, 0.0)
	elif vehicle != null:
		update_vehicle_view(0.0)


## Blickrichtung in der Welt (rad).
func world_yaw() -> float:
	return yaw


## Blickrichtung (waagerecht, normiert).
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Strahl von der Kamera durch einen Bildschirmpunkt: [Ursprung, Richtung].
func ray(screen_pos: Vector2) -> Array[Vector3]:
	return [_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos)]


## Zielpunkt fürs Fällen: immer die Bildmitte (Fadenkreuz).
func aim_screen_position() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5


## Augenhöhe über dem Boden (m).
func current_eye_height() -> float:
	return motion.pos.y + ViewEnvelope.EYE_HEIGHT - ground_height()


## Geländehöhe unter den Füßen (m, lokal).
func ground_height() -> float:
	return motion.ground.height(motion.pos.x, motion.pos.z)


## Aktuelle Sicht (Nah-/Fernebene, Nebel, Weltraum-Anteil, Schatten).
func view() -> ViewEnvelope.View:
	return _view


func fog_density() -> float:
	return _view.fog_density


func space_factor() -> float:
	return _view.space


func is_flying() -> bool:
	return motion.flying


## Debug „Freiflug“ an/aus; beim Ausschalten fällt der Spieler zurück auf den Boden.
func set_flying(on: bool) -> void:
	motion.flying = on
	if _tool != null:
		set_tool_hidden(_tool_hidden)
	if not on:
		motion.on_ground = motion.pos.y <= motion.floor_at(motion.pos.x, motion.pos.z) + 1e-3
		motion.vel = Vector3.ZERO


## Hebt den Spieler im Freiflug auf [param height] Meter Augenhöhe.
func set_height(height: float) -> void:
	var floor_y: float = motion.floor_at(motion.pos.x, motion.pos.z)
	motion.pos.y = maxf(ground_height() + height - ViewEnvelope.EYE_HEIGHT, floor_y)
	motion.on_ground = motion.pos.y <= floor_y + 1e-3
	position = motion.pos
	_apply_view()


# --- Bewegung ------------------------------------------------------------------------------


## Ein Bild Bewegung mit der Eingabe [param intent] (Tests rufen das direkt). Im Fahrzeug
## steuert sie das Fahrzeug.
func move(intent: PlayerMotion.Intent, delta: float) -> void:
	if vehicle != null:
		_drive_vehicle(intent, delta, false)
		return
	intent.yaw = yaw
	var obstacles: PackedVector3Array = PackedVector3Array()
	if obstacle_source.is_valid() and not motion.flying:
		obstacles = obstacle_source.call(
			motion.pos, OBSTACLE_RADIUS + motion.ground_speed() * delta
		)
	var walls: PackedFloat32Array = PackedFloat32Array()
	var floors: PackedFloat32Array = PackedFloat32Array()
	var reach: float = OBSTACLE_RADIUS + motion.ground_speed() * delta
	if not motion.flying:
		var src: Callable = body_wall_source if body_wall_source.is_valid() else wall_source
		if src.is_valid():
			walls = src.call(motion.pos, reach)
		if floor_source.is_valid():
			floors = floor_source.call(motion.pos, reach)
	motion.step(intent, delta, obstacles, walls, floors)
	_apply_border(delta)
	carry_view.animate(motion.ground_speed())
	position = motion.pos
	_apply_view()


## Eingabe aus den Input-Aktionen lesen.
func read_intent() -> PlayerMotion.Intent:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	it.sprint = Input.is_action_pressed("sprint") and sprint_allowed
	last_sprint = it.sprint and it.move != Vector2.ZERO and vehicle == null
	it.jump = Input.is_action_pressed("jump") and not motion.flying
	var up: float = 1.0 if Input.is_action_pressed("jump") else 0.0
	var down: float = 1.0 if Input.is_action_pressed("descend") else 0.0
	it.vertical = up - down
	return it


func _process(delta: float) -> void:
	_sync_orbit()
	if controls_enabled and not station_lock:
		move(read_intent(), delta)
	elif vehicle != null:
		_drive_vehicle(PlayerMotion.Intent.new(), delta, true)
	_animate_tool(delta)
	_apply_shake(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or station_lock or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and chase_on:
		_chase_mouse(mb)
		return
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null:
		look_by(mm.relative)


## Freies Umkreisen endet, sobald im Spiel (Maus gefangen) die rechte Maustaste nicht mehr
## gehalten wird, auch wenn das Loslassen-Ereignis ausblieb (Esc-Menü, GUI hat es verbraucht).
func _sync_orbit() -> void:
	if (
		chase.orbiting
		and controls_enabled
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	):
		chase.orbiting = false


## Verfolgersicht: Mausrad zoomt, rechte Maustaste umkreist frei.
func _chase_mouse(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if mb.pressed:
				chase.zoom_by(-1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				chase.zoom_by(1.0)
		MOUSE_BUTTON_RIGHT:
			chase.orbiting = mb.pressed
		_:
			return
	get_viewport().set_input_as_handled()


## Umsehen um die Mausbewegung [param rel] (Bildpunkte). In der Verfolgersicht mit gehaltener
## rechter Maustaste: Kamera frei um das Fahrzeug, Blick (Kurs) bleibt.
func look_by(rel: Vector2) -> void:
	var k: float = MOUSE_SENSITIVITY * sensitivity
	var dy: float = rel.y * k * (-1.0 if invert_y else 1.0)
	if chase_on and chase.orbiting:
		chase.orbit_yaw = wrapf(chase.orbit_yaw - rel.x * k, -PI, PI)
		chase.orbit_pitch = clampf(chase.orbit_pitch - dy, -1.2, 1.2)
		return
	set_look(yaw - rel.x * k, pitch - dy)


func _apply_view() -> void:
	_view = ViewEnvelope.at(current_eye_height())
	if chase_on:
		var planes: Vector2 = chase.clip_planes(_view.near, _view.far)
		_camera.near = planes.x
		_camera.far = planes.y
	else:
		_camera.near = _view.near
		_camera.far = _view.far
	var sc: float = CockpitFrames.frame_scale(_view.near)
	if not is_equal_approx(_tool.view_scale, sc):
		_tool.view_scale = sc
		_tool.refresh()
	if _frame != null:
		_frame.scale = Vector3.ONE * sc


# --- Fahrzeuge -----------------------------------------------------------------------------


func in_vehicle() -> bool:
	return vehicle != null


## Setzt den Spieler auf den Sitz von [param vm] (Fahrzeug [param id]).
func enter_vehicle(id: String, vm: VehicleMotion) -> void:
	if vehicle != null:
		_leave_vehicle_view()
	vehicle = vm
	vehicle_id = id
	motion.flying = false
	motion.parachute = false
	motion.vel = Vector3.ZERO
	_vehicle_tablet = TABLET_TOOLS.has(vm.def.tool) if vm.def != null else false
	if _vehicle_tablet:
		_tool.set_kind(ToolSwing.Kind.TABLET)
	driven = DrivenVehicle.new()
	driven.top_level = true
	add_child(driven)
	driven.build(id)
	var sz: Vector2 = driven.size()
	chase.setup(sz.x, sz.y)
	_apply_vehicle_view(vm.heading)
	_sync_to_vehicle()
	update_vehicle_view(0.0)


## Taste V: Verfolgersicht ↔ Cockpit (im Fahrzeug sofort, sonst beim nächsten Einsteigen).
func toggle_view() -> void:
	chase_view = not chase_view
	if vehicle != null:
		_apply_vehicle_view(yaw)
		update_vehicle_view(0.0)


## Sicht im Fahrzeug nach [member chase_view] einrichten (Blick [param p_yaw]).
func _apply_vehicle_view(p_yaw: float) -> void:
	_drop_frame()
	chase_on = chase_view
	driven.visible = chase_on
	if chase_on:
		_tool.visible = false
		_camera.top_level = true
		chase.reset()
		set_look(p_yaw, deg_to_rad(ChaseCam.PITCH_DEFAULT_DEG))
	else:
		_reset_camera()
		_tool.visible = _vehicle_tablet and not _tool_off()
		_frame = CockpitFrames.build(VehicleModels.frame_of(vehicle_id))
		_frame.name = "Cockpit"
		_camera.add_child(_frame)
		_arm = null
		for n: Node in _frame.find_children("*", "HarvesterArm", true, false):
			var arm: HarvesterArm = n as HarvesterArm
			arm.visible = vehicle_id == "harvester"
			if arm.visible:
				_arm = arm
		set_look(p_yaw, pitch)
	_apply_view()


## Kamera zurück an den Kopf (Ego-Sicht).
func _reset_camera() -> void:
	chase_on = false
	_camera.top_level = false
	_camera.transform = Transform3D(Basis.from_euler(Vector3(pitch, 0.0, 0.0)), Vector3.ZERO)


## Verfolgersicht und sichtbares Fahrzeug abbauen (Aussteigen, Absprung).
func _leave_vehicle_view() -> void:
	_drop_frame()
	if driven != null:
		driven.queue_free()
		driven = null
	if chase_on:
		pitch = deg_to_rad(-4.0)
		_reset_camera()
	_set_chase_cut(Vector3.ZERO, Vector3.ZERO, 0.0)


## Fahrzeug von außen und Verfolgerkamera auf den Stand des Bildes bringen ([param dt] s seit
## dem letzten; 0 = ohne Nachziehen).
func update_vehicle_view(dt: float) -> void:
	if vehicle == null or driven == null:
		return
	var frame: Transform3D = _parent_frame()
	driven.follow(vehicle, vehicle.surface_at, dt, frame)
	if not chase_on:
		_set_chase_cut(Vector3.ZERO, Vector3.ZERO, 0.0)
		return
	var walls: PackedFloat32Array = PackedFloat32Array()
	if wall_source.is_valid():
		walls = wall_source.call(vehicle.pos, chase.base_distance() + 4.0)
	chase.update(vehicle.pos, yaw, pitch, dt, vehicle.surface_at, walls)
	var xf: Transform3D = frame * chase.transform()
	if _shake.is_active():
		xf.basis = xf.basis * Basis.from_euler(_shake.angles())
	if is_inside_tree():
		_camera.global_transform = xf
	else:
		_camera.transform = xf
	var center: Vector3 = frame * (vehicle.pos + Vector3.UP * chase.height * 0.3)
	_set_chase_cut(xf.origin, center, maxf(CHASE_CUT_MIN, chase.height * 0.8 + chase.length * 0.12))
	_apply_view()


## Sichtschneise durch die Bäume (Shader-Globale aus `chase_cut.gdshaderinc`): Kamera
## [param eye], Fahrzeug [param target] (Welt), Radius [param radius] (0 = aus).
func _set_chase_cut(eye: Vector3, target: Vector3, radius: float) -> void:
	if radius <= 0.0 and _cut_radius == 0.0:
		return
	_cut_radius = radius
	chase_eye_written = Vector4(eye.x, eye.y, eye.z, radius)
	RenderingServer.global_shader_parameter_set("chase_eye", chase_eye_written)
	RenderingServer.global_shader_parameter_set(
		"chase_target", Vector4(target.x, target.y, target.z, 0.0)
	)


## Lage des Eltern-Knotens (Welt) für die obersten Knoten Kamera und Fahrzeug.
func _parent_frame() -> Transform3D:
	var p: Node3D = get_parent_node_3d()
	return p.global_transform if p != null and p.is_inside_tree() else Transform3D.IDENTITY


## Steigt aus und stellt die Füße auf [param stand] (lokal) mit Blick [param p_yaw].
func exit_vehicle(stand: Vector3, p_yaw: float) -> void:
	_leave_vehicle_view()
	vehicle = null
	vehicle_id = ""
	vehicle_frozen = false
	_restore_foot_tool()
	place(stand, p_yaw, pitch)


## Absprung mit Fallschirm aus der aktuellen Lage (die Vorwärtsfahrt wird mitgenommen).
func bail_out() -> void:
	if vehicle == null:
		return
	var carry: Vector3 = vehicle.forward() * vehicle.speed + vehicle.vel
	var at: Vector3 = vehicle.pos
	_leave_vehicle_view()
	vehicle = null
	vehicle_id = ""
	_restore_foot_tool()
	motion.pos = at
	motion.open_parachute(carry)
	position = at
	_last_flat = Vector2(at.x, at.z)
	_apply_view()


## Sichtbarer Cockpitrahmen (für Tests): Name des Rahmens oder "".
func cockpit_name() -> String:
	return (
		String(_frame.get_child(0).name) if _frame != null and _frame.get_child_count() > 0 else ""
	)


func _drop_frame() -> void:
	_arm = null
	if _frame != null:
		_frame.queue_free()
		_frame = null


## Fahrzeug-Werkzeug ausführen (Kranarm des Harvesters greift zu).
func swing_vehicle_tool() -> void:
	if _arm != null:
		_arm.swing()
	elif chase_on and driven != null:
		driven.action()


## Rig auf den aktuellen Sitz des Fahrzeugs setzen (nach einer Änderung von außen).
func place_vehicle() -> void:
	if vehicle != null:
		_sync_to_vehicle()
		update_vehicle_view(0.0)


func _drive_vehicle(intent: PlayerMotion.Intent, delta: float, autopilot: bool) -> void:
	if vehicle_frozen:
		_sync_to_vehicle()
		update_vehicle_view(delta)
		return
	var vi: VehicleMotion.Intent = VehicleMotion.Intent.new()
	vi.move = intent.move
	vi.look_yaw = yaw
	vi.vertical = intent.vertical
	vi.boost = intent.sprint
	vi.brake = intent.jump or intent.vertical > 0.0
	vi.autopilot = autopilot
	var h0: float = vehicle.heading
	var obstacles: PackedVector3Array = PackedVector3Array()
	if vehicle.mode == VehicleMotion.Mode.DRIVE and vehicle_obstacle_source.is_valid():
		obstacles = vehicle_obstacle_source.call(
			vehicle.pos, VehicleMotion.DRIVE_RADIUS + 2.5 + absf(vehicle.speed) * delta
		)
	var walls: PackedFloat32Array = PackedFloat32Array()
	if vehicle.mode == VehicleMotion.Mode.DRIVE and wall_source.is_valid():
		walls = wall_source.call(
			vehicle.pos, VehicleMotion.DRIVE_RADIUS + 2.5 + absf(vehicle.speed) * delta
		)
	vehicle.step(vi, delta, obstacles, walls)
	_apply_border(delta)
	if vehicle.mode == VehicleMotion.Mode.DRIVE or autopilot:
		# Der Kopf dreht mit dem Fahrzeug (Blick bleibt relativ zur Kabine); die
		# Verfolgerkamera zieht verzögert nach.
		var turn: float = wrapf(vehicle.heading - h0, -PI, PI)
		set_look(yaw + turn, pitch)
		chase.add_turn(turn)
	_sync_to_vehicle()
	update_vehicle_view(delta)


## Weltgrenze: schiebt Spieler bzw. Fahrzeug sanft zurück (keine Wand), Fahrzeuge verlieren dabei
## Tempo.
func _apply_border(delta: float) -> void:
	border_pushed = false
	if border == null or border_origin == null:
		return
	var at: Vector3 = vehicle.pos if vehicle != null else motion.pos
	var base: Vector2 = Vector2(border_origin.x, border_origin.z)
	var wp: Vector2 = Vector2(at.x, at.z) + base
	if not border.pushing(wp):
		return
	var d: Vector2 = border.soften(wp, delta) - wp
	border_pushed = true
	if vehicle != null:
		vehicle.pos.x += d.x
		vehicle.pos.z += d.y
		var slow: float = exp(-2.0 * delta)
		vehicle.speed *= slow
		vehicle.vel *= slow
	else:
		motion.pos.x += d.x
		motion.pos.z += d.y


func _sync_to_vehicle() -> void:
	motion.pos = vehicle.pos
	motion.on_ground = vehicle.is_landed()
	position = vehicle.pos
	_last_flat = Vector2(position.x, position.z)
	_apply_view()


# --- Werkzeug und Wackler -----------------------------------------------------------------


func held_tool() -> HeldTool:
	return _tool


## Werkzeug der Klick-Stufe [param level] (Index in tools aus balance.json). Steigt die Stufe
## im laufenden Spiel (Kauf), wird das neue Werkzeug begutachtet (M5.6b); das erste Setzen
## (Start, Laden) zeigt es ohne.
func set_tool_level(level: int) -> void:
	var upgraded: bool = _tool_level_set and level > _tool_level
	_tool_level = level
	_tool_level_set = true
	_tool.set_level(level)
	_tool.set_kind(tool_kind() if not _vehicle_tablet else ToolSwing.Kind.TABLET)
	if upgraded and _tool.kind != ToolSwing.Kind.TABLET:
		_tool.inspect()


func tool_kind() -> ToolSwing.Kind:
	return ToolSwing.kind_for(0, HeldTool.foot_style(_tool_level))


## Bewegung des Werkzeugs zu Fuß (Zahnstocher stochert, Axt hackt …; Treffer-Effekte).
func tool_style() -> ToolSwing.Style:
	return HeldTool.foot_style(_tool_level)


## Werkzeug ausblenden (Endsequenz).
func set_tool_hidden(hidden: bool) -> void:
	_tool_hidden = hidden
	_tool.visible = not _tool_off() and (vehicle == null or (_vehicle_tablet and not chase_on))


func _tool_off() -> bool:
	return (
		_tool_hidden
		or tool_covered
		or motion.flying
		or (consume_view != null and consume_view.is_playing())
	)


func _refresh_tool() -> void:
	set_tool_hidden(_tool_hidden)


## Nach dem Trinken bzw. Rauchen kommt das Werkzeug wie nach einem Kauf wieder ins Bild.
func _on_consume_finished() -> void:
	set_tool_hidden(_tool_hidden)
	if _tool.visible:
		_tool.inspect()


## Nach dem Aussteigen wieder das Werkzeug zu Fuß der aktuellen Klick-Stufe.
func _restore_foot_tool() -> void:
	if _vehicle_tablet:
		_vehicle_tablet = false
		_tool.set_kind(tool_kind())
	_tool.visible = not _tool_off()


func swing_tool() -> void:
	if _tool.visible:
		_tool.swing()


## Schwung auf [param t] s setzen und dort anhalten (Screenshots).
func seek_tool_swing(t: float, inspect: bool = false) -> void:
	freeze_tool = true
	if _tool.visible and inspect:
		_tool.seek_inspect(t)
	elif _tool.visible:
		_tool.seek_swing(t)


func is_tool_swinging() -> bool:
	return _tool.visible and _tool.is_swinging()


## Kamera-Wackler: [param amount] Trauma (0..1, addiert sich).
func add_shake(amount: float) -> void:
	_shake.add(amount)


func shake_angles() -> Vector3:
	return _shake.angles()


## Sichtbares Werkzeug (für Tests): Name des Nodes oder "".
func shown_frame_name() -> String:
	return String(_tool.name) if _tool.visible else ""


func _animate_tool(delta: float) -> void:
	if _arm != null and not freeze_tool:
		_arm.advance(delta)
	var flat: Vector2 = Vector2(position.x, position.z)
	var step: float = flat.distance_to(_last_flat)
	_last_flat = flat
	if freeze_tool or not _tool.visible:
		return
	var speed: float = step / maxf(delta, 1e-4)
	_tool.advance(delta, speed / PlayerMotion.WALK_SPEED, minf(step, 1.0))


func _apply_shake(delta: float) -> void:
	_shake.advance(delta)
	_sway_k = move_toward(_sway_k, sway_target, delta * SWAY_RATE)
	_sway_t += delta
	if chase_on:
		return
	var swaying: bool = _sway_k > 0.001
	if not _shake.is_active() and not _shake_applied and not swaying and not _sway_applied:
		return
	var a: Vector3 = _shake.angles()
	_shake_applied = _shake.is_active()
	_sway_applied = swaying
	if swaying:
		a += ConsumeFx.sway_angles(_sway_t, _sway_k)
	_camera.rotation = Vector3(pitch + a.x, a.y, a.z)

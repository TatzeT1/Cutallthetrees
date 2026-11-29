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

const MOUSE_SENSITIVITY: float = 0.0028
const PITCH_MIN: float = -85.0
const PITCH_MAX: float = 85.0
## Umkreis (m), in dem Stämme als Hindernisse abgefragt werden.
const OBSTACLE_RADIUS: float = 2.6

## Blickrichtung in der Welt (rad, wie rotation.y; 0 = −Z) und Nicken.
var yaw: float = 0.0
var pitch: float = deg_to_rad(-4.0)
var motion: PlayerMotion = PlayerMotion.new()
## false: keine Bewegung und kein Umsehen (Dialoge, Menüs, Endsequenz).
var controls_enabled: bool = true
## true: Das Werkzeug bleibt in seiner Pose stehen (Screenshots).
var freeze_tool: bool = false
## Liefert Stamm-Hindernisse: func(center: Vector3, radius: float) -> PackedVector3Array.
var obstacle_source: Callable = Callable()
## Mausempfindlichkeit (Faktor) und Y-Umkehr (Einstellungen).
var sensitivity: float = 1.0
var invert_y: bool = false

var _body: Node3D
var _head: Node3D
var _camera: Camera3D
var _tool: HeldTool
var _view: ViewEnvelope.View = ViewEnvelope.at(ViewEnvelope.EYE_HEIGHT)
var _tool_level: int = 0
var _tool_hidden: bool = false
var _shake: CameraShake = CameraShake.new()
var _shake_applied: bool = false
var _last_flat: Vector2 = Vector2.ZERO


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
	_tool.set_kind(ToolSwing.kind_for(0, 0))
	set_look(yaw, pitch)
	_apply_view()


func _ready() -> void:
	_camera.make_current()


func camera() -> Camera3D:
	return _camera


# --- Lage ---------------------------------------------------------------------------------


## Setzt die Füße (lokal, x/z) und Blickrichtung (rad). Zu Fuß steht der Spieler auf dem Boden
## (bzw. schwimmt); im Freiflug bleibt die Höhe [param local_pos].y, mindestens Bodenhöhe.
func place(local_pos: Vector3, p_yaw: float, p_pitch: float = deg_to_rad(-4.0)) -> void:
	var floor_y: float = motion.floor_at(local_pos.x, local_pos.z)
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
	pitch = clampf(p_pitch, deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	_body.rotation = Vector3(0.0, yaw, 0.0)
	_head.rotation = Vector3.ZERO
	_camera.rotation = Vector3(pitch, 0.0, 0.0)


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


## Ein Bild Bewegung mit der Eingabe [param intent] (Tests rufen das direkt).
func move(intent: PlayerMotion.Intent, delta: float) -> void:
	intent.yaw = yaw
	var obstacles: PackedVector3Array = PackedVector3Array()
	if obstacle_source.is_valid() and not motion.flying:
		obstacles = obstacle_source.call(
			motion.pos, OBSTACLE_RADIUS + motion.ground_speed() * delta
		)
	motion.step(intent, delta, obstacles)
	position = motion.pos
	_apply_view()


## Eingabe aus den Input-Aktionen lesen.
func read_intent() -> PlayerMotion.Intent:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	it.sprint = Input.is_action_pressed("sprint")
	it.jump = Input.is_action_pressed("jump") and not motion.flying
	var up: float = 1.0 if Input.is_action_pressed("jump") else 0.0
	var down: float = 1.0 if Input.is_action_pressed("descend") else 0.0
	it.vertical = up - down
	return it


func _process(delta: float) -> void:
	if controls_enabled:
		move(read_intent(), delta)
	_animate_tool(delta)
	_apply_shake(delta)


func _unhandled_input(event: InputEvent) -> void:
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm == null or not controls_enabled:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	look_by(mm.relative)


## Umsehen um die Mausbewegung [param rel] (Bildpunkte).
func look_by(rel: Vector2) -> void:
	var k: float = MOUSE_SENSITIVITY * sensitivity
	var dy: float = rel.y * k * (-1.0 if invert_y else 1.0)
	set_look(yaw - rel.x * k, pitch - dy)


func _apply_view() -> void:
	_view = ViewEnvelope.at(current_eye_height())
	_camera.near = _view.near
	_camera.far = _view.far
	var sc: float = CockpitFrames.frame_scale(_view.near)
	if not is_equal_approx(_tool.view_scale, sc):
		_tool.view_scale = sc
		_tool.refresh()


# --- Werkzeug und Wackler -----------------------------------------------------------------


func held_tool() -> HeldTool:
	return _tool


## Werkzeug der Klick-Stufe [param level] (Index in tools aus balance.json).
func set_tool_level(level: int) -> void:
	_tool_level = level
	_tool.set_level(level)
	_tool.set_kind(ToolSwing.kind_for(0, level))


func tool_kind() -> ToolSwing.Kind:
	return ToolSwing.kind_for(0, _tool_level)


## Werkzeug ausblenden (Endsequenz).
func set_tool_hidden(hidden: bool) -> void:
	_tool_hidden = hidden
	_tool.visible = not hidden


func swing_tool() -> void:
	if _tool.visible:
		_tool.swing()


## Schwung auf [param t] s setzen und dort anhalten (Screenshots).
func seek_tool_swing(t: float) -> void:
	freeze_tool = true
	if _tool.visible:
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
	var flat: Vector2 = Vector2(position.x, position.z)
	var step: float = flat.distance_to(_last_flat)
	_last_flat = flat
	if freeze_tool or not _tool.visible:
		return
	var speed: float = step / maxf(delta, 1e-4)
	_tool.advance(delta, speed / PlayerMotion.WALK_SPEED, minf(step, 1.0))


func _apply_shake(delta: float) -> void:
	_shake.advance(delta)
	if not _shake.is_active() and not _shake_applied:
		return
	var a: Vector3 = _shake.angles()
	_shake_applied = _shake.is_active()
	_camera.rotation = Vector3(pitch + a.x, a.y, a.z)

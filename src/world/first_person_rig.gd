class_name FirstPersonRig
extends Node3D
## Ego-Kamera mit Standorten je Aufstiegsstufe (Plan 3.4, M2 Schritt 3).
##
## Aufbau: Rig (Position auf dem Boden) -> Body (Fahrzeug, dreht sich nicht mit dem Blick;
## trägt die Kabine) -> Head (Augenhöhe, Gieren) -> Camera3D (Nicken) -> Werkzeug.
## - Umsehen nur mit gehaltener rechter (oder mittlerer) Maustaste; dabei ist die Maus
##   gefangen. So bleiben Shop und HUD mit der Maus bedienbar.
## - Gehen mit WASD nur an Standorten mit [method VantagePoint.can_walk], innerhalb des
##   Laufradius (Lichtung, setzt die Welt über [method set_walk_radius]).
## - Standortwechsel über [method apply_vantage] springt ohne Fahrt (M3 ergänzt die
##   Aufstiegsfahrten).

signal vantage_changed(vp: VantagePoint)

const MOUSE_SENSITIVITY: float = 0.0035
const WALK_SPEED: float = 4.5
const TOOL_HANDLE_COLOR: Color = Color(0.55, 0.36, 0.2)
const TOOL_HEAD_COLOR: Color = Color(0.68, 0.7, 0.72)
const CABIN_COLOR: Color = Color(0.93, 0.68, 0.12)
const CABIN_DARK: Color = Color(0.16, 0.17, 0.18)

var vantage: VantagePoint = null
## Blickrichtung in Radiant.
var yaw: float = 0.0
var pitch: float = 0.0
## true, solange die Umsehen-Taste gehalten wird.
var looking: bool = false

var _walk_radius: float = 6.0
var _restore_mouse: Vector2 = Vector2.ZERO
var _body: Node3D
var _head: Node3D
var _camera: Camera3D
var _tool: Node3D
var _cabin: Node3D


func _init() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_head = Node3D.new()
	_head.name = "Head"
	_body.add_child(_head)
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.near = 0.08
	_head.add_child(_camera)
	_tool = _build_tool()
	_camera.add_child(_tool)
	_cabin = _build_cabin()
	_body.add_child(_cabin)


func _ready() -> void:
	_camera.make_current()
	if vantage == null:
		apply_vantage(VantagePoint.for_stage(0))


func camera() -> Camera3D:
	return _camera


## Wendet einen Standort an (Sprung ohne Fahrt). Gehen ist danach wieder in der Mitte.
func apply_vantage(vp: VantagePoint) -> void:
	if vp == null:
		return
	var changed: bool = vantage == null or vantage.id != vp.id
	vantage = vp
	_head.position = Vector3(0.0, vp.eye_height, 0.0)
	_camera.fov = vp.fov
	_camera.far = vp.far
	_tool.visible = vp.frame == VantagePoint.Frame.TOOL
	_cabin.visible = vp.frame == VantagePoint.Frame.CABIN
	_cabin.position = Vector3(0.0, vp.eye_height, 0.0)
	if not vp.can_walk():
		position = Vector3.ZERO
	set_look(yaw, pitch)
	if changed:
		vantage_changed.emit(vp)


## Setzt die Blickrichtung (Radiant); das Nicken wird auf den Standort begrenzt.
func set_look(p_yaw: float, p_pitch: float) -> void:
	yaw = wrapf(p_yaw, -PI, PI)
	var lo: float = deg_to_rad(vantage.pitch_min if vantage != null else -70.0)
	var hi: float = deg_to_rad(vantage.pitch_max if vantage != null else 75.0)
	pitch = clampf(p_pitch, lo, hi)
	_head.rotation = Vector3(0.0, yaw, 0.0)
	_camera.rotation = Vector3(pitch, 0.0, 0.0)


## Laufradius um die Mitte (m), begrenzt auf den Standort.
func set_walk_radius(r: float) -> void:
	_walk_radius = maxf(r, 0.0)
	if vantage != null:
		_walk_radius = minf(_walk_radius, vantage.walk_radius_max)
	_clamp_position()


func walk_radius() -> float:
	return _walk_radius if vantage != null and vantage.can_walk() else 0.0


## Strahl von der Kamera durch einen Bildschirmpunkt: [Ursprung, Richtung].
func ray(screen_pos: Vector2) -> Array[Vector3]:
	return [_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos)]


## Zielpunkt fürs Fällen: Mausposition bzw. Bildmitte, solange die Maus gefangen ist.
func aim_screen_position() -> Vector2:
	var vp: Viewport = get_viewport()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return vp.get_visible_rect().size * 0.5
	return vp.get_mouse_position()


## Blickrichtung (horizontal, normiert).
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Einen Schritt gehen ([param input]: x = rechts, y = vorwärts, Länge <= 1).
func walk(input: Vector2, delta: float) -> void:
	if vantage == null or not vantage.can_walk() or input == Vector2.ZERO:
		return
	var right: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
	position += (right * input.x + forward() * input.y) * WALK_SPEED * delta
	_clamp_position()


func _process(delta: float) -> void:
	if vantage == null or not vantage.can_walk():
		return
	var v: Vector2 = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	walk(v, delta)


func _unhandled_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if (
		mb != null
		and (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE)
	):
		if mb.pressed:
			_start_look()
		else:
			stop_look()
		get_viewport().set_input_as_handled()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and looking:
		set_look(
			yaw - motion.relative.x * MOUSE_SENSITIVITY,
			pitch - motion.relative.y * MOUSE_SENSITIVITY
		)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		stop_look()


func _start_look() -> void:
	if looking:
		return
	looking = true
	_restore_mouse = get_viewport().get_mouse_position()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Umsehen beenden: Maus wieder frei, an der alten Stelle.
func stop_look() -> void:
	if not looking:
		return
	looking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_inside_tree():
		get_viewport().warp_mouse(_restore_mouse)


func _clamp_position() -> void:
	var flat: Vector2 = Vector2(position.x, position.z)
	var r: float = walk_radius()
	if flat.length() > r:
		flat = flat.limit_length(r)
		position = Vector3(flat.x, 0.0, flat.y)


## Werkzeug-Platzhalter unten rechts im Bild: Stiel und Axtkopf (M5 bringt echte Modelle).
func _build_tool() -> Node3D:
	var tool: Node3D = Node3D.new()
	tool.name = "Tool"
	tool.position = Vector3(0.15, -0.3, -0.62)
	tool.rotation = Vector3(deg_to_rad(12.0), deg_to_rad(-15.0), deg_to_rad(-24.0))
	var handle: MeshInstance3D = _box(Vector3(0.03, 0.42, 0.03), TOOL_HANDLE_COLOR)
	handle.name = "Handle"
	tool.add_child(handle)
	var head: MeshInstance3D = _box(Vector3(0.14, 0.06, 0.025), TOOL_HEAD_COLOR)
	head.name = "Head"
	head.position = Vector3(0.045, 0.19, 0.0)
	tool.add_child(head)
	return tool


## Harvester-Kabine als Platzhalter-Rahmen um die Augen: Säulen, Dach, Armaturenbrett,
## darunter das Fahrgestell (sichtbar beim Blick nach unten).
func _build_cabin() -> Node3D:
	var cabin: Node3D = Node3D.new()
	cabin.name = "Cabin"
	var w: float = 1.0
	var front: float = -0.95
	var back: float = 0.9
	for x: float in [-w, w]:
		for z: float in [front, back]:
			var pillar: MeshInstance3D = _box(Vector3(0.09, 1.7, 0.09), CABIN_COLOR)
			pillar.position = Vector3(x, -0.22, z)
			cabin.add_child(pillar)
	var roof: MeshInstance3D = _box(Vector3(2.2, 0.1, 2.05), CABIN_COLOR)
	roof.position = Vector3(0.0, 0.62, -0.02)
	cabin.add_child(roof)
	var dash: MeshInstance3D = _box(Vector3(2.0, 0.42, 0.45), CABIN_DARK)
	dash.position = Vector3(0.0, -0.8, front + 0.2)
	cabin.add_child(dash)
	var sill: MeshInstance3D = _box(Vector3(2.1, 0.08, 0.08), CABIN_COLOR)
	sill.position = Vector3(0.0, -0.58, front)
	cabin.add_child(sill)
	var floor_box: MeshInstance3D = _box(Vector3(2.1, 0.1, 2.0), CABIN_DARK)
	floor_box.position = Vector3(0.0, -1.05, 0.0)
	cabin.add_child(floor_box)
	var chassis: MeshInstance3D = _box(Vector3(2.8, 2.4, 7.0), CABIN_COLOR.darkened(0.15))
	chassis.position = Vector3(0.0, -2.3, 1.2)
	cabin.add_child(chassis)
	return cabin


static func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mat.metallic_specular = 0.1
	mesh.material = mat
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst

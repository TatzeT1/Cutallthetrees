class_name FirstPersonRig
extends Node3D
## Ego-Kamera mit neun Standorten je Aufstiegsstufe (Plan 3.4, M3 Teil A).
##
## Aufbau: Rig (Lage des Fahrzeugs auf dem Boden) -> Body (Kurs des Fahrzeugs; trägt den
## Platzhalter-Rahmen) -> Head (Augenhöhe, Gieren relativ zum Fahrzeug) -> Camera3D
## (Nicken) -> Werkzeug.
## - Umsehen nur mit gehaltener rechter (oder mittlerer) Maustaste; dabei ist die Maus
##   gefangen. So bleiben Shop und HUD mit der Maus bedienbar.
## - Bewegungsart je Standort ([enum VantageMath.Motion]): Gehen (WASD, zu Fuß), Fahren in
##   begrenztem Bereich (W/S Gas, A/D lenken: Kabine, Hubsteiger), langsames Kreisen
##   „Nase zur Mitte“ (Hubschrauber, Flugzeuge, Ballon), Schwenken (Kapsel), nur Umsehen
##   (Station).
## - Standortwechsel: [method apply_vantage] springt ohne Fahrt (Laden, Offline, Debug),
##   [method fly_to] fährt in einigen Sekunden zum neuen Standort (Freischalten im Spiel);
##   [method finish_flight] überspringt die Fahrt (Leertaste oder Klick).
## - Die Rahmen werden mit der Nahebene vergrößert ([method VantagePoint.frame_scale]); so
##   bleibt der Tiefenpuffer auch in 400 km Höhe genau, und der Rahmen sieht gleich aus.

signal vantage_changed(vp: VantagePoint)
## Die Aufstiegsfahrt zu [param vp] beginnt bzw. endet (auch wenn übersprungen).
signal flight_started(vp: VantagePoint)
signal flight_finished(vp: VantagePoint)

const MOUSE_SENSITIVITY: float = 0.0035
## Bei der Fahrt wechselt der Rahmen bei diesem Anteil.
const FRAME_SWAP_AT: float = 0.5

var vantage: VantagePoint = null
## Blickrichtung relativ zum Fahrzeug (Radiant).
var yaw: float = 0.0
var pitch: float = 0.0
## Kurs des Fahrzeugs in der Welt (Radiant, wie rotation.y).
var heading: float = 0.0
## true, solange die Umsehen-Taste gehalten wird.
var looking: bool = false
## false: automatische Bewegung (Kreisen, Schwenken) angehalten (Screenshots, Benchmark).
var motion_enabled: bool = true
## true: Die Aufstiegsfahrt steht (Screenshots); [method seek_flight] setzt sie trotzdem.
var flight_paused: bool = false
## true: Das Werkzeug bleibt in seiner Pose stehen (Screenshots).
var freeze_tool: bool = false

var _move_radius: float = 6.0
var _restore_mouse: Vector2 = Vector2.ZERO
var _body: Node3D
var _head: Node3D
var _camera: Camera3D
var _tool: HeldTool
var _frame_root: Node3D
var _frames: Dictionary[VantagePoint.Frame, Node3D] = {}
var _shown_frame: VantagePoint.Frame = VantagePoint.Frame.TOOL
var _tool_level: int = 0
var _tool_hidden: bool = false
## Zeit seit Ankunft am Standort (s) und Kurs bei Ankunft (Grad), für Kreisen/Schwenken.
var _motion_time: float = 0.0
var _motion_heading0: float = 0.0
## Aufstiegsfahrt.
var _flight_target: VantagePoint = null
var _flight_from: VantageMath.Pose = null
var _flight_to: VantageMath.Pose = null
var _flight_time: float = 0.0
var _flight_duration: float = 0.0
var _flight_from_frame: VantagePoint.Frame = VantagePoint.Frame.TOOL
var _fog_density: float = 0.01
var _space: float = 0.0
## Kamera-Wackler (M3 Teil C) und zuletzt angewandte Auslenkung.
var _shake: CameraShake = CameraShake.new()
var _shake_applied: bool = false
var _last_flat: Vector2 = Vector2.ZERO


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
	_tool = CockpitFrames.build(VantagePoint.Frame.TOOL) as HeldTool
	_tool.visible = false
	_camera.add_child(_tool)
	_frame_root = Node3D.new()
	_frame_root.name = "Frames"
	_body.add_child(_frame_root)


func _ready() -> void:
	_camera.make_current()
	if vantage == null:
		apply_vantage(VantagePoint.for_stage(0))


func camera() -> Camera3D:
	return _camera


## Wendet einen Standort sofort an (Sprung ohne Fahrt): Blick in Fahrtrichtung mit der
## Grundneigung, Bewegung beginnt in der Mitte bzw. am Anfang der Kreisbahn. Eine laufende
## Fahrt wird abgebrochen.
func apply_vantage(vp: VantagePoint) -> void:
	if vp == null:
		return
	var changed: bool = vantage == null or vantage.id != vp.id
	var keep_world_yaw: float = world_yaw() if vantage != null else 0.0
	var interrupted: VantagePoint = _flight_target
	_flight_target = null
	if interrupted != null:
		changed = true
	vantage = vp
	if changed:
		_arrive(vp, keep_world_yaw, deg_to_rad(vp.default_pitch))
	else:
		_apply_pose_params(vp.arrival_pose())
		_show_frame(vp.frame, vp.frame_scale(), vp.eye_height)
		set_look(yaw, pitch)
	if changed:
		vantage_changed.emit(vp)
	if interrupted != null:
		flight_finished.emit(vp)


## Fährt zum Standort [param vp] (Aufstiegsfahrt). Der Standort gilt sofort als aktueller
## ([member vantage]); während der Fahrt sind Bewegung und Fällen gesperrt.
func fly_to(vp: VantagePoint) -> void:
	if vp == null:
		return
	if vantage == null or not is_inside_tree():
		apply_vantage(vp)
		return
	if vantage.id == vp.id and _flight_target == null:
		return
	if _flight_target != null:
		# Laufende Fahrt still am Ziel beenden: kein flight_finished, damit kein Zuhörer
		# mitten im Standortwechsel erneut synchronisiert; der Startrahmen ist dann der
		# des alten Ziels.
		_end_flight()
	_flight_from = current_pose()
	_flight_from_frame = vantage.frame
	_flight_to = _arrival_pose_for(vp, _flight_from.yaw)
	_flight_time = 0.0
	_flight_duration = VantageMath.ascent_duration(_flight_from.height, _flight_to.height)
	_flight_target = vp
	vantage = vp
	stop_look()
	vantage_changed.emit(vp)
	flight_started.emit(vp)
	_update_flight(0.0)


## true während einer Aufstiegsfahrt.
func is_flying() -> bool:
	return _flight_target != null


## Fortschritt der Fahrt 0..1 (1 ohne Fahrt).
func flight_progress() -> float:
	if _flight_target == null or _flight_duration <= 0.0:
		return 1.0
	return clampf(_flight_time / _flight_duration, 0.0, 1.0)


func flight_duration() -> float:
	return _flight_duration


## Setzt die laufende Fahrt auf den Anteil [param t] (0..1; für Tests und Screenshots).
func seek_flight(t: float) -> void:
	if _flight_target == null:
		return
	_flight_time = clampf(t, 0.0, 1.0) * _flight_duration
	_update_flight(clampf(t, 0.0, 1.0))


## Beendet die Fahrt sofort am Ziel (Überspringen).
func finish_flight() -> void:
	if _flight_target == null:
		return
	flight_finished.emit(_end_flight())


## Setzt die Kamera ans Ziel der laufenden Fahrt, ohne Signal; gibt das Ziel zurück.
func _end_flight() -> VantagePoint:
	var vp: VantagePoint = _flight_target
	var to: VantageMath.Pose = _flight_to
	_flight_target = null
	_arrive(vp, to.yaw * PI / 180.0, deg_to_rad(to.pitch))
	return vp


## Aktuelle Kamera-Pose (Welt-Blickrichtung, Augenhöhe, Optik).
func current_pose() -> VantageMath.Pose:
	var p: VantageMath.Pose = VantageMath.Pose.make(
		_head.position.y, rad_to_deg(pitch), _camera.fov, _camera.near, _camera.far, _fog_density
	)
	p.x = position.x
	p.z = position.z
	p.yaw = rad_to_deg(world_yaw())
	p.space = _space
	return p


## Aktuelle Nebeldichte (während der Fahrt zwischen den Standorten).
func fog_density() -> float:
	return _fog_density


## Aktueller Anteil „Weltraum-Himmel“ 0..1 (während der Fahrt zwischen den Standorten).
func space_factor() -> float:
	return _space


## Aktuelle Augenhöhe über dem Boden (m).
func current_eye_height() -> float:
	return _head.position.y


## Setzt die Blickrichtung relativ zum Fahrzeug (Radiant); das Nicken wird auf den Standort
## begrenzt.
func set_look(p_yaw: float, p_pitch: float) -> void:
	yaw = wrapf(p_yaw, -PI, PI)
	var lo: float = deg_to_rad(vantage.pitch_min if vantage != null else -70.0)
	var hi: float = deg_to_rad(vantage.pitch_max if vantage != null else 75.0)
	pitch = clampf(p_pitch, lo, hi)
	_head.rotation = Vector3(0.0, yaw, 0.0)
	_camera.rotation = Vector3(pitch, 0.0, 0.0)


## Blickrichtung in der Welt (Radiant): Kurs des Fahrzeugs + Gieren des Kopfes.
func world_yaw() -> float:
	return wrapf(heading + yaw, -PI, PI)


## Radius um die Mitte (m), in dem gegangen bzw. gefahren werden darf (die Welt setzt die
## Lichtung); begrenzt auf den Standort.
func set_walk_radius(r: float) -> void:
	_move_radius = maxf(r, 0.0)
	_clamp_position()


func walk_radius() -> float:
	if vantage == null or not (vantage.can_walk() or vantage.can_drive()):
		return 0.0
	if not vantage.move_in_clearing:
		return vantage.move_radius_max
	return minf(_move_radius, vantage.move_radius_max)


## Strahl von der Kamera durch einen Bildschirmpunkt: [Ursprung, Richtung].
func ray(screen_pos: Vector2) -> Array[Vector3]:
	return [_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos)]


## Zielpunkt fürs Fällen: Mausposition bzw. Bildmitte, solange die Maus gefangen ist.
func aim_screen_position() -> Vector2:
	var vp: Viewport = get_viewport()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return vp.get_visible_rect().size * 0.5
	return vp.get_mouse_position()


## Blickrichtung in der Welt (horizontal, normiert).
func forward() -> Vector3:
	var w: float = world_yaw()
	return Vector3(-sin(w), 0.0, -cos(w))


## Einen Schritt gehen ([param input]: x = rechts, y = vorwärts, Länge <= 1).
func walk(input: Vector2, delta: float) -> void:
	if vantage == null or not vantage.can_walk() or input == Vector2.ZERO or is_flying():
		return
	var w: float = world_yaw()
	var right: Vector3 = Vector3(cos(w), 0.0, -sin(w))
	position += (right * input.x + forward() * input.y) * vantage.move_speed * delta
	_clamp_position()


## Fahren ([param throttle] −1..1 vorwärts, [param steer] −1..1 nach rechts lenken).
func drive(throttle: float, steer: float, delta: float) -> void:
	if vantage == null or not vantage.can_drive() or is_flying():
		return
	if throttle == 0.0 and steer == 0.0:
		return
	var from: VantageMath.Placement = VantageMath.Placement.new()
	from.x = position.x
	from.z = position.z
	from.heading = rad_to_deg(heading)
	var pl: VantageMath.Placement = VantageMath.drive(
		from, throttle, steer, vantage.move_speed, vantage.turn_speed, walk_radius(), delta
	)
	position = Vector3(pl.x, 0.0, pl.z)
	_set_heading(deg_to_rad(pl.heading))


## Automatische Bewegung um [param delta] s weiterführen (Kreisen, Schwenken).
func advance_motion(delta: float) -> void:
	if vantage == null or is_flying():
		return
	_motion_time += maxf(delta, 0.0)
	match vantage.motion:
		VantageMath.Motion.CIRCLE:
			var pl: VantageMath.Placement = VantageMath.orbit(
				_motion_time, vantage.orbit_radius, vantage.orbit_period, _motion_heading0
			)
			position = Vector3(pl.x, 0.0, pl.z)
			_set_heading(deg_to_rad(pl.heading))
		VantageMath.Motion.PAN:
			var pp: VantageMath.Placement = VantageMath.pan(
				_motion_time, vantage.pan_amplitude, vantage.pan_period, _motion_heading0
			)
			_set_heading(deg_to_rad(pp.heading))
		_:
			pass


## Werkzeug in der Hand (zu Fuß Axt/Säge, ab dem Hubsteiger das Tablet).
func held_tool() -> HeldTool:
	return _tool


## Kranarm mit Fällkopf der Harvester-Kabine (null, solange die Kabine nie gezeigt wurde).
func harvester_arm() -> HarvesterArm:
	var cab: Node3D = _frames.get(VantagePoint.Frame.CABIN, null)
	return cab.get_node_or_null("HarvesterArm") as HarvesterArm if cab != null else null


## Werkzeug der Klick-Stufe [param level] zeigen (Index in tools aus balance.json).
func set_tool_level(level: int) -> void:
	_tool_level = level
	_tool.set_level(level)


## Werkzeug in der Hand ausblenden (Endsequenz: nach dem letzten Baum gibt es nichts mehr
## freizugeben).
func set_tool_hidden(hidden: bool) -> void:
	_tool_hidden = hidden
	_tool.visible = (
		not hidden
		and ToolSwing.kind_for(int(_shown_frame), _tool_level) != ToolSwing.Kind.HARVESTER
	)


## Schwung mit dem Werkzeug der Stufe: Axt, Säge, Tablet oder Fällkopf.
func swing_tool() -> void:
	if _tool.visible:
		_tool.swing()
	var arm: HarvesterArm = _visible_arm()
	if arm != null:
		arm.swing()


## Schwung des aktuellen Werkzeugs auf [param t] s setzen und dort anhalten (Screenshots).
func seek_tool_swing(t: float) -> void:
	freeze_tool = true
	if _tool.visible:
		_tool.seek_swing(t)
	var arm: HarvesterArm = _visible_arm()
	if arm != null:
		arm.seek_swing(t)


## true, solange das sichtbare Werkzeug (oder der Fällkopf) schwingt.
func is_tool_swinging() -> bool:
	var arm: HarvesterArm = _visible_arm()
	return (_tool.visible and _tool.is_swinging()) or (arm != null and arm.is_swinging())


func _visible_arm() -> HarvesterArm:
	if _shown_frame != VantagePoint.Frame.CABIN:
		return null
	return harvester_arm()


## Kamera-Wackler: [param amount] Trauma (0..1, addiert sich).
func add_shake(amount: float) -> void:
	_shake.add(amount)


## Aktuelle Auslenkung des Kamera-Wacklers (rad), für Tests.
func shake_angles() -> Vector3:
	return _shake.angles()


## Sichtbarer Cockpitrahmen (für Tests): Name des Rahmen-Nodes oder "Tool" zu Fuß.
func shown_frame_name() -> String:
	if _shown_frame == VantagePoint.Frame.TOOL:
		return String(_tool.name) if _tool.visible else ""
	var node: Node3D = _frames.get(_shown_frame, null)
	return String(node.name) if node != null and node.visible else ""


## Vergrößerung des Rahmens (für Tests).
func frame_scale() -> float:
	return _frame_root.scale.x


func _process(delta: float) -> void:
	if vantage == null:
		return
	_animate_tool(delta)
	_apply_shake(delta)
	if is_flying():
		if flight_paused:
			return
		_flight_time += delta
		if _flight_time >= _flight_duration:
			finish_flight()
		else:
			_update_flight(_flight_time / _flight_duration)
		return
	match vantage.motion:
		VantageMath.Motion.WALK:
			walk(Input.get_vector("move_left", "move_right", "move_back", "move_forward"), delta)
		VantageMath.Motion.DRIVE:
			drive(
				Input.get_axis("move_back", "move_forward"),
				Input.get_axis("move_left", "move_right"),
				delta
			)
		_:
			if motion_enabled:
				advance_motion(delta)


func _unhandled_input(event: InputEvent) -> void:
	if is_flying() and event.is_action_pressed("skip_ascent"):
		finish_flight()
		get_viewport().set_input_as_handled()
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if (
		mb != null
		and (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE)
	):
		if mb.pressed and not is_flying():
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


## Werkzeug: Schwung weiterführen, Wippen nach der Gehgeschwindigkeit.
func _animate_tool(delta: float) -> void:
	var flat: Vector2 = Vector2(position.x, position.z)
	var step: float = flat.distance_to(_last_flat)
	_last_flat = flat
	if freeze_tool:
		return
	var arm: HarvesterArm = _visible_arm()
	if arm != null:
		arm.advance(delta)
	if not _tool.visible:
		return
	var speed: float = step / maxf(delta, 1e-4)
	var max_speed: float = vantage.move_speed if vantage != null else 1.0
	_tool.advance(delta, speed / maxf(max_speed, 0.1), minf(step, 1.0))


## Kamera-Wackler auf die Kamera legen (Nicken, Gieren, Rollen zusätzlich zur Blickrichtung).
func _apply_shake(delta: float) -> void:
	_shake.advance(delta)
	if not _shake.is_active() and not _shake_applied:
		return
	var a: Vector3 = _shake.angles()
	_shake_applied = _shake.is_active()
	_camera.rotation = Vector3(pitch + a.x, a.y, a.z)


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


## Ankunft an [param vp]: Kurs = bisherige Blickrichtung, Kopf geradeaus, Bewegung neu.
func _arrive(vp: VantagePoint, world_heading: float, p_pitch: float) -> void:
	var start: VantageMath.Pose = _arrival_pose_for(vp, rad_to_deg(world_heading))
	_motion_time = 0.0
	_motion_heading0 = start.yaw
	position = Vector3(start.x, 0.0, start.z)
	_set_heading(deg_to_rad(start.yaw))
	_apply_pose_params(start)
	_show_frame(vp.frame, vp.frame_scale(), vp.eye_height)
	set_look(0.0, p_pitch)


## Pose bei Ankunft an [param vp] mit Kurs [param world_heading_deg].
func _arrival_pose_for(vp: VantagePoint, world_heading_deg: float) -> VantageMath.Pose:
	var p: VantageMath.Pose = vp.arrival_pose()
	p.yaw = world_heading_deg
	if vp.motion == VantageMath.Motion.CIRCLE:
		var pl: VantageMath.Placement = VantageMath.orbit(
			0.0, vp.orbit_radius, vp.orbit_period, world_heading_deg
		)
		p.x = pl.x
		p.z = pl.z
	return p


func _apply_pose_params(p: VantageMath.Pose) -> void:
	_head.position = Vector3(0.0, p.height, 0.0)
	_camera.fov = p.fov
	_camera.near = p.near
	_camera.far = p.far
	_fog_density = p.fog_density
	_space = p.space


func _update_flight(t: float) -> void:
	var p: VantageMath.Pose = VantageMath.ascent_pose(_flight_from, _flight_to, t)
	position = Vector3(p.x, 0.0, p.z)
	_set_heading(deg_to_rad(p.yaw))
	_apply_pose_params(p)
	var e: float = VantageMath.ease_in_out(t)
	var frame: VantagePoint.Frame = (
		_flight_from_frame if e < FRAME_SWAP_AT else _flight_target.frame
	)
	_show_frame(frame, maxf(p.near / VantagePoint.FRAME_BASE_NEAR, 1.0), p.height)
	# Während der Fahrt ohne Nick-Grenzen des Standorts (die Pose ist vorgegeben).
	yaw = 0.0
	pitch = deg_to_rad(p.pitch)
	_head.rotation = Vector3.ZERO
	_camera.rotation = Vector3(pitch, 0.0, 0.0)


func _set_heading(h: float) -> void:
	heading = wrapf(h, -PI, PI)
	_body.rotation = Vector3(0.0, heading, 0.0)


func _show_frame(frame: VantagePoint.Frame, scale_factor: float, eye_height: float) -> void:
	_shown_frame = frame
	# Werkzeug je Stufe (M5): zu Fuß Axt/Säge, Kabine Fällkopf (am Rahmen), sonst Tablet.
	var kind: ToolSwing.Kind = ToolSwing.kind_for(int(frame), _tool_level)
	_tool.visible = kind != ToolSwing.Kind.HARVESTER and not _tool_hidden
	_tool.set_kind(kind)
	if not is_equal_approx(_tool.view_scale, scale_factor):
		_tool.view_scale = scale_factor
		_tool.refresh()
	if frame != VantagePoint.Frame.TOOL and not _frames.has(frame):
		var node: Node3D = CockpitFrames.build(frame)
		_frames[frame] = node
		_frame_root.add_child(node)
	for f: VantagePoint.Frame in _frames:
		_frames[f].visible = f == frame
	_frame_root.position = Vector3(0.0, eye_height, 0.0)
	_frame_root.scale = Vector3.ONE * scale_factor


func _clamp_position() -> void:
	if vantage == null or vantage.motion == VantageMath.Motion.CIRCLE:
		return
	var flat: Vector2 = Vector2(position.x, position.z)
	var r: float = walk_radius()
	if flat.length() > r:
		flat = flat.limit_length(r)
		position = Vector3(flat.x, 0.0, flat.y)

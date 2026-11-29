extends GutTest
## FirstPersonRig (src/world): Standorte anwenden, Aufstiegsfahrt (Fahrt, Überspringen,
## Abbruch durch Sprung), Bewegungsarten je Standort und Cockpitrahmen.

var rig: FirstPersonRig
var started: Array[String] = []
var finished: Array[String] = []
var changed: Array[String] = []


func before_each() -> void:
	started.clear()
	finished.clear()
	changed.clear()
	rig = FirstPersonRig.new()
	rig.flight_started.connect(func(vp: VantagePoint) -> void: started.append(vp.id))
	rig.flight_finished.connect(func(vp: VantagePoint) -> void: finished.append(vp.id))
	rig.vantage_changed.connect(func(vp: VantagePoint) -> void: changed.append(vp.id))
	add_child_autofree(rig)
	await get_tree().process_frame


func _vp(stage: int) -> VantagePoint:
	return VantagePoint.for_stage(stage)


func test_starts_on_foot_with_tool() -> void:
	assert_eq(rig.vantage.id, "foot")
	assert_almost_eq(rig.current_eye_height(), 1.7, 1e-6)
	assert_almost_eq(rig.camera().fov, 70.0, 1e-6)
	assert_eq(rig.shown_frame_name(), "Tool")
	assert_false(rig.is_flying())
	assert_eq(rig.flight_progress(), 1.0)


func test_apply_vantage_sets_optics_and_frame_for_all_stages() -> void:
	for i: int in 9:
		var vp: VantagePoint = _vp(i)
		rig.apply_vantage(vp)
		assert_eq(rig.vantage.id, vp.id)
		assert_almost_eq(rig.current_eye_height(), vp.eye_height, vp.eye_height * 1e-6)
		assert_almost_eq(rig.camera().global_position.y, vp.eye_height, vp.eye_height * 1e-5)
		assert_almost_eq(rig.camera().fov, vp.fov, 1e-4)
		assert_almost_eq(rig.camera().near, vp.near, vp.near * 1e-6)
		assert_almost_eq(rig.camera().far, vp.far, vp.far * 1e-6)
		assert_almost_eq(rig.fog_density(), vp.fog_density, 1e-12)
		assert_almost_eq(rig.space_factor(), vp.space, 1e-9)
		assert_almost_eq(rad_to_deg(rig.pitch), vp.default_pitch, 1e-3, "Grundneigung")
		assert_ne(rig.shown_frame_name(), "", "%s: Rahmen sichtbar" % vp.id)
		assert_almost_eq(rig.frame_scale(), vp.frame_scale(), 1e-6)
	assert_eq(changed.size(), 9, "jeder Wechsel meldet sich einmal")
	assert_eq(started.size(), 0, "Sprünge ohne Fahrt")
	# Derselbe Standort noch einmal: keine neue Meldung.
	rig.apply_vantage(_vp(8))
	assert_eq(changed.size(), 9)


func test_frames_differ_per_stage() -> void:
	var names: Dictionary[String, bool] = {}
	for i: int in 9:
		rig.apply_vantage(_vp(i))
		names[rig.shown_frame_name()] = true
	assert_eq(names.size(), 9)
	assert_true(names.has("Station") and names.has("Capsule") and names.has("Cabin"))


func test_fly_to_next_stage_and_arrive() -> void:
	rig.set_look(deg_to_rad(40.0), 0.0)
	var yaw_before: float = rig.world_yaw()
	rig.fly_to(_vp(1))
	assert_true(rig.is_flying())
	assert_eq(rig.vantage.id, "harvester_cabin", "Ziel gilt sofort als aktueller Standort")
	assert_eq(started, ["harvester_cabin"])
	assert_eq(changed[changed.size() - 1], "harvester_cabin")
	var dur: float = rig.flight_duration()
	assert_between(dur, VantageMath.ASCENT_MIN_S, VantageMath.ASCENT_MAX_S)
	rig.seek_flight(0.5)
	assert_almost_eq(rig.flight_progress(), 0.5, 1e-6)
	assert_between(rig.current_eye_height(), 1.7, 4.0)
	assert_eq(rig.shown_frame_name(), "Cabin", "ab der Hälfte der neue Rahmen")
	rig.seek_flight(0.2)
	assert_eq(rig.shown_frame_name(), "Tool", "am Anfang noch das Werkzeug")
	# Bewegung und Gehen sind während der Fahrt gesperrt.
	var pos: Vector3 = rig.position
	rig.walk(Vector2(0.0, 1.0), 1.0)
	rig.drive(1.0, 0.0, 1.0)
	assert_eq(rig.position, pos)
	# Fahrt zu Ende laufen lassen (Echtzeit über _process).
	var guard: int = 0
	while rig.is_flying() and guard < 400:
		rig._process(0.05)
		guard += 1
	assert_false(rig.is_flying())
	assert_eq(finished, ["harvester_cabin"])
	assert_almost_eq(rig.current_eye_height(), 4.0, 1e-6)
	assert_almost_eq(rad_to_deg(rig.pitch), _vp(1).default_pitch, 1e-3)
	assert_almost_eq(rig.yaw, 0.0, 1e-6, "Kopf geradeaus im Fahrzeug")
	assert_almost_eq(
		wrapf(rig.world_yaw() - yaw_before, -PI, PI), 0.0, 1e-4, "Blickrichtung bleibt"
	)


func test_finish_flight_skips_to_target() -> void:
	rig.apply_vantage(_vp(6))
	rig.fly_to(_vp(7))
	rig.seek_flight(0.3)
	rig.finish_flight()
	assert_false(rig.is_flying())
	assert_eq(finished, ["capsule"])
	assert_almost_eq(rig.current_eye_height(), 1e5, 1e-3)
	assert_almost_eq(rig.camera().near, _vp(7).near, 1e-3)
	assert_eq(rig.shown_frame_name(), "Capsule")
	rig.finish_flight()
	assert_eq(finished.size(), 1, "zweites Überspringen ohne Wirkung")


func test_paused_flight_does_not_advance() -> void:
	rig.fly_to(_vp(1))
	rig.flight_paused = true
	rig.seek_flight(0.4)
	rig._process(10.0)
	assert_true(rig.is_flying())
	assert_almost_eq(rig.flight_progress(), 0.4, 1e-6)


func test_jump_during_flight_ends_it_without_ride() -> void:
	rig.fly_to(_vp(1))
	rig.apply_vantage(_vp(4))
	assert_false(rig.is_flying())
	assert_eq(finished, ["light_aircraft"], "laufende Fahrt meldet ihr Ende (HUD-Hinweis weg)")
	assert_almost_eq(rig.current_eye_height(), 1500.0, 1e-3)


func test_fly_to_same_vantage_does_nothing() -> void:
	rig.fly_to(_vp(0))
	assert_false(rig.is_flying())
	assert_eq(started.size(), 0)


func test_skip_with_space_key() -> void:
	rig.fly_to(_vp(1))
	var ev: InputEventAction = InputEventAction.new()
	ev.action = "skip_ascent"
	ev.pressed = true
	rig._unhandled_input(ev)
	assert_false(rig.is_flying())
	assert_eq(finished, ["harvester_cabin"])


func test_no_look_capture_while_flying() -> void:
	rig.fly_to(_vp(1))
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_RIGHT
	mb.pressed = true
	rig._unhandled_input(mb)
	assert_false(rig.looking, "Umsehen erst nach der Fahrt")


func test_walk_on_foot_stays_in_radius() -> void:
	rig.set_walk_radius(5.0)
	rig.set_look(0.0, 0.0)
	rig.walk(Vector2(0.0, 1.0), 10.0)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), 5.0, 1e-4)
	assert_almost_eq(rig.walk_radius(), 5.0, 1e-6)
	rig.set_walk_radius(500.0)
	assert_almost_eq(rig.walk_radius(), _vp(0).move_radius_max, 1e-6, "höchstens der Standort")


func test_cabin_drives_within_clearing() -> void:
	rig.apply_vantage(_vp(1))
	rig.set_walk_radius(20.0)
	rig.drive(1.0, 0.0, 100.0)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), 20.0, 1e-3)
	var h0: float = rig.heading
	rig.drive(0.0, 1.0, 1.0)
	assert_almost_eq(rad_to_deg(wrapf(h0 - rig.heading, -PI, PI)), _vp(1).turn_speed, 1e-3)
	rig.walk(Vector2(1.0, 0.0), 5.0)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), 20.0, 1e-3, "kein Gehen")


func test_lift_radius_independent_of_clearing() -> void:
	rig.apply_vantage(_vp(2))
	rig.set_walk_radius(2.0)
	assert_almost_eq(rig.walk_radius(), _vp(2).move_radius_max, 1e-6)
	rig.drive(1.0, 0.0, 1000.0)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), _vp(2).move_radius_max, 1e-3)


func test_circle_motion_orbits_and_faces_center() -> void:
	var heli: VantagePoint = _vp(3)
	rig.apply_vantage(heli)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), heli.orbit_radius, 1e-2)
	var h0: float = rig.heading
	rig.advance_motion(heli.orbit_period * 0.25)
	assert_almost_eq(Vector2(rig.position.x, rig.position.z).length(), heli.orbit_radius, 1e-2)
	assert_almost_eq(rad_to_deg(wrapf(rig.heading - h0, -PI, PI)), 90.0, 1e-3, "Viertelrunde")
	var fwd: Vector3 = Vector3(-sin(rig.heading), 0.0, -cos(rig.heading))
	var to_center: Vector3 = -Vector3(rig.position.x, 0.0, rig.position.z).normalized()
	assert_almost_eq(fwd.dot(to_center), 1.0, 1e-4)
	assert_eq(rig.walk_radius(), 0.0, "kein Gehen/Fahren")


func test_motion_disabled_stops_circling() -> void:
	rig.apply_vantage(_vp(4))
	rig.motion_enabled = false
	var pos: Vector3 = rig.position
	rig._process(5.0)
	assert_eq(rig.position, pos)
	rig.motion_enabled = true
	rig._process(5.0)
	assert_ne(rig.position, pos)


func test_pan_motion_swings_heading_only() -> void:
	rig.apply_vantage(_vp(7))
	var h0: float = rig.heading
	rig.advance_motion(_vp(7).pan_period * 0.25)
	assert_almost_eq(rad_to_deg(rig.heading - h0), _vp(7).pan_amplitude, 1e-3)
	assert_eq(rig.position, Vector3.ZERO)


func test_station_only_looks_around() -> void:
	rig.apply_vantage(_vp(8))
	var h0: float = rig.heading
	rig.advance_motion(30.0)
	rig.drive(1.0, 1.0, 1.0)
	assert_eq(rig.heading, h0)
	assert_eq(rig.position, Vector3.ZERO)
	rig.set_look(1.0, -2.0)
	assert_almost_eq(rad_to_deg(rig.pitch), _vp(8).pitch_min, 1e-3)


func test_current_pose_matches_camera() -> void:
	rig.apply_vantage(_vp(5))
	var p: VantageMath.Pose = rig.current_pose()
	assert_almost_eq(p.height, 5000.0, 1e-3)
	assert_almost_eq(p.fov, _vp(5).fov, 1e-4)
	assert_almost_eq(p.x, rig.position.x, 1e-6)
	assert_almost_eq(deg_to_rad(p.yaw), rig.world_yaw(), 1e-5)

extends GutTest
## VehicleMotion (src/core, M5.5 Teil 3, Konzept 2.2/2.3): Gipfelhöhe hält, v_max(h),
## Mindesthöhe der Flügler, Bodenfahrzeug hält vor Wasser und Steilhang, Autopilot,
## Bildraten-Unabhängigkeit und der „Bot-Test“ (Abnahme Teil 3): mit jedem Fahrzeug vom
## Basislager zur Front in höchstens 3 min.

var _defs: Defs = Defs.load_file()


## Boden mit Wasserbecken (x > 100: 2 m tief) und Steilwand (z < −100: 60°).
class TestGround:
	extends PlayerMotion.Ground

	func height(x: float, z: float) -> float:
		var y: float = 0.0
		if x > 100.0:
			y = -4.5
		if z < -100.0:
			y += (-100.0 - z) * tan(deg_to_rad(60.0))
		return y

	func water_level() -> float:
		return -2.5

	func is_flat() -> bool:
		return false


## Flacher Boden mit einem Tafelberg (300 m hoch) ab x < −2.000.
class MesaGround:
	extends PlayerMotion.Ground

	func height(x: float, _z: float) -> float:
		return 300.0 if x < -2000.0 else 0.0

	func is_flat() -> bool:
		return false


func _motion(id: String, g: PlayerMotion.Ground = PlayerMotion.Ground.new()) -> VehicleMotion:
	var m: VehicleMotion = VehicleMotion.new(_defs.get_vehicle(id), g)
	m.park(0.0, 0.0, 0.0)
	return m


func _intent(move: Vector2 = Vector2.ZERO, vertical: float = 0.0) -> VehicleMotion.Intent:
	var it: VehicleMotion.Intent = VehicleMotion.Intent.new()
	it.move = move
	it.vertical = vertical
	return it


func _run(
	m: VehicleMotion, it: VehicleMotion.Intent, seconds: float, dt: float = 1.0 / 30.0
) -> void:
	for _i: int in roundi(seconds / dt):
		m.step(it, dt)


func test_modes_from_controller() -> void:
	assert_eq(_motion("pickup").mode, VehicleMotion.Mode.DRIVE)
	assert_eq(_motion("helicopter").mode, VehicleMotion.Mode.HOVER)
	assert_eq(_motion("small_plane").mode, VehicleMotion.Mode.WING)
	assert_eq(_motion("orbital_ferry").mode, VehicleMotion.Mode.HOVER)


func test_drive_reaches_top_speed_and_steers() -> void:
	var m: VehicleMotion = _motion("pickup")
	_run(m, _intent(Vector2(0.0, 1.0)), 10.0)
	assert_almost_eq(m.speed, 30.0, 0.05, "Pick-up 30 m/s")
	assert_lt(m.pos.z, -100.0, "fährt nach vorn (−Z)")
	var h0: float = m.heading
	_run(m, _intent(Vector2(1.0, 1.0)), 1.0)
	assert_lt(m.heading, h0, "D lenkt nach rechts")
	var brake: VehicleMotion.Intent = _intent()
	brake.brake = true
	_run(m, brake, 2.0)
	assert_eq(m.speed, 0.0, "Handbremse")
	assert_true(m.can_exit())


func test_drive_stops_before_water_and_cliff() -> void:
	var m: VehicleMotion = _motion("pickup", TestGround.new())
	m.park(90.0, 0.0, -PI * 0.5)  # Blick nach +X ins Wasser
	_run(m, _intent(Vector2(0.0, 1.0)), 6.0)
	assert_lt(m.pos.x, 100.5, "hält vor dem Wasser")
	assert_true(m.blocked)
	var c: VehicleMotion = _motion("pickup", TestGround.new())
	c.park(0.0, -90.0, 0.0)  # Blick nach −Z an die Steilwand
	_run(c, _intent(Vector2(0.0, 1.0)), 6.0)
	assert_gt(c.pos.z, -101.0, "fährt keine 60°-Wand hoch")


func test_drive_is_blocked_by_trunks() -> void:
	var m: VehicleMotion = _motion("pickup")
	var trunk: PackedVector3Array = [Vector3(0.0, -10.0, 0.4)]
	for _i: int in 120:
		m.step(_intent(Vector2(0.0, 1.0)), 1.0 / 30.0, trunk)
	assert_gt(m.pos.z, -10.0 + 0.4 + VehicleMotion.DRIVE_RADIUS - 0.01, "kein Durchdringen")


func test_hover_holds_ceiling_and_lands() -> void:
	var m: VehicleMotion = _motion("helicopter")
	assert_true(m.is_landed())
	_run(m, _intent(Vector2.ZERO, 1.0), 120.0)
	assert_almost_eq(m.height_agl(), 800.0, 0.01, "Gipfelhöhe hält")
	var it: VehicleMotion.Intent = _intent(Vector2(0.0, 1.0))
	_run(m, it, 10.0)
	assert_almost_eq(m.ground_speed(), Fleet.v_max(m.def, 800.0), 1.0, "110 m/s oben")
	_run(m, _intent(Vector2.ZERO, -1.0), 120.0)
	assert_true(m.is_landed(), "landet")
	assert_lt(m.ground_speed(), 1.0)
	assert_true(m.can_exit())


func test_hover_cannot_land_in_water() -> void:
	var m: VehicleMotion = _motion("helicopter", TestGround.new())
	m.park(200.0, 0.0, 0.0)
	assert_true(m.is_landed(), "schwebt auf dem Wasserspiegel")
	assert_false(m.can_exit(), "aussteigen nur auf trockenem Boden")


func test_hover_autopilot_holds_position() -> void:
	var m: VehicleMotion = _motion("helicopter")
	_run(m, _intent(Vector2(0.3, 1.0), 1.0), 5.0)
	var ap: VehicleMotion.Intent = _intent(Vector2(0.0, 1.0), 1.0)
	ap.autopilot = true
	_run(m, ap, 10.0)
	var p: Vector3 = m.pos
	_run(m, ap, 5.0)
	assert_lt(m.pos.distance_to(p), 0.5, "steht in der Luft")


func test_wing_takeoff_min_height_and_ceiling() -> void:
	var m: VehicleMotion = _motion("small_plane", MesaGround.new())
	assert_false(m.airborne)
	m.step(_intent(Vector2(0.0, 1.0)), 1.0)
	assert_eq(m.speed, 0.0, "steht ohne Start")
	m.start_takeoff()
	_run(m, _intent(), VehicleMotion.WING_TAKEOFF_S + 0.1)
	assert_true(m.airborne)
	assert_gte(m.height_agl(), VehicleMotion.WING_MIN_AGL, "Startautomatik auf Mindesthöhe")
	# Sinken: nie unter die Mindesthöhe.
	_run(m, _intent(Vector2.ZERO, -1.0), 30.0)
	assert_gte(m.height_agl(), VehicleMotion.WING_MIN_AGL - 0.5)
	# Kurs auf den Tafelberg (−X): automatisch drüber.
	var it: VehicleMotion.Intent = _intent(Vector2.ZERO, -1.0)
	it.look_yaw = PI * 0.5
	var low: float = INF
	for _i: int in 1800:
		m.step(it, 1.0 / 30.0)
		low = minf(low, m.height_agl())
	assert_lt(m.pos.x, -2500.0, "über den Tafelberg geflogen")
	assert_gte(low, VehicleMotion.WING_MIN_AGL * 0.5, "nie in die Wand")
	# Steigen bis zur Gipfelhöhe.
	_run(m, _intent(Vector2(0.0, 1.0), 1.0), 400.0)
	assert_almost_eq(m.height_agl(), 5000.0, 1.0, "Gipfelhöhe hält")


func test_wing_nose_follows_view_and_autopilot_circles() -> void:
	var m: VehicleMotion = _motion("cargo_jet")
	m.start_takeoff()
	_run(m, _intent(), 4.0)
	var it: VehicleMotion.Intent = _intent()
	it.look_yaw = 1.0
	_run(m, it, 0.5)
	assert_between(m.heading, 0.2, 0.5, "begrenzte Drehrate")
	_run(m, it, 5.0)
	assert_almost_eq(m.heading, 1.0, 1e-3, "Nase folgt dem Blick")
	var ap: VehicleMotion.Intent = _intent()
	ap.autopilot = true
	var h0: float = m.heading
	_run(m, ap, 5.0)
	assert_almost_eq(wrapf(m.heading - h0, -PI, PI), VehicleMotion.WING_AUTOPILOT_TURN * 5.0, 0.01)


func test_frame_rate_independent() -> void:
	var ends: Array[Vector3] = []
	for dt: float in [1.0 / 30.0, 1.0 / 144.0]:
		var m: VehicleMotion = _motion("helicopter")
		_run(m, _intent(Vector2(0.0, 1.0), 1.0), 6.0, dt)
		ends.append(m.pos)
	assert_lt(ends[0].distance_to(ends[1]), 1.0, "30 vs. 144 fps")


## Zeit (s), bis das Fahrzeug [param id] vom Basislager aus [param dist] m waagerecht
## zurückgelegt hat (Steigen, wo es geht; dt = 1/30).
func _time_to(id: String, dist: float) -> float:
	var m: VehicleMotion = _motion(id)
	m.start_takeoff()
	var it: VehicleMotion.Intent = _intent(Vector2(0.0, 1.0), 1.0)
	var dt: float = 1.0 / 30.0
	var t: float = 0.0
	while Vector2(m.pos.x, m.pos.z).length() < dist and t < 600.0:
		m.step(it, dt)
		t += dt
	return t


## Abnahme Teil 3 (Bot-Test): Reisefahrzeuge erreichen die Front am Ende der letzten Stufe,
## bevor das nächste Reisefahrzeug kommt; Werkzeug-Fahrzeuge die Front beim Freischalten.
## Jeweils höchstens 3 min.
func test_every_vehicle_reaches_its_front_within_three_minutes() -> void:
	var stage_end: Dictionary[String, int] = {
		"pickup": 4,
		"helicopter": 5,
		"small_plane": 6,
		"cargo_jet": 7,
		"space_glider": 8,
		"orbital_ferry": 9,
	}
	var stage_start: Dictionary[String, int] = {"bulldozer": 2, "harvester": 3}
	for id: String in stage_end:
		var rho: float = Fleet.front_radius(_defs, _defs.zoom_stages[stage_end[id] - 1].trees)
		var t: float = _time_to(id, rho)
		assert_lte(t, Fleet.APPROACH_MAX_S, "%s: %.0f m in %.0f s" % [id, rho, t])
	for id: String in stage_start:
		var rho2: float = Fleet.front_radius(_defs, _defs.zoom_stages[stage_start[id] - 1].trees)
		var t2: float = _time_to(id, rho2)
		assert_lte(t2, Fleet.APPROACH_MAX_S, "%s: %.0f m in %.0f s" % [id, rho2, t2])

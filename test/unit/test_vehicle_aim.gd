extends GutTest
## Zielen mit Fahrzeug-Werkzeugen aus der Verfolgerkamera (Playtest-Runde 2, Paket A) und die
## Lage des sichtbaren Fahrzeugs ([VehiclePose]).

const NO_HIT: Vector3 = Vector3(NAN, NAN, NAN)


func test_drop_measures_from_vehicle() -> void:
	var plane: Vector3 = Vector3(0.0, 600.0, 0.0)
	var hit: Vector3 = Vector3(0.0, 0.0, -800.0)
	var m: VehicleAim.Marker = VehicleAim.marker("drop", 600.0, plane, 0.0, 600.0, hit, 0.0, 1200.0)
	assert_eq(m.shape, VehicleAim.Shape.RING)
	assert_true(m.overlay, "aus der Höhe über allem")
	assert_true(m.in_range, "1000 m ≤ 600 + 600")
	assert_almost_eq(m.radius, 1200.0 * VehicleAim.VIEW_SIZE, 1e-3, "aus der Ferne größer")
	assert_false(VehicleAim.in_reach("drop", 600.0, plane, 600.0, Vector3(0.0, 0.0, -2000.0)))
	var none: VehicleAim.Marker = VehicleAim.marker("drop", 600.0, plane, 0.0, 600.0, NO_HIT, 0.0)
	assert_eq(none.shape, VehicleAim.Shape.NONE, "Strahl ohne Boden: keine Marke")
	assert_false(VehicleAim.in_reach("drop", 600.0, plane, 600.0, NO_HIT))


func test_grapple_saw_blade_and_none() -> void:
	var h: Vector3 = Vector3(0.0, 0.7, 0.0)
	var g: VehicleAim.Marker = VehicleAim.marker(
		"grapple", 10.0, h, 0.0, 0.0, Vector3(0.0, 0.0, -8.0), 0.0
	)
	assert_true(g.in_range)
	assert_true(g.overlay, "Marke am Stamm über den Kronen")
	assert_false(VehicleAim.in_reach("grapple", 10.0, h, 0.0, Vector3(0.0, 0.0, -14.0)))
	var heli: Vector3 = Vector3(5.0, 50.0, 5.0)
	var s: VehicleAim.Marker = VehicleAim.marker("hanging_saw", 60.0, heli, 0.0, 49.0, NO_HIT, 1.0)
	assert_eq(s.center, Vector3(5.0, 1.0, 5.0), "unter dem Hubschrauber")
	assert_eq(s.radius, VehicleAim.SAW_CIRCLE)
	assert_false(s.overlay, "unter dem Hubschrauber mit Tiefentest")
	assert_true(s.in_range)
	assert_false(VehicleAim.in_reach("hanging_saw", 60.0, heli, 80.0, NO_HIT), "zu hoch")
	var hk: VehicleAim.Marker = VehicleAim.marker("hook", 150.0, heli, 0.0, 120.0, NO_HIT, 1.0)
	assert_eq(hk.radius, VehicleAim.HOOK_CIRCLE, "Lasthaken: größerer Kreis")
	assert_true(hk.in_range)
	assert_false(VehicleAim.in_reach("hook", 150.0, heli, 200.0, NO_HIT), "zu hoch")
	var b: VehicleAim.Marker = VehicleAim.marker("blade", 4.0, h, 0.0, 0.0, NO_HIT, 0.0)
	assert_eq(b.shape, VehicleAim.Shape.BLADE)
	assert_almost_eq(b.center.z, -VehicleAim.BLADE_AHEAD, 1e-4, "vor dem Schild")
	assert_eq(VehicleAim.marker("none", 0.0, h, 0.0, 0.0, NO_HIT, 0.0).shape, VehicleAim.Shape.NONE)
	assert_false(VehicleAim.in_reach("none", 9.0, h, 0.0, h))


func test_ray_hits_terrain() -> void:
	var flat: Callable = func(_x: float, _z: float) -> float: return 0.0
	var from: Vector3 = Vector3(0.0, 100.0, 0.0)
	var dir: Vector3 = Vector3(0.0, -1.0, -1.0).normalized()
	var d: float = VehicleAim.ray_surface_hit(from, dir, 400.0, flat)
	assert_almost_eq(d, 100.0 * sqrt(2.0), 0.1)
	# Ein Hügel davor wird früher getroffen.
	var hill: Callable = func(_x: float, z: float) -> float: return 60.0 if z < -40.0 else 0.0
	var dh: float = VehicleAim.ray_surface_hit(from, dir, 400.0, hill)
	assert_lt(dh, d)
	assert_almost_eq((from + dir * dh).z, -40.0, 0.5)
	assert_eq(VehicleAim.ray_surface_hit(from, Vector3.UP, 400.0, flat), -1.0, "nach oben nie")
	assert_eq(VehicleAim.ray_surface_hit(from, dir, 50.0, flat), -1.0, "zu kurz")


func test_pose_ground_tilt_follows_slope() -> void:
	# Hang steigt nach −Z (vorn) mit 0,2 an.
	var slope: Callable = func(_x: float, z: float) -> float: return -z * 0.2
	var t: Vector2 = VehiclePose.ground_tilt(slope, Vector3.ZERO, 0.0, 5.0, 2.0)
	assert_almost_eq(t.x, atan(0.2), 1e-3, "Nase hoch")
	assert_almost_eq(t.y, 0.0, 1e-4)
	# Quer: rechts (+X) höher → Rollen positiv.
	var side: Callable = func(x: float, _z: float) -> float: return x * 0.1
	assert_gt(VehiclePose.ground_tilt(side, Vector3.ZERO, 0.0, 5.0, 2.0).y, 0.0)
	var steep: Callable = func(_x: float, z: float) -> float: return -z * 5.0
	assert_almost_eq(
		VehiclePose.ground_tilt(steep, Vector3.ZERO, 0.0, 5.0, 2.0).x,
		VehiclePose.MAX_GROUND_TILT,
		1e-5,
		"begrenzt"
	)
	assert_eq(VehiclePose.ground_tilt(Callable(), Vector3.ZERO, 0.0, 5.0, 2.0), Vector2.ZERO)


func test_pose_flight_and_animation_rates() -> void:
	var fwd: Vector2 = VehiclePose.hover_tilt(Vector3(0.0, 0.0, -40.0), 0.0, 45.0, false)
	assert_lt(fwd.x, 0.0, "Schweber neigt die Nase in Flugrichtung")
	assert_eq(VehiclePose.hover_tilt(Vector3(0.0, 0.0, -40.0), 0.0, 45.0, true), Vector2.ZERO)
	var left: Vector2 = VehiclePose.wing_tilt(0.5, 0.0, 80.0, true)
	assert_gt(left.y, 0.0, "Linkskurve: links tiefer")
	assert_gt(VehiclePose.wing_tilt(0.0, 20.0, 80.0, true).x, 0.0, "Steigen: Nase hoch")
	assert_eq(VehiclePose.wing_tilt(0.5, 0.0, 80.0, false), Vector2.ZERO, "am Boden gerade")
	var s: Vector2 = VehiclePose.smooth(Vector2.ZERO, Vector2(1.0, 1.0), 0.1)
	assert_between(s.x, 0.1, 0.9)
	var b: Basis = VehiclePose.basis(0.0, Vector2(0.3, 0.0))
	assert_gt((-b.z).y, 0.0, "Nicken positiv = Nase hoch")
	assert_almost_eq(VehiclePose.steer_time(-1.0, 1.0), 0.0, 1e-6, "voll links = Anfang")
	assert_almost_eq(VehiclePose.steer_time(0.0, 1.0), 0.5, 1e-6)
	assert_almost_eq(VehiclePose.steer_time(1.0, 1.0), 1.0, 1e-6)
	assert_gt(VehiclePose.wheel_rate(10.0), VehiclePose.wheel_rate(2.0))
	assert_lt(VehiclePose.wheel_rate(-3.0), 0.0, "rückwärts")
	assert_lt(VehiclePose.spin_rate(0.0), VehiclePose.spin_rate(1.0))

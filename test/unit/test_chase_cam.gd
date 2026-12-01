extends GutTest
## Verfolgerkamera (Playtest-Runde 2, Paket A): Lage schräg hinten oben, sanftes Nachziehen,
## Zoom in Grenzen, Kollision mit Gebäuden und Gelände, Nah-/Fernebene aus großer Höhe.

const DT: float = 1.0 / 60.0


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _cam(length: float = 5.0, height: float = 2.5) -> ChaseCam:
	var c: ChaseCam = ChaseCam.new()
	c.setup(length, height)
	return c


func test_camera_sits_behind_and_above() -> void:
	var c: ChaseCam = _cam()
	var target: Vector3 = Vector3(10.0, 0.7, 20.0)
	# Blick nach −Z (Gier 0), leicht nach unten: Kamera hinter (+Z) und über dem Fahrzeug.
	c.update(target, 0.0, deg_to_rad(ChaseCam.PITCH_DEFAULT_DEG), DT, _flat)
	assert_gt(c.position.z, target.z + 4.0, "hinter dem Fahrzeug")
	assert_gt(c.position.y, target.y + 2.0, "über dem Fahrzeug")
	assert_almost_eq(c.position.x, target.x, 0.01, "mittig")
	assert_almost_eq(c.distance, c.base_distance(), c.base_distance() * 0.25)
	var fwd: Vector3 = -c.transform().basis.z
	assert_lt(fwd.z, -0.5, "blickt nach vorn (−Z)")
	assert_lt(fwd.y, 0.0, "blickt hinab")
	# Größere Fahrzeuge: größerer Abstand.
	assert_gt(_cam(40.0, 13.0).base_distance(), c.base_distance() * 3.0)


func test_zoom_is_clamped() -> void:
	var c: ChaseCam = _cam()
	var d0: float = c.base_distance()
	c.zoom_by(1.0)
	assert_gt(c.base_distance(), d0, "Mausrad weg: weiter")
	for _i: int in 40:
		c.zoom_by(1.0)
	assert_almost_eq(c.zoom, ChaseCam.ZOOM_MAX, 1e-6)
	for _i: int in 80:
		c.zoom_by(-1.0)
	assert_almost_eq(c.zoom, ChaseCam.ZOOM_MIN, 1e-6)
	assert_almost_eq(ChaseCam.clamp_pitch(-3.0), deg_to_rad(ChaseCam.PITCH_MIN_DEG), 1e-6)
	assert_almost_eq(ChaseCam.clamp_pitch(3.0), deg_to_rad(ChaseCam.PITCH_MAX_DEG), 1e-6)


func test_turn_lags_then_follows() -> void:
	var c: ChaseCam = _cam()
	var t: Vector3 = Vector3(0.0, 0.7, 0.0)
	c.update(t, 0.0, -0.3, DT, _flat)
	var behind: Vector3 = c.position
	# Das Fahrzeug dreht um 90° nach links, der Blick dreht mit: Die Kamera zieht nach.
	c.add_turn(PI * 0.5)
	c.update(t, PI * 0.5, -0.3, DT, _flat)
	assert_lt(c.position.distance_to(behind), 1.5, "erst fast noch dort")
	for _i: int in 180:
		c.update(t, PI * 0.5, -0.3, DT, _flat)
	# Gier 90° = Blick nach −X: Kamera steht jetzt bei +X.
	assert_gt(c.position.x, 4.0, "nachgezogen")
	assert_almost_eq(c.position.z, 0.0, 0.3)


func test_position_lag_is_bounded_and_shift_keeps_it() -> void:
	var c: ChaseCam = _cam()
	c.update(Vector3.ZERO, 0.0, -0.3, DT, _flat)
	var d: float = c.base_distance()
	# Ein großer Sprung (z. B. Jet mit 600 m/s) zieht höchstens MAX_LAG · Abstand nach.
	c.update(Vector3(0.0, 0.0, -50.0), 0.0, -0.3, DT, _flat)
	var pivot: Vector3 = Vector3(0.0, c.height * ChaseCam.LOOK_HEIGHT, -50.0)
	assert_lt(c.position.distance_to(pivot), d * (1.0 + ChaseCam.MAX_LAG) * 1.2)
	# Verlagerter Ursprung: kein Sprung.
	var before: Vector3 = c.position
	c.shift(Vector3(100.0, 0.0, 0.0))
	c.update(Vector3(-100.0, 0.0, -50.0), 0.0, -0.3, 0.0, _flat)
	assert_almost_eq(c.position.x, before.x - 100.0, 0.5)


func test_free_orbit_returns() -> void:
	var c: ChaseCam = _cam()
	c.orbiting = true
	c.orbit_yaw = PI * 0.5
	c.update(Vector3.ZERO, 0.0, -0.3, DT, _flat)
	assert_gt(absf(c.position.x), 4.0, "seitlich")
	c.orbiting = false
	for _i: int in 240:
		c.update(Vector3.ZERO, 0.0, -0.3, DT, _flat)
	assert_almost_eq(c.orbit_yaw, 0.0, 0.01, "zurück hinter das Fahrzeug")
	c.reset()
	assert_eq(c.orbit_pitch, 0.0)


func test_walls_pull_camera_in() -> void:
	var c: ChaseCam = _cam()
	var walls: PackedFloat32Array = PackedFloat32Array()
	# Gebäude 6 m hinter dem Fahrzeug, quer.
	WallBoxes.add(walls, 0.0, 8.0, 10.0, 1.5, 0.0)
	c.update(Vector3.ZERO, 0.0, deg_to_rad(-10.0), DT, _flat, walls)
	assert_true(c.pulled, "Wand im Weg")
	assert_lt(c.position.z, 6.5, "vor der Wand")
	assert_lt(c.distance, c.base_distance())
	# Ein Rechteck um das Fahrzeug selbst (eigener Abstellplatz) zählt nicht.
	var own: PackedFloat32Array = PackedFloat32Array()
	WallBoxes.add(own, 0.0, 0.0, 3.0, 3.0, 0.0)
	c.update(Vector3.ZERO, 0.0, deg_to_rad(-10.0), DT, _flat, own)
	assert_false(c.pulled, "eigener Platz")


func test_ground_raises_camera_and_sightline() -> void:
	var c: ChaseCam = _cam()
	# Hang hinter dem Fahrzeug: steigt nach +Z steil an.
	var hill: Callable = func(_x: float, z: float) -> float: return maxf(z - 2.0, 0.0) * 1.5
	c.update(Vector3(0.0, 0.7, 0.0), 0.0, deg_to_rad(5.0), DT, hill)
	assert_gt(c.raised, 0.0, "angehoben")
	var p: Vector3 = c.position
	assert_gt(p.y, (hill.call(p.x, p.z) as float) + ChaseCam.GROUND_CLEARANCE - 0.01)


func test_clip_planes_keep_vehicle_visible_from_orbit() -> void:
	var c: ChaseCam = _cam(36.0, 16.0)
	c.update(Vector3(0.0, 400000.0, 0.0), 0.0, -0.4, DT, _flat)
	var planes: Vector2 = c.clip_planes(1500.0, 3.5e6)
	assert_lt(planes.x, c.distance * 0.5, "Nahebene vor dem Fahrzeug")
	assert_lte(planes.y / planes.x, ChaseCam.MAX_RATIO + 1.0)
	var low: Vector2 = c.clip_planes(0.08, 900.0)
	assert_almost_eq(low.x, 0.08, 1e-6, "am Boden unverändert")
	assert_almost_eq(low.y, 900.0, 1e-3)
	assert_almost_eq(ChaseCam.direction(0.0, 0.0).z, -1.0, 1e-6)

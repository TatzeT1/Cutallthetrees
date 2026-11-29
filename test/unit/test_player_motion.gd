extends GutTest
## PlayerMotion (src/core, M5.5 Teil 1): Gehen, Sprint, Sprung 1,1 m, Stamm-Kollision,
## Bildraten-Unabhängigkeit, Freiflug.


func _intent(move: Vector2 = Vector2.ZERO, jump: bool = false) -> PlayerMotion.Intent:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = move
	it.jump = jump
	return it


func _apex(dt: float) -> float:
	var m: PlayerMotion = PlayerMotion.new()
	var top: float = 0.0
	m.step(_intent(Vector2.ZERO, true), dt)
	top = maxf(top, m.pos.y)
	for _i: int in roundi(2.0 / dt):
		m.step(_intent(), dt)
		top = maxf(top, m.pos.y)
	assert_true(m.on_ground, "landet wieder")
	return top


func test_jump_height_is_1_1_m() -> void:
	for dt: float in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
		assert_almost_eq(_apex(dt), PlayerMotion.JUMP_HEIGHT, 0.02, "dt = %.4f" % dt)
	assert_almost_eq(PlayerMotion.jump_speed(), sqrt(2.0 * 12.0 * 1.1), 1e-9)


func test_no_double_jump_and_counts() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	m.step(_intent(Vector2.ZERO, true), 0.05)
	var vy: float = m.vel.y
	m.step(_intent(Vector2.ZERO, true), 0.05)
	assert_lt(m.vel.y, vy, "kein Doppelsprung in der Luft")
	assert_eq(m.jumps, 1)


func test_walk_and_sprint_speed() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	for _i: int in 60:
		m.step(_intent(Vector2(0.0, 1.0)), 1.0 / 60.0)
	assert_almost_eq(m.ground_speed(), PlayerMotion.WALK_SPEED, 0.01)
	assert_lt(m.pos.z, -4.0, "vorwärts = −Z bei Blick 0")
	var it: PlayerMotion.Intent = _intent(Vector2(0.0, 1.0))
	it.sprint = true
	for _i: int in 60:
		m.step(it, 1.0 / 60.0)
	assert_almost_eq(m.ground_speed(), PlayerMotion.SPRINT_SPEED, 0.01)
	var side: PlayerMotion.Intent = _intent(Vector2(1.0, 1.0))
	side.yaw = PI * 0.5
	var m2: PlayerMotion = PlayerMotion.new()
	for _i: int in 120:
		m2.step(side, 1.0 / 60.0)
	assert_almost_eq(m2.ground_speed(), PlayerMotion.WALK_SPEED, 0.01, "diagonal nicht schneller")


func test_frame_rate_independent() -> void:
	var a: PlayerMotion = PlayerMotion.new()
	var b: PlayerMotion = PlayerMotion.new()
	var it: PlayerMotion.Intent = _intent(Vector2(0.3, 1.0), true)
	a.step(it, 1.0 / 30.0)
	b.step(it, 1.0 / 144.0)
	var plain: PlayerMotion.Intent = _intent(Vector2(0.3, 1.0))
	for _i: int in 29:
		a.step(plain, 1.0 / 30.0)
	for _i: int in 143:
		b.step(plain, 1.0 / 144.0)
	assert_almost_eq(a.pos.x, b.pos.x, 0.05)
	assert_almost_eq(a.pos.z, b.pos.z, 0.05)
	assert_almost_eq(a.pos.y, b.pos.y, 0.02)


func test_trunks_block_and_slide() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	var trunk: PackedVector3Array = PackedVector3Array([Vector3(0.0, -2.0, 0.5)])
	for _i: int in 120:
		m.step(_intent(Vector2(0.0, 1.0)), 1.0 / 60.0, trunk)
		var d: float = Vector2(m.pos.x - 0.0, m.pos.z + 2.0).length()
		assert_gte(d, 0.5 + PlayerMotion.BODY_RADIUS - 1e-4, "kein Durchdringen")
		if is_failing():
			return
	assert_gt(m.pos.z, -2.0, "steht vor dem Stamm")
	# Schräg angelaufen gleitet man vorbei.
	var s: PlayerMotion = PlayerMotion.new()
	s.pos = Vector3(0.2, 0.0, 0.0)
	for _i: int in 180:
		s.step(_intent(Vector2(0.0, 1.0)), 1.0 / 60.0, trunk)
	assert_lt(s.pos.z, -3.0, "gleitet am Stamm vorbei")
	assert_almost_eq(PlayerMotion.trunk_radius(1.0), ForestCells.TRUNK_RADIUS, 1e-9)


func test_free_flight_climbs_and_stays_above_ground() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	m.flying = true
	var up: PlayerMotion.Intent = _intent()
	up.vertical = 1.0
	m.step(up, 1.0)
	assert_gt(m.pos.y, 20.0)
	var down: PlayerMotion.Intent = _intent()
	down.vertical = -1.0
	for _i: int in 50:
		m.step(down, 0.5)
	assert_eq(m.pos.y, 0.0, "nicht unter den Boden")
	assert_true(m.on_ground)


# --- Gelände (M5.5 Teil 2) -------------------------------------------------------------


## Rampe: Höhe steigt in −Z-Richtung mit der Steigung [member grade] (ab z < 0).
class Ramp:
	extends PlayerMotion.Ground
	var grade: float = 0.5

	func height(_x: float, z: float) -> float:
		return maxf(-z, 0.0) * grade

	func is_flat() -> bool:
		return false


## Becken: Wasserspiegel 0, Boden fällt ab x > 0 linear auf −[member depth].
class Pool:
	extends PlayerMotion.Ground
	var depth: float = 3.0

	func height(x: float, _z: float) -> float:
		return 1.0 - clampf(x, 0.0, 10.0) / 10.0 * (depth + 1.0)

	func water_level() -> float:
		return 0.0

	func is_flat() -> bool:
		return false


## Klippe: Plateau 20 m hoch für z > 0, davor 0.
class Cliff:
	extends PlayerMotion.Ground

	func height(_x: float, z: float) -> float:
		return 20.0 if z > 0.0 else 0.0

	func is_flat() -> bool:
		return false


func _walk(m: PlayerMotion, seconds: float, move: Vector2 = Vector2(0.0, 1.0)) -> void:
	for _i: int in roundi(seconds * 60.0):
		m.step(_intent(move), 1.0 / 60.0)


func test_walks_up_moderate_slopes() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	var ramp: Ramp = Ramp.new()
	ramp.grade = tan(deg_to_rad(30.0))
	m.ground = ramp
	_walk(m, 3.0)
	assert_lt(m.pos.z, -12.0, "30°: kommt voran")
	assert_almost_eq(m.pos.y, ramp.height(m.pos.x, m.pos.z), 1e-4, "auf dem Hang")
	assert_true(m.on_ground)


func test_too_steep_slope_blocks_and_slides() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	var ramp: Ramp = Ramp.new()
	ramp.grade = tan(deg_to_rad(60.0))
	m.ground = ramp
	m.pos = Vector3(0.0, 0.0, 0.5)
	_walk(m, 3.0)
	assert_lt(m.pos.y, 0.5, "60°: kommt nicht hinauf")
	assert_gt(m.pos.z, -0.5, "bleibt am Fuß der Wand")
	# Oben auf dem Hang abgesetzt: rutscht ab.
	var s: PlayerMotion = PlayerMotion.new()
	s.ground = ramp
	s.pos = Vector3(0.0, ramp.height(0.0, -3.0), -3.0)
	_walk(s, 2.0, Vector2.ZERO)
	assert_gt(s.pos.z, -2.0, "rutscht ab")


func test_wading_slows_and_deep_water_swims() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	var pool: Pool = Pool.new()
	m.ground = pool
	assert_eq(m.depth_at(0.0, 0.0), 0.0, "Ufer trocken")
	assert_almost_eq(m.depth_at(10.0, 0.0), pool.depth, 1e-6)
	# Waten: zwischen 0,6 und 1,4 m Tiefe halbe Geschwindigkeit.
	var x_wade: float = 10.0 * (1.0 + 1.0) / (pool.depth + 1.0)
	m.pos = Vector3(x_wade, m.floor_at(x_wade, 0.0), 0.0)
	var it: PlayerMotion.Intent = _intent(Vector2(0.0, 1.0))
	it.yaw = 0.0
	for _i: int in 30:
		m.step(it, 1.0 / 60.0)
		m.pos.x = x_wade
	assert_almost_eq(m.ground_speed(), PlayerMotion.WALK_SPEED * PlayerMotion.WADE_FACTOR, 0.05)
	# Schwimmen: Füße auf Wasserspiegel − 1,4 m, kein Sprung.
	var w: PlayerMotion = PlayerMotion.new()
	w.ground = pool
	w.pos = Vector3(10.0, w.floor_at(10.0, 0.0), 0.0)
	assert_almost_eq(w.pos.y, -PlayerMotion.SWIM_DEPTH, 1e-6)
	w.step(_intent(Vector2.ZERO, true), 1.0 / 60.0)
	assert_true(w.swimming)
	assert_eq(w.jumps, 0, "im tiefen Wasser kein Sprung")
	assert_almost_eq(w.pos.y, -PlayerMotion.SWIM_DEPTH, 1e-6, "bleibt an der Oberfläche")


func test_walking_off_a_cliff_falls() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	m.ground = Cliff.new()
	m.pos = Vector3(0.0, 20.0, 1.0)
	var falling: bool = false
	for _i: int in 180:
		m.step(_intent(Vector2(0.0, 1.0)), 1.0 / 60.0)
		if not m.on_ground and m.pos.y > 0.5:
			falling = true
	assert_true(falling, "hebt an der Kante ab")
	assert_almost_eq(m.pos.y, 0.0, 1e-4, "landet unten")
	assert_true(m.on_ground)


func test_terrain_ground_uses_world_origin() -> void:
	var t: Terrain = Terrain.shared(20261128)
	var o: WorldOrigin = WorldOrigin.new()
	o.recenter(20480.0, -4096.0)
	var g: PlayerMotion.TerrainGround = PlayerMotion.TerrainGround.new(t, o)
	assert_almost_eq(g.height(12.5, -7.0), t.height(20480.0 + 12.5, -4096.0 - 7.0), 1e-9)
	assert_eq(g.water_level(), Terrain.WATER_LEVEL)
	var m: PlayerMotion = PlayerMotion.new()
	m.ground = g
	m.pos = Vector3(3.0, m.floor_at(3.0, 4.0), 4.0)
	_walk(m, 1.0)
	assert_almost_eq(m.pos.y, m.floor_at(m.pos.x, m.pos.z), 0.05, "folgt dem Gelände")


## M5.5 Teil 3: Absprung mit Fallschirm – schnell aus der Höhe, sanft am Boden, danach weg.
func test_parachute_descends_fast_then_softly() -> void:
	var m: PlayerMotion = PlayerMotion.new()
	m.pos = Vector3(0.0, 5000.0, 0.0)
	m.open_parachute(Vector3(0.0, 0.0, -300.0))
	assert_true(m.parachute)
	assert_lte(m.vel.length(), PlayerMotion.PARACHUTE_SPEED + 1e-6, "Fahrt gedämpft")
	var t: float = 0.0
	var last_vy: float = 0.0
	while not m.on_ground and t < 120.0:
		last_vy = m.vel.y
		m.step(_intent(Vector2(0.0, 1.0), true), 1.0 / 30.0)
		t += 1.0 / 30.0
	assert_true(m.on_ground, "gelandet")
	assert_lt(t, 40.0, "aus 5 km in weniger als 40 s")
	assert_gte(last_vy, -PlayerMotion.PARACHUTE_SINK - 0.5, "sanft aufgesetzt")
	assert_false(m.parachute, "Schirm nach der Landung weg")
	assert_eq(m.jumps, 0, "kein Sprung am Schirm")

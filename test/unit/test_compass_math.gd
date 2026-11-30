extends GutTest
## CompassMath (M5.5 Teil 5): Blickrichtung, Peilung, Lage auf der Leiste, Front-Entfernung.


func test_heading_and_bearing_convention() -> void:
	assert_almost_eq(CompassMath.heading_of(Vector3(0, 0, -1)), 0.0, 1e-6, "Blick nach −Z = N")
	assert_almost_eq(CompassMath.heading_of(Vector3(1, 0, 0)), -PI * 0.5, 1e-6, "Osten")
	assert_eq(CompassMath.heading_of(Vector3.UP), 0.0)
	assert_almost_eq(CompassMath.bearing(Vector2.ZERO, Vector2(0, -10)), 0.0, 1e-6)
	assert_almost_eq(CompassMath.bearing(Vector2.ZERO, Vector2(10, 0)), -PI * 0.5, 1e-6)
	assert_eq(CompassMath.bearing(Vector2.ONE, Vector2.ONE), 0.0)


func test_relative_and_strip() -> void:
	# Blick nach Norden, Ziel im Osten: rechts auf der Leiste.
	var rel: float = CompassMath.relative(-PI * 0.5, 0.0)
	assert_almost_eq(rel, -PI * 0.5, 1e-6)
	assert_true(is_nan(CompassMath.strip_x(rel)), "90° liegt außerhalb von ±75°")
	assert_eq(CompassMath.strip_x(rel, true), 1.0, "rechts angeheftet")
	assert_almost_eq(CompassMath.strip_x(deg_to_rad(-37.5)), 0.5, 1e-6)
	assert_almost_eq(CompassMath.strip_x(deg_to_rad(37.5)), -0.5, 1e-6, "links")
	assert_almost_eq(CompassMath.relative(3.0, -3.0), 6.0 - TAU, 1e-6, "gewickelt")
	assert_almost_eq(CompassMath.relative(PI, 0.0), PI, 1e-6)
	assert_eq(CompassMath.CARDINALS.size(), 4)


func test_front_distance_and_point() -> void:
	assert_almost_eq(CompassMath.front_distance(Vector2(30, 40), 200.0), 150.0, 1e-6)
	assert_almost_eq(CompassMath.front_distance(Vector2(300, 400), 200.0), 300.0, 1e-6)
	var p: Vector2 = CompassMath.front_point(Vector2(30, 40), 100.0)
	assert_almost_eq(p.x, 60.0, 1e-4)
	assert_almost_eq(p.y, 80.0, 1e-4)
	var q: Vector2 = CompassMath.front_point(Vector2.ZERO, 50.0, 0.0)
	assert_almost_eq(q.x, 50.0, 1e-4, "am Ursprung in Ersatzrichtung")

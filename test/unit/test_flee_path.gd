extends GutTest
## Weg fliehender Tiere am Waldrand (M3 Teil C).


func test_starts_at_edge_in_view_and_runs_outward() -> void:
	var eye: Vector2 = Vector2(3.0, -2.0)
	var fwd: Vector2 = Vector2(0.0, -1.0)
	for i: int in 9:
		var f: FleePath = FleePath.plan(eye, fwd, 40.0, float(i) / 8.0, 0.2 if i % 2 else 0.8)
		assert_almost_eq(f.start.length(), 40.0 + FleePath.EDGE_OFFSET, 1e-3, "an der Kante")
		assert_gt((f.start - eye).normalized().dot(fwd), 0.6, "im Blickfeld")
		assert_gt(f.direction.dot(f.start.normalized()), 0.1, "nach außen in den Wald")
		var side: float = absf(f.direction.cross(f.start.normalized()))
		assert_gt(side, 0.5, "schräg durchs Bild")
		assert_almost_eq(f.direction.length(), 1.0, 1e-6)


func test_sprint_then_constant_speed() -> void:
	var f: FleePath = FleePath.plan(Vector2.ZERO, Vector2.UP, 20.0, 0.5, 0.9, 8.0, 4.0)
	assert_eq(f.distance_at(0.0), 0.0)
	var d1: float = f.distance_at(FleePath.SPRINT_TIME)
	var d2: float = f.distance_at(FleePath.SPRINT_TIME + 1.0)
	assert_almost_eq(d2 - d1, 8.0, 1e-6, "danach gleichmäßig")
	assert_lt(d1, 8.0 * FleePath.SPRINT_TIME, "Losspurten langsamer")
	assert_eq(f.distance_at(10.0), f.distance_at(4.0), "endet nach der Laufzeit")
	var p: Vector2 = f.position_at(2.0)
	assert_almost_eq((p - f.start).length(), f.distance_at(2.0), 1e-4)
	assert_true(f.is_done(4.0))
	assert_false(f.is_done(3.9))


func test_heading_matches_direction() -> void:
	var f: FleePath = FleePath.plan(Vector2.ZERO, Vector2.RIGHT, 30.0, 0.5, 0.1)
	var h: float = f.heading()
	# Modell blickt in +Z: Drehung h um Y bildet (0, 1) auf (sin h, cos h) ab.
	assert_almost_eq(sin(h), f.direction.x, 1e-6)
	assert_almost_eq(cos(h), f.direction.y, 1e-6)


func test_degenerate_input_is_safe() -> void:
	var f: FleePath = FleePath.plan(Vector2.ZERO, Vector2.ZERO, -5.0, 0.0, 0.0, 0.0, 0.0)
	assert_gt(f.speed, 0.0)
	assert_gt(f.duration, 0.0)
	assert_true(f.start.is_finite())

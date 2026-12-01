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


func _overlaps(c: PackedFloat32Array, w: PackedFloat32Array, gap: float) -> bool:
	for i: int in c.size():
		for j: int in range(i + 1, c.size()):
			if absf(c[i] - c[j]) < (w[i] + w[j]) * 0.5 + gap - 1e-3:
				return true
	return false


## Paket Q: Entfernungen nebeneinander liegender Marken überdecken sich nicht mehr.
func test_spread_labels_removes_overlaps() -> void:
	var w: PackedFloat32Array = [40.0, 50.0, 30.0]
	var c: PackedFloat32Array = [200.0, 205.0, 210.0]
	var out: PackedFloat32Array = CompassMath.spread_labels(c, w, 0.0, 440.0, 6.0)
	assert_false(_overlaps(out, w, 6.0), "keine Überdeckung: %s" % out)
	assert_lt(out[0], out[1], "Reihenfolge bleibt")
	assert_lt(out[1], out[2])
	assert_almost_eq(out[0], 200.0, 0.01, "das linke bleibt stehen")


func test_spread_labels_leaves_separate_labels_alone() -> void:
	var w: PackedFloat32Array = [40.0, 40.0]
	var c: PackedFloat32Array = [100.0, 300.0]
	assert_eq(CompassMath.spread_labels(c, w, 0.0, 440.0, 6.0), c)


func test_spread_labels_respects_the_bar_edges() -> void:
	var w: PackedFloat32Array = [50.0, 60.0]
	# Beide Marken rechts am Rand angeheftet: links daneben statt über den Rand hinaus.
	var c: PackedFloat32Array = [440.0, 440.0]
	var out: PackedFloat32Array = CompassMath.spread_labels(c, w, -20.0, 460.0, 6.0)
	assert_false(_overlaps(out, w, 6.0))
	for i: int in 2:
		assert_lte(out[i] + w[i] * 0.5, 460.0 + 1e-3, "rechter Rand")
		assert_gte(out[i] - w[i] * 0.5, -20.0 - 1e-3, "linker Rand")
	# Zu viele für den Bereich: symmetrisch überschritten, aber ohne Überdeckung.
	var many_w: PackedFloat32Array = [100.0, 100.0, 100.0]
	var many: PackedFloat32Array = CompassMath.spread_labels(
		[50.0, 50.0, 50.0], many_w, 0.0, 200.0, 0.0
	)
	assert_false(_overlaps(many, many_w, 0.0))
	assert_almost_eq(many[0] - 50.0, -50.0, 0.01)
	assert_almost_eq(many[2] + 50.0, 250.0, 0.01)

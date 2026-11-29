extends GutTest
## VantageMath (src/core): Geometrie der Ego-Sicht aus der Höhe, Passung zur Stufengrenze
## C_s und Kreisen (seit M5.5 ohne Aufstiegsfahrt, Schwenken und Fahren). Ohne Nodes.

const EPS: float = 1e-6


func test_stage_area_and_radius() -> void:
	# 1.000 Bäume bei 0,07 Bäumen/m² = 14.286 m², Radius ~67,4 m.
	assert_almost_eq(VantageMath.stage_area(1000.0), 1000.0 / 0.07, 1e-3)
	assert_almost_eq(VantageMath.stage_radius(1000.0), sqrt(1000.0 / 0.07 / PI), 1e-6)
	assert_almost_eq(VantageMath.stage_radius(1000.0), 67.43, 0.01)
	assert_eq(VantageMath.stage_area(-5.0), 0.0, "negative Anzahl = keine Fläche")
	# Ganzer Amazonas: 390 Mrd. Bäume ~ 5,57 Mio. km² (Plan 1.3).
	assert_almost_eq(VantageMath.stage_area(3.9e11) / 1e12, 5.57, 0.01)


func test_horizon_distance_and_dip() -> void:
	assert_eq(VantageMath.horizon_distance(0.0), 0.0)
	assert_eq(VantageMath.horizon_dip(-1.0), 0.0)
	# Faustformel: ~3,57 km · sqrt(h in m).
	assert_almost_eq(VantageMath.horizon_distance(1.7), 3570.0 * sqrt(1.7), 15.0)
	assert_almost_eq(VantageMath.horizon_distance(400000.0) / 1000.0, 2200.0, 10.0)
	assert_almost_eq(VantageMath.horizon_dip(400000.0), 19.8, 0.3)
	assert_gt(VantageMath.horizon_dip(100000.0), VantageMath.horizon_dip(20000.0))


func test_ground_distance_flat_and_curved() -> void:
	# Ebene: h / tan(Winkel).
	assert_almost_eq(VantageMath.ground_distance(100.0, 45.0, false), 100.0, 1e-6)
	assert_almost_eq(
		VantageMath.ground_distance(100.0, 10.0, false), 100.0 / tan(deg_to_rad(10.0)), 1e-6
	)
	# Senkrecht nach unten: 0; über dem Horizont: unendlich.
	assert_eq(VantageMath.ground_distance(100.0, 90.0), 0.0)
	assert_eq(VantageMath.ground_distance(100.0, 0.0), INF)
	assert_eq(VantageMath.ground_distance(100.0, -5.0), INF)
	assert_eq(VantageMath.ground_distance(0.0, 30.0), INF, "ohne Höhe keine Sichtlinie zum Boden")
	# Unter der Kimmtiefe trifft die Sichtlinie die Kugel nicht.
	var dip: float = VantageMath.horizon_dip(400000.0)
	assert_eq(VantageMath.ground_distance(400000.0, dip * 0.9), INF)
	assert_lt(VantageMath.ground_distance(400000.0, dip * 1.1), INF)
	# In geringer Höhe sind Kugel und Ebene praktisch gleich.
	var flat: float = VantageMath.ground_distance(60.0, 5.0, false)
	assert_almost_eq(VantageMath.ground_distance(60.0, 5.0), flat, flat * 1e-3)


func test_depression_is_inverse_of_ground_distance() -> void:
	for h: float in [1.7, 300.0, 5000.0, 100000.0, 400000.0]:
		for dep: float in [25.0, 40.0, 70.0]:
			var d: float = VantageMath.ground_distance(h, dep)
			assert_almost_eq(VantageMath.depression_of(h, d), dep, 1e-4, "h=%s dep=%s" % [h, dep])
		var d_flat: float = VantageMath.ground_distance(h, 30.0, false)
		assert_almost_eq(VantageMath.depression_of(h, d_flat, false), 30.0, 1e-6)
	assert_eq(VantageMath.depression_of(100.0, 0.0), 90.0)


func test_screen_row_roundtrip() -> void:
	# Die Bildmitte liegt bei der Kamera-Neigung.
	assert_almost_eq(VantageMath.screen_row(20.0, -20.0, 60.0), 0.5, EPS)
	assert_almost_eq(
		VantageMath.screen_row(-10.0, 0.0, 60.0),
		0.5 - 0.5 * tan(deg_to_rad(10.0)) / tan(deg_to_rad(30.0)),
		EPS
	)
	# Oberer Bildrand = halbes Sichtfeld über der Bildmitte.
	assert_almost_eq(VantageMath.screen_row(-30.0, 0.0, 60.0), 0.0, EPS)
	assert_almost_eq(VantageMath.screen_row(30.0, 0.0, 60.0), 1.0, EPS)
	for row: float in [0.0, 0.3, 0.5, 0.8]:
		var dep: float = VantageMath.depression_for_row(row, -25.0, 52.0)
		assert_almost_eq(VantageMath.screen_row(dep, -25.0, 52.0), row, 1e-6)


func test_fog_half_distance() -> void:
	assert_eq(VantageMath.fog_half_distance(0.0), INF)
	assert_almost_eq(VantageMath.fog_half_distance(0.01), log(2.0) / 0.01, 1e-6)
	# Bei der Halbwertsweite ist 1 − exp(−Dichte · d) genau 0,5 (Godots Exponential-Nebel).
	var d: float = VantageMath.fog_half_distance(0.003)
	assert_almost_eq(1.0 - exp(-0.003 * d), 0.5, 1e-9)


func test_view_distance_is_fog_limited_near_ground() -> void:
	# Zu Fuß liegt die Bezugszeile über dem Horizont: der Nebel begrenzt die Sicht.
	var d: float = VantageMath.view_distance(1.7, -4.0, 70.0, 0.0104)
	assert_almost_eq(d, VantageMath.fog_half_distance(0.0104), 1e-6)
	# Aus der Höhe begrenzt die Geometrie (Bezugszeile trifft den Boden vor der Nebelgrenze).
	var g: float = VantageMath.view_distance(300.0, -19.0, 60.0, 1e-9)
	var dep: float = VantageMath.depression_for_row(VantageMath.REF_ROW, -19.0, 60.0)
	assert_almost_eq(g, VantageMath.ground_distance(300.0, dep), 1e-3)
	# Ohne Boden in der Bezugszeile und ohne Nebel: höchstens bis zum Horizont.
	var hz: float = VantageMath.view_distance(1000.0, 10.0, 40.0, 0.0)
	assert_almost_eq(hz, VantageMath.horizon_distance(1000.0), 1e-3)
	assert_eq(VantageMath.view_distance(1000.0, 10.0, 40.0, 0.0, false), INF)


func test_ground_area_cap_and_disc() -> void:
	assert_almost_eq(VantageMath.ground_area(100.0, false), PI * 1e4, 1e-6)
	# Kleine Kappe ~ Kreis; große Kappe kleiner als der Kreis mit gleicher Bogenlänge.
	assert_almost_eq(VantageMath.ground_area(1000.0), PI * 1e6, PI * 1e6 * 1e-6)
	assert_lt(VantageMath.ground_area(1.5e6), VantageMath.ground_area(1.5e6, false))
	# Halbkugel: 2·pi·R²; mehr als die ganze Kugel geht nicht.
	var r: float = VantageMath.EARTH_RADIUS
	assert_almost_eq(VantageMath.ground_area(r * PI * 0.5), TAU * r * r, TAU * r * r * 1e-9)
	assert_almost_eq(VantageMath.ground_area(r * 10.0), 2.0 * TAU * r * r, TAU * r * r * 1e-9)


func test_fit_ratio_and_band() -> void:
	# Kreis ohne Krümmung mit Radius = Stufenradius passt genau (Verhältnis 1).
	var trees: float = 1000.0
	var fog: float = log(2.0) / VantageMath.stage_radius(trees)
	var ratio: float = VantageMath.fit_ratio(1.7, -4.0, 70.0, fog, trees, false)
	assert_almost_eq(ratio, 1.0, 1e-6)
	assert_true(VantageMath.fits(ratio))
	assert_true(VantageMath.fits(VantageMath.FIT_MIN))
	assert_true(VantageMath.fits(VantageMath.FIT_MAX))
	assert_false(VantageMath.fits(0.49))
	assert_false(VantageMath.fits(2.01))
	assert_eq(VantageMath.fit_ratio(10.0, -10.0, 60.0, 0.01, 0.0), INF, "Stufe ohne Fläche")
	assert_almost_eq(
		VantageMath.visible_area(1.7, -4.0, 70.0, fog, false), VantageMath.stage_area(trees), 1e-3
	)


func test_log_lerp() -> void:
	assert_almost_eq(VantageMath.log_lerp(1.0, 100.0, 0.5), 10.0, 1e-9)
	assert_almost_eq(VantageMath.log_lerp(2.0, 8.0, 0.0), 2.0, 1e-9)
	assert_almost_eq(VantageMath.log_lerp(0.0, 8.0, 0.5), 4.0, 1e-9, "ohne Logarithmus linear")


func _pose(
	h: float, pitch: float, fov: float, near: float, far: float, fog: float
) -> VantageMath.Pose:
	return VantageMath.Pose.make(h, pitch, fov, near, far, fog)


func test_pose_copy() -> void:
	var a: VantageMath.Pose = _pose(5.0, -3.0, 61.0, 0.2, 500.0, 0.004)
	a.x = 1.0
	a.z = 2.0
	a.yaw = 33.0
	a.space = 0.4
	var b: VantageMath.Pose = a.copy()
	b.height = 9.0
	assert_eq(a.height, 5.0, "Kopie ist unabhängig")
	assert_eq(
		[b.x, b.z, b.yaw, b.space, b.fov, b.near, b.far], [1.0, 2.0, 33.0, 0.4, 61.0, 0.2, 500.0]
	)


func test_orbit_keeps_radius_and_faces_center() -> void:
	for t: float in [0.0, 10.0, 40.0, 79.0]:
		var pl: VantageMath.Placement = VantageMath.orbit(t, 350.0, 160.0, 30.0)
		assert_almost_eq(Vector2(pl.x, pl.z).length(), 350.0, 1e-6)
		var h: float = deg_to_rad(pl.heading)
		var fwd: Vector2 = Vector2(-sin(h), -cos(h))
		var to_center: Vector2 = -Vector2(pl.x, pl.z).normalized()
		assert_almost_eq(fwd.dot(to_center), 1.0, 1e-6, "Nase zur Mitte")
	var start: VantageMath.Placement = VantageMath.orbit(0.0, 100.0, 60.0, 30.0)
	assert_almost_eq(start.heading, 30.0, 1e-9, "Kurs bei t = 0")
	var half: VantageMath.Placement = VantageMath.orbit(30.0, 100.0, 60.0, 30.0)
	assert_almost_eq(wrapf(half.heading - 210.0, -180.0, 180.0), 0.0, 1e-6, "halbe Runde")
	var still: VantageMath.Placement = VantageMath.orbit(99.0, 100.0, 0.0, 30.0)
	assert_almost_eq(still.heading, 30.0, 1e-9, "Periode 0 = steht")

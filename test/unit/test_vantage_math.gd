extends GutTest
## VantageMath (src/core): Geometrie der Ego-Standorte, Passung zur Stufengrenze C_s,
## Aufstiegsfahrt und automatische Bewegungen (Kreisen, Schwenken, Fahren). Ohne Nodes.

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


func test_transition_kind() -> void:
	var fly: VantageMath.Transition = VantageMath.Transition.FLY
	var snap: VantageMath.Transition = VantageMath.Transition.SNAP
	assert_eq(VantageMath.transition_kind(0, 1, false), fly, "nächste Stufe im Spiel: Fahrt")
	assert_eq(VantageMath.transition_kind(7, 8, false), fly)
	assert_eq(VantageMath.transition_kind(3, 3, false), VantageMath.Transition.NONE)
	assert_eq(VantageMath.transition_kind(3, 3, true), VantageMath.Transition.NONE)
	assert_eq(VantageMath.transition_kind(0, 1, true), snap, "Laden/Offline/Debug: Sprung")
	assert_eq(VantageMath.transition_kind(0, 2, false), snap, "mehrere Stufen auf einmal")
	assert_eq(VantageMath.transition_kind(4, 3, false), snap, "zurück (z. B. Checkpoint)")
	assert_eq(VantageMath.transition_kind(-1, 0, false), snap, "erster Standort")


func test_ascent_duration_is_bounded_and_grows() -> void:
	var short: float = VantageMath.ascent_duration(1.7, 4.0)
	var long: float = VantageMath.ascent_duration(4.0, 60.0)
	assert_gte(short, VantageMath.ASCENT_MIN_S)
	assert_lte(long, VantageMath.ASCENT_MAX_S)
	assert_gt(long, short, "größerer Höhensprung = etwas längere Fahrt")
	assert_almost_eq(
		VantageMath.ascent_duration(100000.0, 400000.0),
		clampf(2.2 + 0.35 * log(4.0), 2.5, 4.0),
		1e-6
	)
	assert_almost_eq(VantageMath.ascent_duration(1.0, 1e9), VantageMath.ASCENT_MAX_S, 1e-9)
	assert_almost_eq(VantageMath.ascent_duration(0.0, 0.0), VantageMath.ASCENT_MIN_S, 1e-9)


func test_ease_and_log_lerp() -> void:
	assert_eq(VantageMath.ease_in_out(0.0), 0.0)
	assert_eq(VantageMath.ease_in_out(1.0), 1.0)
	assert_almost_eq(VantageMath.ease_in_out(0.5), 0.5, EPS)
	assert_eq(VantageMath.ease_in_out(-3.0), 0.0)
	assert_eq(VantageMath.ease_in_out(7.0), 1.0)
	assert_lt(VantageMath.ease_in_out(0.1), 0.1, "weicher Anfang")
	assert_almost_eq(VantageMath.log_lerp(1.0, 100.0, 0.5), 10.0, 1e-9)
	assert_almost_eq(VantageMath.log_lerp(2.0, 8.0, 0.0), 2.0, 1e-9)
	assert_almost_eq(VantageMath.log_lerp(0.0, 8.0, 0.5), 4.0, 1e-9, "ohne Logarithmus linear")


func _pose(
	h: float, pitch: float, fov: float, near: float, far: float, fog: float
) -> VantageMath.Pose:
	return VantageMath.Pose.make(h, pitch, fov, near, far, fog)


func test_ascent_pose_endpoints_and_midpoint() -> void:
	var a: VantageMath.Pose = _pose(1.7, -4.0, 70.0, 0.08, 900.0, 0.01)
	a.yaw = 170.0
	var b: VantageMath.Pose = _pose(4.0, -6.0, 72.0, 0.08, 1400.0, 0.003)
	b.yaw = -170.0
	b.x = 10.0
	b.space = 1.0
	var p0: VantageMath.Pose = VantageMath.ascent_pose(a, b, 0.0)
	var p1: VantageMath.Pose = VantageMath.ascent_pose(a, b, 1.0)
	assert_almost_eq(p0.height, 1.7, 1e-9)
	assert_almost_eq(p0.pitch, -4.0, 1e-9)
	assert_almost_eq(p0.yaw, 170.0, 1e-9)
	assert_almost_eq(p1.height, 4.0, 1e-9)
	assert_almost_eq(p1.pitch, -6.0, 1e-9)
	assert_almost_eq(p1.fov, 72.0, 1e-9)
	assert_almost_eq(p1.far, 1400.0, 1e-6)
	assert_almost_eq(p1.fog_density, 0.003, 1e-9)
	assert_almost_eq(p1.x, 10.0, 1e-9)
	assert_almost_eq(p1.space, 1.0, 1e-9)
	assert_almost_eq(wrapf(p1.yaw - (-170.0), -180.0, 180.0), 0.0, 1e-6)
	var mid: VantageMath.Pose = VantageMath.ascent_pose(a, b, 0.5)
	assert_almost_eq(mid.height, sqrt(1.7 * 4.0), 1e-6, "Höhe logarithmisch")
	assert_lt(mid.pitch, -5.0 - 5.0, "nickt in der Mitte nach unten")
	# Kürzester Weg: von 170° über 180° nach −170°, nicht rückwärts über 0°.
	assert_true(absf(mid.yaw) > 170.0, "dreht über ±180°, nicht über 0°")
	assert_almost_eq(mid.space, 0.5, 1e-9)
	# Ohne Nebel an beiden Enden bleibt der Nebel aus.
	var c: VantageMath.Pose = _pose(1.0, 0.0, 60.0, 0.1, 100.0, 0.0)
	var d: VantageMath.Pose = _pose(2.0, 0.0, 60.0, 0.1, 100.0, 0.0)
	assert_eq(VantageMath.ascent_pose(c, d, 0.5).fog_density, 0.0)


func test_ascent_height_is_monotonic() -> void:
	var a: VantageMath.Pose = _pose(300.0, -19.0, 60.0, 1.5, 25000.0, 8e-5)
	var b: VantageMath.Pose = _pose(1500.0, -21.0, 58.0, 6.0, 80000.0, 2.4e-5)
	var last: float = 0.0
	for i: int in 21:
		var p: VantageMath.Pose = VantageMath.ascent_pose(a, b, i / 20.0)
		assert_gte(p.height, last - 1e-6)
		assert_gte(p.pitch, -85.0)
		last = p.height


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


func test_pan_swings_around_start() -> void:
	assert_almost_eq(VantageMath.pan(0.0, 10.0, 50.0, 20.0).heading, 20.0, 1e-9)
	assert_almost_eq(VantageMath.pan(12.5, 10.0, 50.0, 20.0).heading, 30.0, 1e-6)
	assert_almost_eq(VantageMath.pan(37.5, 10.0, 50.0, 20.0).heading, 10.0, 1e-6)
	assert_almost_eq(VantageMath.pan(5.0, 10.0, 0.0, 20.0).heading, 20.0, 1e-9)
	assert_almost_eq(VantageMath.pan(0.0, 0.0, 10.0, 179.0 + 2.0).heading, -179.0, 1e-6)
	var pl: VantageMath.Placement = VantageMath.pan(3.0, 10.0, 50.0, 0.0)
	assert_eq(Vector2(pl.x, pl.z), Vector2.ZERO, "Schwenken auf der Stelle")


func test_drive_forward_steer_and_limit() -> void:
	var from: VantageMath.Placement = VantageMath.Placement.new()
	var pl: VantageMath.Placement = VantageMath.drive(from, 1.0, 0.0, 4.0, 45.0, 50.0, 1.0)
	assert_almost_eq(pl.z, -4.0, 1e-6, "vorwärts = −Z bei Kurs 0")
	assert_almost_eq(pl.x, 0.0, 1e-6)
	var back: VantageMath.Placement = VantageMath.drive(from, -1.0, 0.0, 4.0, 45.0, 50.0, 0.5)
	assert_almost_eq(back.z, 2.0, 1e-6)
	var right: VantageMath.Placement = VantageMath.drive(from, 0.0, 1.0, 4.0, 45.0, 50.0, 1.0)
	assert_almost_eq(right.heading, -45.0, 1e-6, "rechts lenken = Kurs sinkt")
	assert_eq(Vector2(right.x, right.z), Vector2.ZERO, "Lenken ohne Gas dreht auf der Stelle")
	var far: VantageMath.Placement = VantageMath.drive(from, 1.0, 0.0, 4.0, 45.0, 10.0, 60.0)
	assert_almost_eq(Vector2(far.x, far.z).length(), 10.0, 1e-6, "bleibt im Radius")
	var clamped: VantageMath.Placement = VantageMath.drive(from, 5.0, -5.0, 4.0, 45.0, 50.0, 1.0)
	assert_almost_eq(clamped.heading, 45.0, 1e-6, "Eingaben auf −1..1 begrenzt")
	assert_almost_eq(Vector2(clamped.x, clamped.z).length(), 4.0, 1e-6)
	var none: VantageMath.Placement = VantageMath.drive(from, 1.0, 1.0, 4.0, 45.0, 50.0, -1.0)
	assert_eq(Vector2(none.x, none.z), Vector2.ZERO, "negatives dt bewegt nichts")
	assert_eq(none.heading, 0.0)

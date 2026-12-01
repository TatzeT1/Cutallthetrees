extends GutTest
## Playtest-Runde 2, Paket Q (H4): Griff der Ego-Hand als reine Rechnung (HandGrip) – Griffe aus
## der asset_map, Lage der Hand am Griffpunkt, Sichtprüfung der Klinge, Begrenzen der
## Ausholbewegung und der Unterarm, der beim Schwung nicht als starrer Hebel mitschwingt.

const EPS: float = 1e-4


func _close(a: Vector3, b: Vector3, msg: String) -> void:
	assert_lt(a.distance_to(b), EPS, "%s: %s ~ %s" % [msg, a, b])


func test_parse_defaults_and_values() -> void:
	var errors: PackedStringArray = []
	var g: HandGrip.Def = HandGrip.parse({}, "g", errors)
	assert_eq(errors.size(), 0)
	assert_eq(g.pose, "fist")
	assert_eq(g.scale, 1.0)
	g = HandGrip.parse(
		{"pose": "pinch", "curl": 40, "thumb": 50, "roll": 90, "slide": 0.1, "scale": 2.2},
		"g",
		errors
	)
	assert_eq(errors.size(), 0, str(errors))
	assert_eq(g.pose, "pinch")
	assert_almost_eq(g.curl, 40.0, EPS)
	assert_almost_eq(g.thumb, 50.0, EPS)
	assert_almost_eq(g.roll, 90.0, EPS)
	assert_almost_eq(g.slide, 0.1, EPS)
	assert_almost_eq(g.scale, 2.2, EPS)
	assert_eq(HandGrip.base_action("pinch"), "hold_cigarette")
	assert_eq(HandGrip.base_action("fist"), "hold_bottle")


func test_parse_rejects_bad_grips() -> void:
	var bad: Array[Dictionary] = [
		{"pose": "claw"},
		{"curl": 90},
		{"thumb": -70},
		{"slide": 1.0},
		{"scale": 10},
		{"scale": 0.1},
		{"roll": "viel"},
		{"griff": 1},
	]
	for d: Dictionary in bad:
		var errors: PackedStringArray = []
		HandGrip.parse(d, "g", errors)
		assert_gt(errors.size(), 0, "%s abgelehnt" % str(d))


## grip +Y (Gegenstand oben) zeigt zum Arbeitsende (−Z), grip −Z (vom Handteller weg) nach +Y.
func test_grip_axes_in_tool() -> void:
	var g: HandGrip.Def = HandGrip.Def.new()
	var t: Transform3D = HandGrip.grip_in_tool(g)
	_close(t.basis.y, Vector3(0.0, 0.0, -1.0), "oben → Arbeitsende")
	_close(-t.basis.z, Vector3(0.0, 1.0, 0.0), "Handteller weg → +Y")
	assert_almost_eq(t.basis.determinant(), 1.0, EPS, "reine Drehung")
	g.roll = 90.0
	g.slide = 0.1
	var r: Transform3D = HandGrip.grip_in_tool(g)
	_close(r.basis.y, Vector3(0.0, 0.0, -1.0), "Drehung um den Stiel ändert die Achse nicht")
	assert_almost_eq(absf(r.basis.z.dot(t.basis.z)), 0.0, EPS, "um 90° gedreht")
	_close(r.origin, Vector3(0.0, 0.0, -0.1), "entlang des Stiels zum Arbeitsende")


## Das Empty der Hand landet genau auf dem Griffpunkt, auch bei vergrößertem Werkzeug; die Hand
## selbst bleibt unvergrößert.
func test_hand_lands_on_grip() -> void:
	var g: HandGrip.Def = HandGrip.Def.new()
	g.roll = 30.0
	g.slide = 0.05
	var grip_in_hand: Transform3D = Transform3D(
		Basis.from_euler(Vector3(0.3, -0.7, 1.1)), Vector3(0.02, -0.05, 0.07)
	)
	for s: float in [1.0, 2.2]:
		var hand: Transform3D = HandGrip.hand_in_tool(g, grip_in_hand, s)
		var at: Transform3D = hand * grip_in_hand
		var want: Transform3D = HandGrip.grip_in_tool(g)
		_close(at.origin, want.origin * s, "Griffpunkt bei Maßstab %.1f" % s)
		_close(at.basis.y, want.basis.y, "Achse bei Maßstab %.1f" % s)
		assert_almost_eq(hand.basis.get_scale().x, 1.0, EPS, "Hand unvergrößert")


func test_curl_rotates_about_bone_z() -> void:
	var q: Quaternion = Quaternion(Vector3.BACK, 0.4)
	var c: Quaternion = HandGrip.curl(q, 30.0)
	assert_almost_eq(c.get_angle(), 0.4 + deg_to_rad(30.0), 1e-3)
	_close(Basis(c) * Vector3.BACK, Vector3.BACK, "Drehachse z")


func test_view_margin() -> void:
	assert_almost_eq(HandGrip.view_margin(Vector3(0.0, 0.0, -1.0), 70.0, 16.0 / 9.0), 1.0, EPS)
	var top: float = tan(deg_to_rad(35.0))
	assert_almost_eq(HandGrip.view_margin(Vector3(0.0, top, -1.0), 70.0, 1.0), 0.0, EPS, "Rand")
	assert_lt(HandGrip.view_margin(Vector3(0.0, 2.0 * top, -1.0), 70.0, 1.0), 0.0, "außerhalb")
	assert_eq(HandGrip.view_margin(Vector3(0.0, 0.0, 0.5), 70.0, 1.0), -1.0, "hinter der Kamera")
	# Breites Bild: seitlich ist mehr Platz.
	var side: Vector3 = Vector3(1.2 * top, 0.0, -1.0)
	assert_lt(HandGrip.view_margin(side, 70.0, 1.0), 0.0)
	assert_gt(HandGrip.view_margin(side, 70.0, 16.0 / 9.0), 0.0)


## Der Drehpunkt bleibt bei einer Drehung ohne Verschiebung stehen.
func test_posed_keeps_pivot() -> void:
	var rest: Transform3D = Transform3D(
		Basis.from_euler(Vector3(0.1, 0.4, -0.2)), Vector3(0.2, -0.2, -0.5)
	)
	var pivot: Vector3 = Vector3(0.03, -0.1, 0.02)
	var p: Transform3D = HandGrip.posed(rest, pivot, Vector3(0.8, -0.3, 0.5), Vector3.ZERO)
	_close(p * pivot, rest * pivot, "Drehpunkt fest")
	var moved: Transform3D = HandGrip.posed(rest, pivot, Vector3.ZERO, Vector3(0.0, 0.1, 0.0))
	_close(moved * pivot, rest * pivot + Vector3(0.0, 0.1, 0.0), "Verschiebung")


## Ausholen, das die Klinge oben aus dem Bild schwingt, wird so weit begrenzt, dass sie mit dem
## Mindestabstand im Bild bleibt; harmlose Posen bleiben unverändert.
func test_fit_factor_limits_windup() -> void:
	var rest: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.2, -0.25, -0.55))
	var tip: Vector3 = Vector3(0.0, 0.45, 0.0)
	var view: Vector3 = Vector3(70.0, 16.0 / 9.0, 0.08)
	assert_gt(HandGrip.view_margin(rest * tip, view.x, view.y), view.z, "in Ruhe im Bild")
	var rot: Vector3 = Vector3(0.9, 0.0, 0.0)
	var off: Vector3 = Vector3(0.0, 0.15, 0.06)
	var full: Transform3D = HandGrip.posed(rest, Vector3.ZERO, rot, off)
	assert_lt(HandGrip.view_margin(full * tip, view.x, view.y), 0.0, "ungebremst aus dem Bild")
	var tips: PackedVector3Array = [tip, tip * 0.95 + Vector3(0.03, 0.0, 0.0)]
	var k: float = HandGrip.fit_factor(rest, Vector3.ZERO, rot, off, tips, view)
	assert_between(k, 0.01, 0.99)
	var lim: Transform3D = HandGrip.posed(rest, Vector3.ZERO, rot * k, off * k)
	assert_gte(
		HandGrip.min_margin(lim, tips, view.x, view.y), view.z - 1e-3, "Klinge bleibt im Bild"
	)
	var small: float = HandGrip.fit_factor(rest, Vector3.ZERO, rot * 0.05, Vector3.ZERO, tips, view)
	assert_eq(small, 1.0, "kleine Pose unverändert")
	var away: Transform3D = Transform3D(Basis.IDENTITY, Vector3(5.0, 0.0, -0.5))
	assert_eq(
		HandGrip.fit_factor(away, Vector3.ZERO, rot, off, tips, view), 1.0, "Ruhe schon außerhalb"
	)
	assert_eq(HandGrip.fit_factor(rest, Vector3.ZERO, rot, off, [], view), 1.0, "ohne Klinge")


## Kopf bzw. Klinge: nur die Ecken nahe der größten Entfernung vom Griff; der kleinste
## Randabstand gilt für alle Ecken.
func test_head_points_and_min_margin() -> void:
	var corners: PackedVector3Array = [
		Vector3(0.0, 0.0, 0.02),
		Vector3(0.0, 0.0, -0.1),
		Vector3(0.05, 0.0, -0.6),
		Vector3(-0.08, 0.0, -0.58),
		Vector3(0.0, 0.03, -0.62),
	]
	var head: PackedVector3Array = HandGrip.head_points(corners, Vector3.ZERO, 0.85)
	assert_eq(head.size(), 3, "drei Ecken am Kopf")
	assert_false(head.has(Vector3(0.0, 0.0, -0.1)), "Stiel gehört nicht zur Klinge")
	var xf: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.2))
	var m: float = HandGrip.min_margin(xf, head, 70.0, 16.0 / 9.0)
	for p: Vector3 in head:
		assert_lte(m, HandGrip.view_margin(xf * p, 70.0, 16.0 / 9.0) + EPS)
	assert_eq(HandGrip.min_margin(xf, [], 70.0, 1.0), 1.0, "ohne Punkte")


## Unterarm beim Schwung: das Handgelenk bleibt an der Spitze des Unterarms, die Hand bleibt am
## Werkzeug, der Unterarm dreht sich nur zum Anteil mit.
func test_arm_follow_keeps_wrist_and_hand() -> void:
	var forearm: Transform3D = Transform3D(
		Basis.from_euler(Vector3(-1.1, 0.2, 0.2)), Vector3(0.15, -0.13, 0.33)
	)
	var hand: Transform3D = Transform3D(
		Basis.from_euler(Vector3(-0.4, 0.0, -0.3)), Vector3(0.0, 0.3, 0.0)
	)
	var skel_cam: Transform3D = Transform3D(
		Basis.from_euler(Vector3(0.0, -0.14, 0.0)), Vector3(0.2, -0.2, -0.5)
	)
	var pivot: Vector3 = skel_cam * (forearm * hand.origin) + Vector3(-0.05, 0.03, 0.0)
	var rot: Basis = Basis.from_euler(Vector3(-1.0, 0.2, 0.3))
	var swing: Transform3D = Transform3D(rot, pivot - rot * pivot + Vector3(0.0, -0.05, -0.1))
	for follow: float in [0.0, 0.35, 1.0]:
		var poses: Array[Transform3D] = HandGrip.arm_follow(forearm, hand, skel_cam, swing, follow)
		var skel_new: Transform3D = swing * skel_cam
		_close(poses[1].origin, hand.origin, "Handgelenk an der Unterarmspitze (%.2f)" % follow)
		var hand_cam: Transform3D = skel_new * poses[0] * poses[1]
		var want: Transform3D = swing * skel_cam * forearm * hand
		_close(hand_cam.origin, want.origin, "Hand am Werkzeug (%.2f)" % follow)
		_close(hand_cam.basis.y, want.basis.y, "Handrichtung (%.2f)" % follow)
		var arm_cam: Basis = (skel_new * poses[0]).basis
		var turned: float = (
			(arm_cam * (skel_cam * forearm).basis.inverse()).get_rotation_quaternion().get_angle()
		)
		var full: float = rot.get_rotation_quaternion().get_angle()
		assert_almost_eq(turned, full * follow, 1e-3, "Unterarm dreht %.2f mit" % follow)


## Drehung im Handgelenk: Punkte auf der Achse (Handgelenk, Ellbogen) bleiben stehen, andere
## drehen sich um die Achse; zu weites Drehen wird so begrenzt, dass die Klinge im Bild bleibt.
func test_twist_keeps_arm_and_fits_view() -> void:
	var rest: Transform3D = Transform3D(
		Basis.from_euler(Vector3(0.2, 0.3, 0.1)), Vector3(0.2, -0.2, -0.5)
	)
	var wrist: Vector3 = Vector3(0.22, -0.25, -0.45)
	var elbow: Vector3 = Vector3(0.45, -0.5, -0.1)
	var axis: Vector3 = wrist - elbow
	var t: Transform3D = HandGrip.twisted(rest, wrist, axis, 1.1, Vector3.ZERO)
	var swing: Transform3D = t * rest.affine_inverse()
	_close(swing * wrist, wrist, "Handgelenk fest")
	_close(swing * elbow, elbow, "Ellbogen fest")
	var p: Vector3 = Vector3(0.0, 0.3, -0.6)
	assert_gt((swing * p).distance_to(p), 0.05, "Klinge dreht sich")
	var moved: Transform3D = HandGrip.twisted(rest, wrist, axis, 0.0, Vector3(0.0, 0.1, 0.0))
	_close(moved.origin, rest.origin + Vector3(0.0, 0.1, 0.0), "nur verschoben")
	var tips: PackedVector3Array = [Vector3(0.0, 0.45, 0.0)]
	var view: Vector3 = Vector3(70.0, 16.0 / 9.0, 0.16)
	var cam_rest: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.2, -0.25, -0.55))
	var w: Vector3 = Vector3(0.2, -0.25, -0.55)
	var ax: Vector3 = Vector3(0.0, 0.0, 1.0)
	assert_gt(HandGrip.min_margin(cam_rest, tips, view.x, view.y), view.z, "in Ruhe im Bild")
	var k: float = HandGrip.fit_twist(cam_rest, w, ax, 2.5, Vector3.ZERO, tips, view)
	assert_between(k, 0.01, 0.99, "weite Drehung begrenzt")
	var lim: Transform3D = HandGrip.twisted(cam_rest, w, ax, 2.5 * k, Vector3.ZERO)
	assert_gte(HandGrip.min_margin(lim, tips, view.x, view.y), view.z - 1e-3, "Klinge im Bild")
	assert_eq(
		HandGrip.fit_twist(cam_rest, w, ax, 0.05, Vector3.ZERO, tips, view),
		1.0,
		"kleine Drehung frei"
	)

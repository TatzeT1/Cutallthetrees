extends GutTest
## Werkzeug-Schwung, Wippen und Kamera-Wackler (M3 Schritt 4).


func test_rest_outside_duration() -> void:
	for style: ToolSwing.Style in [ToolSwing.Style.AXE, ToolSwing.Style.SAW]:
		assert_eq(ToolSwing.pose(style, -0.1).rotation, Vector3.ZERO)
		assert_eq(ToolSwing.pose(style, ToolSwing.duration(style) + 0.01).offset, Vector3.ZERO)
	assert_eq(ToolSwing.duration(ToolSwing.Style.AXE), ToolSwing.AXE_DURATION)
	assert_eq(ToolSwing.duration(ToolSwing.Style.SAW), ToolSwing.SAW_DURATION)


func test_axe_winds_up_then_strikes_forward() -> void:
	var up: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.AXE, ToolSwing.AXE_WINDUP * 0.9)
	assert_gt(up.rotation.x, 0.2, "ausholen: nach hinten")
	assert_gt(up.offset.y, 0.0, "und hoch")
	var hit: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.AXE, ToolSwing.AXE_HIT - 1e-4)
	assert_lt(hit.rotation.x, -0.9, "Schlag nach vorn unten")
	assert_lt(hit.offset.z, -0.1, "zum Baum hin")
	var back: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.AXE, ToolSwing.AXE_DURATION - 0.01)
	assert_lt(absf(back.rotation.x), 0.1, "fast wieder in Ruhe")


func test_saw_pushes_forward_and_rattles() -> void:
	var p: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.SAW, ToolSwing.SAW_DURATION * 0.5)
	assert_lt(p.offset.z, -0.05, "nach vorn drücken")
	var q: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.SAW, ToolSwing.SAW_DURATION * 0.52)
	assert_ne(p.offset.x, q.offset.x, "rüttelt")


func test_bob_walk_and_breathe() -> void:
	var still: Vector3 = ToolSwing.bob(0.0, 0.0, 1.0)
	assert_lt(still.length(), 0.01, "im Stand nur Atmen")
	var maxw: float = 0.0
	for i: int in 20:
		maxw = maxf(maxw, ToolSwing.bob(float(i) * 0.3, 1.0, 0.0).length())
	assert_between(maxw, 0.01, 0.05, "Wippen im Schritt, dezent")


func test_camera_shake_decays_and_is_bounded() -> void:
	var s: CameraShake = CameraShake.new()
	assert_false(s.is_active())
	assert_eq(s.angles(), Vector3.ZERO)
	s.add(0.7)
	s.add(0.7)
	assert_eq(s.trauma, 1.0, "begrenzt auf 1")
	s.add(-1.0)
	assert_eq(s.trauma, 1.0, "negatives Trauma zählt nicht")
	for i: int in 30:
		s.advance(0.011)
		var a: Vector3 = s.angles()
		assert_lte(absf(a.x), CameraShake.MAX_ANGLES.x + 1e-9)
		assert_lte(absf(a.z), CameraShake.MAX_ANGLES.z + 1e-9)
	assert_true(s.is_active())
	s.advance(1.0)
	assert_false(s.is_active(), "klingt in unter einer Sekunde ab")
	assert_eq(s.angles(), Vector3.ZERO)


func test_tool_kind_per_stage() -> void:
	assert_eq(ToolSwing.kind_for(0, 0), ToolSwing.Kind.AXE, "zu Fuß: stumpfe Axt")
	assert_eq(ToolSwing.kind_for(0, 2), ToolSwing.Kind.AXE)
	assert_eq(ToolSwing.kind_for(0, ToolSwing.SAW_LEVEL), ToolSwing.Kind.SAW, "Motorsäge")
	assert_eq(ToolSwing.kind_for(1, 0), ToolSwing.Kind.HARVESTER, "Kabine: Fällkopf")
	assert_eq(ToolSwing.kind_for(1, 3), ToolSwing.Kind.HARVESTER)
	for s: int in range(2, 9):
		assert_eq(ToolSwing.kind_for(s, 3), ToolSwing.Kind.TABLET, "ab Hubsteiger: Tablet")
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.AXE), ToolSwing.Style.AXE)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.SAW), ToolSwing.Style.SAW)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.HARVESTER), ToolSwing.Style.GRAPPLE)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.TABLET), ToolSwing.Style.TABLET)


func test_grapple_reaches_cuts_and_returns() -> void:
	var d: float = ToolSwing.duration(ToolSwing.Style.GRAPPLE)
	assert_eq(d, ToolSwing.GRAPPLE_DURATION)
	assert_eq(ToolSwing.pose(ToolSwing.Style.GRAPPLE, d + 0.01).offset, Vector3.ZERO)
	var reach: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.GRAPPLE, d * 0.5)
	assert_lt(reach.offset.z, -0.25, "zum Stamm hin")
	assert_lt(reach.offset.y, -0.15, "nach unten")
	var a: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.GRAPPLE, d * 0.4)
	var b: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.GRAPPLE, d * 0.41)
	assert_ne(a.offset.x, b.offset.x, "rüttelt beim Sägen")
	var end: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.GRAPPLE, d * 0.99)
	assert_lt(end.offset.length(), 0.03, "fast zurück")


func test_tablet_tap_is_short() -> void:
	var d: float = ToolSwing.duration(ToolSwing.Style.TABLET)
	assert_eq(d, ToolSwing.TABLET_DURATION)
	assert_lt(d, ToolSwing.AXE_DURATION)
	var mid: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.TABLET, d * 0.5)
	assert_gt(mid.rotation.x, 0.1, "Gerät wippt beim Tippen")
	assert_eq(ToolSwing.pose(ToolSwing.Style.TABLET, -1.0).rotation, Vector3.ZERO)

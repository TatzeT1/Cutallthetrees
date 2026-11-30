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
	assert_eq(ToolSwing.kind_for(0, ToolSwing.Style.POKE), ToolSwing.Kind.AXE, "Zahnstocher")
	assert_eq(ToolSwing.kind_for(0, ToolSwing.Style.AXE), ToolSwing.Kind.AXE)
	assert_eq(ToolSwing.kind_for(0, ToolSwing.Style.SAW), ToolSwing.Kind.SAW, "Kettensäge")
	assert_eq(ToolSwing.kind_for(1, ToolSwing.Style.POKE), ToolSwing.Kind.HARVESTER, "Kabine")
	assert_eq(ToolSwing.kind_for(1, ToolSwing.Style.SAW), ToolSwing.Kind.HARVESTER)
	for s: int in range(2, 9):
		assert_eq(
			ToolSwing.kind_for(s, ToolSwing.Style.SAW), ToolSwing.Kind.TABLET, "ab Hubsteiger"
		)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.AXE), ToolSwing.Style.AXE)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.SAW), ToolSwing.Style.SAW)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.HARVESTER), ToolSwing.Style.GRAPPLE)
	assert_eq(ToolSwing.style_for(ToolSwing.Kind.TABLET), ToolSwing.Style.TABLET)


## M5.6b: Jede Leiter-Bewegung hat einen Namen, eine eigene Dauer, verlässt die Ruhe und kehrt
## zurück; die Bewegungen unterscheiden sich voneinander.
func test_ladder_motions_distinct_and_return_to_rest() -> void:
	var seen: Dictionary[String, String] = {}
	for motion: String in ToolSwing.STYLE_NAMES:
		var st: ToolSwing.Style = ToolSwing.style_named(motion)
		assert_true(ToolSwing.is_motion(motion))
		var d: float = ToolSwing.duration(st)
		assert_between(d, 0.15, 0.7, motion)
		var mid: ToolSwing.Pose = ToolSwing.pose(st, d * 0.45)
		assert_gt(mid.rotation.length() + mid.offset.length(), 0.02, "%s bewegt sich" % motion)
		assert_eq(ToolSwing.pose(st, d + 0.01).offset, Vector3.ZERO)
		var sig: String = "%.3f|%.3v|%.3v" % [d, mid.rotation, mid.offset]
		assert_false(seen.has(sig), "%s gleicht %s" % [motion, seen.get(sig, "")])
		seen[sig] = motion
	assert_false(ToolSwing.is_motion("tanz"))
	assert_eq(ToolSwing.style_named("tanz"), ToolSwing.Style.AXE, "unbekannt: Axt")
	var poke: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.POKE, 0.07)
	assert_lt(poke.offset.z, -0.05, "Zahnstocher stochert nach vorn")
	var heavy: ToolSwing.Pose = ToolSwing.pose(ToolSwing.Style.HEAVY, 0.15)
	assert_gt(heavy.rotation.x, 0.5, "Spaltaxt holt weit aus")


func test_jaw_opens_snaps_and_rests() -> void:
	var d: float = ToolSwing.duration(ToolSwing.Style.SNIP)
	var rest: float = ToolSwing.jaw(ToolSwing.Style.SNIP, -1.0)
	assert_between(rest, 0.1, 0.6, "in Ruhe leicht offen")
	assert_almost_eq(ToolSwing.jaw(ToolSwing.Style.SNIP, d * 0.4), 1.0, 0.01, "ganz auf")
	assert_almost_eq(ToolSwing.jaw(ToolSwing.Style.SNIP, d * 0.55), 0.0, 0.01, "zu")
	assert_almost_eq(ToolSwing.jaw(ToolSwing.Style.CLIP, d * 99.0), rest, 1e-6)
	assert_eq(ToolSwing.jaw(ToolSwing.Style.POKE, d * 0.4), 0.0, "keine Schere")


func test_inspect_lifts_turns_and_returns() -> void:
	assert_eq(ToolSwing.inspect(-1.0).offset, Vector3.ZERO)
	var mid: ToolSwing.Pose = ToolSwing.inspect(ToolSwing.INSPECT_DURATION * 0.3)
	assert_gt(mid.offset.y, 0.05, "angehoben")
	assert_lt(mid.offset.x, -0.05, "zur Bildmitte")
	assert_ne(mid.rotation.y, 0.0, "gedreht")
	assert_eq(ToolSwing.inspect(ToolSwing.INSPECT_DURATION + 0.01).rotation, Vector3.ZERO)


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


## Dauerklick (Halten, [constant GameWorld.HOLD_RATE] Schläge/s): jede Leiter-Bewegung muss
## sichtbar treffen, mindestens bei jedem zweiten Schlag (Spaltaxt holt weit aus).
func test_hold_rate_strikes_reach_the_hit_point() -> void:
	var period: float = 1.0 / GameWorld.HOLD_RATE
	var dt: float = 1.0 / 120.0
	for style: ToolSwing.Style in ToolSwing.DURATIONS:
		var hit: float = ToolSwing.hit_time(style)
		assert_gt(hit, 0.0)
		assert_lt(hit, ToolSwing.duration(style), "Treffer innerhalb der Bewegung")
		assert_lte(hit, 2.0 * period, "Treffer spätestens nach zwei Halte-Schlägen")
		var t: float = INF
		var acc: float = period
		var hits: int = 0
		var time: float = 0.0
		while time < 3.0:
			if acc >= period:
				acc -= period
				if ToolSwing.may_restart(style, t):
					t = 0.0
			var before: float = t
			t += dt
			if t >= ToolSwing.duration(style):
				t = INF
			if before < hit and t >= hit:
				hits += 1
			acc += dt
			time += dt
		assert_gte(hits, 6, "%s trifft im Dauerklick sichtbar" % ToolSwing.Style.keys()[style])
	assert_true(ToolSwing.may_restart(ToolSwing.Style.HEAVY, INF), "ruhend: sofort")
	assert_false(ToolSwing.may_restart(ToolSwing.Style.HEAVY, 0.25), "Spaltaxt holt noch aus")
	assert_true(ToolSwing.may_restart(ToolSwing.Style.AXE, 0.05), "Axt wie bisher")

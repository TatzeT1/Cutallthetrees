extends GutTest
## Fall-Animation eines Baums (M3 Schritt 4): Squash & Stretch, Kippen mit Hüpfer.


func test_standing_before_and_gone_after() -> void:
	var p0: FallMotion.Pose = FallMotion.pose(0.0)
	assert_eq(p0.tilt, 0.0)
	assert_eq(p0.along, 1.0)
	assert_eq(p0.size, 1.0)
	assert_eq(FallMotion.pose(-1.0).tilt, 0.0)
	var end: FallMotion.Pose = FallMotion.pose(FallMotion.DURATION)
	assert_eq(end.size, 0.0, "am Ende verschwunden")
	assert_true(FallMotion.is_done(FallMotion.DURATION))
	assert_false(FallMotion.is_done(FallMotion.DURATION - 0.01))


func test_wobble_warns_before_the_fall() -> void:
	var max_tilt: float = 0.0
	var min_tilt: float = 0.0
	for i: int in 60:
		var p: FallMotion.Pose = FallMotion.pose(FallMotion.WOBBLE * float(i) / 60.0)
		max_tilt = maxf(max_tilt, p.tilt)
		min_tilt = minf(min_tilt, p.tilt)
	assert_gt(max_tilt, 0.02, "wackelt nach vorn")
	assert_lt(min_tilt, -0.02, "und zurück")
	assert_lt(max_tilt, 0.1, "nur leicht, kein Fall")
	assert_almost_eq(FallMotion.pose(FallMotion.WOBBLE - 1e-4).tilt, 0.0, 0.01, "endet in Ruhe")


func test_windup_squashes_and_leans_back() -> void:
	var p: FallMotion.Pose = FallMotion.pose((FallMotion.WOBBLE + FallMotion.WINDUP) * 0.5)
	assert_lt(p.tilt, 0.0, "lehnt kurz zurück")
	assert_lt(p.along, 1.0, "gestaucht")
	assert_gt(p.across, 1.0, "dafür breiter")


func test_fall_accelerates_to_lying() -> void:
	var prev: float = 0.0
	var prev_step: float = 0.0
	var n: int = 10
	for i: int in range(1, n + 1):
		var t: float = lerpf(FallMotion.WINDUP, FallMotion.IMPACT - 1e-4, float(i) / n)
		var tilt: float = FallMotion.pose(t).tilt
		assert_gt(tilt, prev, "kippt weiter")
		assert_gte(tilt - prev, prev_step - 1e-6, "beschleunigt")
		prev_step = tilt - prev
		prev = tilt
	assert_almost_eq(prev, FallMotion.LYING, 0.01, "beim Aufprall liegt er")
	var mid: FallMotion.Pose = FallMotion.pose((FallMotion.WINDUP + FallMotion.IMPACT) * 0.5)
	assert_gt(mid.along, 1.0, "im Fall gestreckt")


func test_impact_squashes_and_bounces() -> void:
	var at: FallMotion.Pose = FallMotion.pose(FallMotion.IMPACT + 0.001)
	assert_lt(at.along, 0.9, "Aufprall staucht")
	var max_lift: float = 0.0
	var min_tilt: float = FallMotion.LYING
	for i: int in 40:
		var t: float = lerpf(FallMotion.IMPACT, FallMotion.SETTLE, float(i) / 40.0)
		var p: FallMotion.Pose = FallMotion.pose(t)
		max_lift = maxf(max_lift, p.lift)
		min_tilt = minf(min_tilt, p.tilt)
	assert_gt(max_lift, 0.15, "Fuß hüpft hoch")
	assert_lt(min_tilt, FallMotion.LYING - 0.1, "Stamm federt zurück")
	var rest: FallMotion.Pose = FallMotion.pose((FallMotion.SETTLE + FallMotion.VANISH_START) * 0.5)
	assert_eq(rest.tilt, FallMotion.LYING)
	assert_eq(rest.lift, 0.0)
	assert_eq(rest.size, 1.0)


func test_vanish_shrinks() -> void:
	var a: float = FallMotion.pose(FallMotion.VANISH_START + 0.1).size
	var b: float = FallMotion.pose(FallMotion.DURATION - 0.05).size
	assert_gt(a, b)
	assert_lt(b, 0.5)


func test_crosses_impact_once() -> void:
	var i: float = FallMotion.IMPACT
	assert_true(FallMotion.crosses_impact(i - 0.1, i + 0.05))
	assert_false(FallMotion.crosses_impact(i, i + 0.1), "schon vorbei")
	assert_false(FallMotion.crosses_impact(0.2, 0.3))


## Paket Q (N2): Das Zerlegen beginnt genau einmal, wenn der Baum zu schrumpfen beginnt.
func test_crosses_vanish_once() -> void:
	var t: float = FallMotion.VANISH_START
	assert_true(FallMotion.crosses_vanish(t - 0.05, t + 0.01))
	assert_false(FallMotion.crosses_vanish(t, t + 0.1), "schon vorbei")
	assert_false(FallMotion.crosses_vanish(0.0, t - 0.01), "noch nicht")
	assert_eq(FallMotion.pose(t).size, 1.0, "beim Zerlegen liegt der Baum noch in voller Größe")
	for k: float in FallMotion.CUT_POINTS:
		assert_true(k > 0.0 and k < 1.0, "Staub auf dem Stamm")

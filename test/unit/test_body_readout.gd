extends GutTest
## BodyReadout (M5.10 B3): Anteil, Verbrauch, Warnschwelle und Rand-Effekt aus reinen Werten.

var defs: Defs = Defs.load_file()


func test_fraction_and_drain() -> void:
	var r: BodyReadout = BodyReadout.new()
	r.sp = 25.0
	r.sp_max = 100.0
	r.sprint_cost = 3.0
	r.carry_cost = 1.5
	assert_almost_eq(r.fraction(), 0.25, 0.0001)
	assert_almost_eq(r.drain(), 4.5, 0.0001)
	r.sp = 500.0
	assert_almost_eq(r.fraction(), 1.0, 0.0001, "auf 1 begrenzt")


func test_low_and_vignette() -> void:
	var r: BodyReadout = BodyReadout.new()
	r.sp_max = 100.0
	r.sp = 100.0
	assert_false(r.is_low(defs))
	assert_almost_eq(r.vignette(), 0.0, 0.0001)
	r.sp = 0.0
	assert_true(r.is_low(defs))
	assert_gt(r.vignette(), 0.0)
	r.exhausted = true
	assert_almost_eq(r.vignette(), 1.0, 0.0001, "voll bei Erschöpfung")

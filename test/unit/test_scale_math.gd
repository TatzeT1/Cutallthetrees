extends GutTest
## ScaleMath (src/core): Maßstabsangabe ab Stufe 3 (M3 Teil B).


func test_meters_per_pixel() -> void:
	var mpp: float = ScaleMath.meters_per_pixel(1000.0, 60.0, 720.0)
	assert_almost_eq(mpp, 1000.0 * 2.0 * tan(deg_to_rad(30.0)) / 720.0, 1e-9)
	assert_eq(ScaleMath.meters_per_pixel(0.0, 60.0, 720.0), 0.0)
	assert_eq(ScaleMath.meters_per_pixel(10.0, 60.0, 0.0), 0.0)


func test_nice_length_is_round_and_fits() -> void:
	assert_eq(ScaleMath.nice_length(1.0, 150.0), 100.0)
	assert_eq(ScaleMath.nice_length(2.0, 150.0), 200.0)
	assert_eq(ScaleMath.nice_length(4.0, 150.0), 500.0)
	assert_eq(ScaleMath.nice_length(0.01, 150.0), 1.0)
	assert_eq(ScaleMath.nice_length(1000.0, 150.0), 100000.0)
	assert_eq(ScaleMath.nice_length(0.0, 150.0), 0.0)
	assert_eq(ScaleMath.nice_length(10.0, 100.0), 1000.0, "exakte Zehnerpotenz")
	assert_eq(ScaleMath.nice_length(1.0, 1e6), 1e6, "exakte Zehnerpotenz")
	assert_eq(ScaleMath.nice_length(1.0, 1000.0), 1000.0, "exakte Zehnerpotenz")
	for mpp: float in [0.3, 7.0, 55.0, 913.0, 12345.0, 0.1, 1.0 / 1.5, 20.0 / 3.0]:
		var len_m: float = ScaleMath.nice_length(mpp, 150.0)
		var px: float = ScaleMath.bar_pixels(len_m, mpp)
		assert_true(px <= 150.0 + 1e-6 and px >= 150.0 / 2.5 - 1e-6, "%s m/px -> %s px" % [mpp, px])
	assert_eq(ScaleMath.bar_pixels(100.0, 0.0), 0.0)


func test_trees_on_area() -> void:
	assert_almost_eq(ScaleMath.trees_on(1e6), 70000.0, 1e-6, "1 km² = 70.000 Bäume")
	assert_eq(ScaleMath.trees_on(-5.0), 0.0)

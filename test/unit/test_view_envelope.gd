extends GutTest
## ViewEnvelope (src/core, M5.5 Teil 1): Sicht-Parameter stetig nach Höhe, an den
## Stützstellen identisch zu den früheren Standorten.


func test_knots_reproduce_old_vantage_values() -> void:
	# Werte der früheren Standorte (zu Fuß, Kabine, …, Station; Änderungslog M3).
	var expected: Array[PackedFloat64Array] = [
		PackedFloat64Array([1.7, 0.08, 900.0, 0.0104, 0.0]),
		PackedFloat64Array([60.0, 0.3, 6000.0, 2.9e-4, 0.0]),
		PackedFloat64Array([400000.0, 1500.0, 3.5e6, 1.7e-7, 1.0]),
	]
	for e: PackedFloat64Array in expected:
		var v: ViewEnvelope.View = ViewEnvelope.at(e[0])
		assert_almost_eq(v.near, e[1], e[1] * 1e-9)
		assert_almost_eq(v.far, e[2], e[2] * 1e-9)
		assert_almost_eq(v.fog_density, e[3], e[3] * 1e-9)
		assert_almost_eq(v.space, e[4], 1e-9)
	for i: int in ViewEnvelope.knot_count():
		var h: float = ViewEnvelope.knot(i, 0)
		assert_almost_eq(ViewEnvelope.at(h).far, ViewEnvelope.knot(i, 2), 1e-6 * h + 1e-6)
		assert_almost_eq(ViewEnvelope.stage_of(h), float(i), 1e-9)


func test_monotonic_and_depth_ratio_bounded() -> void:
	var prev: ViewEnvelope.View = ViewEnvelope.at(1.7)
	var h: float = 1.7
	while h < 400000.0:
		h *= 1.07
		var v: ViewEnvelope.View = ViewEnvelope.at(h)
		assert_gte(v.near, prev.near - 1e-12, "Nahebene wächst bei %.0f m" % h)
		assert_gte(v.far, prev.far - 1e-9, "Fernebene wächst bei %.0f m" % h)
		assert_lte(v.fog_density, prev.fog_density + 1e-12, "Nebel nimmt ab")
		assert_gte(v.space, prev.space - 1e-12)
		assert_lte(v.far / v.near, 2.0e4 * 1.0001, "Tiefenpuffer bei %.0f m" % h)
		prev = v
		if is_failing():
			return


func test_shadows_and_tree_radius_by_height() -> void:
	assert_true(ViewEnvelope.at(1.7).shadows)
	assert_true(ViewEnvelope.at(12.0).shadows)
	assert_false(ViewEnvelope.at(12.5).shadows)
	assert_eq(ViewEnvelope.trees_radius(1.7), 360.0)
	assert_eq(ViewEnvelope.trees_radius(60.0), 360.0)
	assert_almost_eq(ViewEnvelope.trees_radius(155.0), 180.0, 1e-9)
	assert_eq(ViewEnvelope.trees_radius(250.0), 0.0)
	assert_eq(ViewEnvelope.trees_radius(5000.0), 0.0)
	assert_eq(ViewEnvelope.at(0.5).near, ViewEnvelope.at(1.7).near, "unterhalb geklemmt")


## Paket W3: Kimmtiefe und Horizontabstand der Erdkugel; Dunst vor der Fernebene.
func test_horizon_dip_and_haze() -> void:
	assert_almost_eq(ViewEnvelope.horizon_dip(0.0), 0.0, 1e-9)
	assert_almost_eq(rad_to_deg(ViewEnvelope.horizon_dip(400000.0)), 19.8, 0.2, "Orbit ~20°")
	assert_almost_eq(ViewEnvelope.horizon_distance(5000.0), 252000.0, 1000.0, "5 km: 252 km")
	assert_almost_eq(ViewEnvelope.horizon_distance(1.7), 4650.0, 10.0, "zu Fuß 4,6 km")
	var prev: float = -1.0
	for h: float in [1.7, 60.0, 856.0, 5000.0, 120000.0]:
		var d: float = ViewEnvelope.horizon_dip(h)
		assert_gt(d, prev, "steigt mit der Höhe")
		prev = d
	var hz: Vector2 = ViewEnvelope.far_haze(1000.0)
	assert_lt(hz.x, hz.y)
	assert_lt(hz.y, 1000.0, "voll vor der Fernebene")

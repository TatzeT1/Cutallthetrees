extends GutTest
## SkyPalette und SkyLook (src/core): Farben und Faktoren für Nacht, Dämmerung, Regen, Gewitter
## und Morgennebel (M5.13 Punkt 4). Bei klarem Mittag ändert sich nichts gegenüber dem Stand
## vor M5.13; nachts bleibt die Szene blau und lesbar.

const DAY_TOP: Color = Color(0.29, 0.64, 0.95)
const DAY_HORIZON: Color = Color(0.78, 0.95, 0.93)


func _look(day: float, cloud: float = 0.0, mist: float = 0.0, tw: float = 0.0) -> SkyLook:
	var l: SkyLook = SkyLook.new()
	l.day = day
	l.cloud = cloud
	l.rain = cloud
	l.storm = cloud
	l.mist = mist
	l.twilight = tw
	l.sun_elev = deg_to_rad(45.0) if day > 0.5 else deg_to_rad(-30.0)
	return l


func test_noon_clear_changes_nothing() -> void:
	var l: SkyLook = SkyLook.new()
	assert_eq(SkyPalette.sky_top(DAY_TOP, l), DAY_TOP)
	assert_eq(SkyPalette.sky_horizon(DAY_HORIZON, l), DAY_HORIZON)
	assert_eq(SkyPalette.fog_color(DAY_HORIZON, l), DAY_HORIZON)
	assert_eq(SkyPalette.ambient_color(DAY_TOP, l), DAY_TOP)
	assert_almost_eq(SkyPalette.fog_scale(l, 2.0), 1.0, 1e-6)
	assert_almost_eq(SkyPalette.sun_energy(l), 1.0, 1e-3)
	assert_almost_eq(SkyPalette.ambient_energy(0.3, l), 0.3, 1e-6)
	assert_eq(SkyPalette.sun_color(Color.WHITE, l), Color.WHITE)
	assert_eq(SkyPalette.star_amount(l), 0.0)
	assert_eq(SkyPalette.moon_energy(l), 0.0)


func test_night_is_dark_blue_but_never_black() -> void:
	var l: SkyLook = _look(0.0)
	var top: Color = SkyPalette.sky_top(DAY_TOP, l)
	assert_lt(Palette.luma(top), Palette.luma(DAY_TOP) * 0.3, "Himmel nachts dunkel")
	assert_gt(top.b, top.r, "blau")
	var amb: Color = SkyPalette.ambient_color(DAY_TOP, l)
	assert_gt(amb.b, amb.r * 1.5, "Umgebungslicht blau")
	assert_gt(SkyPalette.ambient_energy(0.3, l), 0.5, "nicht pechschwarz")
	assert_gt(SkyPalette.moon_energy(l), 0.4, "Mondlicht")
	assert_eq(SkyPalette.sun_energy(l), 0.0, "keine Sonne unter dem Horizont")
	assert_gt(SkyPalette.star_amount(l), 0.99)


func test_twilight_warms_the_horizon() -> void:
	var l: SkyLook = _look(0.4, 0.0, 0.0, 1.0)
	var h: Color = SkyPalette.sky_horizon(DAY_HORIZON, l)
	var plain: Color = SkyPalette.sky_horizon(DAY_HORIZON, _look(0.4))
	assert_gt(h.r - h.b, plain.r - plain.b, "wärmer als ohne Dämmerung")


func test_storm_dims_sun_and_greys_the_sky() -> void:
	var l: SkyLook = _look(1.0, 1.0)
	assert_lt(SkyPalette.sun_energy(l), 0.35)
	assert_lt(Palette.luma(SkyPalette.sky_top(DAY_TOP, l)), Palette.luma(DAY_TOP))
	assert_gt(SkyPalette.fog_scale(l, 2.0), 1.5, "dichterer Nebel im Gewitter")
	assert_eq(SkyPalette.star_amount(_look(0.0, 1.0)), 0.0, "Wolken löschen die Sterne")
	assert_almost_eq(SkyPalette.cloud_cover(l), 1.0, 1e-6)


func test_mist_is_dense_near_ground_and_gone_high_up() -> void:
	var l: SkyLook = _look(1.0, 0.0, 1.0)
	assert_gt(SkyPalette.fog_scale(l, 2.0), 6.0)
	assert_almost_eq(SkyPalette.fog_scale(l, 400.0), 1.0, 1e-6, "über den Kronen kein Nebel")


func test_sun_goes_orange_when_low() -> void:
	var l: SkyLook = SkyLook.new()
	l.sun_elev = deg_to_rad(4.0)
	var c: Color = SkyPalette.sun_color(Color.WHITE, l)
	assert_gt(c.r, c.b + 0.2)


func test_flash_has_two_pulses_and_dies_out() -> void:
	assert_eq(SkyPalette.flash(-0.1), 0.0)
	assert_gt(SkyPalette.flash(0.0), 0.95)
	assert_gt(SkyPalette.flash(0.2), SkyPalette.flash(0.13), "zweiter Puls")
	assert_eq(SkyPalette.flash(1.0), 0.0)
	assert_lt(SkyPalette.flash(0.5), 0.2)


func test_moon_light_grows_towards_night() -> void:
	var prev: float = -1.0
	for i: int in 11:
		var e: float = SkyPalette.moon_energy(_look(1.0 - float(i) / 10.0))
		assert_true(e >= prev - 1e-6)
		prev = e

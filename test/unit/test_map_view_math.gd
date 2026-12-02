extends GutTest
## Karten-Rechnung (M6 Teil 4): Welt ↔ Bildschirm, Zoom um den Zeiger, Grenzen, Maßstabsbalken.

const SIZE: Vector2 = Vector2(1280.0, 720.0)


func test_world_screen_roundtrip_and_north_up() -> void:
	var c: Vector2 = Vector2(100.0, -50.0)
	for w: Vector2 in [Vector2.ZERO, Vector2(-300.0, 200.0), Vector2(1234.5, -987.6)]:
		var s: Vector2 = MapViewMath.to_screen(w, c, 2.5, SIZE)
		var back: Vector2 = MapViewMath.to_world(s, c, 2.5, SIZE)
		assert_almost_eq(back.x, w.x, 1e-3)
		assert_almost_eq(back.y, w.y, 1e-3)
	assert_eq(MapViewMath.to_screen(c, c, 2.0, SIZE), SIZE * 0.5, "Mittelpunkt in der Mitte")
	var north: Vector2 = MapViewMath.to_screen(c + Vector2(0.0, -10.0), c, 1.0, SIZE)
	assert_lt(north.y, SIZE.y * 0.5, "kleineres z liegt oben (Norden)")
	var east: Vector2 = MapViewMath.to_screen(c + Vector2(10.0, 0.0), c, 1.0, SIZE)
	assert_gt(east.x, SIZE.x * 0.5, "größeres x liegt rechts (Osten)")


func test_zoom_keeps_the_point_under_the_pointer() -> void:
	var anchor: Vector2 = Vector2(900.0, 200.0)
	var center: Vector2 = Vector2(50.0, 80.0)
	var before: Vector2 = MapViewMath.to_world(anchor, center, 4.0, SIZE)
	var r: Array = MapViewMath.zoom_at(center, 4.0, SIZE, anchor, 2.0, 4096.0)
	assert_almost_eq(r[1] as float, 2.0, 1e-6, "näher heran = kleinerer Maßstab")
	var after: Vector2 = MapViewMath.to_world(anchor, r[0] as Vector2, r[1] as float, SIZE)
	assert_almost_eq(after.x, before.x, 1e-3)
	assert_almost_eq(after.y, before.y, 1e-3)


func test_zoom_and_pan_are_limited() -> void:
	var tight: Array = MapViewMath.zoom_at(Vector2.ZERO, 0.3, SIZE, SIZE * 0.5, 100.0, 4096.0)
	assert_almost_eq(tight[1] as float, MapViewMath.MPP_MIN, 1e-6)
	var wide: Array = MapViewMath.zoom_at(Vector2.ZERO, 5.0, SIZE, SIZE * 0.5, 0.001, 4096.0)
	assert_almost_eq(wide[1] as float, MapViewMath.max_mpp(8192.0, SIZE), 1e-6, "ganze Karte")
	var far: Vector2 = MapViewMath.pan(Vector2(4000.0, 0.0), 10.0, Vector2(-5000.0, 0.0), 4096.0)
	assert_eq(far.x, 4096.0, "Ausschnitt bleibt auf der Karte")
	assert_eq(MapViewMath.pan(Vector2.ZERO, 2.0, Vector2(10.0, -4.0), 4096.0), Vector2(-20.0, 8.0))


func test_fit_and_scale_bar() -> void:
	var mpp: float = MapViewMath.fit_mpp(1000.0, SIZE, 0.0)
	assert_almost_eq(mpp * SIZE.y, 2000.0, 1e-3, "Radius füllt die kleinere Fensterkante")
	for m: float in [0.3, 1.0, 4.0, 33.0]:
		var bar: Array = MapViewMath.scale_bar(m, 180.0)
		var meters: float = bar[0]
		assert_lte(bar[1] as float, 180.0 + 1e-3, "Balken passt")
		var mag: float = pow(10.0, floorf(log(meters) / log(10.0)))
		var lead: float = meters / mag
		var round_lead: bool = (
			is_equal_approx(lead, 1.0) or is_equal_approx(lead, 2.0) or is_equal_approx(lead, 5.0)
		)
		assert_true(round_lead, "rund: %s" % meters)
	assert_eq(MapViewMath.scale_parts(500.0), [500.0, "m"])
	assert_eq(MapViewMath.scale_parts(2000.0), [2.0, "km"])


func test_facing_and_pin_to_circle() -> void:
	var n: Vector2 = MapViewMath.facing(0.0)
	assert_almost_eq(n.y, -1.0, 1e-6, "Kurs 0 = nach oben (Norden)")
	var west: Vector2 = MapViewMath.facing(PI * 0.5)
	assert_almost_eq(west.x, -1.0, 1e-6, "positiver Kurs dreht nach links (Westen)")
	var pinned: Vector2 = MapViewMath.pin_to_circle(Vector2(500.0, 0.0), Vector2.ZERO, 100.0)
	assert_almost_eq(pinned.length(), 100.0, 1e-4)
	assert_eq(MapViewMath.pin_to_circle(Vector2(5.0, 5.0), Vector2.ZERO, 100.0), Vector2(5.0, 5.0))
	assert_true(MapViewMath.in_circle(Vector2(3.0, 4.0), Vector2.ZERO, 5.0))

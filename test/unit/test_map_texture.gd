extends GutTest
## Kartenbilder des Geländes (M6 Teil 4): Berechnung auf mehreren Threads, Wahl von Detail- und
## Übersichtsbild, Bildausschnitt für die Minimap.


func after_all() -> void:
	MapTexture.reset()


func _tex(center: Vector2, half: float) -> Texture2D:
	var r: Array = MapTexture.pick(center, half)
	return r[0]


func _half(center: Vector2, half: float) -> float:
	var r: Array = MapTexture.pick(center, half)
	return r[1]


func test_pick_prefers_the_detail_image_near_the_camp() -> void:
	MapTexture.reset()
	assert_false(MapTexture.is_ready())
	assert_null(_tex(Vector2.ZERO, 100.0), "vor der Fertigstellung nichts")
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Geländekarte fehlt")
		return
	var t0: int = Time.get_ticks_msec()
	MapTexture.bake_now()
	var ms: int = Time.get_ticks_msec() - t0
	gut.p("Gelände-Kartenbilder in %d ms gerechnet" % ms)
	assert_true(MapTexture.is_ready())
	assert_eq(MapTexture.overview.get_width(), MapTexture.OVERVIEW_N)
	assert_eq(MapTexture.detail.get_width(), MapTexture.DETAIL_N)
	assert_eq(_tex(Vector2(100.0, -50.0), 240.0), MapTexture.detail)
	assert_eq(_tex(Vector2(2000.0, 0.0), 240.0), MapTexture.overview, "Rand: Übersicht")
	assert_eq(_half(Vector2.ZERO, 1000.0), MapTexture.DETAIL_HALF_M)
	assert_eq(_tex(Vector2.ZERO, 3000.0), MapTexture.overview, "zu groß fürs Detail")
	var uv: Rect2 = MapTexture.uv_rect(Vector2.ZERO, 120.0, MapTexture.DETAIL_HALF_M)
	assert_almost_eq(uv.get_center().x, 0.5, 1e-6, "Mitte des Bildes")
	assert_almost_eq(uv.size.x, 240.0 / 3072.0, 1e-6)
	var img: Image = MapTexture.detail.get_image()
	var px: Color = img.get_pixel(768, 768)
	assert_eq(px.a, 1.0)
	# Das Basislager liegt auf der ebenen Lichtung (kein Wasser): nicht bläulich.
	assert_false(px.b > px.g and px.b > px.r, "Lager ist kein Wasser")

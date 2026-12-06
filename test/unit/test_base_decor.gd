extends GutTest
## Deko der Basis-Räume (B13): deterministisch, hält Abstand zu Sperrflächen, je Stufe mit
## passenden Teilen; Flackern je Stufe; Tropfstellen nur in der Bruchbude, Lichtbahnen nur im Labor.

const RECT: Rect2 = Rect2(0.0, -32.0, 48.0, 32.0)


func _place(stage: int, avoid: Array[Rect2] = []) -> Dictionary:
	return BaseDecor.place("hall_a", RECT, 8.0, stage, avoid)


func test_deterministic() -> void:
	for stage: int in [1, 2, 3, 4]:
		var a: Dictionary = _place(stage)
		var b: Dictionary = _place(stage)
		assert_eq((a["items"] as Array).size(), (b["items"] as Array).size(), "Stufe %d" % stage)
		assert_gt((a["items"] as Array).size(), 10, "Stufe %d hat Deko" % stage)


func test_items_stay_inside_room() -> void:
	for stage: int in [1, 2, 3, 4]:
		for it: Dictionary in _place(stage)["items"]:
			var p: Vector3 = (it["xf"] as Transform3D).origin
			assert_true(RECT.grow(0.5).has_point(Vector2(p.x, p.z)), "Stufe %d im Raum" % stage)


func test_avoid_zone_stays_free() -> void:
	var zone: Rect2 = Rect2(10.0, -20.0, 12.0, 10.0)
	var avoid: Array[Rect2] = [zone]
	for stage: int in [1, 2, 3, 4]:
		for it: Dictionary in _place(stage, avoid)["items"]:
			var p: Vector3 = (it["xf"] as Transform3D).origin
			assert_false(zone.has_point(Vector2(p.x, p.z)), "Stufe %d meidet Sperrfläche" % stage)


func test_drips_and_lines_per_stage() -> void:
	assert_gt((_place(1)["drips"] as Array).size(), 0, "Bruchbude hat Tropfstellen")
	assert_eq((_place(2)["drips"] as Array).size(), 0)
	assert_eq((_place(4)["drips"] as Array).size(), 0)
	assert_gt((_place(4)["floor_lines"] as Array).size(), 0, "Labor hat Lichtbahnen")
	assert_eq((_place(1)["floor_lines"] as Array).size(), 0)


func test_flicker_ranges() -> void:
	var lo: float = 9.0
	for i: int in 2000:
		var f: float = BaseDecor.flicker(1, float(i) * 0.05, 3.0)
		lo = minf(lo, f)
		assert_between(f, 0.0, 1.1)
	assert_lt(lo, 0.7, "Licht sinkt zeitweise ab")
	assert_gt(lo, 0.5, "nie bis zum Aussetzen")
	for i: int in 200:
		assert_between(BaseDecor.flicker(3, float(i), 1.0), 0.99, 1.01)
		assert_between(BaseDecor.flicker(4, float(i), 1.0), 0.9, 1.01)


func test_look_tables_cover_stages() -> void:
	assert_eq(BaseLook.AMBIENT_COLOR.size(), 4)
	assert_eq(BaseLook.AMBIENT_ENERGY.size(), 4)
	assert_eq(BaseLook.FOG_COLOR.size(), 4)
	assert_eq(BaseLook.FOG_DENSITY.size(), 4)
	assert_eq(BaseLook.EXPOSURE.size(), 4)
	assert_eq(BaseLook.GLOW.size(), 4)

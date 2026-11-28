extends GutTest
## VantagePoint (src/world): Ego-Standorte je Zoomstufe (M2: zu Fuß, Harvester-Kabine).

const CSV_PATH: String = "res://data/i18n/strings.csv"


func test_two_vantage_points_in_m2() -> void:
	var all: Array[VantagePoint] = VantagePoint.all()
	assert_eq(all.size(), 2)
	assert_eq(all[0].id, "foot")
	assert_eq(all[1].id, "harvester_cabin")


func test_foot_walks_cabin_does_not() -> void:
	var foot: VantagePoint = VantagePoint.for_stage(0)
	assert_true(foot.can_walk())
	assert_almost_eq(foot.eye_height, 1.7, 1e-6, "Augenhöhe laut Plan 3.4")
	assert_eq(foot.frame, VantagePoint.Frame.TOOL)
	var cabin: VantagePoint = VantagePoint.for_stage(1)
	assert_false(cabin.can_walk())
	assert_gt(cabin.eye_height, foot.eye_height)
	assert_eq(cabin.frame, VantagePoint.Frame.CABIN)
	assert_gt(cabin.reach, foot.reach)
	assert_lt(cabin.fog_density, foot.fog_density, "höher = weitere Sicht")


func test_stage_clamping() -> void:
	assert_eq(VantagePoint.for_stage(-4).id, "foot")
	assert_eq(VantagePoint.for_stage(8).id, "harvester_cabin", "bis M3: letzter Standort")
	var custom: Array[VantagePoint] = [VantagePoint.new()]
	custom[0].id = "x"
	assert_eq(VantagePoint.for_stage(3, custom).id, "x")


func test_pitch_limits_are_sane() -> void:
	for vp: VantagePoint in VantagePoint.all():
		assert_lt(vp.pitch_min, 0.0)
		assert_gt(vp.pitch_max, 0.0)
		assert_lt(vp.pitch_max, 90.0, "nie senkrecht (Gimbal)")
		assert_gt(vp.pitch_min, -90.0)


func test_keys_exist_in_csv() -> void:
	var text: String = FileAccess.get_file_as_string(CSV_PATH)
	for vp: VantagePoint in VantagePoint.all():
		assert_true(text.contains("\n" + vp.name_key + ","), vp.name_key)
		assert_true(text.contains("\n" + vp.hint_key + ","), vp.hint_key)

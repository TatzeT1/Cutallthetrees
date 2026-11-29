extends GutTest
## VantagePoint (src/world): die neun Ego-Standorte der Aufstiegsstufen (Plan 3.4, M3 Teil A)
## und ihre Passung zur Stufengrenze C_s aus balance.json.

const CSV_PATH: String = "res://data/i18n/strings.csv"
const IDS: PackedStringArray = [
	"foot",
	"harvester_cabin",
	"lift",
	"helicopter",
	"light_aircraft",
	"cargo_plane",
	"balloon",
	"capsule",
	"orbital_station",
]


func _thresholds() -> PackedFloat64Array:
	return Defs.load_file().zoom_thresholds()


func test_nine_vantage_points_one_per_stage() -> void:
	var all: Array[VantagePoint] = VantagePoint.all()
	assert_eq(all.size(), 9)
	assert_eq(all.size(), _thresholds().size(), "ein Standort je Zoomstufe aus balance.json")
	for i: int in all.size():
		assert_eq(all[i].id, IDS[i])
		assert_eq(VantagePoint.index_of(IDS[i]), i)
		assert_eq(VantagePoint.for_stage(i).id, IDS[i])
	assert_eq(VantagePoint.index_of("gibt_es_nicht"), -1)


func test_heights_follow_plan() -> void:
	# Plan 3.4 (Entwurf): 1,7 m · ~4 m · ~30 m · ~300 m · ~1,5 km · ~5 km · ~20 km · ~100 km
	# · ~400 km. Der Hubsteiger liegt bei 60 m (siehe Änderungslog M3, Passung zu C_3).
	var expect: PackedFloat64Array = [1.7, 4.0, 60.0, 300.0, 1500.0, 5000.0, 2e4, 1e5, 4e5]
	var all: Array[VantagePoint] = VantagePoint.all()
	for i: int in all.size():
		assert_almost_eq(all[i].eye_height, expect[i], expect[i] * 1e-9, all[i].id)
		if i > 0:
			assert_gt(all[i].eye_height, all[i - 1].eye_height, "steigt mit jeder Stufe")
			assert_lte(all[i].fog_density, all[i - 1].fog_density, "höher = weitere Sicht")
			assert_gte(all[i].reach, all[i - 1].reach)


func test_visible_area_fits_stage_threshold() -> void:
	# Kernrechnung (Änderungslog M3): sichtbare Fläche / Fläche der Stufe im Band 0,5..2,
	# auf der Erdkugel und auf der Ebene (die Welt ist bis auf die Bodenkrümmung flach).
	var th: PackedFloat64Array = _thresholds()
	var all: Array[VantagePoint] = VantagePoint.all()
	for i: int in all.size():
		var vp: VantagePoint = all[i]
		for curved: bool in [true, false]:
			var ratio: float = VantageMath.fit_ratio(
				vp.eye_height, vp.default_pitch, vp.fov, vp.fog_density, th[i], curved
			)
			assert_true(
				VantageMath.fits(ratio), "%s curved=%s Verhältnis %.2f" % [vp.id, curved, ratio]
			)


func test_camera_planes_cover_view_and_keep_depth_precision() -> void:
	for vp: VantagePoint in VantagePoint.all():
		var d: float = VantageMath.view_distance(
			vp.eye_height, vp.default_pitch, vp.fov, vp.fog_density
		)
		assert_gt(vp.far, d, "%s: Fernebene hinter der Sichtweite" % vp.id)
		assert_gt(vp.far, VantageMath.ground_distance(vp.eye_height, 45.0), vp.id)
		assert_lte(vp.far / vp.near, 2.0e4, "%s: Tiefenpuffer" % vp.id)
		assert_lt(vp.near, vp.eye_height, "%s: Nahebene vor dem Boden" % vp.id)
		if vp.eye_height > 1000.0:
			assert_gt(
				vp.far, VantageMath.horizon_distance(vp.eye_height), "%s: bis zum Horizont" % vp.id
			)
		assert_almost_eq(vp.frame_scale(), maxf(vp.near / VantagePoint.FRAME_BASE_NEAR, 1.0), 1e-9)


func test_motion_kinds_per_stage() -> void:
	var m: Array[VantageMath.Motion] = []
	for vp: VantagePoint in VantagePoint.all():
		m.append(vp.motion)
	var w: VantageMath.Motion = VantageMath.Motion.WALK
	var d: VantageMath.Motion = VantageMath.Motion.DRIVE
	var c: VantageMath.Motion = VantageMath.Motion.CIRCLE
	assert_eq(m, [w, d, d, c, c, c, c, VantageMath.Motion.PAN, VantageMath.Motion.LOOK])
	var foot: VantagePoint = VantagePoint.for_stage(0)
	assert_true(foot.can_walk())
	assert_false(foot.can_drive())
	assert_true(foot.move_in_clearing)
	var cabin: VantagePoint = VantagePoint.for_stage(1)
	assert_false(cabin.can_walk())
	assert_true(cabin.can_drive(), "Kabine fährt in begrenztem Bereich")
	assert_true(cabin.move_in_clearing, "nur im gerodeten Bereich")
	var lift: VantagePoint = VantagePoint.for_stage(2)
	assert_true(lift.can_drive())
	assert_false(lift.move_in_clearing)
	for i: int in range(3, 7):
		var vp: VantagePoint = VantagePoint.for_stage(i)
		assert_gt(vp.orbit_radius, 0.0, vp.id)
		assert_gte(vp.orbit_period, 120.0, "%s: langsames Kreisen" % vp.id)
		# Die Kreisbahn bleibt klein gegen die sichtbare Fläche (das Ziel bleibt im Bild).
		assert_lt(vp.orbit_radius, 0.35 * VantageMath.stage_radius(_thresholds()[i]), vp.id)
		assert_false(vp.can_walk() or vp.can_drive())
	var capsule: VantagePoint = VantagePoint.for_stage(7)
	assert_gt(capsule.pan_amplitude, 0.0)
	assert_lte(capsule.pan_amplitude, 15.0, "dezent schwenken")
	assert_gt(capsule.pan_period, 20.0)


func test_frames_unique_and_tool_only_on_foot() -> void:
	var seen: Dictionary[VantagePoint.Frame, bool] = {}
	for vp: VantagePoint in VantagePoint.all():
		assert_false(seen.has(vp.frame), "%s: eigener Cockpitrahmen" % vp.id)
		seen[vp.frame] = true
	assert_eq(VantagePoint.for_stage(0).frame, VantagePoint.Frame.TOOL)
	assert_eq(VantagePoint.for_stage(8).frame, VantagePoint.Frame.STATION)


func test_sky_turns_to_space_only_at_the_top() -> void:
	var all: Array[VantagePoint] = VantagePoint.all()
	for i: int in all.size():
		assert_between(all[i].space, 0.0, 1.0)
		if i > 0:
			assert_gte(all[i].space, all[i - 1].space)
	assert_eq(all[0].space, 0.0)
	assert_eq(all[3].space, 0.0, "Hubschrauber: Taghimmel")
	assert_eq(all[8].space, 1.0, "Orbitalstation: Weltraum")


func test_inspector_figure_only_near_ground() -> void:
	var all: Array[VantagePoint] = VantagePoint.all()
	assert_true(all[0].shows_inspector)
	assert_true(all[1].shows_inspector)
	for i: int in range(2, all.size()):
		assert_false(all[i].shows_inspector, all[i].id)


func test_arrival_pose() -> void:
	var vp: VantagePoint = VantagePoint.for_stage(5)
	var p: VantageMath.Pose = vp.arrival_pose()
	assert_eq(
		[p.height, p.pitch, p.fov, p.near, p.far],
		[vp.eye_height, vp.default_pitch, vp.fov, vp.near, vp.far]
	)
	assert_eq(p.fog_density, vp.fog_density)
	assert_eq(p.space, vp.space)


func test_stage_clamping() -> void:
	assert_eq(VantagePoint.for_stage(-4).id, "foot")
	assert_eq(VantagePoint.for_stage(42).id, "orbital_station")
	var custom: Array[VantagePoint] = [VantagePoint.new()]
	custom[0].id = "x"
	assert_eq(VantagePoint.for_stage(3, custom).id, "x")


func test_pitch_limits_are_sane() -> void:
	for vp: VantagePoint in VantagePoint.all():
		assert_lt(vp.pitch_min, 0.0)
		assert_gt(vp.pitch_max, 0.0)
		assert_lt(vp.pitch_max, 90.0, "nie senkrecht (Gimbal)")
		assert_gt(vp.pitch_min, -90.0)
		assert_between(vp.default_pitch, vp.pitch_min, vp.pitch_max, vp.id)


func test_keys_exist_in_csv() -> void:
	var text: String = FileAccess.get_file_as_string(CSV_PATH)
	for vp: VantagePoint in VantagePoint.all():
		assert_true(text.contains("\n" + vp.name_key + ","), vp.name_key)
		assert_true(text.contains("\n" + vp.hint_key + ","), vp.hint_key)
	assert_true(text.contains("\nHUD_ASCENT,"))

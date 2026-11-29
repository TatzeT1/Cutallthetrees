extends GutTest
## Welt-Feedback (M3 Teil C): Fortschritt -> Bodenzustand, Smog, Sättigung (WorldMood).

const TARGET: float = 3.9e11


func test_progress_is_logarithmic_and_clamped() -> void:
	assert_eq(WorldMood.progress_of(0.0, TARGET), 0.0)
	assert_eq(WorldMood.progress_of(-5.0, TARGET), 0.0)
	assert_eq(WorldMood.progress_of(NAN, TARGET), 0.0)
	assert_eq(WorldMood.progress_of(100.0, 0.0), 0.0, "ohne Ziel kein Fortschritt")
	assert_almost_eq(WorldMood.progress_of(TARGET, TARGET), 1.0, 1e-12)
	assert_eq(WorldMood.progress_of(TARGET * 10.0, TARGET), 1.0)
	var half: float = sqrt(TARGET)
	assert_almost_eq(WorldMood.progress_of(half, TARGET), 0.5, 0.01, "Mitte der Log-Leiste")


func test_ground_colors_go_green_ochre_sand() -> void:
	var lush: Color = WorldMood.ground_color(0.0)
	var ochre: Color = WorldMood.ground_color(0.5)
	var spent: Color = WorldMood.ground_color(1.0)
	assert_gt(lush.g, lush.r, "frisch: grün")
	assert_gt(lush.s, 0.5, "kräftige Farbe")
	assert_gt(ochre.r, ochre.g, "Ocker: rötlich-gelb")
	assert_gt(ochre.g, ochre.b)
	assert_gt(spent.r, spent.g, "ausgelaugt: warm")
	assert_gt(spent.s, 0.4, "M5: nie grau, immer farbig")
	assert_gt(Palette.luma(spent), 0.6, "hell und lesbar statt verwaschen-dunkel")
	assert_eq(WorldMood.ground_color(1.7), spent, "darüber bleibt es beim Sand")
	assert_eq(WorldMood.ground_color(-1.0), lush)
	for i: int in 11:
		var c: Color = WorldMood.ground_color(float(i) / 10.0)
		assert_gt(c.s, 0.4, "Zustand %d/10: farbig" % i)


func test_ground_state_starts_late_and_saturates() -> void:
	assert_eq(WorldMood.ground_state_at(0.0), 0.0)
	assert_eq(WorldMood.ground_state_at(WorldMood.GROUND_START), 0.0)
	assert_eq(WorldMood.ground_state_at(1.0), 1.0)
	var prev: float = -1.0
	for i: int in 21:
		var s: float = WorldMood.ground_state_at(float(i) / 20.0)
		assert_gte(s, prev, "monoton")
		prev = s


func test_every_stage_looks_further_along() -> void:
	var defs: Defs = Defs.load_file()
	var th: PackedFloat64Array = defs.zoom_thresholds()
	var prev: WorldMood = null
	for i: int in th.size():
		var lo: float = th[i - 1] if i > 0 else 1.0
		var mid: float = sqrt(lo * th[i])
		var m: WorldMood = WorldMood.compute(mid, defs.target_trees)
		if prev != null:
			assert_gt(m.ground_state, prev.ground_state, "Stufe %d: Boden weiter" % (i + 1))
			assert_gte(m.smog, prev.smog)
			assert_lte(m.saturation, prev.saturation)
		prev = m
	var first: WorldMood = WorldMood.compute(sqrt(th[0]), defs.target_trees)
	assert_gt(first.ground_fresh.g, first.ground_fresh.r, "Stufe 1: Rodung noch grün")
	assert_eq(first.smog, 0.0, "Stufe 1: kein Smog")
	var last: WorldMood = WorldMood.compute(defs.target_trees, defs.target_trees)
	assert_eq(last.ground_state, 1.0)
	assert_almost_eq(last.smog, 1.0, 1e-9)
	assert_almost_eq(last.saturation, WorldMood.SATURATION_END, 1e-9)


func test_old_ground_is_further_than_front() -> void:
	var m: WorldMood = WorldMood.from_progress(0.5)
	var fresh_state: float = m.ground_state
	var old_state: float = fresh_state * WorldMood.OLD_GROUND_FACTOR + WorldMood.OLD_GROUND_OFFSET
	assert_eq(m.ground_old, WorldMood.ground_color(old_state))
	assert_eq(m.ground_fresh, WorldMood.ground_color(fresh_state))


func test_smog_tints_fog_sun_and_density() -> void:
	var clean: WorldMood = WorldMood.from_progress(0.1)
	var smoggy: WorldMood = WorldMood.from_progress(1.0)
	var base: Color = Color(0.58, 0.76, 0.8)
	assert_eq(clean.tint_haze(base), base, "ohne Smog unverändert")
	var tinted: Color = smoggy.tint_haze(base)
	assert_gt(tinted.r, base.r, "Dunst: wärmer")
	assert_gt(tinted.s, 0.2, "Dunst bleibt farbig")
	assert_gt(smoggy.fog_density_scale, clean.fog_density_scale)
	assert_lt(smoggy.sun_energy_scale, 1.0)
	assert_lt(smoggy.sun_color.b, clean.sun_color.b, "wärmere Sonne im Smog")
	assert_eq(WorldMood.from_progress(2.0).progress, 1.0, "begrenzt")

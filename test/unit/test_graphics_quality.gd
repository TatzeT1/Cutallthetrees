extends GutTest
## GraphicsQuality (src/core): Grafik-Stufen und ihre Speicherung (M5.5 Teil 6).

const PATH: String = "user://test_graphics_settings.cfg"


func after_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_high_is_default_and_changes_nothing() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	assert_eq(q.level, GraphicsQuality.HIGH)
	assert_eq(q.trees_radius_scale(), 1.0)
	assert_eq(q.near_radius(), ForestStreamer.NEAR_RADIUS, "Hoch = bisheriger Nah-Radius")
	assert_true(q.shadows())
	assert_true(q.grass())
	assert_false(q.crew_stop_motion())


func test_low_matches_concept() -> void:
	var q: GraphicsQuality = GraphicsQuality.of(GraphicsQuality.LOW)
	assert_almost_eq(
		ViewEnvelope.TREES_RADIUS * q.trees_radius_scale(), 240.0, 1e-4, "Einzelbaum-Radius 240 m"
	)
	assert_eq(q.near_radius(), GraphicsQuality.LOW_NEAR_RADIUS, "Nah-Modelle nur bis 18 m")
	assert_false(q.shadows(), "keine Schatten")
	assert_false(q.grass(), "kein Gras")
	assert_true(q.crew_stop_motion(), "Stop-Motion ab 30 m")
	assert_eq(CrewPlan.anim_stride(45.0, true), 4, "Stop-Motion: jedes vierte Bild ab 30 m")
	assert_eq(CrewPlan.anim_stride(10.0, true), 1, "nah weiter flüssig")
	assert_eq(CrewPlan.anim_stride(300.0, true), 0)


func test_sanitize_and_cycle() -> void:
	assert_eq(GraphicsQuality.sanitize("low"), "low")
	assert_eq(GraphicsQuality.sanitize("ultra"), GraphicsQuality.DEFAULT_LEVEL)
	assert_eq(GraphicsQuality.sanitize(3), GraphicsQuality.DEFAULT_LEVEL)
	assert_eq(GraphicsQuality.sanitize(null), GraphicsQuality.DEFAULT_LEVEL)
	var q: GraphicsQuality = GraphicsQuality.new()
	assert_eq(q.next_level(), GraphicsQuality.MEDIUM)
	q.level = q.next_level()
	assert_eq(q.next_level(), GraphicsQuality.LOW)
	q.level = q.next_level()
	assert_eq(q.next_level(), GraphicsQuality.HIGH)
	assert_eq(GraphicsQuality.of(GraphicsQuality.LOW).index(), 0)
	assert_eq(GraphicsQuality.of(GraphicsQuality.MEDIUM).index(), 1)
	assert_eq(q.index(), 2 if q.level == GraphicsQuality.HIGH else 0)
	assert_true(GraphicsQuality.of(GraphicsQuality.MEDIUM).shadows(), "Mittel: Schatten an")
	for lv: String in GraphicsQuality.LEVELS:
		assert_true(GraphicsQuality.of(lv).name_key().begins_with("MENU_GFX_"))


func test_save_keeps_other_sections() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master", 0.4)
	cfg.save(PATH)
	assert_eq(GraphicsQuality.load_from(PATH).level, GraphicsQuality.HIGH, "fehlt: Standard")
	assert_eq(GraphicsQuality.of(GraphicsQuality.LOW).save_to(PATH), OK)
	assert_eq(GraphicsQuality.load_from(PATH).level, GraphicsQuality.LOW)
	var back: ConfigFile = ConfigFile.new()
	back.load(PATH)
	assert_almost_eq(back.get_value("audio", "master", 0.0) as float, 0.4, 1e-6, "Audio bleibt")
	back.set_value(GraphicsQuality.SECTION, GraphicsQuality.KEY_LEVEL, "kaputt")
	back.save(PATH)
	assert_eq(GraphicsQuality.load_from(PATH).level, GraphicsQuality.HIGH, "ungültig: Standard")
	assert_eq(GraphicsQuality.load_from("user://gibt_es_nicht.cfg").level, GraphicsQuality.HIGH)

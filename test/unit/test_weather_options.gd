extends GutTest
## Wetter-Optionen (M5.13 Punkt 4): Tageszeit-Zyklus und Regen-Stärke in den Grafik-Einstellungen,
## Donner-Pegel, Blitzform und Lichter-Budget je Stufe.

const PATH: String = "user://test_weather_settings.cfg"


func after_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_defaults() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	assert_true(q.day_cycle)
	assert_eq(q.rain, "normal")
	assert_eq(q.rain_factor(), 1.0)
	assert_eq(q.rain_drops(), GraphicsQuality.RAIN_DROPS_HIGH)
	assert_eq(q.lamp_budget(), GraphicsQuality.LAMPS_HIGH)


func test_low_quality_budgets() -> void:
	var q: GraphicsQuality = GraphicsQuality.of(GraphicsQuality.LOW)
	assert_eq(q.rain_drops(), GraphicsQuality.RAIN_DROPS_LOW)
	assert_eq(q.lamp_budget(), GraphicsQuality.LAMPS_LOW)
	assert_lt(q.lamp_budget(), GraphicsQuality.LAMPS_HIGH)


func test_rain_cycle_normal_light_off() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.rain = q.next_rain()
	assert_eq(q.rain, "light")
	assert_eq(q.rain_factor(), 0.5)
	q.rain = q.next_rain()
	assert_eq(q.rain, "off")
	assert_eq(q.rain_factor(), 0.0)
	q.rain = q.next_rain()
	assert_eq(q.rain, "normal")
	assert_eq(q.rain_key(), "MENU_RAIN_NORMAL")


func test_save_and_load_round_trip() -> void:
	var q: GraphicsQuality = GraphicsQuality.of(GraphicsQuality.LOW)
	q.day_cycle = false
	q.rain = "light"
	assert_eq(q.save_to(PATH), OK)
	var back: GraphicsQuality = GraphicsQuality.load_from(PATH)
	assert_eq(back.level, GraphicsQuality.LOW)
	assert_false(back.day_cycle)
	assert_eq(back.rain, "light")


func test_invalid_values_fall_back() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(GraphicsQuality.SECTION, GraphicsQuality.KEY_RAIN, "monsun")
	cfg.set_value(GraphicsQuality.SECTION, GraphicsQuality.KEY_DAY_CYCLE, "vielleicht")
	cfg.save(PATH)
	var q: GraphicsQuality = GraphicsQuality.load_from(PATH)
	assert_eq(q.rain, "normal")
	assert_true(q.day_cycle, "alles außer false gilt als an")


func test_quality_change_keeps_weather_options() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.day_cycle = false
	q.rain = "off"
	var next: GraphicsQuality = GraphicsQuality.of(q.next_level()).carry_from(q)
	assert_eq(next.level, GraphicsQuality.MEDIUM)
	assert_false(next.day_cycle)
	assert_eq(next.rain, "off")


func test_thunder_level_and_variant_by_distance() -> void:
	assert_eq(AudioCues.thunder_db(100.0), 0.0)
	assert_almost_eq(AudioCues.thunder_db(AudioCues.THUNDER_FAR_M), AudioCues.THUNDER_FAR_DB, 1e-4)
	assert_gt(AudioCues.thunder_db(500.0), AudioCues.thunder_db(1500.0))
	assert_eq(AudioCues.thunder_variant(300.0), 0)
	assert_eq(AudioCues.thunder_variant(1000.0), 1)
	assert_eq(AudioCues.thunder_variant(2000.0), 2)
	assert_true(AudioCues.has_cue(AudioCues.THUNDER))
	assert_true(AudioCues.all_paths().has(AudioCues.RAIN_LOOP))
	assert_true(ResourceLoader.exists(AudioCues.RAIN_LOOP), "Regen-Schleife vorhanden")


func test_bolt_mesh_is_deterministic_and_reaches_the_ground() -> void:
	var a: ArrayMesh = SkyView.bolt_mesh(5, 700.0, 3.0, Vector3.RIGHT)
	var b: ArrayMesh = SkyView.bolt_mesh(5, 700.0, 3.0, Vector3.RIGHT)
	var c: ArrayMesh = SkyView.bolt_mesh(6, 700.0, 3.0, Vector3.RIGHT)
	var va: PackedVector3Array = a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vb: PackedVector3Array = b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vc: PackedVector3Array = c.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(va, vb, "gleiche Nummer, gleiche Form")
	assert_ne(va, vc, "andere Nummer, andere Form")
	var lo: float = 1.0e9
	var hi: float = -1.0e9
	for v: Vector3 in va:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	assert_almost_eq(lo, 0.0, 1e-3, "Einschlag am Boden")
	assert_almost_eq(hi, 700.0, 1e-3, "Ansatz an der Wolkendecke")

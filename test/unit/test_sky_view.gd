extends GutTest
## SkyView, NightLights und WorldLook in der Hauptszene (M5.13 Punkt 4): Nacht (Mondlicht,
## Szene bleibt lesbar), Regen und Gewitter, Lichter-Budget, Einstellung „immer Tag“, Spielstand.

const MAIN: PackedScene = preload("res://scenes/main.tscn")
## Eigene Einstellungsdatei: Die Hauptszene liest sonst die echten Einstellungen des Rechners
## („immer Tag“, Regen „leicht“) und die Nacht-Prüfung hinge von ihnen ab.
const TEST_SETTINGS: String = "user://test_sky_settings.cfg"

var main: Node
var world: GameWorld
var _old_path: String = ""


func before_each() -> void:
	_old_path = AudioManager.settings_path
	AudioManager.settings_path = TEST_SETTINGS
	DirAccess.remove_absolute(TEST_SETTINGS)
	GameManager.stop()
	GameManager.start_new(false)
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()
	AudioManager.settings_path = _old_path
	DirAccess.remove_absolute(TEST_SETTINGS)


func _sky_at(solar: float, kind: int) -> void:
	var sk: DefsSky.SkyDef = GameManager.defs.sky
	var st: SkyState = GameManager.session.state.sky
	SkyCycle.set_phase(sk, st, SkyCycle.phase_at_solar(sk, solar))
	SkyCycle.force_weather(sk, st, kind)
	SkyCycle.force_mist(st, false)
	world.sky_view.snap = true
	for _i: int in 3:
		await get_tree().process_frame


func test_noon_matches_scene_sun() -> void:
	await _sky_at(0.5, SkyState.CLEAR)
	var sun: DirectionalLight3D = world.look.sun
	assert_almost_eq(sun.global_transform.basis.z.y, 0.7071, 0.01, "Mittagshöhe 45 Grad")
	assert_gt(sun.light_energy, 0.8)
	assert_false(world.sky_view.rain_particles.visible)


func test_night_uses_moonlight_and_stays_readable() -> void:
	await _sky_at(0.0, SkyState.CLEAR)
	var sun: DirectionalLight3D = world.look.sun
	assert_gt(sun.light_color.b, sun.light_color.r, "bläuliches Mondlicht")
	assert_gt(sun.light_energy, 0.2, "Mond leuchtet")
	assert_lt(sun.light_energy, 1.2)
	assert_gt(world.look.env.ambient_light_energy, 0.35, "nicht pechschwarz")
	assert_gt(world.look.env.ambient_light_color.b, world.look.env.ambient_light_color.r)
	var cols: PackedColorArray = world.look.sky_colors()
	assert_lt(Palette.luma(cols[0]), 0.1, "Himmel nachts dunkel")


func test_rain_and_storm_show_particles_and_dim_sun() -> void:
	await _sky_at(0.5, SkyState.CLEAR)
	var clear_energy: float = world.look.sun.light_energy
	await _sky_at(0.5, SkyState.RAIN)
	assert_true(world.sky_view.rain_particles.visible)
	assert_gt(world.sky_view.rain_particles.amount_ratio, 0.3)
	assert_lt(world.look.sun.light_energy, clear_energy)
	await _sky_at(0.5, SkyState.STORM)
	assert_gt(world.sky_view.look_now.storm, 0.9)


func test_rain_setting_off_hides_rain() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.rain = "off"
	world.apply_quality(q)
	await _sky_at(0.5, SkyState.RAIN)
	assert_false(world.sky_view.rain_particles.visible)


func test_day_cycle_off_keeps_noon_at_night() -> void:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.day_cycle = false
	world.apply_quality(q)
	await _sky_at(0.0, SkyState.CLEAR)
	assert_almost_eq(world.sky_view.look_now.day, 1.0, 0.001)
	assert_gt(world.look.sun.light_color.r, world.look.sun.light_color.b * 0.8)


func test_light_budget_is_kept() -> void:
	GameManager.submit(GameCommand.debug("give_vehicles"))
	await _sky_at(0.0, SkyState.CLEAR)
	for _i: int in 40:
		await get_tree().process_frame
	var lights: NightLights = world.sky_view.lights
	assert_lte(lights.lit_lights, lights.budget)
	assert_lte(lights.glow_count, NightLights.GLOW_MAX)
	assert_lte(lights.omni.size(), GraphicsQuality.LAMPS_HIGH)
	var q: GraphicsQuality = GraphicsQuality.of(GraphicsQuality.LOW)
	world.apply_quality(q)
	assert_eq(lights.budget, GraphicsQuality.LAMPS_LOW)
	for l: OmniLight3D in lights.omni:
		assert_false(l.shadow_enabled, "Lichter ohne Schatten")


func test_lights_off_by_day() -> void:
	await _sky_at(0.5, SkyState.CLEAR)
	for _i: int in 40:
		await get_tree().process_frame
	assert_eq(world.sky_view.lights.lit_lights, 0)
	assert_eq(world.sky_view.lights.glow_count, 0)


func test_thunder_plays_after_the_sound_delay_only_once() -> void:
	await _sky_at(0.0, SkyState.STORM)
	var st: SkyState = GameManager.session.state.sky
	st.strike_seq = 5
	st.strike_dist = 340
	st.strike_age = 0
	await get_tree().process_frame
	var before: int = world.sky_view.thunder_count
	st.strike_age = 5
	await get_tree().process_frame
	assert_eq(world.sky_view.thunder_count, before, "nach 0,5 s noch nicht (Laufzeit 1 s)")
	st.strike_age = 12
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(world.sky_view.thunder_count, before + 1, "nach der Laufzeit genau einmal")


func test_stale_strike_after_loading_is_silent() -> void:
	var st: SkyState = GameManager.session.state.sky
	st.strike_seq = 9
	st.strike_dist = 500
	st.strike_age = 100000
	await _sky_at(0.0, SkyState.STORM)
	st.strike_age = 100000
	await get_tree().process_frame
	assert_eq(world.sky_view.thunder_count, 0)


func test_weather_survives_save_and_load() -> void:
	await _sky_at(0.0, SkyState.STORM)
	var d: Dictionary = GameManager.session.state.to_dict()
	var back: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_eq(back.sky.kind, SkyState.STORM)
	assert_eq(back.sky.time_tick, GameManager.session.state.sky.time_tick)

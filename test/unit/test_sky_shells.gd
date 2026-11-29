extends GutTest
## Wolkenschicht und Atmosphärensaum (M5): Aufbau, Einblenden nach Höhe, gemeinsame
## Wolken-Parameter mit dem Boden (Schatten).

var shells: SkyShells = null
var ground: ShaderMaterial = null


func before_each() -> void:
	ground = ShaderMaterial.new()
	ground.shader = load(ForestRenderer.GROUND_SHADER_PATH) as Shader
	shells = SkyShells.new()
	add_child_autofree(shells)
	shells.build(ground)


func test_builds_two_hidden_shells() -> void:
	assert_not_null(shells.clouds)
	assert_not_null(shells.atmosphere)
	assert_false(shells.clouds.visible, "unsichtbar bis zur ersten Höhe")
	assert_false(shells.atmosphere.visible)
	assert_eq(
		shells.clouds.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "kein Schatten"
	)
	assert_almost_eq(
		ground.get_shader_parameter("cloud_height") as float, SkyShells.CLOUD_HEIGHT, 1e-3
	)
	assert_almost_eq(ground.get_shader_parameter("cloud_scale") as float, Palette.CLOUD_SCALE, 1e-3)


func test_apply_by_altitude() -> void:
	shells.apply(1.7, 0.0, Vector3.UP)
	assert_false(shells.clouds.visible)
	assert_almost_eq(ground.get_shader_parameter("limb_haze") as float, 0.0, 1e-6)
	shells.apply(400000.0, 1.0, Vector3(0.3, 0.7, 0.6))
	assert_true(shells.clouds.visible)
	assert_true(shells.atmosphere.visible)
	assert_almost_eq(shells.cloud_strength, 1.0, 1e-6)
	assert_almost_eq(shells.atmosphere_strength, 1.0, 1e-6)
	assert_almost_eq(ground.get_shader_parameter("cloud_shadow") as float, 1.0, 1e-6)
	var sun: Vector3 = ground.get_shader_parameter("sun_dir")
	assert_almost_eq(sun.length(), 1.0, 1e-5, "Sonnenrichtung normiert")
	shells.apply(1.7, 0.0, Vector3.ZERO)
	assert_false(shells.clouds.visible, "wieder unten: aus")
	assert_almost_eq(ground.get_shader_parameter("cloud_shadow") as float, 0.0, 1e-6)


func test_follow_and_clear_radius() -> void:
	shells.follow(Vector3(120.0, 5000.0, -40.0), 9000.0)
	assert_eq(shells.clouds.position, Vector3(120.0, 0.0, -40.0), "waagerecht mit der Kamera")
	assert_eq(shells.atmosphere.scale, Vector3(9000.0, 1.0, 9000.0))
	shells.set_clear_radius(INF)
	assert_almost_eq(ground.get_shader_parameter("cloud_clear_radius") as float, 1e30, 1e24)
	shells.set_clear_radius(-5.0)
	assert_eq(shells.cloud_mat.get_shader_parameter("cloud_clear_radius") as float, 0.0)

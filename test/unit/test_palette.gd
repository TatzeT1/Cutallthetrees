extends GutTest
## Zentrale Farbpalette (M5 Schritt 1): Standort-Looks, Übergänge, Boden-Uniforms, Atlas,
## Wolken und Atmosphäre (Palette, reine Logik).

const SHADER: String = "res://src/world/shaders/forest_ground.gdshader"
const SKY_SHADER: String = "res://src/world/shaders/cartoon_sky.gdshader"


func test_stage_looks_cover_every_height_knot() -> void:
	assert_eq(Palette.stage_count(), ViewEnvelope.knot_count(), "ein Look je Höhen-Stützstelle")
	for row: Array in Palette.STAGE_LOOKS:
		assert_eq(row.size(), 5)
		assert_true(row[0] is Color and row[1] is Color and row[2] is Color)


func test_stage_look_hits_table_and_interpolates() -> void:
	for i: int in Palette.stage_count():
		var look: Palette.StageLook = Palette.stage_look(float(i))
		assert_eq(look.sky_top, Palette.STAGE_LOOKS[i][0] as Color, "Stufe %d oben" % i)
		assert_eq(look.fog, Palette.STAGE_LOOKS[i][2] as Color)
	var mid: Palette.StageLook = Palette.stage_look(2.5)
	var a: Color = Palette.STAGE_LOOKS[2][0]
	var b: Color = Palette.STAGE_LOOKS[3][0]
	assert_almost_eq(mid.sky_top.b, (a.b + b.b) * 0.5, 1e-6, "Mitte der Fahrt")
	assert_eq(Palette.stage_look(-3.0).sky_top, Palette.STAGE_LOOKS[0][0] as Color, "begrenzt")
	assert_eq(Palette.stage_look(99.0).sky_top, Palette.STAGE_LOOKS[8][0] as Color)
	assert_eq(Palette.stage_look(NAN).sky_top, Palette.STAGE_LOOKS[0][0] as Color, "NaN -> 0")


func test_sky_gets_deeper_blue_with_height() -> void:
	var prev: float = INF
	for i: int in Palette.stage_count():
		var look: Palette.StageLook = Palette.stage_look(float(i))
		assert_gt(look.sky_top.b, look.sky_top.r, "Stufe %d: blau" % i)
		assert_lt(Palette.luma(look.sky_top), prev, "Stufe %d: oben dunkler als darunter" % i)
		prev = Palette.luma(look.sky_top)
		assert_gt(look.fog.s, 0.15, "Stufe %d: Nebel farbig, nicht grau" % i)
		assert_gt(Palette.luma(look.sky_horizon), Palette.luma(look.sky_top), "Horizont heller")


func test_stage_at_height_is_log_and_monotonic() -> void:
	var heights: PackedFloat64Array = ViewEnvelope.heights()
	for i: int in heights.size():
		assert_almost_eq(Palette.stage_at_height(heights[i], heights), float(i), 1e-9)
	var mid: float = sqrt(heights[3] * heights[4])
	assert_almost_eq(Palette.stage_at_height(mid, heights), 3.5, 1e-9, "logarithmisch")
	assert_eq(Palette.stage_at_height(0.1, heights), 0.0)
	assert_eq(Palette.stage_at_height(1e9, heights), float(heights.size() - 1))
	assert_eq(Palette.stage_at_height(NAN, heights), 0.0)
	assert_eq(Palette.stage_at_height(5.0, PackedFloat64Array()), 0.0)
	var prev: float = -1.0
	for k: int in 60:
		var s: float = Palette.stage_at_height(pow(10.0, float(k) * 0.1), heights)
		assert_gte(s, prev, "monoton")
		prev = s


func test_ground_params_are_shader_uniforms() -> void:
	var code: String = FileAccess.get_file_as_string(SHADER)
	var inc: String = FileAccess.get_file_as_string(
		"res://src/world/shaders/toon_light.gdshaderinc"
	)
	for key: String in Palette.ground_shader_params().keys():
		var found: bool = (
			code.contains("uniform vec3 " + key) or inc.contains("uniform vec3 " + key)
		)
		assert_true(found, "Uniform %s" % key)
	assert_true(code.contains('#include "res://src/world/shaders/toon_light.gdshaderinc"'))
	assert_true(code.contains('#include "res://src/world/shaders/clouds.gdshaderinc"'))
	var sky: String = FileAccess.get_file_as_string(SKY_SHADER)
	for key: String in ["sky_top", "sky_horizon", "ground_horizon", "ground_bottom", "space"]:
		assert_true(sky.contains(" " + key), "Himmel-Uniform %s" % key)


func test_cleared_land_is_warm_and_colorful() -> void:
	for c: Color in [
		Palette.GROUND_OCHRE,
		Palette.GROUND_SPENT,
		Palette.SOIL,
		Palette.SOIL_RED,
		Palette.SOY,
		Palette.PASTURE
	]:
		assert_gt(c.s, 0.4, "%s: farbig, nicht grau" % c.to_html(false))
		assert_gt(Palette.luma(c), 0.45, "%s: hell genug (nicht braun-dunkel)" % c.to_html(false))
	assert_gt(Palette.GROUND_SPENT.r, Palette.GROUND_SPENT.b + 0.3, "ausgelaugt bleibt warm")
	for c: Color in [Palette.CANOPY_DEEP, Palette.CANOPY_MID, Palette.CANOPY_LIGHT]:
		assert_gt(c.g, c.r, "Wald grün")
		assert_gt(c.s, 0.5, "Wald satt")


func test_swatches_and_atlas() -> void:
	var sw: Dictionary[String, Color] = Palette.swatches()
	assert_gte(sw.size(), 24, "Atlas mit allen benannten Farben")
	for key: String in sw.keys():
		var c: Color = sw[key]
		assert_true(c.r >= 0.0 and c.r <= 1.0 and c.g >= 0.0 and c.g <= 1.0, key)
		assert_eq(key, key.to_lower(), "Namen klein geschrieben")
	var atlas: PackedColorArray = Palette.atlas_colors(8)
	assert_eq(atlas.size() % 8, 0)
	assert_gte(atlas.size(), sw.size())
	assert_eq(atlas[0], Palette.CANOPY_DEEP)
	assert_eq(atlas[sw.size() - 1], sw.values()[sw.size() - 1] as Color)
	assert_eq(Palette.atlas_colors(0).size(), sw.size(), "mindestens eine Spalte")


func test_clouds_and_atmosphere_by_altitude() -> void:
	var foot: float = ViewEnvelope.knot(0, 0)
	var plane: float = ViewEnvelope.knot(4, 0)
	var cargo: float = ViewEnvelope.knot(5, 0)
	assert_eq(Palette.cloud_amount(foot), 0.0, "zu Fuß keine Wolkenschicht")
	assert_eq(Palette.cloud_amount(plane), 0.0, "Kleinflugzeug fliegt unter der Schicht")
	assert_eq(Palette.cloud_amount(cargo), 1.0, "Frachtflugzeug: über den Wolken")
	assert_eq(Palette.cloud_amount(NAN), 0.0)
	# Paket W3: aus dem Orbit durchscheinender (keine großen weißen Flächen), darunter voll.
	assert_eq(Palette.cloud_opacity(cargo), 1.0)
	assert_almost_eq(Palette.cloud_opacity(400000.0), Palette.CLOUD_HIGH_FADE.z, 1e-6)
	assert_lt(Palette.CLOUD_COVER, 0.35, "lockere Bewölkung")
	assert_gt(cargo, SkyShells.CLOUD_HEIGHT, "Kamera liegt über der Wolkenschicht")
	assert_eq(Palette.atmosphere_glow(0.0), 0.0)
	assert_eq(Palette.atmosphere_glow(1.0), 1.0)
	assert_eq(Palette.limb_haze(0.0), 0.0)
	assert_eq(Palette.limb_haze(1.0), 1.0)
	assert_gt(Palette.limb_haze(0.45), 0.0, "Ballon: ein Hauch Erdrand-Dunst")
	assert_eq(Palette.limb_haze(NAN), 0.0)


func test_atlas_tool_draws_every_swatch() -> void:
	var tool: GDScript = load("res://tools/palette_atlas.gd") as GDScript
	var img: Image = tool.call("build_image") as Image
	assert_not_null(img)
	assert_eq(img.get_width(), 8 * 48)
	var first: Color = img.get_pixel(24, 24)
	assert_almost_eq(first.r, Palette.CANOPY_DEEP.r, 0.01, "erstes Feld = erste Farbe")
	assert_gt(img.get_height(), 48 * Palette.stage_count(), "Streifen je Stufe")

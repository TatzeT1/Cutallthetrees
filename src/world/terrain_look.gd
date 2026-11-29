class_name TerrainLook
extends RefCounted
## Verbindet [Terrain] (reine Logik) mit den Shadern (M5.5 Teil 2): Detailkachel als Textur
## (einmal je Seed) und alle Uniforms aus [method Terrain.shader_params] für Materialien, die
## `terrain.gdshaderinc` einbinden (Boden, Wasser, Gras).

const LUMA_PATH: String = "res://assets/textures/ground/ground_luma.png"

static var _detail: Dictionary[int, ImageTexture] = {}


## Detailkachel als Textur (FORMAT_RF, ohne Mipmaps; der Shader liest mit texelFetch).
static func detail_texture(terrain: Terrain) -> ImageTexture:
	if not _detail.has(terrain.seed_value):
		_detail[terrain.seed_value] = ImageTexture.create_from_image(terrain.detail_image())
	return _detail[terrain.seed_value]


## Setzt Gelände-Uniforms und Detailkachel auf [param mat]; [param terrain] = null: flach.
static func apply(mat: ShaderMaterial, terrain: Terrain) -> void:
	if mat == null:
		return
	if terrain == null:
		mat.set_shader_parameter("terrain_enabled", 0.0)
		return
	var params: Dictionary = terrain.shader_params()
	for key: String in params.keys():
		mat.set_shader_parameter(key, params[key])
	mat.set_shader_parameter("terrain_detail", detail_texture(terrain))
	mat.set_shader_parameter("terrain_enabled", 1.0)

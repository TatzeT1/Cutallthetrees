class_name TerrainLook
extends RefCounted
## Verbindet [Terrain] (reine Logik) mit den Shadern (M5.5 Teil 2): Detailkachel als Textur
## (einmal je Seed) und alle Uniforms aus [method Terrain.shader_params] für Materialien, die
## `terrain.gdshaderinc` einbinden (Boden, Wasser, Gras).

const LUMA_PATH: String = "res://assets/textures/ground/ground_luma.png"

## Tafelberge der Karte (Punkt im Manifest → Radius in m des Sandstein-Fußes) für den Boden-Shader.
const MESA_POINTS: Dictionary[String, float] = {"tepui_main": 340.0, "tepui_far": 300.0}

static var _detail: Dictionary[int, ImageTexture] = {}
## Texturen der Blender-Karte je [TerrainMap] (Höhen, Masken, Wasser); einmal je Prozess.
static var _map_tex: Dictionary[int, ImageTexture] = {}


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
	if terrain.map != null:
		mat.set_shader_parameter("terrain_map_tex", map_texture(terrain.map, "height"))
	else:
		mat.set_shader_parameter("terrain_map_on", 0.0)


## Textur der Karte: "height" (RF), "masks" und "water" (RGBA8, mit Mipmaps für die Ferne).
static func map_texture(map: TerrainMap, kind: String) -> ImageTexture:
	var key: int = map.get_instance_id() * 4 + ["height", "masks", "water"].find(kind)
	if not _map_tex.has(key):
		var img: Image
		match kind:
			"masks":
				img = map.mask_image()
				img.generate_mipmaps()
			"water":
				img = map.water_image()
				img.generate_mipmaps()
			_:
				img = map.height_image()
		_map_tex[key] = ImageTexture.create_from_image(img)
	return _map_tex[key]


## Masken des Bodens (Fels, Schlamm, Weg, Sand; Wasser) für `forest_ground.gdshader`.
static func apply_masks(mat: ShaderMaterial, terrain: Terrain) -> void:
	if mat == null or terrain == null or terrain.map == null:
		return
	mat.set_shader_parameter("terrain_masks", map_texture(terrain.map, "masks"))
	# Die Fälle der Karte sind echte Netze ([WaterfallSheets]); der Boden malt nur die nasse Wand.
	mat.set_shader_parameter("waterfall_sheet", 1.0)
	mat.set_shader_parameter("map_stream_mesh", 1.0 if not terrain.map.streams.is_empty() else 0.0)
	mat.set_shader_parameter("terrain_water_tex", map_texture(terrain.map, "water"))
	var mesas: Array[Vector3] = []
	for key: String in MESA_POINTS:
		var pt: Vector3 = terrain.map.points.get(key, Vector3.ZERO)
		mesas.append(Vector3(pt.x, pt.z, MESA_POINTS[key]))
	while mesas.size() < 2:
		mesas.append(Vector3(0.0, 0.0, -1.0))
	mat.set_shader_parameter("map_mesa", mesas)

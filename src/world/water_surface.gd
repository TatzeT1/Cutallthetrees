class_name WaterSurface
extends MeshInstance3D
## Wasserspiegel der freien Welt (M5.5 Teil 2, Konzept 6.4): eine flache Scheibe auf
## [constant Terrain.WATER_LEVEL], die der Kamera folgt. Wo das Gelände höher liegt, verwirft der
## Shader den Bildpunkt; so entstehen Seen, Tümpel und Flussarme ohne eigene Geometrie.

const SHADER_PATH: String = "res://src/world/shaders/water.gdshader"
## Stufe Hoch: Vertex-Wellen, Tiefentextur, Refraktion (liest Bild- und Tiefentextur).
const SHADER_PATH_HIGH: String = "res://src/world/shaders/water_high.gdshader"
## Radius der Scheibe (m): mindestens, und als Anteil der Fernebene.
const MIN_RADIUS: float = 1500.0
const MAX_RADIUS: float = 30000.0
const FAR_SHARE: float = 0.6
## Darüber (Augenhöhe über Grund, m) sind Seen kleiner als ein Bildpunkt: aus.
const MAX_EYE_HEIGHT: float = 40000.0

## Alle lebenden Wasser-Materialien (Scheibe, Flussbänder); der Stufenwechsel tauscht ihren Shader.
static var _tracked: Array[WeakRef] = []
static var _high: bool = true

var water_material: ShaderMaterial
var _enabled: bool = false


## Shader-Pfad der Stufe: Hoch liest Bild- und Tiefentextur, Niedrig/Mittel nicht.
static func shader_path(q: GraphicsQuality) -> String:
	return SHADER_PATH_HIGH if q != null and q.index() >= 2 else SHADER_PATH


## Gibt [param mat] den Wasser-Shader der aktuellen Stufe und merkt es für spätere Wechsel.
static func track(mat: ShaderMaterial) -> void:
	mat.shader = load(SHADER_PATH_HIGH if _high else SHADER_PATH) as Shader
	_tracked.append(weakref(mat))


## Stufenwechsel: tauscht den Shader aller lebenden Wasser-Materialien.
static func set_quality(q: GraphicsQuality) -> void:
	_high = q == null or q.index() >= 2
	var shader: Shader = load(SHADER_PATH_HIGH if _high else SHADER_PATH) as Shader
	var alive: Array[WeakRef] = []
	for r: WeakRef in _tracked:
		var m: ShaderMaterial = r.get_ref() as ShaderMaterial
		if m != null:
			m.shader = shader
			alive.append(r)
	_tracked = alive


func build(terrain: Terrain) -> void:
	name = "Water"
	mesh = ForestRenderer.polar_disc(96, 48, 1e-4)
	water_material = ShaderMaterial.new()
	track(water_material)
	TerrainLook.apply(water_material, terrain)
	var colors: Dictionary[String, Color] = Palette.water_shader_params()
	for key: String in colors.keys():
		water_material.set_shader_parameter(key, colors[key])
	water_material.set_shader_parameter("earth_radius", ForestRenderer.EARTH_RADIUS)
	water_material.set_shader_parameter("toon_lit", Palette.GROUND_TOON_LIT + 0.08)
	water_material.set_shader_parameter("toon_rim", 0.0)
	material_override = water_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	_enabled = terrain != null
	visible = _enabled


## Folgt der Kamera [param eye] (lokal); [param far] = Fernebene, [param height] = Augenhöhe.
func follow(eye: Vector3, far: float, height: float, origin: WorldOrigin) -> void:
	var r: float = clampf(far * FAR_SHARE, MIN_RADIUS, MAX_RADIUS)
	position = Vector3(eye.x, 0.0, eye.z)
	scale = Vector3(r, 1.0, r)
	visible = _enabled and height < MAX_EYE_HEIGHT
	water_material.set_shader_parameter("world_origin", Vector2(origin.x, origin.z))


func set_mood(mood: WorldMood) -> void:
	if mood != null:
		water_material.set_shader_parameter("mud", mood.ground_state)

class_name SkyShells
extends Node3D
## Hüllen über dem Boden, nur aus der Höhe sichtbar (M5 Schritt 1, Atmosphäre aus M3):
## - **Wolkenschicht** in [constant CLOUD_HEIGHT] (Cartoon-Wolken, [code]clouds.gdshader[/code]),
##   ab dem Frachtflugzeug eingeblendet; ihr Schatten liegt im Boden-Shader (gleiche
##   Dichtefunktion, [code]clouds.gdshaderinc[/code]).
## - **Atmosphärensaum** in [constant ATMO_HEIGHT] (aus dem Weltraum, additiv).
## Beide folgen waagerecht der Kamera und sind so groß wie der Boden. Stärken kommen aus
## [Palette] ([method Palette.cloud_amount], [method Palette.atmosphere_glow]).

const CLOUD_SHADER_PATH: String = "res://src/world/shaders/clouds.gdshader"
const ATMOSPHERE_SHADER_PATH: String = "res://src/world/shaders/atmosphere.gdshader"
const CLOUD_HEIGHT: float = 2600.0
const ATMO_HEIGHT: float = 70000.0
## Feinheit der Hüllen (Segmente, Ringe; gleiche Scheibe wie der Boden).
const SEGMENTS: int = 128
const RINGS: int = 64

var clouds: MeshInstance3D = null
var atmosphere: MeshInstance3D = null
var cloud_mat: ShaderMaterial = null
var atmosphere_mat: ShaderMaterial = null
## Zuletzt gesetzte Stärken (für Tests): Wolken, Atmosphäre.
var cloud_strength: float = 0.0
var atmosphere_strength: float = 0.0
## Boden-Material, das den Wolkenschatten zeichnet (gleiche Wolken-Uniforms).
var _ground_mat: ShaderMaterial = null


func _ready() -> void:
	if clouds == null:
		build()


## Baut beide Hüllen; [param ground_mat] bekommt dieselben Wolken-Parameter (Schatten).
func build(ground_mat: ShaderMaterial = null) -> void:
	_ground_mat = ground_mat
	if clouds != null:
		_sync_cloud_params()
		return
	var disc: ArrayMesh = ForestRenderer.polar_disc(SEGMENTS, RINGS, 1e-4)
	cloud_mat = ShaderMaterial.new()
	cloud_mat.shader = load(CLOUD_SHADER_PATH) as Shader
	cloud_mat.set_shader_parameter("cloud_height", CLOUD_HEIGHT)
	cloud_mat.set_shader_parameter("earth_radius", ForestRenderer.EARTH_RADIUS)
	cloud_mat.set_shader_parameter("cloud_light", Palette.CLOUD_LIGHT)
	cloud_mat.set_shader_parameter("cloud_shade", Palette.CLOUD_SHADE)
	cloud_mat.set_shader_parameter("limb_color", Palette.ATMO_INNER)
	cloud_mat.set_shader_parameter("cloud_cover", Palette.CLOUD_COVER)
	cloud_mat.set_shader_parameter("cloud_scale", Palette.CLOUD_SCALE)
	clouds = _shell("Clouds", disc, cloud_mat)
	atmosphere_mat = ShaderMaterial.new()
	atmosphere_mat.shader = load(ATMOSPHERE_SHADER_PATH) as Shader
	atmosphere_mat.set_shader_parameter("shell_height", ATMO_HEIGHT)
	atmosphere_mat.set_shader_parameter("earth_radius", ForestRenderer.EARTH_RADIUS)
	atmosphere_mat.set_shader_parameter("glow_color", Palette.ATMO_OUTER)
	atmosphere_mat.set_shader_parameter("glow_inner", Palette.ATMO_INNER)
	atmosphere = _shell("Atmosphere", disc, atmosphere_mat)
	_sync_cloud_params()


## Folgt der Kamera (waagerecht) mit dem Radius [param half] des Bodens.
func follow(eye: Vector3, half: float) -> void:
	if clouds == null:
		return
	var pos: Vector3 = Vector3(eye.x, 0.0, eye.z)
	var sc: Vector3 = Vector3(half, 1.0, half)
	clouds.position = pos
	clouds.scale = sc
	atmosphere.position = pos
	atmosphere.scale = sc


## Stärken für Augenhöhe [param eye_height] (m) und Weltraum-Anteil [param space];
## [param sun_dir] zeigt zur Sonne (Schattenseite der Wolken, Wolkenschatten).
func apply(eye_height: float, space: float, sun_dir: Vector3) -> void:
	if clouds == null:
		return
	var c: float = Palette.cloud_amount(eye_height)
	var a: float = Palette.atmosphere_glow(space)
	var dir: Vector3 = sun_dir.normalized() if sun_dir.length_squared() > 1e-8 else Vector3.UP
	if c > 0.0 or cloud_strength > 0.0:
		cloud_strength = c
		clouds.visible = c > 0.001
		cloud_mat.set_shader_parameter("intensity", c * Palette.cloud_opacity(eye_height))
		cloud_mat.set_shader_parameter("sun_dir", dir)
		if _ground_mat != null:
			_ground_mat.set_shader_parameter("cloud_shadow", c)
			_ground_mat.set_shader_parameter("sun_dir", dir)
	if not is_equal_approx(a, atmosphere_strength):
		atmosphere_strength = a
		atmosphere.visible = a > 0.001
		atmosphere_mat.set_shader_parameter("intensity", a)
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("limb_haze", Palette.limb_haze(space))


## Render-Ursprung (Weltmeter) für das Wolkenmuster (gleitender Ursprung, M5.5).
func set_origin(o: Vector2) -> void:
	if cloud_mat != null:
		cloud_mat.set_shader_parameter("world_origin", o)


## Rodungsradius (m): Über der Rodung dünnen die Wolken aus (Lesbarkeit aus der Höhe).
func set_clear_radius(radius: float) -> void:
	var r: float = minf(maxf(radius, 0.0), 1e30)
	if cloud_mat != null:
		cloud_mat.set_shader_parameter("cloud_clear_radius", r)
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("cloud_clear_radius", r)


func _sync_cloud_params() -> void:
	if _ground_mat == null:
		return
	_ground_mat.set_shader_parameter("cloud_height", CLOUD_HEIGHT)
	_ground_mat.set_shader_parameter("cloud_cover", Palette.CLOUD_COVER)
	_ground_mat.set_shader_parameter("cloud_scale", Palette.CLOUD_SCALE)
	_ground_mat.set_shader_parameter("limb_color", Palette.ATMO_INNER)


func _shell(shell_name: String, mesh: ArrayMesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = shell_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.visible = false
	add_child(mi)
	return mi

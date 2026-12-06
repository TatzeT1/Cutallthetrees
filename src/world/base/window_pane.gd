class_name WindowPane
extends MeshInstance3D
## Fensterscheibe mit Aussicht (Basis-Räume): eine Fläche in der Wandöffnung, die per Shader
## (`window_view.gdshader`) ein Regenwald-Panorama nach Blickrichtung zeigt; die Bilder wechseln
## nach Tageszeit und Wetter ([WindowPanorama]). Alle Scheiben stehen in der Gruppe
## `base_window`; [method apply_all] verteilt die aktuellen Gewichte (zuletzt gemerkt, damit neu
## gebaute Räume sofort stimmen).

const GROUP: String = "base_window"
const DIR: String = "res://assets/textures/fenster/"
## Sichtfeld des Bildes (rad): 21:9-Bild, ca. 118 Grad breit.
const HFOV: float = 2.05
const SHADER: String = "res://src/world/shaders/window_view.gdshader"

static var last_weights: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.0])
static var last_brightness: float = 1.0
static var _shader: Shader = null
static var _glass: StandardMaterial3D = null
static var _textures: Array[Texture2D] = []

var _mat: ShaderMaterial = null


## Scheibe der Größe [param size] (m) bei [param center] (Welt), Blick des Raums [param inward]
## (Vektor in x/z, zeigt in den Raum) unter [param parent].
## [param clear]: klares Glas statt Panorama-Shader (die echte Aussicht [OutsideView] dahinter
## ist sichtbar); der Panorama-Shader bleibt als Rückfall, wenn die Aussicht fehlt.
static func build(
	parent: Node3D, center: Vector3, size: Vector2, inward: Vector2, clear: bool = false
) -> WindowPane:
	var p: WindowPane = WindowPane.new()
	p.name = "WindowPane"
	var q: QuadMesh = QuadMesh.new()
	q.size = size
	p.mesh = q
	p.position = center
	p.rotation.y = atan2(inward.x, inward.y)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if clear:
		p.material_override = _glass_material()
		p.add_to_group(GROUP)
		parent.add_child(p)
		return p
	p._mat = _make_material(atan2(-inward.x, -inward.y))
	p.material_override = p._mat
	p.add_to_group(GROUP)
	parent.add_child(p)
	p.apply(last_weights, last_brightness)
	return p


static func _glass_material() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(0.75, 0.88, 0.95, 0.07)
		_glass.roughness = 0.05
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Nach der Aussicht (Blend-Durchgang, Priorität -10) zeichnen.
		_glass.render_priority = 10
	return _glass


static func _make_material(out_yaw: float) -> ShaderMaterial:
	if _shader == null:
		_shader = load(SHADER) as Shader
		for f: String in WindowPanorama.FILES:
			_textures.append(load(DIR + f + ".png") as Texture2D)
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex_morning", _textures[WindowPanorama.MORNING])
	m.set_shader_parameter("tex_storm", _textures[WindowPanorama.STORM])
	m.set_shader_parameter("tex_evening", _textures[WindowPanorama.EVENING])
	m.set_shader_parameter("out_yaw", out_yaw)
	m.set_shader_parameter("hfov", HFOV)
	m.set_shader_parameter("vfov", HFOV * 821.0 / 1916.0)
	return m


## Neue Gewichte [Morgen, Gewitter, Abend] und Helligkeit auf alle Scheiben des Baums
## [param tree] anwenden und merken.
static func apply_all(tree: SceneTree, w: PackedFloat32Array, brightness: float) -> void:
	last_weights = w
	last_brightness = brightness
	tree.call_group(GROUP, "apply", w, brightness)
	tree.call_group(OutsideView.GROUP, "apply_weights", w, brightness)


func apply(w: PackedFloat32Array, brightness: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("weights", Vector3(w[0], w[1], w[2]))
	_mat.set_shader_parameter("brightness", brightness)


## Gewichte der Scheibe (Tests).
func weights() -> Vector3:
	return _mat.get_shader_parameter("weights") as Vector3 if _mat != null else Vector3.ZERO

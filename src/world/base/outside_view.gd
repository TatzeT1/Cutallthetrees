class_name OutsideView
extends Node3D
## Aussicht aus den Basis-Fenstern als Hybrid (User-Entscheidung 2026-12-06): echte Low-Poly-Bäume,
## Pflanzen und Lianen im Nahbereich (5-15 m hinter der Fensterwand) plus eine in Blender gerenderte
## 360-Grad-Regenwald-Kulisse als unendlich ferne Himmelskugel (`assets/textures/aussicht/`).
## Beim Vorbeilaufen entsteht so echte Parallaxe zwischen Nah und Fern, die Ferne wandert nur mit
## dem Blickwinkel.
##
## Einbau: Eine Instanz als Kind des Ankers `outside_anchor` hinter der Fensterwand. Der Anker liegt
## auf dem Boden an der Außenseite der Wand, seine -Z-Achse zeigt nach draußen (aus dem Fenster),
## seine X-Achse läuft entlang der Wand. [method attach] erledigt das in einem Aufruf.
## Stimmung: [method set_mood] (`morgen`, `gewitter`, `abend`).
## Leistung: je Baumart und Stufe ein MultiMesh, keine Schatten, Fern-Kronen mit 60 Dreiecken,
## die Kulisse ein einziges Mesh. Außerhalb von [member active_range_m] zur Kamera ist alles
## unsichtbar (kein Draw-Call); [method set_active] schaltet von Hand.

## Gruppe aller Aussichten ([method apply_weights] verteilt Tageszeit und Wetter).
const GROUP: String = "outside_view"
const MOODS: Array[StringName] = [&"morgen", &"gewitter", &"abend"]
const PANO_DIR: String = "res://assets/textures/aussicht/aussicht_%s.jpg"
## Tönung des Nah-Laubs je Stimmung (Faktor auf die Laubfarben; dunkel, blaugrün auf die Panoramen
## abgestimmt) und Dunstfarbe, zu der die Tönung mit der Tiefe überblendet (Luftperspektive).
const MOOD_TINT: Dictionary[StringName, Color] = {
	&"morgen": Color(0.5, 0.68, 0.68),
	&"gewitter": Color(0.3, 0.42, 0.52),
	&"abend": Color(0.6, 0.34, 0.32),
}
const MOOD_HAZE: Dictionary[StringName, Color] = {
	&"morgen": Color(0.85, 1.05, 1.3),
	&"gewitter": Color(0.6, 0.8, 0.95),
	&"abend": Color(1.0, 0.72, 0.85),
}
## Tiefe (m) hinter [member near_m], bis zu der der Dunst voll wirkt, und seine größte Stärke.
const HAZE_SPAN_M: float = 70.0
const HAZE_MAX: float = 0.6
## Nahbereich (User-Entscheidung 2026-12-06): nur ein Wiesen-/Grashang, der zur Ferne abfällt.
## Gras je Stimmung (Fuß/Spitze über Vertexfarben, Instanzfarbe = Stimmung und Dunst).
const GRASS_COLOR: Dictionary[StringName, Color] = {
	&"morgen": Color(0.22, 0.42, 0.26),
	&"gewitter": Color(0.14, 0.26, 0.27),
	&"abend": Color(0.34, 0.3, 0.2),
}
const GRASS_HAZE: Dictionary[StringName, Color] = {
	&"morgen": Color(0.68, 0.72, 0.62),
	&"gewitter": Color(0.42, 0.5, 0.52),
	&"abend": Color(0.62, 0.42, 0.42),
}
const FLOWER_COLORS: Array[Color] = [
	Color(0.95, 0.82, 0.3), Color(0.92, 0.5, 0.62), Color(0.96, 0.96, 0.9)
]
## Tiefe (m), bis zu der Gras wächst; der Hang selbst reicht bis [constant SLOPE_END_M].
const GRASS_DEPTH_M: float = 42.0
const SLOPE_END_M: float = 100.0
## Hang: Höhe an der Wand (unter der Brüstung), flaches Stück, danach Abfall bis zum Boden.
const SLOPE_START_Y: float = -0.6
const SLOPE_FLAT_M: float = 25.0
const SLOPE_FLAT_DROP: float = 0.05
const GRASS_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float wind = 0.14;
uniform float brightness = 1.0;
void vertex() {
	float h = clamp(VERTEX.y / 0.5, 0.0, 1.5);
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = sin(TIME * 1.7 + o.x * 0.9 + o.z * 0.6) + 0.5 * sin(TIME * 3.1 + o.z * 1.3);
	VERTEX.x += s * wind * h * h;
	VERTEX.z += s * wind * 0.5 * h * h;
}
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * brightness;
}
"""
## Variante B: Panoramen des Users (21:9) auf einem Zylinder-Segment vor der Blender-Kugel.
const USER_DIR: String = "res://assets/textures/fenster/blick_%s.png"
const GRAD_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 horizon : source_color = vec3(0.7, 0.7, 0.7);
uniform vec3 zenith : source_color = vec3(0.3, 0.4, 0.6);
uniform float brightness = 1.0;
varying vec3 dir;
void vertex() {
	vec3 wdir = mat3(MODEL_MATRIX) * VERTEX;
	dir = wdir;
	vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * wdir, 1.0);
	POSITION = vec4(clip.xy, 0.0, clip.w);
}
void fragment() {
	float t = clamp(normalize(dir).y * 1.6, 0.0, 1.0);
	ALBEDO = mix(horizon, zenith, t) * brightness;
	ALPHA = 1.0;
}
"""
const CYL_RADIUS: float = 150.0
const CYL_ARC_DEG: float = 160.0
const CYL_ASPECT: float = 1916.0 / 821.0
## Lage des Horizonts im Bild (Anteil von oben) und Höhe, auf der er über dem Anker liegt.
const CYL_HORIZON_V: float = 0.22
## Bildausschnitt (u): der Rahmenbaum links und der Baum rechts im User-Bild bleiben draussen.
const CYL_U0: float = 0.34
const CYL_U1: float = 0.90
const CYL_HORIZON_Y: float = 22.0
## Bogen je Anker: Der Ausschnitt wird gespiegelt gekachelt (Naht ohne Sprung), bis der Bogen den
## Blickwinkel aus dem Raum durch das Fensterband deckt. Betrachter bis `VIEW_NEAR_M` an der Wand
## und `VIEW_SIDE_M` seitlich neben dem Band angenommen; höchstens `CYL_MAX_SEGS` Stücke.
const VIEW_NEAR_M: float = 1.5
const VIEW_SIDE_M: float = 3.0
const CYL_MAX_SEGS: int = 3
## Auslauf (Grad) der äußersten Bogenenden.
const CYL_EDGE_FADE_DEG: float = 14.0
const CYL_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform float brightness = 1.0;
void fragment() {
	ALBEDO = texture(tex, UV).rgb * brightness;
	// Seitlicher Rand: Vertexalpha (nur die äußersten Enden des Bogens blenden aus).
	float a = COLOR.a;
	a *= smoothstep(0.0, 0.3, UV.y) * smoothstep(0.0, 0.12, 1.0 - UV.y);
	ALPHA = a;
}
"""
const MOOD_BRIGHTNESS: Dictionary[StringName, float] = {
	&"morgen": 1.0,
	&"gewitter": 1.0,
	&"abend": 1.0,
}
## Bäume im Nahbereich: Rollen (near/mid wie `tree_variants` der Karte) und Gewichte.
const TREE_ROLES: PackedStringArray = [
	"tree_canopy_a", "tree_canopy_b", "tree_blossom", "tree_palm", "tree_young", "tree_emergent"
]
const TREE_WEIGHTS: PackedFloat32Array = [1.0, 0.9, 0.6, 0.7, 0.9, 0.3]
## Unterwuchs (Rollen der Karte, Mesh in Metern: Höhe laut Karte).
const PLANT_ROLES: PackedStringArray = [
	"jungle_monstera", "jungle_heliconia", "jungle_banana", "jungle_monstera", "jungle_heliconia"
]
const LIANA_ROLE: String = "jungle_liana_curtain_14"
const LIANA_HANG_M: float = 14.19
## Höhe (über dem Anker), von der die Lianen herabhängen (über dem Fenstersturz).
const LIANA_TOP_Y: float = 4.3
const GIANT_ROLE: String = "jungle_kapok_giant_far"
## Bäume bis zu dieser Tiefe (m) zeigen das Nah-Modell, danach das Mittel-Modell.
const NEAR_LOD_M: float = 8.5
const FLOATS: int = 20
const SKY_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D pano : source_color, filter_linear_mipmap, repeat_enable;
uniform float brightness = 1.0;
varying vec3 dir;
void vertex() {
	// Wie ein unendlich fernes Bild: nur die Drehung zählt, die Tiefe liegt ganz hinten.
	vec3 wdir = mat3(MODEL_MATRIX) * VERTEX;
	dir = wdir;
	vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * wdir, 1.0);
	POSITION = vec4(clip.xy, 0.0, clip.w);
}
void fragment() {
	vec3 d = normalize(dir);
	// Bildmitte = -Z, rechts davon +X (Blender: +Y, +X).
	vec2 uv = vec2(0.5 + atan(d.x, -d.z) / TAU, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI);
	// Ableitungen ohne Sprung an der Naht (u springt von 1 nach 0).
	vec2 uv_s = vec2(fract(uv.x + 0.5), uv.y);
	ALBEDO = textureGrad(pano, uv, dFdx(uv_s), dFdy(uv_s)).rgb * brightness;
	ALPHA = 1.0;
}
"""

static var _tex_cache: Dictionary[StringName, Texture2D] = {}
static var _sky_shader: Shader = null

## Breite des Fensterbands (m) entlang der Wand; die Pflanzen verteilen sich darüber.
@export var width_m: float = 24.0
## Nahbereich: Tiefe hinter der Wand (m).
@export var near_m: float = 6.0
@export var far_m: float = 16.0
## Erster Abstand (m) der Fern-Kronen: dazwischen bleibt der Blick auf die Ferne frei.
@export var mid_from_m: float = 28.0
## Boden relativ zum Anker (negativ: tiefer; die Fenster liegen über dem Kronendach).
@export var ground_y: float = -15.0
## Hang: Höhe an der Wand, Länge und Gefälle des flachen Stücks (Anker-Raum). Ein hoher Anker
## (Balkon) stellt einen tiefen Start und kein flaches Stück ein: der Hang fällt gleich ab.
@export var slope_start_y: float = SLOPE_START_Y
@export var slope_flat_m: float = SLOPE_FLAT_M
@export var slope_flat_drop: float = SLOPE_FLAT_DROP
## Anzahl Büsche auf dem Hang (nur von oben sinnvoll sichtbar: Balkon).
@export var bush_count: int = 0
## Tiefe (m), bis zu der Gras wächst (danach nur der kahle Hang).
@export var grass_depth_m: float = GRASS_DEPTH_M
## Aufweitung des Hangs zur Seite je Meter Tiefe (Faktor; Gras 3/4 davon).
@export var slope_spread: float = 1.6
@export var seed_value: int = 4417
## Baumschicht (Rahmenbäume, niedrige Kronen, Lianen, Fern-Kronen): standardmäßig aus.
@export var with_trees: bool = false
## Entfernung zur Kamera (m), bis zu der die Aussicht sichtbar bleibt; 0 = immer.
@export var active_range_m: float = 80.0

## Wahr, wenn die Aussicht zu den Basis-Räumen gehört und Tageszeit/Wetter von dort übernimmt.
var attached_to_rooms: bool = false
var mood: StringName = &"morgen"
var sky: MeshInstance3D = null
## Variante B: Zylinder-Segment mit dem Panorama des Users (nur sichtbar bei Variante `b`).
var cylinder: MeshInstance3D = null
var variant: StringName = &"b"
var ground: MeshInstance3D = null
## Alle MultiMesh-Ebenen (Bäume, Unterwuchs, Lianen, Fern-Kronen).
var layers: Array[MultiMeshInstance3D] = []

var _built: bool = false
var _forced: int = -1
var _check_t: float = 0.0
var _sky_mat: ShaderMaterial = null
var _cyl_mat: ShaderMaterial = null
var _grad_mat: ShaderMaterial = null
var _grass_mat: ShaderMaterial = null
var _slope_mat: StandardMaterial3D = null
var _grass: Array[MultiMeshInstance3D] = []
var _grass_pos: Array[PackedVector3Array] = []
var _sky_cols: Dictionary[StringName, Array] = {}
## Je Ebene: Instanz-Transformationen und Grundtönung zum Neuschreiben bei Stimmungswechsel.
var _xforms: Array[Array] = []
var _bases: Array[PackedColorArray] = []


## Legt eine Aussicht unter [param anchor] an und stellt die Stimmung ein.
static func attach(
	anchor: Node3D, p_mood: StringName = &"morgen", p_width: float = 24.0, p_tune: Dictionary = {}
) -> OutsideView:
	var v: OutsideView = OutsideView.new()
	v.name = "OutsideView"
	v.width_m = p_width
	for k: Variant in p_tune:
		v.set(k as StringName, p_tune[k])
	anchor.add_child(v)
	v.set_mood(p_mood)
	return v


func _ready() -> void:
	add_to_group(GROUP)
	build()
	if attached_to_rooms:
		apply_weights(WindowPane.last_weights, WindowPane.last_brightness)


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = 0.3
	_apply_visibility()


## Baut Kulisse, Boden und Nah-Ebenen (einmal).
func build() -> void:
	if _built:
		return
	_built = true
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	_build_sky()
	_build_cylinder()
	_build_ground()
	_build_grass(rng)
	if with_trees:
		_build_trees(rng)
		_build_plants(rng)
		_build_lianas(rng)
		_build_mid_fill(rng)
	set_mood(mood)
	_apply_visibility()


## Stellt die Stimmung ein: Panorama und Tönung der Nah-Pflanzen. false bei unbekanntem Namen.
func set_mood(p_mood: StringName) -> bool:
	if not MOODS.has(p_mood):
		return false
	mood = p_mood
	if _sky_mat != null:
		if variant == &"a":
			_sky_mat.set_shader_parameter("pano", _texture(p_mood))
		_sky_mat.set_shader_parameter("brightness", MOOD_BRIGHTNESS[p_mood])
		_cyl_mat.set_shader_parameter("tex", _user_texture(p_mood))
		var cols: Array = _gradient_colors(p_mood)
		_grad_mat.set_shader_parameter("horizon", cols[0])
		_grad_mat.set_shader_parameter("zenith", cols[1])
		_retint_grass()
		_cyl_mat.set_shader_parameter("brightness", MOOD_BRIGHTNESS[p_mood])
		_retint()
	return true


## Übernimmt Tageszeit und Wetter wie die Fensterscheiben ([WindowPane.apply_all]): dominante
## Stimmung aus den Gewichten [Morgen, Gewitter, Abend] und deren Helligkeit.
func apply_weights(w: PackedFloat32Array, p_brightness: float) -> void:
	set_mood(MOODS[WindowPanorama.dominant(w)])
	set_brightness(p_brightness)


## Helligkeit der Kulisse (1 = wie gerendert), z. B. nach der Tageszeit des Spiels.
func set_brightness(f: float) -> void:
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])
		_cyl_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])
		_grad_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])
		_grass_mat.set_shader_parameter("brightness", f)


## Wählt die Fernschicht: `a` = Blender-Kugel allein, `b` = Panoramen des Users auf einem
## Zylinder-Segment (ca. 160 Grad) vor der Blender-Kugel (Himmel). false bei unbekanntem Namen.
func set_variant(p_variant: StringName) -> bool:
	if p_variant != &"a" and p_variant != &"b":
		return false
	variant = p_variant
	if p_variant == &"a" and _sky_mat != null:
		_sky_mat.set_shader_parameter("pano", _texture(mood))
	if cylinder != null:
		cylinder.visible = p_variant == &"b"
		# Variante B: nur ein einfacher Verlauf als Himmel, keine Berge der Blender-Kugel.
		sky.material_override = _grad_mat if p_variant == &"b" else _sky_mat
	return true


## Schaltet die Aussicht von Hand ein oder aus (hebt die Entfernungsprüfung auf).
func set_active(on: bool) -> void:
	_forced = 1 if on else 0
	_apply_visibility()


## Zurück zur Entfernungsprüfung.
func set_auto() -> void:
	_forced = -1
	_apply_visibility()


## Anzahl Bäume im Nahbereich (Instanzen aller Baum-Ebenen).
func tree_count() -> int:
	return _count_layers("Baum")


func plant_count() -> int:
	return _count_layers("Pflanze")


func liana_count() -> int:
	return _count_layers("Liane")


func mid_count() -> int:
	return _count_layers("Fern")


## Summe der Dreiecke aller Ebenen (Instanzen mal Mesh).
func triangle_count() -> int:
	var n: int = 0
	for mmi: MultiMeshInstance3D in layers:
		var mm: MultiMesh = mmi.multimesh
		n += mm.instance_count * AssetMeshes.triangle_count(mm.mesh)
	for g: MultiMeshInstance3D in _grass:
		n += g.multimesh.instance_count * AssetMeshes.triangle_count(g.multimesh.mesh)
	return n


## Anzahl Grasbüschel und Blüten.
func grass_count() -> int:
	var n: int = 0
	for g: MultiMeshInstance3D in _grass:
		n += g.multimesh.instance_count
	return n


## Höhe des Hangs (relativ zum Anker) in [param d] m Abstand von der Wand.
func slope_y(d: float) -> float:
	if d <= slope_flat_m:
		return slope_start_y - slope_flat_drop * d
	var flat_y: float = slope_start_y - slope_flat_drop * slope_flat_m
	return lerpf(
		flat_y, ground_y, clampf((d - slope_flat_m) / (SLOPE_END_M - slope_flat_m), 0.0, 1.0)
	)


## Transformation der Instanz [param k] der Ebene [param i] (Anker-Raum; Tests).
func instance_transform(i: int, k: int) -> Transform3D:
	return _xforms[i][k]


## Tönung der Instanz [param k] der Ebene [param i] samt Stimmung (Tests).
func instance_tint(i: int, k: int) -> Color:
	var m: Color = MOOD_TINT.get(mood, Color.WHITE)
	var depth: float = -(_xforms[i][k] as Transform3D).origin.z
	var t: float = clampf((depth - near_m) / HAZE_SPAN_M, 0.0, 1.0) * HAZE_MAX
	var hz: Color = MOOD_HAZE.get(mood, Color.WHITE)
	return m.lerp(hz, t)


func _count_layers(prefix: String) -> int:
	var n: int = 0
	for mmi: MultiMeshInstance3D in layers:
		if String(mmi.name).begins_with(prefix):
			n += mmi.multimesh.instance_count
	return n


func _apply_visibility() -> void:
	var on: bool = true
	if _forced >= 0:
		on = _forced == 1
	elif active_range_m > 0.0 and is_inside_tree():
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			on = cam.global_position.distance_to(global_position) <= active_range_m
	if visible != on:
		visible = on


func _user_texture(p_mood: StringName) -> Texture2D:
	return load(USER_DIR % String(p_mood)) as Texture2D


func _texture(p_mood: StringName) -> Texture2D:
	if not _tex_cache.has(p_mood):
		_tex_cache[p_mood] = load(PANO_DIR % String(p_mood)) as Texture2D
	return _tex_cache[p_mood]


# --- Kulisse und Boden ----------------------------------------------------------------------


func _build_sky() -> void:
	if _sky_shader == null:
		_sky_shader = Shader.new()
		_sky_shader.code = SKY_SHADER
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = _sky_shader
	# Im Blend-Durchgang ganz vorn, damit Variante B (Zylinder) darüber zeichnet.
	_sky_mat.render_priority = -10
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 50.0
	sphere.height = 100.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var grad_shader: Shader = Shader.new()
	grad_shader.code = GRAD_SHADER
	_grad_mat = ShaderMaterial.new()
	_grad_mat.shader = grad_shader
	_grad_mat.render_priority = -10
	sky = MeshInstance3D.new()
	sky.name = "Kulisse"
	sky.mesh = sphere
	sky.material_override = _grad_mat if variant == &"b" else _sky_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Die Kugel wird im Shader an die Kamera geheftet; ihr Kasten muss deshalb immer treffen.
	sky.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	add_child(sky)


## Anzahl der (gespiegelt gekachelten) Bildstücke des Zylinders für ein Fensterband der Breite
## [param width]: ungerade, damit ein Stück mittig vor dem Fenster liegt (1 oder 3).
static func cylinder_segments(width: float) -> int:
	var half_deg: float = rad_to_deg(atan((width * 0.5 + VIEW_SIDE_M) / VIEW_NEAR_M))
	var seg_deg: float = CYL_ARC_DEG * (CYL_U1 - CYL_U0)
	var need: int = ceili(2.0 * half_deg / seg_deg)
	if need % 2 == 0:
		need += 1
	return clampi(need, 1, CYL_MAX_SEGS)


## Gesamtbogen (Grad) des Zylinders für ein Fensterband der Breite [param width].
static func cylinder_arc_deg(width: float) -> float:
	return CYL_ARC_DEG * (CYL_U1 - CYL_U0) * float(cylinder_segments(width))


func _build_cylinder() -> void:
	var shader: Shader = Shader.new()
	shader.code = CYL_SHADER
	_cyl_mat = ShaderMaterial.new()
	_cyl_mat.shader = shader
	var seg_arc: float = deg_to_rad(CYL_ARC_DEG)
	var h: float = CYL_RADIUS * seg_arc / CYL_ASPECT
	seg_arc *= CYL_U1 - CYL_U0
	var pieces: int = cylinder_segments(width_m)
	var per: int = 48
	var total: float = seg_arc * float(pieces)
	var fade: float = deg_to_rad(CYL_EDGE_FADE_DEG)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_top: float = h * CYL_HORIZON_V
	var y_bot: float = -h * (1.0 - CYL_HORIZON_V)
	for pc: int in pieces:
		# Mittleres Stück normal, jedes Nachbarstück gespiegelt (Dreieckswelle in u).
		var flip: bool = absi(pc - (pieces >> 1)) % 2 == 1
		for i: int in per:
			var t0: float = float(i) / float(per)
			var t1: float = float(i + 1) / float(per)
			var a0: float = ((float(pc) + t0) / float(pieces) - 0.5) * total
			var a1: float = ((float(pc) + t1) / float(pieces) - 0.5) * total
			var u0: float = lerpf(CYL_U1, CYL_U0, t0) if flip else lerpf(CYL_U0, CYL_U1, t0)
			var u1: float = lerpf(CYL_U1, CYL_U0, t1) if flip else lerpf(CYL_U0, CYL_U1, t1)
			var f0: float = clampf((total * 0.5 - absf(a0)) / fade, 0.0, 1.0)
			var f1: float = clampf((total * 0.5 - absf(a1)) / fade, 0.0, 1.0)
			var x0: float = sin(a0) * CYL_RADIUS
			var z0: float = -cos(a0) * CYL_RADIUS
			var x1: float = sin(a1) * CYL_RADIUS
			var z1: float = -cos(a1) * CYL_RADIUS
			# Obere Kante bei v = 0, untere bei v = 1; der Horizont des Bildes liegt auf dem
			# Anker (Versatz über die Position).
			var uvs: Array[Vector2] = [
				Vector2(u0, 0.0),
				Vector2(u1, 0.0),
				Vector2(u1, 1.0),
				Vector2(u0, 0.0),
				Vector2(u1, 1.0),
				Vector2(u0, 1.0)
			]
			var ps: Array[Vector3] = [
				Vector3(x0, y_top, z0),
				Vector3(x1, y_top, z1),
				Vector3(x1, y_bot, z1),
				Vector3(x0, y_top, z0),
				Vector3(x1, y_bot, z1),
				Vector3(x0, y_bot, z0)
			]
			var fs: Array[float] = [f0, f1, f1, f0, f1, f0]
			for k: int in 6:
				st.set_color(Color(1.0, 1.0, 1.0, fs[k]))
				st.set_uv(uvs[k])
				st.add_vertex(ps[k])
	cylinder = MeshInstance3D.new()
	cylinder.name = "UserPanorama"
	cylinder.mesh = st.commit()
	cylinder.material_override = _cyl_mat
	cylinder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cylinder.position = Vector3(0.0, CYL_HORIZON_Y, 0.0)
	cylinder.visible = variant == &"b"
	add_child(cylinder)


func _build_ground() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ds: PackedFloat32Array = [0.3, 3.0, 8.0, 16.0, 25.0, 40.0, 60.0, 80.0, SLOPE_END_M]
	for i: int in ds.size() - 1:
		var d0: float = ds[i]
		var d1: float = ds[i + 1]
		var w0: float = width_m * 0.5 + d0 * slope_spread + 6.0
		var w1: float = width_m * 0.5 + d1 * slope_spread + 6.0
		var q: Array[Vector3] = [
			Vector3(-w0, slope_y(d0), -d0),
			Vector3(w0, slope_y(d0), -d0),
			Vector3(w1, slope_y(d1), -d1),
			Vector3(-w1, slope_y(d1), -d1)
		]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	_slope_mat = StandardMaterial3D.new()
	_slope_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slope_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground = MeshInstance3D.new()
	ground.name = "Hang"
	ground.mesh = st.commit()
	ground.material_override = _slope_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


## Grasbüschel (viele Klingen aus Dreiecken) und wenige Blüten auf dem Hang.
func _build_grass(rng: RandomNumberGenerator) -> void:
	_grass_mat = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = GRASS_SHADER
	_grass_mat.shader = shader
	var tuft_pos: PackedVector3Array = PackedVector3Array()
	var tuft_scale: PackedFloat32Array = PackedFloat32Array()
	var flower_pos: PackedVector3Array = PackedVector3Array()
	var n: int = roundi(width_m * 150.0 * minf(grass_depth_m / GRASS_DEPTH_M, 1.0))
	for i: int in n:
		# Dichter nah, aber bis in die Tiefe; die Fläche weitet sich mit dem Abstand.
		var d: float = 1.0 + pow(rng.randf(), 1.4) * (grass_depth_m - 1.0)
		var half: float = width_m * 0.5 + d * slope_spread * 0.75
		var pos: Vector3 = Vector3(rng.randf_range(-half, half), slope_y(d), -d)
		tuft_pos.append(pos)
		tuft_scale.append(rng.randf_range(0.8, 1.3) * (1.0 + d / 22.0))
		if rng.randf() < 0.045:
			flower_pos.append(pos)
	_add_grass_layer("Gras", _tuft_mesh(rng), tuft_pos, tuft_scale, rng)
	var fs: PackedFloat32Array = PackedFloat32Array()
	for i: int in flower_pos.size():
		fs.append(rng.randf_range(1.0, 1.5))
	_add_grass_layer("Bluete", _flower_mesh(), flower_pos, fs, rng)
	_build_bushes(rng)


## Büsche: flache, dunkle Kuppeln auf dem Hang (von oben, Balkon).
func _build_bushes(rng: RandomNumberGenerator) -> void:
	if bush_count <= 0:
		return
	var pos: PackedVector3Array = PackedVector3Array()
	var sc: PackedFloat32Array = PackedFloat32Array()
	for i: int in bush_count:
		var d: float = 6.0 + pow(rng.randf(), 1.2) * (grass_depth_m - 8.0)
		var half: float = width_m * 0.5 + d * 0.6
		var x: float = rng.randf_range(-half, half) * 0.8
		pos.append(Vector3(x, slope_y(d) - 0.1, -d))
		sc.append(rng.randf_range(0.5, 1.1) * (1.0 + d / 30.0))
	_add_grass_layer("Busch", _bush_mesh(rng), pos, sc, rng)


## Kuppel aus sieben Segmenten und zwei Ringen mit leicht ungleichen Radien.
func _bush_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 7
	var base: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i: int in segs:
		var a: float = float(i) / float(segs) * TAU
		var r: float = rng.randf_range(0.8, 1.1)
		base.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		mid.append(Vector3(cos(a) * r * 0.8, 0.45, sin(a) * r * 0.8))
	var top: Vector3 = Vector3(0.0, 0.8, 0.0)
	for i: int in segs:
		var j: int = (i + 1) % segs
		st.set_color(Color(0.5, 0.5, 0.5))
		st.add_vertex(base[i])
		st.add_vertex(base[j])
		st.set_color(Color(0.85, 0.85, 0.85))
		st.add_vertex(mid[j])
		st.set_color(Color(0.5, 0.5, 0.5))
		st.add_vertex(base[i])
		st.set_color(Color(0.85, 0.85, 0.85))
		st.add_vertex(mid[j])
		st.add_vertex(mid[i])
		st.add_vertex(mid[i])
		st.add_vertex(mid[j])
		st.set_color(Color(1.1, 1.1, 1.05))
		st.add_vertex(top)
	return st.commit()


func _add_grass_layer(
	layer_name: String,
	mesh: Mesh,
	pos: PackedVector3Array,
	scales: PackedFloat32Array,
	rng: RandomNumberGenerator
) -> void:
	if pos.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = pos.size()
	for i: int in pos.size():
		var sc: float = scales[i]
		var b: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		mm.set_instance_transform(i, Transform3D(b, pos[i]))
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = layer_name
	mmi.multimesh = mm
	mmi.material_override = _grass_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-120.0, -20.0, -110.0), Vector3(240.0, 25.0, 112.0))
	add_child(mmi)
	_grass.append(mmi)
	_grass_pos.append(pos)
	_retint_grass()


## Büschel aus sieben schmalen Dreiecken; Vertexfarbe dunkel am Fuß, hell an der Spitze.
func _tuft_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 7:
		var a: float = float(i) / 7.0 * TAU
		var r0: float = rng.randf_range(0.0, 0.12)
		var h: float = rng.randf_range(0.28, 0.5)
		var lean: float = rng.randf_range(0.04, 0.16)
		var c: Vector3 = Vector3(cos(a) * r0, 0.0, sin(a) * r0)
		var side: Vector3 = Vector3(-sin(a), 0.0, cos(a)) * 0.035
		var tip: Vector3 = c + Vector3(cos(a) * lean, h, sin(a) * lean)
		st.set_color(Color(0.55, 0.55, 0.55))
		st.add_vertex(c - side)
		st.add_vertex(c + side)
		st.set_color(Color(1.15, 1.15, 1.1))
		st.add_vertex(tip)
	return st.commit()


## Blüte: dünner Stiel (Dreieck) mit kleiner Pyramide darauf.
func _flower_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.45, 0.45, 0.45))
	st.add_vertex(Vector3(-0.012, 0.0, 0.0))
	st.add_vertex(Vector3(0.012, 0.0, 0.0))
	st.add_vertex(Vector3(0.0, 0.42, 0.0))
	st.set_color(Color(1.0, 1.0, 1.0))
	var top: Vector3 = Vector3(0.0, 0.5, 0.0)
	var ring: Array[Vector3] = [
		Vector3(0.055, 0.4, 0.0),
		Vector3(0.0, 0.4, 0.055),
		Vector3(-0.055, 0.4, 0.0),
		Vector3(0.0, 0.4, -0.055)
	]
	for k: int in 4:
		st.add_vertex(ring[k])
		st.add_vertex(ring[(k + 1) % 4])
		st.add_vertex(top)
	return st.commit()


## Instanzfarben des Grases: Stimmung, Luftperspektive nach Tiefe, Blüten bunt.
func _retint_grass() -> void:
	if _slope_mat == null:
		return
	var base: Color = GRASS_COLOR.get(mood, Color.WHITE)
	var haze: Color = GRASS_HAZE.get(mood, Color.WHITE)
	_slope_mat.albedo_color = base.darkened(0.35)
	for gi: int in _grass.size():
		var mm: MultiMesh = _grass[gi].multimesh
		var pos: PackedVector3Array = _grass_pos[gi]
		var is_flower: bool = String(_grass[gi].name) == "Bluete"
		var is_bush: bool = String(_grass[gi].name) == "Busch"
		for i: int in mm.instance_count:
			var t: float = clampf(-pos[i].z / grass_depth_m, 0.0, 1.0) * 0.6
			var c: Color = base.lerp(haze, t)
			if is_bush:
				c = base.darkened(0.3).lerp(haze, t)
			if is_flower:
				var fc: Color = FLOWER_COLORS[i % FLOWER_COLORS.size()]
				c = fc.lerp(haze, t).lerp(base, 0.25)
			mm.set_instance_color(i, c)


## Verlaufsfarben des Himmels (Variante B): oberer Rand des User-Panoramas, nach oben dunkler.
func _gradient_colors(p_mood: StringName) -> Array:
	if _sky_cols.has(p_mood):
		return _sky_cols[p_mood]
	var hor: Color = Color(0.7, 0.7, 0.75)
	var tex: Texture2D = _user_texture(p_mood)
	var img: Image = tex.get_image() if tex != null else null
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		# Oberer Bildrand im genutzten Ausschnitt: der Himmel setzt genau dessen Farbe fort,
		# deshalb keine Kante unter dem Verlauf (Morgen warm, Gewitter dunkelblau).
		var sum: Color = Color(0, 0, 0)
		var cnt: int = 0
		var x0: int = int(float(img.get_width()) * CYL_U0)
		var x1: int = int(float(img.get_width()) * CYL_U1)
		for y: int in 4:
			for x: int in range(x0, x1, 12):
				sum += img.get_pixel(x, y)
				cnt += 1
		hor = sum / float(maxi(cnt, 1))
	# Zenit: dieselbe Farbe, nur etwas dunkler (kein Wechsel ins Graue).
	var zen: Color = Color(hor.r * 0.8, hor.g * 0.8, hor.b * 0.82)
	var res: Array = [hor, zen]
	_sky_cols[p_mood] = res
	return res


# --- Nah-Ebenen -----------------------------------------------------------------------------


func _leaf_tints() -> Array[Color]:
	return AssetMap.shared().leaf_tints


## Neue Ebene aus [param mesh] mit den Instanzen [param xf] und Grundtönungen [param tints].
func _add_layer(
	layer_name: String, mesh: Mesh, xf: Array[Transform3D], tints: PackedColorArray
) -> void:
	if mesh == null or xf.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = layer_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Alles liegt in einem Kasten von höchstens 200 m; so verschwindet nichts durch zu kleine Kästen.
	mmi.custom_aabb = AABB(Vector3(-120.0, -10.0, -160.0), Vector3(240.0, 120.0, 170.0))
	add_child(mmi)
	var arr: Array = []
	for t: Transform3D in xf:
		arr.append(t)
	_xforms.append(arr)
	_bases.append(tints)
	layers.append(mmi)
	_write_layer(layers.size() - 1)


func _write_layer(i: int) -> void:
	var mm: MultiMesh = layers[i].multimesh
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(mm.instance_count * FLOATS)
	for k: int in mm.instance_count:
		var t: Transform3D = _xforms[i][k]
		ForestRenderer.put(buf, k * FLOATS, t.basis, t.origin, _bases[i][k])
		# Stimmung und Luftperspektive als Instanzfarbe (multipliziert die Baumfarben), die
		# Laubvariation bleibt in den Custom-Daten wie im Weltwald.
		var f: Color = instance_tint(i, k)
		buf[k * FLOATS + 12] = f.r
		buf[k * FLOATS + 13] = f.g
		buf[k * FLOATS + 14] = f.b
		buf[k * FLOATS + 19] = 0.0
	mm.buffer = buf


func _retint() -> void:
	for i: int in layers.size():
		_write_layer(i)


func _pick_tint(rng: RandomNumberGenerator) -> Color:
	var tints: Array[Color] = _leaf_tints()
	if tints.is_empty():
		return Color.WHITE
	# Dunkler und zum Blaugrün der Panoramen gezogen (ohne Lindgrün und Neon).
	var t: Color = tints[rng.randi() % tints.size()].darkened(0.3)
	return t.lerp(Color(0.1, 0.35, 0.3), 0.25)


## Rolle nach Gewicht aus [constant TREE_ROLES].
func _pick_kind(rng: RandomNumberGenerator) -> String:
	var x: float = rng.randf() * _sum(TREE_WEIGHTS)
	for i: int in TREE_ROLES.size():
		x -= TREE_WEIGHTS[i]
		if x <= 0.0:
			return TREE_ROLES[i]
	return TREE_ROLES[0]


## Nahbereich: 3 hohe Stämme als Rahmen (Kronen über der Fenstersturzhöhe, am Rand), dazu
## wenige niedrige Kronen unterhalb der Brüstung; die Mitte bleibt für die Ferne frei.
func _build_trees(rng: RandomNumberGenerator) -> void:
	var buckets: Dictionary[String, Array] = {}
	var tint_b: Dictionary[String, PackedColorArray] = {}
	var frame_x: PackedFloat32Array = [-0.46, 0.44, 0.2]
	var frame_d: PackedFloat32Array = [7.0, 9.0, 15.0]
	var frame_roles: PackedStringArray = ["tree_canopy_a", "tree_canopy_b", "tree_young"]
	for i: int in frame_x.size():
		var d: float = clampf(frame_d[i] + rng.randf_range(-0.5, 0.5), near_m, far_m)
		var role: String = frame_roles[i]
		var lod: String = role if d < NEAR_LOD_M else role + "_mid"
		# Kronenansatz bei etwa +6 m über dem Anker: Höhe 12 m mal Streckung ab dem Boden.
		var tall: float = (6.0 - ground_y) / 12.0 * rng.randf_range(0.95, 1.1)
		var w: float = 0.75 if role != "tree_young" else 0.7
		var xb: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, tall, w))
		var t: Transform3D = Transform3D(xb, Vector3(frame_x[i] * width_m, ground_y, -d))
		_bucket(buckets, tint_b, lod, t, _pick_tint(rng))
	var low_roles: PackedStringArray = ["tree_canopy_a", "tree_canopy_b", "tree_blossom"]
	var n_low: int = maxi(4, roundi(width_m * 0.4))
	for i: int in n_low:
		var role: String = low_roles[rng.randi() % low_roles.size()]
		var d: float = rng.randf_range(near_m + 1.0, far_m)
		var lod: String = role if d < NEAR_LOD_M else role + "_mid"
		# Kronenoberkante etwa 1-4 m unter der Brüstung.
		var top: float = rng.randf_range(-4.5, -1.5)
		var sy: float = (top - ground_y) / 12.0
		var xb: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sy, sy, sy))
		var x: float = rng.randf_range(-0.5, 0.5) * width_m
		_bucket(buckets, tint_b, lod, Transform3D(xb, Vector3(x, ground_y, -d)), _pick_tint(rng))
	for lod: String in buckets:
		var list: Array[Transform3D] = []
		list.assign(buckets[lod])
		_add_layer("Baum_" + lod, AssetMeshes.mesh_for(lod), list, tint_b[lod])


func _bucket(
	buckets: Dictionary[String, Array],
	tint_b: Dictionary[String, PackedColorArray],
	key: String,
	t: Transform3D,
	tint: Color
) -> void:
	if not buckets.has(key):
		buckets[key] = []
		tint_b[key] = PackedColorArray()
	buckets[key].append(t)
	tint_b[key].append(tint)


func _build_plants(rng: RandomNumberGenerator) -> void:
	var per_role: Dictionary[String, Array] = {}
	var tint_b: Dictionary[String, PackedColorArray] = {}
	var n: int = roundi(width_m * 0.4)
	for i: int in n:
		var role: String = PLANT_ROLES[rng.randi() % PLANT_ROLES.size()]
		var x: float = rng.randf_range(-width_m * 0.5, width_m * 0.5)
		var d: float = rng.randf_range(near_m * 0.55, far_m * 0.9)
		var s: float = rng.randf_range(0.8, 1.5)
		var t: Transform3D = Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y, -d)
		)
		if not per_role.has(role):
			per_role[role] = []
			tint_b[role] = PackedColorArray()
		per_role[role].append(t)
		tint_b[role].append(Color.WHITE)
	for role: String in per_role:
		var list: Array[Transform3D] = []
		list.assign(per_role[role])
		_add_layer("Pflanze_" + role, AssetMeshes.mesh_for(role), list, tint_b[role])


func _build_lianas(rng: RandomNumberGenerator) -> void:
	var list: Array[Transform3D] = []
	var tints: PackedColorArray = PackedColorArray()
	var n: int = maxi(3, roundi(width_m / 6.0))
	for i: int in n:
		var x: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(n) * width_m - width_m * 0.5
		var d: float = rng.randf_range(near_m * 0.55, near_m * 0.95)
		var s: float = rng.randf_range(0.45, 0.8)
		# Die Vorhänge hängen von über dem Fenstersturz herab, vor den Kronen.
		var y: float = LIANA_TOP_Y - LIANA_HANG_M * s
		list.append(
			Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, y, -d)
			)
		)
		tints.append(_pick_tint(rng))
	_add_layer("Liane_" + LIANA_ROLE, AssetMeshes.mesh_for(LIANA_ROLE), list, tints)


## Fern-Kronen (60 Dreiecke) zwischen Nahbereich und Kulisse, dazu ein ferner Riesenbaum.
func _build_mid_fill(rng: RandomNumberGenerator) -> void:
	var buckets: Dictionary[String, Array] = {}
	var tint_b: Dictionary[String, PackedColorArray] = {}
	var kinds: PackedStringArray = [
		"tree_canopy_a_far", "tree_canopy_b_far", "tree_blossom_far", "tree_palm_far"
	]
	var n: int = roundi(width_m * 1.4)
	for i: int in n:
		var d: float = rng.randf_range(mid_from_m, mid_from_m + 45.0)
		var spread: float = width_m * 0.5 + d * 1.1
		var x: float = rng.randf_range(-spread, spread)
		var s: float = rng.randf_range(0.45, 0.75)
		var kind: String = kinds[rng.randi() % kinds.size()]
		var t: Transform3D = Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 1.2, s)),
			Vector3(x, ground_y, -d)
		)
		if not buckets.has(kind):
			buckets[kind] = []
			tint_b[kind] = PackedColorArray()
		buckets[kind].append(t)
		tint_b[kind].append(_pick_tint(rng))
	for kind: String in buckets:
		var list: Array[Transform3D] = []
		list.assign(buckets[kind])
		_add_layer("Fern_" + kind, AssetMeshes.mesh_for(kind), list, tint_b[kind])
	var giants: Array[Transform3D] = []
	var gt: PackedColorArray = PackedColorArray()
	for g: Vector3 in [Vector3(width_m * 0.62, 0.0, -75.0)]:
		giants.append(
			Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.55),
				Vector3(g.x, ground_y, g.z)
			)
		)
		gt.append(_pick_tint(rng))
	_add_layer("Fern_" + GIANT_ROLE, AssetMeshes.mesh_for(GIANT_ROLE), giants, gt)


static func _sum(w: PackedFloat32Array) -> float:
	var t: float = 0.0
	for v: float in w:
		t += v
	return t

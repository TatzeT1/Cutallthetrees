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
## Variante B: Panoramen des Users (21:9) auf einem Zylinder-Segment vor der Blender-Kugel.
const USER_DIR: String = "res://assets/textures/fenster/blick_%s.png"
const CYL_RADIUS: float = 150.0
const CYL_ARC_DEG: float = 160.0
const CYL_ASPECT: float = 1916.0 / 821.0
## Lage des Horizonts im Bild (Anteil von oben) und Höhe, auf der er über dem Anker liegt.
const CYL_HORIZON_V: float = 0.22
const CYL_HORIZON_Y: float = -4.0
const CYL_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform float brightness = 1.0;
void fragment() {
	ALBEDO = texture(tex, UV).rgb * brightness;
	float a = smoothstep(0.0, 0.07, UV.x) * smoothstep(0.0, 0.07, 1.0 - UV.x);
	a *= smoothstep(0.0, 0.1, UV.y) * smoothstep(0.0, 0.12, 1.0 - UV.y);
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
@export var seed_value: int = 4417
## Entfernung zur Kamera (m), bis zu der die Aussicht sichtbar bleibt; 0 = immer.
@export var active_range_m: float = 80.0

var mood: StringName = &"morgen"
var sky: MeshInstance3D = null
## Variante B: Zylinder-Segment mit dem Panorama des Users (nur sichtbar bei Variante `b`).
var cylinder: MeshInstance3D = null
var variant: StringName = &"a"
var ground: MeshInstance3D = null
## Alle MultiMesh-Ebenen (Bäume, Unterwuchs, Lianen, Fern-Kronen).
var layers: Array[MultiMeshInstance3D] = []

var _built: bool = false
var _forced: int = -1
var _check_t: float = 0.0
var _sky_mat: ShaderMaterial = null
var _cyl_mat: ShaderMaterial = null
## Je Ebene: Instanz-Transformationen und Grundtönung zum Neuschreiben bei Stimmungswechsel.
var _xforms: Array[Array] = []
var _bases: Array[PackedColorArray] = []


## Legt eine Aussicht unter [param anchor] an und stellt die Stimmung ein.
static func attach(
	anchor: Node3D, p_mood: StringName = &"morgen", p_width: float = 24.0
) -> OutsideView:
	var v: OutsideView = OutsideView.new()
	v.name = "OutsideView"
	v.width_m = p_width
	anchor.add_child(v)
	v.set_mood(p_mood)
	return v


func _ready() -> void:
	build()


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
		_sky_mat.set_shader_parameter("pano", _texture(p_mood))
		_sky_mat.set_shader_parameter("brightness", MOOD_BRIGHTNESS[p_mood])
		_cyl_mat.set_shader_parameter("tex", _user_texture(p_mood))
		_cyl_mat.set_shader_parameter("brightness", MOOD_BRIGHTNESS[p_mood])
		_retint()
	return true


## Helligkeit der Kulisse (1 = wie gerendert), z. B. nach der Tageszeit des Spiels.
func set_brightness(f: float) -> void:
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])
		_cyl_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])


## Wählt die Fernschicht: `a` = Blender-Kugel allein, `b` = Panoramen des Users auf einem
## Zylinder-Segment (ca. 160 Grad) vor der Blender-Kugel (Himmel). false bei unbekanntem Namen.
func set_variant(p_variant: StringName) -> bool:
	if p_variant != &"a" and p_variant != &"b":
		return false
	variant = p_variant
	if cylinder != null:
		cylinder.visible = p_variant == &"b"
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
	return n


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
	sky = MeshInstance3D.new()
	sky.name = "Kulisse"
	sky.mesh = sphere
	sky.material_override = _sky_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Die Kugel wird im Shader an die Kamera geheftet; ihr Kasten muss deshalb immer treffen.
	sky.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	add_child(sky)


func _build_cylinder() -> void:
	var shader: Shader = Shader.new()
	shader.code = CYL_SHADER
	_cyl_mat = ShaderMaterial.new()
	_cyl_mat.shader = shader
	var arc: float = deg_to_rad(CYL_ARC_DEG)
	var h: float = CYL_RADIUS * arc / CYL_ASPECT
	var segs: int = 48
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_top: float = h * CYL_HORIZON_V
	var y_bot: float = -h * (1.0 - CYL_HORIZON_V)
	for i: int in segs:
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = (u0 - 0.5) * arc
		var a1: float = (u1 - 0.5) * arc
		var x0: float = sin(a0) * CYL_RADIUS
		var z0: float = -cos(a0) * CYL_RADIUS
		var x1: float = sin(a1) * CYL_RADIUS
		var z1: float = -cos(a1) * CYL_RADIUS
		# Obere Kante bei v = 0, untere bei v = 1; der Horizont des Bildes liegt auf dem Anker
		# (Versatz über die Position).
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
		for k: int in 6:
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
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(width_m * 2.4 + 60.0, 90.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.27, 0.11)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	ground = MeshInstance3D.new()
	ground.name = "Boden"
	ground.mesh = plane
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position = Vector3(0.0, ground_y - 0.05, -45.0)
	add_child(ground)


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

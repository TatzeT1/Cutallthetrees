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
## Tönung der Nah-Pflanzen je Stimmung (Faktor auf die Laubfarben).
const MOOD_TINT: Dictionary[StringName, Color] = {
	&"morgen": Color(1.0, 0.98, 0.82),
	&"gewitter": Color(0.5, 0.68, 0.78),
	&"abend": Color(0.9, 0.5, 0.4),
}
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
}
"""

static var _tex_cache: Dictionary[StringName, Texture2D] = {}
static var _sky_shader: Shader = null

## Breite des Fensterbands (m) entlang der Wand; die Pflanzen verteilen sich darüber.
@export var width_m: float = 24.0
## Nahbereich: Tiefe hinter der Wand (m).
@export var near_m: float = 5.0
@export var far_m: float = 15.0
## Boden relativ zum Anker (negativ: tiefer; die Fenster liegen über dem Kronendach).
@export var ground_y: float = -15.0
@export var seed_value: int = 4417
## Entfernung zur Kamera (m), bis zu der die Aussicht sichtbar bleibt; 0 = immer.
@export var active_range_m: float = 80.0

var mood: StringName = &"morgen"
var sky: MeshInstance3D = null
var ground: MeshInstance3D = null
## Alle MultiMesh-Ebenen (Bäume, Unterwuchs, Lianen, Fern-Kronen).
var layers: Array[MultiMeshInstance3D] = []

var _built: bool = false
var _forced: int = -1
var _check_t: float = 0.0
var _sky_mat: ShaderMaterial = null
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
		_retint()
	return true


## Helligkeit der Kulisse (1 = wie gerendert), z. B. nach der Tageszeit des Spiels.
func set_brightness(f: float) -> void:
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("brightness", f * MOOD_BRIGHTNESS[mood])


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
	var c: Color = _bases[i][k]
	return Color(c.r * m.r, c.g * m.g, c.b * m.b)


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


func _build_ground() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(width_m * 2.4 + 60.0, 60.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.27, 0.11)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	ground = MeshInstance3D.new()
	ground.name = "Boden"
	ground.mesh = plane
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position = Vector3(0.0, ground_y - 0.05, -32.0)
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
		ForestRenderer.put(buf, k * FLOATS, t.basis, t.origin, instance_tint(i, k))
		buf[k * FLOATS + 19] = 0.0
	mm.buffer = buf


func _retint() -> void:
	for i: int in layers.size():
		_write_layer(i)


func _pick_tint(rng: RandomNumberGenerator) -> Color:
	var tints: Array[Color] = _leaf_tints()
	if tints.is_empty():
		return Color.WHITE
	return tints[rng.randi() % tints.size()].darkened(0.06)


## Rolle nach Gewicht aus [constant TREE_ROLES].
func _pick_kind(rng: RandomNumberGenerator) -> String:
	var x: float = rng.randf() * _sum(TREE_WEIGHTS)
	for i: int in TREE_ROLES.size():
		x -= TREE_WEIGHTS[i]
		if x <= 0.0:
			return TREE_ROLES[i]
	return TREE_ROLES[0]


func _build_trees(rng: RandomNumberGenerator) -> void:
	var buckets: Dictionary[String, Array] = {}
	var tint_b: Dictionary[String, PackedColorArray] = {}
	var cell: float = 3.6
	var cols: int = maxi(1, roundi(width_m / cell))
	var rows: int = maxi(1, roundi((far_m - near_m) / cell))
	for r: int in rows:
		for c: int in cols:
			var x: float = (float(c) + 0.5 + rng.randf_range(-0.4, 0.4)) / float(cols) * width_m
			var d: float = (
				near_m
				+ (float(r) + 0.5 + rng.randf_range(-0.4, 0.4)) * ((far_m - near_m) / float(rows))
			)
			var kind: String = _pick_kind(rng)
			var lod: String = kind if d < NEAR_LOD_M else kind + "_mid"
			var s: float = rng.randf_range(0.3, 0.7)
			if kind == "tree_young":
				s = rng.randf_range(0.4, 0.65)
			elif kind == "tree_emergent":
				s = rng.randf_range(0.28, 0.4)
			var h_stretch: float = rng.randf_range(1.0, 1.25)
			var xb: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(s, s * h_stretch, s)
			)
			var t: Transform3D = Transform3D(xb, Vector3(x - width_m * 0.5, ground_y, -d))
			if not buckets.has(lod):
				buckets[lod] = []
				tint_b[lod] = PackedColorArray()
			buckets[lod].append(t)
			tint_b[lod].append(_pick_tint(rng))
	for lod: String in buckets:
		var list: Array[Transform3D] = []
		list.assign(buckets[lod])
		_add_layer("Baum_" + lod, AssetMeshes.mesh_for(lod), list, tint_b[lod])


func _build_plants(rng: RandomNumberGenerator) -> void:
	var per_role: Dictionary[String, Array] = {}
	var tint_b: Dictionary[String, PackedColorArray] = {}
	var n: int = roundi(width_m * 1.6)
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
	var n: int = maxi(2, roundi(width_m / 4.0))
	for i: int in n:
		var x: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(n) * width_m - width_m * 0.5
		var d: float = rng.randf_range(near_m * 0.8, far_m * 0.75)
		var s: float = rng.randf_range(0.55, 0.85)
		# Fuß des Vorhangs knapp über dem Boden: er hängt von den Kronen herab.
		var y: float = ground_y + 0.6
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
	var n: int = roundi(width_m * 3.0)
	for i: int in n:
		var d: float = rng.randf_range(far_m + 2.0, 55.0)
		var spread: float = width_m * 0.5 + d * 1.1
		var x: float = rng.randf_range(-spread, spread)
		var s: float = rng.randf_range(0.8, 1.25) * (1.0 + d / 120.0)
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
	for g: Vector3 in [Vector3(-width_m * 0.42, 0.0, -52.0), Vector3(width_m * 0.55, 0.0, -58.0)]:
		giants.append(
			Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.9),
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

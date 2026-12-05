class_name AssetMeshes
extends RefCounted
## Baut aus den Rollen der [AssetMap] Meshes für MultiMeshes (M3 Teil B): Die glTF-Szene
## wird instanziert (nicht in den Baum gehängt), alle MeshInstance3D werden mit ihrer
## Transformation eingesammelt und auf die Zielmaße der Rolle normiert (Höhe über dem
## Ursprung = height_m, Breite = width_m; der Ursprung bleibt am Fuß).
##
## - `textured`: Flächen und Materialien des Pakets bleiben. Materialien, deren Name mit
##   einem `recolor`-Präfix beginnt (Laub), bekommen den Laub-Shader [constant LEAF_SHADER]:
##   Textur nur als Helligkeit, Farbe = recolor-Farbe × Instanzfarbe (so passt das Laub zur
##   Regenwald-Palette, auch das rote Laub der Pakete). Rinde u. Ä. bleibt unverändert.
## - `baked`: alle Flächen zu **einer** verschmolzen (ein Draw-Call je MultiMesh), die
##   Materialfarben als Vertex-Farben, umgefärbt nach `recolor`. Flächen, die auf Weiß
##   umgefärbt werden, sind „tönbar“ (Vertex-Alpha 1) und nehmen die Instanzfarbe an.
##
## Die Instanzfarbe kommt aus INSTANCE_CUSTOM (MultiMesh.use_custom_data), damit Holz und
## Laub getrennt bleiben; Farben sind sRGB wie die Palette.
##
## Ergebnisse werden je Rolle zwischengespeichert.

## Wind (M3 Teil C): Die Krone wiegt sich mit der Höhe² (Fuß fest), Phase je Instanz aus
## der Weltposition, dazu ein feines Flattern. [code]sway[/code] = Auslenkung (m) an der
## Spitze bei Instanzgröße 1, [code]sway_height[/code] = normierte Modellhöhe. 0 = still
## (Stümpfe, Stämme, Baumgruppen-Kacheln). sway < 0 (Faultier, [code]hang[/code], M5.13): Körper
## unter dem Ast schaukelt sehr langsam als Pendel (Amplitude −sway m am Fuß, Periode ≈ 14 s).
## Stylized-AAA (2026-12-05): der Code liegt in `tree_wind.gdshaderinc` (Böen-Wellenfront durch den
## Wald und Farbvariation je Baum je nach globalem `gfx_quality`; Stufe 0 wie zuvor).
const WIND_CODE: String = """
#include "res://src/world/shaders/tree_wind.gdshaderinc"
"""

## Fall-Welle (M5.5 Teil 4, [FallWave]): je MultiMesh ein Wert `fall_param` (A, B, Stil,
## Einsinken) in einem eigenen Material ([method apply_fall]); INSTANCE_CUSTOM.a trägt den
## Listenplatz der Instanz. Nur in den Varianten mit `#define FALL_WAVE` (Bäume, Kacheln).
## Kein `instance uniform`: Der Compatibility-Renderer reserviert dafür je Instanz 16 Plätze
## eines Puffers mit 4.096 Plätzen – zu wenig für Hunderte Chunk-MultiMeshes. Fortschritt 0 = steht,
## 1 = liegt und ist weggeschrumpft. Kippen um den Stammfuß Richtung Modell-+X (Skalierung
## der Instanz herausgerechnet, damit ein gestreckter Baum in voller Länge fällt); Stil 1 =
## verkohlen (dunkel, knickt halb);
## Einsinken (w = 1) für Baumgruppen-Kacheln. Ohne gesetzte Werte (B = 0) wirkt nichts.
const FALL_CODE: String = """
varying float v_fall;
#ifdef FALL_WAVE
uniform vec4 fall_param = vec4(0.0);
global uniform vec4 crew_zone_0;
global uniform vec4 crew_zone_1;
global uniform vec4 crew_zone_2;
global uniform vec4 crew_zone_3;
float fall_near(vec4 z, vec3 p) {
	return z.z > 0.0 && distance(z.xy, p.xz) < z.z ? 1.0 : 0.0;
}
// Paket K3: Ein Einzelbaum kippt nie von selbst. Sobald die Welle seinen Rang erreicht, ist er
// weg (prog = 1, ohne Animation); fällt er im Sichtkreis einer Crew, hält ihn [CrewPending] als
// eigene Instanz, und eine Figur fällt ihn. Kacheln (w > 0.5) sinken wie bisher.
float fall_zone(float prog, vec3 p) {
	if (prog <= 0.0 || fall_param.w > 0.5) {
		return prog;
	}
	return 1.0;
}
float fall_progress(float v) {
	return fall_param.y > 0.0 ? clamp((fall_param.x - v) / fall_param.y, 0.0, 1.0) : 0.0;
}
vec3 fall_scale(mat4 model) {
	return max(vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz)), vec3(1e-4));
}
vec3 fall_vertex(vec3 v, float prog, mat4 model) {
	if (prog <= 0.0) {
		return v;
	}
	vec3 sc = fall_scale(model);
	if (fall_param.w > 0.5) {
		float k = 1.0 - 0.3 * prog;
		return vec3(v.x * k, v.y * (1.0 - prog) - prog * 2.0 / sc.y, v.z * k);
	}
	float t = clamp(prog / 0.7, 0.0, 1.0);
	float ang = 1.5708 * t * t * (fall_param.z > 0.5 ? 0.5 : 1.0);
	vec3 s = v * sc;
	float c = cos(ang);
	float sn = sin(ang);
	s = vec3(s.x * c + s.y * sn, -s.x * sn + s.y * c, s.z);
	return s / sc * (1.0 - smoothstep(0.82, 1.0, prog));
}
vec3 fall_normal(vec3 n, float prog) {
	if (prog <= 0.0 || fall_param.w > 0.5) {
		return n;
	}
	float t = clamp(prog / 0.7, 0.0, 1.0);
	float ang = 1.5708 * t * t * (fall_param.z > 0.5 ? 0.5 : 1.0);
	float c = cos(ang);
	float sn = sin(ang);
	return vec3(n.x * c + n.y * sn, -n.x * sn + n.y * c, n.z);
}
vec3 fall_color(vec3 col) {
	if (v_fall <= 0.0) {
		return col;
	}
	if (fall_param.z > 0.5) {
		return mix(col, vec3(0.2, 0.15, 0.13), smoothstep(0.0, 0.45, v_fall) * 0.85);
	}
	return col;
}
#else
float fall_zone(float prog, vec3 p) {
	return prog;
}
float fall_progress(float v) {
	return 0.0;
}
vec3 fall_vertex(vec3 v, float prog, mat4 model) {
	return v;
}
vec3 fall_normal(vec3 n, float prog) {
	return n;
}
vec3 fall_color(vec3 col) {
	return col;
}
#endif
"""

## Verschmolzene Meshes: Vertex-Farbe, tönbare Teile (Alpha 1) mal Instanzfarbe; Toon-Licht
## (M5, [code]toon_light.gdshaderinc[/code]).
const BAKED_SHADER: String = (
	"""
shader_type spatial;
render_mode specular_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/chase_cut.gdshaderinc"
varying vec3 v_tint;
// Stammfuß der eigenen Bäume (Paket Q, M3): 1 am Boden, 0 ab ~2,6 m (Weltmaß).
varying float v_base;
// Bezugsfarbe der Paletten-Tönung (M5.5b): tönbare Texel werden mit Instanzfarbe / tint_ref
// multipliziert; Paket-Modelle (weiß gebackenes Laub) behalten 1.
uniform vec3 tint_ref = vec3(1.0);
const float TINT_STRENGTH = 0.5;
#ifdef DIST_FADE
uniform float fade_begin = 55.0;
uniform float fade_end = 105.0;
#endif
#ifdef HIDE_RANGE
uniform int hide_from = 0;
uniform int hide_to = 0;
#endif
#ifdef ROT
// Verrottung (B5): INSTANCE_CUSTOM.a >= 0 = Rang der Front-Fällung, < 0 = −(Fällzeit + 1) s (Hand).
// rot_limits = Ränge unter denen morsch / zerfallen / weg; rot_age = dieselben Grenzen als Alter.
uniform vec3 rot_limits = vec3(-1.0);
uniform vec3 rot_age = vec3(240.0, 540.0, 720.0);
uniform float rot_now = 0.0;
varying float v_rot;
#endif
#ifdef GROW
// Plantage (B5): INSTANCE_CUSTOM.a = Pflanzzeit (s); grow_s = Ende Sämling / hiebsreif / voll.
uniform float grow_now = 0.0;
uniform vec3 grow_s = vec3(240.0, 720.0, 1200.0);
uniform float grow_max = 0.75;
#endif
#ifdef PLANT
// Nachwuchs (M5.5b Teil 3, [Concession]): INSTANCE_CUSTOM.a = Rang r; Alter = C − r − Verzögerung
// (modulo einer Rotation), Wuchs 0..1 über die Wuchsdauer.
uniform float plant_c = 0.0;
uniform float plant_pass = 1.0;
uniform float plant_delay = 0.0;
uniform float plant_growth = 1.0;
#endif
"""
	+ WIND_CODE
	+ FALL_CODE
	+ """
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
void vertex() {
#ifdef HIDE_RANGE
	if (INSTANCE_ID >= hide_from && INSTANCE_ID < hide_to) {
		VERTEX = vec3(0.0);
	}
#endif

#ifdef PLANT
	float pa = plant_c - INSTANCE_CUSTOM.a - plant_delay;
	float page = max(pa - floor(pa / plant_pass) * plant_pass, 0.0);
	VERTEX *= mix(0.12, 1.0, clamp(page / plant_growth, 0.0, 1.0));
#endif
	vec3 inst = INSTANCE_CUSTOM.rgb / max(tint_ref, vec3(0.05));
	// Paletten-Tönung nur halb so stark: die Palette trägt schon drei Grüntöne.
	inst = tint_ref == vec3(1.0) ? inst : mix(vec3(1.0), inst, TINT_STRENGTH);
	v_tint = mix(vec3(1.0), inst, COLOR.a);
	if (sway > 0.0) {
		// Bäume: leichte Farbvariation je Instanz (nur Tönung, Holz bleibt).
		float hy = clamp(VERTEX.y / sway_height, 0.0, 1.2);
		float crown = gfx_quality > 0.5 ? mix(0.84, 1.1, smoothstep(0.35, 0.95, hy)) : 1.0;
		vec3 var = tree_variation(MODEL_MATRIX[3].xyz) * crown;
		v_tint *= mix(vec3(1.0), var, COLOR.a);
	}
	// Brettwurzeln (Paket Q, M3): Die flachen Wurzelanläufe der eigenen Bäume lagen meist auf
	// der Schattenseite und wirkten als fast schwarze Keile. Am Stammfuß hellt die Rinde auf und
	// leuchtet etwas aus sich heraus (nur Holz, nur Modelle mit Paletten-Tönung).
	float wy = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	v_base = tint_ref == vec3(1.0) ? 0.0 : (1.0 - smoothstep(0.2, 2.6, wy)) * (1.0 - COLOR.a);
#ifdef GROW
	float ga = max(grow_now - INSTANCE_CUSTOM.a, 0.0);
	float gs = 1.0;
	if (ga < grow_s.x) {
		gs = mix(0.05, 0.12, ga / grow_s.x);
	} else if (ga < grow_s.y) {
		gs = mix(0.12, 0.55, (ga - grow_s.x) / (grow_s.y - grow_s.x));
	} else {
		gs = mix(0.55, 1.0, clamp((ga - grow_s.y) / (grow_s.z - grow_s.y), 0.0, 1.0));
	}
	VERTEX *= gs * grow_max;
	float fp = 0.0;
	v_fall = 0.0;
#elif defined(ROT)
	float ra = INSTANCE_CUSTOM.a;
	float stage = 0.0;
	if (ra >= 0.0) {
		stage = ra < rot_limits.z ? 3.0 : (ra < rot_limits.y ? 2.0 : (ra < rot_limits.x ? 1.0 : 0.0));
	} else {
		float age = rot_now + ra + 1.0;
		stage = age >= rot_age.z ? 3.0 : (age >= rot_age.y ? 2.0 : (age >= rot_age.x ? 1.0 : 0.0));
	}
	v_rot = stage;
	if (stage >= 2.5) {
		VERTEX = vec3(0.0);
	}
	if (stage > 1.5) {
		VERTEX.y -= 0.3 / max(length(MODEL_MATRIX[1].xyz), 0.01);
	}
	float fp = 0.0;
	v_fall = 0.0;
#else
	float fp = fall_zone(fall_progress(INSTANCE_CUSTOM.a), MODEL_MATRIX[3].xyz);
	v_fall = fp;
#endif
	VERTEX += wind_offset(VERTEX, MODEL_MATRIX) * (1.0 - fp);
	VERTEX = fall_vertex(VERTEX, fp, MODEL_MATRIX);
	NORMAL = fall_normal(NORMAL, fp);
}
void fragment() {
	if (chase_cut(VERTEX, INV_VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
#ifdef DIST_FADE
	// Weiches Ausblenden nach Abstand (Dither), statt ganze Chunks hart abzuschneiden.
	float fd = clamp((length(VERTEX) - fade_begin) / max(fade_end - fade_begin, 0.01), 0.0, 1.0);
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (fd > ign) {
		discard;
	}
#endif
	vec3 base_col = COLOR.rgb * v_tint;
#ifdef ROT
	// frisch hell, morsch grau, zerfällt bemoost
	if (v_rot < 0.5) {
		base_col = mix(base_col * 1.15, vec3(0.92, 0.74, 0.50), 0.4);
	} else if (v_rot < 1.5) {
		base_col = mix(base_col * 0.9, vec3(0.50, 0.44, 0.38), 0.45);
	} else {
		base_col = mix(base_col * 0.8, vec3(0.30, 0.44, 0.16), 0.55);
	}
#endif
	base_col = mix(base_col, min(base_col * 1.35 + vec3(0.04, 0.03, 0.02), vec3(1.0)), v_base * 0.7);
	ALBEDO = to_linear(fall_color(base_col));
	EMISSION = ALBEDO * 0.22 * v_base;
	ROUGHNESS = 0.92;
}
"""
)

## Laub mit Alpha-Maske: Textur liefert Form und Helligkeit, Farbe aus Palette/Instanz;
## Toon-Licht wie oben.
const LEAF_SHADER: String = (
	"""
shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Durchlicht (toon_light.gdshaderinc, TOON_TRANSLUCENT): Anteil, im Vertex-Shader gesetzt.
varying float v_trans;
#define TOON_TRANSLUCENT
#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/chase_cut.gdshaderinc"
uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float alpha_cut = 0.5;
uniform float mean_luma = 0.4;
varying vec3 v_tint;
varying vec3 v_var;
"""
	+ WIND_CODE
	+ FALL_CODE
	+ """
void vertex() {
	v_tint = INSTANCE_CUSTOM.rgb;
	v_trans = gfx_quality > 1.5 ? 0.9 : 0.0;
	v_var = vec3(1.0);
	if (gfx_quality > 0.5 && sway > 0.0) {
		// Farbvariation je Baum und Kronenschatten (unten dunkler, oben heller).
		float hy = clamp(VERTEX.y / sway_height, 0.0, 1.2);
		v_var = tree_variation(MODEL_MATRIX[3].xyz) * mix(0.8, 1.08, smoothstep(0.1, 0.9, hy));
	}
	float fp = fall_zone(fall_progress(INSTANCE_CUSTOM.a), MODEL_MATRIX[3].xyz);
	v_fall = fp;
	VERTEX += wind_offset(VERTEX, MODEL_MATRIX) * (1.0 - fp);
	VERTEX = fall_vertex(VERTEX, fp, MODEL_MATRIX);
	NORMAL = fall_normal(NORMAL, fp);
}
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
void fragment() {
	if (chase_cut(VERTEX, INV_VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec4 t = texture(leaf_texture, UV);
	float l = dot(t.rgb, vec3(0.3, 0.59, 0.11));
	float detail = clamp(mix(1.0, l / mean_luma, 0.75), 0.45, 1.5);
	ALBEDO = fall_color(to_linear(v_tint) * base_color.rgb * detail * v_var);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 0.9;
}
"""
)

## Rinde u. Ä. der Nah-Bäume (M5.5 Teil 4): Paket-Textur × Farbe mit Toon-Licht, dazu Wind und
## Fall-Welle wie beim Laub (sonst kippte nur die Krone).
const BARK_SHADER: String = (
	"""
shader_type spatial;
render_mode specular_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/chase_cut.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_tex = false;
"""
	+ WIND_CODE
	+ FALL_CODE
	+ """
void vertex() {
	float fp = fall_zone(fall_progress(INSTANCE_CUSTOM.a), MODEL_MATRIX[3].xyz);
	v_fall = fp;
	VERTEX += wind_offset(VERTEX, MODEL_MATRIX) * (1.0 - fp);
	VERTEX = fall_vertex(VERTEX, fp, MODEL_MATRIX);
	NORMAL = fall_normal(NORMAL, fp);
}
void fragment() {
	if (chase_cut(VERTEX, INV_VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = albedo.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = fall_color(c);
	ROUGHNESS = 0.9;
}
"""
)

## Szenen-Modelle (Tiere, Mechs, Maskottchen) mit Toon-Licht statt Lambert (M5 Teil B):
## Paket-Textur × Albedo-Farbe, Skinning bleibt (Vertex-Shader unverändert).
const SCENE_TOON_SHADER: String = """
shader_type spatial;
render_mode specular_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_tex = false;
void fragment() {
	vec3 c = albedo.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""

static var _cache: Dictionary[String, ArrayMesh] = {}
static var _toon_scene: Dictionary[int, ShaderMaterial] = {}
static var _materials: Dictionary[String, Material] = {}
static var _shaders: Dictionary[String, Shader] = {}
static var _images: Dictionary[String, Image] = {}


## Mesh einer Rolle (zwischengespeichert). null, wenn die Rolle fehlt oder leer ist.
static func mesh_for(role_name: String, map: AssetMap = null) -> ArrayMesh:
	var m: AssetMap = map if map != null else AssetMap.shared()
	var key: String = "%d:%s" % [m.get_instance_id(), role_name]
	if _cache.has(key):
		return _cache[key]
	var r: AssetMap.Role = m.role(role_name)
	if r == null:
		return null
	var ref: Color = m.tint_ref if r.tint == "palette" else Color.WHITE
	var mesh: ArrayMesh = build(r, is_wave_role(role_name), ref)
	_cache[key] = mesh
	return mesh


## Baut das Mesh einer Rolle neu (ohne Zwischenspeicher); [param wave]: mit Fall-Welle;
## [param tint_ref]: Bezugsfarbe der Paletten-Tönung (nur Rollen mit `tint: "palette"`).
static func build(r: AssetMap.Role, wave: bool = false, tint_ref: Color = Color.WHITE) -> ArrayMesh:
	var parts: Array[Dictionary] = collect(r.model)
	if parts.is_empty():
		return null
	if r.yaw_deg != 0.0:
		# Front nach −Z (Konzept 0c.4): Drehung vor dem Normieren einrechnen.
		var turn: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(r.yaw_deg)), Vector3.ZERO)
		for part: Dictionary in parts:
			part["xform"] = turn * (part["xform"] as Transform3D)
	var bounds: AABB = _bounds(parts)
	var top: float = maxf(bounds.end.y, 1e-4)
	var width: float = maxf(maxf(bounds.size.x, bounds.size.z), 1e-4)
	var s: Vector3 = Vector3(r.width_m / width, r.height_m / top, r.width_m / width)
	if r.mode == "textured":
		return _textured(parts, s, r.recolor, r.sway, r.height_m, wave)
	return _baked(parts, s, r, wave, tint_ref)


## Alle Flächen eines Modells: [{arrays, material, xform}] in Modellkoordinaten.
static func collect(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not ResourceLoader.exists(path):
		return out
	var res: Resource = load(path)
	var mesh_res: Mesh = res as Mesh
	if mesh_res != null:
		# OBJ-Dateien (Quaternius Farm) importiert Godot als Mesh statt als Szene.
		for s: int in mesh_res.get_surface_count():
			(
				out
				. append(
					{
						"arrays": mesh_res.surface_get_arrays(s),
						"material": mesh_res.surface_get_material(s),
						"xform": Transform3D.IDENTITY,
					}
				)
			)
		return out
	var packed: PackedScene = res as PackedScene
	if packed == null:
		return out
	var root: Node = packed.instantiate()
	_walk(root, Transform3D.IDENTITY, out)
	root.free()
	return out


## Ersetzt in allen MeshInstance3D unter [param root] die Paket-Materialien
## (StandardMaterial3D) durch Toon-Materialien mit derselben Textur und Farbe; je
## Ausgangsmaterial wird das Toon-Material einmal angelegt und geteilt.
static func toonify(root: Node) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var src: StandardMaterial3D = mi.get_active_material(s) as StandardMaterial3D
			# Glas (Alpha-Überblendung, Hero-Fahrzeuge) bleibt durchsichtig.
			if src != null and not is_glass(src):
				mi.set_surface_override_material(s, toon_scene_material(src))


## Glas (Alpha-Überblendung, auch mit Tiefen-Vorpass) – bleibt beim Toonify unverändert.
static func is_glass(src: BaseMaterial3D) -> bool:
	return (
		src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		or src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	)


## Toon-Material zu einem Paket-Material (zwischengespeichert).
static func toon_scene_material(src: StandardMaterial3D) -> ShaderMaterial:
	var key: int = src.get_instance_id()
	if not _toon_scene.has(key):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = _shader("scene_toon", SCENE_TOON_SHADER)
		mat.set_shader_parameter("albedo", src.albedo_color)
		mat.set_shader_parameter("use_tex", src.albedo_texture != null)
		if src.albedo_texture != null:
			mat.set_shader_parameter("albedo_tex", src.albedo_texture)
		mat.set_shader_parameter("toon_lit", 0.62)
		_toon_scene[key] = mat
	return _toon_scene[key]


## Dreiecke eines Meshes (alle Flächen).
static func triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total: int = 0
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var iv: Variant = arrays[Mesh.ARRAY_INDEX]
		var idx: PackedInt32Array = iv if iv is PackedInt32Array else PackedInt32Array()
		if idx.is_empty():
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			total += floori(v.size() / 3.0)
		else:
			total += floori(idx.size() / 3.0)
	return total


## Dreiecke aller Meshes einer Szene (auch für `scene`-Rollen).
static func scene_triangle_count(path: String) -> int:
	var total: int = 0
	for part: Dictionary in collect(path):
		var arrays: Array = part["arrays"]
		var iv: Variant = arrays[Mesh.ARRAY_INDEX]
		var idx: PackedInt32Array = iv if iv is PackedInt32Array else PackedInt32Array()
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		total += floori((idx.size() if not idx.is_empty() else v.size()) / 3.0)
	return total


## Gemeinsames Material für verschmolzene Meshes ([constant BAKED_SHADER]), je
## Wind-Einstellung eins ([param sway] m an der Spitze, [param height] Modellhöhe).
## [param wave] = true: Variante mit Fall-Welle (Bäume, Kacheln).
static func baked_material(
	sway: float = 0.0, height: float = 12.0, wave: bool = false, tint_ref: Color = Color.WHITE
) -> Material:
	var key: String = "baked:%.3f:%.3f:%s:%s" % [sway, height, wave, tint_ref.to_html(false)]
	if not _materials.has(key):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = (
			_shader("baked_wave", wave_code(BAKED_SHADER))
			if wave
			else _shader("baked", BAKED_SHADER)
		)
		mat.set_shader_parameter("sway", sway)
		mat.set_shader_parameter("sway_height", maxf(height, 0.01))
		mat.set_shader_parameter("tint_ref", Vector3(tint_ref.r, tint_ref.g, tint_ref.b))
		_materials[key] = mat
	return _materials[key]


## true für Paletten-Farben, die als Laub gelten (grün: Laub, Moos, Lianen) – tönbar bei
## Rollen mit `tint: "palette"` (M5.5b).
static func is_leaf_color(c: Color) -> bool:
	return c.g > c.r * 1.1 and c.g > c.b * 1.15


## true für rote und orange Blüten-Texel (Paket Q, N4): kräftig gesättigt, Farbton rot bis
## orange (Rinde ist ähnlich im Ton, aber matt).
static func is_bloom_color(c: Color) -> bool:
	return c.s > 0.5 and (c.h < 0.14 or c.h > 0.9) and c.v > 0.35


## Material für Stümpfe und liegende Stämme (Konzept 0c.8): wie [method baked_material],
## dazu Dither-Ausblenden zwischen [param fade_begin] und [param fade_end] m Abstand; mit
## [param hide_range] lassen sich die Instanzen hide_from … hide_to−1 ausblenden
## (abtransportierte Stämme). Jeder Aufruf liefert ein eigenes Material.
static func debris_material(fade_begin: float, fade_end: float, hide_range: bool) -> ShaderMaterial:
	var code: String = BAKED_SHADER.replace(
		"shader_type spatial;\n",
		"shader_type spatial;\n#define DIST_FADE\n" + ("#define HIDE_RANGE\n" if hide_range else "")
	)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader("baked_debris_hide" if hide_range else "baked_debris", code)
	mat.set_shader_parameter("sway", 0.0)
	mat.set_shader_parameter("sway_height", 1.0)
	mat.set_shader_parameter("fade_begin", fade_begin)
	mat.set_shader_parameter("fade_end", fade_end)
	return mat


## Stumpf-Material mit Verrottung ([code]ROT[/code], B5): wie [method debris_material], dazu
## Stufen aus den Uniforms `rot_limits`, `rot_age`, `rot_now`.
static func stump_rot_material(fade_begin: float, fade_end: float) -> ShaderMaterial:
	var code: String = BAKED_SHADER.replace(
		"shader_type spatial;\n", "shader_type spatial;\n#define DIST_FADE\n#define ROT\n"
	)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader("baked_stump_rot", code)
	mat.set_shader_parameter("sway", 0.0)
	mat.set_shader_parameter("sway_height", 1.0)
	mat.set_shader_parameter("fade_begin", fade_begin)
	mat.set_shader_parameter("fade_end", fade_end)
	return mat


## Material für die Nachwuchs-Schicht eines Chunks (M5.5b Teil 3): wie das verschmolzene Material
## der Rolle [param base] (Wind, Tönung), dazu Wuchs nach Alter und das Fenster hide_from …
## hide_to (frisch gerodet). Jeder Aufruf liefert ein eigenes Material.
static func plant_material(base: Material) -> ShaderMaterial:
	return _baked_variant(base, "#define HIDE_RANGE\n#define PLANT\n", "baked_plant")


## Plantagen-Material ([code]GROW[/code], B5): wie [method plant_material], Wuchs nach Alter.
static func grow_material(base: Material) -> ShaderMaterial:
	return _baked_variant(base, "#define GROW\n", "baked_grow")


static func _baked_variant(base: Material, defines: String, key: String) -> ShaderMaterial:
	var code: String = BAKED_SHADER.replace(
		"shader_type spatial;\n", "shader_type spatial;\n" + defines
	)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader(key, code)
	var src: ShaderMaterial = base as ShaderMaterial
	for param: String in ["sway", "sway_height", "tint_ref"]:
		if src != null and src.get_shader_parameter(param) != null:
			mat.set_shader_parameter(param, src.get_shader_parameter(param))
	return mat


## Laub-Material für eine Paket-Textur ([constant LEAF_SHADER]); [param sway] und
## [param height] wie bei [method baked_material].
static func leaf_material(
	texture: Texture2D,
	base: Color,
	alpha_cut: float = 0.5,
	sway: float = 0.0,
	height: float = 12.0,
	wave: bool = false
) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = (
		_shader("leaf_wave", wave_code(LEAF_SHADER)) if wave else _shader("leaf", LEAF_SHADER)
	)
	mat.set_shader_parameter("leaf_texture", texture)
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("alpha_cut", alpha_cut)
	mat.set_shader_parameter("mean_luma", _mean_luma(texture))
	mat.set_shader_parameter("sway", sway)
	mat.set_shader_parameter("sway_height", maxf(height, 0.01))
	return mat


## Gemeinsamer Toon-Shader der Szenen-Modelle ([constant SCENE_TOON_SHADER]), z. B. für
## umgefärbte Figuren der Belegschaft.
static func scene_toon_shader() -> Shader:
	return _shader("scene_toon", SCENE_TOON_SHADER)


## Rinden-Material ([constant BARK_SHADER]) zu einem Paket-Material, mit Wind wie das Laub.
static func bark_material(src: StandardMaterial3D, sway: float, height: float) -> ShaderMaterial:
	var key: String = "bark:%d:%.3f:%.3f" % [src.get_instance_id(), sway, height]
	if not _materials.has(key):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = _shader("bark", wave_code(BARK_SHADER))
		mat.set_shader_parameter("albedo", src.albedo_color)
		mat.set_shader_parameter("use_tex", src.albedo_texture != null)
		if src.albedo_texture != null:
			mat.set_shader_parameter("albedo_tex", src.albedo_texture)
		mat.set_shader_parameter("toon_lit", 0.62)
		mat.set_shader_parameter("sway", sway)
		mat.set_shader_parameter("sway_height", maxf(height, 0.01))
		_materials[key] = mat
	return _materials[key] as ShaderMaterial


## Setzt die Werte der Fall-Welle für [param inst] (MultiMesh mit Baum- bzw. Kachel-Mesh): Bei
## Bedarf bekommt die Instanz eine eigene Kopie des Materials (material_override), Nah-
## MultiMeshes mit mehreren Flächen eigene Flächen-Materialien ([method wave_mesh_copy]).
static func apply_fall(inst: MultiMeshInstance3D, param: Vector4) -> void:
	if inst.has_meta("fall_mats"):
		for m: ShaderMaterial in inst.get_meta("fall_mats") as Array:
			m.set_shader_parameter("fall_param", param)
		return
	var mat: ShaderMaterial = inst.material_override as ShaderMaterial
	if mat == null:
		if param.y <= 0.0 or inst.multimesh == null or inst.multimesh.mesh == null:
			return
		var base: ShaderMaterial = inst.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		if base == null:
			return
		mat = base.duplicate() as ShaderMaterial
		inst.material_override = mat
	mat.set_shader_parameter("fall_param", param)


## Kopie eines Baum-Meshes mit eigenen Flächen-Materialien für ein festes MultiMesh (Nah-
## Bäume: Rinde und Laub); [param inst] merkt sich die Materialien für [method apply_fall].
static func wave_mesh_copy(mesh: Mesh, inst: MultiMeshInstance3D) -> Mesh:
	if mesh == null:
		return null
	var copy: Mesh = mesh.duplicate() as Mesh
	var mats: Array = []
	for s: int in copy.get_surface_count():
		var src: ShaderMaterial = mesh.surface_get_material(s) as ShaderMaterial
		if src != null:
			var m: ShaderMaterial = src.duplicate() as ShaderMaterial
			(copy as ArrayMesh).surface_set_material(s, m)
			mats.append(m)
	inst.set_meta("fall_mats", mats)
	return copy


## Shader-Code mit eingeschalteter Fall-Welle ([constant FALL_CODE]).
static func wave_code(code: String) -> String:
	return code.replace("shader_type spatial;\n", "shader_type spatial;\n#define FALL_WAVE\n")


## true für Rollen mit Fall-Welle: Einzelbäume aller Stufen (Rollen „tree_…“).
static func is_wave_role(role_name: String) -> bool:
	return role_name.begins_with("tree_")


static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var sh: Shader = Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key]


## Mittlere Helligkeit der deckenden Texel (sRGB), damit die Palette die Farbe bestimmt.
static func _mean_luma(texture: Texture2D) -> float:
	if texture == null:
		return 0.4
	var img: Image = texture.get_image()
	if img == null:
		return 0.4
	if img.is_compressed():
		img = img.duplicate() as Image
		if img.decompress() != OK:
			return 0.4
	img = img.duplicate() as Image
	img.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	var sum: float = 0.0
	var n: int = 0
	for y: int in 32:
		for x: int in 32:
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.5:
				sum += 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
				n += 1
	return clampf(sum / n, 0.1, 1.0) if n > 0 else 0.4


static func _walk(node: Node, parent: Transform3D, out: Array[Dictionary]) -> void:
	var xform: Transform3D = parent
	var n3: Node3D = node as Node3D
	if n3 != null:
		xform = parent * n3.transform
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s: int in mi.mesh.get_surface_count():
			var am: ArrayMesh = mi.mesh as ArrayMesh
			if am != null and am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			out.append({"arrays": mi.mesh.surface_get_arrays(s), "material": mat, "xform": xform})
	for c: Node in node.get_children():
		_walk(c, xform, out)


static func _bounds(parts: Array[Dictionary]) -> AABB:
	var first: bool = true
	var box: AABB = AABB()
	for part: Dictionary in parts:
		var xf: Transform3D = part["xform"]
		var arrays: Array = part["arrays"]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var p: Vector3 = xf * v
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box


## Transformiert eine Fläche (Positionen, Normalen, Tangenten) in normierte Koordinaten.
static func _transform_arrays(arrays: Array, xf: Transform3D, s: Vector3) -> Array:
	var out: Array = arrays.duplicate()
	var full: Transform3D = Transform3D(Basis.from_scale(s), Vector3.ZERO) * xf
	var nbasis: Basis = full.basis.inverse().transposed()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nv: PackedVector3Array = PackedVector3Array()
	nv.resize(verts.size())
	for i: int in verts.size():
		nv[i] = full * verts[i]
	out[Mesh.ARRAY_VERTEX] = nv
	var normals: PackedVector3Array = _v3(arrays[Mesh.ARRAY_NORMAL])
	if not normals.is_empty():
		var nn: PackedVector3Array = PackedVector3Array()
		nn.resize(normals.size())
		for i: int in normals.size():
			nn[i] = (nbasis * normals[i]).normalized()
		out[Mesh.ARRAY_NORMAL] = nn
	var tv: Variant = arrays[Mesh.ARRAY_TANGENT]
	var tangents: PackedFloat32Array = tv if tv is PackedFloat32Array else PackedFloat32Array()
	if not tangents.is_empty():
		var nt: PackedFloat32Array = tangents.duplicate()
		for i: int in range(0, tangents.size(), 4):
			var t: Vector3 = full.basis * Vector3(tangents[i], tangents[i + 1], tangents[i + 2])
			t = t.normalized()
			nt[i] = t.x
			nt[i + 1] = t.y
			nt[i + 2] = t.z
		out[Mesh.ARRAY_TANGENT] = nt
	# Instanzfarben brauchen eine Vertex-Farbe (sonst wäre die Tönung undefiniert).
	var cv: Variant = arrays[Mesh.ARRAY_COLOR]
	var colors: PackedColorArray = cv if cv is PackedColorArray else PackedColorArray()
	if colors.size() != verts.size():
		var white: PackedColorArray = PackedColorArray()
		white.resize(verts.size())
		white.fill(Color.WHITE)
		out[Mesh.ARRAY_COLOR] = white
	# Knochen und Blendshapes werden für statische Instanzen nicht gebraucht.
	out[Mesh.ARRAY_BONES] = null
	out[Mesh.ARRAY_WEIGHTS] = null
	return out


static func _textured(
	parts: Array[Dictionary],
	s: Vector3,
	recolor: Dictionary[String, Color],
	sway: float,
	height: float,
	wave: bool = false
) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for part: Dictionary in parts:
		var src_arrays: Array = part["arrays"]
		var src_xf: Transform3D = part["xform"]
		var arrays: Array = _transform_arrays(src_arrays, src_xf, s)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var src: Material = part["material"]
		var surf: int = mesh.get_surface_count() - 1
		var sm: StandardMaterial3D = src as StandardMaterial3D
		var prefix: String = _match(src, recolor)
		if prefix != "" and sm != null:
			var cut: float = sm.alpha_scissor_threshold if sm.alpha_scissor_threshold > 0.0 else 0.5
			mesh.surface_set_material(
				surf, leaf_material(sm.albedo_texture, recolor[prefix], cut, sway, height, wave)
			)
		elif wave and sm != null:
			mesh.surface_set_material(surf, bark_material(sm, sway, height))
		else:
			mesh.surface_set_material(surf, src)
	return mesh


static func _baked(
	parts: Array[Dictionary], s: Vector3, r: AssetMap.Role, wave: bool, tint_ref: Color
) -> ArrayMesh:
	var recolor: Dictionary[String, Color] = r.recolor
	var by_palette: bool = r.tint == "palette"
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for part: Dictionary in parts:
		var src_arrays: Array = part["arrays"]
		var src_xf: Transform3D = part["xform"]
		var src_mat: Material = part["material"]
		var arrays: Array = _transform_arrays(src_arrays, src_xf, s)
		var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = _v3(arrays[Mesh.ARRAY_NORMAL])
		var piv: Variant = arrays[Mesh.ARRAY_INDEX]
		var pi: PackedInt32Array = piv if piv is PackedInt32Array else PackedInt32Array()
		var col: Color = _material_color(src_mat, recolor)
		# Weiß umgefärbte Flächen sind tönbar (Instanzfarbe), alle anderen nicht.
		var prefix: String = _match(src_mat, recolor)
		col.a = 1.0 if prefix != "" and recolor[prefix].is_equal_approx(Color.WHITE) else 0.0
		# Paletten-Texturen (Kenney colormap, Quaternius-Atlas): Farbe je Vertex aus der
		# Textur an seiner UV (M5), sofern kein recolor-Präfix greift.
		var tex_img: Image = _palette_image(src_mat) if prefix == "" else null
		var uvs: PackedVector2Array = _v2(src_arrays[Mesh.ARRAY_TEX_UV])
		var base: int = verts.size()
		verts.append_array(pv)
		if pn.size() == pv.size():
			normals.append_array(pn)
		else:
			for _i: int in pv.size():
				normals.append(Vector3.UP)
		if tex_img != null and uvs.size() == pv.size():
			for uv: Vector2 in uvs:
				var c: Color = sample_palette(tex_img, uv) * col
				c.a = 1.0 if by_palette and is_leaf_color(c) else col.a
				c = Color(c.r * r.shade, c.g * r.shade, c.b * r.shade, c.a)
				colors.append(_demossed(c, r))
		else:
			for _i: int in pv.size():
				colors.append(col)
		if pi.is_empty():
			for i: int in pv.size():
				idx.append(base + i)
		else:
			for i: int in pi:
				idx.append(base + i)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sway: float = -r.hang if r.hang > 0.0 else r.sway
	mesh.surface_set_material(0, baked_material(sway, r.height_m, wave, tint_ref))
	return mesh


## Moos-Texel ([member AssetMap.Role.demoss]) umfärben, übrige zur selben Farbe (ohne
## `demoss`: zu Weiß) ziehen ([member AssetMap.Role.lift]); die Helligkeit des Moos-Texels
## bleibt als Abstufung erhalten.
static func _demossed(c: Color, r: AssetMap.Role) -> Color:
	var out: Color = c
	if r.unbloom.a > 0.0 and is_bloom_color(c):
		# Paket Q (N4): Blüte wird Laub (tönbar wie die übrigen Laub-Texel).
		var lum: float = clampf(c.get_luminance() / 0.3, 0.8, 1.1)
		var leaf_a: float = 1.0 if r.tint == "palette" else c.a
		return Color(r.unbloom.r * lum, r.unbloom.g * lum, r.unbloom.b * lum, leaf_a)
	if r.demoss.a > 0.0 and is_leaf_color(c):
		var shade: float = clampf(c.get_luminance() / 0.45, 0.75, 1.15)
		out = Color(r.demoss.r * shade, r.demoss.g * shade, r.demoss.b * shade, c.a)
	elif r.lift > 0.0:
		var target: Color = Color.WHITE
		if r.demoss.a > 0.0:
			target = Color(r.demoss.r, r.demoss.g, r.demoss.b)
		out = Color(c.r, c.g, c.b).lerp(target, r.lift)
		out.a = c.a
	return out


## Farbe eines Paket-Materials an [param uv]: Paletten-Texel mal Albedo, ohne Textur die
## Albedo (für eigene Verschmelzungen, z. B. das Wasserfall-Set in [JungleWater]).
static func surface_color(mat: Material, uv: Vector2) -> Color:
	var sm: StandardMaterial3D = mat as StandardMaterial3D
	var col: Color = sm.albedo_color if sm != null else Color.WHITE
	var img: Image = _palette_image(mat)
	if img != null:
		col *= sample_palette(img, uv)
	col.a = 0.0
	return col


## Bild der Albedo-Textur eines Materials (dekomprimiert, zwischengespeichert); null ohne
## Textur.
static func _palette_image(mat: Material) -> Image:
	var sm: StandardMaterial3D = mat as StandardMaterial3D
	if sm == null or sm.albedo_texture == null:
		return null
	var key: String = str(sm.albedo_texture.get_rid().get_id())
	if sm.albedo_texture.resource_path != "":
		key = sm.albedo_texture.resource_path
	if _images.has(key):
		return _images[key]
	var img: Image = sm.albedo_texture.get_image()
	if img != null:
		img = img.duplicate() as Image
		if img.is_compressed() and img.decompress() != OK:
			img = null
	if img != null:
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
	_images[key] = img
	return img


## Farbe der Textur [param img] an [param uv] (nächster Texel, Kachelung wiederholt).
static func sample_palette(img: Image, uv: Vector2) -> Color:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var x: int = posmod(floori(uv.x * w), w)
	var y: int = posmod(floori(uv.y * h), h)
	var c: Color = img.get_pixel(x, y)
	c.a = 1.0
	return c


## Farbe einer Fläche: erster passender recolor-Präfix des Materialnamens, sonst die
## Albedo-Farbe des Materials.
static func _material_color(mat: Material, recolor: Dictionary[String, Color]) -> Color:
	var prefix: String = _match(mat, recolor)
	if prefix != "":
		return recolor[prefix]
	var sm: StandardMaterial3D = mat as StandardMaterial3D
	return sm.albedo_color if sm != null else Color.WHITE


## Erster recolor-Präfix, mit dem der Materialname beginnt ("" = keiner).
static func _match(mat: Material, recolor: Dictionary[String, Color]) -> String:
	var mat_name: String = mat.resource_name if mat != null else ""
	for prefix: String in recolor.keys():
		if mat_name.begins_with(prefix):
			return prefix
	return ""


static func _v3(v: Variant) -> PackedVector3Array:
	return v if v is PackedVector3Array else PackedVector3Array()


static func _v2(v: Variant) -> PackedVector2Array:
	return v if v is PackedVector2Array else PackedVector2Array()

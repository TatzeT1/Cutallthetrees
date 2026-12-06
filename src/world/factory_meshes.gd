class_name FactoryMeshes
extends RefCounted
## Meshes des Werk-Kits für die Werks-Ansicht (M5.7 Holzwirtschaft Teil 3): je Modell ein Mesh mit
## einer Fläche je Material (wenige Draw-Calls im MultiMesh), Toon-Materialien wie die übrigen
## eigenen Modelle, gespiegelte Kurvenbänder und ein Gummi-Material, dessen Textur im Shader
## läuft (9.6: „Scroll im Shader“). Alles wird einmal je Modell gebaut und geteilt.

const ROOT: String = "res://assets/models/"
## Vorsilbe der im Code gebauten Modelle (Etagentreppe, [FactoryStairsMesh]).
const PROC_PREFIX: String = "proc/"
## Gummi-Oberfläche der Bänder (eigene Textur `belt_rubber` im Werk-Kit).
const RUBBER_TAG: String = "belt_rubber"
const SCROLL_SHADER: String = """
shader_type spatial;
render_mode specular_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float scroll = 0.0;
void fragment() {
	ALBEDO = albedo.rgb * texture(albedo_tex, UV + vec2(0.0, TIME * scroll)).rgb;
	ROUGHNESS = 0.9;
}
"""

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _manifests: Dictionary[String, Dictionary] = {}
## Ausgangsmaterialien der Ersatz-Quader (die Toon-Materialien merken sich nur ihre ID).
static var _proxy_mats: Array[StandardMaterial3D] = []
static var _tris: Dictionary[int, int] = {}
static var _scroll_shader: Shader = null
static var _scroll_mats: Dictionary[String, ShaderMaterial] = {}
static var _glass_mats: Dictionary[int, StandardMaterial3D] = {}


## Pfad der Szene zu "ordner/id" (mit [param far] die `_far`-Variante).
static func path_of(model: String, far: bool = false) -> String:
	return ROOT + model + ("_far" if far else "") + ".glb"


## true, wenn das Modell (bzw. seine Fern-Variante) vorhanden ist.
static func exists(model: String, far: bool = false) -> bool:
	if model.begins_with(PROC_PREFIX):
		return not far
	return ResourceLoader.exists(path_of(model, far))


## Mesh zu "ordner/id"; [param variant]: "" normal, "far" Fern-Modell, "mirror" an x gespiegelt,
## "far_mirror" beides; [param scroll] ≠ 0 lässt das Band-Gummi laufen (m/s im UV-Raum).
## null, wenn das Modell fehlt.
static func mesh(model: String, variant: String = "", scroll: float = 0.0) -> ArrayMesh:
	var key: String = "%s|%s|%.2f" % [model, variant, scroll]
	if _meshes.has(key):
		return _meshes[key]
	var path: String = path_of(model, variant.begins_with("far"))
	var out: ArrayMesh = null
	if model.begins_with(PROC_PREFIX):
		out = FactoryStairsMesh.build() if model == PROC_PREFIX + "stairs_tall" else null
	elif ResourceLoader.exists(path):
		out = _merge(AssetMeshes.collect(path), variant.ends_with("mirror"), scroll)
	_meshes[key] = out
	return out


## Ersatz für ferne Lose (M5.7 Teil 3, 9.6): ein Quader in der Größe des Modells, gefärbt mit
## der mittleren Farbe seiner Palette (12 Dreiecke statt bis zu 2.268 bei `lot_rank5`).
static func proxy(model: String) -> ArrayMesh:
	var key: String = "%s|proxy" % model
	if _meshes.has(key):
		return _meshes[key]
	var full: ArrayMesh = mesh(model)
	var out: ArrayMesh = null
	if full != null:
		var box: AABB = full.get_aabb()
		var cube: BoxMesh = BoxMesh.new()
		cube.size = box.size
		var arrays: Array = cube.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in verts.size():
			verts[i] += box.get_center()
		arrays[Mesh.ARRAY_VERTEX] = verts
		out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = _mean_color(path_of(model))
		out.surface_set_material(0, AssetMeshes.toon_scene_material(mat))
		_proxy_mats.append(mat)
	_meshes[key] = out
	return out


## Mittlere Farbe aller Ecken eines Modells (Palette an den UV-Koordinaten).
static func _mean_color(path: String) -> Color:
	var sum: Color = Color(0, 0, 0, 0)
	var n: int = 0
	for part: Dictionary in AssetMeshes.collect(path):
		var mat: Material = part["material"]
		var img: Image = AssetMeshes._palette_image(mat)
		var arrays: Array = part["arrays"]
		var uv: PackedVector2Array = PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uv = arrays[Mesh.ARRAY_TEX_UV]
		var std: StandardMaterial3D = mat as StandardMaterial3D
		var base: Color = std.albedo_color if std != null else Color.WHITE
		var step: int = maxi(int(uv.size() / 64.0), 1)
		for i: int in range(0, uv.size(), step):
			var c: Color = AssetMeshes.sample_palette(img, uv[i]) if img != null else Color.WHITE
			sum += c * base
			n += 1
	return Color(sum.r / n, sum.g / n, sum.b / n) if n > 0 else Color(0.6, 0.5, 0.4)


## Empties eines Modells aus `manifest.json` in Godot-Koordinaten (Blender x, z, −y).
static func empties(model: String) -> Dictionary[String, Vector3]:
	var out: Dictionary[String, Vector3] = {}
	var dir: String = model.get_base_dir()
	if not _manifests.has(dir):
		var f: FileAccess = FileAccess.open(ROOT + dir + "/manifest.json", FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_manifests[dir] = parsed if parsed is Dictionary else {}
	var models: Variant = _manifests[dir].get("models", {})
	if not models is Dictionary:
		return out
	var entry: Variant = (models as Dictionary).get(model.get_file(), {})
	if not entry is Dictionary:
		return out
	var raw: Variant = (entry as Dictionary).get("empties", {})
	if not raw is Dictionary:
		return out
	for k: Variant in raw as Dictionary:
		var v: Variant = (raw as Dictionary)[k]
		if v is Array and (v as Array).size() == 3:
			var a: Array = v
			var bx: float = a[0]
			var by: float = a[1]
			var bz: float = a[2]
			out[str(k)] = Vector3(bx, bz, -by)
	return out


## Dreiecke eines Meshes (Benchmark-Zählung unter dem Dummy-Renderer).
static func triangles(m: Mesh) -> int:
	if m == null:
		return 0
	var id: int = m.get_instance_id()
	if not _tris.has(id):
		_tris[id] = AssetMeshes.triangle_count(m)
	return _tris[id]


## Fasst alle Teile mit gleichem Material zu einer Fläche zusammen.
static func _merge(parts: Array[Dictionary], mirror: bool, scroll: float) -> ArrayMesh:
	if parts.is_empty():
		return null
	var groups: Dictionary[int, SurfaceTool] = {}
	var mats: Dictionary[int, Material] = {}
	var flip: Transform3D = Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3.ZERO)
	for part: Dictionary in parts:
		var mat: Material = part["material"]
		var key: int = mat.get_instance_id() if mat != null else 0
		if not groups.has(key):
			var st: SurfaceTool = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = st
			mats[key] = mat
		var tmp: ArrayMesh = ArrayMesh.new()
		var arrays: Array = (part["arrays"] as Array).duplicate()
		arrays[Mesh.ARRAY_TANGENT] = null
		tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var xf: Transform3D = part["xform"]
		groups[key].append_from(tmp, 0, flip * xf if mirror else xf)
	var out: ArrayMesh = ArrayMesh.new()
	for key: int in groups:
		var st: SurfaceTool = groups[key]
		var arr: Array = st.commit_to_arrays()
		if mirror:
			_flip_winding(arr)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, _material(mats[key], scroll))
	return out


## Spiegeln dreht den Umlaufsinn: Indizes je Dreieck tauschen.
static func _flip_winding(arr: Array) -> void:
	var idx: PackedInt32Array = PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i: int in v.size():
			idx.append(i)
	for t: int in range(0, idx.size() - 2, 3):
		var a: int = idx[t + 1]
		idx[t + 1] = idx[t + 2]
		idx[t + 2] = a
	arr[Mesh.ARRAY_INDEX] = idx


static func _material(src: Material, scroll: float) -> Material:
	var std: StandardMaterial3D = src as StandardMaterial3D
	if std == null:
		return src
	# Glas (Alpha-Überblendung, z. B. Basis-Fassade) bleibt durchsichtig statt Toon-Fläche.
	if AssetMeshes.is_glass(std):
		return _glass_material(std)
	var tex: Texture2D = std.albedo_texture
	if scroll != 0.0 and tex != null and tex.resource_path.contains(RUBBER_TAG):
		var key: String = "%s|%.2f" % [tex.resource_path, scroll]
		if not _scroll_mats.has(key):
			if _scroll_shader == null:
				_scroll_shader = Shader.new()
				_scroll_shader.code = SCROLL_SHADER
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = _scroll_shader
			mat.set_shader_parameter("albedo", std.albedo_color)
			mat.set_shader_parameter("albedo_tex", tex)
			mat.set_shader_parameter("scroll", scroll)
			mat.set_shader_parameter("toon_lit", 0.62)
			_scroll_mats[key] = mat
		return _scroll_mats[key]
	return AssetMeshes.toon_scene_material(std)


## Durchsichtiges Glas aus dem Paket-Material [param src]: leichte Tönung, glatt (Spiegelung der
## Umgebung), Alpha-Überblendung ohne Tiefenschreiben (keine Sortierfehler im MultiMesh).
static func _glass_material(src: StandardMaterial3D) -> StandardMaterial3D:
	var key: int = src.get_instance_id()
	if _glass_mats.has(key):
		return _glass_mats[key]
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var c: Color = src.albedo_color
	mat.albedo_color = Color(c.r, c.g, c.b, clampf(c.a, 0.18, 0.4))
	mat.roughness = 0.08
	mat.metallic = 0.0
	mat.metallic_specular = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass_mats[key] = mat
	return mat


## Mittlere Farbe des Modells "ordner/id" (Ersatz-Quader, Füllstand); grau, wenn es fehlt.
static func color_of(model: String) -> Color:
	if model.begins_with(PROC_PREFIX):
		return Color(0.6, 0.6, 0.55)
	if not exists(model):
		return Color(0.6, 0.55, 0.5)
	return _mean_color(path_of(model))


## Ersatz-Quader für ein fehlendes Modell (Blender-Liste 14): [param size] (m, x/y/z) mit dem
## Ursprung unten mittig, Toon-Material in [param color]. Wird je Schlüssel einmal gebaut.
static func placeholder(key: String, size: Vector3, color: Color) -> ArrayMesh:
	var k: String = "%s|placeholder" % key
	if _meshes.has(k):
		return _meshes[k]
	var cube: BoxMesh = BoxMesh.new()
	cube.size = size
	var arrays: Array = cube.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in verts.size():
		verts[i] += Vector3(0.0, size.y * 0.5, 0.0)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	out.surface_set_material(0, AssetMeshes.toon_scene_material(mat))
	_proxy_mats.append(mat)
	_meshes[k] = out
	return out

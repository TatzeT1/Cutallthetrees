class_name BuildingMesh
extends RefCounted
## Begehbare Gebäude des Interior-Kits sparsam zeichnen (Playtest-Runde 2, Paket W1).
##
## Die `_open`-Modelle bestehen aus 10–80 Einzelteilen (Hülle, Möbel, Lampen); als Szene
## instanziert wären das je Gebäude so viele Draw-Calls. [method instantiate] verschmilzt alle
## statischen Teile je Material zu einem Mesh (Nah, bis [constant NEAR_END] m) und legt das
## `_far`-Modell als zweites Mesh dahinter (Fern). Teile mit eigener Animation (Hallentor) bleiben
## als Knoten erhalten, damit der [AnimationPlayer] sie bewegt. Leuchtende Flächen (Lampen,
## Material mit Emission) bekommen ein Toon-Material mit Eigenleuchten; dazu setzt
## [method add_lights] kleine Punktlichter in die Innenräume, die nur in der Nähe brennen.

## Nah-Modell bis hier (m), danach das Fern-Modell.
const NEAR_END: float = 110.0
## Lampen: Reichweite (m), Stärke, Farbe und ab welcher Entfernung (m) sie ausgeblendet werden.
const LAMP_RANGE: float = 5.5
const LAMP_ENERGY: float = 0.14
const LAMP_COLOR: Color = Color(1.0, 0.8, 0.55)
const LAMP_FADE_BEGIN: float = 28.0
const LAMP_FADE_LENGTH: float = 8.0
## Toon-Shader der Gebäude: wie [constant AssetMeshes.SCENE_TOON_SHADER], aber beidseitig (die
## Dächer des Kits sind innen offen: von unten sähe man sonst durch die Decke in den Himmel) und
## mit optionalem Eigenleuchten (Lampen).
const SHADER: String = """
shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_tex = false;
uniform float emit = 0.0;
// Nachts und im Gewitter leuchten die Fenster stärker (SkyView).
global uniform float sky_lamp;
// Innenraum (Modell-Achsen): dort fällt weniger Himmelslicht ein (sonst wirken die hellen
// Wände milchig); Größe 0 = aus.
uniform vec3 inner_min = vec3(0.0);
uniform vec3 inner_max = vec3(0.0);
uniform float inner_ao = 0.5;
varying vec3 model_pos;
varying vec3 model_nrm;
void vertex() {
	model_pos = VERTEX;
	model_nrm = NORMAL;
}
void fragment() {
	vec3 c = albedo.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	if (all(greaterThan(model_pos, inner_min)) && all(lessThan(model_pos, inner_max))) {
		AO = inner_ao;
		// Innen fällt kaum Sonne ein: Decke, Quer- und Längswände leicht abgestuft, damit Kanten
		// zwischen gleich hellen Flächen lesbar bleiben (Seite zum Betrachter: FRONT_FACING).
		vec3 n = normalize(model_nrm) * (FRONT_FACING ? 1.0 : -1.0);
		float f = n.y < -0.5 ? 0.74 : (abs(n.x) > abs(n.z) ? 0.88 : 0.97);
		c *= n.y > 0.5 ? 1.0 : f;
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
	EMISSION = c * emit * (1.0 + sky_lamp * 1.8);
}
"""
## Eigenleuchten der Lampen-Flächen (Anteil der Grundfarbe).
const EMIT: float = 0.55

## Paket W3 (Befund beim Blick vom Turm): Die Dach-Unterseite des Wachturms hängt im Kit als
## flache umgekehrte Pyramide bis 1,14 m über die Plattform herab – die Augen (1,7 m) lagen im
## Dach, der Blick vom Turm war rot. Modell → (Radius um die Mitte m, Ecken unter y m, neues y m):
## Die Spitze der Unterseite wird auf Traufhöhe gehoben (flache Decke).
const ROOF_UNDERSIDE: Dictionary[String, Vector3] = {
	"watchtower_climb": Vector3(0.15, 10.5, 11.08),
}

static var _shader: Shader = null
static var _mats: Dictionary[String, ShaderMaterial] = {}


## Instanziert [param path] mit verschmolzenen statischen Teilen; Knoten, deren Name (oder der
## eines Vorfahren) in [param keep] steht, bleiben animierbar. [param far_path] = Fern-Modell
## ("" = keins).
static func instantiate(
	path: String, far_path: String = "", keep: PackedStringArray = [], inner: AABB = AABB()
) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var root: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	var near: ArrayMesh = _merge(root, keep, inner)
	for model: String in ROOF_UNDERSIDE:
		if path.get_file().get_basename() == model:
			near = lift_apex(near, ROOF_UNDERSIDE[model])
	var near_mi: MeshInstance3D = MeshInstance3D.new()
	near_mi.name = "Near"
	near_mi.mesh = near
	if far_path != "" and ResourceLoader.exists(far_path):
		near_mi.visibility_range_end = NEAR_END
		var far_root: Node3D = (load(far_path) as PackedScene).instantiate() as Node3D
		var far_mi: MeshInstance3D = MeshInstance3D.new()
		far_mi.name = "Far"
		far_mi.mesh = _merge(far_root, PackedStringArray(), AABB())
		far_mi.visibility_range_begin = NEAR_END
		far_root.free()
		root.add_child(far_mi)
		# Erhaltene (animierte) Teile nur in der Nähe.
		for n: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh != null and mi != far_mi:
				mi.visibility_range_end = NEAR_END
				AssetMeshes.toonify(mi)
	root.add_child(near_mi)
	return root


## Statische Teile unter [param root] je Material zu einem Mesh verschmelzen; die Teile verlieren
## ihr Mesh. [param inner] = Innenraum für das gedämpfte Himmelslicht (leer = keiner).
static func _merge(root: Node3D, keep: PackedStringArray, inner: AABB) -> ArrayMesh:
	var tools: Dictionary[int, SurfaceTool] = {}
	var mats: Dictionary[int, Material] = {}
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null or _kept(mi, root, keep):
			continue
		var xf: Transform3D = _relative(mi, root)
		for s: int in mi.mesh.get_surface_count():
			if (
				(mi.mesh as ArrayMesh) != null
				and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES
			):
				continue
			var mat: Material = mi.get_active_material(s)
			var key: int = mat.get_instance_id() if mat != null else 0
			if not tools.has(key):
				var st: SurfaceTool = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[key] = st
				mats[key] = mat
			tools[key].append_from(mi.mesh, s, xf)
		mi.mesh = null
	var out: ArrayMesh = ArrayMesh.new()
	for key: int in tools:
		tools[key].commit(out)
		out.surface_set_material(out.get_surface_count() - 1, toon_material(mats[key], inner))
	return out


## Hebt Ecken nahe der Mitte ([param fix]: Radius, unter y, neues y), siehe
## [constant ROOF_UNDERSIDE].
static func lift_apex(mesh: ArrayMesh, fix: Vector3) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i: int in v.size():
			var p: Vector3 = v[i]
			if p.y < fix.y and p.y > fix.y - 0.3 and Vector2(p.x, p.z).length() < fix.x:
				v[i] = Vector3(p.x, fix.z, p.z)
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Toon-Material (beidseitig) zu einem Paket-Material; Materialien mit Emission leuchten weiter.
static func toon_material(mat: Material, inner: AABB = AABB()) -> Material:
	var std: StandardMaterial3D = mat as StandardMaterial3D
	if std == null or AssetMeshes.is_glass(std):
		return mat
	var key: String = "%d:%s" % [std.get_instance_id(), inner]
	if not _mats.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("albedo", std.albedo_color)
		m.set_shader_parameter("use_tex", std.albedo_texture != null)
		if std.albedo_texture != null:
			m.set_shader_parameter("albedo_tex", std.albedo_texture)
		m.set_shader_parameter("toon_lit", 0.62)
		m.set_shader_parameter("emit", EMIT if std.emission_enabled else 0.0)
		m.set_shader_parameter("inner_min", inner.position)
		m.set_shader_parameter("inner_max", inner.end)
		_mats[key] = m
	return _mats[key]


## Punktlichter an den Lampen eines Modells (Godot-Achsen des Modells, unter [param root]).
static func add_lights(root: Node3D, lights: PackedVector3Array) -> void:
	for i: int in lights.size():
		var l: OmniLight3D = OmniLight3D.new()
		l.name = "Lamp%d" % (i + 1)
		# Etwas unter der Lampe, damit die Decke nicht überstrahlt.
		l.position = lights[i] + Vector3(0.0, -0.35, 0.0)
		l.omni_range = LAMP_RANGE
		l.omni_attenuation = 1.2
		l.light_energy = LAMP_ENERGY
		l.light_color = LAMP_COLOR
		l.shadow_enabled = false
		l.light_specular = 0.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = LAMP_FADE_BEGIN
		l.distance_fade_length = LAMP_FADE_LENGTH
		root.add_child(l)


## Anzahl der Flächen (≈ Draw-Calls) aller sichtbaren Meshes unter [param root] (Tests).
static func surfaces(root: Node) -> int:
	var n: int = 0
	for c: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c as MeshInstance3D
		if mi.mesh != null and mi.visibility_range_begin <= 0.0:
			n += mi.mesh.get_surface_count()
	return n


static func _kept(n: Node, root: Node, keep: PackedStringArray) -> bool:
	var cur: Node = n
	while cur != null and cur != root:
		if keep.has(str(cur.name)):
			return true
		cur = cur.get_parent()
	return false


static func _relative(n: Node3D, root: Node3D) -> Transform3D:
	var xf: Transform3D = n.transform
	var cur: Node = n.get_parent()
	while cur != null and cur != root:
		var n3: Node3D = cur as Node3D
		if n3 != null:
			xf = n3.transform * xf
		cur = cur.get_parent()
	return xf

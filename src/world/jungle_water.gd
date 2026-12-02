class_name JungleWater
extends Node3D
## Wasser des Nebenflusses (Playtest-Runde 2, Paket W2): Wasserband über den Stufen des Bachs,
## das Wasserfall-Set des Dschungel-Kits (Kante, Fall-Segmente, Becken, Klippen links und rechts,
## Lianen über der Wand), Stromschnellen-Steine und Kiesel auf dem Schluchtboden, dazu Gischt
## am Fuß jedes Falls ([WaterfallMist]).
##
## Lage und Höhen kommen aus [Tributary] (reine Logik). Alles liegt in Weltkoordinaten relativ zu
## (0, 0); [method follow] verschiebt den Knoten mit dem Render-Ursprung. Zwei Draw-Calls für
## das ganze Set (Fels mit Vertex-Farben, fließendes Wasser) plus einer für das Wasserband.
##
## Das Wasserband nutzt den Wasser-Shader im Band-Modus (`ribbon`): Spiegel aus der Netzhöhe, der
## Shader verwirft Bildpunkte über Land (glattes Ufer wie beim großen Fluss), Schaum aus der
## Vertex-Farbe. Der unterste Abschnitt liegt auf dem allgemeinen Wasserspiegel und gehört der
## flachen Wasserscheibe ([WaterSurface]).

const KIT: String = "res://assets/models/nature/%s.glb"
## Sichtweite (m) von Set und Wasserband.
const KIT_RANGE: float = 1600.0
const RIBBON_RANGE: float = 2600.0
## Wasserband: Schrittweite entlang der Achse (m), Überstand über das Bett (m), Lücke an den
## Fällen (oberhalb der Kante bis ins Kanten-Modell, unterhalb bis hinter das Becken).
const RIBBON_STEP: float = 2.0
const RIBBON_MARGIN: float = 1.2
const RIBBON_GAP_UP: float = 5.0
const RIBBON_GAP_DOWN: float = 10.8
## Unter diesem Spiegel (m über dem allgemeinen) zeichnet die flache Wasserscheibe.
const FLAT_EPS: float = 0.05
## Das Becken-Wasser liegt so viel (m) über dem Wasserband (kein Flimmern).
const POOL_LIFT: float = 0.04
## Fall-Segmente (Höhe m) und Klippen je Fallhöhe.
const FALL_SEGMENTS: Array[int] = [20, 10, 5]
## Stromschnellen-Steine und Kiesel: Abstand (m) entlang der Achse.
const RAPIDS_STEP: float = 9.0
const PEBBLE_STEP: float = 23.0
## Fluss-Wasser im Set: Fließtempo (UV je s; 2,5 m = 1).
const FLOW_SPEED: float = 1.6

const FLOW_SHADER: String = """
shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
uniform sampler2D streaks : source_color, filter_linear_mipmap, repeat_enable;
uniform float speed = 1.6;
global uniform float sky_lamp;
void fragment() {
	vec3 c = texture(streaks, UV - vec2(0.0, TIME * speed)).rgb;
	vec3 c2 = texture(streaks, UV * vec2(1.0, 0.5) + vec2(0.37, -TIME * speed * 0.7)).rgb;
	c = max(c, c2 * 0.96);
	ALBEDO = c;
	EMISSION = c * 0.18 * (1.0 - sky_lamp * 0.85);
	ROUGHNESS = 0.6;
}
"""

static var _flow_shader: Shader = null

var origin: WorldOrigin = WorldOrigin.new()
var ribbon: MeshInstance3D = null
var kit: MeshInstance3D = null
var mist: WaterfallMist = null
## Gesetzte Teile (Tests): je Teil {model, xform}.
var placed: Array[Dictionary] = []


## Baut Band, Set und Gischt für den Nebenfluss von [param terrain] (ohne Gelände: nichts).
func build(terrain: Terrain, p_origin: WorldOrigin) -> void:
	name = "JungleWater"
	origin = p_origin
	if terrain == null or terrain.map != null:
		# Mit Blender-Karte gibt es den Formel-Nebenfluss nicht (Gewässer-Mesh aus der Karte: Schritt 2).
		visible = false
		return
	var trib: Tributary = terrain.trib
	ribbon = MeshInstance3D.new()
	ribbon.name = "Ribbon"
	ribbon.mesh = ribbon_mesh(trib)
	ribbon.material_override = _ribbon_material(terrain)
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.visibility_range_end = RIBBON_RANGE
	add_child(ribbon)
	placed = pieces(trib)
	kit = MeshInstance3D.new()
	kit.name = "Kit"
	kit.mesh = merge(placed)
	kit.visibility_range_end = KIT_RANGE
	add_child(kit)
	var feet: Array[Vector3] = []
	var dirs: Array[Vector2] = []
	for f: Tributary.Fall in trib.falls():
		var p: Vector2 = f.pool()
		feet.append(Vector3(p.x, f.bottom, p.y))
		dirs.append(-f.down)
	mist = WaterfallMist.new()
	mist.build_feet(feet, dirs, 0.45, p_origin)
	mist.name = "Mist"
	add_child(mist)
	follow(p_origin)


## Folgt dem Render-Ursprung.
func follow(p_origin: WorldOrigin) -> void:
	origin = p_origin
	position = origin.to_local(0.0, 0.0, 0.0)
	if ribbon != null:
		water_material().set_shader_parameter("world_origin", Vector2(origin.x, origin.z))
	if mist != null:
		mist.position = Vector3.ZERO


## Abschnitte des Wasserbands (je Vector2(von a, bis a)): zwischen den Fällen, ohne den Teil auf
## dem allgemeinen Wasserspiegel.
static func ribbon_spans(trib: Tributary) -> Array[Vector2]:
	var cuts: Array[Vector2] = []
	for f: Tributary.Fall in trib.falls():
		cuts.append(Vector2(f.a - RIBBON_GAP_DOWN, f.a + RIBBON_GAP_UP))
	var out: Array[Vector2] = []
	var a: float = trib.a_mouth()
	for c: Vector2 in cuts:
		if c.x > a:
			out.append(Vector2(a, c.x))
		a = c.y
	out.append(Vector2(a, trib.a_source()))
	var kept: Array[Vector2] = []
	for s: Vector2 in out:
		# Abschnitte auf dem allgemeinen Wasserspiegel zeichnet die Wasserscheibe.
		if trib.level(s.y) > Terrain.WATER_LEVEL + FLAT_EPS:
			kept.append(s)
	return kept


## Wasserband als Netz (Weltkoordinaten): je Schritt zwei Ecken quer zur Bachmitte auf dem
## Spiegel; UV.x quer, UV.y bachab (2,5 m = 1); Farbe.r = Schaum.
static func ribbon_mesh(trib: Tributary) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var falls: Array[Tributary.Fall] = trib.falls()
	for span: Vector2 in ribbon_spans(trib):
		var n: int = maxi(ceili((span.y - span.x) / RIBBON_STEP), 1)
		var prev_l: Vector3 = Vector3.ZERO
		var prev_r: Vector3 = Vector3.ZERO
		var prev_v: float = 0.0
		var prev_c: Color = Color.BLACK
		for i: int in n + 1:
			var a: float = lerpf(span.x, span.y, float(i) / n)
			var p: Vector2 = trib.point(a)
			var side: Vector2 = trib.tangent(a).orthogonal()
			var half: float = maxf(trib.half_width(a), 0.6) + Tributary.BANK + RIBBON_MARGIN
			var y: float = trib.level(a)
			var l: Vector3 = Vector3(p.x - side.x * half, y, p.y - side.y * half)
			var r: Vector3 = Vector3(p.x + side.x * half, y, p.y + side.y * half)
			# Fließrichtung bachab: v wächst mit fallendem a.
			var v: float = (span.y - a) / 2.5
			var c: Color = Color(foam_at(trib, falls, a), 0.0, 0.0)
			if i > 0:
				_quad(st, prev_l, prev_r, l, r, Vector4(prev_v, v, 0.0, 1.0), prev_c, c)
			prev_l = l
			prev_r = r
			prev_v = v
			prev_c = c
	st.generate_normals()
	return st.commit()


## Schaum (0 … 1) bei Lage [param a]: Stromschnellen nach dem Gefälle, unterhalb eines Beckens.
static func foam_at(trib: Tributary, falls: Array[Tributary.Fall], a: float) -> float:
	var slope: float = absf(trib.level(a + 1.0) - trib.level(a - 1.0)) * 0.5
	var foam: float = clampf(slope * 14.0, 0.0, 1.0)
	for f: Tributary.Fall in falls:
		var below: float = f.a - RIBBON_GAP_DOWN - a
		if below >= -1.0:
			foam = maxf(foam, 1.0 - clampf(below / 18.0, 0.0, 1.0))
	return foam


static func _quad(
	st: SurfaceTool,
	l0: Vector3,
	r0: Vector3,
	l1: Vector3,
	r1: Vector3,
	uv: Vector4,
	c0: Color,
	c1: Color
) -> void:
	# uv = (v0, v1, u links, u rechts).
	var verts: Array[Vector3] = [l0, r0, r1, l0, r1, l1]
	var uvs: Array[Vector2] = [
		Vector2(uv.z, uv.x),
		Vector2(uv.w, uv.x),
		Vector2(uv.w, uv.y),
		Vector2(uv.z, uv.x),
		Vector2(uv.w, uv.y),
		Vector2(uv.z, uv.y),
	]
	var cols: Array[Color] = [c0, c0, c1, c0, c1, c1]
	# Gegen den Uhrzeigersinn von oben gesehen (Godot: Vorderseite im Uhrzeigersinn).
	for k: int in [0, 1, 2, 3, 4, 5]:
		st.set_color(cols[k])
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])


## Teile des Wasserfall-Sets und der Schlucht: je {model, xform} (Weltkoordinaten).
static func pieces(trib: Tributary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var k: int = 0
	for f: Tributary.Fall in trib.falls():
		_fall_pieces(f, k, out)
		k += 1
	for r: Vector2 in trib.rapids():
		var a: float = r.x + RAPIDS_STEP * 0.5
		var j: int = 0
		while a < r.y:
			var p: Vector2 = trib.point(a)
			var side: Vector2 = trib.tangent(a).orthogonal()
			var off: float = (1.4 if j % 2 == 0 else -1.6) * (0.6 + 0.2 * float(j % 3))
			var yaw: float = _yaw(-trib.tangent(a)) + 0.4 * float(j % 3 - 1)
			var at: Vector3 = Vector3(p.x + side.x * off, trib.level(a) - 0.5, p.y + side.y * off)
			out.append(_piece("rapids_stones", at, yaw, Vector3.ONE))
			a += RAPIDS_STEP
			j += 1
	var b: float = trib.a_mouth() + 60.0
	var i: int = 0
	while b < trib.a_source() - 30.0:
		var q: Vector2 = trib.point(b)
		var s2: Vector2 = trib.tangent(b).orthogonal() * (1.0 if i % 2 == 0 else -1.0)
		var d: float = trib.half_width(b) + Tributary.BANK + 2.2
		var fl: float = trib.floor_at(b)
		if not _near_any_fall(trib, b, 14.0):
			var at2: Vector3 = Vector3(q.x + s2.x * d, fl - 0.05, q.y + s2.y * d)
			out.append(_piece("river_pebbles", at2, _yaw(s2), Vector3.ONE))
		b += PEBBLE_STEP
		i += 1
	return out


static func _near_any_fall(trib: Tributary, a: float, reach: float) -> bool:
	for f: Tributary.Fall in trib.falls():
		if absf(a - f.a) < reach:
			return true
	return false


## Kante, Fall-Segmente, Becken, Klippen und Lianen an einem Fall.
static func _fall_pieces(f: Tributary.Fall, k: int, out: Array[Dictionary]) -> void:
	var yaw: float = _yaw(f.down)
	var lip3: Vector3 = Vector3(f.lip.x, 0.0, f.lip.y)
	var down3: Vector3 = Vector3(f.down.x, 0.0, f.down.y)
	# Kante: water_bottom (z = −0,45) liegt auf der Kante, Wasser oben 1 m über dem Ursprung.
	var edge: Vector3 = lip3 - down3 * 0.45
	out.append(_piece("waterfall_edge", edge + Vector3(0.0, f.top - 1.0, 0.0), yaw, Vector3.ONE))
	var y: float = f.top - 1.0
	var left: int = roundi(f.drop() - 1.0)
	for seg: int in FALL_SEGMENTS:
		while left >= seg:
			y -= float(seg)
			out.append(
				_piece("waterfall_fall_%d" % seg, edge + Vector3(0.0, y, 0.0), yaw, Vector3.ONE)
			)
			left -= seg
	# Becken: water_in (0, 0,45, 4,2) unter dem Fall.
	var pool: Vector3 = edge + down3 * 4.2 + Vector3(0.0, f.bottom - 0.45 + POOL_LIFT, 0.0)
	out.append(_piece("waterfall_pool", pool, yaw, Vector3.ONE))
	# Klippen links und rechts: Front bachab, Fuß auf dem Schluchtboden, oben bündig.
	var side: Vector3 = Vector3(-f.down.y, 0.0, f.down.x)
	var floor_low: float = maxf(f.bottom + Tributary.FLOOR_ABOVE, Terrain.VALLEY_FLOOR)
	var floor_up: float = f.top + Tributary.FLOOR_ABOVE
	var model: String = "cliff_12" if f.drop() < 12.5 else "cliff_20"
	var model_h: float = 13.09 if f.drop() < 12.5 else 21.1
	var sy: float = maxf((floor_up - floor_low + 0.4) / model_h, 1.0)
	# Schlucht an der Stufe: Boden bis ±(17 − 5) m, die Klippen decken ±4 … ±12 m.
	for s: float in [-1.0, 1.0]:
		var mdl: String = model
		if model == "cliff_12" and (k + int(s > 0.0)) % 2 == 1:
			mdl = "cliff_12_b"
		var at: Vector3 = lip3 - down3 * 0.3 + side * s * 8.0
		at.y = floor_low - 0.35
		out.append(_piece(mdl, at, yaw, Vector3(1.0, sy, 1.0)))
	# Lianen hängen links und rechts des Falls über die Klippen.
	var liana: String = "liana_curtain_14" if f.drop() > 14.0 else "liana_curtain_8"
	var hang: float = 14.19 if f.drop() > 14.0 else 7.89
	for s: float in [-1.0, 1.0]:
		var at2: Vector3 = lip3 + down3 * 0.4 + side * s * (5.6 + 3.0 * float(k % 2))
		at2.y = floor_up - hang + 0.2
		out.append(_piece(liana, at2, yaw, Vector3.ONE))


static func _piece(model: String, at: Vector3, yaw: float, s: Vector3) -> Dictionary:
	var b: Basis = Basis(Vector3.UP, yaw).scaled(s)
	return {"model": model, "xform": Transform3D(b, at)}


## Drehung (rad), mit der Modell-−Z in Richtung [param dir] (Welt-x/z) zeigt.
static func _yaw(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


## Verschmilzt die Teile: Fels (Paletten-Farbe je Vertex, Toon) und fließendes Wasser.
static func merge(list: Array[Dictionary]) -> ArrayMesh:
	var rock: SurfaceTool = SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water: SurfaceTool = SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_rock: bool = false
	var has_water: bool = false
	var streaks: Texture2D = null
	for item: Dictionary in list:
		var xf: Transform3D = item["xform"]
		for part: Dictionary in AssetMeshes.collect(KIT % str(item["model"])):
			var mat: Material = part["material"]
			var arrays: Array = part["arrays"]
			var pxf: Transform3D = xf * (part["xform"] as Transform3D)
			if mat != null and mat.resource_name.begins_with("water"):
				var sm: StandardMaterial3D = mat as StandardMaterial3D
				if sm != null and streaks == null:
					streaks = sm.albedo_texture
				_append(water, arrays, pxf, null)
				has_water = true
			else:
				_append(rock, arrays, pxf, mat)
				has_rock = true
	var mesh: ArrayMesh = ArrayMesh.new()
	if has_rock:
		rock.generate_normals()
		rock.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, AssetMeshes.baked_material())
	if has_water:
		water.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, flow_material(streaks))
	return mesh


## Hängt eine Fläche an; mit [param mat] bekommt jede Ecke die Palettenfarbe ihrer UV.
static func _append(st: SurfaceTool, arrays: Array, xf: Transform3D, mat: Material) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		idx = arrays[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = idx
	if order.is_empty():
		for i: int in verts.size():
			order.append(i)
	for i: int in order:
		var uv: Vector2 = uvs[i] if i < uvs.size() else Vector2.ZERO
		if mat != null:
			st.set_color(AssetMeshes.surface_color(mat, uv))
		st.set_uv(uv)
		st.add_vertex(xf * verts[i])


## Material des fließenden Wassers im Set (Streifen-Textur des Kits, scrollend).
static func flow_material(streaks: Texture2D) -> ShaderMaterial:
	if _flow_shader == null:
		_flow_shader = Shader.new()
		_flow_shader.code = FLOW_SHADER
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _flow_shader
	m.set_shader_parameter("streaks", streaks)
	m.set_shader_parameter("speed", FLOW_SPEED)
	m.set_shader_parameter("toon_lit", 0.7)
	return m


func _ribbon_material(terrain: Terrain) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(WaterSurface.SHADER_PATH) as Shader
	TerrainLook.apply(mat, terrain)
	var colors: Dictionary[String, Color] = Palette.water_shader_params()
	for key: String in colors.keys():
		mat.set_shader_parameter(key, colors[key])
	mat.set_shader_parameter("earth_radius", ForestRenderer.EARTH_RADIUS)
	mat.set_shader_parameter("toon_lit", Palette.GROUND_TOON_LIT + 0.08)
	mat.set_shader_parameter("toon_rim", 0.0)
	mat.set_shader_parameter("ribbon", 1.0)
	return mat


## Wasser-Material (Ursprung und Schlamm setzt die Welt wie bei [WaterSurface]).
func water_material() -> ShaderMaterial:
	return ribbon.material_override as ShaderMaterial if ribbon != null else null

class_name WaterfallMist
extends MultiMeshInstance3D
## Gischt und Nebel am Fuß der Wasserfälle (Playtest-Runde 2, Paket Q, H5): je Fall
## [constant PUFFS] weiche, zur Kamera gedrehte Nebelballen, die vom Becken aufsteigen, dabei
## wachsen und sich auflösen, dazu [constant SPRAY] kleinere an der Aufprallstelle. Ein
## MultiMesh, ein Draw-Call; die Bewegung rechnet der Shader (Phase je Instanz in Custom.r).
## Lage der Fälle aus [Waterfalls]; Kinder tragen Weltkoordinaten relativ zum Ursprung (0, 0),
## [method follow] verschiebt den Knoten mit dem Render-Ursprung.

const PUFFS: int = 9
const SPRAY: int = 5
## Sichtweite (m): weiter weg sind die Ballen kleiner als ein paar Bildpunkte.
const RANGE: float = 2600.0

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 mist_color : source_color = vec3(0.93, 0.97, 1.0);

varying float v_alpha;

void vertex() {
	// Custom: r = Phase, g = Größe, b = Steighöhe (m), a = Deckkraft.
	float t = fract(TIME * 0.11 + INSTANCE_CUSTOM.r);
	float size = INSTANCE_CUSTOM.g * mix(0.55, 1.25, t);
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	center.y += INSTANCE_CUSTOM.b * t;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = center + (right * VERTEX.x + up * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	v_alpha = INSTANCE_CUSTOM.a * sin(t * PI);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.35, 1.0, d)) * v_alpha;
	ALBEDO = mist_color;
	ALPHA = a;
}
"""

static var _shader: Shader = null

var origin: WorldOrigin = WorldOrigin.new()
## Lage der Ballen (Weltmeter; Tests – der Dummy-Renderer behält MultiMesh-Daten nicht).
var puffs: PackedVector3Array = PackedVector3Array()


## Baut die Ballen für die Fälle von [param terrain] (ohne Gelände: unsichtbar).
func build(terrain: Terrain, p_origin: WorldOrigin) -> void:
	var feet: Array[Vector3] = []
	var dirs: Array[Vector2] = []
	for f: Waterfalls.Fall in Waterfalls.of(terrain):
		feet.append(f.foot)
		dirs.append(f.dir)
	build_feet(feet, dirs, 1.0, p_origin)


## Baut die Ballen an den Füßen [param feet] (Welt, y = Wasser) mit der Richtung vom Fall weg
## [param dirs]; [param size] skaliert Reichweite, Größe und Steighöhe (Paket W2: kleinere Fälle
## des Nebenflusses).
func build_feet(
	feet: Array[Vector3], dirs: Array[Vector2], size: float, p_origin: WorldOrigin
) -> void:
	origin = p_origin
	name = "WaterfallMist"
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = feet.size() * (PUFFS + SPRAY)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261201
	var i: int = 0
	for n: int in feet.size():
		var foot: Vector3 = feet[n]
		var dir: Vector2 = dirs[n]
		var side: Vector2 = Vector2(-dir.y, dir.x)
		for k: int in PUFFS + SPRAY:
			var spray: bool = k >= PUFFS
			var reach: float = Waterfalls.POOL_RADIUS * (0.35 if spray else 0.8) * size
			var off: Vector2 = (
				side * rng.randf_range(-1.0, 1.0) * reach + dir * rng.randf_range(-0.6, 0.6) * reach
			)
			# Die Gischt liegt dort, wo der Fall auf das Becken trifft (Wandseite des Beckens).
			var at: Vector2 = Vector2(foot.x, foot.z) + off - dir * (4.0 if spray else 0.0) * size
			var y: float = foot.y + (1.0 if spray else 2.5) * size
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(at.x, y, at.y)))
			puffs.append(Vector3(at.x, y, at.y))
			var sz: float = rng.randf_range(5.0, 8.0) if spray else rng.randf_range(10.0, 17.0)
			var rise: float = rng.randf_range(4.0, 8.0) if spray else rng.randf_range(10.0, 22.0)
			var alpha: float = 0.75 if spray else 0.5
			mm.set_instance_custom_data(i, Color(rng.randf(), sz * size, rise * size, alpha))
			i += 1
	multimesh = mm
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = RANGE
	if not feet.is_empty():
		var lo: Vector3 = feet[0]
		var hi: Vector3 = lo
		for f: Vector3 in feet:
			lo = lo.min(f)
			hi = hi.max(f)
		var pad: Vector3 = Vector3(40.0, 40.0, 40.0)
		custom_aabb = AABB(lo - pad, hi - lo + pad * 2.0)
	visible = not feet.is_empty()


## Folgt dem Render-Ursprung (Weltkoordinaten der Instanzen relativ zu (0, 0)).
func follow(p_origin: WorldOrigin) -> void:
	origin = p_origin
	position = origin.to_local(0.0, 0.0, 0.0)


## Zahl der Nebelballen (Tests).
func puff_count() -> int:
	return multimesh.instance_count if multimesh != null else 0

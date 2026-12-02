class_name WaterfallSheets
extends Node3D
## Wasservorhang der Wasserfälle der Karte (M5.13, dritter Schritt, Bildprüfung): statt eines
## aufgemalten Bandes auf der Felswand ein echtes, gekrümmtes Netz je Fall. Drei Schichten mit
## unterschiedlichem Abstand zur Wand geben Volumen; das Netz folgt der Wand aus der Höhenkarte,
## löst sich unten leicht von ihr (das Wasser nimmt Schwung) und geht am Fuß in eine flache
## Gischt-Schürze über dem Becken über. Rand und Streifen rechnet der Shader weich (Rauschen, kein
## gerader Schnitt), die Bewegung läuft im Shader. Ein Draw-Call für alle Fälle.
##
## Lage und Höhen aus [Waterfalls] (reine Logik); [method build_mesh] ist statisch und testbar.

## Zeilen je Meter Fallhöhe (mindestens [constant MIN_ROWS]) und Spalten über die Breite.
const ROWS_PER_M: float = 0.25
const MIN_ROWS: int = 8
const COLS: int = 10
## Schichten: Abstand zur Wand (m) an der Kante; sie spreizen sich nach unten.
const LAYER_OFFSETS: Array[float] = [0.35, 0.95, 1.6]
## Zusätzlicher Abstand (m) am Fuß je Meter Fallhöhe, höchstens [constant PUSH_MAX].
const PUSH_PER_M: float = 0.012
const PUSH_MAX: float = 3.5
## Die Breite wächst bis zum Fuß auf das Soviel-fache; die Ränder reichen 15 % über die halbe
## Breite hinaus.
const SPREAD: float = 1.35
const EDGE_EXTRA: float = 1.15
## Gischt-Schürze am Fuß: Länge über das Becken (m, je Fallbreite), Zeilen.
const APRON_LEN: float = 1.4
const APRON_ROWS: int = 4
## Seitliche Begrenzung: Wand ab so viel (m) über dem Netz; kleinste halbe Breite (m).
const WALL_MARGIN: float = 1.5
const MIN_HALF: float = 1.5
## Sichtweite (m).
const RANGE: float = 2600.0

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 col_water : source_color = vec3(0.72, 0.93, 1.0);
uniform vec3 col_deep : source_color = vec3(0.35, 0.7, 0.92);

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x);
	float b = mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x);
	return mix(a, b, u.y);
}

void fragment() {
	// UV.x quer (0 … 1), UV.y von der Kante (0) zum Fuß (1); COLOR.r = Schicht (0 … 1),
	// COLOR.g = Schürze (1), COLOR.b = Fallhöhe / 100 m, COLOR.a = Randweite (Breite / 10 m).
	float x = UV.x * 2.0 - 1.0;
	float layer = COLOR.r * 2.0;
	float drop = COLOR.b * 100.0;
	float v_m = UV.y * drop;
	float apron = COLOR.g;
	float wob = (vn(vec2(UV.y * 9.0 + TIME * (0.9 + layer * 0.3), layer * 5.3)) - 0.5) * 0.4;
	float rim = abs(x) + wob * mix(0.4, 1.0, UV.y);
	float edge = 1.0 - smoothstep(0.5, 0.98, rim);
	// Das Netz endet bei |x| = 1: dort muss die Deckkraft null sein, sonst steht ein harter,
	// tiefblauer Saum (das Rauschen verschiebt den weichen Rand nach innen).
	edge *= 1.0 - smoothstep(0.8, 1.0, abs(x));
	float n = vn(vec2(x * 6.0 + layer * 4.7, v_m * 0.22 + TIME * (1.5 + layer * 0.45))) * 0.6
		+ vn(vec2(x * 13.0 - layer * 2.3, v_m * 0.6 + TIME * 3.1)) * 0.4;
	float streak = smoothstep(0.38, 0.72, n);
	vec3 c = mix(col_deep, col_water, 0.45 + streak * 0.55);
	// Am Rand dünnes Wasser: hell statt tiefblau (kein blauer Saum gegen Fels und Himmel).
	c = mix(c, col_water, (1.0 - smoothstep(0.0, 0.7, edge)) * 0.85);
	float a = edge * (0.38 + 0.4 * streak);
	// Kante oben: Wasser kommt ruhig an und wird schnell dünn und weiß.
	a *= smoothstep(0.0, 0.05, UV.y);
	c = mix(c, vec3(1.0), (1.0 - smoothstep(0.0, 0.08, UV.y)) * 0.6);
	// Fuß: Gischt, weiß und dichter.
	float foot = smoothstep(0.78, 1.0, UV.y);
	c = mix(c, vec3(1.0), foot * 0.75);
	a = mix(a, max(a, edge * 0.7), foot);
	if (apron > 0.5) {
		// Schürze über dem Becken: Schaumringe laufen nach außen, Rand franst aus.
		float d = UV.y;
		float ring = vn(vec2((d * 14.0) - TIME * 1.4, x * 4.0 + layer));
		float fade = 1.0 - smoothstep(0.15, 1.0, d);
		c = mix(vec3(0.85, 0.96, 1.0), vec3(1.0), smoothstep(0.4, 0.75, ring));
		a = edge * fade * (0.55 + 0.35 * smoothstep(0.35, 0.7, ring));
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 0.92);
}
"""

static var _shader: Shader = null

var origin: WorldOrigin = WorldOrigin.new()
var sheets: MeshInstance3D = null


func build(terrain: Terrain, p_origin: WorldOrigin) -> void:
	name = "WaterfallSheets"
	origin = p_origin
	var falls: Array[Waterfalls.Fall] = Waterfalls.of(terrain) if terrain != null else []
	if falls.is_empty() or terrain.map == null:
		visible = false
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("col_water", Palette.WATERFALL)
	sheets = MeshInstance3D.new()
	sheets.name = "Sheets"
	sheets.mesh = build_mesh(terrain, falls)
	sheets.material_override = mat
	sheets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheets.visibility_range_end = RANGE
	add_child(sheets)
	follow(p_origin)


## Folgt dem Render-Ursprung.
func follow(p_origin: WorldOrigin) -> void:
	origin = p_origin
	position = origin.to_local(0.0, 0.0, 0.0)


## Entfernung (m) von der Kante in Fallrichtung, ab der das Gelände unter [param y] liegt (die
## Wand in dieser Höhe); [param limit] = Suchlänge.
static func wall_run(t: Terrain, lip: Vector2, dir: Vector2, y: float, limit: float) -> float:
	var s: float = 0.0
	while s < limit and t.height(lip.x + dir.x * s, lip.y + dir.y * s) > y:
		s += 0.5
	return s


## Halbe Breite (m) höchstens bis dahin, wo seitlich der Mitte [param c] das Gelände über die Höhe
## [param y] ansteigt (Schluchtwand): das Netz ragt sonst als Splitter durch die Wände. Mindestens
## [constant MIN_HALF], höchstens [param wide].
static func lateral_limit(t: Terrain, c: Vector2, side: Vector2, y: float, wide: float) -> float:
	var best: float = wide
	for sgn: float in [-1.0, 1.0]:
		var o: float = 0.0
		while o < best:
			if t.height(c.x + side.x * sgn * o, c.y + side.y * sgn * o) > y + WALL_MARGIN:
				best = o
				break
			o += 0.5
	return maxf(best - 0.4, MIN_HALF)


## Netz aller Fälle (Weltkoordinaten).
static func build_mesh(t: Terrain, falls: Array[Waterfalls.Fall]) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Waterfalls.Fall in falls:
		_fall(st, t, f)
	st.generate_normals()
	return st.commit()


static func _fall(st: SurfaceTool, t: Terrain, f: Waterfalls.Fall) -> void:
	var drop: float = maxf(f.drop(), 1.0)
	var rows: int = maxi(ceili(drop * ROWS_PER_M), MIN_ROWS)
	var lip: Vector2 = Vector2(f.lip.x, f.lip.z)
	var dir: Vector2 = f.dir
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var limit: float = (f.foot_r - f.lip_r) * 1.6 + 8.0
	var layers: int = LAYER_OFFSETS.size()
	var push: float = minf(drop * PUSH_PER_M, PUSH_MAX)
	for li: int in layers:
		var grid: Array[PackedVector3Array] = []
		for r: int in rows + 1:
			var tt: float = float(r) / float(rows)
			var y: float = lerpf(f.lip.y, f.foot.y, tt)
			var run: float = wall_run(t, lip, dir, y, limit)
			var off: float = LAYER_OFFSETS[li] + push * tt * tt * (0.6 + 0.4 * float(li))
			var c: Vector2 = lip + dir * (run + off)
			var hw: float = f.half_width * lerpf(1.0, SPREAD, tt) * EDGE_EXTRA
			hw = minf(hw, lateral_limit(t, c, side, y, hw))
			var row: PackedVector3Array = PackedVector3Array()
			for k: int in COLS + 1:
				var u: float = float(k) / float(COLS)
				var p: Vector2 = c + side * (u * 2.0 - 1.0) * hw
				row.append(Vector3(p.x, y, p.y))
			grid.append(row)
		_emit(st, grid, rows, float(li) / 2.0, 0.0, drop, f.half_width)
	# Gischt-Schürze: flach über dem Becken, vom Fuß der mittleren Schicht nach außen.
	var foot_grid: Array[PackedVector3Array] = []
	var base_run: float = wall_run(t, lip, dir, f.foot.y + 0.3, limit)
	for r: int in APRON_ROWS + 1:
		var d: float = float(r) / float(APRON_ROWS)
		var c2: Vector2 = (
			lip + dir * (base_run + LAYER_OFFSETS[1] + push + d * APRON_LEN * f.half_width)
		)
		var hw2: float = f.half_width * SPREAD * EDGE_EXTRA * (1.0 + d * 0.9)
		hw2 = minf(hw2, lateral_limit(t, c2, side, f.foot.y + 1.0, hw2))
		var row2: PackedVector3Array = PackedVector3Array()
		for k: int in COLS + 1:
			var u2: float = float(k) / float(COLS)
			var p2: Vector2 = c2 + side * (u2 * 2.0 - 1.0) * hw2
			row2.append(Vector3(p2.x, f.foot.y + 0.18, p2.y))
		foot_grid.append(row2)
	_emit(st, foot_grid, APRON_ROWS, 0.5, 1.0, drop, f.half_width)


static func _emit(
	st: SurfaceTool,
	grid: Array[PackedVector3Array],
	rows: int,
	layer: float,
	apron: float,
	drop: float,
	width: float
) -> void:
	var col: Color = Color(layer, apron, minf(drop / 100.0, 1.0), minf(width / 10.0, 1.0))
	for r: int in rows:
		for k: int in COLS:
			var a: Vector3 = grid[r][k]
			var b: Vector3 = grid[r][k + 1]
			var c: Vector3 = grid[r + 1][k + 1]
			var d: Vector3 = grid[r + 1][k]
			var u0: float = float(k) / float(COLS)
			var u1: float = float(k + 1) / float(COLS)
			var v0: float = float(r) / float(rows)
			var v1: float = float(r + 1) / float(rows)
			var verts: Array[Vector3] = [a, b, c, a, c, d]
			var uvs: Array[Vector2] = [
				Vector2(u0, v0),
				Vector2(u1, v0),
				Vector2(u1, v1),
				Vector2(u0, v0),
				Vector2(u1, v1),
				Vector2(u0, v1),
			]
			for i: int in 6:
				st.set_color(col)
				st.set_uv(uvs[i])
				st.add_vertex(verts[i])

class_name MapStreams
extends Node3D
## Wasser der Bäche und Nebenflüsse der Blender-Karte (M5.13, dritter Schritt): ein echtes
## Wasserband je Strom des Manifests (`rivers` mit `levels`) statt des aufgemalten Streifens aus
## `water.png`. Das Band folgt dem Gelände flussab mit Gefälle: Der Spiegel liegt knapp über dem
## tiefsten Punkt des Betts, fällt nie flussauf, wird weich geglättet und bekommt dort Schaum, wo
## das Bett steil abfällt (Stromschnellen, Fälle). Die Breite folgt den Ufern aus der Höhenkarte;
## der Wasser-Shader (`ribbon`) verwirft Bildpunkte über Land, damit der Rand sauber am Fels liegt.
##
## Reine Geometrie in [method build_mesh] (statisch, mit Test), der Knoten setzt nur Material und
## folgt dem Render-Ursprung.

## Schrittweite entlang des Stroms (m).
const STEP: float = 2.0
## Der Spiegel liegt so viel (m) über dem tiefsten Bettpunkt der Mitte.
const DEPTH: float = 0.45
## Suche der Ufer quer zum Strom: Schritt und größte halbe Breite (m), Überstand des Bandes.
const SCAN_STEP: float = 1.0
const SCAN_MAX: float = 26.0
const MARGIN: float = 1.4
const MIN_HALF: float = 1.2
## Das Bett wird in dieser Querbreite (m) nach dem tiefsten Punkt abgesucht.
const BED_SCAN: float = 4.0
## Der Spiegel liegt nie weniger als so viel (m) über dem Bett.
const MIN_DEPTH: float = 0.25
## Glättung des Spiegels: Durchgänge und halbes Fenster (Schritte).
const SMOOTH_PASSES: int = 2
const SMOOTH_HALF: int = 2
## Gefälle (m je m), ab dem das Wasser vollständig schäumt.
const FOAM_SLOPE: float = 0.35
## Sichtweite (m).
const RANGE: float = 2600.0

var origin: WorldOrigin = WorldOrigin.new()
var ribbon: MeshInstance3D = null
var material: ShaderMaterial = null


func build(terrain: Terrain, p_origin: WorldOrigin) -> void:
	name = "MapStreams"
	origin = p_origin
	if terrain == null or terrain.map == null or terrain.map.streams.is_empty():
		visible = false
		return
	var mesh: ArrayMesh = build_mesh(terrain.map)
	if mesh == null:
		visible = false
		return
	material = ShaderMaterial.new()
	material.shader = load(WaterSurface.SHADER_PATH) as Shader
	TerrainLook.apply(material, terrain)
	var colors: Dictionary[String, Color] = Palette.water_shader_params()
	for key: String in colors.keys():
		material.set_shader_parameter(key, colors[key])
	material.set_shader_parameter("earth_radius", ForestRenderer.EARTH_RADIUS)
	material.set_shader_parameter("toon_lit", Palette.GROUND_TOON_LIT + 0.08)
	material.set_shader_parameter("toon_rim", 0.0)
	material.set_shader_parameter("ribbon", 1.0)
	ribbon = MeshInstance3D.new()
	ribbon.name = "Ribbon"
	ribbon.mesh = mesh
	ribbon.material_override = material
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.visibility_range_end = RANGE
	ribbon.extra_cull_margin = 64.0
	add_child(ribbon)
	follow(p_origin)


## Folgt dem Render-Ursprung.
func follow(p_origin: WorldOrigin) -> void:
	origin = p_origin
	position = origin.to_local(0.0, 0.0, 0.0)
	if material != null:
		material.set_shader_parameter("world_origin", Vector2(origin.x, origin.z))


func set_mood(mood: WorldMood) -> void:
	if mood != null and material != null:
		material.set_shader_parameter("mud", mood.ground_state)


## Wasserband aller Ströme der Karte als Netz in Weltkoordinaten (UV.y bachab, 2,5 m = 1; Farbe.r
## = Schaum). null ohne Ströme.
static func build_mesh(map: TerrainMap) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: int = 0
	for s: Dictionary in map.streams:
		var line: Dictionary = resample(map, s["pts"] as PackedVector2Array)
		var pos: PackedVector2Array = line["pos"] as PackedVector2Array
		var tng: PackedVector2Array = line["tng"] as PackedVector2Array
		var lvl: PackedFloat32Array = line["level"] as PackedFloat32Array
		var half: PackedFloat32Array = line["half"] as PackedFloat32Array
		var foam: PackedFloat32Array = line["foam"] as PackedFloat32Array
		var run: float = 0.0
		var prev: Array = []
		for i: int in pos.size():
			var side: Vector2 = tng[i].orthogonal()
			var h: float = half[i]
			var y: float = lvl[i]
			var l: Vector3 = Vector3(pos[i].x - side.x * h, y, pos[i].y - side.y * h)
			var r: Vector3 = Vector3(pos[i].x + side.x * h, y, pos[i].y + side.y * h)
			var v: float = run / 2.5
			if i > 0:
				var pl: Vector3 = prev[0] as Vector3
				var pr: Vector3 = prev[1] as Vector3
				var pv: float = prev[2] as float
				var pf: float = prev[3] as float
				_quad(st, pl, pr, l, r, pv, v, pf, foam[i])
				quads += 1
			prev = [l, r, v, foam[i]]
			if i + 1 < pos.size():
				run += pos[i].distance_to(pos[i + 1])
	if quads == 0:
		return null
	st.generate_normals()
	return st.commit()


## Mittellinie, Spiegel, halbe Breite und Schaum eines Stroms: Punkte [param pts] gleichmäßig
## ([constant STEP]) neu abtasten, Spiegel aus dem Bett der Höhenkarte, Ufer quer suchen.
## Ergebnis: pos, tng (Einheitsvektor flussab), level, half, foam (Packed-Arrays je Schritt).
static func resample(map: TerrainMap, pts: PackedVector2Array) -> Dictionary:
	var pos: PackedVector2Array = PackedVector2Array()
	var total: float = 0.0
	for i: int in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var n: int = maxi(ceili(total / STEP), 1)
	var seg: int = 0
	var seg_start: float = 0.0
	for k: int in n + 1:
		var d: float = total * float(k) / float(n)
		while seg < pts.size() - 2 and seg_start + pts[seg].distance_to(pts[seg + 1]) < d:
			seg_start += pts[seg].distance_to(pts[seg + 1])
			seg += 1
		var seg_len: float = maxf(pts[seg].distance_to(pts[seg + 1]), 1e-6)
		pos.append(pts[seg].lerp(pts[seg + 1], clampf((d - seg_start) / seg_len, 0.0, 1.0)))
	# Mittellinie glätten (Knicke der Polylinie), Endpunkte bleiben.
	for _p: int in 3:
		var sm: PackedVector2Array = pos.duplicate()
		for i: int in range(1, pos.size() - 1):
			sm[i] = (pos[i - 1] + pos[i] * 2.0 + pos[i + 1]) * 0.25
		pos = sm
	var tng: PackedVector2Array = PackedVector2Array()
	for i: int in pos.size():
		var a: Vector2 = pos[maxi(i - 1, 0)]
		var b: Vector2 = pos[mini(i + 1, pos.size() - 1)]
		tng.append((b - a).normalized())
	# Spiegel: tiefster Punkt des Betts quer ±BED_SCAN plus Wassertiefe, leicht geglättet und nie
	# unter dem Bett. (Kein „flussab nie steigend“: Die Höhenkarte steigt im Oberlauf des
	# Nebenflusses stellenweise flussab; das Wasser folgt dem Bett, statt Seen zu füllen.)
	var bed: PackedFloat32Array = PackedFloat32Array()
	for i: int in pos.size():
		var side: Vector2 = tng[i].orthogonal()
		var low: float = INF
		var o: float = -BED_SCAN
		while o <= BED_SCAN + 0.01:
			var q: Vector2 = pos[i] + side * o
			low = minf(low, map.height_at(q.x, q.y))
			o += 0.5
		bed.append(low)
	var level: PackedFloat32Array = PackedFloat32Array()
	for i: int in bed.size():
		level.append(bed[i] + DEPTH)
	# Das Bett ist beim Laden abgesenkt ([method TerrainMap.carve_streams]): nie flussauf.
	for i: int in range(1, level.size()):
		level[i] = minf(level[i], level[i - 1])
	for _p: int in SMOOTH_PASSES:
		var sm2: PackedFloat32Array = level.duplicate()
		for i: int in level.size():
			var sum: float = 0.0
			var cnt: int = 0
			for j: int in range(
				maxi(i - SMOOTH_HALF, 0), mini(i + SMOOTH_HALF, level.size() - 1) + 1
			):
				sum += level[j]
				cnt += 1
			sm2[i] = maxf(sum / float(cnt), bed[i] + MIN_DEPTH)
		level = sm2
		for i: int in range(1, level.size()):
			level[i] = minf(level[i], level[i - 1])
	# Ufer: erste Stelle quer, an der das Gelände über den Spiegel steigt (je Seite), das Band
	# reicht bis dahin plus Überstand; der Shader verwirft den Rest über Land.
	var half: PackedFloat32Array = PackedFloat32Array()
	for i: int in pos.size():
		var side: Vector2 = tng[i].orthogonal()
		var best: float = MIN_HALF
		for sgn: float in [-1.0, 1.0]:
			var o2: float = 0.0
			while o2 < SCAN_MAX:
				var q2: Vector2 = pos[i] + side * sgn * o2
				if map.height_at(q2.x, q2.y) > level[i] + 0.25:
					break
				o2 += SCAN_STEP
			best = maxf(best, o2)
		half.append(best + MARGIN)
	# Breite glätten (Maximum-Filter, dann Mittel): keine Zacken am Bandrand.
	var wide: PackedFloat32Array = half.duplicate()
	for i: int in half.size():
		for j: int in range(maxi(i - 2, 0), mini(i + 2, half.size() - 1) + 1):
			wide[i] = maxf(wide[i], half[j])
	for _p: int in 2:
		var sm3: PackedFloat32Array = wide.duplicate()
		for i: int in range(1, wide.size() - 1):
			sm3[i] = (wide[i - 1] + wide[i] * 2.0 + wide[i + 1]) * 0.25
		wide = sm3
	var foam: PackedFloat32Array = PackedFloat32Array()
	for i: int in pos.size():
		var a: int = maxi(i - 1, 0)
		var b: int = mini(i + 1, pos.size() - 1)
		var slope: float = (level[a] - level[b]) / maxf(pos[a].distance_to(pos[b]), 1e-6)
		foam.append(clampf(slope / FOAM_SLOPE, 0.0, 1.0))
	return {"pos": pos, "tng": tng, "level": level, "half": wide, "foam": foam}


static func _quad(
	st: SurfaceTool,
	l0: Vector3,
	r0: Vector3,
	l1: Vector3,
	r1: Vector3,
	v0: float,
	v1: float,
	f0: float,
	f1: float
) -> void:
	var c0: Color = Color(f0, 0.0, 0.0)
	var c1: Color = Color(f1, 0.0, 0.0)
	var verts: Array[Vector3] = [l0, r0, r1, l0, r1, l1]
	var uvs: Array[Vector2] = [
		Vector2(0.0, v0),
		Vector2(1.0, v0),
		Vector2(1.0, v1),
		Vector2(0.0, v0),
		Vector2(1.0, v1),
		Vector2(0.0, v1),
	]
	var cols: Array[Color] = [c0, c0, c1, c0, c1, c1]
	for k: int in 6:
		st.set_color(cols[k])
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])

class_name TerrainMap
extends RefCounted
## Handgestaltete Gelände-Karte aus Blender (M5.13, `assets/terrain/map1/`). Reine Logik, keine
## Nodes, nach dem Laden nur Lesezugriffe (threadfähig).
##
## Koop-tauglich: Die Höhenkarte (OpenEXR 32 bit, ZIP verlustfrei) und die 8-bit-Masken werden als
## Rohdaten gelesen (kein Import, keine GPU) und in fester Reihenfolge in Packed-Arrays gelegt.
## Die bilineare Abfrage rechnet in fester Reihenfolge nur mit + − · auf diesen Werten und ist
## damit auf jedem Rechner bitgleich. Außerhalb der Karte gilt der Randwert (Plateau).
##
## Bild- und Weltachsen: Spalte i → x = −half + i · texel, Zeile j → z = −half + j · texel
## (Zeile 0 = Norden); Pixelmitten liegen auf Gitterpunkten, die Kartenecken sind die Pixel
## (0, 0) und (n − 1, n − 1).

const DIR: String = "res://assets/terrain/map1/"
const HEIGHT_FILE: String = "heightmap.exr"
const MASKS_FILE: String = "masks.png"
const WATER_FILE: String = "water.png"
const BIOME_FILE: String = "biome.png"
const MANIFEST_FILE: String = "manifest.json"
## Maske der Wassertiefe (water.png, R) = 0..1 ↔ 0..12 m.
const WATER_DEPTH_M: float = 12.0
## Biom-IDs (biome.png: Grauwert / 25).
const BIOME_LOWLAND: int = 0
const BIOME_CLOUD_FOREST: int = 3
const BIOME_ROCK: int = 4
const BIOME_SNOW: int = 5
const BIOME_SANDBAR: int = 6
const BIOME_VILLAGE: int = 7
const BIOME_CAMP: int = 8
const BIOME_WATER: int = 9
## Maskenkanäle (masks.png).
const MASK_ROCK: int = 0
const MASK_MUD: int = 1
const MASK_PATH: int = 2
const MASK_SAND: int = 3
## Zellen mit mehr Höhenunterschied (m je m) gelten als Steilzone (die Baumregel prüft dort die
## Neigung).
const STEEP_GRADE: float = 0.5
## Raster (m) des Ufer-Abstandsfelds.
const SHORE_TEXEL: float = 16.0
## Suche nach der freien Strecke einer Hauptstraße ([method road_limit]): Beginn, Ende, Schritt (m),
## Höhe (m), ab der Berg oder Tafelberg im Weg ist, und Saum vor dem Hindernis (m).
const ROAD_SCAN_FROM: float = 60.0
const ROAD_SCAN_TO: float = 4000.0
const ROAD_SCAN_STEP: float = 8.0
## Absenken der Bachbetten ([method carve_streams]): Schritt, Bettsuche quer, halbe Breite der
## Sohle,
## Reichweite der Böschung (alles in m).
const CARVE_STEP: float = 2.0
const CARVE_BED: float = 4.0
const CARVE_FLOOR: float = 3.0
const CARVE_BANK: float = 12.0
const STREAM_PROBE: Array[Vector2] = [
	Vector2.ZERO, Vector2(4.0, 0.0), Vector2(-4.0, 0.0), Vector2(0.0, 4.0), Vector2(0.0, -4.0)
]
const ROAD_MAX_HEIGHT: float = 150.0
const ROAD_EDGE_MARGIN: float = 30.0

static var _shared: TerrainMap = null
static var _shared_tried: bool = false

## Höhenraster: n × n Werte (m), Zeile für Zeile von Norden nach Süden.
var n: int = 0
var half: float = 0.0
var texel: float = 0.0
var heights: PackedFloat32Array = PackedFloat32Array()
var h_min: float = 0.0
var h_max: float = 0.0
## Masken (RGBA8, mask_n²): R Fels, G Schlamm, B Weg/Platz, A Sand.
var mask_n: int = 0
var masks: PackedByteArray = PackedByteArray()
## Wasser (RGBA8, mask_n²): R Tiefe, G Fließgewässer, B Wasserfall, A Gischt.
var water: PackedByteArray = PackedByteArray()
## Biom-ID je Pixel (biome_n²).
var biome_n: int = 0
var biome: PackedByteArray = PackedByteArray()
## Wasserfälle aus dem Manifest: je Eintrag {name, top, bottom, pool (Vector3, y = Spiegel), width,
## pool_radius, direction (Vector2, talwärts, nur Schlucht-Fälle)}.
var falls: Array[Dictionary] = []
## Bäche und Nebenflüsse mit Gefälle (Manifest `rivers` mit `levels`): je {name, pts (x, z),
## levels (Wasserspiegel in m je Punkt, flussab)}. Der Hauptfluss steht nicht hier (eine Ebene).
var streams: Array[Dictionary] = []
## Wichtige Punkte (Manifest): Name → Vector3 (x, y, z).
var points: Dictionary[String, Vector3] = {}
## Hauptstraßen-Korridore (Manifest `roads` mit `reserve`): Endpunkt der Polylinie (x, z), in
## Manifest-Reihenfolge; daraus [method road_spokes].
var road_ends: PackedVector2Array = PackedVector2Array()
## Vorzeichenbehafteter Abstand (m) zum Ufer (negativ im Wasser), [constant SHORE_TEXEL]-Raster.
var shore: PackedFloat32Array = PackedFloat32Array()
var shore_n: int = 0
var water_level: float = -2.5


## Gemeinsame Karte (einmal je Prozess geladen); null, wenn die Dateien fehlen.
static func shared() -> TerrainMap:
	if not _shared_tried:
		_shared_tried = true
		_shared = load_dir(DIR)
	return _shared


## Vergisst die gemeinsame Karte (Tests).
static func reset_shared() -> void:
	_shared = null
	_shared_tried = false


## Lädt die Karte aus [param dir]; null, wenn Höhenkarte oder Masken fehlen oder unlesbar sind.
static func load_dir(dir: String) -> TerrainMap:
	var h_img: Image = _load_exr(dir + HEIGHT_FILE)
	var m_img: Image = _load_png(dir + MASKS_FILE, Image.FORMAT_RGBA8)
	var w_img: Image = _load_png(dir + WATER_FILE, Image.FORMAT_RGBA8)
	var b_img: Image = _load_png(dir + BIOME_FILE, Image.FORMAT_L8)
	if h_img == null or m_img == null or w_img == null or b_img == null:
		return null
	var map: TerrainMap = TerrainMap.new()
	var man: Dictionary = _load_manifest(dir + MANIFEST_FILE)
	var size_m: Array = man.get("size_m", [8192.0, 8192.0]) as Array
	var rng: Array = man.get("height_range_m", []) as Array
	var span: Vector2 = Vector2.ZERO
	if rng.size() == 2:
		span = Vector2(_num(rng[0]), _num(rng[1]))
	map.setup(h_img.get_data().to_float32_array(), h_img.get_width(), _num(size_m[0]) * 0.5, span)
	map.mask_n = m_img.get_width()
	map.masks = m_img.get_data()
	map.water = w_img.get_data()
	map.biome_n = b_img.get_width()
	map.biome = b_img.get_data()
	map.water_level = _num(man.get("water_level", -2.5))
	map.read_manifest(man)
	map.carve_streams()
	map.build_shore()
	return map


## Karte aus einem fertigen Höhenraster (Fixtures, Tests): [param p_n] × [param p_n] Werte über
## die Weltbreite 2 · [param p_half]. Ohne Masken (alles Wald, kein Wasser außer Höhe < Spiegel).
static func from_heights(p_heights: PackedFloat32Array, p_n: int, p_half: float) -> TerrainMap:
	var map: TerrainMap = TerrainMap.new()
	map.setup(p_heights, p_n, p_half)
	map.build_shore()
	return map


## [param span] = (min, max) der Höhen (Manifest); ohne Angabe wird das Raster einmal durchsucht.
func setup(
	p_heights: PackedFloat32Array, p_n: int, p_half: float, span: Vector2 = Vector2.ZERO
) -> void:
	n = p_n
	half = p_half
	texel = 2.0 * p_half / float(p_n - 1)
	heights = p_heights
	if span != Vector2.ZERO:
		h_min = span.x
		h_max = span.y
		return
	h_min = INF
	h_max = -INF
	for h: float in heights:
		if h < h_min:
			h_min = h
		if h > h_max:
			h_max = h


func read_manifest(man: Dictionary) -> void:
	var pts: Dictionary = man.get("points", {}) as Dictionary
	for key: Variant in pts.keys():
		var p: Dictionary = pts[key] as Dictionary
		if p.has("x") and p.has("z"):
			points[str(key)] = _vec3(p)
	var roads: Dictionary = man.get("roads", {}) as Dictionary
	for key: Variant in roads.keys():
		var road: Dictionary = roads[key] as Dictionary
		var line: Array = road.get("polyline", []) as Array
		if road.get("reserve", false) == true and line.size() >= 2:
			var last_pt: Array = line[line.size() - 1] as Array
			road_ends.append(Vector2(_num(last_pt[0]), _num(last_pt[1])))
	var rivers: Dictionary = man.get("rivers", {}) as Dictionary
	for key: Variant in rivers.keys():
		var rv: Dictionary = rivers[key] as Dictionary
		var line_pts: Array = rv.get("polyline", []) as Array
		var lv: Array = rv.get("levels", []) as Array
		if lv.size() < 2 or lv.size() != line_pts.size():
			continue
		var pts2: PackedVector2Array = PackedVector2Array()
		var lvs: PackedFloat32Array = PackedFloat32Array()
		for i: int in lv.size():
			var q: Array = line_pts[i] as Array
			pts2.append(Vector2(_num(q[0]), _num(q[1])))
			lvs.append(_num(lv[i]))
		streams.append({"name": str(key), "pts": pts2, "levels": lvs})
	for v: Variant in man.get("waterfalls", []) as Array:
		var f: Dictionary = v as Dictionary
		var entry: Dictionary = {
			"name": str(f.get("name", "")),
			"top": _vec3(f.get("top", {}) as Dictionary),
			"bottom": _vec3(f.get("bottom", {}) as Dictionary),
			"width": _num(f.get("width", 10.0)),
			"pool": Vector3.ZERO,
			"pool_radius": 0.0,
			"direction": Vector2.ZERO,
		}
		if f.has("pool"):
			var pool: Dictionary = f["pool"] as Dictionary
			entry["pool"] = _vec3(pool)
			entry["pool_radius"] = _num(pool.get("radius", 0.0))
		if f.has("direction"):
			var dir: Array = f["direction"] as Array
			entry["direction"] = Vector2(_num(dir[0]), _num(dir[1]))
		falls.append(entry)


# --- Höhe ---------------------------------------------------------------------------------


## Geländehöhe (m), bilinear; außerhalb der Karte der Randwert.
func height_at(wx: float, wz: float) -> float:
	var last: float = float(n - 1)
	var u: float = clampf((wx + half) / texel, 0.0, last)
	var v: float = clampf((wz + half) / texel, 0.0, last)
	var i0: int = mini(floori(u), n - 2)
	var j0: int = mini(floori(v), n - 2)
	var fx: float = u - float(i0)
	var fz: float = v - float(j0)
	var o: int = j0 * n + i0
	var a: float = heights[o] + (heights[o + 1] - heights[o]) * fx
	var b: float = heights[o + n] + (heights[o + n + 1] - heights[o + n]) * fx
	return a + (b - a) * fz


## (Höhe, Steilzone): Steilzone = 1, wenn die Zelle steiler als [constant STEEP_GRADE] ist.
func sample(wx: float, wz: float) -> Vector2:
	var last: float = float(n - 1)
	var u: float = clampf((wx + half) / texel, 0.0, last)
	var v: float = clampf((wz + half) / texel, 0.0, last)
	var i0: int = mini(floori(u), n - 2)
	var j0: int = mini(floori(v), n - 2)
	var fx: float = u - float(i0)
	var fz: float = v - float(j0)
	var o: int = j0 * n + i0
	var h00: float = heights[o]
	var h10: float = heights[o + 1]
	var h01: float = heights[o + n]
	var h11: float = heights[o + n + 1]
	var a: float = h00 + (h10 - h00) * fx
	var b: float = h01 + (h11 - h01) * fx
	var drop: float = maxf(
		maxf(absf(h10 - h00), absf(h11 - h01)), maxf(absf(h01 - h00), absf(h11 - h10))
	)
	var steep: float = 1.0 if drop > STEEP_GRADE * texel else 0.0
	return Vector2(a + (b - a) * fz, steep)


# --- Hauptstraßen ---------------------------------------------------------------------------


## Winkel (rad, atan2(z, x) vom Ursprung) der fünf Hauptstraßen: die vier Straßen-Korridore der
## Karte (Ursprung → Endpunkt, aufsteigend sortiert) und als fünfte die Mitte der größten Lücke
## zwischen ihnen. Leer ohne Straßen im Manifest (dann gilt das Zufallsmuster der Formel).
func road_spokes() -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	if road_ends.size() < 2:
		return out
	var angles: Array[float] = []
	for e: Vector2 in road_ends:
		angles.append(atan2(e.y, e.x))
	angles.sort()
	var gap_from: float = 0.0
	var gap_best: float = -1.0
	for i: int in angles.size() - 1:
		var gap: float = angles[i + 1] - angles[i]
		if gap > gap_best:
			gap_best = gap
			gap_from = angles[i]
	angles.append(gap_from + gap_best * 0.5)
	angles.sort()
	for a: float in angles:
		out.append(a)
	return out


## Länge (m) der freien Strecke vom Ursprung in Richtung [param theta]: bis zum ersten Wasser
## (Fluss, Lagune) oder Berg/Tafelberg (über [constant ROAD_MAX_HEIGHT]); abzüglich eines Ufersaums.
## Dahinter gibt es keine Hauptstraße (sie würde Fluss und Tepui queren).
func road_limit(theta: float) -> float:
	var dir: Vector2 = Vector2(cos(theta), sin(theta))
	var d: float = ROAD_SCAN_FROM
	while d < ROAD_SCAN_TO:
		var h: float = height_at(dir.x * d, dir.y * d)
		if h < water_level - 0.2 or h > ROAD_MAX_HEIGHT:
			return maxf(d - ROAD_EDGE_MARGIN, ROAD_SCAN_FROM)
		d += ROAD_SCAN_STEP
	return ROAD_SCAN_TO


# --- Masken ---------------------------------------------------------------------------------


## Wert (0..255) des Kanals [param ch] von masks.png am nächsten Pixel.
func mask_at(ch: int, wx: float, wz: float) -> int:
	return masks[_mask_index(wx, wz) * 4 + ch]


## Wert (0..255) des Kanals [param ch] von water.png (0 Tiefe, 1 Fließgewässer, 2 Fall, 3 Gischt).
func water_at(ch: int, wx: float, wz: float) -> int:
	return water[_mask_index(wx, wz) * 4 + ch]


## Biom-ID am nächsten Pixel (8-m-Raster).
func biome_at(wx: float, wz: float) -> int:
	var last: float = float(biome_n - 1)
	var step: float = 2.0 * half / last
	var i: int = roundi(clampf((wx + half) / step, 0.0, last))
	var j: int = roundi(clampf((wz + half) / step, 0.0, last))
	return roundi(float(biome[j * biome_n + i]) / 25.0)


func _mask_index(wx: float, wz: float) -> int:
	var last: float = float(mask_n - 1)
	var step: float = 2.0 * half / last
	var i: int = roundi(clampf((wx + half) / step, 0.0, last))
	var j: int = roundi(clampf((wz + half) / step, 0.0, last))
	return j * mask_n + i


## true, wenn auf dem Biom am Punkt Wald wachsen darf (Biome 0–3; Regel aus dem README der Karte).
func forest_biome(wx: float, wz: float) -> bool:
	if biome.is_empty():
		return true
	return biome_at(wx, wz) <= BIOME_CLOUD_FOREST


## true auf Wegen, Gassen und Plätzen (masks.png, B): dort steht zu Spielbeginn kein Baum.
func on_path(wx: float, wz: float) -> bool:
	return not masks.is_empty() and mask_at(MASK_PATH, wx, wz) > 127


## Senkt das Bett der Bäche ([member streams]) so ab, dass es flussab nie steigt (Datenmangel der
## Karte: im Oberlauf des Nebenflusses steigt das Bett stellenweise flussab). Der Spiegel liegt
## sonst über Buckeln im Bett, und das Wasser flösse bergauf. Je Punkt der Mittellinie gilt das
## laufende Minimum des tiefsten Bettpunkts quer ±[constant CARVE_BED] m; das Gelände wird bis
## [constant CARVE_BANK] m Abstand mit Böschung 1:1 unter dieses Profil gesenkt (nie angehoben).
## Deterministisch (nur + − · und Wurzel in 64 bit), läuft einmal beim Laden.
func carve_streams() -> void:
	for s: Dictionary in streams:
		var pts: PackedVector2Array = s["pts"] as PackedVector2Array
		var total: float = 0.0
		for i: int in pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
		var cnt: int = maxi(ceili(total / CARVE_STEP), 1)
		var pos: PackedVector2Array = PackedVector2Array()
		var seg: int = 0
		var seg_start: float = 0.0
		for k: int in cnt + 1:
			var d: float = total * float(k) / float(cnt)
			while seg < pts.size() - 2 and seg_start + pts[seg].distance_to(pts[seg + 1]) < d:
				seg_start += pts[seg].distance_to(pts[seg + 1])
				seg += 1
			var seg_len: float = maxf(pts[seg].distance_to(pts[seg + 1]), 1e-6)
			pos.append(pts[seg].lerp(pts[seg + 1], clampf((d - seg_start) / seg_len, 0.0, 1.0)))
		var profile: PackedFloat64Array = PackedFloat64Array()
		var run_min: float = INF
		for i: int in pos.size():
			var a: Vector2 = pos[maxi(i - 1, 0)]
			var b: Vector2 = pos[mini(i + 1, pos.size() - 1)]
			var side: Vector2 = (b - a).normalized().orthogonal()
			var low: float = INF
			var o: float = -CARVE_BED
			while o <= CARVE_BED + 0.01:
				var q: Vector2 = pos[i] + side * o
				low = minf(low, height_at(q.x, q.y))
				o += 1.0
			run_min = minf(run_min, low)
			profile.append(run_min)
		for i: int in pos.size():
			var a2: Vector2 = pos[maxi(i - 1, 0)]
			var b2: Vector2 = pos[mini(i + 1, pos.size() - 1)]
			var side2: Vector2 = (b2 - a2).normalized().orthogonal()
			var o2: float = -CARVE_BANK
			while o2 <= CARVE_BANK + 0.01:
				var q2: Vector2 = pos[i] + side2 * o2
				var target: float = profile[i] + maxf(absf(o2) - CARVE_FLOOR, 0.0)
				var ix: int = roundi((q2.x + half) / texel)
				var iz: int = roundi((q2.y + half) / texel)
				if ix >= 0 and ix < n and iz >= 0 and iz < n and heights[iz * n + ix] > target:
					heights[iz * n + ix] = target
					h_min = minf(h_min, target)
				o2 += 1.0
	for s2: Dictionary in streams:
		s2["carved"] = true


## true an Bächen und Nebenflüssen (water.png, G: Fließgewässer, auch fünf Punkte ±4 m): dort
## wächst kein Baum, damit das Wasserband ([MapStreams]) nicht unter dem Kronendach liegt.
func on_stream(wx: float, wz: float) -> bool:
	if water.is_empty():
		return false
	for o: Vector2 in STREAM_PROBE:
		if water_at(1, wx + o.x, wz + o.y) > 40:
			return true
	return false


# --- Ufer -----------------------------------------------------------------------------------


## Abstand (m) zum nächsten Ufer: negativ im Wasser (Höhe unter dem Spiegel), positiv an Land.
## Gerechnet auf dem [constant SHORE_TEXEL]-Raster und bilinear gelesen.
func shore_distance(wx: float, wz: float) -> float:
	var last: float = float(shore_n - 1)
	var step: float = 2.0 * half / last
	var u: float = clampf((wx + half) / step, 0.0, last)
	var v: float = clampf((wz + half) / step, 0.0, last)
	var i0: int = mini(floori(u), shore_n - 2)
	var j0: int = mini(floori(v), shore_n - 2)
	var fx: float = u - float(i0)
	var fz: float = v - float(j0)
	var o: int = j0 * shore_n + i0
	var a: float = shore[o] + (shore[o + 1] - shore[o]) * fx
	var b: float = shore[o + shore_n] + (shore[o + shore_n + 1] - shore[o + shore_n]) * fx
	return a + (b - a) * fz


## Baut das Ufer-Abstandsfeld (Chamfer, zwei Läufe: Abstand zum Wasser und zum Land).
func build_shore() -> void:
	shore_n = maxi(roundi(2.0 * half / SHORE_TEXEL) + 1, 2)
	var cell: float = 2.0 * half / float(shore_n - 1)
	var count: int = shore_n * shore_n
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(count)
	for j: int in shore_n:
		var wz: float = -half + float(j) * cell
		for i: int in shore_n:
			var wx: float = -half + float(i) * cell
			wet[j * shore_n + i] = 1 if height_at(wx, wz) < water_level else 0
	var to_water: PackedFloat32Array = _chamfer(wet, false)
	var to_land: PackedFloat32Array = _chamfer(wet, true)
	shore.resize(count)
	for k: int in count:
		# An Land: Abstand zum nächsten Wasserpixel; im Wasser: − Abstand zum nächsten Landpixel
		# (jeweils minus ein halbes Pixel bis zur Grenze).
		if wet[k] == 1:
			shore[k] = -(to_land[k] - 0.5) * cell
		else:
			shore[k] = (to_water[k] - 0.5) * cell


## Abstand (in Pixeln) jedes Pixels zum nächsten nassen ([param to_dry] = false) bzw. trockenen
## Pixel; ohne solche Pixel ein großer Wert.
func _chamfer(wet: PackedByteArray, to_dry: bool) -> PackedFloat32Array:
	var m: int = shore_n
	var big: float = 1.0e6
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(m * m)
	var want: int = 0 if to_dry else 1
	for k: int in m * m:
		d[k] = 0.0 if wet[k] == want else big
	var diag: float = 1.4142
	for j: int in m:
		for i: int in m:
			var k: int = j * m + i
			var v: float = d[k]
			if i > 0:
				v = minf(v, d[k - 1] + 1.0)
			if j > 0:
				v = minf(v, d[k - m] + 1.0)
				if i > 0:
					v = minf(v, d[k - m - 1] + diag)
				if i < m - 1:
					v = minf(v, d[k - m + 1] + diag)
			d[k] = v
	for j: int in range(m - 1, -1, -1):
		for i: int in range(m - 1, -1, -1):
			var k: int = j * m + i
			var v: float = d[k]
			if i < m - 1:
				v = minf(v, d[k + 1] + 1.0)
			if j < m - 1:
				v = minf(v, d[k + m] + 1.0)
				if i < m - 1:
					v = minf(v, d[k + m + 1] + diag)
				if i > 0:
					v = minf(v, d[k + m - 1] + diag)
			d[k] = v
	return d


# --- Shader ---------------------------------------------------------------------------------


## Höhenraster als Bild (FORMAT_RF) für `texelFetch` im Shader.
func height_image() -> Image:
	return Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())


## Masken als Bild (RGBA8, 4 m/px).
func mask_image() -> Image:
	return Image.create_from_data(mask_n, mask_n, false, Image.FORMAT_RGBA8, masks)


## Wasser als Bild (RGBA8, 4 m/px).
func water_image() -> Image:
	return Image.create_from_data(mask_n, mask_n, false, Image.FORMAT_RGBA8, water)


## Uniforms für `terrain.gdshaderinc`: (Raster n, Texelgröße, halbe Breite).
func shader_params() -> Dictionary:
	return {"terrain_map_info": Vector3(float(n), texel, half), "terrain_map_on": 1.0}


# --- Laden ----------------------------------------------------------------------------------


static func _load_exr(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var img: Image = Image.new()
	if img.load_exr_from_buffer(bytes) != OK:
		return null
	if img.get_format() != Image.FORMAT_RF:
		img.convert(Image.FORMAT_RF)
	if img.get_width() != img.get_height() or img.get_width() < 3:
		return null
	return img


static func _load_png(path: String, format: Image.Format) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var img: Image = Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	if img.get_format() != format:
		img.convert(format)
	return img


static func _num(v: Variant) -> float:
	return (v as float) if (v is float or v is int) else 0.0


static func _vec3(d: Dictionary) -> Vector3:
	return Vector3(_num(d.get("x", 0.0)), _num(d.get("y", 0.0)), _num(d.get("z", 0.0)))


static func _load_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}

class_name Terrain
extends RefCounted
## Höhenfeld der kompakten Welt (M5.5b Teil 3, Konzept `docs/FREIE_WELT.md` 0d und 0c.7; davor
## M5.5 Teil 2, 6.1). Reine Logik, keine Nodes, threadfähig (nach dem Bau nur Lesezugriffe).
## Dieselbe Formel rechnet `terrain.gdshaderinc` auf der GPU (Uniforms aus [method shader_params]).
##
## **Seit M5.13 liest [member map] die handgestaltete Blender-Karte ([TerrainMap]) statt der
## Formel** (gleiche API); die Formel unten bleibt als Rückfall, wenn die Karte fehlt, und für
## die Tests.
##
## Ein Talkessel von gut einem Kilometer Radius um das Basislager:
## - **Hügel** (analytisch): [constant HILL_TERMS] gedrehte Sinus-Produkte mit Wellenlängen
##   350 m – 1,8 km, dazu die gebackene, kachelbare **Detailkachel** ([constant DETAIL_SIZE]² à
##   [constant DETAIL_TEXEL] m, Periode = Raster des [WorldOrigin]).
## - **Ein durchgehender Fluss** (Konzept 0c.7: glatt geschwungen, keine Ecken): Abstand zu einer
##   Mäanderkurve aus zwei Sinus-Schwingungen entlang einer Achse quer durch den ganzen Kessel,
##   22–34 m breit, mit flacher Aue, sanftem Ufer und einer Schlucht durch den Bergkranz.
## - **See**: eine Ellipse in der Aue, durch die der Fluss fließt.
## - **Tafelberg**: ein Plateau mit steilen, unregelmäßigen Wänden und Hangfuß.
## - **Bergkranz** mit Graten und Schneegipfeln rund um das Konzessionsgebiet (der Rand des
##   Rodungsmusters bleibt innen, [constant ClearingPattern.OUTLINE]); dahinter ein Hochplateau.
## - **Wasser** steht überall unter [constant WATER_LEVEL] (Fluss, See), unabhängig von der Rodung.
## - **Ebene Flächen**: das Basislager (Kreis bis [constant FLAT_RADIUS], Übergang bis
##   [constant RELIEF_RADIUS]) und die Werkssiedlung (Rechteck [constant PAD_CENTER] ±
##   [constant PAD_HALF], Übergang [constant PAD_MARGIN]) liegen auf Höhe 0. Fluss und See werden
##   nach dem Einebnen eingegraben, damit sie überall Wasser führen.
## - **Hügelketten** (Playtest-Runde 2, Paket W2): [constant CHAIN_TERMS] gerundete Grat-Wellen
##   ([constant CHAIN_WAVES], bis [constant CHAIN_AMP] m) außerhalb des Basislagers
##   ([constant CHAIN_FROM]), nicht im Gebirge und nicht auf dem Tafelberg.
## - **Nebenfluss** ([Tributary]): Höhenrücken mit Schlucht, Stromschnellen und Wasserfällen;
##   sein Wasserspiegel steigt in Stufen ([method water_level_at]).
## Weltkoordinaten sind `float` (64 bit) als getrennte Skalare.

const DETAIL_SIZE: int = 256
const DETAIL_TEXEL: float = 8.0
const DETAIL_PERIOD: float = DETAIL_SIZE * DETAIL_TEXEL
## Oktaven der Detailkachel: (Gitterabstand in Texeln, Amplitude in m).
const DETAIL_OCTAVES: Array[Vector2] = [
	Vector2(64.0, 5.0),
	Vector2(32.0, 2.6),
	Vector2(16.0, 1.3),
	Vector2(8.0, 0.65),
	Vector2(4.0, 0.35),
]
const WATER_LEVEL: float = -2.5
const RIVER_BED: float = -4.5
const LAKE_BED: float = -6.5
## Keine Bäume in Wasser tiefer als das und an Hängen steiler als das (Konzept 6.2).
const TREE_MAX_DEPTH: float = 0.3
const TREE_MAX_SLOPE_DEG: float = 40.0
## Baumgrenze (m); darunter ab [constant CLOUD_FOREST] Bergnebelwald (kleinere Bäume).
const TREE_LINE: float = 800.0
const CLOUD_FOREST: float = 400.0
## Schneegrenze (m) für den Shader (mit Rauschen). Paket W3: 820 → 900 m, nur die höheren
## Gipfel tragen Schnee (kein geschlossener Schneering).
const SNOW_LINE: float = 900.0
const FLAT_RADIUS: float = 120.0
const RELIEF_RADIUS: float = 450.0
## Werkssiedlung: Mitte, halbe Kanten und Übergang (m). Mitte seit M5.13 (Gelände aus Blender)
## bei x = 0 statt 40: Das Bauland der Karte (X 80…240 / Z 30…190, [constant
## FactoryVisual.SITE_ORIGIN]) liegt dann frei östlich der Siedlung, die Zufahrt folgt der
## Straße „road_south“ der Karte.
const PAD_CENTER: Vector2 = Vector2(0.0, 200.0)
const PAD_HALF: Vector2 = Vector2(80.0, 52.0)
const PAD_MARGIN: float = 60.0
## Zufahrt vom Basislager nach Süden (eben: Basislager und Übergang der Siedlung): ab z und
## halbe Breite (m), entlang x = [constant PAD_CENTER].x zwischen Holzlager und Flugfeld.
const ACCESS_FROM: float = 48.0
const ACCESS_HALF: float = 6.0
const HILL_TERMS: int = 5
const HILL_WAVE_MIN: float = 350.0
const HILL_WAVE_MAX: float = 1800.0
const HILL_AMP: float = 4.0
const HILL_OFFSET: float = 10.0
## Fluss: Achse (Winkel rad, Abstand vom Ursprung m), Mäander (Amplitude, Wellenlänge) ×2.
const RIVER_ANGLE: float = 0.22
const RIVER_OFFSET: float = -330.0
const RIVER_MEANDER: Vector4 = Vector4(115.0, 1150.0, 38.0, 390.0)
const RIVER_WIDTH_MIN: float = 22.0
const RIVER_WIDTH_MAX: float = 34.0
const RIVER_WIDTH_WAVE: float = 900.0
const RIVER_BANK: float = 26.0
## Aue: so breit (m) neben dem Ufer, Höhe der Aue (m).
const VALLEY_WIDTH: float = 140.0
const VALLEY_FLOOR: float = 1.2
## Im Gebirge ist das Ufer so viel breiter (Faktor auf [constant RIVER_BANK]).
const GORGE: float = 8.0
## See: Lage entlang der Flussachse (m), Halbachsen entlang/quer (m).
const LAKE_ALONG: float = -620.0
const LAKE_RADII: Vector2 = Vector2(170.0, 105.0)
## Tafelberg: Mitte (m), Radius des Plateaus, Höhe, Wand, Hangfuß, Anteil Hangfuß, Rauschen.
const MESA_CENTER: Vector2 = Vector2(560.0, 640.0)
const MESA_RADIUS: float = 170.0
const MESA_HEIGHT: float = 150.0
const MESA_EDGE: float = 0.1
const MESA_TALUS: float = 0.28
const MESA_TALUS_SHARE: float = 0.18
const MESA_WARP: float = 0.012
## Bergkranz: mittlerer Innenradius (m), Wellen des Radius, Fuß/voll, Ende/aus (in Radius-Anteilen).
const RING_RADIUS: float = 1330.0
const RING_WOBBLE: Vector2 = Vector2(0.07, 0.045)
const RING_STEP: Vector4 = Vector4(1.0, 1.75, 2.8, 3.8)
## Gebirge: Sockel und Gratshöhe (m), Grate aus vier Wellen 0,9–3 km; Hochplateau dahinter.
const MOUNTAIN_BASE: float = 260.0
const MOUNTAIN_PEAK: float = 1050.0
const PLATEAU_LIFT: float = 140.0
const RIDGE_TERMS: int = 4
const RIDGE_WAVES: Vector2 = Vector2(900.0, 3000.0)
## Gebirgszug statt Scherben (Paket W3): Grate leicht gerundet ([constant RIDGE_ROUND]), von einer
## langen Welle verbogen (rad, Wellenlänge m) und abschnittsweise niedriger oder höher (Anteil
## der Gratshöhe von, bis; Wellenlänge m) – Pässe und einzelne Schneegipfel statt eines
## gleichmäßigen Schneerings.
const RIDGE_ROUND: float = 0.015
const RIDGE_WARP: Vector2 = Vector2(1.1, 2600.0)
const RIDGE_MASS: Vector3 = Vector3(0.55, 1.15, 5200.0)
## Der große Fluss bricht in einem Tal dieser Breite (m neben dem Ufer) durch den Bergkranz.
const RIVER_GAP: float = 450.0
## Seine Aue wird in der Fernwelt so viel breiter (m).
const FAR_VALLEY_WIDEN: float = 900.0
## Hügelketten: Zahl der Wellen, Wellenlängen (m), Höhe (m), Rundung der Grate, Einblendung
## ab dem Basislager (Radius m, Breite m).
const CHAIN_TERMS: int = 3
const CHAIN_WAVES: Vector2 = Vector2(420.0, 950.0)
const CHAIN_AMP: float = 42.0
const CHAIN_ROUND: float = 0.08
const CHAIN_FROM: Vector2 = Vector2(430.0, 320.0)
## Verbiegung der Grate durch die Hügel (rad je m Hügelhöhe) und Wellenlänge (m) der Gruppierung
## (Ketten-Höhe schwankt zwischen 35 und 100 %).
const CHAIN_WARP: float = 0.14
const CHAIN_GROUP: float = 1500.0
const DEG: float = PI / 180.0

static var _cache: Dictionary[int, Terrain] = {}
## false: immer die Formel (Tests, Rückfall). true: die Blender-Karte [TerrainMap], wenn sie da ist.
static var use_map: bool = true

## Blender-Karte (M5.13); null = Formel-Gelände (Rückfall, wenn die Karte fehlt).
var map: TerrainMap = null

var seed_value: int = 0
## Detailkachel (Zeilen nach z, Spalten nach x), Werte in m.
var detail: PackedFloat32Array = PackedFloat32Array()
## Je Hügel-Term: k1x, k1z, k2x, k2z, Phase 1, Phase 2 (float32-gerundet wie im Shader).
var hill_coef: PackedFloat32Array = PackedFloat32Array()
var hill_amp: PackedFloat32Array = PackedFloat32Array()
## Fluss: Richtung x, z, Abstand, A1, k1, φ1, A2, k2, φ2, kw, φw (11 Werte).
var river_coef: PackedFloat32Array = PackedFloat32Array()
## Tafelberg: Mitte x, z, Phase 1, Phase 2 (Unregelmäßigkeit der Wand).
var mesa_coef: PackedFloat32Array = PackedFloat32Array()
## Bergkranz: Phase der 3er- und 5er-Welle des Radius.
var ring_coef: PackedFloat32Array = PackedFloat32Array()
## Je Grat: kx, kz, Phase, Gewicht (Gewichte summieren zu 1).
var ridge_coef: PackedFloat32Array = PackedFloat32Array()
## Je Hügelkette: kx, kz, Phase, Gewicht (Gewichte summieren zu 1).
var chain_coef: PackedFloat32Array = PackedFloat32Array()
## Grate (Paket W3): Verbiegung kx, kz, Phase; Massiv kx, kz, Phase (float32).
var ridge_shape: PackedFloat32Array = PackedFloat32Array()
## Nebenfluss (Playtest-Runde 2, Paket W2).
var trib: Tributary = null
## Fernwelt hinter dem Bergkranz (Paket W3).
var far: FarRelief = null
## Größte Detail-Auslenkung (m).
var detail_amp: float = 0.0


func _init(p_seed: int = 0, p_map: TerrainMap = null) -> void:
	seed_value = p_seed
	map = p_map
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(p_seed * 7919 + 11)
	for i: int in HILL_TERMS:
		var a: float = rng.randf() * TAU
		var l1: float = HILL_WAVE_MIN * pow(HILL_WAVE_MAX / HILL_WAVE_MIN, rng.randf())
		var l2: float = HILL_WAVE_MIN * pow(HILL_WAVE_MAX / HILL_WAVE_MIN, rng.randf())
		var k1: float = TAU / l1
		var k2: float = TAU / l2
		hill_coef.append_array(
			PackedFloat32Array(
				[
					cos(a) * k1,
					sin(a) * k1,
					-sin(a) * k2,
					cos(a) * k2,
					rng.randf() * TAU,
					rng.randf() * TAU
				]
			)
		)
		hill_amp.append(HILL_AMP * lerpf(0.7, 1.3, float(i) / float(HILL_TERMS - 1)))
	var ra: float = RIVER_ANGLE + rng.randf_range(-0.05, 0.05)
	(
		river_coef
		. append_array(
			PackedFloat32Array(
				[
					cos(ra),
					sin(ra),
					RIVER_OFFSET,
					RIVER_MEANDER.x,
					TAU / RIVER_MEANDER.y,
					rng.randf() * TAU,
					RIVER_MEANDER.z,
					TAU / RIVER_MEANDER.w,
					rng.randf() * TAU,
					TAU / RIVER_WIDTH_WAVE,
					rng.randf() * TAU,
				]
			)
		)
	)
	mesa_coef = PackedFloat32Array(
		[MESA_CENTER.x, MESA_CENTER.y, rng.randf() * TAU, rng.randf() * TAU]
	)
	ring_coef = PackedFloat32Array([rng.randf() * TAU, rng.randf() * TAU])
	_build_detail(rng)
	_build_ridges(rng)
	_build_chains()
	_build_ridge_shape()
	# Mit Karte gibt es keinen Formel-Nebenfluss (Bach, Fälle und Gewässer kommen aus der Karte).
	trib = Tributary.new(null if map != null else self, p_seed)
	far = FarRelief.new(p_seed, ra)


func _build_ridge_shape() -> void:
	# Eigene Zufallsfolge: die übrigen Koeffizienten bleiben unverändert.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["ridge_shape", seed_value])
	for wave: float in [RIDGE_WARP.y, RIDGE_MASS.z]:
		var a: float = rng.randf() * TAU
		var k: float = TAU / wave
		ridge_shape.append_array(PackedFloat32Array([cos(a) * k, sin(a) * k, rng.randf() * TAU]))


func _build_chains() -> void:
	# Eigene Zufallsfolge: die übrigen Koeffizienten bleiben wie vor Paket W2.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["chains", seed_value])
	var total: float = 0.0
	var weights: PackedFloat32Array = PackedFloat32Array()
	for i: int in CHAIN_TERMS:
		weights.append(1.0 + 0.5 * float(i))
		total += weights[i]
	var a0: float = rng.randf() * TAU
	for i: int in CHAIN_TERMS:
		var a: float = a0 + PI * float(i) / float(CHAIN_TERMS) + rng.randf_range(-0.25, 0.25)
		var t: float = float(i) / float(CHAIN_TERMS - 1)
		var k: float = TAU / lerpf(CHAIN_WAVES.x, CHAIN_WAVES.y, t)
		chain_coef.append_array(
			PackedFloat32Array([cos(a) * k, sin(a) * k, rng.randf() * TAU, weights[i] / total])
		)
	var ga: float = rng.randf() * TAU
	var gk: float = TAU / CHAIN_GROUP
	chain_coef.append_array(PackedFloat32Array([cos(ga) * gk, sin(ga) * gk, rng.randf() * TAU]))


func _build_ridges(rng: RandomNumberGenerator) -> void:
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for i: int in RIDGE_TERMS:
		var w: float = 1.0 + float(i)
		weights.append(w)
		total += w
	for i: int in RIDGE_TERMS:
		var a: float = rng.randf() * TAU
		var t: float = float(i) / float(RIDGE_TERMS - 1)
		var k: float = TAU / lerpf(RIDGE_WAVES.x, RIDGE_WAVES.y, t)
		ridge_coef.append_array(
			PackedFloat32Array([cos(a) * k, sin(a) * k, rng.randf() * TAU, weights[i] / total])
		)


## Gemeinsame Instanz je Seed (die Detailkachel entsteht nur einmal).
static func shared(p_seed: int) -> Terrain:
	var m: TerrainMap = TerrainMap.shared() if use_map else null
	var key: int = p_seed * 2 + (1 if m != null else 0)
	if not _cache.has(key):
		_cache[key] = Terrain.new(p_seed, m)
	return _cache[key]


func _build_detail(rng: RandomNumberGenerator) -> void:
	var n: int = DETAIL_SIZE
	detail.resize(n * n)
	detail.fill(0.0)
	detail_amp = 0.0
	for oct: Vector2 in DETAIL_OCTAVES:
		var lattice: int = int(oct.x)
		var cells: int = int(float(n) / oct.x)
		var vals: PackedFloat32Array = PackedFloat32Array()
		vals.resize(cells * cells)
		for i: int in vals.size():
			vals[i] = rng.randf() * 2.0 - 1.0
		detail_amp += oct.y
		for y: int in n:
			var gy: float = float(y) / lattice
			var iy: int = floori(gy)
			var fy: float = gy - iy
			fy = fy * fy * (3.0 - 2.0 * fy)
			var y0: int = (iy % cells) * cells
			var y1: int = ((iy + 1) % cells) * cells
			for x: int in n:
				var gx: float = float(x) / lattice
				var ix: int = floori(gx)
				var fx: float = gx - ix
				fx = fx * fx * (3.0 - 2.0 * fx)
				var x0: int = ix % cells
				var x1: int = (ix + 1) % cells
				var a: float = lerpf(vals[y0 + x0], vals[y0 + x1], fx)
				var b: float = lerpf(vals[y1 + x0], vals[y1 + x1], fx)
				detail[y * n + x] += lerpf(a, b, fy) * oct.y


# --- Höhe ---------------------------------------------------------------------------------


## Geländehöhe (m) am Weltpunkt (wx, wz).
func height(wx: float, wz: float) -> float:
	return sample(wx, wz).x


## (Höhe, Steilzone) am Weltpunkt: Steilzone = 1 an Flussufern, Seeufern, Tafelberg-Wänden und
## im Gebirge (nur dort kann es steiler als [constant TREE_MAX_SLOPE_DEG] werden).
func sample(wx: float, wz: float) -> Vector2:
	if map != null:
		return map.sample(wx, wz)
	var r: float = sqrt(wx * wx + wz * wz)
	var d: float = detail_at(wx, wz)
	var hl: float = hills(wx, wz)
	var land: float = HILL_OFFSET + hl + d
	var steep: float = 0.0
	var ring: float = ring_ratio(wx, wz, r)
	var mnt: float = mountain_mask(ring)
	var rv: Vector3 = river_frame(wx, wz)
	var half: float = rv.z
	var dist: float = absf(rv.y)
	# Paket W3: Im Tal des großen Flusses weicht das Gebirge (Durchbruch statt Schlucht).
	var mnt_v: float = mnt * river_gap(dist, half)
	land += _smooth(RING_STEP.x, RING_STEP.y + 0.2, ring) * PLATEAU_LIFT
	if mnt > 0.0:
		land += mnt_v * (MOUNTAIN_BASE + MOUNTAIN_PEAK * ridges(wx, wz))
		steep = 1.0
	var fr: float = FarRelief.blend(ring)
	if fr > 0.0:
		land += fr * far.relief(wx, wz, r)
		steep = 1.0
	if r > far.river_start * 0.8:
		var fv: Vector2 = far.valleys(land, wx, wz)
		land = fv.x
		steep = maxf(steep, fv.y)
	var m: float = mesa(wx, wz, d)
	if m > 0.0:
		land += m * MESA_HEIGHT
		if m > 0.001 and m < 0.9999:
			steep = 1.0
	land += chains(wx, wz, hl) * chain_mask(r, mnt, m)
	var tf: Vector3 = trib.frame(wx, wz)
	land = trib.lift(land, tf)
	var vw: float = VALLEY_WIDTH + FAR_VALLEY_WIDEN * fr
	var valley: float = 1.0 - _smooth(half + RIVER_BANK, half + RIVER_BANK + vw, dist)
	land = lerpf(land, VALLEY_FLOOR, valley * (1.0 - mnt_v))
	land *= 1.0 - flat_factor(wx, wz, r)
	var cut: Vector2 = trib.carve(land, tf)
	land = cut.x
	steep = maxf(steep, cut.y)
	# Durch den Bergkranz schneidet der Fluss ein breiteres Bett.
	var channel: float = 1.0 - _smooth(half, half + RIVER_BANK * (1.0 + GORGE * mnt_v), dist)
	var h: float = lerpf(land, RIVER_BED, channel)
	if channel > 0.002 and channel < 0.998:
		steep = 1.0
	var lake: float = lake_mask(rv.x, rv.y)
	if lake > 0.0:
		h = lerpf(h, LAKE_BED, lake)
		if lake < 0.998:
			steep = 1.0
	return Vector2(h, steep)


## Anteil des Gebirges neben dem großen Fluss (0 im Tal, 1 ab [constant RIVER_GAP] neben dem Ufer).
static func river_gap(dist: float, half: float) -> float:
	return _smooth(half + RIVER_BANK, half + RIVER_BANK + RIVER_GAP, dist)


## Anteil eben (0..1): Basislager und Werkssiedlung.
func flat_factor(wx: float, wz: float, r: float) -> float:
	var base: float = 1.0 - _smooth(FLAT_RADIUS, RELIEF_RADIUS, r)
	var qx: float = absf(wx - PAD_CENTER.x) - PAD_HALF.x
	var qz: float = absf(wz - PAD_CENTER.y) - PAD_HALF.y
	var box: float = sqrt(maxf(qx, 0.0) ** 2 + maxf(qz, 0.0) ** 2) + minf(maxf(qx, qz), 0.0)
	return maxf(base, 1.0 - _smooth(0.0, PAD_MARGIN, box))


## true, wenn der Weltpunkt auf der Fläche der Werkssiedlung oder ihrer Zufahrt vom Basislager
## liegt (plus [param margin] m).
static func in_settlement(wx: float, wz: float, margin: float = 0.0) -> bool:
	var dx: float = absf(wx - PAD_CENTER.x)
	if dx <= PAD_HALF.x + margin and absf(wz - PAD_CENTER.y) <= PAD_HALF.y + margin:
		return true
	return dx <= ACCESS_HALF + margin and wz >= ACCESS_FROM - margin and wz <= PAD_CENTER.y


## Abstand vom Ursprung relativ zum (gewellten) Innenradius des Bergkranzes.
func ring_ratio(wx: float, wz: float, r: float) -> float:
	var th: float = atan2(wz, wx)
	var w: float = (
		1.0
		+ RING_WOBBLE.x * sin(3.0 * th + ring_coef[0])
		+ RING_WOBBLE.y * sin(5.0 * th + ring_coef[1])
	)
	return r / (RING_RADIUS * w)


## Gebirgs-Anteil (0 … 1) zum Verhältnis [param ring] aus [method ring_ratio].
static func mountain_mask(ring: float) -> float:
	if ring <= RING_STEP.x:
		return 0.0
	return _smooth(RING_STEP.x, RING_STEP.y, ring) * (1.0 - _smooth(RING_STEP.z, RING_STEP.w, ring))


## Grate (0 … [constant RIDGE_MASS].y): gewichtete Summe aus (1 − |sin|)², an den Nulldurchgängen
## leicht gerundet, verbogen und abschnittsweise niedriger (Massiv, Paket W3).
func ridges(wx: float, wz: float) -> float:
	var q: PackedFloat32Array = ridge_shape
	var warp: float = RIDGE_WARP.x * sin(q[0] * wx + q[1] * wz + q[2])
	var norm: float = 1.0 - sqrt(RIDGE_ROUND)
	var g: float = 0.0
	for i: int in RIDGE_TERMS:
		var o: int = i * 4
		var sv: float = sin(
			(
				ridge_coef[o] * wx
				+ ridge_coef[o + 1] * wz
				+ ridge_coef[o + 2]
				+ warp * (1.0 - 0.25 * i)
			)
		)
		var v: float = (1.0 - sqrt(sv * sv + RIDGE_ROUND)) / norm
		g += ridge_coef[o + 3] * v * v
	var mass: float = 0.5 + 0.5 * sin(q[3] * wx + q[4] * wz + q[5])
	return g * lerpf(RIDGE_MASS.x, RIDGE_MASS.y, mass)


## Hügelketten (m, 0 … [constant CHAIN_AMP]): gewichtete Summe gerundeter Grate, von den Hügeln
## ([param hl] = [method hills]) verbogen und in Gruppen höher und niedriger.
func chains(wx: float, wz: float, hl: float) -> float:
	var g: float = 0.0
	var norm: float = 1.0 - sqrt(CHAIN_ROUND)
	var warp: float = hl * CHAIN_WARP
	for i: int in CHAIN_TERMS:
		var o: int = i * 4
		var ph: float = chain_coef[o] * wx + chain_coef[o + 1] * wz + chain_coef[o + 2]
		var sv: float = sin(ph + warp * (1.0 - 0.6 * float(i)))
		var v: float = (1.0 - sqrt(sv * sv + CHAIN_ROUND)) / norm
		g += chain_coef[o + 3] * v * v
	var o2: int = CHAIN_TERMS * 4
	var grp: float = sin(chain_coef[o2] * wx + chain_coef[o2 + 1] * wz + chain_coef[o2 + 2])
	return g * CHAIN_AMP * (0.675 + 0.325 * grp)


## Anteil der Hügelketten (0 … 1): ab dem Basislager, nicht im Gebirge, nicht auf dem Tafelberg.
static func chain_mask(r: float, mnt: float, m: float) -> float:
	return _smooth(CHAIN_FROM.x, CHAIN_FROM.x + CHAIN_FROM.y, r) * (1.0 - mnt) * (1.0 - m)


## Summe der Hügel-Terme (m, ohne Anhebung).
func hills(wx: float, wz: float) -> float:
	var h: float = 0.0
	for i: int in HILL_TERMS:
		var o: int = i * 6
		var u: float = hill_coef[o] * wx + hill_coef[o + 1] * wz + hill_coef[o + 4]
		var v: float = hill_coef[o + 2] * wx + hill_coef[o + 3] * wz + hill_coef[o + 5]
		h += hill_amp[i] * sin(u) * sin(v)
	return h


## Tafelberg-Anteil (0 … 1) mit Hangfuß; [param d] = Detailhöhe am Punkt (unregelmäßige Wand).
func mesa(wx: float, wz: float, d: float) -> float:
	var dx: float = wx - mesa_coef[0]
	var dz: float = wz - mesa_coef[1]
	var dist: float = sqrt(dx * dx + dz * dz)
	if dist > MESA_RADIUS * 1.8:
		return 0.0
	var th: float = atan2(dz, dx)
	var wob: float = 1.0 + 0.12 * sin(3.0 * th + mesa_coef[2]) + 0.06 * sin(7.0 * th + mesa_coef[3])
	var s: float = 1.0 - dist / (MESA_RADIUS * wob) + MESA_WARP * d
	var main: float = _smooth(0.0, MESA_EDGE, s)
	var talus: float = _smooth(-MESA_TALUS, MESA_EDGE, s)
	return (1.0 - MESA_TALUS_SHARE) * main + MESA_TALUS_SHARE * talus


## Fluss-Bezug am Punkt: (Lage entlang der Achse, Abstand zur Flussmitte senkrecht zur Kurve
## mit Vorzeichen, halbe Breite).
func river_frame(wx: float, wz: float) -> Vector3:
	var c: PackedFloat32Array = river_coef
	var u: float = c[0] * wx + c[1] * wz
	var v: float = -c[1] * wx + c[0] * wz - c[2]
	var a1: float = c[4] * u + c[5]
	var a2: float = c[7] * u + c[8]
	var vm: float = v - c[3] * sin(a1) - c[6] * sin(a2)
	var dv: float = c[3] * c[4] * cos(a1) + c[6] * c[7] * cos(a2)
	var half: float = (
		0.5 * lerpf(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX, 0.5 + 0.5 * sin(c[9] * u + c[10]))
	)
	return Vector3(u, vm / sqrt(1.0 + dv * dv), half)


## Anteil Flussbett (0 = Land, 1 = Bett).
func river_channel(wx: float, wz: float) -> float:
	var rv: Vector3 = river_frame(wx, wz)
	var mnt: float = mountain_mask(ring_ratio(wx, wz, sqrt(wx * wx + wz * wz)))
	mnt *= river_gap(absf(rv.y), rv.z)
	return 1.0 - _smooth(rv.z, rv.z + RIVER_BANK * (1.0 + GORGE * mnt), absf(rv.y))


## See-Anteil (0 … 1) zu Lage [param u] entlang und Abstand [param v] quer zur Flusskurve.
static func lake_mask(u: float, v: float) -> float:
	var eu: float = (u - LAKE_ALONG) / LAKE_RADII.x
	var ev: float = v / LAKE_RADII.y
	var e: float = sqrt(eu * eu + ev * ev)
	return 1.0 - _smooth(0.72, 1.0, e)


## Abstand (m) zum nächsten Flussufer (Mitte minus halbe Breite; negativ im Fluss).
func river_distance(wx: float, wz: float) -> float:
	if map != null:
		return map.shore_distance(wx, wz)
	var rv: Vector3 = river_frame(wx, wz)
	return absf(rv.y) - rv.z


## Weltpunkt auf der Flussmitte bei Lage [param u] entlang der Achse (Screenshots, Tests).
func river_point(u: float) -> Vector2:
	var c: PackedFloat32Array = river_coef
	var vm: float = c[2] + c[3] * sin(c[4] * u + c[5]) + c[6] * sin(c[7] * u + c[8])
	return Vector2(c[0] * u - c[1] * vm, c[1] * u + c[0] * vm)


## Detailhöhe (m), bilinear zwischen den Texeln (Texel i liegt bei x = i · 8 m).
func detail_at(wx: float, wz: float) -> float:
	var u: float = fposmod(wx, DETAIL_PERIOD) / DETAIL_TEXEL
	var v: float = fposmod(wz, DETAIL_PERIOD) / DETAIL_TEXEL
	var i0: int = floori(u)
	var j0: int = floori(v)
	var fx: float = u - i0
	var fz: float = v - j0
	var m: int = DETAIL_SIZE - 1
	var i1: int = (i0 + 1) & m
	var j1: int = (j0 + 1) & m
	i0 &= m
	j0 &= m
	var a: float = lerpf(detail[j0 * DETAIL_SIZE + i0], detail[j0 * DETAIL_SIZE + i1], fx)
	var b: float = lerpf(detail[j1 * DETAIL_SIZE + i0], detail[j1 * DETAIL_SIZE + i1], fx)
	return lerpf(a, b, fz)


## Glatte Schwelle wie GLSL `smoothstep` (in 64 bit).
static func _smooth(e0: float, e1: float, x: float) -> float:
	var t: float = clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# --- Abgeleitete Größen -------------------------------------------------------------------


## Steigung (dh/dx, dh/dz) per zentraler Differenz über [param eps] m.
func gradient(wx: float, wz: float, eps: float = 0.5) -> Vector2:
	var hx: float = height(wx + eps, wz) - height(wx - eps, wz)
	var hz: float = height(wx, wz + eps) - height(wx, wz - eps)
	return Vector2(hx, hz) / (2.0 * eps)


func normal(wx: float, wz: float, eps: float = 0.5) -> Vector3:
	var g: Vector2 = gradient(wx, wz, eps)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## Hangneigung in Grad.
func slope_deg(wx: float, wz: float) -> float:
	return atan(gradient(wx, wz).length()) / DEG


## Wasserspiegel (m) am Weltpunkt: im Bett des Nebenflusses dessen Spiegel (Stufen), sonst
## [constant WATER_LEVEL].
func water_level_at(wx: float, wz: float) -> float:
	if map != null:
		return WATER_LEVEL
	var w: float = trib.water_level_at(wx, wz)
	return WATER_LEVEL if is_nan(w) else w


## Wassertiefe (m, 0 auf dem Trockenen).
func water_depth(wx: float, wz: float) -> float:
	return maxf(water_level_at(wx, wz) - height(wx, wz), 0.0)


## true, wenn am Punkt ein Baum stehen kann (nicht tiefer als [constant TREE_MAX_DEPTH] im
## Wasser, nicht steiler als [constant TREE_MAX_SLOPE_DEG], nicht in der Werkssiedlung).
## [param s] = [method sample].
func tree_allowed(wx: float, wz: float, s: Vector2) -> bool:
	if map != null:
		if not map.forest_biome(wx, wz) or map.on_path(wx, wz) or map.on_stream(wx, wz):
			return false
	if s.x < WATER_LEVEL - TREE_MAX_DEPTH or s.x > TREE_LINE:
		return false
	if in_settlement(wx, wz, 6.0):
		return false
	if trib.blocks(wx, wz):
		return false
	if s.y > 0.5:
		return slope_deg(wx, wz) <= TREE_MAX_SLOPE_DEG
	return true


## Höchste und tiefste mögliche Geländehöhe (m), z. B. für Hüllquader.
func max_height() -> float:
	if map != null:
		return map.h_max
	var hs: float = 0.0
	for a: float in hill_amp:
		hs += a
	return (
		HILL_OFFSET
		+ hs
		+ detail_amp
		+ MESA_HEIGHT
		+ PLATEAU_LIFT
		+ MOUNTAIN_BASE
		+ MOUNTAIN_PEAK * RIDGE_MASS.y
		+ CHAIN_AMP
		+ FarRelief.max_height()
	)


func min_height() -> float:
	if map != null:
		return map.h_min
	var hs: float = 0.0
	for a: float in hill_amp:
		hs += a
	return minf(LAKE_BED, HILL_OFFSET - hs - detail_amp)


## Abstand entlang des Strahls bis zum Gelände (−1 ohne Treffer bis [param max_dist]).
## [param from] und [param dir] (normiert) sind lokal zum Bezugspunkt (ox, oz).
func ray_hit(ox: float, oz: float, from: Vector3, dir: Vector3, max_dist: float) -> float:
	var above: float = from.y - height(ox + from.x, oz + from.z)
	if above <= 0.0:
		return 0.0
	var t0: float = 0.0
	var t: float = 0.0
	while t < max_dist:
		var step: float = clampf(maxf(above, 0.0) * 0.5, 0.25, 6.0 + t * 0.02)
		t = minf(t + step, max_dist)
		var p: Vector3 = from + dir * t
		above = p.y - height(ox + p.x, oz + p.z)
		if above <= 0.0:
			var lo: float = t0
			var hi: float = t
			for _i: int in 18:
				var mid: float = (lo + hi) * 0.5
				var q: Vector3 = from + dir * mid
				if q.y - height(ox + q.x, oz + q.z) > 0.0:
					lo = mid
				else:
					hi = mid
			return hi
		t0 = t
	return -1.0


# --- Shader ---------------------------------------------------------------------------------


## Detailkachel als Bild (FORMAT_RF, 256 × 256) für `texelFetch` im Shader.
func detail_image() -> Image:
	return Image.create_from_data(
		DETAIL_SIZE, DETAIL_SIZE, false, Image.FORMAT_RF, detail.to_byte_array()
	)


## Uniforms für `terrain.gdshaderinc` (Namen wie dort; die Textur setzt die Welt).
func shader_params() -> Dictionary:
	var out: Dictionary = trib.shader_params()
	out.merge(far.shader_params())
	out.merge(_own_params())
	if map != null:
		out.merge(map.shader_params())
	return out


func _own_params() -> Dictionary:
	return {
		"terrain_hill_coef": hill_coef,
		"terrain_hill_amp": hill_amp,
		"terrain_river_coef": river_coef,
		"terrain_mesa_coef": mesa_coef,
		"terrain_ring_coef": ring_coef,
		"terrain_ridge_coef": ridge_coef,
		"terrain_hill_offset": HILL_OFFSET,
		"terrain_water_level": WATER_LEVEL,
		"terrain_beds": Vector3(RIVER_BED, LAKE_BED, VALLEY_FLOOR),
		"terrain_flat": Vector2(FLAT_RADIUS, RELIEF_RADIUS),
		"terrain_pad": Vector4(PAD_CENTER.x, PAD_CENTER.y, PAD_HALF.x, PAD_HALF.y),
		"terrain_pad_margin": PAD_MARGIN,
		"terrain_river_shape": Vector4(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX, RIVER_BANK, VALLEY_WIDTH),
		"terrain_lake": Vector3(LAKE_ALONG, LAKE_RADII.x, LAKE_RADII.y),
		"terrain_mesa_shape": Vector4(MESA_RADIUS, MESA_HEIGHT, MESA_EDGE, MESA_TALUS),
		"terrain_mesa_extra": Vector2(MESA_TALUS_SHARE, MESA_WARP),
		"terrain_ring": Vector4(RING_RADIUS, RING_WOBBLE.x, RING_WOBBLE.y, PLATEAU_LIFT),
		"terrain_ring_step": RING_STEP,
		"terrain_gorge": GORGE,
		"terrain_lifts": Vector2(MOUNTAIN_BASE, MOUNTAIN_PEAK),
		"terrain_zones": Vector3(CLOUD_FOREST, TREE_LINE, SNOW_LINE),
		"terrain_chain_coef": chain_coef,
		"terrain_chain": Vector4(CHAIN_AMP, CHAIN_ROUND, CHAIN_FROM.x, CHAIN_FROM.y),
		"terrain_chain_warp": CHAIN_WARP,
		"terrain_ridge_shape": ridge_shape,
		"terrain_ridge_extra": Vector4(RIDGE_ROUND, RIDGE_WARP.x, RIDGE_MASS.x, RIDGE_MASS.y),
		"terrain_river_gap": Vector2(RIVER_GAP, FAR_VALLEY_WIDEN),
	}

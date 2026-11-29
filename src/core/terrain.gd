class_name Terrain
extends RefCounted
## Höhenfeld der freien Welt (M5.5 Teil 2, Konzept `docs/FREIE_WELT.md` 6.1). Reine Logik,
## keine Nodes, threadfähig (nach dem Bau nur Lesezugriffe).
##
##   Höhe(x, z) = Ebnung(r) · [ Fluss( Hügel + Detail ) + Hochland + Gebirge + Tafelberge ]
##
## - **Hügel** (analytisch, identisch in GDScript und GLSL `terrain.gdshaderinc`): Summe aus
##   [constant HILL_TERMS] gedrehten Sinus-Produkten mit Wellenlängen 1,2–16 km, angehoben um
##   [constant HILL_OFFSET], damit nur die Senken an den Wasserspiegel reichen.
## - **Detail** (gebacken): kachelbare [constant DETAIL_SIZE]²-Kachel à [constant DETAIL_TEXEL] m
##   (Periode [constant DETAIL_PERIOD] m = Raster des [WorldOrigin]), Wertrauschen mit fünf
##   Oktaven (512 m … 32 m). Die CPU interpoliert bilinear genau wie der Shader mit `texelFetch`.
## - **Flussarme:** zwei Scharen mäandernder Rinnen (Abstand zu einer Sinuskurve, je Schar
##   periodisch wiederholt), 30–60 m breit; im Bett liegt die Höhe auf [constant RIVER_BED].
## - **Tafelberge:** wo eine zweite, langwellige Sinus-Summe (mit Detail-Rauschen am Rand) eine
##   Schwelle überschreitet, hebt ein steiles `smoothstep` ein Plateau um 160–420 m an.
## - **Regionen** (Nachtrag 6.1b, User-Feedback): Tiefland mit Hügeln und Flussarmen um den
##   Start; weiter draußen **Hochland** (Plateau +[constant HIGHLAND_LIFT] m, nur hier stehen
##   die Tafelberge) und ab ~60 km **Gebirgszüge** mit Graten bis 2.500 m (Schnee zeichnet der
##   Shader). Beide Masken kommen aus sehr langwelligen Sinus-Summen; in den Bergen enden die
##   Flussarme. Über der Baumgrenze [constant TREE_LINE] stehen keine Bäume.
## - **Wasser** steht überall, wo die Höhe unter [constant WATER_LEVEL] liegt (Seen, Tümpel,
##   Flussarme); ein Wasserspiegel für die ganze Welt, unabhängig von der Rodung.
## - **Schutzzone:** bis [constant FLAT_RADIUS] um den Ursprung ist alles eben (Höhe 0) und
##   trocken, das Relief setzt bis [constant RELIEF_RADIUS] ein; Tafelberge erst ab
##   [constant MESA_FREE].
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
const RIVER_BED: float = -5.0
## Keine Bäume in Wasser tiefer als das und an Hängen steiler als das (Konzept 6.2).
const TREE_MAX_DEPTH: float = 0.3
const TREE_MAX_SLOPE_DEG: float = 40.0
## Baumgrenze (m); darunter ab [constant CLOUD_FOREST] Bergnebelwald (kleinere Bäume).
const TREE_LINE: float = 1100.0
const CLOUD_FOREST: float = 400.0
## Schneegrenze (m) für den Shader (mit Rauschen ±250 m).
const SNOW_LINE: float = 1750.0
const FLAT_RADIUS: float = 120.0
const RELIEF_RADIUS: float = 450.0
const MESA_FREE: float = 600.0
const MESA_FULL: float = 1500.0
const HILL_TERMS: int = 5
const HILL_WAVE_MIN: float = 1200.0
const HILL_WAVE_MAX: float = 16000.0
const HILL_AMP: float = 10.0
const HILL_OFFSET: float = 20.0
const MESA_WAVES: int = 3
const MESA_WAVE_MIN: float = 5200.0
const MESA_WAVE_MAX: float = 9000.0
## Schwelle der Tafelberg-Summe (Mittel von drei Sinus) und Breite der Wand (in s).
const MESA_THRESHOLD: float = 0.76
const MESA_EDGE: float = 0.035
const MESA_TALUS: float = 0.06
const MESA_TALUS_SHARE: float = 0.15
## Detail-Rauschen am Plateaurand (s je Meter Detailhöhe): unregelmäßige Wände.
const MESA_WARP: float = 0.0016
const MESA_HEIGHT_MIN: float = 160.0
const MESA_HEIGHT_MAX: float = 420.0
const MESA_HEIGHT_WAVE: float = 21000.0
## Flussarme je Schar: Abstand der Rinnen (m), Mäander (Amplitude, Wellenlänge) ×2.
const RIVER_FAMILIES: int = 2
const RIVER_SPACING: Array[float] = [9100.0, 12700.0]
const RIVER_MEANDER: Array[Vector4] = [
	Vector4(820.0, 5300.0, 230.0, 1350.0),
	Vector4(980.0, 6900.0, 260.0, 1700.0),
]
const RIVER_WIDTH_MIN: float = 30.0
const RIVER_WIDTH_MAX: float = 60.0
const RIVER_WIDTH_WAVE: float = 7300.0
const RIVER_BANK: float = 45.0
## Regionen: je drei Wellen (Wellenlängen min/max), Schwelle (Beginn, voll), ab Abstand (m).
const HIGHLAND_WAVES: Vector2 = Vector2(40000.0, 90000.0)
const HIGHLAND_STEP: Vector2 = Vector2(0.22, 0.42)
const HIGHLAND_RADIUS: Vector2 = Vector2(8000.0, 18000.0)
const HIGHLAND_LIFT: float = 120.0
const MOUNTAIN_WAVES: Vector2 = Vector2(150000.0, 350000.0)
const MOUNTAIN_STEP: Vector2 = Vector2(0.45, 0.68)
const MOUNTAIN_RADIUS: Vector2 = Vector2(50000.0, 110000.0)
## Gebirge: Sockel und Gratshöhe (m), Grate aus vier Wellen 3–14 km.
const MOUNTAIN_BASE: float = 700.0
const MOUNTAIN_PEAK: float = 1800.0
const RIDGE_TERMS: int = 4
const RIDGE_WAVES: Vector2 = Vector2(3000.0, 14000.0)
const DEG: float = PI / 180.0

static var _cache: Dictionary[int, Terrain] = {}

var seed_value: int = 0
## Detailkachel (Zeilen nach z, Spalten nach x), Werte in m.
var detail: PackedFloat32Array = PackedFloat32Array()
## Je Hügel-Term: k1x, k1z, k2x, k2z, Phase 1, Phase 2 (float32-gerundet wie im Shader).
var hill_coef: PackedFloat32Array = PackedFloat32Array()
var hill_amp: PackedFloat32Array = PackedFloat32Array()
## Je Tafelberg-Welle: kx, kz, Phase; dazu die Höhenwelle: kx, kz, Phase.
var mesa_coef: PackedFloat32Array = PackedFloat32Array()
var mesa_height_coef: PackedFloat32Array = PackedFloat32Array()
## Je Flussschar: Richtung x, z, Abstand, A1, k1, φ1, A2, k2, φ2, kw, φw (11 Werte).
var river_coef: PackedFloat32Array = PackedFloat32Array()
## Je Regionswelle (3 Hochland, dann 3 Gebirge): kx, kz, Phase.
var region_coef: PackedFloat32Array = PackedFloat32Array()
## Je Grat: kx, kz, Phase, Gewicht (Gewichte summieren zu 1).
var ridge_coef: PackedFloat32Array = PackedFloat32Array()
## Größte Detail-Auslenkung (m).
var detail_amp: float = 0.0


func _init(p_seed: int = 0) -> void:
	seed_value = p_seed
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(p_seed * 7919 + 11)
	var hc: PackedFloat32Array = PackedFloat32Array()
	for i: int in HILL_TERMS:
		var a: float = rng.randf() * TAU
		# Wellenlängen log-gleichverteilt zwischen 3 und 40 km.
		var l1: float = HILL_WAVE_MIN * pow(HILL_WAVE_MAX / HILL_WAVE_MIN, rng.randf())
		var l2: float = HILL_WAVE_MIN * pow(HILL_WAVE_MAX / HILL_WAVE_MIN, rng.randf())
		var k1: float = TAU / l1
		var k2: float = TAU / l2
		hc.append_array(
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
	hill_coef = hc
	for _i: int in MESA_WAVES:
		var a: float = rng.randf() * TAU
		var k: float = TAU / lerpf(MESA_WAVE_MIN, MESA_WAVE_MAX, rng.randf())
		mesa_coef.append_array(PackedFloat32Array([cos(a) * k, sin(a) * k, rng.randf() * TAU]))
	var ah: float = rng.randf() * TAU
	var kh: float = TAU / MESA_HEIGHT_WAVE
	mesa_height_coef = PackedFloat32Array([cos(ah) * kh, sin(ah) * kh, rng.randf() * TAU])
	var base_angle: float = rng.randf() * TAU
	for f: int in RIVER_FAMILIES:
		var a: float = base_angle + f * (PI * 0.5 + rng.randf_range(-0.35, 0.35))
		var m: Vector4 = RIVER_MEANDER[f]
		(
			river_coef
			. append_array(
				PackedFloat32Array(
					[
						cos(a),
						sin(a),
						RIVER_SPACING[f],
						m.x,
						TAU / m.y,
						rng.randf() * TAU,
						m.z,
						TAU / m.w,
						rng.randf() * TAU,
						TAU / RIVER_WIDTH_WAVE,
						rng.randf() * TAU,
					]
				)
			)
		)
	_build_detail(rng)
	_build_regions(rng)


## Regionswellen und Grate (nach der Detailkachel gewürfelt, damit diese gleich bleibt).
func _build_regions(rng: RandomNumberGenerator) -> void:
	for spec: Vector2 in [HIGHLAND_WAVES, MOUNTAIN_WAVES]:
		for _i: int in 3:
			var a: float = rng.randf() * TAU
			var k: float = TAU / lerpf(spec.x, spec.y, rng.randf())
			region_coef.append_array(
				PackedFloat32Array([cos(a) * k, sin(a) * k, rng.randf() * TAU])
			)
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
	if not _cache.has(p_seed):
		_cache[p_seed] = Terrain.new(p_seed)
	return _cache[p_seed]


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


## (Höhe, Steilzone) am Weltpunkt: Steilzone = 1, wenn der Punkt an einer Tafelberg-Wand, einem
## Flussufer oder im Gebirge liegt (nur dort kann es steiler als [constant TREE_MAX_SLOPE_DEG]
## werden).
func sample(wx: float, wz: float) -> Vector2:
	var r2: float = wx * wx + wz * wz
	if r2 <= FLAT_RADIUS * FLAT_RADIUS:
		return Vector2.ZERO
	var r: float = sqrt(r2)
	var d: float = detail_at(wx, wz)
	var base: float = HILL_OFFSET + hills(wx, wz) + d
	var mnt: float = mountain_mask(wx, wz, r)
	var hl: float = highland_mask(wx, wz, r)
	var channel: float = river_channel(wx, wz) * (1.0 - mnt)
	base = lerpf(base, RIVER_BED, channel)
	var steep: float = 1.0 if channel > 0.002 and channel < 0.998 else 0.0
	var lift: float = hl * HIGHLAND_LIFT
	if mnt > 0.0:
		lift += mnt * (MOUNTAIN_BASE + MOUNTAIN_PEAK * ridges(wx, wz))
		steep = 1.0
	base += lift * (1.0 - channel)
	var zone: float = _smooth(MESA_FREE, MESA_FULL, r) * hl * (1.0 - mnt)
	if zone > 0.0:
		var s: float = mesa_field(wx, wz) + MESA_WARP * d
		var lo: float = MESA_THRESHOLD - MESA_TALUS
		if s > lo:
			var main: float = _smooth(MESA_THRESHOLD, MESA_THRESHOLD + MESA_EDGE, s)
			var talus: float = _smooth(lo, MESA_THRESHOLD + MESA_EDGE, s)
			var m: float = (1.0 - MESA_TALUS_SHARE) * main + MESA_TALUS_SHARE * talus
			base += m * mesa_height(wx, wz) * zone * (1.0 - channel)
			if main > 0.001 and main < 0.999:
				steep = 1.0
	return Vector2(base * _smooth(FLAT_RADIUS, RELIEF_RADIUS, r), steep)


## Mittel dreier Regionswellen ab Index [param first] (−1 … 1).
func _region_field(wx: float, wz: float, first: int) -> float:
	var s: float = 0.0
	for i: int in range(first, first + 3):
		var o: int = i * 3
		s += sin(region_coef[o] * wx + region_coef[o + 1] * wz + region_coef[o + 2])
	return s / 3.0


## Hochland-Anteil (0 … 1) am Punkt; [param r] = Abstand vom Ursprung.
func highland_mask(wx: float, wz: float, r: float) -> float:
	var near: float = _smooth(HIGHLAND_RADIUS.x, HIGHLAND_RADIUS.y, r)
	if near <= 0.0:
		return 0.0
	return _smooth(HIGHLAND_STEP.x, HIGHLAND_STEP.y, _region_field(wx, wz, 0)) * near


## Gebirgs-Anteil (0 … 1) am Punkt.
func mountain_mask(wx: float, wz: float, r: float) -> float:
	var near: float = _smooth(MOUNTAIN_RADIUS.x, MOUNTAIN_RADIUS.y, r)
	if near <= 0.0:
		return 0.0
	return _smooth(MOUNTAIN_STEP.x, MOUNTAIN_STEP.y, _region_field(wx, wz, 3)) * near


## Grate (0 … 1): gewichtete Summe aus (1 − |sin|)², spitz an den Nulldurchgängen.
func ridges(wx: float, wz: float) -> float:
	var g: float = 0.0
	for i: int in RIDGE_TERMS:
		var o: int = i * 4
		var v: float = (
			1.0 - absf(sin(ridge_coef[o] * wx + ridge_coef[o + 1] * wz + ridge_coef[o + 2]))
		)
		g += ridge_coef[o + 3] * v * v
	return g


## Summe der Hügel-Terme (m, ohne Anhebung).
func hills(wx: float, wz: float) -> float:
	var h: float = 0.0
	for i: int in HILL_TERMS:
		var o: int = i * 6
		var u: float = hill_coef[o] * wx + hill_coef[o + 1] * wz + hill_coef[o + 4]
		var v: float = hill_coef[o + 2] * wx + hill_coef[o + 3] * wz + hill_coef[o + 5]
		h += hill_amp[i] * sin(u) * sin(v)
	return h


## Mittel der Tafelberg-Wellen (−1 … 1).
func mesa_field(wx: float, wz: float) -> float:
	var s: float = 0.0
	for i: int in MESA_WAVES:
		var o: int = i * 3
		s += sin(mesa_coef[o] * wx + mesa_coef[o + 1] * wz + mesa_coef[o + 2])
	return s / float(MESA_WAVES)


## Plateauhöhe eines Tafelbergs an der Stelle (m).
func mesa_height(wx: float, wz: float) -> float:
	var c: PackedFloat32Array = mesa_height_coef
	var w: float = 0.5 + 0.5 * sin(c[0] * wx + c[1] * wz + c[2])
	return lerpf(MESA_HEIGHT_MIN, MESA_HEIGHT_MAX, w)


## Anteil Flussbett (0 = Land, 1 = Bett) beider Scharen.
func river_channel(wx: float, wz: float) -> float:
	var ch: float = 0.0
	for f: int in RIVER_FAMILIES:
		var c: int = f * 11
		var dx: float = river_coef[c]
		var dz: float = river_coef[c + 1]
		var u: float = dx * wx + dz * wz
		var v: float = -dz * wx + dx * wz
		var a1: float = river_coef[c + 4] * u + river_coef[c + 5]
		var a2: float = river_coef[c + 7] * u + river_coef[c + 8]
		var vm: float = v - river_coef[c + 3] * sin(a1) - river_coef[c + 6] * sin(a2)
		var dv: float = (
			river_coef[c + 3] * river_coef[c + 4] * cos(a1)
			+ river_coef[c + 6] * river_coef[c + 7] * cos(a2)
		)
		var period: float = river_coef[c + 2]
		var dist: float = absf(fposmod(vm + period * 0.5, period) - period * 0.5)
		dist /= sqrt(1.0 + dv * dv)
		var half: float = (
			0.5
			* lerpf(
				RIVER_WIDTH_MIN,
				RIVER_WIDTH_MAX,
				0.5 + 0.5 * sin(river_coef[c + 9] * u + river_coef[c + 10])
			)
		)
		ch = maxf(ch, 1.0 - _smooth(half, half + RIVER_BANK, dist))
	return ch


## Abstand (m) zum nächsten Flussufer (Mitte minus halbe Breite; negativ im Fluss). In der
## Ebnung um den Start und in den Bergen (dort enden die Flussarme) INF.
func river_distance(wx: float, wz: float) -> float:
	var best: float = INF
	for f: int in RIVER_FAMILIES:
		var c: int = f * 11
		var dx: float = river_coef[c]
		var dz: float = river_coef[c + 1]
		var u: float = dx * wx + dz * wz
		var v: float = -dz * wx + dx * wz
		var a1: float = river_coef[c + 4] * u + river_coef[c + 5]
		var a2: float = river_coef[c + 7] * u + river_coef[c + 8]
		var vm: float = v - river_coef[c + 3] * sin(a1) - river_coef[c + 6] * sin(a2)
		var dv: float = (
			river_coef[c + 3] * river_coef[c + 4] * cos(a1)
			+ river_coef[c + 6] * river_coef[c + 7] * cos(a2)
		)
		var period: float = river_coef[c + 2]
		var dist: float = absf(fposmod(vm + period * 0.5, period) - period * 0.5)
		dist /= sqrt(1.0 + dv * dv)
		var half: float = (
			0.5
			* lerpf(
				RIVER_WIDTH_MIN,
				RIVER_WIDTH_MAX,
				0.5 + 0.5 * sin(river_coef[c + 9] * u + river_coef[c + 10])
			)
		)
		best = minf(best, dist - half)
	var r: float = sqrt(wx * wx + wz * wz)
	if r <= RELIEF_RADIUS or mountain_mask(wx, wz, r) > 0.02:
		return INF
	return best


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


## Wassertiefe (m, 0 auf dem Trockenen).
func water_depth(wx: float, wz: float) -> float:
	return maxf(WATER_LEVEL - height(wx, wz), 0.0)


## true, wenn am Punkt ein Baum stehen kann (nicht tiefer als [constant TREE_MAX_DEPTH] im
## Wasser, nicht steiler als [constant TREE_MAX_SLOPE_DEG]). [param s] = [method sample].
func tree_allowed(wx: float, wz: float, s: Vector2) -> bool:
	if s.x < WATER_LEVEL - TREE_MAX_DEPTH or s.x > TREE_LINE:
		return false
	if s.y > 0.5:
		return slope_deg(wx, wz) <= TREE_MAX_SLOPE_DEG
	return true


## Höchste und tiefste mögliche Geländehöhe (m), z. B. für Hüllquader.
func max_height() -> float:
	var hs: float = 0.0
	for a: float in hill_amp:
		hs += a
	return (
		HILL_OFFSET
		+ hs
		+ detail_amp
		+ HIGHLAND_LIFT
		+ MESA_HEIGHT_MAX
		+ MOUNTAIN_BASE
		+ MOUNTAIN_PEAK
	)


func min_height() -> float:
	var hs: float = 0.0
	for a: float in hill_amp:
		hs += a
	return minf(RIVER_BED, HILL_OFFSET - hs - detail_amp)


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
	return {
		"terrain_hill_coef": hill_coef,
		"terrain_hill_amp": hill_amp,
		"terrain_mesa_coef": mesa_coef,
		"terrain_mesa_height_coef": mesa_height_coef,
		"terrain_river_coef": river_coef,
		"terrain_hill_offset": HILL_OFFSET,
		"terrain_water_level": WATER_LEVEL,
		"terrain_river_bed": RIVER_BED,
		"terrain_flat": Vector2(FLAT_RADIUS, RELIEF_RADIUS),
		"terrain_mesa_zone": Vector2(MESA_FREE, MESA_FULL),
		"terrain_mesa_shape": Vector4(MESA_THRESHOLD, MESA_EDGE, MESA_TALUS, MESA_TALUS_SHARE),
		"terrain_mesa_warp": MESA_WARP,
		"terrain_mesa_heights": Vector2(MESA_HEIGHT_MIN, MESA_HEIGHT_MAX),
		"terrain_river_shape": Vector3(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX, RIVER_BANK),
		"terrain_region_coef": region_coef,
		"terrain_ridge_coef": ridge_coef,
		"terrain_highland":
		Vector4(HIGHLAND_STEP.x, HIGHLAND_STEP.y, HIGHLAND_RADIUS.x, HIGHLAND_RADIUS.y),
		"terrain_mountain":
		Vector4(MOUNTAIN_STEP.x, MOUNTAIN_STEP.y, MOUNTAIN_RADIUS.x, MOUNTAIN_RADIUS.y),
		"terrain_lifts": Vector3(HIGHLAND_LIFT, MOUNTAIN_BASE, MOUNTAIN_PEAK),
		"terrain_zones": Vector3(CLOUD_FOREST, TREE_LINE, SNOW_LINE),
	}

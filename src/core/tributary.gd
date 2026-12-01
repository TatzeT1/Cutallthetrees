class_name Tributary
extends RefCounted
## Nebenfluss mit Schlucht, Stromschnellen und Wasserfällen (Playtest-Runde 2, Paket W2).
## Reine Logik, keine Nodes, threadfähig (nach dem Bau nur Lesezugriffe). Teil des [Terrain]
## (dort in [method Terrain.sample] eingerechnet); dieselbe Formel rechnet
## `terrain.gdshaderinc` auf der GPU (Uniforms aus [method shader_params]).
##
## Der Bach entspringt am Fuß des Bergkranzes und fließt in der Lücke zwischen zwei
## Hauptstraßen ([method ClearingPattern.spoke_angles_for]) zum großen Fluss, den er genau dort
## erreicht, wo seine Achse das andere Ufer verlässt ([member a_mouth]). Entlang der Achse
## (Lage a = Abstand von der Kesselmitte) steigt der Wasserspiegel in Stufen
## ([constant RISERS]): kurze Stufen sind Wasserfälle (die Welt setzt dort das Wasserfall-Set
## des Dschungel-Kits), lange sind Stromschnellen. Damit der Bach auf über 50 m Höhe Wasser
## führen kann, hebt ein Höhenrücken das Land beidseits an (Hügelkette mit sanften Flanken),
## in den der Bach eine Schlucht mit steilen Wänden schneidet. Die Schlucht ist nach unten
## immer offen (Stufen hinab fällt man), man kann also nicht eingeschlossen werden.

## Quelle: Anteil des (gewellten) Innenradius des Bergkranzes auf der Achse.
const SOURCE_SHARE: float = 0.96
## Mäander quer zur Achse: (Amplitude m, Wellenlänge m) × 2.
const MEANDER: Vector4 = Vector4(22.0, 560.0, 8.0, 210.0)
## Halbe Breite des Bachs oben (= halbe Breite des Wasserfall-Sets, 8 m) und an der Mündung (m).
const HALF_UPPER: float = 4.0
const HALF_MOUTH: float = 8.0
## Böschung des Bachbetts (m) und Tiefe des Betts unter dem Wasserspiegel (m).
const BANK: float = 2.5
const BED_DEPTH: float = 1.5
## Schluchtboden so hoch über dem Wasser (m), mindestens auf der Aue ([constant
## Terrain.VALLEY_FLOOR]).
const FLOOR_ABOVE: float = 0.7
## Schlucht: halbe Breite des Bodens, Breite der Wand, Tiefe (m, ohne Stufen-Zuschlag).
const RAVINE_HALF: float = 17.0
const RAVINE_WALL: float = 6.0
const RAVINE_DEPTH: float = 13.0
## An den Fällen ist die Schlucht so viel (m) schmaler (Klippen des Kits links und rechts füllen
## die Stufe), Übergang über diese Länge (m, von, bis).
const RAVINE_NARROW: float = 5.0
const NARROW_REACH: Vector2 = Vector2(14.0, 40.0)
## Höhenrücken: Breite der Flanke (m) neben der Schlucht und Glättung der Stufen (m) –
## der Rücken folgt einem Wasserspiegel, der jede Stufe über diese Länge vorwegnimmt.
const RIDGE_FLANK: float = 240.0
const RIDGE_SMOOTH: float = 220.0
## Weichheit des Maximums aus Land und Rücken (m).
const SMAX_K: float = 14.0
## Halbe Breite des Bachs am Becken unter einem Fall (Becken des Kits, Radius ~6,4 m).
const POOL_HALF: float = 6.6
## Becken-Mitte so weit (m) unterhalb der Kante ([constant LIP_TO_POOL]) und Bereich (m).
const LIP_TO_POOL: float = 4.2
const POOL_REACH: Vector2 = Vector2(6.0, 10.0)
## Hinter der Quelle steigt der Schluchtboden so steil an (Quellkessel).
const HEAD_SLOPE: float = 0.8
## Stufen von der Mündung aufwärts: (Lage als Anteil Mündung → Quelle, Hub m, Länge m).
## Länge ≤ [constant FALL_LENGTH_MAX] = Wasserfall; die Hübe passen zum Kit (Kante 1 m über dem
## Fall, Fälle 10/5/20 m: 11 = 10 + 1, 16 = 10 + 5 + 1, 21 = 20 + 1).
const RISERS: Array[Vector3] = [
	Vector3(0.24, 11.0, 3.5),
	Vector3(0.35, 3.0, 55.0),
	Vector3(0.50, 16.0, 3.5),
	Vector3(0.60, 2.5, 45.0),
	Vector3(0.75, 21.0, 3.5),
	Vector3(0.86, 3.0, 60.0),
]
const FALL_LENGTH_MAX: float = 4.0
## Die Kante liegt so weit (m) unterhalb des Stufenbeginns.
const LIP_OFFSET: float = 0.5
## Suche der Mündung: Start, Schritt und Ende entlang der Achse (m).
const MOUTH_SCAN: Vector3 = Vector3(60.0, 2.0, 900.0)

## Achse und Mäander: Richtung x, z, A1, k1, φ1, A2, k2, φ2, Mündung a, Quelle a (float32).
var coef: PackedFloat32Array = PackedFloat32Array()
## Je Stufe: Beginn a, Ende a, Hub (float32).
var risers: PackedFloat32Array = PackedFloat32Array()


## Ein Wasserfall des Bachs (Lage der Kante, Richtung bachab, Spiegel oben und unten).
class Fall:
	extends RefCounted
	## Lage der Kante entlang der Achse (m).
	var a: float = 0.0
	## Kante auf der Bachmitte (Welt-x/z) und Richtung bachab (Einheitsvektor).
	var lip: Vector2 = Vector2.ZERO
	var down: Vector2 = Vector2.DOWN
	var top: float = 0.0
	var bottom: float = 0.0

	func drop() -> float:
		return top - bottom

	## Mitte des Beckens (Welt-x/z).
	func pool() -> Vector2:
		return lip + down * LIP_TO_POOL


## Baut den Bach für [param terrain] (Fluss und Bergkranz müssen dort schon stehen) zwischen den
## Hauptstraßen des Seeds [param p_seed].
func _init(terrain: Terrain = null, p_seed: int = 0) -> void:
	if terrain == null:
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["tributary", p_seed])
	var th: float = gap_angle(ClearingPattern.spoke_angles_for(p_seed), -PI * 0.5)
	var dx: float = cos(th)
	var dz: float = sin(th)
	coef = PackedFloat32Array(
		[
			dx,
			dz,
			MEANDER.x,
			TAU / MEANDER.y,
			rng.randf() * TAU,
			MEANDER.z,
			TAU / MEANDER.w,
			rng.randf() * TAU,
			0.0,
			0.0,
		]
	)
	var src: float = terrain.ring_ratio(dx, dz, 1.0)
	var a_src: float = SOURCE_SHARE / maxf(src, 1e-6)
	coef[9] = a_src
	coef[8] = _find_mouth(terrain)
	var am: float = coef[8]
	var span: float = coef[9] - am
	for r: Vector3 in RISERS:
		var at: float = am + r.x * span
		risers.append_array(PackedFloat32Array([at, at + r.z, r.y]))


## Mitte der Lücke zwischen zwei Hauptstraßen, in der der Winkel [param want] liegt.
static func gap_angle(spokes: PackedFloat64Array, want: float) -> float:
	if spokes.is_empty():
		return want
	var below: float = -INF
	var above: float = INF
	for s: float in spokes:
		var d: float = wrapf(s - want, -PI, PI)
		if d <= 0.0:
			below = maxf(below, d)
		else:
			above = minf(above, d)
	if is_inf(below) or is_inf(above):
		return want
	return wrapf(want + 0.5 * (below + above), -PI, PI)


## Erste Lage entlang der Bachmitte hinter dem großen Fluss (Ausfluss aus dessen Bett).
func _find_mouth(terrain: Terrain) -> float:
	var a: float = MOUTH_SCAN.x
	var wet: bool = false
	while a < MOUTH_SCAN.z:
		var p: Vector2 = point(a)
		var inside: bool = terrain.river_distance(p.x, p.y) < 0.0
		if inside:
			wet = true
		elif wet:
			return a
		a += MOUTH_SCAN.y
	return MOUTH_SCAN.x


## false beim leeren Bach (Gelände mit Blender-Karte): keine Fälle, kein Bett, nichts blockiert.
func active() -> bool:
	return not coef.is_empty()


func a_mouth() -> float:
	return 0.0 if coef.is_empty() else coef[8]


func a_source() -> float:
	return 0.0 if coef.is_empty() else coef[9]


## Bachmitte (Welt-x/z) bei Lage [param a] entlang der Achse.
func point(a: float) -> Vector2:
	var c: PackedFloat32Array = coef
	var vc: float = c[2] * sin(c[3] * a + c[4]) + c[5] * sin(c[6] * a + c[7])
	return Vector2(c[0] * a - c[1] * vc, c[1] * a + c[0] * vc)


## Richtung bachauf (Einheitsvektor, Welt-x/z) bei Lage [param a].
func tangent(a: float) -> Vector2:
	var c: PackedFloat32Array = coef
	var dv: float = c[2] * c[3] * cos(c[3] * a + c[4]) + c[5] * c[6] * cos(c[6] * a + c[7])
	return Vector2(c[0] - c[1] * dv, c[1] + c[0] * dv).normalized()


## Bezug am Punkt: (Lage a entlang der Achse, Abstand zur Bachmitte mit Vorzeichen, halbe
## Breite des Bachs).
func frame(wx: float, wz: float) -> Vector3:
	var c: PackedFloat32Array = coef
	var a: float = c[0] * wx + c[1] * wz
	var v: float = -c[1] * wx + c[0] * wz
	var a1: float = c[3] * a + c[4]
	var a2: float = c[6] * a + c[7]
	var vc: float = c[2] * sin(a1) + c[5] * sin(a2)
	var dv: float = c[2] * c[3] * cos(a1) + c[5] * c[6] * cos(a2)
	return Vector3(a, (v - vc) / sqrt(1.0 + dv * dv), half_width(a))


## Halbe Breite (m) des Bachs bei [param a]: breit an der Mündung, schmal oben, weiter an den
## Becken, an der Quelle 0.
func half_width(a: float) -> float:
	var am: float = coef[8]
	var hw: float = lerpf(HALF_MOUTH, HALF_UPPER, Terrain._smooth(am, am + 160.0, a))
	var pool: float = 0.0
	for i: int in RISERS.size():
		var o: int = i * 3
		if risers[o + 1] - risers[o] <= FALL_LENGTH_MAX:
			var pc: float = risers[o] - LIP_OFFSET - LIP_TO_POOL
			pool = maxf(pool, 1.0 - Terrain._smooth(POOL_REACH.x, POOL_REACH.y, absf(a - pc)))
	hw += (POOL_HALF - HALF_UPPER) * pool
	return hw * (1.0 - Terrain._smooth(coef[9] - 40.0, coef[9], a))


## Wasserspiegel (m) bei Lage [param a] (an der Mündung [constant Terrain.WATER_LEVEL]).
func level(a: float) -> float:
	var w: float = Terrain.WATER_LEVEL
	for i: int in RISERS.size():
		var o: int = i * 3
		w += risers[o + 2] * Terrain._smooth(risers[o], risers[o + 1], a)
	return w


## Wasserspiegel, der jede Stufe über [constant RIDGE_SMOOTH] vorwegnimmt (≥ [method level]).
func ridge_level(a: float) -> float:
	var w: float = Terrain.WATER_LEVEL
	for i: int in RISERS.size():
		var o: int = i * 3
		w += risers[o + 2] * Terrain._smooth(risers[o] - RIDGE_SMOOTH, risers[o], a)
	return w


## Schluchtboden (m) bei [param a].
func floor_at(a: float) -> float:
	var head: float = maxf(a - coef[9], 0.0) * HEAD_SLOPE
	return maxf(level(a) + FLOOR_ABOVE, Terrain.VALLEY_FLOOR) + head


## Oberkante des Höhenrückens (m) bei [param a].
func ridge_top(a: float) -> float:
	var am: float = coef[8]
	var depth: float = RAVINE_DEPTH * Terrain._smooth(am + 30.0, am + 220.0, a)
	var head: float = maxf(a - coef[9], 0.0) * HEAD_SLOPE
	return maxf(ridge_level(a) + FLOOR_ABOVE, Terrain.VALLEY_FLOOR) + depth + head


## Gewicht des Höhenrückens (0 … 1) zu [param fr] = [method frame].
func ridge_weight(fr: Vector3) -> float:
	var am: float = coef[8]
	var asrc: float = coef[9]
	var inner: float = RAVINE_HALF + RAVINE_WALL
	var across: float = 1.0 - Terrain._smooth(inner, inner + RIDGE_FLANK, absf(fr.y))
	var along: float = (
		Terrain._smooth(am - 40.0, am + 60.0, fr.x)
		* (1.0 - Terrain._smooth(asrc + 150.0, asrc + 400.0, fr.x))
	)
	return across * along


## Schlucht-Anteil entlang der Achse (0 … 1).
func ravine_along(a: float) -> float:
	var am: float = coef[8]
	var asrc: float = coef[9]
	return Terrain._smooth(am - 40.0, am, a) * (1.0 - Terrain._smooth(asrc + 80.0, asrc + 140.0, a))


## Bachbett-Anteil entlang der Achse (0 … 1).
func channel_along(a: float) -> float:
	return (
		Terrain._smooth(coef[8] - 30.0, coef[8], a)
		* (1.0 - Terrain._smooth(coef[9] - 5.0, coef[9] + 5.0, a))
	)


## Halbe Breite (m) des Schluchtbodens bei [param a]: an den Fällen schmaler.
func ravine_half(a: float) -> float:
	var n: float = 0.0
	for i: int in RISERS.size():
		var o: int = i * 3
		if risers[o + 1] - risers[o] <= FALL_LENGTH_MAX:
			var c: float = risers[o] - LIP_OFFSET
			n = maxf(n, 1.0 - Terrain._smooth(NARROW_REACH.x, NARROW_REACH.y, absf(a - c)))
	return RAVINE_HALF - RAVINE_NARROW * n


## Hebt [param land] um den Höhenrücken an (vor Aue und Einebnung).
func lift(land: float, fr: Vector3) -> float:
	var w: float = ridge_weight(fr)
	if w <= 0.0:
		return land
	return lerpf(land, smax(land, ridge_top(fr.x), SMAX_K), w)


## Schneidet Schlucht und Bachbett in [param h] (nach der Einebnung); Ergebnis (Höhe, Steilzone).
func carve(h: float, fr: Vector3) -> Vector2:
	var ra: float = ravine_along(fr.x)
	if ra <= 0.0:
		return Vector2(h, 0.0)
	var steep: float = 0.0
	var dist: float = absf(fr.y)
	var rh: float = ravine_half(fr.x)
	var rav: float = (1.0 - Terrain._smooth(rh, rh + RAVINE_WALL, dist)) * ra
	var out: float = h
	if rav > 0.0:
		out = minf(out, lerpf(out, floor_at(fr.x), rav))
		if rav > 0.002 and rav < 0.998:
			steep = 1.0
		if dist < rh + RAVINE_WALL and _near_fall(fr.x):
			steep = 1.0
	var chm: float = channel_along(fr.x)
	if chm > 0.0:
		var ch: float = (1.0 - Terrain._smooth(fr.z, fr.z + BANK, dist)) * chm
		if ch > 0.0:
			out = minf(out, lerpf(out, level(fr.x) - BED_DEPTH, ch))
			if ch > 0.002 and ch < 0.998:
				steep = 1.0
	return Vector2(out, steep)


func _near_fall(a: float) -> bool:
	for i: int in RISERS.size():
		var o: int = i * 3
		if risers[o + 1] - risers[o] <= FALL_LENGTH_MAX:
			if absf(a - 0.5 * (risers[o] + risers[o + 1])) < 4.0:
				return true
	return false


## Wasserspiegel am Weltpunkt: im Bachbett der Spiegel des Bachs, sonst NAN.
func water_level_at(wx: float, wz: float) -> float:
	if coef.is_empty():
		return NAN
	var fr: Vector3 = frame(wx, wz)
	if channel_along(fr.x) <= 0.0 or absf(fr.y) > fr.z + BANK + 0.5:
		return NAN
	return level(fr.x)


## true, wenn (wx, wz) in der Schlucht oder im Bachbett liegt (plus [param margin] m): dort
## stehen keine Bäume und keine Steine.
func blocks(wx: float, wz: float, margin: float = 0.0) -> bool:
	if coef.is_empty():
		return false
	var fr: Vector3 = frame(wx, wz)
	if fr.x < coef[8] - 40.0 - margin or fr.x > coef[9] + 140.0 + margin:
		return false
	if fr.x < coef[8] + 30.0:
		return absf(fr.y) < fr.z + BANK + margin
	return absf(fr.y) < RAVINE_HALF + 2.0 + margin


## Die Wasserfälle bachauf (kurze Stufen), von der Mündung an.
func falls() -> Array[Fall]:
	var out: Array[Fall] = []
	if coef.is_empty():
		return out
	for i: int in RISERS.size():
		var o: int = i * 3
		if risers[o + 1] - risers[o] > FALL_LENGTH_MAX:
			continue
		var f: Fall = Fall.new()
		f.a = risers[o] - LIP_OFFSET
		f.lip = point(f.a)
		f.down = -tangent(f.a)
		f.bottom = level(risers[o] - 1.0)
		f.top = level(risers[o + 1] + 1.0)
		out.append(f)
	return out


## Stromschnellen (lange Stufen): je Vector2(Beginn a, Ende a).
func rapids() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if coef.is_empty():
		return out
	for i: int in RISERS.size():
		var o: int = i * 3
		if risers[o + 1] - risers[o] > FALL_LENGTH_MAX:
			out.append(Vector2(risers[o], risers[o + 1]))
	return out


## Glattes Maximum (wie im Shader).
static func smax(a: float, b: float, k: float) -> float:
	var h: float = maxf(k - absf(a - b), 0.0) / k
	return maxf(a, b) + h * h * k * 0.25


## Uniforms für `terrain.gdshaderinc`.
func shader_params() -> Dictionary:
	if coef.is_empty():
		return {}
	return {
		"terrain_trib_coef": coef,
		"terrain_trib_risers": risers,
		"terrain_trib_shape": Vector4(HALF_UPPER, HALF_MOUTH, BANK, BED_DEPTH),
		"terrain_trib_ravine": Vector4(RAVINE_HALF, RAVINE_WALL, RAVINE_DEPTH, RIDGE_FLANK),
		"terrain_trib_extra": Vector4(FLOOR_ABOVE, RIDGE_SMOOTH, SMAX_K, POOL_HALF),
		"terrain_trib_pool": Vector4(LIP_TO_POOL, POOL_REACH.x, POOL_REACH.y, LIP_OFFSET),
		"terrain_trib_head": HEAD_SLOPE,
		"terrain_trib_narrow": Vector3(RAVINE_NARROW, NARROW_REACH.x, NARROW_REACH.y),
	}

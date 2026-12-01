class_name FarRelief
extends RefCounted
## Fernwelt jenseits des Bergkranzes (Playtest-Runde 2, Paket W3). Reine Logik, keine Nodes,
## threadfähig (nach dem Bau nur Lesezugriffe). Teil des [Terrain] (dort in
## [method Terrain.sample] eingerechnet); dieselbe Formel rechnet `terrain.gdshaderinc` auf der
## GPU (Uniforms aus [method shader_params]).
##
## Vorher endete das Gelände hinter dem Bergkranz in einem flachen Hochplateau mit Tarnmuster
## (User-Befund „harter Übergang, gleichförmiger Fleckenteppich“). Jetzt:
## - **Bergland** ab dem äußeren Gebirgsfuß: gerundete, von einer langen Welle verbogene
##   Hügelrücken ([constant HIGHLAND_TERMS] Wellen 1,7–6,5 km, bis [constant HIGHLAND_AMP] m),
##   großräumig mal Tiefland, mal Bergland ([constant SWELL_WAVE]).
## - **Ferne Gebirgszüge** ab [constant RANGE_FROM]: breite Bänder ([constant RANGE_WAVE]) mit
##   Graten bis [constant RANGE_AMP] m – aus dem Flugzeug Berge am Horizont.
## - **Flüsse nach außen** ([constant RIVERS]): Sie entspringen in Tälern im äußeren Teil des
##   Bergkranzes und laufen geschwungen nach außen, immer breiter, in U-Tälern, deren Boden von
##   der Quelle zum Tiefland abfällt. Das Wasser zeichnet der Boden-Shader (Fernkulisse, kein
##   Wasserspiegel: der Talboden liegt über [constant Terrain.WATER_LEVEL]).
## Im Konzessionsgebiet und im inneren Bergkranz ändert sich nichts (Anteil 0).

## Einblendung des Berglands als Anteil des Innenradius des Bergkranzes (von, bis).
const FAR_FROM: Vector2 = Vector2(2.3, 3.5)
const HIGHLAND_TERMS: int = 4
const HIGHLAND_WAVES: Vector2 = Vector2(1700.0, 6500.0)
const HIGHLAND_AMP: float = 380.0
## Rundung der Rücken (0 = spitz) und Verbiegung (rad) durch eine lange Welle (m).
const HIGHLAND_ROUND: float = 0.12
const HIGHLAND_WARP: Vector2 = Vector2(1.6, 11000.0)
## Großräumig Tiefland (35 %) oder Bergland (100 %): Wellenlänge (m).
const SWELL_WAVE: float = 24000.0
## Ferne Gebirgszüge: Band-Wellenlänge (m), Einblendung nach Radius (von, bis m), Gratshöhe (m),
## Grat-Wellenlängen (m).
const RANGE_WAVE: float = 52000.0
const RANGE_FROM: Vector2 = Vector2(9000.0, 22000.0)
const RANGE_AMP: float = 900.0
const RANGE_RIDGES: Vector2 = Vector2(4300.0, 9100.0)
## Flüsse nach außen: Anzahl, Quelle (Anteil des Innenradius des Bergkranzes auf der Achse),
## Mäander (Amplitude m, Wellenlänge m) × 2, halbe Breite an der Quelle und höchstens (m),
## Verbreiterung je m Lauf.
const RIVERS: int = 4
const RIVER_SOURCE: float = 2.0
const RIVER_MEANDER: Vector4 = Vector4(850.0, 7000.0, 240.0, 2300.0)
const RIVER_HALF: Vector2 = Vector2(9.0, 70.0)
const RIVER_WIDEN: float = 0.0025
## Tal: Breite (m) an der Quelle und höchstens, Verbreiterung je m Lauf; Talboden (m) im
## Tiefland, an der Quelle so viel höher (m), Abfall über diese Lauflänge (m).
const VALLEY: Vector2 = Vector2(500.0, 1800.0)
const VALLEY_WIDEN: float = 0.02
const VALLEY_FLOOR: float = 55.0
const VALLEY_SOURCE_LIFT: float = 320.0
const VALLEY_DROP: float = 3000.0
## Winkel der Flüsse relativ zur Achse des großen Flusses (rad, ± Zufall): weg von dessen
## beiden Enden, die selbst schon nach außen laufen.
const RIVER_ANGLES: PackedFloat32Array = [1.0, 2.15, 4.1, 5.25]

## Bergland: je Welle kx, kz, Phase, Gewicht; dann Verbiegung kx, kz, Phase; dann Tiefland/
## Bergland k1x, k1z, k2x, k2z, φ1, φ2 (float32 wie im Shader).
var highland_coef: PackedFloat32Array = PackedFloat32Array()
## Gebirgszüge: Band kx, kz, φ; zwei Grate je kx, kz, φ (float32).
var range_coef: PackedFloat32Array = PackedFloat32Array()
## Je Fluss: Richtung x, z, A1, k1, φ1, A2, k2, φ2 (float32).
var river_coef: PackedFloat32Array = PackedFloat32Array()
## Quelle der Flüsse (m entlang der Achse).
var river_start: float = 0.0


func _init(p_seed: int, river_angle: float) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["far_relief", p_seed])
	var total: float = 0.0
	for i: int in HIGHLAND_TERMS:
		total += 1.0 + 0.4 * float(i)
	var a0: float = rng.randf() * TAU
	for i: int in HIGHLAND_TERMS:
		var a: float = a0 + PI * float(i) / float(HIGHLAND_TERMS) + rng.randf_range(-0.3, 0.3)
		var t: float = float(i) / float(HIGHLAND_TERMS - 1)
		var k: float = TAU / (HIGHLAND_WAVES.x * pow(HIGHLAND_WAVES.y / HIGHLAND_WAVES.x, t))
		highland_coef.append_array(
			PackedFloat32Array(
				[cos(a) * k, sin(a) * k, rng.randf() * TAU, (1.0 + 0.4 * float(i)) / total]
			)
		)
	var wa: float = rng.randf() * TAU
	var wk: float = TAU / HIGHLAND_WARP.y
	highland_coef.append_array(PackedFloat32Array([cos(wa) * wk, sin(wa) * wk, rng.randf() * TAU]))
	var sa: float = rng.randf() * TAU
	var sk: float = TAU / SWELL_WAVE
	highland_coef.append_array(
		PackedFloat32Array(
			[
				cos(sa) * sk,
				sin(sa) * sk,
				-sin(sa) * sk * 0.8,
				cos(sa) * sk * 0.8,
				rng.randf() * TAU,
				rng.randf() * TAU
			]
		)
	)
	var ra: float = rng.randf() * TAU
	var rk: float = TAU / RANGE_WAVE
	range_coef.append_array(PackedFloat32Array([cos(ra) * rk, sin(ra) * rk, rng.randf() * TAU]))
	for i: int in 2:
		var ga: float = ra + PI * 0.5 + rng.randf_range(-0.5, 0.5)
		var gk: float = TAU / (RANGE_RIDGES.x if i == 0 else RANGE_RIDGES.y)
		range_coef.append_array(PackedFloat32Array([cos(ga) * gk, sin(ga) * gk, rng.randf() * TAU]))
	river_start = RIVER_SOURCE * Terrain.RING_RADIUS
	for i: int in RIVERS:
		var a: float = river_angle + RIVER_ANGLES[i] + rng.randf_range(-0.15, 0.15)
		(
			river_coef
			. append_array(
				PackedFloat32Array(
					[
						cos(a),
						sin(a),
						RIVER_MEANDER.x,
						TAU / RIVER_MEANDER.y,
						rng.randf() * TAU,
						RIVER_MEANDER.z,
						TAU / RIVER_MEANDER.w,
						rng.randf() * TAU,
					]
				)
			)
		)


## Anteil der Fernwelt (0 … 1) zum Verhältnis [param ring] ([method Terrain.ring_ratio]).
static func blend(ring: float) -> float:
	return Terrain._smooth(FAR_FROM.x, FAR_FROM.y, ring)


## Höhe (m, ≥ 0) des Berglands und der fernen Gebirgszüge am Weltpunkt; [param r] = Abstand
## vom Ursprung.
func relief(wx: float, wz: float, r: float) -> float:
	var c: PackedFloat32Array = highland_coef
	var o: int = HIGHLAND_TERMS * 4
	var warp: float = HIGHLAND_WARP.x * sin(c[o] * wx + c[o + 1] * wz + c[o + 2])
	var norm: float = 1.0 - sqrt(HIGHLAND_ROUND)
	var g: float = 0.0
	for i: int in HIGHLAND_TERMS:
		var j: int = i * 4
		var sv: float = sin(c[j] * wx + c[j + 1] * wz + c[j + 2] + warp * (1.0 - 0.2 * float(i)))
		var v: float = (1.0 - sqrt(sv * sv + HIGHLAND_ROUND)) / norm
		g += c[j + 3] * v * v
	var s: int = o + 3
	var swell: float = (
		0.5
		+ (
			0.5
			* sin(c[s] * wx + c[s + 1] * wz + c[s + 4])
			* sin(c[s + 2] * wx + c[s + 3] * wz + c[s + 5])
		)
	)
	var h: float = HIGHLAND_AMP * g * (0.35 + 0.65 * swell)
	var rm: float = Terrain._smooth(RANGE_FROM.x, RANGE_FROM.y, r)
	if rm > 0.0:
		var q: PackedFloat32Array = range_coef
		var band: float = 0.5 + 0.5 * sin(q[0] * wx + q[1] * wz + q[2])
		rm *= Terrain._smooth(0.55, 0.85, band)
		if rm > 0.0:
			var r1: float = 1.0 - absf(sin(q[3] * wx + q[4] * wz + q[5] + warp))
			var r2: float = 1.0 - absf(sin(q[6] * wx + q[7] * wz + q[8] - warp))
			h += RANGE_AMP * rm * (0.6 * r1 * r1 + 0.4 * r2 * r2)
	return h


## Bezug zum Fluss [param i]: (Lage entlang der Achse, Abstand zur Flussmitte, halbe Breite).
func river_frame(i: int, wx: float, wz: float) -> Vector3:
	var c: PackedFloat32Array = river_coef
	var o: int = i * 8
	var u: float = c[o] * wx + c[o + 1] * wz
	var v: float = -c[o + 1] * wx + c[o] * wz
	var a1: float = c[o + 3] * u + c[o + 4]
	var a2: float = c[o + 6] * u + c[o + 7]
	var vm: float = v - c[o + 2] * sin(a1) - c[o + 5] * sin(a2)
	var dv: float = c[o + 2] * c[o + 3] * cos(a1) + c[o + 5] * c[o + 6] * cos(a2)
	var half: float = clampf(
		RIVER_HALF.x + (u - river_start) * RIVER_WIDEN, RIVER_HALF.x, RIVER_HALF.y
	)
	return Vector3(u, absf(vm) / sqrt(1.0 + dv * dv), half)


## Gräbt die Täler der Flüsse in [param land] (m); y = 1 im Talhang (Steilzone).
func valleys(land: float, wx: float, wz: float) -> Vector2:
	var steep: float = 0.0
	for i: int in RIVERS:
		var f: Vector3 = river_frame(i, wx, wz)
		var on: float = Terrain._smooth(river_start, river_start + 400.0, f.x)
		if on <= 0.0:
			continue
		var run: float = f.x - river_start
		var vw: float = clampf(VALLEY.x + run * VALLEY_WIDEN, VALLEY.x, VALLEY.y)
		var m: float = on * (1.0 - Terrain._smooth(f.z + 20.0, f.z + 20.0 + vw, f.y))
		if m <= 0.0:
			continue
		var fl: float = (
			VALLEY_FLOOR
			+ (
				VALLEY_SOURCE_LIFT
				* (1.0 - Terrain._smooth(river_start, river_start + VALLEY_DROP, f.x))
			)
		)
		land = lerpf(land, minf(land, fl), m)
		steep = 1.0
	return Vector2(land, steep)


## Abstand (m) zum nächsten Ufer eines Flusses der Fernwelt (negativ im Fluss; INF ohne Fluss).
func river_distance(wx: float, wz: float) -> float:
	var best: float = INF
	for i: int in RIVERS:
		var f: Vector3 = river_frame(i, wx, wz)
		if f.x > river_start:
			best = minf(best, f.y - f.z)
	return best


## Weltpunkt auf der Mitte des Flusses [param i] bei Lage [param u] (Tests, Screenshots).
func river_point(i: int, u: float) -> Vector2:
	var c: PackedFloat32Array = river_coef
	var o: int = i * 8
	var vm: float = (
		c[o + 2] * sin(c[o + 3] * u + c[o + 4]) + c[o + 5] * sin(c[o + 6] * u + c[o + 7])
	)
	return Vector2(c[o] * u - c[o + 1] * vm, c[o + 1] * u + c[o] * vm)


## Höchste Auslenkung (m) für Hüllquader.
static func max_height() -> float:
	return HIGHLAND_AMP + RANGE_AMP


## Uniforms für `terrain.gdshaderinc`.
func shader_params() -> Dictionary:
	return {
		"terrain_far_coef": highland_coef,
		"terrain_far_range_coef": range_coef,
		"terrain_far_river_coef": river_coef,
		"terrain_far": Vector4(FAR_FROM.x, FAR_FROM.y, HIGHLAND_AMP, HIGHLAND_ROUND),
		"terrain_far_range": Vector4(RANGE_FROM.x, RANGE_FROM.y, RANGE_AMP, HIGHLAND_WARP.x),
		"terrain_far_river": Vector4(river_start, RIVER_HALF.x, RIVER_HALF.y, RIVER_WIDEN),
		"terrain_far_valley": Vector4(VALLEY.x, VALLEY.y, VALLEY_WIDEN, VALLEY_FLOOR),
		"terrain_far_valley_drop": Vector2(VALLEY_SOURCE_LIFT, VALLEY_DROP),
	}

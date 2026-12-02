class_name Waterfalls
extends RefCounted
## Wasserfälle am Tafelberg (Playtest-Runde 2, Paket Q, H5). Reine Logik ohne Nodes.
##
## Vorher zeichnete der Boden-Shader Streifen auf einer zufälligen Linie je 260-m-Zelle; die
## Streifen waren nach Spalten und Höhenbändern gestückelt und sahen aus wie ein Schachbrett
## (fehlende Textur). Jetzt liegen [constant COUNT] Fälle fest auf Strahlen aus der Mitte des
## Tafelbergs: oben ein Bach über das Plateau bis zur Kante, dann der Fall die Wand hinab, am Fuß
## ein Becken. Der Shader bekommt die Strahlen als Uniforms ([method shader_params]), die Welt
## setzt Gischt und Nebel an den Fuß ([member Fall.foot]), [ForestCells] hält Bach, Fall und
## Becken frei von Bäumen, Unterholz und Steinen ([method blocks]).

## Zahl der Fälle und Platz im Shader (Uniform-Feld).
const COUNT: int = 3
const SHADER_SLOTS: int = 5
## Halbe Breite des Falls (m) an der Kante; der Bach oben ist schmaler, unten wird er breiter.
const HALF_WIDTH: float = 6.0
const STREAM_HALF_WIDTH: float = 2.6
## Länge des Bachs (m) auf dem Plateau vor der Kante.
const STREAM_LENGTH: float = 55.0
## Radius des Beckens am Fuß (m).
const POOL_RADIUS: float = 13.0
## Erster Fall gegenüber der Phase des Tafelberg-Umrisses versetzt (rad), damit er nicht in
## einer Einbuchtung der Wand liegt.
const ANGLE_OFFSET: float = 0.7
## Suche entlang des Strahls (Anteil des Tafelberg-Radius; Schritt in m).
const SCAN_FROM: float = 0.45
const SCAN_TO: float = 1.8
const SCAN_STEP: float = 1.0
## Kante: Höhe höchstens so viel (m) unter dem Plateau; Fuß: Neigung flacher als dieser Wert.
const LIP_DROP: float = 3.0
const FOOT_SLOPE: float = 0.3
## Karte: Abstand (m) der Strahlmitte hinter der Kante und kleinste Lauflänge (Fälle ohne Versatz).
const MAP_LEAD: float = 100.0
const MAP_MIN_RUN: float = 4.0
## Suchlänge (m) der Kante bergauf.
const MAP_SCAN: float = 600.0


## Ein Wasserfall: Richtung (Einheitsvektor von der Mitte nach außen), Mitte des Tafelbergs,
## Abstand der Kante und des Fußes von der Mitte (m), Kante und Fuß als Weltpunkte (y = Höhe).
class Fall:
	extends RefCounted
	var angle: float = 0.0
	var dir: Vector2 = Vector2.RIGHT
	var center: Vector2 = Vector2.ZERO
	var lip_r: float = 0.0
	var foot_r: float = 0.0
	var lip: Vector3 = Vector3.ZERO
	var foot: Vector3 = Vector3.ZERO
	## Halbe Breite des Falls (m).
	var half_width: float = HALF_WIDTH

	## Fallhöhe (m).
	func drop() -> float:
		return lip.y - foot.y

	## Abstand quer zum Strahl (m) und Lage entlang des Strahls (m ab der Mitte) für (wx, wz).
	func frame(wx: float, wz: float) -> Vector2:
		var d: Vector2 = Vector2(wx, wz) - center
		return Vector2(absf(d.x * -dir.y + d.y * dir.x), d.dot(dir))


static var _cache: Dictionary[int, Array] = {}


## Die Fälle des Geländes [param t] (zwischengespeichert je Seed); leer ohne Gelände.
static func of(t: Terrain) -> Array[Fall]:
	var out: Array[Fall] = []
	if t == null:
		return out
	var key: int = _key(t)
	if not _cache.has(key):
		_cache[key] = compute(t)
	for f: Variant in _cache[key]:
		out.append(f as Fall)
	return out


## Zwischenspeicher-Schlüssel: Seed und Geländeart (Karte oder Formel).
static func _key(t: Terrain) -> int:
	return t.seed_value * 2 + (1 if t.map != null else 0)


## Fälle der Blender-Karte: Kante und Fuß aus dem Manifest, der Strahl liegt von der Kante talwärts.
static func from_map(t: Terrain) -> Array[Fall]:
	var out: Array[Fall] = []
	for d: Dictionary in t.map.falls:
		var top: Vector3 = d["top"] as Vector3
		var bottom: Vector3 = d["bottom"] as Vector3
		var pool: Vector3 = d["pool"] as Vector3
		var foot_xz: Vector2 = Vector2(bottom.x, bottom.z)
		if (d["pool_radius"] as float) > 0.0:
			foot_xz = Vector2(pool.x, pool.z)
		var f: Fall = Fall.new()
		f.dir = _down_dir(t, d, foot_xz)
		f.angle = f.dir.angle()
		f.foot = Vector3(foot_xz.x, bottom.y, foot_xz.y)
		# Kante: vom Fuß bergauf entgegen der Fließrichtung bis zur Höhe der Oberkante (die XZ-Lage
		# der Oberkante im Manifest liegt am Fuß der Wand, nur ihre Höhe stimmt).
		var run: float = 0.0
		while (
			run < MAP_SCAN
			and t.height(foot_xz.x - f.dir.x * run, foot_xz.y - f.dir.y * run) < top.y - LIP_DROP
		):
			run += SCAN_STEP
		if run >= MAP_SCAN:
			continue
		run = maxf(run, MAP_MIN_RUN)
		var lip_xz: Vector2 = foot_xz - f.dir * run
		f.lip = Vector3(lip_xz.x, t.height(lip_xz.x, lip_xz.y), lip_xz.y)
		# Die Mitte liegt MAP_LEAD m hinter der Kante, damit der Bach oben auf dem Strahl liegt.
		f.center = lip_xz - f.dir * MAP_LEAD
		f.lip_r = MAP_LEAD
		f.foot_r = MAP_LEAD + run
		var w: float = d["width"]
		f.half_width = maxf(w * 0.5, 2.0)
		out.append(f)
	return out


## Talwärts zeigende Richtung (Einheitsvektor) des Falls: Richtung aus dem Manifest (Schlucht),
## sonst vom nächsten Tafelberg-Mittelpunkt (Punkte „tepui_…“) weg.
static func _down_dir(t: Terrain, d: Dictionary, foot: Vector2) -> Vector2:
	var dir: Vector2 = d["direction"] as Vector2
	if dir.length() > 0.5:
		return dir.normalized()
	var best: float = INF
	var away: Vector2 = Vector2.DOWN
	for key: String in t.map.points.keys():
		if not key.begins_with("tepui_") or key.ends_with("ascent"):
			continue
		var c: Vector3 = t.map.points[key]
		var off: Vector2 = foot - Vector2(c.x, c.z)
		if off.length() < best:
			best = off.length()
			away = off.normalized()
	return away


## Sucht die Fälle neu: je Strahl die Kante (letzter Punkt nahe der Plateauhöhe) und den Fuß
## (erster flacher Punkt hinter der Wand).
static func compute(t: Terrain) -> Array[Fall]:
	if t.map != null:
		return from_map(t)
	var out: Array[Fall] = []
	var c: Vector2 = Vector2(t.mesa_coef[0], t.mesa_coef[1])
	for k: int in COUNT:
		var f: Fall = Fall.new()
		f.angle = wrapf(t.mesa_coef[2] + ANGLE_OFFSET + TAU * k / COUNT, -PI, PI)
		f.dir = Vector2(cos(f.angle), sin(f.angle))
		f.center = c
		var r0: float = Terrain.MESA_RADIUS * SCAN_FROM
		var top: float = _h(t, f, r0)
		var r: float = r0
		var lip_r: float = r0
		var r_end: float = Terrain.MESA_RADIUS * SCAN_TO
		while r < r_end:
			if _h(t, f, r) >= top - LIP_DROP:
				lip_r = r
			elif _h(t, f, r) < top - Terrain.MESA_HEIGHT * 0.5:
				break
			r += SCAN_STEP
		var foot_r: float = lip_r
		r = lip_r + SCAN_STEP
		while r < r_end:
			var slope: float = (_h(t, f, r) - _h(t, f, r + 2.0)) / 2.0
			if slope < FOOT_SLOPE and _h(t, f, r) < top - Terrain.MESA_HEIGHT * 0.6:
				foot_r = r
				break
			r += SCAN_STEP
		if foot_r <= lip_r:
			continue
		f.lip_r = lip_r
		f.foot_r = foot_r
		f.lip = _point(t, f, lip_r)
		f.foot = _point(t, f, foot_r)
		out.append(f)
	return out


## true, wenn (wx, wz) im Bach, im Fall oder im Becken liegt, plus [param margin] m.
static func blocks(t: Terrain, wx: float, wz: float, margin: float = 0.0) -> bool:
	if t == null:
		return false
	var key: int = _key(t)
	if not _cache.has(key):
		_cache[key] = compute(t)
	if t.map == null:
		# Schnell weg, wenn der Punkt weit vom Tafelberg liegt (die Abfrage läuft je Baum).
		var dx: float = wx - t.mesa_coef[0]
		var dz: float = wz - t.mesa_coef[1]
		var reach: float = Terrain.MESA_RADIUS * SCAN_TO + POOL_RADIUS + margin
		if dx * dx + dz * dz > reach * reach:
			return false
	for v: Variant in _cache[key]:
		var f: Fall = v as Fall
		var fr: Vector2 = f.frame(wx, wz)
		var near_ray: bool = fr.y > f.lip_r - STREAM_LENGTH - margin and fr.y < f.foot_r + margin
		if near_ray and fr.x < f.half_width * 1.3 + margin:
			return true
		var fx: float = wx - f.foot.x
		var fz: float = wz - f.foot.z
		var pr: float = POOL_RADIUS + margin
		if fx * fx + fz * fz < pr * pr:
			return true
	return false


## Uniforms für den Boden-Shader: `waterfall_ray[i]` = (Richtung x, z, Kante r, Fuß r),
## `waterfall_info[i]` = (halbe Breite, Fuß-Höhe, Kanten-Höhe, aktiv), dazu Bach und Becken.
static func shader_params(falls: Array[Fall]) -> Dictionary:
	var ray: PackedVector4Array = PackedVector4Array()
	var info: PackedVector4Array = PackedVector4Array()
	var center: PackedVector2Array = PackedVector2Array()
	for i: int in SHADER_SLOTS:
		if i < falls.size():
			var f: Fall = falls[i]
			ray.append(Vector4(f.dir.x, f.dir.y, f.lip_r, f.foot_r))
			info.append(Vector4(f.half_width, f.foot.y, f.lip.y, 1.0))
			center.append(f.center)
		else:
			ray.append(Vector4.ZERO)
			info.append(Vector4.ZERO)
			center.append(Vector2.ZERO)
	return {
		"waterfall_ray": ray,
		"waterfall_info": info,
		"waterfall_center": center,
		"waterfall_shape": Vector3(STREAM_HALF_WIDTH, STREAM_LENGTH, POOL_RADIUS),
	}


static func _h(t: Terrain, f: Fall, r: float) -> float:
	var p: Vector2 = f.center + f.dir * r
	return t.height(p.x, p.y)


static func _point(t: Terrain, f: Fall, r: float) -> Vector3:
	var p: Vector2 = f.center + f.dir * r
	return Vector3(p.x, t.height(p.x, p.y), p.y)

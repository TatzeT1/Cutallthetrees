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
const SHADER_SLOTS: int = 4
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
	if not _cache.has(t.seed_value):
		_cache[t.seed_value] = compute(t)
	for f: Variant in _cache[t.seed_value]:
		out.append(f as Fall)
	return out


## Sucht die Fälle neu: je Strahl die Kante (letzter Punkt nahe der Plateauhöhe) und den Fuß
## (erster flacher Punkt hinter der Wand).
static func compute(t: Terrain) -> Array[Fall]:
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
	# Schnell weg, wenn der Punkt weit vom Tafelberg liegt (die Abfrage läuft je Baum).
	var dx: float = wx - t.mesa_coef[0]
	var dz: float = wz - t.mesa_coef[1]
	var reach: float = Terrain.MESA_RADIUS * SCAN_TO + POOL_RADIUS + margin
	if dx * dx + dz * dz > reach * reach:
		return false
	if not _cache.has(t.seed_value):
		_cache[t.seed_value] = compute(t)
	for v: Variant in _cache[t.seed_value]:
		var f: Fall = v as Fall
		var fr: Vector2 = f.frame(wx, wz)
		var near_ray: bool = fr.y > f.lip_r - STREAM_LENGTH - margin and fr.y < f.foot_r + margin
		if near_ray and fr.x < HALF_WIDTH * 1.3 + margin:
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
	for i: int in SHADER_SLOTS:
		if i < falls.size():
			var f: Fall = falls[i]
			ray.append(Vector4(f.dir.x, f.dir.y, f.lip_r, f.foot_r))
			info.append(Vector4(HALF_WIDTH, f.foot.y, f.lip.y, 1.0))
		else:
			ray.append(Vector4.ZERO)
			info.append(Vector4.ZERO)
	return {
		"waterfall_ray": ray,
		"waterfall_info": info,
		"waterfall_shape": Vector3(STREAM_HALF_WIDTH, STREAM_LENGTH, POOL_RADIUS),
	}


static func _h(t: Terrain, f: Fall, r: float) -> float:
	var p: Vector2 = f.center + f.dir * r
	return t.height(p.x, p.y)


static func _point(t: Terrain, f: Fall, r: float) -> Vector3:
	var p: Vector2 = f.center + f.dir * r
	return Vector3(p.x, t.height(p.x, p.y), p.y)

class_name FireLayout
extends RefCounted
## Anordnung eines Waldbrands (M6 Teil 2, Nacharbeit „Gegenwind-Look“): Die Front ist ein Ring
## hoher, unregelmäßiger Flammenzungen mit Funken, innen ist der Boden schon verkohlt (Brandfläche,
## Stümpfe, gefallene Stämme) mit wenigen niedrigen Flammen und Glutflecken. Alle Flammen und
## Funken stecken in **einem** Mesh (ein Draw-Call), die Brandfläche in einem zweiten, die
## Stümpfe in einem dritten ([ToonMesh]). [param ground] liefert (x, z) lokal die Höhe über dem
## Anker (Gelände).

## Mittlerer Abstand der Zungengruppen am Ring (m) und Grenzen ihrer Zahl (Budget).
const FRONT_SPACING_M: float = 2.1
const FRONT_MIN: int = 6
const FRONT_MAX: int = 26
const INNER_MAX: int = 12
const STUMPS_MAX: int = 30
const CHAR: Color = Color(0.17, 0.12, 0.09)


static func _hash(seed_v: int, k: int) -> float:
	return float(ForestCells.hash32(seed_v * 977 + k) % 10000) / 10000.0


static func _gy(ground: Callable, x: float, z: float) -> float:
	var v: Variant = ground.call(x, z)
	return v as float


## Flammen, Glutflecken und Funken für einen Brand mit Radius [param r_m].
static func flames(seed_v: int, r_m: float, ground: Callable) -> ArrayMesh:
	var b: FireFx._Builder = FireFx._Builder.new()
	var grow: float = 1.0 + minf(r_m * 0.04, 0.5)
	var front: int = clampi(roundi(TAU * r_m * 0.9 / FRONT_SPACING_M), FRONT_MIN, FRONT_MAX)
	var k: int = 0
	for i: int in front:
		var ang: float = (float(i) + _hash(seed_v, i) * 0.8) / float(front) * TAU
		var rr: float = r_m * (0.55 + _hash(seed_v, 50 + i) * 0.5)
		var at: Vector3 = Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		at.y = _gy(ground, at.x, at.z)
		# Zwei bis drei Zungen je Gruppe: eine hohe, ein bis zwei halbhohe, leicht versetzt.
		var tall: float = (1.4 + pow(_hash(seed_v, 100 + i), 1.8) * 3.8) * grow
		var count: int = 2 + (i + seed_v) % 2
		for t: int in count:
			var off: Vector3 = Vector3(
				(_hash(seed_v, 200 + i * 3 + t) - 0.5) * 1.2,
				0.0,
				(_hash(seed_v, 300 + i * 3 + t) - 0.5) * 1.2
			)
			var h: float = tall * (1.0 if t == 0 else 0.45 + _hash(seed_v, 400 + i * 3 + t) * 0.25)
			b.sprite(at + off, 1, _hash(seed_v, 500 + k), h)
			k += 1
		b.sprite(at, 0, _hash(seed_v, 650 + i), 2.4 + _hash(seed_v, 660 + i) * 1.6)
		for sp: int in 2:
			b.sprite(
				at + Vector3(0.0, 0.5, 0.0),
				2,
				_hash(seed_v, 600 + k),
				0.12 + 0.12 * _hash(seed_v, 700 + k)
			)
			k += 1
	var inner: int = clampi(roundi(r_m * 1.1), 2, INNER_MAX)
	for i: int in inner:
		var ang: float = _hash(seed_v, 800 + i) * TAU
		var rr: float = sqrt(_hash(seed_v, 900 + i)) * r_m * 0.62
		var at: Vector3 = Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		at.y = _gy(ground, at.x, at.z)
		b.sprite(at, 1, _hash(seed_v, 1000 + i), (0.8 + _hash(seed_v, 1100 + i) * 0.9) * grow)
	return b.commit(Vector3(r_m * 1.2 + 3.0, 9.0 * grow, r_m * 1.2 + 3.0))


## Verkohlte Stümpfe und gefallene Stämme im Brandgebiet (ein Mesh).
static func stumps(seed_v: int, r_m: float, ground: Callable) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var n: int = clampi(roundi(r_m * 1.8), 5, STUMPS_MAX)
	for i: int in n:
		var ang: float = _hash(seed_v, 1400 + i) * TAU
		var rr: float = sqrt(_hash(seed_v, 1500 + i)) * r_m * 0.95
		var x: float = cos(ang) * rr
		var z: float = sin(ang) * rr
		var y: float = _gy(ground, x, z)
		var h: float = 0.4 + _hash(seed_v, 1600 + i) * 1.1
		var w: float = 0.14 + _hash(seed_v, 1700 + i) * 0.14
		var col: Color = CHAR.lightened(_hash(seed_v, 1800 + i) * 0.1)
		var lean: Vector3 = Vector3(
			(_hash(seed_v, 1900 + i) - 0.5) * 0.3, 0.0, (_hash(seed_v, 2000 + i) - 0.5) * 0.3
		)
		m.tube(Vector3(x, y - 0.1, z), Vector3(x, y + h, z) + lean, w * 1.3, w, 6, col)
		if i % 3 == 0:
			m.disc(Vector3(x, y + h, z) + lean, Vector3.UP, w * 0.8, Color(0.85, 0.3, 0.08), 6)
	for i: int in clampi(roundi(float(n) * 0.25), 1, 6):
		var ang: float = _hash(seed_v, 2100 + i) * TAU
		var rr: float = sqrt(_hash(seed_v, 2200 + i)) * r_m * 0.8
		var c: Vector3 = Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		c.y = _gy(ground, c.x, c.z) + 0.2
		var dir: Vector3 = (
			Vector3(cos(ang * 3.0), 0.0, sin(ang * 3.0)) * (1.1 + _hash(seed_v, 2300 + i))
		)
		m.tube(c - dir, c + dir, 0.26, 0.2, 6, CHAR.darkened(0.15))
	return m.commit()

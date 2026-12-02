class_name PilePlan
extends RefCounted
## Lage und Aufbau der Polter für die Darstellung (M5.10 B5, `docs/FORTSCHRITT.md` 6.4). Reine
## Logik ohne Nodes und ohne Spielstand: Front-Polter als Funktion von (C, Rückstand), dazu der
## Keil 5-4-3-2-1 und die Wege der Abholer. Alles deterministisch aus Zahlen.

## Lagen des Keils (Stämme je Lage, unten zuerst) und Stämme je Keil.
const WEDGE_ROWS: PackedInt32Array = [5, 4, 3, 2, 1]
const WEDGE_LOGS: int = 15
## Abstand (m) des Polters von der Straßenmitte und Anteil des Rodungsradius, auf dem er liegt.
const ROAD_SIDE_M: float = 8.0
const FRONT_FRACTION: float = 0.96
## Abstand (m), den ein Weg vom Rand der Straße zum Händler an der Straße entlangführt.
const ROAD_MIN_M: float = 30.0


## Ein sichtbarer Polter: Lage, Kurs der Stämme (Stirnseite zur Straße), Zahl der Stämme.
class Site:
	extends RefCounted
	var id: int = 0
	var x: float = 0.0
	var z: float = 0.0
	## Drehung um Y (rad): die lange Achse der Stämme zeigt zur Straße.
	var yaw: float = 0.0
	var count: int = 0
	var art: String = LogPiles.ART_HAND
	## Hauptstraße (Winkel θ), an der der Polter liegt; NAN = keine (Hand-Polter).
	var spoke: float = NAN
	## Wegpunkte (Welt-x/z) vom Polter zum Händler/Holzplatz, mit dem Polter als erstem Punkt.
	var route: PackedVector2Array = PackedVector2Array()


## Front-Polter für den Frontstand [param c_front] (Weltbäume Ä) und den Rückstand [param b]
## (Stämme). [param start_trees] = Start-Lichtung (Ä) für die Musterränge, [param target] =
## Ziel der Wege (Händler, Weltmeter x/z). Index 0 = jüngster Platz.
static func front_sites(
	h: DefsProgress.HaulersDef,
	pattern: ClearingPattern,
	start_trees: float,
	c_front: float,
	b: float,
	target: Vector2
) -> Array[Site]:
	var out: Array[Site] = []
	if pattern == null or pattern.spoke_angles.is_empty():
		return out
	var counts: PackedInt32Array = LogPiles.front_piles(h, c_front, b)
	var newest: int = maxi(floori(c_front / h.front_pile_every), 0)
	var n_spokes: int = pattern.spoke_angles.size()
	for i: int in counts.size():
		var place: int = newest - i
		var rho: float = pattern.clear_radius(
			(float(place) + 0.5) * h.front_pile_every + start_trees
		)
		if is_inf(rho) or rho <= 0.0:
			continue
		var k: int = posmod(place * 7 + 3, n_spokes)
		var spoke: float = pattern.spoke_angles[k]
		var s: Site = Site.new()
		s.id = place
		s.count = counts[i]
		s.art = LogPiles.ART_HAND
		s.spoke = spoke
		var reach: float = rho * FRONT_FRACTION
		var limit: float = pattern.spoke_len[k] - 12.0 if k < pattern.spoke_len.size() else INF
		reach = minf(reach, limit)
		var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var sgn: float = 1.0 if posmod(place, 2) == 0 else -1.0
		var jitter: float = float(posmod(place * 131, 7)) * 0.4
		var at: Vector2 = dir * reach + side * sgn * (ROAD_SIDE_M + jitter)
		s.x = at.x
		s.z = at.y
		var axis: Vector2 = -side * sgn
		s.yaw = atan2(axis.x, axis.y)
		s.route = road_route(Vector2(s.x, s.z), spoke, reach, target)
		out.append(s)
	return out


## Weg vom Polter [param from] über die Straße [param spoke] (Winkel θ) bis zum Händler
## [param target]: Polter → Straßenmitte → die Straße entlang nach innen → Händler.
static func road_route(
	from: Vector2, spoke: float, reach: float, target: Vector2
) -> PackedVector2Array:
	var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
	var out: PackedVector2Array = PackedVector2Array([from])
	out.append(dir * reach)
	var inner: float = maxf(target.length() * 0.5, ROAD_MIN_M)
	if reach > inner + 5.0:
		out.append(dir * inner)
	out.append(target)
	return out


## Länge (m) eines Wegs.
static func route_length(route: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in range(1, route.size()):
		sum += route[i - 1].distance_to(route[i])
	return sum


## Punkt (Welt-x/z) und Blickrichtung (Einheitsvektor) nach [param dist] m auf dem Weg.
static func route_at(route: PackedVector2Array, dist: float) -> Array[Vector2]:
	var left: float = maxf(dist, 0.0)
	for i: int in range(1, route.size()):
		var seg: float = route[i - 1].distance_to(route[i])
		if left <= seg or i == route.size() - 1:
			var dir: Vector2 = (
				(route[i] - route[i - 1]).normalized() if seg > 1e-6 else Vector2.ZERO
			)
			var u: float = clampf(left / seg, 0.0, 1.0) if seg > 1e-6 else 0.0
			return [route[i - 1].lerp(route[i], u), dir]
		left -= seg
	return [route[route.size() - 1] if not route.is_empty() else Vector2.ZERO, Vector2.ZERO]


## Lage des Stamms Nummer [param i] (0-basiert) eines Polters mit [param n] Stämmen im Keil
## 5-4-3-2-1: (seitlich, Höhe) in Stammdurchmessern, Mitte des Polters = 0. Mehrere Keile liegen
## nebeneinander; der letzte wird von unten gefüllt.
static func wedge_slot(i: int, n: int) -> Vector2:
	var wedges: int = maxi(ceili(float(n) / float(WEDGE_LOGS)), 1)
	var w: int = floori(float(i) / float(WEDGE_LOGS))
	var j: int = i % WEDGE_LOGS
	var row: int = 0
	var left: int = j
	while left >= WEDGE_ROWS[row]:
		left -= WEDGE_ROWS[row]
		row += 1
	var in_row: int = WEDGE_ROWS[row]
	var lateral: float = (float(w) - float(wedges - 1) * 0.5) * (float(WEDGE_ROWS[0]) + 0.3)
	lateral += float(left) - float(in_row - 1) * 0.5
	return Vector2(lateral, float(row) * 0.87)


## Rang-Grenzen der Verrottung ([FrontLog], Weltbäume Ä): Stümpfe mit Rang unter `limits[i]` sind
## älter als `rot_s[i]`: [0] morsch oder älter, [1] zerfällt oder älter, [2] weg. Leere
## Zeitleiste: alles frisch (Grenzen −1).
static func rot_rank_limits(
	buf: Array, h: DefsProgress.ForestryDef, now_tick: int
) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array([-1.0, -1.0, -1.0])
	for i: int in 3:
		out[i] = rank_at_age(buf, h.rot_s[i], now_tick)
	return out


## Rang, der vor [param age_s] Sekunden gefallen ist (interpoliert aus der Front-Zeitleiste);
## älter als der Puffer: der erste Rang des Puffers (alles darunter ist noch älter); leerer
## Puffer: -1 (nichts ist alt).
static func rank_at_age(buf: Array, age_s: float, now_tick: int) -> float:
	if buf.is_empty():
		return -1.0
	var tick: float = float(now_tick) - age_s / FrontLog.TICK_S
	var first: Array = buf[0]
	if tick < float(first[0] as int):
		return first[1] as float
	for i: int in range(1, buf.size()):
		var a: Array = buf[i - 1]
		var b: Array = buf[i]
		var t1: float = float(b[0] as int)
		if tick <= t1:
			var t0: float = float(a[0] as int)
			var u: float = 0.0 if t1 <= t0 else (tick - t0) / (t1 - t0)
			return lerpf(a[1] as float, b[1] as float, u)
	return (buf[buf.size() - 1] as Array)[1] as float

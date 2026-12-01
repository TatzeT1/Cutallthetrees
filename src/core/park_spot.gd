class_name ParkSpot
extends RefCounted
## Freier Abstellplatz für ein gerufenes oder abgestelltes Fahrzeug (Playtest-Runde 2, Paket Q,
## Teil 4: H8 „geparkte bzw. gespawnte Fahrzeuge stehen in Bäumen oder Maschinen“). Reine Logik.
##
## Ein Platz ist frei, wenn der Kreis des Fahrzeugs (Radius [param radius]) samt
## [constant MARGIN] keinen Stamm (x, z, Radius) und kein Wand-Rechteck ([WallBoxes]: Gebäude,
## Maschinen, andere geparkte Fahrzeuge) berührt und der Boden passt ([param ground_ok]).
## Gesucht wird auf Ringen um den Wunschpunkt, zuerst in Blickrichtung, dann zu den Seiten, dann
## weiter weg; gleiche Eingaben, gleicher Platz.

## Luft (m) zwischen Fahrzeug und Stamm bzw. Wand.
const MARGIN: float = 0.6
## Ringe (Vielfache des Wunschabstands) und Richtungen je Ring.
const RINGS: PackedFloat32Array = [1.0, 1.5, 2.0, 2.8, 3.8, 5.0]
const DIRS: int = 12


## true, wenn bei [param p] ein Fahrzeug mit Radius [param radius] frei steht.
static func is_free(
	p: Vector2,
	radius: float,
	trunks: PackedVector3Array,
	walls: PackedFloat32Array = PackedFloat32Array(),
	ground_ok: Callable = Callable()
) -> bool:
	for t: Vector3 in trunks:
		if Vector2(t.x - p.x, t.y - p.y).length() < t.z + radius + MARGIN:
			return false
	for i: int in WallBoxes.count(walls):
		if WallBoxes.push_one(walls, i, p, radius + MARGIN) != Vector2.ZERO:
			return false
	return not ground_ok.is_valid() or (ground_ok.call(p) as bool)


## Kandidaten in Suchreihenfolge um [param from] in Richtung [param fwd] (Einheitsvektor) im
## Wunschabstand [param dist] (m): je Ring erst geradeaus, dann abwechselnd links und rechts.
static func candidates(from: Vector2, fwd: Vector2, dist: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var f: Vector2 = fwd.normalized() if fwd.length_squared() > 1e-8 else Vector2(0.0, -1.0)
	for ring: float in RINGS:
		for k: int in DIRS:
			var slot: float = ceilf(float(k) * 0.5) * (1.0 if k % 2 == 1 else -1.0)
			out.append(from + f.rotated(slot * TAU / float(DIRS)) * dist * ring)
	return out


## Erster freier Platz ([method is_free]) unter den [method candidates]; Vector2(INF, INF), wenn
## keiner frei ist. [param try_from]: zuerst [param from] selbst prüfen. [param trunks_at]
## (`func(p: Vector2, r: float) -> PackedVector3Array`): Stämme im Umkreis r um p (so muss der
## Aufrufer nicht alle Stämme der Gegend vorab sammeln).
static func find(
	from: Vector2,
	fwd: Vector2,
	dist: float,
	radius: float,
	trunks_at: Callable,
	walls: PackedFloat32Array = PackedFloat32Array(),
	ground_ok: Callable = Callable(),
	try_from: bool = false
) -> Vector2:
	var list: PackedVector2Array = candidates(from, fwd, dist)
	if try_from:
		list.insert(0, from)
	for c: Vector2 in list:
		var trunks: PackedVector3Array = PackedVector3Array()
		if trunks_at.is_valid():
			trunks = trunks_at.call(c, radius + MARGIN + 2.0) as PackedVector3Array
		if is_free(c, radius, trunks, walls, ground_ok):
			return c
	return Vector2(INF, INF)

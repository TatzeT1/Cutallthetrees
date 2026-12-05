class_name HaulTraffic
extends RefCounted
## Verkehrsregeln der sichtbaren Rückezüge (Kette 4, F2): reine Geometrie ohne Nodes und ohne
## Spielstand. Rückezüge fahren in einer Fahrspur rechts der Fahrtrichtung (Gegenverkehr und
## Träger auf der Wegmitte kommen sich so nicht in die Quere), halten vor Fahrzeugen und
## Menschen, die in ihrer Fahrtrichtung stehen, und laden an festen Buchten rund um den
## Holzankauf ab (eine Bucht, ein Fahrzeug).

## Versatz der Fahrspur zur Wegmitte (m).
const LANE_M: float = 2.4
## Auf den ersten Metern am Polter läuft die Fahrspur zur Wegmitte aus (m).
const LANE_FADE_M: float = 10.0
## Haltedistanz zu einem Fahrzeug voraus (m, Mitte zu Mitte) und halbe Korridorbreite.
const VEHICLE_REACH_M: float = 9.0
const VEHICLE_HALF_W: float = 2.8
## Haltedistanz zu einem Menschen voraus (m) und halbe Korridorbreite.
const PERSON_REACH_M: float = 5.0
const PERSON_HALF_W: float = 1.7
## Nahbereich (m): Menschen so dicht am Fahrzeug und Fahrzeuge mit niedrigerem Index so dicht
## davor halten es an, auch seitlich (Querverkehr).
const PERSON_NEAR_M: float = 2.6
## Quer zur Fahrtrichtung weiter als das (m, knapp unter dem Fahrspur-Versatz) steht ein Mensch
## neben, nicht vor dem Fahrzeug.
const PERSON_SIDE_M: float = 2.2
const VEHICLE_NEAR_M: float = 4.4
## Nach so vielen Sekunden Warten fährt ein Fahrzeug trotzdem los (Notausgang gegen Verklemmen).
const PATIENCE_S: float = 20.0
## Abladebuchten: Zahl und Abstand zur Mitte des Holzankaufs (m).
const BAY_COUNT: int = 3
const BAY_RADIUS_M: float = 9.0
## Suche nach freiem Boden ([method free_bay_points]): Schritt, äußerster Radius, Halbmaß (m).
const BAY_STEP_M: float = 3.0
const BAY_MAX_RADIUS_M: float = 36.0
const BAY_HALF_M: float = 2.2


## Rechts der Fahrtrichtung [param dir] (Draufsicht x/z, z nach unten).
static func right_of(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


## Anteil des Fahrspur-Versatzes auf der Wegstrecke [param s] ab dem Polter (0..1).
static func lane_factor(s: float) -> float:
	return clampf(s / LANE_FADE_M, 0.0, 1.0)


## Liegt [param other] im Korridor vor [param pos] in Richtung [param dir]?
static func ahead(pos: Vector2, dir: Vector2, other: Vector2, reach: float, half_w: float) -> bool:
	if dir.length_squared() < 1e-6:
		return false
	var d: Vector2 = dir.normalized()
	var rel: Vector2 = other - pos
	var along: float = rel.dot(d)
	return along > 0.0 and along < reach and absf(rel.dot(right_of(d))) < half_w


## Muss ein Fahrzeug (Index [param me], Richtung [param my_dir]) vor dem Fahrzeug
## ([param other], Richtung [param o_dir]) halten, das in seinem Korridor steht? Ja bei gleicher
## Richtung (der Hintermann wartet) und wenn der andere mich nicht sieht ([param seen]: ich stehe
## in seinem Korridor); sonst nur der höhere Index (kein gegenseitiges Warten).
static func yields(me: int, my_dir: Vector2, other: int, o_dir: Vector2, seen: bool) -> bool:
	if my_dir.dot(o_dir) > 0.3 or not seen:
		return true
	return other < me


## Steht der Mensch [param p] so dicht am Fahrzeug, dass es hält? Wer seitlich in Höhe der Mitte
## des Wegs geht (Abstand ≥ [constant PERSON_SIDE_M] quer zur Fahrtrichtung, genau da, wo die
## Fahrspur ihn lässt), hält den Rückezug nicht auf (R5-05: Träger neben der Fahrspur bremsten
## sonst jeden Rückezug bis zur Geduld).
static func _person_near(pos: Vector2, dir: Vector2, p: Vector2) -> bool:
	var rel: Vector2 = p - pos
	if rel.length() >= PERSON_NEAR_M:
		return false
	if dir.length_squared() < 1e-6:
		return true
	return absf(rel.dot(right_of(dir.normalized()))) < PERSON_SIDE_M


## Muss das Fahrzeug [param me] an [param pos] wegen der Fahrzeuge in [param others]
## (Dictionary mit "pos", "dir", "index") oder der Menschen in [param persons] halten?
static func blocked(
	me: int, pos: Vector2, dir: Vector2, others: Array[Dictionary], persons: PackedVector2Array
) -> bool:
	for p: Vector2 in persons:
		if _person_near(pos, dir, p) or ahead(pos, dir, p, PERSON_REACH_M, PERSON_HALF_W):
			return true
	for o: Dictionary in others:
		var idx: int = o["index"] as int
		if idx == me:
			continue
		var o_pos: Vector2 = o["pos"] as Vector2
		var o_dir: Vector2 = o["dir"] as Vector2
		if idx < me and pos.distance_to(o_pos) < VEHICLE_NEAR_M:
			return true
		if not ahead(pos, dir, o_pos, VEHICLE_REACH_M, VEHICLE_HALF_W):
			continue
		var seen: bool = ahead(o_pos, o_dir, pos, VEHICLE_REACH_M, VEHICLE_HALF_W)
		if yields(me, dir, idx, o_dir, seen):
			return true
	return false


## Fahrzeuge, auf die ein Rückezug [param me] beim Verlassen der Bucht achtet ([param rows] ohne die
## Schlange vor den Buchten): nicht auf Wagen mit höherem Index, die ebenfalls ausfahren (die halten
## wegen der Nahbereichsregel ohnehin vor ihm; sonst warten beide bis zur Geduld, R5-06).
static func others_leaving(rows: Array[Dictionary], me: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in rows:
		if not ((row["leave"] as bool) and (row["index"] as int) > me):
			out.append(row)
	return out


## Mittelpunkte der [constant BAY_COUNT] Abladebuchten rund um [param center]; die erste liegt in
## Richtung [param out_dir] (zur Spielfeldmitte), die anderen gleichmäßig im Kreis.
static func bay_points(center: Vector2, out_dir: Vector2) -> PackedVector2Array:
	var base: float = out_dir.angle() if out_dir.length() > 0.01 else -PI * 0.5
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in BAY_COUNT:
		var a: float = base + TAU * float(k) / float(BAY_COUNT)
		out.append(center + Vector2.from_angle(a) * BAY_RADIUS_M)
	return out


## Wie [method bay_points], aber nur auf freiem Boden: Ist die Stelle bei 9 m belegt ([param free]
## = Callable(Vector2) -> bool für einen Weltpunkt), rückt die Bucht in [constant BAY_STEP_M]-
## Schritten bis [constant BAY_MAX_RADIUS_M] nach außen; sonst bleibt sie auf dem Grundradius.
static func free_bay_points(
	center: Vector2, out_dir: Vector2, free: Callable, min_radius: float = BAY_RADIUS_M
) -> PackedVector2Array:
	var base: float = out_dir.angle() if out_dir.length() > 0.01 else -PI * 0.5
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in BAY_COUNT:
		var dir: Vector2 = Vector2.from_angle(base + TAU * float(k) / float(BAY_COUNT))
		var pick: Vector2 = center + dir * min_radius
		var r: float = min_radius
		while r <= BAY_MAX_RADIUS_M:
			var at: Vector2 = center + dir * r
			if bay_free(at, free):
				pick = at
				break
			r += BAY_STEP_M
		out.append(pick)
	return out


## Ist der Platz einer Bucht um [param at] ([constant BAY_HALF_M] Halbmaß) frei?
static func bay_free(at: Vector2, free: Callable) -> bool:
	if not free.is_valid():
		return true
	for o: Vector2 in [
		Vector2.ZERO,
		Vector2(BAY_HALF_M, 0.0),
		Vector2(-BAY_HALF_M, 0.0),
		Vector2(0.0, BAY_HALF_M),
		Vector2(0.0, -BAY_HALF_M),
	]:
		if not (free.call(at + o) as bool):
			return false
	return true


## Nächste freie Bucht zu [param from]; [param owners] hält je Bucht den Besitzer (−1 = frei).
## −1, wenn alle belegt sind.
static func nearest_free_bay(
	bays: PackedVector2Array, owners: PackedInt32Array, from: Vector2
) -> int:
	var best: int = -1
	var best_d: float = INF
	for k: int in bays.size():
		if owners[k] != -1:
			continue
		var d: float = bays[k].distance_to(from)
		if d < best_d:
			best_d = d
			best = k
	return best


## Wie [method nearest_free_bay], aber nur Buchten auf der Anfahrtsseite: Eine Bucht gilt, wenn sie
## von [param center] aus weniger als 90 Grad von der Richtung zu [param from] abweicht (R2-15,
## sonst führt die gerade Einfahrt einer hinteren Bucht durch das Werk). −1, wenn keine davon frei
## ist; der Rückezug wartet dann in der Fahrspur.
static func nearest_free_bay_facing(
	bays: PackedVector2Array, owners: PackedInt32Array, from: Vector2, center: Vector2
) -> int:
	var approach: Vector2 = from - center
	var best: int = -1
	var best_d: float = INF
	for k: int in bays.size():
		if owners[k] != -1:
			continue
		if approach.length_squared() > 1e-6 and (bays[k] - center).dot(approach) <= 0.0:
			continue
		var d: float = bays[k].distance_to(from)
		if d < best_d:
			best_d = d
			best = k
	return best


## Abstand von der Mitte des Rechtecks [param rect] zu seinem Rand in Richtung [param dir].
static func edge_dist(rect: Rect2, dir: Vector2) -> float:
	var half: Vector2 = rect.size * 0.5
	var t: float = INF
	if absf(dir.x) > 1e-4:
		t = half.x / absf(dir.x)
	if absf(dir.y) > 1e-4:
		t = minf(t, half.y / absf(dir.y))
	return t if t < INF else maxf(half.x, half.y)

class_name CrewSpacing
extends RefCounted
## Abstand zwischen den Einheiten der Belegschaft (Playtest-Runde 2, Paket Q, Teil 4: H12
## „Crew-Fahrzeuge verkeilen sich, Figuren stehen in Ketten und Rädern“). Reine Logik, keine
## Nodes.
##
## - **Grundriss** ([method footprint]): Jede Einheit belegt eine Kette von Kreisen (x, z,
##   Radius) entlang ihres Kurses, vermessen an den Modellen: Harvester samt Rückezug
##   (L-förmig), Bulldozer, Bulldozer-Paar, Holz-Lkw, Menschen und Tiere.
## - **Freier Standplatz** ([method fits]): Der ganze Grundriss am Standplatz (Blick zum Baum)
##   hält zu allen belegten Kreisen und Fahrspuren den Abstand [constant GAP].
## - **Trennen** ([method separate]): Überlappen sich zwei Grundrisse, werden die beweglichen
##   Einheiten auseinandergeschoben (fest = arbeitet am Baum oder fährt eine feste Strecke).
## - **Kolonne** ([method yield_scale]): Ein Fahrzeug bremst, wenn vor ihm eine Einheit steht
##   oder fährt, die Vorrang hat; es hält Sicherheitsabstand statt aufzufahren.
## - **Lkw-Abstand** ([method road_capacity], [method road_phase]): so viele Lkw je Strecke,
##   dass zwei auf derselben Spur mindestens [constant ROAD_GAP] auseinanderliegen; Phasen ohne
##   Spiegelpaare, damit sich an den Wendepunkten nie zwei Lkw treffen.
##
## Kurs wie [CrewTask]: rad wie rotation.y, 0 = Blick nach −Z; vorn = (−sin h, −cos h), rechts
## = (cos h, −sin h).

## Sicherheitsabstand (m) zwischen zwei Grundrissen.
const GAP: float = 0.6
## Mindestabstand (m) zweier Lkw derselben Spur (Fahrzeuglänge 14,3 m plus Luft).
const ROAD_GAP: float = 26.0
## Halbe Breite (m) der Fahrspuren der Lkw, die Standplätze freihalten.
const LANE_HALF: float = 5.0
## Kolonne: Blick nach vorn (m über den eigenen Grundriss hinaus) und Abstand, ab dem gebremst wird.
const LOOK_AHEAD: float = 7.0
const FOLLOW_GAP: float = 2.5
## Höchstens so weit (m) wird eine Einheit je Schritt verschoben.
const MAX_PUSH: float = 1.5

## Radius (m) einer Figur (Menschen).
const HUMAN_RADIUS: float = 0.4

## Kreise je Art im Modellraum: (vorn, rechts, Radius) in m.
## Hinweis (R4-01): Array-Literale als Werte einer typisierten `const`-Dictionary werden in
## Godot 4.7.2 keine gültigen Packed-Arrays; darum `static var` mit explizitem Konstruktor.
static var shapes: Dictionary[CrewPlan.Kind, PackedVector3Array] = {
	CrewPlan.Kind.HARVESTER:
	PackedVector3Array(
		[
			Vector3(3.9, 0.0, 1.85),
			Vector3(0.8, 0.0, 1.85),
			Vector3(-2.3, 0.0, 1.85),
			# Rückezug links hinten ([constant CrewMachines.FORWARDER_OFFSET] (−4,8; 8,0)).
			Vector3(-5.4, -4.8, 1.55),
			Vector3(-8.0, -4.8, 1.55),
			Vector3(-10.6, -4.8, 1.55),
		]
	),
	CrewPlan.Kind.BULLDOZER:
	PackedVector3Array([Vector3(1.45, 0.0, 1.95), Vector3(-1.45, 0.0, 1.95)]),
	CrewPlan.Kind.TRUCK:
	PackedVector3Array(
		[
			Vector3(5.4, 0.0, 1.45),
			Vector3(1.8, 0.0, 1.45),
			Vector3(-1.8, 0.0, 1.45),
			Vector3(-5.4, 0.0, 1.45),
		]
	),
	# Paar: zwei Bulldozer im Abstand [constant CrewChains.SPAN] (Kette liegt dazwischen am Boden).
	CrewPlan.Kind.CHAIN:
	PackedVector3Array(
		[
			Vector3(1.45, -6.0, 1.95),
			Vector3(-1.45, -6.0, 1.95),
			Vector3(1.45, 6.0, 1.95),
			Vector3(-1.45, 6.0, 1.95),
		]
	),
}


## Ein Körper für [method separate] und [method yield_scale].
class Body:
	extends RefCounted
	var kind: CrewPlan.Kind = CrewPlan.Kind.LABORER
	var pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	## Fest: wird nicht verschoben (arbeitet am Baum, feste Strecke).
	var fixed: bool = false
	## Kleiner = mehr Vorrang in der Kolonne.
	var priority: int = 0

	func _init(
		p_kind: CrewPlan.Kind = CrewPlan.Kind.LABORER,
		p_pos: Vector2 = Vector2.ZERO,
		p_heading: float = 0.0,
		p_fixed: bool = false,
		p_priority: int = 0
	) -> void:
		kind = p_kind
		pos = p_pos
		heading = p_heading
		fixed = p_fixed
		priority = p_priority


## Vorn (Einheitsvektor) bei Kurs [param heading].
static func forward(heading: float) -> Vector2:
	return Vector2(-sin(heading), -cos(heading))


## Kurs, mit dem eine Einheit bei [param from] auf [param at] blickt.
static func heading_to(from: Vector2, at: Vector2) -> float:
	var d: Vector2 = at - from
	if d.length_squared() < 1e-8:
		return 0.0
	return atan2(-d.x, -d.y)


## true, wenn die Art fliegt und keinen Platz am Boden belegt (derzeit keine).
static func airborne(_kind: CrewPlan.Kind) -> bool:
	return false


## Grundriss der Art [param kind] bei [param pos] mit Kurs [param heading]: Kreise (x, z, r).
static func footprint(kind: CrewPlan.Kind, pos: Vector2, heading: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if airborne(kind):
		return out
	var shape: PackedVector3Array = shapes.get(kind, PackedVector3Array()) as PackedVector3Array
	if shape.is_empty():
		out.append(Vector3(pos.x, pos.y, HUMAN_RADIUS))
		return out
	var fwd: Vector2 = forward(heading)
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	for s: Vector3 in shape:
		var c: Vector2 = pos + fwd * s.x + right * s.y
		out.append(Vector3(c.x, c.y, s.z))
	return out


## Größter Abstand (m) eines Punkts des Grundrisses vom Ursprung der Einheit.
static func reach(kind: CrewPlan.Kind) -> float:
	var shape: PackedVector3Array = shapes.get(kind, PackedVector3Array()) as PackedVector3Array
	if shape.is_empty():
		return 0.0 if airborne(kind) else HUMAN_RADIUS
	var r: float = 0.0
	for s: Vector3 in shape:
		r = maxf(r, Vector2(s.x, s.y).length() + s.z)
	return r


## Tiefste Überlappung (m, > 0 = sie berühren sich näher als [param gap]) zweier Grundrisse.
static func overlap(a: PackedVector3Array, b: PackedVector3Array, gap: float = GAP) -> float:
	var worst: float = -INF
	for p: Vector3 in a:
		for q: Vector3 in b:
			var d: float = Vector2(p.x - q.x, p.y - q.y).length()
			worst = maxf(worst, p.z + q.z + gap - d)
	return worst


## Schub, der den Grundriss [param a] aus [param b] herausschiebt (Summe je Kreispaar, in
## Richtung von b nach a). Null, wenn sie sich nicht näher als [param gap] kommen.
static func push(a: PackedVector3Array, b: PackedVector3Array, gap: float = GAP) -> Vector2:
	var out: Vector2 = Vector2.ZERO
	for p: Vector3 in a:
		for q: Vector3 in b:
			var rel: Vector2 = Vector2(p.x - q.x, p.y - q.y)
			var d: float = rel.length()
			var depth: float = p.z + q.z + gap - d
			if depth <= 0.0:
				continue
			# Genau übereinander: deterministisch nach rechts.
			var n: Vector2 = rel / d if d > 1e-4 else Vector2(1.0, 0.0)
			out += n * depth
	return out


## Abstand (m) von [param p] zur Strecke [param a] → [param b].
static func segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 1e-8:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## true, wenn die Art [param kind] am Standplatz [param stand] (Blick zum Baum [param tree])
## Platz hat: kein Kreis näher als [constant GAP] an einem belegten Kreis [param occupied]
## (x, z, Radius) und keiner näher als [constant LANE_HALF] an einer Fahrspur [param lanes]
## (Punktfolge der Lkw; leer = keine).
static func fits(
	kind: CrewPlan.Kind,
	stand: Vector2,
	tree: Vector2,
	occupied: PackedVector3Array,
	lanes: PackedVector2Array = PackedVector2Array()
) -> bool:
	var fp: PackedVector3Array = footprint(kind, stand, heading_to(stand, tree))
	for c: Vector3 in fp:
		for o: Vector3 in occupied:
			if Vector2(c.x - o.x, c.y - o.y).length() < c.z + o.z + GAP:
				return false
		for k: int in range(1, lanes.size()):
			var lane_d: float = segment_distance(Vector2(c.x, c.y), lanes[k - 1], lanes[k])
			if lane_d < c.z + LANE_HALF:
				return false
	return true


## Trennt die Körper [param bodies]: Verschiebung je Körper (gleiche Reihenfolge), sodass sich
## nach [param iterations] Durchgängen keine zwei Grundrisse mehr näher als [constant GAP]
## kommen, soweit bewegliche Körper beteiligt sind. Feste Körper bleiben stehen; zwei bewegliche
## teilen sich den Schub. [param passable] (`func(p: Vector2) -> bool`, optional): Ein Körper
## wird nicht auf unbefahrbaren Boden geschoben (steht er schon dort, darf er heraus).
static func separate(
	bodies: Array[Body], iterations: int = 2, passable: Callable = Callable()
) -> PackedVector2Array:
	var n: int = bodies.size()
	var shift: PackedVector2Array = PackedVector2Array()
	shift.resize(n)
	shift.fill(Vector2.ZERO)
	var pos: PackedVector2Array = PackedVector2Array()
	for b: Body in bodies:
		pos.append(b.pos)
	for _it: int in maxi(iterations, 1):
		var fps: Array[PackedVector3Array] = []
		for i: int in n:
			fps.append(footprint(bodies[i].kind, pos[i], bodies[i].heading))
		var moved: bool = false
		for i: int in n:
			if bodies[i].fixed or fps[i].is_empty():
				continue
			var total: Vector2 = Vector2.ZERO
			var ri: float = reach(bodies[i].kind)
			for j: int in n:
				if j == i or fps[j].is_empty():
					continue
				if pos[i].distance_to(pos[j]) > ri + reach(bodies[j].kind) + GAP:
					continue
				var depth: float = overlap(fps[i], fps[j])
				if depth <= 0.0:
					continue
				var p: Vector2 = push(fps[i], fps[j])
				if p.length() < depth * 0.75:
					# Verhakt (L-Form des Rückezugs: die Schübe der Kreispaare heben sich auf):
					# entlang der Verbindung der Mitten auseinander.
					var rel: Vector2 = pos[i] - pos[j]
					var dir: Vector2 = (
						rel.normalized() if rel.length() > 1e-4 else Vector2(1.0, 0.0)
					)
					p = dir * depth
				# Zwei bewegliche teilen sich den Schub, gegen feste trägt einer alles.
				total += p * (1.0 if bodies[j].fixed else 0.5)
			if total == Vector2.ZERO:
				continue
			total = total.limit_length(MAX_PUSH)
			var to: Vector2 = pos[i] + total
			if passable.is_valid():
				var here_ok: bool = passable.call(pos[i]) as bool
				if here_ok and not (passable.call(to) as bool):
					continue
			pos[i] = to
			shift[i] += total
			moved = true
		if not moved:
			break
	return shift


## Tempo-Faktor (0..1) für den Körper [param me] auf dem Weg in Richtung [param dir]: 0, wenn
## direkt vor ihm (vor seiner Front plus [constant FOLLOW_GAP]) eine Einheit mit Vorrang
## ([member Body.priority] kleiner oder fest) steht; bis [constant LOOK_AHEAD] weiter vorn
## langsamer. [param rest] ist die verbleibende Strecke (m) bis zum eigenen Standplatz: Einheiten,
## die erst hinter dem Standplatz (mit [constant GAP] Luft wie bei [method fits]) liegen, bremsen
## nicht. Menschen weichen selbst aus ([method CrewTask.steer]) und bremsen nur vor Fahrzeugen.
static func yield_scale(me: Body, dir: Vector2, others: Array[Body], rest: float = INF) -> float:
	if airborne(me.kind) or dir.length_squared() < 1e-8:
		return 1.0
	var d: Vector2 = dir.normalized()
	var front: float = front_reach(me.kind)
	var half_w: float = half_width(me.kind)
	var scale: float = 1.0
	for o: Body in others:
		if o == me or airborne(o.kind):
			continue
		if not (o.fixed or o.priority < me.priority):
			continue
		for c: Vector3 in footprint(o.kind, o.pos, o.heading):
			var rel: Vector2 = Vector2(c.x, c.y) - me.pos
			var ahead: float = rel.dot(d)
			if ahead <= 0.0:
				continue
			var lateral: float = absf(rel.dot(Vector2(-d.y, d.x)))
			if lateral > half_w + c.z + GAP:
				continue
			var free: float = ahead - c.z - front
			# Hinter dem Ziel: Der Standplatz hält schon [constant GAP] Abstand ([method fits]).
			if free >= rest + GAP * 0.5:
				continue
			scale = minf(scale, clampf((free - FOLLOW_GAP) / LOOK_AHEAD, 0.0, 1.0))
	return scale


## Wie weit (m) der Grundriss der Art [param kind] vor ihren Ursprung reicht (in Fahrtrichtung;
## beim Harvester der Fällkopf, nicht der seitlich versetzte Rückezug).
static func front_reach(kind: CrewPlan.Kind) -> float:
	var shape: PackedVector3Array = shapes.get(kind, PackedVector3Array()) as PackedVector3Array
	if shape.is_empty():
		return 0.0 if airborne(kind) else HUMAN_RADIUS
	var f: float = 0.0
	for s: Vector3 in shape:
		f = maxf(f, s.x + s.z)
	return f


static func half_width(kind: CrewPlan.Kind) -> float:
	var shape: PackedVector3Array = shapes.get(kind, PackedVector3Array()) as PackedVector3Array
	if shape.is_empty():
		return HUMAN_RADIUS
	# Nur der Rumpf in Fahrtrichtung (der Rückezug folgt seitlich versetzt).
	var w: float = 0.0
	for s: Vector3 in shape:
		if absf(s.y) < 1e-3:
			w = maxf(w, s.z)
	return w


## So viele Lkw passen auf eine Strecke der Länge [param length] (m), ohne dass sich zwei auf
## derselben Spur näher als [constant ROAD_GAP] kommen ([param want] = gewünschte Zahl).
## Hin- und Rückweg zusammen sind 2 × [param length] lang, je Richtung eine Spur.
static func road_capacity(length: float, want: int) -> int:
	if want <= 0:
		return 0
	return clampi(floori(2.0 * maxf(length, 0.0) / ROAD_GAP), 1, want)


## Phase (0..1) des Lkw Nummer [param i] von [param n] auf der Pendelstrecke: gleichmäßig
## verteilt, um ein Viertel Abstand versetzt, damit keine zwei Lkw spiegelbildlich laufen (sie
## stünden sonst gleichzeitig am selben Wendepunkt).
static func road_phase(i: int, n: int, phase0: float = 0.0) -> float:
	return fposmod(phase0 + (float(i) + 0.25) / float(maxi(n, 1)), 1.0)

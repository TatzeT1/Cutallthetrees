class_name VantageMath
extends RefCounted
## Reine Rechnungen zu den Ego-Standorten der Aufstiegsstufen (Plan 3.4, M3 Teil A).
## Keine Nodes: Geometrie (Sichtlinie -> Bodenentfernung auf der Erdkugel bzw. Ebene),
## die „sichtbare Fläche“ eines Standorts im Vergleich zur Stufengrenze C_s, die
## Aufstiegs-Kamerafahrt (Pose zwischen zwei Standorten) und die automatischen
## Bewegungsarten (Kreisen, Schwenken, begrenztes Fahren).
##
## **Passung Standort <-> Stufe** (siehe Änderungslog M3 im Plan):
##   Fläche der Stufe        A_s = C_s / Dichte (70.000 Bäume/km², Plan 1.3), Radius R_s
##   Bezugszeile             30 % von oben im Bild, bei der Grundneigung des Standorts
##   Sichtweite D            = min(Bodenentfernung der Bezugszeile, Nebel-Halbwertsweite)
##   sichtbare Fläche        A_vis = Kugelkappe mit Radius D (auf der Ebene: pi · D²)
##   Bedingung               0,5 <= A_vis / A_s <= 2 (für Kugel **und** Ebene)
## In Bodennähe (zu Fuß, Kabine) liegt die Bezugszeile über dem Horizont; dort begrenzt der
## Nebel die Sicht, also gilt D = ln 2 / Nebeldichte (Godot: exponentieller Nebel
## 1 − exp(−Dichte · Abstand), halbe Sicht bei ln 2 / Dichte).

## Bewegungsart eines Standorts.
enum Motion { WALK, DRIVE, CIRCLE, PAN, LOOK }
## Art des Standortwechsels.
enum Transition { NONE, SNAP, FLY }

## Bäume je m² (Plan 1.3: ~70.000 Bäume/km²); einzige Quelle ist
## [constant ClearingPattern.DENSITY].
const TREES_PER_M2: float = ClearingPattern.DENSITY
## Mittlerer Erdradius (m).
const EARTH_RADIUS: float = 6_371_000.0
## Bezugszeile für die sichtbare Fläche (0 = oberer Bildrand, 1 = unterer).
const REF_ROW: float = 0.30
## Erlaubtes Band für A_vis / A_s.
const FIT_MIN: float = 0.5
const FIT_MAX: float = 2.0
## Aufstiegsfahrt: Dauer = BASE + PER_LN · ln(h1/h0), begrenzt.
const ASCENT_BASE_S: float = 2.2
const ASCENT_PER_LN_S: float = 0.35
const ASCENT_MIN_S: float = 2.5
const ASCENT_MAX_S: float = 4.0


## Pose der Ego-Kamera (für die Aufstiegsfahrt). Winkel in Grad; [member yaw] ist die
## Blickrichtung in der Welt (0 = −Z, positiv = nach links drehen wie Godots rotation.y).
class Pose:
	extends RefCounted
	var x: float = 0.0
	var z: float = 0.0
	## Augenhöhe über dem Boden (m).
	var height: float = 1.7
	var yaw: float = 0.0
	var pitch: float = 0.0
	var fov: float = 70.0
	var near: float = 0.08
	var far: float = 900.0
	var fog_density: float = 0.01
	## Anteil „Weltraum-Himmel“ 0..1 (0 = blauer Taghimmel, 1 = schwarzer Himmel mit
	## dünnem Horizontband).
	var space: float = 0.0

	static func make(
		p_height: float, p_pitch: float, p_fov: float, p_near: float, p_far: float, p_fog: float
	) -> Pose:
		var p: Pose = Pose.new()
		p.height = p_height
		p.pitch = p_pitch
		p.fov = p_fov
		p.near = p_near
		p.far = p_far
		p.fog_density = p_fog
		return p

	func copy() -> Pose:
		var p: Pose = Pose.make(height, pitch, fov, near, far, fog_density)
		p.x = x
		p.z = z
		p.yaw = yaw
		p.space = space
		return p


## Bewegungs-Zustand eines Fahrzeugs: Lage in der Ebene und Kurs (Grad, wie [member Pose.yaw]).
class Placement:
	extends RefCounted
	var x: float = 0.0
	var z: float = 0.0
	var heading: float = 0.0


## Fläche (m²), auf der [param trees] Bäume stehen.
static func stage_area(trees: float) -> float:
	return maxf(trees, 0.0) / TREES_PER_M2


## Radius (m) der kreisförmigen Fläche mit [param trees] Bäumen.
static func stage_radius(trees: float) -> float:
	return sqrt(stage_area(trees) / PI)


## Bodenentfernung zum Horizont (Bogenlänge, m) aus der Höhe [param h].
static func horizon_distance(h: float) -> float:
	if h <= 0.0:
		return 0.0
	return EARTH_RADIUS * acos(EARTH_RADIUS / (EARTH_RADIUS + h))


## Kimmtiefe: Winkel des Horizonts unter der Waagerechten (Grad).
static func horizon_dip(h: float) -> float:
	if h <= 0.0:
		return 0.0
	return rad_to_deg(acos(EARTH_RADIUS / (EARTH_RADIUS + h)))


## Bodenentfernung (m), unter der eine Sichtlinie mit [param depression] Grad unter der
## Waagerechten aus der Höhe [param h] den Boden trifft. INF, wenn sie über den Horizont
## geht. [param curved] = Erdkugel, sonst Ebene.
static func ground_distance(h: float, depression: float, curved: bool = true) -> float:
	if depression <= 0.0 or h <= 0.0 or depression >= 90.0:
		return 0.0 if depression >= 90.0 else INF
	var d: float = deg_to_rad(depression)
	if not curved:
		return h / tan(d)
	var o: float = EARTH_RADIUS + h
	var disc: float = pow(o * sin(d), 2.0) - (2.0 * EARTH_RADIUS * h + h * h)
	if disc < 0.0:
		return INF
	var t: float = o * sin(d) - sqrt(disc)
	return EARTH_RADIUS * atan2(t * cos(d), o - t * sin(d))


## Winkel unter der Waagerechten (Grad), unter dem ein Bodenpunkt in [param distance] m
## (Bogenlänge) aus der Höhe [param h] erscheint.
static func depression_of(h: float, distance: float, curved: bool = true) -> float:
	if distance <= 0.0:
		return 90.0
	if not curved:
		return rad_to_deg(atan2(h, distance))
	var th: float = distance / EARTH_RADIUS
	var r: float = EARTH_RADIUS
	return rad_to_deg(atan2((r + h) - r * cos(th), r * sin(th)))


## Bildzeile (0 = oben, 1 = unten) eines Punkts [param depression] Grad unter der
## Waagerechten bei Kamera-Neigung [param pitch] (Grad, negativ = nach unten) und
## vertikalem Sichtfeld [param fov]. Werte außerhalb 0..1 liegen außerhalb des Bildes.
static func screen_row(depression: float, pitch: float, fov: float) -> float:
	var a: float = clampf(depression + pitch, -89.9, 89.9)
	return 0.5 + 0.5 * tan(deg_to_rad(a)) / tan(deg_to_rad(fov * 0.5))


## Umkehrung von [method screen_row]: Winkel unter der Waagerechten für eine Bildzeile.
static func depression_for_row(row: float, pitch: float, fov: float) -> float:
	var a: float = rad_to_deg(atan((row - 0.5) * 2.0 * tan(deg_to_rad(fov * 0.5))))
	return a - pitch


## Halbwertsweite des exponentiellen Nebels (m): dort ist die Sicht halb verdeckt.
static func fog_half_distance(fog_density: float) -> float:
	return INF if fog_density <= 0.0 else log(2.0) / fog_density


## Sichtweite D eines Standorts (siehe Klassenbeschreibung).
static func view_distance(
	h: float, pitch: float, fov: float, fog_density: float, curved: bool = true
) -> float:
	var dep: float = depression_for_row(REF_ROW, pitch, fov)
	var d: float = minf(ground_distance(h, dep, curved), fog_half_distance(fog_density))
	return minf(d, horizon_distance(h)) if curved else d


## Bodenfläche (m²) innerhalb der Entfernung [param d]: Kugelkappe bzw. Kreis.
static func ground_area(d: float, curved: bool = true) -> float:
	if not curved:
		return PI * d * d
	var r: float = EARTH_RADIUS
	return TAU * r * r * (1.0 - cos(minf(d / r, PI)))


## Sichtbare Fläche eines Standorts (m²).
static func visible_area(
	h: float, pitch: float, fov: float, fog_density: float, curved: bool = true
) -> float:
	return ground_area(view_distance(h, pitch, fov, fog_density, curved), curved)


## Verhältnis sichtbare Fläche / Fläche der Stufe mit [param trees] Bäumen.
static func fit_ratio(
	h: float, pitch: float, fov: float, fog_density: float, trees: float, curved: bool = true
) -> float:
	var a: float = stage_area(trees)
	if a <= 0.0:
		return INF
	return visible_area(h, pitch, fov, fog_density, curved) / a


## true, wenn die sichtbare Fläche zur Stufe passt (Band [constant FIT_MIN]..[constant FIT_MAX]).
static func fits(ratio: float) -> bool:
	return ratio >= FIT_MIN and ratio <= FIT_MAX


## Art des Standortwechsels von Stufe [param from_stage] nach [param to_stage]:
## Eine Fahrt nur beim Freischalten genau der nächsten Stufe im laufenden Spiel; Sprünge
## (Laden, Offline, Debug, mehrere Stufen auf einmal, zurück) ohne Fahrt (Plan 3.4).
static func transition_kind(from_stage: int, to_stage: int, is_jump: bool) -> Transition:
	if from_stage == to_stage:
		return Transition.NONE
	if is_jump or from_stage < 0 or to_stage != from_stage + 1:
		return Transition.SNAP
	return Transition.FLY


## Dauer der Aufstiegsfahrt (s) zwischen zwei Augenhöhen.
static func ascent_duration(h0: float, h1: float) -> float:
	var ratio: float = maxf(h1, 0.01) / maxf(h0, 0.01)
	var s: float = ASCENT_BASE_S + ASCENT_PER_LN_S * absf(log(ratio))
	return clampf(s, ASCENT_MIN_S, ASCENT_MAX_S)


## Weicher Verlauf 0..1 (smootherstep).
static func ease_in_out(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Pose der Aufstiegsfahrt zum Zeitpunkt [param t] (0..1). Die Höhe (und Nah-/Fernebene,
## Nebel) verläuft logarithmisch, weil die Standorte von 1,7 m bis 400 km reichen; so steigt
## die Kamera gefühlt gleichmäßig. Der Blick nickt kurz nach unten (auf die Lichtung) und
## dreht auf dem kürzesten Weg.
static func ascent_pose(a: Pose, b: Pose, t: float) -> Pose:
	var e: float = ease_in_out(t)
	var p: Pose = Pose.new()
	p.x = lerpf(a.x, b.x, e)
	p.z = lerpf(a.z, b.z, e)
	p.height = log_lerp(a.height, b.height, e)
	p.near = log_lerp(a.near, b.near, e)
	p.far = log_lerp(a.far, b.far, e)
	p.fog_density = log_lerp(maxf(a.fog_density, 1e-9), maxf(b.fog_density, 1e-9), e)
	if a.fog_density <= 0.0 and b.fog_density <= 0.0:
		p.fog_density = 0.0
	p.fov = lerpf(a.fov, b.fov, e)
	p.space = lerpf(a.space, b.space, e)
	# Leichtes Nicken nach unten in der Mitte der Fahrt (sin-Bogen, max. 12°).
	var dip: float = 12.0 * sin(PI * clampf(t, 0.0, 1.0))
	p.pitch = clampf(lerpf(a.pitch, b.pitch, e) - dip, -85.0, 85.0)
	p.yaw = a.yaw + wrapf(b.yaw - a.yaw, -180.0, 180.0) * e
	return p


## Geometrisches Mittel bzw. logarithmische Interpolation positiver Werte.
static func log_lerp(a: float, b: float, t: float) -> float:
	if a <= 0.0 or b <= 0.0:
		return lerpf(a, b, t)
	return exp(lerpf(log(a), log(b), t))


## Kreisen „Nase zur Mitte“: Das Fahrzeug umrundet den Mittelpunkt im Abstand
## [param radius] mit der Periode [param period] s und blickt dabei stets zur Mitte.
## [param start_heading] = Kurs bei [param time] = 0 (Grad).
static func orbit(time: float, radius: float, period: float, start_heading: float) -> Placement:
	var pl: Placement = Placement.new()
	var heading: float = start_heading
	if period > 0.0:
		heading += 360.0 * time / period
	var h: float = deg_to_rad(heading)
	# Blick zur Mitte = forward(heading) = (−sin h, −cos h); die Position liegt gegenüber.
	pl.x = radius * sin(h)
	pl.z = radius * cos(h)
	pl.heading = wrapf(heading, -180.0, 180.0)
	return pl


## Schwenken auf der Stelle: Kurs pendelt um [param start_heading] mit Ausschlag
## [param amplitude] (Grad) und Periode [param period] (s).
static func pan(time: float, amplitude: float, period: float, start_heading: float) -> Placement:
	var pl: Placement = Placement.new()
	var swing: float = 0.0
	if period > 0.0:
		swing = amplitude * sin(TAU * time / period)
	pl.heading = wrapf(start_heading + swing, -180.0, 180.0)
	return pl


## Begrenztes Fahren (Kabine, Hubsteiger): [param throttle] −1..1 vorwärts/rückwärts entlang
## des Kurses, [param steer] −1..1 (positiv = nach rechts lenken). Bleibt im Kreis
## [param radius] um die Mitte. Gibt die neue Lage zurück.
static func drive(
	from: Placement,
	throttle: float,
	steer: float,
	speed: float,
	turn_deg_per_s: float,
	radius: float,
	dt: float
) -> Placement:
	var pl: Placement = Placement.new()
	pl.heading = wrapf(
		from.heading - clampf(steer, -1.0, 1.0) * turn_deg_per_s * maxf(dt, 0.0), -180.0, 180.0
	)
	var h: float = deg_to_rad(pl.heading)
	var step: float = clampf(throttle, -1.0, 1.0) * speed * maxf(dt, 0.0)
	var pos: Vector2 = Vector2(from.x - sin(h) * step, from.z - cos(h) * step)
	pos = pos.limit_length(maxf(radius, 0.0))
	pl.x = pos.x
	pl.z = pos.y
	return pl

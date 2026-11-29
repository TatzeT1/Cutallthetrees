class_name VantageMath
extends RefCounted
## Reine Rechnungen zur Ego-Sicht aus der Höhe (Plan 3.4, M3 Teil A). Keine Nodes:
## Geometrie (Sichtlinie -> Bodenentfernung auf der Erdkugel bzw. Ebene), die „sichtbare
## Fläche“ einer Sicht im Vergleich zur Stufengrenze C_s und das Kreisen (künftig Autopilot
## der Fahrzeuge, Konzept 2.1). Seit M5.5 Teil 1 ohne feste Standorte: Aufstiegsfahrt,
## Schwenken und begrenztes Fahren sind entfallen; die Passung gilt künftig für den Blick
## von der Gipfelhöhe der Fahrzeuge (Teil 3).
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


## Pose der Ego-Kamera. Winkel in Grad; [member yaw] ist die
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

class_name VehicleAim
extends RefCounted
## Zielen mit Fahrzeug-Werkzeugen aus der Verfolgerkamera (Playtest-Runde 2, Paket A). Reine
## Logik: Werkzeug, Fahrzeuglage und Treffpunkt des Fadenkreuz-Strahls → Zielmarke am Boden
## und „in Reichweite“. Gemessen wird ab dem Fahrzeug, nicht ab der Kamera (die steht hinter
## dem Fahrzeug).
##
## - Abwurf (`drop`): Marke am Treffpunkt des Fadenkreuzes, Kreis des
##   Suchbereichs [constant AREA_SEARCH] (aus großer Höhe mindestens
##   [constant VIEW_SIZE] des Kamera-Abstands, damit man sie sieht).
## - Fällkopf (`grapple`): Marke am anvisierten Baum bzw. Boden, in Reichweite bis
##   [code]tool_reach[/code] ab dem Fahrzeug.
## - Hängesäge (`hanging_saw`): Kreis [constant SAW_CIRCLE] unter dem Hubschrauber, in
##   Reichweite bis [code]tool_reach[/code] über Grund.
## - Lasthaken (`hook`): Kreis [constant HOOK_CIRCLE] unter dem Lasten-Hubschrauber, in
##   Reichweite bis [code]tool_reach[/code] über Grund.
## - Räumschild (`blade`): Streifen [constant BLADE_AHEAD] vor dem Fahrzeug, arbeitet allein.

enum Shape { NONE, RING, BLADE }

## Abwurf und Laser: so weit um den Zielpunkt wird ein stehender Baum gesucht (m).
const AREA_SEARCH: float = 16.0
## Hängesäge: Kreis unter dem Hubschrauber (m).
const SAW_CIRCLE: float = 15.0
## Lasthaken: Kreis unter dem Lasten-Hubschrauber (m).
const HOOK_CIRCLE: float = 30.0
## Schild des Bulldozers: Mitte und Halbbreite vor dem Fahrzeug (m).
const BLADE_AHEAD: float = 3.4
const BLADE_HALF_WIDTH: float = 2.0
## Fällkopf: Markengröße (m).
const GRAPPLE_RADIUS: float = 1.4
## Marke mindestens dieser Anteil des Abstands Kamera → Marke (Sichtbarkeit aus der Höhe).
const VIEW_SIZE: float = 0.05
## Strahl gegen Gelände: grobe Schritte und Halbierungen.
const MARCH_STEPS: int = 96
const BISECT_STEPS: int = 14


## Zielmarke eines Bildes.
class Marker:
	extends RefCounted
	var shape: Shape = Shape.NONE
	## Mitte am Boden (y = Oberfläche) und Radius (m).
	var center: Vector3 = Vector3.ZERO
	var radius: float = 0.0
	## true: Das Werkzeug würde hier wirken.
	var in_range: bool = false
	## true: über allem zeichnen (Abwurf/Laser aus der Höhe und Fällkopf am Stamm, sonst
	## verdecken Kronen die Marke); Hängesäge und Schild liegen unter bzw. vor dem Fahrzeug und
	## werden mit Tiefentest gezeichnet, damit das Fahrzeug davor bleibt.
	var overlay: bool = false


## Zielmarke für Werkzeug [param tool] (Reichweite [param reach]) am Fahrzeug [param vehicle]
## (Sitz, Kurs [param heading], [param agl] m über Grund). [param hit] = Treffpunkt des
## Fadenkreuz-Strahls am Boden bzw. Baum (NAN = keiner), [param ground_y] = Oberfläche unter
## dem Fahrzeug, [param cam_distance] = Abstand Kamera → Treffpunkt (für die Mindestgröße).
static func marker(
	tool: String,
	reach: float,
	vehicle: Vector3,
	heading: float,
	agl: float,
	hit: Vector3,
	ground_y: float,
	cam_distance: float = 0.0
) -> Marker:
	var m: Marker = Marker.new()
	match tool:
		"drop":
			if is_nan(hit.x):
				return m
			m.shape = Shape.RING
			m.overlay = true
			m.center = hit
			m.radius = maxf(AREA_SEARCH, cam_distance * VIEW_SIZE)
			m.in_range = in_reach(tool, reach, vehicle, agl, hit)
		"grapple":
			if is_nan(hit.x):
				return m
			m.shape = Shape.RING
			m.overlay = true
			m.center = hit
			m.radius = GRAPPLE_RADIUS
			m.in_range = in_reach(tool, reach, vehicle, agl, hit)
		"hanging_saw", "hook":
			m.shape = Shape.RING
			m.center = Vector3(vehicle.x, ground_y, vehicle.z)
			m.radius = SAW_CIRCLE if tool == "hanging_saw" else HOOK_CIRCLE
			m.in_range = agl <= reach
		"blade":
			m.shape = Shape.BLADE
			var fwd: Vector3 = Vector3(-sin(heading), 0.0, -cos(heading))
			var c: Vector3 = vehicle + fwd * BLADE_AHEAD
			m.center = Vector3(c.x, ground_y, c.z)
			m.radius = BLADE_HALF_WIDTH
			m.in_range = true
	return m


## Wirkt das Werkzeug am Treffpunkt [param hit]? Abwurf: Reichweite plus Flughöhe ab
## dem Fahrzeug; Fällkopf: Reichweite ab dem Fahrzeug (waagerecht und senkrecht).
static func in_reach(
	tool: String, reach: float, vehicle: Vector3, agl: float, hit: Vector3
) -> bool:
	if is_nan(hit.x):
		return false
	var d: float = vehicle.distance_to(hit)
	match tool:
		"drop":
			return d <= reach + maxf(agl, 0.0)
		"grapple":
			return d <= reach
		"hanging_saw", "hook":
			return agl <= reach
	return false


## Abstand entlang des Strahls ([param from], Richtung [param dir], normiert) bis zur
## Oberfläche [param surface] = func(x, z) -> Höhe, höchstens [param max_d] m; −1 = kein
## Treffer. Grob in [constant MARCH_STEPS] Schritten, dann [constant BISECT_STEPS]-mal halbiert.
static func ray_surface_hit(from: Vector3, dir: Vector3, max_d: float, surface: Callable) -> float:
	if not surface.is_valid() or max_d <= 0.0:
		return -1.0
	var prev: float = 0.0
	if from.y < (surface.call(from.x, from.z) as float):
		return 0.0
	for i: int in range(1, MARCH_STEPS + 1):
		var t: float = max_d * float(i) / float(MARCH_STEPS)
		var p: Vector3 = from + dir * t
		if p.y <= (surface.call(p.x, p.z) as float):
			var lo: float = prev
			var hi: float = t
			for _k: int in BISECT_STEPS:
				var mid: float = (lo + hi) * 0.5
				var q: Vector3 = from + dir * mid
				if q.y <= (surface.call(q.x, q.z) as float):
					hi = mid
				else:
					lo = mid
			return hi
		prev = t
	return -1.0

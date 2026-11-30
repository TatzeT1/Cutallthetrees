class_name CrewPose
extends RefCounted
## Lage der Crews auf dem Gelände und ihre Sichtbarkeit aus jeder Höhe (Playtest-Runde 2,
## Paket A, A2: „Tagelöhner stecken mit den Füßen im Boden“, „aus der Luft sieht man sie nicht
## bzw. sie verschwinden plötzlich“). Reine Logik, keine Nodes.
##
## - Figuren: Am Hang steht der bergseitige Fuß höher als die Mitte. Die Figur wird um die
##   Steigung über eine halbe Schrittlänge angehoben ([method figure_y]).
## - Fahrzeuge: Höhe, Nicken und Rollen aus den vier Aufstandspunkten (Räder bzw. Kettenenden):
##   Ebene durch die Punkte, angehoben um die Verwindung, sodass kein Rad im Boden steckt
##   ([method vehicle]).
## - Sichtbarkeit: Stufe je Entfernung (Skelett, Fernfigur, aus) und eine Mindestgröße in
##   Pixeln, damit Figuren und Maschinen aus großer Höhe nicht zu einem Punkt schrumpfen
##   ([method min_scale]).

## Darstellungsstufe einer Figur.
enum Tier { SKELETON, FAR, HIDDEN }

## Halbe Schrittweite (m), über die der bergseitige Fuß höher steht, und Abstand der
## Höhenproben für die Steigung.
const FOOT_REACH: float = 0.32
const SLOPE_PROBE: float = 0.5
## Kleiner Sicherheitsabstand (m) gegen die lineare Näherung des Bodennetzes.
const GROUND_EPS: float = 0.03
## Bodenfreiheit (m): Liegt die Mitte höher als die Ebene der Räder (Kuppe), hebt sich das
## Fahrzeug, bis sie nicht mehr als das in den Rumpf ragt.
const BELLY_CLEARANCE: float = 0.35
## Größte Neigung (rad) eines Fahrzeugs.
const MAX_TILT: float = 0.45
## Mindestgröße (Pixel) der höchsten Ausdehnung und höchste Vergrößerung.
const MIN_PIXELS: float = 3.0
const MAX_SCALE: float = 8.0


## Höhe (y) der Figur bei [param p] (Welt-x/z) auf der Oberfläche [param ground]
## (`func(x, z) -> float`): Bodenhöhe plus Steigung × halbe Schrittweite.
static func figure_y(ground: Callable, p: Vector2) -> float:
	if not ground.is_valid():
		return 0.0
	var h: float = ground.call(p.x, p.y) as float
	var hx: float = ground.call(p.x + SLOPE_PROBE, p.y) as float
	var hz: float = ground.call(p.x, p.y + SLOPE_PROBE) as float
	var grad: float = Vector2(hx - h, hz - h).length() / SLOPE_PROBE
	return h + grad * FOOT_REACH + GROUND_EPS


## Fahrzeug bei [param p] mit Kurs [param heading] (wie `rotation.y`), Länge [param length] und
## Breite [param width] (Abstand der Aufstandspunkte, m): Vector3(Höhe y, Nicken, Rollen) wie
## [method VehiclePose.basis] (Nicken positiv = Nase hoch, Rollen positiv = rechte Seite höher).
static func vehicle(
	ground: Callable, p: Vector2, heading: float, length: float, width: float
) -> Vector3:
	if not ground.is_valid():
		return Vector3.ZERO
	var fwd: Vector2 = Vector2(-sin(heading), -cos(heading))
	var right: Vector2 = Vector2(cos(heading), -sin(heading))
	var hl: float = maxf(length, 0.5) * 0.5
	var hw: float = maxf(width, 0.5) * 0.5
	var fl: float = _h(ground, p + fwd * hl - right * hw)
	var fr: float = _h(ground, p + fwd * hl + right * hw)
	var bl: float = _h(ground, p - fwd * hl - right * hw)
	var br: float = _h(ground, p - fwd * hl + right * hw)
	var mean: float = (fl + fr + bl + br) * 0.25
	var pitch: float = clampf(atan2((fl + fr - bl - br) * 0.5, hl * 2.0), -MAX_TILT, MAX_TILT)
	var roll: float = clampf(atan2((fr + br - fl - bl) * 0.5, hw * 2.0), -MAX_TILT, MAX_TILT)
	# Verwindung: Die Ebene durch die Mitte lässt zwei diagonale Punkte um e in den Boden.
	var twist: float = absf(fl + br - fr - bl) * 0.25
	var y: float = mean + twist
	var center: float = _h(ground, p)
	y = maxf(y, center - BELLY_CLEARANCE)
	return Vector3(y + GROUND_EPS, pitch, roll)


## Höhe eines Aufstandspunkts auf der Ebene der Lage [param pose] ([method vehicle]) bei
## Versatz [param along] (vorn +) und [param side] (rechts +), relativ zur Mitte (Tests).
static func plane_height(pose: Vector3, along: float, side: float) -> float:
	return pose.x + tan(pose.y) * along + tan(pose.z) * side


## Darstellungsstufe einer Figur im Abstand [param dist] (m, zur Kamera): Skelett bis
## [param skeleton_range], solange [param budget_left]; sonst Fernfigur bis [param far_range].
static func tier(dist: float, skeleton_range: float, far_range: float, budget_left: bool) -> Tier:
	if dist <= skeleton_range and budget_left:
		return Tier.SKELETON
	if dist <= far_range:
		return Tier.FAR
	return Tier.HIDDEN


## Vergrößerung, damit ein Objekt der Ausdehnung [param size] (m) im Abstand [param dist] bei
## senkrechtem Sichtfeld [param fov_deg] und Bildhöhe [param view_px] mindestens
## [constant MIN_PIXELS] hoch ist (1 = keine; höchstens [constant MAX_SCALE]).
static func min_scale(dist: float, size: float, fov_deg: float, view_px: float) -> float:
	if not (dist > 0.0) or not (size > 0.0) or not (view_px > 0.0):
		return 1.0
	var half: float = tan(deg_to_rad(clampf(fov_deg, 1.0, 179.0)) * 0.5)
	var px: float = size * view_px / (2.0 * dist * half)
	return clampf(MIN_PIXELS / px, 1.0, MAX_SCALE)


static func _h(ground: Callable, p: Vector2) -> float:
	return ground.call(p.x, p.y) as float

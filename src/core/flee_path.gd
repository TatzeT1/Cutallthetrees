class_name FleePath
extends RefCounted
## Weg eines fliehenden Tiers am Waldrand (Plan 2.4 „Welt-Feedback“, M3 Teil C), rein
## rechnerisch in der Bodenebene (x, z), keine Nodes.
##
## Das Tier taucht im Blickfeld am Rand der Rodung auf (Radius [param edge_radius] um die
## Mitte) und läuft schräg nach außen in den Wald: halb vom Spieler weg, halb quer durchs
## Bild, damit man es sieht. Die Geschwindigkeit steigt kurz an (Losspurten).

## Abstand vor der Waldkante, an dem das Tier erscheint (m, im Wald).
const EDGE_OFFSET: float = 3.0
## Seitlicher Anteil des Laufwegs (0 = gerade nach außen, 1 = entlang der Kante).
const SIDEWAYS: float = 0.75
## Zeit bis zur vollen Geschwindigkeit (s).
const SPRINT_TIME: float = 0.5

var start: Vector2 = Vector2.ZERO
## Laufrichtung (normiert).
var direction: Vector2 = Vector2.RIGHT
var speed: float = 7.0
var duration: float = 4.0


## Plant einen Weg: [param eye] Spielerposition, [param forward] Blickrichtung (beide x, z),
## [param edge_radius] Abstand der Waldkante von der Mitte, [param r_angle] und
## [param r_side] Zufallswerte 0..1 (Lage im Blickfeld, Laufseite).
static func plan(
	eye: Vector2,
	forward: Vector2,
	edge_radius: float,
	r_angle: float,
	r_side: float,
	run_speed: float = 7.0,
	run_time: float = 4.0
) -> FleePath:
	var f: FleePath = FleePath.new()
	var fwd: Vector2 = forward.normalized() if forward.length_squared() > 1e-9 else Vector2.UP
	# Blickpunkt auf Höhe der Kante, dann bis zu ±35° seitlich versetzt.
	var reach: float = maxf(edge_radius - eye.length(), 4.0)
	var aim: Vector2 = eye + fwd.rotated(lerpf(-0.6, 0.6, clampf(r_angle, 0.0, 1.0))) * reach
	var out: Vector2 = aim.normalized() if aim.length_squared() > 1e-9 else fwd
	f.start = out * (maxf(edge_radius, 0.0) + EDGE_OFFSET)
	var side: float = -1.0 if r_side < 0.5 else 1.0
	var tangent: Vector2 = Vector2(-out.y, out.x) * side
	f.direction = (out * (1.0 - SIDEWAYS) + tangent * SIDEWAYS).normalized()
	f.speed = maxf(run_speed, 0.1)
	f.duration = maxf(run_time, 0.1)
	return f


## Zurückgelegter Weg (m) nach [param t] s: Losspurten, dann gleichmäßig.
func distance_at(t: float) -> float:
	var c: float = clampf(t, 0.0, duration)
	if c < SPRINT_TIME:
		return speed * c * c / (2.0 * SPRINT_TIME)
	return speed * (c - SPRINT_TIME * 0.5)


## Position (x, z) nach [param t] s.
func position_at(t: float) -> Vector2:
	return start + direction * distance_at(t)


## Kurs (rad, wie rotation.y eines Modells, das in +Z blickt).
func heading() -> float:
	return atan2(direction.x, direction.y)


func is_done(t: float) -> bool:
	return t >= duration

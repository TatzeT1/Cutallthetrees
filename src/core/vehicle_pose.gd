class_name VehiclePose
extends RefCounted
## Lage und Animations-Takt des sichtbaren eigenen Fahrzeugs in der Verfolgersicht
## (Playtest-Runde 2, Paket A). Reine Logik: Bodenfahrzeuge liegen auf dem Gelände (Nicken und
## Rollen aus vier Höhenproben), Schweber neigen sich in Flugrichtung, Flügler legen sich in die
## Kurve und heben beim Steigen die Nase. Dazu Raddrehung, Lenkeinschlag und Rotortakt.
##
## Winkel: Nicken positiv = Nase hoch (Drehung um +X), Rollen positiv = linke Seite tiefer
## (Drehung um +Z, Linkskurve), Kurs wie `rotation.y`.

## Größte Neigung am Boden und in der Luft (rad).
const MAX_GROUND_TILT: float = 0.45
const MAX_HOVER_TILT: float = 0.22
const MAX_BANK: float = 0.7
const MAX_FLIGHT_PITCH: float = 0.35
## Schräglage je Drehrate (rad je rad/s) und Glättung der Lage (1/s).
const BANK_PER_TURN: float = 1.1
const TILT_RATE: float = 5.0
## Räder: Umfang (m), den die Fahr-Animation in einer Sekunde Laufzeit abrollt.
const WHEEL_CIRCUMFERENCE: float = 2.8
## Rotor/Propeller: Animationstempo im Leerlauf und unter Volllast.
const SPIN_IDLE: float = 0.5
const SPIN_FULL: float = 2.2


## Nicken/Rollen eines Bodenfahrzeugs aus der Oberfläche [param ground] = func(x, z) -> Höhe
## an der Mitte [param pos] mit Kurs [param heading], Länge [param length], Breite [param width].
static func ground_tilt(
	ground: Callable, pos: Vector3, heading: float, length: float, width: float
) -> Vector2:
	if not ground.is_valid():
		return Vector2.ZERO
	var fwd: Vector3 = Vector3(-sin(heading), 0.0, -cos(heading))
	var right: Vector3 = Vector3(cos(heading), 0.0, -sin(heading))
	var hl: float = maxf(length, 0.5) * 0.5
	var hw: float = maxf(width, 0.5) * 0.5
	var front: float = _h(ground, pos + fwd * hl)
	var back: float = _h(ground, pos - fwd * hl)
	var r: float = _h(ground, pos + right * hw)
	var l: float = _h(ground, pos - right * hw)
	var pitch: float = atan2(front - back, hl * 2.0)
	var roll: float = atan2(r - l, hw * 2.0)
	return Vector2(
		clampf(pitch, -MAX_GROUND_TILT, MAX_GROUND_TILT),
		clampf(roll, -MAX_GROUND_TILT, MAX_GROUND_TILT)
	)


static func _h(ground: Callable, p: Vector3) -> float:
	return ground.call(p.x, p.z) as float


## Schweber: neigt sich in Richtung der Geschwindigkeit [param vel] (Welt) beim Kurs
## [param heading]; [param v_max] = Höchsttempo. Am Boden gerade.
static func hover_tilt(vel: Vector3, heading: float, v_max: float, landed: bool) -> Vector2:
	if landed or v_max <= 0.0:
		return Vector2.ZERO
	var fwd: Vector3 = Vector3(-sin(heading), 0.0, -cos(heading))
	var right: Vector3 = Vector3(cos(heading), 0.0, -sin(heading))
	var f: float = vel.dot(fwd) / v_max
	var s: float = vel.dot(right) / v_max
	return Vector2(
		clampf(-f * MAX_HOVER_TILT * 1.5, -MAX_HOVER_TILT, MAX_HOVER_TILT),
		clampf(-s * MAX_HOVER_TILT * 1.5, -MAX_HOVER_TILT, MAX_HOVER_TILT)
	)


## Flügler: Schräglage aus der Drehrate [param turn_rate] (rad/s), Nicken aus Steigrate
## [param climb] und Tempo [param speed]. Am Boden gerade.
static func wing_tilt(turn_rate: float, climb: float, speed: float, airborne: bool) -> Vector2:
	if not airborne:
		return Vector2.ZERO
	var pitch: float = atan2(climb, maxf(speed, 1.0))
	return Vector2(
		clampf(pitch, -MAX_FLIGHT_PITCH, MAX_FLIGHT_PITCH),
		clampf(turn_rate * BANK_PER_TURN, -MAX_BANK, MAX_BANK)
	)


## Glättet die Lage [param current] Richtung [param target] (bildraten-unabhängig).
static func smooth(current: Vector2, target: Vector2, dt: float) -> Vector2:
	return current.lerp(target, 1.0 - exp(-TILT_RATE * maxf(dt, 0.0)))


## Drehung des Modells: Kurs, dann Nicken, dann Rollen (im eigenen Rahmen).
static func basis(heading: float, tilt: Vector2) -> Basis:
	return Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, tilt.x) * Basis(Vector3.BACK, tilt.y)


## Abspieltempo der Fahr-Animation (Räder, Ketten) zum Tempo [param speed] (m/s, negativ =
## rückwärts).
static func wheel_rate(speed: float) -> float:
	return speed / WHEEL_CIRCUMFERENCE


## Zeitpunkt der Lenk-Animation (Länge [param length] s; Anfang voll links, Mitte geradeaus,
## Ende voll rechts) zum Einschlag [param steer] (−1 links … +1 rechts).
static func steer_time(steer: float, length: float) -> float:
	return (clampf(steer, -1.0, 1.0) * 0.5 + 0.5) * length


## Abspieltempo von Rotor, Propeller und Turbine zur Leistung [param throttle] 0..1.
static func spin_rate(throttle: float) -> float:
	return lerpf(SPIN_IDLE, SPIN_FULL, clampf(throttle, 0.0, 1.0))

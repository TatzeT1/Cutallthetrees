class_name ChaseCam
extends RefCounted
## Third-Person-Verfolgerkamera der Fahrzeuge (Playtest-Runde 2, Paket A; User-Feedback vom
## 2026-11-30: „beim Fahren und Fliegen will ich das Fahrzeug von außen sehen“). Reine Logik:
## Ziel (Fahrzeugmitte), Blick (Gier/Nicken des [PlayerRig]), Bildzeit, Boden- und
## Wandabfrage → Kamera-Lage.
##
## - Die Kamera steht schräg hinten oben ([member pitch] des Rigs, beim Einsteigen
##   [constant PITCH_DEFAULT_DEG]); Abstand und Höhe richten sich nach der Fahrzeuglänge.
## - **Sanftes Nachziehen:** Dreht das Fahrzeug, folgt die Kamera mit
##   [constant FOLLOW_RATE] (exponentiell, bildraten-unabhängig); auch die Lage zieht leicht
##   nach (höchstens [constant MAX_LAG] des Abstands), damit Bodenwellen nicht ruckeln.
## - **Mausblick** dreht die Kamera um das Fahrzeug (Gier/Nicken des Rigs); mit gehaltener
##   rechter Maustaste umkreist sie es frei ([member orbit_yaw]/[member orbit_pitch], kehren
##   beim Loslassen zurück), ohne den Kurs von Schwebern und Flüglern zu ändern.
## - **Zoom** per Mausrad in den Grenzen [constant ZOOM_MIN] … [constant ZOOM_MAX].
## - **Kollision:** Gebäude (Grundrisse als [WallBoxes] bis [constant WALL_TOP] m Höhe) ziehen
##   die Kamera zum Fahrzeug heran; das Gelände (inkl. Wasserspiegel) hebt sie an, sodass die
##   Sichtlinie frei bleibt. Die Kamera blickt immer auf einen Punkt knapp über dem Fahrzeug.

## Nicken beim Einsteigen (Grad, negativ = Kamera oben, blickt hinab).
const PITCH_DEFAULT_DEG: float = -16.0
## Erlaubtes Nicken in der Verfolgersicht (Grad).
const PITCH_MIN_DEG: float = -70.0
const PITCH_MAX_DEG: float = 12.0
## Abstand = max(MIN_DISTANCE, Länge · DIST_PER_LENGTH + DIST_BASE) · Zoom.
const MIN_DISTANCE: float = 6.5
const DIST_PER_LENGTH: float = 1.25
const DIST_BASE: float = 3.0
## Zoom-Faktor: Grenzen und Schritt je Mausrad-Raste.
const ZOOM_MIN: float = 0.55
const ZOOM_MAX: float = 2.2
const ZOOM_STEP: float = 1.12
## Nachziehen (1/s) von Kurs und Lage; größter Lage-Rückstand als Anteil des Abstands.
const FOLLOW_RATE: float = 4.5
const POS_RATE: float = 9.0
const MAX_LAG: float = 0.18
## Freies Umkreisen: Rückkehr (1/s) nach dem Loslassen.
const ORBIT_RETURN_RATE: float = 3.0
## Blickpunkt über der Fahrzeugmitte (Anteil der Fahrzeughöhe) und Anhebung der Kamera über
## die Sichtachse (Anteil des Abstands): Das Fahrzeug sitzt im unteren Bilddrittel, die
## Bildmitte (Fadenkreuz) zeigt vor das Fahrzeug.
const LOOK_HEIGHT: float = 0.75
const CAMERA_LIFT: float = 0.16
## Mindestabstand der Kamera und ihrer Sichtlinie über Gelände/Wasser (m).
const GROUND_CLEARANCE: float = 1.1
## Gebäude gelten bis zu dieser Höhe über Grund als Hindernis (m).
const WALL_TOP: float = 14.0
## Radius der Kamera gegen Wände (m) und Proben entlang der Sichtlinie.
const CAMERA_RADIUS: float = 0.35
const SAMPLES: int = 14
## Nähe, bis zu der Wände die Kamera heranziehen dürfen (Anteil des Abstands).
const MIN_PULL: float = 0.18
## Nahebene höchstens dieser Anteil des Kamera-Abstands, Fern/Nah höchstens [constant MAX_RATIO].
const NEAR_FRACTION: float = 0.2
const MAX_RATIO: float = 2.0e5

## Fahrzeugmaße (m): Länge (größte waagerechte Ausdehnung) und Höhe.
var length: float = 5.0
var height: float = 2.0
var zoom: float = 1.0
## Freies Umkreisen (rad), Versatz zum Blick des Rigs.
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.0
## true, solange frei umkreist wird (rechte Maustaste).
var orbiting: bool = false

## Ergebnis des letzten [method update]: Kameraposition, Blickpunkt, Ist-Abstand.
var position: Vector3 = Vector3.ZERO
var look_point: Vector3 = Vector3.ZERO
var distance: float = 0.0
## true, wenn Wände die Kamera herangezogen haben; Anhebung durch das Gelände (m).
var pulled: bool = false
var raised: float = 0.0

## Rückstand des Kurses (rad) und der Lage (m) gegenüber dem Ziel.
var _yaw_lag: float = 0.0
var _pos_lag: Vector3 = Vector3.ZERO
var _last_target: Vector3 = Vector3.ZERO
var _started: bool = false


## Maße des Fahrzeugs setzen und Nachzieh-Zustand zurücksetzen (beim Einsteigen).
func setup(p_length: float, p_height: float) -> void:
	length = maxf(p_length, 1.0)
	height = maxf(p_height, 0.5)
	reset()


func reset() -> void:
	_yaw_lag = 0.0
	_pos_lag = Vector3.ZERO
	orbit_yaw = 0.0
	orbit_pitch = 0.0
	orbiting = false
	_started = false


## Der Render-Ursprung wurde um [param delta] verlagert (lokale Lagen −delta).
func shift(delta: Vector3) -> void:
	_last_target -= delta
	position -= delta
	look_point -= delta


## Soll-Abstand (m) beim aktuellen Zoom.
func base_distance() -> float:
	return maxf(MIN_DISTANCE, length * DIST_PER_LENGTH + DIST_BASE) * zoom


## Zoom um [param steps] Rasten (positiv = weiter weg), begrenzt.
func zoom_by(steps: float) -> void:
	zoom = clampf(zoom * pow(ZOOM_STEP, steps), ZOOM_MIN, ZOOM_MAX)


## Nicken des Rigs auf den Bereich der Verfolgersicht begrenzen (rad).
static func clamp_pitch(p: float) -> float:
	return clampf(p, deg_to_rad(PITCH_MIN_DEG), deg_to_rad(PITCH_MAX_DEG))


## Das Fahrzeug hat sich um [param delta_yaw] (rad) gedreht und der Blick wurde mitgedreht:
## Die Kamera folgt verzögert.
func add_turn(delta_yaw: float) -> void:
	_yaw_lag = wrapf(_yaw_lag + delta_yaw, -PI, PI)


## Blickrichtung (Einheitsvektor) zu Gier [param yaw] und Nicken [param pitch] (wie Camera3D).
static func direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


## Ein Bild: [param target] = Fahrzeugmitte (Sitz), [param yaw]/[param pitch] = Blick des
## Rigs, [param ground] = func(x, z) -> Oberflächenhöhe (Gelände bzw. Wasser), [param walls]
## = Rechtecke ([WallBoxes]) in denselben Koordinaten. Ergebnis in [member position] und
## [member look_point].
func update(
	target: Vector3,
	yaw: float,
	pitch: float,
	dt: float,
	ground: Callable = Callable(),
	walls: PackedFloat32Array = PackedFloat32Array()
) -> void:
	var k_yaw: float = exp(-FOLLOW_RATE * maxf(dt, 0.0))
	var k_pos: float = exp(-POS_RATE * maxf(dt, 0.0))
	var dist: float = base_distance()
	if not _started:
		_started = true
		_yaw_lag = 0.0
		_pos_lag = Vector3.ZERO
	else:
		_pos_lag = (_pos_lag + _last_target - target) * k_pos
		_pos_lag = _pos_lag.limit_length(dist * MAX_LAG)
	_last_target = target
	_yaw_lag *= k_yaw
	if not orbiting:
		var k_orbit: float = exp(-ORBIT_RETURN_RATE * maxf(dt, 0.0))
		orbit_yaw *= k_orbit
		orbit_pitch *= k_orbit
	var cam_yaw: float = yaw - _yaw_lag + orbit_yaw
	var cam_pitch: float = clamp_pitch(pitch + orbit_pitch)
	var pivot: Vector3 = target + _pos_lag + Vector3.UP * height * LOOK_HEIGHT
	var fwd: Vector3 = direction(cam_yaw, cam_pitch)
	var up: Vector3 = direction(cam_yaw, cam_pitch + PI * 0.5)
	var desired: Vector3 = pivot - fwd * dist + up * dist * CAMERA_LIFT
	look_point = pivot + fwd * dist * CAMERA_LIFT * 0.5
	var t: float = _wall_limit(pivot, desired, ground, walls)
	pulled = t < 1.0
	var pos: Vector3 = pivot.lerp(desired, t)
	raised = _ground_raise(pivot, pos, ground)
	pos.y += raised
	position = pos
	distance = pos.distance_to(pivot)


## Bruchteil 0..1 der Strecke Pivot → Soll-Position, bis zu dem keine Wand im Weg ist.
func _wall_limit(
	pivot: Vector3, desired: Vector3, ground: Callable, walls: PackedFloat32Array
) -> float:
	if walls.is_empty():
		return 1.0
	# Rechtecke, in denen das Fahrzeug selbst steht (eigener Abstellplatz im selben Bild,
	# Durchfahrt), zählen nicht.
	var others: PackedFloat32Array = PackedFloat32Array()
	for i: int in WallBoxes.count(walls):
		if WallBoxes.push_one(walls, i, Vector2(pivot.x, pivot.z), 0.05) == Vector2.ZERO:
			var o: int = i * WallBoxes.STRIDE
			others.append_array(walls.slice(o, o + WallBoxes.STRIDE))
	if others.is_empty():
		return 1.0
	var prev: float = MIN_PULL
	for i: int in range(1, SAMPLES + 1):
		var s: float = float(i) / float(SAMPLES)
		if s < MIN_PULL:
			continue
		var p: Vector3 = pivot.lerp(desired, s)
		var floor_y: float = _surface(ground, p.x, p.z)
		if p.y - floor_y < WALL_TOP and _in_wall(others, p):
			return prev
		prev = s
	return 1.0


static func _in_wall(walls: PackedFloat32Array, p: Vector3) -> bool:
	for i: int in WallBoxes.count(walls):
		if WallBoxes.push_one(walls, i, Vector2(p.x, p.z), CAMERA_RADIUS) != Vector2.ZERO:
			return true
	return false


## Anhebung (m) der Kamera bei [param pos], damit sie und die Sichtlinie zum Pivot
## [constant GROUND_CLEARANCE] über der Oberfläche bleiben.
func _ground_raise(pivot: Vector3, pos: Vector3, ground: Callable) -> float:
	if not ground.is_valid():
		return 0.0
	var need: float = maxf(_surface(ground, pos.x, pos.z) + GROUND_CLEARANCE - pos.y, 0.0)
	for i: int in range(1, SAMPLES):
		var s: float = float(i) / float(SAMPLES)
		var p: Vector3 = pivot.lerp(pos, s)
		var deficit: float = _surface(ground, p.x, p.z) + GROUND_CLEARANCE - p.y
		if deficit > 0.0:
			need = maxf(need, deficit / s)
	return minf(need, base_distance() * 2.0)


static func _surface(ground: Callable, x: float, z: float) -> float:
	return ground.call(x, z) as float if ground.is_valid() else -INF


## Lage der Kamera (blickt von [member position] auf [member look_point]).
func transform() -> Transform3D:
	var dir: Vector3 = look_point - position
	if dir.length_squared() < 1e-8:
		return Transform3D(Basis.IDENTITY, position)
	var up: Vector3 = Vector3.UP if absf(dir.normalized().y) < 0.999 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(dir, up), position)


## Nah- und Fernebene in der Verfolgersicht: Die Nahebene der Höhe ([param view_near]) wäre
## über großen Höhen weiter als die Kamera vom Fahrzeug entfernt (es würde abgeschnitten).
func clip_planes(view_near: float, view_far: float) -> Vector2:
	var near: float = minf(view_near, maxf(distance, 1.0) * NEAR_FRACTION)
	near = maxf(near, 0.05)
	return Vector2(near, minf(view_far, near * MAX_RATIO))

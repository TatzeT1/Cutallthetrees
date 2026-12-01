class_name VehicleMotion
extends RefCounted
## Bewegung der Fahrzeuge ohne Physik-Engine (M5.5 Teil 3, Konzept `docs/FREIE_WELT.md`
## 2.1–2.3). Reine Logik: Zustand + Eingabe + dt → neuer Zustand, bildraten-unabhängig über
## feste Teilschritte. Bewusst arcadig: kein Strömungsabriss, kein Absturz.
##
## - **drive** (Pick-up, Bulldozer, Harvester): W/S Gas/Bremse, A/D lenken, Leertaste
##   Handbremse. Hält vor Wasser tiefer als [constant DRIVE_MAX_DEPTH] und vor Hängen steiler
##   als [constant DRIVE_MAX_SLOPE_DEG] an; Stämme blockieren (Kreis-Kollision).
## - **hover** (Hubschrauber, Orbitalfähre): Blick = Kurs, W/S/A/D bewegen relativ zum Blick,
##   Leertaste steigt, Strg/C sinkt, Umschalt = Eilgang. Trägheit über eine Zeitkonstante;
##   die Höhe über Grund ist durch die Gipfelhöhe begrenzt. Landet auf freiem Boden.
## - **wing** (Kleinflugzeug, Frachtjet, Raumgleiter): Startautomatik
##   ([constant WING_TAKEOFF_S]), danach folgt die Nase dem Blick mit begrenzter Drehrate,
##   W/S Schub, A/D Kurve, Leertaste/Strg steigen/sinken, Umschalt Nachbrenner. Mindesthöhe
##   [constant WING_MIN_AGL] über Grund mit Vorausschau (Tafelberge werden überflogen).
## - **Autopilot** (Menü offen): Schweber halten die Lage, Flügler kreisen, Bodenfahrzeuge
##   bremsen.
##
## Höchstgeschwindigkeit überall [method Fleet.v_max] (mit der Höhe wachsend).
## [member pos] ist die Sitzfläche (dort steht das Spieler-Rig; die Augen liegen
## [constant ViewEnvelope.EYE_HEIGHT] darüber), in denselben Koordinaten wie der Boden.

enum Mode { DRIVE, HOVER, WING }

const SUBSTEP: float = 1.0 / 60.0
const MAX_STEPS: int = 240
## Sitzhöhe über dem Boden (m), wenn das Fahrzeug steht bzw. fährt.
const SEAT_HEIGHT: float = 0.7
const DRIVE_ACCEL: float = 7.0
const DRIVE_BRAKE: float = 16.0
const DRIVE_DRAG: float = 2.5
const DRIVE_REVERSE: float = 0.35
const DRIVE_TURN_RATE: float = 1.3
const DRIVE_MAX_SLOPE_DEG: float = 28.0
const DRIVE_MAX_DEPTH: float = 0.5
const DRIVE_RADIUS: float = 1.4
## Bremsfaktor beim Anstoßen an einen Stamm.
const DRIVE_BONK: float = 0.3
const HOVER_RESPONSE_S: float = 0.9
const HOVER_CLIMB_FACTOR: float = 0.5
const HOVER_MIN_CLIMB: float = 6.0
const HOVER_BOOST: float = 1.8
## Landen nur auf Boden flacher als das (Grad) und nicht im Wasser.
const HOVER_LAND_SLOPE_DEG: float = 15.0
const WING_MIN_AGL: float = 60.0
const WING_MIN_SPEED_FRAC: float = 0.35
const WING_TURN_RATE: float = 0.7
const WING_CLIMB_FRAC: float = 0.35
const WING_THROTTLE_RATE: float = 0.35
const WING_BOOST: float = 1.5
const WING_TAKEOFF_S: float = 3.0
const WING_LOOKAHEAD_S: float = 4.0
const WING_AUTOPILOT_TURN: float = 0.18
## Abstand der Hang-Prüfung (m).
const SLOPE_EPS: float = 0.8
## Lenkeinschlag folgt der Eingabe (je Sekunde).
const STEER_RATE: float = 4.0

var def: DefsVehicles.VehicleDef
var mode: Mode = Mode.DRIVE
var pos: Vector3 = Vector3.ZERO
## Kurs (rad, wie rotation.y; 0 = −Z).
var heading: float = 0.0
## Fahrt bzw. Fluggeschwindigkeit nach vorn (m/s; drive und wing).
var speed: float = 0.0
## Geschwindigkeit des Schwebers (m/s).
var vel: Vector3 = Vector3.ZERO
var ground: PlayerMotion.Ground = PlayerMotion.Ground.new()
## Flügler: noch in der Luft (false = steht am Flugfeld) und Restzeit der Startautomatik.
var airborne: bool = false
var takeoff_left: float = 0.0
## true, wenn das Bodenfahrzeug im letzten Bild vor Wasser oder Steilhang angehalten hat.
var blocked: bool = false
## Leistung 0..1 (Motorton).
var throttle: float = 0.0
## Gaspedal bzw. Schubhebel 0..1 des letzten Bildes (Motorton, Playtest-Runde 2 Paket A).
var gas: float = 0.0
## Lenkeinschlag −1 (links) … +1 (rechts), geglättet (Räder und Lenkrad im Modell).
var steer: float = 0.0
## Drehrate des Kurses (rad/s, positiv = links) und Steigrate (m/s) des letzten Bildes
## (Schräglage und Nicken des Modells in der Verfolgersicht).
var turn_rate: float = 0.0
var climb_rate: float = 0.0


## Eingabe eines Bildes.
class Intent:
	extends RefCounted
	## x = rechts, y = vorwärts (Länge ≤ 1).
	var move: Vector2 = Vector2.ZERO
	## Blickrichtung (rad).
	var look_yaw: float = 0.0
	## +1 steigen, −1 sinken.
	var vertical: float = 0.0
	var boost: bool = false
	## Handbremse (drive).
	var brake: bool = false
	## Menü offen: Lage halten bzw. kreisen.
	var autopilot: bool = false


func _init(
	p_def: DefsVehicles.VehicleDef, p_ground: PlayerMotion.Ground = PlayerMotion.Ground.new()
) -> void:
	def = p_def
	ground = p_ground
	mode = mode_of(p_def.controller)


static func mode_of(controller: String) -> Mode:
	match controller:
		"hover":
			return Mode.HOVER
		"wing":
			return Mode.WING
	return Mode.DRIVE


## Stellt das Fahrzeug abgestellt auf den Boden (x, z) mit Kurs [param p_heading].
func park(x: float, z: float, p_heading: float) -> void:
	var floor_y: float = ground.height(x, z) if mode == Mode.DRIVE else surface_at(x, z)
	pos = Vector3(x, floor_y + SEAT_HEIGHT, z)
	heading = wrapf(p_heading, -PI, PI)
	speed = 0.0
	vel = Vector3.ZERO
	airborne = false
	takeoff_left = 0.0
	blocked = false
	throttle = 0.0
	gas = 0.0
	steer = 0.0
	turn_rate = 0.0
	climb_rate = 0.0


## Startautomatik der Flügler (beim Einsteigen am Flugfeld).
func start_takeoff() -> void:
	if mode != Mode.WING or airborne:
		return
	airborne = true
	takeoff_left = WING_TAKEOFF_S
	speed = maxf(speed, WING_MIN_SPEED_FRAC * def.speed_ground)


## Oberfläche an (x, z): Gelände, über Wasser der Wasserspiegel.
func surface_at(x: float, z: float) -> float:
	return maxf(ground.height(x, z), ground.water_at(x, z))


## Höhe der Sitzfläche über der Oberfläche (m).
func height_agl() -> float:
	return pos.y - SEAT_HEIGHT - surface_at(pos.x, pos.z)


## Höchstgeschwindigkeit in der aktuellen Höhe.
func v_max() -> float:
	return Fleet.v_max(def, maxf(height_agl(), 0.0))


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


## Geschwindigkeit über Grund (m/s).
func ground_speed() -> float:
	if mode == Mode.HOVER:
		return Vector2(vel.x, vel.z).length()
	return absf(speed)


## true, wenn ein Schweber auf dem Boden steht.
func is_landed() -> bool:
	if mode == Mode.WING:
		return not airborne
	if mode == Mode.DRIVE:
		return true
	return height_agl() <= 0.05


## Aussteigen erlaubt: Bodenfahrzeug langsam, Schweber gelandet auf flachem, trockenem Boden.
## Flügler entscheidet die Welt (Landung am Flugfeld oder Fallschirm).
func can_exit() -> bool:
	match mode:
		Mode.DRIVE:
			return absf(speed) < 3.0
		Mode.HOVER:
			return is_landed() and can_land_at(pos.x, pos.z)
	return true


## Schweber dürfen hier landen (flach, trocken).
func can_land_at(x: float, z: float) -> bool:
	if ground.water_at(x, z) - ground.height(x, z) > 0.05:
		return false
	return _slope_deg(x, z) <= HOVER_LAND_SLOPE_DEG


## Ein Bild weiterrechnen. [param obstacles]: Stämme als Vector3(x, z, Radius) (nur drive);
## [param walls]: Gebäude und geparkte Fahrzeuge als Rechtecke ([WallBoxes], nur drive).
func step(
	intent: Intent,
	dt: float,
	obstacles: PackedVector3Array = PackedVector3Array(),
	walls: PackedFloat32Array = PackedFloat32Array()
) -> void:
	if dt <= 0.0:
		return
	var n: int = clampi(ceili(dt / SUBSTEP - 1e-6), 1, MAX_STEPS)
	var h: float = dt / float(n)
	blocked = false
	var h0: float = heading
	var y0: float = pos.y
	for _i: int in n:
		match mode:
			Mode.DRIVE:
				_drive(intent, h)
				_collide(obstacles)
				if not walls.is_empty():
					_collide_walls(walls)
			Mode.HOVER:
				_hover(intent, h)
			Mode.WING:
				_wing(intent, h)
	turn_rate = wrapf(heading - h0, -PI, PI) / dt
	climb_rate = (pos.y - y0) / dt


func _drive(intent: Intent, h: float) -> void:
	var vm: float = v_max()
	var cmd: float = 0.0 if intent.autopilot else clampf(intent.move.y, -1.0, 1.0)
	gas = 0.0
	if intent.brake or intent.autopilot:
		speed = move_toward(speed, 0.0, DRIVE_BRAKE * h)
	elif cmd != 0.0:
		var target: float = cmd * vm * (1.0 if cmd > 0.0 else DRIVE_REVERSE)
		var against: bool = signf(target) != signf(speed) and absf(speed) > 0.5
		speed = move_toward(speed, target, (DRIVE_BRAKE if against else DRIVE_ACCEL) * h)
		gas = 0.0 if against else absf(cmd)
	else:
		speed = move_toward(speed, 0.0, DRIVE_DRAG * h)
	var steer_in: float = 0.0 if intent.autopilot else clampf(intent.move.x, -1.0, 1.0)
	steer = move_toward(steer, steer_in, STEER_RATE * h)
	heading = wrapf(
		heading - steer_in * DRIVE_TURN_RATE * clampf(speed / 4.0, -1.0, 1.0) * h, -PI, PI
	)
	throttle = clampf(absf(speed) / maxf(vm, 1e-3), 0.0, 1.0)
	var nx: float = pos.x + forward().x * speed * h
	var nz: float = pos.z + forward().z * speed * h
	if absf(speed) > 1e-4 and not _drivable(nx, nz):
		speed = 0.0
		blocked = true
		return
	pos.x = nx
	pos.z = nz
	pos.y = ground.height(pos.x, pos.z) + SEAT_HEIGHT


## Befahrbar: nicht zu tief im Wasser, nicht steiler als erlaubt (steht das Fahrzeug schon
## an einem steilen Fleck, darf es auf flacheren Boden weiter).
func _drivable(x: float, z: float) -> bool:
	if ground.water_at(x, z) - ground.height(x, z) > DRIVE_MAX_DEPTH:
		return false
	if ground.is_flat():
		return true
	var s: float = _slope_deg(x, z)
	return s <= DRIVE_MAX_SLOPE_DEG or s < _slope_deg(pos.x, pos.z)


func _slope_deg(x: float, z: float) -> float:
	if ground.is_flat():
		return 0.0
	var gx: float = ground.height(x + SLOPE_EPS, z) - ground.height(x - SLOPE_EPS, z)
	var gz: float = ground.height(x, z + SLOPE_EPS) - ground.height(x, z - SLOPE_EPS)
	return rad_to_deg(atan(Vector2(gx, gz).length() / (2.0 * SLOPE_EPS)))


func _hover(intent: Intent, h: float) -> void:
	var vm: float = v_max()
	var climb: float = maxf(HOVER_MIN_CLIMB, HOVER_CLIMB_FACTOR * vm)
	var target: Vector3 = Vector3.ZERO
	if not intent.autopilot:
		heading = wrapf(intent.look_yaw, -PI, PI)
		var m: Vector2 = intent.move.limit_length(1.0)
		var fwd: Vector3 = forward()
		var right: Vector3 = Vector3(cos(heading), 0.0, -sin(heading))
		var boost: float = HOVER_BOOST if intent.boost else 1.0
		target = (right * m.x + fwd * m.y) * vm * boost
		target.y = clampf(intent.vertical, -1.0, 1.0) * climb * boost
	vel = vel.lerp(target, 1.0 - exp(-h / HOVER_RESPONSE_S))
	pos += vel * h
	var surf: float = surface_at(pos.x, pos.z)
	var floor_y: float = surf + SEAT_HEIGHT
	if pos.y <= floor_y:
		pos.y = floor_y
		vel.y = maxf(vel.y, 0.0)
	var top: float = floor_y + def.ceiling
	if pos.y > top:
		pos.y = top
		vel.y = minf(vel.y, 0.0)
	throttle = clampf(0.35 + 0.65 * vel.length() / maxf(vm, 1e-3), 0.0, 1.0)
	if is_landed() and vel.length() < 0.5:
		throttle = 0.25
	gas = 0.0
	if not intent.autopilot:
		gas = clampf(intent.move.length() + absf(intent.vertical), 0.0, 1.0)
	gas = maxf(gas, throttle * 0.6)


func _wing(intent: Intent, h: float) -> void:
	if not airborne:
		speed = 0.0
		throttle = 0.15
		gas = 0.0
		return
	var agl: float = maxf(height_agl(), 0.0)
	var vm: float = Fleet.v_max(def, agl)
	var surf: float = surface_at(pos.x, pos.z)
	if takeoff_left > 0.0:
		# Startautomatik: geradeaus beschleunigen und auf Mindesthöhe + Reserve steigen.
		takeoff_left -= h
		speed = move_toward(speed, vm, vm * 0.5 * h)
		var goal: float = surf + SEAT_HEIGHT + WING_MIN_AGL + 40.0
		pos.y = move_toward(pos.y, goal, (WING_MIN_AGL + 40.0) / WING_TAKEOFF_S * h)
		pos += forward() * speed * h
		throttle = 1.0
		gas = 1.0
		return
	var boost: float = WING_BOOST if intent.boost else 1.0
	var vmin: float = WING_MIN_SPEED_FRAC * vm
	if intent.autopilot:
		heading = wrapf(heading + WING_AUTOPILOT_TURN * h, -PI, PI)
		speed = move_toward(speed, vm * 0.6, vm * WING_THROTTLE_RATE * h)
	else:
		var diff: float = wrapf(intent.look_yaw - heading, -PI, PI)
		var turn: float = clampf(diff, -WING_TURN_RATE * h, WING_TURN_RATE * h)
		turn -= clampf(intent.move.x, -1.0, 1.0) * WING_TURN_RATE * 0.6 * h
		heading = wrapf(heading + turn, -PI, PI)
		speed += clampf(intent.move.y, -1.0, 1.0) * vm * WING_THROTTLE_RATE * h
	speed = clampf(speed, vmin, vm * boost)
	var vy: float = 0.0
	if not intent.autopilot:
		vy = clampf(intent.vertical, -1.0, 1.0) * WING_CLIMB_FRAC * speed
	pos += forward() * speed * h
	pos.y += vy * h
	surf = surface_at(pos.x, pos.z)
	var ahead: Vector3 = pos + forward() * speed * WING_LOOKAHEAD_S
	var safe: float = maxf(surf, surface_at(ahead.x, ahead.z)) + SEAT_HEIGHT + WING_MIN_AGL
	if pos.y < safe:
		# Automatisch über Hindernisse ziehen; nie tiefer als die halbe Mindesthöhe.
		var rate: float = maxf(speed * WING_CLIMB_FRAC, 30.0)
		rate = maxf(rate, (safe - pos.y) * 4.0 / WING_LOOKAHEAD_S)
		pos.y = move_toward(pos.y, safe, rate * h)
		pos.y = maxf(pos.y, surf + SEAT_HEIGHT + WING_MIN_AGL * 0.5)
	pos.y = minf(pos.y, surf + SEAT_HEIGHT + def.ceiling)
	throttle = clampf(speed / maxf(vm, 1e-3), 0.0, 1.0)
	gas = throttle
	if not intent.autopilot and intent.move.y > 0.0:
		gas = 1.0


## Schiebt das Bodenfahrzeug aus allen Wand-Rechtecken ([WallBoxes]); Anstoßen bremst.
func _collide_walls(walls: PackedFloat32Array) -> void:
	var moved: bool = false
	for i: int in WallBoxes.count(walls):
		var push: Vector2 = WallBoxes.push_one(walls, i, Vector2(pos.x, pos.z), DRIVE_RADIUS)
		if push == Vector2.ZERO:
			continue
		moved = true
		pos.x += push.x
		pos.z += push.y
		var f: Vector3 = forward() * speed
		if f.x * push.x + f.z * push.y < 0.0:
			speed *= DRIVE_BONK
	if moved:
		pos.y = ground.height(pos.x, pos.z) + SEAT_HEIGHT


## Schiebt das Bodenfahrzeug aus allen Stamm-Kreisen; Anstoßen bremst.
func _collide(obstacles: PackedVector3Array) -> void:
	for o: Vector3 in obstacles:
		var dx: float = pos.x - o.x
		var dz: float = pos.z - o.y
		var r: float = o.z + DRIVE_RADIUS
		var d2: float = dx * dx + dz * dz
		if d2 >= r * r:
			continue
		var d: float = sqrt(d2)
		var nx: float = dx / d if d > 1e-6 else 1.0
		var nz: float = dz / d if d > 1e-6 else 0.0
		pos.x = o.x + nx * r
		pos.z = o.y + nz * r
		# Nur bremsen, wenn die Fahrt in den Stamm geht.
		var f: Vector3 = forward() * speed
		if f.x * nx + f.z * nz < 0.0:
			speed *= DRIVE_BONK
	if not obstacles.is_empty():
		pos.y = ground.height(pos.x, pos.z) + SEAT_HEIGHT

class_name PlayerMotion
extends RefCounted
## Bewegung des Spielers zu Fuß ohne Physik-Engine (M5.5 Teil 1, Konzept 2.3). Reine Logik:
## Zustand (Füße [member pos], [member vel], [member on_ground]) + Eingabe + dt → neuer
## Zustand. Bildraten-unabhängig durch feste Teilschritte ([constant SUBSTEP]); innerhalb
## eines Teilschritts exakte Wurfparabel, die Sprunghöhe ist damit genau
## [constant JUMP_HEIGHT].
##
## - Gehen [constant WALK_SPEED], Sprinten [constant SPRINT_SPEED], Springen (Leertaste),
##   in der Luft nur [constant AIR_CONTROL] der Lenkung.
## - Stämme: Kreis-Kollision gegen eine Liste von Hindernissen (x, z, Radius) in denselben
##   Koordinaten wie [member pos]; der Spieler gleitet daran entlang.
## - Boden (M5.5 Teil 2): [member ground] liefert die Geländehöhe (Standard: eben). Hänge bis
##   [constant MAX_SLOPE_DEG] sind begehbar, steilere halten auf und lassen abrutschen
##   (Tafelberg-Wände nur aus der Luft). Fällt der Boden steiler ab als ein Hang, hebt der
##   Spieler ab und fällt.
## - Wasser: tiefer als [constant WADE_DEPTH] bremst auf [constant WADE_FACTOR], tiefer als
##   [constant SWIM_DEPTH] schwimmt man (Füße auf Wasserspiegel − SWIM_DEPTH, Augen knapp über
##   der Oberfläche, kein Springen).
## - [member flying] (Debug „Freiflug“): keine Schwerkraft, Steigen/Sinken, schnell.
## - [member parachute] (M5.5 Teil 3, Absprung aus dem Flügler): Sinkrate
##   max([constant PARACHUTE_SINK], Höhe · [constant PARACHUTE_RATE]) – aus großer Höhe also
##   schnell, kurz vor dem Boden sanft –, volle Lenkung mit [constant PARACHUTE_SPEED]; nach
##   der Landung ist der Schirm weg.
## - Gebäude (Playtest-Runde 2, Paket W): begehbare Flächen ([member floors], [WallBoxes]:
##   Böden, Treppenläufe als Rampen, Podeste, Turm-Plattform) tragen den Spieler; Stufen bis
##   [constant STEP_HEIGHT] steigt er hinauf und hinab, höhere Kanten sind Wände. Wände mit
##   Höhenangabe (Innenwände, Geländer, Möbel) blockieren nur, wenn sie den Körper zwischen
##   Stufenhöhe und Kopf ([constant BODY_HEIGHT]) schneiden; Decken und Plattenunterseiten
##   bremsen den Sprung.

const GRAVITY: float = 12.0
const JUMP_HEIGHT: float = 1.1
const WALK_SPEED: float = 5.5
const SPRINT_SPEED: float = 8.5
const AIR_CONTROL: float = 0.4
## Beschleunigung am Boden (m/s²) – kurz, damit es direkt wirkt, aber nicht ruckt.
const GROUND_ACCEL: float = 40.0
const BODY_RADIUS: float = 0.3
## Abstand (m) zu Wänden (Gebäude, Maschinen, geparkte Fahrzeuge; Paket Q, H8): größer als der
## Körper, damit Hand und Werkzeug vor der Kamera nicht in Maschinen und Lkw stecken. An Stämme
## kommt der Spieler weiter nah heran (er muss sie fällen können).
const WALL_RADIUS: float = 0.7
const SUBSTEP: float = 1.0 / 240.0
## Freiflug: Grundgeschwindigkeit und Zuwachs je Meter Höhe.
const FLY_SPEED: float = 30.0
const FLY_SPEED_PER_M: float = 0.8
const MAX_STEPS: int = 240
const MAX_SLOPE_DEG: float = 35.0
## Abrutschen am zu steilen Hang (m/s²).
const SLIDE_ACCEL: float = 9.0
const WADE_DEPTH: float = 0.6
const WADE_FACTOR: float = 0.5
const SWIM_DEPTH: float = 1.4
## Abstand der Hang-Prüfung (m).
const SLOPE_EPS: float = 0.3
## Fallschirm: kleinste Sinkrate (m/s), Anteil der Höhe je Sekunde, Lenk-Tempo (m/s).
const PARACHUTE_SINK: float = 6.0
const PARACHUTE_RATE: float = 0.25
const PARACHUTE_SPEED: float = 8.0
## Gebäude: höchste Stufe (m), Körperhöhe bis zum Scheitel (m), Fußradius für die Standfläche
## (m; überbrückt Fugen zwischen Treppenläufen) und Abstand zu Wänden mit Höhenangabe (m; Türen
## sind 1,1 m breit, der Abstand zu Maschinen [constant WALL_RADIUS] passt nicht hindurch).
const STEP_HEIGHT: float = 0.3
const BODY_HEIGHT: float = 1.85
const FOOT_RADIUS: float = 0.2
const INTERIOR_RADIUS: float = 0.32

## Position der Füße.
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var on_ground: bool = true
var flying: bool = false
## Am Fallschirm (bis zur Landung).
var parachute: bool = false
## Boden und Wasserspiegel unter dem Spieler (in denselben Koordinaten wie [member pos]).
var ground: Ground = Ground.new()
## true, solange das Wasser tiefer als [constant SWIM_DEPTH] ist.
var swimming: bool = false
## Gezählte Sprünge (für Statistik/Erfolge später).
var jumps: int = 0
## Begehbare Flächen in der Nähe ([WallBoxes], Flächen-Liste; setzt [method step]).
var floors: PackedFloat32Array = PackedFloat32Array()
## true, solange der Spieler auf einer begehbaren Fläche statt auf dem Gelände steht.
var on_floor_surface: bool = false
var _walls: PackedFloat32Array = PackedFloat32Array()


## Boden (Standard: eben, kein Wasser). Unterklassen liefern das Gelände.
class Ground:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0

	## Wasserspiegel (−INF = kein Wasser).
	func water_level() -> float:
		return -INF

	## Wasserspiegel an (x, z) (Paket W2: der Nebenfluss steigt in Stufen); Standard
	## [method water_level].
	func water_at(_x: float, _z: float) -> float:
		return water_level()

	func is_flat() -> bool:
		return true


## Boden aus dem [Terrain]; [member origin] rechnet lokale in Weltkoordinaten um.
class TerrainGround:
	extends Ground
	var terrain: Terrain
	var origin: WorldOrigin

	func _init(p_terrain: Terrain, p_origin: WorldOrigin) -> void:
		terrain = p_terrain
		origin = p_origin

	func height(x: float, z: float) -> float:
		return terrain.height(origin.x + x, origin.z + z)

	func water_level() -> float:
		return Terrain.WATER_LEVEL

	func water_at(x: float, z: float) -> float:
		return terrain.water_level_at(origin.x + x, origin.z + z)

	func is_flat() -> bool:
		return false


## Eingabe eines Bildes.
class Intent:
	extends RefCounted
	## x = rechts, y = vorwärts (Länge ≤ 1).
	var move: Vector2 = Vector2.ZERO
	## Blickrichtung (rad, wie rotation.y: 0 = −Z).
	var yaw: float = 0.0
	var jump: bool = false
	var sprint: bool = false
	## Freiflug: +1 steigen, −1 sinken.
	var vertical: float = 0.0


## Startgeschwindigkeit für [constant JUMP_HEIGHT].
static func jump_speed() -> float:
	return sqrt(2.0 * GRAVITY * JUMP_HEIGHT)


## Standfläche an (x, z): Gelände, im tiefen Wasser die Schwimmlage.
func floor_at(x: float, z: float) -> float:
	var g: float = ground.height(x, z)
	return maxf(g, ground.water_at(x, z) - SWIM_DEPTH)


## Standfläche an (x, z) inklusive begehbarer Flächen ([member floors]), deren Oberkante
## höchstens [param max_y] ist (Stufe über den Füßen).
func support_at(x: float, z: float, max_y: float) -> float:
	var g: float = floor_at(x, z)
	if floors.is_empty():
		return g
	return maxf(g, WallBoxes.support(floors, Vector2(x, z), FOOT_RADIUS, max_y))


## Wassertiefe an (x, z) (0 auf dem Trockenen).
func depth_at(x: float, z: float) -> float:
	return maxf(ground.water_at(x, z) - ground.height(x, z), 0.0)


## Ein Bild weiterrechnen. [param obstacles]: je Hindernis Vector3(x, z, Radius);
## [param walls]: Gebäude und geparkte Fahrzeuge als Rechtecke ([WallBoxes], M5.7 Teil 2);
## [param p_floors]: begehbare Flächen (Paket W).
func step(
	intent: Intent,
	dt: float,
	obstacles: PackedVector3Array = PackedVector3Array(),
	walls: PackedFloat32Array = PackedFloat32Array(),
	p_floors: PackedFloat32Array = PackedFloat32Array()
) -> void:
	if dt <= 0.0:
		return
	floors = p_floors
	_walls = walls
	var n: int = clampi(ceili(dt / SUBSTEP - 1e-6), 1, MAX_STEPS)
	var h: float = dt / float(n)
	var wish: Vector3 = _wish_dir(intent)
	swimming = depth_at(pos.x, pos.z) > SWIM_DEPTH
	if intent.jump and on_ground and not flying and not swimming and not parachute:
		vel.y = jump_speed()
		on_ground = false
		jumps += 1
	for _i: int in n:
		if flying:
			_fly_substep(intent, wish, h)
		else:
			_substep(intent, wish, h)
		_collide(obstacles)
		if not flying and (not walls.is_empty() or not floors.is_empty()):
			_collide_walls(walls)
	swimming = depth_at(pos.x, pos.z) > SWIM_DEPTH


func _wish_dir(intent: Intent) -> Vector3:
	var m: Vector2 = intent.move.limit_length(1.0)
	var fwd: Vector3 = Vector3(-sin(intent.yaw), 0.0, -cos(intent.yaw))
	var right: Vector3 = Vector3(cos(intent.yaw), 0.0, -sin(intent.yaw))
	return right * m.x + fwd * m.y


func _substep(intent: Intent, wish: Vector3, h: float) -> void:
	if parachute and not on_ground:
		_parachute_substep(wish, h)
		return
	parachute = false
	var speed: float = SPRINT_SPEED if intent.sprint else WALK_SPEED
	if depth_at(pos.x, pos.z) > WADE_DEPTH:
		speed *= WADE_FACTOR
	var target: Vector3 = wish * speed
	var flat: Vector3 = Vector3(vel.x, 0.0, vel.z)
	var accel: float = GROUND_ACCEL * (1.0 if on_ground else AIR_CONTROL)
	var steep: bool = on_ground and not ground.is_flat() and _steep_up(pos.x, pos.z) != Vector2.ZERO
	if not steep:
		flat = flat.move_toward(target, accel * h)
	vel.x = flat.x
	vel.z = flat.z
	if on_ground and not ground.is_flat():
		_limit_slope(h)
	var step_len: float = Vector2(vel.x, vel.z).length() * h
	pos.x += vel.x * h
	pos.z += vel.z * h
	var terrain_y: float = floor_at(pos.x, pos.z)
	var floor_y: float = support_at(pos.x, pos.z, pos.y + STEP_HEIGHT)
	var surface: bool = floor_y > terrain_y
	if on_ground:
		var drop: float = pos.y - floor_y
		# Fällt der Boden steiler ab als ein begehbarer Hang, hebt der Spieler ab; an Kanten von
		# Böden und Stufen (bis STEP_HEIGHT) steigt er hinab.
		var stair: bool = (surface or on_floor_surface) and drop <= STEP_HEIGHT
		if drop > step_len * 1.2 + 0.02 and not stair:
			on_ground = false
		else:
			pos.y = floor_y
			vel.y = 0.0
			on_floor_surface = surface
			return
	# Exakte Parabel im Teilschritt.
	var prev_y: float = pos.y
	pos.y += vel.y * h - 0.5 * GRAVITY * h * h
	vel.y -= GRAVITY * h
	_limit_head()
	# Standfläche mit derselben Stufen-Toleranz wie am Boden: Eine Rampe, die unter dem Sprung
	# schneller steigt als die Füße (Wachturm, Sprint), trägt weiter, statt dass der Spieler in
	# ihr versinkt und seitlich hinausgeschoben wird.
	floor_y = support_at(pos.x, pos.z, maxf(pos.y, prev_y) + STEP_HEIGHT)
	if pos.y <= floor_y:
		pos.y = floor_y
		# Steigend über einer Rampe bleibt der Sprung erhalten; am Gelände landet er wie bisher.
		if vel.y <= 0.0 or floor_y <= terrain_y:
			vel.y = 0.0
			on_ground = true
			on_floor_surface = floor_y > terrain_y


## Decke: Der Kopf stößt an Unterkanten von Wänden mit Höhenangabe und von Flächen darüber.
func _limit_head() -> void:
	if vel.y <= 0.0 or (floors.is_empty() and _walls.is_empty()):
		return
	var p: Vector2 = Vector2(pos.x, pos.z)
	var top: float = WallBoxes.ceiling(_walls, floors, p, BODY_RADIUS, pos.y + STEP_HEIGHT)
	if pos.y + BODY_HEIGHT > top:
		pos.y = top - BODY_HEIGHT
		vel.y = 0.0


func _parachute_substep(wish: Vector3, h: float) -> void:
	var flat: Vector3 = Vector3(vel.x, 0.0, vel.z).move_toward(
		wish * PARACHUTE_SPEED, GROUND_ACCEL * h
	)
	var floor_y: float = floor_at(pos.x, pos.z)
	vel = Vector3(flat.x, -maxf(PARACHUTE_SINK, (pos.y - floor_y) * PARACHUTE_RATE), flat.z)
	pos += vel * h
	floor_y = floor_at(pos.x, pos.z)
	if pos.y <= floor_y:
		pos.y = floor_y
		vel.y = 0.0
		on_ground = true
		parachute = false


## Absprung: am Fallschirm ab der aktuellen Lage, Vorwärtsfahrt [param carry] wird mitgenommen
## (gedämpft auf das Lenk-Tempo).
func open_parachute(carry: Vector3 = Vector3.ZERO) -> void:
	flying = false
	parachute = true
	on_ground = false
	vel = Vector3(carry.x, 0.0, carry.z).limit_length(PARACHUTE_SPEED)


## Hangaufwärts-Richtung (normiert), falls der Hang an (x, z) zu steil ist, sonst ZERO.
func _steep_up(x: float, z: float) -> Vector2:
	if depth_at(x, z) > SWIM_DEPTH:
		return Vector2.ZERO
	var gx: float = ground.height(x + SLOPE_EPS, z) - ground.height(x - SLOPE_EPS, z)
	var gz: float = ground.height(x, z + SLOPE_EPS) - ground.height(x, z - SLOPE_EPS)
	var g: Vector2 = Vector2(gx, gz) / (2.0 * SLOPE_EPS)
	var gl: float = g.length()
	if gl <= tan(deg_to_rad(MAX_SLOPE_DEG)):
		return Vector2.ZERO
	return g / gl


## Zu steiler Hang voraus: Bewegung hangaufwärts aufheben und abrutschen lassen.
func _limit_slope(h: float) -> void:
	var up: Vector2 = _steep_up(pos.x + vel.x * h, pos.z + vel.z * h)
	if up == Vector2.ZERO:
		return
	var vu: float = vel.x * up.x + vel.z * up.y
	if vu > 0.0:
		vel.x -= up.x * vu
		vel.z -= up.y * vu
	vel.x -= up.x * SLIDE_ACCEL * h
	vel.z -= up.y * SLIDE_ACCEL * h


func _fly_substep(intent: Intent, wish: Vector3, h: float) -> void:
	var floor_y: float = floor_at(pos.x, pos.z)
	var height: float = maxf(pos.y - floor_y, 0.0)
	var speed: float = FLY_SPEED + FLY_SPEED_PER_M * height
	if intent.sprint:
		speed *= 4.0
	vel = (wish + Vector3(0.0, intent.vertical, 0.0)).limit_length(1.0) * speed
	pos += vel * h
	floor_y = floor_at(pos.x, pos.z)
	if pos.y < floor_y:
		pos.y = floor_y
	on_ground = pos.y <= floor_y + 1e-3


## Schiebt die Füße aus allen Stamm-Kreisen und nimmt die Geschwindigkeit in den Stamm weg.
func _collide(obstacles: PackedVector3Array) -> void:
	for o: Vector3 in obstacles:
		var dx: float = pos.x - o.x
		var dz: float = pos.z - o.y
		var r: float = o.z + BODY_RADIUS
		var d2: float = dx * dx + dz * dz
		if d2 >= r * r:
			continue
		var d: float = sqrt(d2)
		var nx: float = 1.0
		var nz: float = 0.0
		if d > 1e-6:
			nx = dx / d
			nz = dz / d
		pos.x = o.x + nx * r
		pos.z = o.y + nz * r
		var vn: float = vel.x * nx + vel.z * nz
		if vn < 0.0:
			vel.x -= vn * nx
			vel.z -= vn * nz


## Schiebt die Füße aus allen Wand-Rechtecken ([WallBoxes]) und nimmt die Geschwindigkeit in
## die Wand weg (der Spieler gleitet an der Wand entlang).
## Wände mit Höhenangabe zählen nur, wenn sie den Körper zwischen Stufenhöhe und Scheitel
## schneiden (Abstand [constant INTERIOR_RADIUS]); ebenso der massive Teil begehbarer Flächen,
## die höher als eine Stufe liegen (Treppenwangen, Sockel, Plattformkanten).
func _collide_walls(walls: PackedFloat32Array) -> void:
	var y_lo: float = pos.y + STEP_HEIGHT
	var y_hi: float = pos.y + BODY_HEIGHT
	for i: int in WallBoxes.count(walls):
		var bounded: bool = WallBoxes.is_bounded(walls, i)
		if bounded and not WallBoxes.overlaps_y(walls, i, y_lo, y_hi):
			continue
		var r: float = INTERIOR_RADIUS if bounded else WALL_RADIUS
		_apply_push(WallBoxes.push_one(walls, i, Vector2(pos.x, pos.z), r))
	for i: int in WallBoxes.floor_count(floors):
		_apply_push(
			WallBoxes.floor_push(floors, i, Vector2(pos.x, pos.z), INTERIOR_RADIUS, y_lo, y_hi)
		)


func _apply_push(push: Vector2) -> void:
	if push == Vector2.ZERO:
		return
	pos.x += push.x
	pos.z += push.y
	var n: Vector2 = push.normalized()
	var vn: float = vel.x * n.x + vel.z * n.y
	if vn < 0.0:
		vel.x -= vn * n.x
		vel.z -= vn * n.y


## Waagerechte Geschwindigkeit (m/s), z. B. fürs Wippen des Werkzeugs.
func ground_speed() -> float:
	return Vector2(vel.x, vel.z).length()


## Stammradius eines Baums (m) für die Kollision (Konzept 2.3: Stammradius × Größe + 0,3 m;
## die 0,3 m sind [constant BODY_RADIUS]).
static func trunk_radius(tree_scale: float) -> float:
	return ForestCells.TRUNK_RADIUS * tree_scale

class_name CrewTask
extends RefCounted
## Arbeitsablauf eines Crew-Mitglieds (M5.5 Teil 4, Konzept 5.4b). Reine Logik, keine Nodes:
## zum Baum gehen → Position einnehmen → arbeiten (Animationszyklen, je Zyklus ein Hieb) →
## der Baum fällt → kurz verschnaufen → nächster Baum.
##
## Der Baum fällt **genau dann, wenn die Arbeit erledigt ist**: frühestens nach
## [member Params.min_cycles] Zyklen (= harte Mindestzeit der Art, [FellTiming]) und erst, wenn
## die Simulation ihn gefällt hat ([param due] in [method step]). Ist er schon fällig, bevor die
## Crew fertig ist, hält die Darstellung ihn stehend fest, bis die Mindestzeit um ist (nie eher
## fällen). Ist er noch nicht fällig, arbeitet die Figur weiter und wartet am Stamm. So folgt
## die Crew der Simulation und steuert sie
## nicht. Playtest-Runde 2 (A2): Gefällt wird **nur am Baum** (Zustand WORK). Ist der Baum
## fällig, während die Einheit noch unterwegs ist, beeilt sie sich ([constant HURRY]); hängt sie
## fest, steht sie nach [method _stuck_limit] Sekunden am Standplatz.
##
## Wege: [method set_route] gibt Wegpunkte vor (aus [CrewRoute], um Wald, Wasser und Gebäude
## herum). Fahrzeuge ([member Params.drives]) fahren in Fahrtrichtung, lenken mit
## [member Params.turn_rate] und bremsen in engen Kurven; Menschen gehen und weichen Stämmen aus.
## Weltkoordinaten x/z als Vector2 (64-bit-Floats sind hier nicht nötig: Crews arbeiten in
## der Nähe des Spielers; die Darstellung rechnet lokal um).

enum State { IDLE, WALK, SETUP, WORK, FELL, REST, BLOCKED }
## Animation, die die Darstellung zeigen soll.
enum Anim { IDLE, WALK, WORK, POINT, CARRY }

## Pause nach dem Fall (Baum fallen sehen) und Erholung (s).
const FELL_S: float = 1.6
## Ankunft am Standplatz (m) und Abstand, ab dem ein Stamm umgangen wird.
const ARRIVE_EPS: float = 0.15
const AVOID_MARGIN: float = 0.55
const LOOKAHEAD: float = 2.2
## Wendegeschwindigkeit (rad/s) der Fußgänger.
const TURN_RATE: float = 5.0
## Zwischenpunkte eines Wegs gelten in diesem Abstand (m) als erreicht.
const WAYPOINT_EPS: float = 0.8
## Fahrzeuge: ab diesem Abstand (m) zum Standplatz rollen sie direkt hinein.
const DOCK_DIST: float = 1.2
## Tempo-Faktor, wenn der Zielbaum schon fällig ist und die Einheit noch unterwegs.
const HURRY: float = 2.2
## Festgefahren: nach so viel mehr Zeit als nötig (Faktor und Zuschlag in s) steht sie am Platz.
const STUCK_FACTOR: float = 2.5
const STUCK_EXTRA_S: float = 8.0

var params: Params = Params.new()
var state: State = State.IDLE
## Position (Welt-x/z) und Kurs (rad, wie rotation.y: 0 = Blick nach −Z).
var pos: Vector2 = Vector2.ZERO
var heading: float = 0.0
## Ziel: Zellen-Schlüssel des Baums (beliebige Ganzzahl, auch negativ), ob es eins gibt,
## Stammfuß (Welt) und Standplatz.
var target_key: int = -1
var has_target: bool = false
var target_pos: Vector2 = Vector2.ZERO
var stand: Vector2 = Vector2.ZERO
## Wegpunkte bis zum Standplatz (leer = gerade Linie) und der nächste anzufahrende.
var path: PackedVector2Array = PackedVector2Array()
var path_i: int = 0
## Länge des Wegs beim Losgehen (m), für die Festgefahren-Prüfung.
var route_len: float = 0.0
## Fahrtempo (m/s) im letzten Schritt (Räder, Ketten, Schritt-Animation).
var speed_now: float = 0.0
## Abgeschlossene Arbeitszyklen am aktuellen Baum, Zeit im Zustand, seit wann fällig.
var cycles: int = 0
var time_in_state: float = 0.0
var due_for: float = -1.0
## Ereignisse des letzten [method step] (die Darstellung liest und spielt Ton/Späne/Fall).
var hit_now: bool = false
var fell_now: bool = false
## Im letzten Schritt festgefahren, Ziel aufgegeben (R3-14): Die Sicht gibt den Baum frei.
var stuck_now: bool = false
## Gefällte Bäume insgesamt (Statistik, Tests).
var felled: int = 0
## Tempo-Faktor (0..1) der Kolonne für den nächsten Schritt ([method CrewSpacing.yield_scale]):
## Die Darstellung setzt ihn, wenn vor der Einheit eine andere mit Vorrang steht (Paket Q, H12).
var yield_scale: float = 1.0


## Kennwerte eines Ablaufs je Art.
class Params:
	extends RefCounted
	## Gehen bzw. Fahren (m/s), Abstand des Standplatzes zum Stamm (m).
	var speed: float = 1.5
	var stand_dist: float = 1.1
	## Dauer eines Arbeitszyklus (s), Zeitpunkt des Treffers im Zyklus (Anteil).
	var cycle_s: float = 1.0
	var hit_at: float = 0.55
	var min_cycles: int = 4
	## Wie lange ein fälliger Baum höchstens festgehalten wird (s).
	var max_hold_s: float = 6.0
	var setup_s: float = 0.35
	var rest_s: float = 0.8
	## Animation während der Arbeit (Einweiser zeigen, statt zu hacken).
	var work_anim: Anim = Anim.WORK
	## Fahrzeug: fährt in Fahrtrichtung und lenkt mit [member turn_rate] (rad/s).
	var drives: bool = false
	## Tiere: Der Stammradius des Zielbaums kommt zum Standabstand hinzu.
	var add_trunk: bool = false
	var turn_rate: float = TURN_RATE


## Kennwerte für [param kind] ([enum CrewPlan.Kind]). [param min_work_s]: harte Mindestzeit (s)
## der Arbeit am Baum ([FellTiming], Daten `felling`); < 0 = Standardwert der Art. Die Zahl der
## Zyklen ([member Params.min_cycles]) wird daraus aufgerundet.
static func params_for(kind: CrewPlan.Kind, min_work_s: float = -1.0) -> Params:
	var p: Params = Params.new()
	match kind:
		CrewPlan.Kind.LABORER:
			p.speed = 1.6
			p.stand_dist = 1.15
			p.cycle_s = 1.0
			p.min_cycles = 5
		CrewPlan.Kind.SAWYER:
			p.speed = 1.5
			p.stand_dist = 1.45
			p.cycle_s = 0.8
			p.min_cycles = 4
		CrewPlan.Kind.BULLDOZER:
			p.speed = 3.0
			p.stand_dist = 3.4
			p.cycle_s = 1.2
			p.min_cycles = 2
			p.setup_s = 0.6
			p.drives = true
			p.turn_rate = 1.1
		CrewPlan.Kind.HARVESTER:
			p.speed = 2.6
			p.stand_dist = 5.5
			p.cycle_s = 1.1
			p.min_cycles = 3
			p.setup_s = 0.8
			p.drives = true
			p.turn_rate = 0.9
		CrewPlan.Kind.TERMITE:
			# Trupp aus fünf Termiten: nagt am Stammfuß (Biss bei Bild 4 und 16 von 24).
			p.speed = CrewPlan.walk_speed_of(CrewPlan.Kind.TERMITE)
			p.stand_dist = CrewPlan.reach_of(CrewPlan.Kind.TERMITE)
			p.add_trunk = true
			p.cycle_s = 1.0
			p.hit_at = 0.15
			p.min_cycles = 6
			p.turn_rate = 4.0
		CrewPlan.Kind.WOODPECKER:
			p.speed = CrewPlan.walk_speed_of(CrewPlan.Kind.WOODPECKER)
			p.stand_dist = CrewPlan.reach_of(CrewPlan.Kind.WOODPECKER)
			p.add_trunk = true
			p.cycle_s = 1.0
			p.hit_at = 0.05
			p.min_cycles = 6
		CrewPlan.Kind.SQUIRREL:
			p.speed = CrewPlan.walk_speed_of(CrewPlan.Kind.SQUIRREL)
			p.stand_dist = CrewPlan.reach_of(CrewPlan.Kind.SQUIRREL)
			p.add_trunk = true
			p.cycle_s = 1.0
			p.hit_at = 0.05
			p.min_cycles = 5
		CrewPlan.Kind.BEAVER:
			p.speed = CrewPlan.walk_speed_of(CrewPlan.Kind.BEAVER)
			p.stand_dist = CrewPlan.reach_of(CrewPlan.Kind.BEAVER)
			p.add_trunk = true
			p.cycle_s = 1.0
			p.hit_at = 0.05
			p.min_cycles = 4
		CrewPlan.Kind.CHAIN:
			# Bulldozer-Paar mit Ankerkette: zieht nach dem Einhaken vom Wald weg.
			p.speed = 2.6
			p.stand_dist = 7.0
			p.cycle_s = 1.6
			p.min_cycles = 2
			p.setup_s = 0.9
			p.drives = true
			p.turn_rate = 0.8
		_:
			p.min_cycles = 3
	if FellTiming.DEFAULT_MIN_WORK_S.has(int(kind)):
		var work: float = min_work_s if min_work_s > 0.0 else FellTiming.default_min_work(kind)
		p.min_cycles = maxi(ceili(work / p.cycle_s - 1e-6), 1)
	return p


func _init(p_params: Params = null, p_pos: Vector2 = Vector2.ZERO) -> void:
	if p_params != null:
		params = p_params
	pos = p_pos


## true, wenn die Einheit einen neuen Baum braucht.
func needs_target() -> bool:
	return state == State.IDLE


## Neuer Zielbaum (Stammfuß [param at], Schlüssel [param key]); der Standplatz liegt auf der
## Seite, von der die Einheit kommt.
func assign(key: int, at: Vector2) -> void:
	target_key = key
	has_target = true
	target_pos = at
	var away: Vector2 = pos - at
	if away.length_squared() < 1e-6:
		away = Vector2(0.0, 1.0)
	stand = at + away.normalized() * params.stand_dist
	path = PackedVector2Array()
	path_i = 0
	route_len = pos.distance_to(stand)
	cycles = 0
	due_for = -1.0
	_enter(State.WALK)


## Standplatz [param p_stand] und Weg dorthin ([param p_path]: Wegpunkte ohne den Start, leer =
## gerade Linie) nach [method assign] setzen.
func set_route(p_stand: Vector2, p_path: PackedVector2Array) -> void:
	stand = p_stand
	path = p_path
	path_i = 0
	route_len = CrewRoute.length(pos, path) if not path.is_empty() else pos.distance_to(stand)


## Ziel aufgeben (z. B. vom Spieler gefällt, Einheit abgezogen).
func drop() -> void:
	target_key = -1
	has_target = false
	_enter(State.IDLE)


## Fortschritt im aktuellen Arbeitszyklus (0..1), für Werkzeug-Animationen.
func cycle_phase() -> float:
	if state != State.WORK or params.cycle_s <= 0.0:
		return 0.0
	return fposmod(time_in_state, params.cycle_s) / params.cycle_s


## Ein Schritt um [param dt] s. [param due]: Die Simulation hat den Zielbaum gefällt.
## [param gone]: Der Baum ist weg (vom Spieler gefällt). [param blocked]: Widerstand – alle
## stehen herum. [param obstacles]: Stämme in der Nähe (x, z, Radius; Welt).
func step(dt: float, due: bool, gone: bool, blocked: bool, obstacles: PackedVector3Array) -> void:
	hit_now = false
	fell_now = false
	stuck_now = false
	if dt <= 0.0:
		return
	if blocked:
		if state != State.BLOCKED:
			_enter(State.BLOCKED)
		time_in_state += dt
		return
	if state == State.BLOCKED:
		_enter(State.WALK if has_target else State.IDLE)
	if gone and has_target and state in [State.WALK, State.SETUP, State.WORK]:
		drop()
	if due and has_target:
		due_for = maxf(due_for, 0.0) + dt
	time_in_state += dt
	speed_now = 0.0
	match state:
		State.WALK:
			_walk(dt, obstacles)
			if state == State.WALK and time_in_state > _stuck_limit():
				# Festgefahren: Ziel aufgeben und neu planen, nie durch Wände zum Standplatz
				# springen (Befund R3-14).
				stuck_now = true
				drop()
		State.SETUP:
			_face(target_pos, dt)
			if time_in_state >= params.setup_s:
				_enter(State.WORK)
				# Die Haltezeit eines fälligen Baums zählt erst ab Arbeitsbeginn.
				if due_for > 0.0:
					due_for = 0.0
		State.WORK:
			_face(target_pos, dt)
			_work(dt)
		State.FELL:
			if time_in_state >= FELL_S:
				_enter(State.REST)
		State.REST:
			if time_in_state >= params.rest_s:
				target_key = -1
				has_target = false
				_enter(State.IDLE)


## Animation für den aktuellen Zustand.
func anim() -> Anim:
	match state:
		State.WALK:
			return Anim.WALK
		State.WORK:
			return params.work_anim
		_:
			return Anim.IDLE


func _enter(s: State) -> void:
	state = s
	time_in_state = 0.0


func _work(dt: float) -> void:
	var c: float = params.cycle_s
	var before: float = time_in_state - dt
	# Treffer, wenn der Zyklus-Zeitpunkt hit_at überschritten wird.
	var k0: float = floorf((before - params.hit_at * c) / c)
	var k1: float = floorf((time_in_state - params.hit_at * c) / c)
	if k1 > k0 and time_in_state >= params.hit_at * c:
		hit_now = true
	var done: int = floori(time_in_state / c)
	if done > cycles:
		cycles = done
		# Harte Mindestzeit: nie vor getaner Arbeit, auch nicht nach langem Festhalten.
		if due_for >= 0.0 and cycles >= params.min_cycles:
			_fell()


func _fell() -> void:
	fell_now = true
	felled += 1
	_enter(State.FELL)


func _walk(dt: float, obstacles: PackedVector3Array) -> void:
	var goal: Vector2 = stand
	var last: bool = true
	while path_i < path.size():
		goal = path[path_i]
		last = path_i == path.size() - 1
		if last or pos.distance_to(goal) > WAYPOINT_EPS:
			break
		path_i += 1
	if path_i >= path.size():
		goal = stand
		last = true
	var to: Vector2 = goal - pos
	var dist: float = to.length()
	if last and dist <= ARRIVE_EPS:
		pos = stand
		_enter(State.SETUP)
		return
	var speed: float = params.speed * (HURRY if due_for > params.max_hold_s * 0.5 else 1.0)
	speed *= clampf(yield_scale, 0.0, 1.0)
	var dir: Vector2 = to / maxf(dist, 1e-6)
	if params.drives and not (last and dist < DOCK_DIST):
		_drive(dir, minf(speed * dt, dist), dt)
		return
	if not params.drives:
		dir = steer(pos, dir, obstacles, target_pos)
	var stepv: float = minf(speed * dt, dist)
	pos += dir * stepv
	speed_now = stepv / dt
	if params.drives or stepv <= 0.0:
		return
	_face(pos + dir, dt)


## Fahrzeug: in Fahrtrichtung, lenkt zur Richtung [param dir] und bremst, solange es quer
## steht (Kettenfahrzeuge drehen dabei fast auf der Stelle).
func _drive(dir: Vector2, max_step: float, dt: float) -> void:
	var want: float = atan2(-dir.x, -dir.y)
	var diff: float = wrapf(want - heading, -PI, PI)
	var turn: float = params.turn_rate * dt
	heading = wrapf(heading + clampf(diff, -turn, turn), -PI, PI)
	var align: float = clampf(cos(diff), 0.0, 1.0)
	var stepv: float = max_step * align * align
	pos += Vector2(-sin(heading), -cos(heading)) * stepv
	speed_now = stepv / dt


## So lange (s) darf ein Weg dauern, bevor die Einheit als festgefahren gilt.
func _stuck_limit() -> float:
	return route_len / maxf(params.speed, 0.1) * STUCK_FACTOR + STUCK_EXTRA_S


## Richtung [param dir] von [param from] aus, an Stämmen vorbei (der Zielbaum
## [param ignore] zählt nicht). Gerade Linie mit seitlichem Ausweichen (Konzept 5.4b).
static func steer(
	from: Vector2, dir: Vector2, obstacles: PackedVector3Array, ignore: Vector2
) -> Vector2:
	var out: Vector2 = dir
	for o: Vector3 in obstacles:
		var c: Vector2 = Vector2(o.x, o.y)
		if c.distance_squared_to(ignore) < 0.01:
			continue
		var rel: Vector2 = c - from
		var ahead: float = rel.dot(dir)
		if ahead <= 0.0 or ahead > LOOKAHEAD:
			continue
		var lateral: float = rel.dot(Vector2(-dir.y, dir.x))
		var clear: float = o.z + AVOID_MARGIN
		if absf(lateral) < clear:
			var side: float = -1.0 if lateral > 0.0 else 1.0
			out += Vector2(-dir.y, dir.x) * side * (1.0 - absf(lateral) / clear) * 1.5
	return out.normalized() if out.length_squared() > 1e-8 else dir


func _face(at: Vector2, dt: float) -> void:
	var d: Vector2 = at - pos
	if d.length_squared() < 1e-6:
		return
	var want: float = atan2(-d.x, -d.y)
	var diff: float = wrapf(want - heading, -PI, PI)
	heading += clampf(diff, -params.turn_rate * dt, params.turn_rate * dt)

class_name CrewSpread
extends RefCounted
## Abstand zwischen den Einheiten der [CrewView] (Playtest-Runde 2, Paket Q, Teil 4: H12
## „Fahrzeuge stecken ineinander, Figuren stehen in Ketten und Rädern“). Verbindet die reine
## Logik [CrewSpacing] mit den Mitgliedern der Ansicht (ausgelagert, Dateigrenze):
## - Standplätze prüfen den ganzen Grundriss gegen die Grundrisse der anderen (am Standplatz,
##   Blick zum Baum) und halten die Fahrspur der Holz-Lkw frei ([method occupied],
##   [method fits]).
## - Fahrzeuge fahren in Kolonne: Vor einer Einheit mit Vorrang bremsen sie; hängen sie länger
##   fest, suchen sie einen Weg um die stehenden Grundrisse herum ([method before_step]).
## - Nach jedem Schritt werden überlappende bewegliche Einheiten auseinandergeschoben, Menschen
##   aus den Grundrissen der Fahrzeuge heraus ([method after_step]).
## - Neue oder versetzte Einheiten werden beim Erscheinen verteilt ([method spread_spawn]).

## Nach so vielen Sekunden Warten in der Kolonne sucht ein Fahrzeug einen Umweg.
const REROUTE_AFTER_S: float = 2.5
## Durchgänge der Trennung je Bild bzw. beim Erscheinen.
const ITERATIONS: int = 2
const SPAWN_ITERATIONS: int = 24


## true, wenn das Mitglied an seinem Baum steht und nicht verschoben wird.
static func is_fixed(m: CrewView.Member) -> bool:
	if not (CrewPlan.KINDS[m.unit.kind]["claims"] as bool):
		return false
	return (
		m.task.state
		in [CrewTask.State.SETUP, CrewTask.State.WORK, CrewTask.State.FELL, CrewTask.State.REST]
	)


## Körper aller Mitglieder am Boden (Reihenfolge wie [member CrewView._order]) plus die nahen
## Holz-Lkw als feste Körper. [param out_members] bekommt je Körper das Mitglied (null = Lkw).
static func bodies(v: CrewView, out_members: Array[CrewView.Member]) -> Array[CrewSpacing.Body]:
	var out: Array[CrewSpacing.Body] = []
	var prio: int = 0
	for id: int in v._order:
		var m: CrewView.Member = v._members[id]
		prio += 1
		if CrewSpacing.airborne(m.unit.kind) or m.dist > CrewPlan.MACHINE_RANGE:
			continue
		out.append(CrewSpacing.Body.new(m.unit.kind, m.task.pos, m.task.heading, is_fixed(m), prio))
		out_members.append(m)
	for t: Vector3 in v._road.near_bodies:
		out.append(CrewSpacing.Body.new(CrewPlan.Kind.TRUCK, Vector2(t.x, t.y), t.z, true, 0))
		out_members.append(null)
	return out


## Belegte Kreise der anderen Einheiten für den Standplatz von [param me]: ihr Grundriss am
## Standplatz (Blick zum Baum), wenn sie einen haben, sonst an ihrer Lage.
static func occupied(v: CrewView, me: CrewView.Member) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for m: CrewView.Member in v._members.values():
		if m == me or CrewSpacing.airborne(m.unit.kind):
			continue
		if m.task.has_target:
			var h: float = CrewSpacing.heading_to(m.task.stand, m.task.target_pos)
			if m.task.target_key < 0:
				# Begleiter ohne eigenen Baum: Blick zum Baum des Anführers ist hier egal.
				h = m.task.heading
			out.append_array(CrewSpacing.footprint(m.unit.kind, m.task.stand, h))
		else:
			out.append_array(CrewSpacing.footprint(m.unit.kind, m.task.pos, m.task.heading))
	return out


## Prüfung `func(stand: Vector2) -> bool` für [method CrewRoute.stand_point]: Grundriss von
## [param me] am Standplatz frei von [param occ] und der Lkw-Spur.
static func fits(
	v: CrewView, me: CrewView.Member, tree: Vector2, occ: PackedVector3Array
) -> Callable:
	var kind: CrewPlan.Kind = me.unit.kind
	var lanes: PackedVector2Array = v._road.lane_route
	return func(stand: Vector2) -> bool: return CrewSpacing.fits(kind, stand, tree, occ, lanes)


## Vor dem Schritt: Kolonnen-Tempo der fahrenden Einheiten setzen, bei langem Warten einen
## Umweg um die stehenden Grundrisse suchen; Menschen weichen den Fahrzeugen aus.
static func before_step(v: CrewView, dt: float) -> void:
	var members: Array[CrewView.Member] = []
	var list: Array[CrewSpacing.Body] = bodies(v, members)
	for i: int in list.size():
		var m: CrewView.Member = members[i]
		if m == null:
			continue
		m.task.yield_scale = 1.0
		if m.task.state != CrewTask.State.WALK:
			m.wait = 0.0
			continue
		var dir: Vector2 = _travel_dir(m.task)
		if m.task.params.drives or m.unit.kind == CrewPlan.Kind.MECH:
			var rest: float = _rest_length(m.task)
			m.task.yield_scale = CrewSpacing.yield_scale(list[i], dir, list, rest)
			m.wait = m.wait + dt if m.task.yield_scale <= 0.01 else 0.0
			if m.wait > REROUTE_AFTER_S:
				m.wait = 0.0
				_reroute(v, m, list, i)


## Nach dem Schritt: Überlappungen auflösen (bewegliche Einheiten auseinander, Menschen aus
## den Fahrzeugen heraus); nicht auf unbefahrbaren Boden.
static func after_step(v: CrewView, iterations: int = ITERATIONS) -> void:
	var members: Array[CrewView.Member] = []
	var list: Array[CrewSpacing.Body] = bodies(v, members)
	if list.size() < 2:
		return
	var shift: PackedVector2Array = CrewSpacing.separate(list, iterations, Callable())
	for i: int in shift.size():
		var m: CrewView.Member = members[i]
		if m == null or shift[i] == Vector2.ZERO:
			continue
		var to: Vector2 = m.task.pos + shift[i]
		var ok: Callable = v.nav.checker(CrewNav.profile_for(m.unit.kind))
		# Nicht in den Wald, ins Wasser oder in eine Wand schieben (steht es schon dort: heraus).
		if (ok.call(m.task.pos) as bool) and not (ok.call(to) as bool):
			continue
		m.task.pos = to


## Neue bzw. versetzte Einheiten an ihrer Stelle verteilen, bis sich keine Grundrisse mehr
## überlappen.
static func spread_spawn(v: CrewView) -> void:
	after_step(v, SPAWN_ITERATIONS)


## Fahrzeug-Grundrisse in der Nähe von [param p] als Hindernisse (x, z, Radius) für gehende
## Menschen ([method CrewTask.steer]).
static func vehicle_obstacles(v: CrewView, p: Vector2, radius: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for m: CrewView.Member in v._members.values():
		var shape: bool = CrewSpacing.SHAPES.has(m.unit.kind)
		if not shape or m.task.pos.distance_to(p) > radius + CrewSpacing.reach(m.unit.kind):
			continue
		out.append_array(CrewSpacing.footprint(m.unit.kind, m.task.pos, m.task.heading))
	return out


static func _travel_dir(task: CrewTask) -> Vector2:
	var goal: Vector2 = task.stand
	if task.path_i < task.path.size():
		goal = task.path[task.path_i]
	var d: Vector2 = goal - task.pos
	if task.params.drives:
		return CrewSpacing.forward(task.heading)
	return d.normalized() if d.length_squared() > 1e-6 else Vector2.ZERO


## Verbleibende Weglänge (m) von der Position über die Wegpunkte bis zum Standplatz.
static func _rest_length(task: CrewTask) -> float:
	var at: Vector2 = task.pos
	var total: float = 0.0
	for k: int in range(task.path_i, task.path.size()):
		total += at.distance_to(task.path[k])
		at = task.path[k]
	return total + at.distance_to(task.stand)


## Umweg um die festen (und vorrangigen) Grundrisse herum zum Standplatz suchen.
static func _reroute(
	v: CrewView, m: CrewView.Member, list: Array[CrewSpacing.Body], me: int
) -> void:
	var blockers: PackedVector3Array = PackedVector3Array()
	for j: int in list.size():
		if j == me:
			continue
		var b: CrewSpacing.Body = list[j]
		if b.fixed or b.priority < list[me].priority:
			blockers.append_array(CrewSpacing.footprint(b.kind, b.pos, b.heading))
	var base: Callable = v.nav.checker(CrewNav.profile_for(m.unit.kind))
	var half: float = CrewSpacing.half_width(m.unit.kind)
	var ok: Callable = func(p: Vector2) -> bool:
		if not (base.call(p) as bool):
			return false
		for c: Vector3 in blockers:
			if Vector2(c.x - p.x, c.y - p.y).length() < c.z + half + CrewSpacing.GAP:
				return false
		return true
	var path: PackedVector2Array = CrewRoute.find(m.task.pos, m.task.stand, ok)
	if not path.is_empty():
		m.task.set_route(m.task.stand, path)

class_name BalanceIncidents
extends RefCounted
## Ereignis-Lauf des Asserts G16 (M6 Teil 2, `docs/FORTSCHRITT.md` 18.5): lässt die Störungen des
## Gegenwinds ([Incidents]) an einem echten Werk (drei Säge-Zeilen, im Betrieb) mit dem echten
## Kern laufen, ohne und mit passendem Personal, und gibt den gemessenen Verlust zurück
## ([member IncidentState.lost_pt] durch [member IncidentState.exposed], Promille des Werks-
## Durchsatzes). Nicht Teil des Spiels. Der Planungsrechner der Profile kennt keine Störungen (nur
## live, nicht offline): die Profilzeiten ändern sich nicht.

## Spielzeit je Lauf (Stunden) und Seeds; mehrere Läufe mitteln den Zufall.
const HOURS: float = 3.0
const SEEDS: Array[int] = [11, 23, 37]
## Abstände der Zeilen auf der Karte (Felder).
const LINE_DX: Array[int] = [0, 14, 28]
const CX: int = 60
const CZ: int = -38
const CHUNK: int = 600


## Ergebnis eines Laufs.
class Result:
	extends RefCounted
	var loss_pm: int = 0
	var parts: int = 0
	var scale_pm: int = 0
	var started: int = 0
	var prevented: int = 0
	var seconds: float = 0.0


## Ein Lauf mit Seed [param seed_v]; [param roles] = Werks-Rollen, deren Einsätze das Werk abdecken
## (leer = kein Personal).
static func run(defs: Defs, seed_v: int, roles: Array[String]) -> Result:
	# Die Werkskette steht auf offenem Gelände (Weltfelder), nicht in den Räumen der Basis.
	var enforce: bool = defs.base.enforce_rooms
	defs.base.enforce_rooms = false
	var out: Result = _run(defs, seed_v, roles)
	defs.base.enforce_rooms = enforce
	return out


static func _run(defs: Defs, seed_v: int, roles: Array[String]) -> Result:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e9
	st.refinement_level = 1
	var s: GameSession = GameSession.new(defs, st, seed_v)
	for dx: int in LINE_DX:
		var line: FactoryChain.Line = FactoryChain.saw_line(s, CX + dx, CZ)
		if line.error != "":
			push_error("BalanceIncidents: " + line.error)
	var w: FactoryWorks = s.state.works
	cover(s, roles)
	st.incidents.rng.seed = 7000 + seed_v
	var ticks: int = roundi(HOURS * 3600.0 * Simulation.TICK_HZ)
	var done: int = 0
	while done < ticks:
		w.offer(60.0, 180.0)
		var n: int = mini(CHUNK, ticks - done)
		SessionFactory.tick(s, n)
		done += n
	var out: Result = Result.new()
	var inc: IncidentState = s.state.incidents
	out.loss_pm = inc.loss_pm()
	out.parts = w.map.count()
	out.scale_pm = defs.incidents.scale_pm(out.parts)
	for k: String in inc.started:
		out.started += inc.started[k]
	for k: String in inc.prevented:
		out.prevented += inc.prevented[k]
	out.seconds = float(done) / Simulation.TICK_HZ
	return out


## Weist die Rollen [param roles] dem ganzen Werk zu (Zonen um alle Teile, Konzern-Aufgaben
## überall).
static func cover(s: GameSession, roles: Array[String]) -> void:
	var defs: Defs = s.defs
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for p: FactoryMap.Part in s.state.works.map.parts_sorted():
		var at: Vector2 = IncidentTarget.center(defs.factory3.part(p.type), p)
		lo = lo.min(at)
		hi = hi.max(at)
	var cell: float = defs.staff.cell_m
	for role: String in roles:
		var task: DefsStaff.TaskDef = defs.staff.task_of_source(role)
		var a: StaffRoster.Assignment = StaffRoster.Assignment.new()
		a.kind = role
		a.n = 1
		a.task = task.id
		if task.target == DefsStaff.TARGET_ZONE:
			a.cx0 = floori((lo.x - 12.0) / cell)
			a.cz0 = floori((lo.y - 12.0) / cell)
			a.cx1 = mini(a.cx0 + defs.staff.max_side_cells - 1, ceili((hi.x + 12.0) / cell))
			a.cz1 = mini(a.cz0 + defs.staff.max_side_cells - 1, ceili((hi.y + 12.0) / cell))
		s.state.progress.roster.hired[role] = 1
		s.state.progress.roster.add(a)

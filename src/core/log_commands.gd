class_name LogCommands
extends RefCounted
## Befehle für Polter (M5.8 B2, `docs/FORTSCHRITT.md` 6.1, 6.4): `pile_take`, `pile_put`.
## Ausgelagert aus [GameSession] (Dateigrenze, Muster wie
## [ProgressCommands]). Ereignisse kommen als [Typ, Nutzlast] in [param events] zurück; die Partie
## meldet sie danach.
##
## Hand-Polter liegen in `state.progress.piles` ([LogPiles]). Die Abholer holen die Hand-Polter im
## Simulationskern ab und bezahlen sie; hier geht es nur um das Tragen von Hand.

## Gründe für Ablehnungen (zusätzlich zu [CommandResult] und [HandLogs]).
const NOT_CLEAR: String = "not_clear"
## Ticker-Keys (Notabholung).
const TICKER_RUSH: String = "TICKER_RUSH"
## Großzügigkeit beim Aufnehmen an einem Polter (m): Polter sind breiter als ein Stamm.
const PILE_SLACK_M: float = 1.5
## Umkreis der Kahlflächen-Prüfung (m).
const CLEAR_RADIUS_M: float = 2.0


static func run(
	s: GameSession,
	type: String,
	cmd: Dictionary,
	p: PlayerState,
	r: CommandResult,
	events: Array[Array]
) -> void:
	if s.is_finished():
		r.reason = CommandResult.FINISHED
		return
	match type:
		GameCommand.PILE_TAKE:
			r.reason = _take(s, cmd, p, r.data)
		GameCommand.PILE_PUT:
			r.reason = _put(s, cmd, p, r.data)
	r.ok = r.reason == ""
	if not r.ok:
		return
	events.append([GameEvent.HAND_LOGS, r.data.merged({"player": p.id})])


# --- Polter ----------------------------------------------------------------------------------


## Reichweite (m) zu einem Polter zu Fuß.
static func pile_reach(defs: Defs) -> float:
	return defs.hand_logs.pickup_radius + PILE_SLACK_M


## ID des nächsten Hand-Polters im Umkreis [param radius] um [param at] (Weltmeter); −1, wenn
## keiner so nah liegt. Bei gleichem Abstand gewinnt die kleinere ID.
static func nearest_pile(piles: LogPiles, at: Vector2, radius: float) -> int:
	var best: int = -1
	var best_d: float = INF
	var limit: float = radius * radius
	for e: Array in piles.hand_piles:
		var d: float = pile_pos_of(e).distance_squared_to(at)
		var id: int = e[0] as int
		if d <= limit and (d < best_d or (d == best_d and id < best)):
			best_d = d
			best = id
	return best


## Ort (Weltmeter) des Hand-Polters [param id]; INF, wenn es ihn nicht gibt.
static func pile_pos(piles: LogPiles, id: int) -> Vector2:
	for e: Array in piles.hand_piles:
		if (e[0] as int) == id:
			return pile_pos_of(e)
	return Vector2.INF


## Stämme im Hand-Polter [param id] (0 = es gibt ihn nicht).
static func pile_size(piles: LogPiles, id: int) -> int:
	for e: Array in piles.hand_piles:
		if (e[0] as int) == id:
			return (e[4] as Array).size()
	return 0


static func pile_pos_of(e: Array) -> Vector2:
	return Vector2((e[1] as int) / HandLogs.CM, (e[2] as int) / HandLogs.CM)


## Wo und mit welcher Reichweite Spieler [param p] Stämme aufnimmt bzw. ablegt: zu Fuß am Körper,
## im eigenen Pick-up am Fahrzeug. [param seat] bekommt das Fahrzeug im Pick-up, sonst null.
static func carry_spot(defs: Defs, state: GameState, p: PlayerState, seat: Array) -> Vector2:
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	var v: VehicleInstance = state.vehicle(p.vehicle)
	seat.clear()
	if v != null and h.truck_model != "" and v.model == h.truck_model:
		seat.append(v)
		return Vector2(v.x, v.z)
	return Vector2(p.x, p.z)


static func _take(s: GameSession, cmd: Dictionary, p: PlayerState, out: Dictionary) -> String:
	var defs: Defs = s.defs
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	if not h.enabled or not defs.progress.haulers.enabled:
		return CommandResult.NOT_POSSIBLE
	var seat: Array = []
	var at: Vector2 = carry_spot(defs, s.state, p, seat)
	var in_truck: bool = not seat.is_empty()
	if p.vehicle != "" and not in_truck:
		return CommandResult.NOT_POSSIBLE
	var reach: float = (h.truck_radius if in_truck else pile_reach(defs)) + HandLogs.SLACK_M
	var piles: LogPiles = s.state.progress.piles
	var id: int = GameCommand.arg_int(cmd, "pile", -1)
	if id < 0:
		id = nearest_pile(piles, at, reach)
		if id < 0:
			return HandLogs.NOTHING
	else:
		var pos: Vector2 = pile_pos(piles, id)
		if not pos.is_finite():
			return HandLogs.NOTHING
		if pos.distance_to(at) > reach:
			return HandLogs.TOO_FAR
	var room: int = h.truck_bed - p.truck_logs.size()
	if not in_truck:
		var cap: int = HandLogCommands.capacity(defs, s.eco.modifiers(s.state), s.state, p)
		room = cap - p.logs.size()
	var limit: int = GameCommand.arg_int(cmd, "n", 0)
	if limit > 0:
		room = mini(room, limit)
	if room <= 0:
		return HandLogs.NOTHING
	var got: PackedInt32Array = PackedInt32Array(piles.take(id, room))
	if got.is_empty():
		return HandLogs.NOTHING
	if in_truck:
		p.truck_logs = p.truck_logs + got
	else:
		p.logs = p.logs + got
	_report(out, "pickup", got.size(), p)
	return ""


static func _put(s: GameSession, cmd: Dictionary, p: PlayerState, out: Dictionary) -> String:
	var defs: Defs = s.defs
	var haulers: DefsProgress.HaulersDef = defs.progress.haulers
	if not defs.hand_logs.enabled or not haulers.enabled:
		return CommandResult.NOT_POSSIBLE
	var seat: Array = []
	var at: Vector2 = carry_spot(defs, s.state, p, seat)
	var in_truck: bool = not seat.is_empty()
	if p.vehicle != "" and not in_truck:
		return CommandResult.NOT_POSSIBLE
	var codes: PackedInt32Array = p.truck_logs if in_truck else p.logs
	var n: int = GameCommand.arg_int(cmd, "n", 0)
	n = codes.size() if n <= 0 else mini(n, codes.size())
	if n <= 0:
		return HandLogs.NOTHING
	var keep: int = codes.size() - n
	var x_cm: int = HandLogs.to_cm(at.x)
	var z_cm: int = HandLogs.to_cm(at.y)
	for i: int in range(codes.size() - 1, keep - 1, -1):
		s.state.progress.piles.put(codes[i], x_cm, z_cm, s.state.sim_tick, haulers)
	if in_truck:
		p.truck_logs = codes.slice(0, keep)
	else:
		p.logs = codes.slice(0, keep)
	_report(out, "put", n, p)
	return ""


static func _report(out: Dictionary, what: String, count: int, p: PlayerState) -> void:
	out["what"] = what
	out["count"] = count
	out["earned"] = 0.0
	out["carried"] = p.logs.size()
	out["truck"] = p.truck_logs.size()


## "" wenn der Ort [param at] kahl genug ist, sonst [constant NOT_CLEAR]: Im Umkreis
## [constant CLEAR_RADIUS_M] steht kein Urwaldbaum. Stümpfe bleiben dauerhaft und blockieren nichts
## (Bauteile und „Fläche räumen“ räumen sie, [FactoryClearing]).
static func clear_reason(s: GameSession, at: Vector2) -> String:
	var fs: ForestState = s.forest()
	var all: Callable = func(_t: ForestCells.TreeInfo) -> bool: return true
	for t: ForestCells.TreeInfo in fs.cells().trees_in_radius(at.x, at.y, CLEAR_RADIUS_M, all):
		if fs.is_standing(s.state, t):
			return NOT_CLEAR
	return ""

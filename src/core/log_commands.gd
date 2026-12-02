class_name LogCommands
extends RefCounted
## Befehle für Polter und Plantage (M5.8 B2, `docs/FORTSCHRITT.md` 6.1, 6.4, 7.3, 7.4): `pile_take`,
## `pile_put`, `plant`, `strike_plant`. Ausgelagert aus [GameSession] (Dateigrenze, Muster wie
## [ProgressCommands]). Ereignisse kommen als [Typ, Nutzlast] in [param events] zurück; die Partie
## meldet sie danach.
##
## Hand-Polter liegen in `state.progress.piles` ([LogPiles]), die Plantage in
## `state.progress.plantation` ([Plantation]). Die Abholer holen die Hand-Polter im Simulationskern
## ab und bezahlen sie; hier geht es nur um das Tragen von Hand.
##
## Pflanzplätze: je Forst-Chunk ([ForestCells.CHUNK_SIZE]) ein Raster aus 15 × 15 Plätzen im
## Abstand `forestry.grid_m`; Platz-Index = ix + 15 · iz ([method slot_pos], [method slot_at]).
## Kahlfläche prüft der Kern so weit er kann: Platz frei, kein stehender Baum und kein frischer
## Stumpf im Umkreis [constant CLEAR_RADIUS_M] (Betriebsgelände bleibt stehen und blockiert damit
## von selbst). Hang, Wasser, Straße und Werk prüft die Welt (Teil B5).

## Gründe für Ablehnungen (zusätzlich zu [CommandResult] und [HandLogs]).
const NO_SHOVEL: String = "no_shovel"
const NO_SAPLING: String = "no_sapling"
const NOT_CLEAR: String = "not_clear"
const OCCUPIED: String = "occupied"
const TOO_SOON: String = "too_soon"
## Ticker-Keys (Migration auf Logistik bzw. Plantage, Notabholung).
const TICKER_LOGISTICS: String = "TICKER_MIGRATION_LOGISTICS"
const TICKER_LEGACY: String = "TICKER_MIGRATION_LEGACY"
const TICKER_RUSH: String = "TICKER_RUSH"
## Pflanzplätze je Chunk-Seite und Item-Name des Setzlings im Inventar.
const SLOTS_PER_SIDE: int = 15
const SAPLING: String = "sapling"
## Großzügigkeit beim Aufnehmen an einem Polter (m): Polter sind breiter als ein Stamm.
const PILE_SLACK_M: float = 1.5
## Reichweite zum Pflanzen und Umkreis der Kahlflächen-Prüfung (m).
const PLANT_REACH_M: float = 3.0
const CLEAR_RADIUS_M: float = 2.0
## Zellen-Koordinaten im Schlüssel [method rot_key]: Versatz und Spanne (2^21).
const ROT_OFFSET: int = 1048576
const ROT_SPAN: int = 2097152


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
		GameCommand.PLANT:
			r.reason = _plant(s, cmd, p, r.data)
		GameCommand.STRIKE_PLANT:
			r.reason = _strike_plant(s, cmd, p, r.data)
	r.ok = r.reason == ""
	if not r.ok:
		return
	if type == GameCommand.PLANT:
		events.append([GameEvent.CHARACTER, {"player": p.id, "what": "plant", "item": SAPLING}])
	else:
		events.append([GameEvent.HAND_LOGS, r.data.merged({"player": p.id})])


## Ticker-Keys der Migration (Übergabe an die Logistik, Altbestand in Plantagen); setzt die
## Merker im Spielstand zurück. Leer, wenn nichts anliegt.
static func migration_tickers(state: GameState) -> PackedStringArray:
	var out: PackedStringArray = []
	if state.progress.handover_now:
		state.progress.handover_now = false
		out.append(TICKER_LOGISTICS)
	if state.progress.legacy_now:
		state.progress.legacy_now = false
		out.append(TICKER_LEGACY)
	return out


## Schlüssel einer Hand-Fällung in `progress.rot_hand`: Zelle (gx, gz) als ganze Zahl unter 2^53
## (der Zellen-Schlüssel [method ForestCells.cell_key] hat 64 Bit und ginge im JSON verloren).
static func rot_key(gx: int, gz: int) -> int:
	return (gx + ROT_OFFSET) * ROT_SPAN + (gz + ROT_OFFSET)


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
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	var v: VehicleInstance = state.vehicle(p.vehicle)
	seat.clear()
	if v != null and h.truck_model != "" and v.model == h.truck_model:
		seat.append(v)
		return Vector2(v.x, v.z)
	return Vector2(p.x, p.z)


static func _take(s: GameSession, cmd: Dictionary, p: PlayerState, out: Dictionary) -> String:
	var defs: Defs = s.defs
	var h: DefsFactory.HandLogsDef = defs.hand_logs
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


# --- Pflanzplätze ----------------------------------------------------------------------------


## Weltort (Meter) der Mitte von Platz [param slot] im Chunk (cx, cz); das Raster ist im Chunk
## zentriert.
static func slot_pos(f: DefsProgress.ForestryDef, cx: int, cz: int, slot: int) -> Vector2:
	var margin: float = (ForestCells.CHUNK_SIZE - SLOTS_PER_SIDE * f.grid_m) * 0.5
	var ix: int = slot % SLOTS_PER_SIDE
	var iz: int = floori(float(slot) / SLOTS_PER_SIDE)
	return Vector2(
		cx * ForestCells.CHUNK_SIZE + margin + (ix + 0.5) * f.grid_m,
		cz * ForestCells.CHUNK_SIZE + margin + (iz + 0.5) * f.grid_m
	)


## Platz am Weltort (x, z): `Vector3i(cx, cz, slot)`; slot = −1 außerhalb des Rasters (Rand des
## Chunks neben den 15 × 15 Plätzen).
static func slot_at(f: DefsProgress.ForestryDef, x: float, z: float) -> Vector3i:
	var cx: int = floori(x / ForestCells.CHUNK_SIZE)
	var cz: int = floori(z / ForestCells.CHUNK_SIZE)
	var margin: float = (ForestCells.CHUNK_SIZE - SLOTS_PER_SIDE * f.grid_m) * 0.5
	var ix: int = floori((x - cx * ForestCells.CHUNK_SIZE - margin) / f.grid_m)
	var iz: int = floori((z - cz * ForestCells.CHUNK_SIZE - margin) / f.grid_m)
	if ix < 0 or iz < 0 or ix >= SLOTS_PER_SIDE or iz >= SLOTS_PER_SIDE:
		return Vector3i(cx, cz, -1)
	return Vector3i(cx, cz, iz * SLOTS_PER_SIDE + ix)


## Takte zwischen zwei Setzlingen von Hand (Schaufel, mit Pflanztasche die Hälfte).
static func plant_ticks(f: DefsProgress.ForestryDef, bag: bool) -> int:
	var t: float = f.hand_plant_s * (0.5 if bag else 1.0)
	return maxi(ceili(t / Simulation.TICK_DT - 1e-9), 1)


## "" wenn der Platz am Ort [param at] kahl genug ist, sonst [constant NOT_CLEAR]: Im Umkreis
## steht kein Urwaldbaum, und ein gefällter ist mindestens „morsch“ (ab `rot_s[0]`; mit
## Stubbenfräse sofort). Hand-Fällungen altern nach `rot_hand`, Front-Fällungen nach der
## Front-Zeitleiste; was in keinem Puffer mehr steht, ist verrottet.
static func clear_reason(s: GameSession, at: Vector2, grinder: bool) -> String:
	var fs: ForestState = s.forest()
	var f: DefsProgress.ForestryDef = s.defs.progress.forestry
	var all: Callable = func(_t: ForestCells.TreeInfo) -> bool: return true
	for t: ForestCells.TreeInfo in fs.cells().trees_in_radius(at.x, at.y, CLEAR_RADIUS_M, all):
		if fs.is_standing(s.state, t):
			return NOT_CLEAR
		if not grinder and not _cleared_by_works(s, t) and _stump_age(fs, s.state, t) < f.rot_s[0]:
			return NOT_CLEAR
	return ""


## true, wenn der Stumpf auf einem geräumten oder belegten Feld des Werks steht ([FactoryClearing]).
static func _cleared_by_works(s: GameSession, t: ForestCells.TreeInfo) -> bool:
	var w: FactoryWorks = s.state.works
	return w != null and w.clearing.covers_world(w.map, t.wx, t.wz)


static func _stump_age(fs: ForestState, state: GameState, t: ForestCells.TreeInfo) -> float:
	var pr: ProgressState = state.progress
	if state.hand.is_felled(t.key(), t.wx, t.wz):
		var key: int = rot_key(t.gx, t.gz)
		for e: Array in pr.rot_hand:
			if (e[0] as int) == key:
				return maxf(float(state.sim_tick - (e[1] as int)) * FrontLog.TICK_S, 0.0)
		return INF
	return FrontLog.age_s(pr.front_log, t.rank - fs.start_trees(), state.sim_tick)


# --- Plantage --------------------------------------------------------------------------------


static func _plant(s: GameSession, cmd: Dictionary, p: PlayerState, out: Dictionary) -> String:
	var defs: Defs = s.defs
	var state: GameState = s.state
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	if not f.enabled or p.vehicle != "":
		return CommandResult.NOT_POSSIBLE
	var cm: Character.Mods = Character.mods(defs, state, p)
	if cm.f(DefsProgress.FX_PLANT_ACCESS) <= 0.0:
		return NO_SHOVEL
	if p.inv.get(SAPLING, 0) <= 0:
		return NO_SAPLING
	var cx: int = GameCommand.arg_int(cmd, "cx")
	var cz: int = GameCommand.arg_int(cmd, "cz")
	var slot: int = GameCommand.arg_int(cmd, "slot")
	var plant: Plantation = state.progress.plantation
	if plant.is_occupied(cx, cz, slot):
		return OCCUPIED
	var at: Vector2 = slot_pos(f, cx, cz, slot)
	if at.distance_to(Vector2(p.x, p.z)) > PLANT_REACH_M + HandLogs.SLACK_M:
		return CommandResult.OUT_OF_RANGE
	var bag: bool = cm.f(DefsProgress.FX_PLANT_BAG) > 0.0
	if state.sim_tick - p.plant_tick < plant_ticks(f, bag):
		return TOO_SOON
	if p.exhausted:
		return CommandResult.NOT_POSSIBLE
	var m: Economy.Modifiers = s.eco.modifiers(state)
	var why: String = clear_reason(s, at, m.haul.stump_grinder)
	if why != "":
		return why
	if not plant.plant(f, cx, cz, slot, "hand", state.sim_tick):
		return CommandResult.NOT_POSSIBLE
	p.inv[SAPLING] = (p.inv.get(SAPLING, 0) as int) - 1
	p.plant_tick = state.sim_tick
	Character.spend(defs, p, cm, defs.progress.character.plant_sp, state.sim_tick)
	out["cx"] = cx
	out["cz"] = cz
	out["slot"] = slot
	out["saplings"] = p.inv[SAPLING]
	return ""


static func _strike_plant(
	s: GameSession, cmd: Dictionary, p: PlayerState, out: Dictionary
) -> String:
	var defs: Defs = s.defs
	var state: GameState = s.state
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	var haulers: DefsProgress.HaulersDef = defs.progress.haulers
	if not f.enabled or not haulers.enabled or not defs.hand_logs.enabled:
		return CommandResult.NOT_POSSIBLE
	var cx: int = GameCommand.arg_int(cmd, "cx")
	var cz: int = GameCommand.arg_int(cmd, "cz")
	var slot: int = GameCommand.arg_int(cmd, "slot")
	var plant: Plantation = state.progress.plantation
	if not plant.is_occupied(cx, cz, slot):
		return CommandResult.NO_TREE
	var at: Vector2 = slot_pos(f, cx, cz, slot)
	var v: VehicleInstance = state.vehicle(p.vehicle)
	var ref: Vector2 = Vector2(v.x, v.z) if v != null else Vector2(p.x, p.z)
	if ref.distance_to(at) > s.strike_range(p):
		return CommandResult.OUT_OF_RANGE
	var share: float = plant.harvest_slot(f, cx, cz, slot, state.sim_tick)
	if share <= 0.0:
		return CommandResult.NOT_POSSIBLE
	var conc: Concession = s.concession()
	var m: Economy.Modifiers = s.eco.modifiers(state)
	var cls: int = conc.plantation_class
	var base: float = maxf(conc.weight(cls) * conc.price_factor(cls), 1e-9)
	var factor: float = f.tree_weight * f.price_factor * share * m.haul.plantation_price_mult
	var code: int = HandLogs.code_scaled(cls, factor / base)
	state.progress.piles.add_hand_log(
		code,
		HandLogs.to_cm(at.x),
		HandLogs.to_cm(at.y),
		LogPiles.ART_PLANTATION,
		state.sim_tick,
		haulers
	)
	var cm: Character.Mods = Character.mods(defs, state, p)
	Character.on_strike(defs, state, p, cm)
	p.strikes += 1
	out["cx"] = cx
	out["cz"] = cz
	out["slot"] = slot
	out["what"] = "harvest"
	out["count"] = 1
	out["earned"] = 0.0
	out["carried"] = p.logs.size()
	out["truck"] = p.truck_logs.size()
	return ""

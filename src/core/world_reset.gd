class_name WorldReset
extends RefCounted
## Welt-Reset „Konzession erneuern“ (Paket B12, `docs/PLAN_BASIS.md` 4.7, Entscheidungen 7.2/7.3):
## Befehl `world_reset` (nur in der Basis, ab [member DefsWorlds.WorldEntry.reset_min_share]
## gerodet, niemand in dieser Welt) und `world_rehire` („Besetzung wie letzte Konzession“).
##
## Wirkung des Resets: `run` + 1, [member WorldRun.run_base_felled] = Zähler der Welt (die Front
## beginnt bei null, alle Bäume stehen wieder), Crews (`bought`, `produced`, Abholer), Polter, HR-
## Zuteilungen, Hand-Fällungen, Kerben, Handholz in der Welt und Annahmestellen sind weg; die
## Annahmen werden mit [member DefsTube.TubeDef.intake_refund] erstattet. Fahrzeuge bleiben im
## Besitz und stehen wieder am Heimatplatz. Geld, Werk, Basis, Werkzeuge und Fähigkeiten bleiben.
## Die Besetzung und die Statistik der Konzession merkt sich der Lauf ([member WorldRun.last_crew],
## [member WorldRun.history]). Reine Logik ohne Nodes.

## Ablehnungsgründe (dazu [constant CommandResult.NOT_POSSIBLE]).
const UNKNOWN_WORLD: String = "unknown_world"
const NOT_IN_BASE: String = "not_in_base"
const TOO_EARLY: String = "too_early"
const PLAYER_IN_WORLD: String = "player_in_world"
const NO_CREW: String = "no_crew"
const FUNDS: String = "funds"


## Konzession der Welt [param id] mit dem Lauf-Offset ihres Laufs (null: unbekannte Welt).
static func conc_of(defs: Defs, state: GameState, id: String) -> Concession:
	var w: WorldRun = state.world_run(id)
	var def: DefsWorlds.WorldEntry = defs.get_world(id)
	if w == null or def == null:
		return null
	var c: Concession = Concession.from_defs(defs, w.expansions, id)
	c.apply_run(w.run_base_felled)
	return c


## Anteil (0..1) der Konzession von Welt [param id], der gerodet ist.
static func share(defs: Defs, state: GameState, id: String) -> float:
	var w: WorldRun = state.world_run(id)
	var c: Concession = conc_of(defs, state, id)
	if w == null or c == null or c.total_world() <= 0.0:
		return 0.0
	return clampf(c.world_felled(w.felled) / c.total_world(), 0.0, 1.0)


## Schwelle (Anteil), ab der die Konzession erneuert werden darf.
static func min_share(defs: Defs, id: String) -> float:
	var def: DefsWorlds.WorldEntry = defs.get_world(id)
	return def.reset_min_share if def != null else 1.0


## Grund, warum [param p] die Konzession von [param id] jetzt nicht erneuern darf; "" = möglich.
## [param p] = null prüft nur die Welt (Anzeige am Kartentisch).
static func problem(defs: Defs, state: GameState, p: PlayerState, id: String) -> String:
	if state.world_run(id) == null or defs.get_world(id) == null:
		return UNKNOWN_WORLD
	if p != null and not p.in_base():
		return NOT_IN_BASE
	var loc: String = PlayerState.world_loc(id)
	for pid: String in state.players:
		if (state.players[pid] as PlayerState).loc == loc:
			return PLAYER_IN_WORLD
	if share(defs, state, id) < min_share(defs, id):
		return TOO_EARLY
	return ""


## Erstattung ($) für die aufgestellten Annahmen des Laufs [param w]: Kaufpreise der Reihe nach
## (`intake_cost` mal `intake_growth` hoch k) mal `intake_refund`.
static func refund_for(defs: Defs, w: WorldRun) -> float:
	var n: int = 0
	for e: Variant in w.intakes:
		if typeof(e) == TYPE_DICTIONARY:
			n += 1
	var t: DefsTube.TubeDef = defs.tube
	var total: float = 0.0
	for k: int in n:
		total += t.intake_cost * pow(t.intake_growth, float(k))
	return total * t.intake_refund


## Besetzung des Laufs [param w] als `{bought: {Art: n}, haul: {Art: n}}` (ohne leere Gruppen).
static func crew_snapshot(w: WorldRun) -> Dictionary:
	var out: Dictionary = {}
	var b: Dictionary = {}
	for k: String in w.bought:
		if w.bought[k] > 0:
			b[k] = w.bought[k]
	var h: Dictionary = {}
	for k: Variant in w.piles.crews:
		if (w.piles.crews[k] as int) > 0:
			h[str(k)] = w.piles.crews[k] as int
	if not b.is_empty():
		out["bought"] = b
	if not h.is_empty():
		out["haul"] = h
	return out


## Führt `world_reset` aus; "" oder der Grund. [param out] bekommt `world`, `run` (neue Nummer),
## `felled` (Statistik-Bäume der beendeten Konzession), `refund` ($), `intakes` (Stück) und
## `crew` (Köpfe der Besetzung, die jetzt endet).
static func run(
	defs: Defs, state: GameState, p: PlayerState, world_id: String, out: Dictionary
) -> String:
	var why: String = problem(defs, state, p, world_id)
	if why != "":
		return why
	var w: WorldRun = state.world_run(world_id)
	var refund: float = refund_for(defs, w)
	var crew: Dictionary = crew_snapshot(w)
	out["world"] = world_id
	out["felled"] = w.felled_in_run()
	out["refund"] = refund
	out["intakes"] = w.intakes.size()
	out["crew"] = heads_of(crew)
	if not crew.is_empty():
		w.last_crew = crew
	(
		w
		. history
		. append(
			{
				"run": w.run,
				"felled": w.felled_in_run(),
				"play_s": state.play_time_s,
				"earned": state.total_earned,
			}
		)
	)
	while w.history.size() > WorldRun.MAX_HISTORY:
		w.history.remove_at(0)
	state.capital += refund
	_clear_run(w)
	for pid: String in state.players:
		var pl: PlayerState = state.players[pid]
		pl.notch = 0.0
		pl.notch_key = -1
	park_fleet(defs, state)
	out["run"] = w.run
	return ""


## Setzt den Lauf [param w] für die nächste Konzession zurück.
static func _clear_run(w: WorldRun) -> void:
	w.run = mini(w.run + 1, WorldRun.MAX_RUN)
	w.run_base_felled = w.felled
	w.bought.clear()
	w.produced.clear()
	w.hand.clear()
	w.hand_logs.world.clear()
	w.piles = LogPiles.new()
	w.hr = HrBoard.new()
	w.intakes = []


## Stellt alle Fahrzeuge an den Heimatplatz ([method Fleet.home_slot]); wer drinsitzt, steigt aus.
static func park_fleet(defs: Defs, state: GameState) -> void:
	var pids: PackedStringArray = PackedStringArray(state.players.keys())
	pids.sort()
	if pids.has(state.host_player):
		pids.remove_at(pids.find(state.host_player))
		pids.insert(0, state.host_player)
	for id: String in state.vehicle_ids():
		var v: VehicleInstance = state.vehicles[id]
		v.occupant = ""
		var h: PackedFloat64Array = Fleet.home_slot(defs, v.model, maxi(pids.find(v.owner), 0))
		v.set_pose(h[0], h[1], h[2])
	for pid: String in state.players:
		(state.players[pid] as PlayerState).vehicle = ""


## Führt `world_rehire` aus: kauft die Besetzung der letzten Konzession der Reihe nach, solange
## das Geld reicht. [param out] bekommt `world`, `heads` (neue Köpfe) und `spent` ($). Ohne Geld
## für einen einzigen Kopf: [constant FUNDS]; ohne gemerkte Besetzung: [constant NO_CREW].
static func rehire(
	defs: Defs, eco: Economy, state: GameState, world_id: String, out: Dictionary
) -> String:
	var w: WorldRun = state.world_run(world_id)
	if w == null:
		return UNKNOWN_WORLD
	if w.last_crew.is_empty():
		return NO_CREW
	var prev: String = state.active_world
	state.activate_world(world_id)
	var capital: float = state.capital
	var heads: int = 0
	var want_b: Dictionary = w.last_crew.get("bought", {})
	for pd: Defs.ProducerDef in defs.producers:
		heads += _fill_producer(eco, state, pd.id, want_b.get(pd.id, 0) as int)
	var want_h: Dictionary = w.last_crew.get("haul", {})
	for k: SkillHire.Kind in SkillHire.kinds(defs, SkillTree.PATH_LOGISTICS):
		heads += _fill_hauler(defs, state, k, want_h.get(k.id, 0) as int)
	state.activate_world(prev)
	out["world"] = world_id
	out["heads"] = heads
	out["spent"] = capital - state.capital
	return "" if heads > 0 else FUNDS


## Kauft Produzenten [param id] bis [param target] Stück (soweit Geld, Freischaltung, Plätze).
static func _fill_producer(eco: Economy, state: GameState, id: String, target: int) -> int:
	var got: int = 0
	while state.get_bought(id) < target:
		var n: int = mini(target - state.get_bought(id), eco.max_buyable(state, id))
		if n < 1 or not eco.buy_producer(state, id, n):
			break
		got += n
	return got


## Heuert Abholer der Art [param k] bis [param target] Stück an.
static func _fill_hauler(defs: Defs, state: GameState, k: SkillHire.Kind, target: int) -> int:
	var got: int = 0
	while SkillHire.count(state, k) < target:
		var room: int = target - SkillHire.count(state, k)
		var n: int = Economy.max_affordable(
			k.cost, k.growth, SkillHire.count(state, k), state.capital, room
		)
		if n < 1 or not SkillHire.buy(defs, state, k, n):
			break
		got += n
	return got


## Köpfe einer Besetzung ([method crew_snapshot]).
static func heads_of(crew: Dictionary) -> int:
	var heads: int = 0
	for g: Variant in crew:
		for k: Variant in crew[g] as Dictionary:
			heads += (crew[g] as Dictionary)[k] as int
	return heads

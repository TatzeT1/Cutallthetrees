class_name BalanceLadder
extends RefCounted
## Hand-Leiter im Balancing-Simulator (Paket B6, `docs/PLAN_BASIS.md` 1.3 und 2): Ein Bot spielt
## den Anfang wie ein Spieler mit den **echten Kern-Befehlen** ([GameSession.apply]): Werkzeuge
## kaufen, Stämme fällen und zur Annahme tragen, `travel` (Warp, Stämme gehen in die Röhre),
## `station_place`, `hand_work` am Sägebock und an der Verkaufsklappe (Mindestdauer prüft der
## Kern in Takten), erste Automatisierung (Produktlinie Bretter, `station_upgrade`). Die Laufwege
## und der Warp sind Konstanten dieses Moduls (Stellschrauben, Sekunden); das Fällen rechnet
## [BalanceHand] wie im Hauptlauf. Ergebnis: [class Result] mit den Zeiten für die Asserts
## (erstes Brett, erste Automatisierung, Lücken ohne Kauf oder Aufgabe).
##
## Grenzen: Crews fehlen in dieser Phase (sie sind dort kaum wirksam); das Holz aus dem Schacht
## nimmt der Bot ohne Laufweg-Modell der Röhre (Ladung je Gang, [constant PICKUP_S]).

## Laufwege in Sekunden (mal [member BalanceRunner.Profile.walk_factor]).
const WALK_TO_INTAKE_S: float = 20.0
const WALK_TO_STATION_S: float = 2.0
const PICKUP_S: float = 1.5
## Reaktionszeit zwischen zwei Gängen (zusätzlich zur Mindestdauer des Kerns).
const REACTION_S: float = 0.4
const SAW: String = "saw_bench"
const HATCH: String = "sell_hatch"
## Felder in Halle A (frei von festen Teilen, wie in den Kern-Tests).
const SAW_AT: Vector2i = Vector2i(5, 3)
const HATCH_AT: Vector2i = Vector2i(9, 3)
## Der Schacht steht in der Daten-Fassung nicht fest (B8), der Bot baut ihn kostenlos.
const CHUTE_AT: Vector2i = Vector2i(14, 8)
## Anteil der Crew-Stämme, der es bis zur Annahme schafft (Abholer).
const CREW_HAUL: float = 0.8
const CREW_SHARE: float = 0.2
const COMFORT_SHARE: float = 0.2
const SAVE_SHARE: float = 0.02
## Ab so vielen Losen am Schacht kauft der Bot keine Crew mehr (Holz genug, das Sägen bremst).
const CREW_LOTS_ENOUGH: int = 4
const MAX_S: float = 3.0 * 3600.0
## Werkzeuge bis zu diesem Preis kauft der Bot in der Geldphase (Rohverkauf der Ladung).
const MONEY_PHASE_TOOL_MAX: float = 1.0

var defs: Defs
var profile: BalanceRunner.Profile
var state: GameState
var session: GameSession
var hand: BalanceHand
var eco: Economy
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var t: float = 0.0
var result: Result = Result.new()
var _last_event_s: float = 0.0


class Result:
	extends RefCounted
	## Erstes Brett verkauft (Klappe), Stationen gekauft, erste Automatisierung (Umrüsten).
	var first_board_s: float = -1.0
	var saw_bought_s: float = -1.0
	var hatch_bought_s: float = -1.0
	var line_bought_s: float = -1.0
	var auto_s: float = -1.0
	var gangs: int = 0
	var perfect: int = 0
	var rejected: int = 0
	var trips: int = 0
	var stems: float = 0.0
	var tools_bought: int = 0
	var crews: int = 0
	var capital_end: float = 0.0
	## Längste Zeit ohne Kauf oder Aufgabe (ein Gang an einer Station zählt als Aufgabe).
	var max_gap_s: float = 0.0
	var reasons: Dictionary = {}
	var events: PackedFloat64Array = []
	var labels: PackedStringArray = []


func _init(p_defs: Defs, p_profile: BalanceRunner.Profile) -> void:
	defs = p_defs
	profile = p_profile
	rng.seed = profile.rng_seed * 104729 + 3


func run() -> Result:
	var enforce: bool = defs.base.enforce_rooms
	defs.base.enforce_rooms = true
	state = GameState.new_game(defs)
	eco = Economy.new(defs)
	session = GameSession.new(defs, state, profile.rng_seed)
	hand = BalanceHand.new(defs, eco, state, profile)
	var why: Array[String] = []
	# Der Schacht steht seit den Startraeumen fest im Raum Annahme (BaseFixed.ensure).
	var fixed_at: Vector2i = BaseFixed.chute_cell(defs)
	var has_chute: bool = false
	if fixed_at.x >= 0:
		var found: FactoryMap.Part = FactoryWorks.ensure(defs, state).map.part_at(
			fixed_at.x, fixed_at.y, 0
		)
		has_chute = found != null and found.type == BaseFixed.CHUTE
	if (
		not has_chute
		and FactoryChain.place(session, "chute", CHUTE_AT.x, CHUTE_AT.y, 0, "", why) <= 0
	):
		push_error("BalanceLadder: Schacht nicht gebaut: %s" % str(why))
	_p().loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	while result.auto_s < 0.0 and t < MAX_S:
		_trip()
	result.capital_end = state.capital
	_note("Ende")
	defs.base.enforce_rooms = enforce
	return result


# --- Hilfen ------------------------------------------------------------------------------------


func _walk(s: float) -> float:
	return s * profile.walk_factor


## Kauf oder Meilenstein: setzt die Lücke zurück.
func _note(label: String) -> void:
	result.max_gap_s = maxf(result.max_gap_s, t - _last_event_s)
	_last_event_s = t
	result.events.append(t)
	result.labels.append("%s (%.2f Stämme/s, %.0f USD)" % [label, _stems_per_s(), state.capital])


func _note_task() -> void:
	result.max_gap_s = maxf(result.max_gap_s, t - _last_event_s)
	_last_event_s = t


func _p() -> PlayerState:
	return state.host()


## Zeit vergeht: die Crews fällen und liefern ihre Stämme in die Röhre (Annahme, Abholer als
## Wirkungsgrad [constant CREW_HAUL]).
func _wait(dt: float) -> void:
	if dt <= 0.0:
		return
	var m: Economy.Modifiers = eco.modifiers(state)
	var rate: float = eco.trees_per_second(state, m)
	if rate > 0.0:
		var n: float = maxf(eco.concession(state).factor(state.felled), 1.0)
		var stems: float = rate * dt / n * CREW_HAUL
		state.felled += rate * dt
		WorldIntakes.offer(defs, state, stems, stems * n)
	t += dt


func _cps() -> float:
	return profile.clicks_early * profile.click_duty


func _stems_per_s() -> float:
	var r: BalanceHand.Rate = hand.rate(_cps(), hand.mods())
	var n: float = maxf(eco.concession(state).factor(state.felled), 1.0)
	return r.hits * eco.click_trees(state, null, r.mult, r.h) / n


## Fällt [param count] Stämme (Zeit, XP) und legt sie auf die Trage.
func _fell(count: int) -> void:
	var cm: Character.Mods = hand.mods()
	var r: BalanceHand.Rate = hand.rate(_cps(), cm)
	var dt: float = float(count) / maxf(_stems_per_s(), 1e-6)
	_wait(dt)
	state.play_time_s = t
	hand.work(r, dt, cm)
	state.felled += float(count)
	result.stems += float(count)
	for _i: int in count:
		_p().logs.append(HandLogs.code(1, false))
	_note_task()


func _carry_cap() -> int:
	return maxi(HandLogCommands.capacity(defs, eco.modifiers(state), state, _p()), 1)


func _apply(cmd: Dictionary) -> CommandResult:
	_sync()
	return session.apply(cmd)


## Takt und Ausdauer auf die Bot-Zeit nachziehen (der Kern regeneriert nur über Takte).
func _sync() -> void:
	state.play_time_s = t
	var to_tick: int = roundi(t * float(defs.factory3.tick_hz))
	if to_tick > state.sim_tick:
		Character.tick(defs, state, _p(), state.sim_tick, to_tick - state.sim_tick)
		state.sim_tick = to_tick


func _stand_at(id: String) -> void:
	var rec: Dictionary = HandStations.record(state, id)
	var c: Vector2 = HandStations.center_world(defs, rec, defs.base.hand.station(id))
	_p().x = c.x
	_p().z = c.y


func _auto_cost() -> float:
	var line: Defs.RefinementDef = eco.next_refinement(state)
	var up: float = defs.base.hand.station(SAW).upgrade_price
	return (line.cost if state.refinement_level < 1 and line != null else 0.0) + up


# --- Einkauf (Basis) -----------------------------------------------------------------------------


## Kauft, was das Profil jetzt kaufen würde (Werkzeug, Stationen, Linie, Umrüsten).
func _shop() -> void:
	var bought: bool = true
	while bought and result.auto_s < 0.0:
		bought = _buy_tool() or _buy_ladder() or _buy_comfort() or _buy_crew()


## Crew kaufen, wenn es höchstens ein Fünftel des Geldes kostet (beste Rate je $ zuerst).
func _budget_ok(cost: float) -> bool:
	# Wer auf die Sägestraße spart, gibt nur kleine Beträge anderweitig aus ([constant SAVE_SHARE]).
	if not (HandStations.is_owned(state, SAW) and HandStations.is_owned(state, HATCH)):
		return true
	return cost <= SAVE_SHARE * _auto_cost()


func _buy_crew() -> bool:
	if state.base.tube.lot_count() >= CREW_LOTS_ENOUGH:
		return false
	var best: String = ""
	var best_score: float = 0.0
	for pd: Defs.ProducerDef in defs.producers:
		if not eco.is_producer_unlocked(state, pd.id):
			continue
		var c: float = eco.producer_cost(state, pd.id, 1)
		if c > state.capital * CREW_SHARE or not _budget_ok(c):
			continue
		if pd.base_rate / maxf(c, 1e-9) > best_score:
			best_score = pd.base_rate / maxf(c, 1e-9)
			best = pd.id
	if best == "" or not eco.buy_producer(state, best, 1):
		return false
	result.crews += 1
	_note("Crew " + best)
	return true


## Ausrüstung und Charakter-Fertigkeiten, die höchstens [constant COMFORT_SHARE] des Geldes kosten.
func _buy_comfort() -> bool:
	for sd: DefsProgress.ShopItemDef in defs.progress.shop:
		if ShopCatalog.owns(defs, state, _p(), sd.id):
			continue
		if not ShopCatalog.is_unlocked(defs, state, _p(), sd.id):
			continue
		if (
			sd.cost <= state.capital * COMFORT_SHARE
			and _budget_ok(sd.cost)
			and ShopCatalog.buy(defs, state, _p(), sd.id) == ""
		):
			_note("Ausruestung " + sd.id)
			return true
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != DefsProgress.PATH_CHARACTER or not eco.is_upgrade_available(state, u.id):
			continue
		if (
			u.cost <= state.capital * COMFORT_SHARE
			and _budget_ok(u.cost)
			and eco.buy_upgrade(state, u.id)
		):
			_note("Fertigkeit " + u.id)
			return true
	return false


func _buy_tool() -> bool:
	var tool: Defs.ToolDef = eco.next_tool(state)
	if tool == null or tool.cost > state.capital:
		return false
	# Teure Werkzeuge erst, wenn die Bretter zahlen und es höchstens die Hälfte des Geldes kostet.
	var stations: bool = HandStations.is_owned(state, SAW) and HandStations.is_owned(state, HATCH)
	if tool.cost > MONEY_PHASE_TOOL_MAX and (not stations or tool.cost > state.capital * 0.5):
		return false
	if not _budget_ok(tool.cost) and tool.cost > MONEY_PHASE_TOOL_MAX:
		return false
	if ShopCatalog.buy(defs, state, _p(), tool.id) != "":
		return false
	result.tools_bought += 1
	_note("Werkzeug " + tool.id)
	return true


func _buy_ladder() -> bool:
	if not HandStations.is_owned(state, SAW):
		return _place(SAW, SAW_AT, "Saegebock")
	if not HandStations.is_owned(state, HATCH):
		return _place(HATCH, HATCH_AT, "Verkaufsklappe")
	if state.refinement_level < 1:
		var line: Defs.RefinementDef = eco.next_refinement(state)
		if line == null or state.capital < _auto_cost() or not eco.buy_next_refinement(state):
			return false
		result.line_bought_s = t
		_note("Produktlinie Bretter")
		return true
	if _apply(GameCommand.station_upgrade(SAW)).ok:
		result.auto_s = t
		_note("Saegestrasse")
		return true
	return false


func _place(id: String, at: Vector2i, label: String) -> bool:
	# Richtplatz im Werkstatt-Raum (Startraeume); feste Felder nur als Rueckfall.
	var spot: Vector2i = HandSpots.suggest(session, id)
	if spot != HandSpots.NONE:
		at = spot
	if not _apply(GameCommand.station_place(id, at.x, at.y)).ok:
		return false
	if id == SAW:
		result.saw_bought_s = t
	else:
		result.hatch_bought_s = t
	_note(label)
	return true


# --- Arbeit an den Stationen ---------------------------------------------------------------------


## Ein Arbeitsgang mit echter Mindestdauer; true, wenn er gelang.
func _gang(id: String) -> bool:
	_stand_at(id)
	var wait: int = HandStations.ticks_until_ready(defs, state, _p(), id)
	_wait(float(wait) / float(defs.factory3.tick_hz) + REACTION_S)
	var grade: int = 1 if rng.randf() < profile.perfect_p else 0
	var r: CommandResult = _apply(GameCommand.hand_work(id, grade))
	if not r.ok:
		result.rejected += 1
		result.reasons[r.reason] = (result.reasons.get(r.reason, 0) as int) + 1
		if r.reason == HandStations.EXHAUSTED:
			_wait(5.0)
		return false
	result.gangs += 1
	result.perfect += grade
	_note_task()
	return true


## Lose aus der Röhre holen (Schacht), sägen und die Bretter an der Klappe verkaufen.
func _process_lots() -> void:
	if not (HandStations.is_owned(state, SAW) and HandStations.is_owned(state, HATCH)):
		return
	var tube: Tube = state.base.tube
	while tube.lot_count() > 0 and result.auto_s < 0.0:
		tube.lots = tube.lots.slice(1)
		var left: int = defs.factory3.lot_stems
		var cap: int = _carry_cap()
		while left > 0:
			var take: int = mini(left, maxi(int(cap / 3.0), 1))
			_p().logs = PackedInt32Array()
			for _i: int in take:
				_p().logs.append(HandLogs.code(1, false))
			_wait(_walk(PICKUP_S + WALK_TO_STATION_S))
			for _i: int in take:
				_gang(SAW)
			_wait(_walk(WALK_TO_STATION_S))
			_sell_all()
			left -= take
		_shop()


func _sell_all() -> void:
	var guard: int = 0
	while not _p().goods.is_empty() and guard < 200:
		guard += 1
		var before: float = state.capital
		if _gang(HATCH) and result.first_board_s < 0.0 and state.capital > before:
			result.first_board_s = t
			_note("Erstes Brett verkauft")
		_drop_unsellable()


## Waren ohne Verkaufsrolle (z. B. Späne, falls die Klappe sie nicht nimmt) wirft der Bot weg.
func _drop_unsellable() -> void:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	for g: Variant in _p().goods.keys():
		var item: DefsFactory3.ItemDef = fd.item(g as String)
		if item == null or item.role != "sale":
			_p().goods.erase(g)


# --- Ein Ausflug ---------------------------------------------------------------------------------


## Geldziel der Anfangsphase (Cent-Werkzeuge und die beiden Hand-Stationen); 0 = Los-Phase.
func _goal_cost() -> float:
	var tool: Defs.ToolDef = eco.next_tool(state)
	if tool != null and tool.cost <= MONEY_PHASE_TOOL_MAX:
		return tool.cost
	if not HandStations.is_owned(state, SAW):
		return defs.base.hand.station(SAW).price
	if not HandStations.is_owned(state, HATCH):
		return defs.base.hand.station(HATCH).price
	return 0.0


## Welt: Stämme fällen und zur Annahme tragen; Basis: einkaufen, sägen, verkaufen.
func _trip() -> void:
	var cap: int = _carry_cap()
	var goal: float = _goal_cost()
	if goal <= 0.0 and state.base.tube.lot_count() > 0:
		# Genug Holz am Schacht (Crews): kein Ausflug nötig, sägen.
		_p().loc = PlayerState.LOC_BASE
		_process_lots()
		_shop()
		return
	var n: int = cap
	if goal > 0.0:
		var per: float = maxf(_raw_value(1), 1e-9)
		n = clampi(ceili((goal - state.capital) / per), 1, cap)
	_fell(n)
	_wait(_walk(WALK_TO_INTAKE_S))
	_p().loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	if goal > 0.0:
		# Geldphase: roh an der Annahme verkaufen (Überlauf-Preis), dann in der Basis einkaufen.
		var money: float = _raw_value(_p().logs.size())
		_p().logs = PackedInt32Array()
		state.capital += money
		state.total_earned += money
		_wait(profile.warp_s)
		_p().loc = PlayerState.LOC_BASE
	else:
		_wait(profile.warp_s)
		if not _apply(GameCommand.travel(PlayerState.LOC_BASE)).ok:
			push_error("BalanceLadder: travel abgelehnt")
			t = MAX_S
			return
	_wait(_walk(WALK_TO_STATION_S))
	_shop()
	_process_lots()
	_shop()
	_p().loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	_wait(profile.warp_s)
	result.trips += 1


func _raw_value(count: int) -> float:
	var m: Economy.Modifiers = eco.modifiers(state)
	var unit: float = HandLogCommands.unit(eco, eco.concession(state), state, m)
	return float(count) * unit * defs.tube.raw_factor * defs.hand_logs.hand_delivery_mult

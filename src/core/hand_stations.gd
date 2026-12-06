class_name HandStations
extends RefCounted
## Hand-Stationen der Basis und die Leiter Hand -> Automatisierung (Paket B5,
## `docs/PLAN_BASIS.md` 2). Bis ein Schritt automatisiert ist, geht er nur von Hand: Der Spieler
## kauft die Station (`station_place`), arbeitet an ihr (`hand_work`, der Kern prüft die
## Mindestdauer) und rüstet sie später an Ort und Stelle zur Maschine um (`station_upgrade`).
## Zustand: Block `base.hand` ([member BaseState.hand]), nur Ganzzahlen:
## `{"st": {station_id: {cx, cz, rot, auto, last, boost, streak, n, rcp}}}`.
## Waren laufen über die Trage des Spielers ([member PlayerState.goods], [member PlayerState.logs]);
## die Station selbst hält keinen Inhalt. Reine Logik ohne Nodes.

const NOT_A_STATION: String = "no_such_station"
const ALREADY_OWNED: String = "already_owned"
const NOT_OWNED: String = "not_owned"
const REQUIRES_STATION: String = "requires_station"
const AUTOMATED: String = "automated"
const TOO_FAST: String = "too_fast"
const NO_INPUT: String = "no_input"
const CARRY_FULL: String = "carry_full"
const EXHAUSTED: String = "exhausted"
const NOT_IN_BASE: String = "not_in_base"
const LOCKED: String = "locked"
const TOO_EXPENSIVE: String = "too_expensive"
const NO_RECIPE: String = "no_recipe"
const NO_WORKS: String = "no_works"
## Zustände einer Stufe der Leiter.
const ROW_LOCKED: String = "locked"
const ROW_AVAILABLE: String = "available"
const ROW_OWNED: String = "owned"
const ROW_AUTO: String = "auto"
## Beste Obergrenze für Zähler im Spielstand.
const MAX_COUNT: int = 1000000000
const MILLI: int = 1000
const IDLE_TICK: int = -1000

# --- Zustand -----------------------------------------------------------------------------------


## Eintrag der Station [param id] (leer = nicht gekauft).
static func record(state: GameState, id: String) -> Dictionary:
	var st: Variant = state.base.hand.get("st", {})
	if typeof(st) != TYPE_DICTIONARY:
		return {}
	var e: Variant = (st as Dictionary).get(id, {})
	return e as Dictionary if typeof(e) == TYPE_DICTIONARY else {}


static func is_owned(state: GameState, id: String) -> bool:
	return not record(state, id).is_empty()


static func is_automated(state: GameState, id: String) -> bool:
	return GameState._int(record(state, id), "auto", 0) != 0


static func _store(state: GameState, id: String, rec: Dictionary) -> void:
	var st: Variant = state.base.hand.get("st", null)
	var d: Dictionary = st as Dictionary if typeof(st) == TYPE_DICTIONARY else {}
	d[id] = rec
	state.base.hand["st"] = d


static func _erase(state: GameState, id: String) -> void:
	var st: Variant = state.base.hand.get("st", null)
	if typeof(st) == TYPE_DICTIONARY:
		(st as Dictionary).erase(id)


## Stationen, die noch von Hand laufen (gekauft, nicht automatisiert), in Datenreihenfolge.
static func manual_ids(defs: Defs, state: GameState) -> PackedStringArray:
	var out: PackedStringArray = []
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		if is_owned(state, sd.id) and not is_automated(state, sd.id):
			out.append(sd.id)
	return out


## Felder (cx, cz), die Hand-Stationen belegen (nur noch nicht automatisierte; eine Maschine steht
## selbst im Werk). Der Bau sperrt sie ([method BuildArea.ctx_for]).
static func cells(defs: Defs, state: GameState) -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null:
		return out
	for id: String in manual_ids(defs, state):
		var sd: DefsHandStations.StationDef = defs.base.hand.station(id)
		var pd: DefsFactory3.PartDef = fd.part(sd.machine)
		if pd == null:
			continue
		var rec: Dictionary = record(state, id)
		var size: Vector2i = FactoryMap.rotated_size(pd, GameState._int(rec, "rot", 0))
		for dz: int in size.y:
			for dx: int in size.x:
				out[Vector2i(_cell(rec, "cx") + dx, _cell(rec, "cz") + dz)] = true
	return out


## Mitte der Station in Basis-Koordinaten (Meter, Rahmen des Werks wie die festen
## Stationen, [BaseLayout]; dieselbe Lage meldet [member PlayerState.base_pos]).
## Feld-Koordinate [param key] der Station (kann negativ sein: Räume liegen auch nördlich der
## Maschinenhalle); 0 bei fehlendem oder kaputtem Wert.
static func _cell(rec: Dictionary, key: String) -> int:
	var v: Variant = rec.get(key, 0)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0
	var f: float = v
	return int(f) if is_finite(f) and absf(f) < float(FactoryMap.COORD_MAX) else 0


static func center_world(defs: Defs, rec: Dictionary, sd: DefsHandStations.StationDef) -> Vector2:
	var pd: DefsFactory3.PartDef = defs.factory3.part(sd.machine)
	var part: FactoryMap.Part = FactoryMap.Part.make(sd.machine, _cell(rec, "cx"), _cell(rec, "cz"))
	part.rot = GameState._int(rec, "rot", 0)
	var c: Vector2i = FactoryMap.center_m(pd, part)
	return BaseLayout.from_map(Vector2(float(c.x), float(c.y)))


static func near(
	defs: Defs, rec: Dictionary, sd: DefsHandStations.StationDef, p: PlayerState
) -> bool:
	var pd: DefsFactory3.PartDef = defs.factory3.part(sd.machine)
	var size: Vector2i = FactoryMap.rotated_size(pd, GameState._int(rec, "rot", 0))
	var edge: float = float(maxi(size.x, size.y)) * DefsFactory3.CELL_M * 0.5
	var at: Vector2 = center_world(defs, rec, sd)
	return at.distance_to(Vector2(p.x, p.z)) <= edge + defs.base.hand.hand.reach_m


# --- Leiter ------------------------------------------------------------------------------------


## Grund, warum die Hand-Station [param id] noch nicht gekauft werden kann ("" = frei).
static func available_problem(defs: Defs, state: GameState, id: String) -> String:
	var sd: DefsHandStations.StationDef = defs.base.hand.station(id)
	if sd == null:
		return NOT_A_STATION
	if is_owned(state, id):
		return ALREADY_OWNED
	for req: String in sd.requires:
		if not is_automated(state, req):
			return REQUIRES_STATION
	for req: String in sd.requires_owned:
		if not is_owned(state, req):
			return REQUIRES_STATION
	if sd.unlock != "" and not FactoryUnlocks.of(defs, state).has(sd.unlock):
		return LOCKED
	return ""


## Zustand der Stufe [param id] auf der Leiter.
static func row_state(defs: Defs, state: GameState, id: String) -> String:
	if is_automated(state, id):
		return ROW_AUTO
	if is_owned(state, id):
		return ROW_OWNED
	return ROW_AVAILABLE if available_problem(defs, state, id) == "" else ROW_LOCKED


## Nächste Stufe der Leiter: die erste (nach `step`), die weder gekauft noch automatisiert ist,
## bzw. die erste gekaufte, die noch umzurüsten ist. "" = alles automatisiert.
static func next_station(defs: Defs, state: GameState) -> String:
	var best: String = ""
	var best_step: int = 1 << 30
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		if is_automated(state, sd.id):
			continue
		var st: String = row_state(defs, state, sd.id)
		if st == ROW_LOCKED:
			continue
		if sd.step < best_step:
			best_step = sd.step
			best = sd.id
	return best


## Grund, warum [param id] nicht umgerüstet werden kann ("" = geht).
static func upgrade_problem(defs: Defs, state: GameState, id: String) -> String:
	var sd: DefsHandStations.StationDef = defs.base.hand.station(id)
	if sd == null:
		return NOT_A_STATION
	if not is_owned(state, id):
		return NOT_OWNED
	if is_automated(state, id):
		return AUTOMATED
	var pd: DefsFactory3.PartDef = defs.factory3.part(sd.machine)
	if pd.unlock != "" and not FactoryUnlocks.of(defs, state).has(pd.unlock):
		return LOCKED
	if state.capital < sd.upgrade_price:
		return TOO_EXPENSIVE
	return ""


# --- Charakter ---------------------------------------------------------------------------------


## Stufe von [param stat] (0 ohne Charakter-System).
static func _level(defs: Defs, state: GameState, p: PlayerState, stat: int) -> int:
	if not defs.progress.enabled:
		return 0
	return Character.level(defs, p, stat, Character.mods(defs, state, p))


## Breite der Perfekt-Zone (Anteil der Leiste) an der Station: Tempo verbreitert sie.
static func perfect_zone(
	defs: Defs, state: GameState, p: PlayerState, sd: DefsHandStations.StationDef
) -> float:
	var h: DefsHandStations.HandDef = defs.base.hand.hand
	var z: float = (
		sd.minigame_zone
		+ h.zone_per_tempo_level * float(_level(defs, state, p, DefsProgress.STAT_SPD))
	)
	return clampf(z, h.zone_min, maxf(h.zone_max, sd.minigame_zone))


## Mindestabstand in Takten bis zum nächsten Gang an der Station: Mindestdauer, verkürzt durch
## Kraft und die Boni des letzten Gangs (`boost` in Tausendstel), nie unter dem Boden der Daten.
static func gap_ticks(
	defs: Defs, state: GameState, p: PlayerState, sd: DefsHandStations.StationDef, rec: Dictionary
) -> int:
	var h: DefsHandStations.HandDef = defs.base.hand.hand
	var base: float = float(sd.min_ticks())
	var strength: float = (
		1.0 - h.str_time_per_level * float(_level(defs, state, p, DefsProgress.STAT_STR))
	)
	var boost: float = float(GameState._int(rec, "boost", MILLI)) / float(MILLI)
	var t: float = base * maxf(strength, h.min_floor_frac) / maxf(boost, 1.0)
	return maxi(ceili(maxf(t, base * h.min_floor_frac)), 1)


## Ticks, bis der nächste Gang an [param id] möglich ist (0 = jetzt; Anzeige).
static func ticks_until_ready(defs: Defs, state: GameState, p: PlayerState, id: String) -> int:
	var sd: DefsHandStations.StationDef = defs.base.hand.station(id)
	var rec: Dictionary = record(state, id)
	if sd == null or rec.is_empty():
		return 0
	var due: int = GameState._int(rec, "last", IDLE_TICK) + gap_ticks(defs, state, p, sd, rec)
	return maxi(due - state.sim_tick, 0)


# --- Befehle -----------------------------------------------------------------------------------


## Führt `station_place`, `hand_work` oder `station_upgrade` aus; "" oder der Grund. Nutzdaten in
## [param data].
static func run(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, data: Dictionary
) -> String:
	if not p.in_base():
		return NOT_IN_BASE
	if s.defs.factory3 == null or not s.defs.factory3.enabled:
		return NO_WORKS
	var id: String = GameCommand.arg_str(cmd, "station")
	match type:
		GameCommand.STATION_PLACE:
			return place(
				s,
				id,
				Vector2i(GameCommand.arg_int(cmd, "cx"), GameCommand.arg_int(cmd, "cz")),
				GameCommand.arg_int(cmd, "rot"),
				data
			)
		GameCommand.STATION_UPGRADE:
			return upgrade(s, id, data)
		GameCommand.HAND_WORK:
			return work(
				s,
				p,
				id,
				GameCommand.arg_int(cmd, "grade"),
				GameCommand.arg_str(cmd, "recipe"),
				data
			)
	return CommandResult.NOT_POSSIBLE


## Geländeprüfung: kann die Maschine der Station am Feld stehen (Boden, Decke, Tür, belegte Felder)?
## Freischaltung und Preis der Maschine zählen hier nicht.
static func _fits(
	s: GameSession, w: FactoryWorks, sd: DefsHandStations.StationDef, c: Vector2i, rot: int
) -> String:
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, w).geometry()
	var part: FactoryMap.Part = FactoryMap.Part.make(sd.machine, c.x, c.y, 0, rot)
	return w.map.can_place(s.defs.factory3, part, land)


## Kauft die Hand-Station [param id] und stellt sie auf das Feld [param at].
static func place(s: GameSession, id: String, at: Vector2i, rot: int, data: Dictionary) -> String:
	var why: String = available_problem(s.defs, s.state, id)
	if why != "":
		return why
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	if s.state.capital < sd.price:
		return TOO_EXPENSIVE
	if rot < 0 or rot > 3:
		return FactoryMap.INVALID
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	why = _fits(s, w, sd, at, rot)
	if why != FactoryMap.OK:
		return why
	s.state.capital -= sd.price
	_store(
		s.state,
		id,
		{
			"cx": at.x,
			"cz": at.y,
			"rot": rot,
			"auto": 0,
			"last": IDLE_TICK,
			"boost": MILLI,
			"streak": 0,
			"n": 0,
			"rcp": 0,
		}
	)
	data["station"] = id
	data["price"] = sd.price
	return ""


## Rüstet die Hand-Station [param id] an Ort und Stelle zur Maschine um (Position, Drehung und
## zuletzt gearbeitetes Rezept bleiben). Die Station gibt ihre Felder frei, die Maschine nimmt sie.
static func upgrade(s: GameSession, id: String, data: Dictionary) -> String:
	var why: String = upgrade_problem(s.defs, s.state, id)
	if why != "":
		return why
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	var rec: Dictionary = record(s.state, id).duplicate()
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	var at: Vector2i = Vector2i(_cell(rec, "cx"), _cell(rec, "cz"))
	var rot: int = GameState._int(rec, "rot", 0)
	# Die eigenen Felder der Station sind für die Maschine frei: Eintrag kurz weglegen.
	_erase(s.state, id)
	why = _fits(s, w, sd, at, rot)
	if why != FactoryMap.OK:
		_store(s.state, id, rec)
		return why
	var part: FactoryMap.Part = FactoryMap.Part.make(sd.machine, at.x, at.y, 0, rot)
	if not sd.recipes.is_empty():
		part.recipe = sd.recipes[clampi(GameState._int(rec, "rcp", 0), 0, sd.recipes.size() - 1)]
	var pid: int = w.map.add(part)
	if pid < 0:
		_store(s.state, id, rec)
		return FactoryMap.OCCUPIED
	w.changed(PackedInt32Array([pid]))
	s.state.capital -= sd.upgrade_price
	rec["auto"] = 1
	rec["part"] = pid
	_store(s.state, id, rec)
	data["station"] = id
	data["part"] = pid
	data["price"] = sd.upgrade_price
	return ""


## Ein Arbeitsgang an der Station [param id]: verbraucht die Zutaten von der Trage, legt die
## Erzeugnisse auf die Trage (an der Verkaufsklappe: setzt Waren gegen Geld ab).
## [param grade] 0 = normal, 1 = perfekt (Tempo für den nächsten Gang).
static func work(
	s: GameSession, p: PlayerState, id: String, grade: int, recipe: String, data: Dictionary
) -> String:
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	if sd == null:
		return NOT_A_STATION
	var rec: Dictionary = record(s.state, id)
	if rec.is_empty():
		return NOT_OWNED
	if is_automated(s.state, id):
		return AUTOMATED
	if grade < 0 or grade > 1 or p.vehicle != "":
		return CommandResult.NOT_POSSIBLE
	if not near(s.defs, rec, sd, p):
		return CommandResult.OUT_OF_RANGE
	if p.exhausted:
		return EXHAUSTED
	var due: int = GameState._int(rec, "last", IDLE_TICK) + gap_ticks(s.defs, s.state, p, sd, rec)
	if s.state.sim_tick < due:
		return TOO_FAST
	var out: Dictionary = {}
	var why: String = _sell(s, p, out) if sd.sell else _craft(s, p, sd, recipe, rec, out)
	if why != "":
		return why
	if _after(s, p, id, rec, grade):
		data["exhausted_now"] = true
	for k: Variant in out:
		data[k] = out[k]
	data["station"] = id
	data["grade"] = grade
	data["streak"] = GameState._int(record(s.state, id), "streak", 0)
	return ""


## Bucht Dauer, Bonus-Tempo, Zähler und Ausdauer nach einem gelungenen Gang; true, wenn der Spieler
## dabei erschöpft ist.
static func _after(s: GameSession, p: PlayerState, id: String, rec: Dictionary, grade: int) -> bool:
	var h: DefsHandStations.HandDef = s.defs.base.hand.hand
	var streak: int = GameState._int(rec, "streak", 0)
	streak = streak + 1 if grade == 1 else 0
	var boost: float = h.perfect_speed if grade == 1 else 1.0
	if grade == 1 and streak > 0 and streak % h.streak_len == 0:
		boost *= h.streak_speed
	rec["streak"] = streak
	rec["boost"] = roundi(boost * float(MILLI))
	rec["last"] = s.state.sim_tick
	rec["n"] = mini(GameState._int(rec, "n", 0) + 1, MAX_COUNT)
	_store(s.state, id, rec)
	if s.defs.progress.enabled and h.sp_cost > 0.0:
		var m: Character.Mods = Character.mods(s.defs, s.state, p)
		var bits: int = Character.spend(s.defs, p, m, h.sp_cost, s.state.sim_tick)
		return bits & Character.EXHAUSTED_NOW != 0
	return false


## Verkaufsklappe: bis zu `batch_sell` Waren der Rolle „sale“ von der Trage gegen Geld.
static func _sell(s: GameSession, p: PlayerState, out: Dictionary) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var per: float = FactoryWorks.money_per_unit(s.defs, s.eco.modifiers(s.state).price_mult)
	var left: int = s.defs.base.hand.hand.batch_sell
	var money: float = 0.0
	var n: int = 0
	var keys: Array = p.goods.keys()
	keys.sort()
	for g: Variant in keys:
		var item: DefsFactory3.ItemDef = fd.item(g as String)
		if item == null or item.role != "sale" or left <= 0:
			continue
		var e: Array = p.goods[g]
		var have: int = e[0] as int
		var take: int = mini(have, left)
		var v: float = (e[1] as float) * float(take) / float(have)
		var factor: float = 1.0
		if item.stage >= 4:
			factor = fd.market(FactoryLogistics.MARKET_TRADER).finance_factor
		money += v * factor * per
		n += take
		left -= take
		if take >= have:
			p.goods.erase(g)
		else:
			p.goods[g] = [have - take, (e[1] as float) - v]
	if n == 0:
		return NO_INPUT
	HandLogCommands.credit(s.state, money)
	if s.state.works != null:
		s.state.works.hand_sold += n
	out["count"] = n
	out["earned"] = money
	return ""


## Verarbeitung nach dem Rezept: Zutaten von der Trage (Stämme aus [member PlayerState.logs]),
## Erzeugnisse und Nebenprodukte auf die Trage. Der Wert der Erzeugnisse folgt der Güte der
## eingesetzten Waren (Stämme zählen als normal).
static func _craft(
	s: GameSession,
	p: PlayerState,
	sd: DefsHandStations.StationDef,
	recipe: String,
	rec: Dictionary,
	out: Dictionary
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var idx: int = sd.recipes.find(recipe) if recipe != "" else -1
	if recipe != "" and idx < 0:
		return NO_RECIPE
	if idx < 0:
		idx = clampi(GameState._int(rec, "rcp", 0), 0, sd.recipes.size() - 1)
	var rd: DefsFactory3.RecipeDef = fd.recipe(sd.recipes[idx])
	if rd == null:
		return NO_RECIPE
	# Kein Freischalt-Test des Rezepts (B6): Die gekaufte Hand-Station ist die Freischaltung; die
	# Linie im Pfad Fabrik (z. B. Bretter) verlangt erst das Umrüsten ([method upgrade_problem]).
	# Zutaten da?
	var q_sum: float = 0.0
	var q_den: float = 0.0
	var taken: int = 0
	for i: int in rd.in_goods.size():
		var g: String = rd.in_goods[i]
		var need: int = rd.in_qty[i]
		var have: int = (
			p.logs.size() if g == "log" else ((p.goods.get(g, [0, 0.0]) as Array)[0] as int)
		)
		if have < need:
			return NO_INPUT
		taken += need
		if g != "log":
			var item: DefsFactory3.ItemDef = fd.item(g)
			var e: Array = p.goods[g]
			if item != null and item.value > 0.0:
				q_sum += (e[1] as float) * float(need) / float(e[0] as int)
				q_den += item.value * float(need)
	var made: int = 0
	var give: Array[Array] = []
	for i: int in rd.out_goods.size():
		made += rd.out_qty[i]
		give.append([rd.out_goods[i], rd.out_qty[i]])
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = HandLogCommands.capacity(s.defs, m, s.state, p)
	var used: int = p.logs.size() + FactoryCarry.count(p) - taken
	if used + made > cap:
		return CARRY_FULL
	# Nebenprodukte (Späne, Rinde) nehmen nur den Platz, der übrig ist; der Rest fällt in den Abfall.
	var room: int = cap - used - made
	for i: int in rd.side_goods.size():
		var k: int = mini(rd.side_qty[i], room)
		if k > 0:
			give.append([rd.side_goods[i], k])
			room -= k
			made += k
	var quality: float = q_sum / q_den if q_den > 0.0 else 1.0
	for i: int in rd.in_goods.size():
		var g: String = rd.in_goods[i]
		var need: int = rd.in_qty[i]
		if g == "log":
			for _k: int in need:
				p.logs.remove_at(0)
			continue
		var e: Array = p.goods[g]
		var have: int = e[0] as int
		var v: float = (e[1] as float) * float(need) / float(have)
		if need >= have:
			p.goods.erase(g)
		else:
			p.goods[g] = [have - need, (e[1] as float) - v]
	for row: Array in give:
		var item: DefsFactory3.ItemDef = fd.item(row[0] as String)
		var qty: int = row[1] as int
		var worth: float = float(qty) * (item.value if item != null else 0.0) * quality
		FactoryCarry.add(p, row[0] as String, qty, worth)
	rec["rcp"] = idx
	out["recipe"] = rd.id
	out["made"] = made
	return ""

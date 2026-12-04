class_name HaulSim
extends RefCounted
## Holzlogistik und Plantage im Simulationskern (M5.8 B2, `docs/FORTSCHRITT.md` 6.1-6.3, 7.2-7.4).
## Reine Logik ohne Nodes; [Simulation] ruft sie je Abschnitt auf. Zustand liegt im Spielstand
## (`state.progress.piles`, `plantation`, `front_log`), hier nur Konfiguration und Zwischenspeicher.
##
## Fluss je Abschnitt: Crew-Holz (Q Stämme, Wert V) -> Rückstand -> Abholer ([LogPiles.advance])
## -> Auszahlung Wert x Preis(jetzt); Hand-Stämme zum Wert x1 (ohne Händler-Aufschlag); Notabholung
## zu `rush_factor`. Plantagenernte geht als Stämme in den Rückstand und zählt zum Ziel F (als
## Weltbaum-Äquivalente, [method apply_plant_world], FORTSCHRITT 7.5). Ohne
## Abholer-Daten, oder mit unendlicher Kapazität ohne Rückstand und Hand-Polter, bucht
## [Simulation] das Einkommen unverändert (bitgleich zum Stand vor B2).

## Längster Teilschritt der Plantage (s): Wachstum und Erntereife folgen dem Alter der Lose.
const PLANT_STEP_S: float = 30.0
## Relative Toleranz: Rückstand so nah an der Notabholungs-Grenze gilt als „an der Grenze“.
const SAT_EPS: float = 1.0e-9
## Rückstand unter dieser Stammzahl gilt als leer (Rundungsrest).
const DUST_ST: float = 1.0e-9

var defs: Defs
var eco: Economy

## Ersatz-Annahme des Simulators (Werkzeuge); live nimmt [member GameState.works] an.
var sink: IntakeSink = null

var _h_cache: DefsProgress.HaulersDef = null
var _h_add: float = 0.0
var _f_cache: DefsProgress.ForestryDef = null
var _f_mult: float = 1.0
## Weltbaum-Äquivalente der Plantagenernte des laufenden Abschnitts, noch nicht in F gebucht.
var _pending_cw: float = 0.0


func _init(p_defs: Defs, p_eco: Economy) -> void:
	defs = p_defs
	eco = p_eco


## true, wenn die Abholer-Daten vorhanden sind (Block `progress.haulers`).
func hauling() -> bool:
	return defs.progress.haulers.enabled


## true, wenn überhaupt etwas zu führen ist (Abholer-Daten oder Forst-Daten): Zeitleiste und Uhr.
func active() -> bool:
	return hauling() or defs.progress.forestry.enabled


## true, wenn die Plantage Personal hat (Pflanz- oder Ernte-Rate > 0).
func forest_on(state: GameState) -> bool:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	if not f.enabled:
		return false
	var staff: Dictionary = state.progress.plantation.staff
	return Plantation.plant_rate(f, staff) > 0.0 or Plantation.harvest_rate(f, staff) > 0.0


## true, wenn die Offline-Rechnung in Abschnitten laufen muss (Abholer oder Plantage).
func tracks(state: GameState) -> bool:
	return hauling() or forest_on(state)


## Abholer-Daten mit der Verschiebung der Notabholung (Holzplatz-Ordnung,
## [member HaulMods.rush_after_add]).
func hauler_def(m: Economy.Modifiers) -> DefsProgress.HaulersDef:
	var base: DefsProgress.HaulersDef = defs.progress.haulers
	var add: float = m.haul.rush_after_add
	if add == 0.0:
		return base
	if _h_cache == null or _h_add != add:
		var c: DefsProgress.HaulersDef = DefsProgress.HaulersDef.new()
		c.enabled = base.enabled
		c.logs_per_tree = base.logs_per_tree
		c.rush_factor = base.rush_factor
		c.pile_size = base.pile_size
		c.front_pile_every = base.front_pile_every
		c.max_piles = base.max_piles
		c.skid_radius = base.skid_radius
		c.road_factor = base.road_factor
		c.kinds = base.kinds
		c.rush_after_s = base.rush_after_s + add
		c.rush_after_yard_s = base.rush_after_yard_s + add
		_h_cache = c
		_h_add = add
	return _h_cache


## Forst-Daten mit den Wuchszeiten mal [member HaulMods.plant_growth_mult].
func forestry_def(m: Economy.Modifiers) -> DefsProgress.ForestryDef:
	var base: DefsProgress.ForestryDef = defs.progress.forestry
	var mult: float = m.haul.plant_growth_mult
	if mult == 1.0 or not mult > 0.0:
		return base
	if _f_cache == null or _f_mult != mult:
		var c: DefsProgress.ForestryDef = DefsProgress.ForestryDef.new()
		c.enabled = base.enabled
		c.grid_m = base.grid_m
		c.rot_s = base.rot_s
		c.harvest_value = base.harvest_value
		c.tree_weight = base.tree_weight
		c.price_factor = base.price_factor
		c.sapling_cost_frac = base.sapling_cost_frac
		c.max_lots = base.max_lots
		c.max_slope_deg = base.max_slope_deg
		c.lot_merge_s = base.lot_merge_s
		c.hand_plant_s = base.hand_plant_s
		c.world_weight = base.world_weight
		c.wear_per_cycle = base.wear_per_cycle
		c.soil_floor = base.soil_floor
		c.slots_per_world_tree = base.slots_per_world_tree
		c.kinds = base.kinds
		var g: PackedFloat64Array = PackedFloat64Array()
		for s: float in base.growth_s:
			g.append(s * mult)
		c.growth_s = g
		_f_cache = c
		_f_mult = mult
	return _f_cache


## Wegstrecke (m) vom Basislager zur Rodungsfront bei [param felled] gefällten Statistik-Bäumen:
## Rodungsradius ([method Concession.front_radius]) mal `road_factor` (Straßen-Umweg). Wächst mit
## dem Fortschritt; im Abschnitt konstant (Wert am Anfang).
func front_distance(state: GameState, felled: float, h: DefsProgress.HaulersDef) -> float:
	return eco.concession(state).front_radius(felled) * h.road_factor


## Mittlere Wegstrecke (m) der Hand-Polter zum Händler (nach Stammzahl gewichtet).
func hand_distance(state: GameState) -> float:
	return state.progress.piles.hand_distance(defs.hand_logs.trader)


## Annahmen des Werks (Fabrik F3), die jetzt Stämme nehmen können, oder null (kein Werk: die
## Buchung bleibt bitgleich wie vor Paket D).
func intake(state: GameState) -> IntakeSink:
	var sk: IntakeSink = sink if sink != null else state.works
	return sk if sk != null and sk.active() else null


## Abholer-Kapazität in Stämmen/s bei den Wegen des Zustands (INF mit unendlichem
## Disposition-Faktor). Front-Rückstand und Hand-Polter teilen sich die Abholer anteilig zum
## Bestand ([method LogPiles.capacity_mixed]); [param front_b] = Front-Rückstand (Stämme),
## [param felled] = Frontstand für die Weglänge.
func capacity_at(state: GameState, m: Economy.Modifiers, front_b: float, felled: float) -> float:
	var piles: LogPiles = state.progress.piles
	var h: DefsProgress.HaulersDef = hauler_def(m)
	var hand_n: float = float(piles.hand_count())
	var b: float = maxf(front_b, 0.0)
	var share: float = b / (b + hand_n) if b + hand_n > 0.0 else 1.0
	var d_hand: float = hand_distance(state) if hand_n > 0.0 else 0.0
	# HR-Tafel: Köpfe im Lager liefern nichts (ohne Tafel unverändert).
	var crews: Dictionary = piles.crews
	if not state.progress.hr.is_empty():
		crews = state.progress.hr.effective_crews(crews)
	var cap: float = LogPiles.capacity_mixed(
		h,
		crews,
		m.haul.hauler_mult,
		front_distance(state, felled, h),
		d_hand,
		share,
		m.haul.carrier_load_mult
	)
	# Personal-Zuweisung (M6 Teil 3): Abholer, die einer Annahme zugeteilt sind, fahren direkt.
	return cap * StaffEffects.haul_mult(defs, state) if piles.crews.size() > 0 else cap


## Abholer-Kapazität in Stämmen/s jetzt (Rückstand und Frontstand des Zustands).
func capacity(state: GameState, m: Economy.Modifiers) -> float:
	return capacity_at(state, m, state.progress.piles.backlog_st, state.felled)


## true, wenn das Crew-Einkommen über den Rückstand läuft; false = Grenzfall (Abholer-Daten
## fehlen, oder unendliche Kapazität ohne Rückstand und Hand-Polter): dann bucht der Aufrufer
## das Einkommen unverändert.
func routes(state: GameState, m: Economy.Modifiers) -> bool:
	if not hauling():
		return false
	if intake(state) != null:
		return true
	var piles: LogPiles = state.progress.piles
	if is_inf(capacity(state, m)):
		return piles.backlog_st > 0.0 or piles.backlog_value > 0.0 or piles.hand_count() > 0
	return true


## Erste Ereignisgrenze in (0, horizon] (Rückstand erreicht 0 bzw. die Notabholungs-Grenze,
## [method LogPiles.boundary]); INF, wenn keine ansteht. [param trees_at] = kumulierte
## Statistik-Bäume des Abschnitts, [param rate0] = deren Rate am Anfang (Stat-Bäume/s).
func boundary(
	state: GameState, m: Economy.Modifiers, trees_at: Callable, rate0: float, horizon: float
) -> float:
	if not hauling() or not horizon > 0.0 or is_inf(horizon):
		return INF
	var piles: LogPiles = state.progress.piles
	var cap: float = capacity(state, m)
	if is_inf(cap):
		return INF
	var h: DefsProgress.HaulersDef = hauler_def(m)
	var conc: Concession = eco.concession(state)
	var f0: float = state.felled
	var w0: float = conc.world_felled(f0)
	var lpt: float = h.logs_per_tree
	var q_at: Callable = func(t: float) -> float:
		return lpt * (conc.world_felled(f0 + (trees_at.call(t) as float)) - w0)
	var b0: float = piles.backlog_st
	var limit: float = h.rush_after_s * lpt * conc.world_rate(rate0, f0)
	var lim_arg: float = INF
	if limit > 0.0 and b0 < limit * (1.0 - SAT_EPS) and b0 + (q_at.call(horizon) as float) >= limit:
		lim_arg = limit
	# Mit Hand-Poltern teilt sich die Kapazität: kein exakter Nullpunkt, also ohne Abholung rechnen.
	var cap_arg: float = 0.0 if piles.hand_count() > 0 else cap
	return LogPiles.boundary(h, b0, q_at, cap_arg, lim_arg, horizon)


## Bucht einen Abschnitt: Crew-Fällung (gefällt von [param f0] bis `state.felled`, Einkommen
## [param income] bei Preis [param price]) in den Rückstand, Abholung über [param t] Sekunden.
## Gibt das Geld zurück, das jetzt ankommt.
func settle(
	state: GameState,
	m: Economy.Modifiers,
	income: float,
	t: float,
	rate0: float,
	f0: float,
	price: float
) -> float:
	var piles: LogPiles = state.progress.piles
	var h: DefsProgress.HaulersDef = hauler_def(m)
	var conc: Concession = eco.concession(state)
	var q: float = h.logs_per_tree * (conc.world_felled(state.felled) - conc.world_felled(f0))
	# Wege konstant im Abschnitt: Front am Anfang (f0), Anteil nach Bestand inkl. Produktion q.
	var cap: float = capacity_at(state, m, piles.backlog_st + maxf(q, 0.0), f0)
	var v: float = income / price if price > 0.0 else 0.0
	var prod: float = h.logs_per_tree * conc.world_rate(rate0, f0)
	var step: LogPiles.Step = piles.advance(h, q, v, cap, t, prod, false)
	var delivered: float = step.delivered_value
	var sk: IntakeSink = intake(state)
	if sk != null and delivered > 0.0:
		# Fabrik F3: Die Annahmen nehmen anteilig zum freien Platz (Lose mit Etikett, bezahlt wird
		# erst der Warenverkauf), der Rest geht als Rohholz an den Händler.
		var front_st: float = step.delivered_st - float(step.hand_codes_delivered.size())
		# HR-Tafel: Nur der Anteil der Abholer, der zu den Annahmen fährt, liefert dorthin; ohne
		# Zuteilung ist der Anteil 1 und die Rechnung bitgleich wie vor der Tafel. Köpfe mit
		# ausdrücklicher Annahme liefern nur an diese (R1-05), die Standard-Köpfe verteilen sich
		# nach freiem Platz; was eine Annahme nicht nimmt, geht an den Händler.
		var hr: HrBoard = state.progress.hr
		var ids: PackedInt32Array = PackedInt32Array()
		if not hr.is_empty():
			if state.works != null:
				ids = state.works.intake_ids()
			hr.prune(ids)
		var split: Dictionary[int, float] = hr.intake_split(
			h, piles.crews, front_distance(state, f0, h), m.haul.carrier_load_mult, ids
		)
		var taken: float = 0.0
		for id: int in split:
			var share: float = split[id]
			if share <= 0.0:
				continue
			if id == HrBoard.SPLIT_AUTO:
				taken += share * sk.offer(front_st * share, delivered * share)
			else:
				taken += share * sk.offer_to(id, front_st * share, delivered * share)
		delivered *= 1.0 - taken
	var value: float = delivered + step.rush_value
	if piles.backlog_st < DUST_ST and piles.backlog_st + piles.backlog_value > 0.0:
		value += piles.backlog_value
		piles.backlog_st = 0.0
		piles.backlog_value = 0.0
	var money: float = value * price
	if not step.hand_codes_delivered.is_empty():
		var unit: float = conc.factor(state.felled) * price
		for c: int in step.hand_codes_delivered:
			money += HandLogs.value(conc, c, unit, 1.0)
	return money


## Plantage über [param t] Sekunden ab Uhr [param clock_s] (Basis-Takt [param clock0]):
## Pflanzen und Ernte als Aggregat in Teilschritten ([constant PLANT_STEP_S]). Die Ernte geht
## als Stämme mit Wert in den Rückstand (mit Abholern); ohne Abholer-Daten kommt das Geld direkt
## zurück. Zum Ziel zählt sie über [member _pending_cw] (bucht [method apply_plant_world] nach
## der Abrechnung des Abschnitts). Setzlinge kosten Geld, außer mit Vollautomatik.
func plantation_step(
	state: GameState, m: Economy.Modifiers, t: float, clock0: int, clock_s: float
) -> float:
	if not forest_on(state) or not t > 0.0:
		return 0.0
	var plant: Plantation = state.progress.plantation
	var piles: LogPiles = state.progress.piles
	var f: DefsProgress.ForestryDef = forestry_def(m)
	if m.haul.plantation_auto:
		plant.auto = true
	plant.soil_rec = m.haul.soil_recovery
	plant.wear_mult = m.haul.soil_wear_mult
	var conc: Concession = eco.concession(state)
	var price: float = eco.price_per_tree(state, m)
	var full_stat: float = Plantation.full_value(
		f, conc.factor(state.felled), m.haul.plantation_price_mult
	)
	var lpt: float = defs.progress.haulers.logs_per_tree
	var cap_trees: int = plant_slots(state, f)
	# Personal-Zuweisung (M6 Teil 3): Pflanz- und Erntetempo der zugewiesenen Köpfe.
	if state.progress.roster.count() > 0:
		var rho: float = conc.front_radius(state.felled)
		plant.plant_focus = StaffEffects.forest_mult(defs, state, "plant", rho)
		plant.harvest_focus = StaffEffects.forest_mult(defs, state, "tend", rho)
	else:
		plant.plant_focus = 1.0
		plant.harvest_focus = 1.0
	var direct: float = 0.0
	var left: float = t
	var done: float = 0.0
	while left > 1e-12:
		var d: float = minf(left, PLANT_STEP_S)
		done += d
		left -= d
		var tick: int = clock0 + floori((clock_s + done) / Simulation.TICK_DT + 1e-6)
		var r: Dictionary = plant.advance_aggregate(f, d, tick, cap_trees)
		var harvested: int = r["harvested"] as int
		var planted: int = r["planted"] as int
		if harvested > 0:
			var value_stat: float = (r["share"] as float) * full_stat
			plant.earned += value_stat * price
			_pending_cw += (r["share"] as float) * f.world_weight * m.haul.plantation_price_mult
			if hauling():
				piles.backlog_st += float(harvested) * lpt
				piles.backlog_value += value_stat
			else:
				direct += value_stat * price
		if planted > 0 and not plant.auto:
			var cost: float = Plantation.sapling_cost(f, full_stat * price) * float(planted)
			state.capital = maxf(state.capital - cost, 0.0)
	return direct


## Pflanzplätze der Plantage: [member DefsProgress.ForestryDef.slots_per_world_tree] je Weltbaum
## gerodeter Urwaldfläche (−1 = unbegrenzt).
func plant_slots(state: GameState, f: DefsProgress.ForestryDef) -> int:
	if not f.slots_per_world_tree > 0.0:
		return -1
	return floori(f.slots_per_world_tree * eco.concession(state).world_felled(state.felled))


## Bucht die Plantagenernte des Abschnitts ins Ziel: F wächst um den Faktor exp(Ä / A)
## ([method Concession.advance_stat]), der Urwald-Rang bleibt unverändert (die Weltbaum-Äquivalente
## gehen nach `progress.plant_world`). [param goal_cap] = Obergrenze von F (Ziel, Endlos: INF).
func apply_plant_world(state: GameState, goal_cap: float) -> void:
	var dc: float = _pending_cw
	_pending_cw = 0.0
	if not dc > 0.0:
		return
	var conc: Concession = eco.concession(state)
	var nf: float = conc.advance_stat(state.felled, dc)
	if nf > goal_cap:
		dc = maxf(conc.raw_world(goal_cap) - conc.raw_world(state.felled), 0.0)
		nf = maxf(goal_cap, state.felled)
	state.felled = nf
	state.progress.plant_world += dc


## Hängt der Front-Zeitleiste Einträge an (alle 150 Takte, höchstens 64 nötig): Der Rang C
## läuft im Abschnitt von [param c0] bis [param c1] linear über die Takte [param tick0] bis
## [param tick1].
func front_log(state: GameState, tick0: int, tick1: int, c0: float, c1: float) -> void:
	if not active():
		return
	var buf: Array = state.progress.front_log
	if buf.is_empty():
		FrontLog.push(buf, tick1, c1)
		return
	var last: int = (buf[buf.size() - 1] as Array)[0] as int
	var n: int = floori(float(tick1 - last) / float(FrontLog.INTERVAL_TICKS))
	if n <= 0:
		return
	var span: float = float(tick1 - tick0)
	for i: int in range(maxi(1, n - FrontLog.MAX_ENTRIES + 1), n + 1):
		var tk: int = last + i * FrontLog.INTERVAL_TICKS
		var w: float = clampf(float(tk - tick0) / span, 0.0, 1.0) if span > 0.0 else 1.0
		FrontLog.push(buf, tk, c0 + (c1 - c0) * w)

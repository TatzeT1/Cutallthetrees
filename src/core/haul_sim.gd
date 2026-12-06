class_name HaulSim
extends RefCounted
## Holzlogistik im Simulationskern (M5.8 B2, `docs/FORTSCHRITT.md` 6.1-6.3).
## Reine Logik ohne Nodes; [Simulation] ruft sie je Abschnitt auf. Zustand liegt im Spielstand
## (`state.progress.piles`), hier nur Konfiguration und Zwischenspeicher.
##
## Fluss je Abschnitt: Crew-Holz (Q Stämme, Wert V) -> Rückstand -> Abholer ([LogPiles.advance])
## -> Auszahlung Wert x Preis(jetzt); Hand-Stämme zum Wert x1 (ohne Händler-Aufschlag); Notabholung
## zu `rush_factor`. Ohne Abholer-Daten, oder mit unendlicher Kapazität ohne Rückstand und
## Hand-Polter, bucht [Simulation] das Einkommen unverändert (bitgleich zum Stand vor B2).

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


func _init(p_defs: Defs, p_eco: Economy) -> void:
	defs = p_defs
	eco = p_eco


## true, wenn die Abholer-Daten vorhanden sind (Block `progress.haulers`).
func hauling() -> bool:
	return defs.progress.haulers.enabled


## true, wenn die Offline-Rechnung in Abschnitten laufen muss (Abholer).
func tracks(_state: GameState) -> bool:
	return hauling()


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


## Wegstrecke (m) vom Basislager zur Rodungsfront bei [param felled] gefällten Statistik-Bäumen:
## Rodungsradius ([method Concession.front_radius]) mal `road_factor` (Straßen-Umweg). Wächst mit
## dem Fortschritt; im Abschnitt konstant (Wert am Anfang).
func front_distance(state: GameState, felled: float, h: DefsProgress.HaulersDef) -> float:
	return eco.concession(state).front_radius(felled) * h.road_factor


## Mittlere Wegstrecke (m) der Hand-Polter zum Händler (nach Stammzahl gewichtet).
func hand_distance(state: GameState) -> float:
	return state.progress.piles.hand_distance(defs.hand_logs.trader)


## Abnehmer, der jetzt Stämme nehmen kann, oder null (die Buchung bleibt bitgleich wie vor
## Paket D). Vorrang: Ersatz des Simulators, Röhre (Welt-Annahmen, sobald die Basis einen Schacht
## hat; Paket B3), dann die Annahmen des Werks (Altlast).
func intake(state: GameState) -> IntakeSink:
	var sk: IntakeSink = sink
	if sk == null and WorldIntakes.active(defs, state):
		sk = TubeSink.new(defs, state)
	if sk == null:
		sk = state.works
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
			ids = sk.intake_ids()
			if ids.is_empty() and state.works != null:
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
		# Rest = Rohverkauf (mit Röhre zum Bruchteil des Preises, sonst voller Preis).
		delivered *= (1.0 - taken) * sk.raw_factor()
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

class_name HandLogCommands
extends RefCounted
## Handholz-Befehle und -Regeln der Partie (M5.7 Holzwirtschaft Teil 2, [HandLogs]), ausgelagert
## aus [GameSession] wie [FactoryCommands]. Reine Logik ohne Nodes; Geld wird hier gutgeschrieben,
## die Ereignisse sendet die Partie ([method GameSession.apply]).
##
## Ablauf: Bis zum Abholservice zahlt ein Schlag nichts ([method deferred]); jeder von Hand
## gefällte Weltbaum legt einen Stamm am Stumpf ab ([method spawn]). Der Spieler hebt Stämme im
## Umkreis auf (`hand_pickup`; im Pick-up auf die Pritsche) und gibt sie in der Händlerzone ab
## (`hand_drop` mit `where` = trader), legt sie ab (ground) oder lädt sie auf den eigenen Pick-up
## um (truck). Mit Abholservice zahlt der Schlag sofort; liegende Stämme holen die Träger nach
## `service_linger_s` ([method service]).


## Wert eines Ä-Stamms ($): Konzernstatistik N mal Preis je Baum (beides zum Zeitpunkt der
## Abrechnung).
static func unit(eco: Economy, conc: Concession, state: GameState, m: Economy.Modifiers) -> float:
	return conc.factor(state.felled) * eco.price_per_tree(state, m)


## true, wenn ein Schlag mit [param eq] Ä (Weltbäumen) gerade nichts zahlt, weil sein Holz als
## Stamm zum Händler muss (Handholz an, kein Abholservice, keine Schneise).
static func deferred(defs: Defs, m: Economy.Modifiers, eq: float) -> bool:
	return defs.hand_logs.enabled and not m.log_service and eq < HandFelled.SWATH_MIN_TREES


## Tragfähigkeit der Trage mit den gekauften Stufen.
static func capacity(defs: Defs, m: Economy.Modifiers) -> int:
	return defs.hand_logs.capacity(m.carry_stage)


## Legt für jeden gefällten Baum einer Hand-Fällung einen Stamm ab: [param trees] =
## [ForestCells.TreeInfo], [param classes] = Klasse je Baum, [param paid] = der Schlag hat schon
## gezahlt (Abholservice). Gibt die Gutschrift des Überlaufs zurück (schon verbucht).
static func spawn(
	defs: Defs,
	conc: Concession,
	state: GameState,
	trees: Array,
	classes: PackedInt32Array,
	unit_value: float,
	paid: bool,
	has_service: bool
) -> float:
	if not defs.hand_logs.enabled:
		return 0.0
	var money: float = 0.0
	for i: int in mini(trees.size(), classes.size()):
		var t: ForestCells.TreeInfo = trees[i]
		var c: int = HandLogs.code(classes[i], paid)
		money += state.hand_logs.place(
			defs, conc, t.wx, t.wz, c, unit_value, has_service, state.sim_tick
		)
	credit(state, money)
	return money


## Abholservice zum aktuellen Takt (bzw. alles nach einer Offline-Pause). Gibt die Abrechnung
## zurück (schon verbucht) oder null, wenn nichts passiert ist.
static func service(
	defs: Defs, eco: Economy, conc: Concession, state: GameState, everything: bool
) -> HandLogs.Payout:
	if not defs.hand_logs.enabled or state.hand_logs.world.is_empty():
		return null
	var m: Economy.Modifiers = eco.modifiers(state)
	if not m.log_service:
		return null
	var pay: HandLogs.Payout = state.hand_logs.collect_due(
		defs, conc, state.sim_tick, unit(eco, conc, state, m), everything
	)
	if pay.count == 0:
		return null
	credit(state, pay.money)
	return pay


## Führt `hand_pickup` bzw. `hand_drop` für Spieler [param p] aus. Gibt "" bei Erfolg zurück,
## sonst den Grund; [param out] bekommt count, earned, carried, truck und what (für das Ereignis).
static func run(
	defs: Defs,
	eco: Economy,
	conc: Concession,
	state: GameState,
	type: String,
	cmd: Dictionary,
	p: PlayerState,
	out: Dictionary
) -> String:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	if not h.enabled:
		return CommandResult.NOT_POSSIBLE
	var m: Economy.Modifiers = eco.modifiers(state)
	var v: VehicleInstance = state.vehicle(p.vehicle)
	var in_truck: bool = v != null and h.truck_model != "" and v.model == h.truck_model
	if v != null and not in_truck:
		return CommandResult.NOT_POSSIBLE
	var why: String = ""
	var count: int = 0
	var money: float = 0.0
	var what: String = ""
	if type == GameCommand.HAND_PICKUP:
		what = "pickup"
		var got: PackedInt32Array
		if in_truck:
			got = state.hand_logs.take_near(
				v.x, v.z, h.truck_radius, h.truck_bed - p.truck_logs.size()
			)
			p.truck_logs = p.truck_logs + got
		else:
			got = state.hand_logs.take_near(
				p.x, p.z, h.pickup_radius, capacity(defs, m) - p.logs.size()
			)
			p.logs = p.logs + got
		count = got.size()
		why = "" if count > 0 else HandLogs.NOTHING
	else:
		var u: float = unit(eco, conc, state, m)
		var where: String = GameCommand.arg_str(cmd, "where")
		what = "sell" if where == HandLogs.WHERE_TRADER else where
		match where:
			HandLogs.WHERE_TRADER:
				var pay: HandLogs.Payout = _sell(defs, conc, state, p, v if in_truck else null, u)
				if pay == null:
					why = HandLogs.TOO_FAR
				else:
					count = pay.count
					money = pay.money
					why = "" if count > 0 else HandLogs.NOTHING
			HandLogs.WHERE_GROUND:
				var codes: PackedInt32Array = p.truck_logs if in_truck else p.logs
				count = codes.size()
				var at: Vector2 = Vector2(v.x, v.z) if in_truck else Vector2(p.x, p.z)
				money = state.hand_logs.put_down(
					defs, conc, at.x, at.y, codes, u, m.log_service, state.sim_tick
				)
				if in_truck:
					p.truck_logs = PackedInt32Array()
				else:
					p.logs = PackedInt32Array()
				why = "" if count > 0 else HandLogs.NOTHING
			HandLogs.WHERE_TRUCK:
				var before: int = p.truck_logs.size()
				why = _load_truck(defs, state, p, in_truck)
				count = p.truck_logs.size() - before
	if why != "":
		return why
	credit(state, money)
	out["what"] = what
	out["count"] = count
	out["earned"] = money
	out["carried"] = p.logs.size()
	out["truck"] = p.truck_logs.size()
	return ""


## Bucht [param money] als Einnahme.
static func credit(state: GameState, money: float) -> void:
	if money > 0.0:
		state.capital += money
		state.total_earned += money


## Verkauf in der Händlerzone: Trage, wenn der Spieler (bzw. sein Pick-up, in dem er sitzt) in der
## Zone steht, dazu die Pritsche des eigenen Pick-ups, wenn er in der Zone parkt. null, wenn
## nichts davon in Reichweite ist.
static func _sell(
	defs: Defs, conc: Concession, state: GameState, p: PlayerState, seat: VehicleInstance, u: float
) -> HandLogs.Payout:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	var codes: PackedInt32Array = []
	var near: bool = false
	var at: Vector2 = Vector2(seat.x, seat.z) if seat != null else Vector2(p.x, p.z)
	var reach: float = h.trader_radius + HandLogs.SLACK_M
	if seat != null:
		reach += h.truck_radius
	if at.distance_to(h.trader) <= reach:
		near = true
		codes.append_array(p.logs)
		p.logs = PackedInt32Array()
	var truck: VehicleInstance = seat
	if truck == null and h.truck_model != "" and state.fleet_owned.has(h.truck_model):
		truck = Fleet.instance_of(state, p.id, h.truck_model)
	var truck_reach: float = h.trader_radius + h.truck_radius + HandLogs.SLACK_M
	if truck != null and Vector2(truck.x, truck.z).distance_to(h.trader) <= truck_reach:
		near = true
		codes.append_array(p.truck_logs)
		p.truck_logs = PackedInt32Array()
	if not near:
		return null
	return state.hand_logs.sell(defs, conc, codes, u)


## Trage auf die Pritsche des eigenen, geparkten Pick-ups umladen (so viel Platz ist).
static func _load_truck(defs: Defs, state: GameState, p: PlayerState, in_truck: bool) -> String:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	if in_truck or h.truck_model == "" or not state.fleet_owned.has(h.truck_model):
		return HandLogs.NO_TRUCK
	var truck: VehicleInstance = Fleet.instance_of(state, p.id, h.truck_model)
	if truck == null:
		return HandLogs.NO_TRUCK
	var reach: float = h.truck_radius + HandLogs.SLACK_M
	if Vector2(truck.x, truck.z).distance_to(Vector2(p.x, p.z)) > reach:
		return HandLogs.TOO_FAR
	var room: int = h.truck_bed - p.truck_logs.size()
	var n: int = mini(room, p.logs.size())
	if n <= 0:
		return HandLogs.NOTHING
	p.truck_logs = p.truck_logs + p.logs.slice(0, n)
	p.logs = p.logs.slice(n)
	return ""

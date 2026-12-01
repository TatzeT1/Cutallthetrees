class_name HandLogCommands
extends RefCounted
## Handholz-Regeln der Partie (M5.7 Holzwirtschaft Teil 2, [HandLogs]; M5.8 B2: Polter), ausgelagert
## aus [GameSession] wie [FactoryCommands]. Reine Logik ohne Nodes; Geld wird hier gutgeschrieben,
## die Ereignisse sendet die Partie ([method GameSession.apply]).
##
## Ablauf: Ein von Hand oder vom Fahrzeug gefällter Weltbaum (ohne Schneise) zahlt nichts
## ([method deferred]), sondern legt einen Stamm in einen Hand-Polter ([method spawn],
## [LogPiles]); die Abholer holen ihn dort ab (Simulationskern). Der Spieler nimmt Stämme mit
## `pile_take` aus einem Polter auf (im Pick-up auf die Pritsche), legt sie mit `pile_put` ab
## ([LogCommands]) und verkauft sie in der Händlerzone (`hand_drop` mit `where` = trader) oder lädt
## sie auf den eigenen Pick-up um (truck). Den Abholservice und die losen Stämme der Welt gibt es
## nicht mehr.


## Wert eines Ä-Stamms ($): Konzernstatistik N mal Preis je Baum (beides zum Zeitpunkt der
## Abrechnung).
static func unit(eco: Economy, conc: Concession, state: GameState, m: Economy.Modifiers) -> float:
	return conc.factor(state.felled) * eco.price_per_tree(state, m)


## true, wenn ein Schlag mit [param eq] Ä (Weltbäumen) gerade nichts zahlt, weil sein Holz als
## Stamm in einen Hand-Polter geht (Handholz und Polter an, keine Schneise); bezahlt wird erst
## bei der Abholung bzw. beim Händler.
static func deferred(defs: Defs, eq: float) -> bool:
	return (
		defs.hand_logs.enabled and defs.progress.haulers.enabled and eq < HandFelled.SWATH_MIN_TREES
	)


## Tragfähigkeit der Trage mit den gekauften Stufen; mit Spieler [param p] zusätzlich sein
## Charakter (Kraft je 5 Stufen +1, Tragetechnik, M5.8 `docs/FORTSCHRITT.md` 3.1, 4.3).
static func capacity(
	defs: Defs, m: Economy.Modifiers, state: GameState = null, p: PlayerState = null
) -> int:
	var base: int = defs.hand_logs.capacity(m.carry_stage)
	if p == null or state == null or not defs.progress.enabled:
		return base
	var bonus: int = Character.carry_bonus(defs, p, Character.base_mods(defs, state, p))
	return clampi(base + bonus, 0, DefsFactory.MAX_CARRY)


## Legt für jeden gefällten Baum einer Hand-Fällung einen Stamm in einen Hand-Polter
## ([LogPiles.add_hand_log], Art `hand`) und merkt die Fällung für die Verrottung
## ([FrontLog.push_hand]): [param trees] = [ForestCells.TreeInfo], [param classes] = Klasse je
## Baum. Gibt die Zahl der Stämme zurück.
static func spawn(defs: Defs, state: GameState, trees: Array, classes: PackedInt32Array) -> int:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	if not defs.hand_logs.enabled or not h.enabled:
		return 0
	var piles: LogPiles = state.progress.piles
	var n: int = mini(trees.size(), classes.size())
	for i: int in n:
		var t: ForestCells.TreeInfo = trees[i]
		var code: int = HandLogs.code(classes[i], false)
		var x_cm: int = HandLogs.to_cm(t.wx)
		var z_cm: int = HandLogs.to_cm(t.wz)
		piles.add_hand_log(code, x_cm, z_cm, LogPiles.ART_HAND, state.sim_tick, h)
		FrontLog.push_hand(state.progress.rot_hand, LogCommands.rot_key(t.gx, t.gz), state.sim_tick)
	return n


## Führt `hand_drop` (Verkauf beim Händler bzw. Umladen auf die Pritsche) für Spieler [param p]
## aus. Gibt "" bei Erfolg zurück, sonst den Grund; [param out] bekommt count, earned, carried,
## truck und what (für das Ereignis).
static func run(
	defs: Defs,
	eco: Economy,
	conc: Concession,
	state: GameState,
	_type: String,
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
	var where: String = GameCommand.arg_str(cmd, "where")
	var what: String = "sell" if where == HandLogs.WHERE_TRADER else where
	match where:
		HandLogs.WHERE_TRADER:
			var carried_before: int = p.logs.size()
			var pay: HandLogs.Payout = _sell(
				defs, conc, state, p, v if in_truck else null, unit(eco, conc, state, m), m
			)
			if pay == null:
				why = HandLogs.TOO_FAR
			else:
				count = pay.count
				money = pay.money
				out["from_carry"] = carried_before - p.logs.size()
				out["from_truck"] = count - (carried_before - p.logs.size())
				why = "" if count > 0 else HandLogs.NOTHING
		HandLogs.WHERE_TRUCK:
			var before: int = p.truck_logs.size()
			why = _load_truck(defs, state, p, in_truck)
			count = p.truck_logs.size() - before
		_:
			why = CommandResult.NOT_POSSIBLE
	if why != "":
		return why
	credit(state, money)
	out["what"] = what
	out["count"] = count
	out["earned"] = money
	out["carried"] = p.logs.size()
	out["truck"] = p.truck_logs.size()
	return ""


## Befehl, den die Welt für Spieler [param p] ohne Tastendruck schickt, oder ein leeres
## Dictionary. Seit Playtest-Runde 2 (Paket A, User-Feedback 2026-11-30: „Stämme verschwinden
## einfach aus der Trage“) verkauft und verlädt die Automatik nichts mehr; das geht nur mit der
## Taste E und sichtbarer Übergabe ([Interaction]). Übrig bleiben:
## - im eigenen Pick-up neben einem Polter und mit Platz auf der Pritsche: aufladen
##   (Aufladen im Vorbeifahren gehört zum Fahrzeug),
## - zu Fuß neben einem Polter mit Platz auf der Trage: aufheben, aber nur mit der Einstellung
##   „Automatisch aufheben“ ([param walk_pickup], Standard aus; wird mit M5.10 ein Skill).
## Die Abstände sind etwas enger als die Prüfung im Befehl, damit kein Befehl scheitert.
## [param blocked] = Ort, an dem der Spieler gerade mit der Taste abgelegt hat ([method drop_hold]):
## Dort hebt die Automatik nichts auf, bis er sich entfernt hat (sonst wäre Ablegen wirkungslos).
static func auto_command(
	defs: Defs,
	eco: Economy,
	state: GameState,
	p: PlayerState,
	blocked: Vector2 = Vector2.INF,
	walk_pickup: bool = false
) -> Dictionary:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	if not h.enabled or p == null:
		return {}
	var v: VehicleInstance = state.vehicle(p.vehicle)
	var in_truck: bool = v != null and h.truck_model != "" and v.model == h.truck_model
	if v != null and not in_truck:
		return {}
	var at: Vector2 = Vector2(v.x, v.z) if in_truck else Vector2(p.x, p.z)
	var piles: LogPiles = state.progress.piles
	if in_truck:
		if (
			p.truck_logs.size() < h.truck_bed
			and LogCommands.nearest_pile(piles, at, h.truck_radius) >= 0
		):
			return GameCommand.pile_take()
		return {}
	if not walk_pickup:
		return {}
	var m: Economy.Modifiers = eco.modifiers(state)
	var room: bool = (
		p.logs.size() < capacity(defs, m, state, p) and not drop_hold(defs, at, blocked)
	)
	if room and LogCommands.nearest_pile(piles, at, LogCommands.pile_reach(defs)) >= 0:
		return GameCommand.pile_take()
	return {}


## Befehl der Taste „Stämme“ (G) zu Fuß: mit Stämmen auf der Trage ablegen (in einen Polter),
## sonst aufheben. Leer, wenn nichts zu tun ist.
static func key_command(defs: Defs, eco: Economy, state: GameState, p: PlayerState) -> Dictionary:
	if not defs.hand_logs.enabled or p == null or p.vehicle != "":
		return {}
	if not p.logs.is_empty():
		return GameCommand.pile_put()
	var m: Economy.Modifiers = eco.modifiers(state)
	var at: Vector2 = Vector2(p.x, p.z)
	if (
		capacity(defs, m, state, p) > 0
		and LogCommands.nearest_pile(state.progress.piles, at, LogCommands.pile_reach(defs)) >= 0
	):
		return GameCommand.pile_take()
	return {}


## true, solange [param at] noch im Umkreis des Ablege-Orts [param blocked] liegt (Aufnahme-Radius
## plus Spielraum); danach darf die Automatik dort wieder aufheben.
static func drop_hold(defs: Defs, at: Vector2, blocked: Vector2) -> bool:
	if not blocked.is_finite():
		return false
	return at.distance_to(blocked) <= LogCommands.pile_reach(defs) + HandLogs.SLACK_M


## Ä einer Kerbe, die ein Schlag ohne Stamm verfallen lässt: Kerbe vorher [param n0] plus Schlag
## [param eq], abzüglich der gefallenen Bäume und der verbliebenen Kerbe (Zielwechsel setzt die
## alte Kerbe zurück, nach einer Fällung wird der Rest auf unter einen Baum gekappt).
static func lost_notch(n0: float, eq: float, strike: HandFelled.Strike, p: PlayerState) -> float:
	var kept: float = p.notch
	for w: float in strike.weights:
		kept += w
	var lost: float = n0 + eq - kept
	return lost if lost > 1e-9 else 0.0


## Bucht [param money] als Einnahme.
static func credit(state: GameState, money: float) -> void:
	if money > 0.0:
		state.capital += money
		state.total_earned += money


## Was ein Verkauf beim Händler jetzt brächte (ohne etwas zu ändern): Zahl der Stämme und Erlös
## wie [method run] mit `where` = trader; null, wenn weder Spieler noch eigener Pick-up in der
## Zone stehen (Tasten-Hinweis „E – Stämme verkaufen (3 × … $)“, [Interaction]).
static func sale_preview(
	defs: Defs, eco: Economy, conc: Concession, state: GameState, p: PlayerState
) -> HandLogs.Payout:
	if not defs.hand_logs.enabled or p == null:
		return null
	var v: VehicleInstance = state.vehicle(p.vehicle)
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	var in_truck: bool = v != null and h.truck_model != "" and v.model == h.truck_model
	if v != null and not in_truck:
		return null
	var probe: PlayerState = PlayerState.new()
	probe.id = p.id
	probe.x = p.x
	probe.z = p.z
	probe.logs = p.logs.duplicate()
	probe.truck_logs = p.truck_logs.duplicate()
	var near: Array[bool] = [false]
	var codes: PackedInt32Array = _sale_codes(defs, state, probe, v if in_truck else null, near)
	if not near[0]:
		return null
	var pay: HandLogs.Payout = HandLogs.Payout.new()
	pay.count = codes.size()
	var m: Economy.Modifiers = eco.modifiers(state)
	var u: float = unit(eco, conc, state, m)
	pay.money = HandLogs.value_of(conc, codes, u, h.hand_delivery_mult * m.haul.trader_mult)
	return pay


## Verkauf in der Händlerzone: Trage, wenn der Spieler (bzw. sein Pick-up, in dem er sitzt) in der
## Zone steht, dazu die Pritsche des eigenen Pick-ups, wenn er in der Zone parkt. null, wenn
## nichts davon in Reichweite ist.
static func _sell(
	defs: Defs,
	conc: Concession,
	state: GameState,
	p: PlayerState,
	seat: VehicleInstance,
	u: float,
	m: Economy.Modifiers
) -> HandLogs.Payout:
	var near: Array[bool] = [false]
	var codes: PackedInt32Array = _sale_codes(defs, state, p, seat, near)
	if not near[0]:
		return null
	return state.hand_logs.sell(defs, conc, codes, u, m.haul.trader_mult)


## Codes, die ein Verkauf abnimmt (Trage bzw. Pritsche werden dabei geleert); [param near] bekommt
## true, wenn Spieler oder Pick-up in der Zone stehen.
static func _sale_codes(
	defs: Defs, state: GameState, p: PlayerState, seat: VehicleInstance, near: Array[bool]
) -> PackedInt32Array:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	var codes: PackedInt32Array = []
	var at: Vector2 = Vector2(seat.x, seat.z) if seat != null else Vector2(p.x, p.z)
	var reach: float = h.trader_radius + HandLogs.SLACK_M
	if seat != null:
		reach += h.truck_radius
	if at.distance_to(h.trader) <= reach:
		near[0] = true
		codes.append_array(p.logs)
		p.logs = PackedInt32Array()
	var truck: VehicleInstance = seat
	if truck == null and h.truck_model != "" and state.fleet_owned.has(h.truck_model):
		truck = Fleet.instance_of(state, p.id, h.truck_model)
	var truck_reach: float = h.trader_radius + h.truck_radius + HandLogs.SLACK_M
	if truck != null and Vector2(truck.x, truck.z).distance_to(h.trader) <= truck_reach:
		near[0] = true
		codes.append_array(p.truck_logs)
		p.truck_logs = PackedInt32Array()
	return codes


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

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

## Taste E auf einen Stamm (Playtest-Runde 2, Paket A): so weit (m) um den angeschauten Punkt
## wird der Stamm gesucht.
const AIM_RADIUS: float = 0.75


## Wert eines Ä-Stamms ($): Konzernstatistik N mal Preis je Baum (beides zum Zeitpunkt der
## Abrechnung).
static func unit(eco: Economy, conc: Concession, state: GameState, m: Economy.Modifiers) -> float:
	return conc.factor(state.felled) * eco.price_per_tree(state, m)


## true, wenn ein Schlag mit [param eq] Ä (Weltbäumen) gerade nichts zahlt, weil sein Holz als
## Stamm zum Händler muss (Handholz an, kein Abholservice, keine Schneise).
static func deferred(defs: Defs, m: Economy.Modifiers, eq: float) -> bool:
	return defs.hand_logs.enabled and not m.log_service and eq < HandFelled.SWATH_MIN_TREES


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
		var limit: int = GameCommand.arg_int(cmd, "n", 0)
		if in_truck:
			var room_t: int = h.truck_bed - p.truck_logs.size()
			got = state.hand_logs.take_near(
				v.x, v.z, h.truck_radius, mini(room_t, limit) if limit > 0 else room_t
			)
			p.truck_logs = p.truck_logs + got
		else:
			var room: int = capacity(defs, m, state, p) - p.logs.size()
			if limit > 0:
				room = mini(room, limit)
			var aimed: Vector2 = _aimed(cmd)
			if not aimed.is_finite():
				got = state.hand_logs.take_near(p.x, p.z, h.pickup_radius, room)
			elif aimed.distance_to(Vector2(p.x, p.z)) <= h.pickup_radius + HandLogs.SLACK_M:
				# Der angeschaute Stamm (Taste E): der nächste am Blickpunkt, aber nur in
				# Reichweite des Spielers (nicht Blickpunkt-Reichweite plus Zielradius).
				var me: Vector2 = Vector2(p.x, p.z)
				got = state.hand_logs.take_near(
					aimed.x, aimed.y, AIM_RADIUS, room, me, h.pickup_radius
				)
				if (
					got.is_empty()
					and state.hand_logs.nearest_pos(aimed.x, aimed.y, AIM_RADIUS).is_finite()
				):
					why = HandLogs.TOO_FAR
			else:
				why = HandLogs.TOO_FAR
			p.logs = p.logs + got
		count = got.size()
		if why == "":
			why = "" if count > 0 else HandLogs.NOTHING
	else:
		var u: float = unit(eco, conc, state, m)
		var where: String = GameCommand.arg_str(cmd, "where")
		what = "sell" if where == HandLogs.WHERE_TRADER else where
		match where:
			HandLogs.WHERE_TRADER:
				var carried_before: int = p.logs.size()
				var pay: HandLogs.Payout = _sell(defs, conc, state, p, v if in_truck else null, u)
				if pay == null:
					why = HandLogs.TOO_FAR
				else:
					count = pay.count
					money = pay.money
					out["from_carry"] = carried_before - p.logs.size()
					out["from_truck"] = count - (carried_before - p.logs.size())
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


## Befehl, den die Welt für Spieler [param p] ohne Tastendruck schickt, oder ein leeres
## Dictionary. Seit Playtest-Runde 2 (Paket A, User-Feedback 2026-11-30: „Stämme verschwinden
## einfach aus der Trage“) verkauft und verlädt die Automatik nichts mehr; das geht nur mit der
## Taste E und sichtbarer Übergabe ([Interaction]). Übrig bleiben:
## - im eigenen Pick-up neben liegenden Stämmen und mit Platz auf der Pritsche: aufladen
##   (Aufladen im Vorbeifahren gehört zum Fahrzeug),
## - zu Fuß neben liegenden Stämmen mit Platz auf der Trage: aufheben, aber nur mit der
##   Einstellung „Automatisch aufheben“ ([param walk_pickup], Standard aus) und nur bis zum
##   Abholservice (danach ist Tragen freiwillig und läuft über die Taste).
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
	if in_truck:
		if (
			p.truck_logs.size() < h.truck_bed
			and state.hand_logs.has_near(at.x, at.y, h.truck_radius)
		):
			return GameCommand.hand_pickup()
		return {}
	if not walk_pickup:
		return {}
	var m: Economy.Modifiers = eco.modifiers(state)
	var room: bool = (
		p.logs.size() < capacity(defs, m, state, p) and not drop_hold(defs, at, blocked)
	)
	if room and not m.log_service and state.hand_logs.has_near(at.x, at.y, h.pickup_radius):
		return GameCommand.hand_pickup()
	return {}


## Befehl der Taste „Stämme“ (G) zu Fuß: mit Stämmen auf der Trage ablegen, sonst aufheben
## (auch nach dem Abholservice, für den Aufschlag beim Händler). Leer, wenn nichts zu tun ist.
static func key_command(defs: Defs, eco: Economy, state: GameState, p: PlayerState) -> Dictionary:
	if not defs.hand_logs.enabled or p == null or p.vehicle != "":
		return {}
	if not p.logs.is_empty():
		return GameCommand.hand_drop(HandLogs.WHERE_GROUND)
	var m: Economy.Modifiers = eco.modifiers(state)
	if (
		capacity(defs, m, state, p) > 0
		and state.hand_logs.has_near(p.x, p.z, defs.hand_logs.pickup_radius)
	):
		return GameCommand.hand_pickup()
	return {}


## true, solange [param at] noch im Umkreis des Ablege-Orts [param blocked] liegt (Aufnahme-Radius
## plus Spielraum); danach darf die Automatik dort wieder aufheben.
static func drop_hold(defs: Defs, at: Vector2, blocked: Vector2) -> bool:
	if not blocked.is_finite():
		return false
	return at.distance_to(blocked) <= defs.hand_logs.pickup_radius + HandLogs.SLACK_M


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
	var u: float = unit(eco, conc, state, eco.modifiers(state))
	pay.money = HandLogs.value_of(conc, codes, u, h.hand_delivery_mult)
	return pay


## Angeschauter Stamm aus dem Befehl (Weltmeter) oder INF.
static func _aimed(cmd: Dictionary) -> Vector2:
	var a: Dictionary = cmd.get("args", {})
	if not (a.has("x") and a.has("z")):
		return Vector2.INF
	return Vector2(GameCommand.arg_coord(cmd, "x"), GameCommand.arg_coord(cmd, "z"))


## Verkauf in der Händlerzone: Trage, wenn der Spieler (bzw. sein Pick-up, in dem er sitzt) in der
## Zone steht, dazu die Pritsche des eigenen Pick-ups, wenn er in der Zone parkt. null, wenn
## nichts davon in Reichweite ist.
static func _sell(
	defs: Defs, conc: Concession, state: GameState, p: PlayerState, seat: VehicleInstance, u: float
) -> HandLogs.Payout:
	var near: Array[bool] = [false]
	var codes: PackedInt32Array = _sale_codes(defs, state, p, seat, near)
	if not near[0]:
		return null
	return state.hand_logs.sell(defs, conc, codes, u)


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

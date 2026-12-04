class_name SessionFactory
extends RefCounted
## Das Werk in der laufenden Partie (M5.9 Paket D): Werks-Befehle, der 10-Hz-Takt der Item-
## Simulation und die Buchung der Erlöse. Ausgelagert aus [GameSession] (Dateigrenze); die alten
## Teile des Werks F2 (`Factory`, Interim-Ausbau) stehen unverändert mit hier, solange der alte
## Pfad lauffähig bleibt ([method Factory.enabled]).
##
## Takt: [method tick] rechnet je Aufruf höchstens [constant MAX_TICKS] Takte (60 s Echtzeit, wie
## [constant GameSession.MAX_CATCHUP_S]); was darüber hinausgeht (Debug-Zeitraffer), steht das Werk
## kurz still. Offline läuft das Werk nie (Abschnitt 5.6, W12): die Abholer liefern dann weiter an
## die Annahmen ([HaulSim]), bis sie voll sind, der Rest geht an den Händler. Alles ganzzahlig bis
## auf die Geldbeträge; keine Zustände außerhalb des Spielstands (Speichern und Laden mitten im
## Lauf ändert den Digest nicht).
##
## Ereignisse: `sale` (Erlös, einmal je [method tick]-Aufruf), `jam`, `no_power` und alle 30 s
## `spill`/`flare` je Maschine (jeweils mit Ticker-Meldung, [NewsTicker]).

## Höchste Zahl Werks-Takte je Aufruf.
const MAX_TICKS: int = 600
## Spill/Flare melden sich nur in jedem n-ten Takt (30 s).
const NOTICE_EVERY_TICKS: int = 300
## Ereignis „Bestandsbereinigung“: Inhalt abgerissener Teile, der in kein Lager passte.
const WRITEOFF: String = "writeoff"
## Alarm-Arten der Item-Simulation, die als Ereignis weitergehen.
const ALERTS: PackedStringArray = ["jam", "no_power", "spill", "flare"]
## Meldung „+n Stämme“ an der Annahme (Ereignis `hand_logs`, `what`): ab so vielen Stämmen.
const INTAKE_FED: String = "intake_fed"
const FEED_REPORT_MIN: int = 5
## Meldung „+X für N Teile“ einer Verkaufsstelle: Name des Ereignisses und Mindestabstand (s).
const SALE_POINT: String = "sale_point"
const SALE_REPORT_S: float = 3.0
## Schiffs-Ereignisse (M5.11 Teil 1): angelegt und abgelegt (Ticker, kein Erlös).
const SHIP_EVENTS: PackedStringArray = ["ship_docked", "ship_left"]


## Wendet den Werks-Befehl an ([method GameSession.apply]); gibt Ereignisse als [Typ, Nutzlast].
static func command(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, r: CommandResult
) -> Array[Array]:
	var out: Array[Array] = []
	if s.is_finished():
		r.reason = CommandResult.FINISHED
		return out
	if Factory.f3(s.defs):
		var why: String = FactoryCommands3.run(s, type, cmd, p, r.data)
		r.ok = why == ""
		r.reason = why
		if r.ok:
			var rev: int = s.state.works.revision if s.state.works != null else 0
			out.append([GameEvent.FACTORY, {"player": p.id, "what": type, "revision": rev}])
			var lost: int = r.data.get("written_off", 0) as int
			if lost > 0:
				out.append([GameEvent.FACTORY, {"what": WRITEOFF, "qty": lost}])
		return out
	var old: String = FactoryCommands.run(s.defs, s.state, type, cmd, r.data)
	r.ok = old == FactoryLayout.OK
	r.reason = "" if r.ok else old
	if r.ok:
		out.append(legacy_changed(s, p.id, type))
	return out


# --- Takt --------------------------------------------------------------------------------------


## [param ticks] Takte der Item-Simulation (live); bucht die Erlöse und gibt Ereignisse zurück.
static func tick(s: GameSession, ticks: int) -> Array[Array]:
	var out: Array[Array] = []
	var w: FactoryWorks = s.state.works
	if w == null or w.is_empty() or s.mirror or s.is_finished() or ticks <= 0:
		return out
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	w.money_mult = FactoryWorks.money_per_unit(s.defs, s.eco.modifiers(s.state).price_mult)
	w.dispatch_pm = StaffEffects.dispatch_map(s.defs, s.state)
	var earned: float = 0.0
	var sold: int = 0
	for _i: int in mini(ticks, MAX_TICKS):
		out.append_array(Incidents.step(s.defs, s.state))
		for e: Dictionary in w.sim.tick():
			var kind: String = e["type"]
			if kind == "sale":
				var q: int = e["qty"]
				var good: String = e["good"]
				var tag: int = e["tag"]
				var market: String = e["market"]
				sold += q
				var value: float = (
					FactoryLogistics.market_value(fd, good, tag, market) * float(q) * w.money_mult
				)
				earned += value
				w.note_sale(e["part"] as int, q, value)
			elif ALERTS.has(kind) and _noticed(kind, e):
				(
					out
					. append(
						[
							GameEvent.FACTORY,
							{"what": kind, "part": e["part"], "good": e["good"], "qty": e["qty"]},
						]
					)
				)
		var phase: int = w.ship.phase
		w.step_vans()
		var ev: String = _ship_event(phase, w.ship)
		if ev != "":
			out.append(
				[GameEvent.FACTORY, {"what": ev, "part": 0, "good": "", "qty": w.ship.loaded}]
			)
	# Lieferungen der Abholer an die Annahmen: eine Meldung je Annahme, sobald mindestens 5 Stämme
	# zusammengekommen sind (der Zulauf ist sonst unsichtbar).
	var fed: Dictionary[int, int] = w.take_unreported(FEED_REPORT_MIN)
	for id: int in fed:
		out.append([GameEvent.HAND_LOGS, {"what": INTAKE_FED, "part": id, "count": fed[id]}])
	var sales: Dictionary[int, Vector2] = w.take_sales_unreported(
		roundi(SALE_REPORT_S * float(fd.tick_hz))
	)
	for id2: int in sales:
		var v: Vector2 = sales[id2]
		out.append(
			[
				GameEvent.HAND_LOGS,
				{"what": SALE_POINT, "part": id2, "count": roundi(v.x), "earned": v.y}
			]
		)
	earned += w.paid
	w.paid = 0.0
	if earned > 0.0:
		s.state.capital += earned
		s.state.total_earned += earned
		out.append([GameEvent.FACTORY, {"what": "sale", "earned": earned, "qty": sold}])
	return out


## Schiffs-Ereignis aus dem Phasenwechsel ([param before] → Phase von [param ship]) oder "".
static func _ship_event(before: int, ship: FactoryHarbor.Ship) -> String:
	if before == ship.phase:
		return ""
	if ship.phase == FactoryHarbor.LOADING:
		return "ship_docked"
	if before == FactoryHarbor.DEPARTING and ship.phase == FactoryHarbor.AWAY:
		return "ship_left"
	return ""


## Meldet die Alarm-Art: Stau und Stromausfall immer (einmal je Ausfall), Reststoff und Fackel nur
## im 30-s-Raster.
static func _noticed(kind: String, e: Dictionary) -> bool:
	if kind == "jam" or kind == "no_power":
		return true
	return (e["tick"] as int) % NOTICE_EVERY_TICKS == 0


## Nach dem Laden: Wege der Lkw-Routen neu berechnen (sie stehen nicht im Spielstand).
static func attach(s: GameSession) -> void:
	var w: FactoryWorks = s.state.works
	if w == null:
		return
	var ids: Array = w.route_market.keys()
	ids.sort()
	for id: int in ids:
		var part: FactoryMap.Part = w.map.part(id)
		if part != null:
			w.set_path(id, FactoryLand.route(s.defs, part, w.route_market[id], s.state.world_seed))


# --- Altes Werk (F2) ---------------------------------------------------------------------------


## Nach einer Werksänderung (F2): Fluss neu, Schichtmeldung, Ereignis.
static func legacy_changed(s: GameSession, pid: String, what: String) -> Array:
	Factory.refresh(s.defs, s.state)
	s.eco.factory_latch(s.state)
	return [GameEvent.FACTORY, {"player": pid, "what": what, "revision": s.state.factory.revision}]


## Interim-Ausbau (F2, bis zur Umstellung auf F3): setzt das fällige Musterwerk als normalen
## Befehl des Hosts (kostet Geld wie gebaut; Ereignis FACTORY). Nur live.
static func interim_build(s: GameSession) -> CommandResult:
	if s.mirror or s.is_finished():
		return null
	var id: String = Factory.interim_target(s.defs, s.state)
	if id == "":
		return null
	var cmd: Dictionary = GameCommand.factory_blueprint(id)
	cmd["player"] = s.state.host_player
	return s._execute(cmd)


## Takt des Interim-Ausbaus (F2): steht im Spielstand (`factory.interim_s`).
static func legacy_tick(s: GameSession, ticks: int) -> void:
	if ticks <= 0 or not Factory.enabled(s.defs):
		return
	s.state.factory.interim_left_s -= ticks * Simulation.TICK_DT
	if s.state.factory.interim_left_s <= 1e-9:
		s.state.factory.interim_left_s = s.defs.factory.latch_s
		interim_build(s)

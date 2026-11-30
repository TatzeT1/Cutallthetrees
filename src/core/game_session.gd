class_name GameSession
extends RefCounted
## Laufende Partie (Plan 3.2): Spielstand + Simulation + fester 10-Hz-Takt + Autosave-Uhr.
## Reine Logik ohne Nodes. Der Autoload GameManager misst die echte Zeit und reicht sie
## über [method advance] herein; diese Klasse liest nie selbst eine Uhr.
##
## Takt: Echtzeit sammelt sich in einem Akkumulator; pro [method advance] werden alle
## vollen 0,1-s-Schritte auf einmal simuliert ([method Simulation.tick] ist für jedes dt
## exakt, ein tick(n · 0,1) entspricht n × tick(0,1)). Liegt zwischen zwei Aufrufen mehr
## als [constant MAX_CATCHUP_S] (Ruhezustand, angehaltener Prozess, Debugger-Halt), läuft
## nur diese Spanne live; der Überhang wird sofort über die Offline-Regel abgerechnet
## ([method Simulation.integrate_offline], 2 h / 50 %), Ergebnis in [member AdvanceResult.offline].
## Weil die Monotonuhr im Ruhezustand je nach System stehen bleibt, reicht der Aufrufer
## zusätzlich den Sprung der Wanduhr herein; maßgeblich ist der größere Wert.
##
## Koop-Fundament (M5.6, `docs/MULTIPLAYER.md` Abschnitt 2): Jede Spieleraktion ist ein
## JSON-tauglicher Befehl ([GameCommand]) und läuft über [method apply]; Ergebnis ist ein
## [CommandResult]. Was passiert ist (Wahrzeichen, Quartal, Widerstand, Finale, Kauf, Schlag,
## Ende …), meldet die Partie als Ereignisliste ([GameEvent]) mit ganzzahligem Takt
## ([member GameState.sim_tick]) und laufender Nummer; [method advance] und [method apply]
## liefern die neuen Ereignisse mit, [method take_events] holt liegengebliebene ab. Eine
## Spiegel-Partie ([member mirror], Koop-Client ab M6.5) erzeugt keine Ereignisse und wendet
## keine Befehle an; sie bekommt Ereignisse über [method receive_events].
## Der Ereignis-Zufall ist der Generator im Spielstand ([member GameState.rng]).
##
## Start: Ohne Spielstand beginnt ein neues Spiel. Mit Spielstand wird die Abwesenheit seit
## dem letzten Speichern per [method Simulation.apply_offline] nachgerechnet (2 h / 50 %);
## das Ergebnis steht in [member offline] für den Dialog „Während du weg warst“.

## Autosave-Abstand in Sekunden Echtzeit (Plan 3.3).
const AUTOSAVE_INTERVAL_S: float = 30.0
## Höchstens so viel Echtzeit wird pro Aufruf von [method advance] nachgeholt.
const MAX_CATCHUP_S: float = 60.0
## Abwesenheit, ab der der Dialog „Während du weg warst“ erscheinen soll.
const OFFLINE_DIALOG_MIN_S: float = 60.0
## Größter Debug-Zeitraffer.
const MAX_SIM_SCALE: float = 1000.0
## Schlag-Reichweite im Core (m, waagerecht von der gemeldeten Position zur Stammmitte): zu
## Fuß großzügig über der Werkzeug-Reichweite (Stammradius bis ~1,5 m bei Urwaldriesen, ein
## Takt Verzug der Körpermeldung beim Sprinten); im Fahrzeug kommen Werkzeug-Reichweite,
## Gipfelhöhe und der Suchkreis der Flächenwerkzeuge dazu.
const STRIKE_RANGE_FOOT: float = 8.0
const STRIKE_AREA_SEARCH: float = 16.0
## Umweltprüfer: Abstand vor dem Bezugsspieler (m) und größte Abweichung vom Blick (rad).
const INSPECTOR_DISTANCE: float = 11.0
const INSPECTOR_SPREAD: float = 0.35
## Ticker-Meldung beim Umzug des Feldbüros.
const OFFICE_TICKER_KEY: String = "TICKER_FIELD_OFFICE_MOVED"
## Ticker der Forstwirtschaft (kompakte Welt, M5.5b Teil 3): Nachwuchs, Folge-, letzte Rotation.
const FORESTRY_TICKER: String = "TICKER_FORESTRY_%d"

var defs: Defs
var sim: Simulation
var eco: Economy
var state: GameState
## Shop-Modell auf demselben Spielstand (Produzenten, Upgrades, Entweder-oder).
var shop: ShopModel
## Wachstumsstrategie (Skill-Tree, M5.5 Teil 5): Knoten und Käufe über [member shop].
var tree: SkillTree
## News-Ticker (Plan 2.5): Client-Zustand; Vorrangmeldungen kommen aus den Ereignissen.
var ticker: NewsTicker
## Ergebnis der Offline-Rechnung beim Start (leer bei neuem Spiel).
var offline: Simulation.OfflineResult = Simulation.OfflineResult.new()
## true, wenn beim Start ein Spielstand übernommen wurde.
var resumed: bool = false
## Spiegel-Partie (Koop-Client, M6.5): keine Ereignisse erzeugen, keine Befehle anwenden.
var mirror: bool = false
## Gerade verbundene Spieler (Laufzeit, nicht im Spielstand und nicht im Digest): Die
## Beitrittsgrenze [constant Fleet.MAX_PLAYERS] gilt für sie, nicht für alle Spieler, die je
## in der Partie waren ([member GameState.players], höchstens [constant Fleet.MAX_PLAYERS_SAVED]).
var connected: Dictionary[String, bool] = {}

var _tick_acc: float = 0.0
var _autosave_acc: float = 0.0
var _finished_reported: bool = false
## Zuletzt gemeldete Anzahl eingestellter Baumarten (für die Ticker-Meldungen).
var _species_seen: int = 0
var _forestry_seen: int = 0
## Zuletzt gesehener Widerstand (für Ereignisse bei Beginn und Ende).
var _resistance_seen: String = ""
## true, sobald der Beginn des Finales gemeldet wurde (oder beim Laden schon lief).
var _finale_seen: bool = false
## Erzeugte, noch nicht abgeholte Ereignisse.
var _events: Array[Dictionary] = []
var _forest: ForestState = null
var _concession: Concession = null
var _concession_exp: int = -1
## Spielzeit bis zur nächsten Prüfung des Interim-Ausbaus (M5.7, bis Teil 4).
var _interim_left_s: float = 0.0


## Ergebnis eines [method advance]-Aufrufs.
class AdvanceResult:
	extends RefCounted
	## Simulierte 0,1-s-Schritte.
	var ticks: int = 0
	## Dabei gefällte Bäume.
	var felled: float = 0.0
	## Autosave ist fällig (Aufrufer speichert und ruft [method GameSession.mark_saved]).
	var autosave_due: bool = false
	## Offline-Abrechnung einer langen Pause (> [constant GameSession.MAX_CATCHUP_S]) oder
	## null. Steht danach auch in [member GameSession.offline].
	var offline: Simulation.OfflineResult = null
	## Neue Ereignisse ([GameEvent]) in Reihenfolge.
	var events: Array[Dictionary] = []

	## Erstes Ereignis vom Typ [param type] ({} = keins).
	func first(type: String) -> Dictionary:
		for e: Dictionary in events:
			if GameEvent.type_of(e) == type:
				return e
		return {}

	func has(type: String) -> bool:
		return not first(type).is_empty()


## [param p_seed] != 0 setzt den Ereignis-Zufall des Spielstands neu (Tools, Tests,
## Simulator-Profile); 0 übernimmt den Zustand aus dem Spielstand.
func _init(p_defs: Defs, p_state: GameState, p_seed: int = 0) -> void:
	defs = p_defs
	state = p_state
	state.ensure_host()
	connected[state.host_player] = true
	if p_seed != 0:
		state.reseed(p_seed)
	sim = Simulation.new(defs, 0)
	sim.rng = state.rng
	eco = sim.eco
	shop = ShopModel.new(eco, state)
	tree = SkillTree.new(shop, sim)
	ticker = NewsTicker.new(defs, p_seed)
	Fleet.ensure_instances(defs, state)
	# Ein bereits beendetes Spiel meldet sein Ende nicht noch einmal.
	_finished_reported = sim.is_finished(state)
	# Spielstände von vor M4 und Checkpoints: Erreichtes still nachtragen, damit beim Laden
	# keine Flut alter Erfolge erscheint; die Quartalsbuchhaltung beginnt jetzt.
	Achievements.mark_reached_silently(defs, state)
	QuarterlyReport.ensure_started(defs, state)
	_species_seen = Reporting.species_lost(defs, state.felled)
	# Geladene Hand-Fällungen (Bitset je Chunk) gleich gegen die Welt auflösen, damit Welt und
	# Muster sie von Anfang an kennen.
	if not state.hand.is_resolved():
		forest()
	_forestry_seen = concession().forestry_stage(concession().world_felled(state.felled))
	# Ältere Spielstände: schon erreichte Raten-Meldungen still nachtragen.
	if state.rate_notice_level < 0:
		state.rate_notice_level = Reporting.rate_level(defs, eco.trees_per_second(state))
	_resistance_seen = state.resistance_kind
	# Ein geladenes Finale gilt als schon begonnen (keine zweite Meldung).
	sim.mark_finale(state)
	_finale_seen = state.finale_start_s >= 0.0


## Startet eine Partie: [param loaded] = geladener Spielstand oder null (neues Spiel).
## [param now_unix] ist die aktuelle Uhrzeit für die Offline-Rechnung; [param host_id] die
## Spieler-ID des Hosts eines neuen Spiels.
static func start(
	p_defs: Defs,
	loaded: GameState,
	now_unix: float,
	p_seed: int = 0,
	host_id: String = PlayerState.DEFAULT_ID
) -> GameSession:
	var st: GameState = loaded if loaded != null else GameState.new_game(p_defs, host_id)
	var s: GameSession = GameSession.new(p_defs, st, p_seed)
	s.resumed = loaded != null
	if loaded != null:
		s.offline = s.sim.apply_offline(st, now_unix)
		QuarterlyReport.exclude_offline(st, s.offline.felled, s.offline.earned)
		# Offline wird kurz vor dem Ende angehalten, ein Ende durch Offline gibt es nicht;
		# ein geladener, schon beendeter Stand bleibt beendet.
		s._finished_reported = s.sim.is_finished(st)
	else:
		# Werkzeug-Leiter (M5.6b): Auch das Startwerkzeug hat seine Meldung.
		if not p_defs.tools.is_empty():
			s.ticker.push(p_defs.tools[0].ticker_key)
		if is_finite(now_unix):
			st.last_saved_unix = now_unix
	# Bestandsschutz (Migration v5 -> v6): Musterwerke wurden beim Laden übergeben.
	if st.factory.granted_now:
		st.factory.granted_now = false
		if p_defs.factory.grant_ticker_key != "":
			s.ticker.push(p_defs.factory.grant_ticker_key)
	return s


## Waldzustand im Core ([ForestState]; beim ersten Bedarf gebaut). Löst dabei die rohen
## Hand-Fällungen eines geladenen Spielstands auf ([method ForestState.bind]).
func forest() -> ForestState:
	if _forest == null or _forest.seed_value != state.world_seed:
		_forest = ForestState.new(state.world_seed, concession())
	elif _forest.conc != concession():
		_forest = ForestState.new(state.world_seed, concession())
	_forest.bind(state)
	return _forest


## Konzessionsgebiet (Konzernstatistik, Rotationen, Baumklassen; M5.5b Teil 3).
func concession() -> Concession:
	if _concession == null or _concession_exp != state.concession_expansions:
		_concession = Concession.from_defs(defs, state.concession_expansions)
		_concession_exp = state.concession_expansions
	return _concession


## Rückt die Partie um [param real_dt] Sekunden Echtzeit vor (siehe Klassenbeschreibung).
## [param sim_scale] > 1 ist der Debug-Zeitraffer: Die Spielzeit läuft so viel schneller,
## die Autosave-Uhr bleibt bei Echtzeit. [param wall_gap_s] = Sprung der Wanduhr seit dem
## letzten Aufruf (0 = unbekannt); eine lange Pause wird über die Offline-Regel abgerechnet.
func advance(real_dt: float, sim_scale: float = 1.0, wall_gap_s: float = 0.0) -> AdvanceResult:
	var r: AdvanceResult = AdvanceResult.new()
	var live: float = real_dt if real_dt > 0.0 and is_finite(real_dt) else 0.0
	var gap: float = maxf(live, wall_gap_s if is_finite(wall_gap_s) else 0.0)
	if live <= 0.0 and gap <= MAX_CATCHUP_S:
		return r
	# Kleine Abweichungen der Wanduhr zählen nicht, nur echte Pausen.
	var dt: float = MAX_CATCHUP_S if gap > MAX_CATCHUP_S else live
	_autosave_acc += dt
	if _autosave_acc >= AUTOSAVE_INTERVAL_S:
		r.autosave_due = true
	if sim_scale > 0.0 and is_finite(sim_scale):
		dt *= minf(sim_scale, MAX_SIM_SCALE)
	_tick_acc += dt
	r.ticks = floori(_tick_acc / Simulation.TICK_DT + 1e-9)
	if r.ticks > 0:
		_tick_acc = maxf(_tick_acc - r.ticks * Simulation.TICK_DT, 0.0)
		r.felled = sim.tick(state, r.ticks * Simulation.TICK_DT)
		state.sim_tick += r.ticks
	if gap > MAX_CATCHUP_S:
		r.offline = sim.integrate_offline(state, gap - MAX_CATCHUP_S)
		QuarterlyReport.exclude_offline(state, r.offline.felled, r.offline.earned)
		r.offline.seconds_away = gap
		offline = r.offline
		resumed = true
		# Nach der Abrechnung gleich speichern, damit die Pause nicht doppelt zählt.
		r.autosave_due = true
		_emit(
			GameEvent.OFFLINE, {"seconds_away": gap, "seconds_counted": r.offline.seconds_counted}
		)
	if r.ticks > 0:
		_interim_left_s -= r.ticks * Simulation.TICK_DT
		if _interim_left_s <= 0.0:
			_interim_left_s = defs.factory.latch_s
			_interim_build()
	if r.ticks > 0 or r.offline != null:
		_after_change()
	r.events = take_events()
	return r


## Wendet den Befehl [param cmd] ([GameCommand]) an: prüft ihn vollständig (Form, Spieler,
## bezahlbar, freigeschaltet, Baum steht, in Reichweite der gemeldeten Position) und ändert den
## Zustand nur bei Erfolg. Nutzdaten je Typ in [member CommandResult.data]:
## - `strike`: trees, earned, cells ([[gx, gz], …]), swath ([x, z, r] oder []), notch
## - `click`: trees, earned
## - `buy_node`: what, amount
## - `debug`: id bzw. stage (je Aktion)
func apply(cmd: Dictionary) -> CommandResult:
	if GameCommand.check(cmd) != "":
		return CommandResult.fail(CommandResult.BAD_COMMAND)
	var seq: int = int(GameEvent.number(cmd, "seq"))
	if mirror:
		return CommandResult.fail(CommandResult.MIRROR, seq)
	var type: String = cmd["type"]
	var pid: String = cmd.get("player", "")
	if pid == "":
		pid = state.host_player
	var r: CommandResult = CommandResult.new()
	r.seq = seq
	if type == GameCommand.JOIN:
		_cmd_join(cmd, pid, r)
	else:
		var p: PlayerState = state.player(pid)
		if p == null:
			return CommandResult.fail(CommandResult.UNKNOWN_PLAYER, seq)
		_dispatch(type, cmd, p, r)
	if r.ok and type != GameCommand.BODY:
		_after_change()
	r.events = take_events()
	return r


func _dispatch(type: String, cmd: Dictionary, p: PlayerState, r: CommandResult) -> void:
	match type:
		GameCommand.STRIKE:
			_cmd_strike(cmd, p, r)
		GameCommand.CLICK:
			_cmd_click(p, r)
		GameCommand.OVERCLOCK:
			var n: int = clampi(GameCommand.arg_int(cmd, "clicks", 1), 1, GameCommand.MAX_CLICKS)
			var f: FinaleStatus = finale()
			r.ok = f.active and not f.is_shut_down() and not is_finished()
			if r.ok:
				_heat(n)
		GameCommand.BRIBE:
			r.ok = bribe_inspector()
			if r.ok:
				state.inspector_player = ""
				_emit(GameEvent.RESOLVED, {"player": p.id, "what": "inspector", "kind": ""})
		GameCommand.PAY_RESISTANCE:
			var kind: String = state.resistance_kind
			r.ok = pay_resistance()
			if r.ok:
				_emit(GameEvent.RESOLVED, {"player": p.id, "what": "resistance", "kind": kind})
		GameCommand.BUY_NODE:
			_cmd_buy(cmd, p, r)
		GameCommand.BODY, GameCommand.TELEPORT:
			_cmd_body(cmd, p)
			r.ok = true
		GameCommand.BOARD:
			_cmd_board(cmd, p, r)
		GameCommand.LEAVE:
			var v: VehicleInstance = state.vehicle(p.vehicle)
			r.ok = v != null
			if r.ok:
				v.set_pose(
					GameCommand.arg_coord(cmd, "x"),
					GameCommand.arg_coord(cmd, "z"),
					GameCommand.arg_angle(cmd, "yaw")
				)
				v.occupant = ""
				p.vehicle = ""
				_emit(GameEvent.SEAT, {"player": p.id, "vehicle": ""})
		GameCommand.PLACE:
			var inst: VehicleInstance = Fleet.instance_of(
				state, p.id, GameCommand.arg_str(cmd, "model")
			)
			r.ok = inst != null and inst.occupant == ""
			if r.ok:
				inst.set_pose(
					GameCommand.arg_coord(cmd, "x"),
					GameCommand.arg_coord(cmd, "z"),
					GameCommand.arg_angle(cmd, "yaw")
				)
		GameCommand.DEBUG:
			_cmd_debug(cmd, r)
		_:
			if GameCommand.FACTORY_TYPES.has(type):
				_cmd_factory(type, cmd, p, r)
	if not r.ok and r.reason == "":
		r.reason = CommandResult.FINISHED if is_finished() else CommandResult.NOT_POSSIBLE


func _cmd_strike(cmd: Dictionary, p: PlayerState, r: CommandResult) -> void:
	if is_finished():
		r.reason = CommandResult.FINISHED
		return
	var fs: ForestState = forest()
	var cells: ForestCells = fs.cells()
	var t: ForestCells.TreeInfo = cells.tree_at(
		GameCommand.arg_int(cmd, "gx"), GameCommand.arg_int(cmd, "gz")
	)
	if not fs.is_standing(state, t):
		r.reason = CommandResult.NO_TREE
		return
	var ref: Vector2 = Vector2(p.x, p.z)
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v != null:
		ref = Vector2(v.x, v.z)
	if ref.distance_to(Vector2(t.wx, t.wz)) > strike_range(p):
		r.reason = CommandResult.OUT_OF_RANGE
		return
	var capital_before: float = state.capital
	var cls: int = fs.class_of(state, t)
	var standing: Callable = fs.standing_check(state)
	var ranks: Callable = fs.rank_check(state)
	var weights: Callable = fs.weight_check(state)
	var w0: float = weights.call(t)
	var trees: float = eco.click(state)
	if trees <= 0.0:
		r.reason = CommandResult.NOT_POSSIBLE
		return
	# Konzernstatistik (Konzept 0d.2): ein Schlag ist trees / N Weltbäume wert (Ä).
	var k: Concession = concession()
	var eq: float = trees / k.factor(state.felled)
	var strike: HandFelled.Strike = state.hand.strike(cells, t, eq, standing, ranks, weights, p)
	p.strikes += 1
	var keys: Array = []
	var fm: float = 0.0
	var wood: float = 0.0
	# Edelholz (Palme, Blüte): Aufschlag je gefallenem Baum nach dessen eigener Klasse (Rang
	# vor dem Schlag); die Klasse des Ziels zählt nur für das Ziel.
	var premium: float = 0.0
	var label: int = cls
	for i: int in strike.felled.size():
		var ft: ForestCells.TreeInfo = strike.felled[i]
		var rank_i: float = ranks.call(ft)
		var ci: int = k.class_at(ft.cls, rank_i)
		if ci != cls:
			label = -1
		if strike.swath == null:
			keys.append([ft.gx, ft.gz])
			p.felled += 1.0
			premium += (k.price_factor(ci) - 1.0) * strike.weights[i]
		fm += strike.weights[i] * k.mean_volume
		wood += strike.weights[i]
	var swath: Array = []
	if strike.swath != null:
		swath = [strike.swath.wx, strike.swath.wz, strike.swath.radius]
		p.felled += wood
	elif premium > 0.0:
		var bonus: float = premium * k.factor(state.felled) * eco.price_per_tree(state)
		state.capital += bonus
		state.total_earned += bonus
	r.ok = true
	r.data = {
		"trees": trees,
		"earned": state.capital - capital_before,
		"cells": keys,
		"swath": swath,
		"notch": strike.notch,
		"per_hit": eq / maxf(w0, 1e-9),
		"fm": fm,
		# Klasse der gefallenen Bäume ("" bei gemischter Kette oder ohne Fällung).
		"class":
		(
			k.world.tree_classes[label].id
			if label >= 0 and label < k.world.tree_classes.size() and wood > 0.0
			else ""
		),
		"deltas": strike.deltas,
	}
	_emit(GameEvent.CLICKED, {"player": p.id, "trees": trees, "earned": r.data["earned"]})
	if not keys.is_empty() or not swath.is_empty():
		_emit(
			GameEvent.FELLED,
			{"player": p.id, "cells": keys, "swath": swath, "fm": fm, "deltas": strike.deltas}
		)
	_heat(1)


func _cmd_click(p: PlayerState, r: CommandResult) -> void:
	var capital_before: float = state.capital
	var trees: float = click()
	if trees <= 0.0:
		return
	r.ok = true
	r.data = {"trees": trees, "earned": state.capital - capital_before}
	_emit(GameEvent.CLICKED, {"player": p.id, "trees": trees, "earned": r.data["earned"]})
	_heat(1)


func _cmd_buy(cmd: Dictionary, p: PlayerState, r: CommandResult) -> void:
	var mode: int = GameCommand.arg_int(cmd, "mode", 1)
	if not ShopModel.BUY_MODES.has(mode):
		mode = 1
	var level_before: int = state.refinement_level
	var bought: SkillTree.Purchase = tree.buy(GameCommand.arg_str(cmd, "node"), mode)
	if bought == null:
		return
	Fleet.ensure_instances(defs, state)
	# Werk (M5.7): jede Kauf-Entscheidung ist eine Schichtmeldung; nach einer neuen Veredelung
	# setzt der Interim-Ausbau (bis Teil 4) gleich das Musterwerk.
	eco.factory_latch(state)
	if state.refinement_level != level_before:
		_interim_build()
	r.ok = true
	r.data = {"what": bought.tag, "amount": bought.count}
	_emit(GameEvent.PURCHASED, {"player": p.id, "what": bought.tag, "amount": bought.count})


func _cmd_body(cmd: Dictionary, p: PlayerState) -> void:
	p.x = GameCommand.arg_coord(cmd, "x")
	p.z = GameCommand.arg_coord(cmd, "z")
	p.yaw = GameCommand.arg_angle(cmd, "yaw")
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v != null and GameCommand.has_vehicle_pose(cmd):
		v.set_pose(
			GameCommand.arg_coord(cmd, "vx"),
			GameCommand.arg_coord(cmd, "vz"),
			GameCommand.arg_angle(cmd, "vyaw")
		)


func _cmd_board(cmd: Dictionary, p: PlayerState, r: CommandResult) -> void:
	var v: VehicleInstance = Fleet.instance_of(state, p.id, GameCommand.arg_str(cmd, "model"))
	if v == null or (v.occupant != "" and v.occupant != p.id):
		return
	# Keine Reichweitenprüfung: Die Welt prüft die Nähe (E, 3 m); angeforderte Fahrzeuge
	# stehen ohnehin beim Spieler, und ein Sitzplatz verschafft keinen Ertrag.
	if p.vehicle != "" and p.vehicle != v.id:
		return
	v.occupant = p.id
	p.vehicle = v.id
	r.ok = true
	_emit(GameEvent.SEAT, {"player": p.id, "vehicle": v.id})


func _cmd_join(cmd: Dictionary, pid: String, r: CommandResult) -> void:
	if not PlayerState.is_valid_id(pid):
		r.reason = CommandResult.BAD_COMMAND
		return
	var full: bool = (
		not connected.has(pid) and connected.size() >= Fleet.MAX_PLAYERS
		or not state.players.has(pid) and state.players.size() >= Fleet.MAX_PLAYERS_SAVED
	)
	if full:
		r.reason = CommandResult.NOT_POSSIBLE
		return
	connected[pid] = true
	if not state.players.has(pid):
		state.players[pid] = PlayerState.create(pid)
	state.players[pid].name = GameCommand.arg_str(cmd, "name").left(PlayerState.MAX_NAME_LEN)
	Fleet.ensure_instances(defs, state)
	r.ok = true
	_emit(GameEvent.JOINED, {"player": pid})


## Spieler [param pid] hat die Verbindung getrennt (Transport, ab M6.5): Er bleibt im
## Spielstand, sein Platz für die Beitrittsgrenze wird frei. Der Host bleibt immer verbunden.
## Ein besetztes Fahrzeug wird frei (es bleibt stehen, wo es ist).
func disconnect_player(pid: String) -> bool:
	if pid == state.host_player or not connected.has(pid):
		return false
	connected.erase(pid)
	var p: PlayerState = state.player(pid)
	if p != null and p.vehicle != "":
		var inst: VehicleInstance = state.vehicle(p.vehicle)
		if inst != null:
			inst.occupant = ""
		p.vehicle = ""
	return true


func _cmd_debug(cmd: Dictionary, r: CommandResult) -> void:
	var action: String = GameCommand.arg_str(cmd, "action")
	var value: float = GameCommand.arg_float(cmd, "value")
	var text: String = GameCommand.arg_str(cmd, "text")
	match action:
		"money":
			DebugTools.multiply_capital(state, value if value > 0.0 else 10.0)
			r.ok = true
		"skip":
			if not is_finished() and value > 0.0:
				var secs: float = minf(value, DebugTools.MAX_SKIP_S)
				DebugTools.skip_time(sim, state, secs)
				state.sim_tick += floori(secs / Simulation.TICK_DT + 1e-6)
				r.ok = true
		"unlock_producer":
			var id: String = DebugTools.unlock_next_producer(defs, state)
			r.ok = id != ""
			r.data = {"id": id}
		"next_stage":
			var stage: int = DebugTools.jump_to_next_stage(state, defs.zoom_thresholds())
			r.ok = stage >= 0
			r.data = {"stage": stage}
		"give_vehicle":
			r.ok = defs.get_vehicle(text) != null
			DebugTools.give_vehicle(defs, state, text)
		"give_vehicles":
			DebugTools.give_all_vehicles(defs, state)
			r.ok = true
		"set_felled":
			DebugTools.set_felled(defs, state, value)
			r.ok = true
		"stock_producers":
			DebugTools.stock_producers(defs, state, text.to_int(), int(value))
			r.ok = true
		"factory_models":
			r.ok = DebugTools.factory_models(defs, state) >= 0
			Factory.refresh(defs, state)
			eco.factory_latch(state)
		"factory_clear":
			DebugTools.factory_clear(state)
			Factory.refresh(defs, state)
			eco.factory_latch(state)
			r.ok = true
	if r.ok:
		_emit(GameEvent.DEBUG, {"action": action})


## Werks-Befehle (M5.7): setzen, abreißen, Bänder, Einstellungen, Musterwerk. Nach jeder
## Änderung rechnet der Fluss neu und es folgt eine Schichtmeldung.
func _cmd_factory(type: String, cmd: Dictionary, p: PlayerState, r: CommandResult) -> void:
	if is_finished():
		r.reason = CommandResult.FINISHED
		return
	var why: String = Factory.DISABLED
	var lvl: int = GameCommand.arg_int(cmd, "lvl")
	match type:
		GameCommand.FACTORY_PLACE:
			var e: FactoryLayout.Entity = FactoryLayout.Entity.make(
				GameCommand.arg_str(cmd, "type"),
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				GameCommand.arg_int(cmd, "rot"),
				GameCommand.arg_str(cmd, "recipe"),
				lvl
			)
			why = Factory.place(defs, state, e)
		GameCommand.FACTORY_REMOVE:
			var n: int = Factory.remove_rect(
				defs,
				state,
				GameCommand.arg_int(cmd, "x0"),
				GameCommand.arg_int(cmd, "y0"),
				GameCommand.arg_int(cmd, "x1"),
				GameCommand.arg_int(cmd, "y1"),
				lvl
			)
			why = FactoryLayout.OK if n > 0 else Factory.NOT_FOUND
			r.data = {"removed": n}
		GameCommand.FACTORY_BELT:
			var cells: Array[FactoryLayout.Entity] = Factory.belt_entities(
				GameCommand.arg_int(cmd, "x0"),
				GameCommand.arg_int(cmd, "y0"),
				GameCommand.arg_int(cmd, "x1"),
				GameCommand.arg_int(cmd, "y1"),
				lvl,
				GameCommand.arg_int(cmd, "corner"),
				_dir_arg(cmd, "in_dir"),
				_dir_arg(cmd, "out_dir")
			)
			why = Factory.place_cells(defs, state, cells) if not cells.is_empty() else "too_long"
		GameCommand.FACTORY_CONFIG:
			why = Factory.configure(
				defs,
				state,
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				lvl,
				GameCommand.arg_str(cmd, "recipe"),
				GameCommand.arg_int(cmd, "shift")
			)
		GameCommand.FACTORY_BLUEPRINT:
			var cells: Array[FactoryLayout.Entity] = Factory.transform(
				defs,
				Factory.blueprint_cells(defs, GameCommand.arg_str(cmd, "id")),
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				GameCommand.arg_int(cmd, "rot")
			)
			why = Factory.place_cells(defs, state, cells) if not cells.is_empty() else Factory.NOT_FOUND
	r.ok = why == FactoryLayout.OK
	r.reason = "" if r.ok else why
	if r.ok:
		_factory_changed(p.id, type)


func _dir_arg(cmd: Dictionary, key: String) -> Vector2i:
	var d: int = GameCommand.arg_int(cmd, key, -1)
	return FactoryLayout.rotate(Vector2i(0, 1), d) if d >= 0 and d <= 3 else Vector2i.ZERO


## Nach einer Werksänderung: Fluss neu, Schichtmeldung, Ereignis.
func _factory_changed(pid: String, what: String) -> void:
	Factory.refresh(defs, state)
	eco.factory_latch(state)
	_emit(
		GameEvent.FACTORY,
		{"player": pid, "what": what, "revision": state.factory.revision}
	)


## Interim-Ausbau bis Teil 4 (`docs/HOLZWIRTSCHAFT.md` 11, Schalter interim_autobuild): setzt das
## fällige Musterwerk als normalen Befehl des Hosts (kostet Geld wie gebaut). Nur live.
func _interim_build() -> void:
	if mirror or is_finished():
		return
	var id: String = Factory.interim_target(defs, state)
	if id == "":
		return
	var cmd: Dictionary = GameCommand.factory_blueprint(id)
	cmd["player"] = state.host_player
	var p: PlayerState = state.host()
	var r: CommandResult = CommandResult.new()
	_cmd_factory(GameCommand.FACTORY_BLUEPRINT, cmd, p, r)


## Anteil eines Baums, den ein Schlag auf [param t] gerade wert ist (Konzernstatistik und
## Baumklasse; Fortschrittsring, Hiebe bis zum Fall).
func strike_share(t: ForestCells.TreeInfo) -> float:
	var eq: float = eco.click_trees(state) / concession().factor(state.felled)
	var w: float = forest().weight_check(state).call(t)
	return eq / maxf(w, 1e-9)


## Schlag-Reichweite (m) des Spielers [param p] im Core (siehe [constant STRIKE_RANGE_FOOT]).
func strike_range(p: PlayerState) -> float:
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v == null:
		return STRIKE_RANGE_FOOT
	var def: DefsVehicles.VehicleDef = defs.get_vehicle(v.model)
	if def == null:
		return STRIKE_RANGE_FOOT
	return STRIKE_RANGE_FOOT + def.tool_reach + maxf(def.ceiling, 0.0) + STRIKE_AREA_SEARCH


## Nach direkten Zustandsänderungen durch Werkzeuge, Tests oder das Laden eines Checkpoints:
## wie nach einem Befehl nachführen und Ereignisse erkennen. Gibt alle offenen Ereignisse zurück.
func refresh() -> Array[Dictionary]:
	_after_change()
	return take_events()


## Holt alle erzeugten, noch nicht abgeholten Ereignisse ab.
func take_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = _events
	_events = []
	return out


## Spiegel-Partie: Ereignisse des Hosts übernehmen (Ticker-Meldungen wie beim Host; danach
## über [method take_events] abholbar).
func receive_events(list: Array[Dictionary]) -> void:
	for e: Dictionary in list:
		_ticker_for(e)
		_events.append(e)


func _emit(type: String, payload: Dictionary = {}) -> void:
	if mirror:
		return
	var e: Dictionary = GameEvent.make(type, payload)
	state.event_seq += 1
	e["tick"] = state.sim_tick
	e["seq"] = state.event_seq
	_events.append(e)
	_ticker_for(e)


## Vorrangmeldungen des Tickers aus einem Ereignis (Regel R9).
func _ticker_for(e: Dictionary) -> void:
	match GameEvent.type_of(e):
		GameEvent.LANDMARK:
			var lm: Defs.LandmarkDef = _landmark(GameEvent.text(e, "id"))
			if lm != null:
				ticker.push(lm.ticker_key)
		GameEvent.SPECIES, GameEvent.RATE_NOTICE, GameEvent.FORESTRY:
			for key: String in GameEvent.texts(e, "keys"):
				ticker.push(key)
		GameEvent.REPORT:
			ticker.push(defs.quarterly.ticker_key)
		GameEvent.RESISTANCE:
			var old: Defs.ResistanceKindDef = defs.get_resistance_kind(GameEvent.text(e, "ended"))
			if old != null and old.settled_ticker_key != "":
				ticker.push(old.settled_ticker_key)
			var cur: Defs.ResistanceKindDef = defs.get_resistance_kind(GameEvent.text(e, "started"))
			if cur != null and cur.ticker_key != "":
				ticker.push(cur.ticker_key)
		GameEvent.FINALE_STARTED:
			if defs.finale.start_ticker_key != "":
				ticker.push(defs.finale.start_ticker_key)
		GameEvent.FINALE_SHUTDOWN:
			if defs.finale.shutdown_ticker_key != "":
				ticker.push(defs.finale.shutdown_ticker_key)
		GameEvent.OFFICE_MOVED:
			ticker.push(OFFICE_TICKER_KEY)
		GameEvent.PURCHASED:
			# Werkzeug-Leiter (M5.6b): jede Stufe hat ihre eigene Meldung.
			var what: String = GameEvent.text(e, "what")
			if what.begins_with(ShopModel.KIND_TOOL + ":"):
				var t: Defs.ToolDef = _tool(what.substr(ShopModel.KIND_TOOL.length() + 1))
				if t != null and t.ticker_key != "":
					ticker.push(t.ticker_key)


func _tool(id: String) -> Defs.ToolDef:
	for t: Defs.ToolDef in defs.tools:
		if t.id == id:
			return t
	return null


func _landmark(id: String) -> Defs.LandmarkDef:
	for lm: Defs.LandmarkDef in defs.landmarks:
		if lm.id == id:
			return lm
	return null


## Nach jeder Zustandsänderung (Takt, Befehl): überholte Hand-Einträge entfernen, Feldbüro und
## Umweltprüfer nachführen, Ereignisse erkennen.
func _after_change() -> void:
	if mirror:
		return
	if not state.hand.is_empty():
		forest()
		state.hand.pattern_felled(concession().world_felled(state.felled), state.notch_total())
	var host: PlayerState = state.host()
	if _office_possible() and Fleet.update_office(state, forest(), host.x, host.z):
		_emit(
			GameEvent.OFFICE_MOVED,
			{"rho": state.field_office_rho, "angle": state.field_office_angle}
		)
	_place_inspector()
	_detect()


func _office_possible() -> bool:
	return (
		state.field_office_rho > 0.0
		or concession().front_radius(state.felled) >= Fleet.OFFICE_MIN_RHO * 0.5
	)


## Umweltprüfer: Beim Erscheinen Ort und Bezugsspieler festlegen (reihum über die Spieler,
## Abweichung vom Blick aus einem Hash von Welt-Seed und Auftritt, Regel R5).
func _place_inspector() -> void:
	if state.inspector_visible_s <= 0.0:
		state.inspector_player = ""
		return
	if state.inspector_player != "":
		return
	var ids: PackedStringArray = PackedStringArray(state.players.keys())
	ids.sort()
	var p: PlayerState = state.players[ids[state.inspector_count % ids.size()]]
	var h: int = ForestCells.hash32(state.world_seed ^ (state.inspector_count * 0x9E3779B1))
	var a: float = (h / 4294967296.0 * 2.0 - 1.0) * INSPECTOR_SPREAD
	var y: float = p.yaw + a
	var fwd: Vector2 = Vector2(-sin(y), -cos(y))
	state.inspector_x = p.x + fwd.x * INSPECTOR_DISTANCE
	state.inspector_z = p.z + fwd.y * INSPECTOR_DISTANCE
	state.inspector_yaw = atan2(fwd.x, fwd.y)
	state.inspector_player = p.id
	state.inspector_count += 1
	_emit(
		GameEvent.INSPECTOR_APPEARED,
		{
			"x": state.inspector_x,
			"z": state.inspector_z,
			"yaw": state.inspector_yaw,
			"player": p.id,
		}
	)


## Erkennt, was seit dem letzten Mal passiert ist, und meldet es als Ereignis (nur die
## maßgebliche Partie; ändert dabei die Buchhaltung im Zustand: erreichte Wahrzeichen,
## abgeschlossene Quartale, gemeldete Raten-Schwellen).
func _detect() -> void:
	for lm: Defs.LandmarkDef in Achievements.collect_new(defs, state):
		_emit(GameEvent.LANDMARK, {"id": lm.id})
	var stage: int = concession().forestry_stage(concession().world_felled(state.felled))
	if stage > _forestry_seen:
		var fkeys: Array = []
		var rot: int = concession().rotations
		for k: int in range(_forestry_seen + 1, stage + 1):
			# 1 = Nachwuchs wächst, 2 = Folgerotation, 3 = letzte Rotation (ohne Nachwuchs).
			var kind: int = 1 if k == 1 else (3 if k >= rot else 2)
			fkeys.append(FORESTRY_TICKER % kind)
		_forestry_seen = stage
		_emit(GameEvent.FORESTRY, {"stage": stage, "keys": fkeys})
	var lost: int = Reporting.species_lost(defs, state.felled)
	if lost > _species_seen:
		var keys: PackedStringArray = Reporting.species_notices_crossed(defs, _species_seen, lost)
		_species_seen = lost
		if not keys.is_empty():
			_emit(GameEvent.SPECIES, {"keys": Array(keys)})
	if state.rate_notice_level < defs.reporting.rate_notices.size():
		var level: int = Reporting.rate_level(defs, eco.trees_per_second(state))
		if level > state.rate_notice_level:
			var rk: PackedStringArray = Reporting.rate_notices_crossed(
				defs, state.rate_notice_level, level
			)
			state.rate_notice_level = level
			_emit(GameEvent.RATE_NOTICE, {"keys": Array(rk)})
	var report: QuarterlyReport = QuarterlyReport.poll(defs, state)
	if report != null:
		_emit(GameEvent.REPORT, {"report": report.to_dict()})
	var now: String = state.resistance_kind
	if now != _resistance_seen:
		var ended: String = (
			_resistance_seen if defs.get_resistance_kind(_resistance_seen) != null else ""
		)
		var started: String = now if defs.get_resistance_kind(now) != null else ""
		_resistance_seen = now
		if ended != "" or started != "":
			_emit(GameEvent.RESISTANCE, {"started": started, "ended": ended})
	sim.mark_finale(state)
	if not _finale_seen and state.finale_start_s >= 0.0:
		_finale_seen = true
		_emit(GameEvent.FINALE_STARTED)
	if not _finished_reported and sim.is_finished(state):
		_finished_reported = true
		_emit(GameEvent.FINISHED)


## Aktuelle Produzentenstufe (0 = nur Werkzeug, 10 = Nanobots), z. B. für den Ticker.
func tier() -> int:
	return Reporting.tier(defs, state)


## true, wenn der Wald leer ist.
func is_finished() -> bool:
	return sim.is_finished(state)


## Nach einem Speichern aufrufen: Die Autosave-Uhr beginnt von vorn.
func mark_saved() -> void:
	_autosave_acc = 0.0


## Sekunden seit dem letzten Speichern (Echtzeit, Autosave-Uhr).
func seconds_since_save() -> float:
	return _autosave_acc


## Ein Klick mit dem Werkzeug (Baum fällen), Wirtschaft allein: Gibt die gefällten Bäume
## zurück; nach dem Ende bewirkt er nichts. Spieler klicken über die Befehle `strike` bzw.
## `click` ([method apply]); direkt rufen nur Werkzeuge und Tests.
func click() -> float:
	if is_finished():
		return 0.0
	return eco.click(state)


## Klicks heizen die Nanobot-Replikation an (aktives Finale). true, wenn dabei die
## Notabschaltung ausgelöst wurde (Ereignis `finale_shutdown`, Ticker-Meldung vorrangig).
func overclock(clicks: int = 1) -> bool:
	if not sim.overclock(state, clicks):
		return false
	_emit(GameEvent.FINALE_SHUTDOWN)
	return true


## Ein Klick im Finale heizt an (Ereignis `finale_heated`, ggf. `finale_shutdown`).
func _heat(clicks: int) -> void:
	if not sim.is_finale_active(state):
		return
	_emit(GameEvent.FINALE_HEATED)
	overclock(clicks)


## Zustand des Nanobot-Finales für HUD und Welt.
func finale() -> FinaleStatus:
	var f: FinaleStatus = FinaleStatus.new()
	var fd: Defs.FinaleDef = defs.finale
	f.active = sim.is_finale_active(state)
	f.heat = state.nano_heat
	f.shutdown_left_s = state.nano_shutdown_s
	f.shutdown_s = fd.shutdown_s
	f.shutdowns = state.nano_shutdowns
	f.band = NanoFinale.band_index(defs, state.nano_heat)
	var b: Defs.FinaleBandDef = NanoFinale.band(defs, state.nano_heat)
	f.band_name_key = b.name_key if b != null else ""
	f.speed = NanoFinale.speed(defs, state)
	for band_def: Defs.FinaleBandDef in fd.bands:
		f.band_edges.append(band_def.min_heat)
	for p: Defs.ProducerDef in defs.producers:
		if p.live_only and p.replication_doubling_s > 0.0:
			f.units += eco.units(state, p.id)
			f.base_doubling_s = p.replication_doubling_s
			f.max_units += p.replication_max_units
	f.doubling_s = f.base_doubling_s / f.speed if f.speed > 0.0 else INF
	return f


## Endstatistik (nach dem letzten Baum; vorher die Zwischenstände).
func end_report() -> EndReport:
	return EndReport.build(defs, state)


## true, wenn der Dialog „Während du weg warst“ gezeigt werden soll.
func wants_offline_dialog() -> bool:
	return resumed and offline.seconds_counted >= OFFLINE_DIALOG_MIN_S


## Klick auf den sichtbaren Umweltprüfer („Bestechung“): startet den zeitlich begrenzten
## Bonus. false, wenn keiner sichtbar ist oder das Spiel vorbei ist.
func bribe_inspector() -> bool:
	if is_finished():
		return false
	return sim.click_inspector(state)


## Bezahlt den aktiven Widerstand. false, wenn keiner aktiv ist, das Geld fehlt oder das
## Spiel vorbei ist.
func pay_resistance() -> bool:
	if is_finished():
		return false
	return eco.pay_resistance(state)


## Zustand der Ereignisse (Umweltprüfer, Bonus, Widerstand) für HUD und Welt.
func events() -> EventStatus:
	var e: EventStatus = EventStatus.new()
	var ins: Defs.InspectorDef = defs.inspector
	e.inspector_visible = sim.is_inspector_visible(state) and not is_finished()
	e.inspector_left_s = state.inspector_visible_s if e.inspector_visible else 0.0
	e.inspector_window_s = ins.visible_s
	e.bonus_left_s = state.inspector_bonus_s
	e.bonus_duration_s = ins.bonus_duration_s
	e.bonus_rate_mult = ins.bonus_rate_mult
	e.resistance_kind = state.resistance_kind
	var k: Defs.ResistanceKindDef = defs.get_resistance_kind(state.resistance_kind)
	if k != null:
		e.resistance_name_key = k.name_key
		e.resistance_desc_key = k.desc_key
		e.resistance_rate_mult = k.rate_mult
		e.resistance_cost = eco.resistance_cost(state, k.id)
		e.resistance_affordable = e.resistance_cost <= state.capital and not is_finished()
		e.resistance_pay_key = k.pay_key
		e.resistance_left_s = state.resistance_left_s
		e.resistance_duration_s = k.duration_s
	return e


## Kennzahlen für das HUD (eine Berechnung der Multiplikatoren für alle drei Werte).
func stats() -> Stats:
	var m: Economy.Modifiers = eco.modifiers(state)
	var s: Stats = Stats.new()
	s.capital = state.capital
	s.felled = state.felled
	s.target = defs.target_trees
	s.trees_per_second = eco.trees_per_second(state, m)
	s.price_per_tree = eco.price_per_tree(state, m)
	s.income_per_second = eco.income_per_second(state, m)
	s.click_trees = eco.click_trees(state, m)
	var ref: Defs.RefinementDef = eco.current_refinement(state)
	s.product_name_key = ref.name_key if ref != null else ""
	s.species_lost = Reporting.species_lost(defs, state.felled)
	s.species_total = defs.reporting.species_total
	s.achievements = Achievements.unlocked_count(defs, state)
	return s


## Momentaufnahme der wichtigsten Zahlen.
class Stats:
	extends RefCounted
	var capital: float = 0.0
	var felled: float = 0.0
	var target: float = 0.0
	var trees_per_second: float = 0.0
	var price_per_tree: float = 0.0
	var income_per_second: float = 0.0
	var click_trees: float = 0.0
	## Name-Key der aktuellen Veredelungsstufe (was gerade verkauft wird).
	var product_name_key: String = ""
	## Baumarten-Zähler (Plan 2.5): eingestellte Arten und Gesamtzahl.
	var species_lost: int = 0
	var species_total: int = 0
	## Freigeschaltete Wahrzeichen-Erfolge.
	var achievements: int = 0


## Momentaufnahme des Nanobot-Finales (siehe [method GameSession.finale]).
class FinaleStatus:
	extends RefCounted
	## Finale läuft (Nanobots im Einsatz, Wald nicht leer).
	var active: bool = false
	## Wärmelast 0..1 und ihr Band (Index, Name-Key, Untergrenzen aller Bänder).
	var heat: float = 0.0
	var band: int = 0
	var band_name_key: String = ""
	var band_edges: PackedFloat64Array = []
	## Tempo-Faktor der Replikation (während der Notabschaltung finale.shutdown_speed,
	## Standard 1).
	var speed: float = 1.0
	## Restzeit und Dauer der Notabschaltung, bisherige Notabschaltungen.
	var shutdown_left_s: float = 0.0
	var shutdown_s: float = 0.0
	var shutdowns: int = 0
	## Nanobot-Einheiten, Kappung und Verdopplungszeit (ohne bzw. mit Wärmelast).
	var units: float = 0.0
	var max_units: float = 0.0
	var base_doubling_s: float = 0.0
	var doubling_s: float = 0.0

	## true während der Notabschaltung.
	func is_shut_down() -> bool:
		return shutdown_left_s > 0.0


## Momentaufnahme der Ereignisse (siehe [method GameSession.events]).
class EventStatus:
	extends RefCounted
	## Der Umweltprüfer ist gerade anklickbar.
	var inspector_visible: bool = false
	## Restzeit, bis er wieder geht (0, wenn nicht sichtbar).
	var inspector_left_s: float = 0.0
	## Wie lange er insgesamt bleibt (für die Restzeit-Anzeige).
	var inspector_window_s: float = 0.0
	## Restzeit des Bestechungs-Bonus (0 = kein Bonus).
	var bonus_left_s: float = 0.0
	var bonus_duration_s: float = 0.0
	var bonus_rate_mult: float = 1.0
	## Aktiver Widerstand ("" = keiner) und seine Daten.
	var resistance_kind: String = ""
	var resistance_name_key: String = ""
	var resistance_desc_key: String = ""
	var resistance_rate_mult: float = 1.0
	var resistance_cost: float = 0.0
	var resistance_affordable: bool = false
	## Beschriftung des Bezahl-Buttons ("" = Standardtext).
	var resistance_pay_key: String = ""
	## Erledigt sich von selbst: Restzeit und Gesamtdauer (0 = bleibt bis zur Bezahlung).
	var resistance_left_s: float = 0.0
	var resistance_duration_s: float = 0.0

	## true, wenn ein Widerstand aktiv ist.
	func has_resistance() -> bool:
		return resistance_kind != ""

	## true, wenn der Bestechungs-Bonus läuft.
	func has_bonus() -> bool:
		return bonus_left_s > 0.0

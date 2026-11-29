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

var defs: Defs
var sim: Simulation
var eco: Economy
var state: GameState
## Shop-Modell auf demselben Spielstand (Produzenten, Upgrades, Entweder-oder).
var shop: ShopModel
## Ergebnis der Offline-Rechnung beim Start (leer bei neuem Spiel).
var offline: Simulation.OfflineResult = Simulation.OfflineResult.new()
## true, wenn beim Start ein Spielstand übernommen wurde.
var resumed: bool = false

var _tick_acc: float = 0.0
var _autosave_acc: float = 0.0
var _finished_reported: bool = false


## Ergebnis eines [method advance]-Aufrufs.
class AdvanceResult:
	extends RefCounted
	## Simulierte 0,1-s-Schritte.
	var ticks: int = 0
	## Dabei gefällte Bäume.
	var felled: float = 0.0
	## Autosave ist fällig (Aufrufer speichert und ruft [method GameSession.mark_saved]).
	var autosave_due: bool = false
	## Der Wald wurde in diesem Aufruf leer (wird genau einmal gemeldet).
	var finished_now: bool = false
	## Offline-Abrechnung einer langen Pause (> [constant GameSession.MAX_CATCHUP_S]) oder
	## null. Steht danach auch in [member GameSession.offline].
	var offline: Simulation.OfflineResult = null


func _init(p_defs: Defs, p_state: GameState, p_seed: int = 0) -> void:
	defs = p_defs
	sim = Simulation.new(defs, p_seed)
	eco = sim.eco
	state = p_state
	shop = ShopModel.new(eco, state)
	# Ein bereits beendetes Spiel meldet sein Ende nicht noch einmal.
	_finished_reported = sim.is_finished(state)


## Startet eine Partie: [param loaded] = geladener Spielstand oder null (neues Spiel).
## [param now_unix] ist die aktuelle Uhrzeit für die Offline-Rechnung.
static func start(p_defs: Defs, loaded: GameState, now_unix: float, p_seed: int = 0) -> GameSession:
	var st: GameState = loaded if loaded != null else GameState.new_game(p_defs)
	var s: GameSession = GameSession.new(p_defs, st, p_seed)
	s.resumed = loaded != null
	if loaded != null:
		s.offline = s.sim.apply_offline(st, now_unix)
		# Offline wird kurz vor dem Ende angehalten, ein Ende durch Offline gibt es nicht;
		# ein geladener, schon beendeter Stand bleibt beendet.
		s._finished_reported = s.sim.is_finished(st)
	elif is_finite(now_unix):
		st.last_saved_unix = now_unix
	return s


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
	if gap > MAX_CATCHUP_S:
		r.offline = sim.integrate_offline(state, gap - MAX_CATCHUP_S)
		r.offline.seconds_away = gap
		offline = r.offline
		resumed = true
		# Nach der Abrechnung gleich speichern, damit die Pause nicht doppelt zählt.
		r.autosave_due = true
	r.finished_now = poll_finished()
	return r


## Meldet genau einmal true, sobald der Wald leer ist (auch nach einem Klick).
func poll_finished() -> bool:
	if _finished_reported or not sim.is_finished(state):
		return false
	_finished_reported = true
	return true


## true, wenn der Wald leer ist.
func is_finished() -> bool:
	return sim.is_finished(state)


## Nach einem Speichern aufrufen: Die Autosave-Uhr beginnt von vorn.
func mark_saved() -> void:
	_autosave_acc = 0.0


## Sekunden seit dem letzten Speichern (Echtzeit, Autosave-Uhr).
func seconds_since_save() -> float:
	return _autosave_acc


## Ein Klick mit dem Werkzeug (Baum fällen). Gibt die gefällten Bäume zurück; nach dem
## Ende bewirkt er nichts.
func click() -> float:
	if is_finished():
		return 0.0
	return eco.click(state)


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

	## true, wenn ein Widerstand aktiv ist.
	func has_resistance() -> bool:
		return resistance_kind != ""

	## true, wenn der Bestechungs-Bonus läuft.
	func has_bonus() -> bool:
		return bonus_left_s > 0.0

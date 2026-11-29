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
## Wachstumsstrategie (Skill-Tree, M5.5 Teil 5): Knoten und Käufe über [member shop].
var tree: SkillTree
## News-Ticker (Plan 2.5): Auswahl der Meldungen, Wahrzeichen und Berichte schieben vor.
var ticker: NewsTicker
## Ergebnis der Offline-Rechnung beim Start (leer bei neuem Spiel).
var offline: Simulation.OfflineResult = Simulation.OfflineResult.new()
## true, wenn beim Start ein Spielstand übernommen wurde.
var resumed: bool = false

var _tick_acc: float = 0.0
var _autosave_acc: float = 0.0
var _finished_reported: bool = false
## Zuletzt gemeldete Anzahl eingestellter Baumarten (für die Ticker-Meldungen).
var _species_seen: int = 0
## Zuletzt gesehener Widerstand (für Ticker-Meldungen bei Beginn und Ende).
var _resistance_seen: String = ""
## true, sobald der Beginn des Finales gemeldet wurde (oder beim Laden schon lief).
var _finale_seen: bool = false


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
	## In diesem Aufruf erreichte Wahrzeichen (je ein Erfolg), aufsteigend.
	var landmarks: Array[Defs.LandmarkDef] = []
	## Fälliger Quartalsbericht oder null.
	var report: QuarterlyReport = null
	## Widerstand, der in diesem Aufruf begonnen bzw. geendet hat ("" = keiner).
	var resistance_started: String = ""
	var resistance_ended: String = ""
	## Das Nanobot-Finale hat in diesem Aufruf begonnen.
	var finale_started: bool = false


func _init(p_defs: Defs, p_state: GameState, p_seed: int = 0) -> void:
	defs = p_defs
	sim = Simulation.new(defs, p_seed)
	eco = sim.eco
	state = p_state
	shop = ShopModel.new(eco, state)
	tree = SkillTree.new(shop, sim)
	ticker = NewsTicker.new(defs, p_seed)
	# Ein bereits beendetes Spiel meldet sein Ende nicht noch einmal.
	_finished_reported = sim.is_finished(state)
	# Spielstände von vor M4 und Checkpoints: Erreichtes still nachtragen, damit beim Laden
	# keine Flut alter Erfolge erscheint; die Quartalsbuchhaltung beginnt jetzt.
	Achievements.mark_reached_silently(defs, state)
	QuarterlyReport.ensure_started(defs, state)
	_species_seen = Reporting.species_lost(defs, state.felled)
	# Ältere Spielstände: schon erreichte Raten-Meldungen still nachtragen.
	if state.rate_notice_level < 0:
		state.rate_notice_level = Reporting.rate_level(defs, eco.trees_per_second(state))
	_resistance_seen = state.resistance_kind
	# Ein geladenes Finale gilt als schon begonnen (keine zweite Meldung).
	sim.mark_finale(state)
	_finale_seen = state.finale_start_s >= 0.0


## Startet eine Partie: [param loaded] = geladener Spielstand oder null (neues Spiel).
## [param now_unix] ist die aktuelle Uhrzeit für die Offline-Rechnung.
static func start(p_defs: Defs, loaded: GameState, now_unix: float, p_seed: int = 0) -> GameSession:
	var st: GameState = loaded if loaded != null else GameState.new_game(p_defs)
	var s: GameSession = GameSession.new(p_defs, st, p_seed)
	s.resumed = loaded != null
	if loaded != null:
		s.offline = s.sim.apply_offline(st, now_unix)
		QuarterlyReport.exclude_offline(st, s.offline.felled, s.offline.earned)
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
		QuarterlyReport.exclude_offline(state, r.offline.felled, r.offline.earned)
		r.offline.seconds_away = gap
		offline = r.offline
		resumed = true
		# Nach der Abrechnung gleich speichern, damit die Pause nicht doppelt zählt.
		r.autosave_due = true
	r.landmarks = poll_landmarks()
	poll_rate_notices()
	r.report = poll_report()
	var change: PackedStringArray = poll_resistance()
	r.resistance_started = change[0]
	r.resistance_ended = change[1]
	r.finale_started = poll_finale_start()
	r.finished_now = poll_finished()
	return r


## Vergleicht den Widerstand mit dem zuletzt gesehenen: [Beginn, Ende] als Art-IDs ("" =
## keine Änderung). Die passenden Meldungen kommen vorrangig in den Ticker.
func poll_resistance() -> PackedStringArray:
	var now: String = state.resistance_kind
	var out: PackedStringArray = ["", ""]
	if now == _resistance_seen:
		return out
	var old: Defs.ResistanceKindDef = defs.get_resistance_kind(_resistance_seen)
	if old != null:
		out[1] = old.id
		if old.settled_ticker_key != "":
			ticker.push(old.settled_ticker_key)
	var cur: Defs.ResistanceKindDef = defs.get_resistance_kind(now)
	if cur != null:
		out[0] = cur.id
		if cur.ticker_key != "":
			ticker.push(cur.ticker_key)
	_resistance_seen = now
	return out


## Meldet genau einmal true, sobald das Nanobot-Finale beginnt (erster Nanobot); die
## Ticker-Meldung dazu kommt vorrangig.
func poll_finale_start() -> bool:
	sim.mark_finale(state)
	if _finale_seen or state.finale_start_s < 0.0:
		return false
	_finale_seen = true
	if defs.finale.start_ticker_key != "":
		ticker.push(defs.finale.start_ticker_key)
	return true


## Neu erreichte Wahrzeichen (je ein Erfolg) eintragen und zurückgeben; ihre Meldungen und
## die der eingestellten Baumarten kommen vorrangig in den Ticker. Läuft in jedem
## [method advance]; nach einem Klick ruft der Aufrufer es direkt auf.
func poll_landmarks() -> Array[Defs.LandmarkDef]:
	var reached: Array[Defs.LandmarkDef] = Achievements.collect_new(defs, state)
	for lm: Defs.LandmarkDef in reached:
		ticker.push(lm.ticker_key)
	var lost: int = Reporting.species_lost(defs, state.felled)
	if lost > _species_seen:
		for key: String in Reporting.species_notices_crossed(defs, _species_seen, lost):
			ticker.push(key)
		_species_seen = lost
	return reached


## Raten-Meldungen (Plan 1.3, z. B. „schneller als die gesamte Holzwirtschaft“): sobald die
## automatische Rodungsrate eine Schwelle erstmals erreicht, genau einmal vorrangig in den
## Ticker. Gibt die neu gemeldeten Keys zurück.
func poll_rate_notices() -> PackedStringArray:
	var total: int = defs.reporting.rate_notices.size()
	if state.rate_notice_level >= total:
		return PackedStringArray()
	var level: int = Reporting.rate_level(defs, eco.trees_per_second(state))
	if level <= state.rate_notice_level:
		return PackedStringArray()
	var keys: PackedStringArray = Reporting.rate_notices_crossed(
		defs, state.rate_notice_level, level
	)
	for key: String in keys:
		ticker.push(key)
	state.rate_notice_level = level
	return keys


## Schließt ein fälliges Quartal ab ([QuarterlyReport]); der Bericht kommt auch in den Ticker.
func poll_report() -> QuarterlyReport:
	var report: QuarterlyReport = QuarterlyReport.poll(defs, state)
	if report != null:
		ticker.push(defs.quarterly.ticker_key)
	return report


## Aktuelle Produzentenstufe (0 = nur Werkzeug, 10 = Nanobots), z. B. für den Ticker.
func tier() -> int:
	return Reporting.tier(defs, state)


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
## Ende bewirkt er nichts. Im Finale heizt der Aufrufer zusätzlich mit [method overclock].
func click() -> float:
	if is_finished():
		return 0.0
	return eco.click(state)


## Klicks heizen die Nanobot-Replikation an (aktives Finale). true, wenn dabei die
## Notabschaltung ausgelöst wurde (deren Ticker-Meldung kommt dann vorrangig).
func overclock(clicks: int = 1) -> bool:
	if not sim.overclock(state, clicks):
		return false
	if defs.finale.shutdown_ticker_key != "":
		ticker.push(defs.finale.shutdown_ticker_key)
	return true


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

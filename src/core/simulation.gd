class_name Simulation
extends RefCounted
## Zeitliche Entwicklung eines Spielstands (Plan 3.2/3.3). Reine Logik ohne Nodes.
##
## [method tick] ist für einen festen Takt von 10 Hz gedacht ([constant TICK_DT]), rechnet
## aber für jedes dt exakt: Zwischen zwei Zustandswechseln (Ereignis beginnt/endet,
## Wald leer) wird die Produktion in geschlossener Form integriert. Ein tick(600) ergibt
## daher dasselbe wie 6000 × tick(0,1) – auch mit Ereignissen, weil die Zufallszahlen in
## derselben Reihenfolge gezogen werden.
##
## Geschlossene Form in einem Abschnitt der Länge t (keine Käufe, feste Multiplikatoren):
##   konstante Produzenten:    n_i * t
##   erzeugte Einheiten:       n_k * t + s_k * t² / 2      (P8 -> P7, s_k = Einheiten/s)
##   Selbstreplikation (nur noch generische Daten, in balance.json ungenutzt):
##                             n0 * T/ln2 * (2^(t/T) - 1) bis zur Kappung, danach linear
## Gefällte Bäume = Summe(Einheiten-Integral * Rate pro Einheit), Einkommen analog mit $/Baum.
##
## Zeit wird nie selbst gelesen: dt bzw. die aktuelle Unix-Zeit kommen als Parameter.
## Zufall (Ereignis-Abstände, Widerstandsart) kommt aus [member rng] mit festem Seed.
##
## Aktiver Kettenzug ([ChainPull]): Die Zugspannung multipliziert die Rate der Live-only-
## Produzenten (P10, Kettenrodung) mit dem Faktor ihres Bandes; Bandwechsel und das Ende des
## Kettenrisses sind Zustandswechsel wie die Ereignisse, die geschlossene Form gilt also
## weiter abschnittsweise.

## Vorgesehener Logik-Takt (Plan 3.2).
const TICK_HZ: float = 10.0
const TICK_DT: float = 1.0 / TICK_HZ
## Offline bleibt mindestens so viel Wald stehen: Der letzte Baum fällt immer live.
const OFFLINE_MIN_REMAINING: float = 1.0
## Sicherheitsgrenze für Abschnitte pro tick (Ereignisgrenzen).
const MAX_SEGMENTS: int = 100_000
## Schritte der Bisektion für den exakten Zeitpunkt des Spielendes.
const BISECT_STEPS: int = 100
## Umweltprüfer: Abstand vor dem Bezugsspieler (m) und größte Abweichung vom Blick (rad).
const INSPECTOR_DISTANCE: float = 11.0
const INSPECTOR_SPREAD: float = 0.35

var defs: Defs
var eco: Economy
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Holzlogistik und Plantage ([HaulSim]).
var haul: HaulSim
## Uhr der laufenden Rechnung: Basis-Takt und bisher vergangene Spielzeit (s) in diesem Aufruf.
var _clock0: int = 0
var _clock_s: float = 0.0


## Ergebnis der Offline-Integration (für den Dialog „Während du weg warst“).
class OfflineResult:
	extends RefCounted
	## Roh gemessene Abwesenheit (kann negativ sein, z. B. bei verstellter Uhr).
	var seconds_away: float = 0.0
	## Angerechnete Zeit: clamp(seconds_away, 0, offline.max_seconds).
	var seconds_counted: float = 0.0
	## Angerechnete Zeit × Effizienz (so lange lief die Wirtschaft mit voller Leistung).
	var effective_seconds: float = 0.0
	var felled: float = 0.0
	var earned: float = 0.0
	## Zusätzlich erzeugte Einheiten je Produzent (P8 -> P7).
	var produced: Dictionary[String, float] = {}
	## true: Ein Live-only-Produzent (P10) ist aktiv, die Zeit wurde nicht simuliert.
	var paused_live_only: bool = false
	## true: Offline wurde bis kurz vor das Ende gerodet und dort angehalten.
	var stopped_before_end: bool = false
	## Abholer-Stämme, Wert der Notabholung (Statistik-Bäume) und Plantagenernte (Bäume).
	var delivered_st: float = 0.0
	var rush_value: float = 0.0
	var harvested: int = 0


## Produktionsfluss in einem Abschnitt ohne Zustandswechsel (siehe Klassenbeschreibung).
class Flow:
	extends RefCounted
	## Bäume/s bzw. $/s der konstanten Anteile.
	var const_trees: float = 0.0
	var const_income: float = 0.0
	## Zuwachs der Bäume/s bzw. $/s pro Sekunde durch erzeugte Einheiten.
	var lin_trees: float = 0.0
	var lin_income: float = 0.0
	## Erzeugte Einheiten: Ziel-Index und Einheiten pro Sekunde.
	var spawn_target: PackedInt32Array = []
	var spawn_units_per_s: PackedFloat64Array = []
	## Selbstreplizierende Produzenten.
	var rep_index: PackedInt32Array = []
	var rep_n0: PackedFloat64Array = []
	var rep_cap: PackedFloat64Array = []
	var rep_doubling_s: PackedFloat64Array = []
	var rep_unit_rate: PackedFloat64Array = []
	var rep_unit_income: PackedFloat64Array = []

	## Gefällte Bäume nach t Sekunden.
	func trees_at(t: float) -> float:
		var total: float = const_trees * t + lin_trees * t * t * 0.5
		for j: int in rep_index.size():
			total += rep_unit_rate[j] * rep_integral(rep_n0[j], rep_cap[j], rep_doubling_s[j], t)
		return total

	## Einkommen nach t Sekunden.
	func income_at(t: float) -> float:
		var total: float = const_income * t + lin_income * t * t * 0.5
		for j: int in rep_index.size():
			total += rep_unit_income[j] * rep_integral(rep_n0[j], rep_cap[j], rep_doubling_s[j], t)
		return total

	## Baumrate (Statistik-Bäume/s) am Anfang des Abschnitts.
	func rate_at_start() -> float:
		var total: float = const_trees
		for j: int in rep_index.size():
			total += rep_unit_rate[j] * rep_n0[j]
		return total

	## Einheiten eines replizierenden Produzenten nach t Sekunden (mit Kappung).
	static func rep_units(n0: float, cap: float, doubling_s: float, t: float) -> float:
		if n0 <= 0.0 or n0 >= cap:
			return n0
		return minf(n0 * pow(2.0, t / doubling_s), cap)

	## Integral der Einheiten über [0, t] (Einheiten-Sekunden).
	static func rep_integral(n0: float, cap: float, doubling_s: float, t: float) -> float:
		if n0 <= 0.0:
			return 0.0
		if n0 >= cap:
			return n0 * t
		var k: float = doubling_s / log(2.0)
		var t_cap: float = doubling_s * log(cap / n0) / log(2.0)
		if t <= t_cap:
			return n0 * k * (pow(2.0, t / doubling_s) - 1.0)
		return k * (cap - n0) + cap * (t - t_cap)


func _init(p_defs: Defs, p_seed: int = 0) -> void:
	defs = p_defs
	eco = Economy.new(defs)
	haul = HaulSim.new(defs, eco)
	rng.seed = p_seed


# --- Live -----------------------------------------------------------------------------


## Das Ziel ist erreicht (gefällt == Ziel, Urwald plus Plantagenernte) und der Spieler hat nicht
## „Weiterwirtschaften“ gewählt ([member ProgressState.endless]).
func is_finished(state: GameState) -> bool:
	return state.felled >= defs.target_trees and not state.progress.endless


## Obergrenze von F für die Integration: das Ziel, in Endlos keine.
func goal_cap(state: GameState) -> float:
	return INF if state.progress.endless else defs.target_trees


## Rückt den Spielstand um [param dt] Sekunden vor (live, ohne Käufe). Gibt die dabei
## gefällten Bäume zurück. Ungültige oder nicht positive dt werden ignoriert. Endet der
## Wald mitten im Schritt, steht gefällt danach exakt auf dem Ziel und die Spielzeit
## zählt nur bis zu diesem Moment. [param mods] optional vorberechnet (Simulator).
func tick(state: GameState, dt: float, mods: Economy.Modifiers = null) -> float:
	if not (dt > 0.0 and is_finite(dt)) or is_finished(state):
		return 0.0
	var m: Economy.Modifiers = mods if mods != null else eco.modifiers(state)
	mark_finale(state)
	var before: float = state.felled
	var left: float = dt
	var segments: int = 0
	_clock0 = state.sim_tick
	_clock_s = 0.0
	while left > 0.0 and not is_finished(state) and segments < MAX_SEGMENTS:
		segments += 1
		var h: float = minf(left, time_to_next_event(state))
		var fl: Flow = flow(state, m)
		h = minf(h, haul.boundary(state, m, fl.trees_at, fl.rate_at_start(), h))
		var used: float = _advance(state, fl, h, goal_cap(state), m)
		_advance_events(state, used, m)
		state.play_time_s += used
		left -= used
		if used < h:
			break
	return state.felled - before


## Produktionsfluss für den aktuellen Zustand (inkl. Ereignis-Faktoren).
func flow(state: GameState, mods: Economy.Modifiers = null) -> Flow:
	var m: Economy.Modifiers = mods if mods != null else eco.modifiers(state)
	var f: Flow = Flow.new()
	var ev: float = eco.event_rate_mult(state)
	var price: float = eco.price_per_tree(state, m)
	var speed: float = ChainPull.speed(defs, state)
	for i: int in defs.producers.size():
		var p: Defs.ProducerDef = defs.producers[i]
		var unit_rate: float = eco.producer_unit_rate(state, p.id, m) * ev
		if p.live_only and p.replication_doubling_s <= 0.0:
			unit_rate *= speed
		var unit_income: float = unit_rate * price * p.price_factor * m.producer_price_mult[i]
		var n: float = eco.units(state, p.id)
		# Tempo 0 (Kettenriss mit Stillstand): Die Einheiten fällen konstant weiter.
		if p.replication_doubling_s > 0.0 and speed > 0.0:
			f.rep_index.append(i)
			f.rep_n0.append(n)
			f.rep_cap.append(maxf(p.replication_max_units, n))
			f.rep_doubling_s.append(p.replication_doubling_s / speed)
			f.rep_unit_rate.append(unit_rate)
			f.rep_unit_income.append(unit_income)
		else:
			f.const_trees += unit_rate * n
			f.const_income += unit_income * n
	# Zweite Runde: erzeugte Einheiten wachsen linear (Ziele replizieren nie, siehe Defs).
	for i: int in defs.producers.size():
		var p: Defs.ProducerDef = defs.producers[i]
		if p.spawns_producer == "":
			continue
		var k: int = defs.producer_index(p.spawns_producer)
		var tgt: Defs.ProducerDef = defs.producers[k]
		var s: float = eco.spawn_rate(state, p.id, m)
		var tgt_rate: float = eco.producer_unit_rate(state, tgt.id, m) * ev
		f.spawn_target.append(k)
		f.spawn_units_per_s.append(s)
		f.lin_trees += tgt_rate * s
		f.lin_income += tgt_rate * price * tgt.price_factor * m.producer_price_mult[k] * s
	return f


## Sekunden bis zum nächsten Zustandswechsel durch Ereignisse (INF, wenn keiner ansteht).
func time_to_next_event(state: GameState) -> float:
	var t: float = INF
	if state.inspector_bonus_s > 0.0:
		t = minf(t, state.inspector_bonus_s)
	if _inspector_unlocked(state):
		t = minf(
			t,
			state.inspector_visible_s if state.inspector_visible_s > 0.0 else state.inspector_next_s
		)
	if _resistance_unlocked(state) and state.resistance_kind == "":
		t = minf(t, state.resistance_next_s)
	if state.resistance_kind != "" and state.resistance_left_s > 0.0:
		t = minf(t, state.resistance_left_s)
	if state.pull_snap_s > 0.0:
		t = minf(t, state.pull_snap_s)
	t = minf(t, ChainPull.time_to_band_drop(defs, state.pull_tension))
	if Factory.enabled(defs):
		# Schichtmeldung des Werks (M5.7): Auslastung neu, Preis danach konstant bis zur nächsten.
		t = minf(t, state.factory.latch_left_s)
	return maxf(t, 0.0)


## Klick auf den sichtbaren Umweltprüfer („Bestechung“): startet den zeitlich begrenzten
## Bonus (setzt die Restzeit neu, stapelt nicht). false, wenn keiner sichtbar ist.
func click_inspector(state: GameState) -> bool:
	if state.inspector_visible_s <= 0.0:
		return false
	state.inspector_visible_s = 0.0
	state.inspector_bonus_s = defs.inspector.bonus_duration_s
	state.inspector_bribes += 1
	return true


## true, wenn der Umweltprüfer gerade anklickbar ist.
func is_inspector_visible(state: GameState) -> bool:
	return state.inspector_visible_s > 0.0


## Umweltprüfer: Beim Erscheinen Ort und Bezugsspieler festlegen (reihum über die Spieler,
## Abweichung vom Blick aus einem Hash von Welt-Seed und Auftritt, Regel R5). true, wenn er
## gerade neu platziert wurde (die Partie meldet das als Ereignis).
func place_inspector(state: GameState) -> bool:
	if state.inspector_visible_s <= 0.0:
		state.inspector_player = ""
		return false
	if state.inspector_player != "" or state.players.is_empty():
		return false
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
	return true


## Startet einen Widerstand der Art [param kind_id] (Restzeit bei Arten, die sich von selbst
## erledigen). false bei unbekannter Art. Für die Zufallsauswahl und für Werkzeuge.
func start_resistance(state: GameState, kind_id: String) -> bool:
	var k: Defs.ResistanceKindDef = defs.get_resistance_kind(kind_id)
	if k == null:
		return false
	state.resistance_kind = k.id
	state.resistance_left_s = k.duration_s
	state.resistances_faced += 1
	return true


## Widerstandsarten, die beim aktuellen Stand auftreten können (eigene Voraussetzung erfüllt).
func eligible_resistance_kinds(state: GameState) -> Array[Defs.ResistanceKindDef]:
	var out: Array[Defs.ResistanceKindDef] = []
	for k: Defs.ResistanceKindDef in defs.resistance.kinds:
		if k.req_producer == "" or state.get_bought(k.req_producer) >= k.req_count:
			out.append(k)
	return out


# --- Kettenzug-Finale -----------------------------------------------------------------------


## true, solange das aktive Finale läuft: Finale-Daten vorhanden, Kettenrodung im Einsatz, Wald
## nicht leer und noch Urwald zu fällen ([method urwald_exhausted]).
func is_finale_active(state: GameState) -> bool:
	return (
		defs.finale.enabled
		and live_only_active(state)
		and not is_finished(state)
		and not urwald_exhausted(state)
	)


## true, wenn der Urwald erschöpft ist (F am Urwald-Ende, FORTSCHRITT 7.5): Die Crews und der
## Kettenzug haben nichts mehr zu fällen, nur die Plantage bringt das Ziel; das Finale ist
## vorbei, offline läuft die Wirtschaft wieder.
func urwald_exhausted(state: GameState) -> bool:
	var k: Concession = eco.concession(state)
	return k.goal_mult > 1.0 and state.felled >= k.urwald_cap() * (1.0 - 1.0e-9)


## Merkt sich den Beginn des Finales (Spielzeit bei der ersten Kettenrodung). true, wenn es gerade
## begonnen hat.
func mark_finale(state: GameState) -> bool:
	if state.finale_start_s >= 0.0 or not live_only_active(state):
		return false
	state.finale_start_s = state.play_time_s
	return true


## [param clicks] Klicks heizen die Replikation an (Plan 2.6: „Überhitzen“ mit Risiko).
## Erreicht die Wärmelast 1, greift die Kettenriss (Rückgabe true). Außerhalb des
## Finales und während der Kettenriss bewirken Klicks hier nichts.
func overclock(state: GameState, clicks: int) -> bool:
	if clicks <= 0 or state.pull_snap_s > 0.0 or not is_finale_active(state):
		return false
	state.pull_tension += clicks * defs.finale.heat_per_click
	if state.pull_tension < ChainPull.OVERHEAT:
		return false
	state.pull_tension = 0.0
	state.pull_snap_s = defs.finale.shutdown_s
	state.pull_snaps += 1
	return true


# --- Offline --------------------------------------------------------------------------


## Rechnet die Zeit seit [member GameState.last_saved_unix] bis [param now_unix] analytisch
## nach (Plan 3.3): dt = clamp(jetzt − last_saved, 0, max_seconds), Effizienz laut Defs,
## keine Käufe, Kettenzug-Phase pausiert. Setzt last_saved_unix auf now_unix, damit ein
## erneuter Aufruf nichts doppelt gutschreibt.
func apply_offline(state: GameState, now_unix: float) -> OfflineResult:
	if not is_finite(now_unix):
		return OfflineResult.new()
	var away: float = now_unix - state.last_saved_unix
	state.last_saved_unix = now_unix
	var r: OfflineResult = integrate_offline(state, away)
	r.seconds_away = away
	return r


## Offline-Fortschritt für [param seconds] Sekunden Abwesenheit (wird auf 0..max_seconds
## begrenzt). 50 % Effizienz heißt: Produktion UND P8 -> P7 laufen mit halbem Tempo; das ist
## exakt dasselbe wie volle Leistung über die halbe Zeit. Ereignisse laufen offline nicht:
## Der Umweltprüfer-Bonus wirkt nicht und läuft in Echtzeit ab, Ereignis-Timer bleiben
## stehen. Ein aktiver Widerstand ohne Ablaufzeit bremst die ganze Spanne; einer mit
## Ablaufzeit nur bis zu seinem Ende: Die Spanne wird dort geteilt, der Rest läuft mit
## dem Fluss ohne Widerstand.
func integrate_offline(state: GameState, seconds: float) -> OfflineResult:
	var r: OfflineResult = OfflineResult.new()
	r.seconds_away = seconds
	r.seconds_counted = (
		clampf(seconds, 0.0, defs.offline.max_seconds) if is_finite(seconds) else 0.0
	)
	var bonus_left: float = maxf(state.inspector_bonus_s - r.seconds_counted, 0.0)
	state.inspector_visible_s = maxf(state.inspector_visible_s - r.seconds_counted, 0.0)
	# Bonus und Prüfer laufen in Echtzeit ab, auch wenn danach nichts produziert wird
	# (Spielende, P10 aktiv): sonst überlebte der Bonus die Abwesenheit.
	state.inspector_bonus_s = bonus_left
	# Ebenso die Wärmelast und die Kettenriss des Finales.
	if r.seconds_counted > 0.0:
		state.pull_tension = 0.0
		state.pull_snap_s = 0.0
	var blocked: bool = r.seconds_counted <= 0.0 or is_finished(state)
	if not blocked and live_only_active(state) and not urwald_exhausted(state):
		r.paused_live_only = true
		blocked = true
	if blocked:
		_expire_timed_resistance(state, r.seconds_counted)
		return r
	var eff: float = defs.offline.efficiency
	r.effective_seconds = r.seconds_counted * eff
	var felled_before: float = state.felled
	var earned_before: float = state.total_earned
	var delivered_before: float = state.progress.piles.delivered_st
	var rush_before: float = state.progress.piles.subcontracted_value
	var harvested_before: int = state.progress.plantation.harvested
	var produced_before: Dictionary[String, float] = {}
	for id: String in state.produced:
		produced_before[id] = state.produced[id]
	_clock0 = state.sim_tick
	_clock_s = 0.0
	# Teilspanne mit dem aktuellen Widerstand (bis zu seinem Ablauf), dann der Rest.
	var first_s: float = r.seconds_counted
	if state.resistance_kind != "" and state.resistance_left_s > 0.0:
		first_s = minf(state.resistance_left_s, r.seconds_counted)
	var cap: float = goal_cap(state) - OFFLINE_MIN_REMAINING
	# Der Bonus wirkt offline nicht: für die Fluss-Berechnung ausschalten.
	state.inspector_bonus_s = 0.0
	r.stopped_before_end = not _advance_offline(state, first_s, eff, cap)
	_expire_timed_resistance(state, r.seconds_counted)
	var rest_s: float = r.seconds_counted - first_s
	if not r.stopped_before_end and rest_s > 0.0:
		r.stopped_before_end = not _advance_offline(state, rest_s, eff, cap)
	state.inspector_bonus_s = bonus_left
	# Die Plantage altert mit: Die Spielzeit der Spanne geht in den Takt (sonst blieben Lose jung).
	if state.progress.plantation.lots.size() > 0 or haul.forest_on(state):
		state.sim_tick += floori(_clock_s / TICK_DT + 1e-6)
	r.felled = state.felled - felled_before
	r.earned = state.total_earned - earned_before
	r.delivered_st = state.progress.piles.delivered_st - delivered_before
	r.rush_value = state.progress.piles.subcontracted_value - rush_before
	r.harvested = state.progress.plantation.harvested - harvested_before
	for id: String in state.produced:
		var delta: float = state.produced[id] - produced_before.get(id, 0.0)
		if delta > 0.0:
			r.produced[id] = delta
	return r


## Offline-Spanne von [param real_s] Sekunden mit Effizienz [param eff] (Produktion über
## real_s · eff). Mit Werk (M5.7) in Abschnitten bis zur nächsten Schichtmeldung (10 s Echtzeit,
## 2 h ≤ 720 Abschnitte): Die Auslastung folgt den Weltstämmen, gebaut wird offline nie. Mit
## Abholern oder Plantage ([HaulSim]) in Abschnitten bis zur nächsten Ereignisgrenze (Rückstand
## leer, Notabholung, Schichtmeldung); Abholung und Wachstum laufen in Produktionszeit. Gibt
## false zurück, wenn kurz vor dem Ende angehalten wurde.
func _advance_offline(state: GameState, real_s: float, eff: float, felled_cap: float) -> bool:
	if haul.tracks(state):
		return _advance_offline_haul(state, real_s, eff, felled_cap)
	if not _factory_tracks(state):
		var h: float = real_s * eff
		return _advance(state, flow(state), h, felled_cap) >= h
	var left: float = real_s
	var segments: int = 0
	while left > 1e-9 and segments < MAX_SEGMENTS:
		segments += 1
		if state.factory.latch_left_s <= 1e-9:
			eco.factory_latch(state)
		var chunk: float = minf(left, state.factory.latch_left_s)
		var h: float = chunk * eff
		var used: float = _advance(state, flow(state), h, felled_cap)
		state.factory.latch_left_s -= chunk
		left -= chunk
		if used < h:
			return false
	return true


## Offline-Abschnitte mit Logistik: wie [method tick], Zeit mit Effizienz [param eff].
func _advance_offline_haul(state: GameState, real_s: float, eff: float, felled_cap: float) -> bool:
	if not eff > 0.0:
		return true
	var m: Economy.Modifiers = eco.modifiers(state)
	var fac: bool = _factory_tracks(state)
	var left: float = real_s * eff
	var segments: int = 0
	while left > 1e-9 and segments < MAX_SEGMENTS:
		segments += 1
		var h: float = left
		if fac:
			if state.factory.latch_left_s <= 1e-9:
				eco.factory_latch(state)
			h = minf(h, state.factory.latch_left_s * eff)
		var fl: Flow = flow(state, m)
		h = minf(h, haul.boundary(state, m, fl.trees_at, fl.rate_at_start(), h))
		var used: float = _advance(state, fl, h, felled_cap, m)
		if fac:
			state.factory.latch_left_s -= used / eff
		left -= used
		if used < h:
			return false
	return true


## true, wenn die Schichtmeldung offline etwas ändern kann (Werk mit Kapazität oder Auslastung).
func _factory_tracks(state: GameState) -> bool:
	if not Factory.enabled(defs):
		return false
	for k: int in range(1, state.factory.cap.size()):
		if state.factory.cap[k] > 0.0 or state.factory.u[k] > 0.0:
			return true
	return false


## Lässt einen Widerstand mit Ablaufzeit (z. B. den Nachrichtenzyklus) um [param seconds]
## Echtzeit ablaufen und beendet ihn, wenn die Zeit um ist.
func _expire_timed_resistance(state: GameState, seconds: float) -> void:
	if state.resistance_kind == "" or not state.resistance_left_s > 0.0 or not seconds > 0.0:
		return
	state.resistance_left_s -= seconds
	if state.resistance_left_s <= 0.0:
		state.resistance_kind = ""
		state.resistance_left_s = 0.0


## true, wenn ein Live-only-Produzent (P10) Einheiten hat: Dann pausiert offline alles.
func live_only_active(state: GameState) -> bool:
	for p: Defs.ProducerDef in defs.producers:
		if p.live_only and eco.units(state, p.id) > 0.0:
			return true
	return false


# --- intern ---------------------------------------------------------------------------


## Integriert [param f] über höchstens [param h] Sekunden, hält aber an, sobald gefällt den
## Wert [param felled_cap] erreicht (dann steht gefällt exakt darauf). Gibt die tatsächlich
## vergangene Zeit zurück.
func _advance(
	state: GameState, f: Flow, h: float, felled_cap: float, mods: Economy.Modifiers = null
) -> float:
	if not h > 0.0:
		return 0.0
	# Der Urwald ist endlich: Die Crews fällen höchstens bis zum Urwald-Ende; danach liefert nur
	# noch die Plantage (FORTSCHRITT 7.5).
	var cap: float = minf(felled_cap, eco.concession(state).urwald_cap())
	var u_limited: bool = cap < felled_cap
	var limit: float = cap - state.felled
	if limit <= 0.0:
		var open_goal: bool = felled_cap - state.felled > 0.0
		return _idle_advance(state, h, felled_cap, mods) if u_limited and open_goal else 0.0
	var t: float = h
	var trees: float = f.trees_at(h)
	var hit: bool = trees >= limit
	if hit:
		t = _time_to_reach(f, limit, h)
	var income: float = f.income_at(t)
	var f0: float = state.felled
	state.felled = cap if hit else minf(state.felled + trees, cap)
	var pay: float = _book(state, f, mods, income, t, f0, felled_cap)
	state.capital += pay
	state.total_earned += pay
	for j: int in f.spawn_target.size():
		var id: String = defs.producers[f.spawn_target[j]].id
		state.produced[id] = state.get_produced(id) + f.spawn_units_per_s[j] * t
	for j: int in f.rep_index.size():
		var p: Defs.ProducerDef = defs.producers[f.rep_index[j]]
		var n: float = Flow.rep_units(f.rep_n0[j], f.rep_cap[j], f.rep_doubling_s[j], t)
		var extra: float = n - float(state.get_bought(p.id))
		if extra > 0.0:
			state.produced[p.id] = extra
	if hit and u_limited and t < h:
		t += _idle_advance(state, h - t, felled_cap, mods)
	return t


## Abschnitt ohne Crew-Fällung (Urwald erschöpft): nur Plantage und Abholer laufen weiter.
func _idle_advance(state: GameState, h: float, felled_cap: float, mods: Economy.Modifiers) -> float:
	var pay: float = _book(state, Flow.new(), mods, 0.0, h, state.felled, felled_cap)
	state.capital += pay
	state.total_earned += pay
	return h


## Einnahmen eines Abschnitts (Logistik und Plantage, [HaulSim]) und Uhr. Ohne Abholer-Daten und
## Plantage unverändert [param income] (bitgleich zum Stand vor B2).
func _book(
	state: GameState,
	f: Flow,
	mods: Economy.Modifiers,
	income: float,
	t: float,
	f0: float,
	felled_cap: float
) -> float:
	var forest: bool = haul.forest_on(state)
	if not haul.active():
		return income
	var m: Economy.Modifiers = mods if mods != null else eco.modifiers(state)
	var direct: float = 0.0
	if forest:
		direct = haul.plantation_step(state, m, t, _clock0, _clock_s)
	var pay: float = income
	if haul.routes(state, m):
		var price: float = eco.price_per_tree(state, m)
		pay = haul.settle(state, m, income, t, f.rate_at_start(), f0, price)
	var tick0: int = _clock0 + floori(_clock_s / TICK_DT + 1e-6)
	_clock_s += t
	var tick1: int = _clock0 + floori(_clock_s / TICK_DT + 1e-6)
	var conc: Concession = eco.concession(state)
	haul.front_log(state, tick0, tick1, conc.world_felled(f0), conc.world_felled(state.felled))
	if forest:
		haul.apply_plant_world(state, felled_cap)
	return pay + direct


## Kleinstes t in (0, h] mit trees_at(t) >= limit (Bisektion; trees_at ist monoton).
func _time_to_reach(f: Flow, limit: float, h: float) -> float:
	var lo: float = 0.0
	var hi: float = h
	for i: int in BISECT_STEPS:
		var mid: float = (lo + hi) * 0.5
		if mid <= lo or mid >= hi:
			break
		if f.trees_at(mid) >= limit:
			hi = mid
		else:
			lo = mid
	return hi


func _advance_events(state: GameState, h: float, mods: Economy.Modifiers = null) -> void:
	if Factory.enabled(defs):
		state.factory.latch_left_s -= h
		if state.factory.latch_left_s <= 1e-9:
			eco.factory_latch(state, mods)
	if state.inspector_bonus_s > 0.0:
		state.inspector_bonus_s = maxf(state.inspector_bonus_s - h, 0.0)
	if _inspector_unlocked(state):
		if state.inspector_visible_s > 0.0:
			# Nicht angeklickt: verschwindet nach visible_s wieder.
			state.inspector_visible_s = maxf(state.inspector_visible_s - h, 0.0)
		else:
			state.inspector_next_s -= h
			if state.inspector_next_s <= 0.0:
				state.inspector_visible_s = defs.inspector.visible_s
				state.inspector_next_s = rng.randf_range(
					defs.inspector.interval_min_s, defs.inspector.interval_max_s
				)
	if state.resistance_kind != "" and state.resistance_left_s > 0.0:
		# Erledigt sich von selbst (z. B. Nachrichtenzyklus); der nächste Timer läuft danach.
		state.resistance_left_s -= h
		if state.resistance_left_s <= 1e-9:
			state.resistance_kind = ""
			state.resistance_left_s = 0.0
	elif _resistance_unlocked(state) and state.resistance_kind == "":
		state.resistance_next_s -= h
		if state.resistance_next_s <= 0.0:
			var kinds: Array[Defs.ResistanceKindDef] = eligible_resistance_kinds(state)
			if not kinds.is_empty():
				var pick: Defs.ResistanceKindDef = kinds[rng.randi_range(0, kinds.size() - 1)]
				if _staff_lets_through(state, pick.id):
					start_resistance(state, pick.id)
			state.resistance_next_s = rng.randf_range(
				defs.resistance.interval_min_s, defs.resistance.interval_max_s
			)
	ChainPull.cool(defs, state, h)


## Personal macht Proteste und Presse an der Front seltener (M6 Teil 2, `incidents.resistance_map`):
## true, wenn der Widerstand [param kind_id] beginnen darf. Ohne Zuweisung (und für nicht
## zugeordnete
## Widerstände) ruft das keinen Zufall ab: der Verlauf bleibt wie vor M6.
func _staff_lets_through(state: GameState, kind_id: String) -> bool:
	var cat: String = defs.incidents.resistance_map.get(kind_id, "")
	if cat == "" or state.progress.roster.count() == 0:
		return true
	var host: PlayerState = state.host()
	var pm: int = StaffEffects.incident_pm(defs, state, cat, Vector2(host.x, host.z))
	return pm >= 1000 or rng.randf() * 1000.0 < float(pm)


func _inspector_unlocked(state: GameState) -> bool:
	var ins: Defs.InspectorDef = defs.inspector
	return ins.req_producer == "" or state.get_bought(ins.req_producer) >= ins.req_count


func _resistance_unlocked(state: GameState) -> bool:
	var res: Defs.ResistanceDef = defs.resistance
	return res.req_producer == "" or state.get_bought(res.req_producer) >= res.req_count

class_name BalanceRunner
extends RefCounted
## Spielt ein Spieler-Profil gegen die echte Core-Logik durch (Plan 2.3, verify.sh Schritt 5;
## M5.8: Durchlauf 10–40 h, `docs/FORTSCHRITT.md` 12).
##
## Zeit läuft über [method Simulation.tick] (exakt für jedes dt). Kaufentscheidungen fallen
## nur zwischen zwei Schritten; Schritte sind höchstens [constant SAMPLE_S] lang, beim
## anwesenden Profil höchstens [member Profile.max_step_s]. Die Eigenleistung rechnet
## [BalanceHand] (Klicks × Ausdauer-Duty, Charakter, Gym, Boosts) mit [method Economy.click_many].
## Alles ist deterministisch (fester Seed).
##
## Kaufnutzen: Zuwachs des Einkommens pro Sekunde (Produktion, gemittelt über
## [constant VALUE_HORIZON_S] mit der geschlossenen Form aus [method Simulation.flow], plus
## Eigenleistung des Profils). Der gierige Käufer wählt die kleinste Summe aus Wartezeit bis
## bezahlbar und Amortisationszeit (Kosten / Zuwachs). Charakter-Fertigkeiten, Ausrüstung und
## Fahrzeuge kauft er wie Komfort-Käufe (siehe [constant COMFORT_SHARE]).

const KIND_PRODUCER: int = 0
const KIND_UPGRADE: int = 1
const KIND_TOOL: int = 2
const KIND_REFINEMENT: int = 3
const KIND_VEHICLE: int = 4
const KIND_GEAR: int = 5
const KIND_HIRE: int = 6
const KIND_NAMES: PackedStringArray = [
	"producer", "upgrade", "tool", "refinement", "vehicle", "gear", "hire"
]

## Abstand der CSV-Stützstellen und größter Zeitschritt in Sekunden.
const SAMPLE_S: float = 60.0
## Zeitraum, über den das Einkommen für den Kaufnutzen gemittelt wird (P8->P7, P10).
const VALUE_HORIZON_S: float = 600.0
## Startrate: so lange nach dem ersten Kauf eines Produzenten gemessen.
const START_RATE_AT_S: float = 60.0
const MIN_STEP_S: float = 0.1
## Komfort-Käufe (Fahrzeuge, Ausrüstung, Charakter-Fertigkeiten, Abholservice): gekauft, sobald
## sie höchstens diesen Anteil des Kapitals kosten; gierige Profile sparen darauf, wenn das
## Einkommen sie binnen [constant COMFORT_SAVE_S] s bezahlt.
const COMFORT_SHARE: float = 0.2
const COMFORT_SAVE_S: float = 120.0
## Werk (M5.7): Vollausbau, sobald er höchstens diesen Anteil des Kapitals kostet.
const FULL_CAPITAL_SHARE: float = 0.2
## G1: Fenster für den Anteil der Eigenleistung (s).
const SHARE_WINDOW_S: float = 1800.0

const CSV_HEADER: PackedStringArray = [
	"t_s",
	"t_h",
	"felled",
	"progress",
	"trees_per_s",
	"hand_trees_per_s",
	"price_per_tree",
	"capital",
	"auto_income_per_s",
	"hand_income_per_s",
	"hand_share",
	"purchases",
	"tier",
	"rank",
	"duty",
	"sp_max",
	"lvl_str",
	"lvl_sta",
	"lvl_spd",
	"consumable_spend",
	"gym_s",
	"world_felled",
	"world_factor",
	"wS",
	"u_top",
	"phi",
	"factory_spend",
]

var defs: Defs
var eco: Economy
var sim: Simulation
var profile: Profile
var state: GameState
var result: Result
var hand: BalanceHand
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var conc: Concession

var _mods: Economy.Modifiers
var _ignored: Dictionary[String, bool] = {}
var _click_acc: float = 0.0
var _next_landmark: int = 0
var _last_purchase_s: float = 0.0
var _last_affordable_s: float = 0.0
var _refined_at: Dictionary[int, float] = {}
var _skip_full: Dictionary[int, bool] = {}
var _built: Dictionary[String, bool] = {}
var _throttle_s: float = 0.0
var _held_pay: float = 0.0
## Laufendes G1-Fenster: Ende, Hand- und Crew-Einkommen.
var _win_end: float = SHARE_WINDOW_S
var _win_hand: float = 0.0
var _win_auto: float = 0.0
## Sitzungen (Profil „normal“): Ende der laufenden Sitzung.
var _session_end: float = INF
## idle: Ende der Handarbeit nach dem letzten Besuch.
var _play_until: float = -1.0


## Einstellungen eines Spieler-Profils (`docs/FORTSCHRITT.md` 12.2).
class Profile:
	extends RefCounted
	var name: String = ""
	## Klicks pro Sekunde bis [member early_s], danach [member clicks_late].
	var clicks_early: float = 0.0
	var clicks_late: float = 0.0
	## Anteil der Klicks mit Baum in Reichweite (Laufwege zwischen Bäumen).
	var click_duty: float = 0.85
	var early_s: float = 3600.0
	## Klickt nur bis zum ersten Produzenten (idle, nur Automatik), mit dieser Rate; danach
	## höchstens [member visit_play_s] Sekunden nach jedem Besuch (idle: „spielt kurz mit“).
	var hand_until_p1: bool = false
	var visit_play_s: float = 0.0
	## Abstand zwischen zwei Besuchen (gleichverteilt). 0 = ständig da.
	var check_min_s: float = 0.0
	var check_max_s: float = 0.0
	## Größter Zeitschritt, solange der Spieler da ist.
	var max_step_s: float = 15.0
	var greedy: bool = true
	var inspector_click_prob: float = 0.0
	var ignore_upgrade_prob: float = 0.0
	var expensive_prob: float = 0.0
	var impulse_prob: float = 0.0
	var max_buys_per_check: int = 100_000
	var max_time_s: float = 45.0 * 3600.0
	var rng_seed: int = 1
	var finale_target_heat: float = 0.0
	var finale_step_s: float = 0.5
	var finale_burst_min: int = 0
	var finale_burst_max: int = 0
	var stop_after_tier: int = -1
	## Werk (M5.7): baut Musterwerke, mit Verzug, lässt Vollausbauten aus.
	var builds: bool = true
	var build_delay_s: float = 0.0
	var skip_full_prob: float = 0.0
	## Kaufverhalten (M5.8): Produzenten/Effizienz kaufen („nur Charakter“: nie), Charakter-Pfad,
	## Ausrüstung und Gym-Abo kaufen („nur Automatik“: nie).
	var buys_crews: bool = true
	var buys_character: bool = true
	## Forst-Personal und -Knoten (FORTSCHRITT 7.5): keine Belegschaft; „nur Charakter“ braucht sie.
	var buys_forest: bool = true
	## Gym-Plan: alle every_s für len_s (bis early_until_s), danach die späten Werte (0 = nie).
	var gym_every_early_s: float = 0.0
	var gym_len_early_s: float = 0.0
	var gym_early_until_s: float = 2.0 * 3600.0
	var gym_every_late_s: float = 0.0
	var gym_len_late_s: float = 0.0
	## Boosts: Bier (Anzahl auf einmal), Zigarette; höchstens dieser Anteil des Kapitals.
	var beer: bool = false
	var beer_binge: int = 1
	var smokes: bool = false
	var beer_share: float = 0.01
	## Sitzungen: so lange spielen, dann Pause (offline, 2 h zu 50 % gezählt). 0 = am Stück.
	var session_s: float = 0.0
	var pause_s: float = 0.0


class Candidate:
	extends RefCounted
	var kind: int = 0
	var id: String = ""
	var cost: float = 0.0
	var gain: float = 0.0
	var score: float = INF


## Zustand beim ersten Kauf einer Produzentenstufe (vor dem Kauf gemessen).
class Unlock:
	extends RefCounted
	var tier: int = 0
	var producer_id: String = ""
	var t_s: float = -1.0
	var trees_per_s: float = 0.0
	var price_per_tree: float = 0.0
	var income_per_s: float = 0.0
	var progress: float = 0.0
	var capital: float = 0.0


## Ergebnis eines Durchlaufs.
class Result:
	extends RefCounted
	var profile: String = ""
	var finished: bool = false
	var total_s: float = 0.0
	var first_purchase_s: float = -1.0
	var first_tool_s: float = -1.0
	var hand_trees: float = 0.0
	var first_tree_s: float = -1.0
	var upgrade_affordable_trees: float = -1.0
	var upgrade_affordable_s: float = -1.0
	var tool_buy_s: Dictionary[String, float] = {}
	var first_producer_s: float = -1.0
	var unlocks: Array[Unlock] = []
	var max_capital: float = 0.0
	var start_rate: float = -1.0
	var start_income: float = -1.0
	var max_capital_before_last: float = 0.0
	## Längste Zeit ohne bezahlbares Angebot in der ersten Stunde bzw. danach (vor P10).
	var max_no_affordable_early_s: float = 0.0
	var max_no_affordable_s: float = 0.0
	var max_no_affordable_at_s: float = 0.0
	var max_purchase_gap_s: float = 0.0
	var purchases: int = 0
	var purchases_by_kind: PackedInt32Array = [0, 0, 0, 0, 0, 0, 0]
	var vehicle_buy_s: Dictionary[String, float] = {}
	var landmark_times: PackedFloat64Array = []
	var inspector_clicks: int = 0
	var resistances_paid: int = 0
	var clicks: int = 0
	var finale_clicks: int = 0
	var finale_shutdowns: int = 0
	var max_world_rate: float = 0.0
	var min_world_rate_after_p3: float = INF
	var world_felled_end: float = 0.0
	## Plantagen-Kreislauf (7.5): Urwald erschöpft ab (−1 = nie), Plantagenernte am Ende (Ä).
	var urwald_gone_s: float = -1.0
	var plant_world_end: float = 0.0
	var factory_spend: float = 0.0
	var total_spend: float = 0.0
	var spend_before_p10: float = 0.0
	var factory_spend_before_p10: float = 0.0
	var u_top_weighted: float = 0.0
	var u_top_time: float = 0.0
	var max_throttle_s: float = 0.0
	var build_s: Dictionary[String, float] = {}
	var log_service_s: float = -1.0
	var hand_earned: float = 0.0
	## M5.8: Einkommen von Hand und von den Crews (gesamt), G1-Fenster [ende, hand, crews],
	## Charakter-Stufen (Kraft bei 1,3 h und bei P5, Ende), Ausdauer (G6), Boosts (G11), Gym.
	var hand_income: float = 0.0
	var auto_income: float = 0.0
	var windows: Array[PackedFloat64Array] = []
	var str_at_1_3h: int = -1
	var str_at_p5: int = -1
	var levels_end: PackedInt32Array = [0, 0, 0]
	var duty_mean: float = 1.0
	var exhaustions_30min: float = 0.0
	var exhausted_share: float = 0.0
	var consumable_spend: float = 0.0
	var gym_s: float = 0.0
	var crews_bought: int = 0
	var skill_spend: float = 0.0
	var rows: Array[PackedFloat64Array] = []
	## Abholer und Plantage (M5.8 B2): Zähler für G8 bis G10.
	var haul: BalanceHaulStats = BalanceHaulStats.new()

	func unlock_s(tier: int) -> float:
		return unlocks[tier].t_s if tier >= 0 and tier < unlocks.size() else -1.0

	## Zeitpunkt, ab dem die Crews im 30-min-Mittel mindestens so viel einbringen wie die Hand
	## (Kipppunkt, G1; −1 = nie).
	func tipping_s() -> float:
		for w: PackedFloat64Array in windows:
			if w[2] >= w[1] and w[2] > 0.0:
				return w[0]
		return -1.0

	## Anteil der Hand im 30-min-Fenster, das [param t] enthält (−1 = unbekannt).
	func hand_share_at(t: float) -> float:
		for w: PackedFloat64Array in windows:
			if t <= w[0]:
				return w[1] / maxf(w[1] + w[2], 1e-12)
		return -1.0


func _init(p_defs: Defs, p_profile: Profile) -> void:
	defs = p_defs
	profile = p_profile
	eco = Economy.new(defs)
	conc = Concession.from_defs(defs)
	sim = Simulation.new(defs, profile.rng_seed)
	rng.seed = profile.rng_seed * 7919 + 17


static func make_profile(name: String) -> Profile:
	return BalanceProfiles.make(name)


## Spielt bis zum Spielende oder [member Profile.max_time_s] und gibt das Ergebnis zurück.
func run() -> Result:
	state = GameState.new_game(defs)
	result = Result.new()
	result.profile = profile.name
	hand = BalanceHand.new(defs, eco, state, profile)
	for i: int in defs.producers.size():
		var u: Unlock = Unlock.new()
		u.tier = i
		u.producer_id = defs.producers[i].id
		result.unlocks.append(u)
	for u: Defs.UpgradeDef in defs.upgrades:
		# Der Forst-Einstieg ist Pflicht (ohne Plantage endet der Urwald vor dem Ziel).
		if rng.randf() < profile.ignore_upgrade_prob and not BalanceForestry.is_gate(u):
			_ignored[u.id] = true
	_mods = eco.modifiers(state)
	if profile.session_s > 0.0:
		_session_end = profile.session_s
	var next_check: float = 0.0
	var next_sample: float = 0.0
	while not sim.is_finished(state) and state.play_time_s < profile.max_time_s:
		if profile.stop_after_tier >= 0 and result.unlock_s(profile.stop_after_tier) >= 0.0:
			break
		var t: float = state.play_time_s
		if t >= next_sample - 1e-9:
			_sample()
			next_sample = t + SAMPLE_S
		_track_affordable(t)
		if t >= _session_end - 1e-9:
			_pause()
		if t >= next_check - 1e-9:
			var wait: float = _visit()
			if profile.check_max_s > 0.0 and not _hand_phase():
				next_check = t + rng.randf_range(profile.check_min_s, profile.check_max_s)
				_play_until = t + profile.visit_play_s
			else:
				next_check = t + clampf(wait, MIN_STEP_S, profile.max_step_s)
			if profile.finale_target_heat > 0.0 and BalanceForestry.finale_live(self):
				next_check = minf(next_check, t + profile.finale_step_s)
		var until: float = minf(minf(next_check, next_sample), _session_end)
		if _play_until > t:
			until = minf(until, _play_until)
		if hand.gym_until > t:
			until = minf(until, hand.gym_until)
		_advance(maxf(until - t, MIN_STEP_S))
	result.finished = sim.is_finished(state)
	result.total_s = state.play_time_s
	conc = eco.concession(state)
	result.world_felled_end = conc.world_felled(state.felled)
	result.plant_world_end = state.progress.plant_world
	result.clicks = state.clicks
	result.finale_shutdowns = state.nano_shutdowns
	result.duty_mean = hand.mean_duty()
	result.exhaustions_30min = hand.exhaustions_30min
	result.exhausted_share = hand.exhausted_time / maxf(hand.hand_time, 1.0)
	result.consumable_spend = hand.consumable_spend
	result.gym_s = hand.gym_s
	var cm: Character.Mods = hand.mods()
	for i: int in DefsProgress.STAT_COUNT:
		result.levels_end[i] = Character.level(defs, state.host(), i, cm)
	_close_window()
	_sample()
	return result


# --- Zeit -------------------------------------------------------------------------------


## Klicks pro Sekunde des Profils jetzt (0 im Gym, nach dem Handstart bei idle/nur Automatik).
func _cps() -> float:
	if (
		profile.hand_until_p1
		and result.first_producer_s >= 0.0
		and state.play_time_s >= _play_until
	):
		return 0.0
	if hand != null and hand.gym_until > state.play_time_s:
		return 0.0
	var c: float = (
		profile.clicks_early if state.play_time_s < profile.early_s else profile.clicks_late
	)
	return c * profile.click_duty * _haul_factor()


## Laufweg-Anteil des Handholzes bis zum Abholservice (M5.7 Teil 2, `hand_logs.haul_duty`).
func _haul_factor() -> float:
	return 1.0 - defs.hand_logs.duty(_mods.carry_stage) if _hauling() else 1.0


func _hauling() -> bool:
	return defs.hand_logs.enabled and not _mods.log_service and result.hand_trees >= 1.0


func _hand_phase() -> bool:
	return result.first_producer_s < 0.0


## Sitzungs-Pause (Profil „normal“): offline nach der Offline-Regel, dann nächste Sitzung.
func _pause() -> void:
	var cap0: float = state.capital
	sim.integrate_offline(state, profile.pause_s)
	result.auto_income += state.capital - cap0
	_session_end = state.play_time_s + profile.session_s
	_mods = eco.modifiers(state)


func _advance(dt: float) -> void:
	var gym: bool = hand.in_gym()
	var cps: float = _cps()
	if profile.finale_target_heat > 0.0 and BalanceForestry.finale_live(self):
		_finale_clicks(
			NanoFinale.clicks_to_reach(defs, state.nano_heat, profile.finale_target_heat)
		)
		cps = 0.0
	_track_factory(dt)
	var cap0: float = state.capital
	sim.tick(state, dt, _mods)
	var auto: float = state.capital - cap0
	var hand_pay: float = 0.0
	if gym:
		hand.train(dt)
	elif cps > 0.0 and not sim.is_finished(state):
		hand_pay = _hand_work(cps, dt)
	_account(dt, hand_pay, auto)
	BalanceLogistics.track(self, dt)
	if (
		result.upgrade_affordable_trees < 0.0
		and defs.tools.size() > 1
		and state.capital >= defs.tools[1].cost
	):
		result.upgrade_affordable_trees = result.hand_trees
		result.upgrade_affordable_s = state.play_time_s
	result.max_capital = maxf(result.max_capital, state.capital)
	if result.unlock_s(defs.producers.size() - 1) < 0.0:
		result.max_capital_before_last = maxf(result.max_capital_before_last, state.capital)
	while (
		_next_landmark < defs.landmarks.size()
		and state.felled >= defs.landmarks[_next_landmark].trees
	):
		result.landmark_times.append(state.play_time_s)
		_next_landmark += 1
	Achievements.collect_new(defs, state)
	QuarterlyReport.poll(defs, state)
	Company.update(defs, state)


## Handarbeit für [param dt] s: Treffer bündeln, Handholz bis zum Abholservice beim Händler
## (× Aufschlag) bezahlen, XP verbuchen. Gibt das Hand-Einkommen zurück.
func _hand_work(cps: float, dt: float) -> float:
	var cm: Character.Mods = hand.mods()
	var r: BalanceHand.Rate = hand.rate(cps, cm)
	_click_acc += r.hits * dt
	var n: int = int(_click_acc)
	_click_acc -= n
	var before: float = result.hand_trees
	var cap0: float = state.capital
	var pre: bool = defs.hand_logs.enabled and not _mods.log_service
	var pay: float = eco.click_income(state, _mods, r.mult, r.h) * n if pre else 0.0
	var felled: float = eco.click_many(state, n, _mods, not pre, r.mult, r.h)
	result.hand_trees += felled
	_held_pay += pay
	if not pre or floorf(result.hand_trees) > floorf(before):
		HandLogCommands.credit(state, _held_pay)
		_held_pay = 0.0
	if _hauling() and n > 0:
		var bonus: float = (state.capital - cap0) * (defs.hand_logs.hand_delivery_mult - 1.0)
		state.capital += bonus
		state.total_earned += bonus
		result.hand_earned += state.capital - cap0
	if before < 1.0 and result.hand_trees >= 1.0:
		var frac: float = (1.0 - before) / (result.hand_trees - before)
		result.first_tree_s = state.play_time_s - dt + dt * frac
	sim.overclock(state, n)
	hand.work(r, dt, cm)
	return state.capital - cap0


## Einkommen in die G1-Fenster und Summen buchen; Kraft-Stufe zu den Prüfzeitpunkten merken.
func _account(dt: float, hand_pay: float, auto: float) -> void:
	result.hand_income += maxf(hand_pay, 0.0)
	result.auto_income += maxf(auto, 0.0)
	_win_hand += maxf(hand_pay, 0.0)
	_win_auto += maxf(auto, 0.0)
	if state.play_time_s >= _win_end:
		_close_window()
	if result.str_at_1_3h < 0 and state.play_time_s >= 1.3 * 3600.0:
		result.str_at_1_3h = _level(DefsProgress.STAT_STR)
	if dt < 0.0:
		push_error("BalanceRunner: negativer Schritt")


func _close_window() -> void:
	result.windows.append(PackedFloat64Array([_win_end, _win_hand, _win_auto]))
	_win_end += SHARE_WINDOW_S
	_win_hand = 0.0
	_win_auto = 0.0


func _level(stat: int) -> int:
	return Character.level(defs, state.host(), stat, hand.mods())


func _track_affordable(t: float) -> void:
	var cheapest: float = INF
	for c: Candidate in _candidates(true):
		cheapest = minf(cheapest, c.cost)
	if cheapest <= state.capital or sim.is_finished(state):
		_last_affordable_s = t
	var gap: float = t - _last_affordable_s
	var before_p10: bool = result.unlock_s(defs.producers.size() - 1) < 0.0
	if t <= 3600.0:
		result.max_no_affordable_early_s = maxf(result.max_no_affordable_early_s, gap)
	elif before_p10 and gap > result.max_no_affordable_s:
		result.max_no_affordable_s = gap
		result.max_no_affordable_at_s = t


func _finale_clicks(n: int) -> void:
	if n <= 0:
		return
	eco.click_many(state, n, _mods, true, 1.0)
	sim.overclock(state, n)
	result.finale_clicks += n


# --- Besuch: Ereignisse und Käufe ----------------------------------------------------------


func _visit() -> float:
	if profile.finale_burst_max > 0 and BalanceForestry.finale_live(self):
		_finale_clicks(rng.randi_range(profile.finale_burst_min, profile.finale_burst_max))
	if sim.is_inspector_visible(state) and rng.randf() < profile.inspector_click_prob:
		if sim.click_inspector(state):
			result.inspector_clicks += 1
	if state.resistance_kind != "":
		if eco.pay_resistance(state):
			result.resistances_paid += 1
		else:
			return profile.max_step_s
	if hand.boosts() > 0.0:
		_note_purchase()
	var building: float = _build_factory()
	if building > 0.0:
		return building
	var saving: float = _buy_comfort()
	if saving > 0.0:
		return saving
	if profile.greedy:
		return _buy_greedy()
	_buy_clumsy()
	return profile.max_step_s


## Komfort-Käufe (siehe [constant COMFORT_SHARE]): Fahrzeuge, Ausrüstung, Charakter-Fertigkeiten,
## Abholservice. Gibt die Wartezeit zurück, wenn ein gieriges Profil darauf spart, sonst 0.
func _buy_comfort() -> float:
	for c: Candidate in _candidates(false):
		if not _is_comfort(c):
			continue
		if c.cost <= state.capital * COMFORT_SHARE or (profile.greedy and c.cost <= state.capital):
			_buy(c)
			continue
		if not profile.greedy or c.kind == KIND_UPGRADE and not _is_service(c.id):
			continue
		var income: float = _income()
		if income > 0.0 and (c.cost - state.capital) / income <= COMFORT_SAVE_S:
			return clampf((c.cost - state.capital) / income, MIN_STEP_S, profile.max_step_s)
	return 0.0


func _is_comfort(c: Candidate) -> bool:
	match c.kind:
		KIND_VEHICLE, KIND_GEAR:
			return true
		KIND_PRODUCER:
			# Neugier: Die erste Einheit einer neuen Stufe kauft jedes Profil, sobald es sie
			# bezahlen kann (die Crews der ersten Stufen sind bewusst schwach, `docs/FORTSCHRITT.md`
			# 4.5; der Amortisations-Vergleich allein fände sie erst Stunden später).
			return state.get_bought(c.id) == 0
		KIND_UPGRADE:
			var u: Defs.UpgradeDef = defs.get_upgrade(c.id)
			return (
				u.path == DefsProgress.PATH_CHARACTER
				or _is_service(c.id)
				or BalanceForestry.is_gate(u)
			)
		KIND_HIRE:
			return true
	return false


func _is_service(id: String) -> bool:
	return id == SkillHire.HAULER_NODE


func _buy_greedy() -> float:
	for i: int in profile.max_buys_per_check:
		var best: Candidate = _best_candidate()
		if best == null:
			return profile.max_step_s
		if best.cost > state.capital:
			var income: float = _income()
			return (best.cost - state.capital) / income if income > 0.0 else profile.max_step_s
		_buy(best)
	return 0.0


func _buy_clumsy() -> void:
	for i: int in profile.max_buys_per_check:
		if rng.randf() < profile.impulse_prob:
			var pick: Candidate = _pick_impulse()
			if pick == null:
				return
			_buy(pick)
			continue
		var best: Candidate = _best_candidate()
		if best == null or best.cost > state.capital:
			return
		_buy(best)


func _pick_impulse() -> Candidate:
	var options: Array[Candidate] = []
	for c: Candidate in _candidates(false):
		if c.cost <= state.capital:
			options.append(c)
	if options.is_empty():
		return null
	var pick: Candidate = options[rng.randi_range(0, options.size() - 1)]
	if rng.randf() < profile.expensive_prob:
		for c: Candidate in options:
			if c.cost > pick.cost:
				pick = c
	return pick


func _best_candidate() -> Candidate:
	var base: float = _income()
	var best: Candidate = null
	for c: Candidate in _candidates(false):
		if _is_comfort(c):
			continue
		c.gain = _gain(c, base)
		if c.gain <= 0.0:
			continue
		var wait: float = 0.0
		if c.cost > state.capital:
			wait = (c.cost - state.capital) / base if base > 0.0 else INF
		c.score = wait + c.cost / c.gain
		if best == null or c.score < best.score:
			best = c
	return best


## Alle Angebote (bezahlbar oder nicht), die das Profil kaufen würde.
func _candidates(include_ignored: bool) -> Array[Candidate]:
	var out: Array[Candidate] = []
	if profile.buys_crews:
		for p: Defs.ProducerDef in defs.producers:
			if eco.is_producer_unlocked(state, p.id):
				out.append(_make(KIND_PRODUCER, p.id, eco.producer_cost(state, p.id, 1)))
	out.append_array(BalanceLogistics.offers(self))
	for u: Defs.UpgradeDef in defs.upgrades:
		if not (include_ignored or not _ignored.has(u.id)):
			continue
		if not _wants_upgrade(u) or not eco.is_upgrade_available(state, u.id):
			continue
		out.append(_make(KIND_UPGRADE, u.id, u.cost))
	var tool: Defs.ToolDef = eco.next_tool(state)
	if tool != null:
		out.append(_make(KIND_TOOL, tool.id, tool.cost))
	if eco.is_refinement_available(state):
		var r: Defs.RefinementDef = eco.next_refinement(state)
		out.append(_make(KIND_REFINEMENT, r.id, r.cost))
	for v: DefsVehicles.VehicleDef in Fleet.offers(defs, state):
		out.append(_make(KIND_VEHICLE, v.id, v.cost))
	if profile.buys_character:
		var p: PlayerState = state.host()
		for s: DefsProgress.ShopItemDef in defs.progress.shop:
			if (
				not ShopCatalog.owns(defs, state, p, s.id)
				and ShopCatalog.is_unlocked(defs, state, p, s.id)
			):
				out.append(_make(KIND_GEAR, s.id, s.cost))
	return out


func _wants_upgrade(u: Defs.UpgradeDef) -> bool:
	if u.path == DefsProgress.PATH_CHARACTER:
		return profile.buys_character
	if u.path == DefsProgress.PATH_FORESTRY:
		return BalanceForestry.wants(self)
	if u.path in [DefsProgress.PATH_WORKFORCE, DefsProgress.PATH_EFFICIENCY]:
		return profile.buys_crews
	return true


func _make(kind: int, id: String, cost: float) -> Candidate:
	var c: Candidate = Candidate.new()
	c.kind = kind
	c.id = id
	c.cost = cost
	return c


func _buy(c: Candidate) -> void:
	var t: float = state.play_time_s
	var ok: bool = false
	match c.kind:
		KIND_PRODUCER:
			var tier: int = defs.producer_index(c.id)
			var first: bool = state.get_bought(c.id) == 0
			if first:
				_record_unlock(tier)
			ok = eco.buy_producer(state, c.id, 1)
			if not ok and first:
				result.unlocks[tier].t_s = -1.0
			if ok:
				result.crews_bought += 1
			if ok and result.first_producer_s < 0.0:
				result.first_producer_s = t
			if ok and first and tier == 4:
				result.str_at_p5 = _level(DefsProgress.STAT_STR)
		KIND_UPGRADE:
			ok = eco.buy_upgrade(state, c.id)
			if ok and result.log_service_s < 0.0 and _is_service(c.id):
				result.log_service_s = t
			if ok and defs.get_upgrade(c.id).path == DefsProgress.PATH_CHARACTER:
				result.skill_spend += c.cost
		KIND_TOOL, KIND_GEAR, KIND_VEHICLE:
			ok = ShopCatalog.buy(defs, state, state.host(), c.id) == ""
			if ok and c.kind == KIND_TOOL:
				result.tool_buy_s[c.id] = t
				if result.first_tool_s < 0.0:
					result.first_tool_s = t
			if ok and c.kind == KIND_VEHICLE:
				result.vehicle_buy_s[c.id] = t
		KIND_REFINEMENT:
			ok = eco.buy_next_refinement(state)
		KIND_HIRE:
			ok = BalanceLogistics.buy(self, c)
	if not ok:
		push_error("BalanceRunner: Kauf fehlgeschlagen: %s %s" % [KIND_NAMES[c.kind], c.id])
		return
	_mods = eco.modifiers(state)
	BalanceLogistics.note_buy(self, c)
	result.total_spend += c.cost
	if result.unlock_s(defs.producers.size() - 1) < 0.0:
		result.spend_before_p10 += c.cost
	if c.kind == KIND_REFINEMENT:
		_refined_at[state.refinement_level] = t
	eco.factory_latch(state, _mods)
	result.purchases += 1
	result.purchases_by_kind[c.kind] += 1
	if result.first_purchase_s < 0.0:
		result.first_purchase_s = t
	_note_purchase()


## Kauf-Lücke führen (vor P10; Verbrauchsgüter beim Händler zählen mit).
func _note_purchase() -> void:
	var t: float = state.play_time_s
	var p10_s: float = result.unlock_s(defs.producers.size() - 1)
	if p10_s < 0.0 or t <= p10_s:
		result.max_purchase_gap_s = maxf(result.max_purchase_gap_s, t - _last_purchase_s)
	_last_purchase_s = t


func _record_unlock(tier: int) -> void:
	var u: Unlock = result.unlocks[tier]
	u.t_s = state.play_time_s
	u.trees_per_s = _neutral_trees_per_s()
	u.price_per_tree = eco.price_per_tree(state, _mods)
	u.income_per_s = _neutral_income_per_s()
	u.progress = eco.progress(state)
	u.capital = state.capital


# --- Bewertung ----------------------------------------------------------------------------


## Einkommen pro Sekunde ohne Ereignis-Faktoren (Produktion über den Horizont gemittelt plus
## Eigenleistung des Profils).
func _income(mods: Economy.Modifiers = null) -> float:
	var m: Economy.Modifiers = mods if mods != null else _mods
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var f: Simulation.Flow = sim.flow(state, m)
	var v: float = BalanceLogistics.scaled_income(
		self, f.income_at(VALUE_HORIZON_S) / VALUE_HORIZON_S, m
	)
	v += _hand_income(m)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return v


## Eigenleistung in $/s (ohne Gym-Pausen, mit Händler-Aufschlag bis zum Abholservice).
func _hand_income(m: Economy.Modifiers) -> float:
	var c: float = (
		profile.clicks_early if state.play_time_s < profile.early_s else profile.clicks_late
	)
	if profile.hand_until_p1 and result.first_producer_s >= 0.0 and profile.visit_play_s <= 0.0:
		return 0.0
	var r: BalanceHand.Rate = hand.rate(c * profile.click_duty * _haul_factor())
	var pay: float = defs.hand_logs.hand_delivery_mult if _hauling() else 1.0
	return r.hits * eco.click_income(state, m, r.mult, r.h) * pay


func _neutral_trees_per_s() -> float:
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var r: float = eco.trees_per_second(state, _mods)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return r


func _neutral_income_per_s() -> float:
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var v: float = eco.income_per_second(state, _mods)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return v


## Einkommenszuwachs, wenn [param c] gekauft wäre (Zustand wird danach zurückgesetzt).
func _gain(c: Candidate, base: float) -> float:
	var after: float = 0.0
	match c.kind:
		KIND_PRODUCER:
			state.bought[c.id] = state.get_bought(c.id) + 1
			after = _income()
			state.bought[c.id] -= 1
			if state.bought[c.id] <= 0:
				state.bought.erase(c.id)
		KIND_UPGRADE:
			state.upgrades[c.id] = true
			after = _income(eco.modifiers(state))
			state.upgrades.erase(c.id)
		KIND_TOOL:
			state.tool_level += 1
			after = _income()
			state.tool_level -= 1
		KIND_REFINEMENT:
			state.refinement_level += 1
			var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
			var u_before: float = state.factory.u[k]
			if profile.builds and defs.factory.enabled:
				state.factory.u[k] = 1.0
			after = _income()
			state.factory.u[k] = u_before
			state.refinement_level -= 1
		_:
			after = base
	return after - base


# --- Kurven -------------------------------------------------------------------------------


func _sample() -> void:
	if (
		result.start_rate < 0.0
		and result.first_producer_s >= 0.0
		and state.play_time_s >= result.first_producer_s + START_RATE_AT_S
	):
		result.start_rate = _neutral_trees_per_s()
		result.start_income = _neutral_income_per_s()
	var cm: Character.Mods = hand.mods()
	var r: BalanceHand.Rate = hand.rate(_cps(), cm)
	var price: float = eco.price_per_tree(state, _mods)
	var hand_tps: float = r.hits * eco.click_trees(state, _mods, r.mult, r.h)
	var tier: int = 0
	for i: int in defs.producers.size():
		if state.get_bought(defs.producers[i].id) > 0:
			tier = i + 1
	var last: Defs.ProducerDef = defs.producers[defs.producers.size() - 1]
	conc = eco.concession(state)
	var c: float = conc.world_felled(state.felled)
	var auto: float = eco.income_per_second(state, _mods)
	var hand_inc: float = hand_tps * price
	var rate: float = eco.trees_per_second(state, _mods) + hand_tps
	var w_rate: float = conc.world_rate(rate, state.felled)
	if state.get_bought(last.id) <= 0:
		var steady: float = conc.world_rate(_neutral_trees_per_s() + hand_tps, state.felled)
		result.max_world_rate = maxf(result.max_world_rate, steady)
	if state.get_bought(defs.producers[mini(2, defs.producers.size() - 1)].id) > 0:
		result.min_world_rate_after_p3 = minf(result.min_world_rate_after_p3, w_rate)
	result.world_felled_end = c
	result.plant_world_end = state.progress.plant_world
	if result.urwald_gone_s < 0.0 and c >= conc.urwald_world() - 1.0:
		result.urwald_gone_s = state.play_time_s
	var p: PlayerState = state.host()
	var row: PackedFloat64Array = [
		state.play_time_s,
		state.play_time_s / 3600.0,
		state.felled,
		eco.progress(state),
		eco.trees_per_second(state, _mods),
		hand_tps,
		price,
		state.capital,
		auto,
		hand_inc,
		hand_inc / maxf(hand_inc + auto, 1e-12),
		float(result.purchases),
		float(tier),
		float(state.progress.rank),
		hand.last_duty,
		Character.sp_max(defs, p, cm),
		float(Character.level(defs, p, DefsProgress.STAT_STR, cm)),
		float(Character.level(defs, p, DefsProgress.STAT_STA, cm)),
		float(Character.level(defs, p, DefsProgress.STAT_SPD, cm)),
		hand.consumable_spend,
		hand.gym_s,
		c,
		conc.factor(state.felled),
		Factory.world_stems(
			conc, _neutral_trees_per_s(), state.felled, defs.progress.haulers.logs_per_tree
		),
		_u_top(),
		state.factory.phi,
		result.factory_spend,
	]
	row.append_array(BalanceLogistics.row(self))
	result.rows.append(row)


# --- Werk (M5.7) ----------------------------------------------------------------------------


func _build_factory() -> float:
	if not profile.builds or not defs.factory.enabled:
		return 0.0
	var t: float = state.play_time_s
	for k: int in range(1, state.refinement_level + 1):
		if t - _refined_at.get(k, 0.0) < profile.build_delay_s:
			continue
		var base: String = Factory.blueprint_id(defs, k, Factory.SIZE_BASE)
		if base == "" or _built.has(base):
			continue
		var cost: float = Factory.blueprint_cost(defs, state, base)
		if cost <= 0.0:
			_built[base] = true
			continue
		if cost <= state.capital:
			_place(base, cost)
			continue
		var income: float = _income()
		return clampf(
			(cost - state.capital) / income if income > 0.0 else profile.max_step_s,
			MIN_STEP_S,
			profile.max_step_s
		)
	for k: int in range(1, state.refinement_level + 1):
		if t - _refined_at.get(k, 0.0) < profile.build_delay_s:
			continue
		if not _skip_full.has(k):
			_skip_full[k] = rng.randf() < profile.skip_full_prob
		if _skip_full[k]:
			continue
		var full: String = Factory.blueprint_id(defs, k, Factory.SIZE_FULL)
		if full == "" or _built.has(full):
			continue
		var cost: float = Factory.blueprint_cost(defs, state, full)
		if cost <= 0.0:
			_built[full] = true
		elif cost <= state.capital * FULL_CAPITAL_SHARE:
			_place(full, cost)
	return 0.0


func _place(id: String, cost: float) -> void:
	var why: String = Factory.place_cells(defs, state, Factory.blueprint_cells(defs, id))
	if why != FactoryLayout.OK:
		push_error("BalanceRunner: Musterwerk %s: %s" % [id, why])
		return
	Factory.refresh(defs, state)
	eco.factory_latch(state, _mods)
	result.factory_spend += cost
	result.total_spend += cost
	if result.unlock_s(defs.producers.size() - 1) < 0.0:
		result.spend_before_p10 += cost
		result.factory_spend_before_p10 += cost
	if not result.build_s.has(id):
		result.build_s[id] = state.play_time_s


func _track_factory(dt: float) -> void:
	if not defs.factory.enabled or state.refinement_level < 1:
		return
	result.u_top_weighted += _u_top() * dt
	result.u_top_time += dt
	if state.factory.phi < 1.0 - 1e-9 and state.factory.demand_mw > 0.0:
		_throttle_s += dt
		result.max_throttle_s = maxf(result.max_throttle_s, _throttle_s)
	else:
		_throttle_s = 0.0


func _u_top() -> float:
	var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
	return state.factory.u[k]

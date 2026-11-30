class_name BalanceRunner
extends RefCounted
## Spielt ein Spieler-Profil gegen die echte Core-Logik durch (Plan 2.3, verify.sh Schritt 5).
##
## Zeit läuft über [method Simulation.tick] (exakt für jedes dt). Kaufentscheidungen fallen
## nur zwischen zwei Schritten; Schritte sind höchstens [constant SAMPLE_S] lang, beim Profil
## „aktiv“ höchstens [member Profile.max_step_s]. Klicks werden pro Schritt gebündelt
## ([method Economy.click_many]). Alles ist deterministisch (fester Seed).
##
## Kaufnutzen: Zuwachs des Einkommens pro Sekunde (Produktion, gemittelt über
## [constant VALUE_HORIZON_S] mit der geschlossenen Form aus [method Simulation.flow], plus
## Klick-Einkommen des Profils). Der gierige Käufer wählt die kleinste Summe aus
## Wartezeit bis bezahlbar und Amortisationszeit (Kosten / Zuwachs).

const KIND_PRODUCER: int = 0
const KIND_UPGRADE: int = 1
const KIND_CHOICE: int = 2
const KIND_TOOL: int = 3
const KIND_REFINEMENT: int = 4
## Fahrzeug des Fuhrparks (M5.5 Teil 3): Komfort-Kauf ohne Ertrag (Konzept 4).
const KIND_VEHICLE: int = 5
const KIND_NAMES: PackedStringArray = [
	"producer", "upgrade", "choice", "tool", "refinement", "vehicle"
]

## Abstand der CSV-Stützstellen und größter Zeitschritt in Sekunden.
const SAMPLE_S: float = 15.0
## Zeitraum, über den das Einkommen für den Kaufnutzen gemittelt wird (P8->P7, P10).
const VALUE_HORIZON_S: float = 600.0
## Zeitpunkt, an dem die Startrate gemessen wird: so lange nach dem ersten Kauf eines
## Produzenten (M5.6b: Vorher gibt es nur den Zahnstocher und keine automatische Rate).
const START_RATE_AT_S: float = 60.0
## Kleinster Zeitschritt (Schutz vor Endlosschleifen).
const MIN_STEP_S: float = 0.1
## Fahrzeugkäufe (Konzept 4): gekauft, sobald sie höchstens diesen Anteil des Kapitals kosten;
## gierige Profile sparen darauf, wenn das Einkommen sie binnen [constant VEHICLE_SAVE_S] s
## bezahlt (Fahrzeuge bringen keinen Ertrag, der gierige Nutzen-Vergleich fände sie nie).
const VEHICLE_CAPITAL_SHARE: float = 0.2
const VEHICLE_SAVE_S: float = 120.0

const CSV_HEADER: PackedStringArray = [
	"t_s",
	"t_min",
	"felled",
	"progress",
	"remaining_fraction",
	"trees_per_s",
	"click_trees_per_s",
	"price_per_tree",
	"capital",
	"income_per_s",
	"purchases",
	"tier",
	"p10_units",
	"auto_income_per_s",
	"world_felled",
	"world_factor",
	"world_rotation",
	"world_trees_per_s",
	"wS",
	"u_top",
	"u_mean",
	"power_d",
	"power_a",
	"phi",
	"factory_spend",
	"hand_delivered",
]
## Werk (M5.7): Vollausbau, sobald er höchstens diesen Anteil des Kapitals kostet.
const FULL_CAPITAL_SHARE: float = 0.2

var defs: Defs
var eco: Economy
var sim: Simulation
var profile: Profile
var state: GameState
var result: Result
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Kompakte Welt (M5.5b Teil 3): Konzernstatistik → Weltbäume, Rotationen.
var conc: Concession

var _mods: Economy.Modifiers
var _ignored: Dictionary[String, bool] = {}
var _click_acc: float = 0.0
var _next_landmark: int = 0
var _last_purchase_s: float = 0.0
var _last_affordable_s: float = 0.0
## Werk: Spielzeit des Veredelungskaufs je Stufe, ausgelassene Vollausbauten, laufende Drosselung.
var _refined_at: Dictionary[int, float] = {}
var _skip_full: Dictionary[int, bool] = {}
## Musterwerk-IDs, die vollständig stehen (spart das Nachrechnen bei jedem Besuch).
var _built: Dictionary[String, bool] = {}
var _throttle_s: float = 0.0
## Handholz (M5.7 Teil 2): von Hand gefällte Weltbäume, deren Stämme zum Händler gingen.
var _hand_world: float = 0.0
## Handholz: Erlös der Schläge seit dem letzten ganzen Baum (noch kein Stamm, nichts verkauft).
var _held_pay: float = 0.0


## Einstellungen eines Spieler-Profils.
class Profile:
	extends RefCounted
	var name: String = ""
	## Klicks pro Sekunde bis [member early_s], danach [member clicks_late].
	var clicks_early: float = 0.0
	var clicks_late: float = 0.0
	## Anteil der Klicks mit Baum in Reichweite (M5.5 Teil 1, Konzept 4: ohne Ziel kein
	## Ertrag). Früh = solange ein Schlag weniger als einen Baum fällt (K1/K2): Dann läuft der
	## Spieler nach jedem Baum zum nächsten. Ab einem ganzen Baum je Schlag fällt eine Kette
	## von Nachbarn mit (Konzept 3.3), Laufwege entfallen: spät.
	var click_duty_early: float = 1.0
	var click_duty_late: float = 1.0
	var early_s: float = 0.0
	## Handstart (M5.6b, Startkapital 0): Klicks pro Sekunde (mal [member click_duty_early]),
	## solange noch kein Produzent gekauft ist; in dieser Zeit ist das Profil ständig da
	## (Besuche wie „aktiv“). 0 = kein eigener Handstart (es gilt [member clicks_early]).
	var hand_clicks: float = 0.0
	## Abstand zwischen zwei Besuchen (gleichverteilt). 0 = ständig da (aktiv).
	var check_min_s: float = 0.0
	var check_max_s: float = 0.0
	## Größter Zeitschritt, solange der Spieler da ist (Reaktionszeit auf Ereignisse).
	var max_step_s: float = 5.0
	## true: gieriger Käufer. false: zufällig/teuer („ungeschickt“).
	var greedy: bool = true
	## Wahrscheinlichkeit, einen sichtbaren Umweltprüfer anzuklicken.
	var inspector_click_prob: float = 0.0
	## Anteil der Upgrades, die das Profil nie kauft (einmal gewürfelt).
	var ignore_upgrade_prob: float = 0.0
	## Ungeschickt: Wahrscheinlichkeit, das teuerste bezahlbare Angebot zu nehmen.
	var expensive_prob: float = 0.0
	## Ungeschickt: Anteil der Käufe, die Spontankäufe statt gieriger Käufe sind.
	var impulse_prob: float = 0.0
	## Spontankäufe kosten höchstens diesen Anteil des Kapitals.
	var impulse_budget: float = 1.0
	## Höchstzahl Käufe pro Besuch.
	var max_buys_per_check: int = 100_000
	## Abbruch, wenn der Wald dann noch steht (gilt als festgehangen).
	var max_time_s: float = 8.0 * 3600.0
	var rng_seed: int = 1
	## Nanobot-Finale (Plan 2.6): Wärmelast, auf die das Profil vor jedem Schritt hochklickt
	## (0 = übertaktet nicht gezielt), und größter Schritt im Finale.
	var finale_target_heat: float = 0.0
	var finale_step_s: float = 0.5
	## Ungeschickt: klickt bei jedem Besuch im Finale so oft auf einmal (gleichverteilt).
	var finale_burst_min: int = 0
	var finale_burst_max: int = 0
	## Lauf direkt nach dem ersten Kauf dieser Produzentenstufe beenden (0-basiert,
	## -1 = bis zum Ende). Für die Checkpoint-Spielstände (tools/make_checkpoints.gd).
	var stop_after_tier: int = -1
	## Werk (M5.7, `docs/HOLZWIRTSCHAFT.md` 10.1): baut Musterwerke (false = „werkmuffel“),
	## erst so lange nach dem Kauf der Veredelung, und lässt mit dieser Wahrscheinlichkeit den
	## Vollausbau einer Stufe aus („ungeschickt“).
	var builds: bool = true
	var build_delay_s: float = 0.0
	var skip_full_prob: float = 0.0


## Ein mögliches Angebot im Shop.
class Candidate:
	extends RefCounted
	var kind: int = 0
	var id: String = ""
	var option: String = ""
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
	## Einkommen pro Sekunde aus Produzenten (ohne Klicks und Ereignisse).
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
	## Werkzeug-Leiter (M5.6b): Von Hand gefällte Bäume (Holzwert-Mittel), Zeitpunkt des ersten
	## ganzen Baums, von Hand gefällte Bäume beim ersten Mal, dass das zweite Werkzeug bezahlbar
	## war (−1 = nie), und Kaufzeit je Werkzeug-ID.
	var hand_trees: float = 0.0
	var first_tree_s: float = -1.0
	var upgrade_affordable_trees: float = -1.0
	var upgrade_affordable_s: float = -1.0
	var tool_buy_s: Dictionary[String, float] = {}
	## Erster Kauf eines Produzenten (s, −1 = nie).
	var first_producer_s: float = -1.0
	var unlocks: Array[Unlock] = []
	var max_capital: float = 0.0
	## Automatische Baumrate eine Minute nach dem ersten Produzenten-Kauf (Plan 2.3: „Start
	## ~0,4 Bäume/s“; seit M5.6b nicht mehr nach der ersten Spielminute, siehe Änderungslog).
	var start_rate: float = -1.0
	## Automatisches Einkommen (Produzenten, ohne Klicks) zum selben Zeitpunkt.
	var start_income: float = -1.0
	## Höchstes Kapital vor dem Freischalten der letzten Stufe (Plan 2.3: <= ~1e15).
	var max_capital_before_last: float = 0.0
	## Längste Zeit, in der kein einziges Angebot bezahlbar war.
	var max_no_affordable_s: float = 0.0
	## Ende dieser längsten Lücke (s).
	var max_no_affordable_at_s: float = 0.0
	## Längste Zeit zwischen zwei Käufen vor dem Freischalten der letzten Stufe.
	var max_purchase_gap_s: float = 0.0
	var purchases: int = 0
	var purchases_by_kind: PackedInt32Array = [0, 0, 0, 0, 0, 0]
	## Fahrzeug-ID -> Spielzeit des Kaufs (s).
	var vehicle_buy_s: Dictionary[String, float] = {}
	## Längste Anfahrt (s) vom Basislager zur Front mit dem schnellsten Fahrzeug über alle
	## Messpunkte ([method Fleet.approach_time]) und der Zeitpunkt.
	var max_approach_s: float = 0.0
	var max_approach_at_s: float = 0.0
	var landmark_times: PackedFloat64Array = []
	var inspector_clicks: int = 0
	var resistances_paid: int = 0
	var clicks: int = 0
	## Nanobot-Finale: Klicks zum Übertakten und Notabschaltungen.
	var finale_clicks: int = 0
	var finale_shutdowns: int = 0
	## Kompakte Welt: Spielzeit, zu der der Nachwuchs beginnt bzw. die Erstrodung fertig ist (−1 =
	## nie), größtes Front-Tempo in Weltbäumen/s bis zum Finale (P10) und kleinstes ab dem ersten
	## Kauf von P3, Weltbäume am Ende.
	var regrow_start_s: float = -1.0
	var first_rotation_s: float = -1.0
	var max_world_rate: float = 0.0
	var min_world_rate_after_p3: float = INF
	var world_felled_end: float = 0.0
	## Werk (M5.7): Ausgaben für Bauteile und insgesamt, zeitgewichtete Auslastung der neuesten
	## Stufe ab P2 (Summe u·dt und Summe dt), längste Drosselung am Stück, Bauzeiten je Stufe.
	var factory_spend: float = 0.0
	var total_spend: float = 0.0
	## Ausgaben bis zum Freischalten von P10 (im Finale wird nicht gebaut; F5).
	var spend_before_p10: float = 0.0
	var factory_spend_before_p10: float = 0.0
	var u_top_weighted: float = 0.0
	var u_top_time: float = 0.0
	var max_throttle_s: float = 0.0
	var build_s: Dictionary[String, float] = {}
	## Handholz (M5.7 Teil 2): Kauf des Abholservice (s, −1 = nie; F9), Erlös aus Stämmen beim
	## Händler und Zeitpunkte der Trage-Stufen (Knoten-ID -> s).
	var log_service_s: float = -1.0
	var hand_earned: float = 0.0
	var haul_buy_s: Dictionary[String, float] = {}
	var choices: Dictionary[String, String] = {}
	var rows: Array[PackedFloat64Array] = []

	## Freischaltzeit der Stufe [param tier] (0-basiert) oder -1.
	func unlock_s(tier: int) -> float:
		return unlocks[tier].t_s if tier >= 0 and tier < unlocks.size() else -1.0


func _init(p_defs: Defs, p_profile: Profile) -> void:
	defs = p_defs
	profile = p_profile
	eco = Economy.new(defs)
	conc = Concession.from_defs(defs)
	sim = Simulation.new(defs, profile.rng_seed)
	rng.seed = profile.rng_seed * 7919 + 17


## Vordefinierte Profile (Plan 2.3).
static func make_profile(name: String) -> Profile:
	var p: Profile = Profile.new()
	p.name = name
	match name:
		"aktiv":
			# Klickt anfangs 5/s, ab 20 min nur noch 2/s; ist ständig da, reagiert binnen 5 s
			# auf Ereignisse und kauft gierig nach Nutzen/Kosten.
			p.clicks_early = 5.0
			p.clicks_late = 2.0
			p.click_duty_early = 0.85
			p.click_duty_late = 1.0
			p.early_s = 20.0 * 60.0
			p.max_step_s = 5.0
			p.inspector_click_prob = 1.0
			# Im Finale: hält die Wärmelast knapp unter der Notabschaltung (oberstes Band).
			p.finale_target_heat = 0.98
			p.rng_seed = 11
		"idle":
			# Online-Idle: Das Spiel läuft, der Spieler schaut alle 10–15 min vorbei, kauft
			# gierig und bezahlt Widerstände; ignoriert den Umweltprüfer. Klickt nur zu Beginn
			# (M5.6b, Startkapital 0): Bis zum ersten Tagelöhner fällt er mit 4 Schlägen/s von
			# Hand und kauft dabei Werkzeuge, danach nie wieder.
			p.hand_clicks = 4.0
			p.click_duty_early = 0.85
			p.check_min_s = 600.0
			p.check_max_s = 900.0
			p.rng_seed = 23
		"ungeschickt":
			# Klickt anfangs 2/s, später 0,5/s; schaut alle 20–40 s vorbei und kauft dann bis zu
			# 3 Dinge: meist gierig, aber 30 % der Upgrades beachtet es nie; 40 % der Käufe sind
			# Spontankäufe (zufällig oder das teuerste Bezahlbare). Jeden zweiten Umweltprüfer
			# übersieht es.
			p.clicks_early = 2.0
			p.clicks_late = 0.5
			p.click_duty_early = 0.7
			p.click_duty_late = 1.0
			p.early_s = 15.0 * 60.0
			p.check_min_s = 20.0
			p.check_max_s = 40.0
			p.greedy = false
			p.inspector_click_prob = 0.5
			p.ignore_upgrade_prob = 0.3
			p.impulse_prob = 0.4
			p.expensive_prob = 0.5
			p.max_buys_per_check = 3
			# Im Finale: klickt bei jedem Besuch 12–22-mal auf einmal und überhitzt dabei
			# manchmal (Notabschaltung).
			p.finale_burst_min = 12
			p.finale_burst_max = 22
			p.rng_seed = 37
			# Werk: baut mit 15 min Verzug und lässt 30 % der Vollausbauten aus.
			p.build_delay_s = 15.0 * 60.0
			p.skip_full_prob = 0.3
		"werkmuffel":
			# Wie „aktiv“, baut aber nie ein Werk (M5.7, Assert F6: kein Spielende vor 40 h).
			# Gröbere Schritte (Besuch höchstens jede Minute), Abbruch nach 40 h + 1 min.
			p.clicks_early = 5.0
			p.clicks_late = 2.0
			p.click_duty_early = 0.85
			p.click_duty_late = 1.0
			p.early_s = 20.0 * 60.0
			p.max_step_s = 60.0
			p.inspector_click_prob = 1.0
			p.finale_target_heat = 0.98
			p.builds = false
			p.max_time_s = 40.0 * 3600.0 + 60.0
			p.rng_seed = 11
		_:
			push_error("BalanceRunner: unbekanntes Profil %s" % name)
	return p


## Spielt bis zum Spielende oder [member Profile.max_time_s] und gibt das Ergebnis zurück.
func run() -> Result:
	state = GameState.new_game(defs)
	result = Result.new()
	result.profile = profile.name
	for i: int in defs.producers.size():
		var u: Unlock = Unlock.new()
		u.tier = i
		u.producer_id = defs.producers[i].id
		result.unlocks.append(u)
	for u: Defs.UpgradeDef in defs.upgrades:
		if rng.randf() < profile.ignore_upgrade_prob:
			_ignored[u.id] = true
	_mods = eco.modifiers(state)
	var next_check: float = 0.0
	var next_sample: float = 0.0
	while not sim.is_finished(state) and state.play_time_s < profile.max_time_s:
		if profile.stop_after_tier >= 0 and result.unlock_s(profile.stop_after_tier) >= 0.0:
			break
		var t: float = state.play_time_s
		if t >= next_sample - 1e-9:
			_sample()
			next_sample = t + SAMPLE_S
		# Vor den Käufen messen: Ein gieriges Profil kauft alles Bezahlbare sofort, danach
		# wäre nie etwas bezahlbar (Plan 2.3: „nie länger als 3 min ohne kaufbares Upgrade“).
		_track_affordable(t)
		if t >= next_check - 1e-9:
			var wait: float = _visit()
			if profile.check_max_s > 0.0 and not _hand_phase():
				next_check = t + rng.randf_range(profile.check_min_s, profile.check_max_s)
			else:
				next_check = t + clampf(wait, MIN_STEP_S, profile.max_step_s)
			if profile.finale_target_heat > 0.0 and sim.is_finale_active(state):
				next_check = minf(next_check, t + profile.finale_step_s)
		_advance(maxf(minf(next_check, next_sample) - t, MIN_STEP_S))
	result.finished = sim.is_finished(state)
	result.total_s = state.play_time_s
	result.world_felled_end = conc.world_felled(state.felled)
	result.clicks = state.clicks
	result.finale_shutdowns = state.nano_shutdowns
	result.choices = state.choices.duplicate()
	_sample()
	return result


# --- Zeit -------------------------------------------------------------------------------


## Klicks mit Ziel pro Sekunde (Klickrate × Anteil in Reichweite). Bis zum Abholservice
## entfällt zusätzlich der Laufweg-Anteil `hand_logs.haul_duty` der Trage-Stufe (M5.7 Teil 2).
func _clicks_per_s(mods: Economy.Modifiers = null) -> float:
	var m: Economy.Modifiers = mods if mods != null else _mods
	var haul: float = 1.0 - defs.hand_logs.duty(m.carry_stage) if _hauling(m) else 1.0
	if _hand_phase():
		return profile.hand_clicks * profile.click_duty_early * haul
	var walking: bool = eco.click_trees(state, m) < 1.0
	var duty: float = profile.click_duty_early if walking else profile.click_duty_late
	var cps: float = (
		profile.clicks_early if state.play_time_s < profile.early_s else profile.clicks_late
	)
	return cps * duty * haul


## Handholz (M5.7 Teil 2): Bis zum Abholservice zahlt der Händler für die Stämme (×
## `hand_delivery_mult`), dafür kosten die Wege Schläge ([method _clicks_per_s]).
## Laufwege fallen erst an, wenn Stämme liegen (ab dem ersten ganzen Baum); den Erlös der
## Schläge hält [method _advance] zurück, bis wieder ein ganzer Baum (Stamm) gefallen ist.
func _hauling(m: Economy.Modifiers) -> bool:
	return defs.hand_logs.enabled and not m.log_service and result.hand_trees >= 1.0


## Faktor auf das Klick-Einkommen (Händler-Aufschlag bis zum Abholservice).
func _click_pay_mult(m: Economy.Modifiers) -> float:
	return defs.hand_logs.hand_delivery_mult if _hauling(m) else 1.0


## Handstart des Profils (siehe [member Profile.hand_clicks]): noch kein Produzent gekauft.
func _hand_phase() -> bool:
	return profile.hand_clicks > 0.0 and result.first_producer_s < 0.0


func _advance(dt: float) -> void:
	var cps: float = _clicks_per_s()
	if profile.finale_target_heat > 0.0 and sim.is_finale_active(state):
		# Aktiv im Finale: vor dem Schritt auf die Ziel-Wärmelast hochklicken (die Klicks
		# fällen auch Bäume); die normale Klickrate entfällt.
		var target: float = profile.finale_target_heat
		_finale_clicks(NanoFinale.clicks_to_reach(defs, state.nano_heat, target))
		cps = 0.0
	_track_factory(dt)
	sim.tick(state, dt, _mods)
	if cps > 0.0 and not sim.is_finished(state):
		_click_acc += cps * dt
		var n: int = int(_click_acc)
		_click_acc -= n
		var before: float = result.hand_trees
		var cap0: float = state.capital
		var pre: bool = defs.hand_logs.enabled and not _mods.log_service
		var pay: float = eco.click_income(state, _mods) * n if pre else 0.0
		var felled: float = eco.click_many(state, n, _mods, not pre)
		result.hand_trees += felled
		# Bis zum Abholservice zahlt erst der ganze Baum (Stamm beim Händler, × Aufschlag unten);
		# mit dem Abholservice holen die Träger den Rest.
		_held_pay += pay
		if not pre or floorf(result.hand_trees) > floorf(before):
			HandLogCommands.credit(state, _held_pay)
			_held_pay = 0.0
		if _hauling(_mods) and n > 0:
			# Stämme beim Händler: Erlös des Schlags × Aufschlag, gezählt in Weltbäumen.
			var bonus: float = (state.capital - cap0) * (defs.hand_logs.hand_delivery_mult - 1.0)
			state.capital += bonus
			state.total_earned += bonus
			result.hand_earned += state.capital - cap0
			_hand_world += felled / conc.factor(state.felled)
			state.hand_logs.delivered = int(_hand_world)
		if before < 1.0 and result.hand_trees >= 1.0:
			# Zeitpunkt des ersten ganzen Baums innerhalb des Schritts (gleichmäßige Klicks).
			var frac: float = (1.0 - before) / (result.hand_trees - before)
			result.first_tree_s = state.play_time_s - dt + dt * frac
		# Im Finale heizt jeder Klick (beim ungeschickten Profil kaum spürbar).
		sim.overclock(state, n)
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
	# Erfolge und Quartalsbuchhaltung wie im Spiel führen (ohne Einfluss auf das Balancing),
	# damit die daraus erzeugten Checkpoints vollständige Spielstände sind.
	Achievements.collect_new(defs, state)
	QuarterlyReport.poll(defs, state)


func _track_affordable(t: float) -> void:
	var cheapest: float = INF
	for c: Candidate in _candidates(true):
		cheapest = minf(cheapest, c.cost)
	if cheapest <= state.capital or sim.is_finished(state):
		_last_affordable_s = t
	if t - _last_affordable_s > result.max_no_affordable_s:
		result.max_no_affordable_s = t - _last_affordable_s
		result.max_no_affordable_at_s = t


## [param n] Klicks im Finale: fällen und heizen die Replikation an.
func _finale_clicks(n: int) -> void:
	if n <= 0:
		return
	eco.click_many(state, n, _mods)
	sim.overclock(state, n)
	result.finale_clicks += n


# --- Besuch: Ereignisse und Käufe ----------------------------------------------------------


## Reagiert auf Ereignisse und kauft. Gibt die geschätzte Wartezeit bis zum nächsten
## lohnenden Kauf zurück (für die Schrittweite des aktiven Profils).
func _visit() -> float:
	if profile.finale_burst_max > 0 and sim.is_finale_active(state):
		_finale_clicks(rng.randi_range(profile.finale_burst_min, profile.finale_burst_max))
	if sim.is_inspector_visible(state) and rng.randf() < profile.inspector_click_prob:
		if sim.click_inspector(state):
			result.inspector_clicks += 1
	if state.resistance_kind != "":
		if eco.pay_resistance(state):
			result.resistances_paid += 1
		else:
			return profile.max_step_s  # erst sparen, dann weiter einkaufen
	var building: float = _build_factory()
	if building > 0.0:
		return building
	var saving: float = _buy_vehicles()
	if saving > 0.0:
		return saving
	saving = _buy_log_service()
	if saving > 0.0:
		return saving
	if profile.greedy:
		return _buy_greedy()
	_buy_clumsy()
	return profile.max_step_s


## Fahrzeuge kaufen (siehe [constant VEHICLE_CAPITAL_SHARE]). Gibt die Wartezeit zurück, wenn
## ein gieriges Profil gerade auf ein Fahrzeug spart (dann keine anderen Käufe), sonst 0.
func _buy_vehicles() -> float:
	for v: DefsVehicles.VehicleDef in Fleet.offers(defs, state):
		if v.cost <= state.capital * VEHICLE_CAPITAL_SHARE:
			_buy(_make(KIND_VEHICLE, v.id, "", v.cost))
			continue
		if not profile.greedy:
			continue
		if v.cost <= state.capital:
			_buy(_make(KIND_VEHICLE, v.id, "", v.cost))
			continue
		var income: float = _income()
		if income > 0.0 and (v.cost - state.capital) / income <= VEHICLE_SAVE_S:
			return clampf((v.cost - state.capital) / income, MIN_STEP_S, profile.max_step_s)
	return 0.0


## Abholservice (M5.7 Teil 2, F9): ein Komfort-Kauf wie ein Fahrzeug (Regel der Fabrik-Knoten,
## `docs/HOLZWIRTSCHAFT.md` 10.1): gekauft, sobald er höchstens [constant VEHICLE_CAPITAL_SHARE]
## des Kapitals kostet; gierige Profile sparen darauf, wenn das Einkommen ihn binnen
## [constant VEHICLE_SAVE_S] s bezahlt. Gibt dann die Wartezeit zurück, sonst 0.
func _buy_log_service() -> float:
	for u: Defs.UpgradeDef in defs.upgrades:
		if not _is_service(u) or _ignored.has(u.id) or not eco.is_upgrade_available(state, u.id):
			continue
		if (
			u.cost <= state.capital * VEHICLE_CAPITAL_SHARE
			or (profile.greedy and u.cost <= state.capital)
		):
			_buy(_make(KIND_UPGRADE, u.id, "", u.cost))
			continue
		if not profile.greedy:
			continue
		var income: float = _income()
		if income > 0.0 and (u.cost - state.capital) / income <= VEHICLE_SAVE_S:
			return clampf((u.cost - state.capital) / income, MIN_STEP_S, profile.max_step_s)
	return 0.0


static func _is_service(u: Defs.UpgradeDef) -> bool:
	for fx: Defs.EffectDef in u.effects:
		if fx.type == Defs.EFFECT_LOG_SERVICE:
			return true
	return false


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


## Ungeschickt: kauft meist gierig, aber nur aus den Upgrades, die es überhaupt beachtet;
## mit [member Profile.impulse_prob] stattdessen einen Spontankauf (zufällig oder mit
## [member Profile.expensive_prob] das teuerste, was gerade bezahlbar ist).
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
		if c.cost <= state.capital * profile.impulse_budget:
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


## Alle Angebote, die gerade im Shop stehen (bezahlbar oder nicht).
func _candidates(include_ignored: bool) -> Array[Candidate]:
	var out: Array[Candidate] = []
	for p: Defs.ProducerDef in defs.producers:
		if eco.is_producer_unlocked(state, p.id):
			out.append(_make(KIND_PRODUCER, p.id, "", eco.producer_cost(state, p.id, 1)))
	for u: Defs.UpgradeDef in defs.upgrades:
		if (include_ignored or not _ignored.has(u.id)) and eco.is_upgrade_available(state, u.id):
			out.append(_make(KIND_UPGRADE, u.id, "", u.cost))
	for ch: Defs.ChoiceDef in defs.choices:
		if eco.is_choice_available(state, ch.id):
			for o: Defs.UpgradeDef in ch.options:
				out.append(_make(KIND_CHOICE, ch.id, o.id, o.cost))
	var tool: Defs.ToolDef = eco.next_tool(state)
	if tool != null and eco.is_tool_available(state):
		out.append(_make(KIND_TOOL, tool.id, "", tool.cost))
	if eco.is_refinement_available(state):
		var r: Defs.RefinementDef = eco.next_refinement(state)
		out.append(_make(KIND_REFINEMENT, r.id, "", r.cost))
	for v: DefsVehicles.VehicleDef in Fleet.offers(defs, state):
		out.append(_make(KIND_VEHICLE, v.id, "", v.cost))
	return out


func _make(kind: int, id: String, option: String, cost: float) -> Candidate:
	var c: Candidate = Candidate.new()
	c.kind = kind
	c.id = id
	c.option = option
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
			if ok and result.first_producer_s < 0.0:
				result.first_producer_s = t
		KIND_UPGRADE:
			ok = eco.buy_upgrade(state, c.id)
			if ok and c.id.begins_with("haul_"):
				result.haul_buy_s[c.id] = t
			if ok and result.log_service_s < 0.0 and _is_service(defs.get_upgrade(c.id)):
				result.log_service_s = t
		KIND_CHOICE:
			ok = eco.buy_choice(state, c.id, c.option)
		KIND_TOOL:
			ok = eco.buy_next_tool(state)
			if ok:
				result.tool_buy_s[c.id] = t
			if ok and result.first_tool_s < 0.0:
				result.first_tool_s = t
		KIND_REFINEMENT:
			ok = eco.buy_next_refinement(state)
		KIND_VEHICLE:
			ok = Fleet.buy(defs, state, c.id)
			if ok:
				result.vehicle_buy_s[c.id] = t
	if not ok:
		push_error("BalanceRunner: Kauf fehlgeschlagen: %s %s" % [KIND_NAMES[c.kind], c.id])
		return
	_mods = eco.modifiers(state)
	result.total_spend += c.cost
	if result.unlock_s(defs.producers.size() - 1) < 0.0:
		result.spend_before_p10 += c.cost
	if c.kind == KIND_REFINEMENT:
		_refined_at[state.refinement_level] = t
	# Werk (M5.7): jeder Kauf ist eine Schichtmeldung.
	eco.factory_latch(state, _mods)
	result.purchases += 1
	result.purchases_by_kind[c.kind] += 1
	if result.first_purchase_s < 0.0:
		result.first_purchase_s = t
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


## Einkommen pro Sekunde ohne Ereignis-Faktoren (Produktion über den Horizont gemittelt
## plus Klicks des Profils).
func _income(mods: Economy.Modifiers = null) -> float:
	var m: Economy.Modifiers = mods if mods != null else _mods
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var f: Simulation.Flow = sim.flow(state, m)
	var v: float = f.income_at(VALUE_HORIZON_S) / VALUE_HORIZON_S
	v += _clicks_per_s(m) * eco.click_income(state, m) * _click_pay_mult(m)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return v


func _neutral_trees_per_s() -> float:
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var r: float = eco.trees_per_second(state, _mods)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return r


## Baumrate ohne Ereignis-Faktoren plus [param cps] Klicks pro Sekunde.
func _neutral_rate_with_clicks(cps: float) -> float:
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var r: float = eco.trees_per_second(state, _mods) + cps * eco.click_trees(state, _mods)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return r


## Einkommen pro Sekunde aus Produzenten ohne Ereignis-Faktoren und ohne Klicks.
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
		KIND_CHOICE:
			state.choices[c.id] = c.option
			after = _income(eco.modifiers(state))
			state.choices.erase(c.id)
		KIND_TOOL:
			state.tool_level += 1
			after = _income()
			state.tool_level -= 1
		KIND_REFINEMENT:
			state.refinement_level += 1
			# Wer baut, rechnet mit dem Musterwerk der neuen Stufe (volle Auslastung).
			var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
			var u_before: float = state.factory.u[k]
			if profile.builds and defs.factory.enabled:
				state.factory.u[k] = 1.0
			after = _income()
			state.factory.u[k] = u_before
			state.refinement_level -= 1
		KIND_VEHICLE:
			after = base
	return after - base


# --- Kurven -------------------------------------------------------------------------------


func _sample() -> void:
	var approach: float = Fleet.approach_time(defs, state)
	if approach > result.max_approach_s:
		result.max_approach_s = approach
		result.max_approach_at_s = state.play_time_s
	if (
		result.start_rate < 0.0
		and result.first_producer_s >= 0.0
		and state.play_time_s >= result.first_producer_s + START_RATE_AT_S
	):
		result.start_rate = _neutral_trees_per_s()
		result.start_income = _neutral_income_per_s()
	var cps: float = _clicks_per_s()
	var pay: float = _click_pay_mult(_mods)
	var price: float = eco.price_per_tree(state, _mods)
	var click_tps: float = cps * eco.click_trees(state, _mods)
	var tier: int = 0
	for i: int in defs.producers.size():
		if state.get_bought(defs.producers[i].id) > 0:
			tier = i + 1
	var last: Defs.ProducerDef = defs.producers[defs.producers.size() - 1]
	var c: float = conc.world_felled(state.felled)
	var rate: float = eco.trees_per_second(state, _mods) + click_tps
	var w_rate: float = conc.world_rate(rate, state.felled)
	if result.regrow_start_s < 0.0 and conc.forestry_stage(c) >= 1:
		result.regrow_start_s = state.play_time_s
	if result.first_rotation_s < 0.0 and c >= conc.pass_trees:
		result.first_rotation_s = state.play_time_s
	# Bis zum Nanobot-Finale (P10 repliziert sich exponentiell, dort darf die Welt verschwinden).
	# Ohne den kurzen Prüfer-Bonus (×3 für 30 s): Er traf je nach Zeitpunkt zufällig eine Stelle mit
	# kleinem Statistik-Faktor (M5.6b, siehe Änderungslog); gemessen wird das Dauertempo.
	if state.get_bought(last.id) <= 0:
		var steady: float = conc.world_rate(_neutral_rate_with_clicks(cps), state.felled)
		result.max_world_rate = maxf(result.max_world_rate, steady)
	if state.get_bought(defs.producers[mini(2, defs.producers.size() - 1)].id) > 0:
		result.min_world_rate_after_p3 = minf(result.min_world_rate_after_p3, w_rate)
	result.world_felled_end = c
	var row: PackedFloat64Array = [
		state.play_time_s,
		state.play_time_s / 60.0,
		state.felled,
		eco.progress(state),
		eco.forest_remaining_fraction(state),
		eco.trees_per_second(state, _mods),
		click_tps,
		price,
		state.capital,
		eco.income_per_second(state, _mods) + cps * eco.click_income(state, _mods) * pay,
		float(result.purchases),
		float(tier),
		eco.units(state, last.id),
		eco.income_per_second(state, _mods),
		c,
		conc.factor(state.felled),
		float(conc.rotation(c)),
		w_rate,
		Factory.world_stems(conc, _neutral_trees_per_s(), state.felled),
		_u_top(),
		_u_mean(),
		state.factory.demand_mw,
		state.factory.supply_mw,
		state.factory.phi,
		result.factory_spend,
		_hand_delivered(),
	]
	result.rows.append(row)


# --- Werk (M5.7) ----------------------------------------------------------------------------


## Musterwerke bauen (`docs/HOLZWIRTSCHAFT.md` 10.1): je Stufe zuerst den Grundausbau (spart
## darauf, ohne anderes zu kaufen), den Vollausbau, sobald er höchstens 20 % des Kapitals
## kostet. Gibt die Wartezeit zurück, solange auf einen Grundausbau gespart wird, sonst 0.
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


## Auslastung der neuesten Stufe (zeitgewichtet ab P2) und Drosselung am Stück.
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


## Von Hand zum Händler gebrachte Stämme (Weltbäume bis zum Abholservice, M5.7 Teil 2).
func _hand_delivered() -> float:
	return float(state.hand_logs.delivered)


func _u_top() -> float:
	var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
	return state.factory.u[k]


func _u_mean() -> float:
	var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
	if k <= 0:
		return 1.0
	var sum: float = 0.0
	for i: int in range(1, k + 1):
		sum += state.factory.u[i]
	return sum / k

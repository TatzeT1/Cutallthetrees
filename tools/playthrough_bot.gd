class_name PlaythroughBot
extends RefCounted
## Spielt eine laufende [GameSession] headless über die echte Spiellogik (M2-Abnahme
## „spielbar von 100 % bis ca. P4“): Zeit über [method GameSession.advance] (10-Hz-Takt),
## Klicks über [method GameSession.click], Käufe ausschließlich über das [ShopModel] der
## Partie (dieselben Zeilen und Kauf-Funktionen wie das Shop-Panel), Ereignisse über
## [method GameSession.bribe_inspector] und [method GameSession.pay_resistance].
##
## Zwei Strategien (kein Balancing-Profil, siehe tools/balance_runner.gd dafür):
## - [constant CHEAPEST] (Standard, M2-Abnahme bis P4): kauft immer das günstigste bezahlbare
##   Angebot (Produzent ×1, Upgrade, Werkzeug, Veredelung oder bei Entweder-oder die erste
##   Option).
## - [constant GREEDY] (kompletter Durchlauf bis zum Ende, M4): wählt das Angebot mit der
##   kleinsten Summe aus Wartezeit und Amortisationszeit (Kosten / Einkommenszuwachs) und spart
##   darauf, statt Kleinkram zu kaufen.
## Beide klicken mit fester Rate, bestechen jeden Umweltprüfer und legen Widerstände bei,
## sobald das Geld reicht. Im Nanobot-Finale hält der Bot die Wärmelast mit
## [method GameSession.overclock] knapp unter der Notabschaltung ([member finale_target_heat]).

enum Strategy { CHEAPEST, GREEDY }

## Zeitraum, über den das Einkommen für den Kaufnutzen gemittelt wird (P8 -> P7, P10).
const VALUE_HORIZON_S: float = 600.0

## Gespielte Zeit pro Schritt (s) und Klicks pro Sekunde.
var step_s: float = 1.0
var clicks_per_s: int = 4
## Abbruch nach so viel Spielzeit.
var max_time_s: float = 3.0 * 3600.0
## Optional: wird nach jedem Schritt aufgerufen (z. B. Welt synchronisieren).
var on_step: Callable = Callable()
var strategy: Strategy = Strategy.CHEAPEST
## Wärmelast, auf die der Bot im Finale vor jedem Schritt hochklickt (0 = nicht übertakten).
var finale_target_heat: float = 0.95

var session: GameSession
var fmt: NumberFormat = NumberFormat.new()

## Spielzeit beim ersten Kauf je Produzent (ID -> s).
var unlock_times: Dictionary[String, float] = {}
var purchases: int = 0
var inspector_bribes: int = 0
var resistances_paid: int = 0
## Klicks zum Übertakten im Finale.
var overclock_clicks: int = 0
## Längste Spanne ohne einen einzigen Kauf (s).
var longest_gap_s: float = 0.0
## Gekaufte Fahrzeuge (M5.5 Teil 3): ID -> Spielzeit des Kaufs (s).
var vehicle_times: Dictionary[String, float] = {}

var _last_purchase_s: float = 0.0


func _init(p_session: GameSession) -> void:
	session = p_session
	fmt.set_locale("de")
	session.shop.set_buy_mode(1)


## Spielt, bis der Produzent [param producer_id] gekauft ist (oder die Zeit abläuft bzw.
## der Wald leer ist). true bei Erfolg.
func play_until_bought(producer_id: String) -> bool:
	var st: GameState = session.state
	while st.get_bought(producer_id) == 0:
		if st.play_time_s >= max_time_s or session.is_finished():
			return false
		step()
	return true


## Spielt bis zum Spielende (oder bis die Zeit abläuft). true bei Erfolg. [param until]
## optional: hält vorher an, sobald der Aufruf true liefert (z. B. „P10 gekauft“).
func play_until_finished(until: Callable = Callable()) -> bool:
	var st: GameState = session.state
	while not session.is_finished():
		if st.play_time_s >= max_time_s or (until.is_valid() and until.call()):
			return false
		step()
	return true


## Ein Schritt: Zeit vorrücken, klicken, Ereignisse, einkaufen.
func step() -> void:
	if finale_target_heat > 0.0 and session.finale().active:
		# Finale: vor dem Schritt auf die Ziel-Wärmelast hochklicken (die Klicks fällen auch).
		var n: int = NanoFinale.clicks_to_reach(
			session.defs, session.state.nano_heat, finale_target_heat
		)
		for i: int in n:
			session.click()
		session.overclock(n)
		overclock_clicks += n
	session.advance(step_s)
	for i: int in clicks_per_s * roundi(step_s):
		session.click()
	var e: GameSession.EventStatus = session.events()
	if e.inspector_visible and session.bribe_inspector():
		inspector_bribes += 1
	if e.has_resistance() and e.resistance_affordable and session.pay_resistance():
		resistances_paid += 1
	_buy_vehicles()
	if strategy == Strategy.GREEDY:
		while _buy_greedy():
			pass
	else:
		while _buy_cheapest():
			pass
	longest_gap_s = maxf(longest_gap_s, session.state.play_time_s - _last_purchase_s)
	if on_step.is_valid():
		on_step.call()


## Fahrzeuge über den Fuhrpark-Reiter kaufen, sobald sie höchstens 20 % des Kapitals kosten
## (wie der Simulator, Konzept 4).
func _buy_vehicles() -> void:
	for r: ShopModel.UpgradeRow in session.shop.vehicle_rows(fmt):
		if r.affordable and r.cost <= session.state.capital * 0.2:
			if session.shop.buy_upgrade_row(r.kind, r.id):
				vehicle_times[r.id] = session.state.play_time_s
				purchases += 1
				_last_purchase_s = session.state.play_time_s


func _buy_cheapest() -> bool:
	var shop: ShopModel = session.shop
	var st: GameState = session.state
	var best_cost: float = INF
	var best: Callable = Callable()
	for r: ShopModel.ProducerRow in shop.producer_rows():
		if r.unlocked and r.affordable and r.cost < best_cost:
			best_cost = r.cost
			best = _buy_producer.bind(r.id)
	for u: ShopModel.UpgradeRow in shop.upgrade_rows(fmt):
		if u.available and u.affordable and u.cost < best_cost:
			best_cost = u.cost
			best = shop.buy_upgrade_row.bind(u.kind, u.id)
	for c: ShopModel.ChoiceCard in shop.choice_cards(fmt):
		if not c.available or c.decided:
			continue
		var o: ShopModel.ChoiceOption = c.options[0]
		if o.affordable and o.cost < best_cost:
			best_cost = o.cost
			best = shop.choose.bind(c.id, o.id)
	if not best.is_valid() or best_cost > st.capital:
		return false
	var ok: bool = best.call()
	if ok:
		purchases += 1
		_last_purchase_s = st.play_time_s
	return ok


## Gierig: bestes Verhältnis aus Wartezeit + Amortisation; kauft nur, wenn das beste
## Angebot bezahlbar ist (sonst wird gespart).
func _buy_greedy() -> bool:
	var shop: ShopModel = session.shop
	var st: GameState = session.state
	var base: float = _income()
	var best_score: float = INF
	var best_cost: float = INF
	var best: Callable = Callable()
	for r: ShopModel.ProducerRow in shop.producer_rows():
		if not r.unlocked:
			continue
		st.bought[r.id] = st.get_bought(r.id) + 1
		var gain: float = _income() - base
		st.bought[r.id] -= 1
		if st.bought[r.id] <= 0:
			st.bought.erase(r.id)
		var sc: float = _score(r.cost, gain, base)
		if sc < best_score:
			best_score = sc
			best_cost = r.cost
			best = _buy_producer.bind(r.id)
	for u: ShopModel.UpgradeRow in shop.upgrade_rows(fmt):
		if not u.available:
			continue
		var sc: float = _score(u.cost, _upgrade_gain(u, base), base)
		if sc < best_score:
			best_score = sc
			best_cost = u.cost
			best = shop.buy_upgrade_row.bind(u.kind, u.id)
	for c: ShopModel.ChoiceCard in shop.choice_cards(fmt):
		if not c.available or c.decided:
			continue
		for o: ShopModel.ChoiceOption in c.options:
			st.choices[c.id] = o.id
			var gain: float = _income() - base
			st.choices.erase(c.id)
			var sc: float = _score(o.cost, gain, base)
			if sc < best_score:
				best_score = sc
				best_cost = o.cost
				best = shop.choose.bind(c.id, o.id)
	if not best.is_valid() or best_cost > st.capital:
		return false
	var ok: bool = best.call()
	if ok:
		purchases += 1
		_last_purchase_s = st.play_time_s
	return ok


func _score(cost: float, gain: float, base: float) -> float:
	if gain <= 0.0:
		return INF
	var st: GameState = session.state
	var wait: float = 0.0
	if cost > st.capital:
		wait = (cost - st.capital) / base if base > 0.0 else INF
	return wait + cost / gain


func _upgrade_gain(u: ShopModel.UpgradeRow, base: float) -> float:
	var st: GameState = session.state
	var gain: float = 0.0
	match u.kind:
		ShopModel.KIND_TOOL:
			st.tool_level += 1
			gain = _income() - base
			st.tool_level -= 1
		ShopModel.KIND_REFINEMENT:
			st.refinement_level += 1
			gain = _income() - base
			st.refinement_level -= 1
		_:
			st.upgrades[u.id] = true
			gain = _income() - base
			st.upgrades.erase(u.id)
	return gain


## Einkommen pro Sekunde ohne Ereignis-Faktoren: Produktion über den Horizont gemittelt plus
## die Klicks des Bots.
func _income() -> float:
	var st: GameState = session.state
	var bonus: float = st.inspector_bonus_s
	var kind: String = st.resistance_kind
	st.inspector_bonus_s = 0.0
	st.resistance_kind = ""
	var m: Economy.Modifiers = session.eco.modifiers(st)
	var v: float = session.sim.flow(st, m).income_at(VALUE_HORIZON_S) / VALUE_HORIZON_S
	v += clicks_per_s * session.eco.click_income(st, m)
	st.inspector_bonus_s = bonus
	st.resistance_kind = kind
	return v


func _buy_producer(id: String) -> bool:
	var first: bool = session.state.get_bought(id) == 0
	var ok: bool = session.shop.buy_producer(id) > 0
	if ok and first:
		unlock_times[id] = session.state.play_time_s
	return ok

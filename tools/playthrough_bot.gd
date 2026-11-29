class_name PlaythroughBot
extends RefCounted
## Spielt eine laufende [GameSession] headless über die echte Spiellogik (M2-Abnahme
## „spielbar von 100 % bis ca. P4“): Zeit über [method GameSession.advance] (10-Hz-Takt),
## Klicks über [method GameSession.click], Käufe ausschließlich über das [ShopModel] der
## Partie (dieselben Zeilen und Kauf-Funktionen wie das Shop-Panel), Ereignisse über
## [method GameSession.bribe_inspector] und [method GameSession.pay_resistance].
##
## Strategie bewusst einfach (kein Balancing-Profil, siehe tools/balance_runner.gd dafür):
## klickt mit fester Rate, kauft immer das günstigste bezahlbare Angebot (Produzent ×1,
## Upgrade, Werkzeug, Veredelung oder bei Entweder-oder die erste Option), besticht jeden
## Umweltprüfer und legt Widerstände bei, sobald das Geld reicht.

## Gespielte Zeit pro Schritt (s) und Klicks pro Sekunde.
var step_s: float = 1.0
var clicks_per_s: int = 4
## Abbruch nach so viel Spielzeit.
var max_time_s: float = 3.0 * 3600.0
## Optional: wird nach jedem Schritt aufgerufen (z. B. Welt synchronisieren).
var on_step: Callable = Callable()

var session: GameSession
var fmt: NumberFormat = NumberFormat.new()

## Spielzeit beim ersten Kauf je Produzent (ID -> s).
var unlock_times: Dictionary[String, float] = {}
var purchases: int = 0
var inspector_bribes: int = 0
var resistances_paid: int = 0
## Längste Spanne ohne einen einzigen Kauf (s).
var longest_gap_s: float = 0.0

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


## Ein Schritt: Zeit vorrücken, klicken, Ereignisse, einkaufen.
func step() -> void:
	session.advance(step_s)
	for i: int in clicks_per_s * roundi(step_s):
		session.click()
	var e: GameSession.EventStatus = session.events()
	if e.inspector_visible and session.bribe_inspector():
		inspector_bribes += 1
	if e.has_resistance() and e.resistance_affordable and session.pay_resistance():
		resistances_paid += 1
	while _buy_cheapest():
		pass
	longest_gap_s = maxf(longest_gap_s, session.state.play_time_s - _last_purchase_s)
	if on_step.is_valid():
		on_step.call()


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


func _buy_producer(id: String) -> bool:
	var first: bool = session.state.get_bought(id) == 0
	var ok: bool = session.shop.buy_producer(id) > 0
	if ok and first:
		unlock_times[id] = session.state.play_time_s
	return ok

class_name PlaythroughBot
extends RefCounted
## Spielt eine laufende [GameSession] headless über die echte Spiellogik (M2-Abnahme
## „spielbar von 100 % bis ca. P4“): Zeit über [method GameSession.advance] (10-Hz-Takt),
## alle Aktionen als Befehle über [method GameSession.apply] (M5.6, wie ein Spieler): Klicks
## (`click`), Käufe über die Wachstumsstrategie der Partie (`buy_node`, derselbe Kauf wie ein
## Klick auf einen Knoten im Skill-Tree, M5.5 Teil 5) und beim Händler (`shop_buy`, M5.8),
## Ereignisse über
## `bribe_inspector` und `pay_resistance`.
##
## Zwei Strategien (kein Balancing-Profil, siehe tools/balance_runner.gd dafür):
## - [constant CHEAPEST] (Standard, M2-Abnahme bis P4): kauft immer den günstigsten bezahlbaren
##   Knoten (Produzent ×1, Rang, Upgrade oder Veredelung).
## - [constant GREEDY] (kompletter Durchlauf bis zum Ende, M4): wählt das Angebot mit der
##   kleinsten Summe aus Wartezeit und Amortisationszeit (Kosten / Einkommenszuwachs) und spart
##   darauf, statt Kleinkram zu kaufen.
## Beide klicken mit fester Rate, bestechen jeden Umweltprüfer und legen Widerstände bei,
## sobald das Geld reicht. Im Nanobot-Finale hält der Bot die Wärmelast mit
## [method GameSession.overclock] knapp unter der Notabschaltung ([member finale_target_heat]).

enum Strategy { CHEAPEST, GREEDY }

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
## Käufe über die Wachstumsstrategie ([SkillTree], M5.5 Teil 5): jeder Kauf des Bots.
var tree_purchases: int = 0
## Baum der Partie ([member GameSession.tree]).
var tree: SkillTree
## Optional: bekommt alle Ereignisse der Partie ([GameEvent]), z. B. `GameManager.dispatch_events`,
## wenn der Bot die Partie der Hauptszene spielt (sonst gehen sie verloren).
var event_sink: Callable = Callable()

var _last_purchase_s: float = 0.0


func _init(p_session: GameSession) -> void:
	session = p_session
	tree = p_session.tree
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
	tree.clicks_per_s = float(clicks_per_s)
	if finale_target_heat > 0.0 and session.finale().active:
		# Finale: vor dem Schritt auf die Ziel-Wärmelast hochklicken (die Klicks fällen auch).
		var n: int = NanoFinale.clicks_to_reach(
			session.defs, session.state.nano_heat, finale_target_heat
		)
		# Jeder Klick heizt im Finale um einen Klick an (Befehl `click`, wie im Spiel).
		for i: int in n:
			_apply(GameCommand.click())
		overclock_clicks += n
	_sink(session.advance(step_s).events)
	for i: int in clicks_per_s * roundi(step_s):
		_apply(GameCommand.click())
	var e: GameSession.EventStatus = session.events()
	if e.inspector_visible and _apply(GameCommand.bribe()).ok:
		inspector_bribes += 1
	if e.has_resistance() and e.resistance_affordable and _apply(GameCommand.pay_resistance()).ok:
		resistances_paid += 1
	_buy_shop()
	if _build_factory():
		pass  # spart auf einen Grundausbau des Werks
	elif strategy == Strategy.GREEDY:
		while _buy_greedy():
			pass
	else:
		while _buy_cheapest():
			pass
	longest_gap_s = maxf(longest_gap_s, session.state.play_time_s - _last_purchase_s)
	if on_step.is_valid():
		on_step.call()


## Werk (M5.7): Musterwerke wie ein Spieler setzen (Befehl `factory_blueprint`): den
## Grundausbau jeder freigegebenen Stufe, sobald er bezahlbar ist (bis dahin wird darauf gespart,
## Rückgabe true), den Vollausbau, sobald er höchstens 20 % des Kapitals kostet.
func _build_factory() -> bool:
	var defs: Defs = session.defs
	var st: GameState = session.state
	if not defs.factory.enabled:
		return false
	for k: int in range(1, st.refinement_level + 1):
		for size: String in [Factory.SIZE_BASE, Factory.SIZE_FULL]:
			var id: String = Factory.blueprint_id(defs, k, size)
			var cost: float = Factory.blueprint_cost(defs, st, id)
			if id == "" or cost <= 0.0:
				continue
			var limit: float = st.capital if size == Factory.SIZE_BASE else st.capital * 0.2
			if cost <= limit:
				_apply(GameCommand.factory_blueprint(id))
			elif size == Factory.SIZE_BASE:
				return true
	return false


## Befehl anwenden und seine Ereignisse weiterreichen.
func _apply(cmd: Dictionary) -> CommandResult:
	var r: CommandResult = session.apply(cmd)
	_sink(r.events)
	return r


func _sink(events: Array[Dictionary]) -> void:
	if event_sink.is_valid() and not events.is_empty():
		event_sink.call(events)


## Händler (M5.8, `docs/FORTSCHRITT.md` 5): das nächste Werkzeug, sobald es bezahlbar ist;
## Fahrzeuge und Ausrüstung, sobald sie höchstens 20 % des Kapitals kosten (wie der Simulator).
## Verbrauchsgüter kauft der Bot nicht.
func _buy_shop() -> void:
	var st: GameState = session.state
	var home: Vector2 = Vector2(st.host().x, st.host().z)
	for o: ShopCatalog.Offer in ShopCatalog.offers(session.defs, st, st.host()):
		if not o.affordable or o.cat == DefsProgress.CAT_CONSUMABLE:
			continue
		if o.cat != DefsProgress.CAT_TOOL and o.cost > st.capital * 0.2:
			continue
		# Käufe nur am Tresen (M5.10 B3); danach steht der Bot wieder, wo er war.
		ShopAccess.to_counter(session.defs, st.host())
		var ok: bool = _apply(GameCommand.shop_buy(o.id)).ok
		st.host().x = home.x
		st.host().z = home.y
		if not ok:
			continue
		purchases += 1
		_last_purchase_s = st.play_time_s
		if o.cat == DefsProgress.CAT_VEHICLE:
			vehicle_times[o.id] = st.play_time_s


## Knoten, deren nächster Schritt gekauft werden kann (Voraussetzung erfüllt), mit ihrem
## Status.
func _offers() -> Array[Array]:
	var out: Array[Array] = []
	var st: Dictionary[String, SkillTree.Status] = tree.statuses(fmt, false)
	for n: SkillTree.SkillNode in tree.nodes():
		var s: SkillTree.Status = st[n.id]
		if s.placeholder:
			continue
		var up: Defs.UpgradeDef = session.defs.get_upgrade(n.id)
		if up != null and ShopAccess.is_access_only(up):
			continue
		if s.state == SkillTree.State.AVAILABLE or s.state == SkillTree.State.AFFORDABLE:
			out.append([n, s])
	return out


func _buy_cheapest() -> bool:
	var best_cost: float = INF
	var best: String = ""
	for o: Array in _offers():
		var n: SkillTree.SkillNode = o[0]
		var s: SkillTree.Status = o[1]
		if s.state == SkillTree.State.AFFORDABLE and s.cost < best_cost:
			best_cost = s.cost
			best = n.id
	if best == "" or best_cost > session.state.capital:
		return false
	return _buy_node(best)


## Gierig: bestes Verhältnis aus Wartezeit + Amortisation; kauft nur, wenn das beste
## Angebot bezahlbar ist (sonst wird gespart).
func _buy_greedy() -> bool:
	var base: float = tree.income_value()
	var best_score: float = INF
	var best_cost: float = INF
	var best: String = ""
	for o: Array in _offers():
		var n: SkillTree.SkillNode = o[0]
		var s: SkillTree.Status = o[1]
		var sc: float = _score(s.cost, tree.income_gain(n.id), base)
		if sc < best_score:
			best_score = sc
			best_cost = s.cost
			best = n.id
	if best == "" or best_cost > session.state.capital:
		return false
	return _buy_node(best)


func _score(cost: float, gain: float, base: float) -> float:
	if gain <= 0.0:
		return INF
	var st: GameState = session.state
	var wait: float = 0.0
	if cost > st.capital:
		wait = (cost - st.capital) / base if base > 0.0 else INF
	return wait + cost / gain


## Kauft den nächsten Schritt des Knotens [param id] über [method SkillTree.buy].
func _buy_node(id: String) -> bool:
	var n: SkillTree.SkillNode = tree.node(id)
	var first: bool = n.kind == SkillTree.KIND_PRODUCER and session.state.get_bought(id) == 0
	if not _apply(GameCommand.buy_node(id, session.shop.buy_mode)).ok:
		return false
	if first:
		unlock_times[id] = session.state.play_time_s
	purchases += 1
	tree_purchases += 1
	_last_purchase_s = session.state.play_time_s
	return true

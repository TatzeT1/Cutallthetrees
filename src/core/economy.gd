class_name Economy
extends RefCounted
## Kosten- und Produktionsformeln (Plan 1.2, 2.1–2.3). Reine Logik ohne Nodes.
##
## Kosten des k-ten Stücks (k ab 0):   cost(k) = base * r^k
## Summe für n Stück ab Bestand k:    base * r^k * (r^n - 1) / (r - 1)
## Maximal kaufbar mit Geld g:         n = floor(log(g * (r - 1) / (base * r^k) + 1) / log(r))
##   (danach wird mit der Summenformel nachkorrigiert, damit Rundungsfehler nie
##   einen Kauf erlauben, der sich nicht leisten lässt).
##
## Baumrate eines Produzenten = base_rate * Einheiten * Upgrade-Mult * Meilenstein-Mult
##   * globaler Mult * Ereignis-Mult. Einkommen = Bäume * $/Baum * Preisfaktor des Produzenten.
## Klick = Werkzeug * Klick-Mult + click_rate_pct * Bäume/s.

## Kaufmodus "Max" für [method bulk_amount].
const BUY_MAX: int = -1
## Obergrenze für eine einzelne Massenbestellung (Schutz vor Endlosschleifen).
const MAX_BULK: int = 1_000_000

var defs: Defs

var _conc: Concession = null
var _conc_exp: int = -1


## Aggregierte Multiplikatoren aus gekauften Upgrades und gewählten Optionen.
## Für Hot Paths (Simulator) einmal berechnen und an die Raten-Funktionen übergeben.
class Modifiers:
	extends RefCounted
	## Pro Produzent (Index wie defs.producers).
	var producer_mult: PackedFloat64Array = []
	var producer_price_mult: PackedFloat64Array = []
	var spawn_mult: PackedFloat64Array = []
	var global_rate_mult: float = 1.0
	var price_mult: float = 1.0
	var click_mult: float = 1.0
	## Anteil der Bäume/s, der pro Klick zusätzlich gefällt wird (0.015 = 1,5 %).
	var click_rate_pct: float = 0.0
	var event_cost_mult: float = 1.0
	## Handholz (M5.7 Teil 2): höchste gekaufte Trage-Stufe und Abholservice.
	var carry_stage: int = 0
	var log_service: bool = false


func _init(p_defs: Defs) -> void:
	defs = p_defs


# --- Reine Kostenformeln ------------------------------------------------------------


## Kosten des nächsten Stücks bei Bestand [param owned].
static func cost_of_next(base: float, growth: float, owned: int) -> float:
	return base * pow(growth, owned)


## Kosten für [param n] Stück ab Bestand [param owned] (geometrische Reihe).
static func cost_of_n(base: float, growth: float, owned: int, n: int) -> float:
	if n <= 0:
		return 0.0
	var first: float = cost_of_next(base, growth, owned)
	if growth == 1.0:
		return first * n
	return first * (pow(growth, n) - 1.0) / (growth - 1.0)


## Wie viele Stück sich mit [param money] maximal kaufen lassen (höchstens [param limit]).
## Robust für Geld 0, negative/NaN/unendliche Werte und Überläufe.
static func max_affordable(
	base: float, growth: float, owned: int, money: float, limit: int = MAX_BULK
) -> int:
	if not is_finite(money) or money <= 0.0 or not base > 0.0 or not growth >= 1.0:
		return 0
	var first: float = cost_of_next(base, growth, owned)
	if not is_finite(first) or first > money:
		return 0
	var estimate: float
	if growth == 1.0:
		estimate = floorf(money / first)
	else:
		estimate = floorf(log(money * (growth - 1.0) / first + 1.0) / log(growth))
	if not is_finite(estimate):
		estimate = float(limit)
	var n: int = int(clampf(estimate, 1.0, float(limit)))
	# Nachkorrektur gegen Gleitkomma-Rundung (in der Praxis höchstens 1–2 Schritte).
	while n > 0 and not cost_of_n(base, growth, owned, n) <= money:
		n -= 1
	while n < limit and cost_of_n(base, growth, owned, n + 1) <= money:
		n += 1
	return n


# --- Produzenten kaufen ---------------------------------------------------------------


## Ein Produzent ist freigeschaltet, wenn vom vorigen mindestens eine Einheit gekauft wurde.
func is_producer_unlocked(state: GameState, producer_id: String) -> bool:
	var i: int = defs.producer_index(producer_id)
	if i < 0:
		return false
	return i == 0 or state.get_bought(defs.producers[i - 1].id) >= 1


## Kosten für [param n] weitere Einheiten (nur gekaufte zählen).
func producer_cost(state: GameState, producer_id: String, n: int = 1) -> float:
	var p: Defs.ProducerDef = defs.get_producer(producer_id)
	if p == null:
		return INF
	return cost_of_n(p.base_cost, p.cost_growth, state.get_bought(producer_id), n)


## Wie viele Einheiten sich gerade maximal kaufen lassen (0, wenn gesperrt).
func max_buyable(state: GameState, producer_id: String) -> int:
	var p: Defs.ProducerDef = defs.get_producer(producer_id)
	if p == null or not is_producer_unlocked(state, producer_id):
		return 0
	return max_affordable(p.base_cost, p.cost_growth, state.get_bought(producer_id), state.capital)


## Stückzahl für den Kaufmodus ×1 / ×10 / ×Max ([constant BUY_MAX]).
## Bei ×Max mindestens 1 (für die Preisanzeige), auch wenn das Geld nicht reicht.
func bulk_amount(state: GameState, producer_id: String, mode: int) -> int:
	if mode == BUY_MAX:
		return maxi(max_buyable(state, producer_id), 1)
	return maxi(mode, 1)


## true, wenn [param n] Einheiten freigeschaltet und bezahlbar sind.
func can_buy_producer(state: GameState, producer_id: String, n: int = 1) -> bool:
	if n < 1 or n > MAX_BULK or not is_producer_unlocked(state, producer_id):
		return false
	return producer_cost(state, producer_id, n) <= state.capital


## Kauft [param n] Einheiten. Gibt false zurück (ohne Änderung), wenn nicht möglich.
func buy_producer(state: GameState, producer_id: String, n: int = 1) -> bool:
	if not can_buy_producer(state, producer_id, n):
		return false
	state.capital -= producer_cost(state, producer_id, n)
	state.bought[producer_id] = state.get_bought(producer_id) + n
	return true


## Kauft so viele Einheiten wie möglich und gibt die Anzahl zurück.
func buy_producer_max(state: GameState, producer_id: String) -> int:
	var n: int = max_buyable(state, producer_id)
	if n > 0 and buy_producer(state, producer_id, n):
		return n
	return 0


# --- Multiplikatoren und Produktion ---------------------------------------------------


## Aggregiert alle Effekte aus gekauften Upgrades und gewählten Entweder-oder-Optionen.
func modifiers(state: GameState) -> Modifiers:
	var m: Modifiers = Modifiers.new()
	var n: int = defs.producers.size()
	m.producer_mult.resize(n)
	m.producer_mult.fill(1.0)
	m.producer_price_mult.resize(n)
	m.producer_price_mult.fill(1.0)
	m.spawn_mult.resize(n)
	m.spawn_mult.fill(1.0)
	for u: Defs.UpgradeDef in defs.upgrades:
		if state.has_upgrade(u.id):
			_apply_effects(m, u.effects)
	for c: Defs.ChoiceDef in defs.choices:
		var chosen: String = state.choices.get(c.id, "")
		for o: Defs.UpgradeDef in c.options:
			if o.id == chosen:
				_apply_effects(m, o.effects)
	return m


## Produkt aller Meilenstein-Multiplikatoren, die bei [param count] gekauften Einheiten
## erreicht sind.
func milestone_mult(count: int) -> float:
	var mult: float = 1.0
	for ms: Defs.MilestoneDef in defs.milestones:
		if count >= ms.count:
			mult *= ms.mult
	return mult


## Nächste Meilenstein-Anzahl über [param count] oder -1, wenn alle erreicht sind.
func next_milestone(count: int) -> int:
	for ms: Defs.MilestoneDef in defs.milestones:
		if count < ms.count:
			return ms.count
	return -1


## Gekaufte plus erzeugte Einheiten.
func units(state: GameState, producer_id: String) -> float:
	return float(state.get_bought(producer_id)) + state.get_produced(producer_id)


## Faktor durch aktive Ereignisse (Umweltprüfer-Bonus, Widerstand).
func event_rate_mult(state: GameState) -> float:
	var mult: float = 1.0
	if state.inspector_bonus_s > 0.0:
		mult *= defs.inspector.bonus_rate_mult
	if state.resistance_kind != "":
		var k: Defs.ResistanceKindDef = defs.get_resistance_kind(state.resistance_kind)
		if k != null:
			mult *= k.rate_mult
	return mult


## Bäume pro Sekunde einer einzelnen Einheit (ohne Ereignisse).
func producer_unit_rate(state: GameState, producer_id: String, mods: Modifiers = null) -> float:
	var i: int = defs.producer_index(producer_id)
	if i < 0:
		return 0.0
	var m: Modifiers = mods if mods != null else modifiers(state)
	var p: Defs.ProducerDef = defs.producers[i]
	return (
		p.base_rate
		* m.producer_mult[i]
		* milestone_mult(state.get_bought(producer_id))
		* m.global_rate_mult
	)


## Bäume pro Sekunde aller Einheiten eines Produzenten (mit Ereignissen).
func producer_rate(state: GameState, producer_id: String, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	return (
		producer_unit_rate(state, producer_id, m)
		* units(state, producer_id)
		* event_rate_mult(state)
	)


## Gesamte automatische Baumrate (ohne Klicks).
func trees_per_second(state: GameState, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	var total: float = 0.0
	for p: Defs.ProducerDef in defs.producers:
		total += producer_rate(state, p.id, m)
	return total


## Aktueller Preis pro Baum (Veredelungsstufe * Preis-Multiplikatoren). Mit Werk (M5.7) nur der
## Anteil, den das Werk laut letzter Schichtmeldung verarbeitet ([method Factory.price]).
func price_per_tree(state: GameState, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	if defs.factory.enabled:
		return Factory.price(defs, state, m.price_mult)
	var level: int = clampi(state.refinement_level, 0, defs.refinements.size() - 1)
	return defs.refinements[level].price_per_tree * m.price_mult


## Schichtmeldung des Werks (M5.7): Auslastung je Stufe aus Kapazität und Weltstämmen
## wS = Konzessionsrate der automatischen Baumrate ohne Ereignis-Faktoren (Bestechungs-Bonus,
## Widerstand) und ohne Klicks. Ohne Werk in den Spieldaten passiert nichts.
func factory_latch(state: GameState, mods: Modifiers = null) -> void:
	if not defs.factory.enabled:
		return
	var m: Modifiers = mods if mods != null else modifiers(state)
	var base: float = 0.0
	for p: Defs.ProducerDef in defs.producers:
		base += producer_unit_rate(state, p.id, m) * units(state, p.id)
	if _conc == null or _conc_exp != state.concession_expansions:
		_conc = Concession.from_defs(defs, state.concession_expansions)
		_conc_exp = state.concession_expansions
	Factory.latch(defs, state, Factory.world_stems(_conc, base, state.felled))


## Einkommen pro Sekunde aus Produzenten (berücksichtigt Preisfaktoren wie bei P5).
func income_per_second(state: GameState, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	var price: float = price_per_tree(state, m)
	var total: float = 0.0
	for i: int in defs.producers.size():
		var p: Defs.ProducerDef = defs.producers[i]
		total += producer_rate(state, p.id, m) * price * p.price_factor * m.producer_price_mult[i]
	return total


## Erzeugte Einheiten pro Sekunde, die [param producer_id] herstellt (P8 -> P7).
func spawn_rate(state: GameState, producer_id: String, mods: Modifiers = null) -> float:
	var i: int = defs.producer_index(producer_id)
	if i < 0 or defs.producers[i].spawns_producer == "":
		return 0.0
	var m: Modifiers = mods if mods != null else modifiers(state)
	return defs.producers[i].spawn_rate * m.spawn_mult[i] * units(state, producer_id)


# --- Klicken ---------------------------------------------------------------------------


## Bäume pro Klick: Werkzeug * Klick-Mult + click_rate_pct * aktuelle Bäume/s.
func click_trees(state: GameState, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	var level: int = clampi(state.tool_level, 0, defs.tools.size() - 1)
	return (
		defs.tools[level].trees_per_click * m.click_mult
		+ m.click_rate_pct * trees_per_second(state, m)
	)


## Geld pro Klick (ohne Kappung am Waldrest). Der Werkzeug-Anteil wird zum aktuellen
## Preis pro Baum verkauft, der Anteil aus click_rate_pct zum mittleren Preis der Produktion
## (also mit den Preisfaktoren der Produzenten, z. B. P5 und P10). So umgehen Klicks den
## niedrigen Preisfaktor der Nanobots nicht.
func click_income(state: GameState, mods: Modifiers = null) -> float:
	var m: Modifiers = mods if mods != null else modifiers(state)
	var level: int = clampi(state.tool_level, 0, defs.tools.size() - 1)
	return (
		defs.tools[level].trees_per_click * m.click_mult * price_per_tree(state, m)
		+ m.click_rate_pct * income_per_second(state, m)
	)


## Ein Klick: fällt Bäume (höchstens den Rest des Waldes) und verbucht das Geld.
## Gibt die gefällten Bäume zurück.
func click(state: GameState, mods: Modifiers = null, paid: bool = true) -> float:
	return click_many(state, 1, mods, paid)


## [param count] Klicks auf einmal (gleiches Ergebnis wie count × [method click], solange sich
## dazwischen nichts ändert). Für den Simulator und schnelle Klickfolgen. Gibt die gefällten
## Bäume zurück; count <= 0 bewirkt nichts. [param paid] = false: Die Bäume fallen, Geld gibt es
## erst für die Stämme beim Händler (Handholz bis zum Abholservice, M5.7 Teil 2, [HandLogs]).
func click_many(
	state: GameState, count: int, mods: Economy.Modifiers = null, paid: bool = true
) -> float:
	if count <= 0:
		return 0.0
	var m: Modifiers = mods if mods != null else modifiers(state)
	var remaining: float = remaining_trees(state)
	var full: float = click_trees(state, m) * count
	var trees: float = minf(full, remaining)
	# Am Waldrest gekappt: Geld anteilig zu den tatsächlich gefällten Bäumen.
	var income: float = 0.0
	if paid:
		income = click_income(state, m) * count * (trees / full if full > 0.0 else 0.0)
	# Spielende exakt bei gefällt == Ziel (keine Rundungsreste, kein Überschießen).
	state.felled = defs.target_trees if trees >= remaining else state.felled + trees
	state.capital += income
	state.total_earned += income
	state.clicks += count
	return trees


# --- Upgrades, Entweder-oder, Werkzeuge, Veredelung ------------------------------------------


## Upgrade ist sichtbar/kaufbar (noch nicht gekauft, Voraussetzung erfüllt).
func is_upgrade_available(state: GameState, upgrade_id: String) -> bool:
	var u: Defs.UpgradeDef = defs.get_upgrade(upgrade_id)
	return (
		u != null
		and not state.has_upgrade(upgrade_id)
		and _req_met(state, u.req_producer, u.req_count)
	)


## Kauft ein Upgrade. false (ohne Änderung), wenn nicht verfügbar oder zu teuer.
func buy_upgrade(state: GameState, upgrade_id: String) -> bool:
	if not is_upgrade_available(state, upgrade_id):
		return false
	var u: Defs.UpgradeDef = defs.get_upgrade(upgrade_id)
	if u.cost > state.capital:
		return false
	state.capital -= u.cost
	state.upgrades[upgrade_id] = true
	return true


## Entweder-oder-Paar ist noch offen und die Voraussetzung erfüllt.
func is_choice_available(state: GameState, choice_id: String) -> bool:
	var c: Defs.ChoiceDef = defs.get_choice(choice_id)
	return (
		c != null
		and not state.choices.has(choice_id)
		and _req_met(state, c.req_producer, c.req_count)
	)


## true, wenn die Option endgültig gesperrt ist (die andere wurde gewählt).
func is_choice_option_locked(state: GameState, choice_id: String, option_id: String) -> bool:
	var chosen: String = state.choices.get(choice_id, "")
	return chosen != "" and chosen != option_id


## Wählt eine Option eines Entweder-oder-Paares (bezahlt sie). Die andere ist danach gesperrt.
func buy_choice(state: GameState, choice_id: String, option_id: String) -> bool:
	if not is_choice_available(state, choice_id):
		return false
	var opt: Defs.UpgradeDef = null
	for o: Defs.UpgradeDef in defs.get_choice(choice_id).options:
		if o.id == option_id:
			opt = o
	if opt == null or opt.cost > state.capital:
		return false
	state.capital -= opt.cost
	state.choices[choice_id] = option_id
	return true


## Nächstes Klick-Werkzeug oder null, wenn das beste erreicht ist.
func next_tool(state: GameState) -> Defs.ToolDef:
	var i: int = state.tool_level + 1
	return defs.tools[i] if i >= 1 and i < defs.tools.size() else null


## Das nächste Werkzeug ist kaufbar, sobald das Geld reicht (Voraussetzung erfüllt, M5.6b).
func is_tool_available(state: GameState) -> bool:
	var t: Defs.ToolDef = next_tool(state)
	return t != null and _req_met(state, t.req_producer, t.req_count)


## Kauft das nächste Werkzeug.
func buy_next_tool(state: GameState) -> bool:
	var t: Defs.ToolDef = next_tool(state)
	if t == null or not is_tool_available(state) or t.cost > state.capital:
		return false
	state.capital -= t.cost
	state.tool_level += 1
	return true


## Aktuelle Veredelungsstufe (das Produkt, das gerade verkauft wird). Begrenzt die Stufe
## wie [method price_per_tree]; null nur bei leerer Kette.
func current_refinement(state: GameState) -> Defs.RefinementDef:
	if defs.refinements.is_empty():
		return null
	return defs.refinements[clampi(state.refinement_level, 0, defs.refinements.size() - 1)]


## Nächste Veredelungsstufe oder null, wenn die letzte erreicht ist.
func next_refinement(state: GameState) -> Defs.RefinementDef:
	var i: int = state.refinement_level + 1
	return defs.refinements[i] if i >= 1 and i < defs.refinements.size() else null


## Die nächste Veredelungsstufe existiert und ihre Voraussetzung ist erfüllt.
func is_refinement_available(state: GameState) -> bool:
	var r: Defs.RefinementDef = next_refinement(state)
	return r != null and _req_met(state, r.req_producer, r.req_count)


## Kauft die nächste Veredelungsstufe.
func buy_next_refinement(state: GameState) -> bool:
	if not is_refinement_available(state):
		return false
	var r: Defs.RefinementDef = next_refinement(state)
	if r.cost > state.capital:
		return false
	state.capital -= r.cost
	state.refinement_level += 1
	# Werk (M5.7): neue Werksnorm/Baureihe und neue Stufe sofort melden.
	if defs.factory.enabled:
		Factory.refresh(defs, state)
		factory_latch(state)
	return true


# --- Ereignis-Kosten und Fortschritt ------------------------------------------------------


## Preis, um einen Widerstand der Art [param kind_id] zu beenden: Einkommen pro Sekunde
## (ohne Ereignis-Faktoren) * cost_income_seconds, mindestens min_cost, mal Lobby-Rabatt.
func resistance_cost(state: GameState, kind_id: String, mods: Modifiers = null) -> float:
	var k: Defs.ResistanceKindDef = defs.get_resistance_kind(kind_id)
	if k == null:
		return 0.0
	var m: Modifiers = mods if mods != null else modifiers(state)
	var ev: float = event_rate_mult(state)
	var base_income: float = income_per_second(state, m) / ev if ev > 0.0 else 0.0
	return maxf(k.min_cost, base_income * k.cost_income_seconds) * m.event_cost_mult


## Bezahlt den aktiven Widerstand. false, wenn keiner aktiv ist oder das Geld fehlt.
func pay_resistance(state: GameState) -> bool:
	if state.resistance_kind == "":
		return false
	var cost: float = resistance_cost(state, state.resistance_kind)
	if cost > state.capital:
		return false
	state.capital -= cost
	state.resistance_kind = ""
	state.resistance_left_s = 0.0
	state.resistances_paid += 1
	return true


## Verbleibende Bäume (nie negativ).
func remaining_trees(state: GameState) -> float:
	return maxf(defs.target_trees - state.felled, 0.0)


## Gerodeter Anteil 0..1 (direkt aus gefällt/ziel, Plan 2.4).
func progress(state: GameState) -> float:
	return clampf(state.felled / defs.target_trees, 0.0, 1.0)


## Verbleibender Wald 0..1, berechnet als Rest/Ziel (genauer als 1 - progress nahe 100 %).
func forest_remaining_fraction(state: GameState) -> float:
	return remaining_trees(state) / defs.target_trees


# --- intern ------------------------------------------------------------------------------


func _req_met(state: GameState, req_producer: String, req_count: int) -> bool:
	return req_producer == "" or state.get_bought(req_producer) >= req_count


func _apply_effects(m: Modifiers, effects: Array[Defs.EffectDef]) -> void:
	for fx: Defs.EffectDef in effects:
		match fx.type:
			Defs.EFFECT_PRODUCER_MULT:
				var i: int = defs.producer_index(fx.target)
				m.producer_mult[i] *= fx.value
			Defs.EFFECT_PRODUCER_PRICE_MULT:
				var i: int = defs.producer_index(fx.target)
				m.producer_price_mult[i] *= fx.value
			Defs.EFFECT_SPAWN_MULT:
				var i: int = defs.producer_index(fx.target)
				m.spawn_mult[i] *= fx.value
			Defs.EFFECT_GLOBAL_RATE_MULT:
				m.global_rate_mult *= fx.value
			Defs.EFFECT_PRICE_MULT:
				m.price_mult *= fx.value
			Defs.EFFECT_CLICK_MULT:
				m.click_mult *= fx.value
			Defs.EFFECT_CLICK_RATE_PCT:
				m.click_rate_pct += fx.value
			Defs.EFFECT_EVENT_COST_MULT:
				m.event_cost_mult *= fx.value
			Defs.EFFECT_CARRY_STAGE:
				m.carry_stage = maxi(m.carry_stage, int(fx.value))
			Defs.EFFECT_LOG_SERVICE:
				m.log_service = true

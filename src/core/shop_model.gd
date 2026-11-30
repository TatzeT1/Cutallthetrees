class_name ShopModel
extends RefCounted
## UI-unabhängige Shop-Schicht (Plan 2.6, M2 Schritt 2). Reine Logik ohne Nodes.
##
## Bereitet Produzenten, Upgrades (inkl. Werkzeuge und Veredelung) und Entweder-oder-Karten
## als einfache Zeilen-Objekte auf und führt Käufe aus. Alle Preise, Raten und Regeln kommen
## aus [Economy]; hier wird nichts nachgerechnet, nur ausgewählt, sortiert und beschrieben.
## Texte liefert das Modell nur als Übersetzungs-Keys plus formatierte Zahlen; das
## Übersetzen übernimmt die UI (src/ui/shop_panel.gd).
##
## Sichtbarkeit (damit die Liste bei 1280x720 übersichtlich bleibt):
## - Produzenten: alle freigeschalteten plus der erste gesperrte (als Ausblick).
## - Upgrades: alle kaufbaren; je Produzent zusätzlich das nächste noch gesperrte, sobald
##   der Produzent freigeschaltet ist. Gekaufte Upgrades verschwinden.
## - Werkzeug und Veredelung: jeweils die nächste Stufe (gesperrt, falls die Voraussetzung
##   fehlt).
## - Entweder-oder: entschiedene Karten, offene Karten und die nächste noch gesperrte.

## Kaufmengen in der Reihenfolge der Umschalter (×1, ×10, ×Max).
const BUY_MODES: Array[int] = [1, 10, Economy.BUY_MAX]

## Art einer Upgrade-Zeile.
const KIND_UPGRADE: String = "upgrade"
const KIND_TOOL: String = "tool"
const KIND_REFINEMENT: String = "refinement"
## Fahrzeug des Fuhrparks (M5.5 Teil 3, eigener Reiter bis zum Skill-Tree in Teil 5).
const KIND_VEHICLE: String = "vehicle"

## Übersetzungs-Keys der Effekt-Beschreibungen. Platzhalter: [Ziel-Name,] Wert.
const FX_KEYS: Dictionary[String, String] = {
	Defs.EFFECT_PRODUCER_MULT: "SHOP_FX_PRODUCER_MULT",
	Defs.EFFECT_PRODUCER_PRICE_MULT: "SHOP_FX_PRODUCER_PRICE_MULT",
	Defs.EFFECT_SPAWN_MULT: "SHOP_FX_SPAWN_MULT",
	Defs.EFFECT_GLOBAL_RATE_MULT: "SHOP_FX_GLOBAL_RATE_MULT",
	Defs.EFFECT_PRICE_MULT: "SHOP_FX_PRICE_MULT",
	Defs.EFFECT_CLICK_MULT: "SHOP_FX_CLICK_MULT",
	Defs.EFFECT_CLICK_RATE_PCT: "SHOP_FX_CLICK_RATE_PCT",
	Defs.EFFECT_EVENT_COST_MULT: "SHOP_FX_EVENT_COST_MULT",
	Defs.EFFECT_CARRY_STAGE: "SHOP_FX_CARRY_STAGE",
	Defs.EFFECT_LOG_SERVICE: "SHOP_FX_LOG_SERVICE",
}
## Art-Beschriftung der Upgrades: wird mit jeder zweiten Produzentenstufe „corporater“
## (Plan 2.5: „Die Upgrade-Texte werden mit der Zeit immer corporater“). Index = Stufe.
const UPGRADE_TIER_KEYS: PackedStringArray = [
	"SHOP_KIND_UPGRADE_T1",
	"SHOP_KIND_UPGRADE_T2",
	"SHOP_KIND_UPGRADE_T3",
	"SHOP_KIND_UPGRADE_T4",
	"SHOP_KIND_UPGRADE_T5",
]
const KIND_TOOL_KEY: String = "SHOP_KIND_TOOL"
const KIND_REFINEMENT_KEY: String = "SHOP_KIND_REFINEMENT"
const FX_TOOL_KEY: String = "SHOP_FX_TOOL"
const FX_REFINEMENT_KEY: String = "SHOP_FX_REFINEMENT"
const KIND_VEHICLE_KEY: String = "SHOP_KIND_VEHICLE"
const FX_VEHICLE_SPEED_KEY: String = "SHOP_FX_VEHICLE_SPEED"
const FX_VEHICLE_CEILING_KEY: String = "SHOP_FX_VEHICLE_CEILING"
const FX_VEHICLE_TOOL_KEY: String = "SHOP_FX_VEHICLE_TOOL"
## Ab diesem Faktor wird ein Multiplikator als „×n“ statt als Prozent angezeigt.
const FACTOR_DISPLAY_MIN: float = 2.0
## Echtes Minuszeichen für Prozent-Abzüge.
const MINUS: String = "−"

var eco: Economy
var defs: Defs
var state: GameState
## Angezeigte Kaufmenge: 1, 10 oder [constant Economy.BUY_MAX]. Reine Ansichtseinstellung
## (Client-Zustand, `docs/MULTIPLAYER.md` R4): Sie bestimmt nur, welche Stückzahl und welcher
## Preis in den Zeilen stehen; ein Kauf bekommt seine Menge als Argument (Befehl `buy_node`).
var buy_mode: int = 1


## Eine Zeile der Produzenten-Liste.
class ProducerRow:
	extends RefCounted
	var id: String = ""
	var index: int = 0
	var name_key: String = ""
	var desc_key: String = ""
	var unlocked: bool = false
	## Name des Produzenten, von dem eine Einheit zum Freischalten fehlt ("" = frei).
	var unlock_req_key: String = ""
	var bought: int = 0
	## Zusätzlich erzeugte Einheiten (P8 -> P7), getrennt gezählt.
	var produced: float = 0.0
	## Stückzahl des nächsten Kaufs im aktuellen Kaufmodus (mindestens 1).
	var amount: int = 1
	## Preis für [member amount] Stück.
	var cost: float = 0.0
	var affordable: bool = false
	## Bäume/s einer Einheit (ohne Ereignisse) und aller Einheiten (mit Ereignissen).
	var unit_rate: float = 0.0
	var total_rate: float = 0.0
	## Zuwachs der gesamten Bäume/s durch den Kauf von [member amount] Stück.
	var rate_gain: float = 0.0
	## Faktor auf $/Baum für das Holz dieses Produzenten (P5 < 1).
	var price_factor: float = 1.0
	## Erzeugt Einheiten dieses Produzenten (Name-Key) oder "".
	var spawns_key: String = ""
	## Selbstreplikation (P10): Verdopplungszeit in s, 0 = keine.
	var doubling_s: float = 0.0
	## Arbeitet nur live, nicht offline (Plan 3.3).
	var live_only: bool = false
	## Nächste Meilenstein-Anzahl oder -1, wenn alle erreicht sind.
	var next_milestone: int = -1
	## Faktor dieses Meilensteins auf die Rate (1,0, wenn keiner mehr kommt).
	var next_milestone_mult: float = 1.0


## Beschreibung eines Effekts: tr(key) % ([tr(target_key),] value_text).
class EffectLine:
	extends RefCounted
	var key: String = ""
	## Name-Key des Ziel-Produzenten oder "" bei globalen Effekten.
	var target_key: String = ""
	var value_text: String = ""


## Eine Zeile der Upgrade-Liste (Upgrade, nächstes Werkzeug oder nächste Veredelung).
class UpgradeRow:
	extends RefCounted
	var kind: String = KIND_UPGRADE
	## Übersetzungs-Key der Art-Beschriftung (Upgrades je nach Stufe „corporater“).
	var kind_key: String = ""
	## Position in einer Stufenleiter (Werkzeug, Veredelung), 1-basiert; 0 = keine Leiter.
	var step: int = 0
	var steps: int = 0
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## Voraussetzung erfüllt (kaufbar, sobald das Geld reicht).
	var available: bool = false
	var affordable: bool = false
	## Voraussetzung (Name-Key des Produzenten, Anzahl, aktueller Bestand); "" = keine.
	var req_key: String = ""
	var req_count: int = 0
	var req_have: int = 0
	var effects: Array[EffectLine] = []


## Eine Option einer Entweder-oder-Karte.
class ChoiceOption:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var affordable: bool = false
	## Diese Option wurde gewählt.
	var chosen: bool = false
	## Endgültig gesperrt, weil die andere gewählt wurde.
	var locked: bool = false
	var effects: Array[EffectLine] = []


## Eine Entweder-oder-Karte (zwei Optionen, die Wahl ist endgültig).
class ChoiceCard:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	## Offen und Voraussetzung erfüllt: eine Option kann gewählt werden.
	var available: bool = false
	## Bereits entschieden.
	var decided: bool = false
	var req_key: String = ""
	var req_count: int = 0
	var req_have: int = 0
	var options: Array[ChoiceOption] = []


func _init(p_eco: Economy, p_state: GameState) -> void:
	eco = p_eco
	defs = p_eco.defs
	state = p_state


# --- Kaufmodus ---------------------------------------------------------------------------


## Setzt die Kaufmenge (1, 10 oder [constant Economy.BUY_MAX]). false bei ungültigem Wert.
func set_buy_mode(mode: int) -> bool:
	if not BUY_MODES.has(mode):
		return false
	buy_mode = mode
	return true


## Schaltet zur nächsten Kaufmenge weiter (×1 -> ×10 -> ×Max -> ×1) und gibt sie zurück.
func cycle_buy_mode() -> int:
	var i: int = BUY_MODES.find(buy_mode)
	buy_mode = BUY_MODES[(i + 1) % BUY_MODES.size()]
	return buy_mode


## Übersetzungs-Key der Beschriftung eines Kaufmodus.
static func buy_mode_key(mode: int) -> String:
	match mode:
		1:
			return "SHOP_MODE_X1"
		10:
			return "SHOP_MODE_X10"
	return "SHOP_MODE_MAX"


## Käufe sind nur möglich, solange noch Wald steht.
func is_open() -> bool:
	return eco.remaining_trees(state) > 0.0


# --- Produzenten -------------------------------------------------------------------------


## Sichtbare Produzenten (alle freigeschalteten plus der erste gesperrte) in Spielreihenfolge.
func producer_rows() -> Array[ProducerRow]:
	var m: Economy.Modifiers = eco.modifiers(state)
	var rows: Array[ProducerRow] = []
	for p: Defs.ProducerDef in defs.producers:
		var row: ProducerRow = _producer_row(p, m)
		rows.append(row)
		if not row.unlocked:
			break
	return rows


## Zeile eines einzelnen Produzenten (auch wenn er nicht sichtbar wäre) oder null.
func producer_row(producer_id: String) -> ProducerRow:
	var p: Defs.ProducerDef = defs.get_producer(producer_id)
	if p == null:
		return null
	return _producer_row(p, eco.modifiers(state))


## Kauft im Kaufmodus [param mode] (0 = angezeigter Modus [member buy_mode]). Gibt die
## gekaufte Stückzahl zurück (0 = nicht möglich). ×10 kauft genau 10 oder nichts; ×Max kauft so
## viele wie bezahlbar.
func buy_producer(producer_id: String, mode: int = 0) -> int:
	if not is_open():
		return 0
	var m: int = mode if BUY_MODES.has(mode) else buy_mode
	if m == Economy.BUY_MAX:
		return eco.buy_producer_max(state, producer_id)
	return m if eco.buy_producer(state, producer_id, m) else 0


func _producer_row(p: Defs.ProducerDef, m: Economy.Modifiers) -> ProducerRow:
	var r: ProducerRow = ProducerRow.new()
	r.id = p.id
	r.index = defs.producer_index(p.id)
	r.name_key = p.name_key
	r.desc_key = p.desc_key
	r.unlocked = eco.is_producer_unlocked(state, p.id)
	if not r.unlocked and r.index > 0:
		r.unlock_req_key = defs.producers[r.index - 1].name_key
	r.bought = state.get_bought(p.id)
	r.produced = state.get_produced(p.id)
	r.amount = eco.bulk_amount(state, p.id, buy_mode)
	r.cost = eco.producer_cost(state, p.id, r.amount)
	r.affordable = is_open() and eco.can_buy_producer(state, p.id, r.amount)
	r.unit_rate = eco.producer_unit_rate(state, p.id, m)
	r.total_rate = eco.producer_rate(state, p.id, m)
	r.rate_gain = _rate_gain(p.id, r.amount, m)
	r.price_factor = p.price_factor
	if p.spawns_producer != "":
		r.spawns_key = defs.get_producer(p.spawns_producer).name_key
	r.doubling_s = p.replication_doubling_s
	r.live_only = p.live_only
	r.next_milestone = eco.next_milestone(r.bought)
	for ms: Defs.MilestoneDef in defs.milestones:
		if ms.count == r.next_milestone:
			r.next_milestone_mult = ms.mult
	return r


## Zuwachs der Bäume/s, wenn [param amount] Stück mehr gekauft wären. Rechnet mit
## [method Economy.trees_per_second] auf dem echten Zustand (kurz geändert, dann
## zurückgesetzt), damit Meilensteine und Ereignisse exakt wie im Spiel wirken.
func _rate_gain(producer_id: String, amount: int, m: Economy.Modifiers) -> float:
	var had: bool = state.bought.has(producer_id)
	var before_count: int = state.get_bought(producer_id)
	var before: float = eco.trees_per_second(state, m)
	state.bought[producer_id] = before_count + amount
	var after: float = eco.trees_per_second(state, m)
	if had:
		state.bought[producer_id] = before_count
	else:
		state.bought.erase(producer_id)
	return maxf(after - before, 0.0)


# --- Upgrades, Werkzeug, Veredelung ------------------------------------------------------


## Sichtbare Upgrade-Zeilen: kaufbare zuerst (nach Preis), dann gesperrte (nach Preis).
func upgrade_rows(fmt: NumberFormat) -> Array[UpgradeRow]:
	var rows: Array[UpgradeRow] = []
	var t: UpgradeRow = _tool_row(fmt)
	if t != null:
		rows.append(t)
	var ref: UpgradeRow = _refinement_row(fmt)
	if ref != null:
		rows.append(ref)
	var teaser_for: Dictionary[String, bool] = {}
	for u: Defs.UpgradeDef in _upgrades_by_cost():
		if state.has_upgrade(u.id):
			continue
		var available: bool = eco.is_upgrade_available(state, u.id)
		if not available:
			# Nur ein Ausblick je Produzent, und erst wenn er freigeschaltet ist.
			if teaser_for.has(u.req_producer):
				continue
			if not eco.is_producer_unlocked(state, u.req_producer):
				continue
			teaser_for[u.req_producer] = true
		rows.append(_upgrade_row(u, available, fmt))
	rows.sort_custom(_row_before)
	return rows


## Kauft eine Upgrade-Zeile ([member UpgradeRow.kind] + id). false, wenn nicht möglich.
func buy_upgrade_row(kind: String, id: String) -> bool:
	if not is_open():
		return false
	match kind:
		KIND_TOOL:
			var t: Defs.ToolDef = eco.next_tool(state)
			return t != null and t.id == id and eco.buy_next_tool(state)
		KIND_REFINEMENT:
			var r: Defs.RefinementDef = eco.next_refinement(state)
			return r != null and r.id == id and eco.buy_next_refinement(state)
		KIND_UPGRADE:
			return eco.buy_upgrade(state, id)
		KIND_VEHICLE:
			return Fleet.buy(defs, state, id)
	return false


func _upgrades_by_cost() -> Array[Defs.UpgradeDef]:
	var list: Array[Defs.UpgradeDef] = defs.upgrades.duplicate()
	list.sort_custom(func(a: Defs.UpgradeDef, b: Defs.UpgradeDef) -> bool: return a.cost < b.cost)
	return list


static func _row_before(a: UpgradeRow, b: UpgradeRow) -> bool:
	if a.available != b.available:
		return a.available
	return a.cost < b.cost


func _upgrade_row(u: Defs.UpgradeDef, available: bool, fmt: NumberFormat) -> UpgradeRow:
	var r: UpgradeRow = UpgradeRow.new()
	r.kind = KIND_UPGRADE
	r.kind_key = upgrade_kind_key(u)
	r.id = u.id
	r.name_key = u.name_key
	r.desc_key = u.desc_key
	r.cost = u.cost
	r.available = available
	r.affordable = is_open() and available and u.cost <= state.capital
	_set_req(r, u.req_producer, u.req_count)
	r.effects = describe_effects(u.effects, fmt)
	return r


## Art-Beschriftung eines Upgrades: richtet sich nach der Stufe des Produzenten, an dem
## es hängt (P1/P2 „Verbesserung“ … P9/P10 „Transformationsprogramm“).
func upgrade_kind_key(u: Defs.UpgradeDef) -> String:
	return UPGRADE_TIER_KEYS[upgrade_tier(
		defs.producer_index(u.req_producer), defs.producers.size()
	)]


## Stufe der Art-Beschriftung (0 bis Anzahl der Stufen − 1) für den Produzenten mit dem
## Index [param producer_index] von [param producer_count]. Unbekannt (−1) = unterste Stufe.
static func upgrade_tier(producer_index: int, producer_count: int) -> int:
	if producer_index <= 0 or producer_count <= 0:
		return 0
	var n: int = UPGRADE_TIER_KEYS.size()
	return clampi(floori(float(producer_index * n) / float(producer_count)), 0, n - 1)


func _tool_row(fmt: NumberFormat) -> UpgradeRow:
	var t: Defs.ToolDef = eco.next_tool(state)
	if t == null:
		return null
	var r: UpgradeRow = UpgradeRow.new()
	r.kind = KIND_TOOL
	r.kind_key = KIND_TOOL_KEY
	r.step = state.tool_level + 2
	r.steps = defs.tools.size()
	r.id = t.id
	r.name_key = t.name_key
	r.desc_key = t.desc_key
	r.cost = t.cost
	r.available = eco.is_tool_available(state)
	r.affordable = is_open() and r.available and t.cost <= state.capital
	_set_req(r, t.req_producer, t.req_count)
	r.effects = [_line(FX_TOOL_KEY, "", fmt.number(t.trees_per_click))]
	return r


func _refinement_row(fmt: NumberFormat) -> UpgradeRow:
	var ref: Defs.RefinementDef = eco.next_refinement(state)
	if ref == null:
		return null
	var r: UpgradeRow = UpgradeRow.new()
	r.kind = KIND_REFINEMENT
	r.kind_key = KIND_REFINEMENT_KEY
	r.step = state.refinement_level + 2
	r.steps = defs.refinements.size()
	r.id = ref.id
	r.name_key = ref.name_key
	r.desc_key = ref.desc_key
	r.cost = ref.cost
	r.available = eco.is_refinement_available(state)
	r.affordable = is_open() and r.available and ref.cost <= state.capital
	_set_req(r, ref.req_producer, ref.req_count)
	r.effects = [_line(FX_REFINEMENT_KEY, "", fmt.money(ref.price_per_tree))]
	return r


func _set_req(r: UpgradeRow, req_producer: String, req_count: int) -> void:
	var p: Defs.ProducerDef = defs.get_producer(req_producer)
	if p == null:
		return
	r.req_key = p.name_key
	r.req_count = req_count
	r.req_have = state.get_bought(req_producer)


# --- Entweder-oder -----------------------------------------------------------------------


## Sichtbare Karten: offene zuerst, dann die nächste gesperrte, entschiedene zuletzt
## (jeweils in Spielreihenfolge).
func choice_cards(fmt: NumberFormat) -> Array[ChoiceCard]:
	var open: Array[ChoiceCard] = []
	var teaser: Array[ChoiceCard] = []
	var decided: Array[ChoiceCard] = []
	for c: Defs.ChoiceDef in defs.choices:
		var card: ChoiceCard = _choice_card(c, fmt)
		if card.decided:
			decided.append(card)
		elif card.available:
			open.append(card)
		elif teaser.is_empty():
			teaser.append(card)
	open.append_array(teaser)
	open.append_array(decided)
	return open


## Wählt eine Option (bezahlt sie); die andere ist danach endgültig gesperrt.
func choose(choice_id: String, option_id: String) -> bool:
	if not is_open():
		return false
	return eco.buy_choice(state, choice_id, option_id)


func _choice_card(c: Defs.ChoiceDef, fmt: NumberFormat) -> ChoiceCard:
	var card: ChoiceCard = ChoiceCard.new()
	card.id = c.id
	card.name_key = c.name_key
	card.decided = state.choices.has(c.id)
	card.available = eco.is_choice_available(state, c.id)
	var p: Defs.ProducerDef = defs.get_producer(c.req_producer)
	if p != null:
		card.req_key = p.name_key
		card.req_count = c.req_count
		card.req_have = state.get_bought(c.req_producer)
	for o: Defs.UpgradeDef in c.options:
		var opt: ChoiceOption = ChoiceOption.new()
		opt.id = o.id
		opt.name_key = o.name_key
		opt.desc_key = o.desc_key
		opt.cost = o.cost
		opt.chosen = state.choices.get(c.id, "") == o.id
		opt.locked = eco.is_choice_option_locked(state, c.id, o.id)
		opt.affordable = is_open() and card.available and o.cost <= state.capital
		opt.effects = describe_effects(o.effects, fmt)
		card.options.append(opt)
	return card


# --- Zusammenfassung und Effekt-Texte ----------------------------------------------------


## Anzahl der Dinge, die gerade gekauft werden können (für das Abzeichen am eingeklappten
## Shop). Produzenten zählen mit einer Einheit, Entweder-oder-Karten einmal.
func affordable_count(fmt: NumberFormat) -> int:
	if not is_open():
		return 0
	var n: int = 0
	for p: Defs.ProducerDef in defs.producers:
		if eco.can_buy_producer(state, p.id, 1):
			n += 1
	for r: UpgradeRow in upgrade_rows(fmt):
		if r.affordable:
			n += 1
	for card: ChoiceCard in choice_cards(fmt):
		for o: ChoiceOption in card.options:
			if o.affordable:
				n += 1
				break
	for r: UpgradeRow in vehicle_rows(fmt):
		if r.affordable:
			n += 1
	return n


# --- Fuhrpark ----------------------------------------------------------------------------


## Fuhrpark-Reiter: freigeschaltete, noch nicht gekaufte Fahrzeuge (nach Preis), dann das
## nächste gesperrte als Ausblick. Gekaufte Fahrzeuge verschwinden (sie stehen im Fahrzeug-Rad).
func vehicle_rows(fmt: NumberFormat) -> Array[UpgradeRow]:
	var rows: Array[UpgradeRow] = []
	for v: DefsVehicles.VehicleDef in Fleet.offers(defs, state):
		rows.append(_vehicle_row(v, true, fmt))
	var next: DefsVehicles.VehicleDef = Fleet.teaser(defs, state)
	if next != null:
		rows.append(_vehicle_row(next, false, fmt))
	rows.sort_custom(_row_before)
	return rows


func _vehicle_row(v: DefsVehicles.VehicleDef, available: bool, fmt: NumberFormat) -> UpgradeRow:
	var r: UpgradeRow = UpgradeRow.new()
	r.kind = KIND_VEHICLE
	r.kind_key = KIND_VEHICLE_KEY
	r.step = defs.vehicles.find(v) + 1
	r.steps = defs.vehicles.size()
	r.id = v.id
	r.name_key = v.name_key
	r.desc_key = v.desc_key
	r.cost = v.cost
	r.available = available
	r.affordable = is_open() and available and v.cost <= state.capital
	_set_req(r, v.req_producer, maxi(v.req_count, 1))
	r.effects = [_line(FX_VEHICLE_SPEED_KEY, "", fmt.number(roundf(Fleet.travel_speed(v))))]
	if v.ceiling > 0.0:
		r.effects.append(_line(FX_VEHICLE_CEILING_KEY, "", fmt.number(v.ceiling)))
	var tool: Defs.UpgradeDef = defs.get_upgrade(v.tool_upgrade)
	if tool != null:
		r.effects.append(_line(FX_VEHICLE_TOOL_KEY, tool.name_key, ""))
	return r


## Effekt-Zeilen für eine Liste von Effekten.
func describe_effects(effects: Array[Defs.EffectDef], fmt: NumberFormat) -> Array[EffectLine]:
	var out: Array[EffectLine] = []
	for fx: Defs.EffectDef in effects:
		out.append(describe_effect(fx, fmt))
	return out


## Effekt als Key + Ziel + formatierter Wert, z. B. ("SHOP_FX_PRODUCER_MULT", "PROD_P1_NAME",
## "×2") oder ("SHOP_FX_PRICE_MULT", "", "−20 %").
func describe_effect(fx: Defs.EffectDef, fmt: NumberFormat) -> EffectLine:
	var target_key: String = ""
	if Defs.TARGETED_EFFECTS.has(fx.type):
		var p: Defs.ProducerDef = defs.get_producer(fx.target)
		target_key = p.name_key if p != null else ""
	var value_text: String = effect_value_text(fx.type, fx.value, fmt)
	# Handholz: Trage-Stufe als Stämme, Abholservice ohne Zahl.
	if fx.type == Defs.EFFECT_CARRY_STAGE:
		value_text = fmt.number(defs.hand_logs.capacity(int(fx.value)))
	elif fx.type == Defs.EFFECT_LOG_SERVICE:
		value_text = ""
	return _line(FX_KEYS.get(fx.type, "") as String, target_key, value_text)


## Wert eines Effekts als Text: Multiplikatoren ab ×2 als Faktor („×3“), sonst als
## Prozent-Änderung („+50 %“, „−20 %“); click_rate_pct als Prozent der Bäume/s („+1,5 %“).
static func effect_value_text(fx_type: String, value: float, fmt: NumberFormat) -> String:
	if fx_type == Defs.EFFECT_CLICK_RATE_PCT:
		return signed_percent(value * 100.0, fmt)
	if value >= FACTOR_DISPLAY_MIN:
		return "×" + fmt.number(value)
	return signed_percent((value - 1.0) * 100.0, fmt)


## Prozent-Änderung mit Vorzeichen: „+50 %“ / „−20 %“ (DE mit geschütztem Leerzeichen).
static func signed_percent(pct: float, fmt: NumberFormat) -> String:
	var rounded: float = snappedf(pct, 0.1)
	var prefix: String = MINUS if rounded < 0.0 else "+"
	var unit: String = NumberFormat.NBSP + "%" if fmt.is_german() else "%"
	return prefix + fmt.number(absf(rounded)) + unit


static func _line(key: String, target_key: String, value_text: String) -> EffectLine:
	var l: EffectLine = EffectLine.new()
	l.key = key
	l.target_key = target_key
	l.value_text = value_text
	return l

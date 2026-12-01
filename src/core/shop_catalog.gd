class_name ShopCatalog
extends RefCounted
## Händler-Shop (M5.8 Teil B1, `docs/FORTSCHRITT.md` 5): Werkzeuge, Ausrüstung, Fahrzeuge und
## Verbrauchsgüter mit Kauf, Inventar und Verkauf der Ladung. Getrennt von [ShopModel], das die
## Skilltree-Käufe behält. Reine Logik ohne Nodes.
##
## Gate = Vorgänger in derselben Reihe + Preis (`docs/FORTSCHRITT.md` 2): Werkzeug k setzt
## Werkzeug k−1 voraus, Fahrzeug k Fahrzeug k−1, Ausrüstung ihren `req` (auch ein Werkzeug,
## z. B. Gehörschutz nach der Kettensäge). Verbrauchsgüter haben keinen Vorgänger und kosten
## Grundpreis × Preisindex der Konzernstufe ([method Company.price_index]); die Stufe ist sonst
## nirgends ein Gate. Werkzeugstufe, Fahrzeuge und Konzern-Ausrüstung gehören dem Konzern,
## persönliche Ausrüstung und Inventar dem Spieler (FORTSCHRITT 9.3, Annahme 3).

## Gründe für Ablehnungen (zusätzlich zu [CommandResult]).
const LOCKED: String = "locked"
const OWNED: String = "owned"
const NO_MONEY: String = "no_money"
const INV_FULL: String = "inventory_full"
## Höchstmenge je Kauf.
const MAX_QTY: int = 100
## Setzling: Verbrauchsgut mit dynamischem Preis ([method sapling_price]), erst mit Schaufel oder
## Forstabteilung käuflich; die Menge landet in `inv.sapling` ([constant LogCommands.SAPLING]).
const SAPLING: String = LogCommands.SAPLING


## Ein Angebot im Shop.
class Offer:
	extends RefCounted
	var id: String = ""
	var cat: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## Name-Key des fehlenden Vorgängers ("" = keiner bzw. schon gekauft).
	var req_key: String = ""
	var owned: bool = false
	var unlocked: bool = false
	var affordable: bool = false
	## Verbrauchsgüter: Bestand im Inventar und Höchstmenge.
	var count: int = 0
	var max_count: int = 0


## Alle Angebote in Reiter-Reihenfolge (Werkzeuge, Ausrüstung, Fahrzeuge, Verbrauch) für den
## Spieler [param p]: bei Werkzeugen nur das nächste der Leiter.
static func offers(
	defs: Defs, state: GameState, p: PlayerState, markup: float = 0.0
) -> Array[Offer]:
	var out: Array[Offer] = _offers(defs, state, p)
	if markup > 0.0:
		for o: Offer in out:
			o.cost *= 1.0 + markup
			o.affordable = o.unlocked and not o.owned and o.cost <= state.capital
	return out


static func _offers(defs: Defs, state: GameState, p: PlayerState) -> Array[Offer]:
	var out: Array[Offer] = []
	var next: int = state.tool_level + 1
	if next < defs.tools.size():
		var t: Defs.ToolDef = defs.tools[next]
		out.append(_offer(defs, state, p, t.id, DefsProgress.CAT_TOOL, t.name_key, t.desc_key))
	for s: DefsProgress.ShopItemDef in defs.progress.shop:
		out.append(_offer(defs, state, p, s.id, DefsProgress.CAT_GEAR, s.name_key, s.desc_key))
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		out.append(_offer(defs, state, p, v.id, DefsProgress.CAT_VEHICLE, v.name_key, v.desc_key))
	for c: DefsProgress.ConsumableDef in defs.progress.consumables:
		var o: Offer = _offer(defs, state, p, c.id, DefsProgress.CAT_CONSUMABLE, c.name_key, "")
		o.desc_key = c.desc_key
		var single: String = c.bundle_item if c.bundle_item != "" else c.id
		o.count = p.inv.get(single, 0) if p != null else 0
		var sd: DefsProgress.ConsumableDef = defs.progress.consumable(single)
		o.max_count = sd.max_inv if sd != null else 0
		out.append(o)
	return out


static func _offer(
	defs: Defs, state: GameState, p: PlayerState, id: String, cat: String, nk: String, dk: String
) -> Offer:
	var o: Offer = Offer.new()
	o.id = id
	o.cat = cat
	o.name_key = nk
	o.desc_key = dk
	o.cost = price(defs, state, id)
	o.owned = owns(defs, state, p, id)
	o.unlocked = is_unlocked(defs, state, p, id)
	o.affordable = o.unlocked and not o.owned and o.cost <= state.capital
	if not o.unlocked:
		o.req_key = _name_key(defs, req_of(defs, state, id))
	return o


## Kategorie des Artikels [param id] ("" = unbekannt).
static func category(defs: Defs, id: String) -> String:
	for t: Defs.ToolDef in defs.tools:
		if t.id == id:
			return DefsProgress.CAT_TOOL
	if defs.progress.shop_item(id) != null:
		return DefsProgress.CAT_GEAR
	if defs.get_vehicle(id) != null:
		return DefsProgress.CAT_VEHICLE
	if defs.progress.consumable(id) != null:
		return DefsProgress.CAT_CONSUMABLE
	return ""


## Preis eines Stücks (Verbrauchsgüter mit Preisindex; INF = unbekannt).
static func price(defs: Defs, state: GameState, id: String) -> float:
	match category(defs, id):
		DefsProgress.CAT_TOOL:
			return defs.tools[_tool_index(defs, id)].cost
		DefsProgress.CAT_GEAR:
			return defs.progress.shop_item(id).cost
		DefsProgress.CAT_VEHICLE:
			return defs.get_vehicle(id).cost
		DefsProgress.CAT_CONSUMABLE:
			if id == SAPLING and defs.progress.forestry.enabled:
				return sapling_price(defs, state)
			return defs.progress.consumable(id).cost * Company.price_index(defs, state)
	return INF


## Preis eines Setzlings: [member DefsProgress.ForestryDef.sapling_cost_frac] (5 %) des aktuellen
## Werts eines vollen Plantagenbaums in Geld (`docs/FORTSCHRITT.md` 7).
static func sapling_price(defs: Defs, state: GameState) -> float:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	var eco: Economy = Economy.new(defs)
	var m: Economy.Modifiers = eco.modifiers(state)
	var full: float = Plantation.full_value(
		f, eco.concession(state).factor(state.felled), m.haul.plantation_price_mult
	)
	return Plantation.sapling_cost(f, full * eco.price_per_tree(state, m))


## Vorgänger des Artikels [param id] in seiner Reihe ("" = keiner).
static func req_of(defs: Defs, state: GameState, id: String) -> String:
	match category(defs, id):
		DefsProgress.CAT_TOOL:
			var i: int = _tool_index(defs, id)
			return defs.tools[i - 1].id if i > 0 and i > state.tool_level + 1 else ""
		DefsProgress.CAT_GEAR:
			return defs.progress.shop_item(id).req
		DefsProgress.CAT_VEHICLE:
			return defs.get_vehicle(id).req
	return ""


## Besitzt der Konzern bzw. der Spieler [param p] den Artikel (Verbrauchsgüter: nie).
static func owns(defs: Defs, state: GameState, p: PlayerState, id: String) -> bool:
	match category(defs, id):
		DefsProgress.CAT_TOOL:
			return _tool_index(defs, id) <= state.tool_level
		DefsProgress.CAT_GEAR:
			var s: DefsProgress.ShopItemDef = defs.progress.shop_item(id)
			if s.scope == DefsProgress.SCOPE_PLAYER:
				return p != null and p.gear.has(id)
			return state.progress.owns(id)
		DefsProgress.CAT_VEHICLE:
			return Fleet.owns(state, id)
	return false


## Vorgänger erfüllt (Werkzeuge: nur das nächste der Leiter).
static func is_unlocked(defs: Defs, state: GameState, p: PlayerState, id: String) -> bool:
	var cat: String = category(defs, id)
	if cat == DefsProgress.CAT_TOOL:
		return _tool_index(defs, id) <= state.tool_level + 1
	if cat == "":
		return false
	if id == SAPLING:
		return can_plant(defs, state, p)
	var req: String = req_of(defs, state, id)
	return req == "" or owns(defs, state, p, req)


## Setzlinge kaufbar: Schaufel (Effekt `plant_access`) oder Forstabteilung (Knoten `hire_gardener`).
static func can_plant(defs: Defs, state: GameState, p: PlayerState) -> bool:
	if not defs.progress.forestry.enabled:
		return false
	if state.has_upgrade(SkillHire.GARDENER_NODE):
		return true
	return p != null and Character.mods(defs, state, p).f(DefsProgress.FX_PLANT_ACCESS) > 0.0


## Kauft [param qty] Stück von [param id] für Spieler [param p] (Befehl `shop_buy`). "" = ok,
## sonst der Grund; ändert bei Ablehnung nichts.
static func buy(defs: Defs, state: GameState, p: PlayerState, id: String, qty: int = 1) -> String:
	var cat: String = category(defs, id)
	if cat == "" or p == null:
		return CommandResult.BAD_COMMAND
	if not is_unlocked(defs, state, p, id):
		return LOCKED
	if cat != DefsProgress.CAT_CONSUMABLE:
		if owns(defs, state, p, id):
			return OWNED
		if price(defs, state, id) > state.capital:
			return NO_MONEY
	match cat:
		DefsProgress.CAT_TOOL:
			state.capital -= price(defs, state, id)
			state.tool_level += 1
		DefsProgress.CAT_GEAR:
			state.capital -= price(defs, state, id)
			if defs.progress.shop_item(id).scope == DefsProgress.SCOPE_PLAYER:
				p.gear.append(id)
			else:
				state.progress.owned.append(id)
		DefsProgress.CAT_VEHICLE:
			if not Fleet.buy(defs, state, id):
				return CommandResult.NOT_POSSIBLE
		DefsProgress.CAT_CONSUMABLE:
			return _buy_consumable(defs, state, p, id, clampi(qty, 1, MAX_QTY))
	return ""


static func _buy_consumable(
	defs: Defs, state: GameState, p: PlayerState, id: String, qty: int
) -> String:
	var c: DefsProgress.ConsumableDef = defs.progress.consumable(id)
	var single: String = c.bundle_item if c.bundle_item != "" else id
	var per: int = c.bundle_count if c.bundle_item != "" else 1
	var sd: DefsProgress.ConsumableDef = defs.progress.consumable(single)
	if p.inv.get(single, 0) + per * qty > sd.max_inv:
		return INV_FULL
	var total: float = price(defs, state, id) * qty
	if total > state.capital:
		return NO_MONEY
	state.capital -= total
	p.inv[single] = p.inv.get(single, 0) + per * qty
	return ""


## Name-Key eines Artikels ("" = unbekannt).
static func _name_key(defs: Defs, id: String) -> String:
	match category(defs, id):
		DefsProgress.CAT_TOOL:
			return defs.tools[_tool_index(defs, id)].name_key
		DefsProgress.CAT_GEAR:
			return defs.progress.shop_item(id).name_key
		DefsProgress.CAT_VEHICLE:
			return defs.get_vehicle(id).name_key
		DefsProgress.CAT_CONSUMABLE:
			return defs.progress.consumable(id).name_key
	return ""


static func _tool_index(defs: Defs, id: String) -> int:
	for i: int in defs.tools.size():
		if defs.tools[i].id == id:
			return i
	return -1


## Anzahl der Angebote, die gerade bezahlbar und freigeschaltet sind (Zähler am Reiter).
static func affordable_count(defs: Defs, state: GameState, p: PlayerState) -> int:
	var n: int = 0
	for o: Offer in offers(defs, state, p):
		if o.affordable and o.cat != DefsProgress.CAT_CONSUMABLE:
			n += 1
	return n

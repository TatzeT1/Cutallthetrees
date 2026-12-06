class_name FactoryCarry
extends RefCounted
## Waren auf der Trage des Spielers (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 5.2): Waren aus dem
## Lager holen (`factory_take`) und beim Händler verkaufen (`shop_sell`). Eine Ware zählt wie ein
## Stamm für die Tragekapazität ([method HandLogCommands.capacity]). Reine Logik ohne Nodes.
##
## Auf der Trage steht je Gut `[Anzahl, Wert]`; der Wert ist die Summe V · B(Etikett) in Einheiten
## von P₀ ohne Markt-Faktor (Finanzwaren zahlen beim Händler [member DefsFactory3.MarketDef.
## finance_factor], Abschnitt 1.2). Bezahlt wird beim Verkauf: Wert · Geld je P₀-Einheit.

## Reichweite zum Lager (m) zusätzlich zur halben Kantenlänge des Teils.
const REACH_M: float = 3.0


## Trage aus einem Spielstand-Eintrag (tolerant).
static func read(v: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k: Variant in v as Dictionary:
		var e: Variant = (v as Dictionary)[k]
		if typeof(k) != TYPE_STRING or typeof(e) != TYPE_ARRAY or (e as Array).size() != 2:
			continue
		var n: int = FactoryMap.as_int((e as Array)[0])
		var val: Variant = (e as Array)[1]
		if n < 1 or n > DefsHandLogs.MAX_CARRY or typeof(val) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var f: float = val
		if is_finite(f) and f >= 0.0:
			out[k] = [n, f]
	return out


## Zahl der Waren auf der Trage.
static func count(p: PlayerState) -> int:
	var n: int = 0
	for k: Variant in p.goods:
		n += (p.goods[k] as Array)[0] as int
	return n


## Holt bis zu [param qty] Teile [param good] aus dem Lager [param id] auf die Trage von [param p].
## Gibt "" zurück (Menge in `out["qty"]`) oder den Grund.
static func take(
	s: GameSession, p: PlayerState, id: int, good: String, qty: int, out: Dictionary
) -> String:
	var w: FactoryWorks = s.state.works
	if w == null or p.vehicle != "":
		return CommandResult.NOT_POSSIBLE
	var part: FactoryMap.Part = w.map.part(id)
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if part == null:
		return FactoryWorks.NOT_FOUND
	var pd: DefsFactory3.PartDef = fd.part(part.type)
	if pd != null and pd.tube_fed and good == "log":
		if not near(part, pd, p):
			return CommandResult.OUT_OF_RANGE
		return ChuteTake.take(s, p, id, qty, out)
	if (
		pd == null
		or (pd.kind != DefsFactory3.KIND_STORAGE and pd.kind != DefsFactory3.KIND_STATION)
	):
		return FactoryWorks.NOT_FOUND
	if fd.item(good) == null:
		return FactoryWorks.NOT_FOUND
	if not near(part, pd, p):
		return CommandResult.OUT_OF_RANGE
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var room: int = HandLogCommands.capacity(s.defs, m, s.state, p) - p.logs.size() - count(p)
	var n: int = mini(qty, room)
	if n <= 0:
		return CommandResult.NOT_POSSIBLE
	var got: Dictionary = w.sim.take_from_store(id, good, n)
	var k: int = got["qty"] as int
	if k <= 0:
		return FactoryWorks.NOTHING
	var tag: int = got["tag"] as int
	var v: float = float(k) * fd.item(good).value * FactoryLogistics.tag_factor(fd, tag)
	add(p, good, k, v)
	out["good"] = good
	out["qty"] = k
	out["carried"] = count(p)
	return ""


## Legt [param qty] Waren mit dem Wert [param v] auf die Trage.
static func add(p: PlayerState, good: String, qty: int, v: float) -> void:
	var e: Array = p.goods.get(good, [0, 0.0])
	p.goods[good] = [(e[0] as int) + qty, (e[1] as float) + v]


## Erste Ware (nach Name sortiert) im Lager bzw. in der Station [param id] ("" = nichts oder kein
## Lager); für den Hinweis „E – Entnehmen“.
static func first_good(w: FactoryWorks, id: int) -> String:
	var part: FactoryMap.Part = w.map.part(id) if w != null else null
	var pd: DefsFactory3.PartDef = w.fd.part(part.type) if part != null else null
	if (
		pd == null
		or (pd.kind != DefsFactory3.KIND_STORAGE and pd.kind != DefsFactory3.KIND_STATION)
	):
		return ""
	var have: Dictionary = w.sim.part_contents(id)
	var keys: Array = have.keys()
	keys.sort()
	for g: Variant in keys:
		if (have[g] as int) > 0:
			return g as String
	return ""


static func near(part: FactoryMap.Part, pd: DefsFactory3.PartDef, p: PlayerState) -> bool:
	var c: Vector2i = FactoryMap.center_m(pd, part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
	var edge: float = float(maxi(pd.size.x, pd.size.y)) * DefsFactory3.CELL_M * 0.5
	return at.distance_to(Vector2(p.x, p.z)) <= edge + REACH_M


## Zeile der Trage, z. B. „5 Bretter, 2 Leim“ (Anzeige; [param name_of] übersetzt den Namens-Key).
static func line(p: PlayerState, name_of: Callable) -> String:
	var parts: PackedStringArray = []
	var keys: Array = p.goods.keys()
	keys.sort()
	for g: Variant in keys:
		var n: int = (p.goods[g] as Array)[0] as int
		parts.append("%d %s" % [n, name_of.call(BuildText.item_key(g as String)) as String])
	return ", ".join(parts)


## Was die Waren der Trage beim Händler brächten (ohne Reichweitenprüfung, ohne Buchung):
## `{"count", "money"}`.
static func worth(defs: Defs, eco: Economy, state: GameState, p: PlayerState) -> Dictionary:
	var out: Dictionary = {"count": 0, "money": 0.0}
	if p == null or p.goods.is_empty() or not FactoryPricing.f3(defs):
		return out
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var per: float = FactoryWorks.money_per_unit(defs, eco.modifiers(state).price_mult)
	var money: float = 0.0
	var n: int = 0
	var keys: Array = p.goods.keys()
	keys.sort()
	for g: Variant in keys:
		var e: Array = p.goods[g]
		var item: DefsFactory3.ItemDef = fd.item(g as String)
		var factor: float = 1.0
		if item != null and item.stage >= 4:
			factor = fd.market(FactoryLogistics.MARKET_TRADER).finance_factor
		money += (e[1] as float) * factor * per
		n += e[0] as int
	out["count"] = n
	out["money"] = money
	return out


## Wie [method worth], aber nur, wenn der Spieler in der Händlerzone steht (leer sonst): der
## Verkaufs-Hinweis „E – Verkaufen“ am Holzankauf.
static func preview(defs: Defs, eco: Economy, state: GameState, p: PlayerState) -> Dictionary:
	if p == null or p.goods.is_empty() or not FactoryPricing.f3(defs):
		return {}
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	if Vector2(p.x, p.z).distance_to(h.trader) > h.trader_radius + HandLogs.SLACK_M:
		return {}
	return worth(defs, eco, state, p)


## Verkauft alle Waren der Trage beim Händler (Spieler in der Händlerzone): gibt
## `{"count", "earned"}` zurück, leer, wenn nichts verkauft wurde. Bucht das Geld.
static func sell(s: GameSession, p: PlayerState) -> Dictionary:
	var pv: Dictionary = preview(s.defs, s.eco, s.state, p)
	if pv.is_empty():
		return {}
	var money: float = pv["money"] as float
	var n: int = pv["count"] as int
	p.goods = {}
	HandLogCommands.credit(s.state, money)
	if s.state.works != null and n > 0:
		s.state.works.hand_sold += n
	return {"count": n, "earned": money}

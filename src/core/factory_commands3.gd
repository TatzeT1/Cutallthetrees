class_name FactoryCommands3
extends RefCounted
## Werks-Befehle der Fabrik F3 (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 9.5): `factory_config`,
## `factory_insert`, `factory_take`, `station_route`. Alles, was Teile setzt oder abreißt
## (`factory_place|belt|row|remove`, `blueprint_save|paste`, `factory_undo`), läuft über
## [FactoryBuildRun] ([FactoryBuildCmds], Paket F). Gibt je Befehl "" oder den Grund zurück;
## Nutzdaten landen in [param data]. Reine Logik ohne Nodes.
##
## Teile haben IDs, die nie wiederverwendet werden; Bänder sind je Feld ein Teil.

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0)]
## Abstand (m) zur Weltlage, bis zu dem `factory_insert` wirkt (zusätzlich zur halben Kante).
const INSERT_REACH_M: float = 2.5


static func run(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, data: Dictionary
) -> String:
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	match type:
		GameCommand.FACTORY_PLACE, GameCommand.FACTORY_BELT, GameCommand.FACTORY_ROW:
			return FactoryBuildRun.run(s, type, cmd, p, data)
		GameCommand.FACTORY_REMOVE, GameCommand.BLUEPRINT_SAVE, GameCommand.BLUEPRINT_PASTE:
			return FactoryBuildRun.run(s, type, cmd, p, data)
		GameCommand.FACTORY_UNDO:
			return FactoryBuildRun.run(s, type, cmd, p, data)
		GameCommand.TERRAIN_LEVEL, GameCommand.TERRAIN_CLEAR:
			return FactoryPadCmds.run(s, w, cmd, data)
		GameCommand.FACTORY_CONFIG:
			return config(s, w, cmd)
		GameCommand.FACTORY_INSERT:
			return insert(s, w, cmd, p, data)
		GameCommand.FACTORY_TAKE:
			return FactoryCarry.take(
				s,
				p,
				GameCommand.arg_int(cmd, "id"),
				GameCommand.arg_str(cmd, "good"),
				GameCommand.arg_int(cmd, "qty", 1),
				data
			)
		GameCommand.STATION_ROUTE:
			return station_route(s, w, cmd)
	return CommandResult.NOT_POSSIBLE


# --- Einstellen --------------------------------------------------------------------------------


static func config(s: GameSession, w: FactoryWorks, cmd: Dictionary) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var id: int = GameCommand.arg_int(cmd, "id")
	var part: FactoryMap.Part = w.map.part(id)
	if part == null:
		return FactoryWorks.NOT_FOUND
	var args: Dictionary = cmd.get("args", {})
	var rev: int = w.map.rev
	var recipe: String = GameCommand.arg_str(cmd, "recipe")
	if recipe != "":
		if not FactoryLand.recipe_unlocked(s.defs, s.state, recipe):
			return FactoryMap.LOCKED
		if not w.map.configure(fd, id, "recipe", recipe):
			return FactoryMap.INVALID
	var shift: int = GameCommand.arg_int(cmd, "shift")
	if shift > 0 and not w.map.configure(fd, id, "shift", shift):
		return FactoryMap.INVALID
	var mk: int = GameCommand.arg_int(cmd, "mk")
	if mk > 0:
		if not FactoryLand.unlocked(s.defs, s.state, part.type, mk):
			return FactoryMap.LOCKED
		if not w.map.configure(fd, id, "mk", mk):
			return FactoryMap.INVALID
	if args.has("f0") and args.has("f1") and args.has("f2"):
		var filters: PackedStringArray = PackedStringArray(
			[
				GameCommand.arg_str(cmd, "f0"),
				GameCommand.arg_str(cmd, "f1"),
				GameCommand.arg_str(cmd, "f2"),
			]
		)
		if not w.map.configure(fd, id, "filters", filters):
			return FactoryMap.INVALID
	if w.map.rev == rev:
		return FactoryWorks.NOTHING
	w.changed(PackedInt32Array([id]))
	return ""


# --- Einlegen ----------------------------------------------------------------------------------


## Legt [param qty] Stämme der Trage an Annahme, Band oder Maschine; ist das Ziel ein Lager oder
## eine Station, wandern die Waren der Trage hinein.
static func insert(
	s: GameSession, w: FactoryWorks, cmd: Dictionary, p: PlayerState, data: Dictionary
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var part: FactoryMap.Part = w.map.part(GameCommand.arg_int(cmd, "id"))
	if part == null:
		return FactoryWorks.NOT_FOUND
	var pd: DefsFactory3.PartDef = fd.part(part.type)
	if pd == null or p.vehicle != "":
		return CommandResult.NOT_POSSIBLE
	var c: Vector2i = FactoryMap.center_m(pd, part)
	var edge: float = float(maxi(pd.size.x, pd.size.y)) * DefsFactory3.CELL_M * 0.5
	var at: Vector2 = FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
	if at.distance_to(Vector2(p.x, p.z)) > edge + INSERT_REACH_M:
		return CommandResult.OUT_OF_RANGE
	if pd.kind == DefsFactory3.KIND_STORAGE or pd.kind == DefsFactory3.KIND_STATION:
		return _insert_goods(s, w, part.id, p, data)
	var qty: int = clampi(GameCommand.arg_int(cmd, "qty", 1), 1, DefsHandLogs.MAX_CARRY)
	var conc: Concession = s.concession()
	var n: int = 0
	while n < qty and not p.logs.is_empty():
		var code: int = p.logs[0]
		var stat: float = HandLogs.value(conc, code, conc.factor(s.state.felled), 1.0)
		var value_h: int = roundi(stat * 100.0)
		var ok: bool = false
		if pd.kind == DefsFactory3.KIND_INTAKE:
			ok = w.sim.intake_offer(part.id, 1000, value_h) >= 1000
		else:
			var tag: int = FactoryNodes.tag_from_h(value_h)
			ok = w.sim.insert_log(part.id, w.sim.code_of("log", tag))
		if not ok:
			break
		p.logs.remove_at(0)
		n += 1
	if n == 0:
		return FactoryWorks.NOTHING
	if pd.kind == DefsFactory3.KIND_INTAKE:
		w.fed_hand[part.id] = w.fed_hand.get(part.id, 0) + n
	data["inserted"] = n
	return ""


static func _insert_goods(
	s: GameSession, w: FactoryWorks, id: int, p: PlayerState, data: Dictionary
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var total: int = 0
	var keys: Array = p.goods.keys()
	keys.sort()
	for g: Variant in keys:
		var e: Array = p.goods[g]
		var item: DefsFactory3.ItemDef = fd.item(g as String)
		if item == null:
			continue
		var qty: int = e[0] as int
		var per: float = (e[1] as float) / float(qty) / maxf(item.value, 1e-12)
		var tag: int = FactoryLogistics.tag_for(fd, per)
		var put: int = w.sim.store_add(id, g as String, qty, tag)
		total += put
		if put >= qty:
			p.goods.erase(g)
		elif put > 0:
			p.goods[g] = [qty - put, (e[1] as float) * float(qty - put) / float(qty)]
	if total == 0:
		return FactoryWorks.NOTHING
	data["inserted"] = total
	return ""


# --- Lkw ---------------------------------------------------------------------------------------


static func station_route(s: GameSession, w: FactoryWorks, cmd: Dictionary) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var id: int = GameCommand.arg_int(cmd, "id")
	var part: FactoryMap.Part = w.map.part(id)
	if part == null or part.type != "truck_station":
		return FactoryWorks.NOT_FOUND
	var trucks: int = GameCommand.arg_int(cmd, "trucks", 1)
	var market: String = GameCommand.arg_str(cmd, "target")
	if trucks <= 0:
		w.set_route(id, "", 0)
		return ""
	if fd.market(market) == null or not FactoryLand.market_unlocked(s.defs, s.state, market):
		return FactoryLogistics.ROUTE_NO_MARKET
	var path: FactoryLogistics.Path = FactoryLand.route(s.defs, part, market, s.state.world_seed)
	if path == null:
		return FactoryWorks.NO_ROUTE
	var now: int = w.route_trucks.get(id, 0)
	var others: int = w.van_count() - now
	if others + trucks > fd.limit("trucks"):
		return FactoryMap.LIMIT
	var cost: float = 0.0
	for k: int in range(w.van_count(), others + trucks):
		cost += fd.van_cost * pow(fd.van_growth, k)
	if cost > s.state.capital:
		return FactoryMap.TOO_EXPENSIVE
	s.state.capital -= cost
	w.spent += cost
	w.set_route(id, market, trucks)
	w.set_path(id, path)
	return ""

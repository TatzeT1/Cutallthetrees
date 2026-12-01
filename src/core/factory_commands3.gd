class_name FactoryCommands3
extends RefCounted
## Werks-Befehle der Fabrik F3 (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 9.5): `factory_place`,
## `factory_belt`, `factory_remove`, `factory_config`, `factory_insert`, `factory_take`,
## `station_route`. Die Prüfung läuft im Host ([FactoryMap.can_place] mit dem Gelände aus
## [FactoryLand]), Geld und Erstattung hier. Gibt je Befehl "" oder den Grund zurück; Nutzdaten
## landen in [param data]. Reine Logik ohne Nodes.
##
## Teile haben IDs, die nie wiederverwendet werden; Bänder sind je Feld ein Teil. Rampen, Lifte,
## Brücken, Reihen, Fundamente und Blaupausen folgen mit dem Bau-Modus (M5.9 Paket F); ein Band
## über zwei Ebenen lehnt `factory_belt` deshalb ab.

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0)]
## Abstand (m) zur Weltlage, bis zu dem `factory_insert` wirkt (zusätzlich zur halben Kante).
const INSERT_REACH_M: float = 2.5


static func run(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, data: Dictionary
) -> String:
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	match type:
		GameCommand.FACTORY_PLACE:
			return place(s, w, cmd)
		GameCommand.FACTORY_BELT:
			return belt(s, w, cmd, data)
		GameCommand.FACTORY_REMOVE:
			return remove(s, w, cmd, data)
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
	return Factory.DISABLED


# --- Setzen ------------------------------------------------------------------------------------


static func place(s: GameSession, w: FactoryWorks, cmd: Dictionary) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var part: FactoryMap.Part = FactoryMap.Part.make(
		GameCommand.arg_str(cmd, "type"),
		GameCommand.arg_int(cmd, "cx"),
		GameCommand.arg_int(cmd, "cz"),
		GameCommand.arg_int(cmd, "lvl"),
		GameCommand.arg_int(cmd, "rot"),
		GameCommand.arg_str(cmd, "recipe"),
		GameCommand.arg_int(cmd, "mk", 1)
	)
	var pd: DefsFactory3.PartDef = fd.part(part.type)
	if pd == null:
		return FactoryMap.INVALID
	if pd.is_belt() and GameCommand.arg_int(cmd, "mk", 0) <= 0:
		part.mk = best_belt_mk(s)
	var why: String = _fit_recipe(s, pd, part)
	if why != "":
		return why
	var ctx: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	why = w.map.can_place(fd, part, ctx)
	if why != FactoryMap.OK:
		return why
	var cost: float = w.next_price(part.type)
	if cost > s.state.capital:
		return FactoryMap.TOO_EXPENSIVE
	var id: int = w.map.add(part)
	if id < 0:
		return FactoryMap.OCCUPIED
	s.state.capital -= cost
	w.spent += cost
	w.changed(PackedInt32Array([id]))
	return ""


## Rezept der Maschine [param part]: leer = erstes freigeschaltetes, sonst muss es freigeschaltet
## sein; "" oder der Grund.
static func _fit_recipe(s: GameSession, pd: DefsFactory3.PartDef, part: FactoryMap.Part) -> String:
	if not pd.is_machine():
		return ""
	if part.recipe == "":
		for r: DefsFactory3.RecipeDef in s.defs.factory3.recipes_for(pd.id):
			if FactoryLand.recipe_unlocked(s.defs, s.state, r.id):
				part.recipe = r.id
				return ""
		return FactoryMap.LOCKED
	return "" if FactoryLand.recipe_unlocked(s.defs, s.state, part.recipe) else FactoryMap.LOCKED


## Höchste freigeschaltete Band-Stufe.
static func best_belt_mk(s: GameSession) -> int:
	var best: int = 1
	for b: DefsFactory3.BeltDef in s.defs.factory3.belts:
		if s.state.refinement_level >= s.defs.factory3.stage_of(b.unlock):
			best = maxi(best, b.mk)
	return best


# --- Bänder ------------------------------------------------------------------------------------


## Drehung (0 … 3), die die lokale Front +Y nach [param d] dreht.
static func rot_of(d: Vector2i) -> int:
	return maxi(DIRS.find(d), 0)


## Teile eines L-Pfads (Felder [param path]) mit Eingangsrichtung [param d_first] und Ausgang
## [param d_last]; leer bei einer Kehrtwende.
static func belt_parts(
	path: Array[Vector2i], d_first: Vector2i, d_last: Vector2i, lvl: int, mk: int
) -> Array[FactoryMap.Part]:
	var out: Array[FactoryMap.Part] = []
	for i: int in path.size():
		var d_in: Vector2i = d_first if i == 0 else path[i] - path[i - 1]
		var d_out: Vector2i = d_last if i == path.size() - 1 else path[i + 1] - path[i]
		if d_out == -d_in:
			return []
		var rot: int = rot_of(d_in)
		var type: String = "belt"
		if d_out != d_in:
			type = (
				"belt_curve_r"
				if FactoryMap.rotate(Vector2i(1, 0), rot) == d_out
				else "belt_curve_l"
			)
		out.append(FactoryMap.Part.make(type, path[i].x, path[i].y, lvl, rot, "", mk))
	return out


## L-Pfad von [param a] nach [param b]; [param corner] 0 = erst cx, 1 = erst cz.
static func l_path(a: Vector2i, b: Vector2i, corner: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [a]
	var cur: Vector2i = a
	var first_x: bool = corner == 0
	for leg: int in 2:
		var along_x: bool = first_x == (leg == 0)
		var target: int = b.x if along_x else b.y
		var step: int = signi(target - (cur.x if along_x else cur.y))
		while (cur.x if along_x else cur.y) != target:
			cur += Vector2i(step, 0) if along_x else Vector2i(0, step)
			out.append(cur)
	return out


static func belt(s: GameSession, w: FactoryWorks, cmd: Dictionary, data: Dictionary) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var lvl: int = GameCommand.arg_int(cmd, "l0")
	if lvl != GameCommand.arg_int(cmd, "l1", lvl):
		return FactoryMap.INVALID
	var a: Vector2i = Vector2i(GameCommand.arg_int(cmd, "cx0"), GameCommand.arg_int(cmd, "cz0"))
	var b: Vector2i = Vector2i(GameCommand.arg_int(cmd, "cx1"), GameCommand.arg_int(cmd, "cz1"))
	var path: Array[Vector2i] = l_path(a, b, GameCommand.arg_int(cmd, "corner"))
	if path.size() > fd.max_belt_path:
		return "too_long"
	var mk: int = GameCommand.arg_int(cmd, "mk", 0)
	if mk <= 0:
		mk = best_belt_mk(s)
	var d_first: Vector2i = _dir_arg(cmd, "in_dir")
	var d_last: Vector2i = _dir_arg(cmd, "out_dir")
	if d_first == Vector2i.ZERO:
		d_first = path[1] - path[0] if path.size() > 1 else DIRS[0]
	if d_last == Vector2i.ZERO:
		d_last = path[path.size() - 1] - path[path.size() - 2] if path.size() > 1 else d_first
	var parts: Array[FactoryMap.Part] = belt_parts(path, d_first, d_last, lvl, mk)
	if parts.is_empty():
		return FactoryMap.INVALID
	var added: PackedInt32Array = PackedInt32Array()
	var changed_ids: PackedInt32Array = PackedInt32Array()
	var pay: float = 0.0
	var ctx: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	ctx.affordable = Callable()
	var why: String = ""
	for part: FactoryMap.Part in parts:
		var have: FactoryMap.Part = w.map.part_at(part.cx, part.cz, part.lvl)
		if have != null:
			if not _same_belt(have, part):
				why = FactoryMap.OCCUPIED
				break
			if have.mk != part.mk:
				if not FactoryLand.unlocked(s.defs, s.state, have.type, part.mk):
					why = FactoryMap.LOCKED
					break
				if w.map.configure(fd, have.id, "mk", part.mk):
					changed_ids.append(have.id)
			continue
		why = w.map.can_place(fd, part, ctx)
		if why != FactoryMap.OK:
			break
		var price: float = w.next_price(part.type)
		if pay + price > s.state.capital:
			why = FactoryMap.TOO_EXPENSIVE
			break
		var id: int = w.map.add(part)
		if id < 0:
			why = FactoryMap.OCCUPIED
			break
		pay += price
		added.append(id)
		changed_ids.append(id)
	if why != "":
		for id: int in added:
			w.map.remove(id)
		return why
	if changed_ids.is_empty():
		return FactoryWorks.NOTHING
	s.state.capital -= pay
	w.spent += pay
	w.changed(changed_ids)
	data["placed"] = added.size()
	return ""


static func _same_belt(have: FactoryMap.Part, part: FactoryMap.Part) -> bool:
	return have.type == part.type and have.rot == part.rot


static func _dir_arg(cmd: Dictionary, key: String) -> Vector2i:
	var d: int = GameCommand.arg_int(cmd, key, -1)
	return DIRS[d] if d >= 0 and d <= 3 else Vector2i.ZERO


# --- Abriss, Einstellen ------------------------------------------------------------------------


static func remove(s: GameSession, w: FactoryWorks, cmd: Dictionary, data: Dictionary) -> String:
	var ids: Array[int] = []
	var args: Dictionary = cmd.get("args", {})
	if args.has("id"):
		ids.append(GameCommand.arg_int(cmd, "id"))
	else:
		var x0: int = mini(GameCommand.arg_int(cmd, "cx0"), GameCommand.arg_int(cmd, "cx1"))
		var x1: int = maxi(GameCommand.arg_int(cmd, "cx0"), GameCommand.arg_int(cmd, "cx1"))
		var z0: int = mini(GameCommand.arg_int(cmd, "cz0"), GameCommand.arg_int(cmd, "cz1"))
		var z1: int = maxi(GameCommand.arg_int(cmd, "cz0"), GameCommand.arg_int(cmd, "cz1"))
		var lvl: int = GameCommand.arg_int(cmd, "lvl")
		for id: int in w.map.ids():
			var part: FactoryMap.Part = w.map.part(id)
			for c: Vector3i in w.map.cells_of(part):
				if c.z == lvl and c.x >= x0 and c.x <= x1 and c.y >= z0 and c.y <= z1:
					ids.append(id)
					break
	var removed: PackedInt32Array = PackedInt32Array()
	for id: int in ids:
		var part: FactoryMap.Part = w.map.part(id)
		if part == null:
			continue
		s.state.capital += w.settle_removal(part.type)
		w.map.remove(id)
		removed.append(id)
	if removed.is_empty():
		return FactoryWorks.NOT_FOUND
	w.changed(removed)
	data["removed"] = removed.size()
	return ""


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
	if Vector2(float(c.x), float(c.y)).distance_to(Vector2(p.x, p.z)) > edge + INSERT_REACH_M:
		return CommandResult.OUT_OF_RANGE
	if pd.kind == DefsFactory3.KIND_STORAGE or pd.kind == DefsFactory3.KIND_STATION:
		return _insert_goods(s, w, part.id, p, data)
	var qty: int = clampi(GameCommand.arg_int(cmd, "qty", 1), 1, DefsFactory.MAX_CARRY)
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
	var path: FactoryLogistics.Path = FactoryLand.route(s.defs, part.cx, part.cz, market)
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

class_name FactoryBuildCmds
extends RefCounted
## Bau-Befehle des Ego-Baus (M5.9 Teil 3, Paket F; `docs/HOLZWIRTSCHAFT.md` 9.5): Beschreibungen
## als Dictionaries im Stil von [GameCommand] (`{"type", "player", "seq", "tick", "args"}`, flache
## Argumente ≤ 16), eine Referenz-Ausführung auf der [FactoryMap] ([method apply]) und die
## Gegenbefehle für Undo ([method undo_of]). Trägt sich NICHT in [GameCommand] ein.
##
## Dispatch durch die Partie (Paket D): `GameSession.apply` erkennt die Typen
## [constant PLACE] … [constant BLUEPRINT_PASTE] (Namen wie hier, Argumente `cx`/`cz` statt `x`/`y`
## des Altbestands), ruft [method apply] mit der Karte, dem [LandCtx] des Geländes, dem Geld
## und dem Blaupausen-Buch, bucht danach [member Outcome.spent] ab und [member Outcome.refunded]
## gut und gibt [member Outcome.record] an den Absender (für Undo) zurück. [method apply] ändert
## die Karte nur bei Erfolg („ganz oder gar nicht“). Die IDs der gesetzten Teile stehen in
## [member Outcome.placed] (erste Spalte).

const PLACE: String = "factory_place"
const BELT: String = "factory_belt"
const ROW: String = "factory_row"
const REMOVE: String = "factory_remove"
const BLUEPRINT_SAVE: String = "blueprint_save"
const BLUEPRINT_PASTE: String = "blueprint_paste"
const TYPES: PackedStringArray = [PLACE, BELT, ROW, REMOVE, BLUEPRINT_SAVE, BLUEPRINT_PASTE]
## Gründe zusätzlich zu den Gründen von [FactoryMap] und [FactoryBuild].
const BAD_TYPE: String = "bad_type"
const NOT_FOUND: String = "not_found"
## Das Teil hat sich seit dem Befehl geändert (Undo, `expect`).
const CHANGED: String = "changed"
const LOADED: String = "loaded"
## Das Teil trägt noch Platten oder Rampen (Paket W1): erst die obere Ebene abreißen.
const CARRIES: String = "carries"
## Gültige Größen der Undo-Liste im Client.
const UNDO_DEPTH: int = 20


## Ergebnis von [method apply].
class Outcome:
	extends RefCounted
	var ok: bool = false
	var reason: String = ""
	## Erster unzulässiger Teil-Index und seine Zelle (Ablehnung mit Grund und Zelle).
	var index: int = -1
	var cell: Vector3i = Vector3i.ZERO
	## Gesetzte bzw. abgerissene Teile als Zeilen von [method FactoryMap.Part.to_array].
	var placed: Array[Array] = []
	var removed: Array[Array] = []
	## Zu belasten bzw. gutzuschreiben.
	var spent: float = 0.0
	var refunded: float = 0.0
	## Abriss mit Erfolg: Grund, warum übrige Teile der Auswahl stehen blieben (sonst "").
	var rest_reason: String = ""

	## Aufzeichnung für [method FactoryBuildCmds.undo_of].
	var record: Dictionary = {}


# --- Befehle bauen ---------------------------------------------------------------------------


static func place(p: FactoryMap.Part) -> Dictionary:
	return (
		GameCommand
		. make(
			PLACE,
			{
				"type": p.type,
				"cx": p.cx,
				"cz": p.cz,
				"lvl": p.lvl,
				"rot": p.rot,
				"recipe": p.recipe,
				"mk": p.mk,
				"shift": p.shift,
				"filters": ";".join(p.filters),
			}
		)
	)


## Band ziehen: Start a, Ziel b (cx, cz, Ebene), Ecke 0/1, Bandstufe, Richtung in die erste und
## aus der letzten Zelle (−1 = Pfadrichtung).
static func belt(
	a: Vector3i, b: Vector3i, mk: int, corner: int = 0, dir0: int = -1, dir_end: int = -1
) -> Dictionary:
	return (
		GameCommand
		. make(
			BELT,
			{
				"cx0": a.x,
				"cz0": a.y,
				"l0": a.z,
				"cx1": b.x,
				"cz1": b.y,
				"l1": b.z,
				"corner": corner,
				"mk": mk,
				"d0": dir0,
				"d1": dir_end,
			}
		)
	)


static func row(
	type: String, a: Vector3i, rot: int, n: int, dir: int, gap: int = 0, recipe: String = ""
) -> Dictionary:
	return (
		GameCommand
		. make(
			ROW,
			{
				"type": type,
				"cx": a.x,
				"cz": a.y,
				"lvl": a.z,
				"rot": rot,
				"n": n,
				"dir": dir,
				"gap": gap,
				"recipe": recipe,
			}
		)
	)


## Reihen-Befehl aus dem Zoop von [param a] nach [param b] ([method FactoryBuild.row]).
static func row_between(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	type: String,
	a: Vector3i,
	b: Vector3i,
	rot: int,
	gap: int = 0,
	recipe: String = ""
) -> Dictionary:
	var n: int = FactoryBuild.row(fd, map, type, a, b, rot, gap, recipe).size()
	var h: Vector2i = FactoryBuild.row_dir(a, b)
	return row(type, a, rot, n, FactoryBuild.rot_of(h), gap, recipe)


## Abriss eines Teils über die ID; [param expect] = Typ, den es haben muss ("" = egal).
static func remove_id(id: int, expect: String = "") -> Dictionary:
	return GameCommand.make(
		REMOVE, {"id": id, "cx0": 0, "cz0": 0, "cx1": 0, "cz1": 0, "lvl": 0, "expect": expect}
	)


## Abriss aller Teile, die Felder des Rechtecks auf Ebene [param lvl] belegen (über Teile, nicht
## über Fläche).
static func remove_rect(cx0: int, cz0: int, cx1: int, cz1: int, lvl: int = 0) -> Dictionary:
	return GameCommand.make(
		REMOVE, {"id": -1, "cx0": cx0, "cz0": cz0, "cx1": cx1, "cz1": cz1, "lvl": lvl, "expect": ""}
	)


static func blueprint_save(
	cx0: int, cz0: int, cx1: int, cz1: int, lvl: int, slot: int, bp_name: String
) -> Dictionary:
	return GameCommand.make(
		BLUEPRINT_SAVE,
		{"cx0": cx0, "cz0": cz0, "cx1": cx1, "cz1": cz1, "lvl": lvl, "slot": slot, "name": bp_name}
	)


static func blueprint_paste(slot: int, cx: int, cz: int, lvl: int, rot: int) -> Dictionary:
	return GameCommand.make(
		BLUEPRINT_PASTE, {"slot": slot, "cx": cx, "cz": cz, "lvl": lvl, "rot": rot}
	)


# --- Undo ------------------------------------------------------------------------------------


## Gegenbefehle für eine Liste ausgeführter Aufzeichnungen (älteste zuerst) in der Reihenfolge, in
## der sie anzuwenden sind (jüngste Aktion zuerst). Eine Aufzeichnung ist
## `{"cmd": Befehl, "placed": [Zeilen], "removed": [Zeilen]}` ([member Outcome.record]); ein
## nacktes [constant PLACE] ohne Zeilen wird über die Zelle abgerissen. Gesetzte Teile werden
## über ihre ID (und `expect` = Typ) abgerissen, abgerissene Teile mit gleicher Drehung, Rezept,
## Stufe, Schicht und Filter neu gesetzt (neue IDs). Befehle ohne Gegenbefehl (Speichern einer
## Blaupause, Abriss ohne Zeilen) ergeben nichts.
static func undo_of(records: Array) -> Array:
	var out: Array = []
	for i: int in range(records.size() - 1, -1, -1):
		var rec: Dictionary = records[i]
		var cmd: Dictionary = rec.get("cmd", rec)
		var placed: Array = rec.get("placed", [])
		var removed: Array = rec.get("removed", [])
		if placed.is_empty() and removed.is_empty() and cmd.get("type", "") == PLACE:
			var a: Dictionary = cmd.get("args", {})
			var cell: Vector3i = Vector3i(_int(a, "cx"), _int(a, "cz"), _int(a, "lvl"))
			var rm: Dictionary = remove_rect(cell.x, cell.y, cell.x, cell.y, cell.z)
			(rm["args"] as Dictionary)["expect"] = _str(a, "type")
			out.append(rm)
			continue
		for k: int in range(placed.size() - 1, -1, -1):
			var row_p: Array = placed[k]
			var pid: int = row_p[0]
			var ptype: String = row_p[1]
			var rm2: Dictionary = remove_id(pid, ptype)
			var args: Dictionary = rm2["args"]
			args["cx0"] = row_p[2]
			args["cz0"] = row_p[3]
			args["cx1"] = row_p[2]
			args["cz1"] = row_p[3]
			args["lvl"] = row_p[4]
			out.append(rm2)
		# Abgerissen wurde mit absteigender ID (oben zuerst), zurück mit aufsteigender: Platten und
		# Rampen brauchen ihren Halt schon im Werk.
		for k2: int in range(removed.size() - 1, -1, -1):
			out.append(place(FactoryMap.Part.from_array(removed[k2])))
	return out


# --- Referenz-Ausführung ---------------------------------------------------------------------


## Führt [param cmd] auf [param map] aus. [param money] begrenzt die Kosten (Brücken-Erstattung
## zählt), [param book] hält die Blaupausen (null = keine Plätze).
static func apply(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	cmd: Dictionary,
	land: FactoryMap.LandCtx,
	money: float = INF,
	book: FactoryBlueprint.Book = null
) -> Outcome:
	var o: Outcome = Outcome.new()
	var args: Dictionary = cmd.get("args", {})
	var t: String = cmd.get("type", "")
	match t:
		PLACE:
			var p: FactoryMap.Part = FactoryMap.Part.make(
				_str(args, "type"),
				_int(args, "cx"),
				_int(args, "cz"),
				_int(args, "lvl"),
				_int(args, "rot"),
				_str(args, "recipe"),
				_int(args, "mk", 1),
				_int(args, "shift", 100)
			)
			var f: String = _str(args, "filters")
			if f != "":
				p.filters = f.split(";")
			_commit(fd, map, [p] as Array[FactoryMap.Part], PackedInt32Array(), land, money, o)
		BELT:
			var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
				fd,
				map,
				Vector3i(_int(args, "cx0"), _int(args, "cz0"), _int(args, "l0")),
				Vector3i(_int(args, "cx1"), _int(args, "cz1"), _int(args, "l1")),
				_int(args, "mk", 1),
				_int(args, "corner"),
				land,
				_int(args, "d0", -1),
				_int(args, "d1", -1)
			)
			if plan.parts.is_empty():
				o.reason = plan.reason
			else:
				_commit(fd, map, plan.parts, plan.replaced, land, money, o)
		ROW:
			_apply_row(fd, map, args, land, money, o)
		REMOVE:
			_apply_remove(fd, map, args, o)
		BLUEPRINT_SAVE:
			_apply_save(fd, map, args, book, o)
		BLUEPRINT_PASTE:
			_apply_paste(fd, map, args, land, money, book, o)
		_:
			o.reason = BAD_TYPE
	o.record = {"cmd": cmd, "placed": o.placed, "removed": o.removed}
	return o


static func _apply_row(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	args: Dictionary,
	land: FactoryMap.LandCtx,
	money: float,
	o: Outcome
) -> void:
	var type: String = _str(args, "type")
	var h: Vector2i = FactoryBuild.dir_of(_int(args, "dir"))
	var a: Vector3i = Vector3i(_int(args, "cx"), _int(args, "cz"), _int(args, "lvl"))
	var n: int = clampi(_int(args, "n", 1), 1, FactoryBuild.MAX_ROW)
	var parts: Array[FactoryMap.Part] = FactoryBuild.row_n(
		fd, type, a, h, n, _int(args, "rot"), _int(args, "gap"), _str(args, "recipe")
	)
	if parts.is_empty():
		o.reason = FactoryMap.INVALID
		return
	_commit(fd, map, parts, PackedInt32Array(), land, money, o)


static func _apply_remove(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, args: Dictionary, o: Outcome
) -> void:
	var victims: Array[FactoryMap.Part] = []
	var id: int = _int(args, "id", -1)
	if id > 0:
		var p: FactoryMap.Part = map.part(id)
		if p != null:
			victims.append(p)
	else:
		var seen: Dictionary[int, bool] = {}
		var lvl: int = _int(args, "lvl")
		for z: int in range(
			mini(_int(args, "cz0"), _int(args, "cz1")),
			maxi(_int(args, "cz0"), _int(args, "cz1")) + 1
		):
			for x: int in range(
				mini(_int(args, "cx0"), _int(args, "cx1")),
				maxi(_int(args, "cx0"), _int(args, "cx1")) + 1
			):
				var hits: Array[FactoryMap.Part] = map.edges_at_cell(x, z, lvl)
				var q: FactoryMap.Part = map.part_at(x, z, lvl)
				if q != null:
					hits.append(q)
				elif hits.is_empty():
					q = map.floor_at(x, z, lvl)
					if q != null:
						hits.append(q)
				for v: FactoryMap.Part in hits:
					if not seen.has(v.id):
						seen[v.id] = true
						victims.append(v)
	var expect: String = _str(args, "expect")
	if expect != "":
		for v: FactoryMap.Part in victims:
			if v.type != expect:
				o.reason = CHANGED
				return
	var plan: RemovePlan = plan_remove(fd, map, victims)
	if plan.free.is_empty():
		o.reason = plan.reason if plan.reason != "" else NOT_FOUND
		return
	o.rest_reason = plan.reason
	# Neueste zuerst (wie zuvor); der Halt der Auswahl ist als Ganzes geprüft.
	plan.free.sort_custom(func(a: FactoryMap.Part, b: FactoryMap.Part) -> bool: return a.id > b.id)
	for v: FactoryMap.Part in plan.free:
		o.refunded += FactoryBuild.refund_of(fd, map, v.id)
		o.removed.append(v.to_array())
		map.remove(v.id)
	o.ok = true


## Was ein Abriss von [member victims] tatsächlich entfernt: [member free] (darf weg) und
## [member blocked] (bleibt, [member reason] = erster Grund: [constant LOADED] oder
## [constant CARRIES]). Gemeinsam für den Befehl und die Vorschau (Befund R1-16).
class RemovePlan:
	extends RefCounted
	var free: Array[FactoryMap.Part] = []
	var blocked: Array[FactoryMap.Part] = []
	var reason: String = ""


## Plant den Abriss von [param victims]: Fundamente mit Last bleiben ([constant LOADED]), Teile,
## die Platten oder Rampen tragen, bleiben ([constant CARRIES]; der Halt der ganzen Auswahl wird
## in einem Durchgang geprüft, [method FactoryStack.carriers]).
static func plan_remove(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, victims: Array[FactoryMap.Part]
) -> RemovePlan:
	var plan: RemovePlan = RemovePlan.new()
	var kept: Array[FactoryMap.Part] = []
	for v: FactoryMap.Part in victims:
		if map.fixed_ids.has(v.id):
			plan.blocked.append(v)
			if plan.reason == "":
				plan.reason = BaseFixed.FIXED
		elif map.has_load(v.id):
			plan.blocked.append(v)
			if plan.reason == "":
				plan.reason = LOADED
		else:
			kept.append(v)
	var stay: Dictionary[int, bool] = FactoryStack.carriers(fd, map, kept)
	for v: FactoryMap.Part in kept:
		if stay.has(v.id):
			plan.blocked.append(v)
			if plan.reason == "":
				plan.reason = CARRIES
		else:
			plan.free.append(v)
	return plan


static func _apply_save(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	args: Dictionary,
	book: FactoryBlueprint.Book,
	o: Outcome
) -> void:
	var slot: int = _int(args, "slot", -1)
	if book == null or slot < 0 or slot >= FactoryBlueprint.SLOTS:
		o.reason = FactoryBlueprint.BAD_SLOT
		return
	var bp: FactoryBlueprint = FactoryBlueprint.capture(
		fd,
		map,
		_int(args, "cx0"),
		_int(args, "cz0"),
		_int(args, "cx1"),
		_int(args, "cz1"),
		_int(args, "lvl"),
		_str(args, "name")
	)
	if bp.reason != "":
		o.reason = bp.reason
		return
	book.set_slot(slot, bp)
	o.ok = true


static func _apply_paste(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	args: Dictionary,
	land: FactoryMap.LandCtx,
	money: float,
	book: FactoryBlueprint.Book,
	o: Outcome
) -> void:
	var bp: FactoryBlueprint = book.get_slot(_int(args, "slot", -1)) if book != null else null
	if bp == null:
		o.reason = FactoryBlueprint.BAD_SLOT
		return
	var parts: Array[FactoryMap.Part] = bp.to_parts(
		fd, _int(args, "cx"), _int(args, "cz"), _int(args, "lvl"), _int(args, "rot")
	)
	_commit(fd, map, parts, PackedInt32Array(), land, money, o)


## Prüft alles („ganz oder gar nicht“), reißt [param replaced] ab und setzt [param parts].
static func _commit(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	parts: Array[FactoryMap.Part],
	replaced: PackedInt32Array,
	land: FactoryMap.LandCtx,
	money: float,
	o: Outcome
) -> void:
	var chk: FactoryBuild.Check = FactoryBuild.check_all(fd, map, parts, land, replaced, money)
	if not chk.ok:
		o.reason = chk.reason
		o.index = chk.index
		o.cell = chk.cell
		return
	for id: int in replaced:
		var r: FactoryMap.Part = map.part(id)
		if r != null:
			o.removed.append(r.to_array())
			map.remove(id)
	for p: FactoryMap.Part in parts:
		var q: FactoryMap.Part = p.clone()
		var id: int = map.add(q)
		o.placed.append(map.part(id).to_array())
	o.spent = chk.quote.total
	o.refunded = chk.quote.refund
	o.ok = true


## Ganzzahliges Argument (Zahlen aus JSON sind float).
static func _int(args: Dictionary, key: String, default: int = 0) -> int:
	var v: Variant = args.get(key, default)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return default
	var f: float = v
	return int(clampf(roundf(f), -1.0e9, 1.0e9)) if is_finite(f) else default


static func _str(args: Dictionary, key: String) -> String:
	var v: Variant = args.get(key, "")
	return (v as String).left(GameCommand.MAX_TEXT) if typeof(v) == TYPE_STRING else ""

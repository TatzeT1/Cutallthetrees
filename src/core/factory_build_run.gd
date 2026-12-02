class_name FactoryBuildRun
extends RefCounted
## Bau-Befehle in der Partie (M5.9 Paket F/D; `docs/HOLZWIRTSCHAFT.md` 7, 9.5): bindet
## [FactoryBuildCmds] an Spielstand und Werk. Für `factory_place|belt|row|remove`,
## `blueprint_save|paste` ruft [method run] die Referenz-Ausführung auf der Karte des Werks mit
## dem Gelände ([FactoryLand]), der Freischaltung aus dem Pfad „Fabrik“ ([FactoryUnlocks]), dem
## Geld und dem Blaupausen-Buch, bucht Kosten und Erstattung, setzt Netz und Simulation um,
## lagert den Inhalt abgerissener Teile um ([FactorySalvage]) und merkt sich den Befehl für
## `factory_undo`. Reine Logik ohne Nodes.
##
## Undo: je Spieler die letzten [constant FactoryBuildCmds.UNDO_DEPTH] Befehle ([member
## FactoryWorks.undo_log], nicht im Spielstand). `factory_undo` (Argument `count`, Standard 1)
## wendet die Gegenbefehle ([method FactoryBuildCmds.undo_of]) über dieselbe Ausführung an,
## erst als Probe auf einer Kopie der Karte („ganz oder gar nicht“); stimmt ein Teil nicht mehr
## (`changed`, `not_found`), wird der Eintrag verworfen und der Grund gemeldet.

## Knoten im Pfad „Fabrik“, der Blaupausen freischaltet.
const BLUEPRINTS_NODE: String = "blueprints"


## Führt den Bau-Befehl [param cmd] des Spielers [param p] aus; gibt "" oder den Grund zurück.
## Nutzdaten in [param data]: `placed`, `removed` (Zahlen), `ids` (IDs der gesetzten Teile),
## `spent`, `refunded`, `moved`, `written_off`; bei Ablehnung `index`, `cx`, `cz`, `lvl` (erste
## unzulässige Zelle).
static func run(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, data: Dictionary
) -> String:
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	if type == GameCommand.FACTORY_UNDO:
		return undo(s, w, p.id, GameCommand.arg_int(cmd, "count", 1), data)
	return execute(s, w, p.id, cmd, true, false, data)


## Eine Ausführung; [param record] merkt sich den Befehl für Undo, [param force_money] übergeht die
## Geldprüfung (Gegenbefehle, vorher als Probe geprüft).
static func execute(
	s: GameSession,
	w: FactoryWorks,
	pid: String,
	cmd: Dictionary,
	record: bool,
	force_money: bool,
	data: Dictionary
) -> String:
	var type: String = cmd.get("type", "")
	if (
		(type == GameCommand.BLUEPRINT_SAVE or type == GameCommand.BLUEPRINT_PASTE)
		and not FactoryUnlocks.of(s.defs, s.state).has(BLUEPRINTS_NODE)
	):
		return FactoryMap.LOCKED
	var land: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	land.affordable = Callable()
	var prepared: Dictionary = _prepare(s, cmd)
	var money: float = INF if force_money else s.state.capital
	var o: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		s.defs.factory3, w.map, prepared, land, money, w.book
	)
	if not o.ok:
		if o.index >= 0:
			data["index"] = o.index
			data["cx"] = o.cell.x
			data["cz"] = o.cell.y
			data["lvl"] = o.cell.z
		return o.reason if o.reason != "" else CommandResult.NOT_POSSIBLE
	if o.placed.is_empty() and o.removed.is_empty():
		data["slot"] = GameCommand.arg_int(cmd, "slot", -1)
		return ""
	_book(s, w, o, data)
	if record:
		_remember(w, pid, o.record)
	return ""


## Bucht Kosten und Erstattung, setzt Netz, Simulation und Inhalt um (die Karte ist schon geändert).
static func _book(
	s: GameSession, w: FactoryWorks, o: FactoryBuildCmds.Outcome, data: Dictionary
) -> void:
	var loads: Array[FactorySalvage.Load] = FactorySalvage.harvest(w, o.removed)
	var back: float = w.settle_rows(o.removed)
	w.spent += o.spent
	s.state.capital = maxf(s.state.capital - o.spent + back, 0.0)
	var ids: PackedInt32Array = PackedInt32Array()
	var placed: Array = []
	for row: Array in o.placed:
		ids.append(row[0] as int)
		placed.append(row[0] as int)
	for row: Array in o.removed:
		ids.append(row[0] as int)
	w.changed(ids)
	var r: FactorySalvage.Result = FactorySalvage.relocate(w, loads)
	data["placed"] = o.placed.size()
	data["removed"] = o.removed.size()
	data["ids"] = placed
	data["spent"] = o.spent
	data["refunded"] = back
	data["moved"] = r.moved
	data["written_off"] = r.written_off


static func _remember(w: FactoryWorks, pid: String, rec: Dictionary) -> void:
	var stack: Array = w.undo_log.get(pid, [])
	stack.append(rec)
	while stack.size() > FactoryBuildCmds.UNDO_DEPTH:
		stack.pop_front()
	w.undo_log[pid] = stack


## Ergänzt Band-Stufe (0 = höchste freie) und Rezept (leer = erstes freies) vor der Ausführung.
static func _prepare(s: GameSession, cmd: Dictionary) -> Dictionary:
	var type: String = cmd.get("type", "")
	if type != GameCommand.FACTORY_PLACE and type != GameCommand.FACTORY_BELT:
		return cmd
	var out: Dictionary = cmd.duplicate(true)
	var args: Dictionary = out.get("args", {})
	out["args"] = args
	var mk: int = GameCommand.arg_int(cmd, "mk", 0)
	if type == GameCommand.FACTORY_BELT:
		if mk <= 0:
			args["mk"] = FactoryUnlocks.best_belt_mk(s.defs, s.state)
		return out
	var pd: DefsFactory3.PartDef = s.defs.factory3.part(GameCommand.arg_str(cmd, "type"))
	if pd == null:
		return out
	if pd.is_belt() and mk <= 0:
		args["mk"] = FactoryUnlocks.best_belt_mk(s.defs, s.state)
	if pd.is_machine() and GameCommand.arg_str(cmd, "recipe") == "":
		var first: String = FactoryUnlocks.first_recipe(s.defs, s.state, pd.id)
		var any: Array[DefsFactory3.RecipeDef] = s.defs.factory3.recipes_for(pd.id)
		if first == "" and not any.is_empty():
			first = any[0].id
		args["recipe"] = first
	return out


# --- Undo ------------------------------------------------------------------------------------


## Macht die letzten [param count] Bau-Befehle des Spielers rückgängig.
static func undo(
	s: GameSession, w: FactoryWorks, pid: String, count: int, data: Dictionary
) -> String:
	var stack: Array = w.undo_log.get(pid, [])
	if stack.is_empty():
		return FactoryWorks.NOTHING
	var done: int = 0
	var why: String = ""
	var back: float = 0.0
	var gone: int = 0
	var made: int = 0
	for _i: int in clampi(count, 1, FactoryBuildCmds.UNDO_DEPTH):
		if stack.is_empty():
			break
		var rec: Dictionary = stack[stack.size() - 1]
		var counters: Array = FactoryBuildCmds.undo_of([rec])
		why = _probe(s, w, counters)
		stack.pop_back()
		if why != "":
			break
		var newid: Dictionary[int, int] = {}
		for c: Variant in counters:
			var d: Dictionary = {}
			var cmd: Dictionary = c
			var step: String = execute(s, w, pid, cmd, false, true, d)
			if step != "":
				why = step
				break
			back += (d.get("refunded", 0.0) as float) - (d.get("spent", 0.0) as float)
			gone += d.get("removed", 0) as int
			made += d.get("placed", 0) as int
			_remap(rec, cmd, d, newid)
		if why != "":
			break
		_remap_log(stack, newid)
		done += 1
	w.undo_log[pid] = stack
	data["undone"] = done
	data["balance"] = back
	data["removed"] = gone
	data["placed"] = made
	if why != "":
		data["stopped"] = why
	if done == 0 and why == "":
		return FactoryWorks.NOTHING
	return why if done == 0 else ""


## Probe: Gegenbefehle auf einer Kopie der Karte; "" oder der erste Grund. Prüft auch das Geld
## (Erstattungen zählen, soweit sie vor dem Setzen kommen).
static func _probe(s: GameSession, w: FactoryWorks, counters: Array) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var scratch: FactoryMap = FactoryMap.from_dict(w.map.to_dict(), fd)
	var land: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	land.affordable = Callable()
	var money: float = s.state.capital
	for c: Variant in counters:
		var o: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
			fd, scratch, _prepare(s, c as Dictionary), land, INF, null
		)
		if not o.ok:
			return o.reason if o.reason != "" else CommandResult.NOT_POSSIBLE
		money += o.refunded - o.spent
		if money < 0.0:
			return FactoryMap.TOO_EXPENSIVE
	return ""


## Neue ID eines wieder gesetzten Teils merken (alte ID aus der Aufzeichnung → neue ID).
static func _remap(
	rec: Dictionary, cmd: Dictionary, d: Dictionary, newid: Dictionary[int, int]
) -> void:
	if cmd.get("type", "") != GameCommand.FACTORY_PLACE:
		return
	var ids: Array = d.get("ids", [])
	var removed: Array = rec.get("removed", [])
	var a: Dictionary = cmd.get("args", {})
	if ids.is_empty():
		return
	for row: Variant in removed:
		var r: Array = row
		if (
			r[1] == a.get("type")
			and r[2] == a.get("cx")
			and r[3] == a.get("cz")
			and r[4] == a.get("lvl")
		):
			newid[r[0] as int] = ids[0] as int
			return


static func _remap_log(stack: Array, newid: Dictionary[int, int]) -> void:
	if newid.is_empty():
		return
	for rec: Variant in stack:
		for row: Variant in (rec as Dictionary).get("placed", []):
			var r: Array = row
			if newid.has(r[0] as int):
				r[0] = newid[r[0] as int]

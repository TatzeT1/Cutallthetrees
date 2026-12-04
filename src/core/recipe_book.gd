class_name RecipeBook
extends RefCounted
## Rezeptbuch (Playtest W4, `docs/BUGS_PLAYTEST_2026-12-04.md`): alle Rezepte der Fabrik mit
## Eingang, Ausgang, Nebenausgang, Maschine, Rate je Minute und dem Stand gesperrt oder
## freigeschaltet (samt dem Knoten, der es freischaltet). Dieselben Zeilen zeigt die Bauteil-Karte
## im Q-Menü und das Schild am Fadenkreuz. Reine Logik ohne Nodes; Balancing bleibt in
## `data/balance.json`.


## Ein Gut mit Menge je Zyklus und Rate je Minute.
class Line:
	extends RefCounted
	var item: String = ""
	var qty: int = 0
	var per_min: float = 0.0


## Ein Rezept des Buchs.
class Entry:
	extends RefCounted
	var id: String = ""
	var machine: String = ""
	var cycle_s: float = 0.0
	var unlocked: bool = true
	## Knoten bzw. Veredelung, die das Rezept freischaltet (leer = immer frei).
	var unlock_id: String = ""
	var ins: Array[Line] = []
	var outs: Array[Line] = []
	## Nebenausgang (Späne, Rinde …) und was bei unverbundenem Ausgang geschieht ("spill"/"flare").
	var sides: Array[Line] = []
	var side_sink: String = ""

	func name_key() -> String:
		return BuildText.recipe_key(id)

	## Alle Ausgänge (Haupt- und Nebenausgang).
	func all_outs() -> Array[Line]:
		var out: Array[Line] = []
		out.append_array(outs)
		out.append_array(sides)
		return out

	func makes(item: String) -> bool:
		for l: Line in all_outs():
			if l.item == item:
				return true
		return false

	func needs(item: String) -> bool:
		for l: Line in ins:
			if l.item == item:
				return true
		return false


## Alle Rezepte, nach Maschine geordnet (Reihenfolge der Produktions-Kategorie des Q-Menüs, andere
## Maschinen danach), je Maschine in Datenreihenfolge. Ohne Fabrik-Daten leer.
static func entries(defs: Defs, state: GameState) -> Array[Entry]:
	var out: Array[Entry] = []
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null:
		return out
	var open: Callable = FactoryUnlocks.recipe_check(defs, state)
	var machines: PackedStringArray = machine_order(fd)
	for m: String in machines:
		for r: DefsFactory3.RecipeDef in fd.recipes_for(m):
			out.append(_entry(fd, r, open))
	return out


## Rezepte der Maschine [param machine] (Datenreihenfolge).
static func for_machine(defs: Defs, state: GameState, machine: String) -> Array[Entry]:
	var out: Array[Entry] = []
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null:
		return out
	var open: Callable = FactoryUnlocks.recipe_check(defs, state)
	for r: DefsFactory3.RecipeDef in fd.recipes_for(machine):
		out.append(_entry(fd, r, open))
	return out


## Das Rezept [param id] (null, wenn es keins mit der ID gibt).
static func entry_of(defs: Defs, state: GameState, id: String) -> Entry:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var r: DefsFactory3.RecipeDef = fd.recipe(id) if fd != null else null
	if r == null:
		return null
	return _entry(fd, r, FactoryUnlocks.recipe_check(defs, state))


## Maschinen mit mindestens einem Rezept: zuerst in der Reihenfolge der Produktions-Kategorie
## ([BuildPalette.CATEGORIES]), dann übrige in Datenreihenfolge.
static func machine_order(fd: DefsFactory3.Factory3Def) -> PackedStringArray:
	var have: Dictionary[String, bool] = {}
	for r: DefsFactory3.RecipeDef in fd.recipes:
		have[r.machine] = true
	var out: PackedStringArray = []
	for t: Variant in BuildPalette.CATEGORIES[0]["parts"] as Array:
		if have.has(t as String) and not out.has(t as String):
			out.append(t as String)
	for r: DefsFactory3.RecipeDef in fd.recipes:
		if not out.has(r.machine):
			out.append(r.machine)
	return out


## Anzahl der freigeschalteten Rezepte in [param list].
static func unlocked_count(list: Array[Entry]) -> int:
	var n: int = 0
	for e: Entry in list:
		if e.unlocked:
			n += 1
	return n


## „Stamm 30/min → Bretter 60/min, Späne 60/min“ ([param tr_fn] übersetzt einen Key, [param fmt_fn]
## formatiert eine Zahl).
static func flow_text(e: Entry, tr_fn: Callable, fmt_fn: Callable) -> String:
	return (
		str(tr_fn.call("RECIPE_FLOW"))
		% [_lines_text(e.ins, tr_fn, fmt_fn), _lines_text(e.all_outs(), tr_fn, fmt_fn)]
	)


static func _lines_text(lines: Array[Line], tr_fn: Callable, fmt_fn: Callable) -> String:
	var parts: PackedStringArray = []
	for l: Line in lines:
		parts.append(
			(
				str(tr_fn.call("RECIPE_RATE"))
				% [tr_fn.call(BuildText.item_key(l.item)), fmt_fn.call(l.per_min)]
			)
		)
	return ", ".join(parts)


static func _entry(
	fd: DefsFactory3.Factory3Def, r: DefsFactory3.RecipeDef, open: Callable
) -> Entry:
	var e: Entry = Entry.new()
	e.id = r.id
	e.machine = r.machine
	e.cycle_s = float(r.cycle_ticks) / float(maxi(fd.tick_hz, 1))
	e.unlock_id = r.unlock
	e.unlocked = open.call(r.id)
	e.ins = _lines(fd, r.in_goods, r.in_qty, r.cycle_ticks)
	e.outs = _lines(fd, r.out_goods, r.out_qty, r.cycle_ticks)
	e.sides = _lines(fd, r.side_goods, r.side_qty, r.cycle_ticks)
	e.side_sink = r.side_sink
	return e


static func _lines(
	fd: DefsFactory3.Factory3Def, goods: PackedStringArray, qty: PackedInt32Array, cycle_ticks: int
) -> Array[Line]:
	var out: Array[Line] = []
	var rates: Array[BuildMenuModel.Rate] = BuildMenuModel.rates_of(fd, goods, qty, cycle_ticks)
	for i: int in rates.size():
		var l: Line = Line.new()
		l.item = rates[i].item
		l.qty = qty[i]
		l.per_min = rates[i].per_min
		out.append(l)
	return out

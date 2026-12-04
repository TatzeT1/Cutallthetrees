class_name RecipeGraph
extends RefCounted
## Produktbaum (Playtest W4): die Güter der Fabrik als Knoten, jedes Rezept als Kanten vom Eingang
## zum Ausgang (Stamm → Bretter → Stühle → Lackstühle …). Die Spalte eines Guts ist die längste
## Kette bis zu ihm (Rohstoff Stamm = Spalte 0), damit jede Kante nach rechts läuft; die Zeilen
## ordnet ein paar Mal Mittelwert-Sortieren, damit sich wenig kreuzt. Reine Logik ohne Nodes;
## gezeichnet wird in der Oberfläche ([RecipeBookWindow]).


## Ein Gut im Baum.
class Good:
	extends RefCounted
	var id: String = ""
	var col: int = 0
	var row: int = 0
	## Rohstoff (kein Rezept liefert es) oder mindestens ein liefernder Rezept ist frei.
	var unlocked: bool = true
	var raw: bool = false


## Eine Kante: Rezept [member recipe] macht aus [member from_item] das Gut [member to_item].
class Link:
	extends RefCounted
	var from_item: String = ""
	var to_item: String = ""
	var recipe: String = ""
	var machine: String = ""
	var unlocked: bool = true
	## true: Nebenausgang (Späne, Rinde, Asche …).
	var side: bool = false


var nodes: Array[Good] = []
var edges: Array[Link] = []
## Zahl der Spalten und die größte Zahl der Zeilen einer Spalte.
var col_count: int = 0
var max_rows: int = 0

var _idx: Dictionary[String, int] = {}


## Baut den Baum für den Spielstand [param state] (Freischaltung der Rezepte).
static func build(defs: Defs, state: GameState) -> RecipeGraph:
	var g: RecipeGraph = RecipeGraph.new()
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null:
		return g
	for it: DefsFactory3.ItemDef in fd.items:
		var n: Good = Good.new()
		n.id = it.id
		g._idx[it.id] = g.nodes.size()
		g.nodes.append(n)
	var open: Callable = FactoryUnlocks.recipe_check(defs, state)
	var made: Dictionary[String, bool] = {}
	var made_open: Dictionary[String, bool] = {}
	for r: DefsFactory3.RecipeDef in fd.recipes:
		var ok: bool = open.call(r.id)
		var outs: PackedStringArray = r.out_goods + r.side_goods
		for o: String in outs:
			if not g._idx.has(o):
				continue
			made[o] = true
			if ok:
				made_open[o] = true
			for i: String in r.in_goods:
				if not g._idx.has(i):
					continue
				var e: Link = Link.new()
				e.from_item = i
				e.to_item = o
				e.recipe = r.id
				e.machine = r.machine
				e.unlocked = ok
				e.side = r.side_goods.has(o) and not r.out_goods.has(o)
				g.edges.append(e)
	for n: Good in g.nodes:
		n.raw = not made.has(n.id)
		n.unlocked = n.raw or made_open.has(n.id)
	g._assign_columns()
	g._assign_rows()
	return g


func node(id: String) -> Good:
	var i: int = _idx.get(id, -1)
	return nodes[i] if i >= 0 else null


## Güter, aus denen [param id] entsteht (samt [param id] selbst).
func upstream(id: String) -> PackedStringArray:
	return _reach(id, true)


## Güter, die aus [param id] entstehen (samt [param id] selbst).
func downstream(id: String) -> PackedStringArray:
	return _reach(id, false)


## Kanten der Kette durch [param id]: alles, was in das Gut mündet, und alles, was aus ihm folgt.
func chain_edges(id: String) -> Array[Link]:
	var up: PackedStringArray = upstream(id)
	var down: PackedStringArray = downstream(id)
	var out: Array[Link] = []
	for e: Link in edges:
		if up.has(e.to_item) or down.has(e.from_item):
			out.append(e)
	return out


## Rezepte, die [param id] herstellen (Haupt- oder Nebenausgang), ohne Wiederholung.
func recipes_making(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Link in edges:
		if e.to_item == id and not out.has(e.recipe):
			out.append(e.recipe)
	return out


## Rezepte, die [param id] als Eingang brauchen, ohne Wiederholung.
func recipes_using(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Link in edges:
		if e.from_item == id and not out.has(e.recipe):
			out.append(e.recipe)
	return out


## Güter einer Spalte in Zeilen-Reihenfolge.
func column(col: int) -> Array[Good]:
	var out: Array[Good] = []
	for n: Good in nodes:
		if n.col == col:
			out.append(n)
	out.sort_custom(func(a: Good, b: Good) -> bool: return a.row < b.row)
	return out


func _reach(id: String, back: bool) -> PackedStringArray:
	var seen: PackedStringArray = []
	if not _idx.has(id):
		return seen
	var todo: PackedStringArray = [id]
	while not todo.is_empty():
		var cur: String = todo[todo.size() - 1]
		todo.remove_at(todo.size() - 1)
		if seen.has(cur):
			continue
		seen.append(cur)
		for e: Link in edges:
			if back and e.to_item == cur:
				todo.append(e.from_item)
			elif not back and e.from_item == cur:
				todo.append(e.to_item)
	return seen


func _assign_columns() -> void:
	# Längste Kette; Obergrenze der Durchläufe schützt vor Kreisen in schlechten Daten.
	for _pass: int in nodes.size() + 1:
		var changed: bool = false
		for e: Link in edges:
			var a: Good = node(e.from_item)
			var b: Good = node(e.to_item)
			if b.col < a.col + 1 and a.col < nodes.size():
				b.col = a.col + 1
				changed = true
		if not changed:
			break
	col_count = 0
	for n: Good in nodes:
		col_count = maxi(col_count, n.col + 1)


func _assign_rows() -> void:
	var order: Array[PackedStringArray] = []
	for c: int in col_count:
		var ids: PackedStringArray = []
		for n: Good in nodes:
			if n.col == c:
				ids.append(n.id)
		order.append(ids)
	_write_rows(order)
	for _sweep: int in 4:
		for c: int in range(1, col_count):
			order[c] = _sorted_by_neighbours(order[c], true)
			_write_rows(order)
		for c: int in range(col_count - 2, -1, -1):
			order[c] = _sorted_by_neighbours(order[c], false)
			_write_rows(order)
	max_rows = 0
	for ids: PackedStringArray in order:
		max_rows = maxi(max_rows, ids.size())


func _write_rows(order: Array[PackedStringArray]) -> void:
	for ids: PackedStringArray in order:
		for r: int in ids.size():
			node(ids[r]).row = r


## [param ids] nach dem mittleren Zeilenplatz der Nachbarn links ([param back]) bzw. rechts sortiert
## (stabil: Güter ohne Nachbarn behalten ihren Platz).
func _sorted_by_neighbours(ids: PackedStringArray, back: bool) -> PackedStringArray:
	var keyed: Array[Array] = []
	for r: int in ids.size():
		var sum: float = 0.0
		var n: int = 0
		for e: Link in edges:
			var other: String = ""
			if back and e.to_item == ids[r]:
				other = e.from_item
			elif not back and e.from_item == ids[r]:
				other = e.to_item
			if other != "":
				sum += float(node(other).row)
				n += 1
		keyed.append([sum / float(n) if n > 0 else float(r), r, ids[r]])
	keyed.sort_custom(
		func(a: Array, b: Array) -> bool:
			if not is_equal_approx(a[0] as float, b[0] as float):
				return (a[0] as float) < (b[0] as float)
			return (a[1] as int) < (b[1] as int)
	)
	var out: PackedStringArray = []
	for k: Array in keyed:
		out.append(k[2] as String)
	return out

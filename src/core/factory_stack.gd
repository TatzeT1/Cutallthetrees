class_name FactoryStack
extends RefCounted
## Stapeln wie in Satisfactory (Paket W1; `docs/PLAN.md` Änderungslog 2026-12-04): Plattformen
## (Fundamente) tragen sich auf der Platte darunter oder hängen an einer Rampe bzw. an einer
## Nachbarplatte derselben Ebene; Rampen laufen Ebene für Ebene aneinander ([FactoryFloors]
## zeichnet die Flächen). Reine Funktionen auf [FactoryMap], ohne Zustand und ohne Nodes.
##
## Höhe: Eine Rampe steigt 1 m (ein Block = 4 m Länge, Vorderkante = hohe Kante). Zwischen zwei
## Ebenen liegen 5 m (Etage), also fünf Rampen. Eine Rampe der Ebene L mit Stufe s (0 … 4) beginnt
## bei `Höhe(L) + s m`; die Stufe steckt im Feld [member FactoryMap.Part.mk] als `1 + s` (Rampen
## haben keine Bandstufe), damit Spielstand, Befehl, Undo und Blaupause sie ohne neues Feld tragen.
## Ebene 0 kennt nur Stufe 0 (Boden bis Oberkante der Ebene 1).
##
## Halt: Ein Teil ist „verankert“, wenn ihn eine Kette aus Nachbarn bis zu einer Wurzel trägt:
## Wurzeln sind Fundamente der Ebene 1 und Rampen auf dem Boden. Nachbarn (Kanten des Graphen):
## Platte über/unter Platte, Platte neben Platte, Rampe auf der Platte (Stufe 0), Rampenende an
## Plattenkante oder an Rampenende auf gleicher Höhe und in gleicher Richtung.

## Anstieg einer Rampe (cm).
const RISE_CM: int = 100
## Mindest-Kopffreiheit (cm) unter einer Platte über einer Rampe.
const CLEAR_CM: int = 300
## Dicke einer Platte der Ebene ≥ 2 (cm); Ebene 1 reicht massiv bis zum Boden.
const SLAB_CM: int = 100


## Zahl der Rampenstufen je Etage (5 bei 500 cm Etage).
static func steps(fd: DefsFactory3.Factory3Def) -> int:
	return maxi(floori(float(fd.storey_cm) / float(RISE_CM)), 1)


## true für das Bauteil „Rampe“ (nicht Treppe, nicht Bandrampe).
static func is_ramp(def: DefsFactory3.PartDef) -> bool:
	return (
		def != null and def.kind == DefsFactory3.KIND_PIECE and def.piece == DefsFactory3.PIECE_RAMP
	)


## Stufe 0 … steps−1 einer Rampe (sonst 0).
static func step_of(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	if not is_ramp(fd.part(p.type)):
		return 0
	return maxi(p.mk - 1, 0)


## Zusatzhöhe (cm) der Rampenstufe über der Ebene; 0 für alles andere.
static func step_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return step_of(fd, p) * RISE_CM


## Höhe (cm) der niedrigen Kante einer Rampe über dem Gelände.
static func low_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return fd.level_height_cm(p.lvl) + step_cm(fd, p)


## Höhe (cm) der hohen Kante.
static func high_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return low_cm(fd, p) + RISE_CM


## Rampe der Höhe [param elev_cm] (niedrige Kante) als (Ebene, Stufe); Höhe 0 = Boden.
static func level_step(fd: DefsFactory3.Factory3Def, elev_cm: int) -> Vector2i:
	var lvl: int = 0
	for l: int in range(fd.max_level, 0, -1):
		if fd.level_height_cm(l) <= elev_cm:
			lvl = l
			break
	return Vector2i(lvl, floori(float(elev_cm - fd.level_height_cm(lvl)) / float(RISE_CM)))


## Richtung der hohen Kante einer Rampe im Kartenrahmen.
static func front(p: FactoryMap.Part) -> Vector2i:
	return FactoryMap.rotate(Vector2i(0, 1), p.rot)


## Obere Kante (cm) und Unterkante (cm) der Platte [param p] (Ebene 1 reicht bis zum Boden).
static func slab_span(fd: DefsFactory3.Factory3Def, lvl: int) -> Vector2i:
	var top: int = fd.level_height_cm(lvl)
	return Vector2i(0 if lvl <= 1 else top - SLAB_CM, top)


# --- Nachbarn und Halt -----------------------------------------------------------------------


static func _add(out: Array[FactoryMap.Part], q: FactoryMap.Part) -> void:
	if q != null and not out.has(q):
		out.append(q)


## Platten (alle Ebenen) auf dem Block [param o] mit Oberkante [param top_cm].
static func _floors_with_top(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	o: Vector2i,
	top_cm: int,
	out: Array[FactoryMap.Part]
) -> void:
	for l: int in range(1, fd.max_level + 1):
		if fd.level_height_cm(l) == top_cm:
			_add(out, map.floor_at(o.x, o.y, l))


## Rampen (alle Ebenen) auf dem Block [param o] in Richtung [param d]; [param high] wählt, ob die
## hohe oder die niedrige Kante auf [param edge_cm] liegen soll.
static func _ramps_with_edge(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	o: Vector2i,
	d: Vector2i,
	edge_cm: int,
	high: bool,
	out: Array[FactoryMap.Part]
) -> void:
	for l: int in range(0, fd.max_level + 1):
		var r: FactoryMap.Part = map.part_at(o.x, o.y, l)
		if r == null or not is_ramp(fd.part(r.type)) or front(r) != d:
			continue
		if (high_cm(fd, r) if high else low_cm(fd, r)) == edge_cm:
			_add(out, r)


## Nachbarn von [param p] im Halte-Graphen (auch für ein Teil, das noch nicht im Werk steht).
static func links(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part
) -> Array[FactoryMap.Part]:
	var out: Array[FactoryMap.Part] = []
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var o: Vector2i = Vector2i(p.cx, p.cz)
	if def == null:
		return out
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		var top: int = fd.level_height_cm(p.lvl)
		_add(out, map.floor_at(o.x, o.y, p.lvl - 1) if p.lvl >= 2 else null)
		_add(out, map.floor_at(o.x, o.y, p.lvl + 1))
		var on: FactoryMap.Part = map.part_at(o.x, o.y, p.lvl)
		if on != null and is_ramp(fd.part(on.type)) and on.mk == 1:
			_add(out, on)
		for r: int in 4:
			var d: Vector2i = FactoryMap.rotate(Vector2i(0, 1), r)
			_add(out, map.floor_at(o.x + 2 * d.x, o.y + 2 * d.y, p.lvl))
			_ramps_with_edge(fd, map, o - 2 * d, d, top, true, out)
			_ramps_with_edge(fd, map, o + 2 * d, d, top, false, out)
	elif is_ramp(def):
		var d2: Vector2i = front(p)
		var lo: int = low_cm(fd, p)
		if p.lvl >= 1 and p.mk == 1:
			_add(out, map.floor_at(o.x, o.y, p.lvl))
		_floors_with_top(fd, map, o - 2 * d2, lo, out)
		_ramps_with_edge(fd, map, o - 2 * d2, d2, lo, true, out)
		_floors_with_top(fd, map, o + 2 * d2, lo + RISE_CM, out)
		_ramps_with_edge(fd, map, o + 2 * d2, d2, lo + RISE_CM, false, out)
	return out


## true für Teile, die ohne Nachbarn stehen: Fundament der Ebene 1 und Rampe auf dem Boden.
static func is_root(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> bool:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return false
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		return p.lvl == 1
	return is_ramp(def) and p.lvl == 0


## Halte-Graph eines Kartenstands (Befund R1-01): Nachbarlisten und die Menge der verankerten
## Teile, einmal je [member FactoryMap.rev] statt einer Tiefensuche je Abfrage. [FactoryMap] hält
## ihn und führt ihn bei [method FactoryMap.add] und [method FactoryMap.remove] nach.
class Graph:
	extends RefCounted
	## Teil-ID -> IDs der Nachbarn (ungerichtet; nur Platten und Rampen sind Knoten).
	var adj: Dictionary[int, PackedInt32Array] = {}
	## IDs der verankerten Knoten; gültig nur, wenn [member fresh] gesetzt ist.
	var anchored_ids: Dictionary[int, bool] = {}
	var fresh: bool = false


## true für Platten und Rampen, die Knoten des Halte-Graphen sind.
static func is_node(def: DefsFactory3.PartDef) -> bool:
	return def != null and (def.kind == DefsFactory3.KIND_FOUNDATION or is_ramp(def))


static func _connect(g: Graph, a: int, b: int) -> void:
	var la: PackedInt32Array = g.adj.get(a, PackedInt32Array())
	if not la.has(b):
		la.append(b)
	g.adj[a] = la
	var lb: PackedInt32Array = g.adj.get(b, PackedInt32Array())
	if not lb.has(a):
		lb.append(a)
	g.adj[b] = lb


## Baut den Graphen für alle Platten und Rampen von [param map].
static func build_graph(fd: DefsFactory3.Factory3Def, map: FactoryMap) -> Graph:
	var g: Graph = Graph.new()
	for p: FactoryMap.Part in map.parts_sorted():
		if is_node(fd.part(p.type)):
			add_node(fd, map, g, p)
	return g


## Trägt [param p] (steht schon in [param map]) in [param g] ein und führt die Menge der
## verankerten Teile nach, wenn sie frisch war.
static func add_node(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, g: Graph, p: FactoryMap.Part
) -> void:
	if not g.adj.has(p.id):
		g.adj[p.id] = PackedInt32Array()
	for q: FactoryMap.Part in links(fd, map, p):
		if q.id != p.id:
			_connect(g, p.id, q.id)
	if not g.fresh:
		return
	var up: bool = is_root(fd, p)
	if not up:
		for n: int in g.adj[p.id]:
			if g.anchored_ids.has(n):
				up = true
				break
	if up:
		_flood(g, [p.id] as Array[int], g.anchored_ids, {})


## Nimmt [param id] aus [param g]; die verankerte Menge wird beim nächsten Zugriff neu berechnet.
static func remove_node(g: Graph, id: int) -> void:
	var ls: PackedInt32Array = g.adj.get(id, PackedInt32Array())
	for n: int in ls:
		var ln: PackedInt32Array = g.adj.get(n, PackedInt32Array())
		var i: int = ln.find(id)
		if i >= 0:
			ln.remove_at(i)
			g.adj[n] = ln
	g.adj.erase(id)
	g.anchored_ids.erase(id)
	g.fresh = false


## Flutet von [param seeds] über die Nachbarn und trägt alles Erreichte in [param into] ein; IDs
## in [param skip] zählen nicht.
static func _flood(
	g: Graph, seeds: Array[int], into: Dictionary[int, bool], skip: Dictionary
) -> void:
	var todo: Array[int] = []
	for s: int in seeds:
		if not into.has(s) and not skip.has(s):
			into[s] = true
			todo.append(s)
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for n: int in g.adj.get(cur, PackedInt32Array()):
			if not into.has(n) and not skip.has(n):
				into[n] = true
				todo.append(n)


## Verankerte Knoten ohne die IDs in [param skip] (Wurzeln: [method is_root]).
static func _anchored_without(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, g: Graph, skip: Dictionary
) -> Dictionary[int, bool]:
	var out: Dictionary[int, bool] = {}
	var roots: Array[int] = []
	for id: int in g.adj:
		if skip.has(id):
			continue
		var p: FactoryMap.Part = map.part(id)
		if p != null and is_root(fd, p):
			roots.append(id)
	_flood(g, roots, out, skip)
	return out


## Verankerte Teile des Kartenstands (IDs), je [member FactoryMap.rev] einmal berechnet.
static func anchored_ids(fd: DefsFactory3.Factory3Def, map: FactoryMap) -> Dictionary[int, bool]:
	var g: Graph = map.stack_graph(fd)
	if not g.fresh:
		g.anchored_ids = _anchored_without(fd, map, g, {})
		g.fresh = true
	return g.anchored_ids


## true, wenn [param start] über eine Kette von Nachbarn (ohne das Teil [param skip_id]) eine
## Wurzel erreicht.
static func anchored(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, start: FactoryMap.Part, skip_id: int = -1
) -> bool:
	if skip_id < 0:
		return anchored_ids(fd, map).has(start.id)
	var g: Graph = map.stack_graph(fd)
	return _anchored_without(fd, map, g, {skip_id: true}).has(start.id)


## Verankerte Nachbarn von [param p] (auch für ein Teil, das noch nicht im Werk steht).
static func anchors(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part
) -> Array[FactoryMap.Part]:
	var out: Array[FactoryMap.Part] = []
	var up_set: Dictionary[int, bool] = anchored_ids(fd, map)
	for q: FactoryMap.Part in links(fd, map, p):
		if up_set.has(q.id):
			out.append(q)
	return out


## true, wenn [param p] (noch nicht gesetzt) stehen kann: Wurzel oder ein verankerter Nachbar.
static func supported(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	if is_root(fd, p):
		return true
	var up_set: Dictionary[int, bool] = anchored_ids(fd, map)
	for q: FactoryMap.Part in links(fd, map, p):
		if up_set.has(q.id):
			return true
	return false


## true, wenn Teile ohne [param p] ihren Halt verlören (Nachbar war verankert, wäre es nicht mehr):
## das Teil darf erst nach der oberen Ebene bzw. dem Rampenende abgerissen werden.
static func carries(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	return carriers(fd, map, [p] as Array[FactoryMap.Part]).has(p.id)


## Teile von [param victims] (alle zugleich abgerissen), die bleiben müssen, weil sonst ein
## verankertes Teil außerhalb der Auswahl seinen Halt verlöre: IDs. Ein Durchgang je Schicht der
## Abhängigkeit, jeweils ein Fluten des Graphen statt einer Suche je Opfer (Befund R1-01).
static func carriers(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, victims: Array[FactoryMap.Part]
) -> Dictionary[int, bool]:
	var stay: Dictionary[int, bool] = {}
	var g: Graph = map.stack_graph(fd)
	var before: Dictionary[int, bool] = anchored_ids(fd, map)
	var going: Dictionary[int, bool] = {}
	for v: FactoryMap.Part in victims:
		if g.adj.has(v.id):
			going[v.id] = true
	while not going.is_empty():
		var after: Dictionary[int, bool] = _anchored_without(fd, map, g, going)
		var orphans: Array[int] = []
		for id: int in before:
			if not going.has(id) and not after.has(id):
				orphans.append(id)
		if orphans.is_empty():
			break
		var grew: bool = false
		for o: int in orphans:
			for n: int in g.adj.get(o, PackedInt32Array()):
				if going.has(n):
					going.erase(n)
					stay[n] = true
					grew = true
		if not grew:
			# Kann nicht vorkommen (jede verlorene Kette beginnt an einem Opfer); sicherheitshalber
			# bleibt dann alles stehen.
			for id: int in going:
				stay[id] = true
			break
	return stay


## true, wenn [param p] ein Teil auf demselben Block mit zu wenig Kopffreiheit bedrängt: Platte
## über einer Rampe, Rampe unter einer Platte, zwei Rampen übereinander sowie Maschinen und Bänder
## unter einer Rampe und Rampen über Maschinen und Bändern (Befund R1-03).
static func clash(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var o: Vector2i = Vector2i(p.cx, p.cz)
	if def == null:
		return false
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		var span: Vector2i = slab_span(fd, p.lvl)
		for l: int in range(0, fd.max_level + 1):
			var r: FactoryMap.Part = map.part_at(o.x, o.y, l)
			if r != null and is_ramp(fd.part(r.type)):
				if span.x < high_cm(fd, r) + CLEAR_CM and span.y > low_cm(fd, r):
					return true
		return false
	if not is_ramp(def):
		return _under_ramp(fd, map, def, p)
	var lo: int = low_cm(fd, p)
	var hi: int = lo + RISE_CM
	for l: int in range(1, fd.max_level + 1):
		var f: FactoryMap.Part = map.floor_at(o.x, o.y, l)
		if f != null:
			var s: Vector2i = slab_span(fd, l)
			if s.x < hi + CLEAR_CM and s.y > lo:
				return true
	for l: int in range(0, fd.max_level + 1):
		var r2: FactoryMap.Part = map.part_at(o.x, o.y, l)
		if r2 == null or r2.id == p.id or l == p.lvl or not is_ramp(fd.part(r2.type)):
			continue
		var lo2: int = low_cm(fd, r2)
		if (lo2 >= lo and lo2 < hi + CLEAR_CM) or (lo >= lo2 and lo < lo2 + RISE_CM + CLEAR_CM):
			return true
	return _over_parts(fd, map, p, lo, hi)


## Höhenspanne (cm) über der Standfläche, die ein Teil [param def] belegt (Band 1 m, sonst
## [constant CLEAR_CM]); Geländer und Treppen zählen nicht (leer).
static func _part_height_cm(def: DefsFactory3.PartDef) -> int:
	if def.kind == DefsFactory3.KIND_PIECE:
		return 0
	return RISE_CM if def.is_belt() else CLEAR_CM


## true, wenn ein Teil [param p] (Maschine, Band …, noch nicht gesetzt) in die Höhenspanne einer
## Rampe auf seinen Feldern ragt (Befund R1-03).
static func _under_ramp(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, def: DefsFactory3.PartDef, p: FactoryMap.Part
) -> bool:
	var h: int = _part_height_cm(def)
	if h <= 0:
		return false
	for c: Vector3i in map.cells_of(p):
		var base: int = fd.level_height_cm(c.z)
		for l: int in range(0, fd.max_level + 1):
			var r: FactoryMap.Part = map.part_at(c.x, c.y, l)
			if r != null and is_ramp(fd.part(r.type)):
				if base < high_cm(fd, r) and base + h > low_cm(fd, r):
					return true
	return false


## true, wenn die Rampe [param p] (Höhenspanne [param lo] … [param hi]) über oder in einem Teil
## auf ihren Feldern liegt.
static func _over_parts(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part, lo: int, hi: int
) -> bool:
	for c: Vector3i in map.cells_of(p):
		for l: int in range(0, fd.max_level + 1):
			var q: FactoryMap.Part = map.part_at(c.x, c.y, l)
			if q == null or q.id == p.id:
				continue
			var qd: DefsFactory3.PartDef = fd.part(q.type)
			if qd == null or is_ramp(qd):
				continue
			var h: int = _part_height_cm(qd)
			var base: int = fd.level_height_cm(l)
			if h > 0 and base < hi and base + h > lo:
				return true
	return false


# --- Einrasten -------------------------------------------------------------------------------


## Stellt eine Rampe am Block von [param part] so ein, dass sie sich an Boden, Platte oder
## Rampenende anschließt (Ebene, Stufe und Drehung ändern sich in [param part]): steht sie schon
## gültig auf einer Platte, bleibt es dabei; sonst eine Kette in der aktuellen Richtung (Rampe an
## Rampe; ab Ebene 1 auch Rampe an Plattenkante), dann der Ausgangszustand, dann die anderen
## Richtungen. [param geo] liefert Gelände und Ebenengrenze ohne Preis und Freischaltung. Gibt
## true zurück, wenn etwas Gültiges gefunden wurde (sonst bleibt [param part] unverändert).
static func snap_ramp(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, geo: FactoryMap.LandCtx
) -> bool:
	if not is_ramp(fd.part(part.type)):
		return false
	var rot0: int = part.rot
	var lvl0: int = part.lvl
	var mk0: int = part.mk
	if lvl0 >= 1 and _fits(fd, map, part, geo):
		return true
	if _chain_fit(fd, map, part, rot0, lvl0, geo):
		return true
	part.rot = rot0
	part.lvl = lvl0
	part.mk = mk0
	if _fits(fd, map, part, geo):
		return true
	for k: int in [1, 3, 2]:
		if _chain_fit(fd, map, part, posmod(rot0 + k, 4), lvl0, geo):
			return true
	part.rot = rot0
	part.lvl = lvl0
	part.mk = mk0
	return false


static func _fits(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, geo: FactoryMap.LandCtx
) -> bool:
	var why: String = map.can_place(fd, part, geo)
	return why == FactoryMap.OK


## Sucht für [param rot] eine Kette (Ebene ≥ 1), die am Block gültig ist; die Ebene nahe
## [param lvl0] gewinnt, dann die niedrigere Stufe. Beim Zielen auf den Boden ([param lvl0] 0)
## zählt nur der Anschluss an ein Rampenende, damit eine Rampe neben einer Platte nicht in der
## Luft einrastet.
static func _chain_fit(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	part: FactoryMap.Part,
	rot: int,
	lvl0: int,
	geo: FactoryMap.LandCtx
) -> bool:
	var order: Array[int] = []
	for dl: int in range(0, fd.max_level + 1):
		for sgn: int in [1, -1]:
			var l: int = lvl0 + dl * sgn
			if l >= 1 and l <= mini(fd.max_level, geo.max_lvl) and not order.has(l):
				order.append(l)
	for l: int in order:
		for s: int in steps(fd):
			var trial: FactoryMap.Part = part.clone()
			trial.rot = rot
			trial.lvl = l
			trial.mk = 1 + s
			if not _has_anchor(fd, map, trial, lvl0 >= 1):
				continue
			if _fits(fd, map, trial, geo):
				part.rot = rot
				part.lvl = l
				part.mk = 1 + s
				return true
	return false


## true, wenn [param trial] einen verankerten Nachbarn hat ([param any_kind] false: nur Rampen).
static func _has_anchor(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, trial: FactoryMap.Part, any_kind: bool
) -> bool:
	var up_set: Dictionary[int, bool] = anchored_ids(fd, map)
	for q: FactoryMap.Part in links(fd, map, trial):
		if (any_kind or is_ramp(fd.part(q.type))) and up_set.has(q.id):
			return true
	return false

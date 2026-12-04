class_name BeltRouter
extends RefCounted
## Auto-Pfad für Bänder (Kette 2): A* auf dem Zellraster einer Ebene. Zustand = (Zelle, Richtung
## beim Betreten), Kosten 10 je Feld und 4 je Kurve; ein U-Bogen geht über zwei Kurven. Start- und
## Endrichtung sind erzwungen ([param dir0]/[param dir_end] als Drehung 0 … 3, −1 = frei). Hindernis
## ist jedes belegte Feld und jedes Feld, auf dem ein Band nicht stehen darf (kein Bauland, zu
## steil, fehlender Boden); "zu teuer", gesperrt und Teilelimit zählen nicht. Anfang und Ende
## selbst gelten nie als Hindernis (das prüft der Plan). Deterministisch und ganzzahlig:
## Richtungen in Reihenfolge von [member FactoryMap.rotate] (0 … 3), Gleichstand entscheidet die
## kleinere Zelle (x, dann z). Reine Logik ohne Nodes.

const NO_PATH: String = "no_path"
const TOO_LONG: String = "too_long"

const COST_STEP: int = 10
const COST_TURN: int = 4
## Zuschlag je gesperrtem Feld im weichen Modus (Vorschau eines unmöglichen Wegs).
const COST_SOFT: int = 120
## Höchstzahl untersuchter Zustände.
const BUDGET: int = 4000
## Rand (Felder) um das Rechteck aus Anfang und Ende, in dem gesucht wird.
const MARGIN: int = 12


## Ergebnis von [method route].
class Route:
	extends RefCounted
	var ok: bool = false
	var reason: String = ""
	## Zellen von Anfang bis Ende (beide inklusive).
	var cells: Array[Vector2i] = []
	## Untersuchte Zustände (Tests).
	var expanded: int = 0


## Kürzester Pfad von [param a] nach [param b] (gleiche Ebene [member Vector3i.z] von [param a]).
## Mit [param soft] dürfen gesperrte Felder (teuer) durchquert werden: so entsteht der Weg, den die
## rote Vorschau zeigt, wenn es keinen freien gibt.
static func route(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	land: FactoryMap.LandCtx,
	a: Vector3i,
	b: Vector3i,
	dir0: int = -1,
	dir_end: int = -1,
	budget: int = BUDGET,
	soft: bool = false
) -> Route:
	var r: Route = Route.new()
	var from: Vector2i = Vector2i(a.x, a.y)
	var to: Vector2i = Vector2i(b.x, b.y)
	if from == to:
		r.ok = true
		r.cells = [from]
		return r
	var lvl: int = a.z
	var lo: Vector2i = Vector2i(mini(from.x, to.x), mini(from.y, to.y)) - Vector2i(MARGIN, MARGIN)
	var hi: Vector2i = Vector2i(maxi(from.x, to.x), maxi(from.y, to.y)) + Vector2i(MARGIN, MARGIN)
	var blocked: Dictionary = {}
	# Zustand: (x, z, Richtung 0 … 3 beim Betreten); Bewertung g, f, Vorgänger.
	var g_of: Dictionary = {}
	var prev: Dictionary = {}
	var heap: Array[Array] = []
	var start_dirs: Array[int] = [0, 1, 2, 3]
	if dir0 >= 0:
		start_dirs = [dir0]
	for d: int in start_dirs:
		var st: Vector3i = Vector3i(from.x, from.y, d)
		g_of[st] = 0
		_push(heap, [_h(from, to), 0, from.x, from.y, d])
	var found: Vector3i = Vector3i(0, 0, -1)
	var done: Dictionary = {}
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var g: int = top[1] as int
		var cur: Vector2i = Vector2i(top[2] as int, top[3] as int)
		var in_d: int = top[4] as int
		var key: Vector3i = Vector3i(cur.x, cur.y, in_d)
		if done.has(key):
			continue
		if g > (g_of.get(key, 1 << 30) as int):
			continue
		done[key] = true
		r.expanded += 1
		if r.expanded > budget:
			r.reason = NO_PATH
			return r
		if cur == to and _end_ok(in_d, dir_end):
			found = key
			break
		for d: int in 4:
			if d == (in_d + 2) % 4:
				continue
			var step: Vector2i = FactoryBuild.dir_of(d)
			var nxt: Vector2i = cur + step
			if nxt.x < lo.x or nxt.y < lo.y or nxt.x > hi.x or nxt.y > hi.y:
				continue
			var cost: int = COST_STEP + (COST_TURN if d != in_d else 0)
			if nxt != to and _blocked(fd, map, land, nxt, lvl, d, blocked):
				if not soft:
					continue
				cost += COST_SOFT
			var ng: int = g + cost
			var nkey: Vector3i = Vector3i(nxt.x, nxt.y, d)
			if ng < (g_of.get(nkey, 1 << 30) as int):
				g_of[nkey] = ng
				prev[nkey] = key
				_push(heap, [ng + _h(nxt, to), ng, nxt.x, nxt.y, d])
	if found.z < 0:
		r.reason = NO_PATH
		return r
	var back: Array[Vector2i] = []
	var k: Vector3i = found
	while true:
		back.append(Vector2i(k.x, k.y))
		if not prev.has(k):
			break
		k = prev[k]
	back.reverse()
	r.cells = back
	if back.size() > fd.max_belt_path:
		r.reason = TOO_LONG
		return r
	r.ok = true
	return r


## Ende erlaubt: die Richtung beim Betreten darf nicht gegen die erzwungene Ausgangsrichtung laufen.
static func _end_ok(in_d: int, dir_end: int) -> bool:
	return dir_end < 0 or dir_end != (in_d + 2) % 4


static func _h(c: Vector2i, to: Vector2i) -> int:
	return (absi(c.x - to.x) + absi(c.y - to.y)) * COST_STEP


## Heap-Einträge: [f, g, x, z, d]; kleiner f zuerst, dann kleineres g, x, z, d.
static func _less(p: Array, q: Array) -> bool:
	for i: int in 5:
		if p[i] != q[i]:
			return (p[i] as int) < (q[i] as int)
	return false


static func _push(heap: Array[Array], e: Array) -> void:
	heap.append(e)
	var i: int = heap.size() - 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if not _less(heap[i], heap[parent]):
			break
		var t: Array = heap[i]
		heap[i] = heap[parent]
		heap[parent] = t
		i = parent


static func _pop(heap: Array[Array]) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i: int = 0
		var n: int = heap.size()
		while true:
			var l: int = 2 * i + 1
			var r: int = l + 1
			var m: int = i
			if l < n and _less(heap[l], heap[m]):
				m = l
			if r < n and _less(heap[r], heap[m]):
				m = r
			if m == i:
				break
			var t: Array = heap[i]
			heap[i] = heap[m]
			heap[m] = t
			i = m
	return top


## Darf auf [param c] (Ebene [param lvl]) ein Band stehen? Ergebnis wird je Suche gemerkt.
static func _blocked(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	land: FactoryMap.LandCtx,
	c: Vector2i,
	lvl: int,
	rot: int,
	cache: Dictionary
) -> bool:
	if cache.has(c):
		return cache[c]
	var bad: bool = map.part_at(c.x, c.y, lvl) != null
	if not bad:
		var probe: FactoryMap.Part = FactoryMap.Part.make(FactoryBuild.BELT, c.x, c.y, lvl, rot)
		var ctx: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
		ctx.is_clear = land.is_clear
		ctx.height = land.height
		ctx.max_lvl = land.max_lvl
		var why: String = map.can_place(fd, probe, ctx)
		bad = (
			why in [FactoryMap.INVALID, FactoryMap.OCCUPIED, FactoryMap.NO_LAND, FactoryMap.UNEVEN]
		)
	cache[c] = bad
	return bad

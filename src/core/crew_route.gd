class_name CrewRoute
extends RefCounted
## Wege der Crews und ihrer Fahrzeuge (Playtest-Runde 2, Paket A, A2). Reine Logik, keine
## Nodes: Rasterweg (A*, acht Nachbarn, ohne Ecken zu schneiden) über befahrbare Punkte, danach
## geglättet (Sichtlinien), Standplatz an einem Baum auf der gerodeten Seite und frei von
## anderen Einheiten, Abtasten einer Punktfolge (Lkw) mit weichen Kurven.
##
## Was befahrbar ist, entscheidet der Aufrufer über ein [Callable] `passable(p: Vector2) -> bool`
## (z. B. [CrewNav]: gerodet, trocken, nicht zu steil, keine Gebäude). Ziel und Start gelten
## immer als befahrbar. Alles deterministisch: gleiche Eingaben, gleicher Weg.

## Rasterweite (m) und Suchgrenze (expandierte Felder) der Wegsuche.
const CELL: float = 2.0
const MAX_EXPAND: int = 3000
## Rand (Felder) um Start und Ziel, in dem die Suche Umwege findet.
const MARGIN_CELLS: int = 12
## Abtastschritt (Anteil der Rasterweite) der Sichtlinien-Prüfung.
const LINE_STEP: float = 0.2
## Richtungen, in denen ein Standplatz um den Baum gesucht wird.
const STAND_DIRS: int = 16
## Kurven der Lkw: so lang (m) wird die Richtung an einem Knick überblendet.
const CORNER_BLEND: float = 5.0
const SQRT2: float = 1.4142135623730951


## Weg von [param from] nach [param to] über Punkte, für die [param passable] true liefert.
## Ergebnis: Wegpunkte ohne den Start, der letzte ist genau [param to]. Ist die gerade Linie
## frei, ist das nur [param to]. Leer, wenn es innerhalb der Suchgrenze keinen Weg gibt.
static func find(
	from: Vector2, to: Vector2, passable: Callable, cell: float = CELL, max_expand: int = MAX_EXPAND
) -> PackedVector2Array:
	if from.distance_to(to) < 1e-3 or line_clear(from, to, passable, cell * LINE_STEP):
		return PackedVector2Array([to])
	var cells: PackedVector2Array = _grid_path(from, to, passable, cell, max_expand)
	if cells.is_empty():
		return cells
	return smooth(from, cells, passable, cell * LINE_STEP)


## true, wenn alle Punkte der Strecke [param a] → [param b] (ohne [param a]) im Abstand
## [param step] befahrbar sind.
static func line_clear(a: Vector2, b: Vector2, passable: Callable, step: float) -> bool:
	var d: float = a.distance_to(b)
	var n: int = maxi(ceili(d / maxf(step, 0.05)), 1)
	for k: int in range(1, n + 1):
		if not (passable.call(a.lerp(b, float(k) / float(n))) as bool):
			return false
	return true


## Kürzt den Rasterweg [param pts] (ab [param from]) auf die Punkte, zwischen denen die Sicht
## frei ist (der letzte Punkt bleibt).
static func smooth(
	from: Vector2, pts: PackedVector2Array, passable: Callable, step: float
) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var anchor: Vector2 = from
	var i: int = 0
	while i < pts.size():
		var j: int = pts.size() - 1
		while j > i and not line_clear(anchor, pts[j], passable, step):
			j -= 1
		out.append(pts[j])
		anchor = pts[j]
		i = j + 1
	return out


## Länge der Strecke [param from] → Wegpunkte [param path] (m).
static func length(from: Vector2, path: PackedVector2Array) -> float:
	var total: float = 0.0
	var at: Vector2 = from
	for p: Vector2 in path:
		total += at.distance_to(p)
		at = p
	return total


## Standplatz im Abstand [param dist] um den Stamm [param tree]: befahrbar
## ([param passable]), mit Abstand zu belegten Kreisen [param occupied] (x, z, Radius) von
## mindestens deren Radius plus [param clearance], und am nächsten an [param prefer].
## [param fits] (`func(stand: Vector2) -> bool`, optional; Paket Q, H12): zusätzliche Prüfung
## des ganzen Grundrisses ([method CrewSpacing.fits]). Vector2(INF, INF), wenn es keinen gibt.
static func stand_point(
	tree: Vector2,
	dist: float,
	prefer: Vector2,
	passable: Callable,
	occupied: PackedVector3Array,
	clearance: float,
	fits: Callable = Callable()
) -> Vector2:
	var best: Vector2 = Vector2(INF, INF)
	var best_d: float = INF
	var r: float = maxf(dist, 0.05)
	for k: int in STAND_DIRS:
		var a: float = TAU * float(k) / float(STAND_DIRS)
		var c: Vector2 = tree + Vector2(cos(a), sin(a)) * r
		var score: float = c.distance_squared_to(prefer)
		if score >= best_d or not (passable.call(c) as bool):
			continue
		var free: bool = true
		for o: Vector3 in occupied:
			if c.distance_to(Vector2(o.x, o.y)) < o.z + clearance:
				free = false
				break
		if free and fits.is_valid():
			free = fits.call(c) as bool
		if free:
			best = c
			best_d = score
	return best


## Lage auf der Punktfolge [param route] im Abstand [param along] (m) vom Anfang:
## Position (x, z) und Richtung (Einheitsvektor) als Vector4. An Knicken wird die Richtung über
## [constant CORNER_BLEND] m überblendet (weiche Kurven, kein Sprung der Fahrspur).
static func sample(route: PackedVector2Array, along: float) -> Vector4:
	if route.size() < 2:
		var p0: Vector2 = route[0] if route.size() == 1 else Vector2.ZERO
		return Vector4(p0.x, p0.y, 1.0, 0.0)
	var s: float = maxf(along, 0.0)
	var k: int = 0
	while k < route.size() - 2 and s > route[k].distance_to(route[k + 1]):
		s -= route[k].distance_to(route[k + 1])
		k += 1
	var seg: Vector2 = route[k + 1] - route[k]
	var seg_len: float = seg.length()
	var dir: Vector2 = seg / seg_len if seg_len > 1e-6 else Vector2(1.0, 0.0)
	s = minf(s, seg_len)
	var p: Vector2 = route[k] + dir * s
	var blend: float = minf(CORNER_BLEND, seg_len * 0.5)
	if k > 0 and s < blend:
		var prev: Vector2 = (route[k] - route[k - 1]).normalized()
		dir = prev.lerp(dir, 0.5 + 0.5 * s / maxf(blend, 1e-6)).normalized()
	elif k < route.size() - 2 and seg_len - s < blend:
		var nxt: Vector2 = (route[k + 2] - route[k + 1]).normalized()
		dir = dir.lerp(nxt, 0.5 - 0.5 * (seg_len - s) / maxf(blend, 1e-6)).normalized()
	return Vector4(p.x, p.y, dir.x, dir.y)


## Gesamtlänge einer Punktfolge (m).
static func route_length(route: PackedVector2Array) -> float:
	var total: float = 0.0
	for k: int in route.size() - 1:
		total += route[k].distance_to(route[k + 1])
	return total


# --- A* auf dem Raster --------------------------------------------------------------------


## Rasterweg (Mitten der Felder, ohne Start, letzter Punkt = [param to]); leer, wenn keiner.
static func _grid_path(
	from: Vector2, to: Vector2, passable: Callable, cell: float, max_expand: int
) -> PackedVector2Array:
	var goal: Vector2i = Vector2i(roundi((to.x - from.x) / cell), roundi((to.y - from.y) / cell))
	var margin: int = maxi(MARGIN_CELLS, floori(float(absi(goal.x) + absi(goal.y)) / 3.0))
	var lo: Vector2i = Vector2i(mini(0, goal.x) - margin, mini(0, goal.y) - margin)
	var hi: Vector2i = Vector2i(maxi(0, goal.x) + margin, maxi(0, goal.y) + margin)
	var w: int = hi.x - lo.x + 1
	var h: int = hi.y - lo.y + 1
	var n: int = w * h
	# Zustand je Feld: 0 unbekannt, 1 frei, 2 gesperrt; Kosten, Vorgänger, geschlossen.
	var known: PackedByteArray = PackedByteArray()
	known.resize(n)
	var cost: PackedFloat32Array = PackedFloat32Array()
	cost.resize(n)
	cost.fill(INF)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(n)
	var start_i: int = (0 - lo.y) * w + (0 - lo.x)
	var goal_i: int = (goal.y - lo.y) * w + (goal.x - lo.x)
	known[start_i] = 1
	known[goal_i] = 1
	cost[start_i] = 0.0
	var heap_f: PackedFloat32Array = PackedFloat32Array()
	var heap_i: PackedInt32Array = PackedInt32Array()
	_push(heap_f, heap_i, _octile(Vector2i.ZERO, goal), start_i)
	var expanded: int = 0
	while not heap_i.is_empty():
		var cur: int = _pop(heap_f, heap_i)
		if closed[cur] == 1:
			continue
		closed[cur] = 1
		if cur == goal_i:
			return _trace(parent, goal_i, start_i, w, lo, from, to, cell)
		expanded += 1
		if expanded > max_expand:
			break
		var cx: int = cur % w
		var cy: int = floori(float(cur) / float(w))
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nx: int = cx + dx
				var ny: int = cy + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni: int = ny * w + nx
				if closed[ni] == 1 or not _free(known, ni, nx, ny, lo, from, cell, passable):
					continue
				if dx != 0 and dy != 0:
					# Keine Ecke schneiden: beide Nachbarn der Diagonale müssen frei sein.
					if not _free(known, cy * w + nx, nx, cy, lo, from, cell, passable):
						continue
					if not _free(known, ny * w + cx, cx, ny, lo, from, cell, passable):
						continue
				# Auch die Mitte des Schritts prüfen (dünne Wände zwischen zwei Feldern).
				var mid: Vector2 = (
					from + Vector2(float(cx + lo.x) + dx * 0.5, float(cy + lo.y) + dy * 0.5) * cell
				)
				if not (passable.call(mid) as bool):
					continue
				var g: float = cost[cur] + (SQRT2 if dx != 0 and dy != 0 else 1.0)
				if g < cost[ni]:
					cost[ni] = g
					parent[ni] = cur
					var at: Vector2i = Vector2i(nx + lo.x, ny + lo.y)
					_push(heap_f, heap_i, g + _octile(at, goal), ni)
	return PackedVector2Array()


static func _free(
	known: PackedByteArray,
	i: int,
	x: int,
	y: int,
	lo: Vector2i,
	from: Vector2,
	cell: float,
	passable: Callable
) -> bool:
	if known[i] == 0:
		var p: Vector2 = from + Vector2(float(x + lo.x), float(y + lo.y)) * cell
		known[i] = 1 if (passable.call(p) as bool) else 2
	return known[i] == 1


static func _trace(
	parent: PackedInt32Array,
	goal_i: int,
	start_i: int,
	w: int,
	lo: Vector2i,
	from: Vector2,
	to: Vector2,
	cell: float
) -> PackedVector2Array:
	var rev: PackedVector2Array = PackedVector2Array()
	var i: int = goal_i
	while i != start_i and i >= 0:
		rev.append(
			from + Vector2(float(i % w + lo.x), float(floori(float(i) / float(w)) + lo.y)) * cell
		)
		i = parent[i]
	rev.reverse()
	if not rev.is_empty():
		rev[rev.size() - 1] = to
	return rev


static func _octile(a: Vector2i, b: Vector2i) -> float:
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return float(maxi(dx, dy)) + (SQRT2 - 1.0) * float(mini(dx, dy))


static func _push(hf: PackedFloat32Array, hi: PackedInt32Array, f: float, i: int) -> void:
	hf.append(f)
	hi.append(i)
	var k: int = hf.size() - 1
	while k > 0:
		var p: int = (k - 1) >> 1
		if hf[p] <= hf[k]:
			break
		_swap(hf, hi, p, k)
		k = p


static func _pop(hf: PackedFloat32Array, hi: PackedInt32Array) -> int:
	var top: int = hi[0]
	var last: int = hf.size() - 1
	hf[0] = hf[last]
	hi[0] = hi[last]
	hf.resize(last)
	hi.resize(last)
	var k: int = 0
	while true:
		var l: int = 2 * k + 1
		if l >= last:
			break
		var m: int = l
		if l + 1 < last and hf[l + 1] < hf[l]:
			m = l + 1
		if hf[k] <= hf[m]:
			break
		_swap(hf, hi, k, m)
		k = m
	return top


static func _swap(hf: PackedFloat32Array, hi: PackedInt32Array, a: int, b: int) -> void:
	var tf: float = hf[a]
	hf[a] = hf[b]
	hf[b] = tf
	var ti: int = hi[a]
	hi[a] = hi[b]
	hi[b] = ti


## Neu eingestellte Leute beginnen ihren Weg höchstens [param dist] Meter vor [param stand]
## (Perf-Runde): Liegt der erste Wald weit hinter der Rodung (Spielbeginn), stünden sie sonst bis
## zu 20 s untätig herum. [param ok] (`func(p: Vector2) -> bool`) muss den Startpunkt erlauben.
static func start_near(pos: Vector2, stand: Vector2, ok: Callable, dist: float) -> Vector2:
	var back: Vector2 = pos - stand
	if back.length() <= dist:
		return pos
	var from: Vector2 = stand + back.normalized() * dist
	return from if ok.call(from) else pos

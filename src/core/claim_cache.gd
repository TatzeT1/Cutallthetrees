class_name ClaimCache
extends RefCounted
## Zwischenspeicher für die Baum-Auswahl der Crews (Paket P, Ruckeln): [method CrewPlan.claim]
## ließ bei jedem Aufruf rund 600 Zellen Wald neu berechnen (Rang, Gelände, Hindernisse; ~28 ms
## im Hauptthread, bis zu zweimal je Bild). Hier steht je Einsatzstelle (Mitte auf [constant SNAP]
## gerastert, Radius um die Rasterung vergrößert) einmal die nach Rang sortierte Liste der Bäume
## mit Rang ≥ Rang bei der Erstellung; die Auswahl läuft dann über die Liste (binäre Suche
## nach „stehend“, Abstand genau am Kreis). Reine Logik.

## Rasterung der Kreismitte (m).
const SNAP: float = 12.0
## Höchstzahl gemerkter Einsatzstellen.
const MAX_ENTRIES: int = 12

## Zellen, die [member cells] in diesem Bild neu berechnet hat (Tests, Messung), und die Zahl der
## Neuaufbauten seit [method begin_frame].
var rebuilds: int = 0
var total_rebuilds: int = 0

var _cells: ForestCells = null
var _entries: Dictionary[Vector2i, Entry] = {}


## Eine Liste: Bäume im Kreis um [member center], Rang aufsteigend.
class Entry:
	extends RefCounted
	var center: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	var min_rank: float = 0.0
	var trees: Array[ForestCells.TreeInfo] = []

	## Index des ersten Baums mit Rang ≥ [param rank].
	func first_at_least(rank: float) -> int:
		var lo: int = 0
		var hi: int = trees.size()
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if trees[mid].rank < rank:
				lo = mid + 1
			else:
				hi = mid
		return lo


## Neues Bild: Zähler für Neuaufbauten zurücksetzen.
func begin_frame() -> void:
	rebuilds = 0


## Die Liste für den Kreis ([param wx], [param wz], [param radius]) bei „gefällt“
## [param felled_eff]; null, wenn sie neu gebaut werden müsste und in diesem Bild schon
## [param max_builds] Listen gebaut wurden (der Aufrufer versucht es im nächsten Bild).
func entry(
	cells: ForestCells, wx: float, wz: float, radius: float, felled_eff: float, max_builds: int = 1
) -> Entry:
	if cells != _cells:
		_cells = cells
		_entries.clear()
	var key: Vector2i = Vector2i(roundi(wx / SNAP), roundi(wz / SNAP))
	var e: Entry = _entries.get(key)
	var center: Vector2 = Vector2(key) * SNAP
	if (
		e != null
		and e.min_rank <= felled_eff
		and e.radius >= radius + center.distance_to(Vector2(wx, wz))
	):
		return e
	if rebuilds >= max_builds:
		return null
	if _entries.size() >= MAX_ENTRIES and not _entries.has(key):
		_entries.clear()
	rebuilds += 1
	total_rebuilds += 1
	e = Entry.new()
	e.center = center
	e.radius = radius + SNAP * 0.75
	e.min_rank = felled_eff
	e.trees = cells.trees_ranked(center.x, center.y, e.radius, felled_eff)
	_entries[key] = e
	return e


## Die ersten [param n] Bäume (nach Rang) im Kreis mit Rang ≥ [param felled_eff], für die
## [param usable] (`func(t) -> bool`: nicht belegt, nicht von Hand gefällt, am Waldrand) gilt.
## Leer, wenn keiner da ist oder die Liste in diesem Bild nicht gebaut werden durfte.
func pick(
	cells: ForestCells,
	wx: float,
	wz: float,
	radius: float,
	felled_eff: float,
	n: int,
	usable: Callable
) -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = []
	var e: Entry = entry(cells, wx, wz, radius, felled_eff)
	if e == null:
		return out
	var r2: float = radius * radius
	var i: int = e.first_at_least(felled_eff)
	while i < e.trees.size() and out.size() < n:
		var t: ForestCells.TreeInfo = e.trees[i]
		i += 1
		if (t.wx - wx) * (t.wx - wx) + (t.wz - wz) * (t.wz - wz) > r2:
			continue
		if usable.call(t):
			out.append(t)
	return out

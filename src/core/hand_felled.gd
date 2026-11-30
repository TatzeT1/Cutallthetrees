class_name HandFelled
extends RefCounted
## Von Hand gefällte Bäume abseits der Rodungsfront (M5.5 Teil 1, Konzept 1.4). Reine Logik.
##
## Der Wald ist eine Funktion von `gefällt` ([ClearingPattern]). Fällt der Spieler einen Baum
## irgendwo im Wald, muss genau dieser Baum fehlen – ohne dass an der Front zusätzlich einer
## fällt. Dafür führt diese Klasse:
## - **Einzelbäume**: Zellen-Schlüssel mit Rang (höchstens [constant MAX_TREES]),
## - **Schneisen**: Kreise (Mitte, Radius, Rang der Mitte, Anzahl Bäume), höchstens
##   [constant MAX_SWATHS] – für Schläge, die mehr als [constant SWATH_MIN_TREES] Bäume wert
##   sind (Konzept 3.3),
## - die **Kerben** stehen seit M5.6 je Spieler in [PlayerState] (Bruchteil eines Baums,
##   Konzept 3.2: K1 fällt mit dem 7. Schlag); zwei Spieler an zwei Bäumen stören sich nicht.
##
## Das Muster bekommt nur den Rest: [method pattern_felled] = f mit
##   f + (Bäume in Einträgen mit Rang ≥ f) + Summe der Kerben = gefällt.
## Überholt die Front einen Eintrag (Rang < f), zählt er wieder im Muster mit und wird
## entfernt. Die Summe bleibt dabei exakt `gefällt`.
## Ränge sind relativ zur Start-Lichtung (Rang − Start-Bäume, wie `gefällt`).

const MAX_TREES: int = 20000
const MAX_SWATHS: int = 256
## Obergrenzen beim Laden (Schutz vor absurden Werten wie in [GameState]).
const MAX_COORD: float = 1.0e7
const MAX_SWATH_COUNT: float = 1.0e12
const MAX_RANK: float = 1.0e15
## Ab so vielen Bäumen je Schlag entsteht eine Schneise statt einer Kette.
const SWATH_MIN_TREES: float = 20.0
## Umkreis (m), in dem eine Kette weitere Bäume mitreißt.
const CHAIN_RADIUS: float = 10.0

## Einzelbäume: Zellen-Schlüssel -> Rang.
var _trees: Dictionary[int, float] = {}
## Einfügereihenfolge der Einzelbäume (älteste vorne).
var _order: PackedInt64Array = PackedInt64Array()
var _swaths: Array[Swath] = []
## Summe aller Einträge (Bäume).
var _total: float = 0.0
## Kleinster Rang aller Einträge (zwischengespeichert; INF ohne Einträge).
var _min_rank: float = INF
var _min_dirty: bool = false


## Eine Schneise.
class Swath:
	extends RefCounted
	var wx: float = 0.0
	var wz: float = 0.0
	var radius: float = 0.0
	var rank: float = 0.0
	var count: float = 0.0

	func contains(px: float, pz: float) -> bool:
		return (px - wx) * (px - wx) + (pz - wz) * (pz - wz) <= radius * radius


## Ergebnis von [method strike].
class Strike:
	extends RefCounted
	## Gefällte Bäume ([ForestCells.TreeInfo]), Ziel zuerst.
	var felled: Array = []
	## Schneise, die der Schlag angelegt bzw. vergrößert hat (oder null).
	var swath: Swath = null
	## Kerbe im Ziel nach dem Schlag (0..1).
	var notch: float = 0.0


func is_empty() -> bool:
	return _trees.is_empty() and _swaths.is_empty()


func tree_count() -> int:
	return _trees.size()


func swath_count() -> int:
	return _swaths.size()


func swaths() -> Array[Swath]:
	return _swaths


## Bäume in allen Einträgen (ohne Kerbe).
func total() -> float:
	return _total


## true, wenn der Baum mit Schlüssel [param key] von Hand gefällt ist.
func has_tree(key: int) -> bool:
	return _trees.has(key)


## true, wenn der Punkt in einer Schneise liegt.
func in_swath(wx: float, wz: float) -> bool:
	for s: Swath in _swaths:
		if s.contains(wx, wz):
			return true
	return false


## true, wenn der Baum ([param key] an (wx, wz)) gefällt ist – einzeln oder in einer Schneise.
func is_felled(key: int, wx: float, wz: float) -> bool:
	return _trees.has(key) or in_swath(wx, wz)


## Wirksam gefällt fürs Muster bei [param felled] gefällten Bäumen und der Summe aller
## Kerben [param notches]. Entfernt dabei Einträge, die die Front überholt hat (verändert den
## Zustand: nur im Core aufrufen, [method GameSession.apply] bzw. [method GameSession.advance]).
func pattern_felled(felled: float, notches: float = 0.0) -> float:
	var f: float = felled - _total - notches
	while _min() < f:
		_prune_below(f)
		f = felled - _total - notches
	return maxf(f, 0.0)


## Wie [method pattern_felled], aber ohne etwas zu entfernen (für die Darstellung): Einträge,
## die die Front schon überholt hat, zählen im Muster mit.
func pattern_value(felled: float, notches: float = 0.0) -> float:
	var f: float = felled - _total - notches
	if _min() >= f:
		return maxf(f, 0.0)
	# Fixpunkt: f = gefällt − Kerben − (Bäume in Einträgen mit Rang ≥ f); f steigt monoton.
	for _i: int in 64:
		var kept: float = 0.0
		for r: float in _trees.values():
			kept += 1.0 if r >= f else 0.0
		for sw: Swath in _swaths:
			kept += sw.count if sw.rank >= f else 0.0
		var next: float = felled - notches - kept
		if next <= f:
			break
		f = next
	return maxf(f, 0.0)


func _min() -> float:
	if _min_dirty:
		_min_rank = INF
		for r: float in _trees.values():
			_min_rank = minf(_min_rank, r)
		for s: Swath in _swaths:
			_min_rank = minf(_min_rank, s.rank)
		_min_dirty = false
	return _min_rank


## Ein Schlag des Spielers [param player] mit [param trees] Bäumen auf den Zielbaum
## [param target] ([ForestCells.TreeInfo]); die Kerbe steht im [PlayerState].
## [param cells] liefert die Nachbarn für Ketten, [param is_standing] prüft sie,
## [param start_trees] rechnet Ränge relativ zur Start-Lichtung.
func strike(
	cells: ForestCells,
	target: ForestCells.TreeInfo,
	trees: float,
	is_standing: Callable,
	start_trees: float,
	player: PlayerState
) -> Strike:
	var out: Strike = Strike.new()
	if target == null or trees <= 0.0 or player == null:
		out.notch = player.notch if player != null else 0.0
		return out
	var key: int = target.key()
	if player.notch_key != key and player.notch_key != -1:
		# Neues Ziel: die angefangene Kerbe gibt das Muster zurück.
		player.notch = 0.0
	player.notch_key = key
	player.notch += trees
	var n: int = floori(player.notch + 1e-9)
	if n <= 0:
		out.notch = player.notch
		return out
	player.notch -= n
	if trees >= SWATH_MIN_TREES:
		out.swath = _grow_swath(target, float(n), start_trees)
		out.felled.append(target)
	else:
		var chain: Array[ForestCells.TreeInfo] = [target]
		if n > 1:
			for t: ForestCells.TreeInfo in cells.trees_in_radius(
				target.wx, target.wz, CHAIN_RADIUS, is_standing
			):
				if t.key() != key:
					chain.append(t)
				if chain.size() >= n:
					break
		for t: ForestCells.TreeInfo in chain.slice(0, n):
			add_tree(t.key(), t.rank - start_trees)
			out.felled.append(t)
	player.notch_key = -1
	player.notch = clampf(player.notch, 0.0, 0.999999)
	out.notch = player.notch
	return out


## Einzelbaum eintragen (Rang relativ zur Start-Lichtung).
func add_tree(key: int, rank: float) -> void:
	if _trees.has(key):
		return
	_trees[key] = rank
	_order.append(key)
	_total += 1.0
	_min_rank = minf(_min_rank, rank)
	while _trees.size() > MAX_TREES:
		_remove_tree(_order[0])


## Schneise eintragen bzw. die letzte vergrößern, wenn der Punkt an ihrem Rand liegt.
func _grow_swath(target: ForestCells.TreeInfo, n: float, start_trees: float) -> Swath:
	var last: Swath = _swaths.back() if not _swaths.is_empty() else null
	if last != null:
		var d: float = sqrt(
			(
				(target.wx - last.wx) * (target.wx - last.wx)
				+ (target.wz - last.wz) * (target.wz - last.wz)
			)
		)
		if d <= last.radius + ForestCells.SPACING * 2.0:
			last.count += n
			last.radius = radius_for(last.count)
			_total += n
			return last
	var s: Swath = Swath.new()
	s.wx = target.wx
	s.wz = target.wz
	s.rank = target.rank - start_trees
	s.count = n
	s.radius = radius_for(n)
	_swaths.append(s)
	_total += n
	_min_rank = minf(_min_rank, s.rank)
	while _swaths.size() > MAX_SWATHS:
		_total -= _swaths[0].count
		_swaths.remove_at(0)
		_min_dirty = true
	return s


## Radius (m) einer Schneise mit [param count] Bäumen bei realer Dichte.
static func radius_for(count: float) -> float:
	return sqrt(maxf(count, 0.0) / ClearingPattern.DENSITY / PI)


func clear() -> void:
	_trees.clear()
	_order = PackedInt64Array()
	_swaths.clear()
	_total = 0.0
	_min_rank = INF
	_min_dirty = false


func _remove_tree(key: int) -> void:
	if not _trees.has(key):
		return
	_trees.erase(key)
	_total -= 1.0
	_min_dirty = true
	var idx: int = _order.find(key)
	if idx >= 0:
		_order.remove_at(idx)


func _prune_below(f: float) -> void:
	var order: PackedInt64Array = PackedInt64Array()
	for key: int in _order:
		if _trees[key] < f:
			_trees.erase(key)
			_total -= 1.0
		else:
			order.append(key)
	_order = order
	var kept: Array[Swath] = []
	for s: Swath in _swaths:
		if s.rank < f:
			_total -= s.count
		else:
			kept.append(s)
	_swaths = kept
	_min_dirty = true
	if _trees.is_empty() and _swaths.is_empty():
		_total = 0.0


# --- Spielstand ---------------------------------------------------------------------------


## JSON-taugliches Dictionary, verlustfrei (Regel R6): alle Einzelbäume in Einfügereihenfolge
## als [gx, gz, Rang], Schneisen als [x, z, Radius, Rang, Anzahl]. Die Kerben stehen seit M5.6
## je Spieler im [PlayerState].
func to_dict() -> Dictionary:
	var trees: Array = []
	for key: int in _order:
		trees.append([ForestCells.key_gx(key), ForestCells.key_gz(key), _trees[key]])
	var sw: Array = []
	for s: Swath in _swaths:
		sw.append([s.wx, s.wz, s.radius, s.rank, s.count])
	return {"trees": trees, "swaths": sw}


## Liest ein Dictionary aus [method to_dict] (fehlerhafte Einträge werden übersprungen).
static func from_dict(d: Variant) -> HandFelled:
	var h: HandFelled = HandFelled.new()
	if typeof(d) != TYPE_DICTIONARY:
		return h
	var dict: Dictionary = d
	var trees: Variant = dict.get("trees", [])
	if typeof(trees) == TYPE_ARRAY:
		for e: Variant in trees:
			var v: PackedFloat64Array = numbers(e, 3)
			if not v.is_empty():
				h.add_tree(
					ForestCells.cell_key(int(v[0]), int(v[1])), clampf(v[2], -MAX_RANK, MAX_RANK)
				)
	var sw: Variant = dict.get("swaths", [])
	if typeof(sw) == TYPE_ARRAY:
		var arr: Array = sw
		# Höchstens MAX_SWATHS (die jüngsten), Werte geklemmt, Radius aus der Anzahl neu.
		for i: int in range(maxi(arr.size() - MAX_SWATHS, 0), arr.size()):
			var v: PackedFloat64Array = numbers(arr[i], 5)
			if v.is_empty() or v[2] <= 0.0 or v[4] <= 0.0:
				continue
			var s: Swath = Swath.new()
			s.wx = clampf(v[0], -MAX_COORD, MAX_COORD)
			s.wz = clampf(v[1], -MAX_COORD, MAX_COORD)
			s.rank = clampf(v[3], -MAX_RANK, MAX_RANK)
			s.count = minf(v[4], MAX_SWATH_COUNT)
			s.radius = radius_for(s.count)
			h._swaths.append(s)
			h._total += s.count
			h._min_rank = minf(h._min_rank, s.rank)
	return h


## Die ersten [param n] Einträge von [param e] als Zahlen (leer, wenn etwas fehlt oder kaputt ist).
static func numbers(e: Variant, n: int) -> PackedFloat64Array:
	if typeof(e) != TYPE_ARRAY:
		return PackedFloat64Array()
	var arr: Array = e
	if arr.size() < n:
		return PackedFloat64Array()
	var out: PackedFloat64Array = PackedFloat64Array()
	for i: int in n:
		var x: Variant = arr[i]
		if typeof(x) != TYPE_FLOAT and typeof(x) != TYPE_INT:
			return PackedFloat64Array()
		var f: float = x
		if not is_finite(f):
			return PackedFloat64Array()
		out.append(f)
	return out

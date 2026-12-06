class_name HandFelled
extends RefCounted
## Von Hand gefällte Bäume abseits der Rodungsfront (M5.5 Teil 1, Konzept 1.4; seit M5.5b
## Teil 3 mit Baumklassen, Rotationen und Bitset je Chunk). Reine Logik.
##
## Der Wald ist eine Funktion von „gefällt in der Welt“ C ([Concession], [ClearingPattern]).
## Fällt ein Spieler einen Baum irgendwo im Wald, muss genau dieser Baum fehlen – ohne dass an
## der Front zusätzlich einer fällt. Dafür führt diese Klasse:
## - **Einzelbäume**: Zellen-Schlüssel mit **absolutem Rodungsrang** R (das C, bei dem die Front
##   den Baum als Nächstes rodet: Rang im Urwald, (j+1)·P + Rang beim Nachwuchs) und
##   **Gewicht** (Holzwert relativ zum Mittel, Ä; Urwaldriese > 1, Jungbaum < 1),
## - **Schneisen**: Kreise (Mitte, Radius, Rang der Mitte, Gewicht in Ä), höchstens
##   [constant MAX_SWATHS] – für Schläge, die mehr als [constant SWATH_MIN_TREES] Ä wert sind,
## - die **Kerben** stehen je Spieler in [PlayerState] (in Ä; ein Baum fällt, wenn die Kerbe
##   sein Gewicht erreicht).
##
## Das Muster bekommt nur den Rest: [method pattern_felled] = f mit
##   f + (Gewichte der Einträge mit R ≥ f) + Summe der Kerben = C.
## Überholt die Front einen Eintrag (R < f), zählt er wieder im Muster mit und wird entfernt.
##
## **Spielstand und Deltas (Regel R6, `docs/MULTIPLAYER.md` 4.3):** je berührtem Chunk und
## Rotation ein Bitset mit 256 Bit (Bit = Zelle im Chunk) plus Revisionsnummer des Chunks.
## Rang und Gewicht entstehen beim Laden neu aus Zelle, Seed und Klasse ([method resolve]); bis
## dahin bleiben die Einträge roh liegen (und werden unverändert wieder gespeichert).

const MAX_TREES: int = 400000
const MAX_SWATHS: int = 256
## Obergrenzen beim Laden (Schutz vor absurden Werten wie in [GameState]).
const MAX_COORD: float = 1.0e7
const MAX_SWATH_COUNT: float = 1.0e12
const MAX_RANK: float = 1.0e15
const MAX_ROTATION: int = 64
## Größtes Gewicht eines Baums (Ä) und damit größte Kerbe beim Laden.
const MAX_WEIGHT: float = 64.0
## Ab so vielen Ä je Schlag entsteht eine Schneise statt einer Kette.
const SWATH_MIN_TREES: float = 20.0
## Umkreis (m), in dem eine Kette weitere Bäume mitreißt.
const CHAIN_RADIUS: float = 10.0
## Bitset eines Chunks: Bytes (16 × 16 Zellen).
const BITSET_BYTES: int = 32

## Bäume einer Rotation (Ä, [member Concession.pass_trees]); 0 = keine Rotationen.
var pass_trees: float = 0.0
## Einzelbäume: Zellen-Schlüssel -> absoluter Rang bzw. Gewicht.
var _trees: Dictionary[int, float] = {}
var _weights: Dictionary[int, float] = {}
## Einfügereihenfolge der Einzelbäume (älteste vorne; nur für die Obergrenze).
var _order: PackedInt64Array = PackedInt64Array()
var _swaths: Array[Swath] = []
## Revision je Chunk (steigt mit jeder Änderung im Chunk).
var _revisions: Dictionary[Vector2i, int] = {}
## Noch nicht aufgelöste Einträge aus dem Spielstand: [cx, cz, Revision, Rotation, Bytes].
var _pending: Array[Array] = []
## Summe aller Einträge (Ä).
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
	## Gewicht (Ä) je gefälltem Baum, gleiche Reihenfolge.
	var weights: PackedFloat64Array = PackedFloat64Array()
	## Schneise, die der Schlag angelegt bzw. vergrößert hat (oder null).
	var swath: Swath = null
	## Kerbe im Ziel nach dem Schlag als Anteil seines Gewichts (0..1).
	var notch: float = 0.0
	## Welt-Deltas (R6): je Chunk [cx, cz, Revision, Rotation, [Zellindex, …]].
	var deltas: Array = []


func is_empty() -> bool:
	return _trees.is_empty() and _swaths.is_empty() and _pending.is_empty()


func is_resolved() -> bool:
	return _pending.is_empty()


func tree_count() -> int:
	return _trees.size() + _pending_bits()


func swath_count() -> int:
	return _swaths.size()


func swaths() -> Array[Swath]:
	return _swaths


## Bäume in allen Einträgen (Ä, ohne Kerbe).
func total() -> float:
	return _total


## true, wenn der Baum mit Schlüssel [param key] von Hand gefällt ist.
func has_tree(key: int) -> bool:
	return _trees.has(key)


## Absoluter Rang des von Hand gefällten Baums [param key] (−1, wenn nicht eingetragen).
func rank_of(key: int) -> float:
	return _trees.get(key, -1.0)


## Revision des Chunks [param chunk] (0 = nie geändert).
func revision(chunk: Vector2i) -> int:
	return _revisions.get(chunk, 0)


## true, wenn der Punkt in einer Schneise liegt.
func in_swath(wx: float, wz: float) -> bool:
	for s: Swath in _swaths:
		if s.contains(wx, wz):
			return true
	return false


## true, wenn der Baum ([param key] an (wx, wz)) gefällt ist – einzeln oder in einer Schneise.
func is_felled(key: int, wx: float, wz: float) -> bool:
	return _trees.has(key) or in_swath(wx, wz)


## Wirksam gefällt fürs Muster bei [param felled] (C, Ä) und der Summe aller Kerben
## [param notches]. Entfernt dabei Einträge, die die Front überholt hat (verändert den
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
	# Fixpunkt: f = C − Kerben − (Gewichte der Einträge mit Rang ≥ f); f steigt monoton.
	for _i: int in 64:
		var kept: float = 0.0
		for key: int in _trees:
			kept += _weights[key] if _trees[key] >= f else 0.0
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


## Ein Schlag des Spielers [param player] mit [param trees] Ä auf den Zielbaum [param target]
## ([ForestCells.TreeInfo]); die Kerbe steht im [PlayerState]. [param cells] liefert die
## Nachbarn für Ketten, [param is_standing] prüft sie, [param rank_fn] gibt zu einem stehenden
## Baum seinen absoluten Rang R und [param weight_fn] sein Gewicht (Ä). Mit [param single]
## (Hand-Fällen, Befehl `fell`) fällt genau der Zielbaum: keine Kette, keine Schneise, kein Rest
## an Nachbarn; ein Überschuss der Arbeit verfällt.
func strike(
	cells: ForestCells,
	target: ForestCells.TreeInfo,
	trees: float,
	is_standing: Callable,
	rank_fn: Callable,
	weight_fn: Callable,
	player: PlayerState,
	single: bool = false
) -> Strike:
	var out: Strike = Strike.new()
	if target == null or trees <= 0.0 or player == null:
		return out
	var key: int = target.key()
	if player.notch_key != key and player.notch_key != -1:
		# Neues Ziel: die angefangene Kerbe gibt das Muster zurück.
		player.notch = 0.0
	player.notch_key = key
	player.notch += trees
	var w0: float = weight_fn.call(target)
	if single:
		var r1: float = rank_fn.call(target)
		return _strike_single(target, w0, r1, player)
	if trees >= SWATH_MIN_TREES:
		var n: float = floorf(player.notch + 1e-9)
		player.notch -= n
		var r0: float = rank_fn.call(target)
		out.swath = _grow_swath(target, n, r0)
		out.felled.append(target)
		out.weights.append(n)
		player.notch_key = -1
		player.notch = clampf(player.notch, 0.0, 0.999999)
		return out
	if player.notch + 1e-9 < w0:
		out.notch = clampf(player.notch / w0, 0.0, 1.0)
		return out
	var chain: Array[ForestCells.TreeInfo] = [target]
	if player.notch >= w0 * 2.0:
		# Nachbarn nach Abstand (bei Gleichstand nach Zelle), unabhängig von der Chunk-Reihenfolge.
		var near: Array[ForestCells.TreeInfo] = []
		for t: ForestCells.TreeInfo in cells.trees_in_radius(
			target.wx, target.wz, CHAIN_RADIUS, is_standing
		):
			if t.key() != key:
				near.append(t)
		near.sort_custom(
			func(a: ForestCells.TreeInfo, b: ForestCells.TreeInfo) -> bool:
				var da: float = (a.wx - target.wx) ** 2 + (a.wz - target.wz) ** 2
				var db: float = (b.wx - target.wx) ** 2 + (b.wz - target.wz) ** 2
				return da < db if da != db else a.key() < b.key()
		)
		chain.append_array(near)
	var touched: Dictionary[Vector2i, Array] = {}
	for t: ForestCells.TreeInfo in chain:
		if player.notch < 1e-9:
			break
		var w: float = weight_fn.call(t)
		if player.notch + 1e-9 < w:
			# Zu schwer für die Rest-Kerbe: überspringen, leichtere Nachbarn fallen weiter.
			continue
		player.notch -= w
		var r: float = rank_fn.call(t)
		add_tree(t.key(), r, w)
		out.felled.append(t)
		out.weights.append(w)
		var ch: Vector2i = ForestCells.chunk_of_cell(t.gx, t.gz)
		if not touched.has(ch):
			touched[ch] = []
		touched[ch].append([cell_index(t.gx, t.gz), rotation_of(r)])
	for ch: Vector2i in touched:
		var by_rot: Dictionary[int, Array] = {}
		for e: Array in touched[ch]:
			var rot: int = e[1]
			if not by_rot.has(rot):
				by_rot[rot] = []
			by_rot[rot].append(e[0])
		for rot: int in by_rot:
			out.deltas.append([ch.x, ch.y, revision(ch), rot, by_rot[rot]])
	player.notch_key = -1
	player.notch = clampf(player.notch, 0.0, 0.999999)
	return out


## Genau der Zielbaum fällt (Gewicht [param w0], Rang [param rank]); die Kerbe ist danach leer.
func _strike_single(
	target: ForestCells.TreeInfo, w0: float, rank: float, player: PlayerState
) -> Strike:
	var out: Strike = Strike.new()
	add_tree(target.key(), rank, w0)
	out.felled.append(target)
	out.weights.append(w0)
	var ch: Vector2i = ForestCells.chunk_of_cell(target.gx, target.gz)
	out.deltas.append(
		[ch.x, ch.y, revision(ch), rotation_of(rank), [cell_index(target.gx, target.gz)]]
	)
	player.notch = 0.0
	player.notch_key = -1
	return out


## Einzelbaum eintragen (absoluter Rang, Gewicht in Ä).
func add_tree(key: int, rank: float, weight: float = 1.0) -> void:
	if _trees.has(key):
		return
	_trees[key] = rank
	_weights[key] = weight
	_order.append(key)
	_total += weight
	_min_rank = minf(_min_rank, rank)
	_touch(key)
	while _trees.size() > MAX_TREES:
		_remove_tree(_order[0])


## Rotation eines absoluten Rangs (0 ohne Rotationen).
func rotation_of(rank: float) -> int:
	if pass_trees <= 0.0:
		return 0
	return clampi(floori(rank / pass_trees), 0, MAX_ROTATION)


## Index einer Zelle in ihrem Chunk (0..255).
static func cell_index(gx: int, gz: int) -> int:
	var c: Vector2i = ForestCells.chunk_of_cell(gx, gz)
	return (
		(gz - c.y * ForestCells.CHUNK_CELLS) * ForestCells.CHUNK_CELLS
		+ (gx - c.x * ForestCells.CHUNK_CELLS)
	)


func _touch(key: int) -> void:
	var ch: Vector2i = ForestCells.chunk_of_cell(ForestCells.key_gx(key), ForestCells.key_gz(key))
	_revisions[ch] = revision(ch) + 1


## Schneise eintragen bzw. die letzte vergrößern, wenn der Punkt an ihrem Rand liegt.
func _grow_swath(target: ForestCells.TreeInfo, n: float, rank: float) -> Swath:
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
	s.rank = rank
	s.count = n
	s.radius = radius_for(n)
	add_swath(s)
	return s


## Schneise anhängen (auch für Spiegel-Partien, die ein Delta bekommen).
func add_swath(s: Swath) -> void:
	_swaths.append(s)
	_total += s.count
	_min_rank = minf(_min_rank, s.rank)
	while _swaths.size() > MAX_SWATHS:
		_total -= _swaths[0].count
		_swaths.remove_at(0)
		_min_dirty = true


## Radius (m) einer Schneise mit [param count] Bäumen bei realer Dichte.
static func radius_for(count: float) -> float:
	return sqrt(maxf(count, 0.0) / ClearingPattern.DENSITY / PI)


func clear() -> void:
	_trees.clear()
	_weights.clear()
	_order = PackedInt64Array()
	_swaths.clear()
	_revisions.clear()
	_pending.clear()
	_total = 0.0
	_min_rank = INF
	_min_dirty = false


func _remove_tree(key: int) -> void:
	if not _trees.has(key):
		return
	_total -= _weights[key]
	_trees.erase(key)
	_weights.erase(key)
	_min_dirty = true
	_touch(key)
	var idx: int = _order.find(key)
	if idx >= 0:
		_order.remove_at(idx)


func _prune_below(f: float) -> void:
	var order: PackedInt64Array = PackedInt64Array()
	for key: int in _order:
		if _trees[key] < f:
			_total -= _weights[key]
			_trees.erase(key)
			_weights.erase(key)
			_touch(key)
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


# --- Deltas (R6) ----------------------------------------------------------------------------


## Wendet ein Delta aus [member Strike.deltas] an (Spiegel-Partie): trägt die Zellen ein und
## übernimmt die Revision. [param cells] und [param weight_fn] wie bei [method resolve].
func apply_delta(delta: Array, cells: ForestCells, weight_fn: Callable) -> void:
	if delta.size() < 5 or typeof(delta[4]) != TYPE_ARRAY:
		return
	var head: PackedFloat64Array = numbers(delta.slice(0, 4), 4)
	if head.is_empty():
		return
	var ch: Vector2i = Vector2i(int(head[0]), int(head[1]))
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(BITSET_BYTES)
	var idxs: PackedFloat64Array = numbers(delta[4], (delta[4] as Array).size())
	for v: float in idxs:
		var idx: int = clampi(int(v), 0, 255)
		bits[idx >> 3] |= 1 << (idx & 7)
	_add_bits(ch, clampi(int(head[3]), 0, MAX_ROTATION), bits, cells, weight_fn)
	_revisions[ch] = int(head[2])


# --- Spielstand ---------------------------------------------------------------------------


## JSON-taugliches Dictionary, verlustfrei (Regel R6): je Chunk und Rotation
## [cx, cz, Revision, Rotation, Bitset als Hex], sortiert; Schneisen als
## [x, z, Radius, Rang, Anzahl]. Die Kerben stehen je Spieler im [PlayerState].
func to_dict() -> Dictionary:
	var groups: Dictionary[String, Array] = {}
	for key: int in _trees:
		var gx: int = ForestCells.key_gx(key)
		var gz: int = ForestCells.key_gz(key)
		var ch: Vector2i = ForestCells.chunk_of_cell(gx, gz)
		var rot: int = rotation_of(_trees[key])
		var gk: String = "%d|%d|%d" % [ch.x, ch.y, rot]
		if not groups.has(gk):
			var b: PackedByteArray = PackedByteArray()
			b.resize(BITSET_BYTES)
			groups[gk] = [ch.x, ch.y, revision(ch), rot, b]
		var idx: int = cell_index(gx, gz)
		var bytes: PackedByteArray = groups[gk][4]
		bytes[idx >> 3] |= 1 << (idx & 7)
		groups[gk][4] = bytes
	for e: Array in _pending:
		var gk: String = "%d|%d|%d" % [e[0], e[1], e[3]]
		if groups.has(gk):
			var a: PackedByteArray = groups[gk][4]
			var b: PackedByteArray = e[4]
			for i: int in BITSET_BYTES:
				a[i] |= b[i]
			groups[gk][4] = a
		else:
			groups[gk] = [e[0], e[1], e[2], e[3], e[4]]
	var rows: Array[Array] = []
	for gk: String in groups:
		rows.append(groups[gk])
	rows.sort_custom(
		func(a: Array, b: Array) -> bool:
			if a[0] != b[0]:
				return a[0] < b[0]
			if a[1] != b[1]:
				return a[1] < b[1]
			return a[3] < b[3]
	)
	var chunks: Array = []
	for r: Array in rows:
		chunks.append([r[0], r[1], r[2], r[3], (r[4] as PackedByteArray).hex_encode()])
	var sw: Array = []
	for s: Swath in _swaths:
		sw.append([s.wx, s.wz, s.radius, s.rank, s.count])
	return {"chunks": chunks, "swaths": sw}


## Liest ein Dictionary aus [method to_dict] (fehlerhafte Einträge werden übersprungen). Die
## Einzelbäume bleiben roh, bis [method resolve] sie mit Rang und Gewicht einträgt. Die Liste
## `trees` älterer Spielstände (v3, andere Welt) wird nicht übernommen.
static func from_dict(d: Variant) -> HandFelled:
	var h: HandFelled = HandFelled.new()
	if typeof(d) != TYPE_DICTIONARY:
		return h
	var dict: Dictionary = d
	var ch: Variant = dict.get("chunks", [])
	if typeof(ch) == TYPE_ARRAY:
		for e: Variant in ch as Array:
			var row: Array = _chunk_row(e)
			if not row.is_empty() and h._pending.size() < MAX_TREES:
				h._pending.append(row)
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


## Eine Bitset-Zeile [cx, cz, Revision, Rotation, Hex] prüfen; leer bei Fehlern.
static func _chunk_row(e: Variant) -> Array:
	if typeof(e) != TYPE_ARRAY or (e as Array).size() < 5:
		return []
	var a: Array = e
	var nums: PackedFloat64Array = numbers(a.slice(0, 4), 4)
	if nums.is_empty() or typeof(a[4]) != TYPE_STRING:
		return []
	var hex: String = a[4]
	if hex.length() != BITSET_BYTES * 2 or not hex.is_valid_hex_number(false):
		return []
	var lim: float = MAX_COORD / ForestCells.CHUNK_SIZE
	if absf(nums[0]) > lim or absf(nums[1]) > lim or nums[2] < 0.0 or nums[3] < 0.0:
		return []
	if nums[3] > MAX_ROTATION:
		return []
	return [int(nums[0]), int(nums[1]), int(minf(nums[2], 1.0e9)), int(nums[3]), hex.hex_decode()]


## Trägt die rohen Einträge aus dem Spielstand ein: Rang und Gewicht kommen aus
## [param cells] (Zelle, Seed, Klasse) und [param p_pass_trees] (Rotationen);
## [param weight_fn] bekommt den Baum und den absoluten Rang und liefert das Gewicht (Ä).
func resolve(cells: ForestCells, p_pass_trees: float, weight_fn: Callable) -> void:
	pass_trees = maxf(p_pass_trees, 0.0)
	var rows: Array[Array] = _pending
	_pending = []
	for e: Array in rows:
		var cx: int = e[0]
		var cz: int = e[1]
		var rev: int = e[2]
		var rot: int = e[3]
		var bits: PackedByteArray = e[4]
		var ch: Vector2i = Vector2i(cx, cz)
		_add_bits(ch, rot, bits, cells, weight_fn)
		_revisions[ch] = maxi(rev, revision(ch))


func _add_bits(
	ch: Vector2i, rot: int, bits: PackedByteArray, cells: ForestCells, weight_fn: Callable
) -> void:
	var rev: int = revision(ch)
	for idx: int in 256:
		if bits[idx >> 3] & (1 << (idx & 7)) == 0:
			continue
		var gx: int = ch.x * ForestCells.CHUNK_CELLS + (idx & 15)
		var gz: int = ch.y * ForestCells.CHUNK_CELLS + (idx >> 4)
		var t: ForestCells.TreeInfo = cells.tree_at(gx, gz)
		if t == null:
			continue
		var r: float = rot * pass_trees + t.rank - cells.start_trees
		var w: float = weight_fn.call(t, r)
		add_tree(t.key(), r, w)
	_revisions[ch] = rev


func _pending_bits() -> int:
	var n: int = 0
	for e: Array in _pending:
		var b: PackedByteArray = e[4]
		for v: int in b:
			var x: int = v
			while x != 0:
				n += x & 1
				x >>= 1
	return n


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

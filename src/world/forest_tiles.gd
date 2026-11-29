class_name ForestTiles
extends RefCounted
## Reine Logik (keine Nodes): eine Ebene von Baumgruppen-Kacheln („Waldstücke“, Plan 3.4 ab
## Stufe 3). Kacheln mit Kantenlänge [member tile_size] füllen einen Ring
## [member inner_radius]..[member outer_radius] um den Ursprung; jede steht für
## tile_size² · 0,07 Bäume. Mehrere Ebenen mit wachsender Kachelgröße schließen lückenlos
## aneinander an (Clipmap), siehe [ForestRenderer].
##
## Rang einer Kachel = Rodungsrang ihres Mittelpunkts im [ClearingPattern] (gefällte Bäume,
## ab denen sie gerodet ist). Pro Chunk (Sektor × Band) liegen die Kacheln nach Rang
## absteigend; sichtbar sind die ersten [method visible_count] Instanzen (Plan 1.4).

const JITTER: float = 0.22

var tile_size: float = 24.0
var inner_radius: float = 0.0
var outer_radius: float = 0.0
var sectors: int = 24
var bands: int = 3
var count: int = 0
var positions: PackedVector3Array = PackedVector3Array()
var yaws: PackedFloat32Array = PackedFloat32Array()
var sizes: PackedFloat32Array = PackedFloat32Array()
## Zufallswert je Kachel (Farbe, Variation).
var shades: PackedFloat32Array = PackedFloat32Array()
var ranks: PackedFloat64Array = PackedFloat64Array()
var chunk_of: PackedInt32Array = PackedInt32Array()
## Pro Chunk die Kachel-IDs, Rang absteigend (stehende vorne).
var chunk_tiles: Array[PackedInt32Array] = []
## Pro Chunk die Ränge aufsteigend (für die Zählung per Binärsuche).
var _ranks_asc: Array[PackedFloat64Array] = []


## Baut die Ebene. Kacheln außerhalb des Waldes (Umriss) entfallen.
func build(
	p_tile: float,
	p_inner: float,
	p_outer: float,
	pattern: ClearingPattern,
	rng_seed: int,
	p_sectors: int = 24,
	p_bands: int = 3
) -> void:
	tile_size = maxf(p_tile, 1.0)
	inner_radius = maxf(p_inner, 0.0)
	outer_radius = maxf(p_outer, inner_radius + tile_size)
	sectors = maxi(p_sectors, 1)
	bands = maxi(p_bands, 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	positions = PackedVector3Array()
	yaws = PackedFloat32Array()
	sizes = PackedFloat32Array()
	shades = PackedFloat32Array()
	ranks = PackedFloat64Array()
	chunk_of = PackedInt32Array()
	count = 0
	var n: int = ceili(outer_radius / tile_size)
	for gz: int in range(-n, n + 1):
		for gx: int in range(-n, n + 1):
			var j: Vector2 = Vector2(
				rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER)
			)
			var yaw: float = rng.randf() * TAU
			var sz: float = rng.randf_range(0.92, 1.12)
			var shade: float = rng.randf()
			var p: Vector2 = (Vector2(gx, gz) + j) * tile_size
			var r: float = p.length()
			if r < inner_radius + tile_size * 0.5 or r >= outer_radius:
				continue
			var rk: float = pattern.rank(p) if pattern != null else r
			if pattern != null and not pattern.is_forest_land(p):
				continue
			positions.append(Vector3(p.x, 0.0, p.y))
			yaws.append(yaw)
			sizes.append(sz)
			shades.append(shade)
			ranks.append(rk)
			chunk_of.append(chunk_index(p))
			count += 1
	chunk_tiles.clear()
	_ranks_asc.clear()
	var lists: Array[Array] = []
	for _c: int in chunk_count():
		lists.append([])
	for id: int in count:
		lists[chunk_of[id]].append(id)
	for c: int in chunk_count():
		var ids: Array = lists[c]
		ids.sort_custom(func(a: int, b: int) -> bool: return ranks[a] > ranks[b])
		var packed: PackedInt32Array = PackedInt32Array(ids)
		chunk_tiles.append(packed)
		var asc: PackedFloat64Array = PackedFloat64Array()
		for i: int in range(packed.size() - 1, -1, -1):
			asc.append(ranks[packed[i]])
		_ranks_asc.append(asc)


func chunk_count() -> int:
	return sectors * bands


## Chunk (Sektor × Band) eines Bodenpunkts.
func chunk_index(p: Vector2) -> int:
	var a: float = (atan2(p.y, p.x) + PI) / TAU
	var sector: int = clampi(floori(a * sectors), 0, sectors - 1)
	var span: float = log(outer_radius / maxf(inner_radius, 1e-3))
	var t: float = log(maxf(p.length(), 1e-3) / maxf(inner_radius, 1e-3)) / maxf(span, 1e-6)
	var band: int = clampi(floori(t * bands), 0, bands - 1)
	return band * sectors + sector


## Stehende Kacheln im Chunk bei [param felled_eff] (gefällt + Start-Lichtung): Rang ≥ Wert.
func visible_count(c: int, felled_eff: float) -> int:
	var asc: PackedFloat64Array = _ranks_asc[c]
	return asc.size() - asc.bsearch(felled_eff, true)


## Mittelpunkt der Kacheln eines Chunks (Ursprung des Chunk-Nodes).
func chunk_center(c: int) -> Vector3:
	var ids: PackedInt32Array = chunk_tiles[c]
	if ids.is_empty():
		return Vector3.ZERO
	var sum: Vector3 = Vector3.ZERO
	for id: int in ids:
		sum += positions[id]
	return sum / float(ids.size())


## AABB eines Chunks relativ zu [method chunk_center]; [param height] = Höhe der Kronen.
func chunk_aabb(c: int, height: float) -> AABB:
	var center: Vector3 = chunk_center(c)
	var ids: PackedInt32Array = chunk_tiles[c]
	if ids.is_empty():
		return AABB()
	var lo: Vector3 = Vector3(INF, 0.0, INF)
	var hi: Vector3 = Vector3(-INF, height, -INF)
	for id: int in ids:
		var p: Vector3 = positions[id] - center
		lo = Vector3(minf(lo.x, p.x), 0.0, minf(lo.z, p.z))
		hi = Vector3(maxf(hi.x, p.x), height, maxf(hi.z, p.z))
	var m: float = tile_size
	return AABB(lo - Vector3(m, 0.0, m), hi - lo + Vector3(2.0 * m, 0.0, 2.0 * m))


## Bäume, für die eine Kachel steht (reale Dichte).
func trees_per_tile() -> float:
	return tile_size * tile_size * ClearingPattern.DENSITY

class_name SpikeForestLayout
extends RefCounted
## Reine Logik (keine Nodes): Baumpositionen auf einem gejitterten Gitter,
## Rodungsrang (von der Mitte nach außen, unregelmäßige Kante), Chunk-Zuordnung
## und Gitter-Lookup fürs Picking. Baum-ID = gz * side + gx.

const MAX_TREES: int = 1 << 20
const JITTER: float = 0.35
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.3
## Obergrenze der Abtastschritte entlang eines Picking-Strahls.
const MAX_RAY_STEPS: int = 4096

var side: int = 0
var chunk_side: int = 0
var chunks_per_side: int = 0
var spacing: float = 2.0
var tree_count: int = 0
var positions: PackedVector3Array = PackedVector3Array()
var scales: PackedFloat32Array = PackedFloat32Array()
var yaws: PackedFloat32Array = PackedFloat32Array()
var tints: PackedColorArray = PackedColorArray()
## Rodungsrang pro Baum-ID: 0 wird zuerst gerodet.
var rank: PackedInt32Array = PackedInt32Array()
## Umkehrung von rank: tree_by_rank[r] = Baum-ID.
var tree_by_rank: PackedInt32Array = PackedInt32Array()
var chunk_of: PackedInt32Array = PackedInt32Array()
## Pro Chunk die Baum-IDs (ungeordnet).
var chunk_trees: Array[PackedInt32Array] = []


## Seitenlänge des Gitters für mindestens `trees` Bäume.
static func side_for(trees: int) -> int:
	return maxi(1, ceili(sqrt(float(trees))))


func build(p_side: int, p_chunk_side: int, p_spacing: float, rng_seed: int) -> void:
	assert(p_side * p_side <= MAX_TREES)
	side = p_side
	chunk_side = clampi(p_chunk_side, 1, p_side)
	chunks_per_side = ceili(side / float(chunk_side))
	spacing = p_spacing
	tree_count = side * side
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	positions.resize(tree_count)
	scales.resize(tree_count)
	yaws.resize(tree_count)
	tints.resize(tree_count)
	chunk_of.resize(tree_count)
	chunk_trees.clear()
	for _c: int in chunks_per_side * chunks_per_side:
		chunk_trees.append(PackedInt32Array())
	var keys: PackedInt64Array = PackedInt64Array()
	keys.resize(tree_count)
	var phase: float = rng.randf() * TAU
	for gz: int in side:
		for gx: int in side:
			var id: int = gz * side + gx
			var jitter: Vector3 = Vector3(
				rng.randf_range(-JITTER, JITTER), 0.0, rng.randf_range(-JITTER, JITTER)
			)
			var pos: Vector3 = cell_center(gx, gz) + jitter * spacing
			positions[id] = pos
			scales[id] = rng.randf_range(MIN_SCALE, MAX_SCALE)
			yaws[id] = rng.randf() * TAU
			var g: float = rng.randf_range(0.8, 1.15)
			tints[id] = Color(rng.randf_range(0.85, 1.05), g, rng.randf_range(0.8, 1.0))
			var c: int = chunk_index(gx, gz)
			chunk_of[id] = c
			chunk_trees[c].append(id)
			keys[id] = (_quantized_key(pos, phase, rng) << 20) | id
	keys.sort()
	rank.resize(tree_count)
	tree_by_rank.resize(tree_count)
	for r: int in tree_count:
		var id: int = keys[r] & (MAX_TREES - 1)
		rank[id] = r
		tree_by_rank[r] = id


## Weltposition der Gittermitte (ohne Jitter).
func cell_center(gx: int, gz: int) -> Vector3:
	var half: float = (side - 1) * 0.5
	return Vector3((gx - half) * spacing, 0.0, (gz - half) * spacing)


## Gitterzelle zu einer Weltposition (kann außerhalb liegen).
func cell_of(point: Vector3) -> Vector2i:
	var half: float = (side - 1) * 0.5
	return Vector2i(roundi(point.x / spacing + half), roundi(point.z / spacing + half))


func chunk_index(gx: int, gz: int) -> int:
	var cx: int = floori(gx / float(chunk_side))
	var cz: int = floori(gz / float(chunk_side))
	return cz * chunks_per_side + cx


func chunk_count() -> int:
	return chunks_per_side * chunks_per_side


## Mittelpunkt eines Chunks auf dem Boden (Ursprung des Chunk-Nodes).
func chunk_center(c: int) -> Vector3:
	var cx: int = c % chunks_per_side
	var cz: int = floori(c / float(chunks_per_side))
	var gx0: int = cx * chunk_side
	var gz0: int = cz * chunk_side
	var gx1: int = mini(gx0 + chunk_side, side) - 1
	var gz1: int = mini(gz0 + chunk_side, side) - 1
	return (cell_center(gx0, gz0) + cell_center(gx1, gz1)) * 0.5


## AABB eines Chunks relativ zu chunk_center (für custom_aabb).
func chunk_aabb(c: int, tree_radius: float, tree_height: float) -> AABB:
	var center: Vector3 = chunk_center(c)
	var lo: Vector3 = Vector3(INF, 0.0, INF)
	var hi: Vector3 = Vector3(-INF, 0.0, -INF)
	var max_scale: float = 0.0
	for id: int in chunk_trees[c]:
		var p: Vector3 = positions[id] - center
		lo = Vector3(minf(lo.x, p.x), 0.0, minf(lo.z, p.z))
		hi = Vector3(maxf(hi.x, p.x), 0.0, maxf(hi.z, p.z))
		max_scale = maxf(max_scale, scales[id])
	var r: float = tree_radius * max_scale
	lo -= Vector3(r, 0.0, r)
	hi += Vector3(r, tree_height * max_scale, r)
	return AABB(lo, hi - lo)


## Nächster Baum zu `point` (Bodenebene) innerhalb von `max_dist`, der laut
## `is_skipped(id) -> bool` nicht übersprungen wird. -1, wenn keiner passt.
## Durchsucht nur die 3x3 Nachbarzellen (Jitter < halbe Zelle).
func nearest_tree(point: Vector3, max_dist: float, is_skipped: Callable) -> int:
	var cell: Vector2i = cell_of(point)
	var best: int = -1
	var best_d2: float = max_dist * max_dist
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var gx: int = cell.x + dx
			var gz: int = cell.y + dz
			if gx < 0 or gz < 0 or gx >= side or gz >= side:
				continue
			var id: int = gz * side + gx
			var p: Vector3 = positions[id]
			var d2: float = Vector2(p.x - point.x, p.z - point.z).length_squared()
			if d2 <= best_d2 and not is_skipped.call(id):
				best = id
				best_d2 = d2
	return best


## Erster Baum, dessen Kronenkugel (Mittelpunkt positions[id] + (0, crown_y * s, 0),
## Radius crown_r * s, s = scales[id]) der Strahl trifft und der laut `is_skipped`
## nicht übersprungen wird. -1, wenn keiner. `dir` muss normiert sein.
## Tastet den Strahl zwischen Kronendach-Oberkante und Boden in halben Zellschritten
## ab und prüft je die 3x3 Nachbarzellen.
func ray_tree(
	from: Vector3, dir: Vector3, crown_y: float, crown_r: float, is_skipped: Callable
) -> int:
	if tree_count == 0 or dir.y >= -1e-6:
		return -1
	var top: float = (crown_y + crown_r) * MAX_SCALE
	var t0: float = maxf(0.0, (from.y - top) / -dir.y)
	var t1: float = from.y / -dir.y
	if t1 <= 0.0:
		return -1
	var horiz: float = Vector2(dir.x, dir.z).length() * (t1 - t0)
	var steps: int = mini(MAX_RAY_STEPS, ceili(horiz / (spacing * 0.5)) + 1)
	var best: int = -1
	var best_t: float = INF
	var tested: Dictionary = {}
	for i: int in steps + 1:
		var t: float = lerpf(t0, t1, float(i) / float(steps))
		var cell: Vector2i = cell_of(from + dir * t)
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var gx: int = cell.x + dx
				var gz: int = cell.y + dz
				if gx < 0 or gz < 0 or gx >= side or gz >= side:
					continue
				var id: int = gz * side + gx
				if tested.has(id):
					continue
				tested[id] = true
				var s: float = scales[id]
				var hit: float = _ray_sphere(
					from, dir, positions[id] + Vector3(0.0, crown_y * s, 0.0), crown_r * s
				)
				if hit >= 0.0 and hit < best_t and not is_skipped.call(id):
					best = id
					best_t = hit
		# Der früheste Treffer liegt vor allen später abgetasteten Zellen.
		if best >= 0 and t > best_t + crown_r * MAX_SCALE * 2.0:
			break
	return best


## Abstand entlang des Strahls bis zur Kugel, -1 bei keinem Treffer.
static func _ray_sphere(from: Vector3, dir: Vector3, center: Vector3, radius: float) -> float:
	var oc: Vector3 = from - center
	var b: float = oc.dot(dir)
	var c: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var root: float = sqrt(disc)
	var t: float = -b - root
	if t < 0.0:
		t = -b + root
	return t if t >= 0.0 else -1.0


## Sortierschlüssel: Abstand zur Mitte, Kante durch Winkel-Wellen und Rauschen
## unregelmäßig. Ganzzahlig (mm), damit PackedInt64Array.sort() reicht.
func _quantized_key(pos: Vector3, phase: float, rng: RandomNumberGenerator) -> int:
	var dist: float = Vector2(pos.x, pos.z).length()
	var angle: float = atan2(pos.z, pos.x)
	var wobble: float = 1.0 + 0.18 * sin(3.0 * angle + phase) + 0.08 * sin(7.0 * angle)
	var key: float = dist / wobble + rng.randf_range(0.0, 1.5) * spacing
	return int(key * 1000.0)

class_name ForestLayout
extends RefCounted
## Reine Logik (keine Nodes): Baumpositionen des Ego-Waldes in Lebensgröße, Rodungsrang
## und Gitter-Lookup fürs Picking (Plan 3.4). Übernommen aus dem Spike (M0.5) und für die
## Ego-Sicht neu geschrieben:
## - Bäume stehen auf einem gejitterten Gitter mit realer Dichte (Plan 1.3: ~70.000 Bäume
##   pro km², also ~3,8 m Abstand), nur innerhalb eines Kreises um den Spieler und außerhalb
##   der Start-Lichtung (die Lichtung zählt nicht als gefällt).
## - Rodungsrang: von der Lichtung nach außen, die Kante durch Winkel-Wellen und Rauschen
##   unregelmäßig. Rang 0 fällt zuerst. Mit einem [ClearingPattern] (M3) sortiert der Rang
##   nach dessen wirksamem Radius: Einzelbäume, Kacheln und Boden folgen demselben Muster
##   (Fischgräte), und die Start-Lichtung ist das Muster bei [code]p_clearing[/code] Metern.
## - Je Baum eine Baumart ([member variants], gewichtet) und eine Streckung in der Höhe
##   ([member stretches]); Picking und AABB rechnen mit der gestreckten Höhe.
## - Chunks (quadratische Gitterblöcke) für MultiMesh-Instanzen mit eigener AABB.
## - Picking: Strahl gegen Kronenkugeln UND Stämme (in Augenhöhe trifft ein waagerechter
##   Strahl nie den Boden), Rückfall auf den nächsten Baum an einem Bodenpunkt.

## Baumabstand bei realer Dichte: sqrt(1e6 / 70.000) m.
const REAL_SPACING: float = 3.78
const JITTER: float = 0.33
const MIN_SCALE: float = 0.8
const MAX_SCALE: float = 1.3
## Maße eines Baums bei Skalierung 1 und Streckung 1 (Meter); die Modelle der Asset-Schicht
## sind auf 12 m Höhe normiert ([AssetMeshes]). Die Höhe skaliert zusätzlich mit der
## Streckung.
const TREE_HEIGHT: float = 12.0
const TRUNK_HEIGHT: float = 6.0
const TRUNK_RADIUS: float = 0.42
const CROWN_CENTER_Y: float = 8.6
const CROWN_RADIUS: float = 2.6
const CROWN_HALF_HEIGHT: float = 3.2
## Größte Streckung (für AABB und Picking-Grenze).
const MAX_STRETCH: float = 2.0
## Obergrenze der Abtastschritte entlang eines Picking-Strahls.
const MAX_RAY_STEPS: int = 4096

var spacing: float = REAL_SPACING
var radius_max: float = 0.0
var clearing_radius: float = 0.0
var side: int = 0
var chunk_side: int = 16
var chunks_per_side: int = 0
var tree_count: int = 0
var positions: PackedVector3Array = PackedVector3Array()
var scales: PackedFloat32Array = PackedFloat32Array()
var yaws: PackedFloat32Array = PackedFloat32Array()
var tints: PackedColorArray = PackedColorArray()
## Streckung der Höhe je Baum (1 = Normalmaß).
var stretches: PackedFloat32Array = PackedFloat32Array()
## Baumart je Baum (Index in die Gewichtsliste aus [method build]).
var variants: PackedInt32Array = PackedInt32Array()
var variant_count: int = 1
## Wirksamer Radius des Rodungsmusters je Baum (ohne Muster: Bodenabstand).
var effective: PackedFloat32Array = PackedFloat32Array()
## Abstand zur Mitte (Boden), je Baum.
var distances: PackedFloat32Array = PackedFloat32Array()
## Ursprünglicher Rodungsrang je Baum-ID (0 fällt zuerst).
var rank: PackedInt32Array = PackedInt32Array()
## Umkehrung von rank: tree_by_rank[r] = Baum-ID.
var tree_by_rank: PackedInt32Array = PackedInt32Array()
var chunk_of: PackedInt32Array = PackedInt32Array()
## Pro Chunk die Baum-IDs.
var chunk_trees: Array[PackedInt32Array] = []
## Gitterzelle -> Baum-ID oder -1 (Zelle leer: außerhalb des Kreises oder Lichtung).
var cell_tree: PackedInt32Array = PackedInt32Array()
## edge_distance[r] = kleinster Bodenabstand aller Bäume mit Rang >= r (Lauf-Grenze).
var _edge_distance: PackedFloat32Array = PackedFloat32Array()


## Ergebnis eines Picking-Strahls.
class Hit:
	extends RefCounted
	## Baum-ID oder -1.
	var tree: int = -1
	## Abstand entlang des Strahls.
	var distance: float = INF
	var point: Vector3 = Vector3.ZERO


## Baut den Wald: Kreis mit Radius [param p_radius] um den Ursprung, baumfreie Lichtung mit
## [param p_clearing] Radius. Deterministisch für denselben [param rng_seed].
## [param pattern]: optionales Rodungsmuster (M3). [param variant_specs]: je Baumart
## (Gewicht, Streckung min, Streckung max); leer = eine Art mit Streckung 1.
func build(
	p_radius: float,
	p_clearing: float,
	rng_seed: int,
	p_spacing: float = REAL_SPACING,
	p_chunk_side: int = 16,
	pattern: ClearingPattern = null,
	variant_specs: Array[Vector3] = []
) -> void:
	radius_max = maxf(p_radius, p_spacing)
	clearing_radius = clampf(p_clearing, 0.0, radius_max * 0.5)
	spacing = maxf(p_spacing, 0.5)
	side = ceili(2.0 * radius_max / spacing) + 1
	chunk_side = clampi(p_chunk_side, 1, side)
	chunks_per_side = ceili(side / float(chunk_side))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	_reset_arrays()
	var specs: Array[Vector3] = variant_specs.duplicate()
	if specs.is_empty():
		specs.append(Vector3(1.0, 1.0, 1.0))
	variant_count = specs.size()
	var weights: PackedFloat32Array = PackedFloat32Array()
	for v: Vector3 in specs:
		weights.append(v.x)
	# Start-Lichtung: Mit Muster ist sie die Rodung bei so vielen Bäumen, wie auf der
	# Kreisfläche mit p_clearing Metern Radius stünden.
	var start_rho: float = clearing_radius
	if pattern != null:
		start_rho = pattern.clear_radius(start_trees(clearing_radius))
	var keys: PackedInt64Array = PackedInt64Array()
	var phase: float = rng.randf() * TAU
	for gz: int in side:
		for gx: int in side:
			var jitter: Vector3 = Vector3(
				rng.randf_range(-JITTER, JITTER), 0.0, rng.randf_range(-JITTER, JITTER)
			)
			var pos: Vector3 = cell_center(gx, gz) + jitter * spacing
			var s: float = rng.randf_range(MIN_SCALE, MAX_SCALE)
			var yaw: float = rng.randf() * TAU
			var g: float = rng.randf_range(0.8, 1.15)
			var tint: Color = Color(rng.randf_range(0.85, 1.05), g, rng.randf_range(0.8, 1.0))
			var noise: float = rng.randf_range(0.0, 1.5)
			var vpick: float = rng.randf()
			var spick: float = rng.randf()
			var dist: float = Vector2(pos.x, pos.z).length()
			var eff: float = dist
			if pattern != null:
				eff = pattern.effective_radius(Vector2(pos.x, pos.z))
			# Außerhalb des Amazonas-Umrisses (eff = INF) steht nie Wald (wie ForestTiles).
			if dist > radius_max or eff < start_rho or is_inf(eff):
				continue
			var variant: int = AssetMap.pick_weighted(weights, vpick)
			var spec: Vector3 = specs[variant]
			var id: int = tree_count
			tree_count += 1
			positions.append(pos)
			scales.append(s)
			yaws.append(yaw)
			tints.append(tint)
			stretches.append(clampf(lerpf(spec.y, spec.z, spick), 0.1, MAX_STRETCH))
			variants.append(variant)
			effective.append(eff)
			distances.append(dist)
			var c: int = chunk_index(gx, gz)
			chunk_of.append(c)
			chunk_trees[c].append(id)
			cell_tree[gz * side + gx] = id
			var key: int = _quantized_key(pos, dist, phase, noise)
			if pattern != null:
				key = int(eff * 1000.0)
			keys.append((key << 22) | id)
	keys.sort()
	rank.resize(tree_count)
	tree_by_rank.resize(tree_count)
	for r: int in tree_count:
		var id: int = keys[r] & ((1 << 22) - 1)
		rank[id] = r
		tree_by_rank[r] = id
	_edge_distance.resize(tree_count + 1)
	_edge_distance[tree_count] = INF
	for r: int in range(tree_count - 1, -1, -1):
		_edge_distance[r] = minf(_edge_distance[r + 1], distances[tree_by_rank[r]])


## Bäume auf einer Kreisfläche mit [param radius] Metern bei realer Dichte.
static func start_trees(radius: float) -> float:
	return ClearingPattern.DENSITY * PI * radius * radius


## Höhenfaktor (Skalierung × Streckung) eines Baums.
func height_scale(id: int) -> float:
	return scales[id] * stretches[id]


## Weltposition der Gittermitte (ohne Jitter).
func cell_center(gx: int, gz: int) -> Vector3:
	var half: float = (side - 1) * 0.5
	return Vector3((gx - half) * spacing, 0.0, (gz - half) * spacing)


## Gitterzelle zu einer Weltposition (kann außerhalb liegen).
func cell_of(point: Vector3) -> Vector2i:
	var half: float = (side - 1) * 0.5
	return Vector2i(roundi(point.x / spacing + half), roundi(point.z / spacing + half))


func chunk_index(gx: int, gz: int) -> int:
	return floori(gz / float(chunk_side)) * chunks_per_side + floori(gx / float(chunk_side))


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


## AABB eines Chunks relativ zu [method chunk_center] (für custom_aabb).
func chunk_aabb(c: int) -> AABB:
	var center: Vector3 = chunk_center(c)
	var lo: Vector3 = Vector3(INF, 0.0, INF)
	var hi: Vector3 = Vector3(-INF, 0.0, -INF)
	for id: int in chunk_trees[c]:
		var p: Vector3 = positions[id] - center
		lo = Vector3(minf(lo.x, p.x), 0.0, minf(lo.z, p.z))
		hi = Vector3(maxf(hi.x, p.x), 0.0, maxf(hi.z, p.z))
	if lo.x > hi.x:
		return AABB()
	var r: float = CROWN_RADIUS * MAX_SCALE
	lo -= Vector3(r, 0.0, r)
	hi += Vector3(r, (CROWN_CENTER_Y + CROWN_HALF_HEIGHT) * MAX_SCALE * MAX_STRETCH, r)
	return AABB(lo, hi - lo)


## Freier Radius um die Mitte, wenn die ersten [param felled] Ränge gefällt sind (nach dem
## ursprünglichen Rang; einzeln vorgezogene Bäume bleiben unberücksichtigt).
func edge_distance(felled: int) -> float:
	if tree_count == 0:
		return clearing_radius
	return _edge_distance[clampi(felled, 0, tree_count)]


## Geschätzter Radius der Lichtung bei [param felled] gefällten Bäumen (reale Dichte), auch
## jenseits der gerenderten Bäume. Für den Fern-Ring am Horizont.
func clearing_radius_for(felled: float) -> float:
	var f: float = felled if felled > 0.0 and is_finite(felled) else 0.0
	return sqrt(clearing_radius * clearing_radius + f * spacing * spacing / PI)


## Nächster Baum zu [param point] (Bodenebene) innerhalb von [param max_dist], für den
## [param is_standing] true liefert. -1, wenn keiner passt.
func nearest_tree(point: Vector3, max_dist: float, is_standing: Callable) -> int:
	var cell: Vector2i = cell_of(point)
	var reach: int = ceili(max_dist / spacing) + 1
	var best: int = -1
	var best_d2: float = max_dist * max_dist
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var id: int = _tree_at(cell.x + dx, cell.y + dz)
			if id < 0:
				continue
			var p: Vector3 = positions[id]
			var d2: float = Vector2(p.x - point.x, p.z - point.z).length_squared()
			if d2 <= best_d2 and is_standing.call(id):
				best = id
				best_d2 = d2
	return best


## Erster stehender Baum entlang des Strahls (Krone oder Stamm) bis [param max_dist].
## [param dir] muss normiert sein. Tastet die Bodenprojektion des Strahls in halben
## Zellschritten ab und prüft je die 3x3 Nachbarzellen.
func ray_tree(from: Vector3, dir: Vector3, max_dist: float, is_standing: Callable) -> Hit:
	var hit: Hit = Hit.new()
	if tree_count == 0 or max_dist <= 0.0:
		return hit
	var t_end: float = max_dist
	if dir.y < -1e-6:
		t_end = minf(t_end, from.y / -dir.y)
	var top: float = (CROWN_CENTER_Y + CROWN_HALF_HEIGHT) * MAX_SCALE * MAX_STRETCH
	if dir.y > 1e-6:
		# Über das Kronendach hinaus kann nichts mehr getroffen werden.
		t_end = minf(t_end, maxf(top - from.y, 0.0) / dir.y)
	var horiz: float = Vector2(dir.x, dir.z).length()
	var steps: int = clampi(ceili(horiz * t_end / (spacing * 0.5)), 1, MAX_RAY_STEPS)
	var margin: float = CROWN_RADIUS * MAX_SCALE * 2.0
	var tested: Dictionary[int, bool] = {}
	for i: int in steps + 1:
		var t: float = t_end * float(i) / float(steps)
		var cell: Vector2i = cell_of(from + dir * t)
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var id: int = _tree_at(cell.x + dx, cell.y + dz)
				if id < 0 or tested.has(id):
					continue
				tested[id] = true
				var d: float = tree_hit_distance(id, from, dir)
				if d >= 0.0 and d < hit.distance and d <= max_dist and is_standing.call(id):
					hit.tree = id
					hit.distance = d
		# Der früheste Treffer liegt vor allen später abgetasteten Zellen.
		if hit.tree >= 0 and horiz * t > horiz * hit.distance + margin:
			break
	if hit.tree >= 0:
		hit.point = from + dir * hit.distance
	return hit


## Abstand entlang des Strahls bis zur Krone (Ellipsoid) oder zum Stamm (Zylinder) des
## Baums [param id]; -1 ohne Treffer.
func tree_hit_distance(id: int, from: Vector3, dir: Vector3) -> float:
	var s: float = scales[id]
	var h: float = height_scale(id)
	var base: Vector3 = positions[id]
	var best: float = -1.0
	# Krone: Ellipsoid -> in eine Einheitskugel skalieren.
	var radii: Vector3 = Vector3(CROWN_RADIUS * s, CROWN_HALF_HEIGHT * h, CROWN_RADIUS * s)
	var center: Vector3 = base + Vector3(0.0, CROWN_CENTER_Y * h, 0.0)
	var t_crown: float = _ray_ellipsoid(from, dir, center, radii)
	if t_crown >= 0.0:
		best = t_crown
	var t_trunk: float = _ray_cylinder(from, dir, base, TRUNK_RADIUS * s, TRUNK_HEIGHT * h)
	if t_trunk >= 0.0 and (best < 0.0 or t_trunk < best):
		best = t_trunk
	return best


## Spitze der Krone (für schwebende Zahlen).
func crown_top(id: int) -> Vector3:
	return (
		positions[id] + Vector3(0.0, (CROWN_CENTER_Y + CROWN_HALF_HEIGHT) * height_scale(id), 0.0)
	)


func _tree_at(gx: int, gz: int) -> int:
	if gx < 0 or gz < 0 or gx >= side or gz >= side:
		return -1
	return cell_tree[gz * side + gx]


func _reset_arrays() -> void:
	tree_count = 0
	positions = PackedVector3Array()
	scales = PackedFloat32Array()
	yaws = PackedFloat32Array()
	tints = PackedColorArray()
	stretches = PackedFloat32Array()
	variants = PackedInt32Array()
	effective = PackedFloat32Array()
	distances = PackedFloat32Array()
	chunk_of = PackedInt32Array()
	chunk_trees.clear()
	for _c: int in chunk_count():
		chunk_trees.append(PackedInt32Array())
	cell_tree = PackedInt32Array()
	cell_tree.resize(side * side)
	cell_tree.fill(-1)


## Sortierschlüssel: Abstand zur Mitte, Kante durch Winkel-Wellen und Rauschen
## unregelmäßig. Ganzzahlig (mm), damit PackedInt64Array.sort() reicht.
func _quantized_key(pos: Vector3, dist: float, phase: float, noise: float) -> int:
	var angle: float = atan2(pos.z, pos.x)
	var wobble: float = 1.0 + 0.16 * sin(3.0 * angle + phase) + 0.07 * sin(7.0 * angle)
	var key: float = dist / wobble + noise * spacing
	return int(key * 1000.0)


static func _ray_ellipsoid(from: Vector3, dir: Vector3, center: Vector3, radii: Vector3) -> float:
	var o: Vector3 = (from - center) / radii
	var d: Vector3 = dir / radii
	var a: float = d.dot(d)
	var b: float = o.dot(d)
	var c: float = o.dot(o) - 1.0
	var disc: float = b * b - a * c
	if disc < 0.0 or a <= 0.0:
		return -1.0
	var root: float = sqrt(disc)
	var t: float = (-b - root) / a
	if t < 0.0:
		t = (-b + root) / a
	return t if t >= 0.0 else -1.0


## Senkrechter Zylinder (Mittelpunkt der Grundfläche [param base]).
static func _ray_cylinder(
	from: Vector3, dir: Vector3, base: Vector3, radius: float, height: float
) -> float:
	var ox: float = from.x - base.x
	var oz: float = from.z - base.z
	var a: float = dir.x * dir.x + dir.z * dir.z
	if a < 1e-12:
		return -1.0
	var b: float = ox * dir.x + oz * dir.z
	var c: float = ox * ox + oz * oz - radius * radius
	var disc: float = b * b - a * c
	if disc < 0.0:
		return -1.0
	var t: float = (-b - sqrt(disc)) / a
	if t < 0.0:
		return -1.0
	var y: float = from.y + dir.y * t - base.y
	return t if y >= 0.0 and y <= height else -1.0

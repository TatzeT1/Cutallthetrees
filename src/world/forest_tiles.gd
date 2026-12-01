class_name ForestTiles
extends RefCounted
## Reine Logik (keine Nodes): eine Ebene von Baumgruppen-Kacheln („Waldstücke“, Plan 3.4).
## Seit M5.5 Teil 1 (Konzept 1.3) ein weltweites Kachelgitter mit Kantenlänge
## [member tile_size], gebündelt in quadratische Blöcke aus [constant BLOCK_TILES]² Kacheln,
## die der [ForestRenderer] um die Kamera lädt (statt Sektor × Band um den Ursprung). Jede
## Kachel steht für tile_size² · 0,07 Bäume.
##
## Lage, Drehung, Größe und Tönung einer Kachel kommen aus einem Hash ihrer Gitterzelle;
## Rang = Rodungsrang ihres Mittelpunkts im [ClearingPattern]. Je Block liegen die Kacheln
## nach Rang absteigend (stehende vorne, Plan 1.4). Weltkoordinaten sind `float` (64 bit).
## Seit M5.5 Teil 2 sitzt jede Kachel auf der Geländehöhe ihres Mittelpunkts ([Terrain]); wo
## sie Wasser, einen Flussarm, eine Steilwand oder Fels über der Baumgrenze überdecken würde,
## entfällt sie (nur optisch, [method footprint_ok]).

const JITTER: float = 0.22
const BLOCK_TILES: int = 16

var tile_size: float = 24.0
var pattern: ClearingPattern = null
var seed_value: int = 0
var terrain: Terrain = null


## Inhalt eines Blocks. Positionen relativ zur Block-Mitte.
class Block:
	extends RefCounted
	var key: Vector2i = Vector2i.ZERO
	var count: int = 0
	var local: PackedVector3Array = PackedVector3Array()
	var yaws: PackedFloat32Array = PackedFloat32Array()
	var sizes: PackedFloat32Array = PackedFloat32Array()
	var shades: PackedFloat32Array = PackedFloat32Array()
	## Absteigend.
	var ranks: PackedFloat64Array = PackedFloat64Array()
	## Höhenbereich der Kachel-Mittelpunkte (m).
	var y_min: float = 0.0
	var y_max: float = 0.0

	## Stehende Kacheln bei [param felled_eff] (gefällt + Start-Lichtung): Rang ≥ Wert.
	func visible_count(felled_eff: float) -> int:
		return ForestCells.ChunkData._count_at_least(ranks, felled_eff)


func _init(
	p_tile: float = 24.0,
	p_pattern: ClearingPattern = null,
	p_seed: int = 0,
	p_terrain: Terrain = null
) -> void:
	tile_size = maxf(p_tile, 1.0)
	pattern = p_pattern
	seed_value = p_seed
	terrain = p_terrain


func block_size() -> float:
	return tile_size * BLOCK_TILES


## Weltkoordinate der Block-Mitte.
func block_center_x(key: Vector2i) -> float:
	return (key.x + 0.5) * block_size()


func block_center_z(key: Vector2i) -> float:
	return (key.y + 0.5) * block_size()


## Inhalt des Blocks [param key] (rein, deterministisch). Kacheln außerhalb des Waldes
## (Umriss) entfallen.
func block_data(key: Vector2i) -> Block:
	var blk: Block = Block.new()
	blk.key = key
	var cx: float = block_center_x(key)
	var cz: float = block_center_z(key)
	var rows: Array[PackedFloat64Array] = []
	for tz: int in range(key.y * BLOCK_TILES, (key.y + 1) * BLOCK_TILES):
		for tx: int in range(key.x * BLOCK_TILES, (key.x + 1) * BLOCK_TILES):
			var h: int = ForestCells.hash32(tx * 0x27D4EB2D ^ ForestCells.hash32(tz + seed_value))
			var px: float = (tx + 0.5 + (ForestCells._u(h, 1) * 2.0 - 1.0) * JITTER) * tile_size
			var pz: float = (tz + 0.5 + (ForestCells._u(h, 2) * 2.0 - 1.0) * JITTER) * tile_size
			var rk: float = sqrt(px * px + pz * pz)
			if pattern != null:
				var p: Vector2 = Vector2(px, pz)
				if not pattern.is_forest_land(p):
					continue
				rk = pattern.rank(p)
			var py: float = 0.0
			if terrain != null:
				var ts: Vector2 = terrain.sample(px, pz)
				if not footprint_ok(px, pz, ts):
					continue
				py = ts.x
			(
				rows
				. append(
					PackedFloat64Array(
						[
							rk,
							px - cx,
							pz - cz,
							ForestCells._u(h, 3) * TAU,
							lerpf(0.92, 1.12, ForestCells._u(h, 4)),
							ForestCells._u(h, 5),
							py,
						]
					)
				)
			)
	rows.sort_custom(
		func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
			return a[0] > b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else a[2] < b[2])
	)
	blk.count = rows.size()
	blk.y_min = INF
	blk.y_max = -INF
	for r: PackedFloat64Array in rows:
		blk.ranks.append(r[0])
		blk.local.append(Vector3(r[1], r[6], r[2]))
		blk.y_min = minf(blk.y_min, r[6])
		blk.y_max = maxf(blk.y_max, r[6])
		blk.yaws.append(r[3])
		blk.sizes.append(r[4])
		blk.shades.append(r[5])
	if blk.count == 0:
		blk.y_min = 0.0
		blk.y_max = 0.0
	return blk


## true, wenn die Kachel um (px, pz) weder Wasser noch Steilwand, Fluss oder Fels über der
## Baumgrenze überdeckt (Mitte und vier Ecken bei 45 % der Kante; Nachtrag 6.1b: Flüsse und Seen
## bleiben im Wald sichtbar, statt unter Kronendach-Kacheln zu verschwinden).
func footprint_ok(px: float, pz: float, center: Vector2) -> bool:
	if not terrain.tree_allowed(px, pz, center):
		return false
	if terrain.river_distance(px, pz) < tile_size * 0.55:
		return false
	# Bach, Wasserfall und Becken am Tafelberg bleiben sichtbar (Paket Q, H5).
	if Waterfalls.blocks(terrain, px, pz, tile_size * 0.5):
		return false
	var e: float = tile_size * 0.45
	var h0: float = terrain.height(px, pz)
	# Ecken und Kantenmitten: kein Wasser, keine Steilwand; und das Gelände fällt zu keinem Punkt
	# steiler als ~45° ab (sonst hinge die Kachel an einer Tafelberg-Kante in der Luft).
	for c: Vector2 in [
		Vector2(e, e),
		Vector2(-e, e),
		Vector2(e, -e),
		Vector2(-e, -e),
		Vector2(e, 0.0),
		Vector2(-e, 0.0),
		Vector2(0.0, e),
		Vector2(0.0, -e),
	]:
		var qx: float = px + c.x
		var qz: float = pz + c.y
		if not terrain.tree_allowed(qx, qz, terrain.sample(qx, qz)):
			return false
		if absf(terrain.height(qx, qz) - h0) > c.length() * 0.9:
			return false
	return true


## Bäume, für die eine Kachel steht (reale Dichte).
func trees_per_tile() -> float:
	return tile_size * tile_size * ClearingPattern.DENSITY

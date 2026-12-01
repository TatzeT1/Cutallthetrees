class_name ForestTileFilter
extends RefCounted
## Auswahl und Puffer der Baumgruppen-Kacheln eines Blocks im Ring einer Ebene (aus dem
## [ForestRenderer] ausgelagert, Perf-Runde): reine Daten, läuft im Worker-Thread; der
## Hauptthread übernimmt nur das fertige [ForestTileFilter.Result].


## Parameter eines Filterlaufs (Werte der Ebene und der Kamera zum Zeitpunkt des Starts).
class Params:
	extends RefCounted
	var cam: Vector2 = Vector2.ZERO
	var inner: float = 0.0
	var outer: float = 0.0
	var near_end: float = 0.0
	var far_end: float = 0.0
	var t: float = 0.0
	var hy: float = 0.0
	var bx: float = 0.0
	var bz: float = 0.0
	var tints: Array[Color] = []


## Ergebnis eines Filterlaufs.
class Result:
	extends RefCounted
	var cam: Vector2 = Vector2.ZERO
	var near_ids: PackedInt32Array = PackedInt32Array()
	var far_ids: PackedInt32Array = PackedInt32Array()
	var near_buf: PackedFloat32Array = PackedFloat32Array()
	var far_buf: PackedFloat32Array = PackedFloat32Array()
	var near_ranks: PackedFloat64Array = PackedFloat64Array()
	var far_ranks: PackedFloat64Array = PackedFloat64Array()
	var total: int = 0


## Läuft im Worker-Thread.
static func task(par: Params, blk: ForestTiles.Block, holder: Array) -> void:
	holder.append(compute(par, blk))


## Wählt die Kacheln des Blocks im Ring und schreibt ihre Puffer (reine Daten, thread-fähig).
static func compute(par: Params, blk: ForestTiles.Block) -> Result:
	var res: Result = Result.new()
	res.cam = par.cam
	res.total = blk.count
	for i: int in blk.count:
		var dx: float = par.bx + blk.local[i].x - par.cam.x
		var dz: float = par.bz + blk.local[i].z - par.cam.y
		var d: float = sqrt(dx * dx + dz * dz)
		if d < par.inner or d >= par.outer:
			continue
		if d < par.near_end:
			res.near_ids.append(i)
		elif d < par.far_end:
			res.far_ids.append(i)
	var nb: Array = buffer(blk, res.near_ids, par)
	res.near_buf = nb[0]
	res.near_ranks = nb[1]
	var fb: Array = buffer(blk, res.far_ids, par)
	res.far_buf = fb[0]
	res.far_ranks = fb[1]
	return res


## Puffer der Kacheln [param ids] des Blocks und ihre Ränge (absteigend) als [Puffer, Ränge].
static func buffer(blk: ForestTiles.Block, ids: PackedInt32Array, par: Params) -> Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * ForestRenderer.FLOATS_T)
	var ranks: PackedFloat64Array = PackedFloat64Array()
	var o: int = 0
	for i: int in ids:
		var sz: float = par.t * blk.sizes[i]
		var b: Basis = Basis(Vector3.UP, blk.yaws[i]).scaled(Vector3(sz, par.hy * blk.sizes[i], sz))
		var shade: float = blk.shades[i]
		var tint: Color = Color(1.0, 1.0, 1.0).lerp(
			par.tints[int(shade * 61.0) % par.tints.size()].lightened(0.35), 0.45
		)
		tint = tint * (0.86 + 0.24 * fposmod(shade * 7.31, 1.0))
		ForestRenderer.put(buf, o, b, blk.local[i], tint)
		buf[o + 19] = FallWave.instance_value(ranks.size())
		ranks.append(blk.ranks[i])
		o += ForestRenderer.FLOATS_T
	return [buf, ranks]

class_name ForestChunkBuilder
extends RefCounted
## Baut die Daten und Instanz-Puffer eines Einzelbaum-Chunks für den [ForestStreamer]
## (M5.5 Teil 1). Threadfähig: nur reine Daten ([ForestCells], Farben), keine Nodes – läuft im
## [WorkerThreadPool]. Puffer im Godot-MultiMesh-Format ([method ForestRenderer.put]).

const FLOATS_T: int = 20
## Jeder n-te Baum liegt nach dem Fällen als Stamm neben seinem Stumpf.
const LOG_EVERY: int = 9
## So tief (m) sitzen Steine im Boden.
const ROCK_SINK: float = 0.08

var cells: ForestCells
var leaf_tints: PackedColorArray
var bloom_tints: PackedColorArray
var variant_bloom: Array[bool] = []
var plant: Color = Color.WHITE
var stump_kinds: int = 1
## Stein-Arten (0 = Felsbrocken, 1 = Stein; M5.5 Teil 2).
var rock_kinds: int = 0
## Nachwuchs (M5.5b Teil 3): Streckung des Plantagen-Modells bei vollem Wuchs.
var plant_stretch: float = 0.8
## Nachwuchs nur ab diesem Rang (absolut; Betriebsgelände, [member Concession.keep]); INF = keiner.
var plant_keep: float = INF
## Hand-gefällte Stümpfe dieses Chunks: Index -> Fällzeit (s Spielzeit), für die Verrottung im
## Stumpf-Shader (B5); alle übrigen tragen ihren Rang.
var hand_born: Dictionary[int, float] = {}


## Fertig gebauter Chunk (aus dem Worker-Thread).
class Built:
	extends RefCounted
	var data: ForestCells.ChunkData
	## Je Baumart die Indizes in data (Rang absteigend).
	var groups: Array[PackedInt32Array] = []
	var mid_bufs: Array[PackedFloat32Array] = []
	## Fern-Modell je Baumart (M5.5b; gleicher Inhalt wie mid_bufs, eigenes Modell).
	var far_bufs: Array[PackedFloat32Array] = []
	## Je Stumpf-Art die Indizes (Rang aufsteigend) und Puffer.
	var stump_groups: Array[PackedInt32Array] = []
	var stump_bufs: Array[PackedFloat32Array] = []
	var log_ids: PackedInt32Array = PackedInt32Array()
	var log_buf: PackedFloat32Array = PackedFloat32Array()
	## Je Unterholz-Art: Puffer und Ränge (absteigend).
	var under_bufs: Array[PackedFloat32Array] = []
	var under_ranks: Array[PackedFloat64Array] = []
	## Je Stein-Art ein Puffer (unabhängig vom Rang).
	var rock_bufs: Array[PackedFloat32Array] = []
	## Nachwuchs: alle Bäume nach Rang aufsteigend (Indizes, Puffer mit Rang in Custom.a).
	var plant_ids: PackedInt32Array = PackedInt32Array()
	var plant_buf: PackedFloat32Array = PackedFloat32Array()


func build(key: Vector2i) -> Built:
	var b: Built = Built.new()
	var d: ForestCells.ChunkData = cells.chunk_data(key)
	b.data = d
	for _v: int in cells.variant_count:
		b.groups.append(PackedInt32Array())
	for i: int in d.count:
		b.groups[d.variants[i]].append(i)
	for v: int in cells.variant_count:
		b.mid_bufs.append(tree_buffer(d, b.groups[v]))
		b.far_bufs.append(b.mid_bufs[v])
	var asc: PackedInt32Array = PackedInt32Array()
	for i: int in range(d.count - 1, -1, -1):
		asc.append(i)
	split_stumps(b, d, asc)
	for i: int in asc:
		if d.ranks[i] >= plant_keep:
			b.plant_ids.append(i)
	b.plant_buf = plant_buffer(d, b.plant_ids)
	for k: int in cells.under_kinds:
		var ids: PackedInt32Array = PackedInt32Array()
		var ranks: PackedFloat64Array = PackedFloat64Array()
		for i: int in d.under_count:
			if d.under_kinds[i] == k:
				ids.append(i)
				ranks.append(d.under_ranks[i])
		b.under_bufs.append(under_buffer(d, ids))
		b.under_ranks.append(ranks)
	for k: int in rock_kinds:
		var rids: PackedInt32Array = PackedInt32Array()
		for i: int in d.rock_count:
			if d.rock_kinds[i] == k:
				rids.append(i)
		b.rock_bufs.append(rock_buffer(d, rids))
	return b


## Steine: leicht eingesunken, damit sie am Hang nicht kippelig wirken.
func rock_buffer(d: ForestCells.ChunkData, ids: PackedInt32Array) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	for i: int in ids:
		var s: float = d.rock_scales[i]
		var basis: Basis = Basis(Vector3.UP, d.rock_yaws[i]).scaled(Vector3(s, s, s))
		var p: Vector3 = d.rock_local[i] - Vector3(0.0, ROCK_SINK, 0.0)
		ForestRenderer.put(buf, o, basis, p, Color.WHITE)
		o += FLOATS_T
	return buf


## Stümpfe je Art und liegende Stämme in der Reihenfolge [param order] (gefällte vorne).
func split_stumps(b: Built, d: ForestCells.ChunkData, order: PackedInt32Array) -> void:
	b.stump_groups.clear()
	b.stump_bufs.clear()
	for _k: int in stump_kinds:
		b.stump_groups.append(PackedInt32Array())
	b.log_ids = PackedInt32Array()
	for i: int in order:
		b.stump_groups[stump_kind(d, i, stump_kinds)].append(i)
		if is_log(d, i):
			b.log_ids.append(i)
	for k: int in stump_kinds:
		b.stump_bufs.append(stump_buffer(d, b.stump_groups[k], false))
	b.log_buf = stump_buffer(d, b.log_ids, true)


func tint(d: ForestCells.ChunkData, i: int) -> Color:
	return tint_of(d.shades[i], d.blooms[i], d.variants[i])


func tint_of(shade: float, bloom: float, variant: int) -> Color:
	var n: int = leaf_tints.size()
	if n == 0:
		return Color.WHITE
	var c: Color = leaf_tints[int(shade * 7919.0) % n]
	var blooms: bool = variant < variant_bloom.size() and variant_bloom[variant]
	if bloom < 0.035 and blooms and not bloom_tints.is_empty():
		c = bloom_tints[int(shade * 104729.0) % bloom_tints.size()]
	return c.darkened(lerpf(-0.04, 0.14, fposmod(shade * 13.37, 1.0)))


func tree_buffer(d: ForestCells.ChunkData, ids: PackedInt32Array) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	var j: int = 0
	for i: int in ids:
		var s: float = d.scales[i]
		var basis: Basis = Basis(Vector3.UP, d.yaws[i]).scaled(Vector3(s, s * d.stretches[i], s))
		ForestRenderer.put(buf, o, basis, d.local[i], tint(d, i))
		# Listenplatz für die Fall-Welle (M5.5 Teil 4, [FallWave]); ids sind nach Rang absteigend.
		buf[o + 19] = FallWave.instance_value(j)
		j += 1
		o += FLOATS_T
	return buf


## Nachwuchs-Puffer (Plantage, ein Modell für alle): Custom.a trägt den Rang relativ zur
## Start-Lichtung, aus dem der Shader das Alter rechnet ([method AssetMeshes.plant_material]).
func plant_buffer(d: ForestCells.ChunkData, ids: PackedInt32Array) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	for i: int in ids:
		var s: float = lerpf(0.85, 1.1, fposmod(d.shades[i] * 3.7, 1.0))
		var basis: Basis = Basis(Vector3.UP, d.yaws[i]).scaled(Vector3(s, s * plant_stretch, s))
		var c: Color = Color.WHITE
		if not leaf_tints.is_empty():
			c = leaf_tints[int(d.shades[i] * 7919.0) % leaf_tints.size()]
		ForestRenderer.put(buf, o, basis, d.local[i], c.lightened(0.12))
		buf[o + 19] = d.ranks[i] - cells.start_trees
		o += FLOATS_T
	return buf


func stump_buffer(
	d: ForestCells.ChunkData, ids: PackedInt32Array, logs: bool
) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	var cx: float = ForestCells.chunk_center_x(d.key)
	var cz: float = ForestCells.chunk_center_z(d.key)
	for i: int in ids:
		var s: float = d.scales[i]
		var yaw: float = d.yaws[i]
		var p: Vector3 = d.local[i]
		var fall: Vector3 = FallWave.fall_direction(yaw)
		# Sperrflächen (Paket Q, H7): Auf befestigten Flächen, in Gebäuden, am Fahnenmast und
		# unter dem Windsack bleibt kein Stumpf; ein Stamm, der dorthin ragen würde, ist schon
		# abtransportiert ([SiteKeepout]).
		var blocked: bool = (
			SiteKeepout.log_blocked(p.x + cx, p.z + cz, Vector2(fall.x, fall.z), s)
			if logs
			else SiteKeepout.stump_blocked(p.x + cx, p.z + cz, s)
		)
		if blocked:
			s = 0.0
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * 0.9, s))
		if logs:
			# Der Stamm liegt dort, wohin die Fall-Welle den Baum kippt ([method
			# FallWave.fall_direction], Modell-+X).
			p += fall * SiteKeepout.LOG_OFFSET * s
			basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * 0.8, s))
		ForestRenderer.put(buf, o, basis, p, Color.WHITE)
		if not logs:
			# Verrottung (Stumpf-Shader): Rang der Front-Fällung bzw. −(Fällzeit + 1) bei Hand.
			buf[o + 19] = (
				-(hand_born[i] + 1.0) if hand_born.has(i) else d.ranks[i] - cells.start_trees
			)
		o += FLOATS_T
	return buf


func under_buffer(d: ForestCells.ChunkData, ids: PackedInt32Array) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	for i: int in ids:
		var s: float = d.under_scales[i]
		var basis: Basis = Basis(Vector3.UP, d.under_yaws[i]).scaled(Vector3(s, s, s))
		var pick: Color = (
			leaf_tints[int(d.under_shades[i] * 97.0) % leaf_tints.size()]
			if not leaf_tints.is_empty()
			else Color.WHITE
		)
		ForestRenderer.put(buf, o, basis, d.under_local[i], plant.lerp(pick, 0.5))
		o += FLOATS_T
	return buf


static func stump_kind(d: ForestCells.ChunkData, i: int, kinds: int) -> int:
	return int(d.shades[i] * 997.0) % maxi(kinds, 1)


static func is_log(d: ForestCells.ChunkData, i: int) -> bool:
	return int(d.blooms[i] * 9001.0) % LOG_EVERY == 0

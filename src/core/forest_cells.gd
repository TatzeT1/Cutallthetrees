class_name ForestCells
extends RefCounted
## Einzelbäume der ganzen Welt als weltweites, gejittertes Gitter (M5.5 Teil 1, Konzept 1.3).
## Reine Logik, keine Nodes, threadfähig (nur Lesezugriffe auf das [ClearingPattern]).
## Ersetzt `ForestLayout` und `ForestClearing` (feste Kreisfläche um den Ursprung).
##
## - Zellen mit Kante [constant SPACING] (reale Dichte, Plan 1.3: ~70.000 Bäume je km²);
##   Zelle (gx, gz) reicht von gx · SPACING bis (gx + 1) · SPACING. Jede Zelle trägt
##   höchstens einen Baum. Position, Art, Größe, Drehung und Tönungswert kommen aus einem
##   Hash von (gx, gz, seed) – Chunk-Inhalt ist damit unabhängig von der Ladereihenfolge.
## - **Rang** eines Baums = [method ClearingPattern.rank] seiner Position (gefällte Bäume, ab
##   denen er gerodet ist). Er steht, solange Rang ≥ wirksam gefällt + Start-Lichtung.
##   Bäume mit Rang unter der Start-Lichtung und außerhalb des Amazonas-Umrisses gibt es nicht.
## - Chunks aus [constant CHUNK_CELLS]² Zellen ([constant CHUNK_SIZE] m); [method chunk_data]
##   liefert ihren Inhalt nach Rang absteigend sortiert (stehende vorne, Plan 1.4), dazu das
##   Unterholz derselben Zellen.
## - Picking ([method ray_tree], [method nearest_tree]) tastet die Zellen entlang des Strahls
##   ab und rechnet jeden Baum aus dem Hash neu – ohne Cache, deshalb überall in der Welt.
## - Gelände (M5.5 Teil 2, [Terrain]): jeder Baum steht auf der Geländehöhe seines Stammfußes;
##   in Wasser tiefer als 0,3 m und an Hängen über 40° gibt es keinen Baum (Konzept 6.2, nur
##   optisch: gezählt wird weiter analytisch). Ohne Terrain (Tests) ist der Boden eben.
## - Steine (M5.5 Teil 2): auf den Zellecken mit kleiner Wahrscheinlichkeit ein Felsbrocken
##   oder Stein ([method rock_at]); sie bleiben nach der Rodung liegen, große blockieren.
## - Baumklassen (M5.5b Teil 3, Konzept 0d.3): mit [member concession] bekommt jeder Baum aus
##   dem Hash eine Klasse (Jungbaum, Kronenbaum, Urwaldriese, Palme, Blüte) mit Holzwert und
##   Gewicht; die Art der Darstellung wird innerhalb der Klasse gewählt ([method bind_classes]).
##   In der Werkssiedlung steht kein Baum und kein Stein ([method Terrain.tree_allowed]).
## Weltkoordinaten sind `float` (64 bit) als getrennte Skalare; Strahlen und Treffpunkte sind
## lokal relativ zu einem Bezugspunkt (dem Render-Ursprung, [WorldOrigin]).

## Baumabstand bei realer Dichte: sqrt(1e6 / 70.000) m.
const SPACING: float = 3.78
const CHUNK_CELLS: int = 16
const CHUNK_SIZE: float = SPACING * CHUNK_CELLS
const JITTER: float = 0.33
const MIN_SCALE: float = 0.8
const MAX_SCALE: float = 1.3
## Maße eines Baums bei Skalierung 1 und Streckung 1 (m); die Modelle sind auf 12 m normiert.
const TREE_HEIGHT: float = 12.0
const TRUNK_HEIGHT: float = 6.0
const TRUNK_RADIUS: float = 0.42
const CROWN_CENTER_Y: float = 8.6
const CROWN_RADIUS: float = 2.6
const CROWN_HALF_HEIGHT: float = 3.2
const MAX_STRETCH: float = 2.0
## Baumfreie Start-Lichtung (m, als Fläche; die Form folgt dem Muster).
const CLEARING_RADIUS: float = 8.0
## Anteil der Zellen mit Unterholz (entspricht ~4,6 m Abstand).
const UNDER_PROB: float = 0.68
const MAX_RAY_STEPS: int = 4096
const HASH_MASK: int = 0xFFFFFFFF
## Steine: Anteil der Zellecken mit Stein, davon Felsbrocken; Größen (Skalierung) je Art.
const ROCK_PROB: float = 0.03
const ROCK_BIG_SHARE: float = 0.2
const ROCK_BIG_SCALE: Vector2 = Vector2(0.9, 1.7)
const ROCK_SMALL_SCALE: Vector2 = Vector2(0.5, 1.2)
## Kollisionsradius eines Felsbrockens je Skalierung (m); kleine Steine blockieren nicht.
const ROCK_BIG_RADIUS: float = 0.75
## An steilen Hängen (Steilzone, ab 15°, voll ab 40°) bis zu so viele Steine mehr.
const ROCK_SLOPE_BOOST: float = 5.0
## In tieferem Wasser liegt kein Stein.
const ROCK_MAX_DEPTH: float = 0.8

var pattern: ClearingPattern
## Gelände (null = eben).
var terrain: Terrain = null
var seed_value: int = 0
## Je Baumart (Gewicht, Streckung min, Streckung max).
var specs: Array[Vector3] = []
## Stammdicke je Baumart als Faktor auf [constant TRUNK_RADIUS] (M5.5b: die eigenen Bäume haben
## vom Jungbaum bis zum Urwaldriesen mit Brettwurzeln sehr verschiedene Stämme); leer = 1.
var trunk_factors: PackedFloat32Array = PackedFloat32Array()
var variant_count: int = 1
## Konzession (Baumklassen; null = eine Klasse wie vor M5.5b Teil 3).
var concession: Concession = null
## Je Baumklasse die Arten der Darstellung (Indizes in [member specs]); leer = Art aus den
## Gewichten aller Arten.
var class_variants: Array[PackedInt32Array] = []
var under_kinds: int = 1
## Bäume, die die Start-Lichtung ausmacht (zählen nicht als gefällt).
var start_trees: float = 0.0
## Dschungel-Deko (Paket W2): wo sie steht, wächst kein Baum, liegt kein Stein.
var jungle: JungleProps = null
var _weights: PackedFloat32Array = PackedFloat32Array()
var _under_weights: PackedFloat32Array = PackedFloat32Array()


## Ein Baum (für Picking, Tests und Effekte).
class TreeInfo:
	extends RefCounted
	var gx: int = 0
	var gz: int = 0
	## Welt-Position der Stammmitte (m, 64 bit) und Geländehöhe am Stammfuß.
	var wx: float = 0.0
	var wz: float = 0.0
	var wy: float = 0.0
	var scale: float = 1.0
	var stretch: float = 1.0
	var yaw: float = 0.0
	var variant: int = 0
	## Zufallswerte 0..1 für Tönung und Blüte (die Farben wählt die Welt).
	var shade: float = 0.0
	var bloom: float = 1.0
	var rank: float = 0.0
	## Stammdicke der Art (Faktor auf [constant ForestCells.TRUNK_RADIUS]).
	var trunk: float = 1.0
	## Baumklasse (Index in balance.json `world.tree_classes`) und Gewicht (Ä, Holzwert
	## relativ zum Mittel; M5.5b Teil 3).
	var cls: int = 0
	var weight: float = 1.0

	func key() -> int:
		return ForestCells.cell_key(gx, gz)

	func height_scale() -> float:
		return scale * stretch

	## Stammradius (m) für Kollision, Picking und Kerbe.
	func trunk_radius() -> float:
		return ForestCells.TRUNK_RADIUS * scale * trunk

	## Stammfuß relativ zum Bezugspunkt (ox, oz).
	func local(ox: float, oz: float) -> Vector3:
		return Vector3(wx - ox, wy, wz - oz)


## Ein Stein auf einer Zellecke.
class RockInfo:
	extends RefCounted
	var wx: float = 0.0
	var wz: float = 0.0
	var wy: float = 0.0
	## 0 = Felsbrocken (blockiert), 1 = Stein.
	var kind: int = 0
	var scale: float = 1.0
	var yaw: float = 0.0

	## Kollisionsradius (m); 0 für kleine Steine.
	func radius() -> float:
		return ForestCells.ROCK_BIG_RADIUS * scale if kind == 0 else 0.0


## Inhalt eines Chunks: Bäume nach Rang absteigend, Unterholz nach Rang absteigend.
## Positionen relativ zur Chunk-Mitte ([method ForestCells.chunk_center_x]).
class ChunkData:
	extends RefCounted
	var key: Vector2i = Vector2i.ZERO
	var count: int = 0
	var keys: PackedInt64Array = PackedInt64Array()
	var local: PackedVector3Array = PackedVector3Array()
	var scales: PackedFloat32Array = PackedFloat32Array()
	var stretches: PackedFloat32Array = PackedFloat32Array()
	var yaws: PackedFloat32Array = PackedFloat32Array()
	var variants: PackedInt32Array = PackedInt32Array()
	var shades: PackedFloat32Array = PackedFloat32Array()
	var blooms: PackedFloat32Array = PackedFloat32Array()
	var ranks: PackedFloat64Array = PackedFloat64Array()
	var under_count: int = 0
	var under_local: PackedVector3Array = PackedVector3Array()
	var under_kinds: PackedInt32Array = PackedInt32Array()
	var under_yaws: PackedFloat32Array = PackedFloat32Array()
	var under_scales: PackedFloat32Array = PackedFloat32Array()
	var under_shades: PackedFloat32Array = PackedFloat32Array()
	var under_ranks: PackedFloat64Array = PackedFloat64Array()
	## Steine (unabhängig vom Rang, bleiben nach der Rodung liegen).
	var rock_count: int = 0
	var rock_local: PackedVector3Array = PackedVector3Array()
	var rock_kinds: PackedInt32Array = PackedInt32Array()
	var rock_scales: PackedFloat32Array = PackedFloat32Array()
	var rock_yaws: PackedFloat32Array = PackedFloat32Array()
	## Höhenbereich aller Fußpunkte (m), für den Hüllquader.
	var y_min: float = 0.0
	var y_max: float = 0.0

	## Stehende Bäume bei [param felled_eff] (Rang ≥ Wert; Liste ist absteigend).
	func standing(felled_eff: float) -> int:
		return _count_at_least(ranks, felled_eff)

	func standing_under(felled_eff: float) -> int:
		return _count_at_least(under_ranks, felled_eff)

	func height_scale(i: int) -> float:
		return scales[i] * stretches[i]

	static func _count_at_least(desc: PackedFloat64Array, v: float) -> int:
		var lo: int = 0
		var hi: int = desc.size()
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if desc[mid] >= v:
				lo = mid + 1
			else:
				hi = mid
		return lo


## Ergebnis eines Picking-Strahls.
class Hit:
	extends RefCounted
	## Baum oder null.
	var tree: TreeInfo = null
	var distance: float = INF
	## Treffpunkt relativ zum Bezugspunkt.
	var point: Vector3 = Vector3.ZERO


## [param p_specs]: je Baumart (Gewicht, Streckung min, Streckung max); leer = eine Art.
## [param under_weights]: Häufigkeit je Unterholz-Art; leer = eine Art.
## [param p_terrain]: Gelände; null = ebener Boden.
func _init(
	p_pattern: ClearingPattern,
	p_seed: int,
	p_specs: Array[Vector3] = [],
	under_weights: PackedFloat32Array = PackedFloat32Array(),
	p_terrain: Terrain = null
) -> void:
	pattern = p_pattern
	terrain = p_terrain
	seed_value = p_seed
	specs = p_specs.duplicate()
	if specs.is_empty():
		specs.append(Vector3(1.0, 1.0, 1.0))
	variant_count = specs.size()
	for v: Vector3 in specs:
		_weights.append(v.x)
	_under_weights = under_weights.duplicate()
	if _under_weights.is_empty():
		_under_weights.append(1.0)
	under_kinds = _under_weights.size()
	start_trees = ClearingPattern.DENSITY * PI * CLEARING_RADIUS * CLEARING_RADIUS
	if terrain != null:
		# Vor den Worker-Threads berechnen (statischer Zwischenspeicher je Seed).
		jungle = JungleProps.of(terrain)


# --- Hash -------------------------------------------------------------------------------


## 32-bit-Ganzzahl-Hash (Mischfunktion nach Wellons); ohne Überlauf in 64 bit.
static func hash32(v: int) -> int:
	var x: int = v & HASH_MASK
	x = (((x >> 16) ^ x) * 0x45d9f3b) & HASH_MASK
	x = (((x >> 16) ^ x) * 0x45d9f3b) & HASH_MASK
	return (x >> 16) ^ x


## Schlüssel einer Zelle (für Mengen und Spielstand).
static func cell_key(gx: int, gz: int) -> int:
	return ((gx + 0x80000000) << 32) | ((gz + 0x80000000) & HASH_MASK)


static func key_gx(key: int) -> int:
	return ((key >> 32) & HASH_MASK) - 0x80000000


static func key_gz(key: int) -> int:
	return (key & HASH_MASK) - 0x80000000


func _cell_hash(gx: int, gz: int) -> int:
	return hash32(gx * 0x1F1F1F1F ^ hash32(gz * 0x2545F491 + seed_value))


## Zufallswert 0..1 Nummer [param k] einer Zelle.
static func _u(h: int, k: int) -> float:
	return hash32(h + k * 0x9E3779B9) / 4294967296.0


## Index nach Gewichten für den Zufallswert [param x] (0..1); wie in der Asset-Schicht.
static func pick_weighted(weights: PackedFloat32Array, x: float) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	if total <= 0.0 or weights.is_empty():
		return 0
	var acc: float = 0.0
	var target: float = clampf(x, 0.0, 1.0) * total
	for i: int in weights.size():
		acc += maxf(weights[i], 0.0)
		if target < acc:
			return i
	return weights.size() - 1


# --- Zellen -------------------------------------------------------------------------------


## Zelle unter der Weltkoordinate (wx, wz).
static func cell_of(wx: float, wz: float) -> Vector2i:
	return Vector2i(floori(wx / SPACING), floori(wz / SPACING))


## Chunk einer Zelle.
static func chunk_of_cell(gx: int, gz: int) -> Vector2i:
	return Vector2i(floori(gx / float(CHUNK_CELLS)), floori(gz / float(CHUNK_CELLS)))


## Weltkoordinate der Chunk-Mitte (x bzw. z).
static func chunk_center_x(key: Vector2i) -> float:
	return (key.x + 0.5) * CHUNK_SIZE


static func chunk_center_z(key: Vector2i) -> float:
	return (key.y + 0.5) * CHUNK_SIZE


## false, wenn der Chunk sicher hinter dem Waldumriss liegt (dort stehen weder Bäume noch Felsen
## noch Unterholz): der Streamer baut ihn nicht (Weltgrenze, nur billige Kulisse dahinter).
func chunk_may_have_forest(key: Vector2i) -> bool:
	if pattern == null:
		return true
	var cx: float = chunk_center_x(key)
	var cz: float = chunk_center_z(key)
	var near: float = sqrt(cx * cx + cz * cz) - CHUNK_SIZE * 0.7072
	return near <= pattern.outline_radius(atan2(cz, cx)) * 1.1 + CHUNK_SIZE


## Der Baum der Zelle (gx, gz) oder null (Start-Lichtung, außerhalb des Waldes). Mit
## [param min_rank] > 0 kommt null schon nach der Rang-Berechnung für Bäume mit kleinerem Rang
## (gerodet; spart Gelände und Hindernisse, Paket P).
func tree_at(gx: int, gz: int, min_rank: float = -1.0) -> TreeInfo:
	var h: int = _cell_hash(gx, gz)
	var wx: float = (gx + 0.5 + (_u(h, 1) * 2.0 - 1.0) * JITTER) * SPACING
	var wz: float = (gz + 0.5 + (_u(h, 2) * 2.0 - 1.0) * JITTER) * SPACING
	var rk: float = _rank_at(wx, wz)
	if rk < 0.0 or rk < min_rank:
		return null
	var wy: float = 0.0
	if terrain != null:
		var ts: Vector2 = terrain.sample(wx, wz)
		if not terrain.tree_allowed(wx, wz, ts):
			return null
		# Kein Baum im Bach, im Wasserfall oder im Becken (Paket Q, H5).
		if Waterfalls.blocks(terrain, wx, wz, 1.5):
			return null
		# Keiner in Karstnadeln, Felsbrocken und unter Riesenbäumen (Paket W2).
		if jungle.blocks(wx, wz):
			return null
		wy = ts.x
	var t: TreeInfo = TreeInfo.new()
	t.gx = gx
	t.gz = gz
	t.wx = wx
	t.wz = wz
	t.wy = wy
	t.rank = rk
	t.scale = lerpf(MIN_SCALE, MAX_SCALE, _u(h, 3))
	if terrain != null and wy > Terrain.CLOUD_FOREST:
		# Bergnebelwald: kleinere Bäume bis zur Baumgrenze (Nachtrag 6.1b).
		t.scale *= lerpf(1.0, 0.65, Terrain._smooth(Terrain.CLOUD_FOREST, Terrain.TREE_LINE, wy))
	t.yaw = _u(h, 4) * TAU
	if concession != null:
		t.cls = concession.pick_class(_u(h, 5))
		t.weight = concession.weight(t.cls)
		t.variant = variant_of_class(t.cls, _u(h, 9))
	else:
		t.variant = pick_weighted(_weights, _u(h, 5))
	var spec: Vector3 = specs[t.variant]
	t.stretch = clampf(lerpf(spec.y, spec.z, _u(h, 6)), 0.1, MAX_STRETCH)
	t.shade = _u(h, 7)
	t.bloom = _u(h, 8)
	if t.variant < trunk_factors.size():
		t.trunk = trunk_factors[t.variant]
	return t


## Art der Darstellung für Klasse [param cls] zum Zufallswert [param u] (Gewichte innerhalb
## der Klasse); ohne Zuordnung Art 0.
func variant_of_class(cls: int, u: float) -> int:
	if cls < 0 or cls >= class_variants.size() or class_variants[cls].is_empty():
		return 0
	var list: PackedInt32Array = class_variants[cls]
	var w: PackedFloat32Array = PackedFloat32Array()
	for v: int in list:
		w.append(_weights[v] if v < _weights.size() else 1.0)
	return list[pick_weighted(w, u)]


## Ordnet die Arten der Darstellung den Baumklassen zu: [param variant_classes] = Klassen-ID je
## Art (aus `asset_map.json`). Klassen ohne Art bekommen alle Arten.
func bind_classes(variant_classes: PackedStringArray) -> void:
	class_variants.clear()
	if concession == null:
		return
	for c: DefsWorld.TreeClassDef in concession.world.tree_classes:
		var list: PackedInt32Array = PackedInt32Array()
		for v: int in variant_classes.size():
			if variant_classes[v] == c.id:
				list.append(v)
		if list.is_empty():
			for v: int in variant_count:
				list.append(v)
		class_variants.append(list)


## Geländehöhe am Weltpunkt (0 ohne Gelände).
func ground_height(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0


## Der Stein auf der Zellecke (gx, gz) (Weltpunkt gx · SPACING, gz · SPACING) oder null.
func rock_at(gx: int, gz: int) -> RockInfo:
	var h: int = hash32(_cell_hash(gx, gz) + 0x27d4eb2f)
	var roll: float = _u(h, 0)
	if roll >= ROCK_PROB * ROCK_SLOPE_BOOST:
		return null
	var rk: RockInfo = RockInfo.new()
	rk.wx = (gx + (_u(h, 1) - 0.5) * 0.12) * SPACING
	rk.wz = (gz + (_u(h, 2) - 0.5) * 0.12) * SPACING
	if roll >= ROCK_PROB and not _scree_at(rk.wx, rk.wz, roll):
		return null
	if pattern != null and not pattern.is_forest_land(Vector2(rk.wx, rk.wz)):
		return null
	var r2: float = rk.wx * rk.wx + rk.wz * rk.wz
	if (
		r2 < CLEARING_RADIUS * CLEARING_RADIUS * 4.0
		or Terrain.in_settlement(rk.wx, rk.wz, 4.0)
		or SiteKeepout.blocked(rk.wx, rk.wz, 2.0)
		or (terrain != null and Waterfalls.blocks(terrain, rk.wx, rk.wz, 1.0))
		or (terrain != null and terrain.trib.blocks(rk.wx, rk.wz, 1.0))
		or (jungle != null and jungle.blocks(rk.wx, rk.wz, 0.5))
	):
		# Die Start-Lichtung, Siedlung, Gebäude, Parkplatz, Flugfeld, Werksgelände und die
		# Wasserfälle samt Bach und Becken bleiben frei ([SiteKeepout], [Waterfalls]).
		return null
	rk.wy = ground_height(rk.wx, rk.wz)
	if rk.wy < Terrain.WATER_LEVEL - ROCK_MAX_DEPTH:
		return null
	rk.kind = 0 if _u(h, 3) < ROCK_BIG_SHARE else 1
	var sr: Vector2 = ROCK_BIG_SCALE if rk.kind == 0 else ROCK_SMALL_SCALE
	rk.scale = lerpf(sr.x, sr.y, _u(h, 4))
	rk.yaw = _u(h, 5) * TAU
	return rk


## Geröll an Hängen (Nachtrag 6.1b): in der Steilzone ab 15° (voll ab 40°) bis zu
## [constant ROCK_SLOPE_BOOST]-mal so viele Steine; [param roll] = Zufallswert der Ecke.
func _scree_at(wx: float, wz: float, roll: float) -> bool:
	if terrain == null:
		return false
	var ts: Vector2 = terrain.sample(wx, wz)
	if ts.y < 0.5:
		return false
	var steep: float = clampf((terrain.slope_deg(wx, wz) - 15.0) / 25.0, 0.0, 1.0)
	return roll < ROCK_PROB * (1.0 + (ROCK_SLOPE_BOOST - 1.0) * steep)


## Felsbrocken (Kollision) im Kreis (wx, wz, [param radius]).
func rocks_in_radius(wx: float, wz: float, radius: float) -> Array[RockInfo]:
	var out: Array[RockInfo] = []
	var gx0: int = floori((wx - radius) / SPACING)
	var gx1: int = ceili((wx + radius) / SPACING)
	var gz0: int = floori((wz - radius) / SPACING)
	var gz1: int = ceili((wz + radius) / SPACING)
	for gz: int in range(gz0, gz1 + 1):
		for gx: int in range(gx0, gx1 + 1):
			var rk: RockInfo = rock_at(gx, gz)
			if rk == null:
				continue
			var d2: float = (rk.wx - wx) * (rk.wx - wx) + (rk.wz - wz) * (rk.wz - wz)
			var reach: float = radius + rk.radius()
			if d2 <= reach * reach:
				out.append(rk)
	return out


## Rang an einer Weltposition wie ein Baum dort (−1: nie Wald); für die Wald-Deko (Paket W2).
func rank_at(wx: float, wz: float) -> float:
	return _rank_at(wx, wz)


## Rang an einer Weltposition; −1, wenn dort nie ein Baum steht (Lichtung, Umriss).
func _rank_at(wx: float, wz: float) -> float:
	if pattern == null:
		var d: float = sqrt(wx * wx + wz * wz)
		var rk0: float = ClearingPattern.DENSITY * PI * d * d
		return rk0 if rk0 >= start_trees else -1.0
	var p: Vector2 = Vector2(wx, wz)
	var eff: float = pattern.effective_radius(p)
	if is_inf(eff):
		return -1.0
	var rk: float = pattern.felled_at_radius(eff)
	return rk if rk >= start_trees else -1.0


## Inhalt des Chunks [param key] (rein, threadfähig).
func chunk_data(key: Vector2i) -> ChunkData:
	var data: ChunkData = ChunkData.new()
	data.key = key
	var cx: float = chunk_center_x(key)
	var cz: float = chunk_center_z(key)
	var trees: Array[TreeInfo] = []
	var under: Array[PackedFloat64Array] = []
	var gx0: int = key.x * CHUNK_CELLS
	var gz0: int = key.y * CHUNK_CELLS
	for gz: int in range(gz0, gz0 + CHUNK_CELLS):
		for gx: int in range(gx0, gx0 + CHUNK_CELLS):
			var t: TreeInfo = tree_at(gx, gz)
			if t == null:
				continue
			trees.append(t)
			var h: int = hash32(_cell_hash(gx, gz) + 0x5bd1e995)
			if _u(h, 0) >= UNDER_PROB:
				continue
			var ux: float = (gx + _u(h, 1)) * SPACING
			var uz: float = (gz + _u(h, 2)) * SPACING
			var uy: float = ground_height(ux, uz)
			if uy < Terrain.WATER_LEVEL:
				continue
			# Der Busch liegt bis zu ~4 m neben seinem Baum: eigens gegen Bach und Becken prüfen.
			if terrain != null and Waterfalls.blocks(terrain, ux, uz, 0.5):
				continue
			if terrain != null and terrain.trib.blocks(ux, uz, 0.5):
				continue
			if jungle != null and jungle.blocks(ux, uz, 0.3):
				continue
			(
				under
				. append(
					PackedFloat64Array(
						[
							t.rank,
							ux - cx,
							uz - cz,
							float(pick_weighted(_under_weights, _u(h, 3))),
							_u(h, 4) * TAU,
							lerpf(0.7, 1.25, _u(h, 5)),
							_u(h, 6),
							uy,
						]
					)
				)
			)
	trees.sort_custom(
		func(a: TreeInfo, b: TreeInfo) -> bool:
			return a.rank > b.rank if a.rank != b.rank else a.key() < b.key()
	)
	data.count = trees.size()
	var y_lo: float = INF
	var y_hi: float = -INF
	for t: TreeInfo in trees:
		y_lo = minf(y_lo, t.wy)
		y_hi = maxf(y_hi, t.wy)
		data.keys.append(t.key())
		data.local.append(Vector3(t.wx - cx, t.wy, t.wz - cz))
		data.scales.append(t.scale)
		data.stretches.append(t.stretch)
		data.yaws.append(t.yaw)
		data.variants.append(t.variant)
		data.shades.append(t.shade)
		data.blooms.append(t.bloom)
		data.ranks.append(t.rank)
	under.sort_custom(
		func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
			return a[0] > b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else a[2] < b[2])
	)
	data.under_count = under.size()
	for u: PackedFloat64Array in under:
		y_lo = minf(y_lo, u[7])
		y_hi = maxf(y_hi, u[7])
		data.under_ranks.append(u[0])
		data.under_local.append(Vector3(u[1], u[7], u[2]))
		data.under_kinds.append(int(u[3]))
		data.under_yaws.append(u[4])
		data.under_scales.append(u[5])
		data.under_shades.append(u[6])
	for gz: int in range(gz0, gz0 + CHUNK_CELLS):
		for gx: int in range(gx0, gx0 + CHUNK_CELLS):
			var rk: RockInfo = rock_at(gx, gz)
			if rk == null:
				continue
			y_lo = minf(y_lo, rk.wy)
			y_hi = maxf(y_hi, rk.wy)
			data.rock_local.append(Vector3(rk.wx - cx, rk.wy, rk.wz - cz))
			data.rock_kinds.append(rk.kind)
			data.rock_scales.append(rk.scale)
			data.rock_yaws.append(rk.yaw)
	data.rock_count = data.rock_local.size()
	if y_lo > y_hi:
		var c0: float = ground_height(cx, cz)
		y_lo = c0
		y_hi = c0
	data.y_min = y_lo
	data.y_max = y_hi
	return data


## Rang ab dem der Punkt (wx, wz) gerodet ist (wie [method ClearingPattern.rank]).
func rank_at_point(wx: float, wz: float) -> float:
	if pattern == null:
		return ClearingPattern.DENSITY * PI * (wx * wx + wz * wz)
	return pattern.rank(Vector2(wx, wz))


# --- Picking ------------------------------------------------------------------------------


## Erster stehender Baum entlang des Strahls (Krone oder Stamm) bis [param max_dist].
## [param from] und [param dir] (normiert) sind relativ zum Bezugspunkt (ox, oz);
## [param is_standing] bekommt den [TreeInfo] und liefert bool.
func ray_tree(
	ox: float, oz: float, from: Vector3, dir: Vector3, max_dist: float, is_standing: Callable
) -> Hit:
	var hit: Hit = Hit.new()
	if max_dist <= 0.0:
		return hit
	var t_end: float = max_dist
	var top: float = (CROWN_CENTER_Y + CROWN_HALF_HEIGHT) * MAX_SCALE * MAX_STRETCH
	if terrain == null:
		if dir.y < -1e-6:
			t_end = minf(t_end, from.y / -dir.y)
		if dir.y > 1e-6:
			t_end = minf(t_end, maxf(top - from.y, 0.0) / dir.y)
	else:
		var tg: float = terrain.ray_hit(ox, oz, from, dir, t_end)
		if tg >= 0.0:
			t_end = minf(t_end, tg)
		if dir.y > 1e-6:
			var ceiling: float = terrain.max_height() + top
			t_end = minf(t_end, maxf(ceiling - from.y, 0.0) / dir.y)
	var horiz: float = Vector2(dir.x, dir.z).length()
	var steps: int = clampi(ceili(horiz * t_end / (SPACING * 0.5)), 1, MAX_RAY_STEPS)
	var margin: float = CROWN_RADIUS * MAX_SCALE * 2.0
	var tested: Dictionary[int, bool] = {}
	for i: int in steps + 1:
		var t: float = t_end * float(i) / float(steps)
		var p: Vector3 = from + dir * t
		var cell: Vector2i = cell_of(ox + p.x, oz + p.z)
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var k: int = cell_key(cell.x + dx, cell.y + dz)
				if tested.has(k):
					continue
				tested[k] = true
				var tree: TreeInfo = tree_at(cell.x + dx, cell.y + dz)
				if tree == null:
					continue
				var d: float = tree_hit_distance(tree, tree.local(ox, oz), from, dir)
				if d >= 0.0 and d < hit.distance and d <= max_dist and is_standing.call(tree):
					hit.tree = tree
					hit.distance = d
		if hit.tree != null and horiz * t > horiz * hit.distance + margin:
			break
	if hit.tree != null:
		hit.point = from + dir * hit.distance
	return hit


## Nächster stehender Baum zum Punkt (wx, wz) innerhalb von [param max_dist] (oder null).
func nearest_tree(wx: float, wz: float, max_dist: float, is_standing: Callable) -> TreeInfo:
	var cell: Vector2i = cell_of(wx, wz)
	var reach: int = ceili(max_dist / SPACING) + 1
	var best: TreeInfo = null
	var best_d2: float = max_dist * max_dist
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var t: TreeInfo = tree_at(cell.x + dx, cell.y + dz)
			if t == null:
				continue
			var d2: float = (t.wx - wx) * (t.wx - wx) + (t.wz - wz) * (t.wz - wz)
			if d2 <= best_d2 and is_standing.call(t):
				best = t
				best_d2 = d2
	return best


## Stehende Bäume im Kreis (wx, wz, [param radius]), nächste zuerst.
func trees_in_radius(wx: float, wz: float, radius: float, is_standing: Callable) -> Array[TreeInfo]:
	var out: Array[TreeInfo] = []
	var cell: Vector2i = cell_of(wx, wz)
	var reach: int = ceili(radius / SPACING) + 1
	var r2: float = radius * radius
	var dist: Dictionary[int, float] = {}
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var t: TreeInfo = tree_at(cell.x + dx, cell.y + dz)
			if t == null:
				continue
			var d2: float = (t.wx - wx) * (t.wx - wx) + (t.wz - wz) * (t.wz - wz)
			if d2 <= r2 and is_standing.call(t):
				out.append(t)
				dist[t.key()] = d2
	out.sort_custom(
		func(a: TreeInfo, b: TreeInfo) -> bool:
			var da: float = dist[a.key()]
			var db: float = dist[b.key()]
			return da < db if da != db else a.key() < b.key()
	)
	return out


## Bäume im Kreis (wx, wz, [param radius]) mit Rang ≥ [param min_rank], nach Rang aufsteigend
## (bei gleichem Rang nach Schlüssel). Für [ClaimCache].
func trees_ranked(wx: float, wz: float, radius: float, min_rank: float) -> Array[TreeInfo]:
	var out: Array[TreeInfo] = []
	var cell: Vector2i = cell_of(wx, wz)
	var reach: int = ceili(radius / SPACING) + 1
	var r2: float = radius * radius
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var t: TreeInfo = tree_at(cell.x + dx, cell.y + dz, min_rank)
			if t == null:
				continue
			if (t.wx - wx) * (t.wx - wx) + (t.wz - wz) * (t.wz - wz) <= r2:
				out.append(t)
	out.sort_custom(
		func(a: TreeInfo, b: TreeInfo) -> bool:
			return a.rank < b.rank if a.rank != b.rank else a.key() < b.key()
	)
	return out


## Abstand entlang des Strahls bis zur Krone (Ellipsoid) oder zum Stamm (Zylinder); −1
## ohne Treffer. [param base] = Stammfuß relativ zum Bezugspunkt.
static func tree_hit_distance(tree: TreeInfo, base: Vector3, from: Vector3, dir: Vector3) -> float:
	var s: float = tree.scale
	var h: float = tree.height_scale()
	var best: float = -1.0
	var radii: Vector3 = Vector3(CROWN_RADIUS * s, CROWN_HALF_HEIGHT * h, CROWN_RADIUS * s)
	var center: Vector3 = base + Vector3(0.0, CROWN_CENTER_Y * h, 0.0)
	var t_crown: float = _ray_ellipsoid(from, dir, center, radii)
	if t_crown >= 0.0:
		best = t_crown
	var t_trunk: float = _ray_cylinder(from, dir, base, tree.trunk_radius(), TRUNK_HEIGHT * h)
	if t_trunk >= 0.0 and (best < 0.0 or t_trunk < best):
		best = t_trunk
	return best


## Spitze der Krone relativ zum Bezugspunkt (für schwebende Zahlen).
static func crown_top(tree: TreeInfo, base: Vector3) -> Vector3:
	return base + Vector3(0.0, (CROWN_CENTER_Y + CROWN_HALF_HEIGHT) * tree.height_scale(), 0.0)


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
		# Kamera im Stamm: kein Treffer von innen.
		return -1.0
	var y: float = from.y + dir.y * t - base.y
	return t if y >= 0.0 and y <= height else -1.0

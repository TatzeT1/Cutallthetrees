class_name JungleProps
extends RefCounted
## Dschungel-Deko aus dem Natur-Kit (Playtest-Runde 2, Paket W2): Karstnadeln, Felsbrocken,
## Termitenhügel, Totholz, Moospolster, Riesenbäume (Kapok) mit Lianen, Bambus und wenige ruhende
## Tiere auf Felsen, dazu Würgefeigen; Felsbögen, Brücken, Mangroven und Faultiere setzt
## [NatureSpots] (M5.13). Reine Logik, keine Nodes; Lage nur aus dem Seed und dem [Terrain]
## (deterministisch, unabhängig von Ladereihenfolge und Fortschritt).
##
## Jede Art hat ein eigenes, gejittertes Gitter ([constant KINDS]); eine Zelle trägt höchstens
## ein Teil, ob und wo kommt aus einem Hash der Zelle. Frei bleiben: Basislager, Siedlung,
## Gebäude, Flugfeld und Werksgelände ([SiteKeepout]), die Hauptstraßen (Abstand zur Linie,
## [method ClearingPattern.spoke_angles_for]), Fluss, See, Nebenfluss mit Schlucht ([Tributary]),
## Tafelberg-Wasserfälle ([Waterfalls]), Steilhänge und Gipfel. Große Teile halten Abstand
## zueinander.
##
## **Wald-Deko** ([member Prop.forest] = true: Riesenbäume, ihre Lianen, Bambus) verschwindet mit
## der Rodung (Rang wie ein Baum an derselben Stelle, [method ForestCells.rank_at]); der Rest
## bleibt nach der Rodung stehen wie die Steine. Wo ein Teil steht, wächst kein Baum
## ([method blocks]); Spieler und Bodenfahrzeuge stoßen an Teile mit Radius ([method near]).

## Art: Modell (ohne Pfad), Gitterweite (m), Anteil der Zellen, Radius von/bis (m),
## Kollisionsradius (m), Baumsperre (m), Wald-Deko, Einsinken (m), größte Neigung (Grad).
const KINDS: Array[Dictionary] = [
	{
		"model": "karst_needle_15",
		"cell": 260.0,
		"p": 0.3,
		"r": Vector2(520.0, 1320.0),
		"hit": 3.6,
		"block": 5.5,
		"forest": false,
		"sink": 1.0,
		"slope": 30.0
	},
	{
		"model": "karst_needle_25",
		"cell": 300.0,
		"p": 0.3,
		"r": Vector2(560.0, 1320.0),
		"hit": 5.2,
		"block": 7.5,
		"forest": false,
		"sink": 0.7,
		"slope": 28.0
	},
	{
		"model": "karst_needle_40",
		"cell": 420.0,
		"p": 0.3,
		"r": Vector2(640.0, 1340.0),
		"hit": 6.5,
		"block": 9.0,
		"forest": false,
		"sink": 0.9,
		"slope": 26.0
	},
	{
		"model": "rock_boulder_d",
		"cell": 95.0,
		"p": 0.22,
		"r": Vector2(200.0, 1350.0),
		"hit": 1.1,
		"block": 2.0,
		"forest": false,
		"sink": 0.15,
		"slope": 36.0
	},
	{
		"model": "rock_boulder_e",
		"cell": 110.0,
		"p": 0.22,
		"r": Vector2(220.0, 1350.0),
		"hit": 1.4,
		"block": 2.3,
		"forest": false,
		"sink": 0.15,
		"slope": 36.0
	},
	{
		"model": "rock_boulder_f",
		"cell": 150.0,
		"p": 0.25,
		"r": Vector2(240.0, 1350.0),
		"hit": 1.8,
		"block": 2.8,
		"forest": false,
		"sink": 0.2,
		"slope": 34.0
	},
	{
		"model": "termite_mound",
		"cell": 130.0,
		"p": 0.2,
		"r": Vector2(200.0, 1200.0),
		"hit": 0.9,
		"block": 1.5,
		"forest": false,
		"sink": 0.1,
		"slope": 25.0
	},
	{
		"model": "deadwood_mushrooms",
		"cell": 75.0,
		"p": 0.22,
		"r": Vector2(160.0, 1250.0),
		"hit": 0.0,
		"block": 1.8,
		"forest": false,
		"sink": 0.05,
		"slope": 25.0
	},
	{
		"model": "moss_cushion",
		"cell": 60.0,
		"p": 0.22,
		"r": Vector2(160.0, 1250.0),
		"hit": 0.0,
		"block": 1.4,
		"forest": true,
		"sink": 0.05,
		"slope": 30.0
	},
	{
		"model": "kapok_giant",
		"cell": 170.0,
		"p": 0.3,
		"r": Vector2(230.0, 1120.0),
		"hit": 2.6,
		"block": 9.5,
		"forest": true,
		"sink": 0.1,
		"slope": 18.0
	},
	{
		"model": "bamboo_group",
		"cell": 85.0,
		"p": 0.22,
		"r": Vector2(200.0, 1200.0),
		"hit": 0.8,
		"block": 1.8,
		"forest": true,
		"sink": 0.05,
		"slope": 25.0
	},
	{
		"model": "strangler_fig",
		"cell": 150.0,
		"p": 0.3,
		"r": Vector2(260.0, 1300.0),
		"hit": 1.3,
		"block": 3.0,
		"forest": true,
		"sink": 0.15,
		"slope": 22.0
	},
]
## Biome der Blender-Karte (`TerrainMap.biome_at`: 0 Tiefland-, 1 Überschwemmungs-, 2 Palmsumpf-,
## 3 Nebelwald, 4 Fels), in denen eine Art wächst (M5.13): Riesenbäume und Termitenhügel im
## Tiefland, Bambus auch im Überschwemmungswald, Pilze und Moos in allen Waldbiomen, Findlinge
## nicht im Sumpf. Arten ohne Eintrag wachsen überall (und ohne Karte gilt keine Regel).
const BIOMES: Dictionary[String, Array] = {
	"kapok_giant": [0],
	"termite_mound": [0],
	"bamboo_group": [0, 1],
	"strangler_fig": [0, 1, 3],
	"deadwood_mushrooms": [0, 1, 2, 3],
	"moss_cushion": [0, 1, 2, 3],
	"rock_boulder_d": [0, 3, 4],
	"rock_boulder_e": [0, 3, 4],
	"rock_boulder_f": [0, 3, 4],
}
## Lianen je Riesenbaum (Vorhang 14 m unter der Krone, Krone ab ~44,5 m bei Radius 12–14 m).
const GIANT_LIANAS: int = 2
const LIANA_TOP: float = 44.6
const LIANA_HANG: float = 14.19
const LIANA_RADIUS: float = 12.5
## Tiere: Anteil der großen Felsbrocken (e, f) mit einem Tier obendrauf, Modelle, Felshöhen (m).
const ANIMAL_SHARE: float = 0.3
const ANIMALS: PackedStringArray = ["toucan_branch", "ara_branch"]
const BOULDER_TOPS: Dictionary[String, float] = {"rock_boulder_e": 2.2, "rock_boulder_f": 3.4}
## Abstand (m) zu den Hauptstraßen (zusätzlich zum Radius) und zu anderen großen Teilen.
const ROAD_GAP: float = 14.0
const BIG_GAP: float = 8.0
## Große Teile halten so viel Abstand vom Tafelberg (Anteil seines Radius um die Mitte) und von
## den Becken der Fälle des Nebenflusses (m), damit sie die Wasserfälle nicht verdecken.
const MESA_CLEAR: float = 2.6
const FALL_CLEAR: float = 90.0
## Ab dieser Baumsperre (m) gilt ein Teil als groß (Abstand zueinander).
const BIG_BLOCK: float = 5.0
## Eimer der Baumsperre (m).
const BUCKET: float = 64.0
## Größter Treffer-Radius eines Teils (Felsen, Karstnadeln bis 7,8 m): near() sucht darum
## entsprechend weiter (Befund R3-08).
const MAX_HIT_M: float = 8.0
## Suchfeld (halbe Kante, m).
const EXTENT: float = 1500.0
const HASH_MASK: int = 0xFFFFFFFF


## Ein Teil der Deko.
class Prop:
	extends RefCounted
	var model: String = ""
	var x: float = 0.0
	var y: float = 0.0
	var z: float = 0.0
	var yaw: float = 0.0
	var scale: float = 1.0
	## Kollisionsradius (0 = keiner) und Baumsperre (m).
	var hit: float = 0.0
	var block: float = 0.0
	## Verschwindet mit der Rodung (Rang an (x, z)).
	var forest: bool = false


static var _cache: Dictionary[int, JungleProps] = {}

var props: Array[Prop] = []
## Begehbare Baumstamm-Brücken ([NatureSpots]).
var bridges: Array[NatureSpots.Bridge] = []
## Eimer (Schlüssel aus [method _bucket_key]) → Indizes der Teile, deren Baumsperre ihn berührt.
var _buckets: Dictionary[int, PackedInt32Array] = {}
var _spokes: PackedFloat64Array = PackedFloat64Array()
var _terrain: Terrain = null


## Die Deko zum Gelände [param terrain] (zwischengespeichert je Seed); leer ohne Gelände.
static func of(terrain: Terrain) -> JungleProps:
	if terrain == null:
		return JungleProps.new()
	if not _cache.has(terrain.seed_value):
		var jp: JungleProps = JungleProps.new()
		jp.compute(terrain)
		_cache[terrain.seed_value] = jp
	return _cache[terrain.seed_value]


## Setzt alle Teile neu (deterministisch aus dem Seed des Geländes).
func compute(terrain: Terrain) -> void:
	_terrain = terrain
	props.clear()
	bridges.clear()
	_buckets.clear()
	_spokes = ClearingPattern.spoke_angles_for(terrain.seed_value)
	Waterfalls.of(terrain)
	var big: Array[Prop] = []
	for k: int in KINDS.size():
		_place_kind(k, big)
	_add_lianas()
	_add_animals()
	NatureSpots.place(self)


func _place_kind(k: int, big: Array[Prop]) -> void:
	var kind: Dictionary = KINDS[k]
	var cell: float = _f(kind, "cell")
	var n: int = ceili(EXTENT / cell)
	for gz: int in range(-n, n):
		for gx: int in range(-n, n):
			var h: int = _hash(gx, gz, k)
			if _u(h, 0) >= _f(kind, "p"):
				continue
			var x: float = (gx + 0.15 + 0.7 * _u(h, 1)) * cell
			var z: float = (gz + 0.15 + 0.7 * _u(h, 2)) * cell
			var p: Prop = _try(kind, x, z, _u(h, 3), _u(h, 4), big)
			if p != null:
				add(p)
				if p.block >= BIG_BLOCK:
					big.append(p)


## Prüft und baut ein Teil der Art [param kind] bei (x, z); null, wenn der Platz nicht passt.
func _try(kind: Dictionary, x: float, z: float, u_yaw: float, u_s: float, big: Array[Prop]) -> Prop:
	var scale: float = lerpf(0.85, 1.2, u_s)
	var block: float = _f(kind, "block") * scale
	if not _spot_ok(kind, x, z, block, big):
		return null
	var t: Terrain = _terrain
	var y: float = t.height(x, z)
	for i: int in 6:
		var a: float = TAU * i / 6.0
		var q: Vector2 = Vector2(x, z) + Vector2(cos(a), sin(a)) * block * 0.6
		y = minf(y, t.height(q.x, q.y))
	if y > Terrain.TREE_LINE - 50.0:
		return null
	var p: Prop = Prop.new()
	p.model = kind["model"]
	p.x = x
	p.z = z
	p.y = y - _f(kind, "sink") * scale
	p.yaw = u_yaw * TAU
	p.scale = scale
	p.hit = _f(kind, "hit") * scale
	p.block = block
	p.forest = kind["forest"]
	return p


## Platz für ein Teil der Art [param kind] mit Sperre [param block] bei (x, z)?
func _spot_ok(kind: Dictionary, x: float, z: float, block: float, big: Array[Prop]) -> bool:
	var r: float = sqrt(x * x + z * z)
	var range_r: Vector2 = kind["r"]
	var ok: bool = r >= range_r.x and r <= range_r.y
	if ok and _terrain.map != null:
		var model: String = kind["model"]
		if BIOMES.has(model) and _terrain.map.biome_at(x, z) not in BIOMES[model]:
			return false
	ok = ok and free_at(_terrain, x, z, block + 4.0) and not _near_road(x, z, block + ROAD_GAP)
	ok = ok and not on_path_ring(_terrain, x, z, block)
	ok = ok and _terrain.slope_deg(x, z) <= _f(kind, "slope")
	# Mit Blender-Karte gibt es keinen Formel-Tafelberg (die Neigung und die Wasserfälle genügen).
	ok = ok and (_terrain.map != null or _terrain.mesa(x, z, 0.0) <= 0.02)
	if block >= BIG_BLOCK:
		# Große Teile verstellen weder Tafelberg und Wasserfälle noch die Fälle des Nebenflusses.
		if _terrain.map == null:
			var mc: Vector2 = Vector2(_terrain.mesa_coef[0], _terrain.mesa_coef[1])
			ok = ok and Vector2(x, z).distance_to(mc) > Terrain.MESA_RADIUS * MESA_CLEAR + block
		for f: Tributary.Fall in _terrain.trib.falls():
			ok = ok and Vector2(x, z).distance_to(f.pool()) > FALL_CLEAR + block
	if not ok:
		return false
	for o: Prop in big:
		var gap: float = o.block + block + BIG_GAP
		if (o.x - x) * (o.x - x) + (o.z - z) * (o.z - z) < gap * gap:
			return false
	return true


## true, wenn ein Weg, eine Gasse oder ein Platz der Karte ([method TerrainMap.on_path]) den Kreis
## (x, z, [param reach]) berührt (Mitte und 8 Stichproben auf dem Rand, Radius höchstens 8 m).
## Ohne Karte immer false.
static func on_path_ring(t: Terrain, x: float, z: float, reach: float) -> bool:
	if t.map == null:
		return false
	if t.map.on_path(x, z):
		return true
	var r: float = clampf(reach, 0.5, 8.0)
	for i: int in 8:
		var a: float = TAU * float(i) / 8.0
		if t.map.on_path(x + cos(a) * r, z + sin(a) * r):
			return true
	return false


## true, wenn ein Kreis (x, z, [param reach]) frei von Wasser, Schlucht, Wasserfällen, Siedlung,
## Gebäuden und Basislager ist (und nicht im ebenen Basislager-Kreis liegt).
static func free_at(t: Terrain, x: float, z: float, reach: float) -> bool:
	if x * x + z * z < (Terrain.FLAT_RADIUS + 30.0) ** 2:
		return false
	if SiteKeepout.blocked(x, z, reach):
		return false
	if t.river_distance(x, z) < reach + 4.0:
		return false
	if t.water_depth(x, z) > 0.0 or t.height(x, z) < Terrain.WATER_LEVEL + 0.6:
		return false
	if t.map == null:
		var rv: Vector3 = t.river_frame(x, z)
		if Terrain.lake_mask(rv.x, rv.y) > 0.0:
			return false
	if t.trib.blocks(x, z, reach + 2.0):
		return false
	return not Waterfalls.blocks(t, x, z, reach)


## Abstand zu den Hauptstraßen (Linien aus der Kesselmitte) kleiner als [param gap].
func _near_road(x: float, z: float, gap: float) -> bool:
	var r: float = sqrt(x * x + z * z)
	var th: float = atan2(z, x)
	for s: float in _spokes:
		var d: float = wrapf(th - s, -PI, PI)
		if absf(d) < PI * 0.5 and absf(r * sin(d)) < gap:
			return true
	return false


## Lianen unter der Krone jedes Riesenbaums (gleicher Rang wie der Baum).
func _add_lianas() -> void:
	var giants: Array[Prop] = []
	for p: Prop in props:
		if p.model == "kapok_giant":
			giants.append(p)
	for g: Prop in giants:
		for i: int in GIANT_LIANAS:
			var a: float = g.yaw + 1.3 + PI * i
			var l: Prop = Prop.new()
			l.model = "liana_curtain_14"
			l.x = g.x + cos(a) * LIANA_RADIUS * g.scale
			l.z = g.z + sin(a) * LIANA_RADIUS * g.scale
			l.y = g.y + (LIANA_TOP - LIANA_HANG) * g.scale
			l.yaw = -a
			l.scale = g.scale
			l.forest = true
			props.append(l)


## Ein ruhendes Tier auf manchen großen Felsbrocken.
func _add_animals() -> void:
	var rocks: Array[Prop] = []
	for p: Prop in props:
		if BOULDER_TOPS.has(p.model):
			rocks.append(p)
	var n: int = 0
	for rk: Prop in rocks:
		var h: int = _hash(roundi(rk.x), roundi(rk.z), 991)
		if _u(h, 0) >= ANIMAL_SHARE:
			continue
		var a: Prop = Prop.new()
		a.model = ANIMALS[n % ANIMALS.size()]
		a.x = rk.x
		a.z = rk.z
		a.y = rk.y + BOULDER_TOPS[rk.model] * rk.scale - 0.25
		a.yaw = _u(h, 1) * TAU
		props.append(a)
		n += 1


## Nimmt ein Teil auf und trägt es in die Eimer ein, die seine Baumsperre berührt.
func add(p: Prop) -> void:
	var i: int = props.size()
	props.append(p)
	var b0: Vector2i = _bucket(p.x - p.block, p.z - p.block)
	var b1: Vector2i = _bucket(p.x + p.block, p.z + p.block)
	for bz: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var key: int = _bucket_key(bx, bz)
			if not _buckets.has(key):
				_buckets[key] = PackedInt32Array()
			_buckets[key].append(i)


static func _bucket(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BUCKET), floori(z / BUCKET))


static func _bucket_key(bx: int, bz: int) -> int:
	return ((bx + 0x8000) << 16) | ((bz + 0x8000) & 0xFFFF)


## true, wenn am Punkt kein Baum stehen darf (in der Sperre eines Teils, plus [param margin]).
## Mit [param margin] > 0 zählen auch die Nachbar-Eimer im Umkreis margin (Teile direkt hinter
## einer Eimergrenze).
func blocks(x: float, z: float, margin: float = 0.0) -> bool:
	var m: float = maxf(margin, 0.0)
	var b0: Vector2i = _bucket(x - m, z - m)
	var b1: Vector2i = _bucket(x + m, z + m)
	for bz: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var key: int = _bucket_key(bx, bz)
			if not _buckets.has(key):
				continue
			for i: int in _buckets[key]:
				var p: Prop = props[i]
				var rr: float = p.block + margin
				if (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) < rr * rr:
					return true
	return false


## Indizes der Teile mit Kollision im Umkreis (x, z, [param radius]).
func near(x: float, z: float, radius: float) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var reach: float = radius + MAX_HIT_M
	var b0: Vector2i = _bucket(x - reach, z - reach)
	var b1: Vector2i = _bucket(x + reach, z + reach)
	for bz: int in range(b0.y, b1.y + 1):
		for bx: int in range(b0.x, b1.x + 1):
			var key: int = _bucket_key(bx, bz)
			if not _buckets.has(key):
				continue
			for i: int in _buckets[key]:
				var p: Prop = props[i]
				if p.hit <= 0.0 or out.has(i):
					continue
				var rr: float = p.hit + radius
				if (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) <= rr * rr:
					out.append(i)
	return out


## Zahl der Teile je Modell (Tests, Statistik).
func counts() -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for p: Prop in props:
		out[p.model] = out.get(p.model, 0) + 1
	return out


func _hash(gx: int, gz: int, k: int) -> int:
	var s: int = hash(["jungle", _terrain.seed_value if _terrain != null else 0, k]) & HASH_MASK
	return ForestCells.hash32(gx * 0x1F1F1F1F ^ ForestCells.hash32(gz * 0x2545F491 + s))


static func _f(d: Dictionary, key: String) -> float:
	var v: float = d[key]
	return v


static func _u(h: int, k: int) -> float:
	return ForestCells.hash32(h + k * 0x9E3779B9) / 4294967296.0

class_name NatureSpots
extends RefCounted
## Die aus Paket W2 offenen Teile des Dschungel-Natur-Kits (M5.13 Punkt 2 und 5): Felsbögen
## (Kollision je Bein, man läuft darunter durch), Baumstamm-Brücken (begehbare Fläche über Bach
## und Schlucht), Mangroven am Flussufer und Faultiere in den Würgefeigen. Die Würgefeige selbst
## ist eine gewöhnliche Art von [constant JungleProps.KINDS]. Reine Logik; Lage nur aus Seed und
## [Terrain] (deterministisch), Aufruf aus [method JungleProps.compute] nach den übrigen Arten.
##
## **Baumarten:** Würgefeige, Mangrove und Faultier (sitzt in der Feige) sind Wald-Deko
## ([member JungleProps.Prop.forest]) und verschwinden mit der Rodung wie der Baum an derselben
## Stelle; Felsbögen und Brücken sind Gelände und bleiben stehen (wie Felsen). Alle Teile mit
## Kollision geben ihre Hindernis-Kreise als eigene Teile ohne Modell ab (Beine, Stämme).

## Felsbogen-Arten: Modell, Gitterweite (m), Anteil der Zellen, Radius von/bis (m), Beinabstand
## von der Mitte (m), Beinradius (m), Durchgang (halbe Breite, m). Maße aus dem Manifest des Kits;
## der Durchgang läuft entlang lokal z.
const ARCHES: Array[Dictionary] = [
	{
		"model": "rock_arch_a",
		"cell": 480.0,
		"p": 0.5,
		"r": Vector2(300.0, 1350.0),
		"leg_x": 4.05,
		"leg_r": 2.2,
		"gap": 1.9,
		"glade": 9.0
	},
	{
		"model": "rock_arch_b",
		"cell": 760.0,
		"p": 0.55,
		"r": Vector2(420.0, 1350.0),
		"leg_x": 6.9,
		"leg_r": 3.1,
		"gap": 4.2,
		"glade": 13.0
	},
]
## Biome der Karte, in denen Bögen stehen (Tiefland, Nebelwald, Fels).
const ARCH_BIOMES: PackedInt32Array = [0, 3, 4]
const ARCH_MIN_GAP: float = 220.0
## Baumsperre vor und hinter dem Durchgang (m von der Mitte) und ihr Radius (m).
const ARCH_APPROACH: float = 9.0
const ARCH_APPROACH_R: float = 6.0

## Baumstamm-Brücke: halbe Gehlänge (m, walk_a/walk_b des Kits), Höhen der Enden über dem Fuß,
## halbe Breite der Gehfläche, Plattendicke, Abstand der Proben, Abstand der Brücken (m).
const BRIDGE_HALF: float = 5.4
## Halbe Länge der begehbaren Fläche (m) und größte Stufe zum Ufer (m, Spieler steigt 0,3 m).
const BRIDGE_REACH: float = 6.0
const BRIDGE_STEP_MAX: float = 0.26
const BRIDGE_WALK_A: float = 1.12
const BRIDGE_WALK_B: float = 0.86
const BRIDGE_HALF_WIDTH: float = 0.7
const BRIDGE_SLAB: float = 0.9
const BRIDGE_STEP: float = 5.0
const BRIDGE_SPACING: float = 180.0
const BRIDGE_MAX_COUNT: int = 6
const BRIDGE_MAX_R: float = 1500.0
## Mindesttiefe der Lücke unter der Brücke (m), größter Höhenunterschied der Enden (m) und
## größte Erhebung des Bodens zwischen den Enden über dem niedrigeren Ende (m).
const BRIDGE_MIN_DIP: float = 0.8
const BRIDGE_MAX_DELTA: float = 1.0
const BRIDGE_MAX_RISE: float = 0.3

## Mangrove: Raster (m), Anteil, Abstand zur Wasserlinie von/bis (m), Radius von/bis (m),
## Kollisionsradius und Baumsperre je Stamm (m).
const MANGROVE_CELL: float = 12.0
const MANGROVE_P: float = 0.6
const MANGROVE_SHORE: Vector2 = Vector2(0.3, 4.5)
const MANGROVE_R: Vector2 = Vector2(100.0, 1450.0)
const MANGROVE_HIT: float = 0.9
const MANGROVE_BLOCK: float = 2.4
const MANGROVE_GAP: float = 6.0
## Mindestabstand zu Steg und Dorf-Anleger (m).
const LANDING_CLEAR: float = 60.0

## Faultier: Anteil der Feigen, Abstand zum Stamm (m), Höhe des Astes an der Feige (m).
const SLOTH_SHARE: float = 0.55
const SLOTH_OFFSET: float = 1.1
const SLOTH_SCALE: float = 1.4
const SLOTH_HEIGHT: float = 6.6
const SLOTH_BRANCH: float = 0.567


## Eine begehbare Fläche: Lage und Drehung wie das Modell (Länge entlang lokal x).
class Bridge:
	extends RefCounted
	var x: float = 0.0
	var z: float = 0.0
	var yaw: float = 0.0
	## Oberkante in der Mitte und Steigung je Meter entlang lokal x.
	var top: float = 0.0
	var slope: float = 0.0
	var half_len: float = BRIDGE_REACH
	var half_w: float = BRIDGE_HALF_WIDTH
	var slab: float = BRIDGE_SLAB


## Setzt alle Teile in [param jp] (nach den Gitter-Arten).
static func place(jp: JungleProps) -> void:
	_arches(jp)
	_bridges(jp)
	_mangroves(jp)
	_sloths(jp)


# --- Felsbögen -------------------------------------------------------------------------------


static func _arches(jp: JungleProps) -> void:
	var placed: Array[Vector2] = []
	for k: int in ARCHES.size():
		var kind: Dictionary = ARCHES[k]
		var cell: float = kind["cell"]
		var n: int = ceili(JungleProps.EXTENT / cell)
		for gz: int in range(-n, n):
			for gx: int in range(-n, n):
				var h: int = _hash(jp, gx, gz, 40 + k)
				if _u(h, 0) >= _k(kind, "p"):
					continue
				var x: float = (gx + 0.15 + 0.7 * _u(h, 1)) * cell
				var z: float = (gz + 0.15 + 0.7 * _u(h, 2)) * cell
				if _arch_at(jp, kind, x, z, _u(h, 3), _u(h, 4), placed):
					placed.append(Vector2(x, z))


static func _arch_at(
	jp: JungleProps,
	kind: Dictionary,
	x: float,
	z: float,
	u_yaw: float,
	u_s: float,
	placed: Array[Vector2]
) -> bool:
	var t: Terrain = jp._terrain
	var rr: float = sqrt(x * x + z * z)
	var rng: Vector2 = kind["r"]
	if rr < rng.x or rr > rng.y:
		return false
	if t.map != null and not ARCH_BIOMES.has(t.map.biome_at(x, z)):
		return false
	var s: float = lerpf(0.9, 1.15, u_s)
	var yaw: float = u_yaw * TAU
	var leg_x: float = _k(kind, "leg_x") * s
	var leg_r: float = _k(kind, "leg_r") * s
	var reach: float = leg_x + leg_r + 7.0
	if not JungleProps.free_at(t, x, z, reach) or jp._near_road(x, z, reach + JungleProps.ROAD_GAP):
		return false
	# Auch die Beine und der Durchgang dürfen keinen Weg berühren.
	if JungleProps.on_path_ring(t, x, z, reach):
		return false
	for o: Vector2 in placed:
		if o.distance_to(Vector2(x, z)) < ARCH_MIN_GAP:
			return false
	var side: Vector2 = Vector2(cos(yaw), -sin(yaw))
	var fwd: Vector2 = Vector2(sin(yaw), cos(yaw))
	var c: Vector2 = Vector2(x, z)
	var left: Vector2 = c - side * leg_x
	var right: Vector2 = c + side * leg_x
	var hl: float = t.height(left.x, left.y)
	var hr: float = t.height(right.x, right.y)
	var hc: float = t.height(x, z)
	if absf(hl - hr) > 1.6 or absf(hc - minf(hl, hr)) > 1.8:
		return false
	if t.slope_deg(left.x, left.y) > 30.0 or t.slope_deg(right.x, right.y) > 30.0:
		return false
	if t.slope_deg(x, z) > 22.0 or minf(hl, hr) > Terrain.TREE_LINE - 50.0:
		return false
	# Durchgang und Beine dürfen weder an Felsen noch an anderen großen Teilen anstoßen.
	var spots: Array[Vector2] = [c, left, right, c + fwd * ARCH_APPROACH, c - fwd * ARCH_APPROACH]
	for q: Vector2 in spots:
		if jp.blocks(q.x, q.y, leg_r + 2.0) or JungleProps.on_path_ring(t, q.x, q.y, leg_r):
			return false
	var arch: JungleProps.Prop = JungleProps.Prop.new()
	arch.model = kind["model"]
	arch.x = x
	arch.z = z
	arch.y = minf(hl, hr) - 0.1
	arch.yaw = yaw
	arch.scale = s
	jp.props.append(arch)
	# Kollision und Baumsperre je Bein (ohne Modell), Sperre in der Mitte und vor dem Durchgang.
	for q: Vector2 in [left, right]:
		_solid(jp, "arch_leg", q, leg_r, leg_r + 1.2, hl if q == left else hr)
	_solid(jp, "arch_gap", c, 0.0, _k(kind, "glade") * s, hc)
	for dir: float in [-1.0, 1.0]:
		var q2: Vector2 = c + fwd * ARCH_APPROACH * dir
		_solid(jp, "arch_gap", q2, 0.0, ARCH_APPROACH_R, t.height(q2.x, q2.y))
	return true


## Ein Hindernis-Kreis ohne Modell (Kollision [param hit], Baumsperre [param block]).
static func _solid(
	jp: JungleProps, model: String, at: Vector2, hit: float, block: float, y: float
) -> void:
	var p: JungleProps.Prop = JungleProps.Prop.new()
	p.model = model
	p.x = at.x
	p.z = at.y
	p.y = y
	p.hit = hit
	p.block = block
	jp.add(p)


# --- Baumstamm-Brücken ------------------------------------------------------------------------


static func _bridges(jp: JungleProps) -> void:
	var t: Terrain = jp._terrain
	if t.map == null:
		return
	for s: Dictionary in t.map.streams:
		var pts: PackedVector2Array = s["pts"] as PackedVector2Array
		var since: float = BRIDGE_SPACING
		var carry: float = 0.0
		for i: int in pts.size() - 1:
			var a: Vector2 = pts[i]
			var seg: Vector2 = pts[i + 1] - a
			var seg_len: float = seg.length()
			if seg_len < 1e-6:
				continue
			var dir: Vector2 = seg / seg_len
			var d: float = carry
			while d < seg_len:
				since += BRIDGE_STEP
				if since >= BRIDGE_SPACING and jp.bridges.size() < BRIDGE_MAX_COUNT:
					if _bridge_at(jp, a + dir * d, dir):
						since = 0.0
				d += BRIDGE_STEP
			carry = d - seg_len


## Versucht eine Brücke quer über den Bach bei [param c] (Strömung [param flow]).
static func _bridge_at(jp: JungleProps, c: Vector2, flow: Vector2) -> bool:
	var t: Terrain = jp._terrain
	var r: float = c.length()
	if r > BRIDGE_MAX_R or r < Terrain.FLAT_RADIUS + 40.0:
		return false
	var side: Vector2 = flow.orthogonal().normalized()
	var pa: Vector2 = c - side * BRIDGE_HALF
	var pb: Vector2 = c + side * BRIDGE_HALF
	var ha: float = t.height(pa.x, pa.y)
	var hb: float = t.height(pb.x, pb.y)
	if absf(ha - hb) > BRIDGE_MAX_DELTA:
		return false
	var low: float = minf(ha, hb)
	var bed: float = INF
	var peak: float = -INF
	for i: int in range(-6, 7):
		var q: Vector2 = c + side * (BRIDGE_HALF * i / 6.0)
		var hq: float = t.height(q.x, q.y)
		bed = minf(bed, hq)
		if absi(i) < 6:
			peak = maxf(peak, hq)
	if low - bed < BRIDGE_MIN_DIP or peak > low + BRIDGE_MAX_RISE:
		return false
	for q: Vector2 in [pa, pb, c]:
		if SiteKeepout.blocked(q.x, q.y, 6.0) or Waterfalls.blocks(t, q.x, q.y, 8.0):
			return false
		if t.slope_deg(q.x, q.y) > 38.0 and q != c:
			return false
	for o: Bridge in jp.bridges:
		if Vector2(o.x, o.z).distance_to(c) < BRIDGE_SPACING * 0.5:
			return false
	# Modell-+x zeigt zum niedrigeren Ufer (der Stamm fällt dorthin leicht ab).
	var yaw: float = atan2(-(pb - pa).y, (pb - pa).x)
	var a_end: float = ha
	var b_end: float = hb
	if hb > ha:
		yaw += PI
		a_end = hb
		b_end = ha
	var slope: float = (BRIDGE_WALK_B - BRIDGE_WALK_A) / (2.0 * BRIDGE_HALF)
	var model_top: float = 0.5 * (BRIDGE_WALK_A + BRIDGE_WALK_B)
	var base_y: float = 0.5 * (a_end + b_end) + 0.12 - model_top
	# Die Fläche schließt an beiden Ufern ohne hohe Stufe an, die Enden stehen an Land.
	var along: Vector2 = Vector2(cos(yaw), -sin(yaw))
	for sg: float in [-1.0, 1.0]:
		var e: Vector2 = c + along * sg * BRIDGE_REACH
		var end_top: float = base_y + model_top + slope * sg * BRIDGE_REACH
		if absf(end_top - t.height(e.x, e.y)) > BRIDGE_STEP_MAX or t.water_depth(e.x, e.y) > 0.0:
			return false
	var prop: JungleProps.Prop = JungleProps.Prop.new()
	prop.model = "log_bridge"
	prop.x = c.x
	prop.z = c.y
	prop.y = base_y
	prop.yaw = yaw
	jp.props.append(prop)
	var br: Bridge = Bridge.new()
	br.x = c.x
	br.z = c.y
	br.yaw = yaw
	br.top = base_y + model_top
	br.slope = slope
	jp.bridges.append(br)
	# Baumsperre entlang des Stammes und an den Enden.
	for k: int in range(-2, 3):
		var q: Vector2 = c + side * (BRIDGE_HALF * 0.5 * k)
		_solid(jp, "bridge_clear", q, 0.0, 5.0, t.height(q.x, q.y))
	return true


## Begehbare Flächen aller Brücken im [WallBoxes]-Format; Koordinaten um ([param ox], [param oz])
## verschoben (Render-Ursprung). Das Spiel hängt sie an die Flächen der Gebäude an.
static func floors(jp: JungleProps, ox: float, oz: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for b: Bridge in jp.bridges:
		var base: float = b.top - b.slab
		WallBoxes.add_ramp(
			out, b.x - ox, b.z - oz, b.half_len, b.half_w, b.yaw, b.top, b.slope, 0.0, base, b.slab
		)
	return out


# --- Mangroven -------------------------------------------------------------------------------


static func _mangroves(jp: JungleProps) -> void:
	var t: Terrain = jp._terrain
	var map: TerrainMap = t.map
	if map == null:
		return
	var n: int = ceili(JungleProps.EXTENT / MANGROVE_CELL)
	var jetty: Vector3 = map.points.get("jetty_base", Vector3(0.0, 0.0, -51.0))
	var landing: Vector3 = map.points.get("village_landing", Vector3(-616.5, 0.0, 192.4))
	var placed: Array[Vector2] = []
	for gz: int in range(-n, n):
		for gx: int in range(-n, n):
			var h: int = _hash(jp, gx, gz, 61)
			if _u(h, 0) >= MANGROVE_P:
				continue
			var x: float = (gx + 0.1 + 0.8 * _u(h, 1)) * MANGROVE_CELL
			var z: float = (gz + 0.1 + 0.8 * _u(h, 2)) * MANGROVE_CELL
			var r: float = sqrt(x * x + z * z)
			if r < MANGROVE_R.x or r > MANGROVE_R.y:
				continue
			if Vector2(x - jetty.x, z - jetty.z).length() < LANDING_CLEAR:
				continue
			if Vector2(x - landing.x, z - landing.z).length() < LANDING_CLEAR:
				continue
			var sd: float = map.shore_distance(x, z)
			if sd < MANGROVE_SHORE.x or sd > MANGROVE_SHORE.y:
				continue
			if not _mangrove_ground(t, map, x, z):
				continue
			var spot: Vector2 = Vector2(x, z)
			var ok: bool = true
			for o: Vector2 in placed:
				if o.distance_to(spot) < MANGROVE_GAP:
					ok = false
					break
			if not ok or jp.blocks(x, z, MANGROVE_BLOCK):
				continue
			var m: JungleProps.Prop = JungleProps.Prop.new()
			m.model = "mangrove_roots"
			m.x = x
			m.z = z
			# Das Modell liegt mit z = 0 auf der Wasserlinie: die Wurzeln reichen etwas hinein.
			m.y = maxf(t.height(x, z) - 0.25, Terrain.WATER_LEVEL - 0.15)
			m.yaw = _u(h, 3) * TAU
			m.scale = lerpf(0.85, 1.25, _u(h, 4))
			m.hit = MANGROVE_HIT * m.scale
			m.block = MANGROVE_BLOCK * m.scale
			m.forest = true
			jp.add(m)
			placed.append(spot)


## Uferboden für Mangroven: Land (kein Wasser), kein Sand, Weg oder Fels, kein Fremdbereich.
static func _mangrove_ground(t: Terrain, map: TerrainMap, x: float, z: float) -> bool:
	if t.water_depth(x, z) > 0.0 or SiteKeepout.blocked(x, z, 4.0):
		return false
	if map.on_path(x, z) or map.mask_at(TerrainMap.MASK_SAND, x, z) > 100:
		return false
	if map.mask_at(TerrainMap.MASK_ROCK, x, z) > 100:
		return false
	var biome: int = map.biome_at(x, z)
	if biome >= TerrainMap.BIOME_ROCK:
		return false
	return t.slope_deg(x, z) <= 20.0 and not Waterfalls.blocks(t, x, z, 4.0)


# --- Faultiere -------------------------------------------------------------------------------


## Ein Faultier an einem Ast der Würgefeigen (sehr langsames Schaukeln im Shader).
static func _sloths(jp: JungleProps) -> void:
	var figs: Array[JungleProps.Prop] = []
	for p: JungleProps.Prop in jp.props:
		if p.model == "strangler_fig":
			figs.append(p)
	for f: JungleProps.Prop in figs:
		var h: int = _hash(jp, roundi(f.x), roundi(f.z), 77)
		if _u(h, 0) >= SLOTH_SHARE:
			continue
		var a: float = _u(h, 1) * TAU
		var sl: JungleProps.Prop = JungleProps.Prop.new()
		sl.model = "sloth_hanging"
		sl.x = f.x + cos(a) * SLOTH_OFFSET * f.scale
		sl.z = f.z + sin(a) * SLOTH_OFFSET * f.scale
		sl.y = f.y + SLOTH_HEIGHT * f.scale - SLOTH_BRANCH * SLOTH_SCALE
		# Der Ast (lokal x) zeigt vom Stamm weg.
		sl.yaw = -a
		sl.scale = SLOTH_SCALE
		sl.forest = true
		jp.props.append(sl)


static func _k(d: Dictionary, key: String) -> float:
	var v: float = d[key]
	return v


static func _hash(jp: JungleProps, gx: int, gz: int, k: int) -> int:
	return jp._hash(gx, gz, k)


static func _u(h: int, k: int) -> float:
	return JungleProps._u(h, k)

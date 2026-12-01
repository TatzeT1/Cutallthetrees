class_name CrewNav
extends RefCounted
## Wo Crews gehen und fahren dürfen (Playtest-Runde 2, Paket A, A2: „Crew-Fahrzeuge fahren
## wirr durch die Welt“). Reine Logik, keine Nodes: Ein Punkt ist befahrbar, wenn er gerodet ist
## (Rang des Rodungsmusters unter der Front; nur für Fahrzeuge, Menschen gehen auch zwischen
## den Stämmen), nicht im Wasser liegt, nicht zu steil ist und in keinem Gebäude, keiner
## Werks-Maschine und keinem geparkten Fahrzeug ([WallBoxes]) steht. Fahrzeuge brauchen dazu
## Abstand zum Waldrand und zu Wänden ([member Profile.forest_margin], [member Profile.clearance]).
##
## Rang, Wassertiefe und Steigung hängen nur vom Ort ab und werden je Meter-Feld
## zwischengespeichert; die Front ([member felled]) und die Wände setzt die Darstellung.

## Rasterweite (m) des Zwischenspeichers und seine Höchstgröße (danach wird geleert).
const CACHE_CELL: float = 1.0
const CACHE_MAX: int = 200000
## Fächer (m) für die Wände: Jede Prüfung sieht nur die Rechtecke ihres Fachs an; dazu der
## größte Abstand, mit dem geprüft wird.
const WALL_BUCKET: float = 8.0
const WALL_REACH: float = 3.0


## Kennwerte einer Bewegungsart.
class Profile:
	extends RefCounted
	## Abstand (m) zu Wänden, größte Steigung (Grad), größte Wassertiefe (m).
	var clearance: float = 0.4
	var max_slope: float = 34.0
	var max_water: float = 0.25
	## Abstand (m) zum Waldrand; negativ = darf durch den Wald (Menschen gehen zwischen den
	## Stämmen, Fahrzeuge nicht).
	var forest_margin: float = -1.0

	static func make(
		p_clearance: float, p_slope: float, p_water: float, p_forest: float = -1.0
	) -> Profile:
		var p: Profile = Profile.new()
		p.clearance = p_clearance
		p.max_slope = p_slope
		p.max_water = p_water
		p.forest_margin = p_forest
		return p


var pattern: ClearingPattern = null
var terrain: Terrain = null
## Gefällte Bäume, bis zu denen gerodet ist (Rang darunter = frei).
var felled: float = 0.0
## Wände (Welt-x/z, [WallBoxes]); nach dem Ändern [method set_walls] aufrufen.
var walls: PackedFloat32Array = PackedFloat32Array()

var _rank: Dictionary[int, float] = {}
var _buckets: Dictionary[int, PackedFloat32Array] = {}
var _ground: Dictionary[int, Vector2] = {}


func _init(p_pattern: ClearingPattern = null, p_terrain: Terrain = null) -> void:
	pattern = p_pattern
	terrain = p_terrain


## Profil für die Crew-Art [param kind]: Menschen gehen auch über Böschungen, Maschinen
## brauchen Platz und flachen, trockenen Boden; Drohnen fliegen (alles frei).
static func profile_for(kind: CrewPlan.Kind) -> Profile:
	match kind:
		CrewPlan.Kind.BULLDOZER:
			return Profile.make(2.2, 26.0, 0.1, 0.6)
		CrewPlan.Kind.HARVESTER:
			return Profile.make(2.4, 24.0, 0.1, 1.0)
		CrewPlan.Kind.TRUCK, CrewPlan.Kind.CONVOY:
			return Profile.make(1.2, 22.0, 0.05, 1.2)
		CrewPlan.Kind.MECH:
			return Profile.make(1.6, 34.0, 0.6)
		CrewPlan.Kind.DRONE:
			return Profile.make(0.0, 90.0, INF)
	return Profile.make(0.35, 34.0, 0.25)


## true, wenn [param p] (Welt-x/z) für [param prof] befahrbar ist.
func passable(p: Vector2, prof: Profile) -> bool:
	if prof.max_water == INF:
		return true
	var fm: float = prof.forest_margin
	if fm >= 0.0:
		if not _cleared(p):
			return false
		# Fahrzeuge: auch der Rand ihrer Grundfläche muss gerodet sein.
		for o: Vector2 in [
			Vector2(fm, 0.0), Vector2(-fm, 0.0), Vector2(0.0, fm), Vector2(0.0, -fm)
		]:
			if fm > 0.0 and not _cleared(p + o):
				return false
	var c: float = prof.clearance
	var g: Vector2 = _ground_at(p)
	if g.x > prof.max_water or g.y > prof.max_slope:
		return false
	if _buckets.is_empty():
		return true
	var b: int = _bucket_key(floori(p.x / WALL_BUCKET), floori(p.y / WALL_BUCKET))
	return not _buckets.has(b) or not WallBoxes.hits(_buckets[b], p, c)


## Befahrbarkeit als [Callable] `func(p: Vector2) -> bool` für [CrewRoute].
func checker(prof: Profile) -> Callable:
	return func(p: Vector2) -> bool: return passable(p, prof)


## Wände (Welt-x/z, [WallBoxes]) übernehmen und in Fächer sortieren.
func set_walls(list: PackedFloat32Array) -> void:
	walls = list
	_buckets.clear()
	for i: int in WallBoxes.count(list):
		var o: int = i * WallBoxes.STRIDE
		var reach: float = Vector2(list[o + 2], list[o + 3]).length() + WALL_REACH
		var x0: int = floori((list[o] - reach) / WALL_BUCKET)
		var x1: int = floori((list[o] + reach) / WALL_BUCKET)
		var z0: int = floori((list[o + 1] - reach) / WALL_BUCKET)
		var z1: int = floori((list[o + 1] + reach) / WALL_BUCKET)
		for bx: int in range(x0, x1 + 1):
			for bz: int in range(z0, z1 + 1):
				var k: int = _bucket_key(bx, bz)
				if not _buckets.has(k):
					_buckets[k] = PackedFloat32Array()
				_buckets[k].append_array(list.slice(o, o + WallBoxes.STRIDE))


## Rechtecke einer [WallBoxes]-Liste um ([param dx], [param dz]) verschieben (lokal → Welt).
static func shifted(list: PackedFloat32Array, dx: float, dz: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = list.duplicate()
	for i: int in WallBoxes.count(out):
		out[i * WallBoxes.STRIDE] += dx
		out[i * WallBoxes.STRIDE + 1] += dz
	return out


## Zahl der zwischengespeicherten Felder (Tests).
func cache_size() -> int:
	return _rank.size() + _ground.size()


func _cleared(p: Vector2) -> bool:
	if pattern == null:
		return true
	# Siedlung, Flugfeld und Werksgelände tragen nie Wald.
	if (
		Terrain.in_settlement(p.x, p.y)
		or Fleet.on_base_pad(p.x, p.y)
		or FactoryVisual.in_site(p.x, p.y)
	):
		return true
	var k: int = _key(p)
	var r: float = 0.0
	if _rank.has(k):
		r = _rank[k]
	else:
		if _rank.size() > CACHE_MAX:
			_rank.clear()
		r = pattern.rank(_snap(p)) if pattern.is_forest_land(_snap(p)) else -1.0
		_rank[k] = r
	return r < felled


## Wassertiefe (x) und Steigung in Grad (y) am Feld von [param p].
func _ground_at(p: Vector2) -> Vector2:
	if terrain == null:
		return Vector2.ZERO
	var k: int = _key(p)
	if _ground.has(k):
		return _ground[k]
	if _ground.size() > CACHE_MAX:
		_ground.clear()
	var q: Vector2 = _snap(p)
	var g: Vector2 = Vector2(terrain.water_depth(q.x, q.y), terrain.slope_deg(q.x, q.y))
	_ground[k] = g
	return g


static func _snap(p: Vector2) -> Vector2:
	return Vector2(
		(floorf(p.x / CACHE_CELL) + 0.5) * CACHE_CELL, (floorf(p.y / CACHE_CELL) + 0.5) * CACHE_CELL
	)


static func _bucket_key(bx: int, bz: int) -> int:
	return ((bx + (1 << 20)) << 22) | (bz + (1 << 20))


static func _key(p: Vector2) -> int:
	var ix: int = floori(p.x / CACHE_CELL) + (1 << 23)
	var iz: int = floori(p.y / CACHE_CELL) + (1 << 23)
	return (ix << 24) | iz

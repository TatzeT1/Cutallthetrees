class_name FactoryHarbor
extends RefCounted
## Hafen des Werks (M5.11 Teil 1; `docs/HOLZWIRTSCHAFT.md` 4.4, 5.1): die Lage des Kais am Fluss
## ([method quay], deterministisch aus Seed und Gelände) und das Schiff als Zustandsautomat
## ([class Ship]: Anlegen, Beladen, Ablegen). Das Schiff bekommt seine Ladung von den Lieferwagen
## (`arrive` am Markt „harbor“); bezahlt wird bei Ankunft des Wagens, das Schiff ist reine
## Anschauung samt Statistik und ändert kein Geld. Alles ganzzahlig in Takten, ohne Nodes.

## Phasen des Schiffs.
const AWAY: int = 0
const DOCKING: int = 1
const LOADING: int = 2
const DEPARTING: int = 3
## Wasser ab dieser Tiefe (m) gilt als Fluss; Schrittweite der Suche (m) und Richtungen.
const WATER_M: float = 1.0
const SCAN_STEP_M: float = 10.0
const SCAN_DIRS: int = 72
## Werksmitte (Welt x, z), von der aus der nächste Flussabschnitt gesucht wird.
const SEARCH_FROM: Vector2 = Vector2(160.0, 118.0)

static var _cache: Dictionary[int, Quay] = {}


## Lage des Kais: [member shore] am Ufer, [member dir] zeigt vom Ufer ins Wasser (normiert),
## [member along] verläuft am Ufer entlang (Flussrichtung des Schiffs).
class Quay:
	extends RefCounted
	var found: bool = false
	var shore: Vector2 = Vector2.ZERO
	var dir: Vector2 = Vector2(0.0, -1.0)

	func along() -> Vector2:
		return dir.orthogonal()

	## Anfahrt der Lieferwagen: ein Stück hinter dem Ufer an Land.
	func approach(back_m: float) -> Vector2:
		return shore - dir * back_m


## Kai für den Seed [param seed_value]: zuerst die nächste Wasserstelle um [constant SEARCH_FROM]
## (Strahlen im festen Raster, kleinste Entfernung, Gleichstand kleinster Winkel), dann das Ufer
## auf einen Meter genau. Die Wasserstrecke hinter dem Ufer muss [member
## DefsLogistics.LogisticsDef.quay_water_m] tief genug sein (kein Bach). Ohne Fluss in Reichweite
## [member Quay.found] = false und Ersatzlage bei [constant SEARCH_FROM].
static func quay(seed_value: int, lg: DefsLogistics.LogisticsDef) -> Quay:
	var key: int = seed_value * 4 + (1 if Terrain.use_map else 0)
	if _cache.has(key):
		return _cache[key]
	var t: Terrain = Terrain.shared(seed_value)
	var q: Quay = Quay.new()
	q.shore = SEARCH_FROM
	var best: float = INF
	for a: int in SCAN_DIRS:
		var dir: Vector2 = Vector2.from_angle(float(a) * TAU / float(SCAN_DIRS))
		var r: float = SCAN_STEP_M
		while r <= float(lg.quay_scan_m) and r < best:
			var at: Vector2 = SEARCH_FROM + dir * r
			if t.water_depth(at.x, at.y) > WATER_M:
				var shore: Vector2 = _shore(t, SEARCH_FROM + dir * (r - SCAN_STEP_M), dir)
				if _wide_enough(t, shore, dir, float(lg.quay_water_m)):
					best = r
					q.found = true
					q.shore = shore
					q.dir = dir
				break
			r += SCAN_STEP_M
	_cache[key] = q
	return q


## Verwirft den Zwischenspeicher (Tests, Wechsel von Terrain-Karte und Formel).
static func reset_cache() -> void:
	_cache.clear()


## Letzter trockener Punkt auf dem Strahl ab [param from] in Richtung [param dir] (Meterraster).
static func _shore(t: Terrain, from: Vector2, dir: Vector2) -> Vector2:
	var at: Vector2 = from
	for _i: int in int(SCAN_STEP_M) + 1:
		var nxt: Vector2 = at + dir
		if t.water_depth(nxt.x, nxt.y) > WATER_M:
			break
		at = nxt
	return at


static func _wide_enough(t: Terrain, shore: Vector2, dir: Vector2, need_m: float) -> bool:
	var d: float = 2.0
	while d <= need_m:
		var at: Vector2 = shore + dir * d
		if t.water_depth(at.x, at.y) <= WATER_M * 0.5:
			return false
		d += 2.0
	return true


## Zustand des Schiffs: Phase, Rest-Takte der Phase, Liegezeit, wartende und geladene Teile,
## insgesamt verschiffte Teile.
class Ship:
	extends RefCounted
	var phase: int = AWAY
	var rest: int = 0
	var dwell: int = 0
	var pending: int = 0
	var loaded: int = 0
	var shipped: int = 0

	## true im Ausgangszustand (steht nicht im Spielstand).
	func is_idle() -> bool:
		return phase == AWAY and rest == 0 and pending == 0 and shipped == 0

	## [param n] Teile sind am Kai angekommen und warten aufs Schiff.
	func deliver(n: int) -> void:
		pending += maxi(n, 0)

	## Ein Takt.
	func step(lg: DefsLogistics.LogisticsDef) -> void:
		match phase:
			AWAY:
				if rest > 0:
					rest -= 1
				if rest <= 0 and pending > 0:
					phase = DOCKING
					rest = lg.ship_dock_ticks
			DOCKING:
				rest -= 1
				if rest <= 0:
					phase = LOADING
					dwell = 0
					rest = 0
			LOADING:
				dwell += 1
				var n: int = mini(pending, lg.ship_load_per_tick)
				pending -= n
				loaded += n
				var done: bool = pending == 0 and dwell >= lg.ship_dwell_ticks
				if done or dwell >= lg.ship_max_dwell_ticks:
					phase = DEPARTING
					rest = lg.ship_depart_ticks
			DEPARTING:
				rest -= 1
				if rest <= 0:
					shipped += loaded
					loaded = 0
					phase = AWAY
					rest = lg.ship_away_ticks

	func to_array() -> Array:
		return [phase, rest, dwell, pending, loaded, shipped]

	## Tolerant: ungültige Eingaben ergeben den Ausgangszustand.
	static func from_array(v: Variant) -> Ship:
		var s: Ship = Ship.new()
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 6:
			return s
		var a: Array = v
		s.phase = clampi(FactoryMap.as_int(a[0]), AWAY, DEPARTING)
		s.rest = maxi(FactoryMap.as_int(a[1]), 0)
		s.dwell = maxi(FactoryMap.as_int(a[2]), 0)
		s.pending = maxi(FactoryMap.as_int(a[3]), 0)
		s.loaded = maxi(FactoryMap.as_int(a[4]), 0)
		s.shipped = maxi(FactoryMap.as_int(a[5]), 0)
		return s

	## Fortschritt 0 … 1 der Anfahrt bzw. Abfahrt (für die Darstellung).
	func progress(lg: DefsLogistics.LogisticsDef) -> float:
		match phase:
			DOCKING:
				return 1.0 - float(rest) / float(maxi(lg.ship_dock_ticks, 1))
			DEPARTING:
				return 1.0 - float(rest) / float(maxi(lg.ship_depart_ticks, 1))
			LOADING:
				return 1.0
		return 0.0

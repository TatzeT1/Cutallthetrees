class_name FactoryLogistics
extends RefCounted
## Logistik des Werks (M5.9 Teil 1, Paket C; Konzept `docs/HOLZWIRTSCHAFT.md` 1.2, 1.4, 4.3–4.4, 5):
## Straßengraph und kürzester Weg ([method route]), Verkaufswert einer Ware ([method market_value]),
## Rohholz-Überlauf der Annahme ([method overflow_split]), Lkw-Routen ([class Route]) samt
## Durchsatz für den Planungsrechner und der Lieferwagen als Zustandsautomat ([class Vehicle]).
##
## Der Core kennt keine Welt: Der Straßengraph ([class RoadGraph]) wird vom Aufrufer gebaut (Werks-
## siedlung, Hauptstraßen aus `CrewPlan.truck_route`) und trägt ganzzahlige Längen in cm. Ein
## Fahrzeug ist nur `(Phase, Rest-Takte, Ladung)`; die Darstellung interpoliert auf der Polylinie
## des Wegs. Die Item-Simulation (Paket B) reicht über [class Dock] ihre Stationspuffer und die
## Kasse herein. Alles ganzzahlig und deterministisch, ohne Nodes.
##
## Fahrzeugdaten (Lieferwagen, Abschnitt 4.4) stehen als Konstanten hier, bis Paket D sie nach
## `balance.json` bringt.

## Ladung eines Lieferwagens (Teile).
const VAN_CAPACITY: int = 48
## Tempo auf der Straße und im Gelände in cm/s (14 bzw. 6 m/s).
const SPEED_ROAD_CMS: int = 1400
const SPEED_OFF_CMS: int = 600
## Ladezeit je Teil in Takten (0,1 s bei 10 Hz).
const LOAD_TICKS_PER_ITEM: int = 1
## Abfahrt nach so vielen Sekunden Wartezeit mit mindestens einem Teil.
const WAIT_DEPART_S: int = 30
## Markt-IDs.
const MARKET_TRADER: String = "trader"
const MARKET_HARBOR: String = "harbor"
## Ablehnungsgründe einer Route.
const ROUTE_OK: String = ""
const ROUTE_NO_MARKET: String = "no_market"
const ROUTE_NO_PATH: String = "no_path"
const ROUTE_NO_TRUCKS: String = "no_trucks"


## Straßengraph: Knoten mit Lage in Metern, Kanten mit Länge in cm; `road` = befestigt.
class RoadGraph:
	extends RefCounted
	var _pos: Dictionary[int, Vector2] = {}
	var _ids: PackedInt32Array = []
	## Kanten je Knoten: [Nachbar, Länge cm, Straße 0/1] (je Richtung).
	var _adj: Dictionary[int, Array] = {}

	func add_node(id: int, pos: Vector2) -> void:
		if not _pos.has(id):
			_ids.insert(_ids.bsearch(id), id)
			_adj[id] = []
		_pos[id] = pos

	## Kante zwischen [param a] und [param b] mit [param len_cm] (< 0: Luftlinie der Knoten).
	func add_edge(a: int, b: int, road: bool, len_cm: int = -1) -> bool:
		if not _pos.has(a) or not _pos.has(b) or a == b:
			return false
		var l: int = len_cm
		if l < 0:
			l = roundi(_pos[a].distance_to(_pos[b]) * 100.0)
		(_adj[a] as Array).append([b, l, 1 if road else 0])
		(_adj[b] as Array).append([a, l, 1 if road else 0])
		return true

	func has_node(id: int) -> bool:
		return _pos.has(id)

	func node_count() -> int:
		return _ids.size()

	func node_ids() -> PackedInt32Array:
		return _ids

	func position(id: int) -> Vector2:
		return _pos.get(id, Vector2.ZERO)

	func edges_of(id: int) -> Array:
		return _adj.get(id, [])

	## Einfacher Graph Station (0) → Straße (1) → Markt (2): [param off_m] Gelände bis zur Straße,
	## [param road_m] Straße bis zum Markt.
	static func line(off_m: float, road_m: float) -> RoadGraph:
		var g: RoadGraph = RoadGraph.new()
		g.add_node(0, Vector2.ZERO)
		g.add_node(1, Vector2(off_m, 0.0))
		g.add_node(2, Vector2(off_m + road_m, 0.0))
		g.add_edge(0, 1, false)
		g.add_edge(1, 2, true)
		return g


## Weg im Graphen: Knotenfolge und Längen (cm), getrennt nach Straße und Gelände.
class Path:
	extends RefCounted
	var nodes: PackedInt32Array = []
	var road_cm: int = 0
	var off_cm: int = 0

	func length_cm() -> int:
		return road_cm + off_cm

	## Fahrzeit in Takten (aufgerundet) bei [param tick_hz] Takten je Sekunde.
	func ticks(tick_hz: int) -> int:
		var num: int = road_cm * tick_hz * SPEED_OFF_CMS + off_cm * tick_hz * SPEED_ROAD_CMS
		var den: int = SPEED_ROAD_CMS * SPEED_OFF_CMS
		return maxi(ceili(float(num) / float(den)), 1)


## Eine Lkw-Route (Abschnitt 4.4): Start-Station, Markt, Zahl der Lieferwagen und der Weg.
class Route:
	extends RefCounted
	var station_id: int = 0
	var market: String = MARKET_TRADER
	var trucks: int = 1
	var path: Path = null

	static func make(p_station: int, p_market: String, p_trucks: int, p_path: Path) -> Route:
		var r: Route = Route.new()
		r.station_id = p_station
		r.market = p_market
		r.trucks = p_trucks
		r.path = p_path
		return r

	## Einfache Fahrzeit (eine Richtung) in Takten; ohne Weg 0.
	func one_way_ticks(tick_hz: int) -> int:
		return path.ticks(tick_hz) if path != null else 0

	## Umlaufzeit eines vollen Wagens in Takten: Beladen, hin, zurück (Entladen kostet nichts,
	## bezahlt wird bei Ankunft).
	func round_ticks(tick_hz: int) -> int:
		return VAN_CAPACITY * LOAD_TICKS_PER_ITEM + 2 * one_way_ticks(tick_hz)

	## Durchsatz in Teilen je Sekunde: alle Wagen voll im Dauerlauf, höchstens ein Teil je Takt
	## beim Beladen.
	func items_per_s(tick_hz: int) -> float:
		if trucks <= 0 or path == null:
			return 0.0
		var rt: int = round_ticks(tick_hz)
		var per_van: float = float(VAN_CAPACITY * tick_hz) / float(maxi(rt, 1))
		return minf(per_van * float(trucks), float(tick_hz) / float(LOAD_TICKS_PER_ITEM))

	## "" oder der Grund, warum die Route nicht fahren kann.
	func problem(fd: DefsFactory3.Factory3Def, unlocked_harbor: bool = true) -> String:
		var m: DefsFactory3.MarketDef = fd.market(market)
		if m == null or (m.unlock != "" and not unlocked_harbor):
			return ROUTE_NO_MARKET
		if path == null:
			return ROUTE_NO_PATH
		return ROUTE_NO_TRUCKS if trucks <= 0 else ROUTE_OK


## Schnittstelle zur Item-Simulation (Paket B): Stationspuffer und Kasse. Die Basisklasse ist
## ein einfacher Speicher für Tests und den Simulator ([method deposit] füllt einen Puffer).
class Dock:
	extends RefCounted
	## Kasse je Markt und Gut (Mengen), Erlös gesamt.
	var sold: Dictionary[String, int] = {}
	var revenue: float = 0.0
	var fd: DefsFactory3.Factory3Def = null
	## Preis-Multiplikator (Bäume je Los stecken schon im Etikett).
	var price_mult: float = 1.0
	var _goods: Dictionary[int, PackedInt32Array] = {}
	var _tags: Dictionary[int, PackedByteArray] = {}

	## Legt ein Teil (Gut-Index, Etikett) in den Puffer der Station [param station_id].
	func deposit(station_id: int, good: int, tag: int) -> void:
		if not _goods.has(station_id):
			_goods[station_id] = PackedInt32Array()
			_tags[station_id] = PackedByteArray()
		var g: PackedInt32Array = _goods[station_id]
		g.append(good)
		_goods[station_id] = g
		var t: PackedByteArray = _tags[station_id]
		t.append(tag)
		_tags[station_id] = t

	func available(station_id: int) -> int:
		return (_goods[station_id] as PackedInt32Array).size() if _goods.has(station_id) else 0

	## Entnimmt bis zu [param n] Teile (Reihenfolge der Ablage) und hängt sie an die Listen.
	func take(station_id: int, n: int, goods: PackedInt32Array, tags: PackedByteArray) -> int:
		var have: int = available(station_id)
		var k: int = mini(n, have)
		if k <= 0:
			return 0
		var g: PackedInt32Array = _goods[station_id]
		var t: PackedByteArray = _tags[station_id]
		for i: int in k:
			goods.append(g[i])
			tags.append(t[i])
		_goods[station_id] = g.slice(k)
		_tags[station_id] = t.slice(k)
		return k

	## Eine Ladung von [param n] Teilen ist am Markt [param market] angekommen (nach [method pay]);
	## der Hafen reicht sie ans Schiff weiter ([FactoryWorks.WorksDock]). Hier ohne Wirkung.
	func arrive(_market: String, _n: int) -> void:
		pass

	## Bezahlt eine Ladung am Markt [param market]; gibt den Erlös zurück.
	func pay(market: String, goods: PackedInt32Array, tags: PackedByteArray) -> float:
		var total: float = 0.0
		for i: int in goods.size():
			var item: DefsFactory3.ItemDef = fd.items[goods[i]] if fd != null else null
			if item == null:
				continue
			total += FactoryLogistics.market_value(fd, item.id, tags[i], market) * price_mult
			var key: String = "%s:%s" % [market, item.id]
			sold[key] = sold.get(key, 0) + 1
		revenue += total
		return total


## Ein Lieferwagen (Abschnitt 4.4): im Core nur Phase, Rest-Takte und Ladung.
class Vehicle:
	extends RefCounted
	const LOADING: int = 0
	const DRIVE_OUT: int = 1
	const DRIVE_BACK: int = 2

	var route: Route = null
	var phase: int = LOADING
	## Rest-Takte der Fahrt bzw. Wartezeit seit Beginn des Beladens.
	var rest: int = 0
	var waited: int = 0
	var load_acc: int = 0
	## Laufzeit (nicht gespeichert): Tempo-Zuschlag der Station in Promille (Disponent,
	## [StaffEffects], M6 Teil 3): kürzere Fahrten und früherer Aufbruch, allein aus Ganzzahlen.
	var speed_pm: int = 0
	var goods: PackedInt32Array = []
	var tags: PackedByteArray = []
	## Statistik: Fahrten und gelieferte Teile.
	var trips: int = 0
	var delivered: int = 0

	static func make(p_route: Route) -> Vehicle:
		var v: Vehicle = Vehicle.new()
		v.route = p_route
		return v

	func load_count() -> int:
		return goods.size()

	## Ein Takt. [param sim] ist die Gegenstelle ([class Dock]); [param tick_hz] Takte je s.
	func step(sim: Dock, tick_hz: int) -> void:
		if route == null or route.path == null:
			return
		match phase:
			LOADING:
				_load(sim, tick_hz)
			DRIVE_OUT:
				rest -= 1
				if rest <= 0:
					sim.pay(route.market, goods, tags)
					sim.arrive(route.market, goods.size())
					delivered += goods.size()
					goods = PackedInt32Array()
					tags = PackedByteArray()
					trips += 1
					phase = DRIVE_BACK
					rest = _leg(tick_hz)
			DRIVE_BACK:
				rest -= 1
				if rest <= 0:
					phase = LOADING
					waited = 0
					load_acc = 0

	## Fahrzeit einer Strecke in Takten mit dem Tempo-Zuschlag der Station.
	func _leg(tick_hz: int) -> int:
		return maxi(FactoryNodes.idiv(route.one_way_ticks(tick_hz) * 1000, 1000 + speed_pm), 1)

	func _load(sim: Dock, tick_hz: int) -> void:
		waited += 1
		load_acc += 1
		if load_acc >= LOAD_TICKS_PER_ITEM and goods.size() < VAN_CAPACITY:
			if sim.take(route.station_id, 1, goods, tags) > 0:
				load_acc = 0
		var full: bool = goods.size() >= VAN_CAPACITY
		var patient: bool = (
			waited * (1000 + speed_pm) >= WAIT_DEPART_S * tick_hz * 1000 and not goods.is_empty()
		)
		if full or patient:
			phase = DRIVE_OUT
			rest = _leg(tick_hz)


# --- Weg und Wert ------------------------------------------------------------------------------


## Kürzester Weg von [param a] nach [param b] (Dijkstra über die Länge in cm, Gleichstand nach
## Knoten-ID) oder null, wenn es keinen gibt.
static func route(graph: RoadGraph, a: int, b: int) -> Path:
	if graph == null or not graph.has_node(a) or not graph.has_node(b):
		return null
	var inf: int = 2147483647
	var dist: Dictionary[int, int] = {}
	var prev: Dictionary[int, int] = {}
	var edge_road: Dictionary[int, int] = {}
	var done: Dictionary[int, bool] = {}
	for id: int in graph.node_ids():
		dist[id] = inf
	dist[a] = 0
	for _step: int in graph.node_count():
		var cur: int = -1
		var best: int = inf
		for id: int in graph.node_ids():
			if not done.has(id) and dist[id] < best:
				best = dist[id]
				cur = id
		if cur < 0:
			break
		done[cur] = true
		if cur == b:
			break
		for e: Array in graph.edges_of(cur):
			var nb: int = e[0]
			var nd: int = dist[cur] + (e[1] as int)
			if nd < dist[nb] or (nd == dist[nb] and cur < prev.get(nb, inf)):
				dist[nb] = nd
				prev[nb] = cur
				edge_road[nb] = e[2]
	if dist[b] >= inf:
		return null
	var p: Path = Path.new()
	var chain: Array[int] = [b]
	while chain[0] != a:
		chain.push_front(prev[chain[0]])
	p.nodes.append_array(chain)
	for i: int in range(1, chain.size()):
		var to: int = chain[i]
		var len_cm: int = dist[to] - dist[chain[i - 1]]
		if edge_road[to] == 1:
			p.road_cm += len_cm
		else:
			p.off_cm += len_cm
	return p


## Statistik-Faktor B(t) = 2^(t / Schritte je Oktave) des Etiketts [param tag].
static func tag_factor(fd: DefsFactory3.Factory3Def, tag: int) -> float:
	return pow(2.0, float(tag) / float(maxi(fd.tag_steps_per_octave, 1)))


## Etikett (0 … 255) für [param trees] Statistik-Bäume je Los: t = round(8 · log2(trees)).
static func tag_for(fd: DefsFactory3.Factory3Def, trees: float) -> int:
	if trees <= 1.0:
		return 0
	return clampi(roundi(float(fd.tag_steps_per_octave) * log(trees) / log(2.0)), 0, 255)


## Verkaufswert einer Einheit von [param good] mit Etikett [param tag] am Markt [param market_id]
## in Einheiten des Stufenpreises P₀ ohne Preis-Multiplikator: V(Gut) × B(Etikett) × Markt-Faktor
## (Abschnitt 1.2). Finanzwaren (Stufe ≥ 4) bringen am Händler [member MarketDef.finance_factor],
## Rohholz ist kein Verkaufsgut (0, siehe [method log_value]); Märkte, die das Gut nicht nehmen,
## geben 0.
static func market_value(
	fd: DefsFactory3.Factory3Def, good: String, tag: int, market_id: String
) -> float:
	var m: DefsFactory3.MarketDef = fd.market(market_id)
	var item: DefsFactory3.ItemDef = fd.item(good)
	if m == null or item == null or item.id == "log":
		return 0.0
	var factor: float = m.finance_factor if item.stage >= 4 else 1.0
	return item.value * tag_factor(fd, tag) * factor


## Wert eines Rohholz-Loses beim Händler (Fremdvergabe, 1.2): B(Etikett) · [param raw_unit_p]
## mit [method raw_unit] der Stufenpreis-Summe der gekauften Linien.
static func log_value(fd: DefsFactory3.Factory3Def, tag: int, raw_unit_p: float) -> float:
	return tag_factor(fd, tag) * raw_unit_p


## Fremdvergabe-Stückpreis je Baum: P₀ + Σ_(k ≤ [param level]) ΔP_k · o_k (Abschnitt 1.2).
static func raw_unit(fd: DefsFactory3.Factory3Def, level: int) -> float:
	var sp: PackedFloat64Array = fd.stage_price
	if sp.is_empty():
		return 1.0
	var p: float = sp[0]
	for k: int in range(1, mini(level, sp.size() - 1) + 1):
		var o: float = fd.outsourcing[k] if k < fd.outsourcing.size() else 0.0
		p += (sp[k] - sp[k - 1]) * o
	return p


## Rohholz-Überlauf (Abschnitt 1.4): von [param arriving] Losen passen [param room] in die
## Annahme, der Rest wird sofort als Rohholz verkauft. Gibt [aufgenommen, überlauf] zurück.
static func overflow_split(room: int, arriving: int) -> PackedInt32Array:
	var take: int = clampi(room, 0, maxi(arriving, 0))
	return PackedInt32Array([take, maxi(arriving, 0) - take])

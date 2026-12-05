class_name FactoryWorks
extends IntakeSink
## Das Werk einer Karte im Spielstand (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 9.7, 17.1):
## Teile ([FactoryMap]), Netz ([FactoryNet]), Item-Simulation ([FactorySim]), Werksausgaben,
## geschenkte Stücke (Migration), Lkw-Routen und Lieferwagen ([FactoryLogistics]). Gehört in
## `maps.<karte>.factory` ([method to_block]); gebaut wird erst beim ersten Teil
## ([method ensure]), ein leeres Werk steht nicht im Spielstand (Digest bleibt wie ohne Werk).
##
## Als [IntakeSink] nimmt es die Lieferung der Abholer an ([method offer]): anteilig zum freien
## Platz der Annahmen (feste Reihenfolge nach ID, Rest an die kleinste ID), ganzzahlig und
## deterministisch.
## Reine Logik ohne Nodes.

## Karte des Spielstands (bis zur zweiten Karte, M7, gibt es nur diese).
const MAP_KEY: String = "amazon"
## Ablehnungsgründe zusätzlich zu [FactoryMap].
const NOT_FOUND: String = "not_found"
const NOTHING: String = "nothing"
const TOO_FAR: String = "too_far"
const NO_ROUTE: String = "no_route"
## Fenster der Zulauf-Rate je Annahme (Takte, 60 s bei 10 Hz).
const FEED_WINDOW_TICKS: int = 600
## Gleitender Anteil der letzten Standard-Lieferungen in [method haul_quota] (je Lieferung).
const QUOTA_KEEP: float = 0.85

var fd: DefsFactory3.Factory3Def
var map: FactoryMap
var net: FactoryNet
var sim: FactorySim
## Insgesamt für das Werk ausgegeben (abzüglich Erstattungen).
var spent: float = 0.0
## Geschenkte Stücke je Bauteiltyp (Migration): zuerst abgerissen, nie erstattet.
var free: Dictionary[String, int] = {}
## Lkw-Routen: Station-ID -> Markt und Zahl der Lieferwagen.
var route_market: Dictionary[int, String] = {}
var route_trucks: Dictionary[int, int] = {}
## Wege der Routen (Laufzeit, [method set_path] vom Aufrufer; ohne Weg fährt nichts).
var route_path: Dictionary[int, FactoryLogistics.Path] = {}
## Lieferwagen in fester Reihenfolge (Station, dann Nummer).
var vans: Array[FactoryLogistics.Vehicle] = []
## Schiff am Kai des Hafens (M5.11 Teil 1); nimmt die Ladung der Lieferwagen zum Markt „harbor“.
var ship: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
var van_station: PackedInt32Array = []
## Laufzeit: Erlös der Lieferwagen seit dem letzten Abholen, Geld je P₀-Einheit, Zähler der
## Änderungen (Darstellung).
var paid: float = 0.0
var money_mult: float = 1.0
## Laufzeit: Tempo-Zuschläge der Stationen in Promille (Disponent, [StaffEffects]).
var dispatch_pm: Dictionary[int, int] = {}
## Laufzeit (Gegenwind, [Incidents]): Stationen, deren Lieferwagen warten (Protest, Tiere auf der
## Zufahrt), und ob die Halte-Maske der Item-Simulation gesetzt ist. Nicht im Spielstand: sie
## entstehen jeden Takt aus den offenen Störungen neu.
var held: Dictionary[int, bool] = {}
var incident_active: bool = false
var revision: int = 0
## Laufzeit: erreichbare Abnehmer je Annahme ([method has_buyer]), gültig für diesen Netz-Stand.
var buyer_cache: Dictionary[int, PackedInt32Array] = {}
var buyer_rev: int = -1
var buyer_segs: int = -1
## Fabrik-Umbau Paket B: Waren, die der Spieler beim Händler verkauft hat (Zähler für „erstes Brett
## verkauft“ in [FactoryTasks]; Block-Schlüssel `hsold`, nur wenn größer 0).
var hand_sold: int = 0
## Blaupausen-Buch des Konzerns (Block `bp`, nur wenn belegt).
var book: FactoryBlueprint.Book = FactoryBlueprint.Book.new()
## Planierte Flächen (Teil 6, [FactoryPads]).
var pads: FactoryPads = FactoryPads.new()
## Geräumte Flächen (Stümpfe und Gras weg, [FactoryClearing]).
var clearing: FactoryClearing = FactoryClearing.new()
## Laufzeit: Aufzeichnungen der letzten Bau-Befehle je Spieler für `factory_undo` (nicht im
## Spielstand; [constant FactoryBuildCmds.UNDO_DEPTH] Einträge, älteste zuerst).
var undo_log: Dictionary[String, Array] = {}
## Laufzeit: beim Laden verworfene Teile samt Erstattung ([method from_block]).
var dropped_refund: float = 0.0
var dropped_count: int = 0
## Laufzeit (nicht im Spielstand): Zulauf je Annahme für die Karte und die Meldung „+n Stämme“:
## Lieferungen der Abholer in Tausendstel-Stämmen mit Takt (Fenster [constant FEED_WINDOW_TICKS]),
## von Hand eingelegte Stämme, Takt der letzten Lieferung und noch nicht gemeldete Menge.
var fed_log: Dictionary[int, PackedInt64Array] = {}
## Gewünschte und angenommene Standard-Lieferung (Tausendstel-Stämme, gleitend; nur Darstellung).
var quota_want: float = 0.0
var quota_take: float = 0.0
var fed_hand: Dictionary[int, int] = {}
var fed_last_tick: Dictionary[int, int] = {}
var fed_unreported: Dictionary[int, int] = {}
## Laufzeit (nicht im Spielstand): Verkäufe je Verkaufsstelle für Karte und Meldung „+X für N Teile“
## (Playtest B5): letzter Verkauf (Takt, Teile, Geld), Summe seit der letzten Meldung und Takt
## der letzten Meldung.
var sale_last_tick: Dictionary[int, int] = {}
var sale_last: Dictionary[int, Vector2] = {}
var sale_unreported: Dictionary[int, Vector2] = {}
var sale_reported_tick: Dictionary[int, int] = {}
## Laufzeit: Schächte ([method chute_ids]), gültig für den Karten-Stand `_chute_rev`.
var _chute_cache: PackedInt32Array = PackedInt32Array()
var _chute_rev: int = -1


## Lager-Schnittstelle der Lieferwagen ([FactoryLogistics.Dock]) auf der Item-Simulation.
class WorksDock:
	extends FactoryLogistics.Dock
	var works: FactoryWorks = null

	func available(station_id: int) -> int:
		return works.sim.store_count(station_id)

	func take(station_id: int, n: int, goods: PackedInt32Array, tags: PackedByteArray) -> int:
		return works.sim.take_codes(station_id, n, goods, tags)

	func arrive(market: String, n: int) -> void:
		if market == FactoryLogistics.MARKET_HARBOR:
			works.ship.deliver(n)

	func pay(market: String, goods: PackedInt32Array, tags: PackedByteArray) -> float:
		price_mult = works.money_mult
		var total: float = super.pay(market, goods, tags)
		works.paid += total
		return total


func _init(p_fd: DefsFactory3.Factory3Def, p_map: FactoryMap = null) -> void:
	fd = p_fd
	map = p_map if p_map != null else FactoryMap.new(p_fd)
	net = FactoryNet.build(fd, map)
	sim = FactorySim.new(fd, net, map)


## Das Werk des Spielstands (wird beim ersten Bedarf angelegt).
static func ensure(defs: Defs, state: GameState) -> FactoryWorks:
	if state.works == null:
		state.works = FactoryWorks.new(defs.factory3)
	return state.works


## Weltlage eines Punkts des Kartenrahmens (x, y in m): Welt-x = x, Welt-z = −y. Der Kartenrahmen
## (Front +Y, Drehung gegen den Uhrzeigersinn in x/y) ist ein Spiegelbild des Weltrahmens; die
## Abbildung z = −y macht die Modelle (Blender: Front −z) ohne Spiegelung und mit lesbarer
## Schrift darstellbar. Die Logik im Kern bleibt im Kartenrahmen.
static func to_world(m: Vector2) -> Vector2:
	return Vector2(m.x, -m.y)


## Umkehrung von [method to_world]: Kartenlage (x, y in m) eines Welt-Punkts (Welt-x, Welt-z).
static func to_map(w: Vector2) -> Vector2:
	return Vector2(w.x, -w.y)


## Feld (cx, cy) der Karte, in dem der Welt-Punkt ([param wx], [param wz]) liegt.
static func cell_at(wx: float, wz: float) -> Vector2i:
	return Vector2i(floori(wx / DefsFactory3.CELL_M), floori(-wz / DefsFactory3.CELL_M))


## Welt-Rechteck (x, z in m) von [param cells] Feldern ab Feld ([param cx], [param cy]).
static func rect_world(cx: int, cy: int, cells: Vector2i) -> Rect2:
	var m: float = DefsFactory3.CELL_M
	return Rect2(
		Vector2(float(cx) * m, -float(cy + cells.y) * m),
		Vector2(float(cells.x), float(cells.y)) * m
	)


## Weltlage der Mitte eines Felds in m (Welt-x, Welt-z).
static func cell_world(cx: int, cz: int) -> Vector2:
	return to_world(
		Vector2(float(cx) * DefsFactory3.CELL_M + 1.0, float(cz) * DefsFactory3.CELL_M + 1.0)
	)


## Geld je P₀-Einheit des Etiketts-Wertes: Stufenpreis P₀ der Wirtschaft (nach der Geldskala)
## geteilt durch den P₀ der Werksdaten, mal den Preis-Multiplikator.
static func money_per_unit(defs: Defs, price_mult: float) -> float:
	var p0: float = (
		maxf(defs.factory3.stage_price[0], 1e-12)
		if not defs.factory3.stage_price.is_empty()
		else 1.0
	)
	return defs.refinements[0].price_per_tree / p0 * price_mult * defs.factory3.money_scale


## true, wenn nichts gebaut ist und nichts zu merken wäre (steht nicht im Spielstand).
func is_empty() -> bool:
	return (
		map.count() == 0
		and spent == 0.0
		and free.is_empty()
		and route_market.is_empty()
		and book.count() == 0
		and pads.count() == 0
		and clearing.count() == 0
	)


# --- IntakeSink --------------------------------------------------------------------------------


func intake_ids() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in map.ids():
		if map.part(id).type == "intake":
			out.append(id)
	return out


func active() -> bool:
	return map.count_type("intake") > 0


## IDs der Schächte (Teil mit `tube_fed`, Quelle der Röhre [Tube]); je Karten-Stand gemerkt.
func chute_ids() -> PackedInt32Array:
	if _chute_rev != map.rev:
		_chute_rev = map.rev
		_chute_cache = PackedInt32Array()
		for id: int in map.ids():
			var def: DefsFactory3.PartDef = fd.part(map.part(id).type)
			if def != null and def.tube_fed:
				_chute_cache.append(id)
	return _chute_cache


func has_chute() -> bool:
	return not chute_ids().is_empty()


## Ein Takt der Röhre: legt Lose aus [param tube] in den Schacht mit dem meisten freien Platz
## (bei Gleichstand der mit der kleinsten ID, also ohne gespeicherten Zeiger); gibt die Zahl der
## übergebenen Lose zurück. Ohne Schacht passiert nichts.
func feed_from_tube(tube: Tube, t: DefsTube.TubeDef) -> int:
	var ids: PackedInt32Array = chute_ids()
	if ids.is_empty():
		return 0
	var push: Callable = func(tag: int) -> bool:
		var best: int = -1
		var room: int = 0
		for id: int in ids:
			var f: int = sim.intake_lots_free(id)
			if f > room:
				room = f
				best = id
		return best >= 0 and sim.intake_push_lot(best, tag)
	return tube.step(t, fd.lot_stems, fd.tick_hz, push)


## Weltlage der Mitte des Teils [param id] (Welt-x, Welt-z); (INF, INF) ohne das Teil.
func part_center(id: int) -> Vector2:
	var r: Rect2 = part_rect(id)
	return r.get_center() if r.has_area() else Vector2(INF, INF)


## Welt-Rechteck (x, z in m) des Teils [param id]; leer ohne das Teil.
func part_rect(id: int) -> Rect2:
	var p: FactoryMap.Part = map.part(id)
	if p == null:
		return Rect2()
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return Rect2()
	return rect_world(p.cx, p.cz, FactoryMap.rotated_size(def, p.rot))


## Verteilt die Lieferung anteilig zum freien Platz auf die Annahmen ([method IntakeSink.offer]).
func offer(stems: float, value: float) -> float:
	return _offer_among(intake_ids(), stems, value)


## Liefert nur an die Annahme [param id] ([method IntakeSink.offer_to]); 0 ohne diese Annahme.
func offer_to(id: int, stems: float, value: float) -> float:
	var p: FactoryMap.Part = map.part(id)
	if p == null or p.type != "intake":
		return 0.0
	return _offer_among(PackedInt32Array([id]), stems, value, false)


## Verteilt [param stems] (Wert [param value]) anteilig zum freien Platz auf [param ids].
## [param track]: Die Annahmequote fließt in [member haul_quota] ein (nur die Standard-Lieferung).
func _offer_among(ids: PackedInt32Array, stems: float, value: float, track: bool = true) -> float:
	var want: int = roundi(stems * 1000.0)
	if want <= 0 or not value >= 0.0:
		return 0.0
	var frees: PackedInt64Array = PackedInt64Array()
	var total: int = 0
	for id: int in ids:
		# Eine Annahme ohne Abnehmer nimmt nichts an: die Lieferung geht an den Händler (R2-02).
		var f: int = sim.intake_free(id) if has_buyer(id) else 0
		frees.append(f)
		total += f
	var take: int = mini(want, total)
	if track:
		_note_quota(want, take)
	if take <= 0:
		return 0.0
	var shares: PackedInt64Array = PackedInt64Array()
	var given: int = 0
	for i: int in ids.size():
		var sh: int = FactoryNodes.mul_div(take, frees[i], total)
		shares.append(sh)
		given += sh
	var i: int = 0
	while given < take and not ids.is_empty():
		if shares[i] < frees[i]:
			shares[i] += 1
			given += 1
		i = (i + 1) % ids.size()
	var value_h: int = roundi(value * 100.0)
	for k: int in ids.size():
		if shares[k] > 0:
			sim.intake_offer(ids[k], shares[k], FactoryNodes.mul_div(value_h, shares[k], want))
			note_fed(ids[k], shares[k])
	return float(take) / float(want)


## true, wenn die Kette der Annahme [param id] einen Abnehmer hat: eine über Bänder erreichbare
## Verkaufsstelle, eine Verladestation mit Route oder ein Lager mit freiem Platz. Die erreichbaren
## Teile werden je Netz-Stand gemerkt, der freie Platz jedes Mal frisch geprüft.
func has_buyer(id: int) -> bool:
	if net.map_rev != buyer_rev or net.segments.size() != buyer_segs:
		buyer_rev = net.map_rev
		buyer_segs = net.segments.size()
		buyer_cache.clear()
	if not buyer_cache.has(id):
		buyer_cache[id] = _reach_sinks(id)
	for t: int in buyer_cache[id] as PackedInt32Array:
		var p: FactoryMap.Part = map.part(t)
		var def: DefsFactory3.PartDef = fd.part(p.type) if p != null else null
		if def == null:
			continue
		if def.kind == DefsFactory3.KIND_STORAGE:
			if def.is_sell_point() or sim.store_has_room(t):
				return true
		elif def.kind == DefsFactory3.KIND_STATION and route_market.get(t, "") != "":
			return true
	return false


## Alle Lager und Stationen, die von [param id] über Netz-Kanten erreichbar sind.
func _reach_sinks(id: int) -> PackedInt32Array:
	var next: Dictionary[int, PackedInt32Array] = {}
	for sg: FactoryNet.Segment in net.segments:
		if sg.from_id < 0 or sg.to_id < 0:
			continue
		var list: PackedInt32Array = next.get(sg.from_id, PackedInt32Array())
		list.append(sg.to_id)
		next[sg.from_id] = list
	var seen: Dictionary[int, bool] = {id: true}
	var todo: Array[int] = [id]
	var out: PackedInt32Array = PackedInt32Array()
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for to: int in next.get(cur, PackedInt32Array()):
			if seen.has(to):
				continue
			seen[to] = true
			todo.append(to)
			var p: FactoryMap.Part = map.part(to)
			var def: DefsFactory3.PartDef = fd.part(p.type) if p != null else null
			if (
				def != null
				and (def.kind == DefsFactory3.KIND_STORAGE or def.kind == DefsFactory3.KIND_STATION)
			):
				out.append(to)
	return out


## Merkt die Annahmequote der Standard-Lieferung (gleitend, nur Darstellung, nicht im Spielstand).
func _note_quota(want: int, take: int) -> void:
	quota_want = quota_want * QUOTA_KEEP + float(want)
	quota_take = quota_take * QUOTA_KEEP + float(take)


## Anteil (0 … 1) der Standard-Lieferung, den die Annahmen zuletzt angenommen haben (1 ohne
## Daten): Die sichtbaren Standard-Abholer schicken den Rest zum Händler.
func haul_quota() -> float:
	return clampf(quota_take / quota_want, 0.0, 1.0) if quota_want > 0.0 else 1.0


## Merkt eine Lieferung der Abholer an die Annahme [param id] ([param milli] Tausendstel-Stämme).
func note_fed(id: int, milli: int) -> void:
	var now: int = sim.tick_no
	var hist: PackedInt64Array = fed_log.get(id, PackedInt64Array())
	hist.append(now)
	hist.append(milli)
	while hist.size() >= 2 and hist[0] < now - FEED_WINDOW_TICKS:
		hist = hist.slice(2)
	fed_log[id] = hist
	fed_last_tick[id] = now
	fed_unreported[id] = fed_unreported.get(id, 0) + milli


## Stämme je Minute, die die Abholer in den letzten 60 s an die Annahme [param id] geliefert haben.
func fed_per_min(id: int) -> float:
	var hist: PackedInt64Array = fed_log.get(id, PackedInt64Array())
	var now: int = sim.tick_no
	var sum: int = 0
	for i: int in range(0, hist.size() - 1, 2):
		if hist[i] >= now - FEED_WINDOW_TICKS:
			sum += hist[i + 1]
	return float(sum) / 1000.0


## Sekunden seit der letzten Lieferung der Abholer an die Annahme [param id] (−1 = noch keine).
func fed_ago_s(id: int) -> float:
	if not fed_last_tick.has(id):
		return -1.0
	return float(sim.tick_no - fed_last_tick[id]) / float(fd.tick_hz)


## Merkt einen Verkauf an der Verkaufsstelle [param id]: [param qty] Teile für [param money].
func note_sale(id: int, qty: int, money: float) -> void:
	sale_last_tick[id] = sim.tick_no
	sale_last[id] = Vector2(float(qty), money)
	sale_unreported[id] = sale_unreported.get(id, Vector2.ZERO) + Vector2(float(qty), money)


## Sekunden seit dem letzten Verkauf an der Verkaufsstelle [param id] (−1 = noch keiner).
func sale_ago_s(id: int) -> float:
	if not sale_last_tick.has(id):
		return -1.0
	return float(sim.tick_no - sale_last_tick[id]) / float(fd.tick_hz)


## Noch nicht gemeldete Verkäufe je Verkaufsstelle (Teile, Geld), frühestens [param min_ticks]
## Takte nach der letzten Meldung dort (fasst Einzelverkäufe zu einer Anzeige zusammen).
func take_sales_unreported(min_ticks: int) -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for id: int in sale_unreported:
		var acc: Vector2 = sale_unreported[id]
		if acc.x < 1.0 or sim.tick_no - sale_reported_tick.get(id, -min_ticks) < min_ticks:
			continue
		out[id] = acc
		sale_reported_tick[id] = sim.tick_no
	for id: int in out:
		sale_unreported.erase(id)
	return out


## Noch nicht gemeldete Stämme je Annahme ab [param min_n] (leert den Zähler dort).
func take_unreported(min_n: int) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	for id: int in fed_unreported:
		var n: int = int(fed_unreported[id] / 1000.0)
		if n >= min_n:
			out[id] = n
			fed_unreported[id] = fed_unreported[id] - n * 1000
	return out


# --- Bauen -------------------------------------------------------------------------------------


## Setzt die Änderungen an den Teilen [param ids] (neu, entfernt, geändert) ins Netz und in die
## Simulation um.
func changed(ids: PackedInt32Array) -> void:
	net.update(map, ids)
	sim.rebuild(net)
	_prune_routes()
	revision += 1


## Preis des [param owned]-ten Teils vom Typ [param pd] (das erste kostenlos bei `free_first`).
static func unit_price(pd: DefsFactory3.PartDef, owned: int) -> float:
	if pd.free_first:
		return 0.0 if owned <= 0 else pd.base_cost * pow(pd.cost_growth, owned - 1)
	return pd.base_cost * pow(pd.cost_growth, owned)


## Preis des nächsten Stücks vom Typ [param type] (INF bei unbekanntem Typ).
func next_price(type: String) -> float:
	var pd: DefsFactory3.PartDef = fd.part(type)
	return INF if pd == null else unit_price(pd, map.count_type(type))


## Buchführung für bereits abgerissene Teile [param rows] (Zeilen von [method
## FactoryMap.Part.to_array], in der Reihenfolge des Abrisses; die Karte ist schon geändert):
## Erstattung = zuletzt gezahlter Stückpreis, nie mehr als insgesamt ausgegeben, Geschenke ohne
## Erstattung (als wäre jedes Stück noch gestanden). Gibt die Gesamterstattung zurück.
func settle_rows(rows: Array[Array]) -> float:
	var left: Dictionary[String, int] = {}
	for row: Array in rows:
		var t: String = row[1]
		left[t] = left.get(t, 0) + 1
	var total: float = 0.0
	for row: Array in rows:
		var t: String = row[1]
		var n: int = map.count_type(t) + left[t]
		var pd: DefsFactory3.PartDef = fd.part(t)
		var back: float = 0.0
		var gifted: int = free.get(t, 0)
		if pd != null and n > gifted:
			back = minf(unit_price(pd, n - 1), maxf(spent, 0.0))
		if gifted > 0 and n <= gifted:
			if gifted > 1:
				free[t] = gifted - 1
			else:
				free.erase(t)
		spent = maxf(spent - back, 0.0)
		total += back
		left[t] -= 1
	return total


# --- Lkw ---------------------------------------------------------------------------------------


## Setzt die Route der Station [param station]: Markt und Zahl der Lieferwagen (0 = keine Route).
func set_route(station: int, market: String, trucks: int) -> void:
	if trucks <= 0 or market == "":
		route_market.erase(station)
		route_trucks.erase(station)
		route_path.erase(station)
	else:
		route_market[station] = market
		route_trucks[station] = trucks
	_sync_vans()
	revision += 1


## Weg der Route der Station [param station] (vom Aufrufer berechnet, [FactoryLand.route]).
func set_path(station: int, path: FactoryLogistics.Path) -> void:
	if path == null:
		route_path.erase(station)
	else:
		route_path[station] = path
	_sync_vans()


## Anzahl aller Lieferwagen (alle Routen).
func van_count() -> int:
	var n: int = 0
	for id: int in route_trucks:
		n += route_trucks[id]
	return n


func _prune_routes() -> void:
	var gone: PackedInt32Array = PackedInt32Array()
	for id: int in route_market:
		var p: FactoryMap.Part = map.part(id)
		if p == null or p.type != "truck_station":
			gone.append(id)
	for id: int in gone:
		route_market.erase(id)
		route_trucks.erase(id)
		route_path.erase(id)
	_sync_vans()


## Gleicht die Fahrzeugliste mit den Routen ab: je Station so viele Wagen wie `trucks`, die
## Wagen behalten ihren Zustand, neue starten leer beim Beladen.
func _sync_vans() -> void:
	var keep: Array[FactoryLogistics.Vehicle] = []
	var keep_station: PackedInt32Array = PackedInt32Array()
	var ids: Array = route_market.keys()
	ids.sort()
	for id: int in ids:
		var path: FactoryLogistics.Path = route_path.get(id)
		var want: int = route_trucks.get(id, 0)
		var r: FactoryLogistics.Route = FactoryLogistics.Route.make(
			id, route_market[id], want, path
		)
		var have: int = 0
		for i: int in vans.size():
			if van_station[i] == id and have < r.trucks:
				vans[i].route = r
				keep.append(vans[i])
				keep_station.append(id)
				have += 1
		while have < r.trucks:
			keep.append(FactoryLogistics.Vehicle.make(r))
			keep_station.append(id)
			have += 1
	vans = keep
	van_station = keep_station


## Ein Takt der Lieferwagen; der Erlös sammelt sich in [member paid].
func step_vans() -> void:
	ship.step(fd.logistics)
	if vans.is_empty():
		return
	# Der Dock lebt nur für diesen Takt (kein Verweis zurück, sonst Referenzzyklus).
	var dock: WorksDock = WorksDock.new()
	dock.works = self
	dock.fd = fd
	dock.price_mult = money_mult
	for v: FactoryLogistics.Vehicle in vans:
		if v.route != null and held.has(v.route.station_id):
			continue
		v.speed_pm = dispatch_pm.get(v.route.station_id, 0) if v.route != null else 0
		v.step(dock, fd.tick_hz)


# --- Spielstand --------------------------------------------------------------------------------


## Block `maps.<karte>.factory`: Teile ([method FactoryMap.to_dict]), Ausgaben, Geschenke, Routen,
## Lieferwagen und der Zustand der Simulation.
func to_block() -> Dictionary:
	var d: Dictionary = map.to_dict()
	d["spent"] = spent
	d["free"] = free.duplicate()
	var routes: Array = []
	var rids: Array = route_market.keys()
	rids.sort()
	for id: int in rids:
		routes.append([id, route_market[id], route_trucks.get(id, 0)])
	d["routes"] = routes
	var rows: Array = []
	for i: int in vans.size():
		var v: FactoryLogistics.Vehicle = vans[i]
		var codes: Array = []
		for k: int in v.goods.size():
			codes.append(v.goods[k] | (v.tags[k] << 12))
		rows.append(
			[van_station[i], v.phase, v.rest, v.waited, v.load_acc, v.trips, v.delivered, codes]
		)
	d["vans"] = rows
	d["sim"] = sim.to_dict()
	if hand_sold > 0:
		d["hsold"] = hand_sold
	if not ship.is_idle():
		d["ship"] = ship.to_array()
	if book.count() > 0:
		d["bp"] = book.to_array()
	if pads.count() > 0:
		d["pads"] = pads.to_array()
	if clearing.count() > 0:
		d["cleared"] = clearing.to_array()
	return d


## Werk aus einem Block (tolerant: kaputte Zeilen entfallen, ungültige Teile werden verworfen und
## über [member dropped_refund] erstattet).
static func from_block(p_fd: DefsFactory3.Factory3Def, v: Variant) -> FactoryWorks:
	if typeof(v) != TYPE_DICTIONARY:
		return FactoryWorks.new(p_fd)
	var d: Dictionary = v
	var m: FactoryMap = FactoryMap.from_dict(d, p_fd)
	var w: FactoryWorks = FactoryWorks.new(p_fd, m)
	w.dropped_count = m.dropped.size()
	var back: float = 0.0
	for p: FactoryMap.Part in m.dropped:
		var pd: DefsFactory3.PartDef = p_fd.part(p.type)
		if pd != null:
			back += pd.base_cost
	w.spent = maxf(_num(d.get("spent", 0.0)), 0.0)
	w.dropped_refund = minf(back, w.spent)
	w.spent -= w.dropped_refund
	var fr: Variant = d.get("free", {})
	if typeof(fr) == TYPE_DICTIONARY:
		for k: Variant in fr as Dictionary:
			var n: int = FactoryMap.as_int((fr as Dictionary)[k])
			if typeof(k) == TYPE_STRING and n > 0 and n != FactoryMap.BAD_INT:
				w.free[k as String] = n
	FactorySimIO.load_dict(w.sim, d.get("sim", {}))
	var hs: int = FactoryMap.as_int(d.get("hsold", 0))
	w.hand_sold = hs if hs > 0 and hs != FactoryMap.BAD_INT else 0
	w._load_routes(d)
	if d.has("ship"):
		w.ship = FactoryHarbor.Ship.from_array(d["ship"])
	if d.has("bp"):
		w.book = FactoryBlueprint.Book.from_array(d["bp"])
	w.pads = FactoryPads.from_array(d.get("pads", []))
	w.clearing = FactoryClearing.from_array(d.get("cleared", []))
	return w


func _load_routes(d: Dictionary) -> void:
	var rs: Variant = d.get("routes", [])
	if typeof(rs) == TYPE_ARRAY:
		for r: Variant in rs as Array:
			if typeof(r) != TYPE_ARRAY or (r as Array).size() != 3:
				continue
			var a: Array = r
			var id: int = FactoryMap.as_int(a[0])
			var n: int = FactoryMap.as_int(a[2])
			var p: FactoryMap.Part = map.part(id)
			if p == null or p.type != "truck_station" or typeof(a[1]) != TYPE_STRING or n <= 0:
				continue
			if fd.market(a[1] as String) == null:
				continue
			route_market[id] = a[1]
			route_trucks[id] = mini(n, fd.limit("trucks"))
	_sync_vans()
	var rows: Variant = d.get("vans", [])
	if typeof(rows) != TYPE_ARRAY:
		return
	var used: PackedInt32Array = PackedInt32Array()
	used.resize(vans.size())
	for r: Variant in rows as Array:
		if (
			typeof(r) != TYPE_ARRAY
			or (r as Array).size() != 8
			or typeof((r as Array)[7]) != TYPE_ARRAY
		):
			continue
		var a: Array = r
		var st: int = FactoryMap.as_int(a[0])
		for i: int in vans.size():
			if van_station[i] == st and used[i] == 0:
				used[i] = 1
				_load_van(vans[i], a)
				break


func _load_van(v: FactoryLogistics.Vehicle, a: Array) -> void:
	v.phase = clampi(FactoryMap.as_int(a[1]), 0, 2)
	v.rest = maxi(FactoryMap.as_int(a[2]), 0)
	v.waited = maxi(FactoryMap.as_int(a[3]), 0)
	v.load_acc = maxi(FactoryMap.as_int(a[4]), 0)
	v.trips = maxi(FactoryMap.as_int(a[5]), 0)
	v.delivered = maxi(FactoryMap.as_int(a[6]), 0)
	for c: Variant in a[7] as Array:
		var code: int = FactoryMap.as_int(c)
		var g: int = code & FactoryNodes.GOOD_MASK
		if code < 0 or g >= fd.items.size() or v.goods.size() >= FactoryLogistics.VAN_CAPACITY:
			continue
		v.goods.append(g)
		v.tags.append((code >> 12) & 255)


static func _num(v: Variant) -> float:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0.0
	var f: float = v
	return f if is_finite(f) else 0.0

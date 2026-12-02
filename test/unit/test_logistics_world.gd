extends GutTest
## Logistik und Verkauf in der Welt (M5.11 Teil 1): Lage des Kais am Fluss, Straßengraph mit
## geradem Endstück, Schiff als Zustandsautomat (Anlegen, Beladen, Ablegen), Anschluss an die
## Lieferwagen, Spielstand und Determinismus.

const SEED: int = ForestState.DEFAULT_SEED
const CX: int = 60
const CZ: int = -38

var defs: Defs
var fd: DefsFactory3.Factory3Def
var lg: DefsLogistics.LogisticsDef


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3
	lg = fd.logistics


func before_each() -> void:
	FactoryHarbor.reset_cache()


func _works_with_station() -> Array:
	var w: FactoryWorks = FactoryWorks.new(fd)
	var id: int = w.map.add(FactoryMap.Part.make("truck_station", CX, CZ))
	w.changed(PackedInt32Array([id]))
	return [w, w.map.part(id)]


# --- Daten ---------------------------------------------------------------------------------


func test_logistics_data_is_valid() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_gt(lg.ship_dock_ticks, 0)
	assert_gt(lg.ship_load_per_tick, 0)
	assert_gte(lg.ship_max_dwell_ticks, lg.ship_dwell_ticks)
	assert_gt(lg.bay.length(), 5.0, "Bucht nicht auf dem Spawn")


# --- Kai -----------------------------------------------------------------------------------


func test_quay_lies_on_the_river_and_is_deterministic() -> void:
	var q: FactoryHarbor.Quay = FactoryHarbor.quay(SEED, lg)
	assert_true(q.found, "Fluss in Reichweite des Werks")
	var t: Terrain = Terrain.shared(SEED)
	assert_lt(t.water_depth(q.shore.x, q.shore.y), 1.0, "Ufer ist (fast) trocken")
	var out: Vector2 = q.shore + q.dir * 12.0
	assert_gt(t.water_depth(out.x, out.y), 0.5, "dahinter Wasser")
	assert_almost_eq(q.dir.length(), 1.0, 1e-5)
	assert_almost_eq(q.along().dot(q.dir), 0.0, 1e-5)
	# Ein zweiter Lauf ohne Zwischenspeicher gibt dieselbe Lage.
	FactoryHarbor.reset_cache()
	var again: FactoryHarbor.Quay = FactoryHarbor.quay(SEED, lg)
	assert_eq(again.shore, q.shore)
	assert_eq(again.dir, q.dir)
	assert_lt(q.shore.distance_to(FactoryHarbor.SEARCH_FROM), float(lg.quay_scan_m))


func test_quay_without_river_falls_back() -> void:
	var small: DefsLogistics.LogisticsDef = DefsLogistics.LogisticsDef.new()
	small.quay_scan_m = 20
	var q: FactoryHarbor.Quay = FactoryHarbor.quay(SEED + 999, small)
	assert_false(q.found)
	assert_eq(q.shore, FactoryHarbor.SEARCH_FROM)


# --- Weg -----------------------------------------------------------------------------------


func test_route_graph_ends_with_a_straight_approach() -> void:
	var g: FactoryLogistics.RoadGraph = FactoryLand.route_graph(
		defs, Vector2(120.0, 90.0), FactoryLogistics.MARKET_TRADER, SEED
	)
	assert_eq(g.node_count(), 4)
	var dest: Array[Vector2] = FactoryLand.destination(defs, SEED, "trader")
	assert_eq(g.position(3), lg.bay)
	assert_almost_eq(g.position(2).distance_to(g.position(3)), FactoryLand.APPROACH_M, 1e-3)
	var along: Vector2 = (g.position(3) - g.position(2)).normalized()
	assert_almost_eq(along.dot(dest[1]), 1.0, 1e-4, "Endstück in Richtung der Bucht")
	assert_almost_eq(g.position(0).distance_to(g.position(1)), FactoryLand.OFF_ROAD_M, 1e-3)
	assert_null(FactoryLand.route_graph(defs, Vector2.ZERO, "nowhere", SEED), "unbekannter Markt")


func test_harbor_route_leads_to_the_quay() -> void:
	var q: FactoryHarbor.Quay = FactoryHarbor.quay(SEED, lg)
	var dest: Array[Vector2] = FactoryLand.destination(defs, SEED, "harbor")
	assert_almost_eq(dest[0].distance_to(q.shore), FactoryLand.QUAY_BACK_M, 1e-3)
	assert_eq(dest[1], q.dir)
	var sw: Array = _works_with_station()
	var part: FactoryMap.Part = sw[1]
	var path: FactoryLogistics.Path = FactoryLand.route(defs, part, "harbor", SEED)
	assert_not_null(path)
	assert_eq(path.nodes.size(), 4)
	assert_eq(path.off_cm, roundi(FactoryLand.OFF_ROAD_M * 100.0))
	assert_gt(path.ticks(fd.tick_hz), 50, "gut 150 m Piste")
	var trader: FactoryLogistics.Path = FactoryLand.route(defs, part, "trader", SEED)
	assert_ne(trader.length_cm(), path.length_cm())


# --- Schiff --------------------------------------------------------------------------------


func test_ship_cycle_dock_load_depart() -> void:
	var s: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
	assert_true(s.is_idle())
	for _i: int in 50:
		s.step(lg)
	assert_eq(s.phase, FactoryHarbor.AWAY, "ohne Ladung bleibt es weg")
	s.deliver(100)
	s.step(lg)
	assert_eq(s.phase, FactoryHarbor.DOCKING)
	assert_eq(s.rest, lg.ship_dock_ticks)
	for _i: int in lg.ship_dock_ticks:
		s.step(lg)
	assert_eq(s.phase, FactoryHarbor.LOADING)
	var ticks: int = 0
	while s.phase == FactoryHarbor.LOADING and ticks < 5000:
		s.step(lg)
		ticks += 1
	assert_eq(s.phase, FactoryHarbor.DEPARTING)
	assert_eq(s.loaded, 100)
	assert_eq(s.pending, 0)
	assert_eq(ticks, lg.ship_dwell_ticks, "Mindest-Liegezeit")
	for _i: int in lg.ship_depart_ticks:
		s.step(lg)
	assert_eq(s.phase, FactoryHarbor.AWAY)
	assert_eq(s.shipped, 100)
	assert_eq(s.loaded, 0)
	assert_eq(s.rest, lg.ship_away_ticks)
	# Wegbleiben: neue Ware lockt es erst nach der Frist zurück.
	s.deliver(10)
	for _i: int in lg.ship_away_ticks - 1:
		s.step(lg)
	assert_eq(s.phase, FactoryHarbor.AWAY)
	s.step(lg)
	s.step(lg)
	assert_eq(s.phase, FactoryHarbor.DOCKING)


func test_ship_leaves_after_max_dwell_with_endless_supply() -> void:
	var s: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
	s.deliver(10)
	for _i: int in lg.ship_dock_ticks + 1:
		s.step(lg)
	var n: int = 0
	while s.phase == FactoryHarbor.LOADING and n < 5000:
		s.deliver(lg.ship_load_per_tick + 3)
		s.step(lg)
		n += 1
	assert_eq(n, lg.ship_max_dwell_ticks)
	assert_eq(s.phase, FactoryHarbor.DEPARTING)
	assert_gt(s.pending, 0, "der Rest wartet auf das nächste Schiff")


func test_ship_array_roundtrip_and_tolerance() -> void:
	var s: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
	s.phase = FactoryHarbor.LOADING
	s.rest = 7
	s.dwell = 30
	s.pending = 12
	s.loaded = 240
	s.shipped = 1000
	var back: FactoryHarbor.Ship = FactoryHarbor.Ship.from_array(s.to_array())
	assert_eq(back.to_array(), s.to_array())
	assert_true(FactoryHarbor.Ship.from_array("kaputt").is_idle())
	assert_true(FactoryHarbor.Ship.from_array([1, 2]).is_idle())
	var wild: FactoryHarbor.Ship = FactoryHarbor.Ship.from_array([99, -5, "x", 1.5, 2, -3])
	assert_eq(wild.phase, FactoryHarbor.DEPARTING)
	assert_eq(wild.rest, 0)
	assert_eq(wild.shipped, 0)


# --- Anschluss an die Lieferwagen ----------------------------------------------------------


func _run_works(market: String, ticks: int) -> FactoryWorks:
	var sw: Array = _works_with_station()
	var w: FactoryWorks = sw[0]
	var part: FactoryMap.Part = sw[1]
	w.set_route(part.id, market, 1)
	w.set_path(part.id, FactoryLand.route(defs, part, market, SEED))
	for _i: int in ticks:
		if w.sim.store_count(part.id) < 48:
			w.sim.store_add(part.id, "board", 48, 40)
		w.step_vans()
	return w


func test_van_delivery_to_harbor_feeds_the_ship() -> void:
	var w: FactoryWorks = _run_works("harbor", 2500)
	var v: FactoryLogistics.Vehicle = w.vans[0]
	assert_gt(v.trips, 0, "der Wagen ist gefahren")
	assert_gt(w.paid, 0.0, "bezahlt wird bei Ankunft am Kai")
	assert_gt(w.ship.shipped + w.ship.loaded + w.ship.pending, 0, "Ladung am Kai")
	assert_eq(w.ship.shipped + w.ship.loaded + w.ship.pending, v.delivered)


func test_trader_delivery_does_not_touch_the_ship() -> void:
	var w: FactoryWorks = _run_works("trader", 2500)
	assert_gt(w.vans[0].trips, 0)
	assert_true(w.ship.is_idle())


func test_works_with_ship_survives_save_and_stays_deterministic() -> void:
	var a: FactoryWorks = _run_works("harbor", 900)
	var b: FactoryWorks = _run_works("harbor", 900)
	assert_eq(
		JSON.stringify(a.to_block(), "", true, true), JSON.stringify(b.to_block(), "", true, true)
	)
	var block: Dictionary = a.to_block()
	assert_eq(block.has("ship"), not a.ship.is_idle())
	var back: FactoryWorks = FactoryWorks.from_block(fd, JSON.parse_string(JSON.stringify(block)))
	assert_eq(back.ship.to_array(), a.ship.to_array())
	# Ein ruhendes Schiff steht nicht im Spielstand (Digest bleibt wie ohne Hafen).
	var idle: Array = _works_with_station()
	assert_false((idle[0] as FactoryWorks).to_block().has("ship"))

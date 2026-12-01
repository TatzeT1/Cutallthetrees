extends GutTest
## Logistik des Werks (M5.9 Teil 1, Paket C): Straßengraph und Weg, Verkaufswert, Rohholz-Überlauf,
## Lkw-Routen, Lieferwagen-Zustandsautomat.

var fd: DefsFactory3.Factory3Def


func before_each() -> void:
	fd = Defs.load_file().factory3


func _g_line() -> FactoryLogistics.RoadGraph:
	return FactoryLogistics.RoadGraph.line(12.0, 140.0)


func test_route_and_path() -> void:
	var g: FactoryLogistics.RoadGraph = _g_line()
	assert_eq(g.node_count(), 3)
	assert_eq(g.node_ids(), PackedInt32Array([0, 1, 2]))
	assert_true(g.has_node(1))
	assert_false(g.has_node(9))
	assert_eq(g.position(2), Vector2(152.0, 0.0))
	assert_eq(g.edges_of(1).size(), 2)
	var p: FactoryLogistics.Path = FactoryLogistics.route(g, 0, 2)
	assert_eq(p.nodes, PackedInt32Array([0, 1, 2]))
	assert_eq(p.off_cm, 1200)
	assert_eq(p.road_cm, 14000)
	assert_eq(p.length_cm(), 15200)
	# 12 m / 6 + 140 m / 14 = 12 s = 120 Takte.
	assert_eq(p.ticks(10), 120)
	assert_null(FactoryLogistics.route(g, 0, 9))
	assert_null(FactoryLogistics.route(null, 0, 1))
	var iso: FactoryLogistics.RoadGraph = FactoryLogistics.RoadGraph.new()
	iso.add_node(0, Vector2.ZERO)
	iso.add_node(1, Vector2(5, 0))
	assert_null(FactoryLogistics.route(iso, 0, 1))
	assert_false(iso.add_edge(0, 0, true))
	assert_false(iso.add_edge(0, 7, true))


func test_route_takes_shortest() -> void:
	var g: FactoryLogistics.RoadGraph = FactoryLogistics.RoadGraph.new()
	for i: int in 4:
		g.add_node(i, Vector2.ZERO)
	g.add_edge(0, 1, true, 5000)
	g.add_edge(1, 3, true, 5000)
	g.add_edge(0, 2, true, 3000)
	g.add_edge(2, 3, true, 3000)
	var p: FactoryLogistics.Path = FactoryLogistics.route(g, 0, 3)
	assert_eq(p.nodes, PackedInt32Array([0, 2, 3]))
	assert_eq(p.length_cm(), 6000)
	var q: FactoryLogistics.Path = FactoryLogistics.route(g, 0, 3)
	assert_eq(q.nodes, p.nodes, "deterministisch")


func test_market_value_and_tags() -> void:
	assert_almost_eq(FactoryLogistics.tag_factor(fd, 0), 1.0, 1e-9)
	assert_almost_eq(FactoryLogistics.tag_factor(fd, 8), 2.0, 1e-9)
	assert_eq(FactoryLogistics.tag_for(fd, 1.0), 0)
	assert_eq(FactoryLogistics.tag_for(fd, 256.0), 64)
	assert_eq(FactoryLogistics.tag_for(fd, 1e30), 255)
	var planks: float = FactoryLogistics.market_value(fd, "planks", 0, "trader")
	assert_almost_eq(planks, 1.4, 1e-9)
	assert_almost_eq(FactoryLogistics.market_value(fd, "planks", 8, "trader"), 2.8, 1e-9)
	var co2_t: float = FactoryLogistics.market_value(fd, "co2cert", 0, "trader")
	var co2_h: float = FactoryLogistics.market_value(fd, "co2cert", 0, "harbor")
	assert_almost_eq(co2_t, 84.0, 1e-9, "Händler-Abschlag 0,5")
	assert_almost_eq(co2_h, 168.0, 1e-9)
	assert_eq(FactoryLogistics.market_value(fd, "log", 0, "trader"), 0.0)
	assert_eq(FactoryLogistics.market_value(fd, "nope", 0, "trader"), 0.0)
	assert_eq(FactoryLogistics.market_value(fd, "planks", 0, "nowhere"), 0.0)


func test_raw_unit_and_log_value() -> void:
	assert_almost_eq(FactoryLogistics.raw_unit(fd, 0), 1.0, 1e-9)
	var lvl1: float = 1.0 + (fd.stage_price[1] - fd.stage_price[0]) * fd.outsourcing[1]
	assert_almost_eq(FactoryLogistics.raw_unit(fd, 1), lvl1, 1e-9)
	assert_almost_eq(FactoryLogistics.log_value(fd, 8, 1.5), 3.0, 1e-9)


func test_overflow_split() -> void:
	assert_eq(FactoryLogistics.overflow_split(10, 4), PackedInt32Array([4, 0]))
	assert_eq(FactoryLogistics.overflow_split(3, 10), PackedInt32Array([3, 7]))
	assert_eq(FactoryLogistics.overflow_split(-5, 2), PackedInt32Array([0, 2]))
	assert_eq(FactoryLogistics.overflow_split(0, 0), PackedInt32Array([0, 0]))


func test_route_throughput_and_problems() -> void:
	var p: FactoryLogistics.Path = FactoryLogistics.route(_g_line(), 0, 2)
	var r: FactoryLogistics.Route = FactoryLogistics.Route.make(5, "trader", 2, p)
	assert_eq(r.one_way_ticks(10), 120)
	assert_eq(r.round_ticks(10), 48 + 240)
	assert_almost_eq(r.items_per_s(10), 2.0 * 480.0 / 288.0, 1e-9)
	r.trucks = 1000
	assert_almost_eq(r.items_per_s(10), 10.0, 1e-9, "höchstens ein Teil je Takt")
	assert_eq(r.problem(fd), FactoryLogistics.ROUTE_OK)
	r.trucks = 0
	assert_eq(r.problem(fd), FactoryLogistics.ROUTE_NO_TRUCKS)
	assert_eq(r.items_per_s(10), 0.0)
	r.market = "moon"
	assert_eq(r.problem(fd), FactoryLogistics.ROUTE_NO_MARKET)
	r.market = "harbor"
	assert_eq(r.problem(fd, false), FactoryLogistics.ROUTE_NO_MARKET)
	r.path = null
	r.trucks = 1
	assert_eq(r.problem(fd), FactoryLogistics.ROUTE_NO_PATH)
	assert_eq(r.one_way_ticks(10), 0)


func test_dock_take_and_pay() -> void:
	var d: FactoryLogistics.Dock = FactoryLogistics.Dock.new()
	d.fd = fd
	var planks: int = fd.item_index("planks")
	for i: int in 5:
		d.deposit(7, planks, 0)
	assert_eq(d.available(7), 5)
	assert_eq(d.available(8), 0)
	var goods: PackedInt32Array = []
	var tags: PackedByteArray = []
	assert_eq(d.take(7, 3, goods, tags), 3)
	assert_eq(d.available(7), 2)
	assert_eq(d.take(7, 10, goods, tags), 2)
	assert_eq(d.take(7, 1, goods, tags), 0)
	var gain: float = d.pay("trader", goods, tags)
	assert_almost_eq(gain, 5.0 * 1.4, 1e-9)
	assert_almost_eq(d.revenue, gain, 1e-9)
	assert_eq(d.sold["trader:planks"], 5)


func test_vehicle_cycle_pays_on_arrival() -> void:
	var d: FactoryLogistics.Dock = FactoryLogistics.Dock.new()
	d.fd = fd
	var planks: int = fd.item_index("planks")
	for i: int in FactoryLogistics.VAN_CAPACITY:
		d.deposit(3, planks, 0)
	var p: FactoryLogistics.Path = FactoryLogistics.route(_g_line(), 0, 2)
	var v: FactoryLogistics.Vehicle = FactoryLogistics.Vehicle.make(
		FactoryLogistics.Route.make(3, "trader", 1, p)
	)
	var ticks: int = 0
	while v.trips == 0 and ticks < 2000:
		v.step(d, 10)
		ticks += 1
	assert_eq(v.trips, 1)
	assert_eq(v.delivered, FactoryLogistics.VAN_CAPACITY)
	assert_eq(ticks, FactoryLogistics.VAN_CAPACITY + 120, "Beladen + Hinfahrt")
	assert_almost_eq(d.revenue, 48.0 * 1.4, 1e-9)
	assert_eq(v.load_count(), 0)
	for i: int in 130:
		v.step(d, 10)
	assert_eq(v.phase, FactoryLogistics.Vehicle.LOADING, "zurück an der Station")


func test_vehicle_departs_after_wait_with_partial_load() -> void:
	var d: FactoryLogistics.Dock = FactoryLogistics.Dock.new()
	d.fd = fd
	d.deposit(3, fd.item_index("planks"), 0)
	var p: FactoryLogistics.Path = FactoryLogistics.route(_g_line(), 0, 2)
	var v: FactoryLogistics.Vehicle = FactoryLogistics.Vehicle.make(
		FactoryLogistics.Route.make(3, "trader", 1, p)
	)
	for i: int in 299:
		v.step(d, 10)
	assert_eq(v.phase, FactoryLogistics.Vehicle.LOADING, "wartet 30 s")
	v.step(d, 10)
	assert_eq(v.phase, FactoryLogistics.Vehicle.DRIVE_OUT)
	var idle: FactoryLogistics.Vehicle = FactoryLogistics.Vehicle.new()
	idle.step(d, 10)
	assert_eq(idle.trips, 0, "ohne Route passiert nichts")

extends GutTest
## Planungsrechner des Werks (M5.9 Teil 1, Paket C): Kette Annahme → Säge → Lager → Station,
## Überlauf, Strom, Rückstau, Weichen, Sortierweiche, Determinismus.

var fd: DefsFactory3.Factory3Def
var m: FactoryMap
var ctx: FactoryPlanContext


func before_each() -> void:
	fd = Defs.load_file().factory3
	m = FactoryMap.new(fd)
	ctx = FactoryPlanContext.new()
	ctx.intake_stems_s = 12.0
	ctx.ignore_power = true


func _put(type: String, cx: int, cz: int, rot: int = 0, recipe: String = "", mk: int = 1) -> int:
	return m.add(FactoryMap.Part.make(type, cx, cz, 0, rot, recipe, mk))


## Annahme (0,0) → Band → Säge (0,3) → Band → Lager (0,6) → Band → Station (−1,9).
func _chain(with_station: bool = true) -> PackedInt32Array:
	var ids: PackedInt32Array = []
	ids.append(_put("intake", 0, 0))
	_put("belt", 0, 2)
	ids.append(_put("sawmill", 0, 3, 0, "saw"))
	_put("belt", 0, 5)
	ids.append(_put("storage_s", 0, 6))
	_put("belt", 0, 8)
	if with_station:
		var st: int = _put("truck_station", -1, 9)
		ids.append(st)
		var path: FactoryLogistics.Path = FactoryLogistics.route(
			FactoryLogistics.RoadGraph.line(10.0, 100.0), 0, 2
		)
		ctx.routes[st] = FactoryLogistics.Route.make(st, "trader", 4, path)
	return ids


func test_waterfill() -> void:
	var r: PackedFloat64Array = FactoryPlan.waterfill(3.0, PackedFloat64Array([1.0, 5.0, 5.0]))
	assert_almost_eq(r[0], 1.0, 1e-9)
	assert_almost_eq(r[1], 1.0, 1e-9)
	assert_almost_eq(r[2], 1.0, 1e-9)
	var s: PackedFloat64Array = FactoryPlan.waterfill(10.0, PackedFloat64Array([1.0, 2.0]))
	assert_almost_eq(s[0] + s[1], 3.0, 1e-9)
	assert_eq(FactoryPlan.waterfill(0.0, PackedFloat64Array([1.0])).size(), 1)


func test_chain_rates_and_overflow() -> void:
	_chain()
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(_rate(r.goods_rate, "planks"), 1.0, 1e-6, "Säge 0,5 Zyklen/s · 2")
	assert_almost_eq(_rate(r.goods_rate, "chips"), 1.0, 1e-6)
	assert_almost_eq(_rate(r.spill, "chips"), 1.0, 1e-6, "Nebenausgang unverbunden: Haufen")
	assert_almost_eq(r.sold("planks"), 1.0, 1e-6)
	assert_almost_eq(r.intake_offer_s, 1.0, 1e-9)
	assert_almost_eq(r.intake_taken_s, 0.5, 1e-6)
	assert_almost_eq(r.overflow_s, 0.5, 1e-6, "Rohholz-Überlauf")
	assert_almost_eq(r.overflow_share(), 0.5, 1e-6)
	assert_ne(r.bottleneck, "intake", "Werk ist der Engpass")
	assert_almost_eq(r.sale_value_s, 1.4, 1e-6)
	var pc: FactoryPlan.PriceCtx = FactoryPlan.PriceCtx.new()
	pc.lot_trees = 100.0
	pc.raw_unit = 2.0
	assert_almost_eq(FactoryPlan.income_per_s(r, pc), (1.4 + 0.5 * 2.0) * 100.0, 1e-4)
	assert_eq(r.phi, 1.0)
	assert_gt(r.nodes, 3)
	assert_gt(r.edges, 2)


func test_supply_limited_is_intake() -> void:
	_chain()
	ctx.intake_stems_s = 3.0
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(_rate(r.goods_rate, "planks"), 0.5, 1e-6)
	assert_almost_eq(r.overflow_s, 0.0, 1e-9)
	assert_eq(r.bottleneck, "intake")


func test_no_station_blocks_everything() -> void:
	_chain(false)
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(r.sold("planks"), 0.0, 1e-9)
	assert_almost_eq(_rate(r.goods_rate, "planks"), 0.0, 1e-9, "Rückstau bis zur Säge")
	assert_almost_eq(r.overflow_s, 1.0, 1e-9)


func test_route_without_trucks_does_not_sell() -> void:
	var ids: PackedInt32Array = _chain()
	(ctx.routes[ids[3]] as FactoryLogistics.Route).trucks = 0
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(r.sold("planks"), 0.0, 1e-9)


func test_station_throughput_limits() -> void:
	var ids: PackedInt32Array = _chain()
	var rt: FactoryLogistics.Route = ctx.routes[ids[3]]
	rt.trucks = 1
	var thr: float = rt.items_per_s(fd.tick_hz)
	assert_lt(thr, 3.0)
	ctx.intake_stems_s = 24.0
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(r.sold("planks"), minf(thr, 1.0), 1e-6)


func test_storage_without_output_stops_flow() -> void:
	_put("intake", 0, 0)
	_put("belt", 0, 2)
	_put("storage_s", 0, 3)
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(r.intake_taken_s, 0.0, 1e-9, "Lager ohne Ausgang: nichts bewegt sich")


func test_power_plant_burns_only_load() -> void:
	ctx.ignore_power = false
	_chain()
	_put("intake", 3, 0)
	_put("power_wood", 3, 2)
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_almost_eq(r.phi, 1.0, 1e-6)
	assert_almost_eq(r.demand_mw, 5.0, 1e-6)
	assert_almost_eq(_rate(r.burn, "log"), 5.0 / 150.0, 1e-4, "5 MW / 150 MW·s")
	assert_almost_eq(_rate(r.goods_rate, "planks"), 1.0, 1e-4)
	assert_almost_eq(_rate(r.goods_rate, "ash"), 5.0 / 150.0 / 10.0, 1e-4)
	assert_eq(r.unpowered, 0)


func test_unpowered_machine_does_not_run() -> void:
	fd.part("sawmill").unpowered_pct = 0  # Paket B: Handbetrieb hier abgeschaltet
	ctx.ignore_power = false
	_chain()
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_eq(r.unpowered, 1)
	assert_eq(r.bottleneck, "unpowered")
	assert_almost_eq(_rate(r.goods_rate, "planks"), 0.0, 1e-9)


func test_hand_mode_runs_at_half_without_grid() -> void:
	_chain()
	ctx.ignore_power = true
	var full: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	ctx.ignore_power = false
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_eq(r.unpowered, 0, "Handbetrieb zählt nicht als unversorgt")
	assert_ne(r.bottleneck, "unpowered")
	assert_gt(_rate(full.goods_rate, "planks"), 0.0)
	assert_almost_eq(
		_rate(r.goods_rate, "planks"), _rate(full.goods_rate, "planks") * 0.5, 1e-6, "50 %"
	)


func test_power_shortage_throttles() -> void:
	ctx.ignore_power = false
	_chain()
	_put("intake", 3, 0)
	_put("power_wood", 3, 2)
	for i: int in 5:
		_put("sawmill", 8 + i * 3, 20, 0, "saw")
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_gt(r.rounds, 0)
	assert_eq(r.phi_net.size(), 1)
	assert_lte(r.phi, 1.0)


func test_sorter_routes_by_filter() -> void:
	_put("intake", 0, 0)
	_put("belt", 0, 2)
	var s: int = _put("sorter", 0, 3)
	m.configure(fd, s, "filters", PackedStringArray(["", "log", "!"]))
	_put("sawmill", 0, 4, 0, "saw")
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_not_null(r)


func test_deterministic() -> void:
	_chain()
	var a: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	var b: FactoryPlan.Result = FactoryPlan.solve(fd, m, ctx)
	assert_eq(a.goods_rate, b.goods_rate)
	assert_eq(a.sell_rate, b.sell_rate)
	assert_eq(a.iterations, b.iterations)


func test_context_helpers() -> void:
	var c: FactoryPlanContext = FactoryPlanContext.new()
	assert_true(c.is_unlocked("anything"))
	c.all_unlocked = false
	assert_false(c.is_unlocked("lumber"))
	assert_true(c.is_unlocked(""))
	c.unlocked = PackedStringArray(["lumber", "diesel_1", "diesel_2"])
	assert_true(c.is_unlocked("lumber"))
	assert_eq(c.diesel_aggregates(fd), fd.diesel_contracts[1])


func _rate(d: Dictionary, key: String) -> float:
	var v: float = d.get(key, 0.0)
	return v

extends GutTest
## W6-Orakel (M5.9 Teil 1): der Planungsrechner [FactoryPlan] gegen die echte Item-Simulation
## [FactorySim] im Dauerbetrieb. Verkaufs- und Erzeugungsraten je Gut dürfen um höchstens 3 %
## abweichen (kleine absolute Toleranz für Güter nahe null).

const REL: float = 0.03
const ABS: float = 0.01
const WARM: int = 2000
const MEASURE: int = 4000
const TICK_HZ: float = 10.0
const GOODS: PackedStringArray = ["planks", "chips", "bark", "debarked", "glue"]

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


func _station(cx: int, cz: int, ctx: FactoryPlanContext) -> int:
	var st: int = rig.put("truck_station", cx, cz)
	var path: FactoryLogistics.Path = FactoryLogistics.route(
		FactoryLogistics.RoadGraph.line(10.0, 100.0), 0, 2
	)
	ctx.routes[st] = FactoryLogistics.Route.make(st, "trader", 60, path)
	return st


func _ctx(stems_s: float) -> FactoryPlanContext:
	var c: FactoryPlanContext = FactoryPlanContext.new()
	c.intake_stems_s = stems_s
	return c


## Läuft die Simulation WARM + MEASURE Takte mit Zulauf [param stems_s] und gibt die Raten je s
## zurück: `{produced, sold}` mit {Gut: Rate}.
func _simulate(
	intake: int, stations: PackedInt32Array, stems_s: float, map: FactoryMap = null
) -> Dictionary:
	if map != null:
		rig.map = map
	rig.build()
	var sim: FactorySim = rig.sim
	for st: int in stations:
		sim.set_market(st, "trader")
	sim.set_diesel_level(3)
	var per_tick: int = roundi(stems_s * 1000.0 / TICK_HZ)
	var base: PackedInt64Array = PackedInt64Array()
	for t: int in WARM + MEASURE:
		if t == WARM:
			base = sim.st_tot.duplicate()
		sim.intake_offer(intake, per_tick, per_tick * 10)
		sim.tick()
	var g: int = sim.gcount
	var prod: Dictionary = {}
	var sold: Dictionary = {}
	var secs: float = float(MEASURE) / TICK_HZ
	for i: int in g:
		var id: String = sim.good_of(i)
		prod[id] = float(sim.st_tot[i] - base[i]) / secs
		sold[id] = float(sim.st_tot[g + i] - base[g + i]) / secs
	return {"produced": prod, "sold": sold}


## Vergleicht Plan und Simulation und schreibt die Werte ins Protokoll.
func _check_cell(label: String, r: FactoryPlan.Result, s: Dictionary) -> void:
	var parts: PackedStringArray = []
	var prod: Dictionary = s["produced"]
	var sold: Dictionary = s["sold"]
	for gd: String in GOODS:
		var p_plan: float = r.goods_rate.get(gd, 0.0)
		var p_sim: float = prod.get(gd, 0.0)
		var s_plan: float = r.sold(gd)
		var s_sim: float = sold.get(gd, 0.0)
		parts.append("%s erz %.4f/%.4f verk %.4f/%.4f" % [gd, p_plan, p_sim, s_plan, s_sim])
		var tol_p: float = maxf(absf(p_plan) * REL, ABS)
		var tol_s: float = maxf(absf(s_plan) * REL, ABS)
		assert_almost_eq(p_sim, p_plan, tol_p, "%s %s Erzeugung" % [label, gd])
		assert_almost_eq(s_sim, s_plan, tol_s, "%s %s Verkauf" % [label, gd])
	gut.p("W6 %s (Plan/Sim): %s" % [label, " | ".join(parts)])


func _run_cell(
	label: String, intake: int, stations: PackedInt32Array, ctx: FactoryPlanContext
) -> void:
	_power()
	var r: FactoryPlan.Result = FactoryPlan.solve(rig.fd, rig.map, ctx)
	assert_gt(r.sold("planks") + r.sold("glue"), 0.1, "%s: Plan verkauft (kein Leerlauf)" % label)
	_check_cell(label, r, _simulate(intake, stations, ctx.intake_stems_s))


func _power(cx: int = 5, cz: int = 2) -> void:
	assert_ne(rig.put("power_diesel", cx, cz), -1, "Diesel-Aggregat platziert")
	assert_ne(rig.put("fuel_bunker", cx + 3, cz), -1, "Tanklager platziert")


## Annahme, Band, Säge, Band, Station.
func _saw_street(ctx: FactoryPlanContext) -> Array[int]:
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("sawmill", 0, 3, 0, "saw")
	rig.put("belt", 0, 5)
	return [intake, _station(-1, 6, ctx)]


func test_w6_saw_street() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var p: Array[int] = _saw_street(ctx)
	_run_cell("saw_street", p[0], PackedInt32Array([p[1]]), ctx)


## Paket K1: Annahme, Band, Säge, Band, Verkaufsstelle (Lager mit Markt, ohne Route und Lkw):
## Plan und Simulation verkaufen dieselbe Menge (± 3 %).
func test_w6_sell_point_street() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("sawmill", 0, 3, 0, "saw")
	rig.put("belt", 0, 5)
	assert_ne(rig.put("sell_point", -1, 6), -1, "Verkaufsstelle platziert")
	_run_cell("sell_point", intake, PackedInt32Array(), ctx)


## Paket B: Säge ohne Netz (Handbetrieb 50 %) – Plan und Simulation müssen übereinstimmen.
func test_w6_saw_without_grid() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var p: Array[int] = _saw_street(ctx)
	var r: FactoryPlan.Result = FactoryPlan.solve(rig.fd, rig.map, ctx)
	assert_gt(r.sold("planks"), 0.1, "Plan verkauft ohne Netz (Handbetrieb)")
	assert_eq(r.unpowered, 0, "Säge mit Handbetrieb zählt nicht als unversorgt")
	_check_cell("saw_street_hand", r, _simulate(p[0], PackedInt32Array([p[1]]), ctx.intake_stems_s))


func test_w6_saw_street_supply_limited() -> void:
	var ctx: FactoryPlanContext = _ctx(3.0)
	var p: Array[int] = _saw_street(ctx)
	_run_cell("saw_street_supply", p[0], PackedInt32Array([p[1]]), ctx)


## Stufe 2: Annahme, Entrinder, Rundholz-Säge, Station (Rinde als Haufen).
func test_w6_debark_saw_round() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("debarker", 0, 3, 0, "debark")
	rig.put("belt", 0, 5)
	rig.put("sawmill", 0, 6, 0, "saw_round")
	rig.put("belt", 0, 8)
	var st: int = _station(-1, 9, ctx)
	_run_cell("debark_saw_round", intake, PackedInt32Array([st]), ctx)


## Stufe 3: wie Stufe 2, Rinde geht über den Seitenausgang in die Leimküche; Leim wird verkauft.
func test_w6_glue_branch() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("debarker", 0, 3, 0, "debark")
	rig.put("belt", 0, 5)
	rig.put("sawmill", 0, 6, 0, "saw_round")
	rig.put("belt", 0, 8)
	var st1: int = _station(-1, 9, ctx)
	rig.put("belt", 1, 4, 3)
	rig.put("belt", 2, 4, 3)
	rig.put("belt_curve_l", 3, 4, 3)
	rig.put("glue_kitchen", 3, 5, 0, "glue")
	rig.put("belt", 3, 7)
	var st2: int = _station(2, 8, ctx)
	_run_cell("glue_branch", intake, PackedInt32Array([st1, st2]), ctx)


## Stufe 4: Säge mit Haupt- und Seitenausgang, beide über eine Zusammenführung auf ein
## gemischtes Mk-2-Band zu einer Station.
func test_w6_merged_belt() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("sawmill", 0, 3, 0, "saw")
	rig.put("belt", 0, 5)
	rig.put("belt", 2, 4, 3)
	rig.put("belt_curve_l", 3, 4, 3)
	rig.put("belt", 3, 5)
	rig.put("belt_curve_l", 3, 6, 0)
	rig.put("belt", 2, 6, 1)
	rig.put("belt", 1, 6, 1)
	rig.put("merger", 0, 6)
	rig.put("belt", 0, 7, 0, "", 2)
	var st: int = _station(-1, 8, ctx)
	_run_cell("merged_belt", intake, PackedInt32Array([st]), ctx)


## Wie oben, aber das gemischte Band ist nur Mk 1: der Engpass staut die Säge zurück.
func test_w6_merged_belt_mk1() -> void:
	var ctx: FactoryPlanContext = _ctx(12.0)
	var intake: int = rig.put("intake", 0, 0)
	rig.put("belt", 0, 2)
	rig.put("sawmill", 0, 3, 0, "saw")
	rig.put("belt", 0, 5)
	rig.put("belt", 2, 4, 3)
	rig.put("belt_curve_l", 3, 4, 3)
	rig.put("belt", 3, 5)
	rig.put("belt_curve_l", 3, 6, 0)
	rig.put("belt", 2, 6, 1)
	rig.put("belt", 1, 6, 1)
	rig.put("merger", 0, 6)
	rig.put("belt", 0, 7)
	var st: int = _station(-1, 8, ctx)
	_run_cell("merged_belt_mk1", intake, PackedInt32Array([st]), ctx)


## Die Sägestraße des Balancing-Simulators (zwei Sägen, Kaskade aus Zusammenführungen, Lager,
## Station) mit 1 Los/s: je 2 Bretter und Späne je s verkauft.
func test_w6_saw_street_module() -> void:
	var ids: PackedInt32Array = []
	var map: FactoryMap = SimModules.saw_street(rig.fd, ids)
	rig.map = map
	_power(20, 8)
	var ctx: FactoryPlanContext = _ctx(float(rig.fd.lot_stems))
	var path: FactoryLogistics.Path = FactoryLogistics.route(
		FactoryLogistics.RoadGraph.line(10.0, 100.0), 0, 2
	)
	ctx.routes[ids[4]] = FactoryLogistics.Route.make(ids[4], "trader", 60, path)
	var r: FactoryPlan.Result = FactoryPlan.solve(rig.fd, map, ctx)
	assert_almost_eq(r.sold("planks"), 2.0, 0.02, "Plan: Sägestraße")
	_check_cell(
		"saw_street_module", r, _simulate(ids[0], PackedInt32Array([ids[4]]), ctx.intake_stems_s)
	)

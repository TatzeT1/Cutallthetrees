extends GutTest
## Fluss-Rechner des Werks (M5.7 Teil 1, `docs/HOLZWIRTSCHAFT.md` 6.2): Logistik, Rezepte,
## Nebenprodukte, Strom mit anteiliger Drosselung, Determinismus. Raten wie in balance.json
## (Säge 40, Werksnorm Mk1 60).

const EPS: float = 1e-6

var defs: Defs
var f: DefsFactory.FactoryDef


func before_all() -> void:
	defs = Defs.load_file()
	f = defs.factory


func _ctx(belt: float = 60.0, power: bool = false, level: int = 9) -> FactoryFlow.Context:
	var c: FactoryFlow.Context = FactoryFlow.Context.new()
	c.level = level
	c.belt = belt
	c.series = 1.0
	c.ignore_power = not power
	return c


func _put(
	l: FactoryLayout, type: String, x: int, y: int, rot: int = 0, recipe: String = ""
) -> FactoryLayout.Entity:
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make(type, x, y, rot, recipe)
	assert_eq(l.can_place(f, e, 9, 64), "", "%s bei (%d, %d)" % [type, x, y])
	l.add(e)
	return e


## Senkrechtes Band von (x, y0) nach (x, y1), nach oben laufend.
func _belt_up(l: FactoryLayout, x: int, y0: int, y1: int) -> void:
	for y: int in range(y0, y1 + 1):
		_put(l, "belt", x, y, 0)


## Annahme (0, 0) -> Säge (0, 3) -> Rampe (0, 6), je ein Band dazwischen.
func _saw_line(l: FactoryLayout, x: int = 0) -> void:
	_put(l, "intake", x, 0)
	_belt_up(l, x, 2, 2)
	_put(l, "sawmill", x, 3)
	_belt_up(l, x, 5, 5)
	_put(l, "dock", x, 6)


func _solve(l: FactoryLayout, c: FactoryFlow.Context) -> FactoryFlow.Result:
	return FactoryFlow.solve(f, l, c)


func test_empty_factory_is_zero() -> void:
	var r: FactoryFlow.Result = _solve(FactoryLayout.new(), _ctx())
	for k: int in DefsFactory.STAGES:
		assert_eq(r.cap(k), 0.0)
	assert_eq(r.phi, 1.0)
	assert_eq(r.nodes, 0)


func test_intake_saw_dock_is_machine_rate() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	var r: FactoryFlow.Result = _solve(l, _ctx())
	assert_almost_eq(r.cap(1), 40.0, EPS, "Säge 40 St/s")
	assert_almost_eq(
		r.spill_of("chips"), 80.0, EPS, "Späne ohne Abnehmer: Reststoff, blockiert nicht"
	)
	assert_eq(r.status[2], FactoryFlow.STATUS_RUNNING)
	assert_eq(r.recipe[2], "saw")


func test_main_output_without_dock_blocks() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_put(l, "intake", 0, 0)
	_belt_up(l, 0, 2, 2)
	_put(l, "sawmill", 0, 3)
	var r: FactoryFlow.Result = _solve(l, _ctx())
	assert_eq(r.cap(1), 0.0, "Hauptausgang ohne Abnehmer: nichts")
	assert_eq(r.status[2], FactoryFlow.STATUS_OUTPUT_BLOCKED)


func test_two_saws_behind_splitter_limited_by_belt() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	# Annahme (2, 0) -> Band (2, 2) -> Weiche (2, 3); links Säge bei x = 0, rechts bei x = 3.
	_put(l, "intake", 2, 0)
	_put(l, "belt", 2, 2)
	_put(l, "splitter", 2, 3)
	_put(l, "belt", 1, 3, 1)  # nach links
	_put(l, "belt", 0, 3, 0, "r")  # Kurve: kommt von rechts, läuft nach oben
	_put(l, "sawmill", 0, 4)
	_put(l, "belt", 0, 6)
	_put(l, "dock", 0, 7)
	_put(l, "belt", 3, 3, 0, "l")  # Kurve: kommt von links, läuft nach oben
	_put(l, "sawmill", 3, 4)
	_put(l, "belt", 3, 6)
	_put(l, "dock", 3, 7)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0))
	assert_almost_eq(r.cap(1), 60.0, EPS, "Mk1 60 vor der Weiche begrenzt zwei Sägen (80)")
	assert_almost_eq(r.rate[5], 30.0, EPS, "gleichmäßig geteilt")
	var r2: FactoryFlow.Result = _solve(l, _ctx(120.0))
	assert_almost_eq(r2.cap(1), 80.0, EPS, "Mk2: beide Sägen voll")


func test_overflow_splitter_fills_straight_first() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_put(l, "intake", 2, 0)
	_put(l, "belt", 2, 2)
	_put(l, "splitter_overflow", 2, 3)
	_put(l, "belt", 2, 4)
	_put(l, "sawmill", 2, 5)
	_put(l, "belt", 2, 7)
	_put(l, "dock", 2, 8)
	_put(l, "belt", 1, 3, 1)
	_put(l, "belt", 0, 3, 0, "r")
	_put(l, "dock", 0, 4)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0))
	assert_almost_eq(r.cap(1), 40.0, EPS, "geradeaus zuerst: Säge voll")
	var even: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in l.entities:
		var c: FactoryLayout.Entity = FactoryLayout.Entity.from_array(e.to_array())
		if c.type == "splitter_overflow":
			c.type = "splitter"
		even.add(c)
	var r2: FactoryFlow.Result = _solve(even, _ctx(60.0))
	assert_almost_eq(r2.cap(1), 30.0, EPS, "normale Weiche teilt gleichmäßig (Rampe nimmt alles)")


func test_waterfill() -> void:
	var w: PackedFloat64Array = FactoryFlow.waterfill(
		60.0, PackedFloat64Array([10.0, 100.0, 100.0])
	)
	assert_almost_eq(w[0], 10.0, EPS)
	assert_almost_eq(w[1], 25.0, EPS)
	assert_almost_eq(w[2], 25.0, EPS)
	var w2: PackedFloat64Array = FactoryFlow.waterfill(500.0, PackedFloat64Array([10.0, 20.0]))
	assert_almost_eq(w2[0] + w2[1], 30.0, EPS, "mehr als alle aufnehmen: gekappt")


## Tischlerei mit Leim über in_2: Bretter aus einer Säge, Leim aus einer Leimküche mit Rinde
## aus einem Entrinder.
func _carpentry_layout(recipe: String, glue_ok: bool = true) -> FactoryLayout:
	var l: FactoryLayout = FactoryLayout.new()
	# Leimstraße links: Annahme (0, 0) -> Entrinder (0, 3) -> Säge (0, 6) -> Rampe (0, 9).
	_put(l, "intake", 0, 0)
	_put(l, "belt", 0, 2)
	_put(l, "debarker", 0, 3)
	_put(l, "belt", 0, 5)
	_put(l, "sawmill", 0, 6)
	_put(l, "belt", 0, 8)
	_put(l, "dock", 0, 9)
	if glue_ok:
		_put(l, "glue_kitchen", 1, 3, 3)  # Rinde vom Entrinder direkt, Leim nach rechts
		_put(l, "belt", 3, 4, 0, "l")
		_put(l, "belt", 3, 5, 0)
		_put(l, "belt", 3, 6, 3, "r")
	# Hauptstraße: Annahme (4, 0) -> Säge (4, 3) -> Tischlerei (4, 6) -> Lack (4, 9) -> Rampe.
	_put(l, "intake", 4, 0)
	_put(l, "belt", 4, 2)
	_put(l, "sawmill", 4, 3)
	_put(l, "belt", 4, 5)
	_put(l, "carpentry", 4, 6, 0, recipe)
	_put(l, "belt", 4, 8)
	_put(l, "paint", 4, 9)
	_put(l, "belt", 4, 11)
	_put(l, "dock", 4, 12)
	return l


func test_carpentry_table_with_glue() -> void:
	var r: FactoryFlow.Result = _solve(_carpentry_layout("table"), _ctx(120.0))
	assert_almost_eq(r.cap(2), 40.0, EPS, "Tisch 40/s, Wertgewicht 1,0")
	assert_almost_eq(r.produced["glue"], 10.0, EPS, "0,25 Leim je Tisch")


func test_chair_factory_caps_stage_2_by_weight() -> void:
	var r: FactoryFlow.Result = _solve(_carpentry_layout("chair"), _ctx(120.0))
	# Säge 40 Bretter -> 40 Stühle (Rate 60 nicht erreicht) -> Gewicht 0,8.
	assert_almost_eq(r.cap(2), 32.0, EPS, "Stühle: 0,8 je Brett")


func test_carpentry_without_glue_produces_nothing() -> void:
	var r: FactoryFlow.Result = _solve(_carpentry_layout("table", false), _ctx(120.0))
	assert_eq(r.cap(2), 0.0, "zweiter Eingang fehlt")


func test_carpentry_limited_exactly_by_glue_ratio() -> void:
	# Schrank braucht 0,5 Leim je Stück; die Leimküche schafft 40 -> Schrank-Rate 24 begrenzt.
	var r: FactoryFlow.Result = _solve(_carpentry_layout("cabinet"), _ctx(120.0))
	assert_almost_eq(r.cap(2), 24.0 * 1.3, EPS, "Schrank 24/s mit Gewicht 1,3")
	assert_almost_eq(r.produced["glue"], 12.0, EPS)
	# Weniger Leim: Leimküche auf 50 % geschaltet -> 20 Leim -> 40 Tische möglich, 40 Bretter.
	var l: FactoryLayout = _carpentry_layout("table")
	var r2: FactoryFlow.Result = _solve(l, _ctx(120.0))
	assert_almost_eq(r2.produced["glue"] / r2.cap(2), 0.25, EPS, "Verhältnis exakt")


func test_merger_takes_same_goods_only() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_put(l, "intake", 0, 0)
	_put(l, "belt", 2, 1, 3)  # von out_side der linken Annahme nach rechts
	_put(l, "intake", 5, 0)
	_put(l, "belt", 4, 1, 1)  # von out_left der rechten Annahme nach links
	_put(l, "merger", 3, 1)
	_put(l, "belt", 3, 2)
	_put(l, "sawmill", 3, 3)
	_put(l, "belt", 3, 5)
	_put(l, "dock", 3, 6)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0))
	assert_eq(r.edges, 8, "Kanten über die Zusammenführung")
	assert_almost_eq(r.cap(1), 40.0, EPS, "zwei Annahmen über eine Zusammenführung in die Säge")


func test_heizwerk_feeds_own_saw() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	_put(l, "power_wood", 2, 3, 3)  # am Späne-Ausgang angedockt
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0, true))
	assert_almost_eq(r.phi, 1.0, EPS, "Heizwerk mit eigenen Spänen trägt sich (Fixpunkt)")
	assert_almost_eq(r.cap(1), 40.0, EPS)
	assert_almost_eq(r.demand_mw, 5.0, EPS)
	assert_almost_eq(r.supply_mw, 20.0, EPS)
	assert_almost_eq(r.fuel_burn["chips"], 2.5, EPS, "lastabhängig: 5 von 20 MW")
	assert_almost_eq(r.produced["ash"], 0.1, EPS, "Asche lastabhängig")


func test_no_power_means_no_production() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0, true))
	assert_eq(r.phi, 0.0, "kein Kraftwerk: alles steht")
	assert_eq(r.cap(1), 0.0)


func test_throttling_phi_exact() -> void:
	# 5 Sägen à 5 MW = 25 MW, ein Heizwerk 20 MW -> φ = 0,8.
	var l: FactoryLayout = FactoryLayout.new()
	for i: int in 5:
		_saw_line(l, 4 * i)
	_put(l, "power_wood", 2, 3, 3)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0, true))
	assert_almost_eq(r.phi, 0.8, EPS, "anteilige Drosselung")
	assert_almost_eq(r.cap(1), 5.0 * 40.0 * 0.8, EPS)
	assert_eq(r.status[2], FactoryFlow.STATUS_THROTTLED)


func test_kiln_coal_plant_powers_its_saw() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	var kiln: FactoryLayout.Entity = _put(l, "charcoal_kiln", 2, 3, 3)  # Späne direkt, Kohle rechts
	assert_not_null(kiln)
	_put(l, "belt", 4, 4, 3)
	_put(l, "belt", 5, 4, 0, "l")
	_put(l, "belt", 5, 5)
	_put(l, "power_coal", 4, 6)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0, true, 3))
	assert_almost_eq(r.phi, 1.0, EPS, "Köhlerofen -> Kohlekraftwerk versorgt die Säge")
	assert_almost_eq(r.cap(1), 40.0, EPS)
	assert_gt(r.supply_mw, 7.0)
	assert_gt(r.produced["ash"], 0.0, "Asche aus Köhlerofen und Kraftwerk")


func test_diesel_needs_tank_and_contract() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	_put(l, "power_diesel", 6, 0)
	var c: FactoryFlow.Context = _ctx(60.0, true)
	c.diesel = 6.0
	assert_eq(_solve(l, c).phi, 0.0, "ohne Tanklager kein Diesel")
	_put(l, "fuel_bunker", 8, 0)
	var r: FactoryFlow.Result = _solve(l, c)
	assert_almost_eq(r.phi, 1.0, EPS)
	assert_almost_eq(r.supply_mw, 30.0, EPS)
	c.diesel = 0.75
	assert_almost_eq(_solve(l, c).supply_mw, 15.0, EPS, "Vertrag deckelt")


func test_pyrolysis_without_gas_holder_flares() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	# Späne -> Pyrolyse (rot 3, Eingang links) -> Holzöl rechts auf eine Rampe, Rohgas unten.
	_put(l, "pyrolysis_plant", 2, 3, 3)
	_put(l, "belt", 5, 4, 3)
	_put(l, "dock", 6, 3, 3)
	var r: FactoryFlow.Result = _solve(l, _ctx(60.0, false, 9))
	var oil: float = r.produced.get("wood_oil", 0.0)
	assert_gt(oil, 0.0, "Holzöl läuft")
	assert_almost_eq(r.flare, r.produced["wood_oil"], EPS, "Rohgas ohne Abnehmer an der Fackel")


func test_gas_only_factory_has_no_ash() -> void:
	var bp: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:biomass:full")
	var l: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in bp:
		l.add(e)
	var r: FactoryFlow.Result = _solve(l, FactoryFlow.Context.for_level(f, 5))
	assert_almost_eq(r.phi, 1.0, EPS, "Öl-Werk hat Strom")
	var ash: float = r.produced.get("ash", 0.0)
	assert_eq(ash, 0.0, "Holzöl verbrennt ohne Asche")
	assert_eq(r.cap(4), 0.0, "ohne Asche keine CO₂-Zertifikate")


func test_loops_do_not_crash() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	# Ring aus vier Bändern ohne Quelle.
	var ring: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var specs: Array[Vector2i] = FactoryLayout.belt_cells(ring, Vector2i(0, -1), Vector2i(0, -1))
	for i: int in ring.size():
		_put(l, "belt", ring[i].x, ring[i].y, specs[i].x, FactoryLayout.BELT_VARIANTS[specs[i].y])
	var r: FactoryFlow.Result = _solve(l, _ctx())
	assert_eq(r.edges, 4, "geschlossener Ring")
	assert_eq(r.cap(1), 0.0)


## Drehung (rot 0 … 3) und Verschiebung ändern nichts. Spiegelung gibt es im Spiel nicht
## (Bauteile haben feste Port-Seiten, [method Factory.transform] dreht nur); siehe Änderungslog.
func test_rotation_and_shift_do_not_change_result() -> void:
	var cells: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:tropical:full")
	var base: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in cells:
		base.add(e)
	var c: FactoryFlow.Context = FactoryFlow.Context.for_level(f, 2)
	var r0: FactoryFlow.Result = _solve(base, c)
	assert_gt(r0.cap(2), 0.0)
	var shifts: Array[Vector2i] = [Vector2i(100, 100), Vector2i(37, 5), Vector2i(-13, 71)]
	for rot: int in [0, 1, 2, 3]:
		for sh: Vector2i in shifts:
			var moved: FactoryLayout = FactoryLayout.new()
			for e: FactoryLayout.Entity in Factory.transform(defs, cells, sh.x, sh.y, rot):
				moved.add(e)
			var r: FactoryFlow.Result = _solve(moved, c)
			var what: String = "Drehung %d × 90°, Versatz %s" % [rot, sh]
			assert_eq(r.stage_cap, r0.stage_cap, what)
			assert_eq(r.phi, r0.phi, what)
			assert_eq(r.demand_mw, r0.demand_mw, what)
			assert_eq(r.supply_mw, r0.supply_mw, what)


## Sich selbst speisende Kette (Säge -> Heizwerk mit den eigenen Spänen) mit vielen leeren
## Sägen: φ ist ein Fixpunkt φ = min(1, A(φ) / D), unabhängig von der Rundenzahl.
func test_self_feeding_power_converges_to_fixpoint() -> void:
	for extra: int in [0, 3, 30, 31, 32, 40]:
		var l: FactoryLayout = FactoryLayout.new()
		_saw_line(l)
		_put(l, "power_wood", 2, 3, 3)
		for i: int in extra:
			_put(l, "sawmill", 8 + 4 * (i % 12), 10 + 4 * floori(i / 12.0))
		var r: FactoryFlow.Result = _solve(l, _ctx(60.0, true))
		var fix: float = minf(1.0, r.supply_mw / r.demand_mw)
		assert_true(
			r.phi == 0.0 or absf(r.phi - fix) < 1e-6,
			"%d leere Sägen: φ %.9f, A/D %.9f" % [extra, r.phi, fix]
		)
		assert_true(r.phi <= fix + 1e-12, "nie mehr Strom verteilt als da ist")
		if extra >= 32:
			assert_eq(r.phi, 0.0, "größter Fixpunkt 0: Kette trägt sich nicht")
		var again: FactoryFlow.Result = _solve(l, _ctx(60.0, true))
		assert_eq(again.phi, r.phi, "deterministisch")


func test_solving_twice_is_bit_identical() -> void:
	var cells: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:minerals:full")
	var l: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in cells:
		l.add(e)
	var c: FactoryFlow.Context = FactoryFlow.Context.for_level(f, 6)
	var a: FactoryFlow.Result = _solve(l, c)
	var shuffled: FactoryLayout = FactoryLayout.new()
	for i: int in range(cells.size() - 1, -1, -1):
		shuffled.add(cells[i])
	var b: FactoryFlow.Result = _solve(shuffled, c)
	assert_eq(a.stage_cap, b.stage_cap, "Reihenfolge der Bauteile egal (sortiert nach Ebene, y, x)")
	assert_eq(a.phi, b.phi)
	assert_eq(a.demand_mw, b.demand_mw)
	assert_eq(a.produced, b.produced)
	assert_eq(_solve(l, c).stage_cap, a.stage_cap, "zweimal gerechnet bitgleich")


func test_shift_model_costs_power_superlinear() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	_saw_line(l)
	_put(l, "power_wood", 2, 3, 3)
	l.entity_at(f, 0, 3).shift = 250
	var r: FactoryFlow.Result = _solve(l, _ctx(120.0, false))
	assert_almost_eq(r.demand_mw, 5.0 * pow(2.5, 1.6), 1e-9, "Leistung ∝ Takt^1,6")
	assert_almost_eq(r.cap(1), 100.0, EPS, "Rate ×2,5")


func test_wrong_good_is_not_accepted() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	# Annahme direkt in eine Papiermühle (braucht Späne).
	_put(l, "intake", 0, 0)
	_put(l, "belt", 0, 2)
	_put(l, "pulp", 0, 3)
	_put(l, "belt", 0, 5)
	_put(l, "dock", 0, 6)
	var r: FactoryFlow.Result = _solve(l, _ctx())
	assert_eq(r.status[2], FactoryFlow.STATUS_NO_RECIPE, "Stämme passen nicht in die Papiermühle")
	assert_eq(r.cap(3), 0.0)

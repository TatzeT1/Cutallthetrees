extends GutTest
## Werks-Daten (M5.7 Teil 1, `docs/HOLZWIRTSCHAFT.md` 9.5): Validator, Abgleich mit den
## Modell-Manifesten, Musterwerke (Asserts F1, F2, F7).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-6
## Assert F1: Vollausbau jeder Stufe schafft so viele Weltstämme/s.
const F1_MIN_CAP: float = 150.0
## Assert F2: Gesamtwerk bei P9 trägt wS = 150 auf allen Stufen.
const F2_WS: float = 150.0
## Assert F7: Preis ohne Werk bei P8 höchstens dieser Anteil des vollen Preises.
const F7_MAX_SHARE: float = 0.10

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func test_balance_factory_is_valid() -> void:
	assert_eq(defs.errors, PackedStringArray(), "balance.json gültig")
	assert_true(defs.factory.enabled)
	assert_gt(defs.factory.items.size(), 20)
	assert_gt(defs.factory.recipes.size(), 20)
	assert_not_null(defs.factory.item("charcoal"))
	assert_not_null(defs.factory.part("pyrolysis_plant"))
	assert_not_null(defs.factory.recipe("tpl_species"))
	assert_eq(defs.factory.recipes_for("carpentry").size(), 3, "Stuhl, Tisch, Schrank")


func test_parts_match_model_manifests() -> void:
	var errs: PackedStringArray = DefsFactory.check_manifests(defs)
	assert_eq(errs, PackedStringArray(), "Ports und Grundflächen wie in den Manifesten")


func test_manifest_check_finds_wrong_port() -> void:
	var d: Defs = Defs.load_file()
	d.factory.part("sawmill").ports["in"] = Vector2i(1, -2)
	d.factory.part("sawmill").size = Vector2i(3, 2)
	var errs: PackedStringArray = DefsFactory.check_manifests(d)
	assert_eq(errs.size(), 2, "\n".join(errs))
	assert_false(DefsFactory.check_manifests(d, "res://nicht_da").is_empty(), "fehlende Manifeste")


func test_fixture_without_factory_is_disabled() -> void:
	var d: Defs = Fixture.minimal_defs()
	assert_true(d.is_valid())
	assert_false(d.factory.enabled, "kleine Test-Daten ohne Werk")
	assert_false(Factory.enabled(d))


func _broken(mutate: Callable) -> PackedStringArray:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	mutate.call(data)
	return Defs.from_dict(data).errors


func test_validator_catches_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(d: Dictionary) -> void: (d["recipes"] as Array)[0]["machine"] = "laserkanone"
	)
	assert_true(errs.size() > 0 and errs[0].contains("laserkanone"), "\n".join(errs))
	errs = _broken(func(d: Dictionary) -> void: (d["factory"] as Dictionary)["outsourcing"] = [0.5])
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("outsourcing")))
	errs = _broken(
		func(d: Dictionary) -> void:
			(d["factory"] as Dictionary)["outsourcing"] = [
				0.0, 0.7, 0.7, 0.7, 0.4, 0.5, 0.0, 0.0, 0.0, 0.0
			]
	)
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("monoton")))
	errs = _broken(func(d: Dictionary) -> void: (d["machines"] as Array)[7]["ports"]["in"] = [0, 0])
	assert_true(
		Array(errs).any(func(e: String) -> bool: return e.contains("Rand")), "\n".join(errs)
	)
	errs = _broken(
		func(d: Dictionary) -> void: (d["power_plants"] as Array)[0]["fuels"] = ["planks"]
	)
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("Brennwert")))
	errs = _broken(func(d: Dictionary) -> void: (d["items"] as Array)[3]["stage"] = 0)
	assert_false(errs.is_empty(), "Stufengut ohne Stufe")
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["factory"] as Dictionary)["blueprints"] as Array)[0]["groups"] = [
				[[1, 2, 0, "x", 0, "", 100]]
			]
	)
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("unbekanntes Bauteil")))
	errs = _broken(func(d: Dictionary) -> void: (d["factory"] as Dictionary)["phases"] = [])
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("phases")))
	errs = _broken(func(d: Dictionary) -> void: (d["recipes"] as Array)[0]["in"] = {"a": 1, "b": 2})
	assert_true(Array(errs).any(func(e: String) -> bool: return e.contains("genau ein Gut")))
	errs = _broken(
		func(d: Dictionary) -> void:
			var refs: Array = d["refinements"]
			var extra: Dictionary = (refs[refs.size() - 1] as Dictionary).duplicate()
			extra["id"] = "elfte"
			refs.append(extra)
	)
	assert_true(
		Array(errs).any(func(e: String) -> bool: return e.contains("höchstens 10 Veredelungen")),
		"\n".join(errs)
	)


func test_part_costs() -> void:
	var saw: DefsFactory.PartDef = defs.factory.part("sawmill")
	assert_almost_eq(saw.base_cost, 0.03 * defs.refinements[1].cost, EPS, "Anteil an Bauholz")
	var intake: DefsFactory.PartDef = defs.factory.part("intake")
	assert_eq(Factory.unit_price(intake, 0), 0.0, "erste Annahme gratis")
	assert_eq(Factory.unit_price(intake, 1), 250.0, "M5.8: Geldmaßstab ×0,25")
	assert_almost_eq(Factory.unit_price(saw, 2), saw.base_cost * 1.21, EPS)
	assert_true(saw.is_machine())
	assert_true(defs.factory.part("power_coal").is_plant())
	assert_eq(DefsFactory.normal_of(saw, "out_side"), Vector2i(1, 0))
	assert_eq(DefsFactory.normal_of(saw, "nichts"), Vector2i.ZERO)


func test_phases_grow_and_recipes_accept() -> void:
	var f: DefsFactory.FactoryDef = defs.factory
	assert_eq(f.phase(0).area, 0, "ohne Bauholz kein Werk")
	assert_gt(f.phase(1).belt, 0.0)
	assert_eq(f.phase(99).series, f.phase(9).series, "begrenzt")
	assert_eq(f.stage_of("lease"), 3)
	assert_eq(f.stage_of("chips"), 0)
	var saw: DefsFactory.RecipeDef = f.recipe("saw")
	assert_true(saw.accepts("debarked") and saw.accepts("log"))
	assert_false(saw.has_in2())
	assert_true(f.recipe("tpl_co2").has_in2())
	assert_not_null(f.blueprint(1))
	assert_null(f.blueprint(0))


func _layout(id: String) -> FactoryLayout:
	var l: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in Factory.blueprint_cells(defs, id):
		l.add(e)
	return l


func test_f1_every_full_blueprint_reaches_target_with_own_power() -> void:
	for k: int in range(1, defs.refinements.size() - 1):
		var id: String = Factory.blueprint_id(defs, k, Factory.SIZE_FULL)
		assert_ne(id, "", "Musterwerk für Stufe %d" % k)
		var l: FactoryLayout = _layout(id)
		var area: int = defs.factory.phase(k).area
		var probe: FactoryLayout = FactoryLayout.new()
		for e: FactoryLayout.Entity in l.entities:
			assert_eq(probe.can_place(defs.factory, e, k, area), "", "%s platzierbar" % id)
			probe.add(e)
		var r: FactoryFlow.Result = FactoryFlow.solve(
			defs.factory, l, FactoryFlow.Context.for_level(defs.factory, k)
		)
		assert_true(r.cap(k) >= F1_MIN_CAP, "F1 %s: cap_%d = %.1f" % [id, k, r.cap(k)])
		assert_almost_eq(r.phi, 1.0, EPS, "F1 %s: Strom aus der eigenen Kette" % id)
		var base: FactoryFlow.Result = FactoryFlow.solve(
			defs.factory,
			_layout(Factory.blueprint_id(defs, k, Factory.SIZE_BASE)),
			FactoryFlow.Context.for_level(defs.factory, k)
		)
		assert_almost_eq(base.phi, 1.0, EPS, "Grundausbau %s stromautark" % id)
		assert_gt(base.cap(k), 50.0, "Grundausbau %s trägt" % id)


func test_f2_whole_factory_at_p9() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	for k: int in range(1, defs.refinements.size()):
		for e: FactoryLayout.Entity in Factory.blueprint_cells(
			defs, Factory.blueprint_id(defs, k, Factory.SIZE_FULL)
		):
			assert_eq(
				l.can_place(defs.factory, e, 9, defs.factory.phase(9).area), "", "ohne Überlappung"
			)
			l.add(e)
	assert_true(l.entities.size() <= defs.factory.max_entities, "F2: höchstens 1.000 Teile")
	var r: FactoryFlow.Result = FactoryFlow.solve(
		defs.factory, l, FactoryFlow.Context.for_level(defs.factory, 9)
	)
	for k: int in range(1, DefsFactory.STAGES):
		assert_true(r.cap(k) >= F2_WS, "F2: u_%d = 1 bei wS = 150 (cap %.0f)" % [k, r.cap(k)])
	assert_almost_eq(r.phi, 1.0, EPS, "F2: Strom nur aus eigenem Holz und Diesel-Vertrag")
	# Bilanz: Brennstoffe aus dem Werk (Späne, Rinde, Kohle, Holzöl, Gas) deckt das Werk selbst;
	# nur Diesel kommt über den Vertrag von außen.
	for good: String in ["chips", "bark", "ash"]:
		var got: float = r.produced.get(good, 0.0)
		assert_gt(got, 0.0, "F2: %s fällt an" % good)
	for good: String in r.fuel_burn:
		if good == "diesel":
			continue
		var made: float = r.produced.get(good, 0.0)
		assert_true(
			r.fuel_burn[good] <= made * (1.0 + 1e-9) + EPS,
			"F2: Bilanz %s: verbrannt %.3f ≤ erzeugt %.3f" % [good, r.fuel_burn[good], made]
		)


func test_f7_price_without_factory_at_p8() -> void:
	var full: float = defs.refinements[7].price_per_tree
	var share: float = Factory.price_without_factory(defs, 7) / full
	assert_true(share <= F7_MAX_SHARE, "F7: ohne Werk %.1f %% des Preises bei P8" % (share * 100.0))
	assert_almost_eq(
		Factory.price_without_factory(defs, 0), defs.refinements[0].price_per_tree, EPS
	)
	assert_gt(Factory.price_without_factory(defs, 1) / defs.refinements[1].price_per_tree, 0.75)

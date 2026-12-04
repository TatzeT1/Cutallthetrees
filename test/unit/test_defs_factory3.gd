extends GutTest
## Werksdaten Schema 3 (M5.9 Teil 1, Paket A; `docs/HOLZWIRTSCHAFT.md` 2, 3, 4, 6, 9.8): Laden,
## Validator, Abgleich mit den Modell-Manifesten.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


## Fehler von balance.json, nachdem [param mutate] den Abschnitt "factory3" verändert hat.
func _broken(mutate: Callable) -> PackedStringArray:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	mutate.call(data["factory3"])
	return Defs.from_dict(data).errors


func _has_error(errs: PackedStringArray, part: String) -> bool:
	for e: String in errs:
		if e.contains(part):
			return true
	return false


func test_balance_factory3_is_valid() -> void:
	assert_eq(defs.errors, PackedStringArray(), "balance.json gültig")
	var f: DefsFactory3.Factory3Def = defs.factory3
	assert_true(f.enabled)
	assert_eq(f.items.size(), 31)
	assert_eq(f.recipes.size(), 31)
	assert_gt(f.parts.size(), 35)
	assert_not_null(f.item("co2cert"))
	assert_not_null(f.part("pyrolysis_plant"))
	assert_not_null(f.recipe("species"))
	assert_null(f.item("nope"))
	assert_null(f.part("nope"))
	assert_null(f.recipe("nope"))
	assert_eq(f.item_index("log"), 0)
	assert_eq(f.item_index("nope"), -1)
	assert_eq(f.recipes_for("carpentry").size(), 5, "Stuhl, Tisch, Schrank, Koffer, Regal")
	assert_eq(f.recipes_for("sawmill").size(), 2)


func test_settings_and_helpers() -> void:
	var f: DefsFactory3.Factory3Def = defs.factory3
	assert_eq(f.tick_hz, 10)
	assert_eq(f.cell_units, 240)
	assert_eq(f.lot_stems, 12)
	assert_eq(f.limit("machines"), 600)
	assert_eq(f.limit("parts"), 12000)
	assert_eq(f.limit("nope"), 0)
	assert_eq(f.level_height_cm(0), 0)
	assert_eq(f.level_height_cm(1), 100, "Fundament +1 m")
	assert_eq(f.level_height_cm(2), 600, "Etage +5 m")
	assert_almost_eq(f.belt_per_min(1), 60.0, 1e-9)
	assert_almost_eq(f.belt_per_min(2), 120.0, 1e-9)
	assert_almost_eq(f.belt_per_min(3), 240.0, 1e-9)
	assert_almost_eq(f.belt_per_min(4), 480.0, 1e-9)
	assert_eq(f.belt_per_min(9), 0.0)
	assert_not_null(f.belt(4))
	assert_null(f.belt(5))
	assert_not_null(f.market("trader"))
	assert_null(f.market("nope"))
	assert_almost_eq(f.market("trader").finance_factor, 0.5, 1e-9)
	assert_true(f.item("co2cert").is_finance())
	assert_false(f.item("planks").is_finance())
	assert_eq(f.item("charcoal").fuel_kj(), 300000)


func test_recipes_are_integer_and_sorted_by_item() -> void:
	var f: DefsFactory3.Factory3Def = defs.factory3
	var saw: DefsFactory3.RecipeDef = f.recipe("saw")
	assert_eq(saw.cycle_ticks, 20, "2 s bei 10 Hz")
	assert_eq(saw.in_goods, PackedStringArray(["log"]))
	assert_eq(saw.out_qty, PackedInt32Array([2]))
	assert_eq(saw.side_goods, PackedStringArray(["chips"]))
	assert_eq(saw.side_sink, "spill")
	assert_eq(f.recipe("pyro").side_sink, "flare")
	var chair: DefsFactory3.RecipeDef = f.recipe("chair")
	assert_eq(chair.in_goods, PackedStringArray(["planks", "glue"]), "nach Güterindex")
	assert_eq(chair.in_amount("planks"), 2)
	assert_eq(chair.in_amount("glue"), 1)
	assert_eq(chair.in_amount("log"), 0)
	assert_true(chair.has_in2())
	assert_false(f.recipe("saw").has_in2())
	assert_eq(f.recipe("cabinet").cycle_ticks, 120)


func test_plants_burn_rates_match_concept() -> void:
	# Brennstoffverbrauch bei Volllast = MW / (Brennwert × Wirkungsgrad) (Abschnitt 6.2).
	var f: DefsFactory3.Factory3Def = defs.factory3
	var wood: DefsFactory3.PartDef = f.part("power_wood")
	assert_true(wood.is_plant())
	assert_eq(wood.radius_m, 40)
	assert_almost_eq(_per_min(f, wood, "chips"), 30.0, 0.01)
	assert_almost_eq(_per_min(f, wood, "pellets"), 10.0, 0.01)
	assert_almost_eq(_per_min(f, wood, "log"), 8.0, 0.01)
	assert_almost_eq(_per_min(f, f.part("power_coal"), "charcoal"), 30.0, 0.01)
	assert_almost_eq(_per_min(f, f.part("power_coal"), "briquettes"), 20.0, 0.01)
	assert_almost_eq(_per_min(f, f.part("power_oil"), "wood_oil"), 16.67, 0.01)
	assert_almost_eq(_per_min(f, f.part("power_gas"), "pyrogas"), 30.0, 0.01)
	assert_almost_eq(_per_min(f, f.part("power_megablock"), "briquettes"), 133.3, 0.1)
	assert_almost_eq(_per_min(f, f.part("power_megablock"), "charcoal"), 200.0, 0.01)
	assert_true(f.part("power_diesel").diesel)


func _per_min(f: DefsFactory3.Factory3Def, plant: DefsFactory3.PartDef, good: String) -> float:
	var mws: float = float(f.item(good).fuel_mws) * float(plant.efficiency_pct) / 100.0
	return float(plant.power_kw) / 1000.0 / mws * 60.0


func test_part_flags_and_ports() -> void:
	var f: DefsFactory3.Factory3Def = defs.factory3
	assert_true(f.part("belt").is_belt())
	assert_false(f.part("belt").is_node())
	assert_true(f.part("splitter").is_distributor())
	assert_true(f.part("sorter").is_distributor())
	assert_false(f.part("sawmill").is_distributor())
	assert_true(f.part("sawmill").is_machine())
	assert_true(f.part("storage_s").is_node())
	assert_false(f.part("power_node").is_node(), "ohne Ports")
	assert_eq(f.part("belt_ramp").port_dh("out_main"), 100)
	assert_eq(f.part("belt_ramp").port_dh("in"), 0)
	assert_eq(f.part("belt_lift").port_dh("out_main"), 500)
	assert_eq(f.part("bridge").lanes.size(), 2)
	assert_eq(f.part("belt_lift").levels, 2)
	assert_true(f.part("intake").free_first)
	assert_eq(DefsFactory3.normal_of(Vector2i(2, 2), Vector2i(-1, 2)), Vector2i(0, 1))
	assert_eq(DefsFactory3.normal_of(Vector2i(2, 2), Vector2i(2, 1)), Vector2i(1, 0))
	assert_eq(DefsFactory3.normal_of(Vector2i(2, 2), Vector2i(1, 1)), Vector2i.ZERO, "innen")
	assert_eq(DefsFactory3.normal_of(Vector2i(2, 2), Vector2i(2, 2)), Vector2i.ZERO, "Ecke")
	assert_true(DefsFactory3.is_input_port("in_2"))
	assert_false(DefsFactory3.is_input_port("out_main"))


func test_every_machine_has_recipes_and_every_good_a_producer() -> void:
	var f: DefsFactory3.Factory3Def = defs.factory3
	for m: DefsFactory3.PartDef in f.parts:
		if m.is_machine():
			assert_false(f.recipes_for(m.id).is_empty(), "Rezept für %s" % m.id)
	assert_eq(f.item("log").role, "raw")


func test_parts_match_model_manifests() -> void:
	var errs: PackedStringArray = DefsFactory3.check_manifests(defs)
	assert_eq(errs, PackedStringArray(), "Ports und Grundflächen wie in den Manifesten")
	assert_eq(DefsFactory3Check.manifests(defs), errs)


func test_manifest_check_finds_wrong_port() -> void:
	var d: Defs = Defs.load_file()
	d.factory3.part("sawmill").ports["in"] = Vector2i(1, -2)
	d.factory3.part("sawmill").size = Vector2i(3, 2)
	d.factory3.part("belt_ramp").port_dh_cm["out_main"] = 500
	var errs: PackedStringArray = DefsFactory3.check_manifests(d)
	assert_eq(errs.size(), 3, "\n".join(errs))
	assert_false(DefsFactory3.check_manifests(d, "res://nicht_da").is_empty(), "keine Manifeste")


func test_fixture_without_factory3_is_disabled() -> void:
	var d: Defs = Fixture.minimal_defs()
	assert_true(d.is_valid())
	assert_false(d.factory3.enabled)
	assert_eq(DefsFactory3.check_manifests(d).size(), 0)


func test_validator_catches_item_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			f["items"][4]["value"] = 100.0
			f["items"][0]["role"] = "bogus"
			f["items"][1]["stage"] = 12
			f["items"][24]["fuel_mws"] = 0
	)
	assert_true(_has_error(errs, "items[4].value"), "V weicht ab: %s" % [errs])
	assert_true(_has_error(errs, "items[0].role"), str(errs))
	assert_true(_has_error(errs, "items[1].stage"), str(errs))
	assert_true(_has_error(errs, "items[24].fuel_mws"), str(errs))


func test_parser_catches_recipe_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			f["recipes"][0]["in"] = {"unobtainium": 1}
			f["recipes"][1]["cycle_s"] = 0.25
			f["recipes"][2]["out"] = {"chips": 0}
	)
	assert_true(_has_error(errs, "recipes[0].in"), str(errs))
	assert_true(_has_error(errs, "recipes[1].cycle_s"), str(errs))
	assert_true(_has_error(errs, "recipes[2].out.chips"), str(errs))


func test_validator_catches_recipe_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			f["recipes"][5]["machine"] = "belt"
			f["recipes"][6]["unlock"] = "nirgendwo"
			f["recipes"][3]["side"] = {"bark": 1}
			f["recipes"][3]["side_sink"] = "wohin"
	)
	assert_true(_has_error(errs, "recipes[5].machine"), str(errs))
	assert_true(_has_error(errs, "recipes[6].unlock"), str(errs))
	assert_true(_has_error(errs, "recipes[3].side_sink"), str(errs))


func test_validator_catches_missing_in2_and_producer() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			for part: Dictionary in f["parts"]:
				if part["id"] == "carpentry":
					(part["ports"] as Dictionary).erase("in_2")
			for r: Dictionary in f["recipes"]:
				if r["id"] == "glue":
					r["out"] = {"bark": 1}
	)
	assert_true(_has_error(errs, "in_2"), str(errs))
	assert_true(_has_error(errs, "kein Rezept erzeugt 'glue'"), str(errs))


func test_validator_catches_part_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			var p: Array = f["parts"]
			p[0]["kind"] = "zauberei"
			p[8]["ports"]["in"] = [1, -1]
			p[9]["size"] = [0, 1]
			p[10]["unlock"] = "unbekannt"
			p[12]["group"] = "machines"
			p[13]["ports"]["in_2"] = [0, -1]
	)
	assert_true(_has_error(errs, "parts[0].kind"), str(errs))
	assert_true(_has_error(errs, "parts[8].ports.in"), "nicht auf einer Kante: %s" % [errs])
	assert_true(_has_error(errs, "parts[9].size"), str(errs))
	assert_true(_has_error(errs, "parts[10].unlock"), str(errs))
	assert_true(_has_error(errs, "parts[12].group"), str(errs))
	assert_true(_has_error(errs, "parts[13].ports.in_2"), "gleiche Lage: %s" % [errs])


## Paket K1: Feld `market` (Verkaufsstelle) nur bei Lagern mit bekanntem Markt.
func test_market_field_only_on_storage_with_known_market() -> void:
	var sp: DefsFactory3.PartDef = defs.factory3.part("sell_point")
	assert_not_null(sp)
	assert_true(sp.is_sell_point())
	assert_eq(sp.market, "trader")
	assert_false(defs.factory3.part("storage_s").is_sell_point())
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			for pt: Dictionary in f["parts"]:
				if pt["id"] == "sell_point":
					pt["market"] = "mars"
				if pt["id"] == "sawmill":
					pt["market"] = "trader"
	)
	assert_true(_has_error(errs, "sell_point") or _has_error(errs, ".market"), str(errs))
	var kinds: int = 0
	for e: String in errs:
		if e.contains(".market"):
			kinds += 1
	assert_eq(kinds, 2, "unbekannter Markt und Markt an Maschine: %s" % [errs])


func test_unpowered_pct_field() -> void:
	assert_eq(defs.factory3.part("sawmill").unpowered_pct, 50, "Sägewerk: Handbetrieb 50 %")
	assert_eq(defs.factory3.part("chipper").unpowered_pct, 0, "übrige Maschinen: kein Handbetrieb")
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			for pt: Dictionary in f["parts"]:
				if pt["id"] == "sawmill":
					pt["unpowered_pct"] = 120
				if pt["id"] == "belt":
					pt["unpowered_pct"] = 10
	)
	assert_true(_has_error(errs, "unpowered_pct"), "über 100 und an Nicht-Maschine: %s" % [errs])


func test_validator_catches_port_alignment() -> void:
	# Ein Port auf einer Feldecke statt der Feldmitte (gerade Summe aus Größe und Lage).
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			for part: Dictionary in f["parts"]:
				if part["id"] == "sawmill":
					part["ports"]["in"] = [0, -2]
	)
	assert_true(_has_error(errs, "Feldkante"), str(errs))


func test_validator_catches_plant_and_belt_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			for part: Dictionary in f["parts"]:
				if part["id"] == "power_coal":
					part["fuels"] = ["planks"]
				if part["id"] == "power_diesel":
					part["fuels"] = ["chips"]
				if part["id"] == "belt":
					part["lanes"] = [["out_main", "in"]]
			f["belts"][1]["speed_u"] = 60
	)
	assert_true(_has_error(errs, "kein Gut mit Brennwert"), str(errs))
	assert_true(_has_error(errs, "Diesel"), str(errs))
	assert_true(_has_error(errs, "kein Eingang"), str(errs))
	assert_true(_has_error(errs, "belts[1].speed_u"), "v < S: %s" % [errs])


func test_parser_catches_settings_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			(f["settings"]["limits"] as Dictionary).erase("machines")
			f["settings"]["bogus"] = 1
	)
	assert_true(_has_error(errs, "limits.machines"), str(errs))
	assert_true(_has_error(errs, "settings.bogus"), "unbekanntes Feld: %s" % [errs])


func test_validator_catches_settings_errors() -> void:
	var errs: PackedStringArray = _broken(
		func(f: Dictionary) -> void:
			f["settings"]["shift_steps"] = [50, 150]
			f["settings"]["stage_price"] = [1, 3, 2, 4, 5, 6, 7, 8, 9]
			f["settings"]["outsourcing"][1] = 1.5
			f["markets"] = [{"id": "harbor", "finance_factor": 1.0}]
	)
	assert_true(_has_error(errs, "shift_steps"), str(errs))
	assert_true(_has_error(errs, "stage_price"), str(errs))
	assert_true(_has_error(errs, "outsourcing[1]"), str(errs))
	assert_true(_has_error(errs, "'trader' fehlt"), str(errs))


func test_validator_rejects_unknown_top_key() -> void:
	var errs: PackedStringArray = _broken(func(f: Dictionary) -> void: f["unsinn"] = 1)
	assert_true(_has_error(errs, "factory3.unsinn"), str(errs))

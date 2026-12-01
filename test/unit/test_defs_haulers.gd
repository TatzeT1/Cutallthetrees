extends GutTest
## Abholer- und Forst-Daten (M5.8 Teil B2, `docs/FORTSCHRITT.md` 6, 7, 11): Laden und Validator.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _broken(mutate: Callable) -> PackedStringArray:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	mutate.call(data)
	return Defs.from_dict(data).errors


func _has(errs: PackedStringArray, needle: String) -> bool:
	return Array(errs).any(func(e: String) -> bool: return e.contains(needle))


func test_balance_loads_haulers() -> void:
	assert_eq(defs.errors, PackedStringArray(), "balance.json gültig")
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	assert_true(h.enabled)
	assert_almost_eq(h.logs_per_tree, 3.2, 1e-9)
	assert_almost_eq(h.rush_after_s, 600.0, 1e-9)
	assert_almost_eq(h.rush_after_yard_s, 1200.0, 1e-9)
	assert_almost_eq(h.rush_factor, 0.4, 1e-9)
	assert_eq(h.pile_size, 60)
	assert_eq(h.max_piles, 48)
	assert_eq(h.kinds.size(), 3)
	assert_gt(h.kind("carrier").load_st, 0.0)
	assert_eq(h.kind("carrier").max_count, 60)
	assert_eq(h.kind("carrier").req, "")
	assert_eq(h.kind("forwarder").req, "carrier")
	assert_gt(h.kind("truck").rate_at(100.0), h.kind("forwarder").rate_at(100.0))
	assert_null(h.kind("nope"))


func test_balance_loads_forestry() -> void:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	assert_true(f.enabled)
	assert_eq(f.rot_s, PackedFloat64Array([240.0, 540.0, 720.0]))
	assert_eq(f.growth_s, PackedFloat64Array([240.0, 720.0, 1200.0]))
	assert_eq(f.harvest_value, PackedFloat64Array([0.5, 1.0]))
	assert_almost_eq(f.tree_weight, 0.57, 1e-9)
	assert_eq(f.max_lots, 4096)
	assert_almost_eq(f.lot_merge_s, 60.0, 1e-9)
	assert_almost_eq(f.hand_plant_s, 2.5, 1e-9)
	assert_almost_eq(f.kind("gardener").plant_rate, 0.2, 1e-9)
	assert_eq(f.kind("gardener").max_count, 40)
	assert_eq(f.kind("crawler").req, "gardener")
	assert_almost_eq(f.kind("harvest").harvest_rate, 1.2, 1e-9)
	assert_almost_eq(defs.progress.character.plant_sp, 2.0, 1e-9)


func test_logistics_cost_curve_is_monotone() -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	assert_lt(h.kind("carrier").cost, h.kind("forwarder").cost)
	assert_lt(h.kind("forwarder").cost, h.kind("truck").cost)


func test_missing_blocks_allowed() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	data.erase("haulers")
	data.erase("forestry")
	var d: Defs = Defs.from_dict(data)
	assert_eq(d.errors, PackedStringArray(), "\n".join(d.errors))
	assert_false(d.progress.haulers.enabled)
	assert_false(d.progress.forestry.enabled)


func test_fixture_without_blocks() -> void:
	var d: Defs = Fixture.minimal_defs()
	assert_false(d.progress.haulers.enabled)
	assert_false(d.progress.forestry.enabled)


func test_haulers_validator() -> void:
	var errs: PackedStringArray = _broken(
		func(d: Dictionary) -> void: (d["haulers"] as Dictionary)["logs_per_tree"] = 0.0
	)
	assert_true(_has(errs, "logs_per_tree"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["haulers"] as Dictionary)["kinds"] as Array)[0]["load_st"] = -1.0
	)
	assert_true(_has(errs, "load_st"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["haulers"] as Dictionary)["kinds"] as Array)[1]["req"] = "gibtsnicht"
	)
	assert_true(_has(errs, "gibtsnicht"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["haulers"] as Dictionary)["kinds"] as Array)[0]["req"] = "truck"
	)
	assert_true(_has(errs, "truck"), "Vorgänger muss vorher stehen")
	errs = _broken(func(d: Dictionary) -> void: (d["haulers"] as Dictionary)["rush_factor"] = 1.5)
	assert_true(_has(errs, "rush_factor"))
	errs = _broken(func(d: Dictionary) -> void: (d["haulers"] as Dictionary)["tippfehler"] = 1)
	assert_true(_has(errs, "tippfehler"))


func test_hauler_defaults_without_json_fields() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	for k: Dictionary in (data["haulers"] as Dictionary)["kinds"] as Array:
		k.erase("load_st")
		k.erase("speed_mps")
		k.erase("handle_s")
		k.erase("rate_st")
	(data["haulers"] as Dictionary).erase("road_factor")
	var d: Defs = Defs.from_dict(data)
	assert_eq(d.errors, PackedStringArray(), "\n".join(d.errors))
	var h: DefsProgress.HaulersDef = d.progress.haulers
	assert_almost_eq(h.road_factor, 1.3, 1e-9)
	assert_almost_eq(h.kind("carrier").load_st, 1.0, 1e-9)
	assert_almost_eq(h.kind("carrier").speed_mps, 1.3, 1e-9)
	assert_almost_eq(h.kind("carrier").handle_s, 6.0, 1e-9)
	assert_almost_eq(h.kind("forwarder").load_st, 12.0, 1e-9)
	assert_almost_eq(h.kind("forwarder").speed_mps, 4.0, 1e-9)
	assert_almost_eq(h.kind("forwarder").handle_s, 60.0, 1e-9)
	assert_almost_eq(h.kind("truck").load_st, 40.0, 1e-9)
	assert_almost_eq(h.kind("truck").speed_mps, 12.0, 1e-9)
	assert_almost_eq(h.kind("truck").handle_s, 120.0, 1e-9)


func test_forestry_validator() -> void:
	var errs: PackedStringArray = _broken(
		func(d: Dictionary) -> void: (d["forestry"] as Dictionary)["rot_s"] = [240, 720, 540]
	)
	assert_true(_has(errs, "rot_s"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void: (d["forestry"] as Dictionary)["growth_s"] = [240, 720]
	)
	assert_true(_has(errs, "growth_s"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void: (d["forestry"] as Dictionary)["harvest_value"] = [1.0, 0.5]
	)
	assert_true(_has(errs, "harvest_value"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["forestry"] as Dictionary)["kinds"] as Array)[1]["req"] = "nix"
	)
	assert_true(_has(errs, "nix"), "\n".join(errs))
	errs = _broken(
		func(d: Dictionary) -> void:
			((d["forestry"] as Dictionary)["kinds"] as Array)[0]["plant_rate"] = 0.0
	)
	assert_true(_has(errs, "plant_rate"), "\n".join(errs))
	errs = _broken(func(d: Dictionary) -> void: (d["forestry"] as Dictionary)["max_lots"] = 0)
	assert_true(_has(errs, "max_lots"))

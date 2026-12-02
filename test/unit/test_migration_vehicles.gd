extends GutTest
## Bestandsschutz Fahrzeug-Umstellung: Raumgleiter → Wasserflugzeug, Orbitalfähre → Skycrane.


func test_rename_id() -> void:
	assert_eq(MigrationVehicles.rename_id("space_glider"), "seaplane")
	assert_eq(MigrationVehicles.rename_id("orbital_ferry"), "skycrane")
	assert_eq(MigrationVehicles.rename_id("cargo_jet"), "cargo_jet")


func test_migrate_renames_owned_and_instances() -> void:
	var d: Dictionary = {
		"fleet": {"owned": ["pickup", "space_glider", "orbital_ferry", "seaplane"]},
		"vehicles":
		[["v1", "orbital_ferry", 0.0, 0.0, 0.0, "", "p1"], ["v2", "pickup", 1, 2, 0, "", ""]],
	}
	MigrationVehicles.migrate(d)
	var fleet: Dictionary = d["fleet"]
	var owned: Array = fleet["owned"]
	assert_eq(owned, ["pickup", "seaplane", "skycrane"], "ohne Doppelte")
	var veh: Array = d["vehicles"]
	var first: Array = veh[0]
	var second: Array = veh[1]
	var m1: String = first[1]
	var m2: String = second[1]
	assert_eq(m1, "skycrane")
	assert_eq(m2, "pickup")


func test_migrate_is_tolerant() -> void:
	var d: Dictionary = {"fleet": 3, "vehicles": [5, [1]]}
	var out: Dictionary = MigrationVehicles.migrate(d)
	assert_eq(out.size(), 2)
	assert_true(MigrationVehicles.migrate({}).is_empty())


func test_old_save_loads_with_new_ids() -> void:
	var st: GameState = GameState.from_dict({"fleet": {"owned": ["space_glider"]}})
	assert_true(st.fleet_owned.has("seaplane"))
	assert_false(st.fleet_owned.has("space_glider"))

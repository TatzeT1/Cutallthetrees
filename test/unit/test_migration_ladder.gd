extends GutTest
## Bestandsschutz Leiter-Umbau: Besitz je Stufe bleibt, entfallene Aufwertungen werden umgesetzt.


func test_renames_charcoal_and_refunds_factory() -> void:
	var d: Dictionary = {
		"capital": 5.0,
		"upgrades": ["p5_m1", "p5_charcoal", "p8_factory"],
		"bought": {"p5": 3},
	}
	MigrationLadder.migrate(d)
	var up: Array = d["upgrades"]
	assert_eq(up, ["p5_m1", "p9_charcoal"])
	var capital: float = d["capital"]
	assert_almost_eq(capital, 5.0 + 10600000000000.0, 1.0, "Kaufpreis gutgeschrieben")
	var bought: Dictionary = d["bought"]
	var n5: int = bought["p5"]
	assert_eq(n5, 3, "Besitz bleibt je Stufe")


func test_old_p9_m4_grants_permit_and_replicated_units_vanish() -> void:
	var d: Dictionary = {"upgrades": ["p9_m4"], "produced": {"p10": 1e9, "p7": 12.0}}
	MigrationLadder.migrate(d)
	var up: Array = d["upgrades"]
	assert_true(up.has("p9_m4") and up.has("p9_permit"))
	var pr: Dictionary = d["produced"]
	assert_false(pr.has("p10"))
	var p7: float = pr["p7"]
	assert_eq(p7, 12.0, "erzeugte Einheiten anderer Stufen bleiben")


func test_is_idempotent_and_tolerant() -> void:
	var d: Dictionary = {"upgrades": ["p9_charcoal", "p9_m4", "p9_permit"]}
	MigrationLadder.migrate(d)
	MigrationLadder.migrate(d)
	var up: Array = d["upgrades"]
	assert_eq(up.size(), 3)
	var odd: Dictionary = MigrationLadder.migrate({"upgrades": 3, "produced": "x"})
	assert_eq(odd.size(), 2)
	assert_true(MigrationLadder.migrate({}).is_empty())


func test_old_save_loads() -> void:
	var st: GameState = GameState.from_dict({"upgrades": ["p5_charcoal"], "bought": {"p10": 2}})
	assert_true(st.has_upgrade("p9_charcoal"))
	assert_eq(st.get_bought("p10"), 2)

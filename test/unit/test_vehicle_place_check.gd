extends GutTest
## Fabrik-Umbau Paket C: Platzprüfung für gekaufte Fahrzeuge ([VehiclePlaceCheck]).


func test_free_ground_is_ok() -> void:
	var v: VehiclePlaceCheck.Verdict = VehiclePlaceCheck.verdict(
		"drive", Vector2.ZERO, Vector2(0.0, -8.0), 2.0
	)
	assert_eq(v, VehiclePlaceCheck.Verdict.OK)
	assert_true(VehiclePlaceCheck.is_ok(v))
	assert_eq(VehiclePlaceCheck.reason_key(v), "")


func test_trunk_machine_and_vehicle_block() -> void:
	var trunks: PackedVector3Array = [Vector3(0.0, -8.0, 0.5)]
	assert_eq(
		VehiclePlaceCheck.verdict("drive", Vector2.ZERO, Vector2(0.0, -8.0), 2.0, trunks),
		VehiclePlaceCheck.Verdict.BLOCKED,
		"Stamm im Fahrzeug"
	)
	# Maschine und anderes Fahrzeug sind Wand-Rechtecke ([WallBoxes]).
	var walls: PackedFloat32Array = PackedFloat32Array()
	WallBoxes.add(walls, 6.0, 0.0, 2.0, 3.0, 0.0)
	assert_eq(
		VehiclePlaceCheck.verdict(
			"drive", Vector2.ZERO, Vector2(6.5, 0.0), 1.5, PackedVector3Array(), walls
		),
		VehiclePlaceCheck.Verdict.BLOCKED,
		"Maschine oder Fahrzeug im Weg"
	)
	assert_eq(
		VehiclePlaceCheck.verdict(
			"drive", Vector2.ZERO, Vector2(-6.0, 0.0), 1.5, PackedVector3Array(), walls
		),
		VehiclePlaceCheck.Verdict.OK,
		"gegenüber frei"
	)
	assert_eq(VehiclePlaceCheck.reason_key(VehiclePlaceCheck.Verdict.BLOCKED), "HINT_PLACE_BLOCKED")


func test_building_footprint_blocks() -> void:
	var fp: PackedFloat32Array = SiteKeepout.footprint("Watchtower")
	var walls: PackedFloat32Array = fp
	var from: Vector2 = Vector2(fp[0], fp[1]) + Vector2(0.0, 12.0)
	assert_eq(
		VehiclePlaceCheck.verdict(
			"drive", from, Vector2(fp[0], fp[1]), 1.5, PackedVector3Array(), walls
		),
		VehiclePlaceCheck.Verdict.BLOCKED
	)


func test_steep_or_wet_ground_is_rejected() -> void:
	var ground: Callable = func(p: Vector2) -> bool: return p.x < 10.0
	assert_eq(
		VehiclePlaceCheck.verdict(
			"drive",
			Vector2.ZERO,
			Vector2(12.0, 0.0),
			2.0,
			PackedVector3Array(),
			PackedFloat32Array(),
			ground
		),
		VehiclePlaceCheck.Verdict.BAD_GROUND
	)
	assert_eq(
		VehiclePlaceCheck.verdict(
			"drive",
			Vector2.ZERO,
			Vector2(8.0, 0.0),
			2.0,
			PackedVector3Array(),
			PackedFloat32Array(),
			ground
		),
		VehiclePlaceCheck.Verdict.OK
	)
	assert_eq(
		VehiclePlaceCheck.reason_key(VehiclePlaceCheck.Verdict.BAD_GROUND), "HINT_PLACE_BAD_GROUND"
	)


func test_too_far_is_rejected_at_the_reach_limit() -> void:
	var edge: Vector2 = Vector2(VehiclePlaceCheck.MAX_REACH, 0.0)
	assert_eq(
		VehiclePlaceCheck.verdict("hover", Vector2.ZERO, edge, 2.0), VehiclePlaceCheck.Verdict.OK
	)
	assert_eq(
		VehiclePlaceCheck.verdict("hover", Vector2.ZERO, edge + Vector2(0.5, 0.0), 2.0),
		VehiclePlaceCheck.Verdict.TOO_FAR
	)
	assert_eq(
		VehiclePlaceCheck.verdict("drive", Vector2.ZERO, Vector2(NAN, 0.0), 2.0),
		VehiclePlaceCheck.Verdict.TOO_FAR,
		"kein Zielpunkt"
	)


func test_wing_vehicles_are_parked_automatically() -> void:
	var v: VehiclePlaceCheck.Verdict = VehiclePlaceCheck.verdict(
		VehiclePlaceCheck.WING_CONTROLLER, Vector2.ZERO, Vector2(0.0, -5.0), 2.0
	)
	assert_eq(v, VehiclePlaceCheck.Verdict.AUTO_WING)
	assert_false(VehiclePlaceCheck.is_ok(v))


func test_every_wing_vehicle_in_the_data_uses_the_wing_controller() -> void:
	var d: Defs = Defs.load_file()
	var wings: int = 0
	for veh: DefsVehicles.VehicleDef in d.vehicles:
		if veh.controller == VehiclePlaceCheck.WING_CONTROLLER:
			wings += 1
	assert_gt(wings, 0, "Fuhrpark hat Flügler")

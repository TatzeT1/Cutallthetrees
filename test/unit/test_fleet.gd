extends GutTest
## Fleet und Fahrzeug-Daten (src/core, M5.5 Teil 3, Konzept 2.2/2.4/4): Validator,
## Freischaltung, Kauf, Spielstand, v_max(h), Anfahrt, Passung Gipfelhöhe ↔ Stufenfläche,
## Schneisen-Fläche, Feldbüro-Hysterese.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var de: NumberFormat = NumberFormat.new("de")
var _defs: Defs = Defs.load_file()


func _ids(rows: Array[ShopModel.UpgradeRow]) -> PackedStringArray:
	var out: PackedStringArray = []
	for r: ShopModel.UpgradeRow in rows:
		out.append(r.id)
	return out


func _vehicle(id: String) -> DefsVehicles.VehicleDef:
	return _defs.get_vehicle(id)


func _with_vehicle(mutate: Callable) -> Defs:
	var d: Dictionary = Fixture.minimal_dict()
	var v: Dictionary = {
		"id": "heli",
		"name_key": "VEH_HELI_NAME",
		"desc_key": "VEH_HELI_DESC",
		"cost": 100.0,
		"req_producer": "p2",
		"req_count": 1,
		"controller": "hover",
		"speed_ground": 10.0,
		"speed_ref_height": 100.0,
		"ceiling": 300.0,
		"tool": "hanging_saw",
		"tool_reach": 60.0,
		"tool_upgrade": "p1_m1",
	}
	mutate.call(v)
	d["vehicles"] = [v]
	return Defs.from_dict(d)


func _has_error(defs: Defs, fragment: String) -> bool:
	for e: String in defs.errors:
		if e.contains(fragment):
			return true
	return false


func test_balance_json_has_the_fleet_of_the_concept() -> void:
	assert_true(_defs.is_valid(), str(_defs.errors))
	var ids: PackedStringArray = []
	for v: DefsVehicles.VehicleDef in _defs.vehicles:
		ids.append(v.id)
	assert_eq(
		ids,
		PackedStringArray(
			[
				"pickup",
				"bulldozer",
				"harvester",
				"helicopter",
				"small_plane",
				"cargo_jet",
				"space_glider",
				"orbital_ferry"
			]
		)
	)
	var ctl: PackedStringArray = [
		"drive", "drive", "drive", "hover", "wing", "wing", "wing", "hover"
	]
	var ceilings: PackedFloat64Array = [0.0, 0.0, 0.0, 800.0, 5000.0, 20000.0, 120000.0, 450000.0]
	for i: int in ids.size():
		var id: String = ids[i]
		var v: DefsVehicles.VehicleDef = _vehicle(id)
		assert_eq(v.req_producer, "p%d" % (i + 2), id)
		assert_eq(v.controller, ctl[i], id)
		assert_eq(v.ceiling, ceilings[i], id)
		# Konzept 2.2: Kosten ≈ 25–35 % des Grundpreises des freischaltenden Produzenten.
		var base: float = _defs.get_producer(v.req_producer).base_cost
		assert_between(v.cost / base, 0.25, 0.35, "%s kostet ~30 %% von %s" % [id, v.req_producer])
		assert_true(_defs.referenced_keys().has(v.name_key))


func test_tools_are_the_click_upgrades() -> void:
	for v: DefsVehicles.VehicleDef in _defs.vehicles:
		if v.id == "pickup":
			assert_eq(v.tool, "none")
			continue
		var n: int = _defs.producer_index(v.req_producer) + 1
		assert_eq(v.tool_upgrade, "p%d_click" % n, "%s: Werkzeug = Klick-Upgrade P%d" % [v.id, n])


func test_speeds_follow_the_concept_table() -> void:
	var table: Dictionary[String, Vector2] = {
		"pickup": Vector2(30.0, 30.0),
		"helicopter": Vector2(45.0, 110.0),
		"small_plane": Vector2(90.0, 390.0),
		"cargo_jet": Vector2(250.0, 2000.0),
		"space_glider": Vector2(600.0, 10000.0),
		"orbital_ferry": Vector2(2000.0, 30000.0),
	}
	for id: String in table:
		var v: DefsVehicles.VehicleDef = _vehicle(id)
		assert_almost_eq(Fleet.v_max(v, 0.0), table[id].x, 0.01, id + " am Boden")
		assert_almost_eq(Fleet.travel_speed(v), table[id].y, table[id].y * 0.02, id + " oben")
		assert_almost_eq(Fleet.v_max(v, v.ceiling * 10.0), Fleet.travel_speed(v), 1e-6, "gekappt")
	var heli: DefsVehicles.VehicleDef = _vehicle("helicopter")
	assert_lt(Fleet.v_max(heli, 100.0), Fleet.v_max(heli, 400.0), "steigt mit der Höhe")


func test_validator_rejects_bad_vehicles() -> void:
	assert_true(_with_vehicle(func(_v: Dictionary) -> void: pass).is_valid())
	var cases: Dictionary[String, Callable] = {
		"controller": func(v: Dictionary) -> void: v["controller"] = "rocket",
		"ceiling": func(v: Dictionary) -> void: v["ceiling"] = 0.0,
		"tool": func(v: Dictionary) -> void: v["tool"] = "flamethrower",
		"tool_upgrade": func(v: Dictionary) -> void: v["tool_upgrade"] = "nope",
		"req_producer": func(v: Dictionary) -> void: v["req_producer"] = "",
		"speed_ground": func(v: Dictionary) -> void: v["speed_ground"] = 0.0,
		"unbekanntes Feld": func(v: Dictionary) -> void: v["wings"] = 2,
	}
	for frag: String in cases:
		var d: Defs = _with_vehicle(cases[frag])
		assert_false(d.is_valid(), frag)
		assert_true(_has_error(d, frag), "%s in %s" % [frag, d.errors])
	var ground: Defs = _with_vehicle(
		func(v: Dictionary) -> void:
			v["controller"] = "drive"
			v["speed_ref_height"] = 0.0
	)
	assert_true(_has_error(ground, "Bodenfahrzeuge haben keine Gipfelhöhe"))
	var no_tool: Defs = _with_vehicle(func(v: Dictionary) -> void: v["tool"] = "none")
	assert_true(_has_error(no_tool, "ohne Werkzeug kein tool_upgrade"))


func test_unlock_buy_and_offers() -> void:
	var st: GameState = GameState.new_game(_defs)
	assert_false(Fleet.is_unlocked(_defs, st, "pickup"))
	assert_true(Fleet.offers(_defs, st).is_empty())
	assert_eq(Fleet.teaser(_defs, st).id, "pickup", "Ausblick auf das erste Fahrzeug")
	st.bought["p2"] = 1
	assert_true(Fleet.is_unlocked(_defs, st, "pickup"))
	assert_eq(Fleet.offers(_defs, st)[0].id, "pickup")
	st.capital = 100.0
	assert_false(Fleet.buy(_defs, st, "pickup"), "zu teuer")
	st.capital = 1000.0
	assert_true(Fleet.buy(_defs, st, "pickup"))
	assert_almost_eq(st.capital, 1000.0 - _vehicle("pickup").cost, 1e-9)
	assert_true(Fleet.owns(st, "pickup"))
	assert_false(Fleet.buy(_defs, st, "pickup"), "nur einmal")
	assert_false(Fleet.buy(_defs, st, "helicopter"), "gesperrt")
	assert_false(Fleet.buy(_defs, st, "ufo"), "unbekannt")
	assert_true(Fleet.offers(_defs, st).is_empty())


func test_fleet_survives_the_save_and_sanitize() -> void:
	var st: GameState = GameState.new_game(_defs)
	st.fleet_owned = PackedStringArray(["pickup", "helicopter"])
	Fleet.ensure_instances(_defs, st)
	var pick: VehicleInstance = Fleet.instance_of(st, st.host_player, "pickup")
	var heli: VehicleInstance = Fleet.instance_of(st, st.host_player, "helicopter")
	pick.set_pose(-1234.5, 99999.25, 1.25)
	heli.set_pose(10.0, 20.0, -3.0)
	heli.occupant = st.host_player
	st.host().vehicle = heli.id
	st.field_office_rho = 812.5
	st.field_office_angle = -2.25
	var back: GameState = SaveCodec.deserialize(SaveCodec.serialize(st, 1.0e9), _defs).state
	assert_eq(back.fleet_owned, st.fleet_owned)
	assert_eq(back.vehicle(pick.id).pose(), pick.pose(), "bitgenau")
	assert_eq(back.host().vehicle, heli.id)
	assert_eq(back.vehicle(heli.id).occupant, back.host_player)
	assert_eq(back.field_office_rho, 812.5)
	assert_eq(back.field_office_angle, -2.25)
	assert_eq(back.digest(), st.digest(), "gleicher Zustands-Hash nach dem Rundlauf")
	# Kaputte und unbekannte Einträge fallen weg.
	var bad: GameState = (
		GameState
		. from_dict(
			{
				"fleet": {"owned": ["pickup", 3, "ufo", "pickup"], "office_rho": -5},
				"players": {"p-host": {"vehicle": "v9"}},
				"vehicles":
				[["v1", "pickup", 1, "x", 2, "", "p-host"], ["v2", "ufo", 1, 2, 3, "", "p-host"]],
			}
		)
	)
	assert_eq(bad.fleet_owned, PackedStringArray(["pickup", "ufo"]))
	assert_null(bad.vehicle("v1"), "kaputte Instanz übersprungen")
	assert_eq(bad.host().vehicle, "", "Sitz ohne Instanz")
	assert_eq(bad.field_office_rho, 0.0)
	bad.sanitize(_defs)
	assert_eq(bad.fleet_owned, PackedStringArray(["pickup"]))
	assert_null(bad.vehicle("v2"), "unbekanntes Modell entfernt")
	assert_not_null(Fleet.instance_of(bad, bad.host_player, "pickup"), "fehlende Instanz angelegt")
	# Alte Stände (v1) bekommen einen leeren Fuhrpark.
	var v1: Dictionary = SaveCodec.migrate({"version": 1, "capital": 5.0})
	var v1_fleet: Dictionary = v1["fleet"]
	var v1_owned: Array = v1_fleet["owned"]
	assert_true(v1_owned.is_empty())


## Konzept 2.2: Aus der Gipfelhöhe passt die Fläche der passenden Stufe ins Bild (Passung
## zwischen 0,5 und 2 bei einem Blick 8–60° nach unten).
func test_ceiling_fits_the_stage_area() -> void:
	for v: DefsVehicles.VehicleDef in _defs.vehicles:
		if v.ceiling <= 0.0:
			continue
		var trees: float = _defs.zoom_stages[Fleet.stage_index(_defs, v)].trees
		var pitch: float = Fleet.ceiling_view_pitch(v.ceiling, trees)
		assert_false(is_nan(pitch), "%s: Stufe passt aus %s m ins Bild" % [v.id, v.ceiling])
		if is_nan(pitch):
			continue
		var fog: float = ViewEnvelope.at(v.ceiling).fog_density
		var ratio: float = VantageMath.fit_ratio(v.ceiling, pitch, ViewEnvelope.FOV, fog, trees)
		assert_true(VantageMath.fits(ratio), "%s: Passung %.2f bei %.1f°" % [v.id, ratio, pitch])
		assert_between(pitch, Fleet.CEILING_PITCH_MIN, Fleet.CEILING_PITCH_MAX)


func test_approach_time_uses_the_fastest_vehicle() -> void:
	var st: GameState = GameState.new_game(_defs)
	assert_eq(Fleet.fastest_speed(_defs, st.fleet_owned), Fleet.WALK_SPEED)
	st.felled = 12000.0
	var start: float = Concession.default_start_trees()
	assert_almost_eq(
		Fleet.front_radius(_defs, st.felled), sqrt((12000.0 + start) / 0.07 / PI), 1e-6
	)
	var walk: float = Fleet.approach_time(_defs, st)
	st.fleet_owned = PackedStringArray(["bulldozer", "pickup"])
	assert_almost_eq(Fleet.fastest_speed(_defs, st.fleet_owned), 30.0, 1e-9)
	assert_almost_eq(Fleet.approach_time(_defs, st), walk * Fleet.WALK_SPEED / 30.0, 1e-6)


func test_swath_area_matches_trees_per_density() -> void:
	for n: float in [20.0, 1.0e4, 3.0e6]:
		var r: float = HandFelled.radius_for(n)
		assert_almost_eq(PI * r * r * ClearingPattern.DENSITY, n, n * 1e-9)
	# Konzept 3.3: 10.000 Bäume je Schlag = Kreis mit ~213 m Radius.
	assert_almost_eq(HandFelled.radius_for(1.0e4), 213.0, 1.0)


func test_tool_needs_its_click_upgrade() -> void:
	var st: GameState = GameState.new_game(_defs)
	var heli: DefsVehicles.VehicleDef = _vehicle("helicopter")
	assert_false(Fleet.has_tool(st, heli))
	st.upgrades["p5_click"] = true
	assert_true(Fleet.has_tool(st, heli))
	assert_false(Fleet.has_tool(st, _vehicle("pickup")), "Pick-up hat kein Werkzeug")


func test_field_office_hysteresis() -> void:
	assert_eq(Fleet.office_rho(0.0, 100.0), 0.0, "anfangs genügt das Basislager")
	var a: float = Fleet.office_rho(0.0, 500.0)
	assert_eq(a, 500.0, "erstes Feldbüro")
	assert_eq(Fleet.office_rho(a, 600.0), 500.0, "kleines Wachstum: bleibt")
	assert_eq(Fleet.office_rho(a, 624.0), 500.0)
	assert_eq(Fleet.office_rho(a, 625.0), 625.0, "um 25 % gewachsen: zieht um")
	assert_eq(Fleet.office_rho(625.0, 300.0), 625.0, "unter dem Mindestradius: bleibt")
	assert_eq(Fleet.office_rho(625.0, INF), 625.0, "unendlich (Spielende): bleibt")
	var p: Vector2 = Fleet.office_position(1000.0, 0.0)
	assert_almost_eq(p.x, 900.0, 1e-9, "auf 0,9 · ρ")
	var spokes: PackedFloat64Array = [0.0, 2.0, -2.5]
	assert_eq(Fleet.office_angle(spokes, 1.8), 2.0, "nächste Hauptstraße")
	assert_eq(Fleet.office_angle(spokes, 3.0), -2.5, "über ±π hinweg")


## M5.5 Teil 3: Fuhrpark-Reiter mit den echten Daten (freigeschaltete Fahrzeuge nach Preis,
## dann der Ausblick; Kauf über buy_upgrade_row; zählt als bezahlbares Angebot).
func test_vehicle_rows_and_purchase() -> void:
	var real: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(real)
	var sm: ShopModel = ShopModel.new(Economy.new(real), st)
	var rows: Array[ShopModel.UpgradeRow] = sm.vehicle_rows(de)
	assert_eq(_ids(rows), PackedStringArray(["pickup"]), "nur der Ausblick")
	assert_false(rows[0].available)
	assert_eq(rows[0].req_key, "PROD_P2_NAME")
	st.bought["p2"] = 1
	st.bought["p3"] = 1
	st.capital = 1000.0
	rows = sm.vehicle_rows(de)
	assert_eq(_ids(rows), PackedStringArray(["pickup", "bulldozer", "harvester"]))
	assert_eq(rows[0].kind, ShopModel.KIND_VEHICLE)
	assert_true(rows[0].affordable)
	assert_false(rows[1].affordable, "Bulldozer zu teuer")
	assert_eq(rows[1].effects.size(), 2, "Tempo und Werkzeug")
	var before: int = sm.affordable_count(de)
	assert_true(sm.buy_upgrade_row(ShopModel.KIND_VEHICLE, "pickup"))
	assert_true(Fleet.owns(st, "pickup"))
	assert_eq(sm.affordable_count(de), before - 1)
	assert_false(_ids(sm.vehicle_rows(de)).has("pickup"), "gekauft verschwindet")
	assert_false(sm.buy_upgrade_row(ShopModel.KIND_VEHICLE, "bulldozer"), "zu teuer")

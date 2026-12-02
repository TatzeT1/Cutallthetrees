extends GutTest
## Strom und Holz-Brennstoffe (M5.11 Teil 2; `docs/HOLZWIRTSCHAFT.md` 6.2): Radien und Brennstoffe
## aller Kraftwerke, Asche, Brennwerte, Köhlerei → Brikettpresse → Kohlekraftwerk, Pyrolyse mit
## Fackel, Gasometer, Großblock und Fake-Solar.

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


## Brennstoff-Vorrat (1/1024 kJ) des Kraftwerks [param plant_type] nach einem Teil [param good].
func _pool_after(plant_type: String, good: String) -> int:
	var r: SimRig = SimRig.new()
	var id: int = r.put(plant_type, 0, 0)
	r.build()
	assert_true(r.sim.insert_log(id, r.sim.code_of(good, 0)), "%s nimmt %s" % [plant_type, good])
	return r.sim.power.pl_pool[r.sim.power.plant_index(id)]


func test_radii_and_power_per_plant() -> void:
	var fd: DefsFactory3.Factory3Def = rig.fd
	var want: Dictionary = {
		"power_wood": [40, 20000],
		"power_diesel": [60, 30000],
		"power_coal": [120, 150000],
		"power_oil": [150, 250000],
		"power_gas": [150, 300000],
		"power_megablock": [400, 1500000],
	}
	for type: String in want:
		var def: DefsFactory3.PartDef = fd.part(type)
		var row: Array = want[type]
		var radius: int = row[0]
		var kw: int = row[1]
		assert_eq(def.radius_m, radius, "%s: Radius" % type)
		assert_eq(def.power_kw, kw, "%s: kW" % type)
	assert_eq(fd.part("power_node").radius_m, 30)
	assert_eq(fd.part("solar_panel_fake").radius_m, 2)
	assert_true(fd.part("solar_panel_fake").solar)
	assert_eq(fd.part("solar_panel_fake").power_kw, 0, "0,0003 MW sind in ganzen kW 0")


func test_each_plant_takes_only_its_fuels() -> void:
	var accepts: Dictionary = {
		"power_wood": ["chips", "bark", "pellets", "log"],
		"power_coal": ["charcoal", "briquettes"],
		"power_oil": ["wood_oil"],
		"power_gas": ["pyrogas"],
		"power_megablock": ["briquettes", "charcoal"],
	}
	var all_goods: PackedStringArray = [
		"chips", "bark", "pellets", "log", "charcoal", "briquettes", "wood_oil", "pyrogas", "planks"
	]
	for type: String in accepts:
		var r: SimRig = SimRig.new()
		var id: int = r.put(type, 0, 0)
		r.build()
		for g: String in all_goods:
			r.sim.power.pl_pool[r.sim.power.plant_index(id)] = 0
			var took: bool = r.sim.insert_log(id, r.sim.code_of(g, 0))
			assert_eq(took, (accepts[type] as Array).has(g), "%s nimmt %s" % [type, g])


func test_briquettes_burn_longer_than_charcoal() -> void:
	var coal_charcoal: int = _pool_after("power_coal", "charcoal")
	var coal_briq: int = _pool_after("power_coal", "briquettes")
	assert_eq(coal_briq * 2, coal_charcoal * 3, "Presskohle 450 gegen Holzkohle 300 MW·s")
	var mega_briq: int = _pool_after("power_megablock", "briquettes")
	assert_eq(mega_briq * 2, coal_briq * 3, "Großblock: Wirkungsgrad × 1,5")


func test_ash_only_from_wood_and_coal_plants() -> void:
	var every: Dictionary = {
		"power_wood": 10, "power_coal": 5, "power_megablock": 4, "power_oil": 0, "power_gas": 0
	}
	for type: String in every:
		var n: int = every[type]
		assert_eq(rig.fd.part(type).ash_every, n, "%s: Asche je n Teile" % type)


func test_fake_solar_never_supplies_anything() -> void:
	rig.fd.part("sawmill").unpowered_pct = 0  # Paket B: Handbetrieb hier abgeschaltet
	var solar: int = rig.put("solar_panel_fake", 0, 0)
	var saw: int = rig.put("sawmill", 1, 0)
	rig.build()
	var pw: FactoryPower = rig.sim.power
	assert_eq(pw.net_index(solar), 0, "ein Kreis mit 2 m Radius")
	assert_eq(pw.net_index(saw), -1, "Mitte der Säge liegt außerhalb der 2 m")
	rig.sim.insert_log(saw, rig.sim.code_of("log", 30))
	rig.run(20)
	assert_eq(rig.sim.status_of(saw), "no_power", "Funktioniert auch ohne Sonne")
	assert_eq(pw.nets()[0].supply_kw, 0)
	assert_false(rig.sim.insert_log(solar, rig.sim.code_of("chips", 0)), "kein Brennstoff")
	assert_eq(FactoryPowerReport.plant_state(pw, solar), FactoryPowerReport.ST_IDLE)


func test_fake_solar_is_a_free_build_part() -> void:
	var def: DefsFactory3.PartDef = rig.fd.part("solar_panel_fake")
	assert_eq(def.unlock, "fake_solar")
	assert_eq(def.base_cost, 1.0)
	assert_eq(BuildPalette.group_of("solar_panel_fake"), 5, "Hotbar-Gruppe Strom (Taste 6)")
	assert_eq(BuildPalette.group_of("charcoal_kiln"), 4, "Hotbar-Gruppe Brennstoff (Taste 5)")


## Köhlerofen (Stämme) → Brikettpresse (Holzkohle, Späne) → Kohlekraftwerk, das mit Presskohle
## läuft und Asche liefert; der Ofen schickt seine Asche auf einen Haufen.
func test_kiln_to_briquettes_to_coal_plant() -> void:
	var kiln: int = rig.put("charcoal_kiln", 0, 0, 0, "kiln_log")
	rig.belts_z(0, 2, 2)
	var press: int = rig.put("briquette_press", 0, 3, 0, "briquette")
	rig.belts_z(0, 5, 5)
	var plant: int = rig.put("power_coal", -1, 6)
	rig.build()
	var sim: FactorySim = rig.sim
	var pi: int = sim.power.plant_index(plant)
	# Anheizen: ein Stück Holzkohle; alles Weitere muss die Kette selbst liefern.
	assert_true(sim.insert_log(plant, sim.code_of("charcoal", 0)))
	var start_pool: int = sim.power.pl_pool[pi]
	for t: int in 900:
		if t % 12 == 0:
			sim.insert_log(kiln, sim.code_of("log", 30))
			sim.insert_log(kiln, sim.code_of("log", 30))
			sim.insert_log(press, sim.code_of("chips", 30))
			sim.insert_log(press, sim.code_of("chips", 30))
		rig.run(1)
	var made: Dictionary = sim.rates(900)["produced"]
	var charcoal: float = made.get("charcoal", 0.0)
	var briq: float = made.get("briquettes", 0.0)
	assert_gt(charcoal, 0.0, "der Ofen brennt Holzkohle")
	assert_gt(briq, 0.0, "die Presse macht Presskohle")
	assert_gt(sim.power.pl_pool[pi], start_pool, "das Kraftwerk hat Presskohle vom Band genommen")
	assert_gt(rig.count_events("spill"), 0, "Asche des Ofens: Haufen")
	assert_ne(sim.status_of(kiln), "no_power")
	assert_ne(sim.status_of(press), "no_power")


## Pyrolyse mit offenem Seitenausgang: Das Rohgas wird abgefackelt (Ereignis „flare“).
func test_pyrolysis_flares_raw_gas() -> void:
	rig.put("power_diesel", 20, 0)
	rig.put("fuel_bunker", 24, 0)
	var pyro: int = rig.put("pyrolysis_plant", 0, 0, 0, "pyro")
	rig.build()
	var sim: FactorySim = rig.sim
	sim.set_diesel_level(1)
	for t: int in 200:
		if t % 6 == 0:
			sim.insert_log(pyro, sim.code_of("charcoal", 30))
			sim.insert_log(pyro, sim.code_of("charcoal", 30))
		rig.run(1)
	assert_gt(rig.count_events("flare"), 0, "Seitenausgang offen: Fackel")
	var made: Dictionary = sim.rates(600)["produced"]
	var oil: float = made.get("wood_oil", 0.0)
	assert_gt(oil, 0.0)


## Gasometer: Rohgas wird zu Pyrolysegas, das die Gasturbine verbrennt.
func test_gas_holder_feeds_the_gas_turbine() -> void:
	rig.put("power_diesel", 20, 0)
	rig.put("fuel_bunker", 24, 0)
	var holder: int = rig.put("gas_holder", 0, 0, 0, "gas_clean")
	rig.belts_z(0, 2, 2)
	var plant: int = rig.put("power_gas", -1, 3)
	rig.build()
	var sim: FactorySim = rig.sim
	sim.set_diesel_level(1)
	for t: int in 200:
		if t % 4 == 0:
			sim.insert_log(holder, sim.code_of("raw_gas", 30))
		rig.run(1)
	assert_gt(sim.power.pl_pool[sim.power.plant_index(plant)], 0, "Gasturbine hat Pyrolysegas")


func test_oil_plant_runs_on_wood_oil_without_ash() -> void:
	var plant: int = rig.put("power_oil", 0, 0)
	var saw: int = rig.put("sawmill", 6, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	for t: int in 100:
		if t % 5 == 0:
			sim.insert_log(plant, sim.code_of("wood_oil", 30))
			sim.insert_log(saw, sim.code_of("log", 30))
		rig.run(1)
	assert_ne(sim.status_of(saw), "no_power", "das Ölkraftwerk versorgt die Säge")
	assert_eq(sim.power.pl_ash_out[sim.power.plant_index(plant)], 0, "keine Asche")
	assert_eq(sim.power.phi(0), 1024)


func test_megablock_covers_four_hundred_meters() -> void:
	var mega: int = rig.put("power_megablock", 0, 0)
	var near: int = rig.put("sawmill", 100, 0)
	var edge: int = rig.put("sawmill", 195, 0)
	var far: int = rig.put("sawmill", 215, 0)
	rig.build()
	var pw: FactoryPower = rig.sim.power
	assert_eq(pw.net_index(near), pw.net_index(mega))
	assert_eq(pw.net_index(edge), pw.net_index(mega), "Mitte etwa 392 m entfernt")
	assert_eq(pw.net_index(far), -1, "Mitte etwa 432 m entfernt")

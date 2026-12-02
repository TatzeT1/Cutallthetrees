extends GutTest
## Strom im Umkreis (M5.9 Teil 1, Paket B): Netze, φ, Brennstoff, Asche, Diesel, Verteilerkasten.

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


func test_nets_from_overlapping_circles() -> void:
	var a: int = rig.put("power_wood", 0, 0)
	var b: int = rig.put("power_wood", 50, 0)
	var near: int = rig.put("sawmill", 6, 0)
	var far: int = rig.put("sawmill", 100, 100)
	rig.build()
	var pw: FactoryPower = rig.sim.power
	assert_eq(pw.nets().size(), 2, "80 m Abstand + 100 m: zwei Netze")
	assert_eq(pw.net_index(a), 0)
	assert_eq(pw.net_index(b), 1)
	assert_eq(pw.net_index(near), 0)
	assert_eq(pw.net_index(far), -1, "außerhalb jedes Kreises")
	assert_eq(pw.phi(0), 1024)
	assert_eq(pw.phi(-1), 0, "kein Netz = kein Strom")
	assert_eq(pw.nets()[0].machines, 1)
	assert_eq(pw.plant_count(), 2)
	assert_eq(pw.plant_index(b), 1)
	assert_eq(pw.plant_index(near), -1)
	var node: int = rig.put("power_node", 25, 0)
	rig.update(PackedInt32Array([node]))
	assert_eq(pw.nets().size(), 1, "Verteilerkasten verbindet beide Kreise")
	assert_eq(pw.nets()[0].nodes, PackedInt32Array([node]))
	assert_eq(pw.net_index(b), 0)


func test_overload_throttles_proportionally() -> void:
	var plant: int = rig.put("power_wood", 0, 0)
	var saws: PackedInt32Array = []
	for i: int in 5:
		saws.append(rig.put("sawmill", 6 + 3 * i, 0))
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(plant, sim.code_of("log", 0))
	for id: int in saws:
		sim.insert_log(id, sim.code_of("log", 30))
	rig.run(10)
	assert_eq(sim.power.phi(0), 819, "20 MW Angebot / 25 MW Bedarf")
	assert_eq(sim.status_of(saws[0]), "throttled")
	assert_eq(sim.power.nets()[0].demand_kw, 25000)
	assert_eq(sim.power.nets()[0].supply_kw, 20000)
	assert_gt(sim.power.low_ticks[0], 5, "W5-Zähler: φ < 1 am Stück")
	rig.run(30)
	assert_eq(sim.power.phi(0), 1024, "Bedarf endet, φ wieder 1")
	assert_eq(sim.power.low_ticks[0], 0)


func test_fuel_burns_with_load_and_runs_dry() -> void:
	rig.fd.part("sawmill").unpowered_pct = 0  # Paket B: Handbetrieb hier abgeschaltet
	var plant: int = rig.put("power_wood", 0, 0)
	var saws: PackedInt32Array = []
	for i: int in 4:
		saws.append(rig.put("sawmill", 6 + 3 * i, 0))
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(plant, sim.code_of("chips", 0))
	for id: int in saws:
		sim.insert_log(id, sim.code_of("log", 30))
		sim.insert_log(id, sim.code_of("log", 30))
	var pi: int = sim.power.plant_index(plant)
	rig.run(8)
	var full: int = sim.power.pl_pool[pi]
	rig.run(8)
	assert_lt(sim.power.pl_pool[pi], full, "Volllast verbrennt")
	assert_almost_eq(
		float(full - sim.power.pl_pool[pi]) / 1024.0 / 8.0, 2000.0, 2.0, "2 MW·s je Takt"
	)
	rig.run(60)
	assert_eq(sim.power.phi(0), 0, "Brennstoff alle: kein Strom")
	assert_eq(sim.status_of(saws[0]), "no_power")
	var rate: Dictionary = sim.rates(600)
	var burned: Dictionary = rate["burned"]
	assert_true(burned.has("chips"))
	sim.insert_log(plant, sim.code_of("chips", 0))
	rig.run(10)
	assert_eq(sim.power.phi(0), 1024, "neuer Brennstoff, Strom da")


func test_ash_every_ten_parts_spills() -> void:
	var plant: int = rig.put("power_wood", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	var pi: int = sim.power.plant_index(plant)
	for i: int in 10:
		sim.power.pl_pool[pi] = 0
		assert_true(sim.insert_log(plant, sim.code_of("bark", 0)))
	assert_eq(sim.power.pl_ash_out[pi], 1)
	rig.run(12)
	assert_eq(sim.power.pl_ash_out[pi], 0, "Asche ohne Abnehmer wird Haufen")
	assert_eq(rig.count_events("spill"), 1)
	assert_eq(str(rig.events[0]["good"]), "ash")
	assert_false(sim.insert_log(plant, sim.code_of("planks", 0)), "kein Brennstoff")
	sim.power.pl_pool[pi] = sim.power.pl_cap[pi]
	assert_false(sim.insert_log(plant, sim.code_of("chips", 0)), "Vorrat voll")


func test_diesel_contract() -> void:
	rig.fd.part("sawmill").unpowered_pct = 0  # Paket B: Handbetrieb hier abgeschaltet
	var diesel: PackedInt32Array = []
	for i: int in 8:
		diesel.append(rig.put("power_diesel", 2 * i, 0))
	var m: int = rig.put("sawmill", 0, 6)
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(m, sim.code_of("log", 30))
	rig.run(10)
	assert_eq(sim.status_of(m), "no_power", "ohne Vertrag kein Diesel")
	sim.set_diesel_level(1)
	var off: int = 0
	for pi: int in sim.power.plant_count():
		off += sim.power.pl_don[pi]
	assert_eq(off, 0, "Vertrag ohne Tanklager: kein Diesel")
	var bunker: int = rig.put("fuel_bunker", 20, 6)
	rig.update(PackedInt32Array([bunker]))
	assert_eq(sim.power.diesel_level(), 1)
	var on: int = 0
	for pi: int in sim.power.plant_count():
		on += sim.power.pl_don[pi]
	assert_eq(on, 6, "Vertrag I: 6 Aggregate")
	rig.run(10)
	assert_eq(sim.status_of(m), "running")
	sim.set_diesel_level(99)
	assert_eq(sim.power.diesel_level(), 3, "höchstens Vertrag III")
	rig.run(40)
	sim.set_diesel_level(0)
	rig.run(10)
	assert_eq(sim.power.phi(0), 1024, "ohne Bedarf bleibt φ = 1")


func test_shift_changes_power_demand() -> void:
	var plant: int = rig.put("power_wood", 0, 0)
	var saw: int = rig.put("sawmill", 6, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_eq(sim.power.machine_kw(5000, 100), 5000)
	assert_almost_eq(float(sim.power.machine_kw(5000, 200)), 15157.0, 20.0, "5 MW · 2^1,6")
	assert_almost_eq(float(sim.power.machine_kw(5000, 50)), 1650.0, 10.0)
	assert_true(rig.map.configure(rig.fd, saw, "shift", 200))
	rig.update(PackedInt32Array([saw]))
	sim.insert_log(plant, sim.code_of("chips", 0))
	sim.insert_log(saw, sim.code_of("log", 30))
	rig.run(5)
	assert_eq(sim.power.nets()[0].demand_kw, sim.power.machine_kw(5000, 200))
	rig.run(5)
	var got: Dictionary = sim.part_contents(saw)
	var planks: int = got.get("planks", 0)
	assert_eq(planks, 2, "doppeltes Tempo: Zyklus in 10 Takten")

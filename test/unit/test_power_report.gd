extends GutTest
## Strom-Auskunft für Ringe und Netz-Chip (M5.11 Teil 2): Kreise, Netz-Zustand, Drosselung.

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


## Heizwerk mit [param n] Sägewerken, alle mit Stämmen; nach 10 Takten gerechnet.
func _overloaded(n: int) -> PackedInt32Array:
	var plant: int = rig.put("power_wood", 0, 0)
	var ids: PackedInt32Array = [plant]
	for i: int in n:
		ids.append(rig.put("sawmill", 6 + 3 * i, 0))
	rig.build()
	rig.sim.insert_log(plant, rig.sim.code_of("log", 0))
	for i: int in range(1, ids.size()):
		rig.sim.insert_log(ids[i], rig.sim.code_of("log", 30))
	rig.run(10)
	return ids


func test_throttled_net_reports_demand_and_phi() -> void:
	var ids: PackedInt32Array = _overloaded(5)
	var info: FactoryPowerReport.NetInfo = FactoryPowerReport.info_for_part(rig.sim.power, ids[1])
	assert_not_null(info)
	assert_eq(info.state, FactoryPowerReport.ST_THROTTLED)
	assert_eq(info.demand_pct, 125, "25 MW Bedarf gegen 20 MW Angebot")
	assert_eq(info.phi_pct, 79, "drosselt auf 79 %")
	assert_eq(info.plants, 1)
	assert_eq(info.machines, 5)
	assert_eq(
		FactoryPowerReport.plant_state(rig.sim.power, ids[0]), FactoryPowerReport.ST_THROTTLED
	)
	assert_eq(FactoryPowerReport.chip_key(info.state), "POWER_CHIP_THROTTLED")


func test_healthy_net_and_idle_net() -> void:
	var ids: PackedInt32Array = _overloaded(2)
	var info: FactoryPowerReport.NetInfo = FactoryPowerReport.info_for_part(rig.sim.power, ids[0])
	assert_eq(info.state, FactoryPowerReport.ST_OK)
	assert_eq(info.demand_pct, 50, "10 MW von 20 MW")
	assert_eq(info.phi_pct, 100)
	assert_eq(FactoryPowerReport.plant_state(rig.sim.power, ids[0]), FactoryPowerReport.ST_OK)
	rig.run(400)
	info = FactoryPowerReport.info_for_part(rig.sim.power, ids[0])
	assert_eq(info.state, FactoryPowerReport.ST_IDLE, "Stämme verarbeitet: kein Bedarf")


func test_no_fuel_with_demand_is_red() -> void:
	var plant: int = rig.put("power_wood", 0, 0)
	var saw: int = rig.put("sawmill", 6, 0)
	rig.build()
	rig.sim.insert_log(saw, rig.sim.code_of("log", 30))
	rig.run(10)
	var info: FactoryPowerReport.NetInfo = FactoryPowerReport.info_for_part(rig.sim.power, saw)
	assert_eq(info.state, FactoryPowerReport.ST_NO_FUEL)
	assert_eq(info.demand_pct, 999)
	assert_eq(FactoryPowerReport.plant_state(rig.sim.power, plant), FactoryPowerReport.ST_NO_FUEL)


func test_circles_list_plants_and_nodes_with_net() -> void:
	var plant: int = rig.put("power_wood", 0, 0)
	var node: int = rig.put("power_node", 20, 0)
	var solar: int = rig.put("solar_panel_fake", 200, 0)
	rig.put("sawmill", 6, 0)
	rig.build()
	var cs: Array[FactoryPowerReport.Circle] = FactoryPowerReport.circles(
		rig.map, rig.sim.power, rig.fd
	)
	assert_eq(cs.size(), 3, "Maschinen haben keinen Kreis")
	assert_eq(cs[0].part_id, plant)
	assert_eq(cs[0].radius, 40)
	assert_true(cs[0].is_plant)
	assert_eq(cs[1].part_id, node)
	assert_eq(cs[1].radius, 30)
	assert_false(cs[1].is_plant)
	assert_eq(cs[0].net, cs[1].net, "Kasten im Radius des Heizwerks: ein Netz")
	assert_eq(cs[2].part_id, solar)
	assert_ne(cs[2].net, cs[0].net)
	assert_eq(cs[0].x, 2)
	assert_eq(cs[0].y, 2)


func test_unknown_net_has_no_info() -> void:
	rig.put("sawmill", 0, 0)
	rig.build()
	assert_null(FactoryPowerReport.net_info(rig.sim.power, -1))
	assert_null(FactoryPowerReport.info_for_part(rig.sim.power, 1))

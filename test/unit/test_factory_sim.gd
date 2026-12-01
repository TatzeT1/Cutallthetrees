extends GutTest
## Item-Simulation (M5.9 Teil 1, Paket B): Bandsegmente, Maschinen, Annahme, Lager, Ereignisse.

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


## Annahme (0,0) → Bänder (0,2..3) → Sägewerk (0,4) → Bänder (0,6..7) → Lager (0,8);
## Heizwerk (0,10) direkt hinter dem Lager (Link) für Strom.
func _saw_line() -> Dictionary[String, int]:
	var ids: Dictionary[String, int] = {}
	ids["intake"] = rig.put("intake", 0, 0)
	rig.belts_z(0, 2, 3)
	ids["saw"] = rig.put("sawmill", 0, 4)
	rig.belts_z(0, 6, 7)
	ids["store"] = rig.put("storage_s", 0, 8)
	ids["plant"] = rig.put("power_wood", 0, 10)
	return ids


func test_chain_makes_planks() -> void:
	var ids: Dictionary[String, int] = _saw_line()
	rig.build()
	var sim: FactorySim = rig.sim
	assert_eq(sim.intake_free(ids["intake"]), 200 * 12000)
	var left: int = sim.intake_offer(ids["intake"], 12000 * 20, 100 * 20 * 1000)
	assert_eq(left, 12000 * 20, "alles angenommen")
	sim.store_add(ids["store"], "chips", 10, 0)
	rig.run(1)
	# Brennstoff ins Heizwerk: Strom für das Sägewerk
	assert_true(sim.insert_log(ids["plant"], sim.code_of("chips", 0)))
	rig.run(1500)
	var got: Dictionary = sim.part_contents(ids["store"])
	var planks: int = got.get("planks", 0)
	assert_gt(planks, 30, "Bretter im Lager")
	assert_ne(sim.status_of(ids["saw"]), "")


func test_segment_throughput_per_belt_tier() -> void:
	for mk: int in [1, 2, 3, 4]:
		var segs: FactorySegments = FactorySegments.new(60)
		var speed: int = 6 * (1 << (mk - 1))
		var s: int = segs.alloc(1, 1200, speed)
		var taken: int = 0
		for t: int in 4000:
			if segs.ready_code(s) >= 0:
				segs.take(s)
				if t >= 1000:
					taken += 1
			segs.insert(s, 5)
			segs.step()
		var per_min: float = float(taken) / 5.0
		var want: float = float(speed * 10 * 60) / 60.0
		assert_almost_eq(per_min, want, want * 0.03, "Mk%d: Durchsatz %.1f" % [mk, per_min])


func test_jam_sleeps_and_wakes() -> void:
	var segs: FactorySegments = FactorySegments.new(60)
	var s: int = segs.alloc(1, 480, 12)
	var n: int = 0
	for t: int in 200:
		if segs.insert(s, 7):
			n += 1
		segs.step()
	assert_eq(n, 9, "480 E / 60 E: 9 Teile passen (Kopf am Ende, letztes am Anfang)")
	assert_eq(segs.awake_count(), 0, "gestautes Segment schläft")
	assert_eq(segs.item_count(s), 9)
	assert_false(segs.can_insert(s))
	var code: int = segs.take(s)
	assert_eq(code, 7)
	assert_eq(segs.awake_count(), 1, "Entnahme weckt")
	for t: int in 50:
		segs.step()
	assert_true(segs.can_insert(s), "Platz am Anfang nach dem Nachrücken")
	assert_eq(segs.ready_code(s), 7)
	var pos: PackedInt32Array = segs.positions(s)
	assert_eq(pos[0], 480)


func test_insert_at_and_load_items() -> void:
	var segs: FactorySegments = FactorySegments.new(60)
	var s: int = segs.alloc(2, 480, 6)
	assert_true(segs.insert_at(s, 240, 9))
	assert_false(segs.insert_at(s, 270, 9), "zu dicht")
	assert_true(segs.insert_at(s, 100, 8))
	assert_true(segs.insert_at(s, 400, 7))
	assert_eq(segs.positions(s), PackedInt32Array([400, 240, 100]))
	var codes: Array = segs.row(s)[2]
	assert_eq(codes, [7, 9, 8])
	var n: int = segs.load_items(s, PackedInt32Array([1, 2, 3]), PackedInt32Array([300, 290, 100]))
	assert_eq(n, 3)
	assert_eq(segs.positions(s), PackedInt32Array([300, 240, 100]), "Mindestabstand erzwungen")
	assert_true(segs.load_row(s, [4, 5], [10, 0]))
	assert_eq(segs.positions(s), PackedInt32Array([470, 410]))
	assert_false(segs.load_row(s, [4, 5], [10]), "Längen passen nicht")
	assert_eq(segs.total_items(), 0)
	segs.release(s)
	segs.clear()
	assert_eq(segs.slot_of.size(), 0)

extends GutTest
## Item-Simulation: Weichen, Sortierweiche, Zusammenführung, Maschinen, Ereignisse, Etiketten,
## Lager, Verkaufsstation, Umbau.

var rig: SimRig


func before_each() -> void:
	rig = SimRig.new()


## Lager (0,0) mit Bändern (0,2..3) nach oben, Weiche vom Typ [param type] bei (0,4); die drei
## Ausgänge enden nach einem Feld offen (je 5 Teile Platz).
func _splitter_rig(type: String) -> int:
	var store: int = rig.put("storage_s", 0, 0)
	rig.belts_z(0, 2, 3)
	var sp: int = rig.put(type, 0, 4)
	rig.belts_z(0, 5, 5)
	rig.put("belt", -1, 4, 1)
	rig.put("belt", 1, 4, 3)
	rig.build()
	rig.sim.store_add(store, "planks", 12, 40)
	return sp


func _i(v: Variant) -> int:
	var r: int = v
	return r


func _n(d: Dictionary, k: String) -> int:
	return d.get(k, 0)


func _count_on(part: int, port: String) -> int:
	var seg: FactoryNet.Segment = rig.net.segment_from(part, port)
	assert_not_null(seg, "Segment an " + port)
	return rig.sim.segs.item_count(rig.sim.segs.slot_of[seg.id])


func test_splitter_round_robin() -> void:
	var sp: int = _splitter_rig("splitter")
	rig.run(400)
	var a: int = _count_on(sp, "out_left")
	var b: int = _count_on(sp, "out_main")
	var c: int = _count_on(sp, "out_side")
	assert_eq(a + b + c, 12, "12 Teile in 12 s")
	assert_true(absi(a - b) <= 1 and absi(b - c) <= 1, "reihum: %d %d %d" % [a, b, c])


func test_overflow_splitter_prefers_straight() -> void:
	var sp: int = _splitter_rig("splitter_overflow")
	rig.run(130)
	assert_gt(_count_on(sp, "out_main"), 1, "geradeaus zuerst")
	assert_eq(_count_on(sp, "out_left") + _count_on(sp, "out_side"), 0)
	rig.run(400)
	assert_eq(_count_on(sp, "out_main"), 5, "geradeaus voll")
	var rest: int = _count_on(sp, "out_left") + _count_on(sp, "out_side")
	assert_gt(rest, 4, "Überlauf nach links/rechts")


func test_sorter_filters() -> void:
	var store: int = rig.put("storage_s", 0, 0)
	rig.belts_z(0, 2, 3)
	var sp: int = rig.put("sorter", 0, 4)
	rig.belts_z(0, 5, 5)
	rig.put("belt", -1, 4, 1)
	rig.put("belt", 1, 4, 3)
	assert_true(
		rig.map.configure(rig.fd, sp, "filters", PackedStringArray(["planks", "chips", "!"]))
	)
	rig.build()
	rig.sim.store_add(store, "planks", 6, 40)
	rig.sim.store_add(store, "chips", 6, 40)
	rig.sim.store_add(store, "bark", 3, 40)
	rig.run(250)
	var left: Array = _codes(sp, "out_left")
	var main: Array = _codes(sp, "out_main")
	var side: Array = _codes(sp, "out_side")
	for c: int in left:
		assert_eq(rig.sim.good_of(c), "planks")
	for c: int in main:
		assert_eq(rig.sim.good_of(c), "chips")
	assert_eq(left.size(), 5, "Bretter links (Platz für 5)")
	assert_eq(main.size(), 5)
	for c: int in side:
		assert_true(rig.sim.good_of(c) in ["bark", "planks", "chips"], "Überlauf rechts")
	assert_gt(side.size(), 0)


func _codes(part: int, port: String) -> Array:
	var seg: FactoryNet.Segment = rig.net.segment_from(part, port)
	return Array(rig.sim.segs.items[rig.sim.segs.slot_of[seg.id]])


func test_merger_takes_turns() -> void:
	var a: int = rig.put("storage_s", 0, 0)
	rig.belts_z(0, 2, 3)
	var mg: int = rig.put("merger", 0, 4)
	rig.belts_z(0, 5, 6)
	rig.put("belt", -1, 4, 3)
	var b: int = rig.put("storage_s", -3, 3, 3)
	rig.build()
	rig.sim.store_add(a, "planks", 6, 10)
	rig.sim.store_add(b, "chips", 6, 10)
	rig.run(300)
	var seen: Dictionary = {}
	for c: int in _codes(mg, "out_main"):
		var g: String = rig.sim.good_of(c)
		seen[g] = _i(seen.get(g, 0)) + 1
	assert_eq(
		_i(seen.get("planks", 0)) > 0 and _i(seen.get("chips", 0)) > 0,
		true,
		"beide Eingänge: %s" % [seen]
	)


func test_machine_two_inputs_and_outputs() -> void:
	var plant: int = rig.put("power_wood", 8, 0)
	var carp: int = rig.put("carpentry", 0, 0, 0, "chair")
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(plant, sim.code_of("chips", 0))
	assert_true(sim.insert_log(carp, sim.code_of("planks", 24)))
	assert_true(sim.insert_log(carp, sim.code_of("glue", 0)))
	assert_false(sim.insert_log(carp, sim.code_of("chips", 0)), "Chips sind keine Zutat")
	assert_eq(sim.status_of(carp), "idle")
	rig.run(1)
	assert_eq(sim.status_of(carp), "missing", "braucht 2 Bretter")
	assert_true(sim.insert_log(carp, sim.code_of("planks", 30)))
	rig.run(45)
	var c: Dictionary = sim.part_contents(carp)
	assert_eq(_n(c, "chair"), 1, "Stuhl nach 4 s")
	assert_eq(_i(sim.rates(600)["window_ticks"]), 40)
	assert_eq(sim.status_of(plant), "")


func test_side_output_spill_and_jam_events() -> void:
	var plant: int = rig.put("power_wood", 8, 0)
	var saw: int = rig.put("sawmill", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	for i: int in 3:
		sim.insert_log(plant, sim.code_of("chips", 0))
	assert_true(sim.insert_log(saw, sim.code_of("log", 40)))
	assert_true(sim.insert_log(saw, sim.code_of("log", 40)))
	rig.run(300)
	assert_eq(_n(sim.part_contents(saw), "planks"), 4, "Hauptausgang unverbunden: Puffer voll")
	assert_eq(rig.count_events("spill"), 4, "Späne unverbunden: Reststoff-Haufen")
	assert_eq(sim.status_of(saw), "missing")
	assert_true(sim.insert_log(saw, sim.code_of("log", 40)))
	rig.run(100)
	assert_eq(sim.status_of(saw), "out_full")
	assert_gt(rig.count_events("jam"), 0, "Ausgang voll als Ereignis")
	for e: Dictionary in rig.events:
		assert_eq(e.keys(), ["type", "tick", "part", "good", "tag", "qty", "market"])


func test_flare_event_and_no_power() -> void:
	var py: int = rig.put("pyrolysis_plant", 0, 0, 0, "pyro")
	rig.build()
	var sim: FactorySim = rig.sim
	assert_true(sim.insert_log(py, sim.code_of("charcoal", 20)))
	assert_true(sim.insert_log(py, sim.code_of("charcoal", 20)))
	rig.run(200)
	assert_eq(sim.status_of(py), "no_power", "kein Netz in Reichweite")
	assert_eq(rig.count_events("no_power"), 1)
	assert_eq(rig.count_events("flare"), 0, "ohne Strom keine Gasproduktion")


func test_flare_when_powered() -> void:
	var plant: int = rig.put("power_wood", 8, 0)
	var py: int = rig.put("pyrolysis_plant", 0, 0, 0, "pyro")
	rig.build()
	var sim: FactorySim = rig.sim
	for i: int in 3:
		sim.insert_log(plant, sim.code_of("chips", 0))
	sim.insert_log(py, sim.code_of("charcoal", 20))
	sim.insert_log(py, sim.code_of("charcoal", 20))
	rig.run(100)
	assert_eq(rig.count_events("flare"), 1, "Rohgas ohne Abnehmer: Fackel")
	assert_eq(_n(sim.part_contents(py), "wood_oil"), 1)


func test_wrong_item_blocks_at_head() -> void:
	var plant: int = rig.put("power_wood", 8, 0)
	var st: int = rig.put("storage_s", 0, -4)
	rig.belts_z(0, -2, -1)
	var saw: int = rig.put("sawmill", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(plant, sim.code_of("chips", 0))
	sim.store_add(st, "chips", 2, 10)
	rig.run(200)
	assert_eq(sim.status_of(saw), "wrong_item")
	var jams: Array[Dictionary] = []
	for e: Dictionary in rig.events:
		if e["type"] == "jam":
			jams.append(e)
	assert_eq(jams.size(), 1)
	assert_eq(str(jams[0]["good"]), "chips")


func test_tag_tables() -> void:
	assert_eq(FactoryNodes.tag_value_h(0), 100)
	assert_eq(FactoryNodes.tag_value_h(8), 200)
	assert_eq(FactoryNodes.tag_value_h(16), 400)
	for t: int in 256:
		assert_eq(FactoryNodes.tag_from_h(FactoryNodes.tag_value_h(t)), t)
		if t > 0:
			assert_gt(FactoryNodes.tag_value_h(t), FactoryNodes.tag_value_h(t - 1))
	assert_eq(FactoryNodes.tag_from_h(0), 0)
	assert_eq(FactoryNodes.tag_from_h(1 << 62), 255)
	assert_eq(FactoryNodes.idiv(7, 2), 3)
	assert_eq(FactoryNodes.mul_div(1000000007, 3, 7), 428571431)


func test_intake_lots_keep_value_over_10000() -> void:
	var it: FactoryNodes.Intake = FactoryNodes.Intake.new(200, 12)
	var offered: int = 0
	var issued: int = 0
	var lots: int = 0
	var stems: int = 0
	for i: int in 30000:
		var v: int = 100 * (700 + (i * 37) % 900) * 12 * (1 + FactoryNodes.idiv(i, 5000))
		var take: int = it.offer(4000, v)
		assert_eq(take, 4000)
		offered += v
		stems += take
		while not it.lots.is_empty():
			issued += FactoryNodes.tag_value_h(it.lots[0])
			it.lots.remove_at(0)
			lots += 1
	assert_gte(lots, 10000)
	assert_eq(lots, FactoryNodes.idiv(stems, 12000))
	assert_eq(offered, issued + it.acc_value, "kein Wertverlust")
	assert_eq(it.offer(0, 5), 0)
	var small: FactoryNodes.Intake = FactoryNodes.Intake.new(1, 12)
	assert_eq(small.offer(20000, 2000), 12000, "nur ein Los Platz")
	assert_eq(small.free_milli(), 0)
	assert_eq(small.lots.size(), 1)
	assert_eq(_i(small.row()[0]), 0)


func test_store_value_conserved_and_round_robin() -> void:
	var st: FactoryNodes.Store = FactoryNodes.Store.new(3, 50)
	var value_in: int = 0
	var added: int = 0
	for i: int in 10000:
		var tag: int = 20 + (i * 7) % 40
		if st.add(i % 2, tag):
			value_in += FactoryNodes.tag_value_h(tag)
			added += 1
	assert_eq(added, 150, "3 Stapel à 50: Gut 0 belegt zwei, Gut 1 einen")
	assert_false(st.accepts(0))
	assert_eq(st.total(), 150)
	assert_eq(st.count_of(1), 50)
	var value_out: int = 0
	var seen: Dictionary = {}
	while st.peek() >= 0:
		var c: int = st.peek()
		seen[c & 4095] = _i(seen.get(c & 4095, 0)) + 1
		value_out += st.pop_picked(true)
	assert_eq(value_in, value_out + st.carry, "Wert bleibt erhalten")
	assert_eq(_i(seen[0]), 100)
	assert_eq(_i(seen[1]), 50)
	assert_eq(st.value_h(), st.carry)


func test_take_from_store_and_part_contents() -> void:
	var store: int = rig.put("storage_s", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_eq(sim.store_add(store, "planks", 30, 40), 30)
	assert_eq(sim.store_add(store, "chips", 5, 8), 5)
	assert_eq(sim.part_contents(store), {"planks": 30, "chips": 5})
	var got: Dictionary = sim.take_from_store(store, "planks", 10)
	assert_eq(_i(got["qty"]), 10)
	assert_eq(_i(got["tag"]), 40)
	assert_gt(_i(got["value_h"]), 0)
	assert_eq(_i(sim.take_from_store(store, "planks", 100)["qty"]), 20)
	assert_eq(_i(sim.take_from_store(store, "planks", 1)["qty"]), 0)
	assert_eq(_i(sim.take_from_store(999, "planks", 1)["qty"]), 0)
	assert_eq(sim.store_add(store, "nope", 1, 0), 0)
	assert_eq(sim.store_add(store, "bark", 5000, 0), 1150, "23 freie Stapel à 50")


func test_market_station_sells() -> void:
	var store: int = rig.put("storage_s", 0, 0)
	rig.belts_z(0, 2, 3)
	var station: int = rig.put("truck_station", -1, 4)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_true(sim.set_market(station, "trader"))
	assert_false(sim.set_market(store + 100, "x"))
	sim.store_add(store, "planks", 5, 16)
	rig.run(300)
	assert_eq(rig.count_events("sale"), 5)
	var e: Dictionary = rig.events[0]
	assert_eq(str(e["good"]), "planks")
	assert_eq(str(e["market"]), "trader")
	assert_eq(_i(e["tag"]), 16)
	assert_eq((sim.rates(600)["sold"] as Dictionary).has("planks"), true)
	assert_true(sim.set_market(station, ""))
	sim.store_add(store, "planks", 3, 16)
	rig.run(300)
	assert_eq(_n(sim.part_contents(station), "planks"), 3, "ohne Markt wird gelagert")


## Paket K1: Verkaufsstelle (Lager mit Markt aus der Def) verkauft jedes Teil vom Band; der
## Bestand bleibt 0. Einlegen per Befehl (`store_add`) verkauft sofort (Ereignis im nächsten Takt).
func test_sell_point_sells_belt_items_and_inserted_goods() -> void:
	var store: int = rig.put("storage_s", 0, 0)
	rig.belts_z(0, 2, 3)
	var dock: int = rig.put("sell_point", -1, 4)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_true(rig.fd.part("sell_point").is_sell_point())
	sim.store_add(store, "planks", 5, 16)
	rig.run(300)
	assert_eq(rig.count_events("sale"), 5, "fünf Bretter vom Band verkauft")
	assert_eq(sim.store_count(dock), 0, "nichts bleibt liegen")
	assert_eq(str(rig.events[0]["market"]), "trader")
	assert_eq(sim.store_add(dock, "planks", 3, 20), 3, "Einlegen verkauft")
	assert_eq(sim.store_count(dock), 0)
	rig.run(2)
	assert_eq(rig.count_events("sale"), 8, "Ereignisse der Einlage im nächsten Takt")


func test_rebuild_keeps_items_when_belt_tier_changes() -> void:
	var store: int = rig.put("storage_s", 0, 0)
	var bs: PackedInt32Array = rig.belts_z(0, 2, 7)
	var end: int = rig.put("storage_s", 0, 8)
	rig.build()
	var sim: FactorySim = rig.sim
	sim.store_add(store, "planks", 30, 40)
	rig.run(100)
	var before: int = sim.segs.total_items()
	assert_gt(before, 5)
	assert_true(rig.map.configure(rig.fd, bs[2], "mk", 2))
	rig.update(PackedInt32Array([bs[2]]))
	assert_eq(sim.segs.total_items(), before, "Teile bleiben liegen")
	assert_eq(rig.net.segments.size(), 3)
	rig.run(1500)
	assert_eq(_n(sim.part_contents(end), "planks"), 30, "alle erreichen das Ende über die Stufen")
	# Band entfernen: Teile darauf gehen verloren, der Rest bleibt
	sim.store_add(store, "chips", 30, 40)
	rig.run(100)
	assert_true(rig.map.remove(bs[4]))
	rig.update(PackedInt32Array([bs[4]]))
	assert_eq(rig.net.segments.size(), 4)
	rig.run(600)
	assert_eq(sim.status_of(end), "")
	assert_lt(_n(sim.part_contents(end), "chips"), 30)


func test_rebuild_nodes_removed_and_recipe_change() -> void:
	var plant: int = rig.put("power_wood", 8, 0)
	var saw: int = rig.put("sawmill", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	sim.insert_log(saw, sim.code_of("log", 40))
	assert_eq(sim.part_contents(saw), {"log": 1})
	assert_true(rig.map.configure(rig.fd, saw, "recipe", "saw_round"))
	rig.update(PackedInt32Array([saw]))
	assert_eq(sim.part_contents(saw), {}, "Rezeptwechsel leert die Puffer")
	assert_true(sim.insert_log(saw, sim.code_of("debarked", 40)))
	assert_true(rig.map.remove(saw))
	rig.update(PackedInt32Array([saw]))
	assert_eq(sim.part_contents(saw), {})
	assert_false(sim.insert_log(saw, sim.code_of("log", 1)))
	assert_eq(sim.status_of(plant), "")
	var again: int = rig.put("chipper", 0, 0)
	rig.update(PackedInt32Array([again]))
	assert_true(sim.insert_log(again, sim.code_of("log", 1)))


func test_insert_log_on_belt() -> void:
	var bs: PackedInt32Array = rig.belts_z(0, 0, 2)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_true(sim.insert_log(bs[1], sim.code_of("log", 30)))
	assert_false(sim.insert_log(bs[1], sim.code_of("log", 30)), "Platz belegt")
	assert_false(sim.insert_log(bs[1], -1))
	assert_false(sim.insert_log(12345, sim.code_of("log", 30)))
	assert_eq(sim.segs.total_items(), 1)
	assert_eq(FactorySim.tag_of(sim.code_of("log", 30)), 30)
	assert_eq(sim.good_of(sim.code_of("log", 30)), "log")
	assert_eq(sim.code_of("nope", 0), -1)


func test_small_helpers() -> void:
	rig.put("power_wood", 0, 0)
	rig.build()
	var sim: FactorySim = rig.sim
	assert_eq(sim.rt.index_of("saw"), 0)
	assert_eq(sim.rt.index_of("nope"), -1)
	var cfg: FactorySim.SorterCfg = FactorySim.SorterCfg.new()
	cfg.goods[1].append(3)
	assert_true(cfg.has_good(1, 3))
	assert_false(cfg.has_good(0, 3))
	var st: FactoryNodes.Store = FactoryNodes.Store.new(2, 5)
	st.add(1, 10)
	st.add(2, 10)
	assert_eq(st.peek_good(2) & 4095, 2)
	assert_eq(st.peek_good(7), -1)
	var it: FactoryNodes.Intake = FactoryNodes.Intake.new(5, 12)
	it.acc_stems = 25000
	it.acc_value = 100 * 12 * 2
	it.form()
	assert_eq(it.lots.size(), 2)
	var segs: FactorySegments = FactorySegments.new(60)
	var s: int = segs.alloc(1, 240, 6)
	segs.wake(s)
	segs.wake_all()
	assert_eq(segs.awake_count(), 1)
	var pw: FactoryPower = sim.power
	var pi: int = pw.plant_index(sim.map.ids()[0])
	pw.pl_pool[pi] = 0
	assert_true(pw.can_fuel(pi, sim.fd.item_index("chips")))
	pw.add_fuel(pi, 40000)
	assert_eq(pw.pl_pool[pi], 40000 * 1024)
	var saved: Dictionary = pw.to_dict()
	pw.pl_pool[pi] = 0
	pw.load_dict(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(pw.pl_pool[pi], 40000 * 1024)
	FactorySimIO.load_dict(sim, JSON.parse_string(JSON.stringify(FactorySimIO.to_dict(sim))))
	assert_eq(FactorySimIO.digest(sim), sim.digest())

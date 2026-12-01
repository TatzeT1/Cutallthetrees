extends GutTest
## Plantation: Bitset, Wachstum, Lose, Ernte, Aggregat, Spielstand (FORTSCHRITT 7.3/7.4).

var f: DefsProgress.ForestryDef


func _kind(id: String, pr: float, hr: float) -> DefsProgress.ForestryKind:
	var k: DefsProgress.ForestryKind = DefsProgress.ForestryKind.new()
	k.id = id
	k.plant_rate = pr
	k.harvest_rate = hr
	return k


func before_each() -> void:
	f = DefsProgress.ForestryDef.new()
	f.rot_s = PackedFloat64Array([240.0, 540.0, 720.0])
	f.growth_s = PackedFloat64Array([240.0, 720.0, 1200.0])
	f.harvest_value = PackedFloat64Array([0.5, 1.0])
	f.max_lots = 4096
	f.kinds = [_kind("gardener", 0.2, 0.0), _kind("crawler", 3.0, 0.0), _kind("harvest", 0.0, 2.0)]


func test_bits_helpers() -> void:
	var e: String = Plantation.bits_empty()
	assert_eq(Plantation.bits_to_bytes(e).size(), 29)
	assert_eq(Plantation.bits_count(e), 0)
	var b: String = Plantation.bits_set(e, 0, true)
	b = Plantation.bits_set(b, 224, true)
	b = Plantation.bits_set(b, 77, true)
	assert_true(Plantation.bits_get(b, 0))
	assert_true(Plantation.bits_get(b, 77))
	assert_true(Plantation.bits_get(b, 224))
	assert_false(Plantation.bits_get(b, 1))
	assert_eq(Plantation.bits_count(b), 3)
	b = Plantation.bits_set(b, 77, false)
	assert_eq(Plantation.bits_count(b), 2)
	assert_false(Plantation.bits_get(b, 225))
	assert_eq(Plantation.bytes_to_bits(Plantation.bits_to_bytes(b)), b)
	assert_eq(Plantation.bits_count("kaputt"), 0)


func test_growth_stage_boundaries() -> void:
	assert_eq(Plantation.growth_stage(f, 0.0), 0)
	assert_eq(Plantation.growth_stage(f, 239.9), 0)
	assert_eq(Plantation.growth_stage(f, 240.0), 1)
	assert_eq(Plantation.growth_stage(f, 719.9), 1)
	assert_eq(Plantation.growth_stage(f, 720.0), 2)
	assert_eq(Plantation.growth_stage(f, 1199.9), 2)
	assert_eq(Plantation.growth_stage(f, 1200.0), 3)


func test_value_share_and_prices() -> void:
	assert_eq(Plantation.value_share(f, 719.0), 0.0)
	assert_eq(Plantation.value_share(f, 720.0), 0.5)
	assert_eq(Plantation.value_share(f, 1200.0), 1.0)
	f.tree_weight = 0.57
	f.price_factor = 0.8
	f.sapling_cost_frac = 0.05
	var fv: float = Plantation.full_value(f, 100.0, 1.5)
	assert_almost_eq(fv, 0.57 * 0.8 * 1.5 * 100.0, 0.0001)
	assert_almost_eq(Plantation.sapling_cost(f, fv), fv * 0.05, 0.0001)


func test_rates() -> void:
	var st: Dictionary = {"gardener": 10, "crawler": 2, "harvest": 3}
	assert_almost_eq(Plantation.plant_rate(f, st), 8.0, 0.0001)
	assert_almost_eq(Plantation.harvest_rate(f, st), 6.0, 0.0001)
	assert_eq(Plantation.plant_rate(f, {}), 0.0)


func test_plant_occupied_and_range() -> void:
	var p: Plantation = Plantation.new()
	assert_true(p.plant(f, 1, 2, 5, "hand", 0))
	assert_false(p.plant(f, 1, 2, 5, "hand", 10))
	assert_false(p.plant(f, 1, 2, 5, "gardener", 10), "Slot gilt chunkweit als besetzt")
	assert_false(p.plant(f, 1, 2, 225, "hand", 0))
	assert_false(p.plant(f, 1, 2, -1, "hand", 0))
	assert_eq(p.planted, 1)
	assert_true(p.is_occupied(1, 2, 5))
	assert_false(p.is_occupied(1, 3, 5))


func test_lot_merge() -> void:
	var p: Plantation = Plantation.new()
	p.plant(f, 0, 0, 0, "hand", 0)
	p.plant(f, 0, 0, 1, "hand", 600)
	assert_eq(p.lots.size(), 1, "innerhalb 60 s ein Los")
	p.plant(f, 0, 0, 2, "hand", 601)
	assert_eq(p.lots.size(), 2, "nach 60 s neues Los")
	p.plant(f, 0, 1, 0, "hand", 601)
	p.plant(f, 0, 0, 3, "gardener", 601)
	assert_eq(p.lots.size(), 4, "anderer Chunk / andere Art")
	assert_eq(p.count(), 5)
	assert_eq(p.count_chunk(0, 0), 4)


func test_max_lots() -> void:
	f.max_lots = 2
	var p: Plantation = Plantation.new()
	assert_true(p.plant(f, 0, 0, 0, "hand", 0))
	assert_true(p.plant(f, 1, 0, 0, "hand", 0))
	assert_false(p.plant(f, 2, 0, 0, "hand", 0))
	assert_true(p.plant(f, 0, 0, 1, "hand", 10), "Zusammenlegen braucht kein neues Los")
	assert_eq(p.lots.size(), 2)


func test_harvest_order_and_ripeness() -> void:
	var p: Plantation = Plantation.new()
	p.plant(f, 0, 0, 3, "hand", 0)
	p.plant(f, 0, 0, 1, "hand", 0)
	p.plant(f, 0, 1, 9, "hand", 3000)
	p.plant(f, 0, 0, 7, "hand", 5000)
	# Takt 13000 = 1300 s: Los 0 voll (1.0), Los 3000 und 5000 hiebsreif (0.5).
	var tick: int = 13000
	assert_eq(p.count_ripe(f, tick), 4)
	assert_almost_eq(p.total_value(f, tick), 2.0 + 0.5 + 0.5, 0.0001)
	var got: Array = p.harvest_ripe(f, 3, tick)
	assert_eq(got.size(), 3)
	assert_eq(got[0] as Array, [0, 0, 1, 1.0])
	assert_eq(got[1] as Array, [0, 0, 3, 1.0])
	assert_eq(got[2] as Array, [0, 1, 9, 0.5])
	assert_eq(p.harvested, 3)
	assert_eq(p.count(), 1)
	assert_eq(p.lots.size(), 1, "leere Lose verschwinden")
	assert_eq(p.harvest_ripe(f, 5, 5100).size(), 0, "Sämling nicht hiebsreif")


func test_harvest_slot() -> void:
	var p: Plantation = Plantation.new()
	p.plant(f, 4, 4, 10, "hand", 0)
	assert_eq(p.harvest_slot(f, 4, 4, 10, 100), 0.0, "Sämling nicht fällbar")
	assert_eq(p.count(), 1)
	assert_eq(p.harvest_slot(f, 4, 4, 11, 20000), 0.0, "leerer Slot")
	assert_eq(p.harvest_slot(f, 4, 4, 10, 8000), 0.5)
	assert_eq(p.count(), 0)
	assert_eq(p.lots.size(), 0)
	assert_eq(p.harvested, 1)


func test_aggregate_plant_and_harvest() -> void:
	var p: Plantation = Plantation.new()
	p.staff = {"crawler": 1}
	var r: Dictionary = p.advance_aggregate(f, 100.0, 0)
	assert_eq(r["planted"] as int, 300)
	assert_eq(r["harvested"] as int, 0)
	assert_eq(p.count(), 300)
	assert_eq(p.planted, 300)
	# Nach 1300 s: 2 Trupps = 4/s, 10 s -> 40 volle Bäume.
	p.staff = {"harvest": 2}
	var r2: Dictionary = p.advance_aggregate(f, 10.0, 13000)
	assert_eq(r2["harvested"] as int, 40)
	assert_almost_eq(r2["share"] as float, 40.0, 0.0001)
	assert_eq(p.count(), 260)


func test_aggregate_auto_replants() -> void:
	var p: Plantation = Plantation.new()
	p.staff = {"crawler": 1}
	p.advance_aggregate(f, 100.0, 0)
	p.staff = {"harvest": 1}
	p.auto = true
	var r: Dictionary = p.advance_aggregate(f, 10.0, 13000)
	assert_eq(r["harvested"] as int, 20)
	assert_eq(r["planted"] as int, 20)
	assert_eq(p.count(), 300)


func test_aggregate_carry_and_cap() -> void:
	var p: Plantation = Plantation.new()
	p.staff = {"gardener": 1}
	var total: int = 0
	for i: int in 100:
		var r: Dictionary = p.advance_aggregate(f, 0.1, i)
		total += (r["planted"] as int)
	assert_eq(total, 2, "0,2/s * 10 s")
	f.max_lots = 1
	var q: Plantation = Plantation.new()
	q.staff = {"crawler": 10}
	var rq: Dictionary = q.advance_aggregate(f, 100.0, 0)
	assert_eq(rq["planted"] as int, 225, "ein Los, ein Chunk")


func test_determinism() -> void:
	var a: Plantation = Plantation.new()
	var b: Plantation = Plantation.new()
	for p: Plantation in [a, b]:
		p.staff = {"crawler": 2, "harvest": 3}
		p.auto = true
		for t: int in 300:
			p.advance_aggregate(f, 7.3, t * 100)
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()))
	assert_gt(a.harvested, 0)


func test_json_roundtrip() -> void:
	var p: Plantation = Plantation.new()
	p.plant(f, -3, 2, 0, "gardener", 76000)
	p.plant(f, -3, 2, 224, "gardener", 76001)
	p.staff = {"gardener": 8, "crawler": 0}
	p.auto = true
	p.planted = 1840
	p.harvested = 220
	p.earned = 9120.5
	var s1: String = JSON.stringify(p.to_dict())
	var parsed: Variant = JSON.parse_string(s1)
	var q: Plantation = Plantation.from_dict(parsed as Dictionary)
	assert_eq(JSON.stringify(q.to_dict()), s1)
	assert_eq(q.count(), 2)
	assert_true(q.auto)
	assert_eq(q.planted, 1840)


func test_from_dict_tolerant() -> void:
	var q: Plantation = Plantation.from_dict({"lots": [[1, 2, 3, "hand", "xx"], 5], "staff": 3})
	assert_eq(q.lots.size(), 1)
	assert_eq(q.count(), 0)
	assert_eq(Plantation.from_dict({}).planted, 0)

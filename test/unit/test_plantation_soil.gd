extends GutTest
## Plantation: Bodenermüdung, Bodenqualität je Los, Pflanzfläche und Spielstand
## (FORTSCHRITT 7.5).

var f: DefsProgress.ForestryDef


func _kind(id: String, pr: float, hr: float) -> DefsProgress.ForestryKind:
	var k: DefsProgress.ForestryKind = DefsProgress.ForestryKind.new()
	k.id = id
	k.plant_rate = pr
	k.harvest_rate = hr
	return k


func before_each() -> void:
	f = DefsProgress.ForestryDef.new()
	f.enabled = true
	f.growth_s = PackedFloat64Array([240.0, 720.0, 1200.0])
	f.rot_s = PackedFloat64Array([240.0, 540.0, 720.0])
	f.harvest_value = PackedFloat64Array([0.5, 1.0])
	f.max_lots = 4096
	f.wear_per_cycle = 0.12
	f.soil_floor = 0.4
	f.kinds = [_kind("gardener", 0.2, 0.0), _kind("harvest", 0.0, 2.0)]


func _fill(p: Plantation, n: int, tick: int = 0) -> void:
	for s: int in n:
		assert_true(p.plant(f, 0, 0, s, "hand", tick))


func test_fresh_soil_is_perfect_and_lot_has_full_quality() -> void:
	var p: Plantation = Plantation.new()
	assert_eq(p.soil_q(0, 0, 0), 1000.0)
	_fill(p, 3)
	assert_eq((p.lots[0] as Array)[5] as int, 1000)
	assert_eq(p.mean_quality(), 1.0)
	assert_eq(Plantation.new().mean_quality(), 1.0, "ohne Bäume 1")


func test_harvest_wears_the_chunk() -> void:
	var p: Plantation = Plantation.new()
	_fill(p, 225)
	var tick: int = 12000  # 20 min
	assert_eq(p.harvest_ripe(f, 225, tick).size(), 225)
	# Eine ganze Chunk-Ladung = wear_per_cycle (12 %).
	assert_almost_eq(p.soil_q(0, 0, tick), 880.0, 1e-6)
	# Neues Los auf dem ermüdeten Boden: Qualität 880, Wachstum entsprechend langsamer.
	assert_true(p.plant(f, 0, 0, 0, "hand", tick))
	var lot: Array = p.lots[p.lots.size() - 1]
	assert_eq(lot[5] as int, 880)
	assert_eq(p.count_ripe(f, tick + 8000), 0, "nach 800 s noch nicht (720 / 0,88 = 818 s)")
	assert_eq(p.count_ripe(f, tick + 8300), 1)


func test_wear_has_a_floor_and_fertilizer_reduces_it() -> void:
	var p: Plantation = Plantation.new()
	for round_i: int in 12:
		_fill_fresh(p, round_i * 100000)
		p.harvest_ripe(f, 225, round_i * 100000 + 20000)
	assert_almost_eq(p.soil_q(0, 0, 2000000), 400.0, 1e-6, "Untergrenze 0,4")
	var q: Plantation = Plantation.new()
	q.wear_mult = 0.5
	_fill(q, 225)
	q.harvest_ripe(f, 225, 12000)
	assert_almost_eq(q.soil_q(0, 0, 12000), 940.0, 1e-6, "Dünger: halber Verschleiß")


func _fill_fresh(p: Plantation, tick: int) -> void:
	for s: int in 225:
		p.plant(f, 0, 0, s, "hand", tick)


func test_remediation_restores_quality_over_time() -> void:
	var p: Plantation = Plantation.new()
	_fill(p, 225)
	p.harvest_ripe(f, 225, 12000)
	p.soil_rec = 6.0  # Prozentpunkte je Minute
	assert_almost_eq(p.soil_q(0, 0, 12000 + 600), 880.0 + 6.0 * 10.0 * 1.0 * 1.0, 1e-6, "1 min")
	assert_eq(p.soil_q(0, 0, 12000 + 6000000), 1000.0, "nie über 1000")


func test_lot_without_quality_field_is_full_quality() -> void:
	var p: Plantation = Plantation.new()
	p.lots.append([0, 0, 0, "hand", Plantation.bits_set(Plantation.bits_empty(), 0, true)])
	assert_eq(p.count_ripe(f, 7200), 1, "5-Felder-Los wie vor der Erweiterung")
	assert_eq(p.mean_quality(), 1.0)
	var d: Dictionary = p.to_dict()
	assert_eq(((d["lots"] as Array)[0] as Array)[5] as int, 1000)


func test_steady_ripe_time_model() -> void:
	# Ohne Verschleiß keine Bremse.
	f.wear_per_cycle = 0.0
	assert_eq(Plantation.steady_ripe_s(f, 1.0, 1.0, 0.0), 720.0)
	f.wear_per_cycle = 0.12
	assert_almost_eq(
		Plantation.steady_ripe_s(f, 1.0, 1.0, 0.0), 720.0 / 0.4, 1e-9, "ohne Sanierung"
	)
	var healed: float = Plantation.steady_ripe_s(f, 1.0, 1.0, 12.0)
	assert_lt(healed, 720.0 / 0.4, "Sanierung hilft")
	assert_gte(healed, 720.0)
	assert_almost_eq(Plantation.steady_ripe_s(f, 0.1, 1.0, 0.0), 72.0 / 0.4, 1e-9, "Wuchsfaktor")
	assert_eq(Plantation.steady_ripe_s(f, 1.0, 0.5, 1000.0), 720.0, "gut saniert")


func test_stock_cache_tracks_plant_and_harvest() -> void:
	var p: Plantation = Plantation.new()
	assert_eq(p.stock(), 0)
	_fill(p, 10)
	assert_eq(p.stock(), 10)
	assert_eq(p.harvest_ripe(f, 4, 12000).size(), 4)
	assert_eq(p.stock(), 6)
	assert_eq(p.stock(), p.count())
	assert_gt(p.harvest_slot(f, 0, 0, 9, 12000), 0.0)
	assert_eq(p.stock(), p.count())
	# Nach dem Laden wird einmal gezählt.
	var q: Plantation = Plantation.from_dict(p.to_dict())
	assert_eq(q.stock(), p.count())


func test_aggregate_respects_the_planting_area() -> void:
	var p: Plantation = Plantation.new()
	p.staff = {"gardener": 100, "harvest": 0}
	var r: Dictionary = p.advance_aggregate(f, 10.0, 0, 5)
	assert_eq(r["planted"] as int, 5, "höchstens so viele wie Plätze")
	assert_eq(p.stock(), 5)
	var r2: Dictionary = p.advance_aggregate(f, 10.0, 100, 5)
	assert_eq(r2["planted"] as int, 0, "voll")
	var r3: Dictionary = p.advance_aggregate(f, 10.0, 100, -1)
	assert_gt(r3["planted"] as int, 0, "unbegrenzt ohne Obergrenze")


func test_aggregate_replants_the_same_ground() -> void:
	var p: Plantation = Plantation.new()
	p.staff = {"gardener": 100, "harvest": 100}
	p.auto = true
	var tick: int = 0
	var total_share: float = 0.0
	for step: int in 400:
		var r: Dictionary = p.advance_aggregate(f, 30.0, tick, 450)
		total_share += r["share"] as float
		tick += 300
	assert_gt(total_share, 0.0)
	# Gleicher Boden wird neu bepflanzt: wenige Chunks, ermüdeter Boden, Qualität unter 1.
	var chunks: Dictionary = {}
	for lot: Array in p.lots:
		chunks[lot[1]] = true
	assert_lte(chunks.size(), 6, "Pflanzfläche wiederverwendet, nicht ständig neu")
	assert_lt(p.mean_quality(), 1.0, "Boden ermüdet")
	assert_gte(p.mean_quality(), f.soil_floor)


func test_save_round_trip_keeps_quality_and_soil() -> void:
	var p: Plantation = Plantation.new()
	_fill(p, 225)
	p.harvest_ripe(f, 100, 12000)
	_fill_fresh(p, 12000)
	var d: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	var q: Plantation = Plantation.from_dict(d)
	assert_eq(q.lots.size(), p.lots.size())
	for i: int in p.lots.size():
		assert_eq((q.lots[i] as Array)[5] as int, (p.lots[i] as Array)[5] as int)
	assert_almost_eq(q.soil_q(0, 0, 12000), p.soil_q(0, 0, 12000), 1e-6)
	assert_eq(JSON.stringify(q.to_dict()), JSON.stringify(p.to_dict()), "Rundlauf stabil")


func test_from_dict_is_tolerant() -> void:
	var good: String = Plantation.bits_set(Plantation.bits_empty(), 3, true)
	var d: Dictionary = {
		"lots": [[0, 0, 0, "hand", good, "kaputt"], [1, 1, 5, "hand", good, 99999], [2]],
		"soil": {"0,0": [500.0, 10], "x": "y", "1,1": [1.0], "2,2": ["a", "b"], 7: [1, 2]},
	}
	var p: Plantation = Plantation.from_dict(d)
	assert_eq(p.lots.size(), 2, "kaputtes Los verworfen")
	assert_eq((p.lots[0] as Array)[5] as int, 1000, "unlesbare Qualität = 1000")
	assert_eq((p.lots[1] as Array)[5] as int, 1000, "Qualität auf 1000 begrenzt")
	assert_eq(p.soil.size(), 1)
	assert_almost_eq(p.soil_q(0, 0, 10), 500.0, 1e-9)
	var bad: Plantation = Plantation.from_dict({"lots": "x", "soil": 5})
	assert_eq(bad.lots.size(), 0)
	assert_eq(bad.soil.size(), 0)


func test_next_ripe_seconds() -> void:
	var p: Plantation = Plantation.new()
	assert_eq(p.next_ripe_s(f, 0), -1.0)
	_fill(p, 1)
	assert_almost_eq(p.next_ripe_s(f, 0), 720.0, 1e-9)
	assert_almost_eq(p.next_ripe_s(f, 3600), 360.0, 1e-9)
	assert_eq(p.next_ripe_s(f, 7200), -1.0, "alles reif")


func test_defs_validate_soil_fields() -> void:
	var defs: Defs = Defs.load_file()
	assert_true(defs.is_valid(), str(defs.errors))
	var fr: DefsProgress.ForestryDef = defs.progress.forestry
	assert_gt(fr.world_weight, 0.0)
	assert_between(fr.wear_per_cycle, 0.0, 1.0)
	assert_between(fr.soil_floor, 0.05, 1.0)
	assert_gt(fr.slots_per_world_tree, 0.0)
	assert_not_null(fr.kind("convoy"), "Harvester-Kolonne")
	assert_gt(fr.kind("convoy").harvest_rate, fr.kind("harvest").harvest_rate)

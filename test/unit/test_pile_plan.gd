extends GutTest
## PilePlan (src/core, M5.10 B5): Keil 5-4-3-2-1, Front-Polter-Lage, Wege und Verrottungsgrenzen.

var defs: Defs
var pattern: ClearingPattern


func before_all() -> void:
	defs = Defs.load_file()
	pattern = ClearingPattern.shared(0, defs.target_trees)


func test_wedge_has_rows_five_to_one() -> void:
	var rows: Dictionary = {}
	for i: int in PilePlan.WEDGE_LOGS:
		var s: Vector2 = PilePlan.wedge_slot(i, PilePlan.WEDGE_LOGS)
		rows[s.y] = (rows.get(s.y, 0) as int) + 1
	assert_eq(rows.size(), 5, "fünf Lagen")
	var counts: Array = rows.values()
	counts.sort()
	assert_eq(counts, [1, 2, 3, 4, 5])


func test_wedge_slots_are_unique_and_centered() -> void:
	var seen: Dictionary = {}
	var sum_x: float = 0.0
	for i: int in 60:
		var s: Vector2 = PilePlan.wedge_slot(i, 60)
		assert_false(seen.has(s), "Platz %d doppelt" % i)
		seen[s] = true
		sum_x += s.x
	assert_almost_eq(sum_x / 60.0, 0.0, 0.01, "Polter um die Mitte")


func test_partial_wedge_fills_from_bottom() -> void:
	for i: int in 5:
		assert_eq(PilePlan.wedge_slot(i, 5).y, 0.0, "die ersten fünf liegen unten")
	assert_gt(PilePlan.wedge_slot(5, 6).y, 0.0)


func test_front_sites_follow_backlog() -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var c: float = 40000.0
	assert_true(PilePlan.front_sites(h, pattern, 14.0, c, 0.0, Vector2(6.0, -3.5)).is_empty())
	var sites: Array[PilePlan.Site] = PilePlan.front_sites(
		h, pattern, 14.0, c, 150.0, Vector2(6.0, -3.5)
	)
	var total: int = 0
	for s: PilePlan.Site in sites:
		total += s.count
		assert_gte(s.route.size(), 3, "Weg Polter - Straße - Händler")
		assert_eq(s.route[0], Vector2(s.x, s.z))
		assert_eq(s.route[s.route.size() - 1], Vector2(6.0, -3.5))
	assert_eq(total, 150)
	var again: Array[PilePlan.Site] = PilePlan.front_sites(
		h, pattern, 14.0, c, 150.0, Vector2(6.0, -3.5)
	)
	assert_eq(again.size(), sites.size())
	assert_eq(again[0].x, sites[0].x, "deterministisch")


func test_front_sites_respect_max_piles() -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var sites: Array[PilePlan.Site] = PilePlan.front_sites(
		h, pattern, 14.0, 200000.0, 1.0e6, Vector2.ZERO
	)
	assert_lte(sites.size(), h.max_piles)


func test_route_length_and_position() -> void:
	var r: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 5)])
	assert_almost_eq(PilePlan.route_length(r), 15.0, 1e-9)
	var a: Array[Vector2] = PilePlan.route_at(r, 4.0)
	assert_eq(a[0], Vector2(4, 0))
	assert_eq(a[1], Vector2(1, 0))
	var b: Array[Vector2] = PilePlan.route_at(r, 12.0)
	assert_eq(b[0], Vector2(10, 2))
	assert_eq(b[1], Vector2(0, 1))
	assert_eq(PilePlan.route_at(r, 99.0)[0], Vector2(10, 5), "am Ende bleibt er stehen")


func test_rot_limits_from_front_log() -> void:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	var buf: Array = []
	for i: int in FrontLog.MAX_ENTRIES:
		buf.append([i * FrontLog.INTERVAL_TICKS, float(i) * 100.0])
	var now: int = (FrontLog.MAX_ENTRIES - 1) * FrontLog.INTERVAL_TICKS
	var lim: PackedFloat64Array = PilePlan.rot_rank_limits(buf, f, now)
	assert_gt(lim[0], lim[1], "morsch beginnt später als zerfällt")
	assert_gt(lim[1], lim[2])
	# 240 s = 16 Einträge zurück = Rang 100 · (63 − 16).
	assert_almost_eq(lim[0], 4700.0, 1e-6)
	assert_eq(PilePlan.rot_rank_limits([], f, 1000)[0], -1.0, "leere Zeitleiste: alles frisch")
	# Älter als der Puffer: der erste Rang des Puffers.
	assert_eq(PilePlan.rank_at_age(buf, 1.0e6, now), 0.0)

extends GutTest
## Abstand zwischen den Einheiten der Belegschaft (Playtest-Runde 2, Paket Q, Teil 4: H12):
## [CrewSpacing] – Grundrisse, freie Standplätze, Trennen, Kolonne, Lkw-Abstand.

const K := CrewPlan.Kind


func _bodies_overlap(list: Array[CrewSpacing.Body], shift: PackedVector2Array) -> float:
	var worst: float = -INF
	for i: int in list.size():
		var a: PackedVector3Array = CrewSpacing.footprint(
			list[i].kind, list[i].pos + shift[i], list[i].heading
		)
		for j: int in range(i + 1, list.size()):
			var b: PackedVector3Array = CrewSpacing.footprint(
				list[j].kind, list[j].pos + shift[j], list[j].heading
			)
			worst = maxf(worst, CrewSpacing.overlap(a, b, 0.0))
	return worst


func test_footprints_follow_heading_and_forwarder_sits_left_behind() -> void:
	var fp: PackedVector3Array = CrewSpacing.footprint(K.HARVESTER, Vector2.ZERO, 0.0)
	assert_eq(fp.size(), 6, "Harvester mit Rückezug")
	# Kurs 0 = Blick nach −Z: der vorderste Kreis liegt bei z < 0, der Rückezug links hinten.
	assert_lt(fp[0].y, -3.0, "Fällkopf vorn")
	assert_lt(fp[4].x, -4.0, "Rückezug links")
	assert_gt(fp[4].y, 7.0, "Rückezug hinten")
	var turned: PackedVector3Array = CrewSpacing.footprint(K.HARVESTER, Vector2(10, 0), PI * 0.5)
	# Blick nach −X: vorn liegt bei x < 10.
	assert_lt(turned[0].x, 10.0 - 3.0)
	assert_eq(CrewSpacing.footprint(K.CHAIN, Vector2.ZERO, 0.0).size(), 4, "Paar: zwei Bulldozer")
	assert_gt(CrewSpacing.reach(K.CHAIN), 6.0, "Paar ist breit")
	assert_eq(CrewSpacing.footprint(K.LABORER, Vector2(1, 2), 0.0).size(), 1)
	assert_gt(CrewSpacing.reach(K.HARVESTER), 12.0, "Rückezug zählt zur Reichweite")


func test_stand_fits_only_when_whole_footprint_is_clear() -> void:
	var tree: Vector2 = Vector2.ZERO
	var stand: Vector2 = Vector2(0, 5.5)
	assert_true(CrewSpacing.fits(K.HARVESTER, stand, tree, PackedVector3Array()))
	# Ein Bulldozer steht dort, wo der Rückezug hinkäme (links hinten), nicht am Standplatz selbst.
	var fw: PackedVector3Array = CrewSpacing.footprint(K.HARVESTER, stand, 0.0)
	var dozer: PackedVector3Array = CrewSpacing.footprint(
		K.BULLDOZER, Vector2(fw[4].x, fw[4].y), 0.0
	)
	assert_gt(Vector2(dozer[0].x, dozer[0].y).distance_to(stand), 6.0, "weit vom Standplatz")
	assert_false(CrewSpacing.fits(K.HARVESTER, stand, tree, dozer), "Rückezug träfe den Bulldozer")
	# Fahrspur der Lkw quer über den Standplatz.
	var lane: PackedVector2Array = [Vector2(-50, 6), Vector2(50, 6)]
	assert_false(CrewSpacing.fits(K.BULLDOZER, Vector2(0, 3.4), tree, PackedVector3Array(), lane))
	assert_true(
		CrewSpacing.fits(K.LABORER, Vector2(0, -1.2), tree, PackedVector3Array(), lane),
		"weit genug neben der Spur"
	)


func test_stand_point_skips_places_where_the_footprint_hits_others() -> void:
	var cleared: Callable = func(p: Vector2) -> bool: return p.y > 0.5
	var tree: Vector2 = Vector2.ZERO
	var occ: PackedVector3Array = CrewSpacing.footprint(K.BULLDOZER, Vector2(-3.0, 9.0), 0.0)
	var fits: Callable = func(c: Vector2) -> bool:
		return CrewSpacing.fits(K.HARVESTER, c, tree, occ)
	var s: Vector2 = CrewRoute.stand_point(tree, 5.5, Vector2(-20, 8), cleared, occ, 0.0, fits)
	assert_ne(s.x, INF, "es gibt einen Platz")
	var mine: PackedVector3Array = CrewSpacing.footprint(
		K.HARVESTER, s, CrewSpacing.heading_to(s, tree)
	)
	assert_lt(CrewSpacing.overlap(mine, occ), 0.0, "kein Kreis berührt den Bulldozer")


func test_separate_pulls_a_clump_apart_and_keeps_fixed_units() -> void:
	# Knäuel wie an der P9-Front: Maschinen und Figuren fast übereinander.
	var list: Array[CrewSpacing.Body] = []
	var kinds: Array[CrewPlan.Kind] = [
		K.HARVESTER, K.BULLDOZER, K.CHAIN, K.BULLDOZER, K.HARVESTER, K.LABORER, K.BEAVER, K.CHAIN
	]
	for i: int in kinds.size():
		var p: Vector2 = Vector2(float(i % 3) * 1.5, floorf(float(i) / 3.0) * 1.2)
		list.append(CrewSpacing.Body.new(kinds[i], p, float(i) * 0.4, i == 0, i))
	var none: PackedVector2Array = PackedVector2Array()
	none.resize(list.size())
	none.fill(Vector2.ZERO)
	assert_gt(_bodies_overlap(list, none), 3.0, "vorher ein Knäuel")
	var shift: PackedVector2Array = CrewSpacing.separate(list, 60)
	assert_eq(shift[0], Vector2.ZERO, "die arbeitende Maschine bleibt stehen")
	assert_lt(_bodies_overlap(list, shift), 0.05, "kein Grundriss steckt mehr in einem anderen")
	assert_eq(CrewSpacing.separate(list, 60), shift, "deterministisch")


func test_separate_pushes_people_out_of_tracks_and_respects_passable() -> void:
	var dozer: CrewSpacing.Body = CrewSpacing.Body.new(K.BULLDOZER, Vector2.ZERO, 0.0, true, 0)
	var man: CrewSpacing.Body = CrewSpacing.Body.new(K.CARRIER, Vector2(0.6, 1.0), 0.0, false, 5)
	var list: Array[CrewSpacing.Body] = [dozer, man]
	var shift: PackedVector2Array = CrewSpacing.separate(list, 10)
	var man_fp: PackedVector3Array = CrewSpacing.footprint(K.CARRIER, man.pos + shift[1], 0.0)
	var dozer_fp: PackedVector3Array = CrewSpacing.footprint(K.BULLDOZER, Vector2.ZERO, 0.0)
	assert_lt(CrewSpacing.overlap(man_fp, dozer_fp), 0.01, "Figur steht nicht in der Kette")
	# Wald rechts: dorthin wird nicht geschoben.
	var forest: Callable = func(p: Vector2) -> bool: return p.x < 0.9
	var blocked: PackedVector2Array = CrewSpacing.separate(list, 10, forest)
	assert_eq(blocked[1], Vector2.ZERO, "nicht in den Wald schieben")


func test_column_brakes_behind_a_unit_with_right_of_way() -> void:
	var lead: CrewSpacing.Body = CrewSpacing.Body.new(K.HARVESTER, Vector2(0, -12), 0.0, false, 1)
	var me: CrewSpacing.Body = CrewSpacing.Body.new(K.BULLDOZER, Vector2.ZERO, 0.0, false, 2)
	var others: Array[CrewSpacing.Body] = [lead, me]
	var dir: Vector2 = CrewSpacing.forward(0.0)
	assert_lt(CrewSpacing.yield_scale(me, dir, others), 0.5, "Vordermann zu nah: bremsen")
	lead.pos = Vector2(0, -40)
	assert_eq(CrewSpacing.yield_scale(me, dir, others), 1.0, "Abstand groß: volle Fahrt")
	lead.pos = Vector2(0, -6)
	assert_eq(CrewSpacing.yield_scale(me, dir, others), 0.0, "direkt davor: stehen")
	# Wer Vorrang hat, fährt weiter (sonst stünden beide).
	assert_eq(CrewSpacing.yield_scale(lead, -dir, others), 1.0)
	# Seitlich vorbei: kein Bremsen.
	lead.pos = Vector2(12, -6)
	assert_eq(CrewSpacing.yield_scale(me, dir, others), 1.0)


func test_column_measures_the_front_not_the_forwarder() -> void:
	# Der Harvester reicht 5,75 m nach vorn; der Rückezug links hinten zählt nicht als Front.
	assert_almost_eq(CrewSpacing.front_reach(K.HARVESTER), 5.75, 0.01)
	assert_almost_eq(CrewSpacing.front_reach(K.LABORER), CrewSpacing.HUMAN_RADIUS, 0.001)
	var me: CrewSpacing.Body = CrewSpacing.Body.new(K.HARVESTER, Vector2.ZERO, 0.0, false, 1)
	var worker: CrewSpacing.Body = CrewSpacing.Body.new(K.LABORER, Vector2(0, -12), 0.0, true, 0)
	var others: Array[CrewSpacing.Body] = [me, worker]
	var dir: Vector2 = CrewSpacing.forward(0.0)
	assert_gt(CrewSpacing.yield_scale(me, dir, others), 0.0, "feste Einheit 12 m voraus: weiter")
	worker.pos = Vector2(0, -15)
	assert_gt(CrewSpacing.yield_scale(me, dir, others), 0.8, "15 m voraus: kaum bremsen")


func test_column_lets_a_unit_reach_a_stand_that_fits() -> void:
	# Bulldozer 1 m vor seinem Standplatz; dahinter steht eine feste Einheit mit GAP Luft.
	var stand: Vector2 = Vector2(0, -1)
	var tree: Vector2 = Vector2(0, -20)
	var front: float = CrewSpacing.front_reach(K.BULLDOZER)
	var block_at: Vector2 = Vector2(0, stand.y - front - CrewSpacing.HUMAN_RADIUS - 0.65)
	var occ: PackedVector3Array = CrewSpacing.footprint(K.LABORER, block_at, 0.0)
	assert_true(CrewSpacing.fits(K.BULLDOZER, stand, tree, occ), "Standplatz ist regulär")
	var me: CrewSpacing.Body = CrewSpacing.Body.new(K.BULLDOZER, Vector2.ZERO, 0.0, false, 2)
	var blocker: CrewSpacing.Body = CrewSpacing.Body.new(K.LABORER, block_at, 0.0, true, 0)
	var others: Array[CrewSpacing.Body] = [me, blocker]
	var dir: Vector2 = CrewSpacing.forward(0.0)
	assert_eq(CrewSpacing.yield_scale(me, dir, others), 0.0, "ohne Ziel: stehen")
	assert_gt(CrewSpacing.yield_scale(me, dir, others, 1.0), 0.0, "mit Ziel: Standplatz erreichen")
	# Liegt der Block vor dem Ziel, bremst er weiter.
	assert_eq(CrewSpacing.yield_scale(me, dir, others, 10.0), 0.0, "Block vor dem Ziel: stehen")


func test_trucks_keep_distance_and_never_meet_at_the_turning_points() -> void:
	assert_eq(CrewSpacing.road_capacity(300.0, 12), 12)
	assert_eq(CrewSpacing.road_capacity(100.0, 12), 7, "kurze Strecke: weniger Lkw")
	assert_eq(CrewSpacing.road_capacity(5.0, 3), 1)
	assert_eq(CrewSpacing.road_capacity(500.0, 0), 0)
	var route: PackedVector2Array = [Vector2.ZERO, Vector2(0, -150), Vector2(80, -260)]
	var total: float = CrewRoute.route_length(route)
	var n: int = CrewSpacing.road_capacity(total, 12)
	var period: float = 2.0 * total / CrewPlan.TRUCK_SPEED
	var t: float = 0.0
	while t < period:
		var poses: Array[Vector3] = []
		for i: int in n:
			poses.append(CrewPlan.route_pose(route, t, CrewSpacing.road_phase(i, n), true))
		for i: int in n:
			var a: PackedVector3Array = CrewSpacing.footprint(
				K.TRUCK, Vector2(poses[i].x, poses[i].y), poses[i].z
			)
			for j: int in range(i + 1, n):
				var b: PackedVector3Array = CrewSpacing.footprint(
					K.TRUCK, Vector2(poses[j].x, poses[j].y), poses[j].z
				)
				assert_lt(
					CrewSpacing.overlap(a, b, 0.0), 0.0, "Lkw %d und %d bei t=%.1f" % [i, j, t]
				)
		t += 0.5

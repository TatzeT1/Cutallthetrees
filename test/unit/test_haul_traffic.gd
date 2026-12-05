extends GutTest
## Verkehrsregeln der Rückezüge (Kette 4, F2): Korridor, Vorrang, Buchten.

const NONE: Array[Dictionary] = []


func _veh(idx: int, pos: Vector2, dir: Vector2) -> Dictionary:
	return {"index": idx, "pos": pos, "dir": dir}


func test_ahead_corridor() -> void:
	var d: Vector2 = Vector2(1.0, 0.0)
	assert_true(HaulTraffic.ahead(Vector2.ZERO, d, Vector2(5.0, 1.0), 9.0, 2.8))
	assert_false(HaulTraffic.ahead(Vector2.ZERO, d, Vector2(-5.0, 0.0), 9.0, 2.8), "hinten")
	assert_false(HaulTraffic.ahead(Vector2.ZERO, d, Vector2(12.0, 0.0), 9.0, 2.8), "zu weit")
	assert_false(HaulTraffic.ahead(Vector2.ZERO, d, Vector2(5.0, 4.0), 9.0, 2.8), "seitlich")
	assert_false(HaulTraffic.ahead(Vector2.ZERO, Vector2.ZERO, Vector2(1.0, 0.0), 9.0, 2.8))


func test_follower_waits_for_leader_in_same_direction() -> void:
	var d: Vector2 = Vector2(0.0, 1.0)
	var leader: Array[Dictionary] = [_veh(1, Vector2(0.0, 6.0), d)]
	assert_true(HaulTraffic.blocked(5, Vector2.ZERO, d, leader, PackedVector2Array()))
	# Der Vordermann steht nicht im Korridor des Hintermanns.
	var tail: Array[Dictionary] = [_veh(5, Vector2.ZERO, d)]
	assert_false(HaulTraffic.blocked(1, Vector2(0.0, 6.0), d, tail, PackedVector2Array()))


func test_oncoming_vehicles_in_own_lanes_do_not_block() -> void:
	var d: Vector2 = Vector2(1.0, 0.0)
	var lane: Vector2 = HaulTraffic.right_of(d) * HaulTraffic.LANE_M
	var other_lane: Vector2 = HaulTraffic.right_of(-d) * HaulTraffic.LANE_M
	var others: Array[Dictionary] = [_veh(0, Vector2(6.0, 0.0) + other_lane, -d)]
	assert_false(HaulTraffic.blocked(3, lane, d, others, PackedVector2Array()))


func test_head_on_without_lanes_only_one_yields() -> void:
	var east: Vector2 = Vector2(1.0, 0.0)
	var west: Vector2 = Vector2(-1.0, 0.0)
	var vs_one: Array[Dictionary] = [_veh(1, Vector2(5.0, 0.0), west)]
	var vs_two: Array[Dictionary] = [_veh(2, Vector2.ZERO, east)]
	var two_waits: bool = HaulTraffic.blocked(2, Vector2.ZERO, east, vs_one, PackedVector2Array())
	var one_waits: bool = HaulTraffic.blocked(
		1, Vector2(5.0, 0.0), west, vs_two, PackedVector2Array()
	)
	assert_true(two_waits)
	assert_false(one_waits, "kein gegenseitiges Warten")


func test_person_ahead_blocks_but_person_beside_the_lane_does_not() -> void:
	var d: Vector2 = Vector2(1.0, 0.0)
	var on_path: PackedVector2Array = PackedVector2Array([Vector2(4.0, 0.5)])
	assert_true(HaulTraffic.blocked(0, Vector2.ZERO, d, NONE, on_path))
	# Fahrspur 2,4 m rechts der Wegmitte: ein Träger auf der Wegmitte steht außerhalb.
	var lane: Vector2 = HaulTraffic.right_of(d) * HaulTraffic.LANE_M
	assert_false(HaulTraffic.blocked(0, lane, d, NONE, on_path))


func test_lane_fades_out_near_the_pile() -> void:
	assert_eq(HaulTraffic.lane_factor(0.0), 0.0)
	assert_eq(HaulTraffic.lane_factor(HaulTraffic.LANE_FADE_M * 3.0), 1.0)
	assert_almost_eq(HaulTraffic.lane_factor(HaulTraffic.LANE_FADE_M * 0.5), 0.5, 1e-6)


func test_bays_do_not_overlap_and_surround_the_buyer() -> void:
	var c: Vector2 = Vector2(6.0, -3.5)
	var out: Vector2 = Vector2(-0.8, 0.6)
	var bays: PackedVector2Array = HaulTraffic.bay_points(c, out)
	assert_eq(bays.size(), HaulTraffic.BAY_COUNT)
	for i: int in bays.size():
		assert_almost_eq(bays[i].distance_to(c), HaulTraffic.BAY_RADIUS_M, 1e-4)
		for j: int in range(i + 1, bays.size()):
			assert_gt(bays[i].distance_to(bays[j]), 8.0, "Forwarder (7 m) überlappen nicht")
	assert_gt((bays[0] - c).dot(out), 8.0, "Bucht 0 liegt in Richtung out_dir")


func test_nearest_free_bay_skips_taken() -> void:
	var bays: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(10.0, 0.0), Vector2(20.0, 0.0)]
	)
	var owners: PackedInt32Array = PackedInt32Array([-1, -1, -1])
	assert_eq(HaulTraffic.nearest_free_bay(bays, owners, Vector2(1.0, 0.0)), 0)
	owners[0] = 4
	assert_eq(HaulTraffic.nearest_free_bay(bays, owners, Vector2(1.0, 0.0)), 1)
	owners[1] = 2
	owners[2] = 3
	assert_eq(HaulTraffic.nearest_free_bay(bays, owners, Vector2(1.0, 0.0)), -1)


func test_free_bay_points_move_outward_past_blocked_ground() -> void:
	var c: Vector2 = Vector2(50.0, -20.0)
	var out: Vector2 = Vector2(1.0, 0.0)
	var plain: PackedVector2Array = HaulTraffic.free_bay_points(c, out, Callable())
	assert_eq(plain, HaulTraffic.bay_points(c, out), "ohne Abfrage wie bisher")
	# Alles bis 12 m um die Mitte ist belegt: keine Bucht liegt darin.
	var free: Callable = func(p: Vector2) -> bool: return p.distance_to(c) > 12.0
	var moved: PackedVector2Array = HaulTraffic.free_bay_points(c, out, free)
	for p: Vector2 in moved:
		assert_gt(p.distance_to(c), 12.0)
		assert_lte(p.distance_to(c), HaulTraffic.BAY_MAX_RADIUS_M)
	var none: Callable = func(_p: Vector2) -> bool: return false
	assert_eq(HaulTraffic.free_bay_points(c, out, none), HaulTraffic.bay_points(c, out))


func test_nearest_free_bay_facing_uses_only_the_approach_side() -> void:
	var c: Vector2 = Vector2(10.0, 5.0)
	# Bucht 0 liegt im Osten (Rückseite), 1 und 2 im Westen.
	var bays: PackedVector2Array = HaulTraffic.bay_points(c, Vector2(1.0, 0.0))
	var from: Vector2 = c + Vector2(-30.0, 0.0)
	var owners: PackedInt32Array = PackedInt32Array([-1, -1, -1])
	var k: int = HaulTraffic.nearest_free_bay_facing(bays, owners, from, c)
	assert_ne(k, 0, "nicht die Bucht hinter dem Werk")
	assert_gt((bays[k] - c).dot(from - c), 0.0)
	owners[k] = 7
	var k2: int = HaulTraffic.nearest_free_bay_facing(bays, owners, from, c)
	assert_true(k2 > 0 and k2 != k, "die zweite Bucht der Anfahrtsseite")
	owners[k2] = 8
	assert_eq(HaulTraffic.nearest_free_bay_facing(bays, owners, from, c), -1, "hinten bleibt tabu")


func test_r5_person_beside_the_lane_does_not_stop_the_forwarder() -> void:
	var pos: Vector2 = Vector2(0.0, 0.0)
	var dir: Vector2 = Vector2(1.0, 0.0)
	var side: Vector2 = HaulTraffic.right_of(dir) * HaulTraffic.LANE_M
	var none: Array[Dictionary] = []
	assert_false(
		HaulTraffic.blocked(0, pos, dir, none, PackedVector2Array([pos - side])),
		"Träger in der Wegmitte neben der Fahrspur (2,4 m) hält ihn nicht an"
	)
	assert_true(
		HaulTraffic.blocked(
			0, pos, dir, none, PackedVector2Array([pos + HaulTraffic.right_of(dir) * 1.2])
		),
		"Mensch in der Spur (1,2 m seitlich) hält ihn an"
	)
	assert_true(
		HaulTraffic.blocked(0, pos, dir, none, PackedVector2Array([Vector2(4.0, 0.0)])),
		"Mensch voraus hält ihn an"
	)

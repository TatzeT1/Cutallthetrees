extends GutTest
## Darstellungs-Logik des Werks (M5.7 Teil 3, [FactoryVisual]): Lage im Weltraster, Lose auf
## den Bändern (zustandslos, gestaut), Los-Rang, Stau-Erkennung im Fluss-Rechner, Reststoff,
## Rampen-Lkw, Zaun, Kollision und die Ziele der Holz-Lkw ([CrewPlan.truck_route]).

const EPS: float = 1e-6

var defs: Defs
var f: DefsFactory.FactoryDef


func before_all() -> void:
	defs = Defs.load_file()
	f = defs.factory


func _ctx() -> FactoryFlow.Context:
	var c: FactoryFlow.Context = FactoryFlow.Context.new()
	c.level = 9
	c.belt = 60.0
	c.ignore_power = true
	return c


func _put(l: FactoryLayout, type: String, x: int, y: int, rot: int = 0) -> void:
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make(type, x, y, rot)
	assert_eq(l.can_place(f, e, 9, 64), "", "%s bei (%d, %d)" % [type, x, y])
	l.add(e)


## Annahme (0, 0) -> 3 Bänder -> Säge (0, 5) -> Band -> [Rampe (0, 8)].
func _line(with_dock: bool) -> FactoryLayout:
	var l: FactoryLayout = FactoryLayout.new()
	_put(l, "intake", 0, 0)
	for y: int in range(2, 5):
		_put(l, "belt", 0, y)
	_put(l, "sawmill", 0, 5)
	_put(l, "belt", 0, 7)
	if with_dock:
		_put(l, "dock", 0, 8)
	return l


func _index(l: FactoryLayout, type: String, y: int) -> int:
	for i: int in l.entities.size():
		if l.entities[i].type == type and l.entities[i].y == y:
			return i
	return -1


# --- Lage --------------------------------------------------------------------------------------


func test_grid_to_world_and_back() -> void:
	var w: Vector2 = FactoryVisual.to_world(10.0, 20.0)
	assert_eq(w, Vector2(FactoryVisual.SITE_ORIGIN.x + 10.0, FactoryVisual.SITE_ORIGIN.y - 20.0))
	assert_eq(FactoryVisual.to_grid(w), Vector2(10.0, 20.0))


func test_site_lies_east_of_base_and_clear_of_pads() -> void:
	# Vermessung (tools/factory_site.gd): östlich von Flugfeld und Lager, nicht in der Siedlung.
	var max_area: int = 0
	for ph: DefsFactory.PhaseDef in f.phases:
		max_area = maxi(max_area, ph.area)
	assert_lte(float(max_area) * FactoryVisual.CELL_M, FactoryVisual.SITE_MAX_EDGE_M)
	var r: Rect2 = FactoryVisual.site_rect(max_area)
	assert_gt(r.position.x, Fleet.BASE_RUNWAY.x + Fleet.RUNWAY_HALF_WIDTH, "östlich des Flugfelds")
	for x: float in [r.position.x, r.end.x]:
		for z: float in [r.position.y, r.end.y, r.get_center().y]:
			assert_false(Fleet.on_base_pad(x, z, 2.0), "kein Parkplatz/Flugfeld")
			assert_false(Terrain.in_settlement(x, z, 2.0), "nicht in der Siedlung")
			assert_true(FactoryVisual.in_site(x, z, 0.1))
	assert_false(FactoryVisual.in_site(0.0, 0.0), "Basislager liegt außerhalb")


func test_site_is_inside_operating_ground() -> void:
	# Das größte Gelände liegt im Betriebsgelände (Rang < regrow_keep_trees, wächst nie nach;
	# seit M5.13 36.000 statt 12.000: das Bauland der Karte reicht bis 300 m vom Lager).
	var conc: Concession = Concession.from_defs(defs)
	var pattern: ClearingPattern = ClearingPattern.shared(
		ForestRenderer.LAYOUT_SEED, conc.pattern_target()
	)
	var start: float = ClearingPattern.DENSITY * PI * ForestCells.CLEARING_RADIUS ** 2
	var r: Rect2 = FactoryVisual.site_rect(72)
	var worst: float = 0.0
	for ix: int in 13:
		for iz: int in 13:
			var p: Vector2 = r.position + r.size * Vector2(ix / 12.0, iz / 12.0)
			worst = maxf(worst, pattern.rank(p) - start)
	assert_lt(worst, conc.keep, "Werksgelände im Betriebsgelände (Rang %.0f)" % worst)


func test_pose_rotates_footprint() -> void:
	var m: DefsFactory.PartDef = f.part("debarker")
	var e0: FactoryLayout.Entity = FactoryLayout.Entity.make("debarker", 3, 4, 0)
	var e1: FactoryLayout.Entity = FactoryLayout.Entity.make("debarker", 3, 4, 1)
	var p0: FactoryVisual.Pose = FactoryVisual.pose(m, e0)
	var p1: FactoryVisual.Pose = FactoryVisual.pose(m, e1)
	assert_eq(p0.at, FactoryVisual.to_world(7.0, 10.0), "1 × 2 Felder: Mitte bei (7, 10) m")
	assert_eq(p0.half, Vector2(1.0, 2.0))
	assert_eq(p1.half, Vector2(2.0, 1.0), "gedreht liegt der Entrinder quer")
	assert_almost_eq(p1.yaw, PI * 0.5, EPS)


# --- Lose --------------------------------------------------------------------------------------


func test_lot_rank_follows_statistics_factor() -> void:
	assert_eq(FactoryVisual.lot_rank(1.0), 1)
	assert_eq(FactoryVisual.lot_rank(9.99), 1)
	assert_eq(FactoryVisual.lot_rank(10.0), 2)
	assert_eq(FactoryVisual.lot_rank(999.0), 3)
	assert_eq(FactoryVisual.lot_rank(75858.0), 4)
	assert_eq(FactoryVisual.lot_rank(3.0e6), 5)
	assert_eq(FactoryVisual.lot_model(f, "log", 3), "goods/lot_rank3")
	assert_eq(FactoryVisual.lot_model(f, "planks", 3), "goods/good_planks")
	assert_eq(FactoryVisual.lot_model(f, "diesel", 1), "", "Diesel fährt nicht auf Bändern")


func test_lot_offset_is_stateless_and_seamless() -> void:
	# Gleiche Zeit, gleiches Tempo: am Ende eines Bandes steht das Los, das am Anfang des nächsten
	# erscheint (fract springt von 1 auf 0).
	var a: float = FactoryVisual.lot_offset(3.7, 1.5, 2.0, 0, 2, false)
	var b: float = FactoryVisual.lot_offset(3.7, 1.5, 2.0, 0, 2, false)
	assert_eq(a, b, "zustandslos")
	assert_between(a, 0.0, 1.0)
	var later: float = FactoryVisual.lot_offset(3.7 + 2.0 / 1.5, 1.5, 2.0, 0, 2, false)
	assert_almost_eq(later, a, 1e-9, "nach einer Bandlänge wieder dieselbe Lage")
	assert_almost_eq(
		FactoryVisual.lot_offset(9.0, 1.5, 2.0, 1, 2, true), 0.75, EPS, "gestaut steht"
	)


func test_lot_count_by_load_and_jam() -> void:
	assert_eq(FactoryVisual.lot_count(0.0, 60.0, 2, false), 0)
	assert_eq(FactoryVisual.lot_count(1.0, 60.0, 2, false), 1, "ab dem ersten Stamm einer")
	assert_eq(FactoryVisual.lot_count(60.0, 60.0, 2, false), 2)
	assert_eq(FactoryVisual.lot_count(0.0, 60.0, 2, true), 2, "gestaut alle Plätze")
	assert_eq(FactoryVisual.slots_per_cell(0.6), 3)
	assert_eq(FactoryVisual.slots_per_cell(6.0), 1, "große Lose: einer je Feld")


func test_belt_speed_grows_with_norm() -> void:
	assert_almost_eq(FactoryVisual.belt_speed(30.0), 1.0, EPS)
	assert_almost_eq(FactoryVisual.belt_speed(60.0), 1.5, EPS)
	assert_gt(FactoryVisual.belt_speed(480.0), FactoryVisual.belt_speed(120.0))
	assert_eq(FactoryVisual.belt_speed(0.0), 0.0)


func test_curve_path_bends_from_side_to_front() -> void:
	var m: DefsFactory.PartDef = f.part("belt")
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make("belt", 0, 0, 0, "l")
	var path: PackedVector2Array = FactoryVisual.belt_path(m, e)
	assert_eq(path.size(), 3)
	assert_eq(path[0], Vector2(0.0, 1.0), "Kurve l: Eingang links")
	assert_eq(path[2], Vector2(1.0, 2.0), "Ausgang vorn")
	assert_eq(path[1], Vector2(1.0, 1.0), "über die Mitte")
	assert_almost_eq(FactoryVisual.path_length(path), PI * 0.5, 0.05, "Viertelkreis ≈ π/2 m")
	assert_eq(FactoryVisual.belt_model(m, e), "factory/belt_curve")


func test_lots_on_running_line_move_and_respect_cap() -> void:
	var l: FactoryLayout = _line(true)
	var r: FactoryFlow.Result = FactoryFlow.solve(f, l, _ctx())
	var eye: Vector2 = FactoryVisual.to_world(1.0, 8.0)
	var a: Array[FactoryVisual.Lot] = FactoryVisual.lots(f, l, r, 60.0, 1.0, 0.0, eye)
	var b: Array[FactoryVisual.Lot] = FactoryVisual.lots(f, l, r, 60.0, 1.0, 0.4, eye)
	assert_gt(a.size(), 0, "Lose auf den Bändern")
	assert_eq(a.size(), b.size())
	assert_ne(a[0].at, b[0].at, "Lose fahren")
	var goods: Dictionary[String, bool] = {}
	for lot: FactoryVisual.Lot in a:
		goods[lot.good] = true
		assert_eq(lot.level, 0, "läuft: nichts gestapelt")
	assert_true(goods.has("goods/lot_rank1"), "Stämme als Los-Rang 1")
	assert_true(goods.has("goods/good_planks"), "Bretter hinter der Säge")
	var few: Array[FactoryVisual.Lot] = FactoryVisual.lots(f, l, r, 60.0, 1.0, 0.0, eye, 80.0, 3)
	assert_eq(few.size(), 3, "Obergrenze")
	var far: Array[FactoryVisual.Lot] = FactoryVisual.lots(
		f, l, r, 60.0, 1.0, 0.0, eye + Vector2(500.0, 0.0)
	)
	assert_eq(far.size(), 0, "nur im Umkreis")


# --- Stau, Status, Reststoff -------------------------------------------------------------------


func test_jam_without_dock_marks_whole_chain_and_blocks_saw() -> void:
	var l: FactoryLayout = _line(false)
	var r: FactoryFlow.Result = FactoryFlow.solve(f, l, _ctx())
	for y: int in range(2, 5):
		assert_eq(r.jam[_index(l, "belt", y)], 1, "Band %d staut" % y)
	assert_eq(r.jam[_index(l, "belt", 7)], 0, "hinter der Säge ist nichts")
	assert_eq(r.status[_index(l, "sawmill", 5)], FactoryFlow.STATUS_OUTPUT_BLOCKED)
	var eye: Vector2 = FactoryVisual.to_world(1.0, 6.0)
	var lots: Array[FactoryVisual.Lot] = FactoryVisual.lots(f, l, r, 60.0, 1.0, 5.0, eye)
	var stacked: int = 0
	for lot: FactoryVisual.Lot in lots:
		stacked += lot.level
	assert_gt(stacked, 0, "gestaut: Lose übereinander")
	var signs: Array[Vector3] = FactoryVisual.bottlenecks(f, l, r, 8)
	assert_gt(signs.size(), 0, "Engpass-Schild")


func test_running_line_has_no_jam() -> void:
	var l: FactoryLayout = _line(true)
	var r: FactoryFlow.Result = FactoryFlow.solve(f, l, _ctx())
	for i: int in l.entities.size():
		assert_eq(r.jam[i], 0)
	assert_eq(r.status[_index(l, "sawmill", 5)], FactoryFlow.STATUS_RUNNING)
	assert_almost_eq(r.in_flow[_index(l, "belt", 7)], 40.0, EPS, "Bretter 40/s")
	assert_eq(r.in_good[_index(l, "belt", 7)], "planks")
	assert_eq(FactoryVisual.bottlenecks(f, l, r, 8).size(), 0)


## Paket Q (N9): Ein Band, vor dessen Ausgang nichts steht, bekommt am Ende einen Prellbock;
## mit Rampe nicht. Lose liegen nie breiter als der Gurt, auch schräg gestaut.
func test_open_belt_end_gets_a_buffer_stop_and_lots_fit_the_belt() -> void:
	var open: Array[Vector3] = FactoryVisual.open_ends(f, _line(false), 8)
	assert_eq(open.size(), 1, "ein offenes Ende hinter der Säge")
	var end: Vector2 = FactoryVisual.to_world(1.0, 16.0)
	assert_almost_eq(Vector2(open[0].x, open[0].y).distance_to(end), 0.0, 0.01, "am Bandende")
	assert_almost_eq(open[0].z, 0.0, 0.001, "Kurs in Laufrichtung (Raster +y = Welt −z)")
	assert_eq(FactoryVisual.open_ends(f, _line(true), 8).size(), 0, "mit Rampe kein Prellbock")
	for dims: Vector2 in [Vector2(1.8, 0.64), Vector2(1.78, 1.2), Vector2(6.1, 2.44)]:
		for twist: float in [0.0, FactoryVisual.JAM_TWIST]:
			var s: float = FactoryVisual.lot_scale(dims.x, dims.y, twist)
			var across: float = (dims.y * cos(twist) + dims.x * sin(twist)) * s
			assert_lte(across, FactoryVisual.LOT_MAX_W + 1e-4, "Los %s quer im Gurt" % dims)
			assert_lte(dims.x * s, FactoryVisual.LOT_MAX_LEN + 1e-4)
	assert_eq(FactoryVisual.lot_scale(0.5, 0.3), 1.0, "kleine Lose bleiben")


func test_side_spill_feeds_residue_pile() -> void:
	var l: FactoryLayout = _line(true)
	var r: FactoryFlow.Result = FactoryFlow.solve(f, l, _ctx())
	var saw: int = _index(l, "sawmill", 5)
	assert_gt(r.side_spill[saw], 0.0, "Späne ohne Abnehmer")
	assert_eq(r.side_good[saw], "chips")
	assert_eq(FactoryVisual.pile_size(r.side_spill[saw]), 3)
	assert_eq(FactoryVisual.pile_size(0.0), 0)
	assert_eq(FactoryVisual.pile_size(1.0), 1)
	assert_eq(FactoryVisual.pile_size(2.0), 2)
	var at: Vector2 = FactoryVisual.pile_at(f.part("sawmill"), l.entities[saw])
	var c: Vector2 = FactoryVisual.pose(f.part("sawmill"), l.entities[saw]).at
	assert_gt(at.x, c.x + 2.0, "Haufen rechts neben der Säge (Nebenausgang)")


func test_anim_speed_and_beacons() -> void:
	assert_eq(FactoryVisual.anim_speed(FactoryFlow.STATUS_RUNNING, 40.0, 40.0, 1.0), 1.0)
	assert_eq(FactoryVisual.anim_speed(FactoryFlow.STATUS_OUTPUT_BLOCKED, 0.0, 40.0, 1.0), 0.0)
	assert_almost_eq(
		FactoryVisual.anim_speed(FactoryFlow.STATUS_THROTTLED, 20.0, 40.0, 0.5), 0.5, EPS
	)
	assert_almost_eq(
		FactoryVisual.anim_speed(FactoryFlow.STATUS_MISSING_INPUT, 20.0, 40.0, 1.0), 0.5, EPS
	)
	assert_ne(
		FactoryVisual.beacon_color(FactoryFlow.STATUS_RUNNING),
		FactoryVisual.beacon_color(FactoryFlow.STATUS_OUTPUT_BLOCKED)
	)
	assert_true(FactoryVisual.has_beacon(f.part("sawmill")))
	assert_true(FactoryVisual.has_beacon(f.part("power_wood")))
	assert_false(FactoryVisual.has_beacon(f.part("belt")))
	assert_true(FactoryVisual.smokes(f.part("power_wood"), FactoryFlow.STATUS_RUNNING, 5.0))
	assert_false(FactoryVisual.smokes(f.part("power_wood"), FactoryFlow.STATUS_RUNNING, 0.0))
	assert_false(FactoryVisual.smokes(f.part("sawmill"), FactoryFlow.STATUS_RUNNING, 40.0))


# --- Lkw, Zaun, Kollision ----------------------------------------------------------------------


func test_dock_truck_cycle_follows_throughput() -> void:
	assert_eq(FactoryVisual.truck_period(0.0), 0.0)
	assert_lt(FactoryVisual.truck_distance(0.0, 0.0, 0), 0.0, "ohne Ware kein Lkw")
	assert_gt(FactoryVisual.truck_period(1.0), FactoryVisual.truck_period(10.0), "mehr Ware, öfter")
	var period: float = FactoryVisual.truck_period(2.0)
	var parked: int = 0
	for k: int in 100:
		var d: float = FactoryVisual.truck_distance(period * k / 100.0, 2.0, 0)
		assert_between(d, 0.0, FactoryVisual.TRUCK_APPROACH_M)
		if d == 0.0:
			parked += 1
	assert_between(parked, 60, 75, "meist an der Rampe")
	var bay: PackedVector2Array = FactoryVisual.dock_bay(
		f.part("dock"), FactoryLayout.Entity.make("dock", 0, 8)
	)
	assert_eq(bay[1], Vector2(0.0, 1.0), "Ladestelle vor der Rampe")


func test_dock_truck_never_reaches_into_parts() -> void:
	var l: FactoryLayout = _line(true)
	var dock: int = _index(l, "dock", 8)
	var lane: Vector2 = FactoryVisual.dock_lane(f, l, dock)
	assert_eq(lane.x, 1.0, "freie Rampe: Lkw parkt")
	assert_almost_eq(lane.y, FactoryVisual.TRUCK_APPROACH_M, EPS, "volle Anfahrt")
	# Heck an der Rampe, nicht in ihr (vorher 3,7 m hinein).
	var e: FactoryLayout.Entity = l.entities[dock]
	var bay: PackedVector2Array = FactoryVisual.dock_bay(f.part("dock"), e)
	var front_face: float = FactoryVisual.to_grid(FactoryVisual.pose(f.part("dock"), e).at).y + 1.0
	var rear: float = bay[0].y - FactoryVisual.TRUCK_HALF_LEN
	assert_almost_eq(rear - front_face, FactoryVisual.TRUCK_GAP, 1e-4, "Heck knapp vor der Rampe")
	# Eine Säge vor der Rampe: kein Lkw (statt durch sie hindurch).
	_put(l, "sawmill", 0, 12)
	assert_eq(FactoryVisual.dock_lane(f, l, dock).x, 0.0, "versperrt: kein Lkw")
	var l2: FactoryLayout = _line(true)
	_put(l2, "sawmill", 0, 22)
	var lane2: Vector2 = FactoryVisual.dock_lane(f, l2, _index(l2, "dock", 8))
	assert_eq(lane2.x, 1.0)
	assert_lt(lane2.y, FactoryVisual.TRUCK_APPROACH_M, "Anfahrt endet vor der Säge")


func test_fence_opens_where_a_truck_lane_crosses() -> void:
	var l: FactoryLayout = _line(true)
	var openings: Array[Rect2] = FactoryVisual.fence_openings(f, l)
	assert_eq(openings.size(), 1)
	# Ein kleines Gelände (10 Felder): die Spur kreuzt den Nordzaun.
	var plain: int = 0
	var opened: int = 0
	for s: Vector4 in FactoryVisual.fence(10):
		plain += 1 if s.w > 0.5 else 0
	for s: Vector4 in FactoryVisual.fence(10, openings):
		opened += 1 if s.w > 0.5 else 0
	assert_gt(opened, plain, "Ladetor im Zaun")


func test_fence_surrounds_site_with_one_gate() -> void:
	var fence: Array[Vector4] = FactoryVisual.fence(40)
	assert_eq(fence.size(), 4 * 20, "80 m Kante, 4-m-Felder")
	var gates: int = 0
	for s: Vector4 in fence:
		if s.w > 0.5:
			gates += 1
			assert_almost_eq(s.x, FactoryVisual.SITE_ORIGIN.x, EPS, "Tor auf der Westseite")
	assert_eq(gates, 1)
	assert_eq(FactoryVisual.fence(0).size(), 0, "ohne Werk kein Zaun")


func test_walls_block_machines_and_fence_but_not_belts_or_gate() -> void:
	var l: FactoryLayout = _line(true)
	var walls: PackedFloat32Array = FactoryVisual.walls(f, l, 40)
	var saw: Vector2 = FactoryVisual.pose(f.part("sawmill"), l.entities[_index(l, "sawmill", 5)]).at
	assert_true(WallBoxes.hits(walls, saw, 0.3), "Säge ist eine Wand")
	var belt: Vector2 = FactoryVisual.pose(f.part("belt"), l.entities[_index(l, "belt", 3)]).at
	assert_false(WallBoxes.hits(walls, belt + Vector2(0.0, 0.0), 0.2), "Bänder sind begehbar")
	var gate: Vector2 = FactoryVisual.gate_point(40) + Vector2(6.0, 0.0)
	assert_false(WallBoxes.hits(walls, gate, 0.4), "durchs Tor")
	var fence_pt: Vector2 = Vector2(FactoryVisual.SITE_ORIGIN.x, FactoryVisual.SITE_ORIGIN.y - 6.0)
	assert_true(WallBoxes.hits(walls, fence_pt, 0.4), "Zaun hält auf")


func test_truck_route_ends_at_intake() -> void:
	var l: FactoryLayout = _line(true)
	var depots: PackedVector2Array = FactoryVisual.intake_points(f, l)
	assert_eq(depots.size(), 1)
	var intake: Vector2 = FactoryVisual.pose(f.part("intake"), l.entities[0]).at
	assert_almost_eq(
		depots[0].distance_to(intake),
		2.0 + FactoryVisual.TRUCK_GAP + FactoryVisual.TRUCK_HALF_LEN,
		1e-4,
		"Lkw-Mitte: Heck knapp hinter der Rückseite"
	)
	var exits: PackedVector2Array = FactoryVisual.intake_exits(f, l)
	assert_eq(exits.size(), 1)
	assert_gt(exits[0].distance_to(intake), depots[0].distance_to(intake) + 10.0, "Ausfahrt")
	var gate: Vector2 = FactoryVisual.gate_point(40)
	var route: PackedVector2Array = CrewPlan.truck_route(0.3, 600.0, depots, gate)
	assert_eq(route.size(), 4)
	assert_eq(route[0], depots[0], "Start an der Annahme")
	assert_eq(route[1], gate, "über das Tor")
	var start: Vector3 = CrewPlan.route_pose(route, 0.0, 0.0, true)
	assert_almost_eq(Vector2(start.x, start.y).distance_to(depots[0]), 0.0, 1e-3, "parkt mittig")
	# Mit Wänden: die Strecke führt um die Maschinen herum durchs Tor.
	var walls: PackedFloat32Array = FactoryVisual.walls(f, l, 40)
	var nav: CrewNav = CrewNav.new(null, null)
	nav.set_walls(walls)
	var ok: Callable = nav.checker(CrewNav.profile_for(CrewPlan.Kind.TRUCK))
	var routed: PackedVector2Array = CrewPlan.truck_route(0.3, 600.0, depots, gate, exits, ok)
	assert_eq(routed[1], exits[0], "erst gerade hinaus")
	var gate_i: int = routed.find(gate)
	assert_gt(gate_i, 1, "durch das Tor")
	for k: int in range(1, gate_i):
		assert_true(
			CrewRoute.line_clear(routed[k], routed[k + 1], ok, 0.3),
			"kein Abschnitt durch Maschinen oder Zaun (%d)" % k
		)
	# Ohne Annahme: wie bisher zwischen Lager und Front (gleich road_pose).
	var plain: PackedVector2Array = CrewPlan.truck_route(0.3, 600.0, PackedVector2Array(), gate)
	for t: float in [0.0, 7.5, 33.0]:
		var a: Vector3 = CrewPlan.route_pose(plain, t, 0.25, true)
		var b: Vector3 = CrewPlan.road_pose(0.3, 600.0, t, 0.25, true)
		assert_almost_eq(Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)), 0.0, 1e-6)
		assert_almost_eq(a.z, b.z, 1e-6)


func test_center_of_layout() -> void:
	var l: FactoryLayout = _line(true)
	var c: Vector2 = FactoryVisual.center_of(f, l, 40)
	assert_almost_eq(c.x, FactoryVisual.SITE_ORIGIN.x + 2.0, EPS)
	assert_almost_eq(c.y, FactoryVisual.SITE_ORIGIN.y - 9.0, EPS)
	var empty: Vector2 = FactoryVisual.center_of(f, FactoryLayout.new(), 40)
	assert_eq(empty, FactoryVisual.site_rect(40).get_center())


# --- Belastungstest und Debug ------------------------------------------------------------------


func test_stress_layout_reaches_limit_and_is_valid() -> void:
	var st: GameState = GameState.new()
	var n: int = DebugTools.factory_stress(defs, st)
	assert_eq(n, f.max_entities, "1.000 Bauteile")
	assert_eq(Factory.sanitize(defs, st), 0.0, "alle gültig, nichts erstattet")
	assert_eq(st.factory.entities.size(), n)
	assert_true(DebugTools.factory_remove(st, "dock"))
	assert_eq(st.factory.entities.size(), n - 1)
	assert_false(DebugTools.factory_remove(st, "no_such_part"))

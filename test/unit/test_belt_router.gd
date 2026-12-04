extends GutTest
## Auto-Pfad für Bänder (Kette 2): [BeltRouter] – gerade, Kurve, U-Bogen, Umwege, kein Weg,
## Länge, Determinismus und Suchbudget.

var fd: DefsFactory3.Factory3Def
var m: FactoryMap
var land: FactoryMap.LandCtx


func before_each() -> void:
	fd = Defs.load_file().factory3
	m = FactoryMap.new(fd)
	land = FactoryMap.LandCtx.flat()


func _route(a: Vector3i, b: Vector3i, d0: int = -1, d1: int = -1) -> BeltRouter.Route:
	return BeltRouter.route(fd, m, land, a, b, d0, d1)


func _turns(cells: Array[Vector2i]) -> int:
	var n: int = 0
	for i: int in range(1, cells.size() - 1):
		if cells[i] - cells[i - 1] != cells[i + 1] - cells[i]:
			n += 1
	return n


func _consecutive(cells: Array[Vector2i]) -> bool:
	for i: int in range(1, cells.size()):
		var d: Vector2i = cells[i] - cells[i - 1]
		if absi(d.x) + absi(d.y) != 1:
			return false
	return true


func test_straight_line() -> void:
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(5, 0, 0))
	assert_true(r.ok, r.reason)
	assert_eq(r.cells.size(), 6)
	assert_eq(_turns(r.cells), 0)


func test_single_corner() -> void:
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(4, 3, 0))
	assert_true(r.ok, r.reason)
	assert_eq(r.cells.size(), 8)
	assert_eq(_turns(r.cells), 1, "kürzester Weg mit einer Kurve")
	assert_true(_consecutive(r.cells))


func test_u_turn_when_the_port_points_away_from_the_target() -> void:
	# Ausgang zeigt nach Süden (Drehung 0 = +y), das Ziel liegt nördlich (kleineres y).
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(0, -6, 0), 0, -1)
	assert_true(r.ok, r.reason)
	assert_eq(r.cells[0], Vector2i(0, 0))
	assert_ne(r.cells[1], Vector2i(0, -1), "keine Umkehr in der ersten Zelle")
	assert_eq(r.cells[r.cells.size() - 1], Vector2i(0, -6))
	assert_true(_consecutive(r.cells))
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, -6, 0), 1, FactoryBuild.CORNER_AUTO, land, 0, -1
	)
	assert_true(plan.ok, plan.reason)
	assert_false(plan.parts.is_empty())


func test_end_direction_is_respected() -> void:
	# Eingang zeigt nach Süden (Band muss in Richtung +y einlaufen): Ziel liegt nördlich davor.
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(4, 0, 0), -1, 1)
	assert_true(r.ok, r.reason)
	# Ausgangsrichtung 1 = −x: das Ende darf nicht von Westen kommen (das wäre 180°).
	var n: int = r.cells.size()
	assert_ne(r.cells[n - 1] - r.cells[n - 2], Vector2i(1, 0))


func test_detour_around_a_two_by_two_machine() -> void:
	assert_gt(m.add(FactoryMap.Part.make("sawmill", 3, -1, 0, 0, "saw")), 0)
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(10, 0, 0))
	assert_true(r.ok, r.reason)
	for c: Vector2i in r.cells:
		assert_null(m.part_at(c.x, c.y, 0), "kein Feld unter der Maschine")
	assert_gt(r.cells.size(), 11, "länger als die Gerade")


func test_detour_around_an_existing_belt() -> void:
	for z: int in range(-2, 3):
		assert_gt(m.add(FactoryMap.Part.make("belt", 3, z, 0, 0)), 0)
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(6, 0, 0))
	assert_true(r.ok, r.reason)
	for c: Vector2i in r.cells:
		assert_null(m.part_at(c.x, c.y, 0))


func test_walled_in_target_has_no_path() -> void:
	for p: Vector2i in [Vector2i(5, 0), Vector2i(7, 0), Vector2i(6, 1), Vector2i(6, -1)]:
		assert_gt(m.add(FactoryMap.Part.make("belt", p.x, p.y, 0, 0)), 0)
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(6, 0, 0))
	assert_false(r.ok)
	assert_eq(r.reason, BeltRouter.NO_PATH)


func test_too_long() -> void:
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(fd.max_belt_path + 5, 0, 0))
	assert_false(r.ok)
	assert_eq(r.reason, BeltRouter.TOO_LONG)


func test_budget_stops_the_search() -> void:
	var r: BeltRouter.Route = BeltRouter.route(
		fd, m, land, Vector3i(0, 0, 0), Vector3i(30, 20, 0), -1, -1, 5
	)
	assert_false(r.ok)
	assert_eq(r.reason, BeltRouter.NO_PATH)


func test_deterministic_regardless_of_part_order() -> void:
	var spots: Array[Vector2i] = [Vector2i(4, 0), Vector2i(4, 1), Vector2i(5, -1), Vector2i(3, 2)]
	var first: Array[Vector2i] = _route_with(spots)
	var rev: Array[Vector2i] = spots.duplicate()
	rev.reverse()
	assert_eq(_route_with(rev), first)
	assert_eq(_route_with(spots), first, "zweimal gleich")


func _route_with(spots: Array[Vector2i]) -> Array[Vector2i]:
	m = FactoryMap.new(fd)
	for p: Vector2i in spots:
		m.add(FactoryMap.Part.make("belt", p.x, p.y, 0, 0))
	return _route(Vector3i(0, 0, 0), Vector3i(8, 0, 0)).cells


func test_blocked_land_is_an_obstacle() -> void:
	land.is_clear = func(cx: int, cz: int) -> bool: return not (cx == 2 and cz >= -3 and cz <= 3)
	var r: BeltRouter.Route = _route(Vector3i(0, 0, 0), Vector3i(4, 0, 0))
	assert_true(r.ok, r.reason)
	for c: Vector2i in r.cells:
		assert_true(land.clear_at(c.x, c.y))

extends GutTest
## Playtest B1: Träger mit Handkarren stehen nicht am Händler herum, wenn es keinen Polter gibt,
## sondern ziehen zur Wartestelle an der Front und kehren zurück, sobald ein Polter da ist.

const DT: float = 0.1
const BUYER: Vector2 = Vector2(6.0, -3.5)

var defs: Defs
var hv: HaulerView


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	hv = HaulerView.new()
	add_child_autofree(hv)
	var view: HandLogView = HandLogView.new()
	add_child_autofree(view)
	view.trader_at = BUYER
	hv.defs = defs
	hv.view = view
	hv._player = Vector2(1.0e5, 1.0e5)
	hv.wait_route = PilePlan.road_route(Vector2(200.0, 8.0), 0.0, 200.0, BUYER)
	hv._resize("carrier", 5)


func _run(seconds: float) -> void:
	for _i: int in int(seconds / DT):
		hv._process(DT)


func test_carriers_without_piles_walk_to_the_front() -> void:
	_run(300.0)
	for u: HaulerView.Unit in hv.units:
		assert_true(u.standby, "Träger %d wartet an der Front" % u.index)
		assert_gt(u.pos.distance_to(BUYER), 100.0, "Träger %d steht nicht am Händler" % u.index)


func test_carriers_without_route_still_idle_at_the_trader() -> void:
	hv.wait_route = PackedVector2Array()
	_run(20.0)
	for u: HaulerView.Unit in hv.units:
		assert_false(u.standby)
		assert_lt(u.pos.distance_to(BUYER), 12.0)


func test_carriers_resume_when_a_pile_appears() -> void:
	_run(300.0)
	var s: PilePlan.Site = PilePlan.Site.new()
	s.id = 1
	s.x = 190.0
	s.z = 8.0
	s.route = PilePlan.road_route(Vector2(s.x, s.z), 0.0, 200.0, BUYER)
	hv._sites.append(s)
	_run(400.0)
	var trips: int = 0
	for u: HaulerView.Unit in hv.units:
		assert_false(u.standby)
		trips += u.trips
	assert_gt(trips, 0, "sie holen wieder Holz")


func test_forwarders_without_piles_drive_to_the_park_spot_without_jumping() -> void:
	hv.wait_route = PilePlan.road_route(Vector2(200.0, 8.0), 0.0, 200.0, BUYER)
	var s: PilePlan.Site = PilePlan.Site.new()
	s.id = 1
	s.x = 120.0
	s.z = 8.0
	s.route = PilePlan.road_route(Vector2(s.x, s.z), 0.0, 120.0, BUYER)
	hv._sites.append(s)
	hv._resize("forwarder", 3)
	_run(120.0)
	hv._sites.clear()
	var last: Dictionary = {}
	var max_jump: float = 0.0
	for _i: int in int(400.0 / DT):
		hv._process(DT)
		for u: HaulerView.Unit in hv.units:
			if u.kind != "forwarder" or u.pos.x == INF:
				continue
			if last.has(u.index):
				max_jump = maxf(max_jump, u.pos.distance_to(last[u.index] as Vector2))
			last[u.index] = u.pos
	assert_lt(max_jump, 5.0, "kein Sprung zum Händler (R2-06)")
	for u: HaulerView.Unit in hv.units:
		if u.kind == "forwarder":
			assert_lt(
				u.pos.distance_to(hv._park_pos(u)),
				0.5,
				"Rückezug %d steht am Sammelplatz" % u.index
			)

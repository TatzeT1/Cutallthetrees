extends GutTest
## Ansicht der Werks-Logistik (M5.11 Teil 1): Händler-Bucht, Pisten, Kai mit Schiff und Kran
## folgen dem Zustand des Kerns.

const SEED: int = ForestState.DEFAULT_SEED

var defs: Defs
var lg: DefsLogistics.LogisticsDef
var view: LogisticsView


func before_all() -> void:
	defs = Defs.load_file()
	lg = defs.factory3.logistics


func before_each() -> void:
	FactoryHarbor.reset_cache()
	view = LogisticsView.new()
	add_child_autofree(view)
	view.setup(Terrain.shared(SEED), lg, SEED, defs.factory3.tick_hz)


func _ship(phase: int, rest: int = 0, loaded: int = 0) -> FactoryHarbor.Ship:
	var s: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
	s.phase = phase
	s.rest = rest
	s.loaded = loaded
	return s


func test_models_have_geometry() -> void:
	for m: ArrayMesh in [
		LogisticsModels.bay(),
		LogisticsModels.quay(5.0),
		LogisticsModels.ship(),
		LogisticsModels.crane_boom(),
		LogisticsModels.crane_hook(true),
		LogisticsModels.crane_cable(),
		LogisticsModels.ship_box(2)
	]:
		assert_eq(m.get_surface_count(), 1)
		assert_gt(m.get_aabb().size.length(), 0.3)
	var hull: AABB = LogisticsModels.ship().get_aabb()
	assert_between(hull.size.x / hull.size.z, 5.0, 6.5, "Frachter: Länge zu Breite etwa 5:1")
	assert_lt(hull.position.y, 0.0, "Rumpf taucht ein")


func test_bay_stands_beside_the_stop_point() -> void:
	var bay: MeshInstance3D = view.bay_node()
	assert_not_null(bay)
	var d: Vector2 = Vector2.from_angle(deg_to_rad(lg.bay_yaw_deg))
	var side: Vector2 = Vector2(-d.y, d.x)
	var center: Vector2 = Vector2(bay.position.x, bay.position.z)
	assert_almost_eq(center.distance_to(lg.bay), 3.4, 1e-3, "Wagenhalt 3,4 m vor der Platte")
	assert_gt((lg.bay - center).dot(side), 3.3, "Wagenseite zeigt zum Halt")


func test_harbor_builds_quay_once_and_hides_without_node() -> void:
	assert_null(view.quay_node())
	assert_eq(view.berth(), Vector3.INF)
	view.set_harbor(true)
	var q: Node3D = view.quay_node()
	assert_not_null(q)
	assert_true(q.visible)
	assert_ne(view.berth(), Vector3.INF)
	view.set_harbor(true)
	assert_eq(view.quay_node(), q, "kein zweiter Kai")
	view.set_harbor(false)
	assert_false(q.visible)


func test_ship_follows_the_core_phases() -> void:
	view.set_harbor(true)
	view.running = false
	var berth: Vector3 = view.berth()
	view.set_ship(_ship(FactoryHarbor.AWAY))
	view.update(0.0)
	assert_false((view.get_node("Ship") as Node3D).visible)
	view.set_ship(_ship(FactoryHarbor.DOCKING, lg.ship_dock_ticks))
	view.update(0.0)
	var ship: Node3D = view.get_node("Ship") as Node3D
	assert_true(ship.visible)
	var far: float = Vector2(ship.position.x, ship.position.z).distance_to(
		Vector2(berth.x, berth.z)
	)
	assert_almost_eq(far, LogisticsView.SAIL_M, 0.01, "beginnt weit draußen")
	view.set_ship(_ship(FactoryHarbor.DOCKING, 1))
	view.update(0.0)
	assert_lt(
		Vector2(ship.position.x, ship.position.z).distance_to(Vector2(berth.x, berth.z)),
		1.5,
		"kurz vor dem Liegeplatz"
	)
	view.set_ship(_ship(FactoryHarbor.LOADING, 0, 100))
	view.update(0.0)
	assert_almost_eq(ship.position.x, berth.x, 0.2)
	assert_almost_eq(ship.position.z, berth.z, 0.2)
	var boxes: int = 0
	for c: Node in ship.get_children():
		var mi: MeshInstance3D = c as MeshInstance3D
		if mi != null and mi.visible and mi.get_index() > 0:
			boxes += 1
	assert_eq(boxes, 3, "100 Teile = drei Container an Bord")
	view.set_ship(_ship(FactoryHarbor.DEPARTING, lg.ship_depart_ticks, 100))
	view.update(0.0)
	assert_almost_eq(ship.position.distance_to(berth), 0.0, 0.2, "legt gerade ab")


func test_roads_rebuild_only_on_change() -> void:
	var line: PackedVector2Array = PackedVector2Array(
		[Vector2(120, 90), Vector2(110, 80), Vector2(40, 30), Vector2(17, 7)]
	)
	view.set_routes([line])
	var roads: Node = view.get_node("Roads")
	assert_not_null(roads)
	view.set_routes([line])
	assert_eq(view.get_node("Roads"), roads, "gleiche Lage: kein Neubau")
	view.set_routes([])
	await get_tree().process_frame
	assert_null(view.get_node_or_null("Roads"))

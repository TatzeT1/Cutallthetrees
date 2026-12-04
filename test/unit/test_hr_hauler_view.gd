extends GutTest
## Intake-HR (W2): Die sichtbaren Abholer folgen der HR-Tafel. Rückezüge mit Ziel „Annahme“
## fahren auf ihrer Spur hin, halten in einer Abladebucht an der Annahme und laden dort ab;
## Träger tragen ihre Stämme dorthin; Köpfe im Lager stehen am Händler. Läuft die Darstellung
## [HaulerView] ohne Szene (Spieler weit weg, keine Figuren).

const DT: float = 0.05
const BUYER: Vector2 = Vector2(6.0, -3.5)
const CX: int = 60
const CZ: int = -38

var defs: Defs
var hv: HaulerView
var state: GameState
var intake_id: int = -1
var intake_at: Vector2 = Vector2.ZERO


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	state = GameState.new_game(defs)
	state.capital = 1.0e4
	state.refinement_level = 1
	var s: GameSession = GameSession.new(defs, state, 3)
	intake_id = FactoryChain.place(s, "intake", CX, CZ)
	assert_gt(intake_id, 0)
	intake_at = state.works.part_center(intake_id)
	state.progress.piles.crews = {"carrier": 6, "forwarder": 6}
	hv = HaulerView.new()
	add_child_autofree(hv)
	var view: HandLogView = HandLogView.new()
	add_child_autofree(view)
	view.trader_at = BUYER
	hv.defs = defs
	hv.view = view
	hv._player = Vector2(1.0e5, 1.0e5)
	for spoke: float in [0.3, 2.2, 4.0]:
		var site: PilePlan.Site = PilePlan.Site.new()
		site.id = hv._sites.size()
		var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
		site.x = dir.x * 120.0
		site.z = dir.y * 120.0
		site.route = PilePlan.road_route(Vector2(site.x, site.z), spoke, 120.0, BUYER)
		hv._sites.append(site)
	hv._resize("forwarder", 6)
	hv._resize("carrier", 6)


func _dests(kind: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for u: HaulerView.Unit in hv.units:
		if u.kind == kind:
			out.append(u.dest)
	return out


func test_default_goes_to_intake_when_there_is_one() -> void:
	hv._sync_dests(state)
	for d: String in _dests("forwarder"):
		assert_eq(d, HrBoard.intake_target(intake_id))
	state.works.map.remove(intake_id)
	hv._sync_dests(state)
	for d2: String in _dests("forwarder"):
		assert_eq(d2, HrBoard.TRADER, "ohne Annahme zum Händler")


func test_assignments_map_to_dests_proportionally() -> void:
	var board: HrBoard = state.progress.hr
	board.set_count("forwarder", HrBoard.TRADER, 3)
	board.set_count("forwarder", HrBoard.STORE, 1)
	board.set_count("carrier", HrBoard.STORE, 6)
	hv._sync_dests(state)
	var fw: PackedStringArray = _dests("forwarder")
	assert_eq(fw.count(HrBoard.TRADER), 3)
	assert_eq(fw.count(HrBoard.STORE), 1)
	assert_eq(fw.count(HrBoard.intake_target(intake_id)), 2)
	for d: String in _dests("carrier"):
		assert_eq(d, HrBoard.STORE)


func test_forwarders_unload_in_bays_at_the_intake() -> void:
	hv._sync_dests(state)
	var key: String = HrBoard.intake_target(intake_id)
	var unloads: int = 0
	var near_unload: float = INF
	var buyer_unloads: int = 0
	for _i: int in 6000:
		hv._process(DT)
		for u: HaulerView.Unit in hv.units:
			if u.kind != "forwarder" or u.pos.x == INF:
				continue
			if u.phase == HaulerView.Phase.UNLOAD:
				unloads += 1
				near_unload = minf(near_unload, u.pos.distance_to(intake_at))
				if u.pos.distance_to(BUYER) < 12.0:
					buyer_unloads += 1
	assert_gt(unloads, 0, "Rückezüge laden ab")
	assert_lt(near_unload, HaulTraffic.BAY_RADIUS_M + 0.5, "in der Bucht an der Annahme")
	assert_eq(buyer_unloads, 0, "nicht am Händler")
	assert_true(hv._bay_points.has(key))


func test_parked_units_stay_at_the_buyer_and_changes_reroute() -> void:
	hv._sync_dests(state)
	for _i: int in 200:
		hv._process(DT)
	state.progress.hr.set_count("forwarder", HrBoard.STORE, 6)
	hv._sync_dests(state)
	for _i: int in 200:
		hv._process(DT)
	for u: HaulerView.Unit in hv.units:
		if u.kind == "forwarder":
			assert_eq(u.dest, HrBoard.STORE)
			assert_lt(u.pos.distance_to(BUYER), 40.0, "geparkt am Händler")
			assert_eq(u.bay, -1, "Bucht frei")
	state.progress.hr.set_count("forwarder", HrBoard.STORE, 0)
	state.progress.hr.set_count("forwarder", HrBoard.TRADER, 6)
	hv._sync_dests(state)
	for _i: int in 6000:
		hv._process(DT)
	var trips: int = 0
	for u2: HaulerView.Unit in hv.units:
		if u2.kind == "forwarder":
			trips += u2.trips
			assert_eq(u2.dest, HrBoard.TRADER)
	assert_gt(trips, 0, "fahren wieder")

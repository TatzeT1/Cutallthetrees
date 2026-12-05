extends GutTest
## Intake-HR (W2): Die sichtbaren Abholer folgen der HR-Tafel. Rückezüge mit Ziel „Annahme“
## fahren auf ihrer Spur hin, halten in einer Abladebucht an der Annahme und laden dort ab;
## Träger tragen ihre Stämme dorthin; Köpfe im Lager stehen am Händler. Läuft die Darstellung
## [HaulerView] ohne Szene (Spieler weit weg, keine Figuren).

const OpenDefs := preload("res://test/helpers/open_defs.gd")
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
	defs = OpenDefs.load_open()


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


func test_parked_units_gather_at_the_front_and_changes_reroute() -> void:
	hv.wait_route = PilePlan.road_route(Vector2(120.0, 8.0), 0.0, 120.0, BUYER)
	hv._sync_dests(state)
	for _i: int in 200:
		hv._process(DT)
	state.progress.hr.set_count("forwarder", HrBoard.STORE, 6)
	hv._sync_dests(state)
	for _i: int in 2400:
		hv._process(DT)
	for u: HaulerView.Unit in hv.units:
		if u.kind == "forwarder":
			assert_eq(u.dest, HrBoard.STORE)
			assert_lt(u.pos.distance_to(hv._park_pos(u)), 1.0, "am Sammelplatz")
			assert_gt(u.pos.distance_to(BUYER), 40.0, "nicht am Händler (R1-06)")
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


# --- Review R1 -------------------------------------------------------------------------------


func test_target_change_finishes_the_loaded_trip_first() -> void:
	hv._sync_dests(state)
	var u: HaulerView.Unit = hv.units[0]
	for _i: int in 50:
		hv._process(DT)
	assert_true(hv.pose_unit(u.kind, u.index, HaulerView.Phase.TO_DEPOT, 0.5))
	var before: Vector2 = u.pos
	var old_dest: String = u.dest
	state.progress.hr.set_count(u.kind, HrBoard.TRADER, 6)
	hv._sync_dests(state)
	assert_eq(u.dest, old_dest, "Fahrt mit Ladung läuft zu Ende")
	assert_eq(u.pending, HrBoard.TRADER)
	hv._process(DT)
	assert_lt(u.pos.distance_to(before), 3.0, "kein Sprung")
	for _i: int in 4000:
		hv._process(DT)
		if u.dest == HrBoard.TRADER:
			break
	assert_eq(u.dest, HrBoard.TRADER, "danach gilt das neue Ziel")
	assert_eq(u.pending, "")


func test_carriers_stop_outside_the_intake() -> void:
	hv._sync_dests(state)
	var rect: Rect2 = state.works.part_rect(intake_id)
	var u: HaulerView.Unit = null
	for c: HaulerView.Unit in hv.units:
		if c.kind == "carrier":
			u = c
	assert_not_null(u)
	assert_eq(u.dest, HrBoard.intake_target(intake_id))
	var site: PilePlan.Site = hv._sites[0]
	var route: PackedVector2Array = hv._route_for(u, site)
	var end: Vector2 = route[route.size() - 1]
	assert_false(rect.has_point(end), "Endpunkt liegt außerhalb der Annahme")
	assert_true(rect.grow(3.5).has_point(end), "dicht an der Außenkante")


func test_bays_use_free_ground_of_the_works_map() -> void:
	hv._sync_dests(state)
	var key: String = HrBoard.intake_target(intake_id)
	for p: Vector2 in hv._bays(key):
		assert_true(hv._ground_free(p), "Bucht auf freiem Boden")
		assert_false(state.works.part_rect(intake_id).has_point(p))


# --- Review R5: kein Sprung beim Zielwechsel ------------------------------------------------


## Größter Schritt (m) pro Bild der Einheit [param u] über [param frames] Bilder.
func _max_step(u: HaulerView.Unit, frames: int) -> float:
	var worst: float = 0.0
	var last: Vector2 = u.pos
	for _i: int in frames:
		hv._process(DT)
		if u.pos.x != INF and last.x != INF:
			worst = maxf(worst, u.pos.distance_to(last))
		last = u.pos
	return worst


func test_r5_change_on_the_way_back_keeps_the_position() -> void:
	hv._sync_dests(state)
	var u: HaulerView.Unit = hv.units[hv.units.size() - 1]
	assert_eq(u.kind, "carrier")
	assert_eq(u.dest, HrBoard.intake_target(intake_id))
	# Auf dem Rückweg zum Polter, nahe am Ziel (Annahme): Wechsel zum Händler.
	assert_true(hv.pose_unit(u.kind, u.index, HaulerView.Phase.TO_PILE, 0.95))
	var before: Vector2 = u.pos
	state.progress.hr.set_count("carrier", HrBoard.TRADER, 6)
	hv._sync_dests(state)
	assert_eq(u.dest, HrBoard.TRADER)
	assert_lt(_max_step(u, 400), 1.0, "kein Sprung vom Ziel zum Händler")
	assert_gt(before.distance_to(BUYER), 50.0, "Probe: Ausgangspunkt weit vom Händler")


func test_r5_pending_target_after_unload_does_not_jump() -> void:
	hv._sync_dests(state)
	var u: HaulerView.Unit = hv.units[hv.units.size() - 1]
	assert_eq(u.kind, "carrier")
	assert_true(hv.pose_unit(u.kind, u.index, HaulerView.Phase.TO_DEPOT, 0.9))
	state.progress.hr.set_count("carrier", HrBoard.TRADER, 6)
	hv._sync_dests(state)
	assert_eq(u.pending, HrBoard.TRADER, "beladen: Ziel gilt erst nach dem Abladen")
	assert_lt(_max_step(u, 2400), 1.0, "auch der Wechsel nach dem Abladen springt nicht")
	assert_eq(u.dest, HrBoard.TRADER)


func test_r5_joining_units_do_not_stack_on_one_point() -> void:
	hv._sync_dests(state)
	for _i: int in 100:
		hv._process(DT)
	state.progress.hr.set_count("carrier", HrBoard.TRADER, 6)
	hv._sync_dests(state)
	var worst: float = INF
	for i: int in 3000:
		hv._process(DT)
		if i % 10 != 0:
			continue
		for a: HaulerView.Unit in hv.units:
			for b: HaulerView.Unit in hv.units:
				if a.kind != "carrier" or b.kind != "carrier" or a.index >= b.index:
					continue
				if a.phase != HaulerView.Phase.TRANSIT or b.phase != HaulerView.Phase.TRANSIT:
					continue
				if a.leg_to.distance_to(b.leg_to) < 0.01 and a.pos.distance_to(b.pos) < worst:
					worst = a.pos.distance_to(b.pos)
	assert_true(is_inf(worst), "keine zwei Träger fahren auf denselben Einreihpunkt")


func test_r5_leaving_forwarder_is_not_held_by_the_bay_queue() -> void:
	hv._sync_dests(state)
	var out: HaulerView.Unit = null
	var queued: HaulerView.Unit = null
	for u: HaulerView.Unit in hv.units:
		if u.kind != "forwarder":
			continue
		if u.index == 1:
			out = u
		elif u.index == 2:
			queued = u
	assert_not_null(out)
	assert_not_null(queued)
	# Park alle anderen Rückezüge weit weg, damit nur diese beiden zählen.
	for u2: HaulerView.Unit in hv.units:
		if u2 != out and u2 != queued:
			u2.pos = Vector2(5000.0, 5000.0)
	out.phase = HaulerView.Phase.LEAVE
	out.pos = Vector2(100.0, 100.0)
	out.heading = Vector2(1.0, 0.0)
	queued.phase = HaulerView.Phase.TO_DEPOT
	queued.length = 300.0
	queued.s = 300.0
	queued.pos = Vector2(108.5, 100.0)
	queued.heading = Vector2(0.0, 1.0)
	hv._player = Vector2(1.0e5, 1.0e5)
	hv._snapshot_traffic()
	assert_false(hv._hold(out, DT), "wer die Bucht verlässt, fährt los")

extends GutTest
## Kette 4, F2: Rückezüge (Darstellung) fahren nicht ineinander und nicht durch Träger, nutzen
## feste Abladebuchten und laden schnell ab. Läuft die Darstellung [HaulerView] ohne Szene
## (Spieler weit weg, keine Figuren) 300 Sekunden lang in 0,05-s-Schritten.

const DT: float = 0.05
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
	for spoke: float in [0.3, 2.2, 4.0]:
		var s: PilePlan.Site = PilePlan.Site.new()
		s.id = hv._sites.size()
		var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
		s.x = dir.x * 120.0
		s.z = dir.y * 120.0
		s.route = PilePlan.road_route(Vector2(s.x, s.z), spoke, 120.0, BUYER)
		hv._sites.append(s)
	hv._resize("forwarder", 6)
	hv._resize("carrier", 6)


func _run(seconds: float) -> Dictionary:
	var steps: int = int(seconds / DT)
	var min_fw: float = INF
	var min_person: float = INF
	var unloads: int = 0
	var max_in_bays: int = 0
	for _i: int in steps:
		hv._process(DT)
		if _i < 200:
			continue
		var fw: Array[HaulerView.Unit] = []
		var people: Array[HaulerView.Unit] = []
		for u: HaulerView.Unit in hv.units:
			if u.pos.x == INF:
				continue
			if u.kind == "forwarder":
				fw.append(u)
			else:
				people.append(u)
		var bays: int = 0
		for a: HaulerView.Unit in fw:
			if a.phase == HaulerView.Phase.UNLOAD:
				bays += 1
			if a.wait == 0.0 and not a.pushing and a.s > 8.0:
				for b: HaulerView.Unit in fw:
					if b.index > a.index and b.wait == 0.0 and not b.pushing and b.s > 8.0:
						var dd: float = a.pos.distance_to(b.pos)
						if dd < min_fw:
							min_fw = dd
				if a.phase != HaulerView.Phase.LOAD and a.phase != HaulerView.Phase.UNLOAD:
					for p: HaulerView.Unit in people:
						var dp: float = a.pos.distance_to(p.pos)
						if dp < min_person:
							min_person = dp
		max_in_bays = maxi(max_in_bays, bays)
		for a2: HaulerView.Unit in fw:
			unloads = maxi(unloads, a2.trips)
	return {
		"fw": min_fw,
		"person": min_person,
		"trips": unloads,
		"bays": max_in_bays,
		"pushes": hv.pushes
	}


func test_forwarders_keep_apart_and_use_at_most_three_bays() -> void:
	var r: Dictionary = _run(300.0)
	var msg: String = "Rückezug-Abstand min %.1f m, Menschen min %.1f m, Fahrten %d, Buchten %d, "
	gut.p((msg + "Geduld verloren %d") % [r["fw"], r["person"], r["trips"], r["bays"], r["pushes"]])
	# R5: Gegenverkehr in den beiden Fahrspuren (2,4 m Versatz, in Kurven enger) kreuzt bei ~3,2 m.
	assert_gt(r["fw"] as float, 3.0, "Rückezüge fahren nicht ineinander")
	assert_lte(r["bays"] as int, HaulTraffic.BAY_COUNT, "höchstens drei in den Buchten")
	assert_gt(r["trips"] as int, 0, "es wird abgeladen")


func test_forwarders_stay_away_from_carriers() -> void:
	var r: Dictionary = _run(300.0)
	assert_gt(r["person"] as float, 1.4, "Rückezüge fahren nicht durch Träger")


func test_unloading_is_quick() -> void:
	assert_lte(HaulerView.FORWARDER_UNLOAD_S, 4.0)
	assert_lt(HaulerView.FORWARDER_UNLOAD_S, defs.progress.haulers.kind("forwarder").handle_s * 0.5)

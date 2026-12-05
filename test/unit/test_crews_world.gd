extends GutTest
## Sichtbare Belegschaft in der Welt (M5.5 Teil 4, Konzept 5.4b/5.5): Crews arbeiten an echten
## Bäumen der Front nahe dem Spieler, der Baum fällt erst nach getaner Arbeit, Widerstand legt
## sie still, Animationsbudget, Statisten nur noch aus der Höhe, Ambiente nach Waldanteil.

const MAIN: PackedScene = preload("res://scenes/main.tscn")

var main: Node
var world: GameWorld


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()


func _setup(bought: Dictionary[String, int], felled: float) -> GameState:
	var st: GameState = GameManager.session.state
	for id: String in bought:
		st.bought[id] = bought[id]
	st.felled = felled
	world.sync(true)
	var f: PackedFloat64Array = world.front_position()
	world.teleport(f[0], f[1], f[2])
	world.sync(true)
	return st


func test_laborers_work_on_the_next_trees_of_the_front() -> void:
	_setup({"p5": 12}, 3000.0)
	var crews: CrewView = world.crews
	assert_gt(crews.member_count(CrewPlan.Kind.LABORER), 0, "Tagelöhner da")
	assert_eq(crews.sites.size(), CrewPlan.SITE_COUNT, "drei Einsatzstellen")
	crews.fast_forward(10.0)
	assert_gt(crews.held_count(), 0, "Bäume beansprucht")
	assert_gt(crews.working_count(), 0, "jemand hackt")
	assert_gt(crews.hits, 1, "sichtbare Hiebe")
	assert_eq(crews.trees_felled, 0, "ohne Simulation fällt nichts")
	var s: ForestStreamer = world.renderer.streamer
	assert_eq(s.reserved.size(), crews.held_count(), "bearbeitete Bäume fehlen im Wald-Puffer")
	for key: int in s.reserved.keys():
		var t: ForestCells.TreeInfo = s.cells.tree_at(
			ForestCells.key_gx(key), ForestCells.key_gz(key)
		)
		assert_gte(t.rank, s.felled_eff, "stehender Baum")
		assert_lt(Vector2(t.wx, t.wz).length(), world.renderer.clear_radius + 60.0, "an der Front")
	assert_lte(crews.skeletons_visible, CrewPlan.SKELETON_BUDGET)
	# Paket P: Die Fall-Welle kippt Bäume nur im Arbeitsbereich der Einsatzstellen.
	crews.fast_forward(0.2)
	for i: int in crews.sites.size():
		assert_eq(CrewView.zones_written[i].z, CrewView.ZONE_RADIUS, "Arbeitsbereich %d" % i)
	assert_eq(crews.claim_cache.total_rebuilds > 0, true, "Baum-Auswahl über den Zwischenspeicher")


func test_tree_falls_when_work_is_done_and_the_simulation_says_so() -> void:
	var st: GameState = _setup({"p5": 12}, 3000.0)
	var crews: CrewView = world.crews
	(world.get("_front_throttle") as FrontThrottle).enabled = false
	crews.fast_forward(12.0)
	var s: ForestStreamer = world.renderer.streamer
	var max_rank: float = 0.0
	for key: int in s.reserved.keys():
		var t: ForestCells.TreeInfo = s.cells.tree_at(
			ForestCells.key_gx(key), ForestCells.key_gz(key)
		)
		max_rank = maxf(max_rank, t.rank)
	# Die Simulation fällt die beanspruchten Bäume (kleiner Schritt, kein Sprung).
	st.felled = max_rank - s.cells.start_trees + 1.0
	world.sync()
	crews.fast_forward(70.0)
	assert_gt(crews.trees_felled, 0, "nach getaner Arbeit gefallen")
	assert_gt(world.effects.falling_count() + crews.trees_felled, 0)


func test_resistance_idles_the_crews_and_blockade_closes_the_road() -> void:
	var st: GameState = _setup({"p5": 12, "p6": 6, "p7": 2}, 20000.0)
	var crews: CrewView = world.crews
	crews.fast_forward(4.0)
	st.resistance_kind = "blockade"
	world.sync()
	crews.fast_forward(1.0)
	assert_eq(
		crews.blocked_count(),
		(
			crews.member_count(CrewPlan.Kind.LABORER)
			+ crews.member_count(CrewPlan.Kind.SAWYER)
			+ crews.member_count(CrewPlan.Kind.SPOTTER)
			+ crews.member_count(CrewPlan.Kind.CARRIER)
			+ crews.member_count(CrewPlan.Kind.BULLDOZER)
		),
		"alle stehen herum"
	)
	assert_eq(crews.working_count(), 0)
	assert_true((crews.get_node("Blockade") as Node3D).visible, "Absperrung auf der Hauptstraße")
	st.resistance_kind = ""
	world.sync()
	crews.fast_forward(0.5)
	assert_eq(crews.blocked_count(), 0, "danach geht es weiter")


func test_worst_case_respects_the_animation_budget() -> void:
	var all: Dictionary[String, int] = {}
	for i: int in 10:
		all["p%d" % (i + 1)] = 2000
	_setup(all, 2.0e6)
	var crews: CrewView = world.crews
	crews.fast_forward(3.0)
	assert_lte(crews.skeletons_visible, CrewPlan.SKELETON_BUDGET, "höchstens 32 Skelette")
	assert_lt(crews.visible_triangles(), 450000, "Crews ≤ 0,45 Mio. Dreiecke")
	assert_gt(crews.member_count(CrewPlan.Kind.CHAIN), 0)
	assert_gt(crews.member_count(CrewPlan.Kind.TERMITE), 0)
	assert_gt(crews.member_count(CrewPlan.Kind.HARVESTER), 0)


func test_machines_work_at_their_tree_and_stay_visible_from_the_air() -> void:
	_setup({"p5": 60, "p6": 30, "p7": 15, "p8": 6}, 1.5e5)
	var crews: CrewView = world.crews
	var sites: Array[Vector2] = crews.sites.duplicate()
	crews.fast_forward(14.0)
	for kind: CrewPlan.Kind in [CrewPlan.Kind.HARVESTER, CrewPlan.Kind.BULLDOZER]:
		var w: Array[Vector2] = crews.working_member(kind)
		if w.is_empty():
			continue
		assert_almost_eq(
			w[0].distance_to(w[1]),
			CrewTask.params_for(kind).stand_dist,
			0.3,
			"Maschine steht am Baum, den sie bearbeitet (%d)" % kind
		)
	assert_gt(crews.working_count(), 0)
	# Ein paar Schritte weiter: die Einsatzstellen bleiben (keine Fahrt quer durch die Welt).
	var p: Vector3 = world.rig.motion.pos
	var px: float = world.origin.world_x(p)
	var pz: float = world.origin.world_z(p)
	crews.follow(world.rig.camera().global_position, px + 15.0, pz + 12.0)
	crews._refresh_sites()
	assert_eq(crews.sites, sites, "Stellen bleiben stehen")
	# Aus 300 m Höhe: Figuren als Fernfiguren statt unsichtbar.
	world.rig.set_flying(true)
	world.rig.set_height(300.0)
	world.sync()
	crews.follow(world.rig.camera().global_position, px, pz)
	crews.fast_forward(0.1)
	assert_gt(crews.far_figures(), 0, "Figuren bleiben aus der Luft sichtbar")


## Paket Q (H12): An der späten Front (P10: Maschinen, Kettenpaare, Figuren, Tiere) steckt nach
## dem Erscheinen und nach einer Weile Arbeit kein Grundriss in einem anderen; Figuren stehen nicht
## in Ketten oder Rädern, Standplätze überlappen nicht.
func test_crews_keep_their_distance_at_a_crowded_front() -> void:
	var st: Dictionary[String, int] = {
		"p1": 100, "p2": 90, "p3": 80, "p4": 70, "p5": 55, "p6": 40, "p7": 30, "p8": 15, "p10": 3
	}
	_setup(st, 2.0e6)
	var crews: CrewView = world.crews
	for seconds: float in [0.05, 6.0, 20.0]:
		crews.fast_forward(seconds)
		var members: Array[CrewView.Member] = []
		var list: Array[CrewSpacing.Body] = CrewSpread.bodies(crews, members)
		assert_gt(list.size(), 8, "genug Einheiten am Boden")
		var worst: float = -INF
		var pair: String = ""
		for i: int in list.size():
			if members[i] == null:
				continue
			var a: PackedVector3Array = CrewSpacing.footprint(
				list[i].kind, list[i].pos, list[i].heading
			)
			for j: int in range(i + 1, list.size()):
				if members[j] == null:
					continue
				var b: PackedVector3Array = CrewSpacing.footprint(
					list[j].kind, list[j].pos, list[j].heading
				)
				var o: float = CrewSpacing.overlap(a, b, 0.0)
				if o > worst:
					worst = o
					pair = "%d/%d" % [list[i].kind, list[j].kind]
		# Kleine Berührung beim Rangieren ist erlaubt, Ineinanderstecken nicht.
		assert_lt(
			worst, 0.35, "nach %.1f s: tiefste Überlappung %.2f m (%s)" % [seconds, worst, pair]
		)


## Paket Q (H12): Nur Holz-Lkw halten ihre Spur frei; ohne Lkw (hier nur Tiere und Tagelöhner)
## bleiben die Standplätze an der Straßenspitze nutzbar.
func test_lane_is_kept_free_only_while_trucks_drive() -> void:
	var st: GameState = _setup({"p5": 12, "p8": 40}, 2.0e5)
	var crews: CrewView = world.crews
	crews.fast_forward(0.2)
	for u: CrewPlan.Unit in crews.units:
		assert_ne(u.kind, CrewPlan.Kind.TRUCK, "keine Lkw")
	assert_true(crews._road.lane_route.is_empty(), "ohne Lkw keine freigehaltene Spur")
	st.progress.piles.crews = {"truck": 4}
	world.sync(true)
	crews.fast_forward(0.2)
	var trucks: int = 0
	for u: CrewPlan.Unit in crews.units:
		if u.kind == CrewPlan.Kind.TRUCK:
			trucks += 1
	assert_gt(trucks, 0, "mit angeheuerten Lkw fahren Holz-Lkw")


func test_machine_extras_only_from_altitude() -> void:
	_setup({"p5": 40, "p6": 20, "p7": 8, "p8": 4, "p9": 10, "p10": 2}, 2.0e6)
	assert_eq(world.extras.visible_count(), 0, "zu Fuß keine überhöhten Statisten")
	world.rig.set_flying(true)
	world.rig.set_height(800.0)
	world.sync()
	assert_gt(world.extras.visible_count(), 0, "aus der Höhe als Kulisse")
	# Paket P: Fahrzeuge zeigen die Crews in jeder Höhe, nicht die Luftbild-Kulisse.
	for i: int in world.extras.kinds.size():
		if GameWorld.EXTRAS_CREW_COVERED.has(world.extras.kinds[i].id):
			assert_eq(world.extras.shown[i], 0, "%s nur über die Crews" % world.extras.kinds[i].id)


func test_ambience_follows_local_forest() -> void:
	var share: float = world.local_forest_share()
	assert_gt(share, 0.7, "am Start rundum Wald")
	_setup({"p5": 10}, 2.0e5)
	world.teleport(0.0, 0.0, 0.0)
	assert_lt(world.local_forest_share(), 0.2, "mitten in der Rodung kaum Wald")


func test_first_laborer_works_within_ten_seconds_after_purchase() -> void:
	# Perf-Runde (Playtest): Nach dem Kauf von P1 am Spielbeginn standen die Tagelöhner
	# untätig in der Mitte. Ursache: Der erste Wald liegt weit hinter der Start-Lichtung, der
	# Randbaum-Test (3,5 m hinter dem Baum gerodet) fand keinen Baum, und der Weg dorthin dauerte
	# bei 1,6 m/s rund 20 s.
	var st: GameState = GameManager.session.state
	st.bought["p5"] = 1
	world.sync(true)
	var crews: CrewView = world.crews
	assert_gt(crews.member_count(CrewPlan.Kind.LABORER), 0, "Tagelöhner da")
	crews.fast_forward(1.0)
	assert_gt(crews.held_count(), 0, "Baum innerhalb von 1 s beansprucht")
	crews.fast_forward(9.0)
	assert_gt(crews.working_count(), 0, "nach 10 s arbeitet die Crew an einem Baum")
	assert_gt(crews.hits, 0, "sichtbare Hiebe")


## Neue Leiter: Die Tiere der Stufen P1–P4 stehen mit der Schnauze am Stamm (Reichweite plus
## Stammradius), der Specht klettert beim Hacken den Stamm hinauf.
func test_animals_work_at_the_trunk_and_the_woodpecker_climbs() -> void:
	_setup({"p1": 12, "p2": 12, "p3": 12, "p4": 12}, 3000.0)
	var crews: CrewView = world.crews
	for k: CrewPlan.Kind in CrewPlan.ANIMALS:
		assert_gt(crews.member_count(k), 0, "Tier %d da" % k)
	crews.fast_forward(16.0)
	var climbed: float = 0.0
	for k: CrewPlan.Kind in CrewPlan.ANIMALS:
		var w: Array[Vector2] = crews.working_member(k)
		if w.is_empty():
			continue
		var reach: float = CrewPlan.reach_of(k)
		var d: float = w[0].distance_to(w[1])
		assert_between(d, reach, reach + 2.0, "Tier %d steht am Stamm (%.2f m)" % [k, d])
		if k == CrewPlan.Kind.WOODPECKER:
			for m: CrewView.Member in crews._members.values():
				if m.unit.kind == k and m.node != null:
					climbed = maxf(climbed, m.node.get_meta("lift", 0.0) as float)
	assert_gt(crews.working_count(), 0, "Tiere hacken, nagen und knabbern")
	assert_gt(crews.hits, 0, "sichtbare Bisse")
	if not crews.working_member(CrewPlan.Kind.WOODPECKER).is_empty():
		assert_gt(climbed, 0.2, "der Specht klettert beim Hacken")


## Kettenrodung: Das Paar steht vor dem Baum, die Kette liegt als Segmente zwischen den
## Bulldozern, und beim Zug bleibt der Baum den Bulldozern zugewandt reserviert.
func test_chain_pair_hooks_a_tree_and_draws_a_chain() -> void:
	_setup({"p5": 12, "p7": 8, "p10": 4}, 1.0e5)
	var crews: CrewView = world.crews
	assert_gt(crews.member_count(CrewPlan.Kind.CHAIN), 0, "Kettenpaar da")
	crews.fast_forward(14.0)
	var w: Array[Vector2] = crews.working_member(CrewPlan.Kind.CHAIN)
	if not w.is_empty():
		assert_between(w[0].distance_to(w[1]), 5.0, 9.5, "Paar vor dem Baum")
	var mm: MultiMeshInstance3D = crews._chain_mm
	var far: MultiMeshInstance3D = crews._chain_far_mm
	var shown: int = mm.multimesh.visible_instance_count + far.multimesh.visible_instance_count
	assert_gt(shown, 4, "Kettensegmente gezeichnet")
	assert_gt(crews.visible_triangles(), 0)


## Finale: Der Kettenzug zeigt mehrere Paare im Fächer, solange es läuft.
func test_finale_shows_several_chain_pairs_in_a_fan() -> void:
	_setup({"p5": 12, "p10": 2}, 1.0e5)
	var pull: ChainPullView = world.chain_pull
	assert_eq(pull.pair_count(), ChainPullView.FAN_PAIRS + ChainPullView.FAR_ANGLES.size())
	pull.update(false, world.renderer.front_radius, 0.1)
	assert_eq(pull.pairs_shown, 0, "ohne Finale keine Paare")
	pull.update(true, world.renderer.front_radius, 0.1)
	assert_gte(pull.pairs_shown, 3, "mehrere Paare im Fächer")
	assert_gt(pull._chain_mm.multimesh.visible_instance_count, 0, "Ketten gezeichnet")

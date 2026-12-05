extends GutTest
## Kopplung Figur ↔ gefällter Baum (Paket K3, Ursache F9): Bei laufender Produktion werden Bäume im
## Sichtkreis fällig; sie warten auf eine Figur (reserviert, gezeichnet), die Figuren nehmen sie
## zuerst, es gibt keine Gruppe ohne Ziel, und bei hoher Rate bündelt die Darstellung.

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


## Front erreicht, dann [param seconds] s mit der Produktionsrate vorspulen.
func _play(bought: Dictionary[String, int], seconds: int, throttled: bool = false) -> CrewView:
	var ft: FrontThrottle = world.get("_front_throttle") as FrontThrottle
	ft.enabled = throttled
	var st: GameState = GameManager.session.state
	for id: String in bought:
		st.bought[id] = bought[id]
	st.felled = 3000.0
	world.sync(true)
	var f: PackedFloat64Array = world.front_position()
	world.teleport(f[0], f[1], f[2])
	world.sync(true)
	var crews: CrewView = world.crews
	for _i: int in range(0, seconds, 2):
		st.felled += GameManager.session.eco.trees_per_second(st) * 2.0
		world.sync(false)
		crews.fast_forward(2.0)
	return crews


func test_due_trees_wait_for_figures_and_figures_take_them() -> void:
	var crews: CrewView = _play({"p5": 12}, 40)
	var q: CrewFellQueue = crews.pending.queue
	assert_gt(q.taken, 0, "Figuren nehmen wartende Bäume")
	assert_gt(q.bundle, 1.0, "bei dieser Rate bündelt die Darstellung")
	assert_gt(q.bundled_away, 0)
	var s: ForestStreamer = world.renderer.streamer
	for key: int in q.pending.keys():
		assert_true(s.reserved.has(key), "wartender Baum ist im Wald-Puffer reserviert")
	assert_lte(q.pending.size(), CrewFellQueue.MAX_PENDING)


## Mit Drossel rückt die Front nur mit der Crew-Leistung vor: Statistik und Front klaffen
## auseinander, die fälligen Bäume an den Stellen werden trotzdem von Figuren gefällt.
func test_throttled_front_lags_but_figures_fell_what_is_due() -> void:
	var crews: CrewView = _play({"p5": 12}, 160, true)
	var st: GameState = GameManager.session.state
	var q: CrewFellQueue = crews.pending.queue
	var ft: FrontThrottle = world.get("_front_throttle") as FrontThrottle
	assert_gt(ft.rank_rate, 0.0)
	assert_gt(q.taken + crews.trees_felled, 0, "Figuren fällen die fälligen Bäume")
	assert_lt(world.renderer.streamer.front_eff, st.felled + 3000.0, "Front hinter der Statistik")
	assert_lte(q.dropped, 0, "nichts verschwindet im Blickfeld still")


func test_no_group_stands_without_a_target() -> void:
	var crews: CrewView = _play({"p5": 12}, 40)
	var d: Dictionary = CrewPending.diag(crews)
	assert_lte(d["no_target"] as int, 1, "höchstens einer zwischen zwei Bäumen: %s" % str(d))
	var busy: int = (d["working"] as int) + (d["waiting_due"] as int) + (d["walking"] as int)
	assert_gt(busy, 0, "die Figuren gehen oder arbeiten")


func test_low_rate_keeps_bundle_at_one() -> void:
	var crews: CrewView = _play({"p1": 12}, 40)
	assert_eq(crews.pending.queue.bundle, 1.0, "niedrige Rate: jeder Baum bleibt für eine Figur")


func test_reset_releases_all_reservations() -> void:
	var crews: CrewView = _play({"p5": 12}, 20)
	crews.reset()
	assert_true(crews.pending.queue.pending.is_empty())
	assert_eq(world.renderer.streamer.reserved.size(), 0, "nichts mehr reserviert")

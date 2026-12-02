extends GutTest
## Regression (Playtest exe): Am Spielstart (Level 0, nur der erste Termiten-Trupp P1) lag kein
## Baum im Tier-Suchradius um die Einsatzstellen (kahle Start-Lichtung); die Termiten standen im
## Kreis auf der Rodung. Jetzt wächst der Suchradius, bis sie einen Baum finden und dorthin gehen.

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


func test_claim_widens_radius_over_bare_start_clearing() -> void:
	var cells: ForestCells = world.renderer.streamer.cells
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 1
	st.felled = 2.0
	world.sync(true)
	var crews: CrewView = world.crews
	var site: Vector2 = crews.sites[0]
	var taken: Dictionary[int, bool] = {}
	var fe: float = world.renderer.streamer.felled_eff
	var picked: ForestCells.TreeInfo = CrewPlan.claim(cells, null, fe, site.x, site.y, 1.0, taken)
	assert_not_null(picked, "Suchradius wächst über die kahle Fläche bis zum Wald")


func test_start_termites_walk_to_trees_and_work() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 1
	st.felled = 2.0
	world.sync(true)
	var crews: CrewView = world.crews
	assert_gt(crews.member_count(CrewPlan.Kind.TERMITE), 0, "Termiten da")
	crews.fast_forward(40.0)
	assert_gt(crews.held_count(), 0, "Termiten haben einen Baum beansprucht")
	assert_gt(crews.working_count(), 0, "Termiten arbeiten am Baum")

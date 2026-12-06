extends GutTest
## Welt-Reset in der Szene (Paket B12): Der Wald steht nach `world_reset` wieder vollständig, die
## Rodungsfront beginnt bei der Start-Lichtung, und der Dialog „Neue Konzession“ erscheint.

const MAIN: PackedScene = preload("res://scenes/main.tscn")
const WORLD: String = "amazon"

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


func _clear_to(share: float) -> void:
	var st: GameState = GameManager.session.state
	var c: Concession = WorldReset.conc_of(GameManager.defs, st, WORLD)
	st.felled = c.stat_felled(c.total_world() * share)
	st.bought = {"p1": 5}
	world.sync(true)
	world.teleport(0.0, 0.0, 0.0)


func test_forest_stands_again_and_dialog_opens() -> void:
	_clear_to(0.6)
	var before_radius: float = world.renderer.front_radius
	assert_gt(before_radius, 60.0, "weit gerodet")
	var near_before: Array[ForestCells.TreeInfo] = world.renderer.streamer.standing_near(
		world.rig.motion.pos, 40.0, 1
	)
	assert_true(near_before.is_empty(), "im Umkreis von 40 m steht nichts mehr")
	var r: CommandResult = GameManager.submit(GameCommand.world_reset(WORLD))
	assert_true(r.ok, r.reason)
	await get_tree().process_frame
	world.renderer.flush()
	assert_lt(world.renderer.front_radius, 20.0, "Front beginnt bei der Start-Lichtung")
	var near_after: Array[ForestCells.TreeInfo] = world.renderer.streamer.standing_near(
		world.rig.motion.pos, 40.0, 1
	)
	assert_false(near_after.is_empty(), "Wald steht wieder")
	assert_gt(world.renderer.standing_count(), 20000, "Wald vollständig")
	var dialog: ConcessionDialog = main.get_node("UI/ConcessionDialog") as ConcessionDialog
	assert_true(dialog.is_done_view(), "Dialog Neue Konzession")
	assert_false(world.input_enabled, "Welt nimmt keine Eingaben an")
	assert_true(dialog.text().contains("2"), dialog.text())
	dialog.close()
	assert_true(world.input_enabled)


func test_offer_is_blocked_below_the_threshold() -> void:
	_clear_to(0.05)
	main.call("show_concession_dialog", "")
	var dialog: ConcessionDialog = main.get_node("UI/ConcessionDialog") as ConcessionDialog
	assert_true(dialog.visible)
	assert_true(dialog.renew_button().disabled)
	_clear_to(0.7)
	dialog.show_offer(WORLD)
	assert_false(dialog.renew_button().disabled)
	dialog.renew_button().pressed.emit()
	assert_eq(GameManager.session.state.run().run, 2)
	assert_true(dialog.is_done_view())
	assert_false(dialog.rehire_button().disabled, "Besetzung vermerkt")
	GameManager.session.state.capital = 1.0e9
	dialog.rehire_button().pressed.emit()
	assert_eq(GameManager.session.state.get_bought("p1"), 5)
	assert_lt(GameManager.session.state.capital, 1.0e9)


func test_map_table_button_opens_the_offer_dialog() -> void:
	_clear_to(0.7)
	var ui: BaseUi = main.get("base_ui") as BaseUi
	assert_not_null(ui)
	ui.map.reset_requested.emit(WORLD)
	var dialog: ConcessionDialog = main.get_node("UI/ConcessionDialog") as ConcessionDialog
	assert_true(dialog.visible, "Kartentisch-Knopf öffnet den Dialog")
	assert_false(dialog.is_done_view(), "zuerst das Angebot")
	assert_false(dialog.renew_button().disabled, "über der Schwelle wählbar")
	assert_false(world.input_enabled)
	dialog.close()

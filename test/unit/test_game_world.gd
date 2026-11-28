extends GutTest
## Hauptszene mit Ego-Welt (M2 Teil C): Picking am Cursor fällt den angeklickten Baum,
## Stumpf bleibt, schwebende Zahlen, Standortwechsel zu Fuß -> Kabine, Gehen in der
## Lichtung, Umweltprüfer in der Welt, Ereignis-Karten und Dialog „Während du weg warst“.
## Läuft headless auf einem neuen Spiel ohne Speichern.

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


func _cam() -> Camera3D:
	return world.rig.camera()


## Nächster stehender Baum zur Kamera.
func _nearest_standing() -> int:
	var lay: ForestLayout = world.renderer.layout
	var best: int = -1
	var origin: Vector3 = world.rig.global_position
	for id: int in lay.tree_count:
		if not world.renderer.clearing.is_standing(id):
			continue
		var d: float = (lay.positions[id] - origin).length()
		if best < 0 or d < (lay.positions[best] - origin).length():
			best = id
	return best


## Kamera auf den Stamm von [param id] richten und die Bildschirmmitte zurückgeben.
func _aim_at(target: Vector3) -> Vector2:
	var eye: Vector3 = _cam().global_position
	var d: Vector3 = target - eye
	var yaw: float = atan2(-d.x, -d.z)
	var pitch: float = atan2(d.y, Vector2(d.x, d.z).length())
	world.rig.set_look(yaw, pitch)
	return _cam().get_viewport().get_visible_rect().size * 0.5


func _trunk(id: int) -> Vector3:
	return world.renderer.layout.positions[id] + Vector3(0.0, 1.7, 0.0)


func test_scene_builds_first_person_world() -> void:
	assert_not_null(world.renderer)
	assert_gt(world.renderer.tree_count(), 20000, "Wald in realer Dichte")
	assert_eq(world.renderer.standing_count(), world.renderer.tree_count())
	assert_eq(world.rig.vantage.id, "foot")
	assert_true(_cam().current, "Ego-Kamera aktiv")
	assert_almost_eq(_cam().global_position.y, 1.7, 0.01, "Augenhöhe")
	assert_gt(world.renderer.ring_radius(), ForestRenderer.FOREST_RADIUS, "Fern-Ring dahinter")
	assert_true(world.environment.environment.fog_enabled, "Horizont im Nebel")


func test_click_fells_the_picked_tree_and_leaves_stump() -> void:
	var tree: int = _nearest_standing()
	# Einen Baum weiter hinten nehmen, damit er sicher nicht als nächster dran ist.
	var lay: ForestLayout = world.renderer.layout
	var target: int = tree
	for id: int in lay.tree_count:
		var d: float = lay.distances[id]
		if d > 20.0 and d < 30.0 and lay.rank[id] > 50:
			target = id
			break
	var screen: Vector2 = _aim_at(_trunk(target))
	var hit: ForestRenderer.Pick = world.renderer.pick(
		world.rig.ray(screen)[0], world.rig.ray(screen)[1], world.rig.vantage.reach
	)
	if hit.tree != target:
		# Ein anderer Baum steht im Weg: dann wird eben der gefällt.
		target = hit.tree
	assert_ne(target, -1, "Strahl trifft einen Baum")
	var floating: FloatingNumbers = main.get_node("UI/FloatingNumbers") as FloatingNumbers
	# K1 fällt 1/7 Baum je Klick: Der angeklickte Baum fällt mit genau dem 7. Klick.
	var clicks: int = clicks_per_tree(GameManager.session.stats().click_trees)
	assert_eq(clicks, 7, "K1: 7 Klicks je Baum")
	for i: int in clicks - 1:
		assert_true(world.click_at(screen), "Klick %d zählt" % (i + 1))
	assert_true(world.renderer.clearing.is_standing(target), "nach 6 Klicks steht er noch")
	assert_true(world.click_at(screen), "Klick 7 zählt")
	var st: GameState = GameManager.session.state
	assert_eq(st.clicks, clicks)
	assert_false(world.renderer.clearing.is_standing(target), "genau der angeklickte Baum fiel")
	var stumps: int = 0
	for c: int in world.renderer.layout.chunk_count():
		stumps += world.renderer.clearing.visible_stumps(c)
	assert_eq(stumps, 1, "Stumpf bleibt stehen")
	assert_gt(floating.active_count(), 0, "schwebende Zahl erscheint")
	assert_gt(st.capital, 10.0, "Geld verbucht")


## Klicks, bis bei [param per_click] Bäumen je Klick ein ganzer Baum gefällt ist (gewollte
## Regel: 7 × 1/7 = 1, ohne Gleitkomma-Aufrunden).
static func clicks_per_tree(per_click: float) -> int:
	var exact: float = 1.0 / per_click
	if absf(exact - roundf(exact)) < 1e-6:
		return roundi(exact)
	return ceili(exact)


func test_click_into_sky_does_nothing() -> void:
	world.rig.set_look(0.0, deg_to_rad(80.0))
	var center: Vector2 = _cam().get_viewport().get_visible_rect().size * 0.5
	assert_false(world.click_at(center))
	assert_eq(GameManager.session.state.clicks, 0)


func test_target_detection() -> void:
	var tree: int = _nearest_standing()
	assert_true(world.target_at(_aim_at(_trunk(tree))))
	world.rig.set_look(0.0, deg_to_rad(80.0))
	assert_false(world.target_at(_cam().get_viewport().get_visible_rect().size * 0.5))


func test_vantage_switches_to_cabin() -> void:
	var hint: Label = main.find_child("HintLabel", true, false) as Label
	assert_eq(hint.text, "HUD_HINT_CONTROLS")
	GameManager.session.state.felled = 5000.0
	world.sync()
	assert_eq(world.rig.vantage.id, "harvester_cabin")
	assert_almost_eq(_cam().global_position.y, 4.0, 0.01)
	assert_eq(hint.text, "HUD_HINT_CONTROLS_CABIN", "Steuerungshinweis je Standort")
	assert_eq(world.renderer.standing_count(), world.renderer.tree_count() - 5000)
	assert_almost_eq(world.environment.environment.fog_density, world.rig.vantage.fog_density, 1e-6)
	GameManager.session.state.felled = 1e7
	world.sync()
	var standing: int = world.renderer.standing_count()
	assert_gt(standing, 0, "ab Stufe 3 bis M3: noch Wald zum Fällen")
	assert_lt(standing, world.renderer.tree_count() - 12000, "Waldrand weicht weiter zurück")
	assert_gt(world.renderer.ring_radius(), ForestRenderer.FOREST_RADIUS, "Ring dahinter")


func test_stage_boundary_is_continuous() -> void:
	var st: GameState = GameManager.session.state
	var counts: PackedInt32Array = []
	for f: float in [11999.0, 12000.0, 12001.0, 13000.0]:
		st.felled = f
		world.sync()
		counts.append(world.renderer.standing_count())
	assert_eq(counts[0] - counts[1], 1, "11.999 -> 12.000: ein Baum")
	assert_lte(counts[1] - counts[2], 1, "12.000 -> 12.001: kein Sprung")
	assert_gt(counts[2], counts[3], "in Stufe 3 weicht der Rand weiter zurück")


func test_walking_stays_in_clearing() -> void:
	world.rig.set_look(0.0, 0.0)
	world.rig.walk(Vector2(0.0, 1.0), 20.0)
	var flat: float = Vector2(world.rig.position.x, world.rig.position.z).length()
	assert_gt(flat, 0.5, "bewegt sich")
	assert_lte(flat, world.renderer.walk_radius() + 1e-3, "bleibt in der Lichtung")
	GameManager.session.state.felled = 5000.0
	world.sync()
	assert_eq(world.rig.position, Vector3.ZERO, "Kabine: zurück in die Mitte")
	world.rig.walk(Vector2(1.0, 0.0), 5.0)
	assert_eq(world.rig.position, Vector3.ZERO, "in der Kabine kein Gehen")


func test_pitch_is_clamped() -> void:
	world.rig.set_look(0.0, deg_to_rad(120.0))
	assert_almost_eq(rad_to_deg(world.rig.pitch), world.rig.vantage.pitch_max, 1e-3)
	world.rig.set_look(0.0, deg_to_rad(-120.0))
	assert_almost_eq(rad_to_deg(world.rig.pitch), world.rig.vantage.pitch_min, 1e-3)


func test_inspector_clickable_in_world() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 1
	st.inspector_visible_s = 10.0
	world.sync()
	assert_true(world.inspector.visible, "Figur erscheint")
	var screen: Vector2 = _aim_at(world.inspector.global_position + Vector3(0.0, 1.0, 0.0))
	watch_signals(world)
	assert_true(world.click_at(screen), "Klick auf den Prüfer")
	assert_signal_emitted(world, "inspector_feedback")
	assert_gt(st.inspector_bonus_s, 0.0, "Bonus läuft")
	assert_false(world.inspector.visible, "Figur verschwindet")
	assert_eq(st.clicks, 0, "kein Baum-Klick")


func test_event_panel_inspector_bonus_and_resistance() -> void:
	var panel: EventPanel = main.get_node("UI/EventPanel") as EventPanel
	var st: GameState = GameManager.session.state
	panel.refresh()
	assert_false(panel.is_inspector_shown())
	assert_false(panel.is_resistance_shown())
	st.inspector_visible_s = 5.0
	panel.refresh()
	assert_true(panel.is_inspector_shown())
	panel.bribe_button().pressed.emit()
	assert_false(panel.is_inspector_shown(), "nach der Bestechung")
	assert_true(panel.is_bonus_shown())
	st.resistance_kind = GameManager.defs.resistance.kinds[0].id
	st.capital = 0.0
	panel.refresh()
	assert_true(panel.is_resistance_shown())
	assert_true(panel.pay_button().disabled, "zu wenig Geld")
	st.capital = 1e9
	panel.refresh()
	assert_false(panel.pay_button().disabled)
	panel.pay_button().pressed.emit()
	assert_eq(st.resistance_kind, "", "bezahlt")
	assert_false(panel.is_resistance_shown())


func test_offline_dialog_blocks_world() -> void:
	var dialog: OfflineDialog = main.get_node("UI/OfflineDialog") as OfflineDialog
	assert_false(dialog.visible, "neues Spiel: kein Dialog")
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 10
	var r: Simulation.OfflineResult = GameManager.session.sim.integrate_offline(st, 9000.0)
	main.call("show_offline_dialog", r)
	assert_true(dialog.visible)
	assert_false(world.input_enabled, "Welt nimmt keine Klicks an")
	assert_true(dialog.rows_text().contains("2"), "angerechnete Zeit steht drin")
	assert_ne(dialog.notes_text(), "", "Hinweis: auf 2 h begrenzt")
	dialog.close()
	assert_false(dialog.visible)
	assert_true(world.input_enabled)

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
	assert_eq(
		world.renderer.tiles.size(), ForestRenderer.TILE_LEVELS.size(), "Kachel-Ringe dahinter"
	)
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
	# M3 Teil C: Der Baum kippt um, das Werkzeug schwingt, die Kamera wackelt.
	assert_eq(world.effects.falling_count(), 1, "der gefällte Baum fällt sichtbar um")
	assert_true(world.rig.held_tool().is_swinging(), "Werkzeug-Schwung")
	assert_ne(world.rig.shake_angles(), Vector3.ZERO, "Kamera-Wackler")
	watch_signals(world.effects)
	gut.simulate(world.effects, 30, 0.05)
	assert_signal_emitted(world.effects, "impact", "Aufprall mit Staub")
	assert_eq(world.effects.falling_count(), 1, "liegt noch kurz")
	gut.simulate(world.effects, 30, 0.05)
	assert_eq(world.effects.falling_count(), 0, "verschwindet nach dem Aufprall")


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
	assert_true(world.rig.is_flying(), "nächste Stufe im Spiel: Aufstiegsfahrt")
	world.rig.finish_flight()
	assert_almost_eq(_cam().global_position.y, 4.0, 0.01)
	assert_eq(hint.text, "HUD_HINT_CONTROLS_CABIN", "Steuerungshinweis je Standort")
	assert_eq(world.renderer.standing_count(), world.renderer.tree_count() - 5000)
	world._process(0.016)
	assert_almost_eq(
		world.environment.environment.fog_density,
		world.look.fog_density_for(world.rig.vantage.fog_density),
		1e-6,
		"Nebel = Sichtweite des Standorts × Darstellungsfaktor × Smog"
	)
	GameManager.session.state.felled = 1e7
	world.sync()
	assert_false(world.rig.is_flying(), "mehrere Stufen auf einmal: Sprung ohne Fahrt")
	assert_eq(world.rig.vantage.id, "light_aircraft")
	# Maßstabsgetreu: 10 Mio. Bäume ≈ 6,7 km Radius, der 360-m-Kreis ist längst gerodet,
	# Wald steht noch als Kacheln weiter draußen.
	assert_eq(world.renderer.standing_count(), 0, "Einzelbäume alle gefällt")
	assert_gt(world.renderer.clear_radius, 5000.0, "Rodungsradius wächst mit")
	assert_eq(world.renderer.visible_tiles(0), 0, "innerster Kachelring gerodet")
	assert_gt(world.renderer.visible_tiles(2), 1000, "weiter draußen steht Wald")


func test_stage_boundary_is_continuous() -> void:
	var st: GameState = GameManager.session.state
	var counts: PackedInt32Array = []
	for f: float in [11999.0, 12000.0, 12001.0, 13000.0]:
		st.felled = f
		world.sync()
		counts.append(world.renderer.standing_count())
	assert_eq(counts[0] - counts[1], 1, "11.999 -> 12.000: ein Baum")
	assert_lte(counts[1] - counts[2], 1, "12.000 -> 12.001: kein Sprung")
	assert_eq(counts[2] - counts[3], 999, "in Stufe 3 fällt weiter genau ein Baum je Baum")


func test_walking_stays_in_clearing() -> void:
	world.rig.set_look(0.0, 0.0)
	world.rig.walk(Vector2(0.0, 1.0), 20.0)
	var flat: float = Vector2(world.rig.position.x, world.rig.position.z).length()
	assert_gt(flat, 0.5, "bewegt sich")
	assert_lte(flat, world.renderer.walk_radius() + 1e-3, "bleibt in der Lichtung")
	GameManager.session.state.felled = 5000.0
	world.sync(true)
	assert_eq(world.rig.position, Vector3.ZERO, "Kabine: zurück in die Mitte")
	world.rig.walk(Vector2(1.0, 0.0), 5.0)
	assert_eq(world.rig.position, Vector3.ZERO, "in der Kabine kein Gehen")


func test_ascent_ride_shows_banner_and_can_be_skipped_by_click() -> void:
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	assert_false(hud.is_ascent_shown())
	GameManager.session.state.felled = 1000.0
	world.sync()
	assert_true(world.rig.is_flying())
	assert_true(hud.is_ascent_shown(), "Hinweis während der Fahrt")
	var label: Label = main.find_child("AscentLabel", true, false) as Label
	assert_true(label.text.contains(tr("VP_CABIN_NAME")))
	var trees_before: float = GameManager.session.state.felled
	assert_false(world.click_at(_cam().get_viewport().get_visible_rect().size * 0.5))
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = _cam().get_viewport().get_visible_rect().size * 0.5
	world._unhandled_input(ev)
	assert_false(world.rig.is_flying(), "Klick überspringt")
	assert_false(hud.is_ascent_shown())
	assert_eq(GameManager.session.state.felled, trees_before, "Überspringen fällt nichts")


func test_jumps_never_ride() -> void:
	# Laden (neue Partie mit Fortschritt) springt ohne Fahrt.
	var st: GameState = GameManager.session.state.copy()
	st.felled = 2000.0
	GameManager.start_with_state(st, false)
	assert_eq(world.rig.vantage.id, "harvester_cabin")
	assert_false(world.rig.is_flying())
	# Debug-Aktion: Sprung zur nächsten Aufstiegsstufe ohne Fahrt.
	GameManager.session.state.felled = 20000.0
	GameManager.debug_applied.emit("stage")
	world.sync()
	assert_eq(world.rig.vantage.id, "lift")
	assert_false(world.rig.is_flying())
	# Danach fährt die nächste Stufe wieder.
	GameManager.session.state.felled = 2.0e5
	world.sync()
	assert_true(world.rig.is_flying())


func test_jumps_during_ride_never_ride() -> void:
	# Debug-Sprung um eine Stufe, während noch eine Fahrt läuft: kein neue Fahrt.
	GameManager.session.state.felled = 1000.0
	world.sync()
	assert_true(world.rig.is_flying())
	GameManager.session.state.felled = 20000.0
	GameManager.debug_applied.emit("stage")
	world.sync()
	assert_eq(world.rig.vantage.id, "lift")
	assert_false(world.rig.is_flying(), "Debug-Sprung während der Fahrt: keine Fahrt")
	# Checkpoint laden während einer Fahrt (geladene Stufe = altes Ziel + 1).
	GameManager.session.state.felled = 2.0e5
	world.sync()
	assert_true(world.rig.is_flying())
	var st: GameState = GameManager.session.state.copy()
	st.felled = 2.0e6
	GameManager.start_with_state(st, false)
	assert_false(world.rig.is_flying(), "Laden während der Fahrt: keine Fahrt")


func test_next_stage_during_ride_starts_one_ride() -> void:
	GameManager.session.state.felled = 1000.0
	world.sync()
	assert_true(world.rig.is_flying())
	watch_signals(world.rig)
	GameManager.session.state.felled = 20000.0
	world.sync()
	assert_eq(world.rig.vantage.id, "lift")
	assert_true(world.rig.is_flying())
	assert_signal_emit_count(world.rig, "flight_started", 1, "genau eine neue Fahrt")
	assert_signal_emit_count(world.rig, "vantage_changed", 1)
	assert_signal_emit_count(world.rig, "flight_finished", 0, "alte Fahrt endet still")
	assert_eq(
		world.rig._flight_from_frame,
		VantagePoint.for_stage(1).frame,
		"Startrahmen = Rahmen des alten Ziels"
	)


func test_all_stages_set_camera_and_sky() -> void:
	var th: PackedFloat64Array = GameManager.defs.zoom_thresholds()
	world._process(0.016)
	var top_day: Color = world.look.sky_colors()[0]
	var prev_stage: float = -1.0
	for i: int in th.size():
		GameManager.session.state.felled = th[i] * 0.5
		world.sync(true)
		world._process(0.016)
		var vp: VantagePoint = VantagePoint.for_stage(i)
		assert_eq(world.rig.vantage.id, vp.id)
		assert_almost_eq(_cam().global_position.y, vp.eye_height, vp.eye_height * 1e-4)
		var expected_fog: float = world.look.fog_density_for(vp.fog_density, vp.space)
		assert_almost_eq(
			world.environment.environment.fog_density, expected_fog, expected_fog * 1e-4
		)
		assert_gte(
			world.renderer.ground_half_size(), _cam().far, "%s: Boden bis zur Fernebene" % vp.id
		)
		var sun: DirectionalLight3D = world.get_node("Sun") as DirectionalLight3D
		assert_eq(
			sun.shadow_enabled, vp.eye_height <= GameWorld.SHADOW_MAX_EYE_HEIGHT, "Schatten nur nah"
		)
		assert_almost_eq(world.look.stage_f, float(i), 1e-3, "%s: Standort-Look der Stufe" % vp.id)
		assert_gt(world.look.stage_f, prev_stage)
		prev_stage = world.look.stage_f
	assert_lt(world.look.sky_colors()[0].v, top_day.v * 0.3, "Orbitalstation: dunkler Himmel")
	var fresh: Node = MAIN.instantiate()
	var scene_env: Environment = (
		(fresh.get_node("World/WorldEnvironment") as WorldEnvironment).environment
	)
	var scene_sky: ShaderMaterial = scene_env.sky.sky_material as ShaderMaterial
	assert_not_null(scene_sky, "Cartoon-Himmel als Sky-Shader")
	assert_eq(
		scene_sky.get_shader_parameter("sky_top") as Color,
		Palette.STAGE_LOOKS[0][0],
		"Szene-Ressource bleibt unverändert (Tag, Stufe 1)"
	)
	fresh.free()


func test_sun_brightness_matches_with_and_without_shadows() -> void:
	world._process(0.016)
	var sun: DirectionalLight3D = world.get_node("Sun") as DirectionalLight3D
	assert_true(sun.shadow_enabled, "zu Fuß mit Schatten")
	var with_shadow: float = sun.light_energy
	world.look.set_shadows(false)
	assert_false(sun.shadow_enabled)
	assert_almost_eq(
		sun.light_energy,
		with_shadow * WorldLook.NO_SHADOW_SUN_GAIN,
		1e-6,
		"Ausgleich ohne Schatten"
	)
	world.look.set_shadows(true)
	assert_almost_eq(sun.light_energy, with_shadow, 1e-6)


func test_sky_shells_follow_altitude() -> void:
	world._process(0.016)
	assert_false(world.shells.clouds.visible, "zu Fuß keine Wolkenschicht")
	assert_false(world.shells.atmosphere.visible)
	GameManager.session.state.felled = GameManager.defs.zoom_thresholds()[8] * 0.5
	world.sync(true)
	world._process(0.016)
	assert_true(world.shells.clouds.visible, "Orbit: Wolken")
	assert_true(world.shells.atmosphere.visible, "Orbit: Atmosphärensaum")
	var gm: ShaderMaterial = world.renderer.ground_material()
	assert_almost_eq(gm.get_shader_parameter("cloud_shadow") as float, 1.0, 1e-6)
	assert_almost_eq(gm.get_shader_parameter("limb_haze") as float, 1.0, 1e-6)
	assert_almost_eq(
		gm.get_shader_parameter("cloud_clear_radius") as float,
		minf(world.renderer.clear_radius, 1e30),
		1.0,
		"Wolken kennen die Rodung"
	)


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


func test_from_stage_three_clicks_hit_forest_plots() -> void:
	# Stufe 5 (Kleinflugzeug): Der Strahl trifft den gekrümmten Boden; Wald = Waldstück.
	GameManager.session.state.felled = 7.0e6
	world.sync(true)
	assert_eq(world.rig.vantage.id, "light_aircraft")
	var hits: Dictionary[int, int] = {}
	var center: Vector2 = _cam().get_viewport().get_visible_rect().size * 0.5
	for pitch_deg: float in [-80.0, -60.0, -40.0, -25.0, -15.0, -8.0]:
		for yaw_deg: float in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
			world.rig.set_look(
				deg_to_rad(yaw_deg),
				deg_to_rad(pitch_deg) - deg_to_rad(world.rig.vantage.default_pitch)
			)
			var r: Array[Vector3] = world.rig.ray(center)
			var p: ForestRenderer.Pick = world.renderer.pick(
				r[0], r[1], world.rig.vantage.reach, false
			)
			hits[p.kind] = hits.get(p.kind, 0) + 1
			if p.kind == ForestRenderer.PickKind.FOREST:
				assert_true(world.renderer.is_forest_at(Vector2(p.point.x, p.point.z)))
				assert_true(world.target_at(center), "Waldstück ist ein Ziel")
	var forest_hits: int = hits.get(ForestRenderer.PickKind.FOREST, 0)
	var ground_hits: int = hits.get(ForestRenderer.PickKind.GROUND, 0)
	assert_gt(forest_hits, 0, "Waldstücke getroffen")
	assert_gt(ground_hits, 0, "gerodeter Boden getroffen")
	assert_false(hits.has(ForestRenderer.PickKind.TREE), "keine Einzelbäume ab Stufe 3")


func test_ground_hit_distance_on_curved_earth() -> void:
	var t: float = ForestRenderer.ground_hit_distance(Vector3(0, 400000.0, 0), Vector3.DOWN)
	assert_almost_eq(t, 400000.0, 0.5, "senkrecht nach unten")
	var flat: float = ForestRenderer.ground_hit_distance(Vector3(0, 10.0, 0), Vector3(0, -1, 0))
	assert_almost_eq(flat, 10.0, 1e-3)
	var horizon: Vector3 = Vector3(1.0, -0.001, 0.0).normalized()
	var far: float = ForestRenderer.ground_hit_distance(Vector3(0, 400000.0, 0), horizon)
	assert_eq(far, -1.0, "am Erdrand vorbei")
	assert_eq(ForestRenderer.ground_hit_distance(Vector3(0, 10, 0), Vector3.UP), -1.0)


func test_scale_bar_from_stage_three() -> void:
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	world._process(1.0)
	assert_false(hud.is_scale_shown(), "zu Fuß kein Maßstab")
	GameManager.session.state.felled = 6.0e5
	world.sync(true)
	world._process(1.0)
	assert_true(hud.is_scale_shown(), "Hubschrauber: Maßstab")
	var info: Vector3 = world.scale_info()
	assert_eq(info.z, world.renderer.tile_size(1), "Waldstück = Kachel der Stufe")
	var bar: ScaleBar = main.find_child("ScaleBar", true, false) as ScaleBar
	assert_gt(bar.bar_length(), 0.0)
	assert_true(bar.unit_text().length() > 3)
	# Sprachwechsel übersetzt die Zeile neu, auch wenn sich der Maßstab nicht ändert.
	var before: String = bar.unit_text()
	TranslationServer.set_locale("en" if TranslationServer.get_locale() != "en" else "de")
	hud._notification(Control.NOTIFICATION_TRANSLATION_CHANGED)
	assert_ne(bar.unit_text(), before, "Maßstab folgt der Sprache")
	TranslationServer.set_locale("de")
	hud._notification(Control.NOTIFICATION_TRANSLATION_CHANGED)
	GameManager.session.state.felled = 1.5e11
	world.sync(true)
	world._process(1.0)
	assert_eq(world.scale_info().z, 0.0, "Station: je Bildpunkt")


func test_tiles_and_ground_follow_progress() -> void:
	var r: ForestRenderer = world.renderer
	var before: int = r.visible_tiles(1)
	GameManager.session.state.felled = 1.7e6
	world.sync(true)
	assert_lt(r.visible_tiles(1), before, "Rodung frisst Kacheln")
	assert_almost_eq(
		r.clear_radius, r.pattern.clear_radius(1.7e6 + ForestLayout.start_trees(8.0)), 1e-6
	)
	GameManager.session.state.felled = 3.9e11
	world.sync(true)
	for level: int in r.tiles.size():
		assert_eq(r.visible_tiles(level), 0, "am Ende kein Wald mehr")
	assert_eq(r.standing_count(), 0)


func test_producers_fell_with_animation_but_jumps_do_not() -> void:
	# Im laufenden Spiel fallen neu gefällte Bäume in der Nähe sichtbar um (höchstens
	# FALLS_PER_SYNC je Abgleich), Sprünge (Laden, Debug) zeigen keine Animation.
	GameManager.session.state.felled = 30.0
	world.sync()
	assert_between(world.effects.falling_count(), 1, GameWorld.FALLS_PER_SYNC)
	assert_eq(world.animals.alive_count(), 1, "das erste Fällen scheucht ein Tier auf")
	GameManager.session.state.felled = 300.0
	world.sync(true)
	assert_eq(world.effects.falling_count(), 0, "Sprung: keine Fall-Animation")
	assert_eq(world.animals.alive_count(), 0)


func test_tool_follows_click_tool_level() -> void:
	assert_eq(world.rig.held_tool().level, 0, "Start: stumpfe Axt")
	GameManager.session.state.tool_level = 3
	world.sync()
	assert_eq(world.rig.held_tool().level, 3)
	assert_eq(world.rig.held_tool().style, ToolSwing.Style.SAW, "K4 ist die Motorsäge")


func test_mood_follows_progress() -> void:
	var env: Environment = world.environment.environment
	world._process(0.016)
	var sat_start: float = env.adjustment_saturation
	assert_true(env.adjustment_enabled, "Sättigung wird gesteuert")
	assert_almost_eq(sat_start, WorldMood.SATURATION_START, 1e-3)
	var fog_start: Color = env.fog_light_color
	GameManager.session.state.felled = 1e10
	world.sync(true)
	world._process(0.016)
	var m: WorldMood = WorldMood.compute(1e10, GameManager.defs.target_trees)
	assert_almost_eq(world.look.mood.progress, m.progress, 1e-9)
	assert_lt(env.adjustment_saturation, sat_start, "später entsättigt")
	assert_ne(env.fog_light_color, fog_start, "Smog färbt den Dunst")
	assert_lt(m.sun_energy_scale, 1.0, "Sonne schwächer im Dunst")


func test_forest_click_from_height_makes_smoke() -> void:
	GameManager.session.state.felled = 6e5
	world.sync(true)
	world.rig.set_look(0.0, deg_to_rad(-35.0))
	var center: Vector2 = _cam().get_viewport().get_visible_rect().size * 0.5
	var before: int = GameManager.session.state.clicks
	if world.click_at(center):
		assert_gt(GameManager.session.state.clicks, before)
		assert_ne(world.rig.shake_angles(), Vector3.ZERO, "leichter Wackler auch aus der Höhe")
	assert_eq(world.effects.falling_count(), 0, "ab Stufe 3 keine Einzelbäume")


func test_lod_toggle_refreshes_near_trees_at_once() -> void:
	world._process(0.016)
	assert_gt(world.renderer._near_ids.size(), 0, "zu Fuß: Nah-Modelle aktiv")
	world.renderer.set_lod_enabled(false)
	assert_eq(world.renderer._near_ids.size(), 0, "ohne LOD sofort keine Nah-Modelle")
	world.renderer.set_lod_enabled(true)
	assert_gt(world.renderer._near_ids.size(), 0, "mit LOD sofort wieder da")

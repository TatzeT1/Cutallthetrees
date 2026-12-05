extends GutTest
## Personal auf der großen Karte (M6 Teil 3): Raster-Rechnung ([MapStaffTool]), Reiter „Personal“,
## Liste ([StaffPanel]), Rechteck aufziehen, Annahme anklicken, Rechtsklick beendet Einsätze,
## Texte in DE und EN.

var host: Control
var view: MapView


func before_all() -> void:
	MapTexture.enabled = false


func after_all() -> void:
	MapTexture.enabled = true


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	GameManager.defs.base.enforce_rooms = false
	var st: GameState = GameManager.session.state
	st.capital = 1.0e9
	st.bought["p5"] = 10
	st.bought["p6"] = 5
	st.felled = 1.0e6
	st.refinement_level = 1
	host = Control.new()
	host.size = Vector2(1280, 720)
	add_child_autofree(host)
	view = MapView.new()
	host.add_child(view)
	view.size = Vector2(1280, 720)
	view.provider = _snapshot


func after_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()


func _snapshot() -> MapModel.Snapshot:
	var inp: MapModel.Inputs = MapModel.Inputs.new()
	inp.player = Vector2(40.0, 20.0)
	inp.front_rho = 150.0
	inp.conc_rho = 1100.0
	inp.own_player = GameManager.local_player()
	return MapModel.collect(GameManager.session, inp)


func _mouse(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = pressed
	view.canvas._gui_input(e)


func _move(at: Vector2) -> void:
	var e: InputEventMouseMotion = InputEventMouseMotion.new()
	e.position = at
	view.canvas._gui_input(e)


func _open_staff() -> void:
	view.set_open(true)
	view.set_staff_mode(true)
	view.canvas.set_view(Vector2.ZERO, 1.0)


func _assign_button(kind: String) -> Button:
	return view.staff_panel.find_child("Assign_" + kind, true, false) as Button


# --- Rechnung -----------------------------------------------------------------------------------


func test_snap_rounds_to_the_two_meter_grid_and_limits_the_sides() -> void:
	var c: MapStaffTool.Cells = MapStaffTool.snap(Vector2(3.1, 5.0), Vector2(9.9, -3.0), 2.0, 64)
	assert_eq([c.cx0, c.cz0, c.cx1, c.cz1], [1, -2, 4, 2])
	assert_eq(c.rect, Rect2(2.0, -4.0, 8.0, 10.0))
	assert_false(c.clamped)
	var big: MapStaffTool.Cells = MapStaffTool.snap(Vector2.ZERO, Vector2(900.0, 40.0), 2.0, 64)
	assert_eq(big.width(), 64)
	assert_true(big.clamped)
	assert_eq(big.cx0, 0, "vom Startpunkt aus gekürzt")
	var back: MapStaffTool.Cells = MapStaffTool.snap(Vector2.ZERO, Vector2(-900.0, 0.0), 2.0, 64)
	assert_eq(back.cx1, 0)
	assert_eq(back.width(), 64)
	var far: MapStaffTool.Cells = MapStaffTool.snap(
		Vector2(1.0e6, 0.0), Vector2(1.0e6, 0.0), 2.0, 64
	)
	assert_eq(far.cx0, StaffRoster.MAX_CELL, "Grenze der Karte")


# --- Reiter und Liste ---------------------------------------------------------------------------


func test_staff_tab_shows_the_list_instead_of_the_palette() -> void:
	view.set_open(true)
	assert_false(view.staff_mode)
	assert_true(view.palette.visible)
	view.set_staff_mode(true)
	assert_true(view.staff_panel.visible)
	assert_false(view.palette.visible)
	var t: String = view.staff_panel.all_text()
	assert_string_contains(t, "Personalkörper")
	assert_string_contains(t, "Tagelöhner", "bestehende Crews erscheinen")
	assert_string_contains(t, "Werkschutz", "Werks-Personal erscheint")
	assert_string_contains(t, "Keine Einsätze")
	view.set_staff_mode(false)
	assert_true(view.palette.visible)
	view.set_open(false)
	assert_false(view.staff_mode, "Schließen setzt den Reiter zurück")


func test_p_key_opens_the_map_on_the_staff_tab() -> void:
	assert_true(InputMap.has_action(MapView.ACTION_STAFF))
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_P
	assert_true(InputMap.event_is_action(ev, MapView.ACTION_STAFF), "P ist belegt")
	for a: String in InputMap.get_actions():
		if a != MapView.ACTION_STAFF and not a.begins_with("ui_"):
			assert_false(InputMap.event_is_action(ev, a), "P kollidiert mit " + a)


func test_hire_button_pays_and_locked_roles_are_disabled() -> void:
	_open_staff()
	var hire: Button = view.staff_panel.find_child("Hire_dispatcher", true, false) as Button
	assert_not_null(hire)
	assert_false(hire.disabled)
	var before: float = GameManager.session.state.capital
	hire.pressed.emit()
	assert_lt(GameManager.session.state.capital, before)
	assert_eq(GameManager.session.state.progress.roster.hired_count("dispatcher"), 1)
	var wild: Button = view.staff_panel.find_child("Hire_pr", true, false) as Button
	assert_true(wild.disabled, "PR erst ab dem Harvester")
	assert_string_contains(wild.text, "ab ")


# --- Karte --------------------------------------------------------------------------------------


func test_drag_a_rectangle_assigns_the_armed_crew() -> void:
	_open_staff()
	var assign: Button = _assign_button("p5")
	assert_not_null(assign)
	assign.pressed.emit()
	assert_eq(view.staff_panel.armed, "p5")
	assert_eq(view.canvas.staff_target, DefsStaff.TARGET_ZONE)
	assert_string_contains(view.text(), "Rechteck aufziehen")
	var a: Vector2 = view.canvas.to_screen(Vector2(100.0, 100.0))
	var b: Vector2 = view.canvas.to_screen(Vector2(140.0, 120.0))
	_mouse(a, MOUSE_BUTTON_LEFT, true)
	_move(b)
	assert_true(view.canvas.staff_preview.has_area(), "Vorschau beim Ziehen")
	watch_signals(view)
	_mouse(b, MOUSE_BUTTON_LEFT, false)
	assert_signal_emitted(view, "staff_rect_picked")
	var roster: StaffRoster = GameManager.session.state.progress.roster
	assert_eq(roster.count(), 1)
	var asg: StaffRoster.Assignment = roster.all()[0]
	assert_eq(asg.kind, "p5")
	assert_eq(asg.n, 10, "alle freien Köpfe")
	assert_eq(asg.world_rect(2.0), Rect2(100.0, 100.0, 42.0, 22.0))
	assert_eq(view.canvas.snap.staff_zones.size(), 1, "Zone wird gezeichnet")
	assert_eq(view.staff_panel.armed, "", "alle Köpfe verplant: Auswahl endet")
	assert_false(view.canvas.staff_preview.has_area())


func test_right_click_on_a_zone_ends_the_deployment() -> void:
	_open_staff()
	var s: GameSession = GameManager.session
	assert_true(
		(
			s
			. apply(
				GameCommand.staff_assign(
					"p5", 3, "clear", {"cx0": 50, "cz0": 50, "cx1": 70, "cz1": 60}
				)
			)
			. ok
		)
	)
	view.refresh()
	view.staff_panel.arm("p5")
	var at: Vector2 = view.canvas.to_screen(Vector2(130.0, 110.0))
	assert_eq(view.canvas.snap.staff_zones.size(), 1)
	assert_eq(view.canvas.staff_target, DefsStaff.TARGET_ZONE)
	_mouse(at, MOUSE_BUTTON_RIGHT, true)
	assert_eq(s.state.progress.roster.count(), 0)
	assert_eq(view.canvas.snap.staff_zones.size(), 0)


func test_stepper_limits_heads_and_inactive_zones_say_why() -> void:
	_open_staff()
	var minus: Button = view.staff_panel.find_child("Minus_p5", true, false) as Button
	minus.pressed.emit()
	minus = view.staff_panel.find_child("Minus_p5", true, false) as Button
	minus.pressed.emit()
	_assign_button("p5").pressed.emit()
	var a: Vector2 = view.canvas.to_screen(Vector2(0.0, 0.0))
	var b: Vector2 = view.canvas.to_screen(Vector2(20.0, 20.0))
	_mouse(a, MOUSE_BUTTON_LEFT, true)
	_mouse(b, MOUSE_BUTTON_LEFT, false)
	var roster: StaffRoster = GameManager.session.state.progress.roster
	assert_eq(roster.all()[0].n, 8, "Stepper: 10 − 2 Köpfe")
	var zone: MapModel.Zone = view.canvas.snap.staff_zones[0]
	assert_false(zone.active, "Mitte des Rodungsfelds: kein Rodungsrand")
	assert_string_contains(view.staff_panel.all_text(), "wirkt nicht: nicht am Rodungsrand")


func test_assign_to_an_intake_by_clicking_it() -> void:
	var s: GameSession = GameManager.session
	s.state.progress.piles.crews["carrier"] = 4
	var line: FactoryChain.Line = FactoryChain.saw_line(s, 60, -38)
	assert_eq(line.error, "")
	_open_staff()
	_assign_button("carrier").pressed.emit()
	assert_eq(view.canvas.staff_target, DefsStaff.TARGET_INTAKE)
	assert_eq(view.canvas.staff_part_kind, MapModel.K_INTAKE)
	var feat: MapModel.Feature = null
	for f: MapModel.Feature in view.canvas.snap.features:
		if f.kind == MapModel.K_INTAKE:
			feat = f
	assert_not_null(feat)
	assert_eq(feat.part_id, line.intake)
	var at: Vector2 = view.canvas.to_screen(feat.pos)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	var roster: StaffRoster = s.state.progress.roster
	assert_eq(roster.count(), 1)
	assert_eq(roster.all()[0].target_id(), line.intake)
	assert_string_contains(view.staff_panel.all_text(), "wirkt")


func test_company_task_is_assigned_immediately() -> void:
	var s: GameSession = GameManager.session
	s.state.bought["p8"] = 1
	_open_staff()
	var hire: Button = view.staff_panel.find_child("Hire_pr", true, false) as Button
	hire.pressed.emit()
	_assign_button("pr").pressed.emit()
	assert_eq(s.state.progress.roster.count(), 1)
	assert_eq(view.staff_panel.armed, "")
	assert_string_contains(view.staff_panel.all_text(), "Gesamter Konzern")


func test_texts_exist_in_german_and_english() -> void:
	_open_staff()
	var de: String = view.staff_panel.all_text()
	TranslationServer.set_locale("en")
	view.staff_panel.refresh(true)
	var en: String = view.staff_panel.all_text()
	assert_string_contains(en, "Workforce")
	assert_ne(de, en)
	assert_false(en.contains("STAFF_"), "kein roher Schlüssel")
	assert_false(de.contains("STAFF_"), "kein roher Schlüssel")

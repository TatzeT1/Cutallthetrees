extends GutTest
## Große Karte (M) und Minimap im HUD (M6 Teil 4): Öffnen, Markierungen über Befehle setzen und
## löschen, Zoom und Verschieben mit der Maus, Texte in DE und EN, Anordnung der Karten ohne
## Überlappung, Minimap im HUD.

var host: Control
var view: MapView


func before_all() -> void:
	MapTexture.enabled = false


func after_all() -> void:
	MapTexture.enabled = true


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	host = Control.new()
	host.size = Vector2(1280, 720)
	add_child_autofree(host)
	view = MapView.new()
	host.add_child(view)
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


func _click(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = pressed
	view.canvas._gui_input(e)


func test_open_close_signal_and_start_state() -> void:
	watch_signals(view)
	view.set_open(true)
	assert_true(view.is_open and view.visible)
	assert_signal_emitted_with_parameters(view, "toggled", [true])
	assert_not_null(view.canvas.snap)
	assert_gt(view.legend.row_count(), 3, "Legende: Du, Front, Grenze, Basislager …")
	assert_eq(view.canvas.selected_kind, "", "ohne Auswahl wird nichts gesetzt")
	view.set_open(false)
	assert_false(view.visible)


func test_toggle_key_opens_and_esc_closes() -> void:
	assert_true(InputMap.has_action("toggle_map"), "Aktion toggle_map")
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_M
	ev.pressed = true
	assert_true(InputMap.event_is_action(ev, "toggle_map"), "M ist belegt")
	view._unhandled_key_input(ev)
	assert_true(view.is_open)
	var esc: InputEventKey = InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	view._unhandled_key_input(esc)
	assert_false(view.is_open, "Esc schließt")
	view.can_open = func() -> bool: return false
	view._unhandled_key_input(ev)
	assert_false(view.is_open, "gesperrt: M öffnet nicht")


func test_place_and_remove_markers_through_commands() -> void:
	view.set_open(true)
	await wait_process_frames(2)
	var marks: MapMarkers = GameManager.session.state.progress.markers
	view.palette.select("cut")
	assert_eq(view.canvas.selected_kind, "cut")
	var center: Vector2 = view.canvas.size * 0.5
	_click(center, MOUSE_BUTTON_LEFT, true)
	_click(center, MOUSE_BUTTON_LEFT, false)
	assert_eq(marks.count(), 1, "Linksklick setzt die gewählte Art")
	assert_eq(marks.all()[0].kind, "cut")
	assert_almost_eq(marks.all()[0].pos().x, view.canvas.center.x, 0.1)
	assert_eq(view.canvas.markers.size(), 1, "Karte zeigt sie sofort")
	_click(center, MOUSE_BUTTON_LEFT, true)
	_click(center, MOUSE_BUTTON_LEFT, false)
	assert_eq(marks.count(), 1, "zweite Marke am selben Ort wird abgelehnt")
	assert_true(view.text().contains(tr("MAP_ERR_CLOSE")), "Rückmeldung")
	# Rechtsklick auf die Spitze der Nadel löscht.
	_click(center, MOUSE_BUTTON_RIGHT, true)
	assert_eq(marks.count(), 0)
	view.palette._on_row("cut")
	assert_eq(view.canvas.selected_kind, "", "zweiter Klick auf die Art hebt die Auswahl auf")
	_click(center, MOUSE_BUTTON_LEFT, true)
	_click(center, MOUSE_BUTTON_LEFT, false)
	assert_eq(marks.count(), 0, "ohne Art setzt der Klick nichts")


func test_wheel_zooms_around_the_pointer_and_drag_pans() -> void:
	view.set_open(true)
	await wait_process_frames(2)
	var c: MapCanvas = view.canvas
	var anchor: Vector2 = Vector2(300.0, 200.0)
	var before: Vector2 = c.to_world(anchor)
	var mpp0: float = c.mpp
	_click(anchor, MOUSE_BUTTON_WHEEL_UP, true)
	assert_lt(c.mpp, mpp0, "Mausrad nach vorn: näher heran")
	assert_almost_eq(c.to_world(anchor).x, before.x, 0.01, "Punkt unter dem Zeiger bleibt")
	var at: Vector2 = c.center
	_click(Vector2(400.0, 400.0), MOUSE_BUTTON_LEFT, true)
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.position = Vector2(460.0, 400.0)
	mm.relative = Vector2(60.0, 0.0)
	c._gui_input(mm)
	_click(Vector2(460.0, 400.0), MOUSE_BUTTON_LEFT, false)
	assert_lt(c.center.x, at.x, "nach rechts ziehen schiebt die Karte nach rechts")
	assert_eq(GameManager.session.state.progress.markers.count(), 0, "Ziehen setzt keine Marke")
	view.center_on_player()
	assert_eq(c.center, Vector2(40.0, 20.0))


func test_texts_are_translated_and_cards_do_not_overlap() -> void:
	var bad: PackedStringArray = []
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		host.size = screen
		for locale: String in ["de", "en"]:
			TranslationServer.set_locale(locale)
			view.set_open(true)
			view.palette.select("avoid")
			await wait_process_frames(2)
			var txt: String = view.text()
			assert_false(txt.contains("MAP_"), "unübersetzter Key: %s" % txt)
			assert_ne(txt, "")
			var cards: Array[Control] = [
				view.get_node("TitleCard") as Control,
				view.legend,
				view.palette,
				view.get_node("ScaleCard") as Control,
				view.get_node("HintCard") as Control,
				view.get_node("ZoomRow") as Control,
			]
			for i: int in cards.size():
				var r: Rect2 = cards[i].get_global_rect()
				var tag: String = "%s %dx%d %s" % [cards[i].name, screen.x, screen.y, locale]
				if r.position.x < 0.0 or r.position.y < 0.0:
					bad.append("%s: links/oben außerhalb %s" % [tag, r])
				if r.end.x > screen.x + 0.5 or r.end.y > screen.y + 0.5:
					bad.append("%s: rechts/unten außerhalb %s" % [tag, r])
				for j: int in range(i + 1, cards.size()):
					if r.intersects(cards[j].get_global_rect()):
						bad.append("%s überlappt %s" % [tag, cards[j].name])
			view.set_open(false)
	assert_eq(bad, PackedStringArray(), "Karten-Anordnung")


func test_minimap_in_hud_follows_player_and_setting() -> void:
	var hud: Hud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate() as Hud
	add_child_autofree(hud)
	await wait_process_frames(2)
	var mm: Minimap = hud.minimap()
	assert_not_null(mm)
	assert_true(mm.visible)
	assert_eq(mm.get_parent(), hud)
	mm.set_snapshot(_snapshot(), GameManager.session.state.progress.markers.all())
	mm.set_player(Vector2(10.0, 10.0), 1.0)
	mm.set_radius(MapUi.RADIUS_VEHICLE)
	await wait_process_frames(2)
	assert_eq(mm.radius_m, MapUi.RADIUS_VEHICLE)
	var r: Rect2 = mm.get_global_rect()
	var screen: Vector2 = hud.get_viewport_rect().size
	assert_true(Rect2(Vector2.ZERO, screen).encloses(r), "Minimap liegt im Bild")
	var tree_btn: Control = hud.get_node("TreeButton") as Control
	assert_false(r.intersects(tree_btn.get_global_rect()), "nicht auf dem Baum-Knopf")
	var menu: SettingsMenu = SettingsMenu.new()
	add_child_autofree(menu)
	watch_signals(menu)
	menu.toggle_minimap()
	assert_signal_emitted_with_parameters(menu, "minimap_changed", [false])
	assert_false(menu.minimap_on)

extends GutTest
## Ereignis-Karten (Paket Q, H2): Jede Widerstandsart bleibt in DE und EN, bei 1280x720 und
## 1920x1080, mit Ablaufzeile, Kauf-Knopf und Hinweis ganz im Bild und so breit wie geplant.

var host: Control
var panel: EventPanel


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	host = Control.new()
	add_child_autofree(host)
	panel = EventPanel.new()
	host.add_child(panel)


func after_each() -> void:
	TranslationServer.set_locale("de")
	GameManager.stop()


func test_every_resistance_card_fits_on_screen() -> void:
	var st: GameState = GameManager.session.state
	var bad: PackedStringArray = []
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		host.size = screen
		for locale: String in ["de", "en"]:
			TranslationServer.set_locale(locale)
			for kind: Defs.ResistanceKindDef in GameManager.defs.resistance.kinds:
				st.resistance_kind = ""
				assert_true(GameManager.session.sim.start_resistance(st, kind.id), kind.id)
				st.capital = 0.0
				st.inspector_visible_s = 5.0
				panel.refresh()
				await get_tree().process_frame
				var r: Rect2 = panel.cards_rect()
				var tag: String = "%s %s %dx%d" % [kind.id, locale, screen.x, screen.y]
				if r.end.x > screen.x + 0.5 or r.position.x < 0.0:
					bad.append("%s: %s außerhalb" % [tag, r])
				if r.size.x > EventPanel.PANEL_WIDTH + 0.5:
					bad.append("%s: %.0f px breit" % [tag, r.size.x])
	assert_true(panel.is_resistance_shown())
	assert_eq(bad, PackedStringArray(), "Karten ragen aus dem Bild")


## R3-02: Die Aufgabenliste rückt unter die offene Kartenspalte statt darüber zu liegen.
func test_task_list_dodges_cards() -> void:
	host.size = Vector2(1280, 720)
	GameManager.session.state.inspector_visible_s = 5.0
	panel.refresh()
	var list: FactoryTaskList = FactoryTaskList.new()
	host.add_child(list)
	list.cards = panel
	await get_tree().process_frame
	await get_tree().process_frame
	list._dodge_cards()
	assert_gt(list.top_px(), FactoryTaskList.TOP, "unter den Karten")
	assert_gte(list.top_px(), panel.cards_bottom() + 8.0 - 0.5)
	assert_lt(list.top_px(), 400.0, "eine Karte: Liste bleibt im Bild")
	GameManager.session.state.inspector_visible_s = 0.0
	GameManager.session.state.inspector_next_s = 1000.0
	panel.refresh()
	await get_tree().process_frame
	list._dodge_cards()
	assert_eq(list.top_px(), FactoryTaskList.TOP, "ohne Karten wieder oben")

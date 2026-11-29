extends GutTest
## Shop-Panel (Szene): zeigt die Zeilen des ShopModel, kauft über Buttons, Kaufmenge,
## Einklappen per Button und Taste B, Entweder-oder-Karte. Neues Spiel ohne Speichern.

var panel: ShopPanel


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	panel = (load("res://scenes/ui/shop_panel.tscn") as PackedScene).instantiate() as ShopPanel
	add_child_autofree(panel)
	await wait_process_frames(2)


func after_each() -> void:
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _button_of(row: Control) -> Button:
	return row.find_children("*", "Button", true, false)[0] as Button


func test_new_game_lists_first_producer_and_locked_teaser() -> void:
	panel.refresh()
	assert_not_null(panel.producer_view("p1"))
	assert_not_null(panel.producer_view("p2"), "nächster Produzent als gesperrter Ausblick")
	assert_null(panel.producer_view("p3"))
	assert_true(_button_of(panel.producer_view("p2")).disabled)


func test_buy_button_buys_and_emits_purchased() -> void:
	_state().capital = 1000.0
	panel.refresh()
	watch_signals(GameManager)
	var b: Button = _button_of(panel.producer_view("p1"))
	assert_false(b.disabled)
	b.pressed.emit()
	assert_eq(_state().get_bought("p1"), 1)
	assert_signal_emitted(GameManager, "purchased")
	assert_not_null(panel.producer_view("p3"), "p2 freigeschaltet: p3 erscheint als Ausblick")


func test_tooltip_contains_cost_and_effect() -> void:
	_state().capital = 1000.0
	panel.refresh()
	var row: ShopProducerRow = panel.producer_view("p1")
	var fmt: NumberFormat = GameManager.number_format
	var cost: float = GameManager.session.eco.producer_cost(_state(), "p1", 1)
	assert_string_contains(row.tooltip_text, fmt.money(cost))
	assert_string_contains(row.tooltip_text, tr("PROD_P1_DESC"))
	var tip: Label = row._make_custom_tooltip(row.tooltip_text) as Label
	assert_not_null(tip, "Tooltip mit Umbruch")
	assert_eq(tip.text, row.tooltip_text)
	tip.free()


func test_buy_mode_buttons_switch_amount() -> void:
	_state().capital = 1e6
	panel.set_buy_mode(10)
	assert_eq(GameManager.session.shop.buy_mode, 10)
	_button_of(panel.producer_view("p1")).pressed.emit()
	assert_eq(_state().get_bought("p1"), 10)
	panel.set_buy_mode(Economy.BUY_MAX)
	var expected: int = GameManager.session.eco.max_buyable(_state(), "p1")
	_button_of(panel.producer_view("p1")).pressed.emit()
	assert_eq(_state().get_bought("p1"), 10 + expected)


func test_upgrade_tab_buys_tool() -> void:
	_state().capital = 1000.0
	panel.show_tab(ShopPanel.TAB_UPGRADES)
	var row: ShopUpgradeRow = panel.upgrade_view(ShopModel.KIND_TOOL, "k2")
	assert_not_null(row, "nächstes Werkzeug im Upgrade-Reiter")
	_button_of(row).pressed.emit()
	assert_eq(_state().tool_level, 1)
	assert_null(panel.upgrade_view(ShopModel.KIND_TOOL, "k2"), "gekauft: Zeile weg")


func test_upgrade_rows_show_corporate_kind_and_ladder_step() -> void:
	TranslationServer.set_locale("de")
	_state().capital = 1000.0
	_state().bought["p1"] = 1
	panel.show_tab(ShopPanel.TAB_UPGRADES)
	var tool: ShopUpgradeRow = panel.upgrade_view(ShopModel.KIND_TOOL, "k2")
	var tool_kind: Label = tool.find_children("*", "Label", true, false)[0] as Label
	assert_eq(tool_kind.text, "Werkzeug  ·  Stufe 2 von 4")
	var upg: ShopUpgradeRow = panel.upgrade_view(ShopModel.KIND_UPGRADE, "p1_m1")
	var upg_kind: Label = upg.find_children("*", "Label", true, false)[0] as Label
	assert_eq(upg_kind.text, "Verbesserung", "P1-Upgrades: unterste Konzernsprech-Stufe")


func test_p10_tooltip_names_replication_and_live_only() -> void:
	TranslationServer.set_locale("de")
	for p: Defs.ProducerDef in GameManager.defs.producers:
		_state().bought[p.id] = 1
	panel.refresh()
	var row: ShopProducerRow = panel.producer_view("p10")
	assert_not_null(row)
	assert_string_contains(row.tooltip_text, "verdoppelt sich alle 30")
	assert_string_contains(row.tooltip_text, tr("SHOP_TT_LIVE_ONLY"))
	assert_false(panel.producer_view("p1").tooltip_text.contains(tr("SHOP_TT_LIVE_ONLY")))


func test_choice_card_choose_locks_other() -> void:
	var c: Defs.ChoiceDef = GameManager.defs.choices[0]
	_state().bought[c.req_producer] = c.req_count
	for i: int in GameManager.defs.producer_index(c.req_producer):
		_state().bought[GameManager.defs.producers[i].id] = 1
	_state().capital = c.options[0].cost * 2.0
	panel.show_tab(ShopPanel.TAB_CHOICES)
	var card: ShopChoiceCard = panel.choice_view(c.id)
	assert_not_null(card)
	var a: ShopChoiceCard.OptionView = card.option_view(c.options[0].id)
	var b: ShopChoiceCard.OptionView = card.option_view(c.options[1].id)
	assert_false(a.button.disabled)
	a.button.pressed.emit()
	assert_eq(_state().choices.get(c.id, "") as String, c.options[0].id)
	# Die Reihenfolge der Karten ändert sich (entschiedene ans Ende): neu holen.
	card = panel.choice_view(c.id)
	a = card.option_view(c.options[0].id)
	b = card.option_view(c.options[1].id)
	assert_false(a.button.visible, "nach der Wahl keine Buttons mehr")
	assert_true(b.badge.visible)
	assert_eq(b.badge.text, tr("SHOP_CHOICE_LOCKED"))


func test_collapse_and_expand() -> void:
	var body: Control = panel.get_node("%ShopBody") as Control
	var tab: Button = panel.get_node("%ShopTab") as Button
	assert_true(panel.is_open, "zu Beginn offen")
	(panel.get_node("%CollapseButton") as Button).pressed.emit()
	assert_false(panel.is_open)
	assert_false(body.visible)
	assert_true(tab.visible)
	_state().capital = 1000.0
	panel.refresh()
	assert_string_contains(tab.text, "(", "Abzeichen mit Anzahl bezahlbarer Angebote")
	tab.pressed.emit()
	assert_true(panel.is_open)
	assert_true(body.visible)


func test_key_tab_toggles() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.pressed = true
	assert_true(ev.is_action_pressed(ShopPanel.ACTION_TOGGLE), "Aktion in project.godot")
	panel._unhandled_key_input(ev)
	assert_false(panel.is_open)
	panel._unhandled_key_input(ev)
	assert_true(panel.is_open)


func test_no_untranslated_keys_visible() -> void:
	_state().capital = 1e9
	for p: Defs.ProducerDef in GameManager.defs.producers:
		_state().bought[p.id] = 30
	for tab: int in [ShopPanel.TAB_PRODUCERS, ShopPanel.TAB_UPGRADES, ShopPanel.TAB_CHOICES]:
		panel.show_tab(tab)
		await wait_process_frames(1)
		for l: Node in panel.find_children("*", "Label", true, false):
			if l.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
				continue  # Szenen-Labels übersetzt die Engine beim Zeichnen.
			var text: String = (l as Label).text
			assert_false(
				RegEx.create_from_string("^[A-Z][A-Z0-9_]{3,}$").search(text) != null,
				"kein roher Key sichtbar: %s" % text
			)

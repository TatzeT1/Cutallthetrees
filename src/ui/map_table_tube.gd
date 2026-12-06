class_name MapTableTube
extends RefCounted
## Karte „Röhre: Durchsatz“ im Kartentisch-Fenster ([MapTableOverlay], `docs/PLAN_BASIS.md` 4.3):
## zeigt Ausbaustufe, Durchsatz und Puffer der Röhre und kauft die nächste Stufe über den Befehl
## `tube_upgrade` ([TubeUpgrade]). Liest nur über [TubeUpgrade.info]; die Karte fehlt, wenn die
## Partie keine Röhre kennt.


## Baut die Karte; [param on_bought] wird nach einem Kauf gerufen (Fenster neu aufbauen).
static func build(s: GameSession, on_bought: Callable) -> Control:
	if not s.defs.tube.enabled:
		return null
	var fmt: NumberFormat = GameManager.number_format
	var i: TubeUpgrade.Info = TubeUpgrade.info(s.defs, s.state)
	var card: PanelContainer = PanelContainer.new()
	card.name = "TubeCard"
	card.add_theme_stylebox_override(
		"panel", ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 14, 3)
	)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var head: Label = ToonTheme.label(22, ToonTheme.COLOR_TEXT, true, 700)
	head.name = "Name"
	head.text = _t("TABLE_TUBE_TITLE")
	info.add_child(head)
	var stage: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	stage.name = "Stage"
	stage.text = _t("TABLE_TUBE_STAGE") % [str(i.level), str(i.max_level)]
	info.add_child(stage)
	var now: Label = ToonTheme.label(14, ToonTheme.COLOR_TEXT, true)
	now.name = "Now"
	now.text = (
		_t("TABLE_TUBE_NOW")
		% [fmt.number(i.stems_per_min), fmt.integer(i.buffer_lots), fmt.integer(i.filled_lots)]
	)
	info.add_child(now)
	var more: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	more.name = "Next"
	if i.maxed:
		more.text = _t("TABLE_TUBE_MAXED")
	else:
		more.text = (
			_t("TABLE_TUBE_NEXT")
			% [fmt.number(i.next_stems_per_min), fmt.integer(i.next_buffer_lots)]
		)
	info.add_child(more)
	if s.state.works == null or not s.state.works.has_chute():
		var note: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true)
		note.name = "NoChute"
		note.text = _t("TABLE_TUBE_NO_CHUTE")
		info.add_child(note)
	if not i.maxed:
		var b: Button = ToonTheme.buy_button(240.0, ToonTheme.COLOR_LEAF)
		b.name = "TubeBuy"
		b.text = _t("TABLE_TUBE_BUY") % fmt.money(i.cost)
		b.disabled = not i.affordable
		ToonTheme.wrap_button(b)
		b.custom_minimum_size.x = 240.0
		b.pressed.connect(
			func() -> void:
				GameManager.submit(GameCommand.tube_upgrade())
				if on_bought.is_valid():
					on_bought.call()
		)
		row.add_child(b)
	return card


static func _t(key: String) -> String:
	return TranslationServer.translate(key)

class_name BuildUi
extends Control
## Oberfläche des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2, 7.8): Hotbar unten
## ([BuildHotbar]), Schild am Ghost ([BuildTag]), Bau-HUD links ([BuildPanel]), Tastenhilfe,
## Meldungen oben, Tutorial rechts und die Werks-Karte ([WorksCard]). Sichtbar nur im
## Bau-Modus ([BuildMode]); die Karte legt die Welt still, solange sie offen ist
## ([method blocks_world]). Die Hauptszene hängt sich mit [method attach] ein.

## Sekunden, die eine Meldung steht.
const FLASH_S: float = 3.2
## Abstand (s) der Neuberechnung des Bau-HUDs (Strom, Engpass).
const STATS_S: float = 0.4
## Abstand des Schilds zur Bildmitte (px).
const TAG_OFFSET: Vector2 = Vector2(46.0, 30.0)
const KEY_ROWS: Array[Array] = [
	["", "BUILD_KEY_PLACE"],
	["R", "BUILD_KEY_ROTATE"],
	["Q", "BUILD_KEY_PIPETTE"],
	["X", "BUILD_KEY_DEMOLISH"],
	["Strg+Z", "BUILD_KEY_UNDO"],
	["Strg+C", "BUILD_KEY_COPY"],
	["Strg+V", "BUILD_KEY_PASTE"],
	["E", "BUILD_KEY_CARD"],
	["B", "BUILD_KEY_EXIT"],
]

var build: BuildMode = null
var hotbar: BuildHotbar = null
var tag: BuildTag = null
var panel: BuildPanel = null
var card: WorksCard = null
## Letzte Meldung (Tests).
var flash_text: String = ""
## true: Tutorial für diese Sitzung ausgeblendet (Entf).
var tutorial_dismissed: bool = false
## Schon gezeigt: „Optimierungspotenzial“ beim ersten Stau.
var jam_shown: bool = false
## Kennzahlen des Bau-HUDs (zuletzt gerechnet).
var stats: BuildHudModel.Stats = BuildHudModel.Stats.new()

var _legend: PanelContainer
var _flash: PanelContainer
var _flash_label: Label
var _flash_glyph: BuildGlyph
var _flash_left: float = 0.0
var _tutorial: PanelContainer
var _tut_step: Label
var _tut_text: Label
var _tut_step_no: int = 0
var _stats_clock: float = 0.0


## Baut Bau-Modus und Oberfläche in der Hauptszene [param main] (Welt [param world], Oberfläche
## `UI`). Gibt die Oberfläche zurück.
static func attach(main: Node, world: GameWorld) -> BuildUi:
	var mode: BuildMode = BuildMode.new()
	world.add_child(mode)
	mode.setup(world)
	var ui: BuildUi = BuildUi.new()
	main.get_node("UI").add_child(ui)
	ui.setup(mode)
	return ui


func _init() -> void:
	name = "BuildUi"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func setup(mode: BuildMode) -> void:
	build = mode
	theme = ToonTheme.theme()
	hotbar = BuildHotbar.new()
	# Unten in der Mitte: der Container richtet die Tafel am Boden aus, auch wenn sie mit der
	# Gruppe wächst und schrumpft.
	var bottom: MarginContainer = MarginContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_FULL_RECT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("margin_bottom", 14)
	add_child(bottom)
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(column)
	hotbar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(hotbar)
	tag = BuildTag.new()
	add_child(tag)
	panel = BuildPanel.new()
	add_child(panel)
	panel.position = Vector2(16.0, 170.0)
	_build_legend()
	_build_flash()
	_build_tutorial()
	card = WorksCard.new()
	card.plan_source = func() -> FactoryPlan.Result:
		return build.stats.capacity_for(GameManager.session, build.tool.works())
	add_child(card)
	build.toggled.connect(_on_toggled)
	build.feedback.connect(_on_feedback)
	build.card_requested.connect(_on_card_requested)
	card.opened.connect(_on_card_changed)
	card.closed.connect(_on_card_changed)


## true, solange die Werks-Karte die Welt stilllegt (die Hauptszene fragt das beim Schließen).
func blocks_world() -> bool:
	return card != null and card.is_open


func active() -> bool:
	return build != null and build.active


# --- Aufbau ----------------------------------------------------------------------------------


func _build_legend() -> void:
	_legend = PanelContainer.new()
	_legend.name = "Legend"
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st: StyleBoxFlat = ToonTheme.card(Color(ToonTheme.COLOR_PAPER, 0.92), 14)
	st.content_margin_left = 10.0
	st.content_margin_right = 12.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 10.0
	_legend.add_theme_stylebox_override("panel", st)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.add_child(grid)
	for row: Array in KEY_ROWS:
		var cap_text: String = row[0]
		if cap_text == "":
			var m: Label = ToonTheme.label(14, ToonTheme.COLOR_INK, false, 700)
			m.text = tr("BUILD_KEY_MOUSE")
			grid.add_child(m)
		else:
			grid.add_child(ToonTheme.key_cap(cap_text, 14))
		var text_key: String = row[1]
		var l: Label = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 600)
		l.text = tr(text_key)
		grid.add_child(l)
	add_child(_legend)
	_legend.position = Vector2(16.0, 350.0)


func _build_flash() -> void:
	_flash = PanelContainer.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 14))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.add_child(row)
	_flash_glyph = BuildGlyph.new(BuildText.GLYPH_OK, ToonTheme.COLOR_GOOD, 22.0)
	row.add_child(_flash_glyph)
	_flash_label = ToonTheme.label(19, ToonTheme.COLOR_INK, false, 700)
	row.add_child(_flash_label)
	add_child(_flash)
	_flash.visible = false
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 74
	)


func _build_tutorial() -> void:
	_tutorial = PanelContainer.new()
	_tutorial.name = "Tutorial"
	_tutorial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial.custom_minimum_size = Vector2(330, 0)
	var st: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	st.border_color = ToonTheme.COLOR_ACCENT
	_tutorial.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial.add_child(col)
	_tut_step = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	col.add_child(_tut_step)
	_tut_text = ToonTheme.label(18, ToonTheme.COLOR_INK, true, 600)
	col.add_child(_tut_text)
	var dismiss: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	dismiss.text = tr("BUILD_TUT_DISMISS")
	col.add_child(dismiss)
	add_child(_tutorial)
	_tutorial.visible = false
	_tutorial.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tutorial.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16
	)
	_tutorial.offset_top += 150.0
	_tutorial.offset_bottom += 150.0


# --- Bild ------------------------------------------------------------------------------------


func _process(delta: float) -> void:
	var on: bool = active()
	if visible != on:
		visible = on
	if not on:
		return
	var tool: BuildTool = build.tool
	if tool.session == null:
		return
	hotbar.refresh(tool)
	tag.visible = not card.is_open
	if tag.visible:
		tag.show_preview(tool.preview if tool.has_aim else null, tool)
		_place_tag()
	_stats_clock += delta
	if _stats_clock >= STATS_S:
		_stats_clock = 0.0
		stats = build.stats.stats(tool.session, tool.works(), tool.preview)
		panel.show_stats(stats, tool.works(), tool.mode == BuildTool.Mode.DEMOLISH)
		_show_net(tool.works())
		# Der Netz-Chip macht das HUD länger: die Tastenhilfe rückt darunter.
		_legend.position.y = panel.position.y + panel.get_combined_minimum_size().y + 10.0
		_update_tutorial(tool)
	if _flash_left > 0.0:
		_flash_left -= delta
		_flash.modulate.a = clampf(_flash_left / 0.5, 0.0, 1.0)
		if _flash_left <= 0.0:
			_flash.visible = false


## Netz-Chip für das Teil im Fadenkreuz (Kraftwerk, Kasten oder Maschine).
func _show_net(w: FactoryWorks) -> void:
	var info: FactoryPowerReport.NetInfo = null
	var outside: bool = false
	var part: FactoryMap.Part = w.map.part(build.hover_id) if build.hover_id >= 0 else null
	var def: DefsFactory3.PartDef = w.fd.part(part.type) if part != null else null
	if def != null and (def.is_machine() or def.is_plant() or def.kind == DefsFactory3.KIND_NODE):
		info = FactoryPowerReport.info_for_part(w.sim.power, part.id)
		outside = info == null
	panel.show_net(info, outside)


func _place_tag() -> void:
	if not tag.visible:
		return
	var p: Vector2 = size * 0.5 + TAG_OFFSET
	p.x = minf(p.x, size.x - tag.size.x - 16.0)
	p.y = minf(p.y, size.y - tag.size.y - 220.0)
	tag.position = p


## Meldung oben ([param text] = fertiger Text), [param good] = Haken statt Kreuz.
func flash(text: String, good: bool = true) -> void:
	flash_text = text
	_flash_label.text = text
	_flash_glyph.glyph = BuildText.GLYPH_OK if good else BuildText.GLYPH_BAD
	_flash_glyph.color = ToonTheme.COLOR_GOOD if good else ToonTheme.COLOR_BAD
	_flash.visible = true
	_flash.modulate.a = 1.0
	_flash_left = FLASH_S


func _update_tutorial(tool: BuildTool) -> void:
	var s: GameSession = tool.session
	var w: FactoryWorks = tool.works()
	var step: int = BuildTutorial.step(s, w)
	var shown: bool = (
		not tutorial_dismissed
		and step >= BuildTutorial.STEP_INTAKE
		and step <= BuildTutorial.STEP_STORAGE
	)
	build.marker_on = shown
	_tutorial.visible = shown
	if shown and step != _tut_step_no:
		_tut_step_no = step
		_tut_step.text = tr("BUILD_TUT_STEP") % [step, BuildTutorial.STEP_STORAGE]
		_tut_text.text = tr(BuildTutorial.text_key(step))
	if not jam_shown and BuildTutorial.has_jam(w):
		jam_shown = true
		flash(tr("BUILD_TUT_JAM"), false)


func _input(event: InputEvent) -> void:
	if not active() or card.is_open:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_DELETE:
		tutorial_dismissed = true
		_tutorial.visible = false
		build.marker_on = false
		get_viewport().set_input_as_handled()


# --- Rückmeldungen ---------------------------------------------------------------------------


func _on_toggled(on: bool) -> void:
	visible = on
	if not on and card.is_open:
		card.close()
	if on:
		_tut_step_no = 0
		_stats_clock = STATS_S


func _on_card_requested(part_id: int) -> void:
	if not card.open(part_id):
		flash(tr(BuildText.reason_key(FactoryWorks.NOT_FOUND)), false)


func _on_card_changed() -> void:
	# Maus und Welt folgen `world.input_enabled`; die Hauptszene rechnet es neu.
	var main: Node = get_parent().get_parent()
	if main.has_method("_on_dialog_closed"):
		main.call("_on_dialog_closed")
	if card.is_open:
		build.world.input_enabled = false


func _on_feedback(kind: String, res: CommandResult) -> void:
	if res == null:
		return
	var fmt: NumberFormat = GameManager.number_format
	match kind:
		"placed":
			flash(
				tr("BUILD_FB_PLACED") % [res.data.get("placed", 0), fmt.money(res.number("spent"))]
			)
		"removed":
			flash(
				(
					tr("BUILD_FB_REMOVED")
					% [res.data.get("removed", 0), fmt.money(res.number("refunded"))]
				)
			)
		"saved":
			flash(
				(
					tr("BUILD_FB_SAVED") % (int(res.number("slot")) + 1)
					if res.data.has("slot")
					else tr("BUILD_FB_SAVED_ANY")
				)
			)
		"undo":
			if res.ok:
				flash(tr("BUILD_FB_UNDO") % res.data.get("undone", 0))
			else:
				flash(tr(BuildText.reason_key(res.reason)), false)
		_:
			flash(_reject_text(res), false)


func _reject_text(res: CommandResult) -> String:
	var text: String = tr(BuildText.reason_key(res.reason))
	if res.data.has("cx"):
		text += " (%d, %d)" % [res.data["cx"], res.data["cz"]]
	var unlock: String = build.tool.last_unlock
	if res.reason == FactoryMap.LOCKED and build.tool.session != null and unlock != "":
		text += " – " + BuildText.lock_hint(build.tool.session.defs, unlock, tr)
	return text

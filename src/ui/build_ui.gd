class_name BuildUi
extends Control
## Oberfläche des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2): Schnellleiste unten
## ([BuildHotbar]), Schild am Ghost ([BuildTag]), Bau-HUD links ([BuildPanel]), Tastenhilfe rechts
## (nur über Übersetzungs-Keys), Meldungen oben, das Q-Menü ([BuildMenu]) und die Werks-Karte
## ([WorksCard]). Sichtbar nur im Bau-Modus ([BuildMode]); Menü und Karte legen die Welt still,
## solange sie offen sind ([method blocks_world]). Die Tutorial-Tafel ist mit dem Fabrik-Umbau
## (Paket A) entfallen; die Aufgabenliste kommt mit Paket B. Die Hauptszene hängt sich mit
## [method attach] ein.

## Breite der HUD-Knopfleiste unten rechts samt Rand: so weit bleibt die Schnellleiste davon weg.
const HUD_BUTTONS_W: int = 300
## Sekunden, die eine Meldung steht.
const FLASH_S: float = 3.2
## Abstand (s) der Neuberechnung des Bau-HUDs (Strom, Engpass).
const STATS_S: float = 0.4
## Abstand des Schilds zur Bildmitte (px).
const TAG_OFFSET: Vector2 = Vector2(46.0, 30.0)
## Zeilen der kompakten Tastenhilfe (Kern); F1 klappt die volle Liste [constant KEY_ROWS] auf.
const KEY_ROWS_CORE: int = 6
## Abstand (px) der Tastenhilfe zur Oberkante der Schnellleiste.
const LEGEND_GAP: float = 10.0
## Abstand der Konzernmitteilung über der Tastenhilfe (px).
const TICKER_LEGEND_GAP: float = 6.0
## Sichtbare Höhe der Konzernmitteilung bei drei Zeilen (UI-Einheiten).
const TICKER_HEIGHT: float = 165.0
## Tastenhilfe: [Tastenkappe, Text]; beide sind Übersetzungs-Keys (wörtlich, damit „keine toten
## Keys“ sie findet), die erste Zeile zeigt „Klick“ statt einer Kappe. Die ersten
## [constant KEY_ROWS_CORE] Zeilen zeigt die kompakte Hilfe, alle die volle (F1).
const KEY_ROWS: Array[Array] = [
	["", "BUILD_KEY_PLACE"],
	["BUILD_CAP_Q", "BUILD_KEY_MENU"],
	["BUILD_CAP_SLOTS", "BUILD_KEY_SLOTS"],
	["BUILD_CAP_R", "BUILD_KEY_ROTATE"],
	["BUILD_CAP_X", "BUILD_KEY_DEMOLISH"],
	["BUILD_CAP_B", "BUILD_KEY_EXIT"],
	["BUILD_CAP_MIDDLE", "BUILD_KEY_PIPETTE"],
	["BUILD_CAP_CTRL", "BUILD_KEY_CORNER"],
	["BUILD_CAP_SHIFT_WHEEL", "BUILD_KEY_LEVEL"],
	["BUILD_CAP_CTRL_WHEEL", "BUILD_KEY_RECIPE"],
	["BUILD_CAP_CTRL_Z", "BUILD_KEY_UNDO"],
	["BUILD_CAP_CTRL_C", "BUILD_KEY_COPY"],
	["BUILD_CAP_CTRL_V", "BUILD_KEY_PASTE"],
	["BUILD_CAP_E", "BUILD_KEY_CARD"],
	["BUILD_CAP_I", "BUILD_KEY_INVENTORY"],
	["BUILD_CAP_U", "BUILD_KEY_RECIPES"],
]

var build: BuildMode = null
var hotbar: BuildHotbar = null
var tag: BuildTag = null
var panel: BuildPanel = null
var card: WorksCard = null
var menu: BuildMenu = null
## Vorschaubilder für Schnellleiste und Menü.
var thumbs: BuildThumbs = null
## true: Tastenhilfe voll (F1), sonst kompakt.
var legend_full: bool = false
## Letzte Meldung (Tests).
var flash_text: String = ""
## Kennzahlen des Bau-HUDs (zuletzt gerechnet).
var stats: BuildHudModel.Stats = BuildHudModel.Stats.new()

var _legend: PanelContainer
var _legend_grid: GridContainer
var _flash: PanelContainer
var _flash_label: Label
var _flash_glyph: BuildGlyph
var _flash_left: float = 0.0
var _stats_clock: float = 0.0


## Baut Bau-Modus und Oberfläche in der Hauptszene [param main] (Welt [param world], Oberfläche
## `UI`). Gibt die Oberfläche zurück.
static func attach(main: Node, world: GameWorld) -> BuildUi:
	var mode: BuildMode = BuildMode.new()
	# Nicht unter die Welt: sie ruht (`process_mode` aus), wenn der Spieler in der Basis ist.
	main.add_child(mode)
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
	thumbs = BuildThumbs.new()
	add_child(thumbs)
	hotbar = BuildHotbar.new()
	hotbar.thumbs = thumbs
	# Unten in der Mitte: der Container richtet die Tafel am Boden aus, auch wenn sie mit der
	# Gruppe wächst und schrumpft.
	var bottom: MarginContainer = MarginContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_FULL_RECT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("margin_bottom", 14)
	# Rechts bleibt die HUD-Knopfleiste (Kennzahlen, Karte, Wachstum, Menü) frei.
	bottom.add_theme_constant_override("margin_right", HUD_BUTTONS_W)
	bottom.add_theme_constant_override("margin_left", 16)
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
	menu = BuildMenu.new()
	menu.thumbs = thumbs
	card = WorksCard.new()
	card.plan_source = func() -> FactoryPlan.Result:
		return build.stats.capacity_for(GameManager.session, build.tool.works())
	add_child(card)
	add_child(menu)
	build.toggled.connect(_on_toggled)
	build.feedback.connect(_on_feedback)
	build.card_requested.connect(_on_card_requested)
	build.menu_requested.connect(_on_menu_requested)
	card.opened.connect(_on_card_changed)
	card.closed.connect(_on_card_changed)
	menu.opened.connect(_on_card_changed)
	menu.closed.connect(_on_card_changed)
	menu.chosen.connect(_on_menu_chosen)
	menu.assigned.connect(_on_menu_assigned)


## true, solange die Werks-Karte oder das Menü die Welt stilllegt (die Hauptszene fragt das beim
## Schließen).
func blocks_world() -> bool:
	return (card != null and card.is_open) or (menu != null and menu.is_open)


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
	_legend_grid = GridContainer.new()
	_legend_grid.columns = 2
	_legend_grid.add_theme_constant_override("h_separation", 10)
	_legend_grid.add_theme_constant_override("v_separation", 1)
	_legend_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.add_child(_legend_grid)
	add_child(_legend)
	_fill_legend()
	# Links unter dem Bau-Panel; die Höhe folgt der Schnellleiste ([method _place_legend]).
	_legend.position = Vector2(16.0, 376.0)


## Füllt die Tastenhilfe neu: kompakt (Kernzeilen und F1-Hinweis) oder voll ([member legend_full]).
func _fill_legend() -> void:
	for c: Node in _legend_grid.get_children():
		_legend_grid.remove_child(c)
		c.queue_free()
	var count: int = KEY_ROWS.size() if legend_full else mini(KEY_ROWS_CORE, KEY_ROWS.size())
	for i: int in count:
		_legend_row(KEY_ROWS[i][0] as String, KEY_ROWS[i][1] as String)
	_legend_row("BUILD_CAP_F1", "BUILD_KEY_LESS" if legend_full else "BUILD_KEY_MORE")
	_legend.reset_size()


func _legend_row(cap_key: String, text_key: String) -> void:
	if cap_key == "":
		var m: Label = ToonTheme.label(14, ToonTheme.COLOR_INK, false, 700)
		m.text = tr("BUILD_KEY_MOUSE")
		_legend_grid.add_child(m)
	else:
		_legend_grid.add_child(ToonTheme.key_cap(tr(cap_key), 14))
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 600)
	l.text = tr(text_key)
	_legend_grid.add_child(l)


## F1 klappt die Tastenhilfe zwischen kompakt und voll um.
func toggle_legend() -> void:
	legend_full = not legend_full
	_fill_legend()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or not active() or menu.is_open:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_F1:
		toggle_legend()
		get_viewport().set_input_as_handled()


## Die Tastenhilfe endet über der Oberkante der Schnellleiste (bei 1280x720 sonst verdeckt sie
## Plätze); sie rückt höchstens bis unter das Bau-Panel nach oben.
func _place_legend() -> void:
	var top: float = hotbar.get_global_rect().position.y if hotbar.visible else size.y
	var y: float = top - LEGEND_GAP - _legend.size.y
	var min_y: float = 8.0 if legend_full else panel.get_rect().end.y + 8.0
	_legend.position = Vector2(16.0, maxf(y, min_y))
	_lift_ticker(_legend.position.y)


## Konzernmitteilung (Sprechblase unten links) über die Tastenhilfe heben; bei voller Tastenhilfe
## bleibt kein Platz, dann ruht sie. [param legend_top] < 0: Tastenhilfe nicht sichtbar.
func _lift_ticker(legend_top: float) -> void:
	var main: Node = get_parent().get_parent() if get_parent() != null else null
	var ticker: TickerBubble = main.get("ticker_bar") as TickerBubble if main != null else null
	if ticker == null:
		return
	if legend_top < 0.0:
		ticker.set_lift(0.0)
	else:
		# R4-10: mindestens 8 px sichtbare Luft unter dem Bau-Panel (14 wegen des
		# transparenten Blasenrands); reicht der Platz nicht, ruht die Blase.
		var room: float = legend_top - TICKER_LEGEND_GAP - panel.get_rect().end.y - 14.0
		var fit: float = room / TICKER_HEIGHT
		ticker.set_lift(
			maxf(size.y - legend_top - TICKER_LEGEND_GAP, 0.0), legend_full or fit < 0.7, fit
		)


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


# --- Bild ------------------------------------------------------------------------------------


func _process(delta: float) -> void:
	var on: bool = active()
	if visible != on:
		visible = on
	if not on:
		_lift_ticker(-1.0)
		return
	var tool: BuildTool = build.tool
	if tool.session == null:
		return
	hotbar.refresh(tool)
	# Das Menü füllt den Bildschirm: Schnellleiste, Schild und Tastenhilfe treten zurück.
	hotbar.visible = not menu.is_open
	_legend.visible = not menu.is_open
	if _legend.visible:
		_place_legend()
	else:
		_lift_ticker(-1.0)
	tag.visible = not card.is_open and not menu.is_open
	if tag.visible:
		tag.show_preview(tool.preview if tool.has_aim else null, tool)
		_place_tag()
	_stats_clock += delta
	if _stats_clock >= STATS_S:
		_stats_clock = 0.0
		stats = build.stats.stats(tool.session, tool.works(), tool.preview)
		panel.show_stats(stats, tool.works(), tool.mode == BuildTool.Mode.DEMOLISH)
		_show_net(tool.works())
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
	# Die Tastenhilfe rechts oben darf das Schild nie verdecken: dann steht es links vom Fadenkreuz.
	if _legend.visible and Rect2(p, tag.size).intersects(_legend.get_rect()):
		p.x = size.x * 0.5 - TAG_OFFSET.x - tag.size.x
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


# --- Rückmeldungen ---------------------------------------------------------------------------


func _on_toggled(on: bool) -> void:
	visible = on
	if not on and card.is_open:
		card.close()
	if not on and menu.is_open:
		menu.close()
	if on:
		_stats_clock = STATS_S


func _on_card_requested(part_id: int) -> void:
	if not card.open(part_id):
		flash(tr(BuildText.reason_key(FactoryWorks.NOT_FOUND)), false)


## Q im Bau-Modus: das Menü öffnen (oder schließen, falls es schon offen ist).
func _on_menu_requested() -> void:
	if menu.is_open:
		menu.close()
	elif active() and not card.is_open:
		menu.open(build.tool)


## Klick auf eine Menükarte: das Teil ist gewählt.
func _on_menu_chosen(type: String) -> void:
	build.tool.select_type(type)


func _on_menu_assigned(slot: int, _type: String) -> void:
	flash(tr("BUILD_MENU_ASSIGNED") % (slot + 1))


func _on_card_changed() -> void:
	# Maus und Welt folgen `world.input_enabled`; die Hauptszene rechnet es neu.
	var main: Node = get_parent().get_parent()
	if main.has_method("_on_dialog_closed"):
		main.call("_on_dialog_closed")
	if card.is_open or menu.is_open:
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
		"item":
			flash(tr("MERCHANT_USE_OK") if res.ok else tr("MERCHANT_USE_FAIL"), res.ok)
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

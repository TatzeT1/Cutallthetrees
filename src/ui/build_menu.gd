class_name BuildMenu
extends Control
## Fabrik-Umbau Paket A: Q-Menü des Bau-Modus (`docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 1), groß wie in
## Satisfactory: Reiter Produktion, Logistik, Fundamente, Strom und Blaupausen, ein Raster aus
## Karten (Vorschaubild, Name, Preis des nächsten Stücks; gesperrte Teile grau mit Schloss), rechts
## beim Überfahren Beschreibung, „braucht → liefert“ mit Rate je Minute, Strom und Größe. Klick
## wählt das Teil und schließt das Menü; eine Zahl 1 bis 0 über einer Karte legt sie auf den
## Platz der Schnellleiste. Offen ist die Maus frei und die Welt ruht (wie die Werks-Karte);
## Q oder Esc schließen. Daten liefert [BuildMenuModel], Bilder [BuildThumbs].

signal opened
signal closed
## Teil gewählt (Klick auf eine Karte).
signal chosen(type: String)
## Teil auf einen Platz der Schnellleiste gelegt (Zahl über einer Karte).
signal assigned(slot: int, type: String)

const COLUMNS: int = 4
const CARD_SIZE: Vector2 = Vector2(150, 164)
const THUMB_PX: float = 92.0
const DETAIL_WIDTH: float = 330.0

var is_open: bool = false
## Gezeigte Kategorie ([BuildPalette.CATEGORIES]) und Teil unter der Maus (Tests).
var category: int = 0
var hover_type: String = ""
## true: die Maus ändert die Detailspalte nicht (Aufnahmen, Tests).
var hover_locked: bool = false
## Karten der gezeigten Kategorie (Tests).
var cards: Array[BuildMenuModel.Card] = []
## Textzeilen der Detailspalte (Tests).
var detail_lines: PackedStringArray = []

var thumbs: BuildThumbs = null
var _tool: BuildTool = null
var _opened_frame: int = -1
var _tabs: HBoxContainer
var _grid: GridContainer
var _detail: VBoxContainer
var _hint: Label
var _card_nodes: Dictionary[String, PanelContainer] = {}


func _init() -> void:
	name = "BuildMenu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(ToonTheme.COLOR_INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 18))
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var title: Label = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("BUILD_MENU_TITLE")
	head.add_child(title)
	head.add_child(ToonTheme.key_cap(tr("BUILD_CAP_Q"), 16))
	_hint = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	_hint.text = tr("BUILD_MENU_HINT")
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_hint)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tabs)
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(body)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMNS * (CARD_SIZE.x + 8.0) + 12.0, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	var side: PanelContainer = PanelContainer.new()
	side.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 14, 3)
	st.content_margin_left = 14.0
	st.content_margin_right = 14.0
	st.content_margin_top = 12.0
	st.content_margin_bottom = 12.0
	side.add_theme_stylebox_override("panel", st)
	body.add_child(side)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(_detail)


func _ready() -> void:
	theme = ToonTheme.theme()


func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	var handled: bool = true
	if code == KEY_ESCAPE or (code == KEY_Q and Engine.get_process_frames() != _opened_frame):
		close()
	elif code == KEY_LEFT or code == KEY_RIGHT:
		set_category(posmod(category + (1 if code == KEY_RIGHT else -1), _count()))
	elif BuildKeys.slot_of(code) >= 0:
		assign_hover(BuildKeys.slot_of(code))
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		# Klick neben das Menü schließt (das Menü selbst fängt seine Klicks).
		close()
		accept_event()


func _count() -> int:
	return BuildPalette.category_count()


## Öffnet das Menü für das Werkzeug [param tool] (Kategorie des gewählten Teils zuerst).
func open(tool: BuildTool) -> bool:
	if not GameManager.is_running() or tool == null or tool.session == null:
		return false
	_tool = tool
	if thumbs == null:
		thumbs = BuildThumbs.new()
		add_child(thumbs)
	var cur: String = tool.current_type()
	category = maxi(BuildPalette.category_of(cur), 0) if cur != "" else 0
	hover_type = cur
	is_open = true
	visible = true
	_opened_frame = Engine.get_process_frames()
	_rebuild()
	opened.emit()
	return true


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


func set_category(cat: int) -> void:
	if cat < 0 or cat >= _count() or cat == category:
		return
	category = cat
	hover_type = ""
	_rebuild()


## Zahl 1 … 0 über einer Karte: das Teil unter der Maus auf Platz [param slot] legen.
func assign_hover(slot: int) -> bool:
	if hover_type == "" or _tool == null or not _tool.assign_slot(slot, hover_type):
		return false
	assigned.emit(slot, hover_type)
	_rebuild()
	return true


## Klick auf die Karte [param type]: wählen und schließen (gesperrte Teile wählt der Klick nicht;
## sie nennen rechts den Knoten, der sie freischaltet).
func choose(type: String) -> bool:
	for c: BuildMenuModel.Card in cards:
		if c.type == type and c.entry != null and c.entry.unlocked:
			chosen.emit(type)
			close()
			return true
	return false


# --- Aufbau ----------------------------------------------------------------------------------


func _session() -> GameSession:
	return GameManager.session


func _rebuild() -> void:
	var s: GameSession = _session()
	var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
	cards = BuildMenuModel.cards(s.defs, s.state, w, category)
	_build_tabs()
	_clear(_grid)
	_card_nodes.clear()
	if cards.is_empty():
		var empty: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED, true, 600)
		empty.text = (
			tr("BUILD_BP_HINT")
			if category == BuildPalette.CAT_BLUEPRINTS
			else tr("BUILD_GROUP_EMPTY")
		)
		_grid.add_child(empty)
	for c: BuildMenuModel.Card in cards:
		var node: PanelContainer = _card(c)
		_card_nodes[c.type] = node
		_grid.add_child(node)
	if hover_type == "" and not cards.is_empty():
		hover_type = cards[0].type
	_build_detail()


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _build_tabs() -> void:
	_clear(_tabs)
	for i: int in _count():
		var on: bool = i == category
		var tab: PanelContainer = PanelContainer.new()
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var st: StyleBoxFlat = ToonTheme.box(
			ToonTheme.COLOR_SUN if on else ToonTheme.COLOR_ROW,
			ToonTheme.COLOR_INK,
			10,
			3 if on else 2
		)
		st.content_margin_left = 16.0
		st.content_margin_right = 16.0
		st.content_margin_top = 5.0
		st.content_margin_bottom = 6.0
		tab.add_theme_stylebox_override("panel", st)
		var l: Label = ToonTheme.label(
			18, ToonTheme.COLOR_INK if on else ToonTheme.COLOR_MUTED, false, 700 if on else 600
		)
		l.text = tr(BuildText.category_key(BuildPalette.category_id(i)))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(l)
		tab.gui_input.connect(_on_tab_input.bind(i))
		_tabs.add_child(tab)


func _on_tab_input(event: InputEvent, cat: int) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		set_category(cat)
		accept_event()


func _card(c: BuildMenuModel.Card) -> PanelContainer:
	var e: BuildPalette.Entry = c.entry
	var picked: bool = _tool != null and _tool.current_type() == c.type
	var node: PanelContainer = PanelContainer.new()
	node.custom_minimum_size = CARD_SIZE
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if e.unlocked else Control.CURSOR_ARROW
	)
	var bg: Color = ToonTheme.COLOR_ROW if e.unlocked else ToonTheme.COLOR_ROW_LOCKED
	if picked:
		bg = ToonTheme.COLOR_ROW_CHOSEN
	var st: StyleBoxFlat = ToonTheme.box(
		bg, ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED, 12, 4 if picked else 2
	)
	st.content_margin_left = 6.0
	st.content_margin_right = 6.0
	st.content_margin_top = 6.0
	st.content_margin_bottom = 6.0
	node.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(col)
	col.add_child(_thumb(c, e.unlocked, THUMB_PX))
	var shown: String = e.label if e.label != "" else tr(e.name_key)
	var name_label: Label = ToonTheme.label(
		15 if shown.length() <= 14 else (13 if shown.length() <= 17 else 12),
		ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED,
		false,
		700
	)
	name_label.text = shown
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(CARD_SIZE.x - 14.0, 0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_label)
	col.add_child(_foot(e))
	node.gui_input.connect(_on_card_input.bind(c.type))
	node.mouse_entered.connect(_on_card_hover.bind(c.type))
	return node


func _foot(e: BuildPalette.Entry) -> HBoxContainer:
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 5)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var money: float = _session().state.capital
	if not e.unlocked:
		foot.add_child(BuildGlyph.new(BuildText.GLYPH_LOCK, ToonTheme.COLOR_LOCKED, 18.0))
	elif not e.is_blueprint():
		var affordable: bool = e.price <= money
		if not affordable:
			foot.add_child(BuildGlyph.new(BuildText.GLYPH_MONEY, ToonTheme.COLOR_BAD, 18.0))
		var price: Label = ToonTheme.label(
			15, ToonTheme.COLOR_INK if affordable else ToonTheme.COLOR_BAD, false, 600
		)
		price.text = GameManager.number_format.money(e.price) if e.price > 0.0 else tr("BUILD_FREE")
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.add_child(price)
	return foot


## Vorschaubild der Karte [param c]; ohne Bild ein Symbol (Fenster fehlt, Teil ohne Modell).
func _thumb(c: BuildMenuModel.Card, unlocked: bool, px: float) -> Control:
	var tex: Texture2D = (
		thumbs.texture(_session().defs.factory3, c.type) if thumbs != null else null
	)
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size = Vector2(px, px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var r: TextureRect = TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(px, px)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not unlocked:
			r.modulate = Color(0.62, 0.62, 0.68, 0.85)
		holder.add_child(r)
	else:
		holder.add_child(BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_LOCKED, px * 0.45))
	return holder


func _on_card_input(event: InputEvent, type: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		choose(type)
		accept_event()


func _on_card_hover(type: String) -> void:
	if not hover_locked:
		hover(type)


## Teil [param type] zeigt die Detailspalte (Maus über einer Karte, Tests, Aufnahmen).
func hover(type: String) -> void:
	if type == hover_type:
		return
	hover_type = type
	_build_detail()


func _card_of(type: String) -> BuildMenuModel.Card:
	for c: BuildMenuModel.Card in cards:
		if c.type == type:
			return c
	return null


func _build_detail() -> void:
	_clear(_detail)
	detail_lines = []
	var c: BuildMenuModel.Card = _card_of(hover_type)
	if c == null:
		return
	var s: GameSession = _session()
	var e: BuildPalette.Entry = c.entry
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_thumb(c, e.unlocked, 84.0))
	var title: Label = _line(
		22, ToonTheme.COLOR_INK, 700, e.label if e.label != "" else tr(e.name_key)
	)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.custom_minimum_size = Vector2(150, 0)
	head.add_child(title)
	_detail.add_child(head)
	if not e.unlocked:
		var hint: String = BuildText.lock_hint(s.defs, e.unlock_id, tr)
		_text(hint, 16, ToonTheme.COLOR_BAD, 700)
	elif not e.is_blueprint():
		var money: String = (
			GameManager.number_format.money(e.price) if e.price > 0.0 else tr("BUILD_FREE")
		)
		_text(tr("BUILD_MENU_NEXT_PRICE") % money, 17, ToonTheme.COLOR_INK, 700)
	var desc_key: String = BuildText.part_desc_key(c.type)
	var desc: String = tr(desc_key)
	if e.is_blueprint():
		desc = tr("BUILD_BP_PASTE_HINT")
	if desc != "" and desc != desc_key:
		_text(desc, 16, ToonTheme.COLOR_MUTED, 600)
	if c.has_flow():
		_flow_rows("BUILD_MENU_NEEDS", c.needs)
		_flow_rows("BUILD_MENU_GIVES", c.gives)
	elif (
		not e.is_blueprint()
		and c.size_m != Vector2i.ZERO
		and s.defs.factory3.part(c.type).is_machine()
	):
		_text(tr("BUILD_MENU_NO_FLOW"), 15, ToonTheme.COLOR_MUTED, 600)
	if c.power_key != "" and not e.is_blueprint():
		var kw: String = GameManager.number_format.integer(float(c.power_kw))
		var line: String = tr(c.power_key)
		_text(line % kw if line.contains("%s") else line, 16, ToonTheme.COLOR_INK, 600)
	if c.size_m != Vector2i.ZERO:
		_text(tr("BUILD_MENU_SIZE") % [c.size_m.x, c.size_m.y], 16, ToonTheme.COLOR_INK, 600)
	var at: int = _tool.slots.find(c.type) if _tool != null else -1
	if at >= 0:
		_text(tr("BUILD_MENU_SLOT_NOW") % (at + 1), 15, ToonTheme.COLOR_GOOD, 700)


func _flow_rows(caption_key: String, rows: Array[BuildMenuModel.Rate]) -> void:
	if rows.is_empty():
		return
	var s: GameSession = _session()
	var cap: Label = _line(15, ToonTheme.COLOR_MUTED, 700, tr(caption_key).to_upper())
	cap.custom_minimum_size = Vector2(0, 0)
	_detail.add_child(cap)
	for r: BuildMenuModel.Rate in rows:
		var amount: String = GameManager.number_format.compact(r.per_min)
		var good: String = tr(BuildText.item_key(r.item))
		var text: String = tr("BUILD_MENU_RATE") % [good, amount]
		_text(text, 17, ToonTheme.COLOR_INK, 700)
	if s == null:
		return


func _line(px: int, color: Color, weight: int, text: String) -> Label:
	var l: Label = ToonTheme.label(px, color, false, weight)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_lines.append(text)
	return l


func _text(text: String, px: int, color: Color, weight: int) -> void:
	var l: Label = _line(px, color, weight, text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(DETAIL_WIDTH - 32.0, 0)
	_detail.add_child(l)

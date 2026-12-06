class_name InventoryWindow
extends Control
## Kleines Inventarfenster (Playtest W6, Taste I): die Gegenstände des Spielers (gekauftes Bier,
## Zigaretten, Flachmann, Setzlinge) als Kacheln mit Anzahl, darunter die Schnellleiste 1 bis 0.
## Ein Gegenstand kommt auf einen Platz durch Ziehen, durch Anklicken und dann Klick auf den
## Platz oder durch eine Zahl 1 bis 0 über der Kachel; Rechtsklick leert einen Platz. „Benutzen“
## nimmt den Gegenstand sofort ein. Oben stehen die gekauften Werkzeuge ([ToolKit]): ein Klick
## rüstet sie aus (Befehl `tool_equip`, das aktive trägt einen Haken). Belegt
## wird nur über den Befehl `hotbar_set`, benutzt über `consume` ([GameManager.submit]); das
## Fenster hält keinen eigenen Zustand.

signal opened
signal closed

const COLUMNS: int = 5
const TILE_SIZE: Vector2 = Vector2(128, 148)
const DETAIL_WIDTH: float = 300.0
const BODY_HEIGHT: float = 340.0
const TOOL_COLUMNS: int = 6
const TOOL_TILE: Vector2 = Vector2(106, 96)

var is_open: bool = false
## Gewählter Gegenstand (ID) und der unter der Maus (Tests).
var selected: String = ""
var hover_item: String = ""
## Gegenstände, die als Kachel stehen (Tests).
var item_ids: PackedStringArray = []
## Gekaufte Werkzeuge, die als Kachel stehen (Tests).
var tool_ids: PackedStringArray = []
## Textzeilen der Detailspalte (Tests).
var detail_lines: PackedStringArray = []
var thumbs: BuildThumbs = null

var _opened_frame: int = -1
var _grid: GridContainer
var _tool_grid: GridContainer
var _items_head: Label
var _detail: VBoxContainer
var _strip: HotbarStrip
var _note: Label
var _use: Button


func _init() -> void:
	name = "InventoryWindow"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(ToonTheme.COLOR_INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: Control = Control.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var pst: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 18)
	pst.content_margin_top = 10.0
	pst.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", pst)
	center.add_child(panel)
	WindowFit.bind(self, panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var title: Label = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("INV_TITLE")
	head.add_child(title)
	head.add_child(ToonTheme.key_cap(tr("BUILD_CAP_I"), 16))
	var hint: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	hint.text = tr("INV_HINT")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(hint)
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(body)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMNS * (TILE_SIZE.x + 6.0) - 6.0, BODY_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
	var tools_head: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 700)
	tools_head.text = tr("INV_TOOLS")
	content.add_child(tools_head)
	_tool_grid = GridContainer.new()
	_tool_grid.columns = TOOL_COLUMNS
	_tool_grid.add_theme_constant_override("h_separation", 6)
	_tool_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(_tool_grid)
	_items_head = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 700)
	_items_head.text = tr("INV_ITEMS")
	content.add_child(_items_head)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(_grid)
	var side: PanelContainer = PanelContainer.new()
	side.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	var st: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 14, 3)
	st.content_margin_left = 12.0
	st.content_margin_right = 12.0
	st.content_margin_top = 10.0
	st.content_margin_bottom = 10.0
	side.add_theme_stylebox_override("panel", st)
	body.add_child(side)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(_detail)
	var cap: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 700)
	cap.text = tr("BUILD_MENU_STRIP")
	col.add_child(cap)
	_strip = HotbarStrip.new()
	_strip.alignment = BoxContainer.ALIGNMENT_BEGIN
	_strip.slot_clicked.connect(_on_slot_clicked)
	_strip.slot_dropped.connect(_on_slot_dropped)
	col.add_child(_strip)
	_note = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	_note.custom_minimum_size = Vector2(COLUMNS * (TILE_SIZE.x + 6.0) + DETAIL_WIDTH, 0)
	col.add_child(_note)


func _ready() -> void:
	theme = ToonTheme.theme()


func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_ESCAPE or (code == KEY_I and Engine.get_process_frames() != _opened_frame):
		close()
	elif BuildKeys.slot_of(code) >= 0:
		assign(BuildKeys.slot_of(code), hover_item if hover_item != "" else selected)
	elif code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META] or (code >= KEY_F1 and code <= KEY_F12):
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()
		accept_event()


func open() -> bool:
	if not GameManager.is_running():
		return false
	if thumbs == null:
		thumbs = BuildThumbs.new()
		add_child(thumbs)
	_strip.thumbs = thumbs
	is_open = true
	visible = true
	_opened_frame = Engine.get_process_frames()
	_note.text = ""
	_rebuild()
	opened.emit()
	return true


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


## Wählt den Gegenstand [param id] (Klick auf eine Kachel; Tests).
func select(id: String) -> void:
	selected = id
	hover_item = id
	_rebuild()


## Werkzeug [param id] ausrüsten (Klick auf die Kachel; Befehl `tool_equip`).
func equip(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.tool_equip(id))
	selected = id
	_note.text = tr("INV_EQUIPPED") if r.ok else tr("INV_NOT_EQUIPPABLE")
	_rebuild()
	return r.ok


## Gegenstand [param id] auf Platz [param slot] (0 bis 9) legen (Befehl `hotbar_set`).
func assign(slot: int, id: String) -> bool:
	if id == "":
		return false
	var r: CommandResult = GameManager.submit(
		GameCommand.hotbar_set(slot, HotbarSlots.item_key(id))
	)
	_note.text = tr("INV_ASSIGNED") % ((slot + 1) % 10) if r.ok else tr("INV_NOT_ASSIGNABLE")
	_rebuild()
	return r.ok


## Gegenstand [param id] einnehmen (Befehl `consume`).
func use(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.consume(id))
	_note.text = tr("MERCHANT_USE_OK") if r.ok else tr("MERCHANT_USE_FAIL")
	_rebuild()
	return r.ok


# --- Aufbau ----------------------------------------------------------------------------------


func _player() -> PlayerState:
	var gs: GameState = GameManager.session.state
	return gs.player(gs.host_player)


func _rebuild() -> void:
	var s: GameSession = GameManager.session
	var p: PlayerState = _player()
	for c: Node in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for c2: Node in _tool_grid.get_children():
		_tool_grid.remove_child(c2)
		c2.queue_free()
	tool_ids = []
	for ti: int in ToolKit.owned_list(s.state):
		if ti < s.defs.tools.size():
			tool_ids.append(s.defs.tools[ti].id)
	for tid: String in tool_ids:
		_tool_grid.add_child(_tool_tile(s, tid))
	item_ids = []
	for def: DefsProgress.ConsumableDef in s.defs.progress.consumables:
		if (p.inv.get(def.id, 0) as int) > 0:
			item_ids.append(def.id)
	if selected != "" and not item_ids.has(selected) and not tool_ids.has(selected):
		selected = ""
	if selected == "" and not item_ids.is_empty():
		selected = item_ids[0]
	if hover_item != "" and not item_ids.has(hover_item):
		hover_item = ""
	if item_ids.is_empty():
		var empty: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED, true, 600)
		empty.text = tr("INV_EMPTY")
		empty.custom_minimum_size = Vector2(COLUMNS * (TILE_SIZE.x + 6.0) - 6.0, 0)
		_grid.add_child(empty)
	for id: String in item_ids:
		_grid.add_child(_tile(s, p, id))
	_strip.armed = item_ids.has(selected)
	_strip.refresh(s.defs, s.state, p, HotbarSlots.layout(p))
	_build_detail(s, p)


func _tile(s: GameSession, p: PlayerState, id: String) -> DragTile:
	var def: DefsProgress.ConsumableDef = s.defs.progress.consumable(id)
	var on: bool = id == selected
	var tile: DragTile = DragTile.new()
	tile.drag_key = HotbarSlots.item_key(id) if def.usable() else ""
	tile.drag_label = tr(def.name_key)
	tile.custom_minimum_size = TILE_SIZE
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st: StyleBoxFlat = ToonTheme.box(
		ToonTheme.COLOR_ROW_CHOSEN if on else ToonTheme.COLOR_ROW,
		ToonTheme.COLOR_ACCENT if on else ToonTheme.COLOR_INK,
		12,
		4 if on else 2
	)
	st.content_margin_left = 5.0
	st.content_margin_right = 5.0
	st.content_margin_top = 5.0
	st.content_margin_bottom = 5.0
	tile.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(col)
	col.add_child(_icon(id, 72.0))
	var name_label: Label = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 700)
	name_label.text = tile.drag_label
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	name_label.custom_minimum_size = Vector2(TILE_SIZE.x - 12.0, 38.0)
	col.add_child(name_label)
	var count: Label = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	count.text = tr("HOTBAR_COUNT") % (p.inv.get(id, 0) as int)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(count)
	tile.gui_input.connect(_on_tile_input.bind(id))
	tile.mouse_entered.connect(func() -> void: hover_item = id)
	return tile


## Kachel eines gekauften Werkzeugs: Klick (Loslassen) rüstet es aus, das aktive trägt einen Haken.
func _tool_tile(s: GameSession, id: String) -> PanelContainer:
	var def: Defs.ToolDef = s.defs.tools[ToolKit.index_of(s.defs, id)]
	var active: bool = s.defs.tools[clampi(s.state.tool_level, 0, s.defs.tools.size() - 1)].id == id
	var tile: PanelContainer = PanelContainer.new()
	tile.name = "Tool_%s" % id
	tile.custom_minimum_size = TOOL_TILE
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st: StyleBoxFlat = ToonTheme.box(
		ToonTheme.COLOR_ROW_CHOSEN if active else ToonTheme.COLOR_ROW,
		ToonTheme.COLOR_ACCENT if active else ToonTheme.COLOR_INK,
		12,
		4 if active else 2
	)
	st.content_margin_left = 4.0
	st.content_margin_right = 4.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 4.0
	tile.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(col)
	col.add_child(_icon(id, 44.0))
	var name_label: Label = ToonTheme.label(13, ToonTheme.COLOR_INK, false, 700)
	name_label.text = tr(def.name_key)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	name_label.custom_minimum_size = Vector2(TOOL_TILE.x - 10.0, 32.0)
	col.add_child(name_label)
	if active:
		var mark: Label = ToonTheme.label(12, ToonTheme.COLOR_GOOD, false, 700)
		mark.name = "Active"
		mark.text = tr("INV_TOOL_ACTIVE")
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(mark)
	tile.gui_input.connect(_on_tool_input.bind(id))
	return tile


func _on_tool_input(event: InputEvent, id: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		equip(id)
		accept_event()


func _icon(id: String, px: float) -> Control:
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size = Vector2(px, px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = ShopArt.icon(id)
	if tex != null:
		var r: TextureRect = TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(px, px)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(r)
	else:
		holder.add_child(BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_LOCKED, px * 0.4))
	return holder


## Klick (Loslassen ohne Ziehen) wählt den Gegenstand.
func _on_tile_input(event: InputEvent, id: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		select(id)
		accept_event()


## Klick auf einen Platz: mit gewähltem Gegenstand belegen (Linksklick), Rechtsklick leert.
func _on_slot_clicked(slot: int, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		var r: CommandResult = GameManager.submit(GameCommand.hotbar_set(slot, ""))
		_note.text = tr("INV_CLEARED") % ((slot + 1) % 10) if r.ok else ""
		_rebuild()
	elif item_ids.has(selected):
		assign(slot, selected)


func _on_slot_dropped(slot: int, key: String, from_slot: int) -> void:
	var p: PlayerState = _player()
	var prev: String = HotbarSlots.layout(p)[slot]
	var r: CommandResult = GameManager.submit(GameCommand.hotbar_set(slot, key))
	if r.ok and from_slot >= 0 and prev != "" and prev != key:
		GameManager.submit(GameCommand.hotbar_set(from_slot, prev))
	_note.text = tr("INV_ASSIGNED") % ((slot + 1) % 10) if r.ok else tr("INV_NOT_ASSIGNABLE")
	_rebuild()


func _build_detail(s: GameSession, p: PlayerState) -> void:
	for c: Node in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	detail_lines = []
	_use = null
	if selected == "":
		return
	if tool_ids.has(selected):
		_build_tool_detail(s, selected)
		return
	var def: DefsProgress.ConsumableDef = s.defs.progress.consumable(selected)
	if def == null:
		return
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_icon(selected, 64.0))
	var title: Label = ToonTheme.label(22, ToonTheme.COLOR_INK, true, 700)
	title.text = tr(def.name_key)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	_detail.add_child(head)
	detail_lines.append(title.text)
	var desc: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	desc.text = tr(def.desc_key)
	desc.custom_minimum_size = Vector2(DETAIL_WIDTH - 30.0, 0)
	_detail.add_child(desc)
	detail_lines.append(desc.text)
	var slot_at: int = HotbarSlots.layout(p).find(HotbarSlots.item_key(selected))
	if def.usable():
		var line: Label = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true, 700)
		line.text = (
			tr("INV_ON_SLOT") % ((slot_at + 1) % 10) if slot_at >= 0 else tr("INV_ASSIGN_HINT")
		)
		line.custom_minimum_size = Vector2(DETAIL_WIDTH - 30.0, 0)
		_detail.add_child(line)
		detail_lines.append(line.text)
		_use = ToonTheme.buy_button(150)
		_use.text = tr("MERCHANT_USE")
		var id: String = selected
		_use.pressed.connect(func() -> void: use(id))
		_detail.add_child(_use)


func _build_tool_detail(s: GameSession, id: String) -> void:
	var def: Defs.ToolDef = s.defs.tools[ToolKit.index_of(s.defs, id)]
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_icon(id, 64.0))
	var title: Label = ToonTheme.label(22, ToonTheme.COLOR_INK, true, 700)
	title.text = tr(def.name_key)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	_detail.add_child(head)
	detail_lines.append(title.text)
	var desc: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	desc.text = tr(def.desc_key)
	desc.custom_minimum_size = Vector2(DETAIL_WIDTH - 30.0, 0)
	_detail.add_child(desc)
	detail_lines.append(desc.text)
	var on: bool = s.defs.tools[clampi(s.state.tool_level, 0, s.defs.tools.size() - 1)].id == id
	var line: Label = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true, 700)
	line.text = tr("INV_TOOL_IN_HAND") if on else tr("INV_TOOL_CLICK")
	line.custom_minimum_size = Vector2(DETAIL_WIDTH - 30.0, 0)
	_detail.add_child(line)
	detail_lines.append(line.text)

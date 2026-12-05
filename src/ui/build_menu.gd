class_name BuildMenu
extends Control
## Q-Menü des Bau-Modus (Fabrik-Umbau Paket A, Playtest W5 neu): Reiter oben (Produktion, Logistik,
## Fundamente, Strom, Blaupausen), darunter ein Kachel-Raster ohne Scrollen (Vorschaubild, Name,
## Preis des nächsten Stücks; gesperrte Teile grau mit Schloss), rechts beim Überfahren
## Beschreibung, Rezepte der Maschine (braucht → liefert, gesperrt/frei), Strom und Größe. Das
## Suchfeld oben filtert über alle Reiter (auch nach Gütern: „Brett“ findet das Sägewerk). Klick
## wählt das Teil und schließt das Menü; eine Zahl 1 bis 0 über einer Karte oder Ziehen auf einen
## Platz der Schnellleiste unten legt das Teil dorthin (Rechtsklick leert den Platz). Offen ist
## die Maus
## frei und die Welt ruht (wie die Werks-Karte); Q oder Esc schließen, U öffnet das Rezeptbuch.
## Daten liefert [BuildMenuModel], Bilder [BuildThumbs].

signal opened
signal closed
## Teil gewählt (Klick auf eine Karte).
signal chosen(type: String)
## Teil auf einen Platz der Schnellleiste gelegt (Zahl über einer Karte oder Ziehen).
signal assigned(slot: int, type: String)
## Rezeptbuch gewünscht (Knopf oder Strg+U); [param machine] = Maschine im Blick, sonst leer.
signal recipes_requested(machine: String)

const COLUMNS: int = 6
const CARD_SIZE: Vector2 = Vector2(130, 130)
const GRID_GAP: int = 6
const THUMB_PX: float = 68.0
const DETAIL_WIDTH: float = 320.0
## Zeilen, die ohne Scrollen passen (größte Kategorie: 18 Teile = 3 Zeilen).
const ROWS: int = 3

var is_open: bool = false
## Gezeigte Kategorie ([BuildPalette.CATEGORIES]) und Teil unter der Maus (Tests).
var category: int = 0
var hover_type: String = ""
## true: die Maus liegt wirklich auf einer Karte. Nur dann belegt eine Zahl den Platz mit dem Teil
## (sonst gäbe die erste Karte, die das Menü vorwählt, ihren Platz ungewollt her).
var mouse_over_card: bool = false
## true: die Maus ändert die Detailspalte nicht (Aufnahmen, Tests).
var hover_locked: bool = false
## Karten der gezeigten Kategorie bzw. der Suche (Tests).
var cards: Array[BuildMenuModel.Card] = []
## Textzeilen der Detailspalte (Tests).
var detail_lines: PackedStringArray = []

var thumbs: BuildThumbs = null
var _tool: BuildTool = null
var _opened_frame: int = -1
var _tabs: HBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _detail: VBoxContainer
var _hint: Label
var _search: LineEdit
var _strip: HotbarStrip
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
	var pst: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 18)
	pst.content_margin_top = 10.0
	pst.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", pst)
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	col.add_child(_build_head())
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tabs)
	col.add_child(_build_body())
	col.add_child(_build_strip_row())


func _build_head() -> HBoxContainer:
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title: Label = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("BUILD_MENU_TITLE")
	head.add_child(title)
	head.add_child(ToonTheme.key_cap(tr("BUILD_CAP_Q"), 16))
	_search = LineEdit.new()
	_search.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_search.placeholder_text = tr("BUILD_MENU_SEARCH")
	_search.clear_button_enabled = true
	_search.max_length = 24
	_search.custom_minimum_size = Vector2(230, 36)
	_search.add_theme_font_override("font", ToonTheme.font(600))
	_search.add_theme_font_size_override("font_size", 18)
	_search.add_theme_color_override("font_color", ToonTheme.COLOR_INK)
	_search.add_theme_color_override("font_placeholder_color", ToonTheme.COLOR_LOCKED)
	var sbox: StyleBoxFlat = ToonTheme.box(Color.WHITE, ToonTheme.COLOR_INK, 10, 3)
	sbox.content_margin_top = 4.0
	sbox.content_margin_bottom = 4.0
	_search.add_theme_stylebox_override("normal", sbox)
	var sfocus: StyleBoxFlat = ToonTheme.box(Color.WHITE, ToonTheme.COLOR_ACCENT, 10, 3)
	sfocus.content_margin_top = 4.0
	sfocus.content_margin_bottom = 4.0
	_search.add_theme_stylebox_override("focus", sfocus)
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(_on_search_submitted)
	head.add_child(_search)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	head.add_child(_recipes_button())
	# Zweizeilig statt abgeschnitten (R4-08).
	_hint = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hint.custom_minimum_size = Vector2(430, 0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.text = tr("BUILD_MENU_HINT")
	head.add_child(_hint)
	return head


## Knopf „Rezeptbuch (U)“ rechts in der Kopfzeile.
func _recipes_button() -> PanelContainer:
	var b: PanelContainer = PanelContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_SUN, ToonTheme.COLOR_INK, 10, 3)
	st.content_margin_left = 10.0
	st.content_margin_right = 12.0
	st.content_margin_top = 3.0
	st.content_margin_bottom = 4.0
	b.add_theme_stylebox_override("panel", st)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.add_child(ToonTheme.key_cap(tr("BUILD_CAP_CTRL_U"), 14))
	var l: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	l.text = tr("BUILD_MENU_RECIPES")
	row.add_child(l)
	b.gui_input.connect(
		func(ev: InputEvent) -> void:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				recipes_requested.emit(_machine_for_book())
				b.accept_event()
	)
	return b


func _build_body() -> HBoxContainer:
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(
		COLUMNS * (CARD_SIZE.x + GRID_GAP) - GRID_GAP, ROWS * (CARD_SIZE.y + GRID_GAP) - GRID_GAP
	)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", GRID_GAP)
	_grid.add_theme_constant_override("v_separation", GRID_GAP)
	_scroll.add_child(_grid)
	var side: PanelContainer = PanelContainer.new()
	side.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	var st: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 14, 3)
	st.content_margin_left = 12.0
	st.content_margin_right = 8.0
	st.content_margin_top = 10.0
	st.content_margin_bottom = 10.0
	side.add_theme_stylebox_override("panel", st)
	body.add_child(side)
	var detail_scroll: ScrollContainer = ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(detail_scroll)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 5)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_scroll.add_child(_detail)
	return body


func _build_strip_row() -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 700)
	cap.text = tr("BUILD_MENU_STRIP")
	box.add_child(cap)
	_strip = HotbarStrip.new()
	_strip.alignment = BoxContainer.ALIGNMENT_BEGIN
	_strip.slot_clicked.connect(_on_strip_clicked)
	_strip.slot_dropped.connect(_on_strip_dropped)
	box.add_child(_strip)
	return box


func _ready() -> void:
	theme = ToonTheme.theme()


func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	var typing: bool = _search.has_focus()
	var handled: bool = true
	if code == KEY_ESCAPE:
		if typing or _search.text != "":
			_clear_search()
		else:
			close()
	elif typing:
		# Das Suchfeld hat den Fokus: Zahlen, Q und Pfeile gehören ihm.
		handled = false
	elif code == KEY_Q and Engine.get_process_frames() != _opened_frame:
		close()
	elif code == KEY_U and key.ctrl_pressed:
		# Buchstaben gehören der Suche; das Rezeptbuch öffnet hier nur der Knopf oder Strg+U.
		recipes_requested.emit(_machine_for_book())
	elif (code == KEY_LEFT or code == KEY_RIGHT) and _search.text == "":
		set_category(posmod(category + (1 if code == KEY_RIGHT else -1), _count()))
	elif BuildKeys.slot_of(code) >= 0:
		assign_hover(BuildKeys.slot_of(code))
	else:
		handled = false
		# Ein Buchstabe ohne Strg beginnt die Suche (der Tastendruck landet dann im Feld).
		if key.unicode > 32 and not key.ctrl_pressed and not key.alt_pressed and code != KEY_Q:
			_search.grab_focus()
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
	_strip.thumbs = thumbs
	var cur: String = tool.current_type()
	category = maxi(BuildPalette.category_of(cur), 0) if cur != "" else 0
	hover_type = cur
	mouse_over_card = false
	_search.text = ""
	_search.release_focus()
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
	_search.release_focus()
	closed.emit()


func set_category(cat: int) -> void:
	if cat < 0 or cat >= _count() or (cat == category and _search.text == ""):
		return
	category = cat
	hover_type = ""
	_search.text = ""
	_rebuild()


## Suchtext setzen (Tests, Aufnahmen); leer = zurück zur Kategorie.
func set_search(text: String) -> void:
	_search.text = text
	hover_type = ""
	_rebuild()


## Suchtext im Feld.
func search_text() -> String:
	return _search.text


func _on_search_changed(_new_text: String) -> void:
	hover_type = ""
	_rebuild()


## Enter im Suchfeld: das erste frei geschaltete Ergebnis wählen.
func _on_search_submitted(_new_text: String) -> void:
	for c: BuildMenuModel.Card in cards:
		if c.entry != null and c.entry.unlocked:
			choose(c.type)
			return


func _clear_search() -> void:
	_search.text = ""
	_search.release_focus()
	hover_type = ""
	_rebuild()


## Zahl 1 … 0 über einer Karte: das Teil unter der Maus auf Platz [param slot] legen.
func assign_hover(slot: int) -> bool:
	if hover_type == "" or not mouse_over_card or _tool == null:
		return false
	if not _tool.assign_slot(slot, hover_type):
		return false
	assigned.emit(slot, hover_type)
	_rebuild()
	return true


## Etwas auf Platz [param slot] der Leiste gelegt (Ziehen aus dem Raster oder von einem anderen
## Platz; dann tauschen beide).
func _on_strip_dropped(slot: int, key: String, from_slot: int) -> void:
	if _tool == null:
		return
	var prev: String = _tool.slots[slot]
	if not _tool.assign_slot(slot, key):
		return
	if from_slot >= 0 and prev != "" and prev != key:
		_tool.assign_slot(from_slot, prev)
	assigned.emit(slot, key)
	_rebuild()


func _on_strip_clicked(slot: int, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT and _tool != null and _tool.clear_slot(slot):
		_rebuild()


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
	var searching: bool = _search.text.strip_edges() != ""
	if searching:
		cards = BuildMenuModel.search(s.defs, s.state, w, _search.text, tr)
	else:
		cards = BuildMenuModel.cards(s.defs, s.state, w, category)
	_build_tabs(searching)
	_clear(_grid)
	_card_nodes.clear()
	if cards.is_empty():
		var empty: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED, true, 600)
		empty.custom_minimum_size = Vector2(COLUMNS * (CARD_SIZE.x + GRID_GAP) - GRID_GAP, 0)
		if searching:
			empty.text = tr("BUILD_MENU_NO_RESULTS")
		else:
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
	_scroll.scroll_vertical = 0
	_build_detail()
	_refresh_strip()
	mouse_over_card = false
	_probe_mouse.call_deferred()


func _refresh_strip() -> void:
	if _tool == null or _tool.session == null:
		return
	var gs: GameState = _tool.session.state
	_strip.refresh(_tool.session.defs, gs, gs.player(gs.host_player), _tool.slots)


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _build_tabs(searching: bool) -> void:
	_clear(_tabs)
	for i: int in _count():
		var on: bool = i == category and not searching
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
		st.content_margin_top = 4.0
		st.content_margin_bottom = 5.0
		tab.add_theme_stylebox_override("panel", st)
		var l: Label = ToonTheme.label(
			18, ToonTheme.COLOR_INK if on else ToonTheme.COLOR_MUTED, false, 700 if on else 600
		)
		l.text = tr(BuildText.category_key(BuildPalette.category_id(i)))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(l)
		tab.gui_input.connect(_on_tab_input.bind(i))
		_tabs.add_child(tab)
	if searching:
		var found: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED, false, 700)
		found.text = tr("BUILD_MENU_RESULTS") % cards.size()
		found.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_tabs.add_child(found)


func _on_tab_input(event: InputEvent, cat: int) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		set_category(cat)
		accept_event()


func _card(c: BuildMenuModel.Card) -> PanelContainer:
	var e: BuildPalette.Entry = c.entry
	var picked: bool = _tool != null and _tool.current_type() == c.type
	var node: DragTile = DragTile.new()
	node.drag_key = "" if e.is_blueprint() else c.type
	node.drag_label = e.label if e.label != "" else tr(e.name_key)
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
	st.content_margin_left = 5.0
	st.content_margin_right = 5.0
	st.content_margin_top = 5.0
	st.content_margin_bottom = 5.0
	node.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(col)
	col.add_child(_thumb(c, e.unlocked, THUMB_PX))
	var shown: String = node.drag_label
	var name_label: Label = ToonTheme.label(
		15 if shown.length() <= 14 else (13 if shown.length() <= 17 else 12),
		ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED,
		false,
		700
	)
	name_label.text = shown
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(CARD_SIZE.x - 12.0, 0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_label)
	col.add_child(_foot(e))
	node.gui_input.connect(_on_card_input.bind(c.type))
	node.mouse_entered.connect(_on_card_hover.bind(c.type))
	node.mouse_exited.connect(_on_card_left)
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


## Klick (Loslassen ohne Ziehen) wählt; Ziehen legt auf die Schnellleiste.
func _on_card_input(event: InputEvent, type: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		choose(type)
		accept_event()


func _on_card_hover(type: String) -> void:
	mouse_over_card = true
	if not hover_locked:
		hover(type)


func _on_card_left() -> void:
	mouse_over_card = false


## Nach dem Neuaufbau: liegt die Maus (ohne Bewegung) noch auf einer Karte, bleibt sie die Karte
## unter der Maus; Godot meldet das Betreten der neuen Karten erst bei der nächsten Mausbewegung.
func _probe_mouse() -> void:
	if not is_open:
		return
	var at: Vector2 = get_viewport().get_mouse_position()
	for c: BuildMenuModel.Card in cards:
		var node: Control = _card_nodes.get(c.type) as Control
		if node != null and node.is_visible_in_tree() and node.get_global_rect().has_point(at):
			mouse_over_card = true
			hover_type = c.type
			return


## Maschine für das Rezeptbuch: das Teil unter der Maus bzw. die gewählte Karte, wenn es eine
## Maschine ist (sonst leer: Buch öffnet am Anfang).
func _machine_for_book() -> String:
	var s: GameSession = _session()
	var type: String = hover_type if mouse_over_card else ""
	if type == "" and _tool != null:
		type = _tool.current_type()
	var def: DefsFactory3.PartDef = s.defs.factory3.part(type) if type != "" else null
	return type if def != null and def.is_machine() else ""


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
	head.add_child(_thumb(c, e.unlocked, 76.0))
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
		_text(desc, 15, ToonTheme.COLOR_MUTED, 600)
	_recipe_rows(c)
	if c.power_key != "" and not e.is_blueprint():
		var kw: String = GameManager.number_format.integer(float(c.power_kw))
		var line: String = tr(c.power_key)
		_text(line % kw if line.contains("%s") else line, 15, ToonTheme.COLOR_INK, 600)
	if c.size_m != Vector2i.ZERO:
		_text(tr("BUILD_MENU_SIZE") % [c.size_m.x, c.size_m.y], 15, ToonTheme.COLOR_INK, 600)
	var at: int = _tool.slots.find(c.type) if _tool != null else -1
	if at >= 0:
		_text(tr("BUILD_MENU_SLOT_NOW") % ((at + 1) % 10), 15, ToonTheme.COLOR_GOOD, 700)


## Rezepte der Maschine (Bauteil-Karte, Playtest W4): Name, braucht → liefert je Minute, gesperrte
## mit dem Knoten, der sie freischaltet.
func _recipe_rows(c: BuildMenuModel.Card) -> void:
	var s: GameSession = _session()
	if c.entry.is_blueprint():
		return
	var list: Array[RecipeBook.Entry] = RecipeBook.for_machine(s.defs, s.state, c.type)
	if list.is_empty():
		var def: DefsFactory3.PartDef = s.defs.factory3.part(c.type)
		if def != null and def.is_machine():
			_text(tr("BUILD_MENU_NO_FLOW"), 15, ToonTheme.COLOR_MUTED, 600)
		return
	var cap: Label = _line(14, ToonTheme.COLOR_MUTED, 700, tr("BUILD_MENU_RECIPES_CAP").to_upper())
	cap.custom_minimum_size = Vector2(0, 0)
	_detail.add_child(cap)
	var fmt: NumberFormat = GameManager.number_format
	for r: RecipeBook.Entry in list:
		var name_color: Color = ToonTheme.COLOR_INK if r.unlocked else ToonTheme.COLOR_LOCKED
		_text(tr(r.name_key()), 16, name_color, 700)
		_text(RecipeBook.flow_text(r, tr, fmt.compact), 14, name_color, 600)
		if not r.unlocked:
			_text(BuildText.lock_hint(s.defs, r.unlock_id, tr), 13, ToonTheme.COLOR_BAD, 600)


func _line(px: int, color: Color, weight: int, text: String) -> Label:
	var l: Label = ToonTheme.label(px, color, false, weight)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_lines.append(text)
	return l


func _text(text: String, px: int, color: Color, weight: int) -> void:
	var l: Label = _line(px, color, weight, text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(DETAIL_WIDTH - 40.0, 0)
	_detail.add_child(l)

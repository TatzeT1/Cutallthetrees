class_name RecipeBookWindow
extends Control
## Rezeptbuch (Playtest W4, Taste N): links die Maschinen mit ihren Rezepten, rechts je Rezept
## Eingang → Ausgang mit Rate je Minute, Zyklus und Stand (freigeschaltet oder gesperrt samt dem
## Knoten, der es freischaltet). Der zweite Reiter zeigt den Produktbaum ([RecipeTreeView]): die
## Kette Stamm → Bretter → … als Knoten-Grafik; ein Klick auf ein Gut hebt seine Kette hervor.
## Offen ist die Maus frei und die Welt ruht; N oder Esc schließen. Daten: [RecipeBook],
## [RecipeGraph].

signal opened
signal closed

enum Tab { RECIPES, TREE }

const WIDTH: float = 1196.0
const LIST_WIDTH: float = 270.0
const BODY_HEIGHT: float = 500.0

var is_open: bool = false
var tab: Tab = Tab.RECIPES
## Gewählte Maschine der Rezept-Liste ("" = erste) und gewähltes Gut des Baums (Tests).
var machine: String = ""
var thumbs: BuildThumbs = null
## Textzeilen der Rezept-Seite und der Baum-Zeile (Tests).
var recipe_lines: PackedStringArray = []
var chain_text: String = ""

var _opened_frame: int = -1
var _tabs: HBoxContainer
var _summary: Label
var _body: Control
var _tree: RecipeTreeView = null
var _chain_label: Label = null


func _init() -> void:
	name = "RecipeBookWindow"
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
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(WIDTH - 32.0, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var title: Label = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("RECIPES_TITLE")
	head.add_child(title)
	head.add_child(ToonTheme.key_cap(tr("BUILD_CAP_N"), 16))
	_summary = ToonTheme.label(16, ToonTheme.COLOR_MUTED, false, 700)
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_summary)
	var hint: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	hint.text = tr("RECIPES_HINT")
	head.add_child(hint)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tabs)
	_body = Control.new()
	_body.custom_minimum_size = Vector2(0, BODY_HEIGHT)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_body)


func _ready() -> void:
	theme = ToonTheme.theme()


func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_ESCAPE or (code == KEY_N and Engine.get_process_frames() != _opened_frame):
		close()
	elif code == KEY_LEFT or code == KEY_RIGHT:
		set_tab(Tab.TREE if tab == Tab.RECIPES else Tab.RECIPES)
	elif (code == KEY_UP or code == KEY_DOWN) and tab == Tab.RECIPES:
		_step_machine(1 if code == KEY_DOWN else -1)
	elif _passes_through(code):
		return
	get_viewport().set_input_as_handled()


## Modifikatoren und F-Tasten (FPS, Debug) gehen durch; alles andere gehört dem Buch (das Q-Menü
## darunter darf keine Zahlen sehen).
func _passes_through(code: Key) -> bool:
	return code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META] or (code >= KEY_F1 and code <= KEY_F12)


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()
		accept_event()


## Öffnet das Buch; [param focus_machine] wählt die Maschine der Rezept-Liste vor.
func open(focus_machine: String = "") -> bool:
	if not GameManager.is_running():
		return false
	if thumbs == null:
		thumbs = BuildThumbs.new()
		add_child(thumbs)
	if focus_machine != "":
		machine = focus_machine
		tab = Tab.RECIPES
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


func set_tab(t: Tab) -> void:
	if t == tab and _body.get_child_count() > 0:
		return
	tab = t
	_rebuild()


## Wählt die Maschine [param m] der Rezept-Liste.
func set_machine(m: String) -> void:
	machine = m
	tab = Tab.RECIPES
	_rebuild()


## Wählt das Gut [param id] im Produktbaum (Tests, Aufnahmen).
func select_good(id: String) -> void:
	set_tab(Tab.TREE)
	if _tree != null:
		_tree.select(id)


func _step_machine(step: int) -> void:
	var fd: DefsFactory3.Factory3Def = GameManager.session.defs.factory3
	var order: PackedStringArray = RecipeBook.machine_order(fd)
	if order.is_empty():
		return
	var at: int = maxi(order.find(machine), 0)
	machine = order[posmod(at + step, order.size())]
	_rebuild()


func _rebuild() -> void:
	var s: GameSession = GameManager.session
	var all: Array[RecipeBook.Entry] = RecipeBook.entries(s.defs, s.state)
	_summary.text = tr("RECIPES_SUMMARY") % [RecipeBook.unlocked_count(all), all.size()]
	_build_tabs()
	for c: Node in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_tree = null
	_chain_label = null
	recipe_lines = []
	if tab == Tab.RECIPES:
		_build_recipes(s, all)
	else:
		_build_tree(s)


func _build_tabs() -> void:
	for c: Node in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for t: Tab in [Tab.RECIPES, Tab.TREE]:
		var on: bool = t == tab
		var node: PanelContainer = PanelContainer.new()
		node.mouse_filter = Control.MOUSE_FILTER_STOP
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
		node.add_theme_stylebox_override("panel", st)
		var l: Label = ToonTheme.label(
			18, ToonTheme.COLOR_INK if on else ToonTheme.COLOR_MUTED, false, 700 if on else 600
		)
		l.text = tr("RECIPES_TAB_LIST" if t == Tab.RECIPES else "RECIPES_TAB_TREE")
		node.add_child(l)
		node.gui_input.connect(
			func(ev: InputEvent) -> void:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					set_tab(t)
					node.accept_event()
		)
		_tabs.add_child(node)


# --- Reiter Rezepte ----------------------------------------------------------------------------


func _build_recipes(s: GameSession, all: Array[RecipeBook.Entry]) -> void:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var order: PackedStringArray = RecipeBook.machine_order(fd)
	if machine == "" or not order.has(machine):
		machine = order[0] if not order.is_empty() else ""
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(row)
	var list_scroll: ScrollContainer = ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(list_scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.custom_minimum_size = Vector2(LIST_WIDTH - 8.0, 0)
	list_scroll.add_child(list)
	for m: String in order:
		list.add_child(_machine_row(s, m, all))
	var right: PanelContainer = PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 14, 3)
	st.content_margin_left = 14.0
	st.content_margin_right = 10.0
	st.content_margin_top = 10.0
	st.content_margin_bottom = 10.0
	right.add_theme_stylebox_override("panel", st)
	row.add_child(right)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	_machine_page(s, page)


func _machine_row(s: GameSession, m: String, all: Array[RecipeBook.Entry]) -> PanelContainer:
	var on: bool = m == machine
	var node: PanelContainer = PanelContainer.new()
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var recs: Array[RecipeBook.Entry] = []
	for e: RecipeBook.Entry in all:
		if e.machine == m:
			recs.append(e)
	var open_n: int = RecipeBook.unlocked_count(recs)
	var bg: Color = (
		ToonTheme.COLOR_SUN
		if on
		else (ToonTheme.COLOR_ROW if open_n > 0 else ToonTheme.COLOR_ROW_LOCKED)
	)
	var st: StyleBoxFlat = ToonTheme.box(
		bg, ToonTheme.COLOR_INK if open_n > 0 or on else ToonTheme.COLOR_LOCKED, 10, 3 if on else 2
	)
	st.content_margin_left = 6.0
	st.content_margin_right = 10.0
	st.content_margin_top = 3.0
	st.content_margin_bottom = 3.0
	node.add_theme_stylebox_override("panel", st)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(h)
	var def: DefsFactory3.PartDef = s.defs.factory3.part(m)
	h.add_child(_part_thumb(s, m, 30.0, open_n > 0))
	var name_label: Label = ToonTheme.label(
		17, ToonTheme.COLOR_INK if open_n > 0 or on else ToonTheme.COLOR_LOCKED, false, 700
	)
	name_label.text = tr(BuildText.part_key(m)) if def != null else m
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(name_label)
	var count: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 700)
	count.text = "%d/%d" % [open_n, recs.size()]
	h.add_child(count)
	node.gui_input.connect(
		func(ev: InputEvent) -> void:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				set_machine(m)
				node.accept_event()
	)
	return node


## Bild der Maschine (Vorschau) oder ein Symbol.
func _part_thumb(s: GameSession, type: String, px: float, unlocked: bool) -> Control:
	var tex: Texture2D = thumbs.texture(s.defs.factory3, type) if thumbs != null else null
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


func _machine_page(s: GameSession, page: VBoxContainer) -> void:
	var def: DefsFactory3.PartDef = s.defs.factory3.part(machine)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	page.add_child(head)
	head.add_child(_part_thumb(s, machine, 56.0, true))
	var title: Label = ToonTheme.label(24, ToonTheme.COLOR_INK, false, 700)
	title.text = tr(BuildText.part_key(machine)) if def != null else machine
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	recipe_lines.append(title.text)
	var fmt: NumberFormat = GameManager.number_format
	for r: RecipeBook.Entry in RecipeBook.for_machine(s.defs, s.state, machine):
		page.add_child(_recipe_card(s, r, fmt))


func _recipe_card(s: GameSession, r: RecipeBook.Entry, fmt: NumberFormat) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var st: StyleBoxFlat = ToonTheme.box(
		Color.WHITE if r.unlocked else ToonTheme.COLOR_ROW_LOCKED,
		ToonTheme.COLOR_INK if r.unlocked else ToonTheme.COLOR_LOCKED,
		10,
		2
	)
	st.content_margin_left = 12.0
	st.content_margin_right = 12.0
	st.content_margin_top = 6.0
	st.content_margin_bottom = 7.0
	card.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	card.add_child(col)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var ink: Color = ToonTheme.COLOR_INK if r.unlocked else ToonTheme.COLOR_LOCKED
	var name_label: Label = ToonTheme.label(19, ink, false, 700)
	name_label.text = tr(r.name_key())
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var badge: HBoxContainer = HBoxContainer.new()
	badge.add_theme_constant_override("separation", 5)
	top.add_child(badge)
	badge.add_child(
		BuildGlyph.new(
			BuildText.GLYPH_OK if r.unlocked else BuildText.GLYPH_LOCK,
			ToonTheme.COLOR_GOOD if r.unlocked else ToonTheme.COLOR_LOCKED,
			18.0
		)
	)
	var state_label: Label = ToonTheme.label(
		15, ToonTheme.COLOR_GOOD if r.unlocked else ToonTheme.COLOR_BAD, false, 700
	)
	state_label.text = tr("RECIPES_OPEN" if r.unlocked else "RECIPES_LOCKED")
	badge.add_child(state_label)
	var flow: Label = ToonTheme.label(17, ink, true, 600)
	flow.text = RecipeBook.flow_text(r, tr, fmt.compact)
	col.add_child(flow)
	var meta: PackedStringArray = [tr("RECIPES_CYCLE") % fmt.compact(r.cycle_s)]
	if not r.sides.is_empty() and r.side_sink != "":
		meta.append(tr("RECIPES_SINK_SPILL" if r.side_sink == "spill" else "RECIPES_SINK_FLARE"))
	var meta_label: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true, 600)
	meta_label.text = " · ".join(meta)
	col.add_child(meta_label)
	recipe_lines.append(name_label.text)
	recipe_lines.append(flow.text)
	if not r.unlocked:
		var hint: Label = ToonTheme.label(14, ToonTheme.COLOR_BAD, true, 700)
		hint.text = BuildText.lock_hint(s.defs, r.unlock_id, tr)
		col.add_child(hint)
		recipe_lines.append(hint.text)
	return card


# --- Reiter Produktbaum --------------------------------------------------------------------------


func _build_tree(s: GameSession) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(box)
	var g: RecipeGraph = RecipeGraph.build(s.defs, s.state)
	var holder: CenterContainer = CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)
	_tree = RecipeTreeView.new()
	_tree.show_graph(g, tr)
	_tree.selected_changed.connect(_on_good_selected)
	holder.add_child(_tree)
	box.add_child(_legend())
	_chain_label = ToonTheme.label(15, ToonTheme.COLOR_INK, true, 600)
	_chain_label.custom_minimum_size = Vector2(WIDTH - 40.0, 0)
	_chain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_chain_label)
	_on_good_selected(_tree.selected)


func _legend() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for e: Array in [
		[ToonTheme.COLOR_SUN, "RECIPES_LEGEND_RAW"],
		[ToonTheme.COLOR_ROW, "RECIPES_LEGEND_OPEN"],
		[ToonTheme.COLOR_ROW_LOCKED, "RECIPES_LEGEND_LOCKED"],
		[RecipeTreeView.COLOR_SIDE, "RECIPES_LEGEND_SIDE"],
	]:
		var sw: ColorRect = ColorRect.new()
		sw.color = e[0]
		sw.custom_minimum_size = Vector2(22, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sw)
		var l: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
		l.text = tr(e[1] as String)
		row.add_child(l)
	return row


func _on_good_selected(id: String) -> void:
	if _chain_label == null:
		return
	var s: GameSession = GameManager.session
	if id == "":
		chain_text = tr("RECIPES_TREE_HINT")
	else:
		chain_text = _chain_of(s, id)
	_chain_label.text = chain_text


## „Bretter: hergestellt in Sägewerk (Bretter sägen) … · gebraucht für …“.
func _chain_of(s: GameSession, id: String) -> String:
	var g: RecipeGraph = _tree.graph
	var parts: PackedStringArray = []
	var made: PackedStringArray = []
	for rid: String in g.recipes_making(id):
		made.append(_recipe_label(s, rid))
	var used: PackedStringArray = []
	for rid: String in g.recipes_using(id):
		used.append(_recipe_label(s, rid))
	parts.append(
		tr("RECIPES_TREE_MADE") % ", ".join(made) if not made.is_empty() else tr("RECIPES_TREE_RAW")
	)
	if not used.is_empty():
		parts.append(tr("RECIPES_TREE_USED") % ", ".join(used))
	return tr(BuildText.item_key(id)) + ": " + "  ·  ".join(parts)


func _recipe_label(s: GameSession, rid: String) -> String:
	var r: DefsFactory3.RecipeDef = s.defs.factory3.recipe(rid)
	var m: String = tr(BuildText.part_key(r.machine)) if r != null else ""
	return "%s (%s)" % [tr(BuildText.recipe_key(rid)), m]

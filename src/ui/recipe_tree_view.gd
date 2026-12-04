class_name RecipeTreeView
extends Control
## Produktbaum des Rezeptbuchs (Playtest W4): die Güter als Kästchen in Spalten (Stamm links),
## die Rezepte als Linien mit Pfeil vom Eingang zum Ausgang. Ein Klick auf ein Gut hebt die ganze
## Kette hervor (was in es mündet und was aus ihm wird), alles andere tritt zurück. Gesperrte
## Rezepte sind gestrichelt, Nebenprodukte (Späne, Rinde, Asche) blau. Die Anordnung rechnet
## [RecipeGraph]; die Ansicht zeichnet nur.

## Gut [param id] gewählt ("" = Auswahl aufgehoben).
signal selected_changed(id: String)

const NODE_SIZE: Vector2 = Vector2(100, 36)
const COL_PITCH: float = 118.0
const ROW_PITCH: float = 41.0
const PAD: float = 4.0
const COLOR_SIDE: Color = Color(0.2, 0.5, 0.75, 1)

var graph: RecipeGraph = null
var selected: String = ""

var _nodes: Dictionary[String, PanelContainer] = {}
var _chain: Array[RecipeGraph.Link] = []


func _init() -> void:
	name = "RecipeTreeView"
	mouse_filter = Control.MOUSE_FILTER_PASS


## Zeigt den Baum [param g]; [param tr_fn] übersetzt Keys.
func show_graph(g: RecipeGraph, tr_fn: Callable) -> void:
	graph = g
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_nodes.clear()
	custom_minimum_size = Vector2(
		float(g.col_count) * COL_PITCH - (COL_PITCH - NODE_SIZE.x) + 2.0 * PAD,
		float(g.max_rows) * ROW_PITCH - (ROW_PITCH - NODE_SIZE.y) + 2.0 * PAD
	)
	for n: RecipeGraph.Good in g.nodes:
		var p: PanelContainer = PanelContainer.new()
		p.position = node_pos(n)
		p.custom_minimum_size = NODE_SIZE
		p.size = NODE_SIZE
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var l: Label = ToonTheme.label(11, ToonTheme.COLOR_INK, true, 700)
		l.name = "Name"
		l.text = str(tr_fn.call(BuildText.item_key(n.id)))
		l.add_theme_font_size_override("font_size", _fit_font(l.text))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.max_lines_visible = 2
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size = Vector2(NODE_SIZE.x - 8.0, 0)
		p.tooltip_text = l.text
		p.add_child(l)
		p.gui_input.connect(_on_node_input.bind(n.id))
		add_child(p)
		_nodes[n.id] = p
	_restyle()


## Schriftgröße (px), bei der das längste Wort von [param text] in ein Kästchen passt (11 bis 8),
## damit lange Wörter („Biodiversitätspunkte“) nicht mitten im Wort umbrechen.
func _fit_font(text: String) -> int:
	var font: Font = ToonTheme.font(700)
	var room: float = NODE_SIZE.x - 10.0
	var size_px: int = 11
	while size_px > 8:
		var widest: float = 0.0
		for word: String in text.split(" "):
			widest = maxf(
				widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
			)
		if widest <= room:
			break
		size_px -= 1
	return size_px


## Oben links des Kästchens von [param n].
func node_pos(n: RecipeGraph.Good) -> Vector2:
	var col_n: int = graph.column(n.col).size()
	# Spalten stehen mittig übereinander, damit kurze Spalten nicht am Rand kleben.
	var offset: float = float(graph.max_rows - col_n) * ROW_PITCH * 0.5
	return Vector2(PAD + float(n.col) * COL_PITCH, PAD + offset + float(n.row) * ROW_PITCH)


func select(id: String) -> void:
	if id == selected:
		return
	selected = id
	_chain = graph.chain_edges(id) if id != "" and graph != null else []
	_restyle()
	selected_changed.emit(id)


func _on_node_input(event: InputEvent, id: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		select("" if id == selected else id)
		accept_event()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		select("")


func _in_chain(id: String) -> bool:
	if selected == "":
		return true
	return graph.upstream(selected).has(id) or graph.downstream(selected).has(id)


func _restyle() -> void:
	if graph == null:
		return
	for n: RecipeGraph.Good in graph.nodes:
		var p: PanelContainer = _nodes[n.id]
		var bg: Color = ToonTheme.COLOR_ROW
		var border: Color = ToonTheme.COLOR_INK
		var width: int = 2
		if n.raw:
			bg = ToonTheme.COLOR_SUN
		elif not n.unlocked:
			bg = ToonTheme.COLOR_ROW_LOCKED
			border = ToonTheme.COLOR_LOCKED
		if n.id == selected:
			bg = ToonTheme.COLOR_ROW_CHOSEN
			border = ToonTheme.COLOR_ACCENT
			width = 4
		var st: StyleBoxFlat = ToonTheme.box(bg, border, 8, width)
		st.content_margin_left = 3.0
		st.content_margin_right = 3.0
		st.content_margin_top = 2.0
		st.content_margin_bottom = 2.0
		p.add_theme_stylebox_override("panel", st)
		p.modulate.a = 1.0 if _in_chain(n.id) else 0.38
		var l: Label = p.get_node("Name") as Label
		l.add_theme_color_override(
			"font_color", ToonTheme.COLOR_INK if n.unlocked else ToonTheme.COLOR_LOCKED
		)
	queue_redraw()


func _draw() -> void:
	if graph == null:
		return
	# Zuerst die zurückgetretenen, dann die Kette: so liegt sie oben.
	for pass_chain: int in 2:
		for e: RecipeGraph.Link in graph.edges:
			var on: bool = selected == "" or _chain.has(e)
			if on == (pass_chain == 1):
				_draw_edge(e, on)


func _draw_edge(e: RecipeGraph.Link, on: bool) -> void:
	var a: RecipeGraph.Good = graph.node(e.from_item)
	var b: RecipeGraph.Good = graph.node(e.to_item)
	var from: Vector2 = node_pos(a) + Vector2(NODE_SIZE.x, NODE_SIZE.y * 0.5)
	var to: Vector2 = node_pos(b) + Vector2(0.0, NODE_SIZE.y * 0.5)
	var color: Color = COLOR_SIDE if e.side else ToonTheme.COLOR_INK
	var width: float = 2.0
	if selected != "":
		if on:
			color = ToonTheme.COLOR_ACCENT
			width = 3.5
		else:
			color.a = 0.14
	else:
		color.a = 0.55
	var reach: float = maxf(absf(to.x - from.x) * 0.5, 14.0)
	var pts: PackedVector2Array = []
	var c1: Vector2 = from + Vector2(reach, 0.0)
	var c2: Vector2 = to - Vector2(reach, 0.0)
	var steps: int = 20
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		pts.append(from.bezier_interpolate(c1, c2, to, t))
	if e.unlocked:
		draw_polyline(pts, color, width, true)
	else:
		var dash_color: Color = color
		dash_color.a *= 0.8
		for i: int in range(0, steps, 2):
			draw_line(pts[i], pts[i + 1], dash_color, width, true)
	# Pfeilspitze am Ausgang.
	var dir: Vector2 = (pts[steps] - pts[steps - 1]).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var tip: Vector2 = to
	draw_colored_polygon(
		PackedVector2Array([tip, tip - dir * 9.0 + side * 4.5, tip - dir * 9.0 - side * 4.5]), color
	)

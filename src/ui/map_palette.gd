class_name MapPalette
extends PanelContainer
## Auswahl der Markierungsart auf der großen Karte (M6 Teil 4): je Art eine Zeile mit Taste
## (1 bis 5), Nadel-Symbol und Name; die gewählte Art setzt der Linksklick auf die Karte.
## Ein zweiter Klick auf die gewählte Zeile hebt die Auswahl auf (dann verschiebt Ziehen nur).
## Unten steht die Zahl der gesetzten Markierungen. Texte `MAP_MARK_<ART>`.

signal kind_selected(kind: String)

var selected: String = ""

var _title: Label
var _count: Label
var _rows: Dictionary[String, Row] = {}


## Eine Zeile der Palette.
class Row:
	extends PanelContainer
	signal pressed(kind: String)
	var kind: String = ""
	var name_label: Label

	func _init(p_kind: String, p_key: String) -> void:
		kind = p_kind
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(h)
		h.add_child(ToonTheme.key_cap(p_key, 15))
		var icon: PinIcon = PinIcon.new(p_kind)
		h.add_child(icon)
		name_label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 600)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_label)
		set_chosen(false)

	func set_chosen(on: bool) -> void:
		var sb: StyleBoxFlat = ToonTheme.box(
			ToonTheme.COLOR_ROW_CHOSEN if on else Color(1, 1, 1, 0.0),
			ToonTheme.COLOR_INK if on else Color(0, 0, 0, 0),
			10,
			3 if on else 0
		)
		sb.content_margin_left = 6.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		add_theme_stylebox_override("panel", sb)

	func _gui_input(event: InputEvent) -> void:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit(kind)
			accept_event()


## Nadel-Symbol einer Art.
class PinIcon:
	extends Control
	var kind: String = ""

	func _init(p_kind: String) -> void:
		kind = p_kind
		custom_minimum_size = Vector2(28, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		MapStyle.draw_pin(self, kind, Vector2(size.x * 0.5, size.y - 4.0), 8.5)


func _init() -> void:
	name = "MapPalette"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", sb)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_title = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	v.add_child(_title)
	for i: int in MapMarkers.KINDS.size():
		var kind: String = MapMarkers.KINDS[i]
		var row: Row = Row.new(kind, str(i + 1))
		row.name = "Kind_" + kind
		row.pressed.connect(_on_row)
		v.add_child(row)
		_rows[kind] = row
	_count = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	v.add_child(_count)


## Texte neu setzen ([param n] gesetzte Markierungen).
func refresh(n: int) -> void:
	_title.text = tr("MAP_MARKS")
	_count.text = tr("MAP_MARK_COUNT") % [n, MapMarkers.MAX_MARKERS]
	for kind: String in _rows:
		_rows[kind].name_label.text = tr("MAP_MARK_" + kind.to_upper())


## Art wählen ("" = keine); löst [signal kind_selected] aus.
func select(kind: String) -> void:
	selected = kind if MapMarkers.KINDS.has(kind) else ""
	for k: String in _rows:
		_rows[k].set_chosen(k == selected)
	kind_selected.emit(selected)


func _on_row(kind: String) -> void:
	select("" if kind == selected else kind)

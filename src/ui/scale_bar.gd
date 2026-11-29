class_name ScaleBar
extends PanelContainer
## Maßstabsangabe im HUD ab Stufe 3 (Plan 3.4): Balken mit runder Länge und die Zeile
## „1 Waldstück ≈ N Bäume“ bzw. „1 Bildpunkt ≈ N Bäume“. Die Zahlen kommen aus
## [ScaleMath] und [NumberFormat]; die Welt meldet Meter je Bildpunkt und Kachelgröße.

const MAX_BAR_PX: float = 150.0
const BAR_HEIGHT: float = 8.0

var _length_m: float = 0.0
var _bar_px: float = 0.0
var _bar: Control
var _length_label: Label
var _unit_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	var title: Label = Label.new()
	title.text = "HUD_SCALE_TITLE"
	title.add_theme_font_size_override("font_size", 13)
	title.modulate = Color(1, 1, 1, 0.75)
	box.add_child(title)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(MAX_BAR_PX, BAR_HEIGHT + 6.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	row.add_child(_bar)
	_length_label = Label.new()
	_length_label.add_theme_font_size_override("font_size", 14)
	row.add_child(_length_label)
	_unit_label = Label.new()
	_unit_label.add_theme_font_size_override("font_size", 13)
	box.add_child(_unit_label)


## Aktualisiert die Anzeige. [param m_per_px]: Meter je Bildpunkt in der Bildmitte;
## [param tile_m]: Kachelgröße (0 = Kronendach ohne Kacheln, dann je Bildpunkt).
func update_scale(m_per_px: float, tile_m: float, fmt: NumberFormat) -> void:
	if m_per_px <= 0.0 or fmt == null:
		visible = false
		return
	_length_m = ScaleMath.nice_length(m_per_px, MAX_BAR_PX)
	_bar_px = ScaleMath.bar_pixels(_length_m, m_per_px)
	_length_label.text = fmt.distance(_length_m)
	if tile_m > 0.0:
		_unit_label.text = tr("HUD_SCALE_TILE") % fmt.number(ScaleMath.trees_on(tile_m * tile_m))
	else:
		var px_trees: float = ScaleMath.trees_on(m_per_px * m_per_px)
		_unit_label.text = tr("HUD_SCALE_PIXEL") % fmt.number(px_trees)
	_bar.queue_redraw()


## Länge des Balkens (m) und seine Breite (Bildpunkte), für Tests.
func bar_length() -> float:
	return _length_m


func bar_width() -> float:
	return _bar_px


func unit_text() -> String:
	return _unit_label.text


func _draw_bar() -> void:
	var w: float = clampf(_bar_px, 0.0, MAX_BAR_PX)
	var y: float = 3.0
	var light: Color = Color(1, 1, 1, 0.92)
	var dark: Color = Color(0.1, 0.12, 0.1, 0.9)
	_bar.draw_rect(Rect2(0.0, y, w, BAR_HEIGHT), dark)
	_bar.draw_rect(Rect2(0.0, y, w * 0.5, BAR_HEIGHT), light)
	_bar.draw_rect(Rect2(0.0, y, w, BAR_HEIGHT), light, false, 1.5)

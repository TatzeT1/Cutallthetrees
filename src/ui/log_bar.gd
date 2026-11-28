class_name LogBar
extends Control
## Logarithmische Fortschrittsleiste (Plan 2.4): 1 Baum links, Ziel (390 Mrd.) rechts,
## ein Skalenstrich je Zehnerpotenz, beschriftet alle drei Zehnerpotenzen, dazu Marken
## für die Wahrzeichen. Die Rechnung steckt in [ProgressTrack]; hier wird nur gezeichnet.

const BAR_HEIGHT: float = 20.0
const LABEL_GAP: float = 4.0
const FONT_SIZE: int = 14
const LANDMARK_MARK_W: float = 3.0
## Beschriftung nur für jede dritte Zehnerpotenz (1, 1 Tsd., 1 Mio., 1 Mrd.).
const LABEL_EVERY: int = 3

const COLOR_FOREST: Color = Color(0.13, 0.36, 0.17)
const COLOR_CLEARED: Color = Color(0.86, 0.62, 0.32)
const COLOR_FRAME: Color = Color(0.05, 0.08, 0.05, 0.9)
const COLOR_TICK: Color = Color(1, 1, 1, 0.35)
const COLOR_LANDMARK_OPEN: Color = Color(0.95, 0.95, 0.95, 0.85)
const COLOR_LANDMARK_DONE: Color = Color(0.35, 0.2, 0.08, 0.9)
const COLOR_MARKER: Color = Color(1, 1, 1)
const COLOR_LABEL: Color = Color(0.92, 0.94, 0.9)

## Anteil 0..1 (aus [method ProgressTrack.log_fraction]).
var fraction: float = 0.0:
	set(v):
		fraction = clampf(v, 0.0, 1.0) if not is_nan(v) else 0.0
		queue_redraw()

var _target: float = 0.0
var _decades: PackedFloat64Array = []
var _landmark_pos: PackedFloat64Array = []
var _format: NumberFormat = NumberFormat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _get_minimum_size() -> Vector2:
	return Vector2(200.0, BAR_HEIGHT + LABEL_GAP + FONT_SIZE + 4.0)


## Skala setzen: Ziel, Wahrzeichen und Zahlenformat für die Beschriftung.
func setup(target: float, landmarks: Array[Defs.LandmarkDef], number_format: NumberFormat) -> void:
	_target = target
	_decades = ProgressTrack.decade_values(target)
	_landmark_pos = ProgressTrack.landmark_fractions(landmarks, target)
	_format = number_format
	update_minimum_size()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var bar: Rect2 = Rect2(0.0, 0.0, w, BAR_HEIGHT)
	draw_rect(bar, COLOR_FOREST)
	draw_rect(Rect2(0.0, 0.0, w * fraction, BAR_HEIGHT), COLOR_CLEARED)
	for i: int in _decades.size():
		var x: float = w * ProgressTrack.log_fraction(_decades[i], _target)
		draw_line(Vector2(x, 0.0), Vector2(x, BAR_HEIGHT), COLOR_TICK, 1.0)
	for p: float in _landmark_pos:
		var x: float = clampf(w * p, LANDMARK_MARK_W, w - LANDMARK_MARK_W)
		var done: bool = p <= fraction
		var col: Color = COLOR_LANDMARK_DONE if done else COLOR_LANDMARK_OPEN
		draw_rect(Rect2(x - LANDMARK_MARK_W * 0.5, 3.0, LANDMARK_MARK_W, BAR_HEIGHT - 6.0), col)
	draw_rect(bar, COLOR_FRAME, false, 2.0)
	# Aktuelle Position: weißer Strich, der etwas übersteht.
	var mx: float = clampf(w * fraction, 1.5, w - 1.5)
	draw_line(Vector2(mx, -4.0), Vector2(mx, BAR_HEIGHT + 4.0), COLOR_MARKER, 3.0)
	_draw_labels(w)


func _draw_labels(w: float) -> void:
	var font: Font = get_theme_default_font()
	var y: float = BAR_HEIGHT + LABEL_GAP + font.get_ascent(FONT_SIZE)
	var last_right: float = -INF
	var end_text: String = _format.compact(_target) if _target > 0.0 else ""
	var end_w: float = font.get_string_size(end_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	for i: int in range(0, _decades.size(), LABEL_EVERY):
		var text: String = _format.compact(_decades[i])
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var x: float = w * ProgressTrack.log_fraction(_decades[i], _target)
		var left: float = clampf(x - tw * 0.5, 0.0, w - tw)
		# Nicht mit dem Nachbarn oder der Ziel-Beschriftung rechts überlappen.
		if left < last_right + 8.0 or left + tw > w - end_w - 8.0:
			continue
		draw_string(
			font, Vector2(left, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, COLOR_LABEL
		)
		last_right = left + tw
	if end_text != "":
		draw_string(
			font,
			Vector2(w - end_w, y),
			end_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			FONT_SIZE,
			COLOR_LABEL
		)

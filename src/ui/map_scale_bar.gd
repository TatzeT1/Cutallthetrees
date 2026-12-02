class_name MapScaleBar
extends Control
## Maßstabsbalken der großen Karte (M6 Teil 4): ein Balken mit runder Länge (1, 2, 5 · 10ⁿ m) und
## Beschriftung („200 m“, „2 km“). Länge aus [method MapViewMath.scale_bar].

const MAX_PX: float = 180.0
const HEIGHT: float = 26.0

var _mpp: float = 4.0


func _init() -> void:
	name = "MapScaleBar"
	custom_minimum_size = Vector2(250.0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_mpp(mpp: float) -> void:
	_mpp = mpp
	queue_redraw()


## Beschriftung des Balkens bei Maßstab [param mpp] (Tests).
static func label_for(mpp: float, fmt: NumberFormat) -> String:
	var bar: Array = MapViewMath.scale_bar(mpp, MAX_PX)
	var parts: Array = MapViewMath.scale_parts(bar[0] as float)
	var unit_key: String = "MAP_SCALE_KM" if parts[1] == "km" else "MAP_SCALE_M"
	return TranslationServer.translate(unit_key) % fmt.number(parts[0] as float)


func _draw() -> void:
	var bar: Array = MapViewMath.scale_bar(_mpp, MAX_PX)
	var w: float = bar[1]
	var y: float = HEIGHT - 7.0
	var ink: Color = ToonTheme.COLOR_INK
	draw_line(Vector2(1.0, y), Vector2(w + 1.0, y), ink, 4.0)
	draw_line(Vector2(1.0, y - 6.0), Vector2(1.0, y + 3.0), ink, 4.0)
	draw_line(Vector2(w + 1.0, y - 6.0), Vector2(w + 1.0, y + 3.0), ink, 4.0)
	draw_string(
		ToonTheme.font(700),
		Vector2(w + 12.0, y + 3.0),
		label_for(_mpp, GameManager.number_format),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		16,
		ink
	)

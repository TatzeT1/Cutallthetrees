class_name FpsOverlay
extends Label
## Leistungs-Overlay (Paket P): F3 blendet FPS, Frame-Zeit, Draw Calls und Dreiecke der
## letzten Frames ein bzw. aus. Standardmäßig aus, in allen Builds verfügbar. Die Werte
## kommen aus [Performance]; angezeigt wird im Takt von [constant REFRESH_S].

const REFRESH_S: float = 0.25
const MARGIN: float = 8.0

var _accum: float = 0.0
var _frames: int = 0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(MARGIN, MARGIN)
	add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	add_theme_color_override("font_outline_color", Color(0.13, 0.16, 0.3))
	add_theme_constant_override("outline_size", 4)
	add_theme_font_size_override("font_size", 14)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fps"):
		set_shown(not visible)
		get_viewport().set_input_as_handled()


func set_shown(on: bool) -> void:
	visible = on
	_accum = 0.0
	_frames = 0
	if on:
		_refresh(1.0 / maxf(Engine.get_frames_per_second(), 1.0))


func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	_frames += 1
	if _accum >= REFRESH_S:
		_refresh(_accum / float(_frames))
		_accum = 0.0
		_frames = 0


func _refresh(frame_s: float) -> void:
	var draws: int = int(
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	)
	var prims: int = int(
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	)
	text = (
		tr("FPS_OVERLAY")
		% [roundi(1.0 / maxf(frame_s, 1e-6)), frame_s * 1000.0, draws, _grouped(prims)]
	)


## Tausendergruppen mit Leerzeichen (1 234 567).
static func _grouped(n: int) -> String:
	var s: String = str(n)
	var out: String = ""
	for i: int in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out

class_name TravelFx
extends Control
## Overlay des Teleporter-Warps (Basis-Umbau B7/B14, `docs/PLAN_BASIS.md` 4.1): Tunnel aus
## Ringen und Lichtstreifen als Shader (`travel_warp.gdshader`), der das Bild einblendet, solange
## die Szene wechselt; beim Ankommen baut der Shader die Szene Zelle für Zelle auf
## („Materialisieren“, [param reveal]). Der Tunnel läuft ohne Ladebalken weiter, solange der
## Host wartet. Dazu der Haltebalken der Taste H („Heimkehr“). Das Overlay frisst keine
## Mausklicks.

const SHADER: Shader = preload("res://src/ui/travel_warp.gdshader")
const COLOR_STREAK: Color = Color(0.55, 0.92, 1.0)
const BAR_W: float = 260.0
const BAR_H: float = 12.0

## Deckung des Bildes 0..1 (0 = nichts zu sehen), Zeit seit Warp-Beginn in Sekunden und
## Aufbau der Szene beim Ankommen 0..1 (0 = nur Tunnel, 1 = Szene vollständig).
var cover: float = 0.0
var warp_t: float = 0.0
var reveal: float = 0.0
## Fortschritt des Haltens von H 0..1 (0 = Balken aus).
var hold: float = 0.0

var _hold_label: Label = null
var _rect: ColorRect = null
var _mat: ShaderMaterial = null


func _init() -> void:
	name = "TravelFx"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "WarpRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)
	_hold_label = Label.new()
	_hold_label.name = "HoldLabel"
	_hold_label.visible = false
	_hold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold_label.add_theme_font_size_override("font_size", 18)
	_hold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hold_label.add_theme_constant_override("outline_size", 6)
	add_child(_hold_label)


## Setzt Deckung, Zeit und Aufbau (jedes Bild während des Warps).
func set_warp(p_cover: float, p_t: float, p_reveal: float = 0.0) -> void:
	cover = clampf(p_cover, 0.0, 1.0)
	warp_t = p_t
	reveal = clampf(p_reveal, 0.0, 1.0)
	_apply()


## Zeichnet den Shader mit schwacher Deckung für ein paar Bilder, damit seine Pipeline vor dem
## ersten Warp übersetzt ist (Shader-Vorwärmen, B14). Aus mit [method clear_warp].
func prewarm() -> void:
	set_warp(0.004, 0.0, 0.0)


## Warp zu Ende: Overlay aus.
func clear_warp() -> void:
	cover = 0.0
	warp_t = 0.0
	reveal = 0.0
	_apply()


## Haltebalken der Taste H (0 = aus).
func set_hold(progress: float) -> void:
	hold = clampf(progress, 0.0, 1.0)
	_hold_label.visible = hold > 0.0
	if hold > 0.0:
		_hold_label.text = tr("TRAVEL_HOME_HOLD")
	visible = cover > 0.0 or hold > 0.0
	queue_redraw()


func _apply() -> void:
	_mat.set_shader_parameter("cover", cover)
	_mat.set_shader_parameter("warp_t", warp_t)
	_mat.set_shader_parameter("reveal", reveal)
	_rect.visible = cover > 0.0
	visible = cover > 0.0 or hold > 0.0
	queue_redraw()


func _draw() -> void:
	var sz: Vector2 = size
	if hold > 0.0:
		var x: float = (sz.x - BAR_W) * 0.5
		var y: float = sz.y * 0.8
		_hold_label.position = Vector2(x, y - 34.0)
		_hold_label.size = Vector2(BAR_W, 28.0)
		draw_rect(Rect2(x - 3.0, y - 3.0, BAR_W + 6.0, BAR_H + 6.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(x, y, BAR_W * hold, BAR_H), COLOR_STREAK)

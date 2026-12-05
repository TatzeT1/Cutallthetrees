class_name TravelFx
extends Control
## Overlay des Teleporter-Warps (Basis-Umbau B7, `docs/PLAN_BASIS.md` 4.1): Platzhalter-Tunnel
## aus Lichtstreifen, der das Bild ein- und ausblendet, solange die Szene wechselt. Die
## endgültige Optik (Shader, Materialisieren) kommt in B14. Dazu der Haltebalken der Taste H
## („Heimkehr“). Das Overlay frisst keine Mausklicks.

const STREAKS: int = 56
const COLOR_BG: Color = Color(0.02, 0.05, 0.11)
const COLOR_STREAK: Color = Color(0.55, 0.92, 1.0)
const COLOR_RING: Color = Color(0.9, 1.0, 1.0)
const BAR_W: float = 260.0
const BAR_H: float = 12.0

## Deckung des Bildes 0..1 (0 = nichts zu sehen) und Zeit seit Warp-Beginn in Sekunden.
var cover: float = 0.0
var warp_t: float = 0.0
## Fortschritt des Haltens von H 0..1 (0 = Balken aus).
var hold: float = 0.0

var _hold_label: Label = null


func _init() -> void:
	name = "TravelFx"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_hold_label = Label.new()
	_hold_label.name = "HoldLabel"
	_hold_label.visible = false
	_hold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold_label.add_theme_font_size_override("font_size", 18)
	_hold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hold_label.add_theme_constant_override("outline_size", 6)
	add_child(_hold_label)


## Setzt Deckung und Zeit (jedes Bild während des Warps).
func set_warp(p_cover: float, p_t: float) -> void:
	cover = clampf(p_cover, 0.0, 1.0)
	warp_t = p_t
	visible = cover > 0.0 or hold > 0.0
	queue_redraw()


## Warp zu Ende: Overlay aus.
func clear_warp() -> void:
	cover = 0.0
	warp_t = 0.0
	visible = hold > 0.0
	queue_redraw()


## Haltebalken der Taste H (0 = aus).
func set_hold(progress: float) -> void:
	hold = clampf(progress, 0.0, 1.0)
	_hold_label.visible = hold > 0.0
	if hold > 0.0:
		_hold_label.text = tr("TRAVEL_HOME_HOLD")
	visible = cover > 0.0 or hold > 0.0
	queue_redraw()


func _draw() -> void:
	var sz: Vector2 = size
	if cover > 0.0:
		_draw_warp(sz)
	if hold > 0.0:
		var x: float = (sz.x - BAR_W) * 0.5
		var y: float = sz.y * 0.8
		_hold_label.position = Vector2(x, y - 34.0)
		_hold_label.size = Vector2(BAR_W, 28.0)
		draw_rect(Rect2(x - 3.0, y - 3.0, BAR_W + 6.0, BAR_H + 6.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(x, y, BAR_W * hold, BAR_H), COLOR_STREAK)


func _draw_warp(sz: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, sz), Color(COLOR_BG, cover))
	var center: Vector2 = sz * 0.5
	var reach: float = sz.length() * 0.6
	var spin: float = warp_t * 0.4
	for i: int in STREAKS:
		var seed_v: float = fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var ang: float = float(i) / STREAKS * TAU + spin
		var speed: float = 0.7 + seed_v * 0.9
		var head: float = fposmod(warp_t * speed + seed_v, 1.0)
		var r1: float = reach * head * head
		var r0: float = r1 * (0.55 + 0.3 * seed_v)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		draw_line(
			center + dir * r0,
			center + dir * r1,
			Color(COLOR_STREAK, cover * head),
			1.0 + 2.5 * head
		)
	var ring_r: float = reach * (0.06 + 0.05 * sin(warp_t * 5.0))
	draw_arc(center, ring_r, 0.0, TAU, 48, Color(COLOR_RING, cover * 0.9), 5.0)
	draw_circle(center, ring_r * 0.7, Color(COLOR_RING, cover * 0.18))

class_name Crosshair
extends Control
## Fadenkreuz der Ego-Sicht (Plan 3.4, seit M5.5 Teil 1 Konzept 3.1): Die Maus ist im
## Spiel gefangen, gefällt wird in der Bildmitte. Drei Zustände:
## - kein Ziel in Reichweite: kleiner, grauer Punkt mit kurzen Strichen,
## - Ziel in Reichweite (Baum oder Umweltprüfer): goldener Ring,
## - Treffer: kurzer Puls des Rings ([method pulse]).
## Ist die Maus frei (Menü, Beschaffung, Dialog), wird es ausgeblendet.

const RADIUS: float = 11.0
const IDLE_RADIUS: float = 3.0
const TICK: float = 6.0
const WIDTH: float = 2.0
const PULSE_TIME: float = 0.18
const COLOR_IDLE: Color = Color(0.92, 0.92, 0.9, 0.7)
const COLOR_TARGET: Color = Color(1.0, 0.78, 0.25, 1.0)
const COLOR_SHADOW: Color = Color(0, 0, 0, 0.45)

## true, wenn ein fällbarer Baum in Reichweite im Fadenkreuz liegt (setzt die Welt).
var target_active: bool = false:
	set(v):
		if v != target_active:
			target_active = v
			queue_redraw()

var _pulse: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var want: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not _has_free_cursor()
	if want != visible:
		visible = want
	if _pulse > 0.0:
		_pulse = maxf(_pulse - delta, 0.0)
		queue_redraw()


## Treffer: Ring pulsiert kurz.
func pulse() -> void:
	_pulse = PULSE_TIME
	queue_redraw()


## Bildschirmposition des Fadenkreuzes (immer die Mitte).
func aim_position() -> Vector2:
	return size * 0.5


## true, wenn die Maus frei ist und über einem Bedienelement liegt.
func _has_free_cursor() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func _draw() -> void:
	var c: Vector2 = aim_position()
	for pass_i: int in 2:
		var off: Vector2 = Vector2(1.0, 1.0) if pass_i == 0 else Vector2.ZERO
		if not target_active:
			var ci: Color = COLOR_SHADOW if pass_i == 0 else COLOR_IDLE
			draw_circle(c + off, IDLE_RADIUS, ci)
			continue
		var cc: Color = COLOR_SHADOW if pass_i == 0 else COLOR_TARGET
		var r: float = RADIUS * (1.0 + 0.35 * (_pulse / PULSE_TIME))
		draw_arc(c + off, r, 0.0, TAU, 32, cc, WIDTH, true)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = c + off + dir * (r + 2.0)
			draw_line(a, a + dir * TICK, cc, WIDTH, true)

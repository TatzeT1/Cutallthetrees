class_name Crosshair
extends Control
## Zielhilfe für die Ego-Sicht (Plan 3.4): Linksklick fällt am Cursor, deshalb sitzt der
## Ring um den Mauszeiger. Ist die Maus gefangen (Umsehen mit gehaltener rechter
## Maustaste), steht er in der Bildmitte. Über Bedienelementen (Shop, HUD) und bevor die
## Maus sich bewegt hat, steht er ebenfalls in der Mitte bzw. wird ausgeblendet.

const RADIUS: float = 11.0
const TICK: float = 6.0
const WIDTH: float = 2.0
const COLOR_IDLE: Color = Color(1, 1, 1, 0.85)
const COLOR_TARGET: Color = Color(1.0, 0.78, 0.25, 1.0)
const COLOR_SHADOW: Color = Color(0, 0, 0, 0.45)

## true, wenn unter dem Cursor ein fällbarer Baum liegt (setzt die Welt, ab Teil C).
var target_active: bool = false:
	set(v):
		if v != target_active:
			target_active = v
			queue_redraw()

var _mouse_seen: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_seen = true
		queue_redraw()


func _process(_delta: float) -> void:
	# Hover-Wechsel (über Bedienelement / nicht) ohne Mausbewegung, z. B. beim Öffnen des Shops.
	var hide_ring: bool = _over_gui()
	if hide_ring == visible:
		visible = not hide_ring


## Bildschirmposition des Rings.
func aim_position() -> Vector2:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not _mouse_seen:
		return size * 0.5
	return get_local_mouse_position()


func _over_gui() -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not _mouse_seen:
		return false
	return get_viewport().gui_get_hovered_control() != null


func _draw() -> void:
	var c: Vector2 = aim_position()
	var col: Color = COLOR_TARGET if target_active else COLOR_IDLE
	for pass_i: int in 2:
		var off: Vector2 = Vector2(1.0, 1.0) if pass_i == 0 else Vector2.ZERO
		var cc: Color = COLOR_SHADOW if pass_i == 0 else col
		draw_arc(c + off, RADIUS, 0.0, TAU, 32, cc, WIDTH, true)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = c + off + dir * (RADIUS + 2.0)
			draw_line(a, a + dir * TICK, cc, WIDTH, true)

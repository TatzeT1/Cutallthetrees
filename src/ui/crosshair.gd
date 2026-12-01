class_name Crosshair
extends Control
## Fadenkreuz der Ego-Sicht (Plan 3.4, seit M5.5 Teil 1 Konzept 3.1): Die Maus ist im
## Spiel gefangen, gefällt wird in der Bildmitte. Drei Zustände:
## - kein Ziel in Reichweite: kleiner, grauer Punkt mit kurzen Strichen,
## - Ziel in Reichweite (Baum oder Umweltprüfer): goldener Ring,
## - Treffer: kurzer Puls des Rings ([method pulse]),
## - Fortschritt: dünner Ring außen zeigt den Anteil bis zum Fall des bearbeiteten Baums
##   ([member progress], Konzept Freie Welt 3.2b: Hiebe bis zum Fall).
## Ist die Maus frei (Menü, Beschaffung, Dialog), wird es ausgeblendet.

const RADIUS: float = 11.0
const IDLE_RADIUS: float = 3.0
const TICK: float = 6.0
const WIDTH: float = 2.0
const PULSE_TIME: float = 0.18
const COLOR_IDLE: Color = Color(1.0, 0.96, 0.86, 0.9)
const COLOR_TARGET: Color = Color(1.0, 0.8, 0.26, 1.0)
## Cartoon-Kontur (M5.5 Teil 5): Tinte statt weichem Schatten.
const COLOR_SHADOW: Color = Color(0.13, 0.16, 0.3, 0.9)
## Fortschrittsring: Abstand außerhalb des Zielrings, Farbe (helles Holz wie die Kerbe).
const PROGRESS_GAP: float = 8.0
const PROGRESS_WIDTH: float = 4.5
const COLOR_PROGRESS: Color = Color(1.0, 0.62, 0.3, 1.0)
const COLOR_TRACK: Color = Color(0.13, 0.16, 0.3, 0.35)

## true, wenn ein fällbarer Baum in Reichweite im Fadenkreuz liegt (setzt die Welt).
var target_active: bool = false:
	set(v):
		if v != target_active:
			target_active = v
			queue_redraw()

## true, wenn im Fadenkreuz etwas liegt, das die Taste E bedient (Stamm, Händler, Fahrzeug;
## Playtest-Runde 2): Ring wie bei einem Baum.
var interact_active: bool = false:
	set(v):
		if v != interact_active:
			interact_active = v
			queue_redraw()

## Anteil bis zum Fall (0..1, 0 = kein Ring), setzt die Welt über das HUD.
var progress: float = 0.0:
	set(v):
		var c: float = clampf(v, 0.0, 1.0)
		if not is_equal_approx(c, progress):
			progress = c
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
		var off: Vector2 = Vector2.ZERO
		var w: float = WIDTH + (3.0 if pass_i == 0 else 0.0)
		if not target_active and not interact_active:
			var ci: Color = COLOR_SHADOW if pass_i == 0 else COLOR_IDLE
			draw_circle(c + off, IDLE_RADIUS + (1.5 if pass_i == 0 else 0.0), ci)
			continue
		var cc: Color = COLOR_SHADOW if pass_i == 0 else COLOR_TARGET
		var r: float = RADIUS * (1.0 + 0.35 * (_pulse / PULSE_TIME))
		draw_arc(c + off, r, 0.0, TAU, 32, cc, w, true)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = c + off + dir * (r + 2.0)
			draw_line(a, a + dir * TICK, cc, w, true)
		if progress > 0.0:
			# Im Uhrzeigersinn ab 12 Uhr auf einer dunklen Spur, Tinten-Kontur wie der Rest.
			var pr: float = RADIUS + TICK + PROGRESS_GAP
			var end: float = -PI * 0.5 + TAU * progress
			if pass_i == 0:
				draw_arc(c, pr, 0.0, TAU, 48, COLOR_TRACK, PROGRESS_WIDTH + 3.0, true)
			var pc: Color = COLOR_SHADOW if pass_i == 0 else COLOR_PROGRESS
			draw_arc(
				c, pr, -PI * 0.5, end, 48, pc, PROGRESS_WIDTH + (3.0 if pass_i == 0 else 0.0), true
			)

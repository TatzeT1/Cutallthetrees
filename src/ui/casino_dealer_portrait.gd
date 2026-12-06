class_name CasinoDealerPortrait
extends Control
## Kleines Porträt des Croupiers „RISK OFFICER“ neben der Sprechblase im Kasino-Fenster: breite
## Gestalt in Petrol-Weste mit Namensschild, rotes Gesicht mit Schweißtropfen. Gezeichnet aus
## Formen; ersetzt wird es zusammen mit dem 3D-Modell ([CasinoDealer]).

const VEST: Color = Color(0.04, 0.34, 0.4)
const SKIN: Color = Color(0.93, 0.62, 0.52)
const SHIRT: Color = Color(0.92, 0.92, 0.88)

var _t: float = 0.0


func _init() -> void:
	name = "DealerPortrait"
	custom_minimum_size = Vector2(120.0, 120.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var ink: Color = ToonTheme.COLOR_INK
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.05, 0.08))
	draw_rect(Rect2(Vector2.ZERO, size), ink, false, 3.0)
	var cx: float = size.x * 0.5
	# Rumpf: breit, Weste mit Hemdstreifen und Krawatte.
	draw_circle(Vector2(cx, size.y + 18.0), 70.0, ink)
	draw_circle(Vector2(cx, size.y + 18.0), 66.0, VEST)
	draw_rect(Rect2(Vector2(cx - 12.0, size.y - 36.0), Vector2(24.0, 36.0)), SHIRT)
	draw_rect(Rect2(Vector2(cx - 4.0, size.y - 34.0), Vector2(8.0, 34.0)), Color(0.55, 0.08, 0.1))
	# Namensschild.
	draw_rect(Rect2(Vector2(cx - 50.0, size.y - 34.0), Vector2(30.0, 9.0)), SHIRT)
	# Kopf mit Doppelkinn, Wangen, Augenringen.
	draw_circle(Vector2(cx, 62.0), 31.0, ink)
	draw_circle(Vector2(cx, 62.0), 28.0, SKIN)
	draw_circle(Vector2(cx, 76.0), 20.0, SKIN)
	draw_circle(Vector2(cx - 17.0, 70.0), 8.0, Color(0.96, 0.48, 0.42))
	draw_circle(Vector2(cx + 17.0, 70.0), 8.0, Color(0.96, 0.48, 0.42))
	for sx: float in [-1.0, 1.0]:
		draw_circle(Vector2(cx + sx * 10.0, 58.0), 6.0, SHIRT)
		draw_circle(Vector2(cx + sx * 10.0 + sin(_t * 9.0) * 1.5, 58.0), 2.4, ink)
		draw_arc(Vector2(cx + sx * 10.0, 62.0), 6.0, 0.2, PI - 0.2, 8, Color(0.6, 0.35, 0.42), 2.0)
	draw_line(Vector2(cx - 8.0, 80.0), Vector2(cx + 8.0, 79.0), ink, 2.0)
	# Haarsträhnen quer über die Platte.
	for i: int in 4:
		var y: float = 36.0 + float(i) * 2.0
		draw_line(Vector2(cx - 22.0, y + 4.0), Vector2(cx + 22.0, y), Color(0.15, 0.1, 0.08), 2.0)
	# Schweiß: Tropfen laufen langsam herunter.
	for i: int in 3:
		var phase: float = fposmod(_t * 0.5 + float(i) * 0.33, 1.0)
		var p: Vector2 = Vector2(cx - 20.0 + float(i) * 20.0, 44.0 + phase * 26.0)
		draw_circle(p, 2.6, Color(0.7, 0.92, 1.0, 1.0 - phase * 0.7))

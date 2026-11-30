class_name HeatGauge
extends Control
## Anzeige der Wärmelast im Nanobot-Finale: ein Balken mit farbigen Bändern (Normalbetrieb
## bis grenzwertig), Füllstand und Marke. Während der Notabschaltung grau mit Restzeit-Füllung.
## Nur Darstellung; die Werte kommen aus [method GameSession.finale].

## Farben der Bänder von unten nach oben (weitere Bänder nehmen die letzte Farbe).
const BAND_COLORS: Array[Color] = [
	Color(0.36, 0.62, 0.36),
	Color(0.85, 0.75, 0.3),
	Color(0.95, 0.55, 0.22),
	Color(0.9, 0.28, 0.2),
]
const COLOR_BG: Color = Color(0.95, 0.88, 0.72, 1.0)
const COLOR_SHUTDOWN: Color = Color(0.45, 0.47, 0.45)
const COLOR_MARK: Color = Color(0.13, 0.16, 0.3, 1)

## Wärmelast 0..1.
var heat: float = 0.0
## Untergrenzen der Bänder (aufsteigend, die erste ist 0).
var edges: PackedFloat64Array = [0.0]
## Anteil der verbleibenden Notabschaltung (0 = keine).
var shutdown_fraction: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Werte setzen und neu zeichnen.
func set_values(p_heat: float, p_edges: PackedFloat64Array, p_shutdown_fraction: float) -> void:
	heat = clampf(p_heat, 0.0, 1.0)
	edges = p_edges if not p_edges.is_empty() else PackedFloat64Array([0.0])
	shutdown_fraction = clampf(p_shutdown_fraction, 0.0, 1.0)
	queue_redraw()


## Farbe des Bandes [param index].
static func band_color(index: int) -> Color:
	return BAND_COLORS[clampi(index, 0, BAND_COLORS.size() - 1)]


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	draw_rect(Rect2(0, 0, w, h), COLOR_BG)
	if shutdown_fraction > 0.0:
		draw_rect(Rect2(0, 0, w * shutdown_fraction, h), COLOR_SHUTDOWN)
		return
	# Bänder als dunkle Hinterlegung, Füllung bis zur Wärmelast in der Farbe des Bandes.
	for i: int in edges.size():
		var x0: float = edges[i] * w
		var x1: float = (edges[i + 1] if i + 1 < edges.size() else 1.0) * w
		var c: Color = band_color(i)
		draw_rect(Rect2(x0, 0, x1 - x0, h), Color(c, 0.28))
		var fill_end: float = minf(x1, heat * w)
		if fill_end > x0:
			draw_rect(Rect2(x0, 2, fill_end - x0, h - 4), c)
		if i > 0:
			draw_line(Vector2(x0, 0), Vector2(x0, h), Color(0, 0, 0, 0.6), 1.0)
	var mx: float = heat * w
	draw_line(Vector2(mx, -2), Vector2(mx, h + 2), COLOR_MARK, 2.0)

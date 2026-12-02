class_name BuildGlyph
extends Control
## Kleines Symbol neben dem Bau-Text (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2: „Form + Icon,
## nicht nur Farbe“): Haken, Kreuz, Schloss, Münze, Hang, Block. Gezeichnet, damit es in jeder
## Auflösung scharf bleibt; die Form allein trägt die Bedeutung, die Farbe verstärkt sie.

const LINE: float = 3.0
const COLOR_INK: Color = Color(0.1, 0.1, 0.18, 1.0)

var glyph: String = BuildText.GLYPH_OK:
	set(v):
		glyph = v
		queue_redraw()
var color: Color = ToonTheme.COLOR_GOOD:
	set(v):
		color = v
		queue_redraw()


func _init(
	p_glyph: String = BuildText.GLYPH_OK, p_color: Color = ToonTheme.COLOR_GOOD, px: float = 22.0
) -> void:
	name = "BuildGlyph"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(px, px)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph = p_glyph
	color = p_color


func _draw() -> void:
	var s: Vector2 = size
	var r: float = minf(s.x, s.y) * 0.5
	var c: Vector2 = s * 0.5
	draw_circle(c, r, color)
	draw_arc(c, r - 1.0, 0.0, TAU, 28, COLOR_INK, 2.0, true)
	match glyph:
		BuildText.GLYPH_OK:
			draw_polyline(
				PackedVector2Array(
					[
						c + Vector2(-0.5, 0.0) * r,
						c + Vector2(-0.1, 0.45) * r,
						c + Vector2(0.55, -0.4) * r
					]
				),
				COLOR_INK,
				LINE,
				true
			)
		BuildText.GLYPH_LOCK:
			draw_rect(Rect2(c + Vector2(-0.4, -0.05) * r, Vector2(0.8, 0.6) * r), COLOR_INK)
			draw_arc(c + Vector2(0.0, -0.1) * r, 0.28 * r, PI, TAU, 12, COLOR_INK, LINE * 0.8, true)
		BuildText.GLYPH_MONEY:
			draw_arc(c, 0.42 * r, 0.0, TAU, 20, COLOR_INK, LINE * 0.8, true)
			draw_line(
				c + Vector2(0.0, -0.22) * r, c + Vector2(0.0, 0.22) * r, COLOR_INK, LINE * 0.8, true
			)
		BuildText.GLYPH_STEEP:
			draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(-0.55, 0.45) * r,
						c + Vector2(0.55, 0.45) * r,
						c + Vector2(0.55, -0.35) * r
					]
				),
				COLOR_INK
			)
		BuildText.GLYPH_BLOCK:
			draw_rect(Rect2(c + Vector2(-0.42, -0.42) * r, Vector2(0.84, 0.84) * r), COLOR_INK)
		_:
			draw_line(c + Vector2(-0.4, -0.4) * r, c + Vector2(0.4, 0.4) * r, COLOR_INK, LINE, true)
			draw_line(c + Vector2(0.4, -0.4) * r, c + Vector2(-0.4, 0.4) * r, COLOR_INK, LINE, true)

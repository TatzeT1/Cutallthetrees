class_name CasinoCards
extends RefCounted
## Spielkarten für das Blackjack-Fenster, gezeichnet auf ein [CanvasItem] (keine Bilddateien):
## Vorderseite mit Rang und Farbe aus Formen, Rückseite in Petrol mit Raster. Karten sind
## 0..51 wie in [CasinoBlackjack] (Rang = c % 13, Farbe = c / 13: Pik, Herz, Karo, Kreuz).

const SIZE: Vector2 = Vector2(72.0, 104.0)
const RANKS: PackedStringArray = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const COLOR_RED: Color = Color(0.78, 0.1, 0.12)
const COLOR_BLACK: Color = Color(0.1, 0.1, 0.14)
const COLOR_BACK: Color = Color(0.04, 0.34, 0.4)


static func is_red_suit(suit: int) -> bool:
	return suit == 1 or suit == 2


## Zeichnet Karte [param card] mit linker oberer Ecke [param at]; [param face_up] false = Rücken.
static func draw(ci: CanvasItem, at: Vector2, card: int, face_up: bool) -> void:
	var r: Rect2 = Rect2(at, SIZE)
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.set_corner_radius_all(8)
	box.set_border_width_all(3)
	box.border_color = ToonTheme.COLOR_INK
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	box.shadow_offset = Vector2(0.0, 3.0)
	box.shadow_size = 1
	if not face_up:
		box.bg_color = COLOR_BACK
		ci.draw_style_box(box, r)
		for i: int in 5:
			var y: float = r.position.y + 14.0 + float(i) * 19.0
			ci.draw_line(
				Vector2(r.position.x + 10.0, y),
				Vector2(r.end.x - 10.0, y),
				Color(1, 1, 1, 0.22),
				2.0
			)
		ci.draw_circle(r.get_center(), 14.0, Color(1, 1, 1, 0.2))
		return
	box.bg_color = Color(0.99, 0.98, 0.94)
	ci.draw_style_box(box, r)
	var suit: int = floori(float(card) / 13.0)
	var color: Color = COLOR_RED if is_red_suit(suit) else COLOR_BLACK
	var font: Font = ToonTheme.font(700)
	var label: String = RANKS[card % 13]
	ci.draw_string(
		font, r.position + Vector2(8.0, 25.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, color
	)
	draw_suit(ci, suit, r.position + Vector2(18.0, 38.0), 7.0, color)
	draw_suit(ci, suit, r.get_center() + Vector2(0.0, 6.0), 17.0, color)


## Farbzeichen (0 Pik, 1 Herz, 2 Karo, 3 Kreuz) um [param c] mit Größe [param s].
static func draw_suit(ci: CanvasItem, suit: int, c: Vector2, s: float, color: Color) -> void:
	match suit:
		0:
			_heart(ci, c + Vector2(0.0, s * 0.1), s, color, true)
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(0.0, s * 0.2),
						c + Vector2(-s * 0.3, s * 1.1),
						c + Vector2(s * 0.3, s * 1.1)
					]
				),
				color
			)
		1:
			_heart(ci, c, s, color, false)
		2:
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(0.0, -s),
						c + Vector2(s * 0.75, 0.0),
						c + Vector2(0.0, s),
						c + Vector2(-s * 0.75, 0.0)
					]
				),
				color
			)
		_:
			ci.draw_circle(c + Vector2(0.0, -s * 0.45), s * 0.42, color)
			ci.draw_circle(c + Vector2(-s * 0.45, s * 0.2), s * 0.42, color)
			ci.draw_circle(c + Vector2(s * 0.45, s * 0.2), s * 0.42, color)
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(0.0, 0.0),
						c + Vector2(-s * 0.3, s * 1.0),
						c + Vector2(s * 0.3, s * 1.0)
					]
				),
				color
			)


static func _heart(ci: CanvasItem, c: Vector2, s: float, color: Color, up: bool) -> void:
	var k: float = -1.0 if up else 1.0
	ci.draw_circle(c + Vector2(-s * 0.5, -s * 0.3 * k), s * 0.55, color)
	ci.draw_circle(c + Vector2(s * 0.5, -s * 0.3 * k), s * 0.55, color)
	ci.draw_colored_polygon(
		PackedVector2Array(
			[
				c + Vector2(-s * 1.03, -s * 0.15 * k),
				c + Vector2(s * 1.03, -s * 0.15 * k),
				c + Vector2(0.0, s * 1.0 * k)
			]
		),
		color
	)

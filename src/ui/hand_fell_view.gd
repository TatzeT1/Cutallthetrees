class_name HandFellView
extends Control
## Anzeige des Hand-Fäll-Minigames ([HandFellGame]) als Tafel rechts neben dem Fadenkreuz; die Welt
## bleibt sichtbar. Richtung: Draufsicht auf den Stamm mit Pfeil der Fallrichtung (Farbe = Bewertung
## nach [HandFellRules]), Spieler und Annahme als Marken. Kerbe und Schnitt: der Stammdurchmesser
## als
## Balken, links die Fallseite mit der Kerbe, rechts die Gegenseite mit dem Sägeblatt; die grüne
## Zone zeigt, wo die Bruchleiste stehen bleiben soll. Darüber das Fenster des Treffers bzw. die
## Schnittlinie. Nur Zeichnen (`_draw`, keine Kinder); die Eingabe liest [HandFellControl].

const PANEL_SIZE: Vector2 = Vector2(380.0, 232.0)
const OFFSET: Vector2 = Vector2(250.0, 40.0)
const FLASH_S: float = 0.8
const COLOR_OUTER: Color = Color(0.3, 0.72, 0.34)
const COLOR_PERFECT: Color = Color(1.0, 0.86, 0.25)
const COLOR_POINTER: Color = Color(1.0, 0.45, 0.32)
const COLOR_TRACK: Color = Color(0.1, 0.1, 0.14)
const COLOR_WOOD: Color = Color(0.82, 0.64, 0.4)
const COLOR_WOOD_DARK: Color = Color(0.45, 0.3, 0.16)
const COLOR_TAGS: Dictionary[String, Color] = {
	HandFellRules.TAG_FREE: Color(0.92, 0.92, 0.92),
	HandFellRules.TAG_PICKUP: Color(0.3, 0.8, 0.38),
	HandFellRules.TAG_HANG: Color(1.0, 0.62, 0.2),
	HandFellRules.TAG_NEAR: Color(0.95, 0.25, 0.22),
}
const TAG_KEYS: Dictionary[String, String] = {
	HandFellRules.TAG_FREE: "FELL_TAG_FREE",
	HandFellRules.TAG_PICKUP: "FELL_TAG_PICKUP",
	HandFellRules.TAG_HANG: "FELL_TAG_HANG",
	HandFellRules.TAG_NEAR: "FELL_TAG_NEAR",
}
## Meldung nach dem Fällen je Ergebnis ([member HandFellGame.outcome]).
const DONE_KEYS: Dictionary[String, String] = {
	HandFellRules.OUT_CLEAN: "FELL_DONE_CLEAN",
	HandFellRules.OUT_ROUGH: "FELL_DONE_ROUGH",
	HandFellRules.OUT_SNAP: "FELL_DONE_SNAP",
}
const TITLE_KEYS: Dictionary[int, String] = {
	HandFellGame.Phase.DIRECTION: "FELL_DIR_TITLE",
	HandFellGame.Phase.NOTCH: "FELL_NOTCH_TITLE",
	HandFellGame.Phase.CUT: "FELL_CUT_TITLE",
	HandFellGame.Phase.DONE: "FELL_CUT_TITLE",
}

var game: HandFellGame = null
## Blickrichtung des Spielers (x, z), Richtung vom Baum zum Spieler und zur Annahme (x, z; ZERO =
## keine) für die Draufsicht; Bewertung der gewählten Richtung ([constant HandFellRules.TAG_FREE]).
var heading: Vector2 = Vector2(0.0, -1.0)
var to_player: Vector2 = Vector2.ZERO
var to_pickup: Vector2 = Vector2.ZERO
var tag: String = HandFellRules.TAG_FREE
## Schnellfällen: Fortschritt 0..1 (-1 = kein Schnellfällen, es zeichnet dann das Minigame).
var quick: float = -1.0
var flash_t: float = 99.0
var flash_text: String = ""
var flash_color: Color = Color.WHITE
## true: die Rückmeldung verblasst nicht (Screenshots).
var hold_flash: bool = false


func _init() -> void:
	name = "HandFellView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## Rückmeldung (Text schon übersetzt) in Farbe [param col].
func flash(text: String, col: Color) -> void:
	flash_t = 0.0
	flash_text = text
	flash_color = col


func _process(delta: float) -> void:
	if not visible:
		return
	if not hold_flash:
		flash_t += delta
	queue_redraw()


func panel_rect() -> Rect2:
	var c: Vector2 = size * 0.5 + OFFSET
	return Rect2(c - PANEL_SIZE * 0.5, PANEL_SIZE)


func _draw() -> void:
	if quick >= 0.0:
		_draw_quick()
		return
	if game == null:
		return
	var r: Rect2 = panel_rect()
	draw_style_box(ToonTheme.card(Color(ToonTheme.COLOR_PAPER, 0.94), 14), r)
	var f: Font = ToonTheme.font(800)
	var title: String = TITLE_KEYS.get(game.phase, "FELL_DIR_TITLE")
	draw_string(
		f,
		r.position + Vector2(14.0, 26.0),
		tr(title),
		HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 28.0,
		18,
		ToonTheme.COLOR_INK
	)
	var body: Rect2 = Rect2(r.position + Vector2(14.0, 38.0), r.size - Vector2(28.0, 96.0))
	match game.phase:
		HandFellGame.Phase.DIRECTION:
			_draw_direction(body)
		HandFellGame.Phase.NOTCH:
			_draw_notch(body)
		_:
			_draw_cut(body)
	# Tastenhinweis: bis zu zwei Zeilen, lange Texte (EN) brechen um statt abgeschnitten zu werden.
	draw_multiline_string(
		ToonTheme.font(600),
		r.position + Vector2(14.0, r.size.y - 32.0),
		tr(_hint_key()),
		HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 28.0,
		14,
		2,
		ToonTheme.COLOR_MUTED
	)
	_draw_flash(r)


func _tag_key() -> String:
	var key: String = TAG_KEYS.get(tag, "FELL_TAG_FREE")
	return key


func _hint_key() -> String:
	match game.phase:
		HandFellGame.Phase.DIRECTION:
			return "FELL_DIR_HINT"
		HandFellGame.Phase.NOTCH:
			return "FELL_NOTCH_HINT_HOLD" if game.tool.is_hold() else "FELL_NOTCH_HINT_TAP"
	return "FELL_CUT_HINT"


## Weltrichtung (x, z) als Bildschirmrichtung: oben = Blickrichtung des Spielers.
func _screen(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return Vector2.ZERO
	return v.normalized().rotated(-Vector2(0.0, -1.0).angle_to(heading))


func _draw_direction(body: Rect2) -> void:
	var c: Vector2 = Vector2(body.position.x + 66.0, body.get_center().y + 6.0)
	var big: float = minf(body.size.y, 120.0) * 0.5
	draw_circle(c, big + 3.0, ToonTheme.COLOR_INK)
	draw_circle(c, big, COLOR_TRACK)
	draw_circle(c, 11.0, COLOR_WOOD_DARK)
	draw_circle(c, 8.0, COLOR_WOOD)
	if to_pickup != Vector2.ZERO:
		var p: Vector2 = c + _screen(to_pickup) * big * 0.82
		draw_circle(p, 6.0, COLOR_PERFECT)
		draw_arc(p, 8.0, 0.0, TAU, 16, ToonTheme.COLOR_INK, 2.0, true)
	if to_player != Vector2.ZERO:
		var q: Vector2 = c + _screen(to_player) * big * 0.62
		draw_circle(q, 6.0, Color(0.5, 0.75, 1.0))
		draw_arc(q, 8.0, 0.0, TAU, 16, ToonTheme.COLOR_INK, 2.0, true)
	var d: Vector2 = _screen(Vector2.from_angle(game.dir))
	var col: Color = COLOR_TAGS.get(tag, Color.WHITE)
	draw_line(c, c + d * big * 0.9, col, 6.0)
	var tip: Vector2 = c + d * big * 0.96
	var side: Vector2 = d.orthogonal()
	draw_colored_polygon(
		PackedVector2Array([tip, tip - d * 14.0 + side * 8.0, tip - d * 14.0 - side * 8.0]), col
	)
	var x: float = c.x + big + 20.0
	draw_multiline_string(
		ToonTheme.font(700),
		Vector2(x, c.y - 22.0),
		tr(_tag_key()),
		HORIZONTAL_ALIGNMENT_LEFT,
		body.end.x - x,
		15,
		4,
		col.darkened(0.45)
	)


## Balken des Stammdurchmessers: links Fallseite (Kerbe), rechts Gegenseite (Schnitt).
func _trunk(body: Rect2, y: float) -> Rect2:
	var bar: Rect2 = Rect2(Vector2(body.position.x + 6.0, y), Vector2(body.size.x - 12.0, 30.0))
	draw_rect(bar.grow(3.0), ToonTheme.COLOR_INK)
	draw_rect(bar, COLOR_WOOD)
	var d: float = bar.size.x * game.depth
	if d > 0.0:
		draw_rect(Rect2(bar.position, Vector2(d, bar.size.y)), COLOR_TRACK)
		draw_colored_polygon(
			PackedVector2Array(
				[
					bar.position,
					bar.position + Vector2(d, bar.size.y * 0.5),
					bar.position + Vector2(0.0, bar.size.y)
				]
			),
			COLOR_WOOD_DARK
		)
	var cx: float = bar.end.x - bar.size.x * game.cut
	if game.cut > 0.0:
		draw_rect(
			Rect2(Vector2(cx, bar.position.y), Vector2(bar.end.x - cx, bar.size.y)), COLOR_TRACK
		)
	return bar


func _draw_notch(body: Rect2) -> void:
	var track: Rect2 = Rect2(body.position + Vector2(6.0, 4.0), Vector2(body.size.x - 12.0, 24.0))
	draw_rect(track.grow(3.0), ToonTheme.COLOR_INK)
	draw_rect(track, COLOR_TRACK)
	var w: float = game.tool.window
	if game.tool.is_hold():
		var cx: float = track.position.x + track.size.x * game.target_c
		draw_rect(
			Rect2(
				Vector2(cx - w * track.size.x, track.position.y),
				Vector2(2.0 * w * track.size.x, track.size.y)
			),
			Color(COLOR_OUTER, 0.55)
		)
		draw_rect(
			Rect2(Vector2(cx - 2.0, track.position.y), Vector2(4.0, track.size.y)), COLOR_PERFECT
		)
		var gx: float = track.position.x + track.size.x * game.guide
		var col: Color = COLOR_POINTER if game.notching else ToonTheme.COLOR_PAPER_DARK
		draw_rect(
			Rect2(Vector2(gx - 3.0, track.position.y - 6.0), Vector2(6.0, track.size.y + 12.0)), col
		)
	else:
		var x0: float = track.position.x + track.size.x * (game.target_c - w)
		draw_rect(
			Rect2(Vector2(x0, track.position.y), Vector2(2.0 * w * track.size.x, track.size.y)),
			COLOR_OUTER
		)
		var pw: float = w * HandFellGame.PERFECT_SHARE
		var px0: float = track.position.x + track.size.x * (game.target_c - pw)
		draw_rect(
			Rect2(Vector2(px0, track.position.y), Vector2(2.0 * pw * track.size.x, track.size.y)),
			COLOR_PERFECT
		)
		var mx: float = track.position.x + track.size.x * game.marker
		var mc: Color = ToonTheme.COLOR_PAPER_DARK if game.stumble > 0.0 else COLOR_POINTER
		draw_rect(
			Rect2(Vector2(mx - 3.0, track.position.y - 6.0), Vector2(6.0, track.size.y + 12.0)), mc
		)
	_trunk(body, track.end.y + 22.0)


func _draw_cut(body: Rect2) -> void:
	var bar: Rect2 = _trunk(body, body.position.y + 14.0)
	# Grüne Zone: Lage der Schnittkante, bei der die Bruchleiste passt.
	var lo: float = 1.0 - game.depth - game.def.hinge_center - game.tool.hinge_tol
	var hi: float = 1.0 - game.depth - game.def.hinge_center + game.tool.hinge_tol
	var xa: float = bar.end.x - bar.size.x * hi
	var xb: float = bar.end.x - bar.size.x * lo
	draw_rect(Rect2(Vector2(xa, bar.position.y - 10.0), Vector2(xb - xa, 8.0)), COLOR_OUTER)
	var sx: float = bar.end.x - bar.size.x * game.cut
	var col: Color = COLOR_POINTER if game.sawing else ToonTheme.COLOR_PAPER_DARK
	draw_rect(Rect2(Vector2(sx - 3.0, bar.position.y - 6.0), Vector2(6.0, bar.size.y + 12.0)), col)
	var left: float = bar.position.x + bar.size.x * game.depth
	draw_string(
		ToonTheme.font(700),
		Vector2(bar.position.x, bar.end.y + 26.0),
		tr("FELL_HINGE"),
		HORIZONTAL_ALIGNMENT_LEFT,
		bar.size.x,
		14,
		ToonTheme.COLOR_MUTED
	)
	var hc: Color = COLOR_OUTER if game.in_green() else COLOR_POINTER
	draw_rect(Rect2(Vector2(left, bar.end.y + 6.0), Vector2(maxf(sx - left, 0.0), 6.0)), hc)


func _draw_quick() -> void:
	var c: Vector2 = size * 0.5 + Vector2(0.0, 58.0)
	draw_arc(c, 26.0, 0.0, TAU, 40, Color(ToonTheme.COLOR_INK, 0.7), 8.0, true)
	draw_arc(
		c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(quick, 0.0, 1.0), 40, COLOR_PERFECT, 5.0, true
	)
	_draw_flash(Rect2(c - Vector2(150.0, 40.0), Vector2(300.0, 60.0)))


func _draw_flash(r: Rect2) -> void:
	if flash_t > FLASH_S or flash_text == "":
		return
	var k: float = flash_t / FLASH_S
	var col: Color = flash_color
	col.a = 1.0 - k * k
	var at: Vector2 = Vector2(r.get_center().x - 240.0, r.position.y - 10.0 - 28.0 * k)
	var f: Font = ToonTheme.font(800)
	var edge: Color = Color(ToonTheme.COLOR_INK, col.a)
	draw_string_outline(f, at, flash_text, HORIZONTAL_ALIGNMENT_CENTER, 480.0, 22, 6, edge)
	draw_string(f, at, flash_text, HORIZONTAL_ALIGNMENT_CENTER, 480.0, 22, col)

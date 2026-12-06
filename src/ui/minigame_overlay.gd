class_name MinigameOverlay
extends Control
## Anzeige des Hand-Minigames ([Minigame], Paket B10) als kleines Overlay rechts unterhalb des
## Fadenkreuzes: die Welt bleibt sichtbar (`docs/PLAN_BASIS.md` 2.3). Zeichnet je Typ Leiste,
## Ring, Kurbel, Halte-Balken oder Taktreihe mit Perfekt-Zone (Gold) und äußerem Fenster (Grün),
## darüber Stationsname und Akkord-Anzeige, daneben die kurze Rückmeldung des letzten Drucks.
## Die Eingabe liest [HandWorkControl]; hier wird nur gezeichnet (`_draw`, keine Kinder).

const PANEL_SIZE: Vector2 = Vector2(300.0, 150.0)
## Versatz der Mitte des Overlays zur Bildmitte (px).
const OFFSET: Vector2 = Vector2(210.0, 70.0)
const FLASH_S: float = 0.7
## Länge der Zeitachse der Leiste (Durchlauf plus Nachlauf), damit auch späte Fenster hineinpassen.
const AXIS: float = 1.0 + Minigame.TAIL
const COLOR_OUTER: Color = Color(0.3, 0.72, 0.34)
const COLOR_PERFECT: Color = Color(1.0, 0.86, 0.25)
const COLOR_POINTER: Color = Color(1.0, 0.45, 0.32)
const COLOR_TRACK: Color = Color(0.1, 0.1, 0.14)
const HINT_KEYS: Dictionary[String, String] = {
	Minigame.TAKT: "HAND_MINI_HINT_TAKT",
	Minigame.RING: "HAND_MINI_HINT_RING",
	Minigame.KREISEN: "HAND_MINI_HINT_KREISEN",
	Minigame.HALTEN: "HAND_MINI_HINT_HALTEN",
	Minigame.HAEMMERN: "HAND_MINI_HINT_HAEMMERN",
}

var game: Minigame = null
## Name der Station (Text, schon übersetzt) und Stand des Akkords.
var title: String = ""
var streak: int = 0
var streak_len: int = 3
## Zeit seit der letzten Rückmeldung, ihr Text und ihre Farbe.
var flash_t: float = 99.0
var flash_text: String = ""
var flash_color: Color = Color.WHITE
## true: die Rückmeldung verblasst nicht (Screenshots).
var hold_flash: bool = false


func _init() -> void:
	name = "MinigameOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## Rückmeldung zu einem Druck bzw. Ergebnis ([param grade] ist [constant Minigame.GRADE_MISS] …).
func show_grade(grade: int) -> void:
	flash_t = 0.0
	match grade:
		Minigame.GRADE_PERFECT:
			flash_text = tr("GYM_GAME_PERFECT")
			flash_color = COLOR_PERFECT
		Minigame.GRADE_HIT:
			flash_text = tr("GYM_GAME_GOOD")
			flash_color = Color(0.62, 0.95, 0.5)
		_:
			flash_text = tr("GYM_GAME_MISS")
			flash_color = ToonTheme.COLOR_BAD


func _process(delta: float) -> void:
	if not visible:
		return
	if not hold_flash:
		flash_t += delta
	queue_redraw()


## Rechteck des Overlays auf dem Bildschirm.
func panel_rect() -> Rect2:
	var c: Vector2 = size * 0.5 + OFFSET
	return Rect2(c - PANEL_SIZE * 0.5, PANEL_SIZE)


func _draw() -> void:
	if game == null:
		return
	var r: Rect2 = panel_rect()
	draw_style_box(ToonTheme.card(Color(ToonTheme.COLOR_PAPER, 0.94), 14), r)
	draw_string(
		ToonTheme.font(800),
		r.position + Vector2(14.0, 26.0),
		title,
		HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 90.0,
		18,
		ToonTheme.COLOR_INK
	)
	_draw_streak(r)
	var body: Rect2 = Rect2(r.position + Vector2(14.0, 38.0), r.size - Vector2(28.0, 70.0))
	match game.kind:
		Minigame.RING:
			_draw_ring(body)
		Minigame.KREISEN:
			_draw_crank(body)
		Minigame.HALTEN:
			_draw_hold(body)
		Minigame.HAEMMERN:
			_draw_beats(body)
		_:
			_draw_bar(body)
	var hint_key: String = HINT_KEYS.get(game.kind, "HAND_MINI_HINT_TAKT")
	draw_string(
		ToonTheme.font(600),
		r.position + Vector2(14.0, r.size.y - 12.0),
		tr(hint_key),
		HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 28.0,
		14,
		ToonTheme.COLOR_MUTED
	)
	_draw_flash(r)


## Akkord-Punkte oben rechts: ein Punkt je perfektem Gang der Serie, voll = Akkord-Bonus.
func _draw_streak(r: Rect2) -> void:
	var n: int = maxi(streak_len, 1)
	var got: int = streak % n
	if streak > 0 and got == 0:
		got = n
	for i: int in n:
		var c: Vector2 = Vector2(r.end.x - 18.0 - float(n - 1 - i) * 18.0, r.position.y + 20.0)
		draw_circle(c, 7.0, ToonTheme.COLOR_INK)
		draw_circle(c, 5.0, COLOR_PERFECT if i < got else ToonTheme.COLOR_PAPER_DARK)


## Streifen der Leiste: äußeres Fenster grün, Perfekt-Zone gold, beide um [param center_u].
func _bands(track: Rect2, center_u: float) -> void:
	var oh: float = game.outer_half()
	var ih: float = game.inner_half()
	var h: float = track.size.y - 4.0
	var y: float = track.position.y + 2.0
	_band(track, center_u - oh, center_u + oh, y, h, COLOR_OUTER)
	_band(track, center_u - ih, center_u + ih, y, h, COLOR_PERFECT)


## Streifen von [param u0] bis [param u1] (Zeitachse), an die Leiste gekürzt.
func _band(track: Rect2, u0: float, u1: float, y: float, h: float, col: Color) -> void:
	var x0: float = track.position.x + clampf(u0 / AXIS, 0.0, 1.0) * track.size.x
	var x1: float = track.position.x + clampf(u1 / AXIS, 0.0, 1.0) * track.size.x
	draw_rect(Rect2(Vector2(x0, y), Vector2(x1 - x0, h)), col)


func _track(body: Rect2) -> Rect2:
	var track: Rect2 = Rect2(body.position + Vector2(0.0, 22.0), Vector2(body.size.x, 26.0))
	draw_rect(track.grow(3.0), ToonTheme.COLOR_INK)
	draw_rect(track, COLOR_TRACK)
	return track


func _pointer(track: Rect2, u: float) -> void:
	var px: float = track.position.x + clampf(u / AXIS, 0.0, 1.0) * track.size.x
	var p: Rect2 = Rect2(
		Vector2(px - 3.0, track.position.y - 8.0), Vector2(6.0, track.size.y + 16.0)
	)
	draw_rect(p, COLOR_POINTER)


func _draw_bar(body: Rect2) -> void:
	var track: Rect2 = _track(body)
	_bands(track, game.marks[0])
	_pointer(track, game.progress())


func _draw_hold(body: Rect2) -> void:
	var track: Rect2 = _track(body)
	_bands(track, game.marks[0])
	var fill: float = clampf(game.progress(), 0.0, AXIS)
	var col: Color = COLOR_POINTER if game.holding else ToonTheme.COLOR_PAPER_DARK
	var bar: Rect2 = Rect2(
		track.position + Vector2(0.0, 6.0), Vector2(track.size.x * fill / AXIS, track.size.y - 12.0)
	)
	draw_rect(bar, Color(col, 0.85))
	_pointer(track, fill)


func _draw_ring(body: Rect2) -> void:
	var c: Vector2 = body.get_center() + Vector2(0.0, 4.0)
	var big: float = minf(body.size.y, body.size.x) * 0.5
	var target: float = big * (1.0 - game.marks[0])
	draw_circle(c, big + 3.0, ToonTheme.COLOR_INK)
	draw_circle(c, big, COLOR_TRACK)
	draw_arc(c, target, 0.0, TAU, 48, COLOR_OUTER, maxf(big * game.outer_half() * 2.0, 3.0), true)
	draw_arc(c, target, 0.0, TAU, 48, COLOR_PERFECT, maxf(big * game.inner_half() * 2.0, 2.0), true)
	var rad: float = maxf(big * (1.0 - minf(game.progress(), 1.0)), 1.0)
	draw_arc(c, rad, 0.0, TAU, 48, COLOR_POINTER, 4.0, true)


func _draw_crank(body: Rect2) -> void:
	var c: Vector2 = body.get_center() + Vector2(0.0, 4.0)
	var big: float = minf(body.size.y, body.size.x) * 0.5
	draw_circle(c, big + 3.0, ToonTheme.COLOR_INK)
	draw_circle(c, big, COLOR_TRACK)
	var oh: float = game.outer_half() * TAU
	var ih: float = game.inner_half() * TAU
	for i: int in game.marks.size():
		var a: float = -PI * 0.5 + game.marks[i] * TAU
		draw_arc(c, big * 0.8, a - oh, a + oh, 16, COLOR_OUTER, 10.0, true)
		draw_arc(c, big * 0.8, a - ih, a + ih, 12, COLOR_PERFECT, 10.0, true)
		if game.matched[i]:
			draw_circle(c + Vector2(cos(a), sin(a)) * big * 0.8, 6.0, ToonTheme.COLOR_PAPER)
	var ang: float = -PI * 0.5 + minf(game.progress(), 1.0) * TAU
	draw_line(c, c + Vector2(cos(ang), sin(ang)) * big * 0.95, COLOR_POINTER, 5.0)
	draw_circle(c, 6.0, COLOR_POINTER)


func _draw_beats(body: Rect2) -> void:
	var track: Rect2 = _track(body)
	var y: float = track.get_center().y
	for i: int in game.marks.size():
		var x: float = track.position.x + game.marks[i] / AXIS * track.size.x
		var hit: bool = game.matched[i]
		draw_circle(Vector2(x, y), 9.0 if hit else 7.0, COLOR_PERFECT if hit else COLOR_OUTER)
		draw_arc(Vector2(x, y), 11.0, 0.0, TAU, 20, ToonTheme.COLOR_INK, 2.0, true)
	_pointer(track, game.progress())


func _draw_flash(r: Rect2) -> void:
	if flash_t > FLASH_S or flash_text == "":
		return
	var k: float = flash_t / FLASH_S
	var col: Color = flash_color
	col.a = 1.0 - k * k
	var at: Vector2 = Vector2(r.get_center().x - 150.0, r.position.y - 10.0 - 28.0 * k)
	var f: Font = ToonTheme.font(800)
	var edge: Color = Color(ToonTheme.COLOR_INK, col.a)
	draw_string_outline(f, at, flash_text, HORIZONTAL_ALIGNMENT_CENTER, 300.0, 30, 7, edge)
	draw_string(f, at, flash_text, HORIZONTAL_ALIGNMENT_CENTER, 300.0, 30, col)

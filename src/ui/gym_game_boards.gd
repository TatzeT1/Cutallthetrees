class_name GymGameBoards
extends RefCounted
## Spielfelder der vier Tasten- und Mausspiele (User-Wunsch 2026-12-05): Rhythmus-Bahnen
## ([GymRhythmGame], Laufband), Halte-Leiste ([GymHoldGame], Klimmzugstange), Tasten-Folge
## ([GymComboGame], Boxsack) und Kreis-Feld ([GymCircleGame], Kurzhanteln). Alles wird mit `draw_*`
## prozedural auf die [GymGameView] gezeichnet (keine Bilddateien); die Funktionen laufen nur
## innerhalb von deren `_draw`. Die Geometrie (Spielfeld, Feld-Koordinaten) liegt ebenfalls hier,
## damit Anzeige und Mauseingabe dasselbe Feld meinen.

const COLOR_LANE: Color = Color(0.08, 0.07, 0.06, 0.5)
const COLOR_LEFT: Color = Color(0.36, 0.7, 0.96)
const COLOR_RIGHT: Color = Color(0.96, 0.52, 0.28)
const COLOR_GOOD: Color = Color(0.3, 0.78, 0.32)
const COLOR_GOLD: Color = Color(1.0, 0.86, 0.25)
## Abstand der Linie zum unteren Rand des Spielfelds (Rhythmus), Größe der Notenkästen.
const LINE_INSET: float = 62.0
const NOTE_SIZE: Vector2 = Vector2(86.0, 46.0)
## Beschriftung der Richtungstasten (Tastennamen, keine Übersetzung nötig).
const KEY_LABELS: PackedStringArray = ["A", "D", "W", "S"]


## Spielfeld auf dem Bildschirm (unter Zeit- und Trefferanzeige, über der XP-Leiste).
static func board_rect(size: Vector2) -> Rect2:
	var w: float = minf(size.x * 0.52, 620.0)
	var top: float = 216.0
	return Rect2(Vector2((size.x - w) * 0.5, top), Vector2(w, maxf(size.y - top - 170.0, 200.0)))


## Mitte und Radius des Kreis-Feldes (Pixel); Feld-Koordinaten sind Pixel ÷ Radius.
static func circle_center(size: Vector2) -> Vector2:
	var b: Rect2 = board_rect(size)
	return Vector2(b.get_center().x, b.position.y + b.size.y * 0.44)


static func circle_radius(size: Vector2) -> float:
	var b: Rect2 = board_rect(size)
	return minf(b.size.x, b.size.y) * 0.40


## Bahn der Halte-Leiste (Pixel); Feld-x −1 … 1 ist ihre volle Breite.
static func track_rect(size: Vector2) -> Rect2:
	var b: Rect2 = board_rect(size)
	var w: float = minf(size.x * 0.64, 780.0)
	return Rect2(Vector2((size.x - w) * 0.5, b.get_center().y - 40.0), Vector2(w, 40.0))


## Mitte der Kombo-Reihe.
static func combo_center(size: Vector2) -> Vector2:
	var b: Rect2 = board_rect(size)
	return Vector2(b.get_center().x, b.get_center().y - 10.0)


## Linie der Rhythmus-Bahnen (y) und Mittelpunkte der linken und rechten Bahn (x).
static func rhythm_line(size: Vector2) -> float:
	return board_rect(size).end.y - LINE_INSET


static func lane_x(size: Vector2, dir: int) -> float:
	var b: Rect2 = board_rect(size)
	return b.get_center().x + (-0.23 if dir == GymGame.DIR_LEFT else 0.23) * b.size.x


## Feld-Koordinaten eines Bildschirmpunkts [param px] für das Spiel [param kind].
static func field_of(kind: String, px: Vector2, size: Vector2) -> Vector2:
	if kind == GymGameDef.GAME_HOLD:
		var t: Rect2 = track_rect(size)
		return Vector2((px.x - t.get_center().x) / (t.size.x * 0.5), 0.0)
	var c: Vector2 = circle_center(size)
	return (px - c) / maxf(circle_radius(size), 1.0)


## Bildschirmort einer Treffer-Meldung ([param at] in Spielkoordinaten).
static func screen_of(kind: String, at: Vector2, size: Vector2) -> Vector2:
	match kind:
		GymGameDef.GAME_RHYTHM:
			return Vector2(lane_x(size, int(at.x)), rhythm_line(size) - 50.0)
		GymGameDef.GAME_HOLD:
			var t: Rect2 = track_rect(size)
			return Vector2(
				t.get_center().x + clampf(at.x, -1.1, 1.1) * t.size.x * 0.5, t.position.y - 70.0
			)
		GymGameDef.GAME_COMBO:
			return combo_center(size) + Vector2(0.0, -90.0)
		GymGameDef.GAME_CIRCLE:
			return circle_center(size) + at.limit_length(1.0) * circle_radius(size)
	return size * 0.5


## Eine Taste als Kästchen mit Beschriftung.
static func key_cap(
	v: GymGameView, c: Vector2, label: String, side: float, fill: Color, lit: float
) -> void:
	var r: Rect2 = Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
	v.draw_rect(r.grow(4.0), ToonTheme.COLOR_INK)
	v.draw_rect(r, fill.lerp(Color.WHITE, clampf(lit, 0.0, 1.0) * 0.6))
	v.text_at(c + Vector2(0.0, side * 0.2), label, int(side * 0.62), ToonTheme.COLOR_INK, 800, side)


## Pfeil-Dreieck in [param c], Richtung DIR_LEFT / DIR_RIGHT.
static func arrow(v: GymGameView, c: Vector2, dir: int, s: float, col: Color) -> void:
	var sgn: float = -1.0 if dir == GymGame.DIR_LEFT else 1.0
	var tri: PackedVector2Array = [
		c + Vector2(sgn * s, 0.0),
		c + Vector2(-sgn * s * 0.7, -s * 0.8),
		c + Vector2(-sgn * s * 0.7, s * 0.8)
	]
	v.draw_colored_polygon(tri, col)


# --- Rhythmus -----------------------------------------------------------------------------


static func draw_rhythm(v: GymGameView, g: GymRhythmGame, ctl: GymControl) -> void:
	var b: Rect2 = board_rect(v.size)
	var line_y: float = rhythm_line(v.size)
	var lead: float = g.def.r_lead_s
	var per_s: float = (line_y - b.position.y - 14.0) / lead
	var lane_w: float = b.size.x * 0.4
	var since: float = ctl.elapsed - ctl.last_dir_t
	for dir: int in [GymGame.DIR_LEFT, GymGame.DIR_RIGHT]:
		var col: Color = COLOR_LEFT if dir == GymGame.DIR_LEFT else COLOR_RIGHT
		var x: float = lane_x(v.size, dir)
		var lane: Rect2 = Rect2(Vector2(x - lane_w * 0.5, b.position.y), Vector2(lane_w, b.size.y))
		v.draw_rect(lane.grow(4.0), ToonTheme.COLOR_INK)
		v.draw_rect(lane, COLOR_LANE)
		var press: float = clampf(1.0 - since / 0.18, 0.0, 1.0) if ctl.last_dir == dir else 0.0
		var wpx: float = g.def.r_window_s * per_s
		var zone: Rect2 = Rect2(Vector2(lane.position.x, line_y - wpx), Vector2(lane_w, wpx * 2.0))
		v.draw_rect(zone, Color(col, 0.22 + 0.4 * press))
		v.draw_line(
			Vector2(lane.position.x, line_y),
			Vector2(lane.end.x, line_y),
			ToonTheme.COLOR_PAPER,
			4.0
		)
		key_cap(v, Vector2(x, line_y + 46.0), KEY_LABELS[dir], 46.0, col, press)
	for i: int in range(g.first, g.notes.size()):
		var n: GymRhythmGame.Note = g.notes[i]
		var until: float = g.until(n)
		if until > lead:
			break
		var c: Vector2 = Vector2(lane_x(v.size, n.dir), line_y - until * per_s)
		var col: Color = COLOR_LEFT if n.dir == GymGame.DIR_LEFT else COLOR_RIGHT
		var r: Rect2 = Rect2(c - NOTE_SIZE * 0.5, NOTE_SIZE)
		v.draw_rect(r.grow(3.0), ToonTheme.COLOR_INK)
		v.draw_rect(r, col)
		arrow(v, c, n.dir, 14.0, Color.WHITE)


# --- Halten -------------------------------------------------------------------------------


static func draw_hold(v: GymGameView, g: GymHoldGame, clock: float) -> void:
	var t: Rect2 = track_rect(v.size)
	var half: float = t.size.x * 0.5
	var mid: float = t.get_center().x
	v.draw_rect(t.grow(5.0), ToonTheme.COLOR_INK)
	v.draw_rect(t, Color(0.1, 0.09, 0.08))
	var zr: Rect2 = Rect2(
		Vector2(mid - g.def.h_zone * half, t.position.y),
		Vector2(g.def.h_zone * 2.0 * half, t.size.y)
	)
	var ok: bool = g.holding and g.in_zone()
	var glow: float = 0.8 + 0.2 * sin(clock * 9.0) if ok else 0.55
	v.draw_rect(zr, COLOR_GOOD * Color(glow, glow, glow, 1.0))
	v.draw_line(Vector2(mid, t.position.y - 8.0), Vector2(mid, t.end.y + 8.0), COLOR_GOLD, 3.0)
	# Balken: senkrechter Griff, grün im Ziel und gehalten, orange daneben, grau ohne Griff.
	var bx: float = mid + clampf(g.bar, -1.15, 1.15) * half
	var col: Color = Color(0.62, 0.62, 0.66)
	if g.holding:
		col = COLOR_GOOD.lightened(0.15) if g.in_zone() else GymGameView.COLOR_POINTER
	var br: Rect2 = Rect2(Vector2(bx - 12.0, t.position.y - 26.0), Vector2(24.0, t.size.y + 52.0))
	v.draw_rect(br.grow(4.0), ToonTheme.COLOR_INK)
	v.draw_rect(br, col)
	v.draw_rect(
		Rect2(br.position + Vector2(5.0, 6.0), Vector2(4.0, br.size.y - 12.0)), Color(1, 1, 1, 0.55)
	)
	var below: float = t.end.y + 62.0
	if not g.holding:
		var a: float = 0.65 + 0.35 * sin(clock * 7.0)
		v.text_at(
			Vector2(mid, below), v.tr("GYM_GAME_HOLD_NOW"), 32, Color(GymGameView.COLOR_PERFECT, a)
		)
	else:
		v.text_at(
			Vector2(mid, below), v.tr("GYM_GAME_HOLD_TIME") % g.zone_s, 30, ToonTheme.COLOR_PAPER
		)
	# Fortschritt des laufenden Abschnitts.
	var pr: Rect2 = Rect2(Vector2(mid - 120.0, below + 22.0), Vector2(240.0, 10.0))
	v.draw_rect(pr.grow(2.0), ToonTheme.COLOR_INK)
	v.draw_rect(pr, ToonTheme.COLOR_PAPER_DARK)
	var f: float = clampf(g.tick_in / maxf(g.def.h_tick_s, 0.01), 0.0, 1.0)
	v.draw_rect(Rect2(pr.position, Vector2(pr.size.x * f, pr.size.y)), COLOR_GOOD)


# --- Kombos -------------------------------------------------------------------------------


static func draw_combo(v: GymGameView, g: GymComboGame, ctl: GymControl, clock: float) -> void:
	var n: int = g.seq.size()
	var side: float = 84.0
	var gap: float = 18.0
	var c: Vector2 = combo_center(v.size)
	var x0: float = c.x - (n * side + (n - 1) * gap) * 0.5 + side * 0.5
	var since: float = ctl.elapsed - ctl.last_dir_t
	for i: int in n:
		var p: Vector2 = Vector2(x0 + i * (side + gap), c.y)
		var key: String = KEY_LABELS[g.seq[i]]
		if i < g.step:
			key_cap(v, p, key, side * 0.9, COLOR_GOOD, 0.0)
		elif i == g.step:
			var bump: float = 1.0 + 0.08 * sin(clock * 10.0)
			key_cap(v, p, key, side * bump, COLOR_GOLD, 0.0)
			if since < 0.2 and ctl.last_dir != g.seq[i]:
				key_cap(v, p, key, side * bump, Color(0.9, 0.25, 0.2), 0.0)
		else:
			key_cap(v, p, key, side * 0.9, ToonTheme.COLOR_PAPER, 0.0)
	var w: float = maxf(n * (side + gap), 260.0)
	var r: Rect2 = Rect2(Vector2(c.x - w * 0.5, c.y + side * 0.5 + 34.0), Vector2(w, 14.0))
	var frac: float = clampf(1.0 - g.seq_t / maxf(g.seq_limit, 0.01), 0.0, 1.0)
	v.draw_rect(r.grow(3.0), ToonTheme.COLOR_INK)
	v.draw_rect(r, ToonTheme.COLOR_PAPER_DARK)
	var tc: Color = COLOR_GOLD if frac > 0.4 else ToonTheme.COLOR_BAD
	v.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), tc)
	var quick: float = 1.0 - g.def.c_perfect_frac
	v.draw_line(
		Vector2(r.position.x + r.size.x * quick, r.position.y - 5.0),
		Vector2(r.position.x + r.size.x * quick, r.end.y + 5.0),
		COLOR_GOOD,
		3.0
	)


# --- Kreisen ------------------------------------------------------------------------------


static func draw_circle_game(v: GymGameView, g: GymCircleGame, clock: float) -> void:
	var c: Vector2 = circle_center(v.size)
	var r: float = circle_radius(v.size)
	v.draw_circle(c, r * 1.04, ToonTheme.COLOR_INK)
	v.draw_circle(c, r, Color(0.1, 0.09, 0.08, 0.45))
	v.draw_circle(c, g.def.k_min_radius * r, Color(0.0, 0.0, 0.0, 0.5))
	var pulse: float = 0.55 + 0.2 * sin(clock * 4.0)
	v.draw_arc(c, r * 0.72, 0.0, TAU, 72, Color(ToonTheme.COLOR_PAPER, pulse), 5.0, true)
	# Spur der Maus, nach hinten verblassend.
	var pts: Array[Vector2] = g.trail
	for i: int in range(1, pts.size()):
		var a: float = float(i) / float(pts.size())
		var p0: Vector2 = c + pts[i - 1].limit_length(1.05) * r
		var p1: Vector2 = c + pts[i].limit_length(1.05) * r
		v.draw_line(p0, p1, Color(GymGameView.COLOR_POINTER, a), 3.0 + 7.0 * a, true)
	if not pts.is_empty():
		var head: Vector2 = c + pts[pts.size() - 1].limit_length(1.05) * r
		v.draw_circle(head, 11.0, ToonTheme.COLOR_INK)
		v.draw_circle(head, 8.0, GymGameView.COLOR_PERFECT)
	_draw_pace(v, g, c, r)


## Tempo-Anzeige unter dem Feld: Band um das Bezugstempo, Nadel für das jetzige Tempo.
static func _draw_pace(v: GymGameView, g: GymCircleGame, c: Vector2, r: float) -> void:
	var w: float = r * 1.7
	var gr: Rect2 = Rect2(Vector2(c.x - w * 0.5, c.y + r + 30.0), Vector2(w, 16.0))
	v.draw_rect(gr.grow(3.0), ToonTheme.COLOR_INK)
	v.draw_rect(gr, ToonTheme.COLOR_PAPER_DARK)
	var top: float = g.def.k_rev_max
	if g.ref_tempo > 0.0:
		var lo: float = g.ref_tempo * (1.0 - g.def.k_hit_tol)
		var hi: float = g.ref_tempo * (1.0 + g.def.k_hit_tol)
		_band(v, gr, lo, hi, top, COLOR_GOOD)
		_band(
			v,
			gr,
			g.ref_tempo * (1.0 - g.def.k_perfect_tol),
			g.ref_tempo * (1.0 + g.def.k_perfect_tol),
			top,
			COLOR_GOLD
		)
	else:
		v.text_at(
			Vector2(c.x, gr.end.y + 30.0), v.tr("GYM_GAME_PACE_SET"), 22, ToonTheme.COLOR_PAPER, 700
		)
	var nx: float = gr.position.x + gr.size.x * clampf(g.tempo / top, 0.0, 1.0)
	v.draw_rect(
		Rect2(Vector2(nx - 3.0, gr.position.y - 6.0), Vector2(6.0, gr.size.y + 12.0)),
		GymGameView.COLOR_POINTER
	)


static func _band(v: GymGameView, gr: Rect2, lo: float, hi: float, top: float, col: Color) -> void:
	var x0: float = gr.position.x + gr.size.x * clampf(lo / top, 0.0, 1.0)
	var x1: float = gr.position.x + gr.size.x * clampf(hi / top, 0.0, 1.0)
	v.draw_rect(Rect2(Vector2(x0, gr.position.y), Vector2(x1 - x0, gr.size.y)), col)

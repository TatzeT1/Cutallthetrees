class_name GymGameView
extends Control
## Anzeige und Eingabe der Gym-Minigames (User-Wunsch 2026-12-05): Hantelleiste mit Zeiger
## ([GymTimingGame]), Hackstumpf mit leuchtenden Markierungen ([GymTargetsGame]), die Felder von
## Laufband, Klimmzug, Boxsack und Kurzhanteln ([GymGameBoards]), Treffer-Zahlen,
## Serien-Anzeige, Zeitleiste und am Rundenende der Stempel „Leistungsbeurteilung“. Gezeichnet
## wird per `_draw` aus dem Zustand von [GymControl] (`game`, `phase`, `result`); die Bilder liegen
## in `assets/ui/gym/` (Eigenerstellung, `docs/CREDITS.md`). Ohne Bilder zeichnet die Anzeige
## schlichte Flächen. Klicks gehen als Feld-Koordinaten an [method GymControl.click_at].

const TEX_BAR: String = "res://assets/ui/gym/bench_bar.png"
const TEX_STUMP: String = "res://assets/ui/gym/chop_stump.png"
const TEX_STAMP: String = "res://assets/ui/gym/stamp.png"
## Dunkle Bahn in der Leiste (Anteile von Breite und Höhe des Bildes).
const BAR_TRACK: Rect2 = Rect2(0.262, 0.415, 0.473, 0.185)
## Mitte der Stumpf-Oberseite im Bild (Anteile) und ihr Radius (Anteil der Bildbreite).
const STUMP_CENTER: Vector2 = Vector2(0.5, 0.52)
const STUMP_RADIUS: float = 0.37
## Neigung des Stempels (rad) und Innenfeld im Bild (Anteile).
const STAMP_TILT: float = -0.13
const STAMP_INNER: Rect2 = Rect2(0.2, 0.22, 0.58, 0.56)
const POP_LIFE: float = 0.9
const COLOR_ZONE: Color = Color(0.3, 0.78, 0.32)
const COLOR_PERFECT: Color = Color(1.0, 0.86, 0.25)
const COLOR_POINTER: Color = Color(1.0, 0.45, 0.32)
const COLOR_STAMP: Color = Color(0.62, 0.07, 0.12)

var ctl: GymControl = null

## true: Treffer-Zahlen verblassen nicht (Screenshots).
var hold_pops: bool = false
var _pops: Array[Dictionary] = []
var _shake: float = 0.0
var _combo_pop: float = 0.0
var _clock: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "GymGameView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 7


func setup(p_ctl: GymControl) -> void:
	ctl = p_ctl
	ctl.popped.connect(_on_popped)
	ctl.round_started.connect(func(_n: int) -> void: _pops.clear())
	ctl.round_finished.connect(func() -> void: _shake = 14.0)


## Behält nur die letzten [param n] Treffer-Zahlen (Screenshots).
func keep_last_pops(n: int) -> void:
	var keep: Array[Dictionary] = []
	for i: int in range(maxi(_pops.size() - n, 0), _pops.size()):
		keep.append(_pops[i])
	_pops = keep


func _on_popped(grade: int, combo: int, at: Vector2) -> void:
	var text: String = "GYM_GAME_MISS"
	var col: Color = ToonTheme.COLOR_BAD
	var fsize: int = 26
	match grade:
		GymTraining.GRADE_PERFECT:
			text = "GYM_GAME_PERFECT"
			col = COLOR_PERFECT
			fsize = 38
			_shake = maxf(_shake, 7.0)
		GymTraining.GRADE_HIT:
			text = "GYM_GAME_GOOD"
			col = Color(0.62, 0.95, 0.5)
			fsize = 30
			_shake = maxf(_shake, 3.5)
		_:
			_shake = maxf(_shake, 2.0)
	if grade != GymTraining.GRADE_MISS:
		_combo_pop = 1.0
	_pops.append({"text": tr(text), "at": _screen_of(at), "t": 0.0, "col": col, "size": fsize})
	if grade != GymTraining.GRADE_MISS and combo >= 2:
		var c: Vector2 = _screen_of(at) + Vector2(0.0, -34.0)
		_pops.append(
			{"text": tr("GYM_GAME_COMBO") % combo, "at": c, "t": 0.0, "col": col, "size": 22}
		)


func _process(delta: float) -> void:
	_clock += delta
	_shake = maxf(_shake - delta * 36.0, 0.0)
	_combo_pop = maxf(_combo_pop - delta * 4.0, 0.0)
	if not hold_pops:
		for p: Dictionary in _pops:
			p["t"] = (p["t"] as float) + delta
		_pops = _pops.filter(func(p: Dictionary) -> bool: return (p["t"] as float) < POP_LIFE)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if ctl == null:
		return
	if event is InputEventMouseMotion:
		ctl.pointer_at(_field_of((event as InputEventMouseMotion).position))
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if ctl.game is GymHoldGame and ctl.phase == GymControl.PHASE_PLAY:
			ctl.pointer_at(_field_of(mb.position))
			ctl.hold(mb.pressed)
			accept_event()
		elif mb.pressed:
			ctl.click_at(_field_of(mb.position))
			accept_event()


# --- Geometrie ----------------------------------------------------------------------------


## Rechteck der Hantelleiste auf dem Bildschirm.
func bar_rect() -> Rect2:
	var w: float = minf(size.x * 0.66, 980.0)
	var h: float = w * 254.0 / 1024.0
	return Rect2(Vector2((size.x - w) * 0.5, size.y * 0.6 - h * 0.5), Vector2(w, h))


## Bahn des Zeigers (Pixel).
func track_rect() -> Rect2:
	var b: Rect2 = bar_rect()
	return Rect2(b.position + BAR_TRACK.position * b.size, BAR_TRACK.size * b.size)


## Rechteck des Stumpf-Bildes.
func stump_rect() -> Rect2:
	var s: float = minf(size.y * 0.8, size.x * 0.56) * 0.6
	return Rect2(Vector2(size.x * 0.78 - s * 0.5, size.y * 0.5 - s * 0.5), Vector2(s, s))


## Mitte und Radius des Zielfeldes (Pixel).
func field_center() -> Vector2:
	var r: Rect2 = stump_rect()
	return r.position + STUMP_CENTER * r.size


func field_radius() -> float:
	return STUMP_RADIUS * stump_rect().size.x


func _field_of(px: Vector2) -> Vector2:
	var kind: String = ctl.game.kind() if ctl != null and ctl.game != null else ""
	if kind == GymGameDef.GAME_HOLD or kind == GymGameDef.GAME_CIRCLE:
		return GymGameBoards.field_of(kind, px, size)
	return (px - field_center()) / maxf(field_radius(), 1.0)


## Bildschirmort einer Treffer-Meldung ([param at] in Spielkoordinaten).
func _screen_of(at: Vector2) -> Vector2:
	if ctl == null or ctl.game == null:
		return size * 0.5
	if ctl.game.kind() == GymGameDef.GAME_TARGETS:
		return field_center() + at * field_radius()
	if ctl.game.kind() != GymGameDef.GAME_TIMING:
		return GymGameBoards.screen_of(ctl.game.kind(), at, size)
	var t: Rect2 = track_rect()
	return Vector2(t.position.x + at.x * t.size.x, t.position.y - 24.0)


# --- Zeichnen -----------------------------------------------------------------------------


func _draw() -> void:
	if ctl == null or not ctl.using():
		return
	var off: Vector2 = Vector2.ZERO
	if _shake > 0.0:
		off = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake
	draw_set_transform(off, 0.0, Vector2.ONE)
	if ctl.game != null and ctl.phase != GymControl.PHASE_RESULT:
		_draw_board()
		_draw_hud()
	for p: Dictionary in _pops:
		_draw_pop(p)
	if ctl.phase == GymControl.PHASE_RESULT:
		_draw_result()
	elif ctl.phase == GymControl.PHASE_READY:
		_draw_ready()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Spielfeld des laufenden Spiels zeichnen.
func _draw_board() -> void:
	match ctl.game.kind():
		GymGameDef.GAME_TARGETS:
			_draw_stump()
		GymGameDef.GAME_RHYTHM:
			GymGameBoards.draw_rhythm(self, ctl.game as GymRhythmGame, ctl)
		GymGameDef.GAME_HOLD:
			GymGameBoards.draw_hold(self, ctl.game as GymHoldGame, _clock)
		GymGameDef.GAME_COMBO:
			GymGameBoards.draw_combo(self, ctl.game as GymComboGame, ctl, _clock)
		GymGameDef.GAME_CIRCLE:
			GymGameBoards.draw_circle_game(self, ctl.game as GymCircleGame, _clock)
		_:
			_draw_bar()


## Zeile unter der Zeitleiste: Zähler des laufenden Spiels.
func _count_line(g: GymGame) -> String:
	match g.kind():
		GymGameDef.GAME_TIMING:
			return tr("GYM_GAME_REPS") % [g.hits, ctl.def().t_reps]
		GymGameDef.GAME_COMBO:
			var c: GymComboGame = g as GymComboGame
			return tr("GYM_GAME_COMBOS") % [c.sequences, ctl.def().c_reps]
	return tr("GYM_GAME_HITS") % g.hits


func text_at(
	pos: Vector2,
	text: String,
	fsize: int,
	col: Color,
	weight: int = 800,
	w: float = -1.0,
	align: int = HORIZONTAL_ALIGNMENT_CENTER
) -> void:
	var f: Font = ToonTheme.font(weight)
	var width: float = w if w > 0.0 else 900.0
	var at: Vector2 = pos
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width * 0.5
	draw_string_outline(
		f, at, text, align, width, fsize, maxi(int(fsize * 0.2), 3), ToonTheme.COLOR_INK
	)
	draw_string(f, at, text, align, width, fsize, col)


func _draw_hud() -> void:
	var g: GymGame = ctl.game
	# Zeitleiste oben.
	var w: float = minf(size.x * 0.4, 480.0)
	var r: Rect2 = Rect2(Vector2((size.x - w) * 0.5, 70.0), Vector2(w, 16.0))
	var frac: float = clampf(g.time_left() / maxf(g.duration, 0.01), 0.0, 1.0)
	draw_rect(r.grow(3.0), ToonTheme.COLOR_INK)
	draw_rect(r, ToonTheme.COLOR_PAPER_DARK)
	var tc: Color = ToonTheme.COLOR_SUN if frac > 0.25 else ToonTheme.COLOR_BAD
	draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), tc)
	text_at(Vector2(size.x * 0.5, 128.0), _count_line(g), 28, ToonTheme.COLOR_PAPER)
	# Serie rechts oben, wippt bei jedem Treffer.
	if g.combo >= 2:
		var s: float = 1.0 + 0.35 * _combo_pop
		var col: Color = COLOR_PERFECT if g.combo >= 5 else ToonTheme.COLOR_PAPER
		draw_set_transform(Vector2(size.x - 160.0, 200.0), 0.0, Vector2(s, s))
		text_at(Vector2.ZERO, tr("GYM_GAME_COMBO") % g.combo, 40, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Kurze Anleitung (und ein Satz Hausmitteilung) in der ersten Runde.
	if ctl.round_no <= 1 and g.elapsed < 7.0:
		var key: String = "GYM_GAME_HINT_" + g.kind().to_upper()
		text_at(Vector2(size.x * 0.5, 160.0), tr(key), 22, ToonTheme.COLOR_PAPER, 700)
		var flavor: String = "GYM_GAME_NOTE_" + g.kind().to_upper()
		if tr(flavor) != flavor:
			text_at(Vector2(size.x * 0.5, 188.0), tr(flavor), 18, ToonTheme.COLOR_SUN, 600)


func _draw_bar() -> void:
	var g: GymTimingGame = ctl.game as GymTimingGame
	var b: Rect2 = bar_rect()
	var tex: Texture2D = ToonTheme.ui_texture(TEX_BAR)
	var t: Rect2 = track_rect()
	if tex != null:
		draw_texture_rect(tex, b, false)
	else:
		draw_rect(b, ToonTheme.COLOR_INK)
		draw_rect(t, Color(0.1, 0.09, 0.08))
	# Zone: grün mit goldenem Perfekt-Streifen.
	var zx: float = t.position.x + (g.zone_center - g.zone_half) * t.size.x
	var zr: Rect2 = Rect2(
		Vector2(zx, t.position.y + 2.0), Vector2(g.zone_half * 2.0 * t.size.x, t.size.y - 4.0)
	)
	var glow: float = 0.75 + 0.25 * sin(_clock * 9.0)
	draw_rect(zr, COLOR_ZONE * Color(glow, glow, glow, 1.0))
	var pw: float = zr.size.x * ctl.def().t_perfect_frac
	var pr: Rect2 = Rect2(
		Vector2(zr.get_center().x - pw * 0.5, zr.position.y), Vector2(pw, zr.size.y)
	)
	draw_rect(pr, COLOR_PERFECT)
	draw_rect(zr, ToonTheme.COLOR_INK, false, 2.0)
	# Zeiger.
	var px: float = t.position.x + g.pos * t.size.x
	var pt: Rect2 = Rect2(Vector2(px - 4.0, t.position.y - 12.0), Vector2(8.0, t.size.y + 24.0))
	draw_rect(pt.grow(3.0), ToonTheme.COLOR_INK)
	draw_rect(pt, COLOR_POINTER)
	var tri: PackedVector2Array = [
		Vector2(px - 12.0, t.position.y - 26.0),
		Vector2(px + 12.0, t.position.y - 26.0),
		Vector2(px, t.position.y - 8.0)
	]
	draw_colored_polygon(tri, COLOR_POINTER)
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), ToonTheme.COLOR_INK, 3.0)


func _draw_stump() -> void:
	var g: GymTargetsGame = ctl.game as GymTargetsGame
	var r: Rect2 = stump_rect()
	var tex: Texture2D = ToonTheme.ui_texture(TEX_STUMP)
	if tex != null:
		draw_texture_rect(tex, r, false)
	else:
		draw_circle(field_center(), field_radius(), Color(0.85, 0.55, 0.25))
	var fr: float = field_radius()
	var pf: float = ctl.def().g_perfect_frac
	for m: GymTargetsGame.Marker in g.alive:
		var c: Vector2 = field_center() + m.pos * fr
		var rad: float = ctl.def().g_radius * fr
		var fresh: bool = m.age / m.life <= pf
		var a: float = clampf(m.left() * 1.6, 0.25, 1.0)
		var col: Color = COLOR_PERFECT if fresh else Color(1.0, 0.5, 0.2)
		col.a = a
		var ring: float = rad * (1.0 + 0.7 * maxf(1.0 - m.age / (m.life * pf), 0.0))
		draw_circle(c, rad * 1.18, Color(ToonTheme.COLOR_INK, a * 0.85))
		draw_circle(c, rad, col)
		draw_circle(c, rad * 0.45, Color(1.0, 1.0, 1.0, a * 0.9))
		draw_arc(c, ring, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, a), 3.0, true)


func _draw_pop(p: Dictionary) -> void:
	var t: float = (p["t"] as float) / POP_LIFE
	var col: Color = p["col"]
	col.a = 1.0 - t * t
	var at: Vector2 = (p["at"] as Vector2) + Vector2(0.0, -70.0 * t)
	var f: Font = ToonTheme.font(800)
	var fs: int = int((p["size"] as int) * (1.0 + 0.3 * maxf(1.0 - t * 6.0, 0.0)))
	var txt: String = p["text"]
	draw_string_outline(
		f,
		at - Vector2(450.0, 0.0),
		txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		900.0,
		fs,
		7,
		Color(ToonTheme.COLOR_INK, col.a)
	)
	draw_string(f, at - Vector2(450.0, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 900.0, fs, col)


func _draw_ready() -> void:
	var left: float = ctl.ready_left()
	var label: String = tr("GYM_GAME_READY") if left > 0.35 else tr("GYM_GAME_GO")
	text_at(Vector2(size.x * 0.5, size.y * 0.36), label, 64, ToonTheme.COLOR_SUN)


func _draw_result() -> void:
	var res: Dictionary = ctl.result
	var w: float = minf(size.x - 60.0, 860.0)
	var h: float = minf(size.y - 120.0, 400.0)
	var card: Rect2 = Rect2(Vector2((size.x - w) * 0.5, size.y * 0.46 - h * 0.5), Vector2(w, h))
	draw_style_box(ToonTheme.card(ToonTheme.COLOR_PAPER, 18), card)
	var x: float = card.position.x + 36.0
	var y: float = card.position.y + 52.0
	text_at(
		Vector2(x, y),
		tr("GYM_RESULT_TITLE"),
		34,
		ToonTheme.COLOR_INK,
		800,
		460.0,
		HORIZONTAL_ALIGNMENT_LEFT
	)
	var rate: float = res.get("rating", 0.0)
	y += 46.0
	var f: Font = ToonTheme.font(700)
	var ink: Color = ToonTheme.COLOR_INK
	draw_string(
		f,
		Vector2(x, y),
		tr("GYM_RESULT_RATING") % roundi(rate * 100.0),
		HORIZONTAL_ALIGNMENT_LEFT,
		460.0,
		24,
		ink
	)
	y += 34.0
	var line: String = (
		tr("GYM_RESULT_STATS") % [res.get("hits", 0), res.get("perfects", 0), res.get("combo", 0)]
	)
	draw_string(f, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, 460.0, 20, ToonTheme.COLOR_MUTED)
	var gain: PackedFloat64Array = res.get("gain", PackedFloat64Array())
	y += 16.0
	for i: int in mini(gain.size(), DefsProgress.STAT_COUNT):
		if gain[i] < 0.005:
			continue
		y += 32.0
		var txt: String = "+%s  %s" % [String.num(gain[i], 1), tr(GymPanel.STAT_KEYS[i])]
		draw_string(
			f,
			Vector2(x, y),
			txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			460.0,
			24,
			GymPanel.STAT_COLORS[i].darkened(0.25)
		)
	if ctl.result_ready():
		draw_string(
			f,
			Vector2(x, card.end.y - 56.0),
			tr("GYM_RESULT_NEXT"),
			HORIZONTAL_ALIGNMENT_LEFT,
			460.0,
			20,
			ToonTheme.COLOR_ACCENT
		)
		draw_string(
			f,
			Vector2(x, card.end.y - 28.0),
			tr("GYM_RESULT_LEAVE"),
			HORIZONTAL_ALIGNMENT_LEFT,
			460.0,
			20,
			ToonTheme.COLOR_MUTED
		)
	_draw_stamp(card, res)


## Stempel rechts auf der Karte: fällt groß hinein und schlägt mit Wackeln auf.
func _draw_stamp(card: Rect2, res: Dictionary) -> void:
	var t: float = clampf((ctl.phase_t - 0.35) / 0.28, 0.0, 1.0)
	if ctl.phase_t < 0.35:
		return
	var ease_t: float = 1.0 - pow(1.0 - t, 3.0)
	var s: float = lerpf(2.4, 1.0, ease_t)
	var side: float = minf(card.size.y - 20.0, 400.0)
	var c: Vector2 = Vector2(card.end.x - side * 0.5 - 26.0, card.get_center().y)
	var tex: Texture2D = ToonTheme.ui_texture(TEX_STAMP)
	draw_set_transform(c, STAMP_TILT, Vector2(s, s))
	var a: float = clampf(t * 1.5, 0.0, 1.0)
	var box: Rect2 = Rect2(Vector2(-side, -side) * 0.5, Vector2(side, side))
	if tex != null:
		draw_texture_rect(tex, box, false, Color(1.0, 1.0, 1.0, a))
	else:
		draw_rect(box, Color(COLOR_STAMP, a), false, 10.0)
	var inner: Rect2 = Rect2(box.position + STAMP_INNER.position * side, STAMP_INNER.size * side)
	var text: String = tr(str(res.get("stamp_key", "GYM_RATE_0_0")))
	var f: Font = ToonTheme.font(800)
	var fs: int = 22
	var wrap_w: float = inner.size.x
	var lines: Array = _wrap(f, text, fs, wrap_w)
	var ly: float = inner.get_center().y - (lines.size() - 1) * fs * 0.55 + fs * 0.3
	for ln: String in lines:
		draw_string(
			f,
			Vector2(inner.position.x, ly),
			ln,
			HORIZONTAL_ALIGNMENT_CENTER,
			wrap_w,
			fs,
			Color(COLOR_STAMP, a)
		)
		ly += fs * 1.1
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Bricht [param text] an Wortgrenzen auf Zeilen der Breite [param width].
func _wrap(f: Font, text: String, fs: int, width: float) -> Array:
	var lines: Array = []
	var cur: String = ""
	for word: String in text.split(" "):
		var cand: String = word if cur == "" else cur + " " + word
		if cur != "" and f.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x > width:
			lines.append(cur)
			cur = word
		else:
			cur = cand
	if cur != "":
		lines.append(cur)
	return lines

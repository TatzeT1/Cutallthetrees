class_name CasinoRouletteView
extends Control
## Roulette im Kasino-Fenster: Einsatzfeld (Zahlen, Dutzende, einfache Chancen), Chip-Auswahl,
## Rad mit Kugel und die letzten Zahlen. Klick legt den gewählten Chip auf ein Feld, Rechtsklick
## nimmt die Wette ab. „Drehen“ schickt alle Wetten als einen Befehl `casino_bet_roulette`; das
## Ergebnis steht dann schon im Kern, das Rad läuft nur als Anzeige aus. Ein Dreh bucht das Kapital
## sofort; das Fenster zeigt es erst, wenn die Kugel liegt ([signal settled]).

## Kurzer Satz unter dem Spielfeld: Text und Stimmung (1 Gewinn, -1 Verlust, 0 neutral).
signal status(text: String, mood: int)
## Der Croupier soll etwas sagen (Anlass aus [CasinoDealerLines]).
signal dealer_says(event: String)
## Der 3D-Croupier soll eine Action spielen (z. B. [constant CasinoDealer.SPIN]).
signal dealer_acts(action: String)
## Die Kugel liegt, die Auszahlung gilt jetzt für die Anzeige.
signal settled

## Reihenfolge der Fächer im europäischen Rad (im Uhrzeigersinn).
const WHEEL: PackedInt32Array = [
	0,
	32,
	15,
	19,
	4,
	21,
	2,
	25,
	17,
	34,
	6,
	27,
	13,
	36,
	11,
	30,
	8,
	23,
	10,
	5,
	24,
	16,
	33,
	1,
	20,
	14,
	31,
	9,
	22,
	18,
	29,
	7,
	28,
	12,
	35,
	3,
	26
]
const CELL_W: float = 46.0
const CELL_H: float = 54.0
const GRID_X: float = 52.0
const ORIGIN: Vector2 = Vector2(4.0, 4.0)
const WHEEL_C: Vector2 = Vector2(800.0, 150.0)
const WHEEL_R: float = 140.0
const SPIN_S: float = 4.4
const FELT: Color = Color(0.05, 0.3, 0.17)
const FELT_LIGHT: Color = Color(0.08, 0.38, 0.22)
const RED: Color = Color(0.7, 0.08, 0.1)
const BLACK: Color = Color(0.07, 0.07, 0.09)
const GOLD: Color = Color(0.9, 0.7, 0.25)

var chips: CasinoChips = CasinoChips.new()

var _def: DefsCasino.CasinoDef = null
var _cells: Array[Dictionary] = []
var _bets: Array[Dictionary] = []
var _spin: Button = null
var _clear: Button = null
var _total: Label = null
var _limit: Label = null
var _t: float = -1.0
var _rot0: float = 0.0
var _rot: float = 0.0
var _ball: float = 0.0
var _ball_r: float = WHEEL_R
var _result: Dictionary = {}
var _shown_number: int = -1


func _init() -> void:
	name = "Roulette"
	custom_minimum_size = Vector2(960.0, 440.0)
	_build_cells()
	chips.position = Vector2(4.0, 280.0)
	chips.changed.connect(queue_redraw)
	add_child(chips)
	_total = ToonTheme.label(18, ToonTheme.COLOR_TEXT, false, 700)
	_total.position = Vector2(4.0, 334.0)
	add_child(_total)
	_limit = ToonTheme.label(14, ToonTheme.COLOR_MUTED)
	_limit.position = Vector2(4.0, 362.0)
	add_child(_limit)
	_spin = ToonTheme.buy_button(210.0, ToonTheme.COLOR_SUN)
	_spin.position = Vector2(4.0, 390.0)
	_spin.pressed.connect(_on_spin)
	add_child(_spin)
	_clear = ToonTheme.buy_button(150.0, ToonTheme.COLOR_ROW)
	_clear.position = Vector2(226.0, 390.0)
	_clear.pressed.connect(_on_clear)
	add_child(_clear)
	set_process(false)


## Daten übernehmen und Texte setzen (beim Öffnen des Fensters).
func setup(c: DefsCasino.CasinoDef) -> void:
	_def = c
	chips.setup(c)
	_spin.text = tr("CASINO_RL_SPIN")
	_clear.text = tr("CASINO_RL_CLEAR")
	_bets.clear()
	refresh()


## Sperren und Summen nach dem Kapital nachführen.
func refresh() -> void:
	if _def == null or not GameManager.is_running():
		return
	var capital: float = GameManager.session.state.capital
	chips.refresh(capital)
	var staked: float = CasinoRoulette.staked(_bets)
	_total.text = tr("CASINO_RL_TOTAL") % CasinoText.money(staked)
	_limit.text = (
		tr("CASINO_LIMITS")
		% [CasinoText.money(_def.min_bet), CasinoText.money(_def.max_bet(capital))]
	)
	_spin.disabled = busy() or _bets.is_empty()
	_clear.disabled = busy() or _bets.is_empty()
	queue_redraw()


## Läuft gerade der Dreh?
func busy() -> bool:
	return _t >= 0.0


# --- Eingabe --------------------------------------------------------------------------------


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or busy() or _def == null:
		return
	for cell: Dictionary in _cells:
		if (cell["rect"] as Rect2).has_point(mb.position):
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_add_chip(cell["kind"] as String, cell["arg"] as int)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_remove(cell["kind"] as String, cell["arg"] as int)
			accept_event()
			return


func _add_chip(kind: String, arg: int) -> void:
	var capital: float = GameManager.session.state.capital
	var staked: float = CasinoRoulette.staked(_bets)
	var i: int = _find(kind, arg)
	if i < 0 and _bets.size() >= _def.max_bets:
		status.emit(tr("CASINO_RL_MAX_BETS") % _def.max_bets, -1)
		return
	var cur: float = CasinoRoulette.stake_of(_bets[i]) if i >= 0 else 0.0
	if cur + chips.value > _def.max_bet(capital):
		status.emit(CasinoText.error(CasinoCommands.BET_HIGH, _def, capital), -1)
		return
	if staked + chips.value > capital:
		status.emit(CasinoText.error(CasinoCommands.TOO_POOR, _def, capital), -1)
		dealer_says.emit(CasinoDealerLines.BROKE)
		return
	if i >= 0:
		_bets[i]["stake"] = cur + chips.value
	else:
		_bets.append({"kind": kind, "arg": arg, "stake": chips.value})
	status.emit("", 0)
	refresh()


func _remove(kind: String, arg: int) -> void:
	var i: int = _find(kind, arg)
	if i >= 0:
		_bets.remove_at(i)
		refresh()


func _find(kind: String, arg: int) -> int:
	for i: int in _bets.size():
		if _bets[i]["kind"] == kind and _bets[i]["arg"] == arg:
			return i
	return -1


func _on_clear() -> void:
	_bets.clear()
	refresh()


func _on_spin() -> void:
	if busy() or _bets.is_empty():
		return
	var capital: float = GameManager.session.state.capital
	var r: CommandResult = GameManager.submit(GameCommand.casino_bet_roulette(_bets))
	if not r.ok:
		status.emit(CasinoText.error(r.reason, _def, capital), -1)
		if r.reason == CasinoCommands.TOO_POOR or r.reason == CasinoCommands.BET_LOW:
			dealer_says.emit(CasinoDealerLines.BROKE)
		return
	_result = r.data
	_start_anim()


## Ergebnis ohne Animation setzen (Screenshots, Tests).
func show_result(number: int) -> void:
	_shown_number = number
	_t = -1.0
	_rot = 0.0
	_ball = (float(WHEEL.find(number)) + 0.5) * TAU / 37.0
	_ball_r = WHEEL_R * 0.78
	refresh()


# --- Rad ------------------------------------------------------------------------------------


func _start_anim() -> void:
	_t = 0.0
	_rot0 = _rot
	_shown_number = -1
	status.emit(tr("CASINO_RL_SPINNING"), 0)
	dealer_acts.emit(CasinoDealer.SPIN)
	set_process(true)
	refresh()


func _ease(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _process(delta: float) -> void:
	if _t < 0.0:
		set_process(false)
		return
	_t += delta
	var k: float = clampf(_t / SPIN_S, 0.0, 1.0)
	var e: float = _ease(k)
	var shown: int = _result["number"]
	var idx: int = WHEEL.find(shown)
	_rot = _rot0 + e * TAU * 2.0
	var pocket: float = _rot + (float(idx) + 0.5) * TAU / 37.0
	# Die Kugel läuft gegen das Rad und fällt in der letzten Phase in ihr Fach.
	_ball = pocket - (1.0 - e) * TAU * 6.0
	_ball_r = lerpf(WHEEL_R * 0.95, WHEEL_R * 0.78, _ease((k - 0.55) / 0.45))
	if k >= 1.0:
		_t = -1.0
		_finish()
	queue_redraw()


func _finish() -> void:
	var n: int = _result["number"]
	_shown_number = n
	var net: float = _result["net"]
	var back: float = _result["returned"]
	if back > 0.0 and net > 0.0:
		status.emit(tr("CASINO_RL_WIN") % [n, CasinoText.money(net)], 1)
		dealer_says.emit(CasinoDealerLines.WIN)
	elif n == 0:
		status.emit(tr("CASINO_RL_ZERO") % CasinoText.money(-net), -1)
		dealer_says.emit(CasinoDealerLines.ZERO)
	else:
		status.emit(tr("CASINO_RL_LOSE") % [n, CasinoText.money(-net)], -1 if net < 0.0 else 0)
		dealer_says.emit(CasinoDealerLines.LOSE if net < 0.0 else CasinoDealerLines.PUSH)
	_bets.clear()
	settled.emit()
	refresh()


# --- Zeichnen -------------------------------------------------------------------------------


func _build_cells() -> void:
	_cells.clear()
	_cell(
		CasinoRoulette.NUMBER,
		0,
		Rect2(ORIGIN, Vector2(GRID_X - 6.0, CELL_H * 3.0)),
		"0",
		FELT_LIGHT
	)
	for n: int in range(1, 37):
		var col: int = floori(float(n - 1) / 3.0)
		var row: int = 2 - (n - 1) % 3
		var r: Rect2 = Rect2(
			ORIGIN + Vector2(GRID_X + float(col) * CELL_W, float(row) * CELL_H),
			Vector2(CELL_W, CELL_H)
		)
		_cell(CasinoRoulette.NUMBER, n, r, str(n), RED if CasinoRoulette.is_red(n) else BLACK)
	var y2: float = ORIGIN.y + CELL_H * 3.0 + 6.0
	for d: int in 3:
		var r2: Rect2 = Rect2(
			Vector2(ORIGIN.x + GRID_X + float(d) * CELL_W * 4.0, y2), Vector2(CELL_W * 4.0, 40.0)
		)
		_cell(CasinoRoulette.DOZEN, d + 1, r2, "", FELT_LIGHT)
	var y3: float = y2 + 46.0
	var kinds: Array[String] = [
		CasinoRoulette.LOW,
		CasinoRoulette.EVEN,
		CasinoRoulette.RED,
		CasinoRoulette.BLACK,
		CasinoRoulette.ODD,
		CasinoRoulette.HIGH
	]
	for i: int in kinds.size():
		var col_c: Color = FELT_LIGHT
		if kinds[i] == CasinoRoulette.RED:
			col_c = RED
		elif kinds[i] == CasinoRoulette.BLACK:
			col_c = BLACK
		var r3: Rect2 = Rect2(
			Vector2(ORIGIN.x + GRID_X + float(i) * CELL_W * 2.0, y3), Vector2(CELL_W * 2.0, 40.0)
		)
		_cell(kinds[i], 0, r3, "", col_c)


func _cell(kind: String, arg: int, rect: Rect2, label: String, color: Color) -> void:
	_cells.append({"kind": kind, "arg": arg, "rect": rect, "label": label, "color": color})


func _cell_label(cell: Dictionary) -> String:
	var kind: String = cell["kind"]
	if kind == CasinoRoulette.DOZEN:
		return tr("CASINO_RL_DOZEN_%d" % (cell["arg"] as int))
	if kind == CasinoRoulette.NUMBER:
		return cell["label"] as String
	if kind == CasinoRoulette.RED or kind == CasinoRoulette.BLACK:
		return ""
	return tr("CASINO_RL_" + kind.to_upper())


func _draw() -> void:
	var font: Font = ToonTheme.font(700)
	var felt_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(GRID_X + CELL_W * 12.0 + 8.0, 296.0))
	draw_rect(felt_rect, FELT)
	draw_rect(felt_rect, GOLD, false, 3.0)
	for cell: Dictionary in _cells:
		var r: Rect2 = cell["rect"]
		draw_rect(r, cell["color"] as Color)
		draw_rect(r, Color(1, 1, 1, 0.8), false, 2.0)
		var text: String = _cell_label(cell)
		if text != "":
			var fs: int = 22 if (cell["kind"] as String) == CasinoRoulette.NUMBER else 16
			var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, fs).x
			draw_string(
				font,
				r.get_center() + Vector2(-w * 0.5, fs * 0.35),
				text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				fs,
				Color.WHITE
			)
		elif (
			(cell["kind"] as String) == CasinoRoulette.RED
			or (cell["kind"] as String) == CasinoRoulette.BLACK
		):
			_diamond(
				r.get_center(),
				12.0,
				(
					Color(0.95, 0.15, 0.15)
					if cell["kind"] == CasinoRoulette.RED
					else Color(0.4, 0.4, 0.45)
				)
			)
	for b: Dictionary in _bets:
		for cell: Dictionary in _cells:
			if cell["kind"] == b["kind"] and cell["arg"] == b["arg"]:
				_chip((cell["rect"] as Rect2).get_center(), CasinoRoulette.stake_of(b))
	_draw_history(font)
	_draw_wheel(font)


func _diamond(c: Vector2, s: float, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array(
			[
				c + Vector2(0, -s),
				c + Vector2(s * 0.8, 0),
				c + Vector2(0, s),
				c + Vector2(-s * 0.8, 0)
			]
		),
		color
	)


func _chip(c: Vector2, amount: float) -> void:
	draw_circle(c + Vector2(0, 2), 15.0, Color(0, 0, 0, 0.4))
	draw_circle(c, 15.0, ToonTheme.COLOR_INK)
	draw_circle(c, 13.0, GOLD)
	draw_arc(c, 9.5, 0.0, TAU, 20, Color(1, 1, 1, 0.8), 1.5)
	var text: String = GameManager.number_format.compact(amount)
	var font: Font = ToonTheme.font(700)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 11).x
	draw_string(
		font,
		c + Vector2(-w * 0.5, 4.0),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		11,
		ToonTheme.COLOR_INK
	)


func _draw_history(font: Font) -> void:
	if not GameManager.is_running():
		return
	var hist: Array[int] = GameManager.session.state.casino.history
	var x: float = 400.0
	var y: float = 392.0
	draw_string(
		font,
		Vector2(x, y - 6.0),
		tr("CASINO_RL_HISTORY"),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		14,
		ToonTheme.COLOR_MUTED
	)
	var shown: int = mini(hist.size(), 12)
	for i: int in shown:
		var n: int = hist[hist.size() - 1 - i]
		var r: Rect2 = Rect2(Vector2(x + float(i) * 38.0, y), Vector2(34.0, 34.0))
		var col: Color = FELT_LIGHT if n == 0 else (RED if CasinoRoulette.is_red(n) else BLACK)
		draw_rect(r, col)
		draw_rect(r, Color(1, 1, 1, 0.7), false, 2.0)
		var text: String = str(n)
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 16).x
		draw_string(
			font,
			r.get_center() + Vector2(-w * 0.5, 6.0),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			16,
			Color.WHITE
		)


func _draw_wheel(font: Font) -> void:
	var c: Vector2 = WHEEL_C
	draw_circle(c, WHEEL_R + 12.0, Color(0.2, 0.1, 0.06))
	draw_circle(c, WHEEL_R + 12.0, GOLD, false, 3.0)
	var step: float = TAU / 37.0
	for i: int in 37:
		var n: int = WHEEL[i]
		var a0: float = _rot + float(i) * step
		var a1: float = a0 + step
		var col: Color = FELT_LIGHT if n == 0 else (RED if CasinoRoulette.is_red(n) else BLACK)
		var pts: PackedVector2Array = PackedVector2Array()
		pts.append(c + Vector2.from_angle(a0) * WHEEL_R * 0.6)
		pts.append(c + Vector2.from_angle(a0) * WHEEL_R)
		pts.append(c + Vector2.from_angle(a1) * WHEEL_R)
		pts.append(c + Vector2.from_angle(a1) * WHEEL_R * 0.6)
		draw_colored_polygon(pts, col)
		draw_line(pts[0], pts[1], Color(1, 1, 1, 0.55), 1.0)
		var mid: Vector2 = c + Vector2.from_angle((a0 + a1) * 0.5) * WHEEL_R * 0.86
		var text: String = str(n)
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 11).x
		draw_string(
			font,
			mid + Vector2(-w * 0.5, 4.0),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			11,
			Color.WHITE
		)
	draw_circle(c, WHEEL_R * 0.6, Color(0.25, 0.13, 0.07))
	draw_circle(c, WHEEL_R * 0.42, GOLD * 0.8)
	draw_circle(c, WHEEL_R * 0.34, Color(0.18, 0.1, 0.06))
	if _shown_number >= 0:
		var col2: Color = (
			FELT_LIGHT
			if _shown_number == 0
			else (RED if CasinoRoulette.is_red(_shown_number) else BLACK)
		)
		draw_circle(c, WHEEL_R * 0.27, col2)
		var t: String = str(_shown_number)
		var w2: float = font.get_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 30).x
		draw_string(
			font, c + Vector2(-w2 * 0.5, 11.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 30, Color.WHITE
		)
	else:
		draw_circle(c, 7.0, GOLD)
	if busy() or _shown_number >= 0:
		var bp: Vector2 = c + Vector2.from_angle(_ball) * _ball_r
		draw_circle(bp + Vector2(1, 2), 7.0, Color(0, 0, 0, 0.45))
		draw_circle(bp, 6.5, Color(0.97, 0.97, 0.95))
		draw_circle(bp + Vector2(-2, -2), 2.0, Color.WHITE)

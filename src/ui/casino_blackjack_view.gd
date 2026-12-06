class_name CasinoBlackjackView
extends Control
## Blackjack im Kasino-Fenster: Karten von Geber und Spieler, Einsatz-Chips und die Züge Geben,
## Karte, Halten, Verdoppeln. Jeder Zug ist ein Befehl ([constant GameCommand.CASINO_BJ_DEAL]
## usw.); der Kern entscheidet sofort, das Fenster legt die Karten nur nacheinander auf und
## zeigt Kapital und Spruch erst, wenn alles liegt ([signal settled]). Eine begonnene Hand bleibt
## im Spielstand; beim erneuten Öffnen geht es dort weiter.

## Kurzer Satz unter dem Spielfeld: Text und Stimmung (1 Gewinn, -1 Verlust, 0 neutral).
signal status(text: String, mood: int)
## Der Croupier soll etwas sagen (Anlass aus [CasinoDealerLines]).
signal dealer_says(event: String)
## Alle Karten liegen, die Auszahlung gilt jetzt für die Anzeige.
signal settled

const DEAL_STEP_S: float = 0.34
const FELT: Color = Color(0.05, 0.3, 0.17)
const GOLD: Color = Color(0.9, 0.7, 0.25)
const CARD_STEP: float = 80.0

var chips: CasinoChips = CasinoChips.new()

var _def: DefsCasino.CasinoDef = null
var _deal: Button = null
var _hit: Button = null
var _stand: Button = null
var _double: Button = null
var _limit: Label = null
var _player: Array = []
var _dealer: Array = []
var _shown_p: int = 0
var _shown_d: int = 0
var _hole_open: bool = true
var _pending: bool = false
var _stake: float = 0.0
var _data: Dictionary = {}
var _acc: float = 0.0


func _init() -> void:
	name = "Blackjack"
	custom_minimum_size = Vector2(960.0, 450.0)
	chips.position = Vector2(4.0, 330.0)
	chips.changed.connect(queue_redraw)
	add_child(chips)
	_limit = ToonTheme.label(14, ToonTheme.COLOR_MUTED)
	_limit.position = Vector2(4.0, 376.0)
	add_child(_limit)
	_deal = _button(ToonTheme.COLOR_SUN, 4.0, 210.0)
	_deal.pressed.connect(_on_deal)
	_hit = _button(ToonTheme.COLOR_ROW, 226.0, 150.0)
	_hit.pressed.connect(_on_move.bind(GameCommand.CASINO_BJ_HIT))
	_stand = _button(ToonTheme.COLOR_ROW, 388.0, 150.0)
	_stand.pressed.connect(_on_move.bind(GameCommand.CASINO_BJ_STAND))
	_double = _button(ToonTheme.COLOR_ROW, 550.0, 150.0)
	_double.pressed.connect(_on_move.bind(GameCommand.CASINO_BJ_DOUBLE))
	set_process(false)


func _button(color: Color, x: float, w: float) -> Button:
	var b: Button = ToonTheme.buy_button(w, color)
	b.position = Vector2(x, 402.0)
	add_child(b)
	return b


## Daten übernehmen, Texte setzen und eine laufende bzw. letzte Hand aus dem Spielstand zeigen.
func setup(c: DefsCasino.CasinoDef) -> void:
	_def = c
	chips.setup(c)
	_deal.text = tr("CASINO_BJ_DEAL")
	_hit.text = tr("CASINO_BJ_HIT")
	_stand.text = tr("CASINO_BJ_STAND")
	_double.text = tr("CASINO_BJ_DOUBLE")
	_pending = false
	_acc = 0.0
	var bj: Dictionary = GameManager.session.state.casino.bj
	if bj.is_empty():
		_player = []
		_dealer = []
		_stake = 0.0
		_shown_p = 0
		_shown_d = 0
	else:
		_player = (bj["player"] as Array).duplicate()
		_dealer = (bj["dealer"] as Array).duplicate()
		_stake = bj["stake"]
		_shown_p = _player.size()
		_shown_d = _dealer.size()
		_hole_open = _flag(bj, "done")
	refresh()


## Knöpfe und Sperren nach Spielstand und Ablauf nachführen.
func refresh() -> void:
	if _def == null or not GameManager.is_running():
		return
	var s: GameState = GameManager.session.state
	chips.refresh(s.capital)
	var active: bool = s.casino.hand_active()
	var idle: bool = not _pending
	chips.visible = not active
	_deal.disabled = active or not idle or chips.value <= 0.0 or chips.value > s.capital
	_hit.disabled = not (active and idle)
	_stand.disabled = not (active and idle)
	_double.disabled = not (
		active and idle and CasinoBlackjack.can_double(s.casino, _def) and _stake <= s.capital
	)
	_limit.visible = not active
	_limit.text = (
		tr("CASINO_LIMITS")
		% [CasinoText.money(_def.min_bet), CasinoText.money(_def.max_bet(s.capital))]
	)
	queue_redraw()


## Läuft gerade das Auslegen der Karten?
func busy() -> bool:
	return _pending


static func _flag(d: Dictionary, key: String) -> bool:
	var v: bool = d.get(key, false)
	return v


# --- Züge -----------------------------------------------------------------------------------


func _on_deal() -> void:
	if _pending:
		return
	var s: GameState = GameManager.session.state
	var r: CommandResult = GameManager.submit(GameCommand.casino_bj_deal(chips.value))
	if not r.ok:
		_rejected(r.reason, s.capital)
		return
	_player = (r.data["player"] as Array).duplicate()
	_dealer = (r.data["dealer"] as Array).duplicate()
	_shown_p = 0
	_shown_d = 0
	_hole_open = false
	_begin(r.data)
	dealer_says.emit(CasinoDealerLines.SHUFFLE)
	status.emit("", 0)


func _on_move(type: String) -> void:
	if _pending:
		return
	var s: GameState = GameManager.session.state
	var r: CommandResult = GameManager.submit(GameCommand.casino_bj(type))
	if not r.ok:
		_rejected(r.reason, s.capital)
		return
	_player = (r.data["player"] as Array).duplicate()
	_dealer = (r.data["dealer"] as Array).duplicate()
	_begin(r.data)


func _rejected(reason: String, capital: float) -> void:
	status.emit(CasinoText.error(reason, _def, capital), -1)
	if reason == CasinoCommands.TOO_POOR or reason == CasinoCommands.BET_LOW:
		dealer_says.emit(CasinoDealerLines.BROKE)
	refresh()


func _begin(data: Dictionary) -> void:
	_data = data
	_stake = data["stake"]
	_pending = true
	_acc = 0.0
	set_process(true)
	refresh()


func _process(delta: float) -> void:
	if not _pending:
		set_process(false)
		return
	_acc += delta
	if _acc < DEAL_STEP_S:
		return
	_acc = 0.0
	var done: bool = _flag(_data, "done")
	if _shown_p < _player.size() and _shown_p <= _shown_d:
		_shown_p += 1
	elif _shown_d < mini(_dealer.size(), 2):
		_shown_d += 1
	elif _shown_p < _player.size():
		_shown_p += 1
	elif done and not _hole_open:
		_hole_open = true
	elif _shown_d < _dealer.size():
		_shown_d += 1
	else:
		_land()
	queue_redraw()


func _land() -> void:
	_pending = false
	set_process(false)
	if _flag(_data, "done"):
		_hole_open = true
		_announce()
	else:
		var v: int = CasinoBlackjack.value(_player)
		status.emit(tr("CASINO_BJ_YOU") % v, 0)
	settled.emit()
	refresh()


func _announce() -> void:
	var outcome: String = _data["outcome"]
	var net: float = _data["net"]
	var key: String = "CASINO_BJ_RESULT_" + outcome.to_upper()
	var mood: int = 1 if net > 0.0 else (-1 if net < 0.0 else 0)
	var amount: float = absf(net)
	var text: String = tr(key)
	if outcome != CasinoBlackjack.PUSH:
		text = text % CasinoText.money(amount)
	status.emit(text, mood)
	dealer_says.emit(CasinoDealerLines.event_for_outcome(outcome))


## Zustand ohne Ablauf setzen (Screenshots): feste Karten und Anzeige.
func show_hand(player: Array, dealer: Array, hole_open: bool, stake: float) -> void:
	_player = player.duplicate()
	_dealer = dealer.duplicate()
	_shown_p = _player.size()
	_shown_d = _dealer.size()
	_hole_open = hole_open
	_stake = stake
	_pending = false
	refresh()


# --- Zeichnen -------------------------------------------------------------------------------


func _draw() -> void:
	var font: Font = ToonTheme.font(700)
	var felt: Rect2 = Rect2(Vector2.ZERO, Vector2(size.x, 320.0))
	draw_rect(felt, FELT)
	draw_rect(felt, GOLD, false, 3.0)
	_draw_hand(font, _dealer, _shown_d, Vector2(24.0, 40.0), not _hole_open, "CASINO_BJ_DEALER")
	_draw_hand(font, _player, _shown_p, Vector2(24.0, 186.0), false, "CASINO_BJ_PLAYER")
	if _stake > 0.0:
		var t: String = tr("CASINO_BJ_STAKE") % CasinoText.money(_stake)
		draw_string(
			font,
			Vector2(660.0, 70.0),
			t,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			24,
			Color(1.0, 0.9, 0.55)
		)
		draw_circle(Vector2(690.0, 130.0), 22.0, ToonTheme.COLOR_INK)
		draw_circle(Vector2(690.0, 130.0), 19.0, GOLD)
		draw_arc(Vector2(690.0, 130.0), 13.0, 0.0, TAU, 24, Color(1, 1, 1, 0.8), 2.0)
	draw_string(
		font,
		Vector2(440.0, 306.0),
		tr("CASINO_BJ_RULES"),
		HORIZONTAL_ALIGNMENT_RIGHT,
		500.0,
		14,
		Color(1, 1, 1, 0.75)
	)


func _draw_hand(
	font: Font, cards: Array, shown: int, at: Vector2, hide_hole: bool, label_key: String
) -> void:
	var visible_cards: Array = []
	for i: int in mini(shown, cards.size()):
		var face_up: bool = not (hide_hole and i == 1)
		CasinoCards.draw(self, at + Vector2(float(i) * CARD_STEP, 24.0), cards[i] as int, face_up)
		if face_up:
			visible_cards.append(cards[i])
	var head: String = tr(label_key)
	if not visible_cards.is_empty():
		head += "  " + str(CasinoBlackjack.value(visible_cards))
	draw_string(
		font, at + Vector2(0.0, 16.0), head, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, Color.WHITE
	)

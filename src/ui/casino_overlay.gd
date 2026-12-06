class_name CasinoOverlay
extends Control
## Kasino-Fenster der Basis: E an einem Tisch öffnet Roulette ([CasinoRouletteView]) oder
## Blackjack ([CasinoBlackjackView]). Oben Titel und Kapital, darunter der Croupier mit
## Sprechblase (Sprüche aus [CasinoDealerLines]), dann das Spiel, eine Statuszeile und
## „Schließen“. Die Welt ruht, die Maus ist frei; Esc, Tab, E oder „Schließen“ schließen. Alle
## Einsätze laufen als Befehle über [method GameManager.submit]; das Fenster liest nur.

signal opened
signal closed
## Der Croupier soll am Tisch [param table] die Action [param action] spielen ([CasinoDealer]).
signal dealer_acts(table: String, action: String)

const PANEL_WIDTH: float = 1010.0
const COLOR_DIM: Color = Color(0.03, 0.02, 0.05, 0.7)
const COLOR_BUBBLE: Color = Color(1.0, 0.98, 0.9)

## Darf das Fenster aufgehen? (Hauptszene: nicht über Dialogen.)
var can_open: Callable = Callable()
## Aktuelles Spiel: [constant CasinoLayout.ROULETTE] oder [constant CasinoLayout.BLACKJACK].
var game: String = ""

var roulette: CasinoRouletteView = CasinoRouletteView.new()
var blackjack: CasinoBlackjackView = CasinoBlackjackView.new()

var _lines: CasinoDealerLines = CasinoDealerLines.new()
var _title: Label
var _balance: Label
var _bubble: Label
var _tag: Label
var _status: Label
var _close: Button
var _shown_balance: float = 0.0


func _init() -> void:
	name = "CasinoOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = COLOR_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: Control = Control.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 22))
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	center.add_child(panel)
	WindowFit.bind(self, panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	v.add_child(head)
	_title = ToonTheme.label(28, ToonTheme.COLOR_ACCENT, false, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_balance = ToonTheme.label(24, ToonTheme.COLOR_TEXT, false, 700)
	head.add_child(_balance)
	v.add_child(_dealer_row())
	roulette.status.connect(_on_status)
	roulette.dealer_says.connect(say)
	roulette.dealer_acts.connect(_act)
	roulette.settled.connect(_on_settled)
	blackjack.status.connect(_on_status)
	blackjack.dealer_says.connect(say)
	blackjack.settled.connect(_on_settled)
	v.add_child(roulette)
	v.add_child(blackjack)
	_status = ToonTheme.label(20, ToonTheme.COLOR_TEXT, true, 700)
	_status.custom_minimum_size = Vector2(PANEL_WIDTH - 80.0, 30.0)
	v.add_child(_status)
	_close = ToonTheme.buy_button(220.0, ToonTheme.COLOR_ROW)
	_close.name = "CloseButton"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	v.add_child(_close)


func _dealer_row() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var who: VBoxContainer = VBoxContainer.new()
	who.add_child(CasinoDealerPortrait.new())
	_tag = ToonTheme.label(13, ToonTheme.COLOR_MUTED, false, 700)
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.add_child(_tag)
	row.add_child(who)
	var bubble: PanelContainer = PanelContainer.new()
	bubble.name = "Bubble"
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bubble.add_theme_stylebox_override("panel", ToonTheme.card(COLOR_BUBBLE, 18))
	_bubble = ToonTheme.label(20, ToonTheme.COLOR_TEXT, true, 600)
	bubble.add_child(_bubble)
	row.add_child(bubble)
	return row


func _ready() -> void:
	theme = ToonTheme.theme()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	for action: String in ["toggle_menu", "toggle_tree", "interact"]:
		if InputMap.has_action(action) and event.is_action_pressed(action, false, true):
			close()
			get_viewport().set_input_as_handled()
			return


## Öffnen am Tisch [param table] (nur im laufenden Spiel und wenn [member can_open] es erlaubt).
## true bei Erfolg.
func open(table: String) -> bool:
	if visible or not GameManager.is_running():
		return false
	if can_open.is_valid() and not can_open.call():
		return false
	var s: GameSession = GameManager.session
	if not s.defs.base.casino.enabled:
		return false
	game = table
	_tag.text = tr("CASINO_DEALER_TAG")
	_close.text = tr("CASINO_CLOSE")
	var is_roulette: bool = table == CasinoLayout.ROULETTE
	_title.text = tr("CASINO_TITLE_ROULETTE" if is_roulette else "CASINO_TITLE_BLACKJACK")
	roulette.visible = is_roulette
	blackjack.visible = not is_roulette
	if is_roulette:
		roulette.setup(s.defs.base.casino)
	else:
		blackjack.setup(s.defs.base.casino)
	_shown_balance = s.state.capital
	_update_balance()
	_status.text = ""
	say(CasinoDealerLines.GREET)
	visible = true
	opened.emit()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## Der Croupier sagt einen Spruch zum Anlass [param event] ([CasinoDealerLines]).
func say(event: String) -> void:
	_bubble.text = tr(_lines.pick(event))
	var action: String = _action_for(event)
	if action != "":
		_act(action)


func _act(action: String) -> void:
	dealer_acts.emit(game, action)


## Action des 3D-Croupiers zum Anlass des Spruchs: Mischen gibt Karten, Gewinn des Spielers
## und Verlust die Reaktionen ([CasinoDealerLines]); sonst "".
static func _action_for(event: String) -> String:
	match event:
		CasinoDealerLines.SHUFFLE:
			return CasinoDealer.DEAL
		CasinoDealerLines.WIN, CasinoDealerLines.BLACKJACK:
			return CasinoDealer.WIN_PLAYER
		CasinoDealerLines.LOSE, CasinoDealerLines.BUST, CasinoDealerLines.ZERO:
			return CasinoDealer.LOSE_PLAYER
	return ""


## Statuszeile: Stimmung 1 grün, −1 rot, 0 neutral.
func _on_status(text: String, mood: int) -> void:
	_status.text = text
	var color: Color = ToonTheme.COLOR_TEXT
	if mood > 0:
		color = ToonTheme.COLOR_GOOD
	elif mood < 0:
		color = ToonTheme.COLOR_BAD
	_status.add_theme_color_override("font_color", color)


func _on_settled() -> void:
	_shown_balance = GameManager.session.state.capital
	_update_balance()
	if game == CasinoLayout.ROULETTE:
		roulette.refresh()
	else:
		blackjack.refresh()


## Kapital für die Anzeige: bleibt auf dem alten Stand, bis Kugel bzw. Karten liegen.
func _update_balance() -> void:
	_balance.text = tr("CASINO_BALANCE") % CasinoText.money(_shown_balance)

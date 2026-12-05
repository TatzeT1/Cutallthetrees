class_name EventPanel
extends Control
## Ereignis-Karten rechts unter der Stamm-Leiste (Plan 2.6, M2 Schritt 4; seit M5.5 Teil 5 als
## Cartoon-Karten, Widerstand mit Taste F):
## - Umweltprüfer vor Ort: Restzeit und Button „Bestechen“ (auch in der Welt anklickbar)
## - laufender Bonus nach der Bestechung
## - Widerstand (Gerichtsstopp, Blockade, Recherche …): Wirkung, Preis, Button zum Beilegen,
##   bei Arten mit Ablaufzeit die Restzeit
## - Kettenzug-Finale: Karte „Kettenzug-Steuerung“ ([FinaleCard]) ganz oben
## Liest den Zustand über [method GameSession.events]; Aktionen über den GameManager.

const PANEL_WIDTH: float = 360.0
## Abstand der Karten zum rechten Bildrand (px).
const MARGIN_RIGHT: float = 14.0
const ICON_INSPECTOR: Texture2D = preload("res://assets/icons/inspector.svg")
const ICON_RESISTANCE: Texture2D = preload("res://assets/icons/resistance.svg")
const ICON_CLOCK: Texture2D = preload("res://assets/icons/clock.svg")

var _box: VBoxContainer
var _inspector_card: PanelContainer
var _inspector_title: Label
var _inspector_desc: Label
var _inspector_effect: Label
var _inspector_bar: ProgressBar
var _inspector_left: Label
var _bribe_button: Button
var _bonus_card: PanelContainer
var _bonus_label: Label
var _bonus_bar: ProgressBar
var _resistance_card: PanelContainer
var _resistance_title: Label
var _resistance_desc: Label
var _resistance_effect: Label
var _pay_button: Button
var _pay_note: Label
var _expire_row: HBoxContainer
var _expire_label: Label
var _expire_bar: ProgressBar
var _finale_card: FinaleCard


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.name = "Cards"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 8)
	_box.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	add_child(_box)
	_finale_card = FinaleCard.new()
	_box.add_child(_finale_card)
	_build_inspector()
	_build_bonus()
	_build_resistance()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place_box()
	resized.connect(_place_box)
	GameManager.ticked.connect(refresh)
	GameManager.clicked.connect(_on_clicked)
	GameManager.purchased.connect(refresh)
	GameManager.event_resolved.connect(refresh)
	GameManager.session_started.connect(_on_session_started)
	GameManager.finale_heated.connect(refresh)
	GameManager.finale_started.connect(refresh)
	GameManager.game_finished.connect(refresh)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()


## Ereignis-Karten rechts unter der Stamm-Leiste (Cartoon-HUD, M5.5 Teil 5). Rechts bündig
## nach der tatsächlichen Breite (Paket Q, H2: Zeilen ohne Umbruch dehnten die Karte über
## [constant PANEL_WIDTH], Text und Kauf-Knopf ragten dann rechts aus dem Bild).
func _place_box() -> void:
	var w: float = maxf(PANEL_WIDTH, _box.get_combined_minimum_size().x)
	_box.size = Vector2(w, 0.0)
	_box.position = Vector2(size.x - w - MARGIN_RIGHT, 128.0)


## Rechteck der Karten in Panel-Koordinaten (Tests: liegt ganz im Bild).
func cards_rect() -> Rect2:
	return Rect2(_box.position, _box.size)


## Unterkante (Panel-Koordinaten) der sichtbaren Karten; ohne Karte die Oberkante. Aus den
## Mindesthöhen der sichtbaren Karten berechnet, weil die Höhe der Spalte nach dem Ausblenden
## erst verzögert schrumpft (die Aufgabenliste weicht danach aus, R3-02).
func cards_bottom() -> float:
	var y: float = _box.position.y
	var n: int = 0
	for c: Node in _box.get_children():
		var ctl: Control = c as Control
		if ctl != null and ctl.visible:
			y += ctl.get_combined_minimum_size().y + (8.0 if n > 0 else 0.0)
			n += 1
	return y


## Karten aus dem aktuellen Zustand setzen.
func refresh() -> void:
	if not GameManager.is_running():
		_inspector_card.visible = false
		_bonus_card.visible = false
		_resistance_card.visible = false
		_finale_card.visible = false
		return
	var e: GameSession.EventStatus = GameManager.session.events()
	var fmt: NumberFormat = GameManager.number_format
	_finale_card.refresh(GameManager.session.finale(), fmt)
	_inspector_card.visible = e.inspector_visible
	if e.inspector_visible:
		_inspector_title.text = tr("EVENT_INSPECTOR_TITLE")
		_inspector_desc.text = tr("EVENT_INSPECTOR_DESC")
		_inspector_effect.text = (
			tr("EVENT_INSPECTOR_EFFECT")
			% [mult_text(fmt, e.bonus_rate_mult), fmt.duration(e.bonus_duration_s)]
		)
		_inspector_left.text = tr("EVENT_INSPECTOR_LEFT") % fmt.duration(ceilf(e.inspector_left_s))
		_inspector_bar.value = (
			e.inspector_left_s / e.inspector_window_s if e.inspector_window_s > 0.0 else 0.0
		)
		_bribe_button.text = tr("EVENT_INSPECTOR_BRIBE")
	_bonus_card.visible = e.has_bonus()
	if e.has_bonus():
		_bonus_label.text = (
			tr("EVENT_BONUS_ACTIVE")
			% [mult_text(fmt, e.bonus_rate_mult), fmt.duration(ceilf(e.bonus_left_s))]
		)
		_bonus_bar.value = e.bonus_left_s / e.bonus_duration_s if e.bonus_duration_s > 0.0 else 0.0
	_resistance_card.visible = e.has_resistance()
	if e.has_resistance():
		_resistance_title.text = tr(e.resistance_name_key)
		_resistance_desc.text = tr(e.resistance_desc_key)
		var pct: float = (e.resistance_rate_mult - 1.0) * 100.0
		_resistance_effect.text = tr("EVENT_RESISTANCE_EFFECT") % _percent_text(fmt, pct)
		var pay_key: String = (
			e.resistance_pay_key if e.resistance_pay_key != "" else "EVENT_RESISTANCE_PAY"
		)
		_pay_button.text = tr(pay_key) % fmt.money(e.resistance_cost)
		_expire_row.visible = e.resistance_left_s > 0.0
		if _expire_row.visible:
			_expire_label.text = (
				tr("EVENT_RESISTANCE_EXPIRES") % fmt.duration(ceilf(e.resistance_left_s))
			)
			_expire_bar.value = (
				e.resistance_left_s / e.resistance_duration_s
				if e.resistance_duration_s > 0.0
				else 0.0
			)
		_pay_button.disabled = not e.resistance_affordable
		_pay_note.visible = not e.resistance_affordable
		_pay_note.text = tr("EVENT_RESISTANCE_SHORT")
	_place_box()


## Button „Bestechen“ (Tests).
func bribe_button() -> Button:
	return _bribe_button


## Button „Beilegen“ (Tests).
func pay_button() -> Button:
	return _pay_button


## Karte „Kettenzug-Steuerung“ (Tests).
func finale_card() -> FinaleCard:
	return _finale_card


func is_finale_shown() -> bool:
	return _finale_card.visible


## Texte der Widerstandskarte, mit „ | “ verbunden (Tests).
func resistance_text() -> String:
	var parts: PackedStringArray = [
		_resistance_title.text, _resistance_desc.text, _resistance_effect.text, _pay_button.text
	]
	if _expire_row.visible:
		parts.append(_expire_label.text)
	return " | ".join(parts)


func is_inspector_shown() -> bool:
	return _inspector_card.visible


func is_bonus_shown() -> bool:
	return _bonus_card.visible


func is_resistance_shown() -> bool:
	return _resistance_card.visible


func _on_clicked(_trees: float) -> void:
	refresh()


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	refresh()


func _on_bribe() -> void:
	GameManager.submit(GameCommand.bribe())


func _on_pay() -> void:
	GameManager.submit(GameCommand.pay_resistance())


## Faktor als „×1,6“ bzw. „×3“ (auch für die Finale-Karte).
static func mult_text(fmt: NumberFormat, mult: float) -> String:
	var t: String = "%.1f" % mult if absf(mult - roundf(mult)) > 0.05 else "%d" % roundi(mult)
	if fmt.is_german():
		t = t.replace(".", ",")
	return "×" + t


static func _percent_text(fmt: NumberFormat, pct: float) -> String:
	var sign_text: String = "+" if pct > 0.0 else ("−" if pct < 0.0 else "")
	var sep: String = NumberFormat.NBSP if fmt.is_german() else ""
	return "%s%d%s%%" % [sign_text, roundi(absf(pct)), sep]


func _card(border: Color) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER.lerp(border, 0.1))
	style.border_width_left = 10
	style.border_color = ToonTheme.COLOR_INK
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	card.visible = false
	_box.add_child(card)
	return card


func _title_row(parent: Container, icon: Texture2D, color: Color) -> Label:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: TextureRect = TextureRect.new()
	tex.texture = icon
	tex.custom_minimum_size = Vector2(30, 30)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tex)
	var title: Label = ToonTheme.label(18, color, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	parent.add_child(row)
	return title


func _bar(fill: Color) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(60, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override(
		"background", ToonTheme.box(ToonTheme.COLOR_PAPER_DARK, ToonTheme.COLOR_INK, 6, 2)
	)
	bar.add_theme_stylebox_override("fill", ToonTheme.box(fill, ToonTheme.COLOR_INK, 6, 2))
	for s: String in ["background", "fill"]:
		var sb: StyleBoxFlat = bar.get_theme_stylebox(s) as StyleBoxFlat
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 0.0
		sb.content_margin_left = 0.0
		sb.content_margin_right = 0.0
	return bar


func _vbox(parent: PanelContainer) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	return v


func _build_inspector() -> void:
	_inspector_card = _card(ToonTheme.COLOR_ACCENT)
	_inspector_card.name = "InspectorCard"
	var v: VBoxContainer = _vbox(_inspector_card)
	_inspector_title = _title_row(v, ICON_INSPECTOR, ToonTheme.COLOR_ACCENT)
	_inspector_desc = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	v.add_child(_inspector_desc)
	_inspector_effect = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true)
	v.add_child(_inspector_effect)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var clock: TextureRect = TextureRect.new()
	clock.texture = ICON_CLOCK
	clock.custom_minimum_size = Vector2(18, 18)
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(clock)
	_inspector_left = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	_inspector_left.size_flags_stretch_ratio = 2.2
	row.add_child(_inspector_left)
	_inspector_bar = _bar(ToonTheme.COLOR_ACCENT)
	row.add_child(_inspector_bar)
	v.add_child(row)
	_bribe_button = ToonTheme.buy_button(200.0)
	ToonTheme.wrap_button(_bribe_button)
	_bribe_button.name = "BribeButton"
	_bribe_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bribe_button.pressed.connect(_on_bribe)
	v.add_child(_bribe_button)


func _build_bonus() -> void:
	_bonus_card = _card(ToonTheme.COLOR_GOOD)
	_bonus_card.name = "BonusCard"
	var v: VBoxContainer = _vbox(_bonus_card)
	_bonus_label = _title_row(v, ICON_INSPECTOR, ToonTheme.COLOR_GOOD)
	_bonus_label.add_theme_font_size_override("font_size", 15)
	_bonus_bar = _bar(ToonTheme.COLOR_GOOD)
	v.add_child(_bonus_bar)


func _build_resistance() -> void:
	_resistance_card = _card(ToonTheme.COLOR_CORAL)
	_resistance_card.name = "ResistanceCard"
	var v: VBoxContainer = _vbox(_resistance_card)
	_resistance_title = _title_row(v, ICON_RESISTANCE, ToonTheme.COLOR_BAD)
	_resistance_desc = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	v.add_child(_resistance_desc)
	_resistance_effect = ToonTheme.label(15, ToonTheme.COLOR_BAD, true)
	v.add_child(_resistance_effect)
	_expire_row = HBoxContainer.new()
	_expire_row.add_theme_constant_override("separation", 8)
	var clock: TextureRect = TextureRect.new()
	clock.texture = ICON_CLOCK
	clock.custom_minimum_size = Vector2(18, 18)
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_expire_row.add_child(clock)
	_expire_label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	_expire_label.size_flags_stretch_ratio = 2.2
	_expire_row.add_child(_expire_label)
	_expire_bar = _bar(Color(1.0, 0.6, 0.5))
	_expire_row.add_child(_expire_bar)
	v.add_child(_expire_row)
	_pay_button = ToonTheme.buy_button(200.0)
	ToonTheme.wrap_button(_pay_button)
	_pay_button.name = "PayButton"
	_pay_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pay_button.pressed.connect(_on_pay)
	var pay_row: HBoxContainer = HBoxContainer.new()
	pay_row.add_theme_constant_override("separation", 8)
	var cap: PanelContainer = ToonTheme.key_cap("F", 20)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pay_row.add_child(cap)
	pay_row.add_child(_pay_button)
	v.add_child(pay_row)
	_pay_note = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true)
	v.add_child(_pay_note)

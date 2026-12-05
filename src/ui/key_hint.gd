class_name KeyHint
extends PanelContainer
## Kontext-Hinweis unten in der Mitte (M5.5 Teil 5, Konzept 8.2): Tasten-Kappe und ein, zwei
## Wörter („E Einsteigen“, „F Beilegen“). Steht, solange der Anlass besteht, und blendet weich
## aus, sobald er wegfällt; kurze Meldungen ohne Taste ([method flash]) gehen nach ihrer Dauer.

## Abstand (px) des Hinweises zum unteren Rand ohne Gegenstands-Leiste.
const BASE_LIFT: float = 96.0

## Zusätzlicher Abstand (px) nach oben, solange die Gegenstands-Leiste darunter steht.
var lift: float = 0.0:
	set(v):
		if not is_equal_approx(v, lift):
			lift = v
			if is_inside_tree():
				_recenter()

var _cap: PanelContainer
var _cap_label: Label
var _text: Label
var _hint: HudModel.Hint = HudModel.Hint.new()
var _fade: float = 0.0
var _flash_left: float = 0.0
var _flash_key: String = ""


func _init() -> void:
	name = "KeyHint"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 16)
	style.content_margin_left = 8.0
	style.content_margin_right = 14.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 7.0
	add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_cap = ToonTheme.key_cap("E", 20)
	_cap_label = _cap.get_node("Cap") as Label
	row.add_child(_cap)
	_text = ToonTheme.label(21, ToonTheme.COLOR_INK, false, 700)
	_text.name = "Text"
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_text)
	visible = false


## Setzt den Hinweis zum Anlass (leer = keiner). Ein neuer Anlass zeigt ihn wieder an.
func set_hint(h: HudModel.Hint) -> void:
	if h.same_as(_hint):
		return
	_hint = h
	if h.is_empty() and visible and _flash_left <= 0.0:
		_fade = 1.0
		return
	_apply()


## Blendet den Hinweis sofort aus, ohne Ausblenden (z. B. während eines Gym-Minispiels).
func hide_now() -> void:
	_hint = HudModel.Hint.new()
	_flash_left = 0.0
	_fade = 0.0
	modulate.a = 1.0
	visible = false


## Kurze Meldung ohne Taste (Übersetzungs-Key) für [param seconds].
func flash(key: String, seconds: float) -> void:
	_flash_key = key
	_flash_left = seconds
	_apply()


## Angezeigter Text (für Tests): Meldung als Key, sonst der übersetzte Hinweis.
func current_text() -> String:
	if _flash_left > 0.0:
		return _flash_key
	return _text.text if visible else ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_apply()


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_apply()
		return
	if _fade > 0.0:
		_fade = maxf(_fade - delta / 0.4, 0.0)
		modulate.a = _fade
		if _fade <= 0.0:
			visible = false


func _apply() -> void:
	modulate.a = 1.0
	_fade = 0.0
	if _flash_left > 0.0:
		_cap.visible = false
		_text.text = tr(_flash_key)
		visible = true
		_recenter()
		return
	if _hint.is_empty():
		visible = false
		return
	_cap.visible = _hint.cap != ""
	_cap_label.text = tr("KEY_LMB") if _hint.cap == "LMB" else _hint.cap
	if _hint.arg_key != "":
		_text.text = tr(_hint.key) % tr(_hint.arg_key)
	else:
		_text.text = tr(_hint.key)
	visible = true
	_recenter()


## Mittig über dem unteren Rand halten, wenn sich die Breite ändert.
func _recenter() -> void:
	reset_size()
	if get_parent() is Control:
		set_anchors_and_offsets_preset(
			Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, roundi(BASE_LIFT + lift)
		)

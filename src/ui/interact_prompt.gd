class_name InteractPrompt
extends PanelContainer
## Tasten-Hinweis neben dem Fadenkreuz (Playtest-Runde 2, Paket A, Teil 3; Regeln in
## [Interaction]): Cartoon-Karte mit Tasten-Kappe und Text rechts neben der Bildmitte, z. B.
## „[Linksklick] Fällen“, „[E] Aufheben · Halten: 2 weitere“, „[E] Stämme verkaufen (3 × 12 $)
## · macht 36 $“, „[E] Einsteigen: Pick-up“; reine Namen (Maschine mit Zustand, Gebäude) ohne
## Kappe auf blasser Karte. Erscheint und geht weich; ausgeblendet, solange die Maus frei über
## einem Bedienelement liegt (wie das Fadenkreuz).

## Abstand rechts von der Bildmitte (px).
const OFFSET_X: float = 30.0
## Ein- und Ausblenden (s).
const FADE_S: float = 0.12
const COLOR_INFO: Color = Color(1.0, 0.98, 0.93, 0.86)

## Formatiert Beträge (Zahlenformat des Spiels; Tests setzen eine eigene).
var money_format: Callable = func(v: float) -> String: return "%.2f $" % v

var _cap: PanelContainer
var _cap_label: Label
var _text: Label
var _sub: Label
var _alt: Label
var _prompt: Interaction.Prompt = Interaction.Prompt.new()
var _alpha: float = 0.0
var _style_action: StyleBoxFlat
var _style_info: StyleBoxFlat


func _init() -> void:
	name = "InteractPrompt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_action = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	_style_info = ToonTheme.card(COLOR_INFO, 14)
	for st: StyleBoxFlat in [_style_action, _style_info]:
		st.content_margin_left = 8.0
		st.content_margin_right = 14.0
		st.content_margin_top = 5.0
		st.content_margin_bottom = 7.0
	_style_info.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", _style_action)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_cap = ToonTheme.key_cap("E", 18)
	_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cap_label = _cap.get_node("Cap") as Label
	row.add_child(_cap)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	_text = ToonTheme.label(19, ToonTheme.COLOR_INK, false, 700)
	_text.name = "Text"
	col.add_child(_text)
	_sub = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	_sub.name = "Sub"
	col.add_child(_sub)
	# Zweite Taste (Lager: F legt ein) als eigene Zeile.
	_alt = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 700)
	_alt.name = "Alt"
	col.add_child(_alt)
	visible = false
	modulate.a = 0.0


## Neuer Hinweis (leer = ausblenden).
func set_prompt(p: Interaction.Prompt) -> void:
	if p == null:
		p = Interaction.Prompt.new()
	if p.same_as(_prompt):
		return
	_prompt = p
	if not p.is_empty():
		_apply()


## Angezeigter Text (Tests): Kappe und Zeilen, leer ohne Hinweis.
func current_text() -> String:
	if _prompt.is_empty():
		return ""
	var parts: PackedStringArray = []
	if _cap.visible:
		parts.append(_cap_label.text)
	parts.append(_text.text)
	if _sub.visible:
		parts.append(_sub.text)
	if _alt.visible:
		parts.append(_alt.text)
	return " ".join(parts)


func prompt() -> Interaction.Prompt:
	return _prompt


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _prompt.is_empty():
		_apply()


func _process(delta: float) -> void:
	var want: bool = not _prompt.is_empty() and _cursor_free_ok()
	_alpha = move_toward(_alpha, 1.0 if want else 0.0, delta / FADE_S)
	modulate.a = _alpha
	visible = _alpha > 0.0
	if visible:
		_place()


## Wie das Fadenkreuz: sichtbar mit gefangener Maus oder ohne Bedienelement unter der Maus.
func _cursor_free_ok() -> bool:
	return (
		Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		or get_viewport().gui_get_hovered_control() == null
	)


func _place() -> void:
	var parent: Control = get_parent() as Control
	if parent == null:
		return
	reset_size()
	var c: Vector2 = parent.size * 0.5
	position = Vector2(c.x + OFFSET_X, c.y - size.y * 0.5)


func _apply() -> void:
	var p: Interaction.Prompt = _prompt
	_cap.visible = p.cap != ""
	_cap_label.text = tr("KEY_LMB") if p.cap == Interaction.CAP_LMB else p.cap
	add_theme_stylebox_override("panel", _style_info if p.cap == "" else _style_action)
	var sub: String = ""
	match p.action:
		Interaction.Action.CARRY_FULL:
			_text.text = tr(p.key) % [p.count, p.capacity]
		Interaction.Action.SELL:
			var each: float = p.money / maxf(float(p.count), 1.0)
			_text.text = tr(p.key) % [p.count, money_format.call(each)]
			sub = tr("INTERACT_SELL_TOTAL") % money_format.call(p.money)
		Interaction.Action.LOAD_TRUCK:
			_text.text = tr(p.key) % p.count
		Interaction.Action.BOARD, Interaction.Action.GYM_USE, Interaction.Action.SHOP_OPEN:
			_text.text = tr(p.key) % tr(p.name_key)
		Interaction.Action.MAP_OPEN, Interaction.Action.HAND_WORK, Interaction.Action.CASINO_PLAY:
			_text.text = tr(p.key) % tr(p.name_key)
		Interaction.Action.BULB_SWAP:
			_text.text = tr(p.key) % money_format.call(p.money)
		Interaction.Action.HAND_BUY, Interaction.Action.ROOM_UNLOCK:
			_text.text = tr(p.key) % [tr(p.name_key), money_format.call(p.money)]
		Interaction.Action.WORKS_TAKE:
			_text.text = tr(p.key) % [tr(p.status_key), tr(p.name_key)]
		Interaction.Action.WORKS_INSERT:
			_text.text = tr(p.key) % [tr(p.name_key), p.count]
		Interaction.Action.INTAKE_HAND_IN:
			_text.text = tr(p.key) % [tr(p.name_key), p.count]
			sub = tr("INTERACT_INTAKE_RAW_SUB") % money_format.call(p.money)
		Interaction.Action.INFO:
			if p.capacity > 0:
				_text.text = tr(p.key) % [tr(p.name_key), p.count, p.capacity]
			elif p.status_key != "":
				_text.text = tr(p.key) % [tr(p.name_key), tr(p.status_key)]
			else:
				_text.text = tr(p.key) % tr(p.name_key)
		_:
			_text.text = tr(p.key)
	if p.more > 0:
		sub = tr("INTERACT_HOLD_MORE") % p.more
	_sub.text = sub
	_sub.visible = sub != ""
	_alt.visible = p.alt_action != Interaction.Action.NONE
	if _alt.visible:
		if p.alt_action == Interaction.Action.HAND_UPGRADE:
			_alt.text = "%s  %s" % [Interaction.CAP_F, tr(p.alt_key) % money_format.call(p.money)]
		else:
			_alt.text = "%s  %s" % [Interaction.CAP_F, tr(p.alt_key) % p.alt_count]
	_text.add_theme_color_override(
		"font_color", ToonTheme.COLOR_INK if p.cap != "" else ToonTheme.COLOR_MUTED
	)
	if visible:
		_place()

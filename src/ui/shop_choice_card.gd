class_name ShopChoiceCard
extends PanelContainer
## Entweder-oder-Karte: Titel, Hinweis „endgültig“, zwei Optionen untereinander (mit „oder“
## dazwischen). Nach der Wahl ist die gewählte Option markiert, die andere verworfen.

## Eine Option wurde gewählt.
signal choose_pressed(choice_id: String, option_id: String)

var choice_id: String = ""

var _title: Label = ShopStyle.label(17, ShopStyle.COLOR_ACCENT, true)
var _hint: Label = ShopStyle.label(13, ShopStyle.COLOR_MUTED, true)
var _box: VBoxContainer = VBoxContainer.new()
var _option_views: Array[OptionView] = []
var _style: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW, ShopStyle.COLOR_BORDER, 8)


## Darstellung einer Option.
class OptionView:
	extends PanelContainer
	var option_id: String = ""
	var head: HBoxContainer = HBoxContainer.new()
	var title: Label = ShopStyle.label(16, ShopStyle.COLOR_TEXT, true)
	var badge: Label = ShopStyle.label(13, ShopStyle.COLOR_GOOD)
	var desc: Label = ShopStyle.label(13, ShopStyle.COLOR_MUTED, true)
	var effects: Label = ShopStyle.label(13, ShopStyle.COLOR_GOOD, true)
	var button: Button = ShopStyle.buy_button(0)
	var style_open: StyleBoxFlat = ShopStyle.box(Color(0.07, 0.1, 0.08, 0.9))
	var style_chosen: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW_CHOSEN)
	var style_locked: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW_LOCKED)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var v: VBoxContainer = VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(title)
		head.add_child(badge)
		v.add_child(head)
		v.add_child(desc)
		v.add_child(effects)
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.custom_minimum_size = Vector2(0, 32)
		v.add_child(button)

	func _make_custom_tooltip(for_text: String) -> Object:
		return ShopStyle.tooltip(for_text)


func _init(p_id: String = "") -> void:
	choice_id = p_id
	name = "Choice_" + p_id
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _style)
	_box.add_theme_constant_override("separation", 6)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.add_child(_title)
	_box.add_child(_hint)


## Übernimmt die Werte einer Modell-Karte.
func apply(c: ShopModel.ChoiceCard, fmt: NumberFormat) -> void:
	_ensure_options(c)
	_title.text = tr(c.name_key)
	if c.decided:
		_hint.visible = false
	elif c.available:
		_hint.visible = true
		_hint.text = tr("SHOP_CHOICE_HINT")
	else:
		_hint.visible = true
		_hint.text = ShopStyle.req_text(fmt, c.req_key, c.req_count, c.req_have)
	for i: int in c.options.size():
		_apply_option(_option_views[i], c, c.options[i], fmt)


func _ensure_options(c: ShopModel.ChoiceCard) -> void:
	if _option_views.size() == c.options.size():
		return
	for i: int in c.options.size():
		if i > 0:
			var sep: Label = ShopStyle.label(13, ShopStyle.COLOR_ACCENT)
			sep.text = "— " + tr("SHOP_CHOICE_OR") + " —"
			sep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sep.name = "Or%d" % i
			_box.add_child(sep)
		var view: OptionView = OptionView.new()
		view.option_id = c.options[i].id
		view.name = "Option_" + view.option_id
		var oid: String = view.option_id
		view.button.pressed.connect(func() -> void: choose_pressed.emit(choice_id, oid))
		_box.add_child(view)
		_option_views.append(view)


func _apply_option(
	v: OptionView, c: ShopModel.ChoiceCard, o: ShopModel.ChoiceOption, fmt: NumberFormat
) -> void:
	v.title.text = tr(o.name_key)
	v.desc.text = tr(o.desc_key)
	v.effects.text = ShopStyle.effects_joined(o.effects, "\n")
	v.button.text = tr("SHOP_CHOOSE") % fmt.money(o.cost)
	v.button.disabled = not o.affordable
	v.button.visible = not c.decided
	v.badge.visible = o.chosen or o.locked
	if o.chosen:
		v.badge.text = tr("SHOP_CHOICE_CHOSEN")
		v.badge.add_theme_color_override("font_color", ShopStyle.COLOR_GOOD)
		v.add_theme_stylebox_override("panel", v.style_chosen)
	elif o.locked:
		v.badge.text = tr("SHOP_CHOICE_LOCKED")
		v.badge.add_theme_color_override("font_color", ShopStyle.COLOR_LOCKED)
		v.add_theme_stylebox_override("panel", v.style_locked)
	else:
		v.add_theme_stylebox_override("panel", v.style_open)
	var dim: Color = ShopStyle.COLOR_LOCKED
	v.title.add_theme_color_override("font_color", dim if o.locked else ShopStyle.COLOR_TEXT)
	v.effects.add_theme_color_override("font_color", dim if o.locked else ShopStyle.COLOR_GOOD)
	var lines: PackedStringArray = [tr(o.name_key), tr(o.desc_key), "", tr("SHOP_TT_EFFECTS")]
	for l: ShopModel.EffectLine in o.effects:
		lines.append("  " + ShopStyle.effect_text(l))
	lines.append(tr("SHOP_TT_COST") % fmt.money(o.cost))
	lines.append(tr("SHOP_CHOICE_HINT"))
	v.tooltip_text = "\n".join(lines)


## Ansicht einer Option (für Tests und Screenshots).
func option_view(option_id: String) -> OptionView:
	for v: OptionView in _option_views:
		if v.option_id == option_id:
			return v
	return null

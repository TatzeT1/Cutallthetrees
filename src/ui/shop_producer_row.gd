class_name ShopProducerRow
extends PanelContainer
## Eine Zeile der Produzenten-Liste: Name, Bestand, Rate, Kauf-Button (×1/×10/×Max) und
## Tooltip mit Wirkung und Kosten. Zeigt nur an, was [ShopModel.ProducerRow] liefert.

## Kauf-Button gedrückt.
signal buy_pressed(producer_id: String)

var producer_id: String = ""

var _name: Label = ShopStyle.label(17, ShopStyle.COLOR_TEXT, true)
var _info: Label = ShopStyle.label(13, ShopStyle.COLOR_MUTED, true)
var _button: Button = ShopStyle.buy_button(150)
var _style_open: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW)
var _style_locked: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW_LOCKED)


func _init(p_id: String = "") -> void:
	producer_id = p_id
	name = "Producer_" + p_id
	mouse_filter = Control.MOUSE_FILTER_STOP
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hbox)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 1)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(vbox)
	vbox.add_child(_name)
	vbox.add_child(_info)
	hbox.add_child(_button)
	_button.pressed.connect(func() -> void: buy_pressed.emit(producer_id))


## Übernimmt die Werte einer Modell-Zeile.
func apply(r: ShopModel.ProducerRow, fmt: NumberFormat) -> void:
	_name.text = tr(r.name_key)
	_button.disabled = not r.affordable
	if not r.unlocked:
		add_theme_stylebox_override("panel", _style_locked)
		_name.add_theme_color_override("font_color", ShopStyle.COLOR_LOCKED)
		_info.text = tr("SHOP_LOCKED_PRODUCER") % tr(r.unlock_req_key)
		_button.icon = ShopStyle.ICON_LOCK
		_button.expand_icon = false
		_button.add_theme_constant_override("icon_max_width", 18)
		_button.text = fmt.money(r.cost)
	else:
		add_theme_stylebox_override("panel", _style_open)
		_name.add_theme_color_override("font_color", ShopStyle.COLOR_TEXT)
		var owned: String
		if r.produced >= 1.0:
			owned = tr("SHOP_OWNED_PRODUCED") % [fmt.integer(r.bought), fmt.integer(r.produced)]
		else:
			owned = tr("SHOP_OWNED") % fmt.integer(r.bought)
		_info.text = owned + "  ·  " + tr("SHOP_RATE") % fmt.number(r.total_rate)
		_button.icon = null
		_button.text = tr("SHOP_BUY") % [fmt.integer(r.amount), fmt.money(r.cost)]
	tooltip_text = _tooltip(r, fmt)


func _make_custom_tooltip(for_text: String) -> Object:
	return ShopStyle.tooltip(for_text)


func _tooltip(r: ShopModel.ProducerRow, fmt: NumberFormat) -> String:
	var lines: PackedStringArray = [tr(r.name_key), tr(r.desc_key), ""]
	if not r.unlocked:
		lines.append(tr("SHOP_LOCKED_PRODUCER") % tr(r.unlock_req_key))
	lines.append(tr("SHOP_TT_COST_N") % [fmt.integer(r.amount), fmt.money(r.cost)])
	lines.append(tr("SHOP_TT_GAIN") % fmt.number(r.rate_gain))
	lines.append(tr("SHOP_TT_UNIT") % fmt.number(r.unit_rate))
	if r.bought > 0:
		lines.append(tr("SHOP_TT_TOTAL") % fmt.number(r.total_rate))
	if r.price_factor != 1.0:
		lines.append(
			tr("SHOP_TT_PRICE_FACTOR") % ShopModel.signed_percent((r.price_factor - 1.0) * 100, fmt)
		)
	if r.spawns_key != "":
		lines.append(tr("SHOP_TT_SPAWNS") % tr(r.spawns_key))
	if r.doubling_s > 0.0:
		lines.append(tr("SHOP_TT_REPLICATION") % fmt.duration(r.doubling_s))
	if r.live_only:
		lines.append(tr("SHOP_TT_LIVE_ONLY"))
	if r.next_milestone > 0:
		var bonus: String = ShopModel.effect_value_text(
			Defs.EFFECT_PRODUCER_MULT, r.next_milestone_mult, fmt
		)
		lines.append(tr("SHOP_TT_MILESTONE") % [fmt.integer(r.next_milestone), bonus])
	return "\n".join(lines)

class_name ShopUpgradeRow
extends PanelContainer
## Eine Zeile der Upgrade-Liste (Optimierung, nächstes Werkzeug, nächste Veredelung):
## Art, Name, Wirkung in Kurzform, Kauf-Button und Tooltip mit Beschreibung und Kosten.

## Kauf-Button gedrückt.
signal buy_pressed(kind: String, id: String)

## Rückfall, falls eine Modell-Zeile keine eigene Art-Beschriftung mitbringt.
const KIND_KEYS: Dictionary[String, String] = {
	ShopModel.KIND_UPGRADE: "SHOP_KIND_UPGRADE",
	ShopModel.KIND_TOOL: ShopModel.KIND_TOOL_KEY,
	ShopModel.KIND_REFINEMENT: ShopModel.KIND_REFINEMENT_KEY,
}

var kind: String = ""
var item_id: String = ""

var _kind: Label = ShopStyle.label(12, ShopStyle.COLOR_ACCENT)
var _name: Label = ShopStyle.label(16, ShopStyle.COLOR_TEXT, true)
var _info: Label = ShopStyle.label(13, ShopStyle.COLOR_GOOD, true)
var _button: Button = ShopStyle.buy_button(120)
var _style_open: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW)
var _style_locked: StyleBoxFlat = ShopStyle.box(ShopStyle.COLOR_ROW_LOCKED)


func _init(p_kind: String = "", p_id: String = "") -> void:
	kind = p_kind
	item_id = p_id
	name = "Upgrade_%s_%s" % [p_kind, p_id]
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
	vbox.add_child(_kind)
	vbox.add_child(_name)
	vbox.add_child(_info)
	hbox.add_child(_button)
	_button.pressed.connect(func() -> void: buy_pressed.emit(kind, item_id))


## Schlüssel, unter dem die Liste diese Zeile wiederfindet.
static func key_of(p_kind: String, p_id: String) -> String:
	return p_kind + ":" + p_id


## Übernimmt die Werte einer Modell-Zeile.
func apply(r: ShopModel.UpgradeRow, fmt: NumberFormat) -> void:
	_kind.text = kind_text(r)
	_name.text = tr(r.name_key)
	_button.text = fmt.money(r.cost)
	_button.disabled = not r.affordable
	if r.available:
		add_theme_stylebox_override("panel", _style_open)
		_name.add_theme_color_override("font_color", ShopStyle.COLOR_TEXT)
		_info.add_theme_color_override("font_color", ShopStyle.COLOR_GOOD)
		_info.text = ShopStyle.effects_joined(r.effects)
		_button.icon = null
	else:
		add_theme_stylebox_override("panel", _style_locked)
		_name.add_theme_color_override("font_color", ShopStyle.COLOR_LOCKED)
		_info.add_theme_color_override("font_color", ShopStyle.COLOR_MUTED)
		_info.text = ShopStyle.req_text(fmt, r.req_key, r.req_count, r.req_have)
		_button.icon = ShopStyle.ICON_LOCK
		_button.add_theme_constant_override("icon_max_width", 18)
	tooltip_text = _tooltip(r, fmt)


## Art-Beschriftung, bei Stufenleitern mit Position („Veredelung · Stufe 3 von 10“).
func kind_text(r: ShopModel.UpgradeRow) -> String:
	var key: String = r.kind_key
	if key == "":
		key = KIND_KEYS.get(r.kind, "SHOP_KIND_UPGRADE") as String
	var text: String = tr(key)
	if r.steps > 0:
		text += "  ·  " + tr("SHOP_STEP") % [str(r.step), str(r.steps)]
	return text


func _make_custom_tooltip(for_text: String) -> Object:
	return ShopStyle.tooltip(for_text)


func _tooltip(r: ShopModel.UpgradeRow, fmt: NumberFormat) -> String:
	var lines: PackedStringArray = [tr(r.name_key), tr(r.desc_key), "", tr("SHOP_TT_EFFECTS")]
	for l: ShopModel.EffectLine in r.effects:
		lines.append("  " + ShopStyle.effect_text(l))
	lines.append(tr("SHOP_TT_COST") % fmt.money(r.cost))
	if not r.available:
		lines.append(ShopStyle.req_text(fmt, r.req_key, r.req_count, r.req_have))
	return "\n".join(lines)

class_name BuildPanel
extends PanelContainer
## Bau-HUD links (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2): Kosten der Vorschau, Kapital,
## Strom φ des Werks, Engpass und Teile-Zahl. φ und Engpass kommen aus dem Planungsrechner
## ([BuildHudModel]), der nur bei einer Änderung des Werks neu rechnet. Strom und Engpass tragen
## ein Symbol (Haken oder Kreuz) neben der Farbe.

var cost_text: String = ""
var capital_text: String = ""
var power_text: String = ""
var bottleneck_text: String = ""
var parts_text: String = ""
## Netz-Chip des Teils im Fadenkreuz (M5.11 Teil 2), z. B. „Netz 2: 112 % Bedarf, …“.
var net_text: String = ""

var _cap_cost: Label
var _cost: Label
var _capital: Label
var _power: Label
var _power_glyph: BuildGlyph
var _bn: Label
var _bn_glyph: BuildGlyph
var _net: Label
var _net_glyph: BuildGlyph
var _parts: Label


func _init() -> void:
	name = "BuildPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 12.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(268, 0)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var icon: TextureRect = TextureRect.new()
	icon.texture = SkillIcons.hud("overview_clipboard")
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(icon)
	var title: Label = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("BUILD_PANEL_TITLE")
	head.add_child(title)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(grid)
	_cap_cost = _caption(grid, "BUILD_PANEL_COST")
	_cost = _value(grid)
	_caption(grid, "BUILD_PANEL_CAPITAL")
	_capital = _value(grid)
	_caption(grid, "BUILD_PANEL_POWER")
	var power_row: HBoxContainer = _glyph_value(grid)
	_power_glyph = power_row.get_child(0) as BuildGlyph
	_power = power_row.get_child(1) as Label
	_caption(grid, "BUILD_PANEL_BOTTLENECK")
	var bn_row: HBoxContainer = _glyph_value(grid)
	_bn_glyph = bn_row.get_child(0) as BuildGlyph
	_bn = bn_row.get_child(1) as Label
	_bn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bn.custom_minimum_size = Vector2(110, 0)
	_caption(grid, "BUILD_PANEL_NET")
	var net_row: HBoxContainer = _glyph_value(grid)
	_net_glyph = net_row.get_child(0) as BuildGlyph
	_net = net_row.get_child(1) as Label
	_net.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_net.custom_minimum_size = Vector2(150, 0)
	_caption(grid, "BUILD_PANEL_PARTS")
	_parts = _value(grid)


func _caption(grid: GridContainer, key: String) -> Label:
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	l.text = tr(key)
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_child(l)
	return l


func _value(grid: GridContainer) -> Label:
	var l: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(l)
	return l


func _glyph_value(grid: GridContainer) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(BuildGlyph.new(BuildText.GLYPH_OK, ToonTheme.COLOR_GOOD, 18.0))
	var l: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	grid.add_child(row)
	return row


## Zeigt die Kennzahlen [param st] ([param w] liefert den Namen des Engpass-Teils).
func show_stats(st: BuildHudModel.Stats, w: FactoryWorks, demolish: bool) -> void:
	var fmt: NumberFormat = GameManager.number_format
	_cap_cost.text = tr("BUILD_PANEL_REFUND") if demolish else tr("BUILD_PANEL_COST")
	var amount: float = st.refund if demolish else st.cost
	cost_text = fmt.money(amount) if amount > 0.0 else "–"
	capital_text = fmt.money(st.capital)
	parts_text = "%d / %d" % [st.parts, st.parts_max] if st.parts_max > 0 else str(st.parts)
	_cost.text = cost_text
	_cost.add_theme_color_override(
		"font_color",
		ToonTheme.COLOR_BAD if not demolish and st.cost > st.capital else ToonTheme.COLOR_INK
	)
	_capital.text = capital_text
	_parts.text = parts_text
	_show_power(st)
	_show_bottleneck(st, w)


func _show_power(st: BuildHudModel.Stats) -> void:
	if not st.solved or not st.has_power:
		power_text = tr("BUILD_PANEL_NO_POWER")
		_power_glyph.glyph = BuildText.GLYPH_BLOCK
		_power_glyph.color = ToonTheme.COLOR_LOCKED
	else:
		power_text = "%d %%" % roundi(st.phi * 100.0)
		var ok: bool = st.phi >= 0.999
		_power_glyph.glyph = BuildText.GLYPH_OK if ok else BuildText.GLYPH_BAD
		_power_glyph.color = ToonTheme.COLOR_GOOD if ok else ToonTheme.COLOR_BAD
	_power.text = power_text


func _show_bottleneck(st: BuildHudModel.Stats, w: FactoryWorks) -> void:
	if not st.solved:
		bottleneck_text = "–"
		_bn_glyph.glyph = BuildText.GLYPH_BLOCK
		_bn_glyph.color = ToonTheme.COLOR_LOCKED
		_bn.text = bottleneck_text
		return
	var name_arg: String = ""
	if st.bottleneck == BuildHudModel.BN_NODE:
		var p: FactoryMap.Part = w.map.part(st.bottleneck_arg)
		name_arg = tr(BuildText.part_key(p.type)) if p != null else ""
	var text: String = tr(BuildHudModel.bottleneck_key(st.bottleneck))
	bottleneck_text = text % name_arg if text.contains("%s") else text
	var fine: bool = st.bottleneck == BuildHudModel.BN_NONE
	_bn_glyph.glyph = BuildText.GLYPH_OK if fine else BuildText.GLYPH_BAD
	_bn_glyph.color = ToonTheme.COLOR_GOOD if fine else ToonTheme.COLOR_ACCENT
	_bn.text = bottleneck_text


## Netz-Chip: Zustand des Netzes [param info] (null = kein Teil im Fadenkreuz, [param outside] =
## das Teil liegt in keinem Versorgungskreis). Symbol und Text sagen dasselbe wie die Farbe.
func show_net(info: FactoryPowerReport.NetInfo, outside: bool) -> void:
	if info == null:
		net_text = tr("POWER_CHIP_NONE") if outside else tr("BUILD_PANEL_NET_NONE")
		_net_glyph.glyph = BuildText.GLYPH_BLOCK
		_net_glyph.color = ToonTheme.COLOR_LOCKED
		_net.text = net_text
		return
	var n: int = info.index + 1
	var tpl: String = tr(FactoryPowerReport.chip_key(info.state))
	match info.state:
		FactoryPowerReport.ST_OK:
			net_text = tpl % [n, info.demand_pct]
		FactoryPowerReport.ST_THROTTLED:
			net_text = tpl % [n, info.demand_pct, info.phi_pct]
		_:
			net_text = tpl % n
	var fine: bool = [FactoryPowerReport.ST_OK, FactoryPowerReport.ST_IDLE].has(info.state)
	_net_glyph.glyph = BuildText.GLYPH_OK if fine else BuildText.GLYPH_BAD
	_net_glyph.color = ToonTheme.COLOR_GOOD if fine else ToonTheme.COLOR_BAD
	_net.text = net_text

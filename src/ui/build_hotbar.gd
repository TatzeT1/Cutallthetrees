class_name BuildHotbar
extends PanelContainer
## Hotbar des Bau-Modus unten in der Mitte (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2): neun
## Gruppen auf den Tasten 1 bis 9, darunter die Teile der gewählten Gruppe mit Preis, darunter
## die Beschreibung des gewählten Teils. Gesperrte Teile bleiben sichtbar (grau, Schloss) und
## nennen den Knoten, der sie freischaltet; Teile, die das Kapital nicht hergibt, zeigen die
## Münze neben dem Preis (Form + Icon, nicht nur Farbe). Im Abriss- und Blaupausen-Modus steht
## über den Tafeln ein Banner. Neu gebaut wird nur, wenn sich etwas ändert ([member signature]).

const CHIP_MIN_WIDTH: float = 128.0

## Zustand, aus dem die Tafeln zuletzt gebaut wurden (Tests).
var signature: String = ""
## Text der Beschreibungszeile (Tests).
var detail_text: String = ""

var _tabs: HBoxContainer
var _chips: HBoxContainer
var _detail: Label
var _banner: HBoxContainer
var _banner_label: Label
var _banner_glyph: BuildGlyph


func _init() -> void:
	name = "BuildHotbar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 16)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_banner = HBoxContainer.new()
	_banner.add_theme_constant_override("separation", 8)
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_glyph = BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_BAD, 22.0)
	_banner.add_child(_banner_glyph)
	_banner_label = ToonTheme.label(20, ToonTheme.COLOR_BAD, false, 700)
	_banner.add_child(_banner_label)
	col.add_child(_banner)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tabs)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_chips)
	_detail = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.custom_minimum_size = Vector2(760, 0)
	col.add_child(_detail)


## Tafeln nach dem Stand von [param t] neu zeichnen, wenn sich etwas geändert hat.
func refresh(t: BuildTool) -> void:
	var list: Array[BuildPalette.Entry] = t.entries()
	var money: float = t.session.state.capital
	var sig: String = "%d|%d|%d|%s" % [t.group, t.picks[t.group], t.mode, _entry_sig(list, money)]
	if sig == signature:
		return
	signature = sig
	_build_banner(t)
	_build_tabs(t)
	_build_chips(t, list, money)
	_build_detail(t, list)


func _entry_sig(list: Array[BuildPalette.Entry], money: float) -> String:
	var parts: PackedStringArray = []
	for e: BuildPalette.Entry in list:
		parts.append("%s:%d:%d:%s" % [e.type, int(e.unlocked), int(e.price <= money), e.label])
	return ",".join(parts)


func _build_banner(t: BuildTool) -> void:
	_banner.visible = t.mode != BuildTool.Mode.PLACE
	if t.mode == BuildTool.Mode.DEMOLISH:
		_banner_label.text = tr("BUILD_MODE_DEMOLISH")
		_banner_glyph.glyph = BuildText.GLYPH_BAD
	elif t.mode == BuildTool.Mode.COPY:
		_banner_label.text = tr("BUILD_MODE_COPY")
		_banner_glyph.glyph = BuildText.GLYPH_BLOCK


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _build_tabs(t: BuildTool) -> void:
	_clear(_tabs)
	for g: int in BuildPalette.group_count():
		var on: bool = g == t.group and t.mode == BuildTool.Mode.PLACE
		var tab: PanelContainer = PanelContainer.new()
		tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st: StyleBoxFlat = ToonTheme.box(
			ToonTheme.COLOR_SUN if on else ToonTheme.COLOR_ROW,
			ToonTheme.COLOR_INK,
			10,
			3 if on else 2
		)
		st.content_margin_left = 5.0
		st.content_margin_right = 7.0
		st.content_margin_top = 3.0
		st.content_margin_bottom = 4.0
		tab.add_theme_stylebox_override("panel", st)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(row)
		row.add_child(ToonTheme.key_cap(str(g + 1), 13))
		var name_label: Label = ToonTheme.label(
			14, ToonTheme.COLOR_INK if on else ToonTheme.COLOR_MUTED, false, 700 if on else 600
		)
		name_label.text = tr(BuildText.group_key(BuildPalette.group_id(g)))
		row.add_child(name_label)
		_tabs.add_child(tab)


func _build_chips(t: BuildTool, list: Array[BuildPalette.Entry], money: float) -> void:
	_clear(_chips)
	if list.is_empty():
		var empty: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED, false, 600)
		empty.text = tr("BUILD_GROUP_EMPTY")
		_chips.add_child(empty)
		return
	var pick: int = clampi(t.picks[t.group], 0, list.size() - 1)
	for i: int in list.size():
		_chips.add_child(_chip(list[i], i == pick and t.mode == BuildTool.Mode.PLACE, money))


func _chip(e: BuildPalette.Entry, on: bool, money: float) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(CHIP_MIN_WIDTH, 0)
	var bg: Color = ToonTheme.COLOR_ROW_LOCKED if not e.unlocked else ToonTheme.COLOR_ROW
	if on:
		bg = ToonTheme.COLOR_ROW_CHOSEN if e.unlocked else ToonTheme.COLOR_ROW_LOCKED
	var st: StyleBoxFlat = ToonTheme.box(
		bg, ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED, 10, 4 if on else 2
	)
	st.content_margin_left = 8.0
	st.content_margin_right = 8.0
	st.content_margin_top = 5.0
	st.content_margin_bottom = 6.0
	if on:
		st.shadow_color = Color(ToonTheme.COLOR_INK, 0.9)
		st.shadow_offset = Vector2(0, 3)
		st.shadow_size = 1
	chip.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(col)
	var name_label: Label = ToonTheme.label(
		16, ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED, false, 700
	)
	name_label.text = e.label if e.label != "" else tr(e.name_key)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name_label)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 5)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(foot)
	if not e.unlocked:
		foot.add_child(BuildGlyph.new(BuildText.GLYPH_LOCK, ToonTheme.COLOR_LOCKED, 18.0))
	elif not e.is_blueprint():
		var affordable: bool = e.price <= money
		if not affordable:
			foot.add_child(BuildGlyph.new(BuildText.GLYPH_MONEY, ToonTheme.COLOR_BAD, 18.0))
		var price: Label = ToonTheme.label(
			15, ToonTheme.COLOR_INK if affordable else ToonTheme.COLOR_BAD, false, 600
		)
		price.text = GameManager.number_format.money(e.price) if e.price > 0.0 else tr("BUILD_FREE")
		foot.add_child(price)
	return chip


func _build_detail(t: BuildTool, list: Array[BuildPalette.Entry]) -> void:
	detail_text = ""
	if list.is_empty():
		detail_text = tr("BUILD_BP_HINT")
	else:
		var e: BuildPalette.Entry = list[clampi(t.picks[t.group], 0, list.size() - 1)]
		if not e.unlocked:
			detail_text = BuildText.lock_hint(t.session.defs, e.unlock_id, tr)
		elif e.is_blueprint():
			detail_text = tr("BUILD_BP_PASTE_HINT")
		else:
			var desc: String = BuildText.part_desc_key(e.type)
			detail_text = tr(desc) if tr(desc) != desc else ""
	_detail.text = detail_text
	_detail.visible = detail_text != ""

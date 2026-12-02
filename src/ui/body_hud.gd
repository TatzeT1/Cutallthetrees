class_name BodyHud
extends PanelContainer
## Körper-Anzeige im HUD (M5.10 Teil B3): Charakter-Stufe und Titel, Ausdauer-Leiste (SP) und
## sichtbare Kosten von Sprint und Tragen („Sprint −8 SP/s“, „Tragen −1 SP/s“); bei Erschöpfung
## der Hinweis „Erschöpft“. Ein Chip unter der Kapital-Plakette, kein Dauer-Element. Dazu der
## Erschöpfungs-Effekt: ein roter, atmender Bildrand ([ExhaustVignette]), der mit sinkender
## Ausdauer einblendet. Liest nur [BodyReadout]; läuft zu Fuß, im Fahrzeug ist der Chip aus.

const WIDTH: float = 236.0
const BAR_H: float = 12.0
const COLOR_SP: Color = Color(0.45, 0.78, 0.55)
const COLOR_LOW: Color = Color(0.9, 0.35, 0.25)

var vignette: ExhaustVignette = null
## Farbstich, Unschärfe und Dunst nach Bier, Flachmann und Zigarette ([ConsumeOverlay]).
var fx: ConsumeOverlay = null

var _head: Label
var _bar: ProgressBar
var _value: Label
var _cost: Label
var _fill: StyleBoxFlat
var _last: BodyReadout = null


func _init() -> void:
	name = "BodyChip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0.0)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 6.0
	add_theme_stylebox_override("panel", style)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_head = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 800)
	_head.name = "BodyHead"
	col.add_child(_head)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_bar = ProgressBar.new()
	_bar.name = "StaminaBar"
	_bar.show_percentage = false
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size = Vector2(0.0, BAR_H)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill = ToonTheme.box(COLOR_SP, ToonTheme.COLOR_INK, 8, 2)
	_bar.add_theme_stylebox_override("fill", _fill)
	_bar.add_theme_stylebox_override(
		"background", ToonTheme.box(ToonTheme.COLOR_PAPER_DARK, ToonTheme.COLOR_INK, 8, 2)
	)
	row.add_child(_bar)
	_value = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 700)
	_value.name = "StaminaValue"
	row.add_child(_value)
	_cost = ToonTheme.label(14, ToonTheme.COLOR_ACCENT, false, 700)
	_cost.name = "BodyCost"
	col.add_child(_cost)
	visible = false
	vignette = ExhaustVignette.new()
	fx = ConsumeOverlay.new()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _last != null and is_node_ready():
		show_readout(_last)


## Werte setzen; [param r] = null blendet Chip und Rand aus.
func show_readout(r: BodyReadout) -> void:
	_last = r
	visible = r != null
	if r == null:
		vignette.strength = 0.0
		return
	var fmt: NumberFormat = GameManager.number_format
	_head.text = tr("BODY_HEAD") % [r.level, tr(r.title_key)]
	_bar.value = r.fraction()
	_fill.bg_color = COLOR_LOW if r.exhausted or r.fraction() < 0.25 else COLOR_SP
	_value.text = "%s/%s" % [fmt.integer(r.sp), fmt.integer(r.sp_max)]
	var parts: PackedStringArray = []
	if r.exhausted:
		parts.append(tr("BODY_EXHAUSTED"))
	if r.sprint_cost > 0.0:
		parts.append(tr("BODY_SPRINT") % fmt.number(r.sprint_cost))
	if r.carry_cost > 0.0:
		parts.append(tr("BODY_CARRY") % fmt.number(r.carry_cost))
	_cost.text = " · ".join(parts)
	_cost.visible = not parts.is_empty()
	_cost.add_theme_color_override(
		"font_color", ToonTheme.COLOR_BAD if r.exhausted else ToonTheme.COLOR_ACCENT
	)
	vignette.strength = r.vignette()


## Text der Kosten-Zeile ("" = keine; Tests).
func cost_text() -> String:
	return _cost.text if _cost != null and _cost.visible else ""


## Kopfzeile „Stufe n · Titel“ (Tests, Screenshots).
func head_text() -> String:
	return _head.text

class_name HudBadge
extends PanelContainer
## Plakette im Cartoon-HUD (M5.5 Teil 5, Konzept 8.1/8.2): Icon und große Zahl auf einer
## Papierfläche mit dicker Kontur. Die Zahl zählt in 0,3 s hoch (geometrisch bei großen
## Sprüngen) und die Plakette „hüpft“ bei Sprüngen über 10 % ([HudModel]).

var value_label: Label
var icon: TextureRect
## Formatiert den angezeigten Wert (float -> String).
var formatter: Callable = Callable()

var _from: float = 0.0
var _to: float = 0.0
var _shown: float = 0.0
var _t: float = 1.0
var _has_value: bool = false
var _bump: float = 0.0


## [param icon_tex] Icon, [param px] Icon-Größe, [param font_size] Zahl, [param bg] Füllung.
func _init(
	icon_tex: Texture2D = null,
	px: float = 36.0,
	font_size: int = 26,
	bg: Color = ToonTheme.COLOR_PAPER,
	color: Color = ToonTheme.COLOR_INK
) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(bg, 16)
	style.content_margin_left = 8.0
	style.content_margin_right = 14.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 5.0
	add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	icon = TextureRect.new()
	icon.texture = icon_tex
	icon.custom_minimum_size = Vector2(px, px)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	value_label = ToonTheme.label(font_size, color, false, 700)
	value_label.name = "Value"
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value_label)


## Neuer Zielwert; zählt von der aktuellen Anzeige dorthin. [param instant] ohne Animation.
func show_value(v: float, instant: bool = false) -> void:
	if not _has_value or instant or GameManager.frozen:
		_has_value = true
		_from = v
		_to = v
		_shown = v
		_t = 1.0
		_apply()
		return
	if is_equal_approx(v, _to):
		return
	if HudModel.wants_bump(_to, v) and v > _to:
		_bump = 1.0
	_from = _shown
	_to = v
	_t = 0.0


## Text sofort neu setzen (z. B. nach Sprachwechsel).
func reformat() -> void:
	_apply()


func _process(delta: float) -> void:
	if _t < 1.0:
		_t = minf(_t + delta / HudModel.COUNT_SECONDS, 1.0)
		_shown = HudModel.count_value(_from, _to, _t)
		_apply()
	if _bump > 0.0:
		_bump = maxf(_bump - delta * 4.0, 0.0)
		pivot_offset = size * 0.5
		var k: float = 1.0 + 0.14 * sin(_bump * PI)
		scale = Vector2(k, k)
	elif scale != Vector2.ONE:
		scale = Vector2.ONE


func _apply() -> void:
	value_label.text = formatter.call(_shown) if formatter.is_valid() else str(_shown)

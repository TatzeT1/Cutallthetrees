class_name FinaleCard
extends PanelContainer
## Karte „Replikationssteuerung“ im aktiven Nanobot-Finale (Plan 2.6, M4 Teil C): Wärmelast
## mit Bändern, Betriebsmodus, Tempo der Replikation, Nanobots im Einsatz und der Button
## „Übertakten“. Während der Notabschaltung zeigt sie die Restzeit. Liest den Zustand über
## [method GameSession.finale]; der Button ruft Befehl `overclock` ([method GameManager.submit]).

const ICON_NANOBOT: Texture2D = preload("res://assets/icons/nanobot.svg")
const COLOR_TITLE: Color = Color(0.1, 0.42, 0.48)
const COLOR_ALERT: Color = Color(0.82, 0.24, 0.18)

var _title: Label
var _desc: Label
var _band: Label
var _heat_label: Label
var _gauge: HeatGauge
var _speed: Label
var _units: Label
var _button: Button
var _hint: Label
var _shutdowns: Label
var _border: StyleBoxFlat


func _init() -> void:
	name = "FinaleCard"
	visible = false
	_border = ToonTheme.card(Color(0.86, 0.95, 0.96))
	add_theme_stylebox_override("panel", _border)
	custom_minimum_size = Vector2(EventPanel.PANEL_WIDTH, 0)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: TextureRect = TextureRect.new()
	tex.texture = ICON_NANOBOT
	tex.custom_minimum_size = Vector2(30, 30)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tex)
	_title = ToonTheme.label(18, COLOR_TITLE, true)
	row.add_child(_title)
	v.add_child(row)
	_desc = ToonTheme.label(14, ToonTheme.COLOR_TEXT, true)
	v.add_child(_desc)
	var heat_row: HBoxContainer = HBoxContainer.new()
	heat_row.add_theme_constant_override("separation", 10)
	_gauge = HeatGauge.new()
	_gauge.name = "HeatGauge"
	_gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heat_row.add_child(_gauge)
	_heat_label = ToonTheme.label(14, ToonTheme.COLOR_TEXT)
	_heat_label.custom_minimum_size = Vector2(118, 0)
	_heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heat_row.add_child(_heat_label)
	v.add_child(heat_row)
	_band = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true)
	v.add_child(_band)
	_speed = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	v.add_child(_speed)
	_units = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	v.add_child(_units)
	_button = ToonTheme.buy_button(200.0)
	ToonTheme.wrap_button(_button)
	_button.name = "OverclockButton"
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.pressed.connect(_on_overclock)
	v.add_child(_button)
	_hint = ToonTheme.label(12, ToonTheme.COLOR_MUTED, true)
	v.add_child(_hint)
	_shutdowns = ToonTheme.label(12, ToonTheme.COLOR_LOCKED, true)
	v.add_child(_shutdowns)


## Karte aus dem aktuellen Finale-Zustand setzen (unsichtbar außerhalb des Finales).
func refresh(f: GameSession.FinaleStatus, fmt: NumberFormat) -> void:
	visible = f.active
	if not f.active:
		return
	var shut: bool = f.is_shut_down()
	var band_color: Color = HeatGauge.band_color(f.band)
	_border.border_color = COLOR_ALERT if shut else Color(band_color, 0.9)
	_gauge.set_values(
		f.heat, f.band_edges, f.shutdown_left_s / f.shutdown_s if shut and f.shutdown_s > 0 else 0.0
	)
	_heat_label.text = tr("FINALE_HEAT") % percent_text(fmt, f.heat * 100.0)
	if shut:
		_title.text = tr("FINALE_SHUTDOWN_TITLE")
		_title.add_theme_color_override("font_color", COLOR_ALERT)
		_desc.text = tr("FINALE_SHUTDOWN") % fmt.duration(ceilf(f.shutdown_left_s))
		_band.visible = false
	else:
		_title.text = tr("FINALE_TITLE")
		_title.add_theme_color_override("font_color", COLOR_TITLE)
		_desc.text = tr("FINALE_DESC")
		_band.visible = true
		_band.text = tr("FINALE_BAND") % tr(f.band_name_key)
		_band.add_theme_color_override("font_color", band_color.lightened(0.25))
	var doubling: String = fmt.duration(f.doubling_s) if f.doubling_s < INF else "–"
	_speed.text = tr("FINALE_SPEED") % [EventPanel.mult_text(fmt, f.speed), doubling]
	_units.text = tr("FINALE_UNITS") % fmt.number(floorf(f.units))
	_button.text = tr("FINALE_BUTTON")
	_button.disabled = shut
	_hint.text = tr("FINALE_HINT")
	_shutdowns.visible = f.shutdowns > 0
	_shutdowns.text = tr("FINALE_SHUTDOWNS") % fmt.integer(f.shutdowns)


## Button „Übertakten“ (Tests).
func overclock_button() -> Button:
	return _button


## Wärmelast-Anzeige (Tests).
func gauge() -> HeatGauge:
	return _gauge


## Alle Texte der Karte, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = [_title.text, _desc.text, _heat_label.text]
	if _band.visible:
		parts.append(_band.text)
	parts.append_array([_speed.text, _units.text, _button.text, _hint.text])
	if _shutdowns.visible:
		parts.append(_shutdowns.text)
	return " | ".join(parts)


## Ganze Prozent mit geschütztem Leerzeichen im Deutschen („62 %“).
static func percent_text(fmt: NumberFormat, pct: float) -> String:
	var sep: String = NumberFormat.NBSP if fmt.is_german() else ""
	return "%d%s%%" % [floori(clampf(pct, 0.0, 100.0)), sep]


func _on_overclock() -> void:
	GameManager.submit(GameCommand.overclock())

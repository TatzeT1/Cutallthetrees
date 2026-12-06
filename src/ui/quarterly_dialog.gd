class_name QuarterlyDialog
extends Control
## Quartalsbericht-Fenster (Plan 2.5): Kennzahlen des Quartals im Ton eines
## Geschäftsberichts, dazu Schlagzeile, Auszüge aus dem Lagebericht und Ausblick. Die Zahlen
## und die Auswahl der Formulierungen kommen aus [QuarterlyReport] (Core). Blockiert solange
## Klicks in die Welt (abgedunkelter Hintergrund fängt die Maus), wie der Offline-Dialog.

signal closed

const PANEL_WIDTH: float = 720.0
const ICON_REPORT: Texture2D = preload("res://assets/icons/report.svg")
const COLOR_HEADLINE: Color = ToonTheme.COLOR_INK
const COLOR_UP: Color = ToonTheme.COLOR_GOOD
const COLOR_DOWN: Color = ToonTheme.COLOR_BAD

var _title: Label
var _headline: Label
var _grid: GridContainer
var _notes_title: Label
var _notes: VBoxContainer
var _outlook: Label
var _footer: Label
var _ok: Button
var _report: QuarterlyReport = null


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(ToonTheme.COLOR_INK, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	# Klemmbrett (M5.5 Teil 5, Konzept 8.2), wie die Übersicht „Kennzahlen“.
	var style: StyleBox = ClipboardView.board_style()
	style.content_margin_top = 196.0
	style.content_margin_bottom = 88.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var icon: TextureRect = TextureRect.new()
	icon.texture = ICON_REPORT
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = ToonTheme.label(15, ToonTheme.COLOR_ACCENT)
	titles.add_child(_title)
	_headline = ToonTheme.label(22, COLOR_HEADLINE, true)
	titles.add_child(_headline)
	head.add_child(titles)
	v.add_child(head)
	v.add_child(_rule())
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 5)
	v.add_child(_grid)
	v.add_child(_rule())
	_notes_title = ToonTheme.label(14, ToonTheme.COLOR_MUTED)
	v.add_child(_notes_title)
	_notes = VBoxContainer.new()
	_notes.add_theme_constant_override("separation", 4)
	v.add_child(_notes)
	_outlook = ToonTheme.label(16, ToonTheme.COLOR_GOOD, true)
	v.add_child(_outlook)
	_footer = ToonTheme.label(12, ToonTheme.COLOR_LOCKED, true)
	v.add_child(_footer)
	_ok = ToonTheme.buy_button(260.0)
	_ok.name = "OkButton"
	_ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ok.pressed.connect(close)
	v.add_child(_ok)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		_fill()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


## Zeigt den Bericht [param report].
func show_report(report: QuarterlyReport) -> void:
	_report = report
	_fill()
	visible = true


## Schließt das Fenster.
func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Gezeigter Bericht oder null.
func shown_report() -> QuarterlyReport:
	return _report


## Alle Texte des Fensters, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = [_title.text, _headline.text]
	for c: Node in _grid.get_children():
		var l: Label = c as Label
		if l != null and not l.is_queued_for_deletion():
			parts.append(l.text)
	for c: Node in _notes.get_children():
		if c.is_queued_for_deletion():
			continue
		for l: Node in c.get_children():
			if l is Label:
				parts.append((l as Label).text)
	parts.append_array([_outlook.text, _footer.text])
	return " | ".join(parts)


func _fill() -> void:
	var r: QuarterlyReport = _report
	if r == null:
		return
	var fmt: NumberFormat = GameManager.number_format
	_title.text = tr("QR_TITLE") % [str(r.quarter_in_year), str(r.year)]
	_headline.text = tr(r.headline_key)
	_clear(_grid)
	if r.concession > 1:
		_row(
			tr("QR_ROW_CONCESSION"),
			tr("QR_CONCESSION_VALUE") % fmt.integer(r.concession),
			ToonTheme.COLOR_TEXT
		)
	_row(
		tr("QR_ROW_AREA"),
		tr("QR_AREA_VALUE") % [fmt.number(r.felled), fmt.compact(r.area_km2)],
		ToonTheme.COLOR_TEXT
	)
	_row(tr("QR_ROW_REVENUE"), fmt.money(r.revenue), ToonTheme.COLOR_ACCENT)
	if r.has_growth:
		# Erst runden, dann das Vorzeichen: sonst erschiene bei −0,4 % ein „-0 %“.
		var shown: float = roundf(r.growth * 100.0)
		var up: bool = shown >= 0.0
		var sep: String = NumberFormat.NBSP if fmt.is_german() else ""
		_row(
			tr("QR_ROW_GROWTH"),
			"%s%s%s%%" % ["+" if up else "-", fmt.number(absf(shown)), sep],
			COLOR_UP if up else COLOR_DOWN
		)
	else:
		_row(tr("QR_ROW_GROWTH"), tr("QR_GROWTH_NEW"), ToonTheme.COLOR_MUTED)
	_row(
		tr("QR_ROW_SPECIES"),
		(
			tr("QR_SPECIES_VALUE")
			% [
				fmt.integer(r.species_lost),
				fmt.integer(r.species_lost_total),
				fmt.integer(r.species_total)
			]
		),
		ToonTheme.COLOR_TEXT
	)
	_row(tr("QR_ROW_CO2"), tr("QR_CO2_VALUE") % fmt.number(r.co2_t), ToonTheme.COLOR_TEXT)
	_row(tr("QR_ROW_FOREST"), fmt.percent_remaining(r.felled_total, r.target), ToonTheme.COLOR_GOOD)
	_notes_title.text = tr("QR_NOTES_TITLE")
	_clear(_notes)
	for key: String in r.note_keys:
		_note(tr(key))
	_notes_title.visible = not r.note_keys.is_empty()
	_outlook.text = tr(r.outlook_key) if r.outlook_key != "" else ""
	_outlook.visible = r.outlook_key != ""
	_footer.text = tr("QR_FOOTER")
	_ok.text = tr("QR_OK")


func _row(caption: String, value: String, color: Color) -> void:
	var a: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED)
	a.text = caption
	_grid.add_child(a)
	var b: Label = ToonTheme.label(16, color)
	b.text = value
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(b)


func _note(text_value: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var bullet: ColorRect = ColorRect.new()
	bullet.color = ToonTheme.COLOR_BORDER
	bullet.custom_minimum_size = Vector2(6, 6)
	bullet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(bullet)
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	l.text = text_value
	row.add_child(l)
	_notes.add_child(row)


func _rule() -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = Color(ToonTheme.COLOR_BORDER, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()

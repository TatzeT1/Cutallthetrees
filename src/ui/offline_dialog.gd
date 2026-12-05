class_name OfflineDialog
extends Control
## Dialog „Während du weg warst“ (Plan 2.6/3.3, M2 Schritt 4): zeigt das Ergebnis der
## Offline-Rechnung ([Simulation.OfflineResult]) nüchtern im Ton eines Betriebsberichts.
## Blockiert solange Klicks in die Welt (abgedunkelter Hintergrund fängt die Maus).

signal closed

const PANEL_WIDTH: float = 600.0
const ICON_CLOCK: Texture2D = preload("res://assets/icons/clock.svg")

var _title: Label
var _intro: Label
var _grid: GridContainer
var _notes: Label
var _ok: Button
var _outro: Label


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.02, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 22)
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var icon: TextureRect = TextureRect.new()
	icon.texture = ICON_CLOCK
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	_title = ToonTheme.label(26, ToonTheme.COLOR_ACCENT, true)
	head.add_child(_title)
	v.add_child(head)
	_intro = ToonTheme.label(16, ToonTheme.COLOR_TEXT, true)
	v.add_child(_intro)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(_grid)
	_notes = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true)
	v.add_child(_notes)
	_outro = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	v.add_child(_outro)
	_ok = ToonTheme.buy_button(260.0)
	_ok.name = "OkButton"
	_ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ok.pressed.connect(close)
	v.add_child(_ok)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


## Zeigt den Bericht für [param r]. [param defs] liefert Obergrenze und Effizienz.
func show_result(r: Simulation.OfflineResult, defs: Defs, fmt: NumberFormat) -> void:
	_title.text = tr("OFFLINE_TITLE")
	_intro.text = tr("OFFLINE_INTRO")
	for c: Node in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_row(tr("OFFLINE_AWAY"), fmt.duration(r.seconds_away))
	var eff: String = str(roundi(defs.offline.efficiency * 100.0))
	_row(
		tr("OFFLINE_COUNTED"), tr("OFFLINE_COUNTED_VALUE") % [fmt.duration(r.seconds_counted), eff]
	)
	_row(tr("OFFLINE_FELLED"), fmt.number(r.felled))
	_row(tr("OFFLINE_EARNED"), fmt.money(r.earned))
	if r.tube_stems > 0:
		_row(tr("OFFLINE_TUBE"), tr("OFFLINE_TUBE_VALUE") % fmt.number(float(r.tube_stems)))
	for id: String in r.produced:
		var p: Defs.ProducerDef = defs.get_producer(id)
		if p != null:
			_row(tr("OFFLINE_PRODUCED") % tr(p.name_key), fmt.number(r.produced[id]))
	var notes: PackedStringArray = []
	if r.seconds_away > defs.offline.max_seconds:
		notes.append(tr("OFFLINE_NOTE_CAPPED") % fmt.duration(defs.offline.max_seconds))
	if r.paused_live_only:
		notes.append(tr("OFFLINE_NOTE_LIVE_ONLY"))
	if r.stopped_before_end:
		notes.append(tr("OFFLINE_NOTE_STOPPED"))
	_notes.text = "\n".join(notes)
	_notes.visible = not notes.is_empty()
	_outro.text = tr("OFFLINE_OUTRO")
	_ok.text = tr("OFFLINE_OK")
	visible = true


## Schließt den Dialog.
func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Text aller Zeilen (Tests).
func rows_text() -> String:
	var parts: PackedStringArray = []
	for c: Node in _grid.get_children():
		var l: Label = c as Label
		if l != null and not l.is_queued_for_deletion():
			parts.append(l.text)
	return " | ".join(parts)


func notes_text() -> String:
	return _notes.text


func _row(caption: String, value: String) -> void:
	var a: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED)
	a.text = caption
	_grid.add_child(a)
	var b: Label = ToonTheme.label(17, ToonTheme.COLOR_TEXT)
	b.text = value
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(b)

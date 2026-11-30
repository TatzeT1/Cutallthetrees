class_name SettingsMenu
extends Control
## Einstellungsmenü (Plan 2.6 „Einstellungen (Lautstärke …)“, M5 Schritt 4): öffnet mit Esc
## (Aktion „toggle_menu“), vier Lautstärke-Regler (Gesamt, Musik, Effekte, Ambiente), die
## sofort wirken und beim Schließen gespeichert werden (AudioManager, user://settings.cfg),
## dazu der Lizenz-Screen ([LicenseScreen]). M5.5 Teil 6: Grafik-Stufe ([GraphicsQuality],
## Umschalt-Knopf, wirkt sofort über [signal quality_changed], gespeichert in Abschnitt
## `[graphics]`). Weitere Einstellungen (Zahlenformat, Sprache, Steuerung) ergänzt M6.
##
## Die Hauptszene entscheidet über [member can_open], ob das Menü gerade aufgehen darf
## (nicht über anderen Dialogen) und sperrt solange die Welt (Signale opened/closed).

signal opened
signal closed
## Die Grafik-Stufe wurde umgeschaltet (die Hauptszene wendet sie auf die Welt an).
signal quality_changed(quality: GraphicsQuality)
## Die Spielstand-Ansicht geht auf (Hauptszene füllt sie mit [method SaveSlotsPanel.refresh]).
signal saves_opened

const ACTION_TOGGLE: String = "toggle_menu"
const PANEL_WIDTH: float = 720.0
## Regler-ID → Übersetzungs-Key und Farbe der Füllung.
const ROWS: Array[Array] = [
	[AudioMix.VOL_MASTER, "MENU_VOL_MASTER", MenuStyle.COLOR_SUN],
	[AudioMix.VOL_MUSIC, "MENU_VOL_MUSIC", MenuStyle.COLOR_CORAL],
	[AudioMix.VOL_SFX, "MENU_VOL_SFX", MenuStyle.COLOR_TEAL],
	[AudioMix.VOL_AMBIENCE, "MENU_VOL_AMBIENCE", MenuStyle.COLOR_LEAF],
]

## Liefert true, wenn das Menü gerade aufgehen darf (setzt die Hauptszene).
var can_open: Callable = Callable()
var license_screen: LicenseScreen = null
## Spielstand-Plätze (Konzept 0c.6), Wünsche verbindet die Hauptszene mit dem GameManager.
var save_slots: SaveSlotsPanel = null
## Aktuelle Grafik-Stufe (die Hauptszene lädt sie beim Start, siehe [method set_quality]).
var quality: GraphicsQuality = GraphicsQuality.new()

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _audio_title: Label
var _row_labels: Dictionary[String, Label] = {}
var _sliders: Dictionary[String, HSlider] = {}
var _values: Dictionary[String, Label] = {}
var _licenses_button: Button
var _saves_button: Button
var _resume_button: Button
var _dirty: bool = false
var _gfx_dirty: bool = false
var _gfx_title: Label
var _gfx_label: Label
var _gfx_button: Button
var _gfx_note: Label


func _init() -> void:
	name = "SettingsMenu"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = MenuStyle.COLOR_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.add_theme_stylebox_override("panel", MenuStyle.panel_box())
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(_panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	_title = MenuStyle.label(40, MenuStyle.COLOR_INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_subtitle = MenuStyle.label(17, MenuStyle.COLOR_MUTED, 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_subtitle)
	_audio_title = MenuStyle.label(24, MenuStyle.COLOR_CORAL, 700)
	v.add_child(_audio_title)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for row: Array in ROWS:
		_add_row(grid, row[0] as String, row[2] as Color)
	_gfx_title = MenuStyle.label(24, MenuStyle.COLOR_CORAL, 700)
	v.add_child(_gfx_title)
	var gfx: HBoxContainer = HBoxContainer.new()
	gfx.add_theme_constant_override("separation", 16)
	v.add_child(gfx)
	_gfx_label = MenuStyle.label(21, MenuStyle.COLOR_INK, 600)
	_gfx_label.custom_minimum_size = Vector2(190, 0)
	gfx.add_child(_gfx_label)
	_gfx_button = MenuStyle.button(200.0, MenuStyle.COLOR_LEAF, 20)
	_gfx_button.name = "QualityButton"
	_gfx_button.pressed.connect(cycle_quality)
	gfx.add_child(_gfx_button)
	_gfx_note = MenuStyle.label(15, MenuStyle.COLOR_MUTED, 500)
	_gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gfx_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gfx_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gfx.add_child(_gfx_note)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	v.add_child(spacer)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	v.add_child(buttons)
	_saves_button = MenuStyle.button(190.0, MenuStyle.COLOR_CORAL, 20)
	_saves_button.name = "SavesButton"
	_saves_button.pressed.connect(show_saves)
	buttons.add_child(_saves_button)
	_licenses_button = MenuStyle.button(250.0, MenuStyle.COLOR_TEAL, 20)
	_licenses_button.name = "LicensesButton"
	_licenses_button.pressed.connect(show_licenses)
	buttons.add_child(_licenses_button)
	_resume_button = MenuStyle.button(220.0, MenuStyle.COLOR_SUN, 20)
	_resume_button.name = "ResumeButton"
	_resume_button.pressed.connect(close)
	buttons.add_child(_resume_button)
	license_screen = LicenseScreen.new()
	license_screen.closed.connect(_on_license_closed)
	add_child(license_screen)
	save_slots = SaveSlotsPanel.new()
	save_slots.closed.connect(_on_license_closed)
	add_child(save_slots)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(ACTION_TOGGLE):
		return
	if license_screen.visible:
		license_screen.close()
	elif save_slots.visible:
		save_slots.close()
	elif visible:
		close()
	elif not can_open.is_valid() or can_open.call() as bool:
		open()
	else:
		return
	get_viewport().set_input_as_handled()


## true, solange Menü oder Lizenz-Screen offen sind.
func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_sync_sliders()
	_panel.visible = true
	license_screen.visible = false
	save_slots.visible = false
	visible = true
	opened.emit()


## Schließt Menü und Lizenz-Screen und speichert geänderte Regler.
func close() -> void:
	if not visible:
		return
	license_screen.visible = false
	save_slots.visible = false
	visible = false
	if _dirty:
		_dirty = false
		AudioManager.save_settings()
	if _gfx_dirty:
		_gfx_dirty = false
		quality.save_to(AudioManager.settings_path)
	closed.emit()


## Grafik-Stufe setzen, ohne zu speichern (Start der Hauptszene).
func set_quality(q: GraphicsQuality) -> void:
	quality = q if q != null else GraphicsQuality.new()
	if is_node_ready():
		_fill_quality()


## Nächste Grafik-Stufe (Knopf): wirkt sofort, gespeichert beim Schließen.
func cycle_quality() -> void:
	quality = GraphicsQuality.of(quality.next_level())
	_gfx_dirty = true
	_fill_quality()
	quality_changed.emit(quality)


## Spielstand-Plätze zeigen (Daten liefert die Hauptszene über [signal saves_opened]).
func show_saves() -> void:
	_panel.visible = false
	saves_opened.emit()
	save_slots.open()


func show_licenses() -> void:
	_panel.visible = false
	license_screen.open()


## Regler [param id] von außen setzen (Tests, Smoke-Test), wie per Maus.
func set_slider(id: String, v: float) -> void:
	if _sliders.has(id):
		_sliders[id].value = v * 100.0


func slider(id: String) -> HSlider:
	return _sliders.get(id, null)


func _on_license_closed() -> void:
	_panel.visible = true


func _add_row(grid: GridContainer, id: String, fill: Color) -> void:
	var name_label: Label = MenuStyle.label(21, MenuStyle.COLOR_INK, 600)
	name_label.custom_minimum_size = Vector2(190, 0)
	grid.add_child(name_label)
	_row_labels[id] = name_label
	var s: HSlider = HSlider.new()
	s.name = "Slider_" + id
	s.min_value = 0.0
	s.max_value = 100.0
	s.step = 1.0
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuStyle.style_slider(s, fill)
	s.custom_minimum_size.x = 240.0
	s.value_changed.connect(_on_slider.bind(id))
	grid.add_child(s)
	_sliders[id] = s
	var value: Label = MenuStyle.label(21, MenuStyle.COLOR_INK, 700)
	value.custom_minimum_size = Vector2(72, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(value)
	_values[id] = value


func _on_slider(v: float, id: String) -> void:
	var linear: float = v / 100.0
	if not is_equal_approx(AudioManager.volume(id), linear):
		AudioManager.set_volume(id, linear)
		_dirty = true
	_values[id].text = tr("MENU_VOLUME_PCT") % roundi(v)


func _sync_sliders() -> void:
	for id: String in _sliders:
		_sliders[id].set_value_no_signal(AudioManager.volume(id) * 100.0)
		_values[id].text = tr("MENU_VOLUME_PCT") % roundi(_sliders[id].value)


func _fill_texts() -> void:
	_title.text = tr("MENU_TITLE")
	_subtitle.text = tr("MENU_SUBTITLE")
	_audio_title.text = tr("MENU_SECTION_AUDIO")
	for row: Array in ROWS:
		_row_labels[row[0] as String].text = tr(row[1] as String)
	_gfx_title.text = tr("MENU_SECTION_GFX")
	_gfx_label.text = tr("MENU_GFX_QUALITY")
	_fill_quality()
	_licenses_button.text = tr("MENU_LICENSES")
	_saves_button.text = tr("MENU_SAVES")
	_resume_button.text = tr("MENU_RESUME")
	_sync_sliders()


func _fill_quality() -> void:
	_gfx_button.text = tr(quality.name_key())
	_gfx_note.text = tr(quality.name_key() + "_NOTE")

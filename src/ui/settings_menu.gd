class_name SettingsMenu
extends Control
## Einstellungsmenü (Plan 2.6 „Einstellungen (Lautstärke …)“, M5 Schritt 4): vier
## Lautstärke-Regler (Gesamt, Musik, Effekte, Ambiente), die
## sofort wirken und beim Schließen gespeichert werden (AudioManager, user://settings.cfg),
## dazu der Lizenz-Screen ([LicenseScreen]). M5.5 Teil 6: Grafik-Stufe ([GraphicsQuality],
## Umschalt-Knopf, wirkt sofort über [signal quality_changed], gespeichert in Abschnitt
## `[graphics]`). Playtest-Runde 2 (Paket A): Abschnitt „Spiel“ mit „Automatisch aufheben“
## ([PlaySettings], Standard aus, Abschnitt `[gameplay]`). Weitere Einstellungen (Zahlenformat,
## Sprache, Steuerung) ergänzt M6.
##
## Seit M5.6b ist es eine Unterseite: Im Spiel öffnet es das Esc-Menü ([PauseMenu]), im
## Hauptmenü der Knopf „Einstellungen“ ([TitleScreen]). Esc schließt es (zuerst die Lizenzen);
## geöffnet wird es nur über [method open]. Die Spielstand-Plätze wohnen jetzt im Hauptmenü.

signal opened
signal closed
## Die Grafik-Stufe wurde umgeschaltet (die Hauptszene wendet sie auf die Welt an).
signal quality_changed(quality: GraphicsQuality)
## Spiel-Einstellungen geändert (die Hauptszene gibt sie an die Welt weiter).
signal play_changed(play: PlaySettings)

const ACTION_TOGGLE: String = "toggle_menu"
const PANEL_WIDTH: float = 720.0
## Regler-ID → Übersetzungs-Key und Farbe der Füllung.
const ROWS: Array[Array] = [
	[AudioMix.VOL_MASTER, "MENU_VOL_MASTER", MenuStyle.COLOR_SUN],
	[AudioMix.VOL_MUSIC, "MENU_VOL_MUSIC", MenuStyle.COLOR_CORAL],
	[AudioMix.VOL_SFX, "MENU_VOL_SFX", MenuStyle.COLOR_TEAL],
	[AudioMix.VOL_AMBIENCE, "MENU_VOL_AMBIENCE", MenuStyle.COLOR_LEAF],
]

var license_screen: LicenseScreen = null
## Aktuelle Grafik-Stufe (die Hauptszene lädt sie beim Start, siehe [method set_quality]).
var quality: GraphicsQuality = GraphicsQuality.new()
## Aktuelle Spiel-Einstellungen (die Hauptszene lädt sie beim Start, [method set_play]).
var play: PlaySettings = PlaySettings.new()

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _audio_title: Label
var _row_labels: Dictionary[String, Label] = {}
var _sliders: Dictionary[String, HSlider] = {}
var _values: Dictionary[String, Label] = {}
var _licenses_button: Button
var _resume_button: Button
var _dim: ColorRect
var _dirty: bool = false
var _gfx_dirty: bool = false
var _gfx_title: Label
var _gfx_label: Label
var _gfx_button: Button
var _gfx_note: Label
var _play_dirty: bool = false
var _play_title: Label
var _pickup_label: Label
var _pickup_button: Button
var _pickup_note: Label


func _init() -> void:
	name = "SettingsMenu"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = MenuStyle.COLOR_DIM
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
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
	_gfx_label.custom_minimum_size = Vector2(230, 0)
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
	_play_title = MenuStyle.label(24, MenuStyle.COLOR_CORAL, 700)
	v.add_child(_play_title)
	var play_row: HBoxContainer = HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 16)
	v.add_child(play_row)
	_pickup_label = MenuStyle.label(21, MenuStyle.COLOR_INK, 600)
	_pickup_label.custom_minimum_size = Vector2(230, 0)
	play_row.add_child(_pickup_label)
	_pickup_button = MenuStyle.button(200.0, MenuStyle.COLOR_TEAL, 20)
	_pickup_button.name = "AutoPickupButton"
	_pickup_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pickup_button.pressed.connect(toggle_auto_pickup)
	play_row.add_child(_pickup_button)
	_pickup_note = MenuStyle.label(15, MenuStyle.COLOR_MUTED, 500)
	_pickup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pickup_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pickup_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play_row.add_child(_pickup_note)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	v.add_child(spacer)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	v.add_child(buttons)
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


## Esc schließt zuerst die Lizenzen, dann das Menü (geöffnet wird es nur über [method open]).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed(ACTION_TOGGLE):
		return
	if license_screen.visible:
		license_screen.close()
	else:
		close()
	get_viewport().set_input_as_handled()


## Eigene Abdunkelung an/aus (im Esc-Menü dunkelt schon das Menü selbst ab).
func set_dim(on: bool) -> void:
	_dim.visible = on


## true, solange Menü oder Lizenz-Screen offen sind.
func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_sync_sliders()
	_panel.visible = true
	license_screen.visible = false
	visible = true
	opened.emit()


## Schließt Menü und Lizenz-Screen und speichert geänderte Regler.
func close() -> void:
	if not visible:
		return
	license_screen.visible = false
	visible = false
	if _dirty:
		_dirty = false
		AudioManager.save_settings()
	if _gfx_dirty:
		_gfx_dirty = false
		quality.save_to(AudioManager.settings_path)
	if _play_dirty:
		_play_dirty = false
		play.save_to(AudioManager.settings_path)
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


## Spiel-Einstellungen setzen, ohne zu speichern (Start der Hauptszene).
func set_play(p: PlaySettings) -> void:
	play = p if p != null else PlaySettings.new()
	if is_node_ready():
		_fill_play()


## „Automatisch aufheben“ umschalten (Knopf): wirkt sofort, gespeichert beim Schließen.
func toggle_auto_pickup() -> void:
	play.auto_pickup = not play.auto_pickup
	_play_dirty = true
	_fill_play()
	play_changed.emit(play)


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
	_play_title.text = tr("MENU_SECTION_GAMEPLAY")
	_pickup_label.text = tr("MENU_AUTO_PICKUP")
	_pickup_note.text = tr("MENU_AUTO_PICKUP_NOTE")
	_fill_play()
	_licenses_button.text = tr("MENU_LICENSES")
	_resume_button.text = tr("MENU_BACK")
	_sync_sliders()


func _fill_quality() -> void:
	_gfx_button.text = tr(quality.name_key())
	_gfx_note.text = tr(quality.name_key() + "_NOTE")


func _fill_play() -> void:
	_pickup_button.text = tr("MENU_ON" if play.auto_pickup else "MENU_OFF")

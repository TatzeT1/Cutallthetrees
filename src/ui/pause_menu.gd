class_name PauseMenu
extends Control
## Esc-Menü im Spiel (M5.6b): Weiterspielen, Speichern, Einstellungen, Zum Hauptmenü (speichert
## vorher), Beenden. Die Einstellungen ([SettingsMenu]) sind eine Unterseite. Die Partie läuft im
## Hintergrund weiter (Idle-Spiel); nur die Welt nimmt keine Eingaben an.
##
## Das Menü führt selbst nichts aus, sondern meldet Wünsche per Signal; die Spielszene
## ([code]src/main.gd[/code]) speichert, wechselt ins Hauptmenü oder beendet. Über
## [member can_open] entscheidet sie, ob das Menü gerade aufgehen darf (nicht über anderen
## Dialogen) und sperrt solange die Welt (Signale opened/closed).

signal opened
signal closed
signal save_requested
signal main_menu_requested
signal quit_requested

const ACTION_TOGGLE: String = "toggle_menu"
const PANEL_WIDTH: float = 460.0

## Liefert true, wenn das Menü gerade aufgehen darf (setzt die Spielszene).
var can_open: Callable = Callable()
var settings: SettingsMenu = null

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _status: Label
var _buttons: Dictionary[String, Button] = {}


func _init() -> void:
	name = "PauseMenu"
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
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_subtitle)
	for spec: Array in [
		["Resume", MenuStyle.COLOR_SUN, close],
		["Save", MenuStyle.COLOR_LEAF, _on_save],
		["Settings", MenuStyle.COLOR_TEAL, show_settings],
		["MainMenu", MenuStyle.COLOR_PAPER_DARK, _on_main_menu],
		["Quit", MenuStyle.COLOR_CORAL, _on_quit],
	]:
		var b: Button = MenuStyle.button(PANEL_WIDTH - 60.0, spec[1] as Color, 22)
		b.name = (spec[0] as String) + "Button"
		b.pressed.connect(spec[2] as Callable)
		v.add_child(b)
		_buttons[spec[0] as String] = b
	_status = MenuStyle.label(16, MenuStyle.COLOR_MUTED, 600)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(0, 22)
	v.add_child(_status)
	settings = SettingsMenu.new()
	settings.set_dim(false)
	settings.closed.connect(_on_settings_closed)
	add_child(settings)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


## Esc öffnet bzw. schließt das Menü; offene Einstellungen schließen sich selbst zuerst.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(ACTION_TOGGLE):
		return
	if visible:
		close()
	elif not can_open.is_valid() or can_open.call() as bool:
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_status.text = ""
	_panel.visible = true
	visible = true
	opened.emit()


## Schließt Menü und Einstellungen (geänderte Einstellungen werden dabei gespeichert).
func close() -> void:
	if not visible:
		return
	if settings.visible:
		settings.close()
	visible = false
	closed.emit()


func show_settings() -> void:
	_panel.visible = false
	settings.open()


## Rückmeldung unter den Knöpfen (z. B. „Gespeichert“).
func set_status(text: String) -> void:
	_status.text = text


func status_text() -> String:
	return _status.text


## Knopf nach Kurzname (Resume, Save, Settings, MainMenu, Quit) für Tests und Smoke-Test.
func button(id: String) -> Button:
	return _buttons.get(id, null)


func _on_settings_closed() -> void:
	_panel.visible = true


func _on_save() -> void:
	save_requested.emit()


func _on_main_menu() -> void:
	main_menu_requested.emit()


func _on_quit() -> void:
	quit_requested.emit()


func _fill_texts() -> void:
	_title.text = tr("PAUSE_TITLE")
	_subtitle.text = tr("PAUSE_SUBTITLE")
	_buttons["Resume"].text = tr("PAUSE_RESUME")
	_buttons["Save"].text = tr("PAUSE_SAVE")
	_buttons["Settings"].text = tr("PAUSE_SETTINGS")
	_buttons["MainMenu"].text = tr("PAUSE_MAIN_MENU")
	_buttons["Quit"].text = tr("PAUSE_QUIT")

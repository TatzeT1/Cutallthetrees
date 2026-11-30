class_name FastTravelMenu
extends Control
## Dienstreise (M5.5 Teil 3, Konzept 2.4, Taste T): Auswahl Basislager oder Feldbüro, dann
## 1,5 s Fahrt in der Ego-Sicht (die Scheibe beschlägt) statt eines harten Schnitts. In der
## Mitte der Überblendung meldet [signal travel] das Ziel; die Welt teleportiert. Nicht im
## Flug (die Hauptszene prüft das vor dem Öffnen). Cartoon-Look wie das Menü.

signal travel(dest: String)
signal opened
signal closed

const ACTION: String = "fast_travel"
const FADE_S: float = 0.5
const HOLD_S: float = 0.5
const FOG_COLOR: Color = Color(0.86, 0.92, 0.95)

## Liefert true, wenn das Menü gerade aufgehen darf (setzt die Hauptszene).
var can_open: Callable = Callable()
## Liefert true, wenn es ein Feldbüro gibt (setzt die Hauptszene).
var has_office: Callable = Callable()

var _dim: ColorRect
var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _base_button: Button
var _office_button: Button
var _cancel_button: Button
var _fog: ColorRect
var _fog_label: Label
var _tween: Tween = null


func _init() -> void:
	name = "FastTravelMenu"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = MenuStyle.COLOR_DIM
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.add_theme_stylebox_override("panel", MenuStyle.panel_box())
	_panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(_panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)
	_title = MenuStyle.label(38, MenuStyle.COLOR_INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_subtitle = MenuStyle.label(17, MenuStyle.COLOR_MUTED, 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_subtitle)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	_base_button = MenuStyle.button(230.0, MenuStyle.COLOR_SUN, 22)
	_base_button.name = "BaseButton"
	_base_button.pressed.connect(choose.bind("base"))
	row.add_child(_base_button)
	_office_button = MenuStyle.button(230.0, MenuStyle.COLOR_TEAL, 22)
	_office_button.name = "OfficeButton"
	_office_button.pressed.connect(choose.bind("office"))
	row.add_child(_office_button)
	_cancel_button = MenuStyle.button(200.0, MenuStyle.COLOR_PAPER_DARK, 18)
	_cancel_button.name = "CancelButton"
	_cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel_button.pressed.connect(close)
	v.add_child(_cancel_button)
	_fog = ColorRect.new()
	_fog.name = "Fog"
	_fog.color = Color(FOG_COLOR, 0.0)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog.visible = false
	add_child(_fog)
	_fog_label = MenuStyle.label(30, MenuStyle.COLOR_INK, 700)
	_fog_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_fog_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fog.add_child(_fog_label)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION):
		return
	if event.is_action_pressed(ACTION, false, true):
		if visible and not is_travelling():
			close()
		elif not visible and (not can_open.is_valid() or can_open.call() as bool):
			open()
		else:
			return
		get_viewport().set_input_as_handled()
	elif visible and not is_travelling() and event.is_action_pressed("toggle_menu"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if visible:
		return
	var office: bool = not has_office.is_valid() or has_office.call() as bool
	_office_button.disabled = not office
	_office_button.text = tr("FAST_TRAVEL_OFFICE") if office else tr("FAST_TRAVEL_OFFICE_NONE")
	_panel.visible = true
	_dim.visible = true
	_fog.visible = false
	visible = true
	opened.emit()


func close() -> void:
	if not visible:
		return
	if _tween != null:
		_tween.kill()
		_tween = null
	visible = false
	_fog.visible = false
	closed.emit()


## true, solange die Überblendung läuft.
func is_travelling() -> bool:
	return _tween != null and _tween.is_running()


## Reise zu [param dest] ("base" oder "office"): Scheibe beschlägt, Ziel melden, aufklaren.
## [param instant] ohne Überblendung (Tests).
func choose(dest: String, instant: bool = false) -> void:
	if instant:
		close()
		travel.emit(dest)
		return
	_panel.visible = false
	_dim.visible = false
	_fog.visible = true
	_fog.color = Color(FOG_COLOR, 0.0)
	_fog_label.text = tr("FAST_TRAVEL_UNDERWAY")
	_fog_label.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_fog, "color:a", 0.96, FADE_S)
	_tween.parallel().tween_property(_fog_label, "modulate:a", 1.0, FADE_S)
	_tween.tween_callback(func() -> void: travel.emit(dest))
	_tween.tween_interval(HOLD_S)
	_tween.tween_property(_fog, "color:a", 0.0, FADE_S)
	_tween.parallel().tween_property(_fog_label, "modulate:a", 0.0, FADE_S * 0.6)
	_tween.tween_callback(_finish)


func _finish() -> void:
	_tween = null
	close()


func _fill_texts() -> void:
	_title.text = tr("FAST_TRAVEL_TITLE")
	_subtitle.text = tr("FAST_TRAVEL_SUB")
	_base_button.text = tr("FAST_TRAVEL_BASE")
	_office_button.text = tr("FAST_TRAVEL_OFFICE")
	_cancel_button.text = tr("FAST_TRAVEL_CANCEL")

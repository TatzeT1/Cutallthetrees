class_name VehicleWheel
extends Control
## Fahrzeug-Rad (M5.5 Teil 3, Konzept 2.2 „Anfordern“): R halten öffnet ein Rad mit den
## besessenen Fahrzeugen; Anklicken oder R loslassen über einem Fahrzeug fordert es an
## (Signal [signal chosen]). Solange das Rad offen ist, ist die Maus frei und die Welt ruht
## (die Hauptszene entscheidet). Cartoon-Look wie das Menü ([MenuStyle]).

signal chosen(vehicle_id: String)
signal opened
signal closed

const ACTION: String = "vehicle_wheel"
const RADIUS: float = 230.0
const BUTTON_WIDTH: float = 210.0
const COLORS: Array[Color] = [
	MenuStyle.COLOR_SUN, MenuStyle.COLOR_TEAL, MenuStyle.COLOR_CORAL, MenuStyle.COLOR_LEAF
]

## Liefert true, wenn das Rad gerade aufgehen darf (setzt die Hauptszene).
var can_open: Callable = Callable()

var _hub: PanelContainer
var _title: Label
var _empty: Label
var _hint: Label
var _ring: Control
var _buttons: Dictionary[String, Button] = {}
var _hovered: String = ""


func _init() -> void:
	name = "VehicleWheel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(MenuStyle.COLOR_DIM, 0.35)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_ring = Control.new()
	_ring.name = "Ring"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_preset(Control.PRESET_CENTER)
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	_hub = PanelContainer.new()
	_hub.name = "Hub"
	_hub.add_theme_stylebox_override("panel", MenuStyle.panel_box(MenuStyle.COLOR_PAPER, 90))
	_hub.custom_minimum_size = Vector2(230, 150)
	_ring.add_child(_hub)
	var v: VBoxContainer = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_hub.add_child(v)
	_title = MenuStyle.label(24, MenuStyle.COLOR_INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_empty = MenuStyle.label(16, MenuStyle.COLOR_MUTED, 500)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_empty)
	_hint = MenuStyle.label(14, MenuStyle.COLOR_MUTED, 500)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_hint)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION):
		return
	if event.is_action_pressed(ACTION, false, true) and not visible:
		if not can_open.is_valid() or can_open.call() as bool:
			open()
			get_viewport().set_input_as_handled()
	elif event.is_action_released(ACTION, true) and visible:
		if _hovered != "":
			choose(_hovered)
		else:
			close()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("toggle_menu"):
		close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


## Öffnet das Rad mit den besessenen Fahrzeugen des laufenden Spiels.
func open() -> void:
	if visible:
		return
	_rebuild()
	visible = true
	opened.emit()


func close() -> void:
	if not visible:
		return
	visible = false
	_hovered = ""
	closed.emit()


## Fordert [param id] an (wie Anklicken) und schließt das Rad.
func choose(id: String) -> void:
	close()
	chosen.emit(id)


## Angezeigte Fahrzeuge (für Tests).
func vehicle_ids() -> PackedStringArray:
	return PackedStringArray(_buttons.keys())


func _rebuild() -> void:
	for b: Button in _buttons.values():
		b.queue_free()
	_buttons.clear()
	var owned: PackedStringArray = []
	if GameManager.is_running():
		owned = GameManager.session.state.fleet_owned
	var n: int = owned.size()
	for i: int in n:
		var id: String = owned[i]
		var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(id)
		if v == null:
			continue
		var b: Button = MenuStyle.button(BUTTON_WIDTH, COLORS[i % COLORS.size()], 20)
		b.name = "Vehicle_%s" % id
		b.text = tr(v.name_key)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var a: float = -PI * 0.5 + TAU * float(i) / maxf(float(n), 1.0)
		var at: Vector2 = Vector2(cos(a), sin(a)) * RADIUS
		b.position = at - Vector2(BUTTON_WIDTH * 0.5, 26.0)
		b.pressed.connect(choose.bind(id))
		b.mouse_entered.connect(func() -> void: _hovered = id)
		b.mouse_exited.connect(func() -> void: _hovered = "" if _hovered == id else _hovered)
		_ring.add_child(b)
		_buttons[id] = b
	_empty.visible = n == 0
	_hint.visible = n > 0
	_hub.position = -_hub.custom_minimum_size * 0.5
	_ring.queue_redraw()


## Der Reifen des Rads: breiter Papierring mit dicker Kontur und Speichen zur Nabe.
func _draw_ring() -> void:
	var ink: Color = MenuStyle.COLOR_INK
	var paper: Color = Color(MenuStyle.COLOR_PAPER, 0.82)
	var n: int = _buttons.size()
	for i: int in n:
		var a: float = -PI * 0.5 + TAU * float(i) / maxf(float(n), 1.0)
		var d: Vector2 = Vector2(cos(a), sin(a))
		_ring.draw_line(d * 110.0, d * (RADIUS - 30.0), ink, 8.0, true)
		_ring.draw_line(d * 110.0, d * (RADIUS - 30.0), MenuStyle.COLOR_SUN, 4.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 96, paper, 54.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS + 27.0, 0.0, TAU, 96, ink, 5.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS - 27.0, 0.0, TAU, 96, ink, 5.0, true)


func _fill_texts() -> void:
	_title.text = tr("WHEEL_TITLE")
	_empty.text = tr("WHEEL_EMPTY")
	_hint.text = tr("WHEEL_HINT")

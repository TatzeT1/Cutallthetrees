class_name ToolWheel
extends Control
## Werkzeug-Rad (Entscheidung 2026-12-06): die Taste [constant ACTION] halten öffnet ein Rad mit
## allen gekauften Werkzeugen (Symbol, Name); Anklicken oder Taste loslassen über einem Werkzeug
## rüstet es aus (Signal [signal chosen], Befehl `tool_equip` setzt die Hauptszene ab). Das aktive
## Werkzeug ist hervorgehoben. Solange das Rad offen ist, ist die Maus frei und die Welt ruht
## (die Hauptszene entscheidet). Schnellleiste und Bau-Modus bleiben unberührt. Look wie das
## Fahrzeug-Rad ([VehicleWheel], [MenuStyle]).

signal chosen(tool_id: String)
signal opened
signal closed

const ACTION: String = "tool_wheel"
const RADIUS: float = 255.0
const BUTTON_SIZE: Vector2 = Vector2(138, 86)
const ICON_PX: int = 40

## Liefert true, wenn das Rad gerade aufgehen darf (setzt die Hauptszene).
var can_open: Callable = Callable()

var _hub: PanelContainer
var _title: Label
var _hint: Label
var _ring: Control
var _buttons: Dictionary[String, Button] = {}
var _hovered: String = ""


## Beschriftung der Taste der Aktion [param action] in der Tastaturbelegung des Spielers
## (die Aktion liegt auf einer Tastenposition; „Z“ auf deutscher Tastatur).
static func key_label(action: String = ACTION) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		var k: InputEventKey = ev as InputEventKey
		if k == null:
			continue
		var code: Key = k.keycode
		if (
			code == KEY_NONE
			and k.physical_keycode != KEY_NONE
			and DisplayServer.get_name() != "headless"
		):
			code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
		if code == KEY_NONE:
			code = k.physical_keycode
		return OS.get_keycode_string(code)
	return "?"


func _init() -> void:
	name = "ToolWheel"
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
	_hub.custom_minimum_size = Vector2(250, 150)
	_ring.add_child(_hub)
	var v: VBoxContainer = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_hub.add_child(v)
	_title = MenuStyle.label(24, MenuStyle.COLOR_INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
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


## Öffnet das Rad mit den gekauften Werkzeugen des laufenden Spiels.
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


## Rüstet [param id] aus (wie Anklicken) und schließt das Rad.
func choose(id: String) -> void:
	close()
	chosen.emit(id)


## Angezeigte Werkzeuge in Leiter-Reihenfolge (für Tests).
func tool_ids() -> PackedStringArray:
	return PackedStringArray(_buttons.keys())


## Werkzeug unter der Maus ("" = keins; für Tests).
func hovered() -> String:
	return _hovered


## Werkzeug, das die Kachel mit der Bezeichnung [param id] als aktiv zeigt (für Tests).
func active_id() -> String:
	if not GameManager.is_running():
		return ""
	var st: GameState = GameManager.session.state
	var defs: Defs = GameManager.defs
	return defs.tools[clampi(st.tool_level, 0, defs.tools.size() - 1)].id


func _rebuild() -> void:
	for b: Button in _buttons.values():
		b.queue_free()
	_buttons.clear()
	var ids: Array[String] = []
	if GameManager.is_running():
		var st: GameState = GameManager.session.state
		var defs: Defs = GameManager.defs
		for i: int in ToolKit.owned_list(st):
			if i < defs.tools.size():
				ids.append(defs.tools[i].id)
	var active: String = active_id()
	var n: int = ids.size()
	for i: int in n:
		var id: String = ids[i]
		var t: Defs.ToolDef = GameManager.defs.tools[ToolKit.index_of(GameManager.defs, id)]
		var on: bool = id == active
		var b: Button = MenuStyle.button(
			BUTTON_SIZE.x, MenuStyle.COLOR_SUN if on else MenuStyle.COLOR_PAPER, 15
		)
		b.name = "Tool_%s" % id
		b.custom_minimum_size = BUTTON_SIZE
		b.size = BUTTON_SIZE
		b.text = tr(t.name_key)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.icon = ShopArt.icon(id)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", ICON_PX)
		b.add_theme_constant_override("h_separation", 0)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var a: float = -PI * 0.5 + TAU * float(i) / maxf(float(n), 1.0)
		b.position = Vector2(cos(a), sin(a)) * RADIUS - BUTTON_SIZE * 0.5
		b.pressed.connect(choose.bind(id))
		b.mouse_entered.connect(func() -> void: _hovered = id)
		b.mouse_exited.connect(func() -> void: _hovered = "" if _hovered == id else _hovered)
		_ring.add_child(b)
		_buttons[id] = b
	_hub.position = -_hub.custom_minimum_size * 0.5
	_title.text = ""
	if n > 0:
		var cur: int = ToolKit.index_of(GameManager.defs, active)
		_title.text = tr(GameManager.defs.tools[cur].name_key)
	_ring.queue_redraw()


## Der Reifen des Rads: breiter Papierring mit Kontur und Speichen zur Nabe.
func _draw_ring() -> void:
	var ink: Color = MenuStyle.COLOR_INK
	var paper: Color = Color(MenuStyle.COLOR_PAPER, 0.82)
	var n: int = _buttons.size()
	for i: int in n:
		var a: float = -PI * 0.5 + TAU * float(i) / maxf(float(n), 1.0)
		var d: Vector2 = Vector2(cos(a), sin(a))
		_ring.draw_line(d * 120.0, d * (RADIUS - 40.0), ink, 8.0, true)
		_ring.draw_line(d * 120.0, d * (RADIUS - 40.0), MenuStyle.COLOR_SUN, 4.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 96, paper, 90.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS + 45.0, 0.0, TAU, 96, ink, 5.0, true)
	_ring.draw_arc(Vector2.ZERO, RADIUS - 45.0, 0.0, TAU, 96, ink, 5.0, true)


func _fill_texts() -> void:
	_hint.text = tr("TOOL_WHEEL_HINT") % key_label()

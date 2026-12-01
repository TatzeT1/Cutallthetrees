class_name ShopOverlay
extends Control
## Shop-Fenster am Ladentresen (M5.10 Teil B3): E am Tresen von „Holzhandel & Bedarf Gebr. Ast“
## (oder am Mobilen Verkaufsstand) öffnet das [ShopWindow] über der Welt. Die Welt ruht, die Maus
## ist frei; Esc, Tab, E oder „Schließen“ schließen. Das Fenster selbst kennt keinen Ort: Ob ein
## Kauf geht, entscheidet der Kern ([ShopAccess], Befehl `shop_buy`).

signal opened
signal closed

const MARGIN: float = 56.0
const COLOR_DIM: Color = Color(0.04, 0.06, 0.14, 0.62)

var window: ShopWindow = null
## Darf das Fenster aufgehen? (Hauptszene: nicht über Dialogen.)
var can_open: Callable = Callable()


func _init() -> void:
	name = "ShopOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = COLOR_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	window = ShopWindow.new()
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.offset_left = MARGIN
	window.offset_right = -MARGIN
	window.offset_top = MARGIN * 0.6
	window.offset_bottom = -MARGIN * 0.6
	window.closed.connect(close)
	add_child(window)


func _ready() -> void:
	theme = ToonTheme.theme()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	for action: String in ["toggle_menu", "toggle_tree", "interact"]:
		if InputMap.has_action(action) and event.is_action_pressed(action, false, true):
			close()
			get_viewport().set_input_as_handled()
			return


## Öffnen (nur im laufenden Spiel und wenn [member can_open] es erlaubt). true bei Erfolg.
func open() -> bool:
	if visible or not GameManager.is_running():
		return false
	if can_open.is_valid() and not can_open.call():
		return false
	visible = true
	window.refresh()
	opened.emit()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible

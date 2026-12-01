class_name ShopPreview
extends Control
## Drehbare 3D-Vorschau im Shop-Fenster (M5.10): ein [SubViewport] mit eigener Welt zeigt das
## Modell des gewählten Artikels ([ShopArt]); Maus-Ziehen dreht es, ohne Eingabe dreht es sich
## langsam von selbst. Artikel ohne Modell zeigen ihr Kachel-Symbol groß. Reine Ansicht: keine
## Spieldaten, kein Zustand außer der Drehung.

## Drehgeschwindigkeit je Pixel Mausweg (rad) und Eigendrehung (rad/s).
const DRAG_RAD_PER_PX: float = 0.012
const SPIN_RAD_PER_S: float = 0.45
## Nach dem Loslassen dreht sich das Modell erst nach dieser Pause weiter (s).
const SPIN_PAUSE_S: float = 1.5

## Eigendrehung (Screenshots und Tests schalten sie ab).
var auto_spin: bool = true
var yaw: float = deg_to_rad(ShopArt.VIEW_YAW_DEG)
var _id: String = ""
var _dragging: bool = false
var _pause_left: float = 0.0
var _container: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _pivot: Node3D
var _model: Node3D
var _icon: TextureRect
var _hint: Label


func _init() -> void:
	name = "ShopPreview"
	custom_minimum_size = Vector2(0, 200)
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	clip_contents = true
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	_container.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_camera.position = Vector3(0.0, 1.05, 4.0)
	_viewport.add_child(_camera)
	_camera.look_at_from_position(_camera.position, Vector3(0.0, -0.05, 0.0), Vector3.UP)
	ShopArt.add_lights(_viewport)
	_pivot = Node3D.new()
	_viewport.add_child(_pivot)
	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.visible = false
	add_child(_icon)
	_hint = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_left = 10.0
	_hint.offset_top = 4.0
	add_child(_hint)


## Zeigt den Artikel [param id] (Modell, sonst Symbol) und setzt die Drehung zurück.
func show_item(id: String) -> void:
	if id == _id and (_model != null or _icon.visible):
		return
	_id = id
	if _model != null:
		_pivot.remove_child(_model)
		_model.queue_free()
		_model = null
	yaw = deg_to_rad(ShopArt.view_yaw_deg(id))
	_model = ShopArt.make_model(id)
	if _model != null:
		_pivot.add_child(_model)
	_icon.texture = ShopArt.icon(id) if _model == null else null
	_icon.visible = _model == null and _icon.texture != null
	_container.visible = _model != null
	_hint.visible = _model != null
	_apply()


## Hinweistext oben links („Ziehen zum Drehen“), nur bei einem 3D-Modell sichtbar.
func set_hint(text: String) -> void:
	_hint.text = text


## Zeigt gerade ein 3D-Modell (kein Symbol-Ersatz)?
func shows_model() -> bool:
	return _model != null


func item_id() -> String:
	return _id


## Dreht das Modell um [param radians] (wie ein Ziehen mit der Maus).
func rotate_by(radians: float) -> void:
	yaw += radians
	_pause_left = SPIN_PAUSE_S
	_apply()


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
		_pause_left = SPIN_PAUSE_S
		accept_event()
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		rotate_by(motion.relative.x * DRAG_RAD_PER_PX)
		accept_event()


func _process(delta: float) -> void:
	if _model == null or not is_visible_in_tree():
		return
	if _pause_left > 0.0:
		_pause_left -= delta
	elif auto_spin and not _dragging:
		yaw += SPIN_RAD_PER_S * delta
		_apply()


func _apply() -> void:
	if _pivot != null:
		_pivot.rotation.y = yaw

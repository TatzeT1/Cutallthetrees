class_name FloatingNumbers
extends Control
## Schwebende Zahlen mit Icon über der Ego-Sicht (M2 Schritt 3): Eine Rückmeldung hängt an
## einer Weltposition, steigt auf und blendet aus. Keine Emojis, Icons als Texturen.

const LIFETIME: float = 1.3
const RISE_PX: float = 70.0
const MAX_ITEMS: int = 24
const FONT_SIZE: int = 22


class Item:
	extends RefCounted
	var node: HBoxContainer
	var world: Vector3
	var age: float = 0.0


var _items: Array[Item] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Neue Rückmeldung an [param world_pos] mit [param text] und [param icon].
func spawn(world_pos: Vector3, text: String, icon: Texture2D, color: Color) -> void:
	if _items.size() >= MAX_ITEMS:
		_items[0].node.queue_free()
		_items.remove_at(0)
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	if icon != null:
		var tex: TextureRect = TextureRect.new()
		tex.texture = icon
		tex.custom_minimum_size = Vector2(26, 26)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tex)
	var label: Label = Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	add_child(box)
	var item: Item = Item.new()
	item.node = box
	item.world = world_pos
	_items.append(item)
	_place(item, get_viewport().get_camera_3d())


## Anzahl laufender Rückmeldungen (Tests).
func active_count() -> int:
	return _items.size()


func _process(delta: float) -> void:
	if _items.is_empty():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var i: int = 0
	while i < _items.size():
		var item: Item = _items[i]
		item.age += delta
		if item.age >= LIFETIME:
			item.node.queue_free()
			_items.remove_at(i)
			continue
		_place(item, cam)
		i += 1


func _place(item: Item, cam: Camera3D) -> void:
	if cam == null or cam.is_position_behind(item.world):
		item.node.visible = false
		return
	var t: float = item.age / LIFETIME
	var screen: Vector2 = cam.unproject_position(item.world)
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen
	item.node.visible = true
	item.node.reset_size()
	item.node.position = local - item.node.size * 0.5 + Vector2(0.0, -RISE_PX * t)
	item.node.modulate.a = 1.0 - t * t

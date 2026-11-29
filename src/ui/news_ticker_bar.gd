class_name NewsTickerBar
extends Control
## News-Ticker (Plan 2.5) als Laufschrift am unteren Bildrand. Welche Meldung als Nächstes
## kommt, entscheidet [NewsTicker] im Core ([member GameSession.ticker]); hier wird nur
## gezeichnet und gescrollt. Läuft der Debug-/Screenshot-Stillstand
## ([member GameManager.frozen]), steht die Schrift und füllt die Leiste von links.

const BAR_HEIGHT: float = 28.0
## Laufgeschwindigkeit in Pixeln pro Sekunde.
const SPEED: float = 75.0
## Abstand zwischen zwei Meldungen.
const GAP: float = 80.0
const COLOR_BG: Color = Color(0.05, 0.07, 0.06, 0.88)
const COLOR_TAG: Color = Color(0.72, 0.2, 0.15, 1.0)
const COLOR_BULLET: Color = Color(0.86, 0.62, 0.32, 1.0)
const ICON_TICKER: Texture2D = preload("res://assets/icons/ticker.svg")

var _clip: Control
var _tag_label: Label
## Laufende Meldungen (je ein Container mit Punkt und Text) und ihre Keys.
var _items: Array[Control] = []
var _keys: PackedStringArray = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Panel = Panel.new()
	bg.name = "Background"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = COLOR_BG
	style.border_width_top = 2
	style.border_color = ShopStyle.COLOR_BORDER
	bg.add_theme_stylebox_override("panel", style)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var tag: PanelContainer = PanelContainer.new()
	tag.name = "Tag"
	var tag_style: StyleBoxFlat = ShopStyle.box(COLOR_TAG, Color(0, 0, 0, 0), 0)
	tag_style.content_margin_top = 2.0
	tag_style.content_margin_bottom = 2.0
	tag.add_theme_stylebox_override("panel", tag_style)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_row: HBoxContainer = HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 6)
	tag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon: TextureRect = TextureRect.new()
	icon.texture = ICON_TICKER
	icon.custom_minimum_size = Vector2(18, 18)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_row.add_child(icon)
	_tag_label = ShopStyle.label(14, Color(1, 0.96, 0.9, 1))
	_tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_row.add_child(_tag_label)
	tag.add_child(tag_row)
	row.add_child(tag)
	_clip = Control.new()
	_clip.name = "Clip"
	_clip.clip_contents = true
	_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_clip)


func _ready() -> void:
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -BAR_HEIGHT
	offset_bottom = 0.0
	_tag_label.text = tr("TICKER_LABEL")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_tag_label.text = tr("TICKER_LABEL")
		for i: int in _items.size():
			_set_item_text(_items[i], _keys[i])


func _process(delta: float) -> void:
	if not GameManager.is_running():
		return
	if GameManager.frozen:
		if _items.is_empty():
			fill_static()
		return
	advance(delta)


## Schiebt die Laufschrift um [param delta] Sekunden weiter; entfernt Meldungen, die links
## hinausgelaufen sind, und holt rechts neue nach.
func advance(delta: float) -> void:
	var dx: float = SPEED * maxf(delta, 0.0)
	var i: int = 0
	while i < _items.size():
		var item: Control = _items[i]
		item.position.x -= dx
		if item.position.x + item.size.x < 0.0:
			_remove_item(i)
		else:
			i += 1
	var width: float = _clip.size.x
	if width <= 0.0:
		return
	var guard: int = 0
	while _tail_x() < width and guard < 8:
		if not _spawn(maxf(_tail_x(), width)):
			break
		guard += 1


## Füllt die stehende Leiste von links mit Meldungen (Screenshots, Stillstand).
func fill_static() -> void:
	clear()
	var x: float = 12.0
	var guard: int = 0
	while x < _clip.size.x and guard < 8:
		if not _spawn(x):
			break
		x = _tail_x()
		guard += 1


## Entfernt alle laufenden Meldungen.
func clear() -> void:
	while not _items.is_empty():
		_remove_item(0)


## Keys der gerade sichtbaren Meldungen, von links nach rechts (Tests).
func visible_keys() -> PackedStringArray:
	return _keys


## Text einer sichtbaren Meldung (Tests).
func item_text(index: int) -> String:
	if index < 0 or index >= _items.size():
		return ""
	var l: Label = _items[index].get_child(1) as Label
	return l.text if l != null else ""


func _tail_x() -> float:
	if _items.is_empty():
		return -GAP
	var last: Control = _items[_items.size() - 1]
	return last.position.x + last.size.x + GAP


func _spawn(x: float) -> bool:
	var session: GameSession = GameManager.session
	if session == null:
		return false
	var key: String = session.ticker.next_key(session.tier())
	if key == "":
		return false
	var item: HBoxContainer = HBoxContainer.new()
	item.add_theme_constant_override("separation", 10)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bullet: ColorRect = ColorRect.new()
	bullet.color = COLOR_BULLET
	bullet.custom_minimum_size = Vector2(8, 8)
	bullet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bullet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(bullet)
	var label: Label = ShopStyle.label(15, ShopStyle.COLOR_TEXT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.add_child(label)
	_clip.add_child(item)
	_set_item_text(item, key)
	item.position = Vector2(x, 0.0)
	_items.append(item)
	_keys.append(key)
	return true


func _set_item_text(item: Control, key: String) -> void:
	var label: Label = item.get_child(1) as Label
	label.text = tr(key)
	var min_size: Vector2 = item.get_combined_minimum_size()
	item.size = Vector2(min_size.x, BAR_HEIGHT)


func _remove_item(index: int) -> void:
	var item: Control = _items[index]
	_items.remove_at(index)
	_keys.remove_at(index)
	_clip.remove_child(item)
	item.queue_free()

class_name AchievementToast
extends Control
## Erfolgs-Toast (Plan 2.4/2.6): Beim Erreichen eines Wahrzeichens erscheint oben in der Mitte
## für einige Sekunden eine Karte mit dem Erfolg und der gerodeten Fläche. Mehrere Erfolge
## kurz hintereinander werden nacheinander gezeigt; stauen sich mehr als [constant MAX_QUEUE]
## (Offline-Pause, Debug-Sprung, Finale), zeigt die Karte den neuesten und zählt den Rest.
## Die Zeit läuft über [method advance] (Stillstand im Screenshot-Werkzeug: bleibt stehen).

const SHOW_S: float = 4.5
const FADE_S: float = 0.35
const MAX_QUEUE: int = 3
const PANEL_WIDTH: float = 460.0
const TOP_OFFSET: float = 168.0
## Platz rechts für das Shop-Panel (Breite + Rand), damit die Karte es nicht verdeckt.
const RIGHT_RESERVED: float = 470.0
const ICON_ACHIEVEMENT: Texture2D = preload("res://assets/icons/achievement.svg")

var _panel: PanelContainer
var _caption: Label
var _title: Label
var _detail: Label
var _more: Label
var _queue: Array[Defs.LandmarkDef] = []
var _current: Defs.LandmarkDef = null
var _more_count: int = 0
var _age: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var style: StyleBoxFlat = ShopStyle.box(
		Color(0.08, 0.11, 0.08, 0.95), ShopStyle.COLOR_ACCENT, 10
	)
	style.set_border_width_all(2)
	style.content_margin_left = 14.0
	style.content_margin_right = 18.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = ICON_ACHIEVEMENT
	icon.custom_minimum_size = Vector2(52, 52)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	_caption = ShopStyle.label(13, ShopStyle.COLOR_MUTED)
	v.add_child(_caption)
	_title = ShopStyle.label(21, ShopStyle.COLOR_ACCENT)
	v.add_child(_title)
	_detail = ShopStyle.label(14, ShopStyle.COLOR_TEXT)
	v.add_child(_detail)
	_more = ShopStyle.label(13, ShopStyle.COLOR_GOOD)
	v.add_child(_more)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_place)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _current != null:
		_fill()


func _process(delta: float) -> void:
	if not GameManager.frozen:
		advance(delta)


## Reiht den Erfolg des Wahrzeichens [param landmark] ein.
func enqueue(landmark: Defs.LandmarkDef) -> void:
	if landmark == null or landmark.achievement_key == "":
		return
	_queue.append(landmark)
	if _current == null:
		_next()


## Lässt [param delta] Sekunden vergehen (Einblenden, Anzeigen, Ausblenden, nächster).
func advance(delta: float) -> void:
	if _current == null:
		return
	_age += maxf(delta, 0.0)
	if _age >= SHOW_S:
		_next()
		return
	var fade_in: float = clampf(_age / FADE_S, 0.0, 1.0)
	var fade_out: float = clampf((SHOW_S - _age) / FADE_S, 0.0, 1.0)
	_panel.modulate.a = minf(fade_in, fade_out)


## true, solange eine Karte sichtbar ist.
func is_showing() -> bool:
	return _current != null


## Wartende Erfolge (ohne den gezeigten).
func queued() -> int:
	return _queue.size()


## ID des gezeigten Wahrzeichens ("" = keins).
func current_id() -> String:
	return _current.id if _current != null else ""


## Texte der Karte, mit „ | “ verbunden (Tests).
func text() -> String:
	return " | ".join([_caption.text, _title.text, _detail.text, _more.text])


## Zeigt sofort voll deckend (Screenshots).
func show_now(landmark: Defs.LandmarkDef) -> void:
	_queue.clear()
	enqueue(landmark)
	_age = FADE_S
	_panel.modulate.a = 1.0


func _next() -> void:
	_more_count = 0
	if _queue.size() > MAX_QUEUE:
		# Stau: den neuesten zeigen, die übrigen nur zählen.
		_more_count = _queue.size() - 1
		_current = _queue[_queue.size() - 1]
		_queue.clear()
	elif _queue.is_empty():
		_current = null
		_panel.visible = false
		return
	else:
		_current = _queue.pop_front()
	_age = 0.0
	_panel.modulate.a = 0.0
	_panel.visible = true
	_fill()


func _fill() -> void:
	var fmt: NumberFormat = GameManager.number_format
	var defs: Defs = GameManager.defs
	_caption.text = tr("ACH_TOAST_TITLE")
	_title.text = tr(_current.achievement_key)
	var area: float = Reporting.area_km2(defs, _current.trees) if defs != null else 0.0
	var area_text: String = fmt.integer(roundf(area)) if area >= 100.0 else fmt.compact(area)
	_detail.text = tr("ACH_TOAST_DETAIL") % [tr(_current.name_key), area_text]
	_more.text = tr("ACH_TOAST_MORE") % fmt.integer(_more_count) if _more_count > 0 else ""
	_more.visible = _more_count > 0
	_place()


func _place() -> void:
	var w: float = maxf(_panel.get_combined_minimum_size().x, PANEL_WIDTH)
	_panel.size = Vector2(w, _panel.get_combined_minimum_size().y)
	var x: float = minf((size.x - w) * 0.5, size.x - RIGHT_RESERVED - w)
	_panel.position = Vector2(maxf(x, 10.0), TOP_OFFSET)

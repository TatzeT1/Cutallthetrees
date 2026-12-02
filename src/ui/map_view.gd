class_name MapView
extends Control
## Große Karte auf Taste M (M6 Teil 4, Konzept `docs/PLAN.md` Orientierung): Vollbild über der
## Welt, solange sie offen ist, ruht die Welt und die Maus ist frei. Gelände und Fluss, Konzession
## und Rodungsfront, Plantage, Werk mit Lager und Annahme, Händler und Laden, Wege der Abholer und
## Lkw, Spieler mit Blickrichtung ([MapCanvas]); links Legende, rechts die Auswahl der eigenen
## Markierungen ([MapPalette]), unten Hinweise, Maßstab und Zoom-Knöpfe. Markierungen setzt und
## löscht der Spieler nur über die Befehle `map_mark`/`map_unmark` (R2, `GameManager.submit`).
## Der Inhalt kommt als [MapModel.Snapshot] vom Aufrufer ([member provider]).
##
## Personal-Zuweisung (M6 Teil 3) bekommt hier nur eine Schnittstelle: [signal staff_rect_picked]
## und [member MapModel.Snapshot.staff_zones]; Bedienung folgt mit Teil 3.

signal toggled(open: bool)
@warning_ignore("unused_signal")
## Platzhalter für Teil 3: Rechteck (Welt-Meter, 2-m-Raster) für `staff_assign`/`staff_unassign`.
signal staff_rect_picked(rect: Rect2, assign: bool)

const ACTION_TOGGLE: String = "toggle_map"
const MARGIN: float = 14.0
const KEY_KINDS: Dictionary[int, int] = {
	KEY_1: 0,
	KEY_2: 1,
	KEY_3: 2,
	KEY_4: 3,
	KEY_5: 4,
}
## Fehlermeldungen der Befehle: Grund → Übersetzungs-Key.
const ERROR_KEYS: Dictionary[String, String] = {
	MapMarkers.FULL: "MAP_ERR_FULL",
	MapMarkers.TOO_CLOSE: "MAP_ERR_CLOSE",
	MapMarkers.OUTSIDE: "MAP_ERR_OUTSIDE",
	MapMarkers.UNKNOWN: "MAP_ERR_UNKNOWN",
}
const PAN_PX_S: float = 700.0

var is_open: bool = false
var can_open: Callable = Callable()
## Liefert den Inhalt der Karte ([MapModel.Snapshot]); setzt die Hauptszene.
var provider: Callable = Callable()
var canvas: MapCanvas
var palette: MapPalette
var legend: MapLegend

var _title: Label
var _sub: Label
var _cursor: Label
var _hint: Label
var _status: Label
var _status_left: float = 0.0
var _scale: MapScaleBar
var _zoom_in: Button
var _zoom_out: Button
var _center_btn: Button
var _loading: Label
var _textures_seen: bool = false


func _init() -> void:
	name = "MapView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	canvas = MapCanvas.new()
	add_child(canvas)
	canvas.place_requested.connect(_on_place)
	canvas.remove_requested.connect(_on_remove)
	canvas.hovered.connect(_on_hovered)
	canvas.view_changed.connect(_on_view_changed)
	_build_title()
	legend = MapLegend.new()
	legend.position = Vector2(MARGIN, 104.0)
	add_child(legend)
	_build_palette()
	_build_bottom()
	_loading = ToonTheme.world_label(26, ToonTheme.COLOR_PAPER, 700)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_loading)


func _ready() -> void:
	theme = ToonTheme.theme()
	set_process(false)
	GameManager.ticked.connect(_on_ticked)


func _exit_tree() -> void:
	MapTexture.wait_done()


func _build_title() -> void:
	var card: PanelContainer = PanelContainer.new()
	card.name = "TitleCard"
	card.position = Vector2(MARGIN, MARGIN)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	_title = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	v.add_child(_title)
	_sub = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	v.add_child(_sub)


func _build_palette() -> void:
	palette = MapPalette.new()
	palette.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	palette.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(palette)
	palette.kind_selected.connect(_on_kind_selected)


func _build_bottom() -> void:
	# Links unten: Maßstab und Koordinaten des Zeigers.
	var left: PanelContainer = PanelContainer.new()
	left.name = "ScaleCard"
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	left.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	left.add_theme_stylebox_override("panel", sb)
	add_child(left)
	var lv: VBoxContainer = VBoxContainer.new()
	lv.add_theme_constant_override("separation", 3)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)
	_scale = MapScaleBar.new()
	lv.add_child(_scale)
	_cursor = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 600)
	_cursor.custom_minimum_size = Vector2(250, 0)
	lv.add_child(_cursor)
	# Mitte unten: Hinweis und Rückmeldung.
	var mid: PanelContainer = PanelContainer.new()
	mid.name = "HintCard"
	mid.mouse_filter = Control.MOUSE_FILTER_STOP
	mid.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mid.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var mb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	mb.content_margin_top = 8.0
	mb.content_margin_bottom = 10.0
	mid.add_theme_stylebox_override("panel", mb)
	add_child(mid)
	var mv: VBoxContainer = VBoxContainer.new()
	mv.add_theme_constant_override("separation", 2)
	mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(mv)
	_hint = ToonTheme.label(15, ToonTheme.COLOR_INK, true, 600)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.custom_minimum_size = Vector2(470, 0)
	mv.add_child(_hint)
	_status = ToonTheme.label(15, ToonTheme.COLOR_BAD, true, 700)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.visible = false
	mv.add_child(_status)
	# Rechts unten: Zoom und „Auf Spieler“.
	var right: HBoxContainer = HBoxContainer.new()
	right.name = "ZoomRow"
	right.add_theme_constant_override("separation", 8)
	right.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(right)
	_zoom_out = ToonTheme.buy_button(46.0, ToonTheme.COLOR_PAPER_DARK)
	_zoom_out.name = "ZoomOut"
	_zoom_out.text = "−"
	_zoom_out.pressed.connect(_zoom_center.bind(1.0 / MapViewMath.ZOOM_STEP))
	right.add_child(_zoom_out)
	_zoom_in = ToonTheme.buy_button(46.0, ToonTheme.COLOR_PAPER_DARK)
	_zoom_in.name = "ZoomIn"
	_zoom_in.text = "+"
	_zoom_in.pressed.connect(_zoom_center.bind(MapViewMath.ZOOM_STEP))
	right.add_child(_zoom_in)
	_center_btn = ToonTheme.buy_button(120.0, ToonTheme.COLOR_SUN)
	_center_btn.name = "CenterButton"
	_center_btn.pressed.connect(center_on_player)
	right.add_child(_center_btn)


# --- Öffnen und Schließen ------------------------------------------------------------------


func _unhandled_key_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION_TOGGLE):
		return
	if event.is_action_pressed(ACTION_TOGGLE, false, true):
		if is_open or not can_open.is_valid() or can_open.call():
			set_open(not is_open)
			get_viewport().set_input_as_handled()
		return
	if not is_open:
		return
	if event.is_action_pressed("toggle_menu", false, true):
		set_open(false)
		get_viewport().set_input_as_handled()
		return
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if KEY_KINDS.has(k.physical_keycode):
		palette.select(MapMarkers.KINDS[KEY_KINDS[k.physical_keycode]])
	elif k.physical_keycode == KEY_0:
		palette.select("")
	elif k.physical_keycode == KEY_HOME or k.physical_keycode == KEY_C:
		center_on_player()
	elif k.physical_keycode in [KEY_EQUAL, KEY_KP_ADD]:
		_zoom_center(MapViewMath.ZOOM_STEP)
	elif k.physical_keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		_zoom_center(1.0 / MapViewMath.ZOOM_STEP)
	else:
		return
	get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	if open == is_open or (open and not GameManager.is_running()):
		return
	is_open = open
	visible = open
	set_process(open)
	if open:
		MapTexture.request()
		refresh()
		_fit_default()
		_cursor.text = tr("MAP_CURSOR_NONE")
	toggled.emit(open)


## Inhalt und Markierungen neu holen (beim Öffnen, bei jedem Takt, nach Befehlen).
func refresh() -> void:
	if not GameManager.is_running():
		return
	if provider.is_valid():
		canvas.snap = provider.call()
	canvas.markers = GameManager.session.state.progress.markers.all()
	canvas.map_half = MapTexture.map_half
	legend.refresh(canvas.snap)
	palette.refresh(canvas.markers.size())
	_fill_texts()
	canvas.queue_redraw()


## Ausgangsansicht: das ganze Konzessionsgebiet; liegt der Spieler außerhalb, auf ihn zentriert.
func _fit_default() -> void:
	var snap: MapModel.Snapshot = canvas.snap
	var rho: float = maxf(snap.conc_rho if snap != null else 0.0, 400.0)
	var at: Vector2 = Vector2.ZERO
	if snap != null and snap.player.length() > rho:
		at = snap.player
	var area: Vector2 = canvas.size if canvas.size.x > 10.0 else get_viewport_rect().size
	canvas.set_view(at, MapViewMath.fit_mpp(rho, area))


func center_on_player() -> void:
	if canvas.snap != null:
		canvas.set_view(canvas.snap.player, canvas.mpp)


func _zoom_center(factor: float) -> void:
	canvas.zoom(factor, canvas.size * 0.5)


func _process(delta: float) -> void:
	var dir: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		dir.y -= 1.0
	if dir != Vector2.ZERO:
		canvas.pan_by(dir.normalized() * PAN_PX_S * delta)
	if _status_left > 0.0:
		_status_left -= delta
		if _status_left <= 0.0:
			_status.visible = false
	_loading.visible = not MapTexture.is_ready()
	if MapTexture.poll() and not _textures_seen:
		_textures_seen = true
		canvas.queue_redraw()


func _on_ticked() -> void:
	if is_open:
		refresh()


# --- Wünsche der Zeichenfläche -------------------------------------------------------------


func _on_kind_selected(kind: String) -> void:
	canvas.selected_kind = kind
	canvas.mouse_default_cursor_shape = (
		Control.CURSOR_CROSS if kind != "" else Control.CURSOR_DRAG
	)
	_fill_texts()


func _on_place(world: Vector2) -> void:
	var r: CommandResult = GameManager.submit(
		GameCommand.map_mark(canvas.selected_kind, world.x, world.y)
	)
	_after(r)


func _on_remove(id: int) -> void:
	_after(GameManager.submit(GameCommand.map_unmark(id)))


func _after(r: CommandResult) -> void:
	if r.ok:
		_status.visible = false
	else:
		var key: String = ERROR_KEYS.get(r.reason, "MAP_ERR_UNKNOWN")
		_say(key)
	refresh()


func _say(key: String) -> void:
	_status.text = tr(key)
	_status.visible = true
	_status_left = 3.0


func _on_hovered(world: Vector2, what: String) -> void:
	var fmt: NumberFormat = GameManager.number_format
	var pos: String = tr("MAP_CURSOR") % [fmt.integer(world.x), fmt.integer(world.y)]
	_cursor.text = pos if what == "" else "%s  ·  %s" % [pos, what]


func _on_view_changed() -> void:
	_scale.set_mpp(canvas.mpp)


# --- Texte ---------------------------------------------------------------------------------


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_open:
		refresh()


func _fill_texts() -> void:
	var fmt: NumberFormat = GameManager.number_format
	_title.text = tr("MAP_TITLE")
	var snap: MapModel.Snapshot = canvas.snap
	if snap != null:
		_sub.text = tr("MAP_SUB") % [fmt.distance(snap.front_rho), fmt.distance(snap.conc_rho)]
	_hint.text = tr("MAP_HINT_PLACE") if canvas.selected_kind != "" else tr("MAP_HINT")
	_center_btn.text = tr("MAP_CENTER")
	_loading.text = tr("MAP_LOADING")
	_scale.set_mpp(canvas.mpp)


## Alle sichtbaren Texte, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = []
	for n: Node in find_children("*", "Label", true, false):
		var l: Label = n as Label
		if l.text != "" and l.is_visible_in_tree():
			parts.append(l.text)
	return " | ".join(parts)

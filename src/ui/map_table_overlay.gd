class_name MapTableOverlay
extends Control
## Kartentisch-Fenster der Basis (Paket B9, `docs/PLAN_BASIS.md` 4.5/4.7, Entscheidung 7.6): E am
## Kartentisch zeigt alle Welten als Karten. Offene Welten lassen sich als Reiseziel des
## Teleporters wählen und zeigen Konzession, Fortschritt und den Reset („Neue Konzession“, ab der
## Schwelle der Welt gerodet); gesperrte Einträge stehen als „in Vorbereitung“ da. Das Fenster
## liest nur ([MapTable]); das Ziel hält der Aufrufer ([signal destination_chosen]), den Reset
## führt Paket B12 aus ([signal reset_requested]). Die Welt ruht, die Maus ist frei; Esc, Tab, E
## oder „Schließen“ schließen.

signal opened
signal closed
## Eine offene Welt wurde als Reiseziel gewählt.
signal destination_chosen(world_id: String)
## „Neue Konzession“ wurde gedrückt (Paket B12 setzt das um).
signal reset_requested(world_id: String)

const PANEL_WIDTH: float = 780.0
const COLOR_DIM: Color = Color(0.04, 0.06, 0.14, 0.62)

## Darf das Fenster aufgehen? (Hauptszene: nicht über Dialogen.)
var can_open: Callable = Callable()
## Gewähltes Reiseziel ("" = aktive Welt); der Aufrufer pflegt es.
var destination: String = ""

var _list: VBoxContainer
var _title: Label
var _intro: Label
var _close: Button


func _init() -> void:
	name = "MapTableOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = COLOR_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: Control = Control.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 22))
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	WindowFit.bind(self, panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	_title = ToonTheme.label(28, ToonTheme.COLOR_ACCENT, true, 700)
	v.add_child(_title)
	_intro = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true)
	v.add_child(_intro)
	_list = VBoxContainer.new()
	_list.name = "Worlds"
	_list.add_theme_constant_override("separation", 10)
	v.add_child(_list)
	_close = ToonTheme.buy_button(220.0, ToonTheme.COLOR_ROW)
	_close.name = "CloseButton"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	v.add_child(_close)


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
	refresh()
	visible = true
	opened.emit()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## Karten neu aufbauen (Stand aus dem Kern).
func refresh() -> void:
	_title.text = tr("TABLE_TITLE")
	_intro.text = tr("TABLE_INTRO")
	_close.text = tr("TABLE_CLOSE")
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	for r: MapTable.Row in MapTable.rows(s.defs, s.state, destination):
		_list.add_child(_card(r))
	var tube: Control = MapTableTube.build(s, refresh)
	if tube != null:
		_list.add_child(tube)


## Ein Eintrag je Welt.
func _card(r: MapTable.Row) -> Control:
	var open_world: bool = r.status == MapTable.STATUS_OPEN
	var bg: Color = ToonTheme.COLOR_ROW
	if r.selected:
		bg = ToonTheme.COLOR_ROW_CHOSEN
	elif not open_world:
		bg = ToonTheme.COLOR_ROW_LOCKED
	var card: PanelContainer = PanelContainer.new()
	card.name = "World_" + r.id
	card.add_theme_stylebox_override("panel", ToonTheme.box(bg, ToonTheme.COLOR_INK, 14, 3))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var name_color: Color = ToonTheme.COLOR_TEXT if open_world else ToonTheme.COLOR_LOCKED
	var head: Label = ToonTheme.label(22, name_color, true, 700)
	head.name = "Name"
	head.text = tr(r.name_key)
	info.add_child(head)
	var status: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	status.name = "Status"
	status.text = _status_text(r)
	info.add_child(status)
	if open_world:
		info.add_child(_progress(r))
	var side: VBoxContainer = VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(side)
	if open_world:
		side.add_child(_select_button(r))
		side.add_child(_reset_button(r))
	return card


func _status_text(r: MapTable.Row) -> String:
	match r.status:
		MapTable.STATUS_OPEN:
			return (
				"%s · %s · %s"
				% [
					tr("TABLE_STATUS_OPEN"),
					tr("TABLE_RUN") % r.run,
					tr("TABLE_PRICE") % _num(r.price_mult),
				]
			)
		MapTable.STATUS_LOCKED:
			return tr("TABLE_STATUS_LOCKED")
	return "%s · %s" % [tr("TABLE_STATUS_SOON"), tr("TABLE_SOON_NOTE")]


func _progress(r: MapTable.Row) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var bar: ProgressBar = ProgressBar.new()
	bar.name = "Progress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = r.share
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	box.add_child(bar)
	var text: Label = ToonTheme.label(14, ToonTheme.COLOR_TEXT, true)
	text.name = "ProgressText"
	text.text = tr("TABLE_PROGRESS") % _pct(r.share)
	box.add_child(text)
	return box


func _select_button(r: MapTable.Row) -> Button:
	var b: Button = ToonTheme.buy_button(240.0, ToonTheme.COLOR_LEAF)
	b.name = "SelectButton"
	b.text = tr("TABLE_SELECTED") if r.selected else tr("TABLE_SELECT")
	b.disabled = r.selected
	var id: String = r.id
	b.pressed.connect(func() -> void: _choose(id))
	return b


func _reset_button(r: MapTable.Row) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var b: Button = ToonTheme.buy_button(240.0, ToonTheme.COLOR_CORAL)
	b.name = "ResetButton"
	b.text = tr("TABLE_RESET")
	b.disabled = not r.can_reset
	ToonTheme.wrap_button(b)
	b.custom_minimum_size.x = 240.0
	var id: String = r.id
	b.pressed.connect(func() -> void: reset_requested.emit(id))
	box.add_child(b)
	var note: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true)
	note.name = "ResetNote"
	note.custom_minimum_size = Vector2(240, 0)
	note.text = (
		tr("TABLE_RESET_READY")
		if r.can_reset
		else tr("TABLE_RESET_BELOW") % _pct(r.reset_min_share)
	)
	box.add_child(note)
	return box


func _choose(id: String) -> void:
	destination = id
	destination_chosen.emit(id)
	refresh()


func _pct(share: float) -> String:
	return "%d" % roundi(share * 100.0)


func _num(v: float) -> String:
	return str(snappedf(v, 0.1))

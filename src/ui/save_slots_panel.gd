class_name SaveSlotsPanel
extends Control
## Spielstände im Menü (Konzept Freie Welt 0c.6): drei Plätze mit Name, Zeit und Fortschritt,
## je Laden / Hier sichern / Löschen, dazu „Neues Spiel“. Löschen und Neues Spiel brauchen einen
## zweiten Klick („Wirklich?“). Das Panel führt selbst nichts aus, sondern meldet Wünsche per
## Signal; die Hauptszene ruft den GameManager und danach [method refresh].

signal closed
signal load_requested(slot: int)
signal save_requested(slot: int)
signal delete_requested(slot: int)
signal new_game_requested

const PANEL_WIDTH: float = 760.0

var _title: Label
var _rows: Array[Dictionary] = []
var _new_button: Button
var _back_button: Button
var _infos: Array[SaveSlots.SlotInfo] = []
var _active: int = 1
## Knopf, der auf den zweiten Klick wartet (oder null).
var _armed: Button = null


func _init() -> void:
	name = "SaveSlotsPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_box())
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	_title = MenuStyle.label(38, MenuStyle.COLOR_INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	for i: int in SaveSlots.SLOT_COUNT:
		v.add_child(_make_row(i + 1))
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	v.add_child(buttons)
	_new_button = MenuStyle.button(250.0, MenuStyle.COLOR_CORAL, 20)
	_new_button.name = "NewGameButton"
	_new_button.pressed.connect(_on_new_game)
	buttons.add_child(_new_button)
	_back_button = MenuStyle.button(220.0, MenuStyle.COLOR_SUN, 20)
	_back_button.name = "BackButton"
	_back_button.pressed.connect(close)
	buttons.add_child(_back_button)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _make_row(slot: int) -> Control:
	var box: PanelContainer = PanelContainer.new()
	box.name = "Slot%d" % slot
	box.add_theme_stylebox_override("panel", MenuStyle.panel_box(MenuStyle.COLOR_PAPER_DARK, 18))
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(texts)
	var title: Label = MenuStyle.label(22, MenuStyle.COLOR_INK, 700)
	texts.add_child(title)
	var detail: Label = MenuStyle.label(16, MenuStyle.COLOR_MUTED, 500)
	texts.add_child(detail)
	var load_b: Button = MenuStyle.button(110.0, MenuStyle.COLOR_LEAF, 18)
	load_b.name = "Load"
	load_b.pressed.connect(func() -> void: load_requested.emit(slot))
	h.add_child(load_b)
	var save_b: Button = MenuStyle.button(110.0, MenuStyle.COLOR_TEAL, 18)
	save_b.name = "Save"
	save_b.pressed.connect(func() -> void: save_requested.emit(slot))
	h.add_child(save_b)
	var del_b: Button = MenuStyle.button(110.0, MenuStyle.COLOR_CORAL, 18)
	del_b.name = "Delete"
	del_b.pressed.connect(_on_delete.bind(slot, del_b))
	h.add_child(del_b)
	_rows.append({"title": title, "detail": detail, "load": load_b, "save": save_b, "del": del_b})
	return box


func open() -> void:
	_armed = null
	visible = true
	_fill_texts()


func close() -> void:
	if not visible:
		return
	visible = false
	_armed = null
	closed.emit()


## Neue Daten der Plätze (Hauptszene nach jedem Wunsch).
func refresh(infos: Array[SaveSlots.SlotInfo], active: int) -> void:
	_infos = infos
	_active = active
	_armed = null
	if is_node_ready():
		_fill_texts()


func _on_delete(slot: int, b: Button) -> void:
	if _armed != b:
		_arm(b)
		return
	_armed = null
	delete_requested.emit(slot)


func _on_new_game() -> void:
	if _armed != _new_button:
		_arm(_new_button)
		return
	_armed = null
	new_game_requested.emit()


func _arm(b: Button) -> void:
	_armed = null
	_fill_texts()
	_armed = b
	b.text = tr("SLOT_CONFIRM")


## Löschen bzw. Neues Spiel wartet auf den zweiten Klick (Tests).
func is_armed() -> bool:
	return _armed != null


func _fill_texts() -> void:
	_title.text = tr("SLOT_TITLE")
	_new_button.text = tr("SLOT_NEW_GAME")
	_back_button.text = tr("SLOT_BACK")
	var fmt: NumberFormat = GameManager.number_format
	for i: int in _rows.size():
		var row: Dictionary = _rows[i]
		var slot: int = i + 1
		var info: SaveSlots.SlotInfo = _infos[i] if i < _infos.size() else null
		var used: bool = info != null and info.used
		var title: String = tr("SLOT_NAME") % slot
		if slot == _active:
			title += "  " + tr("SLOT_ACTIVE")
		(row["title"] as Label).text = title
		(row["detail"] as Label).text = _detail(info, fmt)
		var load_b: Button = row["load"]
		load_b.text = tr("SLOT_LOAD") if used or slot == _active else tr("SLOT_START")
		load_b.disabled = slot == _active
		(row["save"] as Button).text = tr("SLOT_SAVE")
		(row["save"] as Button).disabled = slot == _active
		var del_b: Button = row["del"]
		del_b.text = tr("SLOT_DELETE")
		del_b.disabled = not used and (info == null or not info.corrupt)


func _detail(info: SaveSlots.SlotInfo, fmt: NumberFormat) -> String:
	if info == null or (not info.used and not info.corrupt):
		return tr("SLOT_EMPTY")
	if info.corrupt:
		return tr("SLOT_CORRUPT")
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(int(info.saved_unix) + bias * 60)
	var when: String = (
		tr("SLOT_DATE")
		% [
			dt.get("day", 1),
			dt.get("month", 1),
			dt.get("year", 2026),
			dt.get("hour", 0),
			dt.get("minute", 0)
		]
	)
	return tr("SLOT_DETAIL") % [when, fmt.compact(info.felled), fmt.duration(info.play_time_s)]

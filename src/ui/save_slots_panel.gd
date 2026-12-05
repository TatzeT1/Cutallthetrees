class_name SaveSlotsPanel
extends Control
## Spielstand-Plätze im Hauptmenü (Konzept Freie Welt 0c.6, seit M5.6b im [TitleScreen]): drei
## Plätze mit Name, Datum, Spielzeit und Fortschritt (gefällte Bäume, Ausbaustufe, Werkzeug,
## logarithmische Leiste). Zwei Ansichten:
## - [constant Mode.NEW] „Neues Spiel“: je Platz „Hier beginnen“; ein belegter Platz warnt vor
##   dem Überschreiben und braucht einen zweiten Klick.
## - [constant Mode.LOAD] „Spiel laden“: je Platz „Laden“ (nur belegte) und „Löschen“ (zweiter
##   Klick).
## Das Panel führt selbst nichts aus, sondern meldet Wünsche per Signal; das Hauptmenü ruft den
## GameManager bzw. [SaveSlots] und danach [method refresh].

signal closed
## Neues Spiel auf Platz [param slot] (Überschreiben ist bereits bestätigt).
signal new_game_requested(slot: int)
signal load_requested(slot: int)
signal delete_requested(slot: int)

enum Mode { NEW, LOAD }

const PANEL_WIDTH: float = 800.0
const COLOR_WARN: Color = Color(0.8, 0.22, 0.16)

var mode: Mode = Mode.LOAD

var _title: Label
var _subtitle: Label
var _rows: Array[Dictionary] = []
var _back_button: Button
var _infos: Array[SaveSlots.SlotInfo] = []
## Knopf, der auf den zweiten Klick wartet (oder null), und sein Platz.
var _armed: Button = null
var _armed_slot: int = 0


func _init() -> void:
	name = "SaveSlotsPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = MenuStyle.COLOR_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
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
	_subtitle = MenuStyle.label(17, MenuStyle.COLOR_MUTED, 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_subtitle)
	for i: int in SaveSlots.SLOT_COUNT:
		v.add_child(_make_row(i + 1))
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(buttons)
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
	h.add_theme_constant_override("separation", 14)
	box.add_child(h)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	h.add_child(texts)
	var title: Label = MenuStyle.label(22, MenuStyle.COLOR_INK, 700)
	texts.add_child(title)
	var detail: Label = MenuStyle.label(16, MenuStyle.COLOR_MUTED, 500)
	texts.add_child(detail)
	var progress: Label = MenuStyle.label(16, MenuStyle.COLOR_INK, 600)
	texts.add_child(progress)
	var bar: ProgressBar = _make_bar()
	texts.add_child(bar)
	var buttons: VBoxContainer = VBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	h.add_child(buttons)
	var main_b: Button = MenuStyle.button(220.0, MenuStyle.COLOR_LEAF, 18)
	main_b.name = "Main"
	main_b.pressed.connect(_on_main.bind(slot, main_b))
	buttons.add_child(main_b)
	var del_b: Button = MenuStyle.button(220.0, MenuStyle.COLOR_CORAL, 16)
	del_b.name = "Delete"
	del_b.custom_minimum_size.y = 40.0
	del_b.pressed.connect(_on_delete.bind(slot, del_b))
	buttons.add_child(del_b)
	_rows.append(
		{
			"box": box,
			"title": title,
			"detail": detail,
			"progress": progress,
			"bar": bar,
			"main": main_b,
			"del": del_b
		}
	)
	return box


## Schlanke Fortschrittsleiste im Cartoon-Stil (Kontur, Füllung in Blattgrün).
func _make_bar() -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 16)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = MenuStyle.COLOR_PAPER
	bg.set_corner_radius_all(8)
	bg.set_border_width_all(3)
	bg.border_color = MenuStyle.COLOR_INK
	var fill: StyleBoxFlat = bg.duplicate() as StyleBoxFlat
	fill.bg_color = MenuStyle.COLOR_CORAL
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


## Öffnet die Ansicht [param p_mode] (Daten kommen über [method refresh]).
func open(p_mode: Mode = mode) -> void:
	mode = p_mode
	_armed = null
	_armed_slot = 0
	visible = true
	_fill_texts()


func close() -> void:
	if not visible:
		return
	visible = false
	_armed = null
	_armed_slot = 0
	closed.emit()


## Neue Daten der Plätze (Hauptmenü nach jedem Wunsch).
func refresh(infos: Array[SaveSlots.SlotInfo]) -> void:
	_infos = infos
	_armed = null
	_armed_slot = 0
	if is_node_ready():
		_fill_texts()


## Info zu Platz [param slot] (oder null).
func info(slot: int) -> SaveSlots.SlotInfo:
	var i: int = slot - 1
	return _infos[i] if i >= 0 and i < _infos.size() else null


## Knopf „Hier beginnen“/„Laden“ bzw. „Löschen“ des Platzes (Tests, Smoke-Test).
func main_button(slot: int) -> Button:
	return _rows[slot - 1]["main"] if SaveSlots.is_valid(slot) else null


func delete_button(slot: int) -> Button:
	return _rows[slot - 1]["del"] if SaveSlots.is_valid(slot) else null


## Text der Detailzeile eines Platzes (Tests, Smoke-Test).
func detail_text(slot: int) -> String:
	return (_rows[slot - 1]["detail"] as Label).text if SaveSlots.is_valid(slot) else ""


## Ein Knopf wartet auf den zweiten Klick (Überschreiben bzw. Löschen).
func is_armed() -> bool:
	return _armed != null


## Platz, der auf die Bestätigung wartet (0 = keiner).
func armed_slot() -> int:
	return _armed_slot


func _used(slot: int) -> bool:
	var i: SaveSlots.SlotInfo = info(slot)
	return i != null and i.used


func _on_main(slot: int, b: Button) -> void:
	if mode == Mode.LOAD:
		if _used(slot):
			load_requested.emit(slot)
		return
	var occupied: bool = _used(slot) or (info(slot) != null and info(slot).corrupt)
	if occupied and _armed != b:
		_arm(b, slot)
		return
	_armed = null
	_armed_slot = 0
	new_game_requested.emit(slot)


func _on_delete(slot: int, b: Button) -> void:
	if _armed != b:
		_arm(b, slot)
		return
	_armed = null
	_armed_slot = 0
	delete_requested.emit(slot)


func _arm(b: Button, slot: int) -> void:
	_armed = null
	_armed_slot = 0
	_fill_texts()
	_armed = b
	_armed_slot = slot
	MenuStyle.style_button(b, MenuStyle.COLOR_CORAL)
	var row: Dictionary = _rows[slot - 1]
	var detail: Label = row["detail"]
	detail.add_theme_color_override("font_color", COLOR_WARN)
	if mode == Mode.NEW:
		b.text = tr("SLOT_OVERWRITE_CONFIRM")
		detail.text = tr("SLOT_OVERWRITE_WARN")
	else:
		b.text = tr("SLOT_CONFIRM")
		detail.text = tr("SLOT_DELETE_WARN")


func _fill_texts() -> void:
	var new_mode: bool = mode == Mode.NEW
	_title.text = tr("SLOT_TITLE_NEW") if new_mode else tr("SLOT_TITLE")
	_subtitle.text = tr("SLOT_SUBTITLE_NEW") if new_mode else tr("SLOT_SUBTITLE_LOAD")
	_back_button.text = tr("SLOT_BACK")
	var fmt: NumberFormat = GameManager.number_format
	for i: int in _rows.size():
		var row: Dictionary = _rows[i]
		var slot: int = i + 1
		var slot_info: SaveSlots.SlotInfo = info(slot)
		var used: bool = slot_info != null and slot_info.used
		var corrupt: bool = slot_info != null and slot_info.corrupt
		var title: String = tr("SLOT_NAME") % slot
		if used and slot_info.finished:
			title += "  " + tr("SLOT_FINISHED")
		(row["title"] as Label).text = title
		var detail: Label = row["detail"]
		detail.remove_theme_color_override("font_color")
		detail.add_theme_color_override("font_color", MenuStyle.COLOR_MUTED)
		detail.text = _detail(slot_info)
		var progress: Label = row["progress"]
		progress.visible = used
		progress.text = _progress(slot_info, fmt) if used else ""
		var bar: ProgressBar = row["bar"]
		bar.visible = used
		bar.value = slot_info.progress_log if used else 0.0
		var main_b: Button = row["main"]
		if new_mode:
			main_b.text = tr("SLOT_START")
			main_b.disabled = false
			MenuStyle.style_button(main_b, MenuStyle.COLOR_SUN if used else MenuStyle.COLOR_LEAF)
		else:
			main_b.text = tr("SLOT_LOAD")
			main_b.disabled = not used
			MenuStyle.style_button(main_b, MenuStyle.COLOR_LEAF)
		var del_b: Button = row["del"]
		del_b.text = tr("SLOT_DELETE")
		del_b.visible = not new_mode
		del_b.disabled = not used and not corrupt


func _detail(slot_info: SaveSlots.SlotInfo) -> String:
	if slot_info == null or (not slot_info.used and not slot_info.corrupt):
		return tr("SLOT_EMPTY")
	if slot_info.too_old:
		return tr("SLOT_TOO_OLD")
	if slot_info.corrupt:
		return tr("SLOT_CORRUPT")
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(
		int(slot_info.saved_unix) + bias * 60
	)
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
	return tr("SLOT_DETAIL") % [when, GameManager.number_format.duration(slot_info.play_time_s)]


## Fortschrittszeile: gefällte Bäume, Ausbaustufe und Werkzeug.
func _progress(slot_info: SaveSlots.SlotInfo, fmt: NumberFormat) -> String:
	var tool_key: String = ""
	var defs: Defs = GameManager.defs
	if defs != null and slot_info.tool_level >= 0 and slot_info.tool_level < defs.tools.size():
		tool_key = defs.tools[slot_info.tool_level].name_key
	var tool_name: String = tr(tool_key) if tool_key != "" else "-"
	if slot_info.tier <= 0:
		return tr("SLOT_PROGRESS_HAND") % [fmt.compact(slot_info.felled), tool_name]
	return tr("SLOT_PROGRESS") % [fmt.compact(slot_info.felled), slot_info.tier, tool_name]

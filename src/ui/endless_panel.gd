class_name EndlessPanel
extends Control
## Endlos-Bilanz (nach „Weiterwirtschaften“, FORTSCHRITT 7.6): Stand der Fortführung (Zähler,
## Vielfaches des Ziels, Titel), das Endlos-Upgrade „Wachstumsrunde“ (Kosten, Wirkung, Kauf),
## Rekorde und Erfolge. Taste L (Aktion „toggle_endless“) öffnet und schließt; offen ist die
## Maus frei, die Welt ruht. Rechnung aus [Endless], Kauf über [GameCommand.endless_upgrade].

signal toggled(open: bool)

const ACTION_TOGGLE: String = "toggle_endless"
const WIDTH: float = 780.0
const STATUS_KEYS: Dictionary[String, String] = {
	"count": "ENDLESS_ROW_COUNT",
	"mult": "ENDLESS_ROW_MULT",
	"title": "ENDLESS_ROW_TITLE",
	"next": "ENDLESS_ROW_NEXT",
}
const RECORD_KEYS: Dictionary[String, String] = {
	"peak": "ENDLESS_REC_PEAK",
	"harvest": "ENDLESS_REC_HARVEST",
	"time": "ENDLESS_REC_TIME",
}

var is_open: bool = false
var can_open: Callable = Callable()

var _title: Label
var _status: GridContainer
var _status_values: Dictionary[String, Label] = {}
var _up_name: Label
var _up_desc: Label
var _up_now: Label
var _up_after: Label
var _up_cost: Label
var _up_button: Button
var _rec_head: Label
var _rec: GridContainer
var _rec_values: Dictionary[String, Label] = {}
var _ach_head: Label
var _ach_grid: GridContainer
var _ach_rows: Dictionary[String, Dictionary] = {}
var _hint: Label
var _status_head: Label
var _up_head: Label


func _init() -> void:
	name = "EndlessPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = ToonTheme.COLOR_INK * Color(1, 1, 1, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.name = "Card"
	card.custom_minimum_size = Vector2(WIDTH, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = ToonTheme.card()
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	_title = ToonTheme.label(30, ToonTheme.COLOR_INK, false, 700)
	v.add_child(_title)
	_status_head = _section(v)
	_status = _grid(v)
	for id: String in ["count", "mult", "title", "next"]:
		_status_values[id] = _row(_status, id)
	_up_head = _section(v)
	v.add_child(_build_upgrade())
	_rec_head = _section(v)
	_rec = _grid(v)
	for id: String in ["peak", "harvest", "time"]:
		_rec_values[id] = _row(_rec, id)
	_ach_head = _section(v)
	_ach_grid = GridContainer.new()
	_ach_grid.columns = 2
	_ach_grid.add_theme_constant_override("h_separation", 10)
	_ach_grid.add_theme_constant_override("v_separation", 6)
	_ach_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_ach_grid)
	_hint = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)


func _ready() -> void:
	theme = ToonTheme.theme()
	GameManager.ticked.connect(_on_ticked)


func _on_ticked() -> void:
	if is_open:
		refresh()


func _section(parent: Control) -> Label:
	var l: Label = ToonTheme.label(19, ToonTheme.COLOR_ACCENT, false, 700)
	parent.add_child(l)
	return l


func _grid(parent: Control) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 3)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(g)
	return g


## Zeile „Beschriftung · Wert“ im Raster; die Beschriftung setzt [method refresh].
func _row(grid: GridContainer, id: String) -> Label:
	var cap: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED)
	cap.name = "Cap_" + id
	cap.custom_minimum_size = Vector2(250, 0)
	grid.add_child(cap)
	var val: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, true, 700)
	val.name = id
	grid.add_child(val)
	return val


func _build_upgrade() -> Control:
	var box: PanelContainer = PanelContainer.new()
	box.name = "UpgradeCard"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_INK, 12, 3)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	box.add_theme_stylebox_override("panel", sb)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(h)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override("separation", 1)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	_up_name = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	left.add_child(_up_name)
	_up_desc = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	left.add_child(_up_desc)
	_up_now = ToonTheme.label(16, ToonTheme.COLOR_INK, true)
	left.add_child(_up_now)
	_up_after = ToonTheme.label(16, ToonTheme.COLOR_GOOD, true, 700)
	left.add_child(_up_after)
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.custom_minimum_size = Vector2(190, 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)
	_up_cost = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	_up_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_up_cost)
	_up_button = ToonTheme.buy_button(190.0)
	_up_button.name = "UpgradeButton"
	_up_button.pressed.connect(_on_buy_pressed)
	right.add_child(_up_button)
	return box


func _on_buy_pressed() -> void:
	if GameManager.is_running() and GameManager.submit(GameCommand.endless_upgrade()).ok:
		refresh()


## Karte eines Erfolgs (Name, Beschreibung, Stand); Labels merkt sich [member _ach_rows].
func _build_ach_row(a: DefsEndless.AchievementDef) -> void:
	var box: PanelContainer = PanelContainer.new()
	box.name = "Ach_" + a.id
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var nm: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(nm)
	var st: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 700)
	head.add_child(st)
	var desc: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true)
	desc.custom_minimum_size = Vector2(150, 0)
	v.add_child(desc)
	_ach_grid.add_child(box)
	_ach_rows[a.id] = {"box": box, "name": nm, "state": st, "desc": desc}


func _unhandled_key_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION_TOGGLE):
		return
	if event.is_action_pressed(ACTION_TOGGLE, false, true):
		if is_open or not can_open.is_valid() or can_open.call():
			set_open(not is_open)
			get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("toggle_menu", false, true):
		set_open(false)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		set_open(false)
		accept_event()


## true, wenn das Panel im aktuellen Spiel öffnen darf (nur im Endlos-Modus).
static func available() -> bool:
	return GameManager.is_running() and GameManager.session.state.progress.endless


func set_open(open: bool) -> void:
	if open == is_open or (open and not available()):
		return
	is_open = open
	visible = open
	if open:
		refresh()
	toggled.emit(open)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_open:
		refresh()


## Knopf-Text und Zustand des Upgrades (Tests).
func upgrade_button() -> Button:
	return _up_button


## Alle Texte des Panels, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = []
	for n: Node in find_children("*", "Label", true, false):
		var l: Label = n as Label
		if l.text != "":
			parts.append(l.text)
	return " | ".join(parts)


## Alle Zahlen und Texte aus dem aktuellen Zustand.
func refresh() -> void:
	_title.text = tr("ENDLESS_PANEL_TITLE")
	_status_head.text = tr("ENDLESS_STATUS_HEAD")
	_up_head.text = tr("ENDLESS_UPGRADE_HEAD")
	_rec_head.text = tr("ENDLESS_REC_HEAD")
	_hint.text = tr("ENDLESS_PANEL_HINT")
	if not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	var defs: Defs = session.defs
	var st: GameState = session.state
	var fmt: NumberFormat = GameManager.number_format
	_refresh_status(defs, st, fmt)
	_refresh_upgrade(defs, st, fmt)
	_refresh_records(defs, st, fmt)
	_refresh_achievements(defs, st, fmt)


func _caption(grid: GridContainer, id: String, key: String) -> void:
	(grid.get_node("Cap_" + id) as Label).text = tr(key)


func _refresh_status(defs: Defs, st: GameState, fmt: NumberFormat) -> void:
	for id: String in _status_values:
		_caption(_status, id, STATUS_KEYS[id])
	_status_values["count"].text = fmt.number(st.felled)
	var m: float = Endless.multiple(defs, st)
	_status_values["mult"].text = tr("ENDLESS_MULT_VALUE") % fmt.number(snappedf(m, 0.01))
	var tk: String = Endless.title_key(defs, st)
	_status_values["title"].text = tr(tk) if tk != "" else tr("ENDLESS_TITLE_NONE")
	var ni: int = Endless.next_title_index(defs, st)
	if ni < 0:
		_status_values["next"].text = tr("ENDLESS_NEXT_NONE")
	else:
		var t: DefsEndless.TitleDef = defs.progress.endless.titles[ni]
		_status_values["next"].text = (
			tr("ENDLESS_NEXT_VALUE") % [tr(t.name_key), fmt.number(t.mult)]
		)


func _refresh_upgrade(defs: Defs, st: GameState, fmt: NumberFormat) -> void:
	var x: DefsEndless.EndlessDef = defs.progress.endless
	var level: int = st.progress.endless_level
	_up_name.text = tr("ENDLESS_UPGRADE_NAME") % str(level + 1)
	_up_desc.text = (
		tr("ENDLESS_UPGRADE_DESC") % ("%d %%" % roundi((x.yield_per_level - 1.0) * 100.0))
	)
	_up_now.text = (
		tr("ENDLESS_UPGRADE_NOW")
		% [str(level), fmt.number(snappedf(Endless.yield_mult(defs, st), 0.01))]
	)
	_up_after.text = (
		tr("ENDLESS_UPGRADE_AFTER") % fmt.number(snappedf(Endless.next_yield_mult(defs, st), 0.01))
	)
	_up_cost.text = tr("ENDLESS_UPGRADE_COST") % fmt.money(Endless.upgrade_cost(defs, st))
	var ok: bool = Endless.can_buy_upgrade(defs, st)
	_up_button.disabled = not ok
	_up_button.text = tr("ENDLESS_UPGRADE_BUY") if ok else tr("ENDLESS_UPGRADE_SAVE")


func _refresh_records(_defs: Defs, st: GameState, fmt: NumberFormat) -> void:
	for id: String in _rec_values:
		_caption(_rec, id, RECORD_KEYS[id])
	_rec_values["peak"].text = tr("HUD_PER_SECOND") % fmt.number(st.progress.peak_rate)
	_rec_values["harvest"].text = fmt.integer(float(st.progress.plantation.harvested))
	_rec_values["time"].text = fmt.duration(st.play_time_s - st.progress.endless_since_s)


func _refresh_achievements(defs: Defs, st: GameState, fmt: NumberFormat) -> void:
	var list: Array[DefsEndless.AchievementDef] = defs.progress.endless.achievements
	if _ach_rows.is_empty():
		for a: DefsEndless.AchievementDef in list:
			_build_ach_row(a)
	var done: int = 0
	for a: DefsEndless.AchievementDef in list:
		var row: Dictionary = _ach_rows[a.id]
		var got: bool = Endless.achieved(st, a)
		done += 1 if got else 0
		(row["name"] as Label).text = tr(a.name_key)
		(row["desc"] as Label).text = tr(a.desc_key)
		var badge: Label = row["state"] as Label
		badge.text = _ach_state(defs, st, a, fmt, got)
		badge.add_theme_color_override(
			"font_color", ToonTheme.COLOR_GOOD if got else ToonTheme.COLOR_MUTED
		)
		var bg: Color = ToonTheme.COLOR_ROW_CHOSEN if got else ToonTheme.COLOR_ROW_LOCKED
		var sb: StyleBoxFlat = ToonTheme.box(bg, ToonTheme.COLOR_INK, 10, 2)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 5.0
		(row["box"] as PanelContainer).add_theme_stylebox_override("panel", sb)
	_ach_head.text = tr("ENDLESS_ACH_HEAD") % [str(done), str(list.size())]


func _ach_state(
	defs: Defs, st: GameState, a: DefsEndless.AchievementDef, fmt: NumberFormat, got: bool
) -> String:
	if got:
		return tr("ENDLESS_ACH_DONE")
	var have: float = minf(Endless.achievement_value(defs, st, a), a.value)
	return tr("ENDLESS_ACH_PROGRESS") % [fmt.number(snappedf(have, 0.01)), fmt.number(a.value)]

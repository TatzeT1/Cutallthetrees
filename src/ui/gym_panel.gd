class_name GymPanel
extends PanelContainer
## Anzeige während des Trainings (M5.10 Teil B4): Gerät, Satz-Nummer mit Satz-Leiste (30-s-Sätze,
## [constant GymTraining.SET_S]), je trainiertem Wert eine XP-Leiste mit Stufe, die Ausdauer-Leiste
## (SP) und die Taste zum Beenden. Liest nur den Zustand des eigenen Spielers aus dem Core
## ([member PlayerState.gym], XP, SP); sichtbar nur, solange ein Gerät belegt ist.

const WIDTH: float = 380.0
const BAR_H: float = 14.0
## Abstand zum unteren Bildrand (px).
const BOTTOM_MARGIN: float = 36.0
const STAT_KEYS: PackedStringArray = ["GYM_STAT_STR", "GYM_STAT_STA", "GYM_STAT_SPD"]
const STAT_COLORS: Array[Color] = [
	Color(0.96, 0.52, 0.28),
	Color(0.36, 0.7, 0.96),
	Color(0.55, 0.8, 0.3),
]
## Sekunden am Gerät (Satz-Zählung der Anzeige).
var elapsed: float = 0.0

var _device: String = ""
var _name: Label
var _set: Label
var _set_bar: ProgressBar
var _rows: Array[Dictionary] = []
var _sp_bar: ProgressBar
var _sp_label: Label
var _leave: Label


func _init() -> void:
	name = "GymPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0.0)
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	visible = false


func _ready() -> void:
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_name = ToonTheme.label(22, ToonTheme.COLOR_INK, false, 800)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	_set = ToonTheme.label(19, ToonTheme.COLOR_ACCENT, false, 800)
	head.add_child(_set)
	_set_bar = _bar(ToonTheme.COLOR_SUN)
	col.add_child(_set_bar)
	for i: int in DefsProgress.STAT_COUNT:
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		var l: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
		l.custom_minimum_size = Vector2(150.0, 0.0)
		row.add_child(l)
		var b: ProgressBar = _bar(STAT_COLORS[i])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		col.add_child(row)
		_rows.append({"row": row, "label": l, "bar": b})
	var foot: HBoxContainer = HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	_sp_label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	_sp_label.custom_minimum_size = Vector2(150.0, 0.0)
	foot.add_child(_sp_label)
	_sp_bar = _bar(Color(0.45, 0.78, 0.55))
	_sp_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_sp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_sp_bar)
	var cap: PanelContainer = ToonTheme.key_cap("E", 15)
	foot.add_child(cap)
	_leave = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 700)
	foot.add_child(_leave)


func _bar(color: Color) -> ProgressBar:
	var b: ProgressBar = ProgressBar.new()
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 1.0
	b.step = 0.0
	b.custom_minimum_size = Vector2(0.0, BAR_H)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("fill", ToonTheme.box(color, ToonTheme.COLOR_INK, 8, 2))
	b.add_theme_stylebox_override(
		"background", ToonTheme.box(ToonTheme.COLOR_PAPER_DARK, ToonTheme.COLOR_INK, 8, 2)
	)
	return b


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _device != "":
		_device = "?"


func _process(delta: float) -> void:
	var id: String = ""
	if GameManager.is_running() and _name != null:
		var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
		if me != null:
			id = me.gym
	if id == "":
		visible = false
		_device = ""
		elapsed = 0.0
		return
	if id != _device:
		if not _device.is_empty() and _device != "?":
			elapsed = 0.0
		_device = id
		_retitle()
	elapsed += delta
	visible = true
	refresh()
	_place()


## Beschriftung des Geräts neu setzen (Gerätewechsel, Sprachwechsel).
func _retitle() -> void:
	var g: DefsProgress.GymDef = GameManager.session.defs.progress.gym_device(_device)
	if g == null:
		return
	_name.text = tr(g.name_key)
	_leave.text = tr("GYM_PANEL_LEAVE")
	_sp_label.text = tr("GYM_PANEL_SP")
	for i: int in _rows.size():
		var row: Dictionary = _rows[i]
		(row["row"] as Control).visible = g.xp[i] > 0.0


## Zahlen aus dem Spielstand in die Leisten schreiben.
func refresh() -> void:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.player(GameManager.local_player())
	var g: DefsProgress.GymDef = s.defs.progress.gym_device(_device)
	if me == null or g == null:
		return
	var m: Character.Mods = Character.mods(s.defs, s.state, me)
	_set.text = tr("GYM_PANEL_SET") % GymTraining.set_number(elapsed)
	_set_bar.value = GymTraining.set_fraction(elapsed)
	for i: int in _rows.size():
		if g.xp[i] <= 0.0:
			continue
		var row: Dictionary = _rows[i]
		var lv: int = Character.level(s.defs, me, i, m)
		(row["label"] as Label).text = "%s · %s" % [tr(STAT_KEYS[i]), tr("GYM_PANEL_LEVEL") % lv]
		(row["bar"] as ProgressBar).value = GymTraining.level_fraction(s.defs, me, i, m)
	_sp_bar.value = Character.sp(s.defs, me, m) / Character.sp_max(s.defs, me, m)


## Text der Satz-Anzeige (Tests, Smoke-Test): „Satz 2“ und „14 / 30 s“.
func set_text() -> String:
	return (
		"%s · %s"
		% [
			tr("GYM_PANEL_SET") % GymTraining.set_number(elapsed),
			(
				tr("GYM_PANEL_SET_TIME")
				% [int(GymTraining.set_elapsed(elapsed)), int(GymTraining.SET_S)]
			),
		]
	)


## Unten Mitte über dem Kontext-Hinweis; die Größe folgt dem Inhalt (Reihen je Gerät).
func _place() -> void:
	var parent: Control = get_parent() as Control
	if parent == null:
		return
	reset_size()
	position = Vector2((parent.size.x - size.x) * 0.5, parent.size.y - size.y - BOTTOM_MARGIN)

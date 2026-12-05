class_name HrPanel
extends Control
## HR-Tafel v1 (Playtest 2026-12-04, W3): eigenes Fenster, Taste N (Aktion „toggle_hr“). Listet die
## Mitarbeiter-Gruppen (Fäll-Crews, Träger) und Fahrzeuge (Rückezüge, Lkw) und lässt je Gruppe
## Köpfe einem Ziel zuteilen: Holzhändler, Annahme Nr. n oder Lager. Wer nirgends eingeteilt ist,
## folgt dem Standard (liefert wie bisher). Fäll-Crews bleiben im Fällgebiet. Gesetzt wird über
## den Befehl `hr_assign` ([GameManager.submit]); gelesen wird nur der Spielstand ([HrBoard]).
## Offen ist die Maus frei, die Welt ruht.

signal toggled(open: bool)
## Rückmeldung nach einem Befehl (Übersetzungs-Key, Fehler?), für Tests und Statuszeile.
signal said(key: String, bad: bool)

const ACTION_TOGGLE: String = "toggle_hr"
const WIDTH: float = 720.0
## Spalten der Zielzeilen (Pixel): − / Zahl / + / Alle; die Standardzeile hält dieselben Spalten.
const COL_STEP: float = 34.0
const COL_N: float = 44.0
const COL_ALL: float = 64.0
const COL_GAP: float = 4.0
## Platz im Fenster außerhalb der Liste (Titel, Untertitel, Status, Hinweis, Ränder) und Rand zum
## Bildschirm (Pixel): Die Liste füllt den Rest und scrollt nur, wenn er nicht reicht.
const CHROME_H: float = 250.0
const MIN_LIST_H: float = 160.0
const ERROR_PREFIX: String = "HR_ERR_"
## Gruppen je Abschnitt (Art → Übersetzungs-Key des Namens).
const STAFF_KINDS: Dictionary[String, String] = {"carrier": "STAFF_KIND_CARRIER"}
const VEHICLE_KINDS: Dictionary[String, String] = {
	"forwarder": "STAFF_KIND_FORWARDER", "truck": "STAFF_KIND_TRUCK"
}

var is_open: bool = false
var can_open: Callable = Callable()

var _title: Label
var _sub: Label
var _hint: Label
var _status: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _sig: String = ""


func _init() -> void:
	name = "HrPanel"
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
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	_title = ToonTheme.label(28, ToonTheme.COLOR_INK, false, 700)
	v.add_child(_title)
	_sub = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	_sub.custom_minimum_size = Vector2(WIDTH - 60.0, 0)
	v.add_child(_sub)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(0, MIN_LIST_H)
	v.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_body)
	_status = ToonTheme.label(15, ToonTheme.COLOR_INK, true, 700)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)
	_hint = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)


func _ready() -> void:
	theme = ToonTheme.theme()
	GameManager.ticked.connect(_on_ticked)


func _on_ticked() -> void:
	if is_open:
		refresh()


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


func set_open(open: bool) -> void:
	if open == is_open or (open and not GameManager.is_running()):
		return
	is_open = open
	visible = open
	if open:
		refresh(true)
	toggled.emit(open)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_open:
		refresh(true)


## Alle Texte des Fensters, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = []
	for n: Node in find_children("*", "Label", true, false):
		var l: Label = n as Label
		if l.text != "":
			parts.append(l.text)
	return " | ".join(parts)


## Inhalt aus dem Spielstand; baut nur neu, wenn sich etwas geändert hat.
func refresh(force: bool = false) -> void:
	_title.text = tr("HR_TITLE")
	_sub.text = tr("HR_SUB")
	_hint.text = tr("HR_HINT")
	if not GameManager.is_running():
		return
	var st: GameState = GameManager.session.state
	var intakes: PackedInt32Array = _intakes(st)
	var sig: String = (
		"%s|%s|%s|%s|%s"
		% [
			str(st.progress.hr.to_dict()),
			str(st.progress.piles.crews),
			str(intakes),
			TranslationServer.get_locale(),
			_crew_count(GameManager.session.defs, st),
		]
	)
	if sig == _sig and not force:
		return
	_sig = sig
	for c: Node in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_build(GameManager.session.defs, st, intakes)
	_fit_scroll.call_deferred()


## Höhe der Liste: so hoch wie ihr Inhalt, höchstens der Platz im Bild (sonst scrollt sie), damit
## keine Zeile unter dem Rand verschwindet.
func _fit_scroll() -> void:
	if not is_inside_tree() or _scroll == null:
		return
	var avail: float = maxf(get_viewport_rect().size.y - CHROME_H, MIN_LIST_H)
	var want: float = _body.get_combined_minimum_size().y + 4.0
	_scroll.custom_minimum_size = Vector2(0, clampf(want, MIN_LIST_H, avail))


func _intakes(st: GameState) -> PackedInt32Array:
	return st.works.intake_ids() if st.works != null else PackedInt32Array()


func _crew_count(defs: Defs, st: GameState) -> int:
	var n: int = 0
	for p: Defs.ProducerDef in defs.producers:
		n += st.get_bought(p.id)
	return n


func _build(defs: Defs, st: GameState, intakes: PackedInt32Array) -> void:
	var board: HrBoard = st.progress.hr
	_section(tr("HR_SECTION_STAFF"))
	var crews: int = _crew_count(defs, st)
	if crews > 0:
		_body.add_child(_crew_row(crews))
	var any: bool = crews > 0
	for kind: String in STAFF_KINDS:
		var n: int = st.progress.piles.crews.get(kind, 0) as int
		if n > 0:
			_body.add_child(_group_row(kind, STAFF_KINDS[kind], n, board, intakes))
			any = true
	_section(tr("HR_SECTION_VEHICLES"))
	for kind: String in VEHICLE_KINDS:
		var n: int = st.progress.piles.crews.get(kind, 0) as int
		if n > 0:
			_body.add_child(_group_row(kind, VEHICLE_KINDS[kind], n, board, intakes))
			any = true
	if not any:
		_body.add_child(_note(tr("HR_NO_GROUPS")))
	elif intakes.is_empty():
		_body.add_child(_note(tr("HR_NO_INTAKE")))


# --- Zeilen ------------------------------------------------------------------------------------


func _section(caption: String) -> void:
	var l: Label = ToonTheme.label(18, ToonTheme.COLOR_ACCENT, false, 700)
	l.text = caption
	_body.add_child(l)


func _note(caption: String) -> Label:
	var l: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true, 600)
	l.text = caption
	l.custom_minimum_size = Vector2(WIDTH - 80.0, 0)
	return l


func _row_box() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_ROW, ToonTheme.COLOR_BORDER, 10, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 7.0
	row.add_theme_stylebox_override("panel", sb)
	return row


func _head(parent: VBoxContainer, caption: String, count: String) -> void:
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(head)
	var name_l: Label = ToonTheme.label(18, ToonTheme.COLOR_INK, false, 700)
	name_l.text = caption
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_l)
	var cnt: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	cnt.text = count
	head.add_child(cnt)


func _crew_row(n: int) -> Control:
	var row: PanelContainer = _row_box()
	row.name = "Group_crews"
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	_head(v, tr("HR_GROUP_CREWS"), tr("HR_COUNT") % n)
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true, 700)
	l.text = tr("HR_TARGET_FELL")
	v.add_child(l)
	var note: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true, 600)
	note.text = tr("HR_FELL_NOTE")
	note.custom_minimum_size = Vector2(WIDTH - 80.0, 0)
	v.add_child(note)
	return row


func _group_row(
	kind: String, name_key: String, n: int, board: HrBoard, intakes: PackedInt32Array
) -> Control:
	var row: PanelContainer = _row_box()
	row.name = "Group_" + kind
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	_head(v, tr(name_key), tr("HR_COUNT") % n)
	var free: int = board.auto_count(kind, n, intakes)
	v.add_child(_auto_line(kind, free))
	for t: String in targets_of(kind, intakes):
		v.add_child(_target_line(kind, t, board.count(kind, t), free))
		if t == HrBoard.STORE:
			var note: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true, 500)
			note.name = "StandbyNote"
			note.text = tr("HR_TARGET_STORE_NOTE")
			v.add_child(note)
	return row


## Ziele, die die Art wählen kann: Holzhändler, Annahmen (nicht Lkw), Lager.
static func targets_of(kind: String, intakes: PackedInt32Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray([HrBoard.TRADER])
	if kind != "truck":
		var ids: Array[int] = []
		for id: int in intakes:
			ids.append(id)
		ids.sort()
		for id: int in ids:
			out.append(HrBoard.intake_target(id))
	out.append(HrBoard.STORE)
	return out


func target_name(target: String) -> String:
	if target == HrBoard.TRADER:
		return tr("HR_TARGET_TRADER")
	if target == HrBoard.STORE:
		return tr("HR_TARGET_STORE")
	var id: int = HrBoard.intake_id(target)
	if id >= 0:
		var st: GameState = GameManager.session.state if GameManager.is_running() else null
		var no: int = FactoryTasks.ordinal(st.works, id) if st != null and st.works != null else id
		return tr("HR_TARGET_INTAKE") % no
	return tr("HR_TARGET_AUTO")


func _auto_line(kind: String, free: int) -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.name = "Auto_" + kind
	h.add_theme_constant_override("separation", int(COL_GAP))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	l.text = tr("HR_TARGET_AUTO")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(320, 0)
	h.add_child(l)
	# Dieselben Spalten wie die Zielzeilen: die Zahl steht über der Zahl, nicht über dem „+“.
	h.add_child(_spacer(COL_STEP))
	var c: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	c.name = "N"
	c.text = str(free)
	c.custom_minimum_size = Vector2(COL_N, 0)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	h.add_child(_spacer(COL_STEP + COL_GAP + COL_ALL))
	return h


func _spacer(width: float) -> Control:
	var sp: Control = Control.new()
	sp.custom_minimum_size = Vector2(width, 0)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sp


func _target_line(kind: String, target: String, have: int, free: int) -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.name = "Line_%s_%s" % [kind, target.replace(":", "_")]
	h.add_theme_constant_override("separation", int(COL_GAP))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	l.text = target_name(target)
	if target == HrBoard.STORE:
		l.add_theme_color_override("font_color", ToonTheme.COLOR_MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var minus: Button = _small_button("−")
	minus.name = "Minus"
	minus.disabled = have <= 0
	minus.pressed.connect(set_heads.bind(kind, target, have - 1))
	h.add_child(minus)
	var c: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	c.name = "N"
	c.text = str(have)
	c.custom_minimum_size = Vector2(COL_N, 0)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	var plus: Button = _small_button("+")
	plus.name = "Plus"
	plus.disabled = free <= 0
	plus.pressed.connect(set_heads.bind(kind, target, have + 1))
	h.add_child(plus)
	var all: Button = _small_button(tr("HR_ALL"), COL_ALL)
	all.name = "All"
	all.disabled = free <= 0
	all.pressed.connect(set_heads.bind(kind, target, have + free))
	h.add_child(all)
	return h


func _small_button(caption: String, width: float = COL_STEP) -> Button:
	var b: Button = ToonTheme.buy_button(width, ToonTheme.COLOR_PAPER_DARK)
	b.custom_minimum_size = Vector2(width, 32)
	b.add_theme_font_size_override("font_size", 15)
	b.text = caption
	return b


## Teilt [param n] Köpfe der Art [param kind] dem Ziel [param target] zu (Befehl `hr_assign`).
func set_heads(kind: String, target: String, n: int) -> void:
	var r: CommandResult = GameManager.submit(GameCommand.hr_assign(kind, target, maxi(n, 0)))
	var bad: bool = r != null and not r.ok
	var key: String = ERROR_PREFIX + r.reason.to_upper() if bad else "HR_DONE"
	_status.text = tr(key)
	_status.add_theme_color_override(
		"font_color", ToonTheme.COLOR_BAD if bad else ToonTheme.COLOR_GOOD
	)
	said.emit(key, bad)
	refresh(true)

class_name StaffPanel
extends PanelContainer
## Personal-Liste der großen Karte (M6 Teil 3, Taste P bzw. Reiter „Personal“): die bestehende
## Belegschaft (Fäll-Crews, Abholer, Gärtner, Erntetrupps) und das Werks-Personal mit freien Köpfen,
## Aufgabe und Wirkung, darunter die laufenden Einsätze. Eine Art wird gewählt („Zuweisen“), dann
## setzt die Karte das Ziel (Rechteck aufziehen, Annahme oder Station anklicken, Konzern sofort).
## Alles geht über die Befehle `staff_hire`, `staff_assign`, `staff_unassign`
## ([GameManager.submit]).
## Die Liste kennt den Spielstand nur lesend ([StaffPool], [StaffEffects]).

## Gewählte Art hat sich geändert: Ziel-Art der Aufgabe, bei Teilen die Merkmal-Art der Karte.
signal arm_changed(kind: String, target: String, part_kind: String)
## Rückmeldung für die Statuszeile: Übersetzungs-Key und ob es ein Fehler war.
signal said(key: String, bad: bool)

const WIDTH: float = 480.0
const ERROR_PREFIX: String = "STAFF_ERR_"
const PART_KINDS: Dictionary[String, String] = {
	DefsStaff.TARGET_INTAKE: MapModel.K_INTAKE,
	DefsStaff.TARGET_STATION: MapModel.K_STATION,
}

var armed: String = ""

var _title: Label
var _sub: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _pick: Dictionary[String, int] = {}
var _sig: String = ""
var _stick_bottom: bool = false


func _init() -> void:
	name = "StaffPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDTH, 0)
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", sb)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_title = ToonTheme.label(22, ToonTheme.COLOR_INK, false, 700)
	v.add_child(_title)
	_sub = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	v.add_child(_sub)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 200)
	v.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 5)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_body)


func _ready() -> void:
	theme = ToonTheme.theme()
	set_process(false)


## Höhe der Liste begrenzen ([param h] = verfügbare Höhe in px).
func fit_height(h: float) -> void:
	_scroll.custom_minimum_size.y = clampf(h, 160.0, 640.0)


## Liste ganz nach unten scrollen (Screenshots: Einsätze zeigen), sobald das Layout steht.
func scroll_to_end() -> void:
	_stick_bottom = true
	set_process(true)


func _process(_delta: float) -> void:
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	if _stick_bottom and bar.max_value > bar.page:
		_scroll.scroll_vertical = int(bar.max_value)
		_stick_bottom = false
		set_process(false)


## Inhalt aus dem Spielstand; baut nur neu, wenn sich etwas geändert hat.
func refresh(force: bool = false) -> void:
	if not GameManager.is_running():
		return
	var defs: Defs = GameManager.defs
	var st: GameState = GameManager.session.state
	var sig: String = _signature(defs, st)
	if sig == _sig and not force:
		return
	_sig = sig
	for c: Node in _body.get_children():
		c.queue_free()
		_body.remove_child(c)
	_title.text = tr("STAFF_TITLE")
	var total: int = 0
	var out: int = 0
	var free: int = 0
	for kind: String in StaffPool.kinds(defs):
		total += StaffPool.owned(defs, st, kind)
		free += StaffPool.free_heads(defs, st, kind)
	out = total - free
	_sub.text = tr("STAFF_SUB") % [total, out, free]
	_section(tr("STAFF_SECTION_BODY"))
	var any: bool = false
	var last_task: String = ""
	for kind: String in StaffPool.kinds(defs):
		if defs.staff.role(kind) == null and StaffPool.owned(defs, st, kind) > 0:
			last_task = _task_head(defs, kind, last_task)
			_body.add_child(_kind_row(defs, st, kind))
			any = true
	if not any:
		_body.add_child(_note(tr("STAFF_NO_ONE")))
	_section(tr("STAFF_SECTION_ROLES"))
	for r: DefsStaff.RoleDef in defs.staff.roles:
		_task_head(defs, r.id, "")
		_body.add_child(_kind_row(defs, st, r.id))
	_section(tr("STAFF_SECTION_DEPLOY"))
	if st.progress.roster.count() == 0:
		_body.add_child(_note(tr("STAFF_NO_DEPLOY")))
	for a: StaffRoster.Assignment in st.progress.roster.all():
		_body.add_child(_deploy_row(defs, st, a))


func _signature(defs: Defs, st: GameState) -> String:
	var parts: PackedStringArray = [
		str(st.progress.roster.to_dict()), armed, TranslationServer.get_locale(), str(_pick)
	]
	for kind: String in StaffPool.kinds(defs):
		parts.append("%s:%d" % [kind, StaffPool.owned(defs, st, kind)])
	for r: DefsStaff.RoleDef in defs.staff.roles:
		var ok: bool = StaffPool.role_unlocked(st, r)
		var buy: bool = StaffPool.role_price(st, r, 1) <= st.capital
		parts.append("%s%s%s" % [r.id, ok, buy])
	return "|".join(parts)


# --- Zeilen ------------------------------------------------------------------------------------


func _section(caption: String) -> void:
	var l: Label = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	l.text = caption
	_body.add_child(l)


func _note(caption: String) -> Label:
	var l: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true, 600)
	l.text = caption
	return l


func _row_box(chosen: bool) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = ToonTheme.box(
		ToonTheme.COLOR_ROW_CHOSEN if chosen else ToonTheme.COLOR_ROW,
		ToonTheme.COLOR_INK if chosen else ToonTheme.COLOR_BORDER,
		10,
		3 if chosen else 2
	)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 7.0
	row.add_theme_stylebox_override("panel", sb)
	return row


func _kind_row(defs: Defs, st: GameState, kind: String) -> Control:
	var task: DefsStaff.TaskDef = StaffPool.task_of(defs, kind)
	var owned: int = StaffPool.owned(defs, st, kind)
	var free: int = StaffPool.free_heads(defs, st, kind)
	var role: DefsStaff.RoleDef = defs.staff.role(kind)
	var row: PanelContainer = _row_box(armed == kind)
	row.name = "Kind_" + kind
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var name_l: Label = ToonTheme.label(18, ToonTheme.COLOR_INK, false, 700)
	name_l.text = tr(StaffPool.name_key(defs, kind))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_l)
	var cnt: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	cnt.text = tr("STAFF_FREE") % [free, owned]
	head.add_child(cnt)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(actions)
	if role != null:
		actions.add_child(_hire_button(st, role))
	if free > 0 and task != null:
		actions.add_child(_stepper(kind, free))
		actions.add_child(_assign_button(kind))
	return row


## Kopf einer Aufgabe (Name und Wirkung), einmal je Gruppe; gibt die Aufgabe zurück.
func _task_head(defs: Defs, kind: String, last_task: String) -> String:
	var task: DefsStaff.TaskDef = StaffPool.task_of(defs, kind)
	if task == null or task.id == last_task:
		return last_task
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Task_" + task.id
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	tl.text = tr(task.name_key)
	box.add_child(tl)
	var dl: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true, 600)
	dl.text = tr(task.desc_key)
	dl.custom_minimum_size = Vector2(WIDTH - 50.0, 0)
	box.add_child(dl)
	_body.add_child(box)
	return task.id


func _hire_button(st: GameState, role: DefsStaff.RoleDef) -> Button:
	var fmt: NumberFormat = GameManager.number_format
	var b: Button = ToonTheme.buy_button(150.0, ToonTheme.COLOR_LEAF)
	b.name = "Hire_" + role.id
	b.custom_minimum_size.y = 36.0
	b.add_theme_font_size_override("font_size", 15)
	var have: int = st.progress.roster.hired_count(role.id)
	if not StaffPool.role_unlocked(st, role):
		var req: String = tr("PROD_%s_NAME" % role.req_producer.to_upper())
		b.text = tr("STAFF_LOCKED") % [req, role.req_count]
		b.disabled = true
	elif have >= role.max_count:
		b.text = tr("STAFF_MAXED")
		b.disabled = true
	else:
		var price: float = StaffPool.role_price(st, role, 1)
		b.text = "%s · %s" % [tr("STAFF_HIRE"), fmt.money(price)]
		b.disabled = price > st.capital
		b.pressed.connect(_on_hire.bind(role.id))
	return b


func _stepper(kind: String, free: int) -> Control:
	var n: int = clampi(_pick.get(kind, free) as int, 1, free)
	_pick[kind] = n
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var minus: Button = _small_button("−")
	minus.name = "Minus_" + kind
	minus.disabled = n <= 1
	minus.pressed.connect(_on_step.bind(kind, -1, free))
	h.add_child(minus)
	var l: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	l.text = str(n)
	l.name = "N_" + kind
	l.custom_minimum_size = Vector2(30, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	var plus: Button = _small_button("+")
	plus.name = "Plus_" + kind
	plus.disabled = n >= free
	plus.pressed.connect(_on_step.bind(kind, 1, free))
	h.add_child(plus)
	return h


func _small_button(caption: String) -> Button:
	var b: Button = ToonTheme.buy_button(34.0, ToonTheme.COLOR_PAPER_DARK)
	b.custom_minimum_size = Vector2(34, 34)
	b.text = caption
	return b


func _assign_button(kind: String) -> Button:
	var b: Button = ToonTheme.buy_button(120.0, ToonTheme.COLOR_SUN)
	b.name = "Assign_" + kind
	b.custom_minimum_size.y = 36.0
	b.add_theme_font_size_override("font_size", 15)
	b.text = tr("STAFF_ASSIGN_ARMED") if armed == kind else tr("STAFF_ASSIGN")
	b.pressed.connect(_on_assign.bind(kind))
	return b


func _deploy_row(defs: Defs, st: GameState, a: StaffRoster.Assignment) -> Control:
	var t: DefsStaff.TaskDef = defs.staff.task(a.task)
	if t == null:
		return Control.new()
	var row: PanelContainer = _row_box(false)
	row.name = "Deploy_%d" % a.id
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(h)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var title: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	title.text = "%s · %s ×%d" % [tr(t.name_key), tr(StaffPool.name_key(defs, a.kind)), a.n]
	v.add_child(title)
	var where: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	where.text = target_text(defs, st, a)
	v.add_child(where)
	var rho: float = GameManager.session.eco.concession(st).front_radius(st.felled)
	var on: bool = StaffEffects.active(defs, st, a, rho)
	var effect: Label = ToonTheme.label(
		14, ToonTheme.COLOR_GOOD if on else ToonTheme.COLOR_BAD, false, 700
	)
	effect.text = tr("STAFF_ACTIVE_OK") if on else tr(inactive_key(defs, st, a))
	v.add_child(effect)
	var end: Button = ToonTheme.buy_button(96.0, ToonTheme.COLOR_PAPER_DARK)
	end.name = "End_%d" % a.id
	end.custom_minimum_size.y = 34.0
	end.add_theme_font_size_override("font_size", 15)
	end.text = tr("STAFF_END")
	end.pressed.connect(end_deployment.bind(a.id))
	h.add_child(end)
	return row


## Ziel eines Einsatzes als Text.
static func target_text(defs: Defs, st: GameState, a: StaffRoster.Assignment) -> String:
	var t: DefsStaff.TaskDef = defs.staff.task(a.task)
	match t.target:
		DefsStaff.TARGET_ZONE:
			var r: Rect2 = a.world_rect(defs.staff.cell_m)
			return (
				TranslationServer.translate("STAFF_TARGET_ZONE")
				% [roundi(r.size.x), roundi(r.size.y)]
			)
		DefsStaff.TARGET_COMPANY:
			return TranslationServer.translate("STAFF_TARGET_COMPANY")
	if StaffEffects.part_kind(st, a.target_id()) == "":
		return TranslationServer.translate("STAFF_INACTIVE_TARGET")
	var kind_name: String = TranslationServer.translate("MAP_KIND_" + t.target.to_upper())
	return TranslationServer.translate("STAFF_TARGET_PART") % [kind_name, a.target_id()]


## Übersetzungs-Key, warum ein Einsatz nicht wirkt.
static func inactive_key(defs: Defs, st: GameState, a: StaffRoster.Assignment) -> String:
	var t: DefsStaff.TaskDef = defs.staff.task(a.task)
	if t == null or not StaffEffects.target_ok(st, t, a):
		return "STAFF_INACTIVE_TARGET"
	return "STAFF_INACTIVE_FRONT" if t.id == "clear" else "STAFF_INACTIVE_CLEARED"


# --- Befehle -----------------------------------------------------------------------------------


func _on_step(kind: String, delta: int, free: int) -> void:
	_pick[kind] = clampi((_pick.get(kind, free) as int) + delta, 1, free)
	refresh()


func _on_hire(role_id: String) -> void:
	var r: CommandResult = GameManager.submit(GameCommand.staff_hire(role_id, 1))
	_report(r, "")
	refresh(true)


func _on_assign(kind: String) -> void:
	var defs: Defs = GameManager.defs
	var task: DefsStaff.TaskDef = StaffPool.task_of(defs, kind)
	if armed == kind:
		arm("")
		return
	if task != null and task.target == DefsStaff.TARGET_COMPANY:
		var n: int = _pick.get(kind, 1) as int
		_report(GameManager.submit(GameCommand.staff_assign(kind, n, task.id)), "STAFF_DONE")
		refresh(true)
		return
	arm(kind)


## Wählt die Art [param kind] ("" = Auswahl aufheben) und meldet das Ziel an die Karte.
func arm(kind: String) -> void:
	armed = kind
	var task: DefsStaff.TaskDef = StaffPool.task_of(GameManager.defs, kind) if kind != "" else null
	var target: String = task.target if task != null else ""
	arm_changed.emit(kind, target, PART_KINDS.get(target, ""))
	refresh(true)


## Köpfe der gewählten Art (Stepper), mindestens 1.
func picked() -> int:
	return maxi(_pick.get(armed, 1) as int, 1)


## Zone aus dem Weltrechteck [param rect] (Raster der Zonen) der gewählten Art zuweisen.
func assign_rect(rect: Rect2) -> void:
	var defs: Defs = GameManager.defs
	var task: DefsStaff.TaskDef = StaffPool.task_of(defs, armed)
	if task == null or task.target != DefsStaff.TARGET_ZONE or not rect.has_area():
		return
	var c: float = defs.staff.cell_m
	var where: Dictionary = {
		"cx0": roundi(rect.position.x / c),
		"cz0": roundi(rect.position.y / c),
		"cx1": roundi(rect.end.x / c) - 1,
		"cz1": roundi(rect.end.y / c) - 1,
	}
	_finish(GameCommand.staff_assign(armed, picked(), task.id, where))


## Teil [param part_id] (Annahme, Station) der gewählten Art zuweisen.
func assign_part(part_id: int) -> void:
	var task: DefsStaff.TaskDef = StaffPool.task_of(GameManager.defs, armed)
	if task != null:
		_finish(GameCommand.staff_assign(armed, picked(), task.id, {"target": part_id}))


func _finish(cmd: Dictionary) -> void:
	var r: CommandResult = GameManager.submit(cmd)
	_report(r, "STAFF_DONE")
	if r.ok:
		var kind: String = armed
		var free: int = StaffPool.free_heads(GameManager.defs, GameManager.session.state, kind)
		_pick[kind] = clampi(_pick.get(kind, 1) as int, 1, maxi(free, 1))
		if free <= 0:
			arm("")
	refresh(true)


func end_deployment(id: int) -> void:
	_report(GameManager.submit(GameCommand.staff_unassign(id)), "STAFF_ENDED")
	refresh(true)


func _report(r: CommandResult, ok_key: String) -> void:
	if r.ok:
		if ok_key != "":
			said.emit(ok_key, false)
		return
	var key: String = ERROR_PREFIX + r.reason.to_upper()
	said.emit(key if TranslationServer.translate(key) != key else "STAFF_ERR_STAFF_UNKNOWN", true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh(true)


## Alle sichtbaren Texte, mit „ | “ verbunden (Tests).
func all_text() -> String:
	var parts: PackedStringArray = []
	for n: Node in find_children("*", "Label", true, false):
		var l: Label = n as Label
		if l.text != "":
			parts.append(l.text)
	for n: Node in find_children("*", "Button", true, false):
		parts.append((n as Button).text)
	return " | ".join(parts)

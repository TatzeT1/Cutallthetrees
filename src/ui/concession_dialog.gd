class_name ConcessionDialog
extends Control
## Dialog „Konzession erneuern“ / „Neue Konzession“ (Paket B12, `docs/PLAN_BASIS.md` 4.7).
## Zwei Ansichten:
## - [method show_offer]: Angebot vor dem Reset (Kennzahlen, Schwelle, Grund bei Sperre, Knopf
##   „Konzession unterzeichnen“). Der Knopf schickt den Befehl `world_reset`.
## - [method show_done]: Ergebnis nach dem Reset (Nutzlast des Ereignisses `world_reset`,
##   [signal GameManager.world_reset]) mit dem Knopf „Besetzung wie letzte Konzession“
##   (Befehl `world_rehire`).
## Aufrufer (später der Kartentisch, B9): [method show_offer] mit der Welt-ID; das Ergebnis
## zeigt der Dialog selbst, sobald das Ereignis eintrifft ([method show_done]). Blockiert wie die
## anderen Dialoge Klicks in die Welt.

signal closed

const PANEL_WIDTH: float = 640.0
const COLOR_WARN: Color = ToonTheme.COLOR_BAD

var _world: GameWorld = null
var _live: bool = true
var _title: Label
var _lead: Label
var _grid: GridContainer
var _keep: Label
var _status: Label
var _rehire: Button
var _renew: Button
var _later: Button
var _world_id: String = ""
var _done: bool = false
var _last_event: Dictionary = {}


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(ToonTheme.COLOR_INK, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	var style: StyleBox = ClipboardView.board_style()
	style.content_margin_top = 196.0
	style.content_margin_bottom = 88.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	_title = ToonTheme.label(24, ToonTheme.COLOR_INK, true)
	v.add_child(_title)
	_lead = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	v.add_child(_lead)
	v.add_child(_rule())
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 5)
	v.add_child(_grid)
	v.add_child(_rule())
	_keep = ToonTheme.label(13, ToonTheme.COLOR_MUTED, true)
	v.add_child(_keep)
	_status = ToonTheme.label(15, ToonTheme.COLOR_GOOD, true)
	v.add_child(_status)
	_rehire = ToonTheme.buy_button(400.0)
	_rehire.name = "RehireButton"
	_rehire.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rehire.pressed.connect(_on_rehire)
	v.add_child(_rehire)
	_renew = ToonTheme.buy_button(400.0)
	_renew.name = "RenewButton"
	_renew.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_renew.pressed.connect(_on_renew)
	v.add_child(_renew)
	_later = ToonTheme.buy_button(260.0, ToonTheme.COLOR_PAPER)
	_later.name = "LaterButton"
	_later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_later.pressed.connect(close)
	v.add_child(_later)


## Hängt den Dialog an [param ui]: [param on_closed] beim Schließen; [param p_world] bekommt die
## Eingabesperre, [param live] sagt, ob ein Reset-Ergebnis gezeigt werden darf (nicht im Benchmark).
static func attach(
	ui: Node, on_closed: Callable, p_world: GameWorld, live: bool
) -> ConcessionDialog:
	var d: ConcessionDialog = ConcessionDialog.new()
	d.name = "ConcessionDialog"
	d._world = p_world
	d._live = live
	ui.add_child(d)
	d.closed.connect(on_closed)
	GameManager.world_reset.connect(d._on_world_reset)
	return d


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Angebot für die Welt [param world_id] ("" = aktive Welt) öffnen; sperrt die Eingabe.
func open_for(world_id: String) -> void:
	if not GameManager.is_running():
		return
	_world.input_enabled = false
	show_offer(world_id if world_id != "" else GameManager.session.state.active_world)


func _on_world_reset(event: Dictionary) -> void:
	if _live:
		_world.input_enabled = false
		show_done(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		_fill(_last_event)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Angebot für die Welt [param world_id] (Kartentisch).
func show_offer(world_id: String) -> void:
	_world_id = world_id
	_done = false
	_last_event = {}
	_fill(_last_event)
	visible = true


## Ergebnis eines Resets ([param event] = Ereignis `world_reset`).
func show_done(event: Dictionary) -> void:
	_world_id = GameEvent.text(event, "world")
	_done = true
	_last_event = event
	_fill(event)
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## true, wenn die Ergebnis-Ansicht gezeigt wird (Tests).
func is_done_view() -> bool:
	return visible and _done


func renew_button() -> Button:
	return _renew


func rehire_button() -> Button:
	return _rehire


## Alle Texte des Fensters, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = [_title.text, _lead.text]
	for c: Node in _grid.get_children():
		var l: Label = c as Label
		if l != null and not l.is_queued_for_deletion():
			parts.append(l.text)
	parts.append_array([_keep.text, _status.text])
	return " | ".join(parts)


func _fill(event: Dictionary) -> void:
	_clear(_grid)
	_status.text = ""
	_status.visible = false
	if not GameManager.is_running():
		return
	var defs: Defs = GameManager.defs
	var state: GameState = GameManager.session.state
	var fmt: NumberFormat = GameManager.number_format
	_keep.text = tr("RESET_KEEP") + "\n" + tr("RESET_ENDS")
	if _done:
		_fill_done(state, fmt, event)
		return
	var w: WorldRun = state.world_run(_world_id)
	if w == null:
		return
	_title.text = tr("RESET_TITLE_OFFER")
	_lead.text = tr("RESET_OFFER_INTRO")
	var share: float = WorldReset.share(defs, state, _world_id)
	var need: float = WorldReset.min_share(defs, _world_id)
	_row(tr("RESET_ROW_SHARE"), _pct(share, fmt), ToonTheme.COLOR_TEXT)
	_row(
		tr("RESET_ROW_CREW"),
		fmt.integer(WorldReset.heads_of(WorldReset.crew_snapshot(w))),
		ToonTheme.COLOR_TEXT
	)
	_row(tr("RESET_ROW_INTAKES"), fmt.integer(w.intakes.size()), ToonTheme.COLOR_TEXT)
	_row(tr("RESET_ROW_REFUND"), fmt.money(WorldReset.refund_for(defs, w)), ToonTheme.COLOR_ACCENT)
	var why: String = WorldReset.problem(
		defs, state, state.player(GameManager.local_player()), _world_id
	)
	_renew.text = tr("RESET_BTN_RENEW")
	_renew.visible = true
	_renew.disabled = why != ""
	_rehire.visible = false
	_later.text = tr("RESET_BTN_LATER")
	_status.visible = why != ""
	_status.add_theme_color_override("font_color", COLOR_WARN)
	_status.text = _blocked_text(why, need, fmt)


func _fill_done(state: GameState, fmt: NumberFormat, event: Dictionary) -> void:
	var run: int = int(GameEvent.number(event, "run"))
	_title.text = tr("RESET_DONE_HEAD") % fmt.integer(run)
	_lead.text = tr("RESET_DONE_SUB")
	_row(
		tr("RESET_ROW_FELLED"), fmt.number(GameEvent.number(event, "felled")), ToonTheme.COLOR_TEXT
	)
	var w: WorldRun = state.world_run(_world_id)
	if w != null and not w.history.is_empty():
		var rows: Array[Dictionary] = EndReport.concession_rows(state)
		if rows.size() >= 2:
			var prev: Dictionary = rows[rows.size() - 2]
			_row(tr("RESET_ROW_TIME"), fmt.duration(prev["time_s"] as float), ToonTheme.COLOR_TEXT)
	_row(tr("RESET_ROW_CREW"), fmt.integer(GameEvent.number(event, "crew")), ToonTheme.COLOR_TEXT)
	_row(
		tr("RESET_ROW_INTAKES"),
		fmt.integer(GameEvent.number(event, "intakes")),
		ToonTheme.COLOR_TEXT
	)
	_row(
		tr("RESET_ROW_REFUND"), fmt.money(GameEvent.number(event, "refund")), ToonTheme.COLOR_ACCENT
	)
	_renew.visible = false
	_later.text = tr("RESET_BTN_OK")
	_rehire.text = tr("RESET_REHIRE_BTN")
	_rehire.visible = true
	var heads: int = WorldReset.heads_of(w.last_crew) if w != null else 0
	_rehire.disabled = heads <= 0
	_status.visible = true
	_status.add_theme_color_override("font_color", ToonTheme.COLOR_GOOD)
	_status.text = (
		tr("RESET_REHIRE_HINT") % fmt.integer(heads) if heads > 0 else tr("RESET_REHIRE_NONE")
	)


func _on_renew() -> void:
	var r: CommandResult = GameManager.submit(GameCommand.world_reset(_world_id))
	if not r.ok:
		_status.visible = true
		_status.add_theme_color_override("font_color", COLOR_WARN)
		_status.text = _blocked_text(r.reason, 0.0, GameManager.number_format)


func _on_rehire() -> void:
	var r: CommandResult = GameManager.submit(GameCommand.world_rehire(_world_id))
	var fmt: NumberFormat = GameManager.number_format
	_status.visible = true
	if r.ok:
		_status.add_theme_color_override("font_color", ToonTheme.COLOR_GOOD)
		_status.text = (
			tr("RESET_REHIRE_DONE") % [fmt.integer(r.number("heads")), fmt.money(r.number("spent"))]
		)
		_rehire.disabled = true
	else:
		_status.add_theme_color_override("font_color", COLOR_WARN)
		_status.text = (
			tr("RESET_REHIRE_FUNDS") if r.reason == WorldReset.FUNDS else tr("RESET_REHIRE_NONE")
		)


func _blocked_text(why: String, need: float, fmt: NumberFormat) -> String:
	match why:
		"":
			return ""
		WorldReset.TOO_EARLY:
			return tr("RESET_BLOCKED_EARLY") % _pct(need, fmt)
		WorldReset.PLAYER_IN_WORLD:
			return tr("RESET_BLOCKED_PLAYER")
		WorldReset.NOT_IN_BASE:
			return tr("RESET_BLOCKED_BASE")
	return tr("RESET_BLOCKED_OTHER")


func _pct(share: float, fmt: NumberFormat) -> String:
	var sep: String = NumberFormat.NBSP if fmt.is_german() else ""
	return "%s%s%%" % [fmt.integer(floorf(share * 100.0)), sep]


func _row(caption: String, value: String, color: Color) -> void:
	var a: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED)
	a.text = caption
	_grid.add_child(a)
	var b: Label = ToonTheme.label(16, color)
	b.text = value
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(b)


func _rule() -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = Color(ToonTheme.COLOR_BORDER, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()

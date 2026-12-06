class_name FactoryTaskList
extends Control
## Fabrik-Umbau Paket B: Aufgabenliste der ersten Kette am rechten Rand (`docs/
## PLAN_FABRIK_UMBAU.md` 3.1.3). Sichtbar ab Kauf „Bauholz“, innerhalb UND außerhalb des Bau-
## Modus, ausgeblendet in Dialogen; Entf blendet sie für die Sitzung aus. Die Schritte kommen aus
## [FactoryTasks] (echter Zustand des Werks), der Weltpfeil [TaskArrow] zeigt auf das Ziel des
## aktuellen Schritts. Haken und Kreise sind [BuildGlyph]; keine Emojis.

## Sekunden zwischen zwei Auswertungen.
const REFRESH_S: float = 0.5
const WIDTH: float = 330.0
## Abstand vom oberen Rand (px): unter Stumpfleiste und Waldtext, so hoch, dass die Liste (bis
## 9 Schritte, ~360 px) bei 1280x720 über der Schnellleiste endet (R1-11).
const TOP: float = 128.0
const MARGIN_RIGHT: float = 16.0
## Abstand (px) zwischen Liste und Minimap.
const MAP_GAP: float = 8.0

## Letzter Stand (Tests).
var result: FactoryTasks.Result = null
## Leiter Hand -> Automatisierung (Paket B10): Zeilen des letzten Stands, solange die Daten
## Hand-Stationen haben; dann ersetzt sie die Liste der ersten Kette.
var ladder: Array[HandLadder.Row] = []
## Einstiegs-Aufgaben ab Spielstart in der Basis (Paket B15); solange sie offen sind, ersetzen sie
## die Leiter.
var tutorial: BaseTutorial.Result = null
## Entf gedrückt: für diese Sitzung ausgeblendet.
var dismissed: bool = false
## Der Bau-Modus war in dieser Sitzung einmal offen (Schritt 1).
var build_seen: bool = false
## Liefert true, solange ein Dialog die Liste verdecken soll.
var hidden_when: Callable = Callable()
var arrow: TaskArrow = null
## Ziel des Pfeils (Weltmeter) des letzten Stands; NAN ohne Ziel.
var arrow_at: Vector2 = Vector2(NAN, NAN)

## Ereigniskarten, denen die Liste ausweicht (gesetzt von [method attach]).
var cards: EventPanel = null

var _panel: PanelContainer
var _margin: MarginContainer
var _top: float = TOP
var _rows: VBoxContainer
var _key: String = ""
var _clock: float = REFRESH_S
var _cell_key: String = ""
var _cell: Vector2i = Vector2i.ZERO
var _world: GameWorld = null
var _minimap: Minimap = null


## Hängt Liste und Pfeil in die Hauptszene [param main] (Welt [param world], Oberfläche `UI`) ein.
## [param covered] liefert true, solange ein Dialog darüber liegt.
static func attach(main: Node, world: GameWorld, covered: Callable) -> FactoryTaskList:
	var list: FactoryTaskList = FactoryTaskList.new()
	list.hidden_when = covered
	list._world = world
	list.cards = main.get_node_or_null("UI/EventPanel") as EventPanel
	main.get_node("UI").add_child(list)
	list.arrow = TaskArrow.new()
	world.add_child(list.arrow)
	list.arrow.setup(world)
	return list


## Merkt sich, ob der Bau-Modus [param mode] offen war (Schritt 1).
func watch(mode: BuildMode) -> void:
	mode.toggled.connect(_on_build_toggled)


func _init() -> void:
	name = "FactoryTaskList"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_right", roundi(MARGIN_RIGHT))
	margin.add_theme_constant_override("margin_top", roundi(TOP))
	_margin = margin
	add_child(margin)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	var st: StyleBoxFlat = ToonTheme.card(Color(ToonTheme.COLOR_PAPER, 0.94), 14)
	st.content_margin_top = 10.0
	st.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", st)
	margin.add_child(_panel)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_rows)


func _ready() -> void:
	theme = ToonTheme.theme()


func _on_build_toggled(on: bool) -> void:
	build_seen = build_seen or on


## true, solange der Hinweis „B: Bau-Modus“ gelten soll (Schritt 1 offen, Pfad „Bauholz“ da).
func build_hint() -> bool:
	return result != null and result.visible and not result.done[FactoryTasks.Step.BUILD_MODE]


func _process(delta: float) -> void:
	_dodge_cards()
	# Ein Fenster (Kasino, Karte, Dialog) verdeckt die Liste sofort, nicht erst beim Auffrischen.
	if visible and hidden_when.is_valid() and hidden_when.call() as bool:
		visible = false
	_clock += delta
	if _clock < REFRESH_S:
		return
	_clock = 0.0
	refresh()


## Rückt unter die Ereigniskarten (rechts oben), solange welche offen sind (R3-02), und bleibt
## über der Minimap (R3-02b): passt die Liste nicht, entfallen erst Fuß- und „Wie“-Zeilen, dann
## die ganze Liste.
func _dodge_cards() -> void:
	var top: float = TOP
	if cards != null and cards.is_visible_in_tree():
		var bottom: float = cards.cards_bottom()
		if bottom > cards.cards_rect().position.y + 1.0:
			top = maxf(TOP, bottom + 8.0)
	if not is_equal_approx(top, _top):
		_top = top
		_margin.add_theme_constant_override("margin_top", roundi(top))
	_fit_height()


## Begrenzt die Höhe bis [constant MAP_GAP] über der Minimap.
func _fit_height() -> void:
	if _minimap == null or not is_instance_valid(_minimap):
		var ui: Node = get_parent()
		if ui != null:
			_minimap = ui.find_child("Minimap", true, false) as Minimap
	var limit: float = size.y
	if _minimap != null and _minimap.is_visible_in_tree():
		limit = _minimap.get_global_rect().position.y
	var avail: float = limit - MAP_GAP - _top
	# Stufen: alles; ohne Fuß/„Wie“; ohne Erledigtes; nur Titel und aktueller Schritt.
	for tier: int in 4:
		for c: Node in _rows.get_children():
			var ctl: Control = c as Control
			if ctl == null:
				continue
			if ctl.has_meta("optional"):
				ctl.visible = tier == 0
			elif ctl.has_meta("done"):
				ctl.visible = tier < 2
			elif ctl.has_meta("later"):
				ctl.visible = tier < 3
		_panel.visible = true
		if _rows_height() <= avail:
			return
	_panel.visible = _rows_height() <= avail


## Höhe des Panels aus den Mindesthöhen der sichtbaren Zeilen.
func _rows_height() -> float:
	var h: float = 22.0
	var n: int = 0
	for c: Node in _rows.get_children():
		var ctl: Control = c as Control
		if ctl != null and ctl.visible:
			h += ctl.get_combined_minimum_size().y + (5.0 if n > 0 else 0.0)
			n += 1
	return h


## Obere Kante (px) der Liste (Tests).
func top_px() -> float:
	return _top


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_DELETE and visible:
		dismissed = true
		_apply()


## Wertet den Stand der Partie neu aus und baut Liste und Pfeil nach (sofort, auch für Tools).
func refresh() -> void:
	if not GameManager.is_running() or GameManager.session == null:
		result = null
		ladder = []
		tutorial = null
		_apply()
		return
	var s: GameSession = GameManager.session
	result = FactoryTasks.evaluate(s, s.state.works, build_seen)
	tutorial = null
	if ladder_mode(s):
		var t: BaseTutorial.Result = BaseTutorial.evaluate(s)
		tutorial = t if not t.is_done() else null
	ladder = []
	if ladder_mode(s) and tutorial == null:
		ladder = HandLadder.rows(s.defs, s.state)
	_apply()


## true, solange die Aufgabenliste die Leiter Hand -> Automatisierung zeigt (die Daten haben
## Hand-Stationen und das Werk ist an).
static func ladder_mode(s: GameSession) -> bool:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	return fd != null and fd.enabled and not s.defs.base.hand.stations.is_empty()


func _apply() -> void:
	var under: bool = false
	if hidden_when.is_valid():
		under = hidden_when.call() as bool
	if tutorial != null:
		_apply_tutorial(under)
		return
	if not ladder.is_empty():
		_apply_ladder(under)
		return
	var shown: bool = result != null and result.visible and not under
	shown = shown and (not result.is_done() or result.upgrade_hint)
	_aim_arrow(shown and result != null and not result.is_done())
	var on: bool = shown and not dismissed
	if visible != on:
		visible = on
	if not on:
		return
	var s: GameSession = GameManager.session
	var key: String = _state_key(s)
	if key != _key:
		_key = key
		_rebuild(s)


func _apply_tutorial(under: bool) -> void:
	_aim_arrow(false)
	var on: bool = not under and not dismissed
	if visible != on:
		visible = on
	if not on:
		return
	var parts: PackedStringArray = [TranslationServer.get_locale(), "tutorial"]
	for d: bool in tutorial.done:
		parts.append("1" if d else "0")
	var key: String = ",".join(parts)
	if key != _key:
		_key = key
		_rebuild_tutorial()


## Einstieg: acht Schritte, der aktuelle mit „Wie“-Zeile.
func _rebuild_tutorial() -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var title: Label = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("TUT_TITLE") % [tutorial.count_done(), BaseTutorial.STEP_COUNT]
	_rows.add_child(title)
	for i: int in BaseTutorial.STEP_COUNT:
		_row(tr(BaseTutorial.step_key(i)), tutorial.done[i], i == tutorial.current)
		if i == tutorial.current:
			_how(tr(BaseTutorial.how_key(i)))
	var foot: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	foot.text = tr("TASK_DISMISS")
	foot.set_meta("optional", true)
	_rows.add_child(foot)


func _apply_ladder(under: bool) -> void:
	_aim_arrow(false)
	var on: bool = not under and not dismissed
	if visible != on:
		visible = on
	if not on:
		return
	var s: GameSession = GameManager.session
	var parts: PackedStringArray = [TranslationServer.get_locale(), "ladder"]
	for r: HandLadder.Row in ladder:
		parts.append(
			"%s%s%d" % [r.state, "!" if r.current else "", int(s.state.capital >= r.price)]
		)
	var key: String = ",".join(parts)
	if key != _key:
		_key = key
		_rebuild_ladder(s)


## Leiter: eine Zeile je Stufe (Haken = automatisiert, gelber Kreis = jetzt), unter der aktuellen
## Stufe die „Wie“-Zeile mit dem nächsten Schritt.
func _rebuild_ladder(s: GameSession) -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var fmt: NumberFormat = GameManager.number_format
	var title: Label = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("LADDER_TITLE") % [HandLadder.auto_count(s.defs, s.state), ladder.size()]
	_rows.add_child(title)
	for r: HandLadder.Row in ladder:
		var text: String = tr(r.name_key)
		if r.current and r.price > 0.0:
			var verb: String = (
				"LADDER_ROW_BUY" if r.state == HandStations.ROW_AVAILABLE else "LADDER_ROW_UPGRADE"
			)
			text = tr(verb) % [text, fmt.money(r.price)]
		elif r.state == HandStations.ROW_OWNED:
			text = tr("LADDER_ROW_HAND") % text
		_row(text, r.state == HandStations.ROW_AUTO, r.current)
		if r.current and r.how_key != "":
			_how(tr(r.how_key))
	var foot: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	foot.text = tr("TASK_DISMISS")
	foot.set_meta("optional", true)
	_rows.add_child(foot)


func _state_key(s: GameSession) -> String:
	var parts: PackedStringArray = []
	for d: bool in result.done:
		parts.append("1" if d else "0")
	parts.append(str(result.jam_id))
	parts.append(str(result.jam_linked))
	parts.append(str(result.upgrade_hint))
	parts.append(TranslationServer.get_locale())
	return ",".join(parts) + str(s.state.works != null)


func _rebuild(s: GameSession) -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var title: Label = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	title.text = tr("TASK_TITLE") % [result.count_done(), FactoryTasks.STEP_COUNT]
	_rows.add_child(title)
	if result.is_done():
		_row(tr("TASK_UPGRADE"), true, false)
	else:
		for i: int in FactoryTasks.STEP_COUNT:
			_row(tr(FactoryTasks.step_key(i)), result.done[i], i == result.current)
			if i == result.current:
				_how(tr(FactoryTasks.how_key(i)))
		if result.jam_id >= 0:
			var w: FactoryWorks = s.state.works
			var part_name: String = tr(BuildText.part_key(result.jam_type))
			var no: int = FactoryTasks.ordinal(w, result.jam_id)
			var jam_key: String = "TASK_JAM_LINKED" if result.jam_linked else "TASK_JAM_OPEN"
			var g: BuildGlyph = _row(tr(jam_key) % [part_name, no], false, false)
			g.glyph = BuildText.GLYPH_BAD
			g.color = ToonTheme.COLOR_ACCENT
	var foot: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, false, 600)
	foot.text = tr("TASK_DISMISS")
	foot.set_meta("optional", true)
	_rows.add_child(foot)


## „Wie“-Zeile unter dem aktuellen Schritt: kleiner, eingerückt unter den Text.
func _how(text: String) -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true, 500)
	label.text = text
	pad.add_child(label)
	pad.set_meta("optional", true)
	_rows.add_child(pad)


## Eine Zeile: Glyph (Haken = erledigt, gelber Kreis = jetzt, leerer Kreis = später) und Text.
func _row(text: String, done: bool, current: bool) -> BuildGlyph:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph: BuildGlyph = BuildGlyph.new(
		BuildText.GLYPH_OK if done else "",
		ToonTheme.COLOR_GOOD if done else (ToonTheme.COLOR_SUN if current else ToonTheme.COLOR_ROW),
		20.0
	)
	row.add_child(glyph)
	var color: Color = ToonTheme.COLOR_MUTED if done else ToonTheme.COLOR_INK
	var label: Label = ToonTheme.label(16, color, true, 700 if current else 600)
	label.text = text
	row.add_child(label)
	if done:
		row.set_meta("done", true)
	elif not current:
		row.set_meta("later", true)
	_rows.add_child(row)
	return glyph


# --- Pfeil -----------------------------------------------------------------------------------


func _aim_arrow(on: bool) -> void:
	arrow_at = Vector2(NAN, NAN)
	if arrow == null:
		return
	var at: Vector2 = _target_world() if on else Vector2(NAN, NAN)
	arrow_at = at
	arrow.aim(at, on and not is_nan(at.x))


## Ziel des Pfeils in Weltmetern (NAN ohne Ziel).
func _target_world() -> Vector2:
	var none: Vector2 = Vector2(NAN, NAN)
	var s: GameSession = GameManager.session
	var w: FactoryWorks = s.state.works
	var t: FactoryTasks.Target = result.target
	match t.kind:
		FactoryTasks.TARGET_TRADER:
			return s.defs.hand_logs.trader
		FactoryTasks.TARGET_PART:
			var part: FactoryMap.Part = w.map.part(t.part_id) if w != null else null
			var def: DefsFactory3.PartDef = (
				s.defs.factory3.part(part.type) if part != null else null
			)
			if def == null:
				return none
			var c: Vector2i = FactoryMap.center_m(def, part)
			return FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
		FactoryTasks.TARGET_CELL:
			var rev: int = w.map.rev if w != null else -1
			var key: String = "%s|%s|%d" % [t.type, str(t.near), rev]
			if key != _cell_key:
				_cell_key = key
				_cell = FactoryTasks.suggest_cell(s, w, t.type, t.near)
			return FactoryWorks.cell_world(_cell.x, _cell.y)
	return none

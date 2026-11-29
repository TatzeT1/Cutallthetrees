class_name ClipboardView
extends Control
## Übersicht „Kennzahlen“ auf einem Comic-Klemmbrett (M5.5 Teil 5, Konzept 0b.5/8.2): alles,
## was nicht mehr dauerhaft im HUD steht – gefällt von, Regenwald übrig, Raten, Werkzeug,
## Sortiment, Wahrzeichen, Baumarten, Erfolge – und die Steuerung der aktuellen Fortbewegung.
## Taste O (Aktion „toggle_overview“) öffnet und schließt; offen ist die Maus frei, die Welt
## ruht. Zahlen aus [GameSession], [ProgressTrack], [Achievements].

signal toggled(open: bool)

const ACTION_TOGGLE: String = "toggle_overview"
const BOARD_PATH: String = "res://assets/ui/hud/clipboard.png"
const BOARD_WIDTH: float = 640.0

var is_open: bool = false
var can_open: Callable = Callable()
## Übersetzungs-Key der Steuerungs-Zeile (setzt die Hauptszene nach Fortbewegung).
var controls_key: String = "HUD_HINT_CONTROLS"

var _board: PanelContainer
var _rows: GridContainer
var _values: Dictionary[String, Label] = {}
var _controls: Label
var _title: Label


func _init() -> void:
	name = "ClipboardView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = ToonTheme.COLOR_INK * Color(1, 1, 1, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_board = PanelContainer.new()
	_board.name = "Board"
	_board.custom_minimum_size = Vector2(BOARD_WIDTH, 0)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_theme_stylebox_override("panel", board_style())
	center.add_child(_board)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var icon: TextureRect = TextureRect.new()
	icon.texture = SkillIcons.hud("overview_clipboard")
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(icon)
	_title = ToonTheme.label(28, ToonTheme.COLOR_INK, false, 700)
	head.add_child(_title)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", 14)
	_rows.add_theme_constant_override("v_separation", 5)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rows)
	for id: String in [
		"felled",
		"forest",
		"rate",
		"price",
		"click",
		"product",
		"landmark",
		"LandmarkCount",
		"SpeciesLabel"
	]:
		var cap: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED)
		cap.name = "Cap_" + id
		_rows.add_child(cap)
		var val: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, true, 700)
		val.name = id
		val.unique_name_in_owner = true
		val.mouse_filter = Control.MOUSE_FILTER_PASS
		_rows.add_child(val)
		_values[id] = val
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(ToonTheme.COLOR_INK, 0.25)
	rule.custom_minimum_size = Vector2(0, 2)
	v.add_child(rule)
	_controls = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	_controls.name = "Controls"
	v.add_child(_controls)


func _ready() -> void:
	theme = ToonTheme.theme()
	GameManager.ticked.connect(_on_ticked)


func _on_ticked() -> void:
	if is_open:
		refresh()


## Stil des Klemmbretts (Bild aus assets/ui/hud, sonst eine Papierkarte).
static func board_style() -> StyleBox:
	var tex: Texture2D = ToonTheme.ui_texture(BOARD_PATH)
	if tex == null:
		return ToonTheme.card()
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = tex
	# Bild 637 × 900: Klammer oben (~190 px), Papier bis ~80 px über dem unteren Rand.
	sb.texture_margin_left = 60.0
	sb.texture_margin_right = 60.0
	sb.texture_margin_top = 200.0
	sb.texture_margin_bottom = 90.0
	sb.content_margin_left = 72.0
	sb.content_margin_right = 70.0
	sb.content_margin_top = 200.0
	sb.content_margin_bottom = 100.0
	return sb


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
	if open == is_open:
		return
	is_open = open
	visible = open
	if open:
		refresh()
	toggled.emit(open)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_open:
		refresh()


## Alle Zahlen aus dem aktuellen Zustand.
func refresh() -> void:
	_title.text = tr("OVERVIEW_TITLE")
	if not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	var fmt: NumberFormat = GameManager.number_format
	var st: GameSession.Stats = session.stats()
	var v: ProgressTrack.View = ProgressTrack.compute(st.felled, st.target, session.defs.landmarks)
	_put_row("felled", "OVERVIEW_FELLED", fmt.number(st.felled) + " / " + fmt.compact(st.target))
	_put_row("forest", "OVERVIEW_FOREST", fmt.percent_remaining(st.felled, st.target))
	_put_row("rate", "HUD_RATE", tr("HUD_PER_SECOND") % fmt.number(st.trees_per_second))
	_put_row("price", "HUD_PRICE", fmt.money(st.price_per_tree))
	_put_row("click", "OVERVIEW_CLICK", fmt.number(st.click_trees))
	_put_row("product", "OVERVIEW_PRODUCT", tr(st.product_name_key))
	if v.next_index < 0:
		_put_row("landmark", "OVERVIEW_NEXT_LANDMARK", tr("HUD_ALL_LANDMARKS"))
	else:
		_put_row(
			"landmark",
			"OVERVIEW_NEXT_LANDMARK",
			(
				tr(v.next_name_key)
				+ "  ·  "
				+ tr("HUD_TREES_TO_NEXT") % fmt.number(ceilf(v.trees_to_next))
			)
		)
	_put_row(
		"LandmarkCount",
		"OVERVIEW_LANDMARKS",
		tr("HUD_LANDMARKS_REACHED") % [str(v.reached_count), str(v.landmark_count)]
	)
	_values["LandmarkCount"].tooltip_text = achievements_text()
	_put_row(
		"SpeciesLabel",
		"OVERVIEW_SPECIES",
		tr("HUD_SPECIES") % [fmt.integer(st.species_lost), fmt.integer(st.species_total)]
	)
	_values["SpeciesLabel"].tooltip_text = tr("HUD_SPECIES_TOOLTIP")
	_controls.text = tr(controls_key)


## Label eines Wertes (Tests).
func value_label(id: String) -> Label:
	return _values.get(id, null)


func _put_row(id: String, cap_key: String, text: String) -> void:
	(_rows.get_node("Cap_" + id) as Label).text = tr(cap_key)
	_values[id].text = text


## Liste der freigeschalteten Erfolge (Tooltip der Wahrzeichen-Zeile).
static func achievements_text() -> String:
	if not GameManager.is_running():
		return ""
	var session: GameSession = GameManager.session
	var got: Array[Defs.LandmarkDef] = Achievements.unlocked(session.defs, session.state)
	var lines: PackedStringArray = [
		(
			TranslationServer.translate("ACH_LIST_TITLE")
			% [str(got.size()), str(session.defs.landmarks.size())]
		)
	]
	if got.is_empty():
		lines.append(TranslationServer.translate("ACH_LIST_EMPTY"))
	for lm: Defs.LandmarkDef in got:
		lines.append(
			(
				TranslationServer.translate("ACH_LIST_ROW")
				% [
					TranslationServer.translate(lm.achievement_key),
					TranslationServer.translate(lm.name_key)
				]
			)
		)
	return "\n".join(lines)

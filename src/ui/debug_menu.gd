class_name DebugMenu
extends Control
## Debug-Menü (Plan 4.4, M2 Schritt 5), nur in Debug-Builds (Editor, `--export-debug`).
## F4 öffnet und schließt es. Aktionen: Kapital × 10, Zeit vorspulen und Zeitraffer,
## nächste Produzenten- bzw. Maßstabsstufe, Checkpoints P3/P5 laden, eigenen Slot
## speichern und laden, zurück zum Spielstand, Telemetrie an/aus; seit M5.5 (freie Welt)
## Teleport (Basislager, Rodungsfront, 1.000 km) und „Freiflug“ für Höhen-Tests – diese
## Aktionen meldet es nur ([signal world_requested]), die Hauptszene führt sie aus.
##
## Rechnet selbst nichts: Alle Änderungen laufen über den GameManager ([DebugTools] im
## Core). Eine Checkpoint-Partie speichert nie, damit der Spielstand des Spielers erhalten
## bleibt.

## Eine Welt-Aktion wurde gewählt: teleport_base, teleport_front, teleport_far, free_flight,
## give_vehicles (M5.5 Teil 3: jedes Fahrzeug geben).
signal world_requested(action: String)

const WORLD_ACTIONS: PackedStringArray = [
	"teleport_base", "teleport_front", "teleport_far", "free_flight", "give_vehicles"
]
const WORLD_KEYS: PackedStringArray = [
	"DEBUG_TELEPORT_BASE",
	"DEBUG_TELEPORT_FRONT",
	"DEBUG_TELEPORT_FAR",
	"DEBUG_FREE_FLIGHT",
	"DEBUG_GIVE_VEHICLES",
]
## Himmel (M5.13 Punkt 4): Tageszeit (Sonnenphase 0,5 = Mittag) und Wetter erzwingen.
const SKY_TIMES: Array[Array] = [
	["sky_morning", 0.3, "DEBUG_SKY_MORNING"],
	["sky_noon", 0.5, "DEBUG_SKY_NOON"],
	["sky_evening", 0.735, "DEBUG_SKY_EVENING"],
	["sky_night", 0.0, "DEBUG_SKY_NIGHT"],
]
const SKY_WEATHER: Array[Array] = [
	["sky_clear", "clear", "DEBUG_SKY_CLEAR"],
	["sky_rain", "rain", "DEBUG_SKY_RAIN"],
	["sky_storm", "storm", "DEBUG_SKY_STORM"],
]
const PANEL_POS: Vector2 = Vector2(384.0, 126.0)
const PANEL_WIDTH: float = 500.0
## Abstand des Menüs zum unteren Bildrand (px).
const BOTTOM_GAP: float = 16.0
const SKIP_STEPS: Array[float] = [60.0, 600.0, 3600.0]
const SKIP_KEYS: PackedStringArray = ["DEBUG_SKIP_1MIN", "DEBUG_SKIP_10MIN", "DEBUG_SKIP_1H"]
const TIME_SCALES: Array[float] = [1.0, 10.0, 100.0]
const ACCENT: Color = Color(0.12, 0.42, 0.7, 1.0)

## false in Release-Builds: Das Menü entfernt sich dann sofort selbst.
var available: bool = OS.is_debug_build()
## Pfad des eigenen Speicherplatzes (Tests ändern ihn).
var slot_path: String = DebugTools.USER_SLOT_PATH

var _panel: PanelContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _title: Label
var _info: Label
var _status: Label
var _telemetry_path: Label
var _telemetry_toggle: CheckButton
var _buttons: Dictionary[String, Button] = {}
var _scale_buttons: Array[Button] = []
var _section_labels: Dictionary[String, Label] = {}
## Quelle der laufenden Partie: "" = Spielstand, sonst Checkpoint-ID oder "slot".
var _source: String = ""


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not available:
		queue_free()
		return
	resized.connect(_fit_panel)
	_fit_panel()
	GameManager.ticked.connect(_refresh_if_open)
	GameManager.session_started.connect(func(_o: Simulation.OfflineResult) -> void: refresh())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		_apply_texts()


func _unhandled_key_input(event: InputEvent) -> void:
	if available and event.is_action_pressed("toggle_debug"):
		toggle()
		get_viewport().set_input_as_handled()


## Öffnet bzw. schließt das Menü.
func toggle() -> void:
	set_open(not visible)


func set_open(open: bool) -> void:
	if not available:
		return
	visible = open
	if open:
		refresh()
		_fit_panel()


## Höhe des Menüs: so hoch wie der Inhalt, höchstens bis kurz über den unteren Bildrand
## (dann scrollt der Inhalt).
func _fit_panel() -> void:
	if _scroll == null or size.y <= 0.0:
		return
	var room: float = size.y - PANEL_POS.y - BOTTOM_GAP - 24.0
	var want: float = _content.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(
		PANEL_WIDTH - 32.0, clampf(want, 120.0, maxf(room, 120.0))
	)
	_panel.reset_size()


## Rechteck des Menüs (Tests: liegt ganz im Bild).
func panel_rect() -> Rect2:
	return Rect2(_panel.position, _panel.size)


func is_open() -> bool:
	return visible


## Button einer Aktion (Tests, Smoke-Test): money, skip_60, skip_600, skip_3600,
## unlock_producer, next_stage, load_p3, load_p5, slot_save, slot_load, back_to_save.
func button(action: String) -> Button:
	return _buttons.get(action, null)


## Führt eine Aktion aus wie ein Klick auf ihren Button.
func press(action: String) -> void:
	var b: Button = button(action)
	if b != null and not b.disabled:
		b.pressed.emit()


## Text der Statuszeile (letzte Aktion).
func status_text() -> String:
	return _status.text


func refresh() -> void:
	_apply_texts()
	var running: bool = GameManager.is_running()
	for b: Button in _buttons.values():
		b.disabled = not running
	if not running:
		_info.text = ""
		return
	var st: GameState = GameManager.session.state
	var fmt: NumberFormat = GameManager.number_format
	var stage: int = ForestMapping.stage_for(st.felled, GameManager.defs.zoom_thresholds())
	var source: String = tr("DEBUG_SOURCE_SAVE")
	if _source == "" and not GameManager.player_game:
		source = tr("DEBUG_SOURCE_TOOL")
	elif _source == "slot":
		source = tr("DEBUG_SOURCE_SLOT")
	elif _source != "":
		source = tr("DEBUG_SOURCE_CHECKPOINT") % _source.to_upper()
	_info.text = (
		tr("DEBUG_INFO") % [source, fmt.duration(st.play_time_s), str(_tier(st)), str(stage + 1)]
	)
	if not GameManager.persist:
		_info.text += "\n" + tr("DEBUG_NOT_SAVED")
	_buttons["slot_load"].disabled = not FileAccess.file_exists(slot_path)
	_buttons["back_to_save"].disabled = GameManager.persist or not GameManager.player_game
	for i: int in _scale_buttons.size():
		_scale_buttons[i].set_pressed_no_signal(
			is_equal_approx(GameManager.time_scale, TIME_SCALES[i])
		)
	_telemetry_toggle.set_pressed_no_signal(GameManager.telemetry_enabled)
	var tpath: String = GameManager.telemetry_path()
	_telemetry_path.text = (
		tr("DEBUG_TELEMETRY_FILE") % ProjectSettings.globalize_path(tpath)
		if tpath != ""
		else tr("DEBUG_TELEMETRY_NONE")
	)


func _refresh_if_open() -> void:
	if visible:
		refresh()


# --- Aktionen ----------------------------------------------------------------------------


func _on_money() -> void:
	GameManager.submit(GameCommand.debug("money", 10.0))
	_report(tr("DEBUG_DONE_MONEY") % GameManager.number_format.money(_capital()))


func _on_skip(seconds: float) -> void:
	GameManager.submit(GameCommand.debug("skip", seconds))
	_report(tr("DEBUG_DONE_SKIP") % GameManager.number_format.duration(seconds))


func _on_scale(index: int) -> void:
	GameManager.set_time_scale(TIME_SCALES[index])
	_report(tr("DEBUG_DONE_SCALE") % _scale_text(TIME_SCALES[index]))


func _on_unlock_producer() -> void:
	var r: CommandResult = GameManager.submit(GameCommand.debug("unlock_producer"))
	var id: String = GameEvent.text(r.data, "id") if r.ok else ""
	if id == "":
		_report(tr("DEBUG_DONE_NOTHING"))
		return
	var p: Defs.ProducerDef = GameManager.defs.get_producer(id)
	_report(tr("DEBUG_DONE_UNLOCK") % tr(p.name_key))


func _on_next_stage() -> void:
	var r: CommandResult = GameManager.submit(GameCommand.debug("next_stage"))
	var stage: int = int(GameEvent.number(r.data, "stage")) if r.ok else -1
	if stage < 0:
		_report(tr("DEBUG_DONE_NOTHING"))
		return
	_report(tr("DEBUG_DONE_STAGE") % str(stage + 1))


func _on_load_checkpoint(id: String) -> void:
	if GameManager.load_checkpoint(DebugTools.BUILTIN[id]):
		_source = id
		_report(tr("DEBUG_DONE_LOADED") % id.to_upper())
	else:
		_report(tr("DEBUG_DONE_FAILED"))


func _on_slot_save() -> void:
	var err: Error = GameManager.save_checkpoint(slot_path)
	_report(tr("DEBUG_DONE_SLOT_SAVED") if err == OK else tr("DEBUG_DONE_FAILED"))


func _on_slot_load() -> void:
	if GameManager.load_checkpoint(slot_path):
		_source = "slot"
		_report(tr("DEBUG_DONE_SLOT_LOADED"))
	else:
		_report(tr("DEBUG_DONE_FAILED"))


func _on_back_to_save() -> void:
	if GameManager.start_from_save():
		_source = ""
		_report(tr("DEBUG_DONE_BACK"))


func _on_world(action: String) -> void:
	world_requested.emit(action)
	_report(tr(WORLD_KEYS[WORLD_ACTIONS.find(action)]))


func _on_sky_time(solar: float, key: String) -> void:
	var phase: float = SkyCycle.phase_at_solar(GameManager.defs.sky, solar)
	GameManager.submit(GameCommand.debug("sky_phase", phase))
	_report(tr("DEBUG_DONE_SKY") % tr(key))


func _on_sky_weather(kind: String, key: String) -> void:
	GameManager.submit(GameCommand.debug("sky_weather", -1.0, kind))
	_report(tr("DEBUG_DONE_SKY") % tr(key))


func _on_sky_mist() -> void:
	var on: bool = GameManager.session.state.sky.mist_today
	GameManager.submit(GameCommand.debug("sky_mist", 0.0 if on else 1.0))
	_report(tr("DEBUG_DONE_SKY") % tr("DEBUG_SKY_MIST"))


func _on_telemetry_toggled(on: bool) -> void:
	GameManager.set_telemetry_enabled(on)
	_report(tr("DEBUG_DONE_TELEMETRY_ON") if on else tr("DEBUG_DONE_TELEMETRY_OFF"))


func _report(text: String) -> void:
	refresh()
	_status.text = text


func _capital() -> float:
	return GameManager.session.state.capital if GameManager.is_running() else 0.0


func _tier(st: GameState) -> int:
	var tier: int = 0
	for i: int in GameManager.defs.producers.size():
		if st.get_bought(GameManager.defs.producers[i].id) > 0:
			tier = i + 1
	return tier


func _scale_text(factor: float) -> String:
	return "×" + GameManager.number_format.integer(roundi(factor))


# --- Aufbau ------------------------------------------------------------------------------


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style: StyleBoxFlat = ToonTheme.card()
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", style)
	_panel.position = PANEL_POS
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	add_child(_panel)
	# Paket Q (N5): Bei 720 px Höhe lief das Menü unten aus dem Bild; jetzt scrollt es.
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(v)
	_content = v
	_title = ToonTheme.label(20, ACCENT)
	v.add_child(_title)
	_info = ToonTheme.label(14, ToonTheme.COLOR_MUTED, true)
	v.add_child(_info)

	_section(v, "money")
	var row_money: HBoxContainer = _row(v)
	_add_button(row_money, "money", _on_money)

	_section(v, "time", true)
	var row_skip: HBoxContainer = _row(v)
	for s: float in SKIP_STEPS:
		_add_button(row_skip, "skip_%d" % roundi(s), _on_skip.bind(s))
	var row_scale: HBoxContainer = _row(v)
	var scale_caption: Label = ToonTheme.label(14, ToonTheme.COLOR_MUTED)
	scale_caption.name = "ScaleCaption"
	row_scale.add_child(scale_caption)
	_section_labels["scale"] = scale_caption
	for i: int in TIME_SCALES.size():
		var b: Button = ToonTheme.buy_button(64.0)
		b.toggle_mode = true
		b.name = "Scale%d" % i
		b.pressed.connect(_on_scale.bind(i))
		row_scale.add_child(b)
		_scale_buttons.append(b)

	_section(v, "stages")
	_add_button(_row(v), "unlock_producer", _on_unlock_producer)
	_add_button(_row(v), "next_stage", _on_next_stage)

	_section(v, "world")
	var row_tp: HBoxContainer = _row(v)
	for i: int in 3:
		_add_button(row_tp, WORLD_ACTIONS[i], _on_world.bind(WORLD_ACTIONS[i]))
	var row_fly: HBoxContainer = _row(v)
	for i: int in [3, 4]:
		_add_button(row_fly, WORLD_ACTIONS[i], _on_world.bind(WORLD_ACTIONS[i]))

	_section(v, "sky")
	var row_sky: HBoxContainer = _row(v)
	for e: Array in SKY_TIMES:
		_add_button(row_sky, e[0] as String, _on_sky_time.bind(e[1] as float, e[2] as String))
	var row_wx: HBoxContainer = _row(v)
	for e: Array in SKY_WEATHER:
		_add_button(row_wx, e[0] as String, _on_sky_weather.bind(e[1] as String, e[2] as String))
	_add_button(row_wx, "sky_mist", _on_sky_mist)

	_section(v, "checkpoints")
	var row_cp: HBoxContainer = _row(v)
	for id: String in DebugTools.BUILTIN:
		_add_button(row_cp, "load_" + id, _on_load_checkpoint.bind(id))
	var row_slot: HBoxContainer = _row(v)
	_add_button(row_slot, "slot_save", _on_slot_save)
	_add_button(row_slot, "slot_load", _on_slot_load)
	var row_back: HBoxContainer = _row(v)
	_add_button(row_back, "back_to_save", _on_back_to_save)

	_section(v, "telemetry")
	_telemetry_toggle = CheckButton.new()
	_telemetry_toggle.name = "TelemetryToggle"
	_telemetry_toggle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_telemetry_toggle.focus_mode = Control.FOCUS_NONE
	_telemetry_toggle.add_theme_font_size_override("font_size", 15)
	_telemetry_toggle.toggled.connect(_on_telemetry_toggled)
	v.add_child(_telemetry_toggle)
	_telemetry_path = ToonTheme.label(12, ToonTheme.COLOR_MUTED, true)
	v.add_child(_telemetry_path)

	_status = ToonTheme.label(14, ToonTheme.COLOR_GOOD, true)
	_status.name = "Status"
	v.add_child(_status)
	_apply_texts()


func _section(parent: VBoxContainer, id: String, wrapped: bool = false) -> void:
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_ACCENT, wrapped)
	l.name = "Section_" + id
	parent.add_child(l)
	_section_labels[id] = l


func _row(parent: VBoxContainer) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	return h


func _add_button(parent: HBoxContainer, action: String, handler: Callable) -> void:
	var b: Button = ToonTheme.buy_button(0.0)
	b.name = "Button_" + action
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	ToonTheme.wrap_button(b)
	b.custom_minimum_size.x = 0.0
	b.pressed.connect(handler)
	parent.add_child(b)
	_buttons[action] = b


func _apply_texts() -> void:
	_title.text = tr("DEBUG_TITLE")
	_section_labels["money"].text = tr("DEBUG_SECTION_MONEY")
	_section_labels["time"].text = tr("DEBUG_SECTION_TIME")
	_section_labels["scale"].text = tr("DEBUG_TIME_SCALE")
	_section_labels["stages"].text = tr("DEBUG_SECTION_STAGES")
	_section_labels["world"].text = tr("DEBUG_SEC_WORLD")
	_section_labels["sky"].text = tr("DEBUG_SEC_SKY")
	for e: Array in SKY_TIMES + SKY_WEATHER:
		_buttons[e[0] as String].text = tr(e[2] as String)
	_buttons["sky_mist"].text = tr("DEBUG_SKY_MIST")
	_section_labels["checkpoints"].text = tr("DEBUG_SECTION_CHECKPOINTS")
	_section_labels["telemetry"].text = tr("DEBUG_SECTION_TELEMETRY")
	_buttons["money"].text = tr("DEBUG_MONEY_X10")
	for i: int in SKIP_STEPS.size():
		_buttons["skip_%d" % roundi(SKIP_STEPS[i])].text = tr(SKIP_KEYS[i])
	for i: int in _scale_buttons.size():
		_scale_buttons[i].text = _scale_text(TIME_SCALES[i])
	_buttons["unlock_producer"].text = tr("DEBUG_UNLOCK_PRODUCER")
	_buttons["next_stage"].text = tr("DEBUG_NEXT_STAGE")
	for id: String in DebugTools.BUILTIN:
		_buttons["load_" + id].text = tr("DEBUG_LOAD_CHECKPOINT") % id.to_upper()
	for i: int in WORLD_ACTIONS.size():
		_buttons[WORLD_ACTIONS[i]].text = tr(WORLD_KEYS[i])
	_buttons["slot_save"].text = tr("DEBUG_SLOT_SAVE")
	_buttons["slot_load"].text = tr("DEBUG_SLOT_LOAD")
	_buttons["back_to_save"].text = tr("DEBUG_BACK_TO_SAVE")
	_telemetry_toggle.text = tr("DEBUG_TELEMETRY_TOGGLE")
